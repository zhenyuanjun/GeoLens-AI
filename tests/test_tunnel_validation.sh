#!/usr/bin/env bash

set -Eeuo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck source=../scripts/tunnel-validation.sh
source "$ROOT_DIR/scripts/tunnel-validation.sh"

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

SUCCESS_DNS='; <<>> DiG <<>> example.trycloudflare.com A
;; ->>HEADER<<- opcode: QUERY, status: NOERROR, id: 1
example.trycloudflare.com. 300 IN A 104.16.230.132
example.trycloudflare.com. 300 IN A 104.16.231.132
;; SERVER: 1.1.1.1#53(1.1.1.1)'

NXDOMAIN_DNS='; <<>> DiG <<>> example.trycloudflare.com A
;; ->>HEADER<<- opcode: QUERY, status: NXDOMAIN, id: 2
;; SERVER: 104.222.16.6#53(104.222.16.6)'

tunnel_parse_dns_output "$SUCCESS_DNS" 0
assert_equal 'NOERROR with A records passes' '1' "$DNS_PROBE_OK"
assert_equal 'all A records are retained' '104.16.230.132,104.16.231.132' "$DNS_PROBE_ADDRESSES"
assert_equal 'resolver address is retained' '1.1.1.1#53' "$DNS_PROBE_SERVER"

tunnel_parse_dns_output "$NXDOMAIN_DNS" 0
assert_equal 'NXDOMAIN fails' '0' "$DNS_PROBE_OK"
assert_equal 'NXDOMAIN status is explicit' 'NXDOMAIN' "$DNS_PROBE_STATUS"
assert_equal 'NXDOMAIN resolver is retained' '104.222.16.6#53' "$DNS_PROBE_SERVER"

tunnel_parse_dns_output 'dig: connection timed out' 9
assert_equal 'dig command failure is explicit' 'COMMAND_ERROR' "$DNS_PROBE_STATUS"

assert_equal 'curl DNS errors are classified' 'dns' "$(tunnel_curl_error_kind 6 'Could not resolve host')"
assert_equal 'curl timeouts are classified' 'timeout' "$(tunnel_curl_error_kind 28 'Operation timed out')"
assert_equal 'curl TLS errors are classified' 'tls' "$(tunnel_curl_error_kind 60 'SSL certificate problem')"
assert_equal 'curl connection errors are classified' 'connect' "$(tunnel_curl_error_kind 7 'Failed to connect')"
assert_equal 'HTTP responses are classified' 'http' "$(tunnel_curl_error_kind 0 '')"

printf '\nTunnel validation helper tests: %d run, %d failed.\n' "$TEST_COUNT" "$FAILURE_COUNT"
[[ "$FAILURE_COUNT" -eq 0 ]]
