set -euo pipefail

mkdir -p api/app/routes api/tests worker ui infra scripts .github/workflows

cat > README.md <<'EOF'
# JobApp — MVP
FastAPI API + Celery worker + Streamlit UI, Postgres (pgvector) + Redis, Docker Compose.
EOF

cat > pyproject.toml <<'EOF'
[project]
name = "job-app"
version = "0.1.0"
description = "MVP for job search & application with modular API/worker/UI."
readme = "README.md"
requires-python = ">=3.11"
dependencies = [
  "fastapi>=0.115",
  "uvicorn[standard]>=0.30",
  "pydantic>=2.8",
  "pydantic-settings>=2.4",
  "sqlalchemy>=2.0",
  "alembic>=1.13",
  "asyncpg>=0.29",
  "psycopg[binary,pool]>=3.2",
  "httpx>=0.27",
  "tenacity>=9.0",
  "structlog>=24.1",
  "python-json-logger>=2.0",
  "redis>=5.0",
  "celery[redis]>=5.4",
  "pgvector>=0.2.5",
  "sentry-sdk[fastapi]>=2.14",
  "stripe>=10.0",
  "python-dotenv>=1.0",
  "fastapi-limiter>=0.1.6",
  "orjson>=3.10",
  "typing-extensions>=4.12",
  "streamlit>=1.38",
  "pytest>=8.3",
  "pytest-asyncio>=0.24",
]

[dependency-groups]
dev = ["ruff>=0.6", "mypy>=1.11", "pre-commit>=3.8", "anyio>=4.4"]

[tool.ruff]
line-length = 100
target-version = "py311"
select = ["E", "F", "I", "UP", "B"]

[tool.mypy]
python_version = "3.11"
strict = true
ignore_missing_imports = true
EOF

cat > ruff.toml <<'EOF'
line-length = 100
target-version = "py311"
select = ["E", "F", "I", "UP", "B"]
EOF

cat > mypy.ini <<'EOF'
[mypy]
python_version = 3.11
strict = True
ignore_missing_imports = True
EOF

cat > .gitignore <<'EOF'
__pycache__/
.mypy_cache/
.ruff_cache/
.venv/
.env
.env.*
dist/
*.pyc
.DS_Store
.streamlit/
EOF

cat > .env.example <<'EOF'
APP_ENV=dev
APP_DEBUG=true
APP_SECRET_KEY=changeme-dev-secret

DB_HOST=postgres
DB_PORT=5432
DB_USER=app
DB_PASSWORD=app
DB_NAME=app

REDIS_URL=redis://redis:6379/0
CORS_ORIGINS=http://localhost:8501,http://localhost:8000
SENTRY_DSN=
JWT_SECRET=dev-jwt-secret
STRIPE_SECRET_KEY=sk_test_xxx
STRIPE_WEBHOOK_SECRET=whsec_xxx
EOF

cp .env.example .env

cat > infra/docker-compose.yml <<'EOF'
version: "3.9"
services:
  postgres:
    image: pgvector/pgvector:pg16
    environment:
      POSTGRES_DB: ${DB_NAME:-app}
      POSTGRES_USER: ${DB_USER:-app}
      POSTGRES_PASSWORD: ${DB_PASSWORD:-app}
    ports: ["5432:5432"]
    volumes:
      - pgdata:/var/lib/postgresql/data
    healthcheck:
      test: ["CMD-SHELL", "pg_isready -U ${DB_USER:-app} -d ${DB_NAME:-app}"]
      interval: 5s
      timeout: 5s
      retries: 10

  redis:
    image: redis:7-alpine
    ports: ["6379:6379"]

  api:
    build:
      context: ..
      dockerfile: infra/Dockerfile.api
    env_file: ../.env
    command: uvicorn app.main:app --host 0.0.0.0 --port 8000 --reload
    volumes:
      - ../api:/app/api
      - ../.env:/app/.env
    working_dir: /app/api
    depends_on:
      - postgres
      - redis
    ports: ["8000:8000"]

  worker:
    build:
      context: ..
      dockerfile: infra/Dockerfile.worker
    env_file: ../.env
    volumes:
      - ../worker:/app/worker
      - ../api:/app/api
      - ../.env:/app/.env
    command: celery -A worker.celery_app.celery worker -l INFO
    depends_on:
      - api
      - redis
      - postgres

  beat:
    build:
      context: ..
      dockerfile: infra/Dockerfile.worker
    env_file: ../.env
    volumes:
      - ../worker:/app/worker
      - ../api:/app/api
      - ../.env:/app/.env
    command: celery -A worker.celery_app.celery beat -l INFO
    depends_on:
      - worker

  ui:
    build:
      context: ..
      dockerfile: infra/Dockerfile.ui
    env_file: ../.env
    command: streamlit run ui/app.py --server.port 8501 --server.address 0.0.0.0
    volumes:
      - ../ui:/app/ui
      - ../.env:/app/.env
    depends_on:
      - api
    ports: ["8501:8501"]

