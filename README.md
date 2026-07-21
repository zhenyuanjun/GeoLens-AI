# GeoLens AI

GeoLens AI is an early MVP for an AI-assisted field geology workflow. The v2
product direction shifts the app from sample-first management to a scan-first
field AI geologist experience: scan a rock or microscope image, get an AI
initial read, decide whether to save it as a sample, then produce a field
summary.

The current `main` branch builds on `v0.2.0-alpha.1` with a repository-backed
capture-to-save workflow, structured in-app AI reports, and provider-based
development exposure. The product is a functional development MVP, not a
production-ready release.

V2 product docs:

- `docs/V2_PRODUCT_VISION.md`
- `docs/V2_IA_AND_USER_FLOW.md`
- `docs/PROJECT_STATUS.md`
- `docs/README.md`

## One-command Local Development

Install these machine-level prerequisites once:

- Xcode and its command-line tools
- Python 3.9 or newer
- A reachable PostgreSQL database matching `DATABASE_URL`
- `cloudflared` only when using Cloudflare (`brew install cloudflared`)
- `ngrok` plus an account authtoken only when using ngrok

Then start the complete local stack from the repository root:

```bash
OPENAI_API_KEY="sk-..." ./dev.sh
```

Alternatively, copy `.env.example` to the ignored `.env` file and add the key
once. After that, the command is simply:

```bash
./dev.sh
```

The default is provider `auto`. The bootstrap prepares the backend once, tries
each exposure provider in order, and writes the chosen generic backend URL to
the ignored `app-ios/Development.xcconfig` only after validation passes. The
iOS networking layer receives one URL and has no Cloudflare, ngrok, or LAN
branching.

### Development provider architecture

Provider implementations live in `scripts/providers/` behind the lifecycle in
`scripts/provider-runner.sh`:

- `LANProvider` publishes `http://<mac-private-ip>:8010`. It is preferred for a
  physical iPhone on the same Wi-Fi because it needs no external tunnel.
- `CloudflareProvider` starts a Quick Tunnel, discovers its generated URL from
  the local management API/logs, verifies the connector and both system and
  public DNS, then checks the public endpoints.
- `NgrokProvider` starts `ngrok http`, discovers its HTTPS URL from the local
  agent API, verifies DNS, and checks the public endpoints. Configure ngrok once
  with `ngrok config add-authtoken <token>` or set `NGROK_AUTHTOKEN` in `.env`.
- `ProductionProvider` validates the existing production URL (default
  `https://api.geolens.ai`) without starting FastAPI or a tunnel. It changes only
  the generated development override; Release URL selection and the app's
  production fallback remain unchanged.

Every module publishes a backend URL, health URL, docs URL, validation result,
DNS status, and human-readable failure reason. It also owns its process, URL
discovery, validation, diagnostics, logs, and cleanup. Adding another provider
requires one new `scripts/providers/<name>.sh` module implementing the shared
contract; auto-enabled modules are discovered and ordered by their declared
priority.

Choose a provider explicitly:

```bash
./dev.sh --provider lan
./dev.sh --provider cloudflare
./dev.sh --provider ngrok
./dev.sh --provider production
./dev.sh --provider auto
```

Auto mode follows `LAN -> Cloudflare -> ngrok`. LAN is eligible when the Mac has
an active private IPv4 address; for a strict same-network check, set
`GEOLENS_IPHONE_IP` to the phone's private address. Set `GEOLENS_DISABLE_LAN=1`
when the phone is not on the Mac's Wi-Fi. A Cloudflare DNS/VPN/filter failure is
reported with the system and `1.1.1.1` results before auto mode continues to
ngrok. Without `GEOLENS_IPHONE_IP`, LAN eligibility and validation are performed
from the Mac and assume the iPhone shares that network; the script cannot probe
inbound reachability from the phone itself.

