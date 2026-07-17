# GeoLens AI iOS

SwiftUI scaffold for the GeoLens AI v2 scan-first product direction.

The app is organized around a dashboard plus one scan-first workflow:

```text
Home (mission control)
Scan (capture) -> Analysis -> Decide -> Save -> Samples
```

## Run In Simulator

1. Open `app-ios/GeoLensAI.xcodeproj` in Xcode.
2. Select the `GeoLensAI` scheme.
3. Pick an iPhone Simulator.
4. Press Run.

## Main Navigation

- Home: mission control, status, recent activity, and the next recommended action.
- Scan: the only camera, microscope/macro capture, Photos import, and photo-review workspace.
- Analysis: the active scan session, pending analysis, analysis status, and decisions waiting for review.
- Samples: repository-backed saved-sample search, filtering, and detail only.
- Reports: aggregate trends, project summaries, and report/export previews.

Settings is a secondary utility screen reachable from Mission Control.

## Current Screens

- Home / Mission Control
- Scan workspace
- Analysis Workbench
- AI Result detail
- Save Sample form with repository-backed persistence
- Samples list
- Sample Detail
- Report dashboard
- Report Preview / Field Summary
- Settings

## Data Layer

- `Config/AppConfiguration.swift` controls mock vs remote data, capture, and AI analyzer modes.
- `Models/ScanSession.swift` owns transient scan session and local AI analysis state.
- `Models/CaptureMetadata.swift` stores capture mode, timestamp, device model, orientation, and optional magnification for microscope readiness.
- `Models/StoredCapturedImage.swift` stores the durable local image reference and capture metadata.
- `Models/CapturedImage.swift` distinguishes camera captures from `photoLibrary` imports before storage.
- `Models/FieldObservation.swift` stores human and AI observable field features without rock or mineral classification.
- `Models/AIAnalysis.swift` defines the local AI decision result shape.
- `Models/SaveSampleDraft.swift` owns editable Save Sample form state and the linked persisted capture/analysis references.
- `Services/ImageStorageService.swift` persists capture files under Application Support.
- `Services/FieldObservationStore.swift` persists local observation JSON and supports export packages without embedding image bytes.
- `Networking/APIClient.swift` owns JSON requests and decoding.
- `Networking/APIEndpoint.swift` maps backend contract paths.
- `DTOs/DTOModels.swift` mirrors backend DTOs.
- `Repositories/GeoLensRepository.swift` defines repository abstraction.
- `Repositories/MockRepository.swift` returns deterministic local DTO data.
- `Repositories/RemoteRepository.swift` wraps the backend API client.

`localBackend` is the default development configuration so microscope
validation calls `POST /analysis/field-observation` through
`RemoteAIAnalyzer`. `localMock` and `localMockCapture` remain available for
offline demos and keep `MockAIAnalyzer`.

Runtime override for an Xcode scheme:

```text
GEOLENS_APP_CONFIGURATION=localMock
GEOLENS_APP_CONFIGURATION=localBackend
```

## Backend URL Configuration

All iOS backend routing lives in `Config/AppConfiguration.swift` through
`BackendEnvironment`:

- `simulator`: defaults to `http://127.0.0.1:8010`.
- `developmentTunnel`: physical iPhone Debug builds require `GEOLENS_BACKEND_URL`.
- `production`: Release builds use `GEOLENS_BACKEND_URL` when set, otherwise `https://api.geolens.ai`.

`APIClient` receives only `AppConfiguration.backendBaseURL`, so changing
backend hosts does not require source edits.

### Development Tunnel Workflow

Run the backend locally:

```bash
cd backend
source .venv/bin/activate
uvicorn app.main:app --host 127.0.0.1 --port 8010 --reload
```

In another shell, start a tunnel to that local backend. With Cloudflare Tunnel,
once `cloudflared` is available on your machine:

```bash
cloudflared tunnel --url http://127.0.0.1:8010
```

Copy the generated HTTPS URL, for example
`https://xxxxx.trycloudflare.com`.

Set exactly one iOS configuration value:

```bash
cp app-ios/Development.xcconfig.example app-ios/Development.xcconfig
```

Edit `app-ios/Development.xcconfig`:

```text
GEOLENS_BACKEND_URL = https:/$()/xxxxx.trycloudflare.com
GEOLENS_DEVELOPMENT_TEAM = YOUR_APPLE_TEAM_ID
```

Note: xcconfig treats `//` as a comment, so use `https:/$()/` before the host.
The team ID is optional and is only needed for physical-device code signing.
`Development.xcconfig` is ignored so neither value is committed.

Alternatively, edit the `GeoLensAI` scheme, open `Run > Arguments`, enable
`GEOLENS_BACKEND_URL`, and set:

```text
GEOLENS_BACKEND_URL=https://xxxxx.trycloudflare.com
```

Launch Xcode, run the app on an iPhone, capture a photo, and choose Analyze.
The phone talks to the HTTPS tunnel URL, not your Mac's LAN IP. When the tunnel
URL changes, update only `GEOLENS_BACKEND_URL`.

To point at production without code changes, use the same key:

```text
GEOLENS_BACKEND_URL=https://api.geolens.ai
```

Physical iPhone Debug builds reject localhost, `127.0.0.1`, and non-HTTPS
backend URLs. The simulator may use the localhost default. The app prints the
active backend environment and URL at startup in the Xcode console.

Run the backend locally with `OPENAI_API_KEY` set. The iOS app only talks to the
GeoLens backend; it never stores or sends an OpenAI API key.

## Current Scope

- Scan-first UI scaffold is in place.
- Scan Session state links Capture -> Analyze -> Decide -> Save Sample.
- `AIAnalyzer` is the analysis abstraction; `MockAIAnalyzer` returns deterministic decision support without uploading images, and `RemoteAIAnalyzer` calls the backend analysis endpoint.
- Save Sample edits and validates a draft, then persists it through `GeoLensRepository.saveSample(_:)`.
- Remote save creates the sample with `POST /samples`, uploads only its linked `StoredCapturedImage` file, and persists the existing AI decision and full field observation without rerunning analysis.
- Mock save keeps the same repository contract for offline mode, and successful saves automatically open the newly created Sample Detail in the Samples tab.
- Save Sample project selection loads through `GeoLensRepository.listProjects()` and writes a real `project_id` into the create request.
- Samples list and Sample Detail load through the repository.
- Analysis uses the configured analyzer for active captured photos; Report Preview reads through the repository.
- Camera capture MVP uses `CaptureProvider` with AVFoundation on device and mock capture in Simulator.
- Scan can import one image from Photos as a secondary path; imported photos are persisted through `ImageStorageService` and enter the same review, observation, analysis, and Save Sample flow.
- Capture mode supports Rock, Microscope, and Macro; Microscope stores a default `200x` magnification in `CaptureMetadata`.
- Photo Review supports pinch zoom, double-tap zoom, and pan before analysis.
- Captured photos create a local `CapturedImage`, persist as `StoredCapturedImage`, and are referenced by `ScanSession`; remote analyzer mode uploads the stored image file to the backend only.
- Every captured photo creates a local `FieldObservation` linked by image ID. Human notes are editable before analysis and are not overwritten by mock AI updates.
- Sample Detail shows the local observation when present and falls back to the backend-persisted observation for surface, texture, reflective particles, AI summary, and recommended action.
- Observation export is local JSON containing `FieldObservation`, `CaptureMetadata`, and a `StoredCapturedImage` reference only.
- No login, direct iOS API key, direct external AI API call, or model training is included. OpenAI credentials stay on the backend.
