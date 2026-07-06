from __future__ import annotations

from uuid import UUID


def build_stub_report_url(report_id: UUID, report_type: str) -> str:
    extension = "pdf" if report_type.lower() == "pdf" else "txt"
    return f"/reports/{report_id}.{extension}"
