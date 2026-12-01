# Mosquitto + MQTTX Web

Entorno IoT local para ESP32, Arduino y backends. Requiere Docker Engine o Docker Desktop, Compose v2 y acceso a las imágenes. Ejecutar en una terminal interactiva.

## Inicialización

```bash
chmod +x init.sh
./init.sh
```

Crea la red externa `mqtt_net`, descarga imágenes, crea el usuario `iot` con contraseña interactiva en el primer inicio y levanta ambos servicios. Los siguientes inicios conservan la contraseña y los datos. No requiere `.env`.

## Interfaz web

Abre `http://IP_SERVIDOR:8088` (localhost si el navegador está en el mismo equipo). Nueva conexión en MQTTX Web:

- Protocolo: `ws://`
- Host: IP LAN del servidor (no el nombre Docker `mosquitto`)
- Puerto: `9001`
- Path: `/mqtt`
- Usuario: `iot`
- Contraseña: la elegida en init.sh
- Client ID: único, por ejemplo `mqttx-test`
- MQTT: 3.1.1 o 5.0

Suscríbete a `home/#` y publica en `home/entrance/motion` el JSON `{"event":"MOTION_DETECTED","deviceId":"esp32-01"}` con QoS 1 y retain desactivado.

## Prueba desde terminal

En una terminal (introduce la contraseña cuando se solicite por bash):

```bash
read -rs -p 'MQTT password: ' MQTT_PASSWORD; echo
docker compose exec mosquitto mosquitto_sub -h localhost -u iot -P "$MQTT_PASSWORD" -t 'home/#' -q 1 -v
```

En otra terminal:

```bash
read -rs -p 'MQTT password: ' MQTT_PASSWORD; echo
docker compose exec mosquitto mosquitto_pub -h localhost -u iot -P "$MQTT_PASSWORD" -t home/entrance/motion -q 1 -m '{"event":"MOTION_DETECTED","deviceId":"esp32-01"}'
unset MQTT_PASSWORD
```

## ESP32 / Arduino / backend

MQTT TCP: IP LAN del servidor, puerto 1883, usuario iot, contraseña elegida. Arduino necesita conectividad IP. Usa un client ID diferente por dispositivo. Desde otros contenedores conectados a `mqtt_net`, usa `mosquitto:1883`.

Para un ESP32 con PIR, publica únicamente cambios de estado en `home/entrance/motion`. No uses retain en eventos de movimiento para evitar disparar automatizaciones antiguas. QoS 1 puede duplicar eventos: deduplica en el backend cuando corresponda. PubSubClient publica con QoS 0; para publicación QoS 1 usa otra biblioteca compatible.

## Administración

```bash
docker compose ps
docker compose logs -f mosquitto
docker compose logs -f mqttx
docker compose restart
docker compose down
```

Cambiar contraseña (interactivo):

```bash
docker compose exec --user 0 mosquitto sh -c 'mosquitto_passwd /mosquitto/data/passwords iot && chown 1883:1883 /mosquitto/data/passwords && chmod 600 /mosquitto/data/passwords'
docker compose restart mosquitto
```

`docker compose down -v` elimina datos y credenciales; no usar salvo que quieras reiniciar desde cero. La red externa no se elimina con down.

## Seguridad y limitaciones

Solo para LAN de confianza: autenticación activada, pero sin cifrado TLS. No publicar puertos en Internet. Restringir acceso con firewall; para producción configurar TLS, usuarios individuales y ACL. MQTTX Web es un cliente, no un administrador completo ni un archivo histórico de mensajes. No se incluye Node-RED ni grabación de cámaras. Si un puerto ya está ocupado, cambia el puerto del lado host en el Compose. En ARM64, comprobar que las imágenes publicadas sean compatibles mediante `docker compose pull`.

Documentación: https://mqttx.app/docs/web y https://mosquitto.org/documentation/
