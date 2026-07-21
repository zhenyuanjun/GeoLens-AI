#!/usr/bin/env bash

# Shared contract for GeoLens development exposure providers.
#
# A provider module only needs to define metadata and these four functions:
#   provider_preflight  - verify provider-specific prerequisites
#   provider_start      - start/reuse exposure and publish its URLs
#   provider_validate   - validate process/DNS plus /health and /docs
#   provider_stop       - stop only processes owned by that provider
#
# Modules publish their result through provider_set_field. The orchestrator and
# doctor intentionally consume the same files so adding a provider does not
# require changes in the app or dev.sh.

if [[ -z "${GEOLENS_ROOT_DIR:-}" || -z "${GEOLENS_RUNTIME_DIR:-}" \
    || -z "${GEOLENS_PROVIDER_ID:-}" ]]; then
    printf '[FAIL] Provider context is incomplete. Use scripts/provider-runner.sh.\n' >&2
    return 1 2>/dev/null || exit 1
fi

PROVIDER_STATE_DIR="$GEOLENS_RUNTIME_DIR/providers/$GEOLENS_PROVIDER_ID"
PROVIDER_VALIDATION_TIMEOUT_SECONDS="${GEOLENS_PROVIDER_VALIDATION_TIMEOUT_SECONDS:-20}"
PROVIDER_URL_DETECTION_TIMEOUT_SECONDS="${GEOLENS_PROVIDER_URL_DETECTION_TIMEOUT_SECONDS:-15}"

# shellcheck source=../tunnel-validation.sh
source "$GEOLENS_ROOT_DIR/scripts/tunnel-validation.sh"

provider_info() {
    printf '[INFO] [%s] %s\n' "$GEOLENS_PROVIDER_ID" "$*"
}

provider_pass_message() {
    printf '[PASS] [%s] %s\n' "$GEOLENS_PROVIDER_ID" "$*"
}

provider_warn() {
    printf '[WARN] [%s] %s\n' "$GEOLENS_PROVIDER_ID" "$*" >&2
}

provider_field_path() {
    local field="$1"
    if [[ ! "$field" =~ ^[a-z][a-z0-9-]*$ ]]; then
        printf '[FAIL] Invalid provider state field: %s\n' "$field" >&2
        return 1
    fi
    printf '%s/%s\n' "$PROVIDER_STATE_DIR" "$field"
}

provider_set_field() {
    local field="$1"
    local value="${2:-}"
    local path=""
    mkdir -p "$PROVIDER_STATE_DIR"
    path="$(provider_field_path "$field")"
    printf '%s\n' "$value" > "$path"
}

provider_get_field() {
    local field="$1"
    local path=""
    path="$(provider_field_path "$field")"
    if [[ -f "$path" ]]; then
        sed -n '1p' "$path"
    fi
}

provider_clear_result() {
    mkdir -p "$PROVIDER_STATE_DIR"
    provider_set_field validation-result "PENDING"
    provider_set_field failure-reason ""
    provider_set_field backend-status "NOT CHECKED"
    provider_set_field health-status "NOT CHECKED"
    provider_set_field docs-status "NOT CHECKED"
    provider_set_field dns-status "NOT APPLICABLE"
}

provider_fail() {
    local reason="$1"
    provider_set_field validation-result "FAIL"
    provider_set_field failure-reason "$reason"
    printf '[FAIL] [%s] %s\n' "$GEOLENS_PROVIDER_ID" "$reason" >&2
    return 1
}

provider_succeed() {
    provider_set_field validation-result "PASS"
    provider_set_field failure-reason ""
    provider_pass_message "Validation passed."
}

provider_set_urls() {
    local backend_url="${1%/}"
    provider_set_field backend-url "$backend_url"
    provider_set_field health-url "$backend_url/health"
    provider_set_field docs-url "$backend_url/docs"
}

provider_url_hostname() {
    local url="$1"
    local authority="${url#*://}"
    authority="${authority%%/*}"
    authority="${authority##*@}"
    printf '%s\n' "${authority%%:*}"
}

