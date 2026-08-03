#!/usr/bin/env bash

set -Eeuo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
BACKEND_DIR="$ROOT_DIR/backend"
VENV_DIR="$BACKEND_DIR/.venv"
VENV_PYTHON="$VENV_DIR/bin/python"
RUNTIME_DIR="$ROOT_DIR/.dev"
PROVIDER_RUNNER="$ROOT_DIR/scripts/provider-runner.sh"
PROVIDER_DIR="$ROOT_DIR/scripts/providers"
BACKEND_PID_FILE="$RUNTIME_DIR/backend.pid"
BACKEND_LOG="$RUNTIME_DIR/backend.log"
MIGRATION_LOG="$RUNTIME_DIR/migrations.log"
ACTIVE_PROVIDER_FILE="$RUNTIME_DIR/active-provider"
FALLBACK_PATH_FILE="$RUNTIME_DIR/fallback-path"
IOS_CONFIG_FILE="$ROOT_DIR/app-ios/Development.xcconfig"
IOS_CONFIG_EXAMPLE="$ROOT_DIR/app-ios/Development.xcconfig.example"
IOS_SCHEME_FILE="$ROOT_DIR/app-ios/GeoLensAI.xcodeproj/xcshareddata/xcschemes/GeoLensAI.xcscheme"

BACKEND_BIND_HOST="${GEOLENS_BACKEND_HOST:-0.0.0.0}"
BACKEND_PORT="${GEOLENS_BACKEND_PORT:-8010}"
LOCAL_BASE_URL="http://127.0.0.1:$BACKEND_PORT"
BACKEND_START_TIMEOUT_SECONDS="${GEOLENS_START_TIMEOUT_SECONDS:-45}"

export GEOLENS_RUNTIME_DIR="$RUNTIME_DIR"
export GEOLENS_BACKEND_PORT="$BACKEND_PORT"
export GEOLENS_LOCAL_BASE_URL="$LOCAL_BASE_URL"

# shellcheck source=scripts/tunnel-validation.sh
source "$ROOT_DIR/scripts/tunnel-validation.sh"

COMMAND="start"
COMMAND_WAS_SET=0
PROVIDER_REQUEST="auto"
PROVIDER_WAS_SET=0
TEST_URL=""

info() { printf '[INFO] %s\n' "$*"; }
pass() { printf '[PASS] %s\n' "$*"; }
warn() { printf '[WARN] %s\n' "$*" >&2; }
fail() { printf '[FAIL] %s\n' "$*" >&2; }
die() { fail "$*"; exit 1; }

usage() {
    cat <<'USAGE'
Usage: ./dev.sh [command] [--provider PROVIDER]

Providers:
  lan          Direct Mac LAN address (preferred for same-network iPhones)
  cloudflare   Cloudflare Quick Tunnel
  ngrok        ngrok HTTPS endpoint (requires ngrok account/authtoken)
  production   Existing production backend; never starts the local backend
  auto         Try auto-enabled providers in priority order: LAN, Cloudflare, ngrok

Commands:
  start        Start, validate, and configure the selected provider (default)
  restart      Explicitly stop managed processes, then start again
  stop         Stop the backend and every managed provider process
  doctor       Report backend, provider, endpoints, DNS, fallback path, and iOS config
  test [URL]   Test /health, /docs, /openapi.json, and /projects
  logs         Show backend and provider logs
  help         Show this help

Examples:
  ./dev.sh --provider auto
  ./dev.sh --provider lan
  ./dev.sh doctor --provider cloudflare
  ./dev.sh restart --provider ngrok
USAGE
}

