#!/usr/bin/env bash

PROVIDER_NAME="CloudflareProvider"
PROVIDER_PRIORITY=20
PROVIDER_AUTO_ENABLED=1
PROVIDER_REQUIRES_LOCAL_BACKEND=1

# shellcheck source=../tunnel-url.sh
source "$GEOLENS_ROOT_DIR/scripts/tunnel-url.sh"

cloudflare_log_file() {
    printf '%s/cloudflared.log\n' "$PROVIDER_STATE_DIR"
}

cloudflare_console_log() {
    printf '%s/cloudflared-console.log\n' "$PROVIDER_STATE_DIR"
}

cloudflare_url_is_valid() {
    tunnel_url_is_valid "$1"
}

provider_preflight() {
    local version=""
    provider_clear_result
    provider_require_tool cloudflared "Install it with: brew install cloudflared" || return 1
    provider_require_tool dig "Install DNS utilities before using CloudflareProvider." || return 1
    version="$(cloudflared --version 2>&1 || true)"
    if [[ -z "$version" ]]; then
        provider_fail "cloudflared was found, but its version command returned no output."
        return 1
    fi
    provider_set_field version "$version"
    provider_pass_message "$version"
}

cloudflare_detect_url() {
    local management_url="$1"
    detect_tunnel_url "$management_url" "$(cloudflare_log_file)" "$(cloudflare_console_log)"
}

cloudflare_reusable_tunnel_is_ready() {
    local pid="$1"
    local public_url="$2"
    local management_url="$3"
    local management_response=""
    local management_detected_url=""

    provider_pid_matches "$pid" "cloudflared tunnel" || return 1
    cloudflare_url_is_valid "$public_url" || return 1
    [[ -n "$management_url" ]] || return 1
    cloudflare_management_is_ready "$management_url" || return 1
    management_response="$(curl -fsS --connect-timeout 1 --max-time 2 "${management_url%/}/quicktunnel" 2>&1 || true)"
    management_detected_url="$(tunnel_url_from_management_response "$management_response" || true)"
    [[ "$management_detected_url" == "$public_url" ]]
}

