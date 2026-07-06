from fastapi.testclient import TestClient


def _create_sample(client: TestClient, project_id: str, sample_number: str = "00129") -> str:
    response = client.post(
        "/samples",
        json={
            "project_id": project_id,
            "sample_number": sample_number,
            "status": "draft",
        },
    )
    assert response.status_code == 201
    return response.json()["id"]


def test_create_and_list_sample_photo(client: TestClient, project_id: str) -> None:
    sample_id = _create_sample(client, project_id)

    create_response = client.post(
        f"/samples/{sample_id}/photos",
        json={
            "image_url": "https://example.com/images/sample-00129.jpg",
            "thumbnail_url": "https://example.com/images/sample-00129-thumb.jpg",
            "photo_type": "microscope",
            "magnification": "50X",
            "lighting_type": "LED",
            "capture_device": "iPhone",
            "notes": "Dark reflective grains visible",
            "captured_at": "2026-07-02T10:00:00Z",
        },
    )

    assert create_response.status_code == 201
    created = create_response.json()
    assert created["sample_id"] == sample_id
    assert created["image_url"] == "https://example.com/images/sample-00129.jpg"
    assert created["photo_type"] == "microscope"

    list_response = client.get(f"/samples/{sample_id}/photos")
    assert list_response.status_code == 200
    photos = list_response.json()
    assert len(photos) == 1
    assert photos[0]["id"] == created["id"]


def test_create_sample_photo_requires_existing_sample(client: TestClient) -> None:
    response = client.post(
        "/samples/11111111-1111-1111-1111-111111111111/photos",
        json={
            "image_url": "https://example.com/images/missing-sample.jpg",
            "photo_type": "overview",
            "captured_at": "2026-07-02T10:00:00Z",
        },
    )

    assert response.status_code == 404
    assert response.json()["detail"] == "Sample not found"


def test_list_sample_photos_requires_existing_sample(client: TestClient) -> None:
    response = client.get("/samples/11111111-1111-1111-1111-111111111111/photos")

    assert response.status_code == 404
    assert response.json()["detail"] == "Sample not found"


def test_delete_sample_photo(client: TestClient, project_id: str) -> None:
    sample_id = _create_sample(client, project_id, sample_number="00130")
    created = client.post(
        f"/samples/{sample_id}/photos",
        json={
            "image_url": "https://example.com/images/sample-00130.jpg",
            "photo_type": "macro",
            "captured_at": "2026-07-02T11:00:00Z",
        },
    ).json()

    delete_response = client.delete(f"/photos/{created['id']}")

    assert delete_response.status_code == 204
    assert client.delete(f"/photos/{created['id']}").status_code == 404
