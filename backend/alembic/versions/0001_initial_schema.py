from __future__ import annotations

"""initial schema

Revision ID: 0001
Revises:
Create Date: 2026-07-02 00:00:00.000000
"""

from collections.abc import Sequence
from typing import Optional, Union

import sqlalchemy as sa
from alembic import op
from sqlalchemy.dialects import postgresql

revision: str = "0001"
down_revision: Optional[str] = None
branch_labels: Optional[Union[str, Sequence[str]]] = None
depends_on: Optional[Union[str, Sequence[str]]] = None


def upgrade() -> None:
    op.create_table(
        "users",
        sa.Column("id", postgresql.UUID(as_uuid=True), primary_key=True),
        sa.Column("name", sa.Text(), nullable=False),
        sa.Column("email", sa.Text(), nullable=False),
        sa.Column("company_name", sa.Text(), nullable=True),
        sa.Column("role", sa.Text(), nullable=False),
        sa.Column("created_at", sa.DateTime(timezone=True), server_default=sa.func.now(), nullable=False),
        sa.Column("updated_at", sa.DateTime(timezone=True), server_default=sa.func.now(), nullable=False),
    )
    op.create_index("ix_users_email", "users", ["email"], unique=True)

    op.create_table(
        "projects",
        sa.Column("id", postgresql.UUID(as_uuid=True), primary_key=True),
        sa.Column("user_id", postgresql.UUID(as_uuid=True), sa.ForeignKey("users.id", ondelete="CASCADE"), nullable=False),
        sa.Column("name", sa.Text(), nullable=False),
        sa.Column("description", sa.Text(), nullable=True),
        sa.Column("location_text", sa.Text(), nullable=True),
        sa.Column("created_at", sa.DateTime(timezone=True), server_default=sa.func.now(), nullable=False),
        sa.Column("updated_at", sa.DateTime(timezone=True), server_default=sa.func.now(), nullable=False),
    )
    op.create_index("ix_projects_user_id", "projects", ["user_id"])

    op.create_table(
        "samples",
        sa.Column("id", postgresql.UUID(as_uuid=True), primary_key=True),
        sa.Column("project_id", postgresql.UUID(as_uuid=True), sa.ForeignKey("projects.id", ondelete="CASCADE"), nullable=False),
        sa.Column("sample_number", sa.Text(), nullable=False),
        sa.Column("sample_type", sa.Text(), nullable=True),
        sa.Column("mine_name", sa.Text(), nullable=True),
        sa.Column("collector_name", sa.Text(), nullable=True),
        sa.Column("latitude", sa.Numeric(10, 7), nullable=True),
        sa.Column("longitude", sa.Numeric(10, 7), nullable=True),
        sa.Column("gps_accuracy_m", sa.Numeric(10, 2), nullable=True),
        sa.Column("depth_from", sa.Numeric(10, 2), nullable=True),
        sa.Column("depth_to", sa.Numeric(10, 2), nullable=True),
        sa.Column("notes", sa.Text(), nullable=True),
        sa.Column("status", sa.Text(), server_default="draft", nullable=False),
        sa.Column("created_at", sa.DateTime(timezone=True), server_default=sa.func.now(), nullable=False),
        sa.Column("updated_at", sa.DateTime(timezone=True), server_default=sa.func.now(), nullable=False),
    )
    op.create_index("ix_samples_project_id", "samples", ["project_id"])
    op.create_index("ix_samples_sample_number", "samples", ["sample_number"])
    op.create_index("ix_samples_created_at", "samples", ["created_at"])
    op.create_index("ix_samples_status", "samples", ["status"])

    op.create_table(
        "sample_photos",
        sa.Column("id", postgresql.UUID(as_uuid=True), primary_key=True),
        sa.Column("sample_id", postgresql.UUID(as_uuid=True), sa.ForeignKey("samples.id", ondelete="CASCADE"), nullable=False),
        sa.Column("image_url", sa.Text(), nullable=False),
        sa.Column("thumbnail_url", sa.Text(), nullable=True),
        sa.Column("photo_type", sa.Text(), nullable=False),
        sa.Column("magnification", sa.Text(), nullable=True),
        sa.Column("lighting_type", sa.Text(), nullable=True),
        sa.Column("capture_device", sa.Text(), nullable=True),
        sa.Column("notes", sa.Text(), nullable=True),
        sa.Column("captured_at", sa.DateTime(timezone=True), nullable=False),
        sa.Column("created_at", sa.DateTime(timezone=True), server_default=sa.func.now(), nullable=False),
    )
    op.create_index("ix_sample_photos_sample_id", "sample_photos", ["sample_id"])
    op.create_index("ix_sample_photos_photo_type", "sample_photos", ["photo_type"])
    op.create_index("ix_sample_photos_captured_at", "sample_photos", ["captured_at"])

    op.create_table(
        "ai_results",
        sa.Column("id", postgresql.UUID(as_uuid=True), primary_key=True),
        sa.Column("sample_id", postgresql.UUID(as_uuid=True), sa.ForeignKey("samples.id", ondelete="CASCADE"), nullable=False),
        sa.Column("model_name", sa.Text(), nullable=False),
        sa.Column("model_version", sa.Text(), nullable=False),
        sa.Column("minerals_json", postgresql.JSONB(astext_type=sa.Text()), nullable=False),
        sa.Column("texture_description", sa.Text(), nullable=True),
        sa.Column("grain_size_band", sa.Text(), nullable=True),
        sa.Column("evidence_notes", sa.Text(), nullable=True),
        sa.Column("recommendation", sa.Text(), nullable=True),
        sa.Column("economic_potential", sa.Text(), nullable=True),
        sa.Column("confidence_score", sa.Numeric(5, 4), nullable=True),
        sa.Column("created_at", sa.DateTime(timezone=True), server_default=sa.func.now(), nullable=False),
    )
    op.create_index("ix_ai_results_sample_id", "ai_results", ["sample_id"])

    op.create_table(
        "lab_results",
        sa.Column("id", postgresql.UUID(as_uuid=True), primary_key=True),
        sa.Column("sample_id", postgresql.UUID(as_uuid=True), sa.ForeignKey("samples.id", ondelete="CASCADE"), nullable=False),
        sa.Column("test_type", sa.Text(), nullable=False),
        sa.Column("lab_name", sa.Text(), nullable=True),
        sa.Column("result_json", postgresql.JSONB(astext_type=sa.Text()), nullable=False),
        sa.Column("report_url", sa.Text(), nullable=True),
        sa.Column("qa_status", sa.Text(), nullable=False),
        sa.Column("reported_at", sa.DateTime(timezone=True), nullable=True),
        sa.Column("created_at", sa.DateTime(timezone=True), server_default=sa.func.now(), nullable=False),
    )
    op.create_index("ix_lab_results_sample_id", "lab_results", ["sample_id"])

    op.create_table(
        "sample_tags",
        sa.Column("id", postgresql.UUID(as_uuid=True), primary_key=True),
        sa.Column("sample_id", postgresql.UUID(as_uuid=True), sa.ForeignKey("samples.id", ondelete="CASCADE"), nullable=False),
        sa.Column("tag_name", sa.Text(), nullable=False),
        sa.Column("created_at", sa.DateTime(timezone=True), server_default=sa.func.now(), nullable=False),
    )
    op.create_index("ix_sample_tags_sample_id", "sample_tags", ["sample_id"])

    op.create_table(
        "reports",
        sa.Column("id", postgresql.UUID(as_uuid=True), primary_key=True),
        sa.Column("sample_id", postgresql.UUID(as_uuid=True), sa.ForeignKey("samples.id", ondelete="CASCADE"), nullable=False),
        sa.Column("report_type", sa.Text(), nullable=False),
        sa.Column("report_url", sa.Text(), nullable=False),
        sa.Column("generated_by", postgresql.UUID(as_uuid=True), sa.ForeignKey("users.id"), nullable=False),
        sa.Column("created_at", sa.DateTime(timezone=True), server_default=sa.func.now(), nullable=False),
    )
    op.create_index("ix_reports_sample_id", "reports", ["sample_id"])
    op.create_index("ix_reports_generated_by", "reports", ["generated_by"])

    op.create_table(
        "feedback",
        sa.Column("id", postgresql.UUID(as_uuid=True), primary_key=True),
        sa.Column("sample_id", postgresql.UUID(as_uuid=True), sa.ForeignKey("samples.id", ondelete="CASCADE"), nullable=False),
        sa.Column("ai_result_id", postgresql.UUID(as_uuid=True), sa.ForeignKey("ai_results.id"), nullable=True),
        sa.Column("feedback_type", sa.Text(), nullable=False),
        sa.Column("corrected_minerals_json", postgresql.JSONB(astext_type=sa.Text()), nullable=True),
        sa.Column("comment", sa.Text(), nullable=True),
        sa.Column("created_by", postgresql.UUID(as_uuid=True), sa.ForeignKey("users.id"), nullable=False),
        sa.Column("created_at", sa.DateTime(timezone=True), server_default=sa.func.now(), nullable=False),
    )
    op.create_index("ix_feedback_sample_id", "feedback", ["sample_id"])
    op.create_index("ix_feedback_ai_result_id", "feedback", ["ai_result_id"])
    op.create_index("ix_feedback_created_by", "feedback", ["created_by"])


