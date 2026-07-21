#!/usr/bin/env bash

set -Eeuo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck source=../scripts/tunnel-url.sh
source "$ROOT_DIR/scripts/tunnel-url.sh"

TEST_COUNT=0
FAILURE_COUNT=0
FAKE_CURL_RESPONSE=""
FAKE_CURL_STATUS=0

curl() {
    printf '%s' "$FAKE_CURL_RESPONSE"
    return "$FAKE_CURL_STATUS"
}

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

assert_failure() {
    local name="$1"
    shift
    TEST_COUNT=$((TEST_COUNT + 1))
    if "$@" >/dev/null 2>&1; then
        printf '[FAIL] %s\n  expected command to fail\n' "$name" >&2
        FAILURE_COUNT=$((FAILURE_COUNT + 1))
    else
        printf '[PASS] %s\n' "$name"
    fi
}

TEST_TEMP_DIR="$(mktemp -d "${TMPDIR:-/tmp}/geolens-tunnel-url-tests.XXXXXX")"
trap 'rm -rf "$TEST_TEMP_DIR"' EXIT

LEGACY_LOG="$TEST_TEMP_DIR/legacy.log"
STRUCTURED_LOG="$TEST_TEMP_DIR/structured.log"
STRUCTURED_HOSTNAME_LOG="$TEST_TEMP_DIR/structured-hostname.log"
INVALID_LOG="$TEST_TEMP_DIR/invalid.log"

printf '%s\n' \
    'INF | https://legacy-plain-output.trycloudflare.com |' > "$LEGACY_LOG"
printf '%s\n' \
    '{"level":"info","event":"quick_tunnel","url":"https://current-json-output.trycloudflare.com"}' \
    > "$STRUCTURED_LOG"
printf '%s\n' \
    '{"level":"info","event":"quick_tunnel","hostname":"hostname-field-output.trycloudflare.com"}' \
    > "$STRUCTURED_HOSTNAME_LOG"
printf '%s\n' \
    'https://trycloudflare.com https://bad_name.trycloudflare.com https://evil.trycloudflare.com.example.test' \
    > "$INVALID_LOG"

assert_equal \
    'management response parser accepts a hostname' \
    'https://api-primary-result.trycloudflare.com' \
    "$(tunnel_url_from_management_response '{"hostname":"api-primary-result.trycloudflare.com"}')"

assert_equal \
    'management response parser normalizes case and a trailing slash' \
    'https://normalized-host.trycloudflare.com' \
    "$(tunnel_url_from_management_response '{ "hostname": "HTTPS://Normalized-Host.TryCloudflare.Com/" }')"

assert_failure \
    'management response parser rejects an empty hostname' \
    tunnel_url_from_management_response '{"hostname":""}'

assert_equal \
    'legacy plain-text logging is supported' \
    'https://legacy-plain-output.trycloudflare.com' \
    "$(tunnel_url_from_logs "$LEGACY_LOG")"

assert_equal \
    'current structured logging is supported' \
    'https://current-json-output.trycloudflare.com' \
    "$(tunnel_url_from_logs "$STRUCTURED_LOG")"

assert_equal \
    'structured hostname fields without a URL scheme are supported' \
    'https://hostname-field-output.trycloudflare.com' \
    "$(tunnel_url_from_logs "$STRUCTURED_HOSTNAME_LOG")"

assert_failure \
    'lookalike and malformed domains are rejected' \
    tunnel_url_from_logs "$INVALID_LOG"

FAKE_CURL_RESPONSE='{"hostname":"api-wins-over-log.trycloudflare.com"}'
FAKE_CURL_STATUS=0
assert_equal \
    'management API is preferred over logs' \
    $'management\thttps://api-wins-over-log.trycloudflare.com' \
    "$(TUNNEL_URL_CURL_BIN=curl detect_tunnel_url 'http://127.0.0.1:54321' "$LEGACY_LOG")"

FAKE_CURL_RESPONSE='{"hostname":""}'
assert_equal \
    'logs are used when the management API has no hostname' \
    $'log\thttps://legacy-plain-output.trycloudflare.com' \
    "$(TUNNEL_URL_CURL_BIN=curl detect_tunnel_url 'http://127.0.0.1:54321' "$LEGACY_LOG")"

FAKE_CURL_RESPONSE='management endpoint unavailable'
FAKE_CURL_STATUS=7
assert_failure \
    'detection fails when neither source has a valid URL' \
    detect_tunnel_url 'http://127.0.0.1:54321' "$INVALID_LOG"

printf '\nTunnel URL helper tests: %d run, %d failed.\n' "$TEST_COUNT" "$FAILURE_COUNT"
[[ "$FAILURE_COUNT" -eq 0 ]]
