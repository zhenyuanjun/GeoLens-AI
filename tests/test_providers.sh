#!/usr/bin/env bash

set -Eeuo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TEST_TEMP_DIR="$(mktemp -d "${TMPDIR:-/tmp}/geolens-provider-tests.XXXXXX")"
trap 'rm -rf "$TEST_TEMP_DIR"' EXIT

TEST_COUNT=0
FAILURE_COUNT=0

assert_equal() {
    local name="$1"
    local expected="$2"
    local actual="$3"
    TEST_COUNT=$((TEST_COUNT + 1))
    if [[ "$actual" == "$expected" ]]; then
        printf '[PASS] %s\n' "$name"
    else
        printf '[FAIL] %s\n  expected: %s\n  actual:   %s\n' \
            "$name" "$expected" "$actual" >&2
        FAILURE_COUNT=$((FAILURE_COUNT + 1))
    fi
}

assert_success() {
    local name="$1"
    shift
    TEST_COUNT=$((TEST_COUNT + 1))
    if "$@" >/dev/null 2>&1; then
        printf '[PASS] %s\n' "$name"
    else
        printf '[FAIL] %s\n' "$name" >&2
        FAILURE_COUNT=$((FAILURE_COUNT + 1))
    fi
}

export GEOLENS_ROOT_DIR="$ROOT_DIR"
export GEOLENS_RUNTIME_DIR="$TEST_TEMP_DIR/runtime"
export GEOLENS_PROVIDER_ID="unit"
export GEOLENS_BACKEND_PORT=8010
export GEOLENS_LOCAL_BASE_URL="http://127.0.0.1:8010"

# shellcheck source=../scripts/providers/common.sh
source "$ROOT_DIR/scripts/providers/common.sh"

assert_equal \
    'HTTPS hostname parsing strips path and port' \
    'example.ngrok.app' \
    "$(provider_url_hostname 'https://example.ngrok.app:443/health')"
assert_success \
    'generic HTTPS provider URLs are accepted' \
    provider_https_url_is_valid 'https://development.example'
assert_success \
    'GeoLens health identity is recognized' \
    provider_health_body_is_valid '{"status":"ok","service":"geolens-api"}'

# shellcheck source=../scripts/providers/ngrok.sh
source "$ROOT_DIR/scripts/providers/ngrok.sh"
assert_equal \
    'ngrok agent API parser extracts the HTTPS public URL' \
    'https://abc123.ngrok.app' \
    "$(ngrok_url_from_api_response '{"tunnels":[{"public_url":"https://abc123.ngrok.app","proto":"https"}]}')"

# shellcheck source=../scripts/providers/lan.sh
source "$ROOT_DIR/scripts/providers/lan.sh"
assert_success '10/8 is recognized as private LAN' lan_ipv4_is_private '10.2.3.4'
assert_success '172.16/12 is recognized as private LAN' lan_ipv4_is_private '172.31.5.6'
assert_success '192.168/16 is recognized as private LAN' lan_ipv4_is_private '192.168.1.10'

assert_equal \
    'LANProvider publishes the first auto priority' \
    $'10\tlan\t1\t1\tLANProvider' \
    "$(GEOLENS_RUNTIME_DIR="$TEST_TEMP_DIR/describe" "$ROOT_DIR/scripts/provider-runner.sh" lan describe)"
assert_equal \
    'ProductionProvider is excluded from auto mode' \
    $'1000\tproduction\t0\t0\tProductionProvider' \
    "$(GEOLENS_RUNTIME_DIR="$TEST_TEMP_DIR/describe" "$ROOT_DIR/scripts/provider-runner.sh" production describe)"

printf '\nProvider abstraction tests: %d run, %d failed.\n' "$TEST_COUNT" "$FAILURE_COUNT"
[[ "$FAILURE_COUNT" -eq 0 ]]