while [[ $# -gt 0 ]]; do
    case "$1" in
        start|restart|stop|doctor|test|logs|help)
            if [[ "$COMMAND_WAS_SET" -eq 1 ]]; then
                die "Only one command may be supplied."
            fi
            COMMAND="$1"
            COMMAND_WAS_SET=1
            shift
            ;;
        --provider)
            [[ $# -ge 2 ]] || die "--provider requires a value."
            PROVIDER_REQUEST="$2"
            PROVIDER_WAS_SET=1
            shift 2
            ;;
        --provider=*)
            PROVIDER_REQUEST="${1#*=}"
            PROVIDER_WAS_SET=1
            shift
            ;;
        auto|lan|cloudflare|ngrok|production)
            if [[ "$PROVIDER_WAS_SET" -eq 1 ]]; then
                die "Only one provider may be supplied."
            fi
            PROVIDER_REQUEST="$1"
            PROVIDER_WAS_SET=1
            shift
            ;;
        -h|--help)
            COMMAND="help"
            COMMAND_WAS_SET=1
            shift
            ;;
        http://*|https://*)
            if [[ "$COMMAND" != "test" || -n "$TEST_URL" ]]; then
                die "Unexpected URL argument: $1"
            fi
            TEST_URL="$1"
            shift
            ;;
        *)
            usage >&2
            die "Unknown argument: $1"
            ;;
    esac
done

if [[ ! "$PROVIDER_REQUEST" =~ ^[a-z][a-z0-9-]*$ ]]; then
    die "Invalid provider name: $PROVIDER_REQUEST"
fi

provider_state() {
    local provider="$1"
    local field="$2"
    local path="$RUNTIME_DIR/providers/$provider/$field"
    if [[ -f "$path" ]]; then
        sed -n '1p' "$path"
    fi
    return 0
}

provider_exists() {
    [[ -r "$PROVIDER_DIR/$1.sh" && "$1" != "common" ]]
}

provider_description() {
    "$PROVIDER_RUNNER" "$1" describe
}

provider_requires_local_backend() {
    local description=""
    description="$(provider_description "$1")"
    [[ "$(printf '%s\n' "$description" | awk -F '\t' '{ print $4 }')" == "1" ]]
}

auto_provider_ids() {
    local module=""
    local provider=""
    local description=""
    for module in "$PROVIDER_DIR"/*.sh; do
        provider="$(basename "$module" .sh)"
        [[ "$provider" == "common" ]] && continue
        description="$(provider_description "$provider")"
        if [[ "$(printf '%s\n' "$description" | awk -F '\t' '{ print $3 }')" == "1" ]]; then
            printf '%s\n' "$description"
        fi
    done | sort -n -k1,1 | awk -F '\t' '{ print $2 }'
}

validate_provider_request() {
    if [[ "$PROVIDER_REQUEST" == "auto" ]]; then
        return 0
    fi
    provider_exists "$PROVIDER_REQUEST" \
        || die "Unknown provider '$PROVIDER_REQUEST'. Run ./dev.sh help to list built-in providers."
}

read_env_value() {
    local file="$1"
    local key="$2"
    local line=""
    local value=""
    local first=""
    local last=""
    [[ -f "$file" ]] || return 1
    line="$(grep -E "^[[:space:]]*(export[[:space:]]+)?${key}[[:space:]]*=" "$file" | tail -n 1 || true)"
    [[ -n "$line" ]] || return 1
    value="${line#*=}"
    value="$(printf '%s' "$value" | sed -e 's/^[[:space:]]*//' -e 's/[[:space:]]*$//')"
    if [[ "${#value}" -ge 2 ]]; then
        first="${value:0:1}"
        last="${value: -1}"
        if [[ "$first" == '"' && "$last" == '"' ]] || [[ "$first" == "'" && "$last" == "'" ]]; then
            value="${value:1:${#value}-2}"
        fi
    fi
    printf '%s' "$value"
}

load_dev_environment() {
    local key=""
    local file=""
    local value=""
    local keys=(
        OPENAI_API_KEY OPENAI_RESPONSES_MODEL DATABASE_URL APP_ENV APPLE_CLIENT_ID AUTH_SECRET
        BOOTSTRAP_DEMO_DATA AI_DEBUG AI_DEBUG_DIR NGROK_AUTHTOKEN
        GEOLENS_PRODUCTION_URL GEOLENS_LAN_IP GEOLENS_IPHONE_IP
        GEOLENS_LAN_CONFIRMED GEOLENS_DISABLE_LAN
    )
    for key in "${keys[@]}"; do
        [[ -n "${!key:-}" ]] && continue
        for file in "$BACKEND_DIR/.env" "$ROOT_DIR/.env"; do
            value="$(read_env_value "$file" "$key" || true)"
            if [[ -n "$value" ]]; then
                export "$key=$value"
                break
            fi
        done
    done
}