provider_start() {
    local pid=""
    local public_url=""
    local management_url=""
    local management_address=""
    local detection=""
    local deadline=0
    local command_text=""
    local logfile=""
    local console_log=""
    local command_args=()

    mkdir -p "$PROVIDER_STATE_DIR"
    logfile="$(cloudflare_log_file)"
    console_log="$(cloudflare_console_log)"
    pid="$(provider_get_field pid)"
    public_url="$(provider_get_field backend-url)"
    management_url="$(provider_get_field management-url)"
    if cloudflare_reusable_tunnel_is_ready "$pid" "$public_url" "$management_url"; then
        provider_pass_message "Reusing $public_url (PID $pid)."
        provider_info "Exact provider command (reused): $(provider_get_field command)"
        return 0
    elif provider_pid_matches "$pid" "cloudflared tunnel"; then
        provider_warn "Saved Cloudflare tunnel PID $pid is not ready ($(provider_get_field management-status)); restarting it."
        provider_terminate_pid "$pid" "stale Cloudflare Tunnel" || return 1
        provider_set_field pid ""
    fi

    # Import the previous Cloudflare-only runtime once so ./dev.sh stop remains
    # able to manage stacks started before the provider refactor.
    if [[ -f "$GEOLENS_RUNTIME_DIR/tunnel.pid" ]]; then
        pid="$(tr -cd '0-9' < "$GEOLENS_RUNTIME_DIR/tunnel.pid")"
        public_url="$(tr -d '[:space:]' < "$GEOLENS_RUNTIME_DIR/tunnel-url" 2>/dev/null || true)"
        management_url="$(tr -d '[:space:]' < "$GEOLENS_RUNTIME_DIR/tunnel-management-url" 2>/dev/null || true)"
        if cloudflare_reusable_tunnel_is_ready "$pid" "$public_url" "$management_url"; then
            provider_set_field pid "$pid"
            provider_set_field management-url "$management_url"
            provider_set_urls "$public_url"
            provider_set_field command "$(ps -p "$pid" -o command= 2>/dev/null || printf 'legacy Cloudflare process imported from .dev/tunnel.pid')"
            provider_pass_message "Imported existing $public_url (PID $pid)."
            provider_info "Exact provider command (imported): $(provider_get_field command)"
            return 0
        elif provider_pid_matches "$pid" "cloudflared tunnel"; then
            provider_warn "Legacy Cloudflare tunnel PID $pid is not ready ($(provider_get_field management-status)); restarting it."
            provider_terminate_pid "$pid" "stale legacy Cloudflare Tunnel" || return 1
            rm -f "$GEOLENS_RUNTIME_DIR/tunnel.pid" "$GEOLENS_RUNTIME_DIR/tunnel-url" \
                "$GEOLENS_RUNTIME_DIR/tunnel-management-url"
        fi
    fi

    management_address="127.0.0.1:$(provider_choose_loopback_port)"
    management_url="http://$management_address"
    : > "$logfile"
    : > "$console_log"
    command_args=(
        cloudflared tunnel
        --no-autoupdate
        --protocol http2
        --metrics "$management_address"
        --logfile "$logfile"
        --url "$GEOLENS_LOCAL_BASE_URL"
    )
    command_text="nohup $(provider_format_command "${command_args[@]}") > $(printf '%q' "$console_log") 2>&1 < /dev/null &"
    provider_record_command "$command_text"
    provider_info "Starting Cloudflare Quick Tunnel."
    nohup "${command_args[@]}" > "$console_log" 2>&1 < /dev/null &
    pid=$!
    provider_set_field pid "$pid"
    provider_set_field management-url "$management_url"
    provider_set_field log-file "$logfile"
    provider_set_field console-log-file "$console_log"

    deadline=$((SECONDS + PROVIDER_URL_DETECTION_TIMEOUT_SECONDS))
    while [[ "$SECONDS" -lt "$deadline" ]]; do
        detection="$(cloudflare_detect_url "$management_url" || true)"
        [[ -n "$detection" ]] && break
        provider_pid_is_running "$pid" || break
        sleep 0.25
    done
    if [[ -z "$detection" ]]; then
        detection="$(cloudflare_detect_url "$management_url" || true)"
    fi
    if [[ -z "$detection" ]]; then
        provider_set_field process-status "$([[ -n "$pid" ]] && printf 'PID %s' "$pid" || printf 'not running')"
        provider_fail "Cloudflare started but no trustworthy trycloudflare.com URL appeared within ${PROVIDER_URL_DETECTION_TIMEOUT_SECONDS}s. Inspect $logfile and $console_log; the process was left available for diagnosis."
        return 1
    fi

    public_url="${detection#*$'\t'}"
    provider_set_field detection-method "${detection%%$'\t'*}"
    provider_set_urls "$public_url"
    provider_set_field process-status "PASS (PID $pid)"
    provider_pass_message "Quick Tunnel URL detected via $(provider_get_field detection-method): $public_url"
}

cloudflare_management_is_ready() {
    local management_url="$1"
    local response=""
    local deadline=$((SECONDS + PROVIDER_VALIDATION_TIMEOUT_SECONDS))

    while [[ "$SECONDS" -lt "$deadline" ]]; do
        if response="$(curl -fsS --connect-timeout 1 --max-time 2 "${management_url%/}/ready" 2>&1)"; then
            provider_set_field management-status "$response"
            if printf '%s' "$response" | grep -Eq '"status"[[:space:]]*:[[:space:]]*200' \
                && printf '%s' "$response" | grep -Eq '"readyConnections"[[:space:]]*:[[:space:]]*[1-9][0-9]*'; then
                return 0
            fi
        else
            provider_set_field management-status "FAIL (${response//$'\n'/ })"
        fi
        sleep 0.5
    done
    return 1
}

