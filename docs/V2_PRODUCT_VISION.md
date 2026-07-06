# GeoLens AI V2 Product Vision

## Positioning

GeoLens AI v2 shifts from a sample management app to a field AI geologist:

> Open the app in the field, scan a rock or microscope image, get an AI initial
> read, decide whether to save it as a sample, then produce a field summary.

The core product promise is fast field decision support. The sample database
remains important, but it becomes the durable record created after a scan is
worth saving.

## V1 vs V2

### V1: Sample-first

- Primary mental model: manage samples.
- Main user action: create or inspect sample records.
- AI, reports, lab results, and feedback live under a sample.
- Best suited for database validation and backend contract completion.

### V2: Scan-first

- Primary mental model: field assistant.
- Main user action: scan rock or microscope image.
- AI result is the first decision point.
- Save Sample is a downstream action after AI review.
- Reports become field summaries / exports rather than a separate document
  management workflow.

## Core Workflow

```text
Open App
  -> Today's Field Mission
  -> Quick Scan
  -> AI Initial Read
  -> Save Sample
  -> Field Summary / Report
```

Short form:

```text
Scan -> Analyze -> Save Sample -> Report
```

## Product Principles

- Scan-first: the fastest path should be starting a scan.
- AI as decision support: AI output guides field decisions but is not a final
  assay.
- Save only what matters: not every scan has to become a sample.
- Samples remain the archive: saved samples are durable records and keep the
  backend contract stable.
- Reports are field summaries: export and communication, not a complex PDF
  template system yet.

## What Stays Stable

- Backend runtime behavior.
- Database schema.
- API contract.
- DTO models.
- API client.
- MockRepository / RemoteRepository switching.
- Existing sample, AI result, report, lab result, and feedback entities.

## What Changes First

- iOS navigation hierarchy.
- Home becomes mission control.
- Scan becomes a primary entry point.
- AI becomes a first-level review workspace.
- Sample list becomes saved sample archive.
- Report preview becomes field summary / export.

## Out Of Scope For This Pass

- Auth.
- Real camera integration.
- External AI API integration.
- Backend schema changes.
- Backend route behavior changes.
- Model training or feedback learning loop.
- Full PDF layout engine.
