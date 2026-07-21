# Changelog

All notable changes to GeoLens AI are documented here. The project follows
[Semantic Versioning](https://semver.org/) and keeps unreleased work at the top.

## [Unreleased]

### Added

- Provider-neutral development bootstrap with `LANProvider`,
  `CloudflareProvider`, `NgrokProvider`, and `ProductionProvider` modules.
- Automatic LAN -> Cloudflare -> ngrok fallback, provider lifecycle runner,
  shared validation utilities, per-provider runtime state, logs, exact command
  reporting, and explicit cleanup through `./dev.sh stop`.
- Provider-aware `doctor`, connectivity testing, health/docs/DNS diagnostics,
  fallback reasons, and safe `Development.xcconfig` generation after validation.
- Shell unit suites for tunnel URL extraction, DNS/curl error classification,
  provider metadata, and private RFC1918 ranges.
- Structured iOS `AIReport` model, mapper, report dashboard, and detailed report
  view for active analyses and repository-backed saved samples.

### Changed

- Physical-device Debug configuration accepts RFC1918 LAN HTTP endpoints while
  keeping other development hosts on HTTPS and production on HTTPS.
- The shared Xcode scheme no longer defines a backend URL override; generated
  development configuration is the single local URL source.
- Reports now load repository samples and their latest AI results instead of
  showing only deterministic portfolio/export placeholders.
- Documentation now distinguishes in-app structured reports from backend report
  metadata and stub PDF URLs.

### Fixed

- Development no longer depends on Cloudflare Quick Tunnel or
  `trycloudflare.com` DNS availability when LAN or ngrok is usable.
- Failed provider validation preserves backend/provider processes and the last
  validated iOS URL for diagnosis.

### Unchanged

- Backend API contracts and production URL fallback remain unchanged.
- Development providers remain outside `APIClient`; iOS receives one configured
  backend URL regardless of provider.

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
