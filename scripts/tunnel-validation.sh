#!/usr/bin/env bash

# Network probes shared by dev.sh, doctor, and unit tests. This file is safe to
# source and deliberately keeps probe results in named globals for Bash 3.2.

DNS_PROBE_OK=0
DNS_PROBE_STATUS=""
DNS_PROBE_ADDRESSES=""
DNS_PROBE_SERVER=""
DNS_PROBE_DETAIL=""
DNS_PROBE_RAW=""

tunnel_parse_dns_output() {
    local output="${1:-}"
    local command_status="${2:-0}"

    DNS_PROBE_OK=0
    DNS_PROBE_RAW="$output"
    DNS_PROBE_STATUS="$(printf '%s\n' "$output" \
        | sed -nE 's/^.*status: ([A-Z]+),.*$/\1/p' \
        | head -n 1)"
    DNS_PROBE_ADDRESSES="$(printf '%s\n' "$output" \
        | awk '$4 == "A" && $5 ~ /^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+$/ { print $5 }' \
        | paste -sd, -)"
    DNS_PROBE_SERVER="$(printf '%s\n' "$output" \
        | sed -nE 's/^;; SERVER: ([^#]+#[0-9]+).*$/\1/p' \
        | head -n 1)"

    if [[ "$command_status" -ne 0 ]]; then
        DNS_PROBE_STATUS="COMMAND_ERROR"
        DNS_PROBE_DETAIL="$(printf '%s' "$output" | tr '\r\n' ' ' | sed 's/[[:space:]]*$//')"
    elif [[ "$DNS_PROBE_STATUS" == "NOERROR" && -n "$DNS_PROBE_ADDRESSES" ]]; then
        DNS_PROBE_OK=1
        DNS_PROBE_DETAIL="status=NOERROR addresses=$DNS_PROBE_ADDRESSES server=${DNS_PROBE_SERVER:-unknown}"
    elif [[ -n "$DNS_PROBE_STATUS" ]]; then
        DNS_PROBE_DETAIL="status=$DNS_PROBE_STATUS addresses=<none> server=${DNS_PROBE_SERVER:-unknown}"
    else
        DNS_PROBE_STATUS="UNPARSEABLE"
        DNS_PROBE_DETAIL="dig returned no parseable DNS status: $(printf '%s' "$output" | tr '\r\n' ' ' | sed 's/[[:space:]]*$//')"
    fi
}

tunnel_dns_probe() {
    local hostname="$1"
    local resolver="${2:-}"
    local dig_bin="${TUNNEL_VALIDATION_DIG_BIN:-dig}"
    local output=""
    local command_status=0
    local args=(+time=2 +tries=1)

    if [[ -n "$resolver" ]]; then
        args+=("@$resolver")
    fi

    if output="$("$dig_bin" "${args[@]}" "$hostname" A 2>&1)"; then
        command_status=0
    else
        command_status=$?
    fi
    tunnel_parse_dns_output "$output" "$command_status"
}

HTTP_PROBE_OK=0
HTTP_PROBE_CURL_EXIT=0
HTTP_PROBE_STATUS="000"
HTTP_PROBE_REMOTE_IP=""
HTTP_PROBE_DNS_SECONDS="0"
HTTP_PROBE_CONNECT_SECONDS="0"
HTTP_PROBE_TLS_SECONDS="0"
HTTP_PROBE_TOTAL_SECONDS="0"
HTTP_PROBE_ERROR=""
HTTP_PROBE_BODY=""

tunnel_http_probe() {
    local url="$1"
    local temp_dir="$2"
    local resolve_hostname="${3:-}"
    local resolve_ip="${4:-}"
    local curl_bin="${TUNNEL_VALIDATION_CURL_BIN:-curl}"
    local body_file=""
    local error_file=""
    local metadata=""
    local curl_status=0
    local HTTP_PROBE_ERROR_FROM_WRITE_OUT=""
    local curl_args=(
        --silent
        --show-error
        --connect-timeout 5
        --max-time 8
    )

    HTTP_PROBE_OK=0
    HTTP_PROBE_CURL_EXIT=0
    HTTP_PROBE_STATUS="000"
    HTTP_PROBE_REMOTE_IP=""
    HTTP_PROBE_DNS_SECONDS="0"
    HTTP_PROBE_CONNECT_SECONDS="0"
    HTTP_PROBE_TLS_SECONDS="0"
    HTTP_PROBE_TOTAL_SECONDS="0"
    HTTP_PROBE_ERROR=""
    HTTP_PROBE_BODY=""

    body_file="$(mktemp "${temp_dir%/}/tunnel-http-body.XXXXXX")"
    error_file="$(mktemp "${temp_dir%/}/tunnel-http-error.XXXXXX")"
    if [[ -n "$resolve_hostname" && -n "$resolve_ip" ]]; then
        curl_args+=(--resolve "$resolve_hostname:443:$resolve_ip")
    fi

    if metadata="$("$curl_bin" "${curl_args[@]}" \
        --output "$body_file" \
        --write-out $'%{http_code}\t%{remote_ip}\t%{time_namelookup}\t%{time_connect}\t%{time_appconnect}\t%{time_total}\t%{errormsg}' \
        "$url" 2> "$error_file")"; then
        curl_status=0
    else
        curl_status=$?
    fi

    IFS=$'\t' read -r \
        HTTP_PROBE_STATUS \
        HTTP_PROBE_REMOTE_IP \
        HTTP_PROBE_DNS_SECONDS \
        HTTP_PROBE_CONNECT_SECONDS \
        HTTP_PROBE_TLS_SECONDS \
        HTTP_PROBE_TOTAL_SECONDS \
        HTTP_PROBE_ERROR_FROM_WRITE_OUT <<< "$metadata"

    HTTP_PROBE_CURL_EXIT="$curl_status"
    HTTP_PROBE_STATUS="${HTTP_PROBE_STATUS:-000}"
    HTTP_PROBE_ERROR="$(tr '\r\n' ' ' < "$error_file" | sed 's/[[:space:]]*$//')"
    if [[ -z "$HTTP_PROBE_ERROR" ]]; then
        HTTP_PROBE_ERROR="${HTTP_PROBE_ERROR_FROM_WRITE_OUT:-}"
    fi
    HTTP_PROBE_BODY="$(head -c 500 "$body_file" 2>/dev/null | tr '\r\n' ' ' | sed 's/[[:space:]]*$//')"

    rm -f "$body_file" "$error_file"
    if [[ "$HTTP_PROBE_CURL_EXIT" -eq 0 && "$HTTP_PROBE_STATUS" == "200" ]]; then
        HTTP_PROBE_OK=1
    fi
}

tunnel_curl_error_kind() {
    local curl_status="${1:-0}"
    local error_text="${2:-}"

    case "$curl_status" in
        0) printf 'http\n' ;;
        6) printf 'dns\n' ;;
        7) printf 'connect\n' ;;
        28) printf 'timeout\n' ;;
        35|51|53|58|59|60|64|66|77|80|82|83|90|91) printf 'tls\n' ;;
        *)
            if [[ "$error_text" == *"SSL"* || "$error_text" == *"TLS"* || "$error_text" == *"certificate"* ]]; then
                printf 'tls\n'
            else
                printf 'network\n'
            fi
            ;;
    esac
}
