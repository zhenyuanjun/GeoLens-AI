# GeoLens AI iOS

SwiftUI development MVP for the GeoLens AI v2 scan-first product direction.

The app is organized around a dashboard plus one scan-first workflow:

```text
Home
  -> Scan
  -> Analysis
  -> Decision
  -> Save
  -> Reports
```

Save also opens the durable record in the Samples archive.

## Run In Simulator

From the repository root, prepare the backend and its best available exposure
provider first:

```bash
OPENAI_API_KEY="sk-..." ./dev.sh
```

The default `auto` mode creates/activates the backend virtual environment,
applies migrations, starts FastAPI, tries LAN then Cloudflare then ngrok, and
updates the ignored `app-ios/Development.xcconfig` only after `/health` and
`/docs` pass. No URL copying is required.

Then:

1. Open `app-ios/GeoLensAI.xcodeproj` in Xcode.
2. Select the `GeoLensAI` scheme.
3. Pick an iPhone Simulator or connected iPhone.
4. Press Run.

## Main Navigation

- Home: a first-step explanation, current progress, recent activity, and the next recommended action.
- Scan: the only camera, microscope/macro capture, Photos import, and photo-review workspace.
- Analysis: the active scan session, pending analysis, analysis status, and decisions waiting for review.
- Samples: repository-backed saved-sample search, filtering, and detail only.
- Reports: the primary home for current and saved structured AI reports.

Settings is a secondary reference screen reachable from Home.

## Current Screens

- Home
- Scan workspace
- Analysis Workbench
- AI Result detail
- Save Sample form with repository-backed persistence
- Samples list
- Sample Detail
- AI Reports dashboard
- Structured AI Report detail
- Settings

## Data Layer

- `Config/AppConfiguration.swift` controls mock vs remote data, capture, and AI analyzer modes.
- `Models/ScanSession.swift` owns transient scan session and local AI analysis state.
- `Models/CaptureMetadata.swift` stores capture mode, timestamp, device model, orientation, and optional magnification for microscope readiness.
- `Models/StoredCapturedImage.swift` stores the durable local image reference and capture metadata.
- `Models/RepresentativeImage.swift` projects the existing first sample photo or active stored capture as a cover without copying image data.
- `Models/CapturedImage.swift` distinguishes camera captures from `photoLibrary` imports before storage.
- `Models/FieldObservation.swift` stores human and AI observable field features without rock or mineral classification.
- `Models/AIAnalysis.swift` defines the local AI decision result shape.
- `Models/AIReport.swift` defines the structured, UI-facing report sections.
- `Models/SaveSampleDraft.swift` owns editable Save Sample form state and the linked persisted capture/analysis references.
- `Services/ImageStorageService.swift` persists capture files under Application Support.
- `Services/FieldObservationStore.swift` persists local observation JSON and supports export packages without embedding image bytes.
- `Services/AIReportMapper.swift` maps current scans and persisted AI results into concise report sections without changing the backend contract.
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
- `development`: physical iPhone Debug builds require `GEOLENS_BACKEND_URL`.
- `production`: Release builds use `GEOLENS_BACKEND_URL` when set, otherwise `https://api.geolens.ai`.

`APIClient` receives only `AppConfiguration.backendBaseURL`, so changing
backend hosts does not require source edits.

Physical-device Debug builds accept an RFC1918 LAN HTTP address or any HTTPS
development endpoint. Release builds still require HTTPS and keep the existing
production fallback.

### Development Exposure Providers

The repository-level `./dev.sh` is the authoritative development workflow.
Each provider is isolated under `scripts/providers/` and exposes the same
backend, health, docs, validation, DNS, and failure fields. `APIClient` still
receives only `AppConfiguration.backendBaseURL`; it cannot tell whether that URL
came from LAN, Cloudflare, ngrok, or production.

Choose explicitly or use the default fallback chain:

```bash
./dev.sh --provider lan          # simplest path when Mac and iPhone share Wi-Fi
./dev.sh --provider cloudflare   # Cloudflare Quick Tunnel
./dev.sh --provider ngrok        # ngrok HTTPS endpoint
./dev.sh --provider production   # real backend; local FastAPI is not started
./dev.sh --provider auto         # LAN -> Cloudflare -> ngrok
```

