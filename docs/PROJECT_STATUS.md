# GeoLens AI Project Audit and Status

Audit date: 2026-07-21

This report was produced from the repository source, configuration, tests, and
Git history. It distinguishes implemented behavior from scaffolds and roadmap
items.

## Executive Summary

GeoLens AI is a functional development MVP with a complete scan-to-sample path:
an iPhone user can capture or import a field image, add human notes, request
mock or backend AI decision support, choose whether to keep the evidence, save a
sample with its image and existing AI result, and review the result in Samples
and structured AI Reports.

The iOS app has a coherent SwiftUI/state/repository architecture. The FastAPI
backend persists domain records in PostgreSQL, stores uploaded sample images on
the backend filesystem, and isolates OpenAI Responses API work in a service
layer. Local development now has four exposure providers and automatic
LAN-to-tunnel fallback without embedding provider logic in the app.

The project is not production-ready. It has no authentication, production
deployment/operations configuration, CI, or iOS unit/UI test target. Reports
are readable in-app projections but are not persisted or exported as PDFs.
Settings is display-only, and lab/feedback workflows are incomplete on iOS.

## Major Milestones Completed

Chronology from Git history and the current unreleased work:

1. **2026-07-06 — v0.1 foundation:** FastAPI domain entities/routes, Alembic
   schema, SwiftUI scaffold, DTOs, API client, repositories, and initial sample,
   AI-result, and report views.
2. **2026-07-06 — Save Sample workflow:** end-to-end sample draft and creation
   foundations were added.
3. **2026-07-10 — backend field observation:** multipart image analysis,
   versioned observation-first prompting, strict structured responses, retries,
   debug traces, and focused tests were implemented.
4. **2026-07-10 — iOS capture and decision flow:** real camera capture, Photos
   import, local image/observation storage, mock and remote analyzers, and human
   Keep/Retake/Discard decisions were implemented.
5. **2026-07-17 — five-tab MVP and persistence:** the scan-first tab structure,
   repository-backed reads, linked image upload, and persistence of the existing
   AI/observation result were stabilized.
6. **Current unreleased work — development reliability and reports:** the
   provider-based development bootstrap, RFC1918 physical-device support,
   provider diagnostics/tests, and structured current/saved AI Reports were
   added.

## Current Architecture

### Repository layout

- `app-ios/`: native SwiftUI iOS app, configuration, DTOs, models, networking,
  repositories, services, and screens.
- `backend/`: FastAPI application, SQLAlchemy models, Pydantic schemas,
  service layer, Alembic migrations, and pytest suite.
- `scripts/`: provider runner, provider modules, and tunnel validation helpers.
- `tests/`: standalone shell unit suites for provider/tunnel tooling.
- `docs/`: current product, information architecture, and audit documents.
- `dev.sh`: provider-neutral development orchestrator.

### iOS architecture

`GeoLensAIApp` constructs shared environment objects. `AppRootView` hosts five
tabs and navigation state. SwiftUI screens use view models or observable stores
for state and call protocol abstractions for data/capture/analysis.

```text
SwiftUI
  |
  v
ViewModel / Observable Store
  |
  v
GeoLensRepository
  |
  v
APIClient
  |
  v
FastAPI Backend
```

Capture and analysis have parallel abstractions:

- `CaptureProvider`: `AVCaptureProvider` on device or `MockCaptureProvider` in
  Simulator/offline configuration.
- `AIAnalyzer`: `RemoteAIAnalyzer` for the backend multipart endpoint or
  `MockAIAnalyzer` for deterministic offline decisions.

Local services persist captured files and observation JSON under Application
Support. `ScanSessionStore` and `SaveSampleDraftStore` preserve transient
workflow continuity inside the app process.

### Repository pattern and networking

`GeoLensRepository` defines projects, samples, photos, AI results, reports, lab
results, feedback, analysis, and aggregate sample persistence operations.

- `MockRepository` returns deterministic DTOs and retains newly saved sample
  bundles in memory.
- `RemoteRepository` translates calls to `APIEndpoint` and `APIClient`, including
  JSON and multipart requests.