provider_validate() {
    local pid=""
    local public_url=""
    local hostname=""
    local management_url=""
    local management_response=""
    local management_detected_url=""
    local public_dns_detail=""
    local system_dns_detail=""
    local system_dns_status=""
    local system_dns_ok=0

    pid="$(provider_get_field pid)"
    public_url="$(provider_get_field backend-url)"
    management_url="$(provider_get_field management-url)"
    if ! cloudflare_url_is_valid "$public_url"; then
        provider_fail "Recorded backend URL is not a valid Cloudflare Quick Tunnel URL: ${public_url:-<empty>}."
        return 1
    fi
    if ! provider_pid_matches "$pid" "cloudflared tunnel"; then
        provider_set_field process-status "FAIL (PID ${pid:-<empty>} is not a running cloudflared tunnel)"
        provider_fail "Managed cloudflared process is not running."
        return 1
    fi
    provider_set_field process-status "PASS (PID $pid)"
    if ! cloudflare_management_is_ready "$management_url"; then
        provider_fail "cloudflared management /ready reports no connected edge session: $(provider_get_field management-status)."
        return 1
    fi
    management_response="$(curl -fsS --connect-timeout 1 --max-time 2 "${management_url%/}/quicktunnel" 2>&1 || true)"
    management_detected_url="$(tunnel_url_from_management_response "$management_response" || true)"
    if [[ "$management_detected_url" != "$public_url" ]]; then
        provider_fail "cloudflared /quicktunnel URL mismatch: recorded=$public_url management=${management_detected_url:-<empty>}."
        return 1
    fi

    hostname="$(provider_url_hostname "$public_url")"
    tunnel_dns_probe "$hostname" "1.1.1.1"
    public_dns_detail="$DNS_PROBE_DETAIL"
    if provider_probe_dns "$hostname"; then
        system_dns_ok=1
    fi
    system_dns_detail="$(provider_get_field dns-status)"
    system_dns_status="$DNS_PROBE_STATUS"
    provider_set_field dns-status "$system_dns_detail; Cloudflare 1.1.1.1: $public_dns_detail"
    provider_set_field public-dns-status "1.1.1.1: $public_dns_detail"
    if [[ "$system_dns_ok" -ne 1 ]]; then
        if [[ "$system_dns_status" == "NXDOMAIN" || "$system_dns_status" == "SERVFAIL" ]]; then
            provider_fail "Local DNS cannot resolve $hostname ($system_dns_detail); Cloudflare 1.1.1.1 says: $public_dns_detail. This is the known DNS/VPN/filter failure and auto mode will try the next provider."
        else
            provider_fail "DNS validation failed for $hostname ($system_dns_detail); Cloudflare 1.1.1.1 says: $public_dns_detail."
        fi
        return 1
    fi
    provider_probe_urls "$public_url" || return 1
    provider_succeed
}

provider_stop() {
    provider_stop_managed_pid "cloudflared tunnel" "Cloudflare Tunnel" || return 1
    # Stop an imported legacy process even if no provider start occurred.
    if [[ -f "$GEOLENS_RUNTIME_DIR/tunnel.pid" ]]; then
        local legacy_pid=""
        legacy_pid="$(tr -cd '0-9' < "$GEOLENS_RUNTIME_DIR/tunnel.pid")"
        if provider_pid_matches "$legacy_pid" "cloudflared tunnel"; then
            provider_terminate_pid "$legacy_pid" "Legacy Cloudflare Tunnel" || return 1
        fi
        rm -f "$GEOLENS_RUNTIME_DIR/tunnel.pid" "$GEOLENS_RUNTIME_DIR/tunnel-url" \
            "$GEOLENS_RUNTIME_DIR/tunnel-management-url"
    fi
}

provider_logs() {
    provider_tail_file "$(cloudflare_log_file)"
    provider_tail_file "$(cloudflare_console_log)"
    # Legacy logs remain useful until the first explicit stop.
    provider_tail_file "$GEOLENS_RUNTIME_DIR/cloudflared.log"
    provider_tail_file "$GEOLENS_RUNTIME_DIR/cloudflared-console.log"
}
