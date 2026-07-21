#!/usr/bin/env bash

# Quick Tunnel URL detection shared by dev.sh and its unit tests. This file is
# intentionally safe to source: it does not change the caller's shell options.

tunnel_url_is_valid() {
    local url="${1:-}"
    [[ "$url" =~ ^https://[a-z0-9]([a-z0-9-]*[a-z0-9])?\.trycloudflare\.com$ ]]
}

tunnel_url_normalize() {
    local candidate="${1:-}"

    candidate="$(printf '%s' "$candidate" | tr '[:upper:]' '[:lower:]')"
    candidate="${candidate%/}"
    if [[ "$candidate" != https://* ]]; then
        candidate="https://$candidate"
    fi

    if tunnel_url_is_valid "$candidate"; then
        printf '%s\n' "$candidate"
        return 0
    fi
    return 1
}

tunnel_url_from_management_response() {
    local response="${1:-}"
    local hostname=""

    # /quicktunnel returns {"hostname":"<name>.trycloudflare.com"}. Keep
    # parsing narrow so unrelated URLs in an error response are never accepted.
    hostname="$(printf '%s' "$response" \
        | tr -d '\r\n' \
        | sed -nE 's/.*"hostname"[[:space:]]*:[[:space:]]*"([^"]+)".*/\1/p')"
    [[ -n "$hostname" ]] || return 1
    tunnel_url_normalize "$hostname"
}

tunnel_url_from_logs() {
    local file=""
    local candidate=""
    local normalized=""

    for file in "$@"; do
        [[ -r "$file" ]] || continue
        while IFS= read -r candidate; do
            normalized="$(tunnel_url_normalize "$candidate" || true)"
            if [[ -n "$normalized" ]]; then
                printf '%s\n' "$normalized"
                return 0
            fi
        done < <(LC_ALL=C grep -Eo \
            'https://[^[:space:]"<>|,]+' "$file" 2>/dev/null || true)

        # Some structured log variants expose the hostname as a JSON field
        # without including an https:// URL in the human-readable message.
        while IFS= read -r candidate; do
            normalized="$(tunnel_url_normalize "$candidate" || true)"
            if [[ -n "$normalized" ]]; then
                printf '%s\n' "$normalized"
                return 0
            fi
        done < <(sed -nE \
            's/.*"hostname"[[:space:]]*:[[:space:]]*"([^"]+)".*/\1/p' \
            "$file" 2>/dev/null || true)
    done
    return 1
}

detect_tunnel_url() {
    local management_base_url="${1:-}"
    local curl_bin="${TUNNEL_URL_CURL_BIN:-curl}"
    local response=""
    local url=""

    if [[ $# -gt 0 ]]; then
        shift
    fi

    if [[ -n "$management_base_url" ]]; then
        response="$("$curl_bin" -fsS --connect-timeout 1 --max-time 1 \
            "${management_base_url%/}/quicktunnel" 2>/dev/null || true)"
        url="$(tunnel_url_from_management_response "$response" || true)"
        if [[ -n "$url" ]]; then
            printf 'management\t%s\n' "$url"
            return 0
        fi
    fi

    url="$(tunnel_url_from_logs "$@" || true)"
    if [[ -n "$url" ]]; then
        printf 'log\t%s\n' "$url"
        return 0
    fi
    return 1
}

if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    if [[ $# -lt 1 ]]; then
        printf 'Usage: %s MANAGEMENT_BASE_URL [LOG_FILE ...]\n' "$0" >&2
        exit 2
    fi

    detection="$(detect_tunnel_url "$@" || true)"
    if [[ -z "$detection" ]]; then
        printf 'No valid Cloudflare Quick Tunnel URL was detected.\n' >&2
        exit 1
    fi
    printf '%s\n' "${detection#*$'\t'}"
fi
