# n8n local con PostgreSQL

Requiere Docker Compose v2 y el contenedor existente `postgres_dev` iniciado, con administrador PostgreSQL `root` y almacenamiento persistente. No instala otro PostgreSQL. Todo se configura en docker-compose.yml, sin .env.

## Inicio

```bash
chmod +x start.sh
./start.sh
```

El script verifica PostgreSQL, crea la red dev_net si falta, conecta PostgreSQL si es necesario, crea el usuario y la base n8n si no existen y levanta n8n. No cambia las contraseñas ni propietarios de bases existentes; si ya existe la cuenta n8n con otros datos, ajustá el Compose. Si PostgreSQL se recrea, asegurate de que su propio Compose también declare dev_net.

Abrí http://localhost:5678 y creá la cuenta propietaria: correo admin@example.com, nombre Admin, apellido Local, contraseña Admin1234 (solo desarrollo). n8n no admite admin/admin como cuenta propietaria mediante las antiguas variables de autenticación básica; la contraseña admin tampoco cumple los requisitos. La cuenta web es independiente del usuario de PostgreSQL.

## Conexión desde pgAdmin

Host postgres_dev, puerto 5432, base n8n, usuario n8n, contraseña n8n, schema public. pgAdmin debe compartir la red dev_net.

## Comandos

```bash
docker compose up -d
docker compose stop
docker compose restart
docker compose logs -f n8n
docker compose down
docker compose pull && docker compose up -d
```

## Persistencia

PostgreSQL guarda workflows, usuarios, credenciales cifradas y ejecuciones (sujetas a la política de retención de n8n). El volumen n8n_data conserva la clave de cifrado y configuración. El directorio files conserva archivos compartidos. docker compose down no elimina estos datos. No uses down -v ni elimines el volumen de PostgreSQL. No se migra automáticamente una instalación SQLite anterior.

## Backup

Detené n8n y guardá ambos respaldos:

```bash
docker compose stop
docker exec postgres_dev pg_dump -U root -Fc n8n > n8n-db.dump
docker run --rm -v n8n_data:/data:ro -v "$PWD:/backup" alpine tar -czf /backup/n8n-data.tar.gz -C /data .
docker compose start
```

Respaldá también files si contiene información importante. Protegé los respaldos, contienen información sensible. La imagen latest puede cambiar; para un entorno reproducible fijá una versión después de probarla. El acceso web está limitado a localhost; webhooks externos requieren configuración adicional. No usar estas credenciales en producción.