`AppEnvironment` injects the selected repository. Views therefore do not need
mock/remote conditionals. The development exposure provider is also invisible
to networking: `APIClient` receives only `AppConfiguration.backendBaseURL`.

The provider work does not change `APIClient`. The production endpoint fallback
in `BackendEnvironment` remains `https://api.geolens.ai`. A configured
`GEOLENS_BACKEND_URL` is still considered before that fallback, matching the
pre-existing configuration behavior.

### Backend architecture

FastAPI route modules depend on a SQLAlchemy session and operate on Pydantic
request/response schemas. SQLAlchemy models map users, projects, samples,
photos, AI results, sample tags, reports, lab results, and feedback. PostgreSQL
is the runtime database; tests override it with in-memory SQLite. Alembic owns
schema changes.

Service-layer responsibilities include:

- idempotent development demo user/project bootstrap;
- backend filesystem storage and safe resolution of uploaded sample images;
- versioned prompt construction;
- OpenAI Responses API calls, retries, structured parsing, normalization, and
  development-only debug traces;
- stub report URL construction.

There is no Auth router even though users exist in the schema. Actor UUIDs are
currently supplied by callers and checked where required.

### Product and data flow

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
Decision
  |
  v
Save
  |
  v
Reports
```

The Save step also opens the new record in the Samples archive. Reports can be
opened before Save for the active session or later for repository-backed saved
samples.

### AI analysis flow

1. Capture/import produces a durable local `StoredCapturedImage` and an initial
   `FieldObservation` containing human notes.
2. `ScanSessionStore` creates the active session.
3. The configured analyzer runs. Remote mode uploads the image plus observation
   and capture metadata to `POST /analysis/field-observation`.
4. The backend sends a strict schema request to the OpenAI Responses API and
   returns a normalized `FieldObservation`.
5. iOS maps the response to `AIAnalysisResult`, updates local observation JSON,
   and presents human-versus-AI validation.
6. The user decides to Keep, Retake, or Discard.

The result is explicitly field decision support, not a laboratory assay or
definitive mineral classification.

### Save and report flow

Remote Save creates the sample, uploads the one linked stored image, and
persists the existing AI result plus complete field observation. It does not
reanalyze the image. If a linked write fails, the client attempts to delete the
partially created sample.

The structured `AIReport` is currently an iOS presentation model. It is mapped
from the active scan or a `SamplePreview` enriched with its latest AI result.
The Reports dashboard does not call `POST /samples/{id}/reports`; backend report
records and stub URLs remain a separate API foundation.

## Current Feature Inventory

| Area | Status | Implemented behavior |
| --- | --- | --- |
| Home | Implemented MVP | Mission control, active session, session-derived queues, recent activity, quick navigation |
| Scan | Implemented MVP | Device camera, Simulator mock, Photos import, rock/microscope/macro modes, local persistence, review |
| Analysis | Implemented MVP | Active-session workbench, run/retry state, mock or remote analyzer |
| AI Validation | Implemented MVP | Human/AI comparison, confidence/evidence, Keep/Retake/Discard decisions |
| Decision workflow | Implemented MVP | Explicit user choice; AI does not save automatically |
| Scan Session | Implemented MVP | Transient captured-image/observation/analysis/draft state |
| Save Sample | Implemented MVP | Project picker, validation/review, repository save, linked photo and AI-result persistence |
| Samples | Implemented MVP | Repository list/search/filter and detail loading |
| Reports | Implemented UI foundation | Current and saved structured views; no persistence/PDF/export |
| Settings | Scaffold | Static field/device/export rows; no edits or persistence |
| Mock repository | Implemented | Deterministic reads and in-memory saved bundles |
| Remote repository | Implemented | Backend reads plus multi-request sample persistence |
| Backend integration | Implemented for core flow | Projects/samples/photos/AI results plus field observation; supporting reports/labs/feedback APIs |
| Lab/feedback iOS flow | Partial | Detail reads exist; full create/review workflows are absent |
| Authentication | Not implemented | No login/session API or iOS auth flow |

## Latest Progress

### Provider-based development system

The development exposure architecture is implemented as an orchestrator,
provider runner, common utilities, and isolated provider modules. A provider
module declares metadata and implements `provider_preflight`, `provider_start`,
`provider_validate`, and `provider_stop`.

| Requirement | Repository status |
| --- | --- |
| `dev.sh` provider selector | Implemented for `lan`, `cloudflare`, `ngrok`, `production`, and `auto` |
| `LANProvider` | Implemented; direct RFC1918 URL, no separate process |
| `CloudflareProvider` | Implemented; Quick Tunnel URL discovery, connector/DNS/HTTP validation |
| `NgrokProvider` | Implemented; local agent URL discovery, token/config/DNS/HTTP validation |
| `ProductionProvider` | Implemented; explicit-only remote validation, no local backend |
| Auto fallback | Implemented by declared priority: LAN -> Cloudflare -> ngrok |
| Provider abstraction/runner/common utilities | Implemented in `scripts/provider-runner.sh` and `scripts/providers/common.sh` |
| Automatic xcconfig generation | Implemented after successful provider validation only |
| Health/docs validation | Implemented locally and through the selected provider |
| DNS validation | Implemented for hostname providers; Cloudflare also compares `1.1.1.1` |
| Doctor/fallback diagnostics | Implemented with endpoint/process/config status, exact command, reasons, path, conclusion |
| Logs and process preservation | Implemented; failed processes remain until explicit `./dev.sh stop` |
| RFC1918 device Debug support | Implemented for `10/8`, `172.16/12`, and `192.168/16` HTTP URLs |
| App networking isolation | Implemented; no provider branches in `APIClient` |
| Production fallback | Unchanged at `https://api.geolens.ai` |

