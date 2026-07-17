from __future__ import annotations

"""persist field observation analysis

Revision ID: 0002
Revises: 0001
Create Date: 2026-07-15 00:00:00.000000
"""

from collections.abc import Sequence
from typing import Optional, Union

import sqlalchemy as sa
from alembic import op
from sqlalchemy.dialects import postgresql

revision: str = "0002"
down_revision: Optional[str] = "0001"
branch_labels: Optional[Union[str, Sequence[str]]] = None
depends_on: Optional[Union[str, Sequence[str]]] = None


def upgrade() -> None:
    op.add_column("ai_results", sa.Column("summary", sa.Text(), nullable=True))
    op.add_column("ai_results", sa.Column("should_save", sa.Boolean(), nullable=True))
    op.add_column("ai_results", sa.Column("reason", sa.Text(), nullable=True))
    op.add_column("ai_results", sa.Column("analyzed_at", sa.DateTime(timezone=True), nullable=True))
    op.add_column(
        "ai_results",
        sa.Column("field_observation_json", postgresql.JSONB(astext_type=sa.Text()), nullable=True),
    )


def downgrade() -> None:
    op.drop_column("ai_results", "field_observation_json")
    op.drop_column("ai_results", "analyzed_at")
    op.drop_column("ai_results", "reason")
    op.drop_column("ai_results", "should_save")
    op.drop_column("ai_results", "summary")
