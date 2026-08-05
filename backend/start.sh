#!/usr/bin/env sh
set -eu

echo "Running database migrations to Alembic head"
alembic upgrade head
echo "Database migrations completed"

exec uvicorn app.main:app --host 0.0.0.0 --port "${PORT:-8000}"
