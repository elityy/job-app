#!/usr/bin/env bash
set -euo pipefail
docker compose -f infra/docker-compose.yml exec -T postgres psql -U ${DB_USER:-app} -d ${DB_NAME:-app} -c "CREATE EXTENSION IF NOT EXISTS vector;"
