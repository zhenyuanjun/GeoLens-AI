from __future__ import annotations

"""billing config internal testers

Revision ID: 0004
Revises: 0003
Create Date: 2026-07-29 12:00:00.000000
"""

from collections.abc import Sequence
from typing import Optional, Union

import sqlalchemy as sa
from alembic import op

revision: str = "0004"
down_revision: Optional[str] = "0003"
branch_labels: Optional[Union[str, Sequence[str]]] = None
depends_on: Optional[Union[str, Sequence[str]]] = None


def upgrade() -> None:
    op.add_column(
        "users",
        sa.Column("is_internal_tester", sa.Boolean(), server_default=sa.false(), nullable=False),
    )


def downgrade() -> None:
    op.drop_column("users", "is_internal_tester")
