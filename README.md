# GeoLens AI

GeoLens AI is an early MVP for an AI-assisted field geology workflow. The v2
product direction shifts the app from sample-first management to a scan-first
field AI geologist experience: scan a rock or microscope image, get an AI
initial read, decide whether to save it as a sample, then produce a field
summary.

The current backend remains the stable v0.1-alpha foundation. The iOS product
direction is being reshaped toward the v2 scan-first workflow.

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

Run migrations:

```bash
cd backend
alembic upgrade head
```

Start the API:

```bash
cd backend
uvicorn app.main:app --reload
```

The API will be available at:

```text
http://127.0.0.1:8000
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

`AppConfiguration.current` is set to local mock mode by default for stable demo
screens. Switching to `localBackend` routes supported read-only flows through
the backend client.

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
http://127.0.0.1:8000/docs
http://127.0.0.1:8000/openapi.json
```

## Current Completion

### Backend

- Health check
- Projects CRUD
- Samples CRUD
- Sample Photos create/list/delete
- AI Results / Analyze create/list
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
- Scan-first flow scaffold
- Scan Session mock state for Scan -> AI -> Save Sample
- Save Sample local draft state with inline validation
- Save Sample confirmation step with future `POST /samples` payload preview
- Repository-backed project picker for real `project_id` payload preview
- Controlled Save Sample create wiring through `GeoLensRepository.createSample()`
- Samples list
- New Sample / Save Sample form scaffold
- Sample Detail read-only flow
- Capture placeholder
- AI Result read-only flow
- Report Preview read-only flow
- Settings
- API client scaffold
- DTOs aligned with backend contract
- MockRepository / RemoteRepository abstraction

## Known Limitations

- No authentication or user session flow yet.
- iOS create/update flows are not connected yet.
- Only Save Sample create is wired; other iOS create/update flows are not connected yet.
- Camera capture is a placeholder.
- AI Analyze is deterministic mock decision support, not a final assay.
- Report PDF generation is a metadata/stub flow, not a full layout engine.
- Lab Result and Feedback iOS detail flows are not fully connected yet.
- No production deployment configuration is included yet.
