#!/usr/bin/env bash

set -Eeuo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
RUNTIME_DIR="${GEOLENS_RUNTIME_DIR:-$ROOT_DIR/.dev}"
PROVIDER_ID="${1:-}"
ACTION="${2:-}"

if [[ ! "$PROVIDER_ID" =~ ^[a-z][a-z0-9-]*$ ]]; then
    printf '[FAIL] Invalid or missing provider id: %s\n' "${PROVIDER_ID:-<empty>}" >&2
    exit 2
fi
PROVIDER_MODULE="$ROOT_DIR/scripts/providers/$PROVIDER_ID.sh"
if [[ ! -r "$PROVIDER_MODULE" ]]; then
    printf '[FAIL] Unknown provider: %s (expected %s)\n' "$PROVIDER_ID" "$PROVIDER_MODULE" >&2
    exit 2
fi

export GEOLENS_ROOT_DIR="$ROOT_DIR"
export GEOLENS_RUNTIME_DIR="$RUNTIME_DIR"
export GEOLENS_PROVIDER_ID="$PROVIDER_ID"
export GEOLENS_BACKEND_PORT="${GEOLENS_BACKEND_PORT:-8010}"
export GEOLENS_LOCAL_BASE_URL="${GEOLENS_LOCAL_BASE_URL:-http://127.0.0.1:$GEOLENS_BACKEND_PORT}"

# shellcheck source=providers/common.sh
source "$ROOT_DIR/scripts/providers/common.sh"
# shellcheck disable=SC1090
source "$PROVIDER_MODULE"

for metadata in PROVIDER_NAME PROVIDER_PRIORITY PROVIDER_AUTO_ENABLED PROVIDER_REQUIRES_LOCAL_BACKEND; do
    if [[ -z "${!metadata:-}" ]]; then
        provider_fail "Provider module $PROVIDER_MODULE does not define $metadata."
        exit 2
    fi
done
for method in provider_preflight provider_start provider_validate provider_stop; do
    if ! declare -F "$method" >/dev/null 2>&1; then
        provider_fail "Provider module $PROVIDER_MODULE does not implement $method()."
        exit 2
    fi
done

mkdir -p "$PROVIDER_STATE_DIR"
provider_set_field provider "$PROVIDER_ID"
provider_set_field provider-name "$PROVIDER_NAME"
provider_set_field priority "$PROVIDER_PRIORITY"
provider_set_field requires-local-backend "$PROVIDER_REQUIRES_LOCAL_BACKEND"
if [[ "$ACTION" == "doctor" && -z "$(provider_get_field validation-result)" ]]; then
    provider_clear_result
fi

case "$ACTION" in
    describe)
        printf '%s\t%s\t%s\t%s\t%s\n' \
            "$PROVIDER_PRIORITY" "$PROVIDER_ID" "$PROVIDER_AUTO_ENABLED" \
            "$PROVIDER_REQUIRES_LOCAL_BACKEND" "$PROVIDER_NAME"
        ;;
    preflight)
        provider_preflight
        ;;
    start)
        provider_start
        ;;
    validate|doctor)
        provider_validate
        ;;
    stop)
        provider_stop
        ;;
    logs)
        if declare -F provider_logs >/dev/null 2>&1; then
            provider_logs
        else
            provider_info "No provider-specific logs."
        fi
        ;;
    *)
        printf 'Usage: scripts/provider-runner.sh PROVIDER {describe|preflight|start|validate|doctor|stop|logs}\n' >&2
        exit 2
        ;;
esac
