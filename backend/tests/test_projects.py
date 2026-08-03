from uuid import UUID

from fastapi.testclient import TestClient


def test_create_and_get_project(client: TestClient, user_id: UUID) -> None:
    create_response = client.post(
        "/projects",
        json={
            "user_id": str(user_id),
            "name": "El Capitan",
            "description": "Pilot campaign",
            "location_text": "Arizona",
        },
    )

    assert create_response.status_code == 201
    created = create_response.json()
    assert created["name"] == "El Capitan"
    assert created["user_id"] == str(user_id)

    get_response = client.get(f"/projects/{created['id']}")
    assert get_response.status_code == 200
    assert get_response.json()["id"] == created["id"]


def test_update_project(client: TestClient, user_id: UUID) -> None:
    created = client.post(
        "/projects",
        json={"user_id": str(user_id), "name": "Draft Project", "description": None, "location_text": None},
    ).json()

    response = client.patch(f"/projects/{created['id']}", json={"name": "Updated Project"})

    assert response.status_code == 200
    assert response.json()["name"] == "Updated Project"


def test_delete_project(client: TestClient, user_id: UUID) -> None:
    created = client.post(
        "/projects",
        json={"user_id": str(user_id), "name": "Temporary Project", "description": None, "location_text": None},
    ).json()

    delete_response = client.delete(f"/projects/{created['id']}")

    assert delete_response.status_code == 204
    assert client.get(f"/projects/{created['id']}").status_code == 404


def test_create_project_uses_authenticated_user(client: TestClient, user_id: UUID) -> None:
    response = client.post(
        "/projects",
        json={
            "user_id": "11111111-1111-1111-1111-111111111111",
            "name": "Missing User Project",
            "description": None,
            "location_text": None,
        },
    )

    assert response.status_code == 201
    assert response.json()["user_id"] == str(user_id)
