from sqlalchemy import JSON
from sqlalchemy.dialects.postgresql import JSONB

JsonDocument = JSONB().with_variant(JSON(), "sqlite")
