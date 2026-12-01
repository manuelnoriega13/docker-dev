#!/usr/bin/env bash
set -Eeuo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")"
NETWORK=dev_net
CONTAINER=rabbitmq_dev
usage() { echo "Uso: $0 {start|stop|restart|status|logs|down|shell}"; }
require_docker() {
  command -v docker >/dev/null || { echo 'ERROR: Docker no está instalado.' >&2; exit 1; }
  docker info >/dev/null 2>&1 || { echo 'ERROR: Docker daemon no está activo.' >&2; exit 1; }
  docker compose version >/dev/null 2>&1 || { echo 'ERROR: falta Docker Compose v2.' >&2; exit 1; }
}
start() {
  if ! docker network inspect "$NETWORK" >/dev/null 2>&1; then
    echo "Creando red $NETWORK..."
    docker network create "$NETWORK" >/dev/null
  else
    echo "La red $NETWORK ya existe."
  fi
  docker compose up -d
  echo 'Esperando a RabbitMQ (máximo 120 segundos)...'
  for ((i=0; i<60; i++)); do
    state="$(docker inspect -f '{{if .State.Health}}{{.State.Health.Status}}{{else}}starting{{end}}' "$CONTAINER" 2>/dev/null || true)"
    if [[ "$state" == healthy ]]; then
      echo 'RabbitMQ listo.'
      echo 'Panel: http://localhost:15672 (admin/admin)'
      echo 'AMQP host: localhost:5672 | Docker: rabbitmq_dev:5672'
      exit 0
    fi
    if [[ "$state" == unhealthy ]]; then
      echo 'RabbitMQ reportó estado unhealthy. Revisá los logs.' >&2
      docker compose logs --tail=60 rabbitmq
      exit 1
    fi
    sleep 2
  done
  echo 'Timeout esperando RabbitMQ. Revisá: ./manage.sh logs' >&2
  exit 1
}
require_docker
case "${1:-}" in
  start) start ;;
  stop) docker compose stop ;;
  restart) docker compose restart ;;
  status) docker compose ps ;;
  logs) docker compose logs -f --tail=100 rabbitmq ;;
  down) docker compose down ;;
  shell) docker exec -it "$CONTAINER" bash ;;
  *) usage; exit 2 ;;
esac
