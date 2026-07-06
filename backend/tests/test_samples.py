from fastapi.testclient import TestClient


def test_create_and_get_sample(client: TestClient, project_id: str) -> None:
    create_response = client.post(
        "/samples",
        json={
            "project_id": project_id,
            "sample_number": "00124",
            "sample_type": "ore",
            "mine_name": "El Capitan",
            "collector_name": "Jimmy",
            "notes": "Dark metallic grains",
            "status": "draft",
        },
    )

    assert create_response.status_code == 201
    created = create_response.json()
    assert created["sample_number"] == "00124"
    assert created["project_id"] == project_id

    get_response = client.get(f"/samples/{created['id']}")
    assert get_response.status_code == 200
    assert get_response.json()["id"] == created["id"]


def test_list_samples_can_filter_by_project(client: TestClient, project_id: str) -> None:
    client.post("/samples", json={"project_id": project_id, "sample_number": "00125", "status": "draft"})

    response = client.get(f"/samples?project_id={project_id}")

    assert response.status_code == 200
    assert [sample["sample_number"] for sample in response.json()] == ["00125"]


def test_update_sample(client: TestClient, project_id: str) -> None:
    created = client.post("/samples", json={"project_id": project_id, "sample_number": "00126", "status": "draft"}).json()

    response = client.patch(f"/samples/{created['id']}", json={"status": "analyzed", "notes": "AI review complete"})

    assert response.status_code == 200
    updated = response.json()
    assert updated["status"] == "analyzed"
    assert updated["notes"] == "AI review complete"


def test_delete_sample(client: TestClient, project_id: str) -> None:
    created = client.post("/samples", json={"project_id": project_id, "sample_number": "00127", "status": "draft"}).json()

    delete_response = client.delete(f"/samples/{created['id']}")

    assert delete_response.status_code == 204
    assert client.get(f"/samples/{created['id']}").status_code == 404


def test_create_sample_requires_existing_project(client: TestClient) -> None:
    response = client.post(
        "/samples",
        json={
            "project_id": "11111111-1111-1111-1111-111111111111",
            "sample_number": "00128",
            "status": "draft",
        },
    )

    assert response.status_code == 404
    assert response.json()["detail"] == "Project not found"