Before any development provider can pass, local `/health` and `/docs` must pass.
The selected provider's `/health` must return the GeoLens service identity and
its `/docs` must return HTTP 200. The exact backend/provider commands and curl
checks are printed. When validation fails, the backend and any started provider
process remain available for inspection; cleanup is intentionally only through
`./dev.sh stop`. A failed attempt never overwrites the last working iOS URL.

Useful commands:

```bash
./dev.sh doctor                   # diagnose the active provider and fallback path
./dev.sh doctor --provider ngrok  # inspect one provider's recorded state
./dev.sh test                     # test the selected API and database read
./dev.sh logs                     # show backend and every provider log
./dev.sh restart --provider auto  # explicit cleanup followed by a fresh start
./dev.sh stop                     # stop all managed provider/backend processes
```

`doctor` reports the provider, backend process and localhost checks, provider
health/docs results, DNS when relevant, the exact command, the full fallback
path, the generated iOS URL, and a final PASS/FAIL conclusion. Runtime state is
stored under ignored `.dev/`; credentials are never printed or copied to iOS.

### Expected successful output

The address varies, but a typical same-network run ends like this:

```text
[INFO] Exact backend command: ... uvicorn ... --host 0.0.0.0 --port 8010 ...
[PASS] Local backend /health and /docs passed (...)
Provider attempt: lan
[INFO] [lan] Exact provider command: no additional process; backend listens on 0.0.0.0:8010
[PASS] [lan] Validation passed.
[PASS] Development.xcconfig now points to http://192.168.1.20:8010.
GeoLens AI development exposure is ready.
  Provider:  lan (LANProvider)
  Backend:   http://192.168.1.20:8010
  Validation: PASS
```

## Project Structure

```text
.
├── backend/                 # FastAPI backend, SQLAlchemy models, Alembic, tests
│   ├── app/
│   │   ├── api/             # FastAPI route modules
│   │   ├── core/            # Settings and shared utilities
│   │   ├── db/              # SQLAlchemy session/base setup
│   │   ├── models/          # SQLAlchemy entity models
│   │   └── schemas/         # Pydantic schemas
│   ├── alembic/             # Database migrations
│   ├── tests/               # pytest test suite
│   ├── API_CONTRACT.md      # Backend API contract summary
│   ├── Dockerfile
│   └── pyproject.toml
├── app-ios/                 # SwiftUI iOS development MVP
│   ├── GeoLensAI.xcodeproj
│   ├── GeoLensAI/
│   │   ├── Components/
│   │   ├── Config/
│   │   ├── DTOs/
│   │   ├── Models/
│   │   ├── Networking/
│   │   ├── Repositories/
│   │   └── Screens/
│   └── README.md
├── scripts/                 # Provider runner, provider modules, tunnel helpers
├── tests/                   # Provider and tunnel shell unit tests
├── docs/                    # Current product, architecture, flow, and status docs
├── dev.sh                   # Provider-neutral development bootstrap
├── Geo Lens Ai Prd V0 1.docx                 # Historical v0.1 source artifact
├── Geo Lens Ai Db Schema And Wireframe V0 1.docx # Historical v0.1 source artifact
├── CHANGELOG.md
└── README.md
```

## Versioning and Git Workflow

The repository uses Semantic Versioning, an `Unreleased` changelog section,
annotated `vX.Y.Z` tags, Conventional Commit-style messages, and short-lived
GitHub flow branches. Keep `main` releasable and do feature work on
`feature/`, `fix/`, `docs/`, or `chore/` branches.

See `CONTRIBUTING.md` for the branch, commit, test, and release procedure, and
`CHANGELOG.md` for release history.

## Backend

The backend is a FastAPI application using SQLAlchemy, Pydantic, Alembic, and
PostgreSQL for runtime persistence.

### Manual Backend-only Setup

The repository-level `./dev.sh` workflow above is the normal setup. Use these
commands only when working on the backend without the iOS/tunnel stack.

```bash
cd backend
python3 -m venv .venv
source .venv/bin/activate
pip install -e ".[dev]"
```

The default database URL is:

```text
postgresql+psycopg://geolens:geolens@localhost:5432/geolens
```