One acceptance nuance remains: auto mode cannot directly test reachability from
the iPhone. With `GEOLENS_IPHONE_IP`, LAN preflight checks that the phone and Mac
are on the same conservative `/24`; without it, an active private Mac address is
treated as the same-network signal. Provider HTTP probes originate on the Mac.

### Provider verification differences and boundaries

- “LAN is reachable from the iPhone” is approximated as described above; it is
  not an end-to-end phone-originated probe.
- Local backend `/health` and `/docs` are required for LAN, Cloudflare, and
  ngrok. `ProductionProvider` intentionally skips local startup and validates
  the configured remote production URLs instead.
- LAN's provider-specific endpoint is a private network URL, not a public URL.
  Cloudflare and ngrok validate public HTTPS endpoints.
- The production **fallback** is `https://api.geolens.ai`, but
  `BackendEndpoint.resolve` still gives an explicitly configured
  `GEOLENS_BACKEND_URL` precedence in every build configuration. Because
  `GeoLensAI.xcconfig` optionally includes the ignored development xcconfig for
  both Debug and Release, the source does not strictly enforce “Release always
  ignores development overrides.” This is pre-existing production selection
  behavior and was not changed during the development-tooling work.
- Provider unit tests validate helpers and declarations without launching live
  providers. Live fallback, DNS, and endpoint behavior are covered by manual
  `dev.sh` smoke/doctor commands in the target environment.

### Networking and workflow improvements

- Physical-device Debug now accepts private RFC1918 HTTP URLs while Simulator
  retains localhost and production continues to reject plain HTTP.
- The generated xcconfig is authoritative; the shared scheme no longer carries
  a backend URL environment override.
- Remote Save persists the original analysis rather than invoking a second AI
  call, and attempts compensating cleanup after partial failure.
- Backend URL selection, provider behavior, and credentials remain isolated.

### AI Report foundation

- `AIReport`, `AIReportMapper`, and `AIReportView` establish a reusable report
  presentation layer.
- The dashboard loads samples through the repository, resolves project names,
  enriches records with their latest AI result, and shows the active report.
- The decision screen links directly to Reports.

### Repository and testing improvements

- Mock and remote Save conform to the same aggregate persistence method.
- Uploaded images and existing field observations can be read back in Sample
  Detail.
