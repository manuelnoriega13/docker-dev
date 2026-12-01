# PostgreSQL 18 + pgAdmin4 — desarrollo local

Una instancia central de PostgreSQL para varias aplicaciones conectadas a la red Docker externa `dev_net`.

**Toda la configuración del stack está en `compose.yml`.** No necesitás `.env` ni `.env.example`.

## Iniciar

```bash
docker network create dev_net 2>/dev/null || true
docker compose up -d
docker compose ps
```

- PostgreSQL: `localhost:5432` (desde el host) o `postgres_dev:5432` (desde Docker en `dev_net`)
- Credenciales PostgreSQL: `root` / `root`
- pgAdmin: http://localhost:5050
- Credenciales pgAdmin: `root@root.com` / `root`

En pgAdmin, registrá un servidor con host `postgres_dev`, puerto `5432`, usuario `root` y contraseña `root`.

**Nota:** las credenciales están escritas en texto plano de forma deliberada para desarrollo local. No usar esta configuración en producción ni exponer los puertos públicamente.

## Crear base de datos, usuario y schema para una aplicación

```bash
./crear_app.sh
```

El script solicita nombre de base de datos, usuario, schema y contraseña. Crea la base y el usuario si no existen, y el schema correspondiente. Al repetirlo actualiza la contraseña del usuario y no duplica recursos.

Ejemplo JDBC desde otro contenedor:

```
jdbc:postgresql://postgres_dev:5432/mi_app?currentSchema=app
```

## Conectar otro Docker Compose a PostgreSQL

```yaml
services:
  api:
    image: tu-api:latest
    networks:
      - dev_net

networks:
  dev_net:
    external: true
    name: dev_net
```

## Backup manual

```bash
./scripts/backup.sh mi_app
```

Se genera `backups/mi_app_YYYYMMDD_HHMMSS.dump` compatible con `pg_restore`.

Para restaurar en una base de datos **ya creada**:

```bash
cat backups/ARCHIVO.dump | docker exec -i postgres_dev sh -c 'pg_restore -U "$POSTGRES_USER" -d mi_app --no-owner --no-privileges'
```

## Datos persistentes

- PostgreSQL 18: volumen `postgres_dev_data` montado en `/var/lib/postgresql`.
- pgAdmin: volumen `pgadmin_dev_data` montado en `/var/lib/pgadmin`.

**Si ya tenés una instalación anterior**, comprobá con `docker inspect postgres_dev` cuál es el volumen que contiene tus datos. Ajustá el nombre en `compose.yml` si corresponde. No utilices `docker compose down -v` si querés conservarlos.

## Comandos

```bash
docker compose logs -f postgres
docker exec -it postgres_dev psql -U root -d postgres
docker compose down
```

Los puertos están publicados en `127.0.0.1` y no en todas las interfaces. Esta configuración es solo para desarrollo local.
