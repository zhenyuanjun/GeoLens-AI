# GeoLens AI

GeoLens AI is an early MVP for field sample documentation and mineral screening.
It combines a FastAPI backend with a SwiftUI iOS scaffold so samples, photos,
AI decision-support results, reports, lab results, and feedback can be modeled
and reviewed end to end.

This repository is prepared as the first public-ready project snapshot:
`v0.1-alpha`.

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
- Home / Dashboard
- Samples list
- New Sample form scaffold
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
- Camera capture is a placeholder.
- AI Analyze is deterministic mock decision support, not a final assay.
- Report PDF generation is a metadata/stub flow, not a full layout engine.
- Lab Result and Feedback iOS detail flows are not fully connected yet.
- No production deployment configuration is included yet.
