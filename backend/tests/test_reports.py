from uuid import UUID

from fastapi.testclient import TestClient


def _create_sample(client: TestClient, project_id: str, sample_number: str = "00134") -> str:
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


def test_create_report_metadata(client: TestClient, project_id: str, user_id: UUID) -> None:
    sample_id = _create_sample(client, project_id)

    response = client.post(
        f"/samples/{sample_id}/reports",
        json={
            "report_type": "PDF",
            "report_url": "https://example.com/reports/sample-00134.pdf",
            "generated_by": str(user_id),
        },
    )

    assert response.status_code == 201
    created = response.json()
    assert created["sample_id"] == sample_id
    assert created["report_type"] == "PDF"
    assert created["report_url"] == "https://example.com/reports/sample-00134.pdf"
    assert created["generated_by"] == str(user_id)


def test_create_report_uses_stub_url_when_not_provided(client: TestClient, project_id: str, user_id: UUID) -> None:
    sample_id = _create_sample(client, project_id, sample_number="00135")

    response = client.post(
        f"/samples/{sample_id}/reports",
        json={
            "report_type": "PDF",
            "generated_by": str(user_id),
        },
    )

    assert response.status_code == 201
    created = response.json()
    assert created["report_url"] == f"/reports/{created['id']}.pdf"


def test_list_reports_for_sample(client: TestClient, project_id: str, user_id: UUID) -> None:
    sample_id = _create_sample(client, project_id, sample_number="00136")
    created = client.post(
        f"/samples/{sample_id}/reports",
        json={
            "report_type": "PDF",
            "generated_by": str(user_id),
        },
    ).json()

    response = client.get(f"/samples/{sample_id}/reports")

    assert response.status_code == 200
    reports = response.json()
    assert len(reports) == 1
    assert reports[0]["id"] == created["id"]
    assert reports[0]["sample_id"] == sample_id


def test_create_report_requires_existing_sample(client: TestClient, user_id: UUID) -> None:
    response = client.post(
        "/samples/11111111-1111-1111-1111-111111111111/reports",
        json={
            "report_type": "PDF",
            "generated_by": str(user_id),
        },
    )

    assert response.status_code == 404
    assert response.json()["detail"] == "Sample not found"


def test_list_reports_requires_existing_sample(client: TestClient) -> None:
    response = client.get("/samples/11111111-1111-1111-1111-111111111111/reports")

    assert response.status_code == 404
    assert response.json()["detail"] == "Sample not found"


def test_create_report_uses_authenticated_user(client: TestClient, project_id: str, user_id: UUID) -> None:
    sample_id = _create_sample(client, project_id, sample_number="00137")

    response = client.post(
        f"/samples/{sample_id}/reports",
        json={
            "report_type": "PDF",
            "generated_by": "11111111-1111-1111-1111-111111111111",
        },
    )

    assert response.status_code == 201
    assert response.json()["generated_by"] == str(user_id)
