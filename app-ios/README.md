# GeoLens AI iOS Scaffold

This is the SwiftUI UI scaffold for the GeoLens AI MVP. It uses local mock data
only and does not call the backend yet.

## Run In Simulator

1. Open `app-ios/GeoLensAI.xcodeproj` in Xcode.
2. Select the `GeoLensAI` scheme.
3. Pick an iPhone Simulator.
4. Press Run.

## Current Screens

- Home / Dashboard
- Samples list
- New Sample form
- Sample Detail
- Capture placeholder
- AI Result placeholder
- Report Preview placeholder
- Settings

## Current Scope

- Bottom tab navigation is in place.
- Sample cards and detail sections use mock data.
- Camera, AI, report, lab, and feedback-related UI are visual placeholders.
- No login, API integration, real camera capture, or model training is included.

## Data Layer Scaffold

- `Config/AppConfiguration.swift` controls whether the app uses mock or remote data.
- `Networking/APIClient.swift` owns JSON requests, decoding, status handling, and backend base URL use.
- `Networking/APIEndpoint.swift` maps the current backend API contract paths.
- `DTOs/DTOModels.swift` mirrors backend response DTOs.
- `Repositories/GeoLensRepository.swift` defines the repository abstraction.
- `Repositories/MockRepository.swift` returns local DTO data.
- `Repositories/RemoteRepository.swift` wraps `APIClient` for future backend calls.

The current app configuration is `AppConfiguration.localMock`. `SamplesListView`
now loads through `GeoLensRepository.listSamples(projectID:)`, so switching
`AppConfiguration.current` to `localBackend` changes that read-only flow to the
remote repository. Other screens still use static scaffold data until they are
connected incrementally.
