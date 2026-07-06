from fastapi.testclient import TestClient


def _create_sample(client: TestClient, project_id: str, sample_number: str = "00138") -> str:
    response = client.post(
        "/samples",
        json={
            "project_id": project_id,
            "sample_number": sample_number,
            "sample_type": "ore",
            "status": "draft",
        },
    )
    assert response.status_code == 201
    return response.json()["id"]


def test_create_lab_result(client: TestClient, project_id: str) -> None:
    sample_id = _create_sample(client, project_id)

    response = client.post(
        f"/samples/{sample_id}/lab-results",
        json={
            "test_type": "XRF",
            "lab_name": "Pilot Lab",
            "result_json": {
                "elements": [
                    {"symbol": "Fe", "value": 12.4, "unit": "%"},
                    {"symbol": "Cu", "value": 0.18, "unit": "%"},
                ]
            },
            "report_url": "https://example.com/lab-reports/sample-00138.pdf",
            "qa_status": "pending",
            "reported_at": "2026-07-02T12:30:00Z",
        },
    )

    assert response.status_code == 201
    created = response.json()
    assert created["sample_id"] == sample_id
    assert created["test_type"] == "XRF"
    assert created["lab_name"] == "Pilot Lab"
    assert created["result_json"]["elements"][0] == {"symbol": "Fe", "value": 12.4, "unit": "%"}
    assert created["report_url"] == "https://example.com/lab-reports/sample-00138.pdf"
    assert created["qa_status"] == "pending"
    assert created["reported_at"].startswith("2026-07-02T12:30:00")


def test_create_lab_result_accepts_flexible_result_json(client: TestClient, project_id: str) -> None:
    sample_id = _create_sample(client, project_id, sample_number="00139")

    response = client.post(
        f"/samples/{sample_id}/lab-results",
        json={
            "test_type": "fire assay",
            "result_json": {
                "measurements": {
                    "Au": {"value": 0.42, "unit": "ppm"},
                },
                "notes": "Screening result pending verification.",
            },
            "qa_status": "unknown",
        },
    )

    assert response.status_code == 201
    created = response.json()
    assert created["lab_name"] is None
    assert created["report_url"] is None
    assert created["reported_at"] is None
    assert created["result_json"]["measurements"]["Au"] == {"value": 0.42, "unit": "ppm"}


def test_list_lab_results_for_sample(client: TestClient, project_id: str) -> None:
    sample_id = _create_sample(client, project_id, sample_number="00140")
    created = client.post(
        f"/samples/{sample_id}/lab-results",
        json={
            "test_type": "ICP-MS",
            "result_json": {"elements": [{"symbol": "Ag", "value": 1.2, "unit": "ppm"}]},
            "qa_status": "passed",
        },
    ).json()

    response = client.get(f"/samples/{sample_id}/lab-results")

    assert response.status_code == 200
    lab_results = response.json()
    assert len(lab_results) == 1
    assert lab_results[0]["id"] == created["id"]
    assert lab_results[0]["sample_id"] == sample_id


def test_create_lab_result_requires_existing_sample(client: TestClient) -> None:
    response = client.post(
        "/samples/11111111-1111-1111-1111-111111111111/lab-results",
        json={
            "test_type": "XRF",
            "result_json": {"elements": []},
            "qa_status": "pending",
        },
    )

    assert response.status_code == 404
    assert response.json()["detail"] == "Sample not found"


def test_list_lab_results_requires_existing_sample(client: TestClient) -> None:
    response = client.get("/samples/11111111-1111-1111-1111-111111111111/lab-results")

    assert response.status_code == 404
    assert response.json()["detail"] == "Sample not found"
