from uuid import UUID

from fastapi.testclient import TestClient


def _create_sample(client: TestClient, project_id: str, sample_number: str = "00141") -> str:
    response = client.post(
        "/samples",
        json={
            "project_id": project_id,
            "sample_number": sample_number,
            "sample_type": "ore",
            "notes": "Dark metallic grains",
            "status": "draft",
        },
    )
    assert response.status_code == 201
    return response.json()["id"]


def test_create_feedback_for_sample(client: TestClient, project_id: str, user_id: UUID) -> None:
    sample_id = _create_sample(client, project_id)

    response = client.post(
        f"/samples/{sample_id}/feedback",
        json={
            "feedback_type": "note",
            "corrected_minerals_json": {
                "predictions": [
                    {"name": "Quartz", "confidence": 0.9},
                    {"name": "Pyrite", "confidence": 0.75},
                ]
            },
            "comment": "Field review agrees with likely sulfide indicators.",
            "created_by": str(user_id),
        },
    )

    assert response.status_code == 201
    created = response.json()
    assert created["sample_id"] == sample_id
    assert created["ai_result_id"] is None
    assert created["feedback_type"] == "note"
    assert created["corrected_minerals_json"]["predictions"][0] == {"name": "Quartz", "confidence": 0.9}
    assert created["comment"] == "Field review agrees with likely sulfide indicators."
    assert created["created_by"] == str(user_id)


def test_create_feedback_for_ai_result(client: TestClient, project_id: str, user_id: UUID) -> None:
    sample_id = _create_sample(client, project_id, sample_number="00142")
    ai_result = client.post(f"/samples/{sample_id}/analyze").json()

    response = client.post(
        f"/samples/{sample_id}/feedback",
        json={
            "ai_result_id": ai_result["id"],
            "feedback_type": "confirmed_label",
            "comment": "Visible pyrite and quartz are plausible for this sample.",
            "created_by": str(user_id),
        },
    )

    assert response.status_code == 201
    created = response.json()
    assert created["sample_id"] == sample_id
    assert created["ai_result_id"] == ai_result["id"]
    assert created["feedback_type"] == "confirmed_label"


def test_list_feedback_for_sample(client: TestClient, project_id: str, user_id: UUID) -> None:
    sample_id = _create_sample(client, project_id, sample_number="00143")
    created = client.post(
        f"/samples/{sample_id}/feedback",
        json={
            "feedback_type": "note",
            "comment": "Needs lab confirmation.",
            "created_by": str(user_id),
        },
    ).json()

    response = client.get(f"/samples/{sample_id}/feedback")

    assert response.status_code == 200
    feedback = response.json()
    assert len(feedback) == 1
    assert feedback[0]["id"] == created["id"]
    assert feedback[0]["sample_id"] == sample_id


def test_create_feedback_requires_existing_sample(client: TestClient, user_id: UUID) -> None:
    response = client.post(
        "/samples/11111111-1111-1111-1111-111111111111/feedback",
        json={
            "feedback_type": "note",
            "created_by": str(user_id),
        },
    )

    assert response.status_code == 404
    assert response.json()["detail"] == "Sample not found"


def test_list_feedback_requires_existing_sample(client: TestClient) -> None:
    response = client.get("/samples/11111111-1111-1111-1111-111111111111/feedback")

    assert response.status_code == 404
    assert response.json()["detail"] == "Sample not found"


def test_create_feedback_uses_authenticated_user(client: TestClient, project_id: str, user_id: UUID) -> None:
    sample_id = _create_sample(client, project_id, sample_number="00144")

    response = client.post(
        f"/samples/{sample_id}/feedback",
        json={
            "feedback_type": "note",
            "created_by": "11111111-1111-1111-1111-111111111111",
        },
    )

    assert response.status_code == 201
    assert response.json()["created_by"] == str(user_id)


def test_create_feedback_requires_existing_ai_result(client: TestClient, project_id: str, user_id: UUID) -> None:
    sample_id = _create_sample(client, project_id, sample_number="00145")

    response = client.post(
        f"/samples/{sample_id}/feedback",
        json={
            "ai_result_id": "11111111-1111-1111-1111-111111111111",
            "feedback_type": "corrected_label",
            "created_by": str(user_id),
        },
    )

    assert response.status_code == 404
    assert response.json()["detail"] == "AI result not found"


def test_create_feedback_rejects_ai_result_from_other_sample(
    client: TestClient,
    project_id: str,
    user_id: UUID,
) -> None:
    first_sample_id = _create_sample(client, project_id, sample_number="00146")
    second_sample_id = _create_sample(client, project_id, sample_number="00147")
    ai_result = client.post(f"/samples/{first_sample_id}/analyze").json()

    response = client.post(
        f"/samples/{second_sample_id}/feedback",
        json={
            "ai_result_id": ai_result["id"],
            "feedback_type": "corrected_label",
            "created_by": str(user_id),
        },
    )

    assert response.status_code == 400
    assert response.json()["detail"] == "AI result does not belong to sample"
