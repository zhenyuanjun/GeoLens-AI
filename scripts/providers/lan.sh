#!/usr/bin/env bash

PROVIDER_NAME="LANProvider"
PROVIDER_PRIORITY=10
PROVIDER_AUTO_ENABLED=1
PROVIDER_REQUIRES_LOCAL_BACKEND=1

lan_ipv4_is_private() {
    local address="$1"
    case "$address" in
        10.*|192.168.*) return 0 ;;
        172.*)
            local second="${address#172.}"
            second="${second%%.*}"
            [[ "$second" =~ ^[0-9]+$ && "$second" -ge 16 && "$second" -le 31 ]]
            ;;
        *) return 1 ;;
    esac
}

lan_detect_address() {
    local configured="${GEOLENS_LAN_IP:-}"
    local interface="${GEOLENS_LAN_INTERFACE:-}"
    local route_output=""
    local candidate=""
    local record=""

    if [[ -n "$configured" ]]; then
        printf '%s\n' "$configured"
        return 0
    fi

    if [[ -z "$interface" ]] && command -v route >/dev/null 2>&1; then
        route_output="$(route -n get default 2>/dev/null || true)"
        interface="$(printf '%s\n' "$route_output" | awk '/interface:/ { print $2; exit }')"
    fi
    if [[ -n "$interface" ]] && command -v ipconfig >/dev/null 2>&1; then
        candidate="$(ipconfig getifaddr "$interface" 2>/dev/null || true)"
        if lan_ipv4_is_private "$candidate"; then
            provider_set_field lan-interface "$interface"
            printf '%s\n' "$candidate"
            return 0
        fi
    fi

    while IFS=$'\t' read -r interface candidate; do
        if lan_ipv4_is_private "$candidate"; then
            provider_set_field lan-interface "$interface"
            printf '%s\n' "$candidate"
            return 0
        fi
    done <<EOF
$(ifconfig 2>/dev/null | awk '
    function emit() {
        if (address != "" && status == "active") print interface "\t" address
    }
    /^[[:alnum:]][[:alnum:]_.-]*:/ {
        emit()
        interface = $1
        sub(/:$/, "", interface)
        address = ""
        status = ""
    }
    $1 == "inet" && $2 != "127.0.0.1" { address = $2 }
    $1 == "status:" { status = $2 }
    END { emit() }
')
EOF
    return 1
}

lan_same_network_signal() {
    local mac_ip="$1"
    local phone_ip="${GEOLENS_IPHONE_IP:-}"
    local mac_prefix=""
    local phone_prefix=""

    if [[ "${GEOLENS_DISABLE_LAN:-0}" == "1" ]]; then
        provider_fail "LAN was disabled with GEOLENS_DISABLE_LAN=1."
        return 1
    fi
    if [[ "${GEOLENS_LAN_CONFIRMED:-0}" == "1" ]]; then
        provider_set_field lan-signal "GEOLENS_LAN_CONFIRMED=1"
        return 0
    fi
    if [[ -n "$phone_ip" ]]; then
        if ! lan_ipv4_is_private "$phone_ip"; then
            provider_fail "GEOLENS_IPHONE_IP=$phone_ip is not a private IPv4 address."
            return 1
        fi
        # A /24 comparison is intentionally conservative. Developers on a wider
        # subnet can use GEOLENS_LAN_CONFIRMED=1 after confirming reachability.
        mac_prefix="${mac_ip%.*}"
        phone_prefix="${phone_ip%.*}"
        if [[ "$mac_prefix" != "$phone_prefix" ]]; then
            provider_fail "Mac $mac_ip and iPhone $phone_ip are not on the same /24 LAN."
            return 1
        fi
        provider_set_field lan-signal "Mac $mac_ip and iPhone $phone_ip share $mac_prefix.0/24"
        return 0
    fi

    # A private address on the active default interface is the zero-config
    # signal used by auto mode. GEOLENS_IPHONE_IP makes this check strict when
    # a developer has environments with ambiguous Wi-Fi/VPN routing.
    provider_set_field lan-signal "active private Mac address $mac_ip (iPhone assumed on the same Wi-Fi)"
    return 0
}

provider_preflight() {
    local lan_ip=""
    provider_clear_result
    if ! command -v ifconfig >/dev/null 2>&1; then
        provider_fail "ifconfig is unavailable, so LAN addressing cannot be detected."
        return 1
    fi
    lan_ip="$(lan_detect_address || true)"
    if [[ -z "$lan_ip" ]] || ! lan_ipv4_is_private "$lan_ip"; then
        provider_fail "No active private LAN IPv4 address was found. Set GEOLENS_LAN_IP only when automatic interface detection is wrong."
        return 1
    fi
    provider_set_field lan-ip "$lan_ip"
    lan_same_network_signal "$lan_ip" || return 1
    provider_set_field dns-status "NOT APPLICABLE (direct LAN IPv4 address)"
    provider_pass_message "LAN candidate: $lan_ip ($(provider_get_field lan-signal))."
}

provider_start() {
    local lan_ip=""
    lan_ip="$(provider_get_field lan-ip)"
    if [[ -z "$lan_ip" ]]; then
        provider_preflight || return 1
        lan_ip="$(provider_get_field lan-ip)"
    fi
    provider_set_urls "http://$lan_ip:$GEOLENS_BACKEND_PORT"
    provider_record_command "no additional process; backend listens on 0.0.0.0:$GEOLENS_BACKEND_PORT"
    provider_set_field process-status "PASS (no provider process required)"
}

provider_validate() {
    local backend_url=""
    local lan_ip=""
    local no_proxy_hosts=""
    backend_url="$(provider_get_field backend-url)"
    if [[ -z "$backend_url" ]]; then
        provider_fail "LAN backend URL is missing; run the provider start action first."
        return 1
    fi
    provider_set_field dns-status "NOT APPLICABLE (direct LAN IPv4 address)"
    lan_ip="$(provider_get_field lan-ip)"
    no_proxy_hosts="$lan_ip,127.0.0.1,localhost${NO_PROXY:+,$NO_PROXY}"
    NO_PROXY="$no_proxy_hosts" no_proxy="$no_proxy_hosts" \
        provider_probe_urls "$backend_url" || return 1
    provider_succeed
}

provider_stop() {
    provider_set_field process-status "STOPPED (LANProvider owns no process)"
}

provider_logs() {
    printf '[INFO] [lan] LANProvider has no separate process log. Backend logs are shown by dev.sh logs.\n'
}