volumes:
  pgdata:
EOF

cat > infra/Dockerfile.api <<'EOF'
FROM python:3.11-slim
WORKDIR /app
COPY pyproject.toml ./
RUN pip install --upgrade pip && pip install -e .
COPY api /app/api
ENV PYTHONPATH=/app
EOF

cat > infra/Dockerfile.worker <<'EOF'
FROM python:3.11-slim
WORKDIR /app
COPY pyproject.toml ./
RUN pip install --upgrade pip && pip install -e .
COPY api /app/api
COPY worker /app/worker
ENV PYTHONPATH=/app
EOF

cat > infra/Dockerfile.ui <<'EOF'
FROM python:3.11-slim
WORKDIR /app
COPY pyproject.toml ./
RUN pip install --upgrade pip && pip install -e .
COPY ui /app/ui
ENV PYTHONPATH=/app
EOF

cat > scripts/dev_reset_db.sh <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
docker compose -f infra/docker-compose.yml exec -T postgres psql -U ${DB_USER:-app} -d ${DB_NAME:-app} -c "CREATE EXTENSION IF NOT EXISTS vector;"
EOF
chmod +x scripts/dev_reset_db.sh

cat > api/app/__init__.py <<'EOF'
# empty
EOF

cat > api/app/config.py <<'EOF'
from pydantic_settings import BaseSettings

class Settings(BaseSettings):
    app_env: str = "dev"
    app_debug: bool = True
    app_secret_key: str

    db_host: str
    db_port: int = 5432
    db_user: str
    db_password: str
    db_name: str

    redis_url: str

    cors_origins: str = "http://localhost:8501,http://localhost:8000"
    sentry_dsn: str | None = None

    jwt_secret: str
    stripe_secret_key: str | None = None
    stripe_webhook_secret: str | None = None

    class Config:
        env_file = ".env"
        case_sensitive = False

settings = Settings()
EOF

cat > api/app/db.py <<'EOF'
from sqlalchemy import create_engine
from sqlalchemy.orm import sessionmaker
from app.config import settings

DATABASE_URL = f"postgresql+psycopg://{settings.db_user}:{settings.db_password}@{settings.db_host}:{settings.db_port}/{settings.db_name}"
engine = create_engine(DATABASE_URL, pool_pre_ping=True)
SessionLocal = sessionmaker(bind=engine, autocommit=False, autoflush=False)
EOF

cat > api/app/main.py <<'EOF'
from fastapi import FastAPI
from fastapi.middleware.cors import CORSMiddleware
from app.config import settings
from app.routes import health, jobs, saved, generate

app = FastAPI(title="JobApp API", version="0.1.0")

origins = [o.strip() for o in settings.cors_origins.split(",")]
app.add_middleware(
    CORSMiddleware,
    allow_origins=origins,
    allow_methods=["*"],
    allow_headers=["*"],
    allow_credentials=True,
)

app.include_router(health.router, prefix="/health", tags=["health"])
app.include_router(jobs.router, prefix="/jobs", tags=["jobs"])
app.include_router(saved.router, prefix="/saved", tags=["saved"])
app.include_router(generate.router, prefix="/generate", tags=["generate"])
EOF

cat > api/app/routes/__init__.py <<'EOF'
# empty
EOF