def downgrade() -> None:
    op.drop_index("ix_feedback_created_by", table_name="feedback")
    op.drop_index("ix_feedback_ai_result_id", table_name="feedback")
    op.drop_index("ix_feedback_sample_id", table_name="feedback")
    op.drop_table("feedback")
    op.drop_index("ix_reports_generated_by", table_name="reports")
    op.drop_index("ix_reports_sample_id", table_name="reports")
    op.drop_table("reports")
    op.drop_index("ix_sample_tags_sample_id", table_name="sample_tags")
    op.drop_table("sample_tags")
    op.drop_index("ix_lab_results_sample_id", table_name="lab_results")
    op.drop_table("lab_results")
    op.drop_index("ix_ai_results_sample_id", table_name="ai_results")
    op.drop_table("ai_results")
    op.drop_index("ix_sample_photos_captured_at", table_name="sample_photos")
    op.drop_index("ix_sample_photos_photo_type", table_name="sample_photos")
    op.drop_index("ix_sample_photos_sample_id", table_name="sample_photos")
    op.drop_table("sample_photos")
    op.drop_index("ix_samples_status", table_name="samples")
    op.drop_index("ix_samples_created_at", table_name="samples")
    op.drop_index("ix_samples_sample_number", table_name="samples")
    op.drop_index("ix_samples_project_id", table_name="samples")
    op.drop_table("samples")
    op.drop_index("ix_projects_user_id", table_name="projects")
    op.drop_table("projects")
    op.drop_index("ix_users_email", table_name="users")
    op.drop_table("users")
