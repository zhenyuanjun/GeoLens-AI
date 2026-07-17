from fastapi.testclient import TestClient


def _create_sample(
    client: TestClient,
    project_id: str,
    sample_number: str = "00131",
    notes: str = "Dark metallic grains in quartz-rich material",
) -> str:
    response = client.post(
        "/samples",
        json={
            "project_id": project_id,
            "sample_number": sample_number,
            "sample_type": "ore",
            "mine_name": "El Capitan",
            "notes": notes,
            "status": "draft",
        },
    )
    assert response.status_code == 201
    return response.json()["id"]


def test_analyze_sample_creates_ai_result(client: TestClient, project_id: str) -> None:
    sample_id = _create_sample(client, project_id)

    response = client.post(f"/samples/{sample_id}/analyze")

    assert response.status_code == 201
    created = response.json()
    assert created["sample_id"] == sample_id
    assert created["model_name"] == "geolens-mock-vision"
    assert created["model_version"] == "mock-v0.1"
    assert created["minerals_json"] == {
        "predictions": [
            {"name": "Quartz", "confidence": 0.88},
            {"name": "Pyrite", "confidence": 0.79},
            {"name": "Magnetite", "confidence": 0.72},
        ]
    }
    assert created["texture_description"] == "Coarse granular texture with localized metallic luster."
    assert created["grain_size_band"] == "medium to coarse"
    assert "lab verification" in created["recommendation"]
    assert created["economic_potential"] == "medium"
    assert created["confidence_score"] == 0.7967


def test_list_ai_results_for_sample(client: TestClient, project_id: str) -> None:
    sample_id = _create_sample(client, project_id, sample_number="00132")
    created = client.post(f"/samples/{sample_id}/analyze").json()

    response = client.get(f"/samples/{sample_id}/ai-results")

    assert response.status_code == 200
    results = response.json()
    assert len(results) == 1
    assert results[0]["id"] == created["id"]
    assert results[0]["sample_id"] == sample_id


def test_persist_existing_field_analysis_without_rerunning_analysis(client: TestClient, project_id: str) -> None:
    sample_id = _create_sample(client, project_id, sample_number="00132-PERSIST")
    observation_id = "22222222-2222-2222-2222-222222222222"
    image_id = "33333333-3333-3333-3333-333333333333"
    payload = {
        "model_name": "openai-responses",
        "model_version": "geolens-observation-v2-2026-07-09",
        "minerals_json": {"predictions": []},
        "texture_description": "Coarse granular",
        "grain_size_band": "Medium to coarse",
        "evidence_notes": "Reflective particles and crystal boundaries are visible.",
        "recommendation": "Save for XRF follow-up.",
        "confidence_score": 0.83,
        "summary": "Visible coarse grains support keeping this field record.",
        "should_save": True,
        "reason": "The image contains enough observable evidence.",
        "analyzed_at": "2026-07-15T10:02:00Z",
        "field_observation": {
            "observationID": observation_id,
            "sampleID": None,
            "imageID": image_id,
            "captureMode": "microscope",
            "weatheringLevel": "low",
            "moisture": "dry",
            "surfaceCondition": "fresh",
            "texture": "Coarse granular",
            "grainVisibility": "clear",
            "grainSize": "Medium to coarse",
            "sorting": "poor",
            "roundness": "angular",
            "dominantColors": ["gray", "brassy"],
            "reflectiveParticles": True,
            "fracturesVisible": False,
            "veinsVisible": True,
            "crystalBoundariesVisible": True,
            "humanNotes": "North face capture",
            "aiSummary": "Visible coarse grains support keeping this field record.",
            "confidence": 0.83,
            "recommendedAction": "Save for XRF follow-up.",
            "shouldKeepSample": True,
            "observer": "Field user",
            "createdAt": "2026-07-15T10:00:00Z",
            "updatedAt": "2026-07-15T10:02:00Z",
        },
    }

    response = client.post(f"/samples/{sample_id}/ai-results", json=payload)

    assert response.status_code == 201
    created = response.json()
    assert created["sample_id"] == sample_id
    assert created["summary"] == payload["summary"]
    assert created["confidence_score"] == 0.83
    assert created["recommendation"] == payload["recommendation"]
    assert created["field_observation"]["sampleID"] == sample_id
    assert created["field_observation"]["observationID"] == observation_id
    assert created["field_observation"]["dominantColors"] == ["gray", "brassy"]

    listed = client.get(f"/samples/{sample_id}/ai-results").json()
    assert len(listed) == 1
    assert listed[0] == created


def test_analyze_sample_updates_sample_status(client: TestClient, project_id: str) -> None:
    sample_id = _create_sample(client, project_id, sample_number="00133")

    response = client.post(f"/samples/{sample_id}/analyze")

    assert response.status_code == 201
    sample_response = client.get(f"/samples/{sample_id}")
    assert sample_response.status_code == 200
    assert sample_response.json()["status"] == "analyzed"


def test_analyze_requires_existing_sample(client: TestClient) -> None:
    response = client.post("/samples/11111111-1111-1111-1111-111111111111/analyze")

    assert response.status_code == 404
    assert response.json()["detail"] == "Sample not found"


def test_list_ai_results_requires_existing_sample(client: TestClient) -> None:
    response = client.get("/samples/11111111-1111-1111-1111-111111111111/ai-results")

    assert response.status_code == 404
    assert response.json()["detail"] == "Sample not found"
