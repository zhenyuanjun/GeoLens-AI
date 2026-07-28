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

FAKE_BIN_DIR="$TEST_TEMP_DIR/fake-bin"
mkdir -p "$FAKE_BIN_DIR"
cat > "$FAKE_BIN_DIR/ifconfig" <<'FAKE_IFCONFIG'
#!/usr/bin/env bash
cat <<'IFCONFIG_OUTPUT'
en0: flags=8863<UP,BROADCAST,SMART,RUNNING,SIMPLEX,MULTICAST> mtu 1500
	inet 100.110.76.83 netmask 0xfffffc00 broadcast 100.110.79.255
	status: active
bridge0: flags=8863<UP,BROADCAST,SMART,RUNNING,SIMPLEX,MULTICAST> mtu 1500
	inet 192.168.64.1 netmask 0xffffff00 broadcast 192.168.64.255
	status: active
en1: flags=8863<UP,BROADCAST,SMART,RUNNING,SIMPLEX,MULTICAST> mtu 1500
	inet 10.0.0.8 netmask 0xffffff00 broadcast 10.0.0.255
	status: inactive
IFCONFIG_OUTPUT
FAKE_IFCONFIG
chmod +x "$FAKE_BIN_DIR/ifconfig"
assert_equal \
    'LAN detection scans all active interfaces for RFC1918 IPv4 candidates' \
    '192.168.64.1' \
    "$(PATH="$FAKE_BIN_DIR:$PATH" GEOLENS_LAN_IP= GEOLENS_LAN_INTERFACE= lan_detect_address)"
assert_equal \
    'GEOLENS_LAN_IP overrides automatic LAN detection' \
    '10.2.3.4' \
    "$(PATH="$FAKE_BIN_DIR:$PATH" GEOLENS_LAN_IP=10.2.3.4 lan_detect_address)"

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