Override it with `DATABASE_URL` if needed:

```bash
export DATABASE_URL="postgresql+psycopg://geolens:geolens@localhost:5432/geolens"
```

Configure OpenAI for field observation analysis:

```bash
export OPENAI_API_KEY="sk-..."
# Optional; defaults to gpt-5.5.
export OPENAI_RESPONSES_MODEL="gpt-5.5"
```

Optional development-only AI debug traces:

```bash
export APP_ENV="development"
export AI_DEBUG="true"
# Optional; defaults to logs/ai_debug.
export AI_DEBUG_DIR="logs/ai_debug"
```

When enabled outside production, each OpenAI field-observation call writes a
JSON trace containing the prompt, image metadata, raw Responses API JSON,
parsed response, and mapped `FieldObservation`. `AI_DEBUG` is ignored when
`APP_ENV`, `ENVIRONMENT`, or `FASTAPI_ENV` is `production` / `prod`.

Run migrations:

```bash
cd backend
alembic upgrade head
```

In local development, backend startup idempotently creates a demo user and an
`El Capitan` project when the corresponding tables are empty. This makes a
fresh migrated database immediately usable by `POST /samples`. The bootstrap
is enabled only for `development`, `dev`, `local`, `test`, and `testing`
environments. Set `BOOTSTRAP_DEMO_DATA=false` to disable it locally; production
and other non-local environments never run the demo bootstrap.

Start the API:

```bash
cd backend
uvicorn app.main:app --host 127.0.0.1 --port 8010 --reload
```

The API will be available at:

```text
http://127.0.0.1:8010
```

### Field Observation Analysis

The backend exposes a Responses API-powered field observation endpoint:

```text
POST /analysis/field-observation
```

Request type: `multipart/form-data`

- `image`: required image upload, for example `image/jpeg`.
- `field_observation`: optional JSON string matching the iOS `FieldObservation`
  shape.
- `capture_metadata`: optional JSON string matching `CaptureMetadata`.

Response type: `FieldObservation` JSON with camelCase keys and ISO-8601 dates.
The response is structured JSON only; it does not return markdown or prose.

Local smoke test:

```bash
cd backend
source .venv/bin/activate
uvicorn app.main:app --host 127.0.0.1 --port 8010 --reload
```

In another shell:

```bash
curl -X POST "http://127.0.0.1:8010/analysis/field-observation" \
  -H "Accept: application/json" \
  -F "image=@/path/to/rock.jpg;type=image/jpeg" \
  -F 'capture_metadata={"captureMode":"rock","timestamp":"2026-07-07T12:00:00Z","deviceModel":"iPhone17,1","orientation":"portrait"}'
```

### Docker

```bash
docker build -t geolens-backend ./backend
docker run --rm -p 8000:8000 -e DATABASE_URL="postgresql+psycopg://geolens:geolens@host.docker.internal:5432/geolens" geolens-backend
```

## iOS

Open the SwiftUI project in Xcode:

```bash
open app-ios/GeoLensAI.xcodeproj
```

Then:

1. Select the `GeoLensAI` scheme.
2. Choose an iPhone Simulator.
3. Press Run.

The iOS app currently supports mock and remote repository modes through:

```text
app-ios/GeoLensAI/Config/AppConfiguration.swift
```

`AppConfiguration.current` defaults to `localBackend` for microscope validation,
so active scan analysis uses the backend `POST /analysis/field-observation`
endpoint. For offline demos, set the Xcode scheme environment variable
`GEOLENS_APP_CONFIGURATION=localMock` or `GEOLENS_APP_CONFIGURATION=localMockCapture`.

### iPhone Backend URL

Backend URL selection is centralized in
`app-ios/GeoLensAI/Config/AppConfiguration.swift` through `BackendEnvironment`:

- `simulator`: defaults to `http://127.0.0.1:8010`.
- `development`: physical iPhone Debug builds require `GEOLENS_BACKEND_URL`.
  Private RFC1918 HTTP is accepted for LAN development; other development
  hosts must use HTTPS.