LAN auto-detection uses the Mac's active private IPv4 address. Set
`GEOLENS_IPHONE_IP=<phone-private-ip>` for a strict same-/24 check, or
`GEOLENS_DISABLE_LAN=1` when the phone is on another network. Ngrok needs its
one-time authtoken configuration. Cloudflare reports both local resolver and
`1.1.1.1` results so a blocked `trycloudflare.com` hostname produces an exact
reason and auto mode can continue to ngrok. Without `GEOLENS_IPHONE_IP`, the
LAN check is a Mac-side heuristic: the bootstrap verifies the private address
and endpoints from the Mac but cannot prove that an iPhone can initiate the
connection.

Operational commands are provider-neutral:

```bash
./dev.sh doctor       # provider/backend/health/docs/DNS/fallback conclusion
./dev.sh test         # selected backend connectivity test
./dev.sh logs         # backend and all provider logs
./dev.sh restart      # explicit stop followed by start
./dev.sh stop         # stop every process managed by the bootstrap
```

Do not enable `GEOLENS_BACKEND_URL` in the shared Xcode scheme: runtime scheme
variables override `Development.xcconfig` and can leave the app on an expired
tunnel. `./dev.sh doctor` reports this condition and other URL mismatches.

The ignored xcconfig may still contain `GEOLENS_DEVELOPMENT_TEAM` for physical
device signing; bootstrap URL updates preserve that setting. Provider URLs are
written in xcconfig-safe form, including LAN HTTP. A failed provider never
overwrites the last validated URL, and processes stay available for diagnosis
until `./dev.sh stop`. The OpenAI key and tunnel credentials stay in the shell
or ignored `.env` file and are never copied into the iOS app.

## Current Scope

- The scan-first five-tab UI and core capture-to-save flow are in place.
- Scan Session state links Capture -> Analyze -> Decide -> Save Sample.
- `AIAnalyzer` is the analysis abstraction; `MockAIAnalyzer` returns deterministic decision support without uploading images, and `RemoteAIAnalyzer` calls the backend analysis endpoint.
- Save Sample edits and validates a draft, then persists it through `GeoLensRepository.saveSample(_:)`.
- Remote save creates the sample with `POST /samples`, uploads only its linked `StoredCapturedImage` file, and persists the existing AI decision and full field observation without rerunning analysis.
- Mock save keeps the same repository contract for offline mode, and successful saves automatically open the newly created Sample Detail in the Samples tab.
- Save Sample project selection loads through `GeoLensRepository.listProjects()` and writes a real `project_id` into the create request.
- Samples list and Sample Detail load through the repository.
- Analysis uses the configured analyzer for active captured photos; Reports maps the current session and repository-backed saved AI results into one structured viewing area.
- The structured AI report is a UI-facing projection. It is not written to the
  backend `reports` table and does not generate or export a PDF yet.
- Camera capture MVP uses `CaptureProvider` with AVFoundation on device and mock capture in Simulator.
- Scan can import one image from Photos as a secondary path; imported photos are persisted through `ImageStorageService` and enter the same review, observation, analysis, and Save Sample flow.
- Capture mode supports Rock, Microscope, and Macro; Microscope stores a default `200x` magnification in `CaptureMetadata`.
- Photo Review supports pinch zoom, double-tap zoom, and pan before analysis.
- Captured photos create a local `CapturedImage`, persist as `StoredCapturedImage`, and are referenced by `ScanSession`; remote analyzer mode uploads the stored image file to the backend only.
- Every captured photo creates a local `FieldObservation` linked by image ID. Human notes are editable before analysis and are not overwritten by mock AI updates.
- Samples and Reports load the first existing sample photo as a thumbnail, while Sample Detail and structured AI Report use it as a large visual anchor with a graceful no-image placeholder.
- Sample Detail shows the local observation when present and falls back to the backend-persisted observation for visible surface, texture, grain, color, particle, vein, fracture, and crystal-boundary fields.
- Structured AI reports follow a first-reader hierarchy: Quick Summary, What the Photo Shows, Possible Interpretation, What to Do Next, How AI Reached This, and Evidence and Limits.
- Observation export is local JSON containing `FieldObservation`, `CaptureMetadata`, and a `StoredCapturedImage` reference only.
- Field Setup displays the current photo and measurement defaults as a read-only
  reference.
- No login, direct iOS API key, direct external AI API call, or model training is included. OpenAI credentials stay on the backend.
- No iOS unit or UI test target is present; the current iOS validation is a
  Simulator compile check.
