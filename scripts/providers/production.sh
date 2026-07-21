#!/usr/bin/env bash

PROVIDER_NAME="ProductionProvider"
PROVIDER_PRIORITY=1000
PROVIDER_AUTO_ENABLED=0
PROVIDER_REQUIRES_LOCAL_BACKEND=0

production_backend_url() {
    printf '%s\n' "${GEOLENS_PRODUCTION_URL:-https://api.geolens.ai}"
}

provider_preflight() {
    local url=""
    provider_clear_result
    url="$(production_backend_url)"
    if ! provider_https_url_is_valid "$url"; then
        provider_fail "Production URL must be an absolute HTTPS URL; got $url."
        return 1
    fi
    provider_set_field dns-status "PENDING"
    provider_pass_message "Production target: $url"
}

provider_start() {
    local url=""
    url="$(production_backend_url)"
    provider_set_urls "$url"
    provider_record_command "no exposure process; use configured production backend $url"
    provider_set_field process-status "NOT APPLICABLE (remote production service)"
}

provider_validate() {
    local url=""
    local hostname=""
    url="$(provider_get_field backend-url)"
    if ! provider_https_url_is_valid "$url"; then
        provider_fail "Production backend URL is missing or invalid: ${url:-<empty>}."
        return 1
    fi
    hostname="$(provider_url_hostname "$url")"
    if ! provider_probe_dns "$hostname"; then
        provider_fail "Production DNS validation failed for $hostname: $(provider_get_field dns-status)."
        return 1
    fi
    provider_probe_urls "$url" || return 1
    provider_succeed
}

provider_stop() {
    provider_set_field process-status "NOT APPLICABLE (ProductionProvider owns no process)"
}

provider_logs() {
    printf '[INFO] [production] ProductionProvider has no local process log.\n'
}