cat > api/app/routes/health.py <<'EOF'
from fastapi import APIRouter
router = APIRouter()

@router.get("")
def health():
    return {"status": "ok"}
EOF

cat > api/app/routes/jobs.py <<'EOF'
from fastapi import APIRouter, Query

router = APIRouter()

@router.get("")
def search_jobs(q: str = Query("", description="Query text"), location: str = ""):
    return [{"id": 1, "title": "Data Analyst", "company": "Acme", "location": location or "Remote"}]
EOF

cat > api/app/routes/saved.py <<'EOF'
from fastapi import APIRouter

router = APIRouter()

@router.post("/{job_id}/save")
def save_job(job_id: int):
    return {"ok": True, "job_id": job_id}
EOF

cat > api/app/routes/generate.py <<'EOF'
from fastapi import APIRouter
from worker.tasks import generate_cover_letter_task

router = APIRouter()

@router.post("/cover-letter")
def generate_cover_letter(saved_job_id: int):
    task = generate_cover_letter_task.delay(saved_job_id)
    return {"task_id": task.id}
EOF

cat > api/tests/test_health.py <<'EOF'
from fastapi.testclient import TestClient
from app.main import app

def test_health():
    client = TestClient(app)
    r = client.get("/health")
    assert r.status_code == 200
    assert r.json()["status"] == "ok"
EOF

cat > worker/__init__.py <<'EOF'
# empty
EOF

cat > worker/celery_app.py <<'EOF'
import os
from celery import Celery

redis_url = os.getenv("REDIS_URL", "redis://redis:6379/0")
celery = Celery("jobapp", broker=redis_url, backend=redis_url)
celery.conf.update(
    task_serializer="json",
    accept_content=["json"],
    result_serializer="json",
    timezone="UTC",
    task_time_limit=120,
)
EOF

cat > worker/tasks.py <<'EOF'
from .celery_app import celery

@celery.task(name="generate_cover_letter")
def generate_cover_letter_task(saved_job_id: int) -> dict:
    return {"saved_job_id": saved_job_id, "content": "Dear Hiring Manager, ..."}
EOF

cat > ui/app.py <<'EOF'
import os
import requests
import streamlit as st

API_BASE = os.getenv("API_BASE", "http://localhost:8000")

st.set_page_config(page_title="JobApp", layout="wide")
st.title("JobApp — MVP")

st.sidebar.header("Search")
q = st.sidebar.text_input("Keywords", "")
loc = st.sidebar.text_input("Location", "")

if st.sidebar.button("Search"):
    r = requests.get(f"{API_BASE}/jobs", params={"q": q, "location": loc})
    if r.ok:
        st.session_state["results"] = r.json()
    else:
        st.error("API error")

results = st.session_state.get("results", [])
for job in results:
    with st.container(border=True):
        st.subheader(f"{job['title']} @ {job.get('company','')}")
        st.caption(job.get("location",""))
        cols = st.columns(2)
        if cols[0].button("Save", key=f"save-{job['id']}"):
            rr = requests.post(f"{API_BASE}/saved/{job['id']}/save")
            if rr.ok:
                st.success("Saved!")
        if cols[1].button("Generate Cover Letter", key=f"gen-{job['id']}"):
            rr = requests.post(f"{API_BASE}/generate/cover-letter", params={"saved_job_id": job["id"]})
            st.info(f"Task queued: {rr.json().get('task_id')}")
EOF

cat > .github/workflows/ci.yml <<'EOF'
name: CI
on:
  push:
    branches: [ main ]
  pull_request:
jobs:
  test:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4
      - uses: astral-sh/setup-uv@v3
      - name: Install
        run: uv sync
      - name: Lint
        run: uv run ruff check .
      - name: Type check
        run: uv run mypy api
      - name: Unit tests
        run: uv run pytest -q
EOF

if command -v uv >/dev/null 2>&1; then
  uv venv .venv
  . .venv/bin/activate
  uv sync
else
  python3 -m venv .venv
  . .venv/bin/activate
  pip install -e .
fi

git add .
git commit -m "Scaffold: API/Worker/UI + infra, CI, configs"
