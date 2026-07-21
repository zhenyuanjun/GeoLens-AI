# GeoLens AI V2 Product Vision

## Positioning

GeoLens AI v2 is a scan-first field decision-support product:

> Capture or import a rock or microscope image, record human observations, get
> an AI-assisted field read, decide whether the evidence is worth preserving,
> save the result as a sample, and review a structured field report.

The app does not claim chemical composition, ore grade, or laboratory certainty.
Its value is faster field triage plus a more consistent record of the evidence
behind each decision.

## Current Product State

The repository contains a functional development MVP:

- A five-tab SwiftUI app for Home, Scan, Analysis, Samples, and Reports.
- AVFoundation camera capture on a physical device and a deterministic capture
  provider in Simulator.
- Photos import, local image persistence, editable human field notes, and local
  observation JSON.
- Mock and backend-powered AI analyzer implementations.
- A human review step with Keep Sample, Retake, and Discard decisions.
- Repository-backed sample creation that can persist the sample, linked image,
  existing AI result, and field observation without rerunning analysis.
- Structured in-app AI reports for the current analysis and saved samples.
- A FastAPI/PostgreSQL backend and a provider-neutral local-development
  bootstrap.

This is still a development MVP. Authentication, production deployment, a PDF
engine, an iOS test target, and a complete lab/feedback workflow are not present.

## V1 and V2

### V1: sample-first foundation

- The main mental model was managing sample records.
- AI results, reports, lab results, and feedback were children of a sample.
- The backend schema, API contract, DTOs, repositories, and early read-only iOS
  views established the data foundation.

### V2: scan-first workflow

- Home is mission control rather than a sample list.
- Scan is the primary field action.
- Analysis and human decision happen before persistence.
- Samples are the durable archive for selected scans.
- Reports translate current or saved analysis data into a readable field view.

## Implemented Core Workflow

```text
Home
  -> Scan
  -> Analysis
  -> Decision
  -> Save
  -> Reports
```

Samples remain the durable archive reached after Save and from the Samples tab.
The report for an active session can also be opened before the sample is saved.

## Product Principles

- Scan first: starting a useful field record should require few steps.
- Human decision in the loop: the user chooses Keep, Retake, or Discard.
- Observation before classification: visible features and image quality come
  before tentative interpretation.
- Decision support only: AI output is not an assay or definitive mineral ID.
- Preserve evidence: selected samples retain metadata, image, human notes, and
  the AI result used for the decision.
- One application contract: mock and remote implementations use the same
  repository and analyzer boundaries.
- Development-provider independence: the app receives a backend URL and does
  not contain LAN, Cloudflare, or ngrok logic.

## Stable Boundaries

The provider work deliberately leaves these production boundaries intact:

- Backend API paths and payload contracts.
- `APIClient` request/decoding behavior.
- `GeoLensRepository` as the iOS data boundary.
- Backend database entities and migrations.
- The production fallback URL `https://api.geolens.ai`.

Development URL generation is isolated to `dev.sh`, provider modules, and the
ignored `app-ios/Development.xcconfig`.

## Current Report Meaning

The iOS AI report is a structured presentation model assembled by
`AIReportMapper`. It includes summary, visible observations, possible minerals,
geological interpretation, economic-potential screening, next steps, analytical
methods, confidence, evidence, limitations, and capture context.

It is not a laboratory result. It is also not yet a persisted backend `Report`
or an exported PDF. The backend report API currently stores only report metadata
and a URL, with stub URL generation when none is supplied.

## Current Non-Goals and Limitations

- Authentication and user sessions.
- Guaranteed mineral identification or elemental/grade estimation from images.
- Direct OpenAI access from iOS; credentials remain backend-only.
- Model training or an automated feedback-learning loop.
- Multiple captured images in one scan session.
- Editable, persisted Settings values.
- Full report persistence, sharing, or PDF export.
- Complete iOS creation flows for projects, lab results, reports, and feedback.
- Production infrastructure, CI, and automated iOS unit/UI tests.

The original v0.1 Word documents in the repository are historical product and
schema inputs. They are not the current implementation specification; use the
Markdown documents and backend OpenAPI contract for current behavior.
