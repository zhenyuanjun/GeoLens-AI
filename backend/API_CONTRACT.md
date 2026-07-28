# GeoLens AI Backend API Contract

This document summarizes the current FastAPI contract for the backend MVP.
It mirrors the PRD and database schema v0.1 naming where those documents define
entities and fields. Runtime OpenAPI remains available from the app at
`/openapi.json` and the interactive docs at `/docs`.

## Conventions

- Successful collection reads return JSON arrays.
- Successful creates return `201` with the created resource.
- Successful updates return `200` with the updated resource.
- Successful deletes return `204` with no response body.
- Domain errors use FastAPI's default shape: `{"detail": "Message"}`.
- Request validation errors use FastAPI's default `422` validation error shape.
- `/openapi.json` declares common `400`, `404`, and `422` responses with
  examples for domain errors used by the route handlers.
- Nested sample routes use the path shape from the schema document:
  `/samples/{id}/...`.

## Health

| Method | Path | Request | Response | Notes |
| --- | --- | --- | --- | --- |
| GET | `/health` | none | object | Basic service health check. |

## Projects

| Method | Path | Request | Response | Status |
| --- | --- | --- | --- | --- |
| GET | `/projects` | none | `list[ProjectRead]` | 200 |
| POST | `/projects` | `ProjectCreate` | `ProjectRead` | 201 |
| GET | `/projects/{project_id}` | none | `ProjectRead` | 200 |
| PATCH | `/projects/{project_id}` | `ProjectUpdate` | `ProjectRead` | 200 |
| DELETE | `/projects/{project_id}` | none | none | 204 |

`POST /projects` checks that `user_id` exists. Missing users return `404`
with `{"detail": "User not found"}`.

## Samples

| Method | Path | Request | Response | Status |
| --- | --- | --- | --- | --- |
| GET | `/samples` | optional `project_id` query | `list[SampleRead]` | 200 |
| POST | `/samples` | `SampleCreate` | `SampleRead` | 201 |
| GET | `/samples/{sample_id}` | none | `SampleRead` | 200 |
| PATCH | `/samples/{sample_id}` | `SampleUpdate` | `SampleRead` | 200 |
| DELETE | `/samples/{sample_id}` | none | none | 204 |

`POST /samples` checks that `project_id` exists. Missing projects return
`404` with `{"detail": "Project not found"}`.

`DELETE /samples/{sample_id}` is the single delete operation for a saved
sample and its derived data. It cascade deletes linked photos, AI results,
reports, lab results, tags, feedback, and locally stored sample images.

## Sample Photos

| Method | Path | Request | Response | Status |
| --- | --- | --- | --- | --- |
| POST | `/samples/{id}/photos` | `SamplePhotoCreate` | `SamplePhotoRead` | 201 |
| POST | `/samples/{id}/photos/upload` | multipart image and photo metadata | `SamplePhotoRead` | 201 |
| GET | `/media/samples/{sample_id}/{filename}` | none | image file | 200 |
| GET | `/samples/{id}/photos` | none | `list[SamplePhotoRead]` | 200 |
| DELETE | `/photos/{photo_id}` | none | none | 204 |

Sample photo create and list routes check that the parent sample exists.
Missing samples return `404` with `{"detail": "Sample not found"}`.
The upload route stores the received image under `SAMPLE_IMAGE_ROOT` (default
`data/sample-images`) and writes its backend media path to the sample photo.

## AI Results

| Method | Path | Request | Response | Status |
| --- | --- | --- | --- | --- |
| POST | `/samples/{id}/analyze` | none | `AIResultRead` | 201 |
| POST | `/samples/{id}/ai-results` | `AIResultCreate` | `AIResultRead` | 201 |
| GET | `/samples/{id}/ai-results` | none | `list[AIResultRead]` | 200 |

Analyze checks that the sample exists before creating an AI result. Current
analysis is deterministic mock output and decision support only. It is not a
final assay or lab result.

`POST /samples/{id}/ai-results` stores a result that was already produced by
field-observation analysis. It does not invoke the model. In addition to the
existing AI result fields, it preserves `summary`, `confidence_score`,
`recommendation`, `should_save`, `reason`, `analyzed_at`, and the complete
`field_observation` JSON linked to the new sample.

`minerals_json` follows the schema document style:

```json
{
  "predictions": [
    {"name": "Quartz", "confidence": 0.88}
  ]
}
```

## Field Observation Analysis

| Method | Path | Request | Response | Status |
| --- | --- | --- | --- | --- |
| POST | `/analysis/field-observation` | multipart image, optional `field_observation`, optional `capture_metadata` | `FieldObservation` | 200 |

`image` is required and must use an `image/*` content type. `field_observation`
and `capture_metadata` are optional multipart form fields containing JSON. The
response uses the iOS `FieldObservation` camelCase JSON shape, including
`observationID`, `imageID`, `captureMode`, `dominantColors`, `aiSummary`,
`recommendedAction`, and ISO-8601 `createdAt` / `updatedAt` timestamps.

This route calls the OpenAI Responses API through the isolated backend service
layer. It requires `OPENAI_API_KEY` in the process environment and never accepts
API credentials from the request.

## Reports

| Method | Path | Request | Response | Status |
| --- | --- | --- | --- | --- |
| POST | `/samples/{id}/reports` | `ReportCreate` | `ReportRead` | 201 |
| GET | `/samples/{id}/reports` | none | `list[ReportRead]` | 200 |

Report creation checks that the sample exists and that `generated_by` refers to
an existing user. Current report support stores metadata and `report_url`; PDF
generation is a stub and not a template engine.

The iOS structured AI Report screen is separate from this endpoint. It derives
a presentation model from an active scan or from repository-backed sample and
AI-result data; it does not create a backend `Report` record.

## Lab Results

| Method | Path | Request | Response | Status |
| --- | --- | --- | --- | --- |
| POST | `/samples/{id}/lab-results` | `LabResultCreate` | `LabResultRead` | 201 |
| GET | `/samples/{id}/lab-results` | none | `list[LabResultRead]` | 200 |

Lab results check that the sample exists. `result_json` is intentionally
flexible JSON for assay or verification data already represented in the schema.

## Feedback

| Method | Path | Request | Response | Status |
| --- | --- | --- | --- | --- |
| POST | `/samples/{id}/feedback` | `FeedbackCreate` | `FeedbackRead` | 201 |
| GET | `/samples/{id}/feedback` | none | `list[FeedbackRead]` | 200 |

Feedback creation checks that the sample exists and that `created_by` refers to
an existing user. When `ai_result_id` is provided, it must exist and belong to
the same sample. Feedback stores metadata only; it does not trigger training,
learning, or automatic correction.

## Schema Notes

- Entity names match the database schema: `Project`, `Sample`, `SamplePhoto`,
  `AIResult`, `Report`, `LabResult`, and `Feedback`.
- Field names match the implemented database schema, including
  `minerals_json`, `result_json`, `corrected_minerals_json`, and
  `economic_potential`.
- Create schemas omit server-controlled fields such as `id`, `sample_id`, and
  `created_at`, except where a parent or actor reference is required.
- Read schemas include server-controlled identifiers and timestamps.
- Update schemas currently exist only for `Project` and `Sample`.

## Known Non-Goals In Current Contract

- No Auth API is implemented yet; actor fields such as `created_by` and
  `generated_by` are supplied by the client and checked against existing users.
- No model training, feedback learning loop, or assay inference engine is part
  of this contract.
- No real PDF layout engine is part of the Reports module yet.
