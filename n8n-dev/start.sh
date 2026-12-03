#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
docker compose version >/dev/null
docker exec postgres_dev pg_isready -U root -d postgres || { echo 'PostgreSQL no disponible'; exit 1; }
if ! docker network inspect dev_net >/dev/null 2>&1; then
  docker network create dev_net
fi
if ! docker network inspect dev_net --format '{{range .Containers}}{{println .Name}}{{end}}' | grep -qx postgres_dev; then
  docker network connect dev_net postgres_dev
fi
docker exec -i postgres_dev psql -U root -d postgres -v ON_ERROR_STOP=1 < init.sql
mkdir -p files
docker compose config --quiet
docker compose up -d
docker compose ps
echo 'n8n: http://localhost:5678'
