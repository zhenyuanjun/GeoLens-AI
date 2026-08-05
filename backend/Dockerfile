FROM python:3.12-slim

ENV PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1 \
    PIP_NO_CACHE_DIR=1

WORKDIR /app

COPY pyproject.toml ./
COPY app ./app
COPY alembic ./alembic
COPY alembic.ini ./
COPY start.sh ./start.sh
RUN chmod +x ./start.sh

RUN pip install --upgrade pip && pip install -e ".[dev]"

EXPOSE 8000

CMD ["./start.sh"]