openai_key_is_present() {
    local value="${OPENAI_API_KEY:-}"
    [[ -n "$value" && "$value" != "sk-..." && "$value" != "YOUR_OPENAI_API_KEY" ]]
}

require_command() {
    local command_name="$1"
    local hint="$2"
    command -v "$command_name" >/dev/null 2>&1 \
        || die "$command_name is not installed or not on PATH. $hint"
    pass "$command_name found: $(command -v "$command_name")"
}

require_local_development_tools() {
    require_command python3 "Python 3.9 or newer is required."
    require_command curl "Install curl and retry."
    require_command xcodebuild "Install Xcode and its command-line tools."
    python3 -c 'import sys; raise SystemExit(0 if sys.version_info >= (3, 9) else 1)' \
        || die "Python 3.9 or newer is required."
    xcodebuild -version >/dev/null 2>&1 \
        || die "Select a full Xcode installation with xcode-select."
}

pid_from_file() {
    local file="$1"
    if [[ -f "$file" ]]; then
        tr -cd '0-9' < "$file"
    fi
    return 0
}

pid_is_running() {
    local pid="${1:-}"
    [[ "$pid" =~ ^[0-9]+$ ]] && kill -0 "$pid" 2>/dev/null
}

pid_matches() {
    local pid="${1:-}"
    local marker="$2"
    local process_command=""
    pid_is_running "$pid" || return 1
    process_command="$(ps -p "$pid" -o command= 2>/dev/null || true)"
    [[ "$process_command" == *"$marker"* ]]
}

terminate_process() {
    local pid="${1:-}"
    local label="$2"
    local attempts=0
    pid_is_running "$pid" || return 0
    kill -TERM "$pid" 2>/dev/null || true
    while pid_is_running "$pid" && [[ "$attempts" -lt 12 ]]; do
        sleep 0.25
        attempts=$((attempts + 1))
    done
    if pid_is_running "$pid"; then
        kill -TERM "$pid" 2>/dev/null || true
        sleep 0.25
    fi
    if pid_is_running "$pid"; then
        warn "$label PID $pid ignored TERM; sending KILL."
        kill -KILL "$pid" 2>/dev/null || true
    fi
    wait "$pid" 2>/dev/null || true
    ! pid_is_running "$pid"
}

health_body_is_valid() {
    local body="$1"
    printf '%s' "$body" | grep -Eq '"status"[[:space:]]*:[[:space:]]*"ok"' \
        && printf '%s' "$body" | grep -Eq '"service"[[:space:]]*:[[:space:]]*"geolens-api"'
}

geolens_health_is_ready() {
    local base_url="$1"
    local max_time="${2:-3}"
    local body=""
    body="$(curl -fsS --max-time "$max_time" "$base_url/health" 2>/dev/null || true)"
    [[ -n "$body" ]] && health_body_is_valid "$body"
}

docs_are_ready() {
    curl -fsS --max-time 5 -o /dev/null "${1%/}/docs" 2>/dev/null
}

wait_for_health() {
    local base_url="$1"
    local deadline=$((SECONDS + $2))
    while [[ "$SECONDS" -lt "$deadline" ]]; do
        geolens_health_is_ready "$base_url" && return 0
        sleep 1
    done
    return 1
}

tail_log() {
    local file="$1"
    if [[ -s "$file" ]]; then
        printf '\nLast lines from %s:\n' "$file" >&2
        tail -n 25 "$file" >&2 || true
    fi
}

ensure_python_environment() {
    local needs_install=0
    local marker="$RUNTIME_DIR/python-dependencies.ready"
    if [[ ! -x "$VENV_PYTHON" ]]; then
        info "Creating backend virtual environment at backend/.venv ..."
        python3 -m venv "$VENV_DIR" || die "Could not create backend/.venv."
        needs_install=1
    fi
    # shellcheck disable=SC1091
    source "$VENV_DIR/bin/activate"
    if ! "$VENV_PYTHON" -c 'import alembic, fastapi, httpx, sqlalchemy, uvicorn' >/dev/null 2>&1; then
        needs_install=1
    elif [[ ! -f "$marker" || "$BACKEND_DIR/pyproject.toml" -nt "$marker" ]]; then
        needs_install=1
    fi
    if [[ "$needs_install" -eq 1 ]]; then
        info "Installing backend dependencies ..."
        "$VENV_PYTHON" -m pip install -e "$BACKEND_DIR[dev]" \
            || die "Backend dependency installation failed."
        touch "$marker"
    fi
    pass "Python environment ready: $("${VENV_PYTHON}" --version 2>&1)"
}

