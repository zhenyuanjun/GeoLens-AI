# GeoLens AI V2 Information Architecture and User Flow

## Navigation Model

The SwiftUI app uses five primary tabs:

1. Home
2. Scan
3. Analysis
4. Samples
5. Reports

Settings is a secondary screen opened from Home. Save Sample, AI Validation,
Sample Detail, and AI Report Detail are navigation destinations within the
primary workflow.

## Primary Screens

### Home / Mission Control

Home orients the user and routes into active work. It displays an active scan
session when one exists, session-derived queue counts, recent sample activity,
quick actions, and the link to Settings. The queue values are app-session UI
state; they are not a synchronized backend job queue.

### Scan

Scan is the sole capture workspace. It supports:

- AVFoundation camera preview and capture on physical devices.
- Deterministic mock capture in Simulator.
- One-image import from Photos.
- Rock, microscope, and macro capture modes.
- Local image persistence and zoomable review.
- Editable human notes stored in a local `FieldObservation`.
- Retake/start-over and continuation into Analysis.

Microscope mode currently records a default `200x` metadata value. The app does
not control a microscope attachment or calibrate scale.

### Analysis

The Analysis Workbench displays the active `ScanSession` and its analysis
status. It opens AI Validation to run or review the configured `AIAnalyzer`.

### Samples

Samples is the repository-backed archive. It lists, searches, and filters
sample records and opens Sample Detail. Sample Detail loads photos, AI results,
lab results, and local or backend-persisted field-observation information.

### Reports

Reports has two sources:

- Current Analysis: an in-session `AIReport` derived from the active analyzed
  `ScanSession`.
- Saved Reports: repository-backed samples enriched with their latest available
  AI result and mapped into the same report model.

The report view is structured, read-only decision support. It does not create a
backend report row, generate a PDF, or export a document.

## Secondary Screens

### AI Validation

AI Validation compares human notes and observable features with the AI result,
shows confidence and evidence, and presents three explicit human decisions:

- Keep Sample
- Retake
- Discard

The screen also links to the current structured AI report.

### Save Sample

`NewSampleView` converts the selected scan into a sample. It loads projects
through the repository, seeds editable values from the scan session, validates
required fields, previews the payload, and submits through
`GeoLensRepository.saveSample(_:)`.

### Sample Detail

Sample Detail displays the durable record: overview metadata, stored photo,
field observation, AI result, and lab-result summary. Local observation JSON can
be exported with capture metadata and a stored-image reference; the image bytes
are not embedded in that JSON.

### AI Report Detail

`AIReportView` renders summary, observations, possible mineral candidates,
geological interpretation, economic-potential screening, recommended next
steps, analytical methods, confidence, evidence, limitations, and capture
context. The mapper uses cautious fallbacks when fields are missing.

### Settings

Settings currently displays field setup, device, and export-related rows. These
values are not editable or persisted yet.

## Product Flow

```text
Home
  |
  v
Scan
  |
  v
Analysis
  |
  v
Decision (Keep / Retake / Discard)
  |
  v
Save
  |
  +--> Samples archive
  |
  v
Reports
```

Reports can also be opened from AI Validation before Save, and saved reports
can be opened later from the Reports tab.

## Technical Flow

```text
SwiftUI View
  -> ViewModel / environment store
  -> GeoLensRepository
  -> APIClient
  -> FastAPI backend
```

Not every operation traverses the entire chain:

- Camera capture, image storage, scan sessions, draft editing, and observation
  JSON persistence are local iOS concerns.
- Remote repository reads and sample persistence use `APIClient` and FastAPI.
- `RemoteAIAnalyzer` uses the same `APIClient` directly for the multipart field
  observation endpoint because analysis is an analyzer concern, not a sample
  repository read.
- `AIReportMapper` derives UI state locally and does not call the backend.

## Scan Session State

`ScanSessionStore` owns transient workflow continuity:

```text
CaptureView
  -> ImageStorageService saves StoredCapturedImage
  -> FieldObservationStore saves the initial human observation
  -> ScanSessionStore.startCapturedScan(...)
  -> AIWorkbenchView presents the session
  -> AIResultView runs/reviews AIAnalyzer
  -> ScanSession is updated with AIAnalysisResult
  -> NewSampleView seeds SaveSampleDraftStore
```

`ScanSession` is app-only state, not a backend entity. Simulator and offline
paths can construct deterministic mock sessions, while device capture constructs
sessions from stored images and observations.

## AI Analysis Flow

`AppConfiguration` chooses one `AIAnalyzer` implementation:

- `MockAIAnalyzer` validates the stored image and returns deterministic field
  decision support.
- `RemoteAIAnalyzer` sends image bytes, `FieldObservation`, and
  `CaptureMetadata` to `POST /analysis/field-observation`.

The backend service calls the OpenAI Responses API with a versioned,
observation-first prompt and a strict `FieldObservation` schema. It preserves
the observation identity and human notes, normalizes low-signal responses,
retries transient provider errors, and maps timeout/provider/parse failures to
HTTP errors. Credentials remain on the backend.

## Save and Persistence Flow

```text
SaveSampleDraftStore.confirmReady()
  -> SaveSampleSubmissionViewModel
  -> GeoLensRepository.saveSample(...)
```

Remote persistence is a short transaction-like client workflow:

1. Validate the linked local image exists.
2. `POST /samples` using the existing `SampleCreate` contract.
3. If present, upload the linked image to
   `POST /samples/{id}/photos/upload`.
4. If present, persist the already-computed AI result and complete field
   observation to `POST /samples/{id}/ai-results`.
5. If a linked write fails, attempt `DELETE /samples/{id}` to remove the partial
   record, then surface the original error.
6. On success, link the local observation to the created sample and open Sample
   Detail.

The AI model is not rerun during Save.

## Mock and Remote Repositories

Both repositories implement `GeoLensRepository`:

- `MockRepository` supplies deterministic projects, samples, photos, AI results,
  report metadata, lab results, and feedback. New samples and their linked photo
  and AI result are retained in memory for the app process.
- `RemoteRepository` translates repository methods into JSON or multipart
  backend calls and implements the multi-step Save workflow.

Views and view models depend on the protocol, so the UI does not branch on mock
versus remote data. `AppConfiguration.current` defaults to `localBackend`;
`localMock` and `localMockCapture` are explicit offline alternatives.

## Development Exposure Flow

```text
./dev.sh --provider auto
  -> start and validate local FastAPI
  -> LANProvider
  -> CloudflareProvider on LAN failure
  -> NgrokProvider on Cloudflare failure
  -> write validated URL to Development.xcconfig
  -> AppConfiguration -> APIClient
```

The app knows only the resulting URL. Provider detection, DNS checks, process
ownership, health/docs probes, logging, fallback reasons, and cleanup live in
the shell tooling. Production is excluded from auto mode and retains the
existing `https://api.geolens.ai` fallback.

## Current Boundaries

- Auto-LAN cannot make a network request from the iPhone. Without
  `GEOLENS_IPHONE_IP`, it assumes the active private Mac interface is shared by
  the phone; with the variable, it performs a conservative same-`/24` check.
- One scan session holds one persisted image.
- Reports are derived UI models, not backend report generation.
- Settings is not a persisted configuration system.
- Authentication, cross-device sync identity, complete lab/feedback editing,
  and automated iOS unit/UI tests remain future work.