- `production`: Release builds use `GEOLENS_BACKEND_URL` when set, otherwise `https://api.geolens.ai`.

For physical-iPhone development, run `./dev.sh` from the repository root. It
generates `app-ios/Development.xcconfig` with the validated provider URL.
The shared Xcode scheme intentionally does not define `GEOLENS_BACKEND_URL`,
because a scheme value would override the generated xcconfig and become stale.

Run `./dev.sh doctor` whenever Xcode appears to use the wrong backend. It shows
the active provider URL, xcconfig value, endpoint results, fallback path, and
any mismatch. Physical iPhone Debug builds reject localhost and non-private
plain HTTP; production keeps the existing `https://api.geolens.ai` fallback.

## Tests

Backend tests use an in-memory SQLite database through pytest fixtures, so they
do not require a running PostgreSQL server.

```bash
cd backend
source .venv/bin/activate
pytest
```

The provider and tunnel helpers have standalone shell unit suites (no live
tunnel is required):

```bash
bash tests/test_tunnel_url.sh
bash tests/test_tunnel_validation.sh
bash tests/test_providers.sh
```

Optional iOS build check:

```bash
xcodebuild -project app-ios/GeoLensAI.xcodeproj -scheme GeoLensAI -destination 'generic/platform=iOS Simulator' -derivedDataPath /private/tmp/GeoLensAI-DerivedData build CODE_SIGNING_ALLOWED=NO
```

## API Documentation

Static backend API contract:

```text
backend/API_CONTRACT.md
```

Runtime OpenAPI docs after starting the backend:

```text
http://127.0.0.1:8010/docs
http://127.0.0.1:8010/openapi.json
```

## Current Completion

### Backend

- Health check
- Projects CRUD
- Samples CRUD
- Sample Photos create/upload/read/list/delete with persisted image files
- AI Results / Analyze create/list, including persisted field observations
- Responses API field observation analysis
- Reports create/list
- Lab Results create/list
- Feedback create/list
- Alembic initial schema
- OpenAPI metadata and API contract documentation
- pytest coverage for implemented modules

### iOS

- SwiftUI scaffold
- Bottom tab navigation
- Home / Mission Control
- Camera capture on device and deterministic mock capture in Simulator
- Photo Library import, local image persistence, and zoomable photo review
- Rock, microscope, and macro capture metadata
- Human field observations stored separately from AI decision support
- Mock and backend-powered field observation analysis
- Capture -> Analyze -> Decide -> Save workflow state
- Save Sample backend persistence with inline validation and project selection
- Stored image upload and existing AI/observation persistence without reanalysis
- Samples list
- Sample Detail with local or backend-persisted observation summary and JSON export
- AI decision review flow
- Structured AI Reports dashboard for the active session and repository-backed
  saved samples
- Detailed report sections for observations, candidate minerals, interpretation,
  economic-potential screening, next steps, analytical methods, confidence,
  evidence, limitations, and capture context
- Settings display scaffold
- JSON and multipart API client support
- DTOs aligned with backend contract
- MockRepository / RemoteRepository abstraction

## Known Limitations

- No authentication or user session flow yet.
- Save uses a short multi-request workflow; if an attachment write fails, the client attempts to remove the newly created sample.
- AI output is field decision support, not a final assay or mineral classification.
- Structured iOS AI reports are derived presentation models. They are not yet
  persisted as backend `Report` records and do not generate or export PDFs.
- Backend report creation stores metadata and a stub URL; it is not a PDF layout
  engine.
- Lab Result and Feedback iOS detail flows are not fully connected yet.
- Settings values are display-only; user-editable persisted field defaults are
  not implemented.
- Shell tests cover provider parsers, helpers, priorities, and RFC1918
  classification, but live tunnel availability and iPhone-to-Mac reachability
  remain environment-dependent checks.
- There is no iOS unit/UI test target; validation currently uses an Xcode
  Simulator compile.
- No production deployment configuration is included yet.
- No CI pipeline or enforced GitHub branch protection is included yet.
