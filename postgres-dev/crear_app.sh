#!/usr/bin/env bash
set -Eeuo pipefail

CONTAINER="${POSTGRES_CONTAINER:-postgres_dev}"

read -r -p 'Base de datos (ej. mi_app): ' DB_NAME
read -r -p 'Usuario (ej. mi_app_user): ' APP_USER
read -r -p 'Schema (ej. app): ' SCHEMA_NAME
read -r -s -p 'Contraseña del usuario: ' APP_PASSWORD
printf '\n'

# Nombres ASCII simples para evitar ambigüedad y SQL injection.
for name in "$DB_NAME" "$APP_USER" "$SCHEMA_NAME"; do
  if [[ ! "$name" =~ ^[a-z_][a-z0-9_]{0,62}$ ]]; then
    printf 'Error: nombres de 1-63 caracteres, minúsculas, números o _, comenzando por letra o _.\n' >&2
    exit 1
  fi
done
if [[ -z "$APP_PASSWORD" || "$APP_PASSWORD" == *'$do$'* || "$APP_PASSWORD" == *$'\n'* || "$APP_PASSWORD" == *$'\r'* ]]; then
  echo 'Error: contraseña vacía o con caracteres/secuencia no admitidos ($do$ o saltos de línea).' >&2
  exit 1
fi
if ! docker inspect "$CONTAINER" >/dev/null 2>&1; then
  echo "Error: no existe el contenedor $CONTAINER" >&2
  exit 1
fi

# Escapado de literal SQL; no se pasa la contraseña como argumento de docker/psql.
escape_literal() { local s=${1//\'/\'\'}; printf '%s' "$s"; }
ESC_PASSWORD=$(escape_literal "$APP_PASSWORD")
unset APP_PASSWORD

# Evitar inyección accidental por límite de nombres y escapes.
# 1) Crear o actualizar rol sin darle SUPERUSER ni CREATEDB.
# 2) CREATE DATABASE no puede ejecutarse dentro de DO; usamos psql \gexec.
{
  cat <<SQL
DO \$do\$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = '$APP_USER') THEN
    EXECUTE format('CREATE ROLE %I LOGIN PASSWORD %L', '$APP_USER', '$ESC_PASSWORD');
  ELSE
    EXECUTE format('ALTER ROLE %I WITH LOGIN PASSWORD %L', '$APP_USER', '$ESC_PASSWORD');
  END IF;
END
\$do\$;
SELECT format('CREATE DATABASE %I OWNER %I', '$DB_NAME', '$APP_USER')
WHERE NOT EXISTS (SELECT 1 FROM pg_database WHERE datname = '$DB_NAME') \gexec
GRANT CONNECT ON DATABASE "$DB_NAME" TO "$APP_USER";
SQL
} | docker exec -i "$CONTAINER" sh -c 'exec psql -X -v ON_ERROR_STOP=1 -U "$POSTGRES_USER" -d postgres' >/dev/null

# Crear el schema en la base elegida. No reasignar schema existente de otro dueño.
cat <<SQL | docker exec -i "$CONTAINER" sh -c 'exec psql -X -v ON_ERROR_STOP=1 -U "$POSTGRES_USER" -d "$1"' sh "$DB_NAME" >/dev/null
CREATE SCHEMA IF NOT EXISTS "$SCHEMA_NAME" AUTHORIZATION "$APP_USER";
DO \$do\$
BEGIN
  IF (SELECT pg_get_userbyid(nspowner) FROM pg_namespace WHERE nspname = '$SCHEMA_NAME') <> '$APP_USER' THEN
    RAISE EXCEPTION 'El schema % ya existe y pertenece a otro usuario', '$SCHEMA_NAME';
  END IF;
END
\$do\$;
GRANT USAGE, CREATE ON SCHEMA "$SCHEMA_NAME" TO "$APP_USER";
SQL

printf '\nAplicación configurada:\n'
printf '  Base de datos: %s\n  Usuario: %s\n  Schema: %s\n' "$DB_NAME" "$APP_USER" "$SCHEMA_NAME"
printf '  Host desde Docker: %s:5432\n  Host desde Mac/PC: localhost (puerto publicado)\n' "$CONTAINER"
printf '\nJDBC: jdbc:postgresql://%s:5432/%s?currentSchema=%s\n' "$CONTAINER" "$DB_NAME" "$SCHEMA_NAME"
echo 'No olvides guardar la contraseña en el .env de la aplicación.'