run_migrations() {
    info "Applying backend database migrations ..."
    if ! (cd "$BACKEND_DIR" && "$VENV_PYTHON" -m alembic upgrade head) > "$MIGRATION_LOG" 2>&1; then
        tail_log "$MIGRATION_LOG"
        die "Database migration failed. Verify PostgreSQL and DATABASE_URL, then retry."
    fi
    pass "Database migrations are current."
}

start_backend() {
    local existing_pid=""
    local pid=""
    local command_text=""
    local command_args=()
    existing_pid="$(pid_from_file "$BACKEND_PID_FILE")"
    if geolens_health_is_ready "$LOCAL_BASE_URL"; then
        if pid_matches "$existing_pid" "uvicorn"; then
            pass "Backend already running (PID $existing_pid)."
            info "Exact backend command (reused): $(ps -p "$existing_pid" -o command= 2>/dev/null || true)"
            return 0
        fi
        die "A GeoLens backend responds at $LOCAL_BASE_URL but is not managed by ./dev.sh. Stop it or change GEOLENS_BACKEND_PORT."
    fi
    if pid_is_running "$existing_pid"; then
        if pid_matches "$existing_pid" "uvicorn"; then
            terminate_process "$existing_pid" "stale backend" || die "Could not stop stale backend PID $existing_pid."
        else
            warn "Backend PID $existing_pid no longer matches uvicorn; leaving it untouched."
        fi
    fi
    : > "$BACKEND_LOG"
    command_args=(
        "$VENV_PYTHON" -m uvicorn app.main:app
        --host "$BACKEND_BIND_HOST"
        --port "$BACKEND_PORT"
        --reload
    )
    command_text="cd $(printf '%q' "$BACKEND_DIR") && nohup"
    local item=""
    for item in "${command_args[@]}"; do
        printf -v item '%q' "$item"
        command_text="$command_text $item"
    done
    command_text="$command_text > $(printf '%q' "$BACKEND_LOG") 2>&1 < /dev/null &"
    info "Exact backend command: $command_text"
    info "Starting FastAPI backend on $BACKEND_BIND_HOST:$BACKEND_PORT ..."
    (
        cd "$BACKEND_DIR"
        exec nohup "${command_args[@]}"
    ) > "$BACKEND_LOG" 2>&1 < /dev/null &
    pid=$!
    printf '%s\n' "$pid" > "$BACKEND_PID_FILE"
    if ! wait_for_health "$LOCAL_BASE_URL" "$BACKEND_START_TIMEOUT_SECONDS"; then
        tail_log "$BACKEND_LOG"
        die "Backend did not become healthy at $LOCAL_BASE_URL/health. It was left for inspection; use ./dev.sh stop."
    fi
    if ! docs_are_ready "$LOCAL_BASE_URL"; then
        tail_log "$BACKEND_LOG"
        die "Backend /health passed but $LOCAL_BASE_URL/docs failed. The backend was left running."
    fi
    pass "Local backend /health and /docs passed (PID $pid)."
}

stop_backend() {
    local pid=""
    pid="$(pid_from_file "$BACKEND_PID_FILE")"
    if ! pid_is_running "$pid"; then
        rm -f "$BACKEND_PID_FILE"
        return 0
    fi
    if ! pid_matches "$pid" "uvicorn"; then
        warn "Backend PID $pid no longer matches uvicorn; leaving it untouched."
        rm -f "$BACKEND_PID_FILE"
        return 0
    fi
    terminate_process "$pid" "Backend" || die "Could not stop backend PID $pid."
    rm -f "$BACKEND_PID_FILE"
    pass "Backend stopped."
}

