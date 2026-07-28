from uuid import UUID

from fastapi.testclient import TestClient
from sqlalchemy.orm import Session

from app.models.ai_result import AIResult
from app.models.feedback import Feedback
from app.models.lab_result import LabResult
from app.models.report import Report
from app.models.sample_photo import SamplePhoto
from app.models.sample_tag import SampleTag
from app.services.sample_image_storage import SampleImageStorage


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


def test_delete_sample_cascades_related_data_and_stored_images(
    client: TestClient,
    project_id: str,
    user_id: UUID,
    db_session: Session,
    sample_image_storage: SampleImageStorage,
) -> None:
    sample = client.post(
        "/samples",
        json={"project_id": project_id, "sample_number": "00127-CASCADE", "status": "draft"},
    ).json()
    sample_id = sample["id"]

    photo_response = client.post(
        f"/samples/{sample_id}/photos/upload",
        files={"image": ("capture.jpg", b"sample-image", "image/jpeg")},
        data={"photo_type": "microscope", "captured_at": "2026-07-26T12:00:00Z"},
    )
    ai_response = client.post(f"/samples/{sample_id}/analyze")
    report_response = client.post(
        f"/samples/{sample_id}/reports",
        json={"report_type": "PDF", "generated_by": str(user_id)},
    )
    lab_response = client.post(
        f"/samples/{sample_id}/lab-results",
        json={"test_type": "XRF", "result_json": {"elements": []}, "qa_status": "pending"},
    )

    assert photo_response.status_code == 201
    assert ai_response.status_code == 201
    assert report_response.status_code == 201
    assert lab_response.status_code == 201

    feedback_response = client.post(
        f"/samples/{sample_id}/feedback",
        json={
            "ai_result_id": ai_response.json()["id"],
            "feedback_type": "confirmed_label",
            "created_by": str(user_id),
        },
    )
    assert feedback_response.status_code == 201

    tag = SampleTag(sample_id=UUID(sample_id), tag_name="cascade-check")
    db_session.add(tag)
    db_session.commit()
    db_session.refresh(tag)

    related_records = (
        (SamplePhoto, UUID(photo_response.json()["id"])),
        (AIResult, UUID(ai_response.json()["id"])),
        (Report, UUID(report_response.json()["id"])),
        (LabResult, UUID(lab_response.json()["id"])),
        (Feedback, UUID(feedback_response.json()["id"])),
        (SampleTag, tag.id),
    )
    sample_image_directory = sample_image_storage.root_directory / "samples" / sample_id
    assert sample_image_directory.is_dir()

    delete_response = client.delete(f"/samples/{sample_id}")

    assert delete_response.status_code == 204
    db_session.expire_all()
    for model, record_id in related_records:
        assert db_session.get(model, record_id) is None
    assert not sample_image_directory.exists()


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
