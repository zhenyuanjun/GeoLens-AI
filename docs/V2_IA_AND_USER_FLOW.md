# GeoLens AI V2 Information Architecture And User Flow

## Navigation Model

V2 uses scan-first navigation. Bottom tabs focus on the daily field workflow,
while secondary screens support save, setup, and detailed review.

## Primary Screens

### Home / Mission Control

Purpose: orient the field user at app launch.

Content:

- Today's field mission.
- Quick scan action.
- Recent activity.
- Pending AI, pending save, and pending upload.
- Entry points to scan, AI review, samples, report export, and field settings.

### Scan

Purpose: start the workflow.

Content:

- Rock / microscope scan placeholder.
- Capture settings scaffold.
- Analyze action.
- Save as Sample action.
- Scan -> Analyze -> Save -> Report flow indicator.

### AI

Purpose: first-level AI review workspace.

Content:

- Pending AI review queue.
- Latest AI field reads.
- Decision support cards.
- Links into AI result detail.
- Link back to Scan for another field read.

### Samples

Purpose: saved sample archive.

Content:

- Saved sample cards.
- Save Sample action.
- Links to Sample Detail.
- No longer the primary home screen.

### Reports

Purpose: field summary and export workspace.

Content:

- Ready-to-export summaries.
- Report metadata preview.
- Links to Report Preview.
- Export pipeline status.

## Secondary Screens

### Save Sample

Implemented with the existing `NewSampleView` scaffold and repositioned as a
post-scan save action.

Purpose: convert a meaningful scan into a durable sample record.

### Sample Detail

Purpose: review a saved sample through the scan-first lens.

Sections:

- Scan context.
- Overview.
- Photos.
- AI field read.
- Lab follow-up.
- Field summary / report.

### AI Result Detail

Purpose: inspect the AI decision-support output for a sample or scan.

Sections:

- Likely minerals.
- Texture.
- Grain size.
- Recommendation.
- Decision support notes.
- Save/report next steps.

### Report Preview

Purpose: preview a field summary for export.

Sections:

- Field summary cover.
- Sample metadata.
- AI summary.
- Photos.
- Export metadata.

### Settings

Purpose: configure field defaults and local environment.

Position: secondary utility screen reachable from Mission Control.

## Main User Flow

```text
Home / Mission Control
  -> Quick Scan
  -> Scan Frame
  -> AI Field Read
  -> Save as Sample
  -> Sample Detail
  -> Field Summary / Report
```

## Scan Session Mock State

The iOS app uses a transient `ScanSession` to make the v2 flow feel continuous
before real camera capture or external AI analysis exists.

```text
CaptureView
  -> ScanSessionStore.startMockScan()
  -> AIWorkbenchView displays active session
  -> AIResultView reads session field read
  -> NewSampleView pre-fills local sample draft from session
```

The scan session is app-only state:

- It is not a backend entity.
- It does not change the API contract.
- It does not create database records.
- It can be retried or canceled.
- It is deterministic mock state for the current scaffold.

## Save Sample Local Draft

`NewSampleView` now uses app-only draft state before backend create is wired.

```text
ScanSessionStore.readySession
  -> SaveSampleDraftStore.seed(from:)
  -> ProjectPickerViewModel loads GeoLensRepository.listProjects()
  -> user selects a project UUID
  -> user edits local draft
  -> local validation
  -> SaveSampleDraftStore.beginReview()
  -> payload preview for POST /samples
  -> SaveSampleDraftStore.confirmReady()
  -> GeoLensRepository.createSample()
  -> backend POST /samples in remote mode
```

The local draft includes:

- Sample number.
- Project display value.
- Mine name.
- Collector name.
- Sample type.
- Notes.
- Linked scan session metadata.

This state is retained while the app process is alive, so returning to Save
Sample shows the current local draft. It can be validated, saved locally,
reloaded from the active scan, cleared, or canceled. It does not call the
backend and does not create a database record.

The review step previews the future `POST /samples` request shape using the
backend contract field names:

- `project_id`
- `sample_number`
- `sample_type`
- `mine_name`
- `collector_name`
- `latitude`
- `longitude`
- `gps_accuracy_m`
- `depth_from`
- `depth_to`
- `notes`
- `status`

`project_id` comes from the repository-backed project picker. If no project is
selected, local validation blocks review/ready and explains that the payload
cannot be submitted. Linked scan metadata and AI field read content are
displayed in the review screen, but they are not added to the backend sample
create payload in this scaffold.

## Controlled Sample Create Wiring

Sample creation is now available only after the local draft has a reviewed
payload preview and is confirmed ready. The iOS flow maps the preview to
`SampleCreateRequestDTO`, then calls `GeoLensRepository.createSample()`.

Behavior:

- Mock mode returns a deterministic `SampleDTO` and keeps it in the in-memory
  mock sample list.
- Remote mode sends `POST /samples` with the existing backend `SampleCreate`
  contract.
- Failed creates keep the draft and payload preview available for retry.
- Successful creates mark the scan draft as linked and show the created sample
  with a route to Sample Detail.

## Data And Backend Notes

- No backend runtime behavior changes in this pass.
- No database schema changes.
- No API contract changes.
- iOS continues to use DTOs and repository abstraction.
- Mock mode remains the default demo mode.
- Remote mode remains available for supported read-only flows.
