# GeoLens AI

GeoLens AI is an early MVP for an AI-assisted field geology workflow. The v2
product direction shifts the app from sample-first management to a scan-first
field AI geologist experience: scan a rock or microscope image, get an AI
initial read, decide whether to save it as a sample, then produce a field
summary.

The current `v0.2.0-alpha.1` snapshot connects the iOS capture and field
observation workflow to backend AI-assisted decision support.

V2 product docs:

- `docs/V2_PRODUCT_VISION.md`
- `docs/V2_IA_AND_USER_FLOW.md`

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
├── app-ios/                 # SwiftUI iOS app scaffold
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
├── docs/                    # Product direction, IA, and user-flow documents
├── Geo Lens Ai Prd V0 1.docx
├── Geo Lens Ai Db Schema And Wireframe V0 1.docx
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

### Local Setup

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
- `developmentTunnel`: physical iPhone Debug builds require `GEOLENS_BACKEND_URL`.
- `production`: Release builds use `GEOLENS_BACKEND_URL` when set, otherwise `https://api.geolens.ai`.

Recommended physical iPhone workflow:

1. Run the backend on loopback:

```bash
cd backend
source .venv/bin/activate
uvicorn app.main:app --host 127.0.0.1 --port 8010 --reload
```

2. Run an HTTPS tunnel to the backend. Example Cloudflare Tunnel command, once
   `cloudflared` is available locally:

```bash
cloudflared tunnel --url http://127.0.0.1:8010
```

3. Copy the generated HTTPS URL, then set one configuration value in
   `app-ios/Development.xcconfig`:

```text
GEOLENS_BACKEND_URL = https:/$()/xxxxx.trycloudflare.com
```

For an Xcode scheme environment variable, use the unescaped form:

```text
GEOLENS_BACKEND_URL=https://xxxxx.trycloudflare.com
```

To point at production, use the same key:

```text
GEOLENS_BACKEND_URL=https://api.geolens.ai
```

4. Launch Xcode, run the app on iPhone, capture a photo, and choose Analyze.

Changing tunnel URLs requires changing only `GEOLENS_BACKEND_URL`; no source
code edits or LAN IP updates are needed. Physical iPhone Debug builds reject
localhost and plain HTTP, while the simulator may use the localhost default.

Create the ignored local config from the example if needed:

```bash
cp app-ios/Development.xcconfig.example app-ios/Development.xcconfig
```

## Tests

Backend tests use an in-memory SQLite database through pytest fixtures, so they
do not require a running PostgreSQL server.

```bash
cd backend
source .venv/bin/activate
pytest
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
- Report Preview read-only flow
- Settings
- JSON and multipart API client support
- DTOs aligned with backend contract
- MockRepository / RemoteRepository abstraction

## Known Limitations

- No authentication or user session flow yet.
- Save uses a short multi-request workflow; if an attachment write fails, the client attempts to remove the newly created sample.
- AI output is field decision support, not a final assay or mineral classification.
- Report PDF generation is a metadata/stub flow, not a full layout engine.
- Lab Result and Feedback iOS detail flows are not fully connected yet.
- No production deployment configuration is included yet.
- No CI pipeline or enforced GitHub branch protection is included yet.
