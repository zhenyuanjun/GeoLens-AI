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

lan_collect_ipv4_candidates() {
    ifconfig 2>/dev/null | awk '
        function emit_interface(    count, i, address_values) {
            if (interface == "" || addresses == "") return
            count = split(addresses, address_values, " ")
            for (i = 1; i <= count; i++) {
                if (address_values[i] != "" && address_values[i] != "127.0.0.1") {
                    print interface "\t" address_values[i] "\t" (status == "" ? "unknown" : status) "\t" flags
                }
            }
        }
        /^[[:alnum:]][[:alnum:]_.-]*:/ {
            emit_interface()
            interface = $1
            sub(/:$/, "", interface)
            flags = $0
            status = ""
            addresses = ""
            next
        }
        $1 == "status:" {
            status = $2
            next
        }
        $1 == "inet" {
            if ($2 != "127.0.0.1") {
                if (addresses != "") addresses = addresses " "
                addresses = addresses $2
            }
            next
        }
        END {
            emit_interface()
        }
    '
}

lan_candidate_is_active() {
    local status="$1"
    local flags="$2"
    if [[ "$status" != "unknown" ]]; then
        [[ "$status" == "active" ]]
        return
    fi
    [[ "$flags" == *UP* && "$flags" == *RUNNING* ]]
}

lan_interface_priority() {
    case "$1" in
        en0) printf '10' ;;
        en1) printf '20' ;;
        en[2-9]|en[1-9][0-9]) printf '30' ;;
        bridge*) printf '40' ;;
        *) printf '90' ;;
    esac
}

lan_active_interface_summary() {
    ifconfig 2>/dev/null | awk '
        /^[[:alnum:]][[:alnum:]_.-]*:/ {
            interface = $1
            sub(/:$/, "", interface)
            flags = $0
            status = ""
            ipv4 = ""
            next
        }
        $1 == "inet" && $2 != "127.0.0.1" {
            if (ipv4 != "") ipv4 = ipv4 ","
            ipv4 = ipv4 $2
            next
        }
        $1 == "status:" {
            status = $2
            if (status == "active" || flags ~ /<[^>]*UP[^>]*RUNNING[^>]*>/) {
                print interface "(status=" status ", ipv4=" (ipv4 == "" ? "none" : ipv4) ")"
            }
        }
    '
}

lan_record_diagnostics() {
    local reason="$1"
    local active_interfaces=""
    local candidates=""

    active_interfaces="$(lan_active_interface_summary | awk 'BEGIN { sep="" } { printf "%s%s", sep, $0; sep="; " } END { print "" }' || true)"
    candidates="$(lan_collect_ipv4_candidates | awk -F '\t' '
        {
            label = $1 "=" $2
            if ($3 != "") label = label " status=" $3
            if ($4 ~ /<[^>]*UP[^>]*RUNNING[^>]*>/) label = label " flags=UP,RUNNING"
            if (result != "") result = result "; "
            result = result label
        }
        END { print result }
    ')"

    provider_set_field lan-active-interfaces "${active_interfaces:-<none>}"
    provider_set_field lan-candidate-ips "${candidates:-<none>}"
    provider_set_field lan-selection-reason "$reason"
}

lan_print_diagnostics() {
    provider_warn "Active network interfaces: $(provider_get_field lan-active-interfaces)"
    provider_warn "Detected candidate IPv4 addresses: $(provider_get_field lan-candidate-ips)"
    provider_warn "LAN selection reason: $(provider_get_field lan-selection-reason)"
}

lan_detect_address() {
    local configured="${GEOLENS_LAN_IP:-}"
    local interface="${GEOLENS_LAN_INTERFACE:-}"
    local route_output=""
    local candidate=""
    local candidates=""
    local sorted_candidates=""
    local reason=""
    local selected_interface=""
    local selected_address=""

    if [[ -n "$configured" ]]; then
        provider_set_field lan-interface "GEOLENS_LAN_IP"
        provider_set_field lan-selection-reason "GEOLENS_LAN_IP is set; automatic detection skipped."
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
            provider_set_field lan-selection-reason "Selected private IPv4 from preferred/default interface $interface."
            printf '%s\n' "$candidate"
            return 0
        elif [[ -n "$candidate" ]]; then
            reason="preferred/default interface $interface has non-RFC1918 IPv4 $candidate"
        else
            reason="preferred/default interface $interface has no IPv4 address"
        fi
    fi

    candidates="$(lan_collect_ipv4_candidates || true)"
    sorted_candidates="$(printf '%s\n' "$candidates" | while IFS=$'\t' read -r interface candidate status flags; do
        [[ -n "$interface" && -n "$candidate" ]] || continue
        lan_ipv4_is_private "$candidate" || continue
        lan_candidate_is_active "$status" "$flags" || continue
        printf '%s\t%s\t%s\n' "$(lan_interface_priority "$interface")" "$interface" "$candidate"
    done | sort -n -k1,1)"

    if [[ -n "$sorted_candidates" ]]; then
        selected_interface="$(printf '%s\n' "$sorted_candidates" | awk -F '\t' 'NR == 1 { print $2 }')"
        selected_address="$(printf '%s\n' "$sorted_candidates" | awk -F '\t' 'NR == 1 { print $3 }')"
        provider_set_field lan-interface "$selected_interface"
        provider_set_field lan-selection-reason "Selected active RFC1918 IPv4 $selected_address on $selected_interface."
        printf '%s\n' "$selected_address"
        return 0
    fi

    if [[ -z "$candidates" ]]; then
        reason="ifconfig did not report any non-loopback IPv4 addresses"
    elif [[ -n "$reason" ]]; then
        reason="$reason; no active RFC1918 IPv4 candidate was available on any interface"
    else
        reason="no active RFC1918 IPv4 candidate was available on any interface"
    fi
    lan_record_diagnostics "$reason"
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
        lan_record_diagnostics "$(provider_get_field lan-selection-reason)"
        lan_print_diagnostics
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