scheme_backend_override() {
    [[ -f "$IOS_SCHEME_FILE" ]] || return 0
    awk '
        /<EnvironmentVariable/ { inside = 1; target = 0; value = ""; enabled = "" }
        inside && /key = "GEOLENS_BACKEND_URL"/ { target = 1 }
        inside && /value = "/ { line=$0; sub(/^.*value = "/,"",line); sub(/".*$/,"",line); value=line }
        inside && /isEnabled = "/ { line=$0; sub(/^.*isEnabled = "/,"",line); sub(/".*$/,"",line); enabled=line }
        /<\/EnvironmentVariable>/ { if (target && enabled == "YES") print value; inside=0 }
    ' "$IOS_SCHEME_FILE" | tail -n 1
}

ios_xcconfig_url() {
    local raw=""
    [[ -f "$IOS_CONFIG_FILE" ]] || return 0
    raw="$(awk '
        /^[[:space:]]*GEOLENS_BACKEND_URL[[:space:]]*=/ {
            line=$0; sub(/^[^=]*=[[:space:]]*/,"",line); value=line
        }
        END { print value }
    ' "$IOS_CONFIG_FILE")"
    printf '%s' "$raw" | sed 's#:/\$()/#://#'
}

assert_canonical_ios_configuration() {
    local override=""
    override="$(scheme_backend_override)"
    [[ -z "$override" ]] \
        || die "The shared Xcode scheme enables GEOLENS_BACKEND_URL=$override. Disable it so Development.xcconfig remains authoritative."
}

write_ios_configuration() {
    local backend_url="${1%/}"
    local scheme="${backend_url%%://*}"
    local remainder="${backend_url#*://}"
    local encoded_url="$scheme:/\$()/$remainder"
    local temporary_file=""
    if [[ ! -f "$IOS_CONFIG_FILE" ]]; then
        if [[ -f "$IOS_CONFIG_EXAMPLE" ]]; then
            cp "$IOS_CONFIG_EXAMPLE" "$IOS_CONFIG_FILE"
        else
            printf 'GEOLENS_BACKEND_URL =\nGEOLENS_DEVELOPMENT_TEAM =\n' > "$IOS_CONFIG_FILE"
        fi
    fi
    temporary_file="$(mktemp "$RUNTIME_DIR/Development.xcconfig.XXXXXX")"
    awk -v value="$encoded_url" '
        /^[[:space:]]*GEOLENS_BACKEND_URL[[:space:]]*=/ {
            print "GEOLENS_BACKEND_URL = " value; found=1; next
        }
        { print }
        END { if (!found) print "GEOLENS_BACKEND_URL = " value }
    ' "$IOS_CONFIG_FILE" > "$temporary_file"
    mv "$temporary_file" "$IOS_CONFIG_FILE"
    pass "Development.xcconfig now points to $backend_url."
}

record_fallback() {
    printf '%s\n' "$1" >> "$FALLBACK_PATH_FILE"
}

attempt_provider() {
    local provider="$1"
    local reason=""
    printf '\nProvider attempt: %s\n' "$provider"
    record_fallback "$provider: TRY"
    if ! "$PROVIDER_RUNNER" "$provider" preflight; then
        reason="$(provider_state "$provider" failure-reason)"
        record_fallback "$provider: FAIL - ${reason:-preflight failed without detail}"
        return 1
    fi
    if ! "$PROVIDER_RUNNER" "$provider" start; then
        reason="$(provider_state "$provider" failure-reason)"
        record_fallback "$provider: FAIL - ${reason:-start failed without detail}"
        return 1
    fi
    if ! "$PROVIDER_RUNNER" "$provider" validate; then
        reason="$(provider_state "$provider" failure-reason)"
        record_fallback "$provider: FAIL - ${reason:-validation failed without detail}"
        return 1
    fi
    record_fallback "$provider: PASS"
    return 0
}

