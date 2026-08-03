from __future__ import annotations

"""subscription storekit fields

Revision ID: 0005
Revises: 0004
Create Date: 2026-07-29 00:00:00.000000
"""

from collections.abc import Sequence
from typing import Optional, Union

import sqlalchemy as sa
from alembic import op

revision: str = "0005"
down_revision: Optional[str] = "0004"
branch_labels: Optional[Union[str, Sequence[str]]] = None
depends_on: Optional[Union[str, Sequence[str]]] = None


def upgrade() -> None:
    op.add_column("subscriptions", sa.Column("product_id", sa.Text(), nullable=True))
    op.add_column("subscriptions", sa.Column("transaction_id", sa.Text(), nullable=True))
    op.add_column("subscriptions", sa.Column("original_transaction_id", sa.Text(), nullable=True))
    op.add_column("subscriptions", sa.Column("purchase_date", sa.DateTime(timezone=True), nullable=True))
    op.add_column("subscriptions", sa.Column("expires_at", sa.DateTime(timezone=True), nullable=True))
    op.add_column("subscriptions", sa.Column("auto_renew", sa.Boolean(), server_default="false", nullable=False))
    op.add_column("subscriptions", sa.Column("last_verified_at", sa.DateTime(timezone=True), nullable=True))
    op.create_index("ix_subscriptions_product_id", "subscriptions", ["product_id"])
    op.create_index("ix_subscriptions_transaction_id", "subscriptions", ["transaction_id"], unique=True)
    op.create_index("ix_subscriptions_original_transaction_id", "subscriptions", ["original_transaction_id"])

    op.execute(
        """
        INSERT INTO plans (id, code, name, monthly_ai_quota)
        VALUES ('00000000-0000-0000-0000-000000000002', 'pro', 'Pro', 250)
        ON CONFLICT (code) DO NOTHING
        """
    )


def downgrade() -> None:
    op.drop_index("ix_subscriptions_original_transaction_id", table_name="subscriptions")
    op.drop_index("ix_subscriptions_transaction_id", table_name="subscriptions")
    op.drop_index("ix_subscriptions_product_id", table_name="subscriptions")
    op.drop_column("subscriptions", "last_verified_at")
    op.drop_column("subscriptions", "auto_renew")
    op.drop_column("subscriptions", "expires_at")
    op.drop_column("subscriptions", "purchase_date")
    op.drop_column("subscriptions", "original_transaction_id")
    op.drop_column("subscriptions", "transaction_id")
    op.drop_column("subscriptions", "product_id")

