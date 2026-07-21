#!/usr/bin/env bash

PROVIDER_NAME="NgrokProvider"
PROVIDER_PRIORITY=30
PROVIDER_AUTO_ENABLED=1
PROVIDER_REQUIRES_LOCAL_BACKEND=1

ngrok_log_file() {
    printf '%s/ngrok.log\n' "$PROVIDER_STATE_DIR"
}

ngrok_api_url() {
    printf '%s\n' "${GEOLENS_NGROK_API_URL:-http://127.0.0.1:4040/api}"
}

ngrok_url_from_api_response() {
    local response="${1:-}"
    printf '%s' "$response" \
        | tr -d '\r\n' \
        | grep -Eo '"(public_url|url)"[[:space:]]*:[[:space:]]*"https://[^"[:space:]]+"' \
        | sed -E 's/^.*"(https:\/\/[^"[:space:]]+)"$/\1/' \
        | head -n 1
}

ngrok_detect_public_url() {
    local api_url="$1"
    local response=""
    local public_url=""
    # /api/tunnels is retained for agent compatibility; current agents also
    # expose /api/endpoints, whose URL field is handled by the same parser.
    response="$(curl -fsS --connect-timeout 1 --max-time 2 "$api_url/tunnels" 2>/dev/null || true)"
    public_url="$(ngrok_url_from_api_response "$response" || true)"
    if [[ -z "$public_url" ]]; then
        response="$(curl -fsS --connect-timeout 1 --max-time 2 "$api_url/endpoints" 2>/dev/null || true)"
        public_url="$(ngrok_url_from_api_response "$response" || true)"
    fi
    printf '%s\n' "$public_url"
}

provider_preflight() {
    local version=""
    local config_check=""
    provider_clear_result
    provider_require_tool ngrok "Install ngrok, then configure its authtoken with: ngrok config add-authtoken <token>" || return 1
    provider_require_tool dig "Install DNS utilities before using NgrokProvider." || return 1
    version="$(ngrok version 2>&1 || true)"
    provider_set_field version "${version:-unknown}"
    if [[ -n "${NGROK_AUTHTOKEN:-}" ]]; then
        provider_set_field config-status "NGROK_AUTHTOKEN is configured (value hidden)"
    else
        if ! config_check="$(ngrok config check 2>&1)"; then
            provider_fail "ngrok configuration is invalid or missing: ${config_check//$'\n'/ }. Run: ngrok config add-authtoken <token>"
            return 1
        fi
        provider_set_field config-status "${config_check//$'\n'/ }"
    fi
    provider_pass_message "${version:-ngrok is configured}."
}

provider_start() {
    local pid=""
    local public_url=""
    local api_url=""
    local deadline=0
    local logfile=""
    local command_text=""
    local command_args=()

    mkdir -p "$PROVIDER_STATE_DIR"
    logfile="$(ngrok_log_file)"
    api_url="$(ngrok_api_url)"
    pid="$(provider_get_field pid)"
    public_url="$(provider_get_field backend-url)"
    if provider_pid_matches "$pid" "ngrok http" && provider_https_url_is_valid "$public_url"; then
        provider_pass_message "Reusing $public_url (PID $pid)."
        provider_info "Exact provider command (reused): $(provider_get_field command)"
        return 0
    fi

    if curl -fsS --connect-timeout 1 --max-time 2 "$api_url/" >/dev/null 2>&1; then
        provider_fail "ngrok agent API $api_url is already in use by a process not managed by this provider. Stop it or set GEOLENS_NGROK_API_URL to the matching agent API."
        return 1
    fi

    : > "$logfile"
    command_args=(ngrok http "$GEOLENS_BACKEND_PORT" --log stdout --log-format json)
    command_text="nohup $(provider_format_command "${command_args[@]}") > $(printf '%q' "$logfile") 2>&1 < /dev/null &"
    provider_record_command "$command_text"
    provider_info "Starting ngrok HTTP endpoint."
    nohup "${command_args[@]}" > "$logfile" 2>&1 < /dev/null &
    pid=$!
    provider_set_field pid "$pid"
    provider_set_field management-url "$api_url"
    provider_set_field log-file "$logfile"

    deadline=$((SECONDS + PROVIDER_URL_DETECTION_TIMEOUT_SECONDS))
    while [[ "$SECONDS" -lt "$deadline" ]]; do
        public_url="$(ngrok_detect_public_url "$api_url")"
        [[ -n "$public_url" ]] && break
        provider_pid_is_running "$pid" || break
        sleep 0.25
    done
    if ! provider_https_url_is_valid "$public_url"; then
        provider_set_field process-status "$([[ -n "$pid" ]] && printf 'PID %s' "$pid" || printf 'not running')"
        provider_fail "ngrok started but its local API did not publish an HTTPS URL within ${PROVIDER_URL_DETECTION_TIMEOUT_SECONDS}s. Confirm the authtoken and inspect $logfile; the process was left available for diagnosis."
        return 1
    fi
    provider_set_urls "$public_url"
    provider_set_field process-status "PASS (PID $pid)"
    provider_pass_message "Endpoint detected via the local agent API at $api_url: $public_url"
}

provider_validate() {
    local pid=""
    local public_url=""
    local hostname=""
    local api_url=""
    local api_public_url=""

    pid="$(provider_get_field pid)"
    public_url="$(provider_get_field backend-url)"
    api_url="$(provider_get_field management-url)"
    if ! provider_https_url_is_valid "$public_url"; then
        provider_fail "Recorded ngrok backend URL is invalid: ${public_url:-<empty>}."
        return 1
    fi
    if ! provider_pid_matches "$pid" "ngrok http"; then
        provider_set_field process-status "FAIL (PID ${pid:-<empty>} is not a running ngrok http command)"
        provider_fail "Managed ngrok process is not running."
        return 1
    fi
    provider_set_field process-status "PASS (PID $pid)"
    api_public_url="$(ngrok_detect_public_url "$api_url")"
    if [[ "$api_public_url" != "$public_url" ]]; then
        provider_fail "ngrok agent API URL mismatch: recorded=$public_url agent=${api_public_url:-<empty>}."
        return 1
    fi
    hostname="$(provider_url_hostname "$public_url")"
    if ! provider_probe_dns "$hostname"; then
        provider_fail "DNS validation failed for ngrok hostname $hostname: $(provider_get_field dns-status)."
        return 1
    fi
    provider_probe_urls "$public_url" || return 1
    provider_succeed
}

provider_stop() {
    provider_stop_managed_pid "ngrok http" "ngrok endpoint"
}

provider_logs() {
    provider_tail_file "$(ngrok_log_file)"
}