start_command() {
    local candidates=""
    local provider=""
    local selected=""
    local backend_url=""
    mkdir -p "$RUNTIME_DIR/providers"
    : > "$FALLBACK_PATH_FILE"
    load_dev_environment
    validate_provider_request
    assert_canonical_ios_configuration

    if [[ "$PROVIDER_REQUEST" == "production" ]]; then
        require_command curl "Install curl and retry."
        candidates="production"
    else
        require_local_development_tools
        if ! openai_key_is_present; then
            die "OPENAI_API_KEY is missing. Export it or add it to the ignored .env/backend/.env file."
        fi
        pass "OPENAI_API_KEY is configured (value hidden)."
        ensure_python_environment
        run_migrations
        start_backend
        if [[ "$PROVIDER_REQUEST" == "auto" ]]; then
            candidates="$(auto_provider_ids)"
        else
            candidates="$PROVIDER_REQUEST"
        fi
    fi

    while IFS= read -r provider; do
        [[ -n "$provider" ]] || continue
        if attempt_provider "$provider"; then
            selected="$provider"
            break
        fi
        warn "$provider failed: $(provider_state "$provider" failure-reason)"
        if [[ "$PROVIDER_REQUEST" == "auto" ]]; then
            info "Auto fallback will try the next provider."
        fi
    done <<EOF
$candidates
EOF

    if [[ -z "$selected" ]]; then
        printf '\nFallback path:\n' >&2
        sed 's/^/  /' "$FALLBACK_PATH_FILE" >&2
        printf '\n[FAIL] Every requested provider failed. The local backend and any provider processes were kept for inspection.\n' >&2
        printf 'Run ./dev.sh doctor, ./dev.sh logs, or ./dev.sh stop. Development.xcconfig was not changed.\n' >&2
        return 1
    fi

    backend_url="$(provider_state "$selected" backend-url)"
    [[ -n "$backend_url" ]] || die "$selected passed without publishing a backend URL."
    write_ios_configuration "$backend_url"
    printf '%s\n' "$selected" > "$ACTIVE_PROVIDER_FILE"
    printf '%s\n' "$backend_url" > "$RUNTIME_DIR/active-backend-url"

    printf '\nGeoLens AI development exposure is ready.\n'
    printf '  Provider:  %s (%s)\n' "$selected" "$(provider_state "$selected" provider-name)"
    if provider_requires_local_backend "$selected"; then
        printf '  Local:     %s (health and docs PASS)\n' "$LOCAL_BASE_URL"
    else
        printf '  Local:     not started (ProductionProvider is remote)\n'
    fi
    printf '  Backend:   %s\n' "$backend_url"
    printf '  Health:    %s\n' "$(provider_state "$selected" health-url)"
    printf '  Docs:      %s\n' "$(provider_state "$selected" docs-url)"
    printf '  Validation:%s\n' " $(provider_state "$selected" validation-result)"
    printf '  iOS URL:   %s\n' "$(ios_xcconfig_url)"
    printf '  Fallback:  '
    awk 'BEGIN { first=1 } /: (PASS|FAIL)/ { if (!first) printf " -> "; printf "%s", $0; first=0 } END { print "" }' "$FALLBACK_PATH_FILE"
    printf '\nNext: launch app-ios/GeoLensAI.xcodeproj and run the GeoLensAI scheme.\n'
}

