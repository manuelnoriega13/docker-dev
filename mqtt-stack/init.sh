#!/usr/bin/env bash
set -Eeuo pipefail
cd -- "$(dirname -- "${BASH_SOURCE[0]}")"
command -v docker >/dev/null || { echo 'Instala Docker primero.'; exit 1; }
docker compose version >/dev/null
docker info >/dev/null
docker network inspect mqtt_net >/dev/null 2>&1 || docker network create mqtt_net
docker compose config -q
docker compose pull
# El volumen se crea al ejecutar el servicio auxiliar, sin iniciar el broker.
if ! docker compose run --rm --no-deps --entrypoint sh mosquitto -c 'test -s /mosquitto/data/passwords'; then
  echo 'Crea la contraseña MQTT del usuario iot (se solicitará dos veces).'
  docker compose run --rm --no-deps --user 0 --entrypoint sh mosquitto -c 'mosquitto_passwd -c /mosquitto/data/passwords iot && chown 1883:1883 /mosquitto/data/passwords && chmod 600 /mosquitto/data/passwords'
fi
docker compose up -d
docker compose ps
printf '\nMQTTX Web: http://IP_SERVIDOR:8088\nMQTT TCP: IP_SERVIDOR:1883\nWebSocket: ws://IP_SERVIDOR:9001/mqtt\nUsuario: iot\n'
