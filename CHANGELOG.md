# Changelog

All notable changes to GeoLens AI are documented here. The project follows
[Semantic Versioning](https://semver.org/) and keeps unreleased work at the top.

## [Unreleased]

## [0.2.0-alpha.1] - 2026-07-10

### Added

- Backend `POST /analysis/field-observation` multipart endpoint with structured
  field-observation responses.
- Versioned observation prompt, OpenAI Responses API service, development-only
  debug traces, and focused backend tests.
- iOS camera capture, Photo Library import, local image persistence, and
  zoomable review.
- Rock, microscope, and macro capture metadata plus local human observation
  notes and JSON export.
- Mock and remote AI analyzers for the Capture -> Analyze -> Decide -> Save
  workflow.
- Shared non-secret iOS build configuration with ignored machine-local
  backend URL and signing-team overrides.
- Documented GitHub flow, branch naming, Conventional Commits, checks, and
  release procedure.

### Changed

- The iOS development configuration now defaults to the local backend for
  field-observation validation; offline mock modes remain available.
- Local backend examples use port `8010` consistently.
- iOS version is aligned to `0.2.0` build `2`, and the backend package uses the
  PEP 440 pre-release version `0.2.0a1`.

### Security

- OpenAI credentials remain backend-only.
- Local Xcode tunnel URLs and Apple signing-team values are excluded from
  version control.

## [0.1.0-alpha.1] - 2026-07-06

First showcase-ready alpha snapshot for GeoLens AI.

### Backend

- Projects
- Samples
- Photos
- AI Results
- Reports
- Lab Results
- Feedback
- Alembic initial schema
- API contract documentation
- OpenAPI metadata polish
- pytest coverage for implemented modules

### iOS

- UI Scaffold
- Repository
- Sample List
- Sample Detail
- AI Result
- Report Preview
- Mock / remote repository switching
- DTO models aligned with the backend contract

### Known Limitations

- No Auth module yet.
- iOS create/update flows are not connected yet.
- Camera screen is still a placeholder.
- AI Analyze is deterministic mock decision support, not a final assay.
- Report PDF generation is currently metadata/stub only.
- Lab Result and Feedback iOS detail flows are not fully connected yet.
- No production deployment or CI pipeline is included yet.

[Unreleased]: https://github.com/zhenyuanjun/GeoLens-AI/compare/v0.2.0-alpha.1...HEAD
[0.2.0-alpha.1]: https://github.com/zhenyuanjun/GeoLens-AI/compare/v0.1.0-alpha.1...v0.2.0-alpha.1
[0.1.0-alpha.1]: https://github.com/zhenyuanjun/GeoLens-AI/releases/tag/v0.1.0-alpha.1