provider_https_url_is_valid() {
    local url="${1:-}"
    local hostname=""
    [[ "$url" == https://* ]] || return 1
    [[ "$url" != *[[:space:]]* ]] || return 1
    hostname="$(provider_url_hostname "$url")"
    [[ -n "$hostname" && "$hostname" == *.* ]]
}

provider_health_body_is_valid() {
    local body="$1"
    printf '%s' "$body" | grep -Eq '"status"[[:space:]]*:[[:space:]]*"ok"' \
        && printf '%s' "$body" | grep -Eq '"service"[[:space:]]*:[[:space:]]*"geolens-api"'
}

provider_probe_urls() {
    local backend_url="${1%/}"
    local health_url="$backend_url/health"
    local docs_url="$backend_url/docs"
    local health_detail=""
    local docs_detail=""

    provider_set_urls "$backend_url"
    provider_info "Health command: curl --silent --show-error --connect-timeout 5 --max-time 8 $health_url"
    tunnel_http_probe "$health_url" "$GEOLENS_RUNTIME_DIR"
    if [[ "$HTTP_PROBE_OK" -eq 1 ]] && provider_health_body_is_valid "$HTTP_PROBE_BODY"; then
        health_detail="PASS (HTTP $HTTP_PROBE_STATUS, remote=${HTTP_PROBE_REMOTE_IP:-local})"
        provider_set_field health-status "$health_detail"
    else
        health_detail="FAIL (HTTP $HTTP_PROBE_STATUS, curl=$HTTP_PROBE_CURL_EXIT, ${HTTP_PROBE_ERROR:-unexpected payload: ${HTTP_PROBE_BODY:-<empty>}})"
        provider_set_field health-status "$health_detail"
        provider_set_field docs-status "NOT CHECKED (/health failed first)"
        provider_set_field backend-status "FAIL"
        provider_fail "$health_url failed: $health_detail"
        return 1
    fi

    provider_info "Docs command: curl --silent --show-error --connect-timeout 5 --max-time 8 $docs_url"
    tunnel_http_probe "$docs_url" "$GEOLENS_RUNTIME_DIR"
    if [[ "$HTTP_PROBE_OK" -eq 1 ]]; then
        docs_detail="PASS (HTTP $HTTP_PROBE_STATUS, remote=${HTTP_PROBE_REMOTE_IP:-local})"
        provider_set_field docs-status "$docs_detail"
    else
        docs_detail="FAIL (HTTP $HTTP_PROBE_STATUS, curl=$HTTP_PROBE_CURL_EXIT, ${HTTP_PROBE_ERROR:-${HTTP_PROBE_BODY:-no response detail}})"
        provider_set_field docs-status "$docs_detail"
        provider_set_field backend-status "FAIL"
        provider_fail "$docs_url failed: $docs_detail"
        return 1
    fi

    provider_set_field backend-status "PASS ($backend_url)"
    return 0
}

provider_probe_dns() {
    local hostname="$1"
    local resolver="${2:-}"
    local label="system resolver"

    if ! command -v dig >/dev/null 2>&1; then
        provider_set_field dns-status "NOT CHECKED (dig is unavailable)"
        return 2
    fi
    if [[ -n "$resolver" ]]; then
        label="$resolver"
    fi
    tunnel_dns_probe "$hostname" "$resolver"
    provider_set_field dns-status "$label: $DNS_PROBE_DETAIL"
    [[ "$DNS_PROBE_OK" -eq 1 ]]
}

provider_require_tool() {
    local tool="$1"
    local install_hint="${2:-Install it and retry.}"
    if command -v "$tool" >/dev/null 2>&1; then
        provider_pass_message "$tool found: $(command -v "$tool")"
        return 0
    fi
    provider_fail "$tool is not installed or not on PATH. $install_hint"
}

provider_pid_is_running() {
    local pid="${1:-}"
    [[ "$pid" =~ ^[0-9]+$ ]] && kill -0 "$pid" 2>/dev/null
}

provider_pid_matches() {
    local pid="${1:-}"
    local marker="$2"
    local command_line=""
    provider_pid_is_running "$pid" || return 1
    command_line="$(ps -p "$pid" -o command= 2>/dev/null || true)"
    [[ "$command_line" == *"$marker"* ]]
}

provider_terminate_pid() {
    local pid="${1:-}"
    local label="$2"
    local attempts=0
    provider_pid_is_running "$pid" || return 0
    kill -TERM "$pid" 2>/dev/null || true
    while provider_pid_is_running "$pid" && [[ "$attempts" -lt 12 ]]; do
        sleep 0.25
        attempts=$((attempts + 1))
    done
    if provider_pid_is_running "$pid"; then
        kill -TERM "$pid" 2>/dev/null || true
        sleep 0.25
    fi
    if provider_pid_is_running "$pid"; then
        provider_warn "$label PID $pid ignored TERM; sending KILL."
        kill -KILL "$pid" 2>/dev/null || true
    fi
    wait "$pid" 2>/dev/null || true
    ! provider_pid_is_running "$pid"
}

provider_stop_managed_pid() {
    local marker="$1"
    local label="$2"
    local pid=""
    pid="$(provider_get_field pid)"
    if ! provider_pid_is_running "$pid"; then
        provider_set_field pid ""
        return 0
    fi
    if ! provider_pid_matches "$pid" "$marker"; then
        provider_warn "$label PID $pid no longer matches '$marker'; leaving it untouched."
        provider_set_field pid ""
        return 0
    fi
    if provider_terminate_pid "$pid" "$label"; then
        provider_set_field pid ""
        provider_pass_message "$label stopped."
        return 0
    fi
    provider_fail "$label PID $pid could not be stopped."
}

provider_choose_loopback_port() {
    python3 -c 'import socket
s = socket.socket()
s.bind(("127.0.0.1", 0))
print(s.getsockname()[1])
s.close()'
}

provider_format_command() {
    local item=""
    local formatted=""
    for item in "$@"; do
        printf -v item '%q' "$item"
        if [[ -n "$formatted" ]]; then
            formatted="$formatted $item"
        else
            formatted="$item"
        fi
    done
    printf '%s\n' "$formatted"
}

provider_record_command() {
    local command_text="$1"
    provider_set_field command "$command_text"
    provider_info "Exact provider command: $command_text"
}

provider_tail_file() {
    local file="$1"
    local lines="${2:-30}"
    if [[ -s "$file" ]]; then
        printf '\n==> %s <==\n' "$file"
        tail -n "$lines" "$file" || true
    fi
}