stop_command() {
    local module=""
    local provider=""
    mkdir -p "$RUNTIME_DIR/providers"
    for module in "$PROVIDER_DIR"/*.sh; do
        provider="$(basename "$module" .sh)"
        [[ "$provider" == "common" ]] && continue
        "$PROVIDER_RUNNER" "$provider" stop || warn "$provider cleanup reported a failure."
    done
    stop_backend
    rm -f "$ACTIVE_PROVIDER_FILE" "$RUNTIME_DIR/active-backend-url" "$FALLBACK_PATH_FILE"
    pass "Managed development processes are stopped. Development.xcconfig retains its last URL until the next successful start."
}

DOCTOR_FAILURES=0
doctor_pass() { pass "$1: $2"; }
doctor_fail() { fail "$1: $2"; DOCTOR_FAILURES=$((DOCTOR_FAILURES + 1)); }

doctor_command() {
    local provider="$PROVIDER_REQUEST"
    local active_provider=""
    local requires_local=0
    local backend_pid=""
    local provider_result=""
    local provider_url=""
    local ios_url=""
    local fallback_path=""
    mkdir -p "$RUNTIME_DIR/providers"
    load_dev_environment
    if [[ -f "$ACTIVE_PROVIDER_FILE" ]]; then
        active_provider="$(tr -d '[:space:]' < "$ACTIVE_PROVIDER_FILE")"
    fi
    if [[ "$PROVIDER_WAS_SET" -eq 0 || "$provider" == "auto" ]]; then
        provider="$active_provider"
        if [[ -z "$provider" && -s "$FALLBACK_PATH_FILE" ]]; then
            provider="$(awk -F ':' '/: (PASS|FAIL)/ { last=$1 } END { print last }' "$FALLBACK_PATH_FILE")"
        fi
    fi

    printf 'GeoLens AI doctor\n\n'
    printf '  Requested provider: %s\n' "$PROVIDER_REQUEST"
    printf '  Active provider:    %s\n' "${active_provider:-<none>}"
    printf '  Inspected provider: %s\n' "${provider:-<none>}"
    printf '  Chosen fallback path:\n'
    if [[ -s "$FALLBACK_PATH_FILE" ]]; then
        sed 's/^/    /' "$FALLBACK_PATH_FILE"
    else
        printf '    <no recorded start attempt>\n'
    fi
    printf '\n'

    if [[ -z "$provider" ]] || ! provider_exists "$provider"; then
        doctor_fail "Provider" "no valid provider is active; run ./dev.sh --provider auto"
        printf '\nDoctor conclusion: FAIL — no provider can be inspected.\n'
        return 1
    fi
    doctor_pass "Provider" "$provider ($(provider_state "$provider" provider-name))"
    if provider_requires_local_backend "$provider"; then
        requires_local=1
    fi

    backend_pid="$(pid_from_file "$BACKEND_PID_FILE")"
    if [[ "$requires_local" -eq 1 ]]; then
        if pid_matches "$backend_pid" "uvicorn"; then
            doctor_pass "Backend process" "running (PID $backend_pid)"
        else
            doctor_fail "Backend process" "managed uvicorn process is not running"
        fi
        if geolens_health_is_ready "$LOCAL_BASE_URL"; then
            doctor_pass "Local backend /health" "$LOCAL_BASE_URL/health returned the GeoLens API identity"
        else
            doctor_fail "Local backend /health" "$LOCAL_BASE_URL/health failed"
        fi
        if docs_are_ready "$LOCAL_BASE_URL"; then
            doctor_pass "Local backend /docs" "$LOCAL_BASE_URL/docs returned HTTP 200"
        else
            doctor_fail "Local backend /docs" "$LOCAL_BASE_URL/docs failed"
        fi
    else
        doctor_pass "Local backend" "not applicable for ProductionProvider; production networking remains remote"
    fi

    if "$PROVIDER_RUNNER" "$provider" doctor; then
        provider_result="$(provider_state "$provider" validation-result)"
    else
        provider_result="$(provider_state "$provider" validation-result)"
        DOCTOR_FAILURES=$((DOCTOR_FAILURES + 1))
    fi
    provider_url="$(provider_state "$provider" backend-url)"
    printf '\nProvider report\n'
    printf '  Provider:           %s\n' "$(provider_state "$provider" provider-name)"
    printf '  Backend URL:        %s\n' "${provider_url:-<missing>}"
    printf '  Backend status:     %s\n' "$(provider_state "$provider" backend-status)"
    printf '  Health URL:         %s\n' "$(provider_state "$provider" health-url)"
    printf '  Health status:      %s\n' "$(provider_state "$provider" health-status)"
    printf '  Docs URL:           %s\n' "$(provider_state "$provider" docs-url)"
    printf '  Docs status:        %s\n' "$(provider_state "$provider" docs-status)"
    printf '  DNS status:         %s\n' "$(provider_state "$provider" dns-status)"
    printf '  Process status:     %s\n' "$(provider_state "$provider" process-status)"
    printf '  Validation result:  %s\n' "${provider_result:-<missing>}"
    printf '  Failure reason:     %s\n' "$(provider_state "$provider" failure-reason)"
    printf '  Exact command:      %s\n' "$(provider_state "$provider" command)"

    ios_url="$(ios_xcconfig_url)"
    if [[ -n "$(scheme_backend_override)" ]]; then
        doctor_fail "Xcode scheme override" "$(scheme_backend_override) overrides Development.xcconfig"
    else
        doctor_pass "Xcode scheme override" "disabled; Development.xcconfig is authoritative"
    fi
    if [[ -n "$ios_url" && "$ios_url" == "$provider_url" ]]; then
        doctor_pass "Development.xcconfig" "$ios_url matches the inspected provider"
    else
        doctor_fail "Development.xcconfig" "iOS=${ios_url:-<empty>} provider=${provider_url:-<empty>}"
    fi

    if [[ "$provider_result" != "PASS" ]]; then
        doctor_fail "Provider validation" "$(provider_state "$provider" failure-reason)"
    fi
    printf '\nDoctor summary: %d failure(s).\n' "$DOCTOR_FAILURES"
    if [[ "$DOCTOR_FAILURES" -eq 0 ]]; then
        printf 'Doctor conclusion: PASS — %s is healthy and Development.xcconfig matches.\n' "$provider"
        return 0
    fi
    fallback_path="$(awk '/: (PASS|FAIL)/ { if (path != "") path=path " -> "; path=path $0 } END { print path }' "$FALLBACK_PATH_FILE" 2>/dev/null || true)"
    printf 'Doctor conclusion: FAIL — %s. Fallback path: %s\n' \
        "$(provider_state "$provider" failure-reason)" "${fallback_path:-<none>}"
    return 1
}

TEST_FAILURES=0
test_check() {
    if "$@"; then
        pass "$TEST_DESCRIPTION"
    else
        fail "$TEST_DESCRIPTION"
        TEST_FAILURES=$((TEST_FAILURES + 1))
    fi
}

test_command() {
    local provider=""
    local target_url="$TEST_URL"
    local body=""
    if [[ -z "$target_url" && -f "$ACTIVE_PROVIDER_FILE" ]]; then
        provider="$(tr -d '[:space:]' < "$ACTIVE_PROVIDER_FILE")"
        target_url="$(provider_state "$provider" backend-url)"
    fi
    [[ -n "$target_url" ]] || target_url="$(ios_xcconfig_url)"
    [[ -n "$target_url" ]] || target_url="$LOCAL_BASE_URL"
    target_url="${target_url%/}"
    printf 'GeoLens AI connectivity test\nTarget: %s\n\n' "$target_url"

    TEST_DESCRIPTION="GET $target_url/health returns the GeoLens API identity"
    test_check geolens_health_is_ready "$target_url" 8
    TEST_DESCRIPTION="GET $target_url/docs returns HTTP 200"
    test_check docs_are_ready "$target_url"
    body="$(curl -fsS --max-time 8 "$target_url/openapi.json" 2>/dev/null || true)"
    if printf '%s' "$body" | grep -Eq '"openapi"[[:space:]]*:'; then
        pass "GET $target_url/openapi.json returned an OpenAPI document."
    else
        fail "GET $target_url/openapi.json failed or returned an unexpected payload."
        TEST_FAILURES=$((TEST_FAILURES + 1))
    fi
    body="$(curl -fsS --max-time 8 "$target_url/projects" 2>/dev/null || true)"
    if printf '%s' "$body" | grep -Eq '^[[:space:]]*\['; then
        pass "GET $target_url/projects reached the backend and database."
    else
        fail "GET $target_url/projects failed or did not return a JSON array."
        TEST_FAILURES=$((TEST_FAILURES + 1))
    fi
    [[ "$TEST_FAILURES" -eq 0 ]] || return 1
    printf '\nConnectivity result: PASS\n'
}

logs_command() {
    local module=""
    local provider=""
    printf 'Backend log: %s\n' "$BACKEND_LOG"
    tail -n 35 "$BACKEND_LOG" 2>/dev/null || true
    for module in "$PROVIDER_DIR"/*.sh; do
        provider="$(basename "$module" .sh)"
        [[ "$provider" == "common" ]] && continue
        "$PROVIDER_RUNNER" "$provider" logs || true
    done
}

validate_provider_request
case "$COMMAND" in
    start) start_command ;;
    restart) stop_command; start_command ;;
    stop) stop_command ;;
    doctor) doctor_command ;;
    test) test_command ;;
    logs) logs_command ;;
    help) usage ;;
esac
