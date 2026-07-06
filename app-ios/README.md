# GeoLens AI iOS

SwiftUI scaffold for the GeoLens AI v2 scan-first product direction.

The app is now organized around the field workflow:

```text
Home -> Scan -> AI Field Read -> Save Sample -> Field Summary
```

## Run In Simulator

1. Open `app-ios/GeoLensAI.xcodeproj` in Xcode.
2. Select the `GeoLensAI` scheme.
3. Pick an iPhone Simulator.
4. Press Run.

## Main Navigation

- Home: mission control and today's field mission.
- Scan: primary scan/camera placeholder and scan-first workflow.
- AI: AI field read workbench and review queue.
- Samples: saved sample archive.
- Reports: field summaries and export previews.

Settings is a secondary utility screen reachable from Mission Control.

## Current Screens

- Home / Mission Control
- Scan workspace
- AI Workbench
- AI Result detail
- Save Sample form scaffold
- Samples list
- Sample Detail
- Report dashboard
- Report Preview / Field Summary
- Settings

## Data Layer

- `Config/AppConfiguration.swift` controls mock vs remote mode.
- `Models/ScanSession.swift` owns transient scan session state for the v2 mock flow.
- `Models/SaveSampleDraft.swift` owns local Save Sample form state before backend create exists.
- `Networking/APIClient.swift` owns JSON requests and decoding.
- `Networking/APIEndpoint.swift` maps backend contract paths.
- `DTOs/DTOModels.swift` mirrors backend DTOs.
- `Repositories/GeoLensRepository.swift` defines repository abstraction.
- `Repositories/MockRepository.swift` returns deterministic local DTO data.
- `Repositories/RemoteRepository.swift` wraps the backend API client.

Mock mode remains the default for stable demos. Supported read-only flows can
route through the backend by switching `AppConfiguration.current` to
`localBackend`.

## Current Scope

- Scan-first UI scaffold is in place.
- Scan Session mock state links Scan -> AI Field Read -> Save Sample.
- Save Sample can edit, validate, save, clear, and reload a local draft in app state.
- Save Sample includes a review / confirmation step with a future `POST /samples` payload preview.
- Save Sample project selection loads through `GeoLensRepository.listProjects()` and writes a real `project_id` into the preview.
- Confirm & Save creates samples through `GeoLensRepository.createSample()` from a ready payload preview.
- Samples list and Sample Detail load through the repository.
- AI Result and Report Preview read through the repository.
- Camera capture remains a placeholder.
- Save Sample create wiring supports mock mode and remote `POST /samples`; no other create/update flows are wired yet.
- No login, real camera capture, external AI API, or model training is included.