- Shell suites cover provider metadata, URL extraction, RFC1918 detection, DNS
  parsing, and curl-error classification.
- Backend tests cover route behavior, demo bootstrap, image persistence, AI
  result persistence, prompt rules, OpenAI service normalization/retries, and
  domain validation.

## Development Workflow

The default command is:

```bash
./dev.sh --provider auto
```

For local providers, the bootstrap checks tools and the backend key, creates or
reuses `backend/.venv`, installs dependencies when needed, applies migrations,
starts FastAPI on `0.0.0.0:8010`, verifies local `/health` and `/docs`, and then
tries auto-enabled providers by priority. Only a fully validated provider URL
is written to ignored `app-ios/Development.xcconfig`.

Provider-specific and operational commands are documented in the root and iOS
READMEs. `./dev.sh stop` is intentionally the only normal cleanup path.

## Validation and Test Coverage

Available repository validation:

- Bash syntax checks for `dev.sh`, provider modules, helpers, and shell tests.
- `tests/test_tunnel_url.sh` for trustworthy Cloudflare URL extraction.
- `tests/test_tunnel_validation.sh` for DNS and curl failure classification.
- `tests/test_providers.sh` for the provider contract utilities, RFC1918 ranges,
  and auto/production metadata.
- Backend `pytest` suite using in-memory SQLite and temporary image storage.
- Xcode Simulator build with code signing disabled.
- Live `./dev.sh doctor` and `./dev.sh test` for the selected environment.

Audit run results on 2026-07-21:

- Bash syntax validation: passed.
- Tunnel URL helper suite: 10 passed, 0 failed.
- Tunnel/DNS validation helper suite: 12 passed, 0 failed.
- Provider abstraction suite: 9 passed, 0 failed.
- Backend pytest suite: 59 passed.
- Generic iOS Simulator build with code signing disabled: succeeded. Xcode
  emitted host CoreSimulator-service and metadata warnings, but compilation,
  linking, bundle validation, and the build completed successfully.
- Live external Cloudflare/ngrok/iPhone smoke tests were not run as part of this
  repository-only audit.

Current limitations of validation:

- Shell unit suites do not launch live Cloudflare/ngrok services or simulate the
  full orchestration fallback loop.
- DNS/tunnel availability depends on the developer's network and installed
  tools.
- Only a real iPhone can prove iPhone-to-Mac LAN reachability and camera behavior.
- There is no iOS unit/UI test target and no CI workflow.
- Backend OpenAI tests use controlled fake responses; a live provider call is an
  environment-dependent smoke test.

## Remaining Roadmap

### High priority

- Add authentication, user/session ownership, and secure production identity.
- Add CI for shell tests, backend pytest, and iOS compile validation.
- Add iOS unit tests for configuration, report mapping, repositories, Save
  rollback behavior, and scan/draft state; add a small UI smoke suite.
- Define and implement production deployment, secrets, database backup,
  observability, and media-storage strategy.
- Decide whether structured AI reports should become backend records, PDF/share
  exports, or both, then implement the selected contract deliberately.
- Validate the full physical-device flow on representative Wi-Fi, filtered DNS,
  VPN, Cloudflare, and ngrok environments.

### Medium priority

- Make Settings values editable and persisted.
- Complete iOS lab-result and feedback creation/review workflows.
- Add project creation/selection and stronger empty-state onboarding.
- Add multi-photo scan/sample capture and clearer upload/sync state.
- Make sample Save atomic server-side or provide a dedicated aggregate endpoint
  if partial-failure recovery becomes operationally important.
- Add first-class provider-orchestrator integration tests with fake binaries and
  local HTTP/DNS fixtures.

### Future work

- Team collaboration, roles, audit history, and cross-device sync.
- Report sharing and configurable field templates.
- Offline queueing and conflict-aware synchronization.
- Lab-result feedback loops and dataset governance.
- Calibrated microscope hardware profiles and stronger capture-quality guidance.
- Carefully validated similarity search or model improvements without weakening
  the decision-support safety boundary.
