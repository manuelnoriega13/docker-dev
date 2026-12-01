#!/usr/bin/env bash
set -Eeuo pipefail
DB_NAME="${1:?Uso: ./scripts/backup.sh nombre_base}"
[[ "$DB_NAME" =~ ^[a-z_][a-z0-9_]{0,62}$ ]] || { echo 'Nombre de base inválido' >&2; exit 1; }
CONTAINER="${POSTGRES_CONTAINER:-postgres_dev}"
DIR="${BACKUP_DIR:-./backups}"
mkdir -p "$DIR"
FILE="$DIR/${DB_NAME}_$(date +%Y%m%d_%H%M%S).dump"
# El formato custom permite pg_restore. Guardamos primero en archivo temporal.
TMP="${FILE}.tmp"
trap 'rm -f "$TMP"' EXIT
if docker exec "$CONTAINER" sh -c 'exec pg_dump -Fc -U "$POSTGRES_USER" -d "$1"' sh "$DB_NAME" > "$TMP"; then
  mv "$TMP" "$FILE"
  echo "Backup creado: $FILE"
fi
