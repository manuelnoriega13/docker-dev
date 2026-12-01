# RabbitMQ local para desarrollo (Java / Go)

RabbitMQ 4 con Management UI, Docker Compose v2, volumen persistente y red externa `dev_net`. Configuración **solo para desarrollo local**: credenciales simples, puertos enlazados a 127.0.0.1 y AMQP sin TLS.

## Requisitos

- Docker Engine o Docker Desktop funcionando.
- Docker Compose v2 (`docker compose version`).
- Puertos `5672` y `15672` disponibles en la máquina.

## Instalación rápida

```bash
chmod +x manage.sh
./manage.sh start
```

El script valida Docker, crea `dev_net` solo si no existe, inicia RabbitMQ y espera hasta 120 segundos a que el healthcheck pase. Si ya tenés PostgreSQL y pgAdmin en `dev_net`, la red se reutiliza y esos contenedores no se modifican.

## Acceso y configuración

| Parámetro | Valor |
|---|---|
| Interfaz gráfica | http://localhost:15672 |
| Usuario / contraseña | `admin` / `admin` |
| Host AMQP desde Mac/PC | `localhost` |
| Host AMQP desde contenedor en `dev_net` | `rabbitmq_dev` |
| Puerto AMQP | `5672` |
| Puerto web | `15672` |
| Virtual host | `/` |
| URI AMQP desde host | `amqp://admin:admin@localhost:5672/` |
| URI AMQP desde Docker | `amqp://admin:admin@rabbitmq_dev:5672/` |

> Los puertos publicados solo escuchan en `127.0.0.1` del host. Otros contenedores conectados a `dev_net` acceden directamente a `rabbitmq_dev:5672`. No usar credenciales `admin/admin` en producción.

## Comandos del proyecto

```bash
./manage.sh start       # Crear red si falta y levantar RabbitMQ
./manage.sh stop        # Detener sin borrar datos
./manage.sh restart     # Reiniciar contenedor
./manage.sh status      # Ver estado y healthcheck
./manage.sh logs        # Logs en vivo
./manage.sh shell       # Abrir shell del contenedor
./manage.sh down        # Bajar contenedor y red del proyecto; conserva volumen
```

### Comandos Docker útiles

```bash
docker network ls
docker network inspect dev_net
docker compose ps
docker compose logs --tail=100 rabbitmq
docker exec rabbitmq_dev rabbitmqctl status
docker exec rabbitmq_dev rabbitmqctl list_queues name messages consumers
docker exec rabbitmq_dev rabbitmqctl list_exchanges name type
docker exec rabbitmq_dev rabbitmqctl list_bindings
docker exec rabbitmq_dev rabbitmq-diagnostics ping
```

### Resetear los datos (destructivo)

```bash
./manage.sh down
docker volume rm rabbitmq-dev_rabbitmq_data
./manage.sh start
```

**Atención:** esto elimina colas, mensajes, usuarios y configuración persistida. No ejecutar si querés conservar datos. El nombre de volumen indicado corresponde al nombre de proyecto `rabbitmq-dev` de este Compose.

## Panel gráfico: publicar y leer un mensaje

1. Abrir http://localhost:15672 e iniciar sesión con `admin/admin`.
2. En **Queues and Streams**, crear una cola `dev.test.queue` de tipo **Classic**, durable.
3. Abrir la cola y usar **Publish message** para enviar un mensaje con payload `{"event":"USER_CREATED","id":123}`. En RabbitMQ Management, la publicación directa a la cola usa el exchange por defecto y la routing key igual al nombre de la cola.
4. Usar **Get messages** con `Requeue true` para inspeccionar sin consumir definitivamente el mensaje.
5. Ver métricas de mensajes listos, no confirmados y consumidores.

## Java + Spring Boot (Spring AMQP)

Agregar dependencia Maven al proyecto Spring Boot (dejar que el BOM de Spring Boot gestione la versión):

```xml
<dependency>
  <groupId>org.springframework.boot</groupId>
  <artifactId>spring-boot-starter-amqp</artifactId>
</dependency>
```

En `src/main/resources/application.yml`:

```yaml
spring:
  rabbitmq:
    host: localhost  # rabbitmq_dev si Spring corre en dev_net
    port: 5672
    username: admin
    password: admin
    virtual-host: /
```

Crear la cola y un consumidor (en clases separadas o archivos según tu proyecto):

```java
import org.springframework.amqp.core.Queue;
import org.springframework.amqp.rabbit.annotation.RabbitListener;
import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Configuration;
import org.springframework.stereotype.Component;

@Configuration
class RabbitConfig {
    @Bean
    Queue devQueue() {
        return new Queue("dev.test.queue", true);
    }
}

@Component
class MessageConsumer {
    @RabbitListener(queues = "dev.test.queue")
    public void receive(String message) {
        System.out.println("Recibido: " + message);
    }
}
```

Publicar desde un servicio:

```java
import org.springframework.amqp.rabbit.core.RabbitTemplate;
import org.springframework.stereotype.Service;

@Service
public class MessagePublisher {
    private final RabbitTemplate rabbitTemplate;

    public MessagePublisher(RabbitTemplate rabbitTemplate) {
        this.rabbitTemplate = rabbitTemplate;
    }

    public void publish(String json) {
        rabbitTemplate.convertAndSend("", "dev.test.queue", json);
    }
}
```

El exchange `""` es el exchange por defecto; el routing key `dev.test.queue` dirige a esa cola. Llamar `publish("{\"event\":\"USER_CREATED\",\"id\":123}")` desde tu código o endpoint. El listener consume mensajes automáticamente; si querés inspeccionarlos desde la UI antes de que desaparezcan, detené el consumidor.

## Go (amqp091-go)

Crear módulo e instalar dependencia:

```bash
mkdir rabbitmq-go-example && cd rabbitmq-go-example
go mod init example.com/rabbitmq-go-example
go get github.com/rabbitmq/amqp091-go
```

Crear `main.go`:

```go
package main

import (
    "context"
    "log"
    "os"
    "time"

    amqp "github.com/rabbitmq/amqp091-go"
)

func main() {
    uri := os.Getenv("AMQP_URL")
    if uri == "" {
        uri = "amqp://admin:admin@localhost:5672/"
    }
    conn, err := amqp.Dial(uri)
    if err != nil { log.Fatal(err) }
    defer conn.Close()

    ch, err := conn.Channel()
    if err != nil { log.Fatal(err) }
    defer ch.Close()

    _, err = ch.QueueDeclare("dev.test.queue", true, false, false, false, nil)
    if err != nil { log.Fatal(err) }

    ctx, cancel := context.WithTimeout(context.Background(), 5*time.Second)
    defer cancel()
    err = ch.PublishWithContext(ctx, "", "dev.test.queue", false, false, amqp.Publishing{
        ContentType: "application/json",
        DeliveryMode: amqp.Persistent,
        Body: []byte(`{"event":"USER_CREATED","id":123}`),
    })
    if err != nil { log.Fatal(err) }
    log.Println("Mensaje publicado")
}
```

Ejecutar:

```bash
go run .
# Si Go corre en otro contenedor de dev_net:
AMQP_URL=amqp://admin:admin@rabbitmq_dev:5672/ go run .
```

Para consumir, crear `consumer.go` en otro directorio/módulo o reemplazar temporalmente el `main.go` anterior por este programa:

```go
package main

import (
    "log"
    "os"

    amqp "github.com/rabbitmq/amqp091-go"
)

func main() {
    uri := os.Getenv("AMQP_URL")
    if uri == "" { uri = "amqp://admin:admin@localhost:5672/" }
    conn, err := amqp.Dial(uri)
    if err != nil { log.Fatal(err) }
    defer conn.Close()
    ch, err := conn.Channel()
    if err != nil { log.Fatal(err) }
    defer ch.Close()

    _, err = ch.QueueDeclare("dev.test.queue", true, false, false, false, nil)
    if err != nil { log.Fatal(err) }
    deliveries, err := ch.Consume("dev.test.queue", "", false, false, false, false, nil)
    if err != nil { log.Fatal(err) }
    log.Println("Esperando mensajes. Ctrl+C para salir")
    for msg := range deliveries {
        log.Printf("Recibido: %s", msg.Body)
        if err := msg.Ack(false); err != nil { log.Printf("Ack falló: %v", err) }
    }
}
```

**Importante:** la publicación con `DeliveryMode: Persistent` y la cola durable favorecen la persistencia, pero no sustituyen publisher confirms para garantías de entrega más fuertes. El ejemplo es deliberadamente básico.

## Conectar otros Compose a la misma red

En el Compose de tu aplicación:

```yaml
services:
  app:
    # image: tu-imagen
    networks:
      - dev_net
networks:
  dev_net:
    external: true
```

El host dentro de esa red será `rabbitmq_dev` (no `localhost`). Desde el host de desarrollo usar `localhost:5672`.

## Problemas comunes

- **`network dev_net declared as external, but could not be found`:** ejecutar `./manage.sh start` o `docker network create dev_net`.
- **`port is already allocated`:** comprobar `docker ps` y procesos locales que ocupan 5672 o 15672.
- **Panel no carga:** `./manage.sh status`, `./manage.sh logs`; esperar healthcheck.
- **`ACCESS_REFUSED`:** verificar usuario, contraseña y virtual host. Si cambiaste variables de entorno tras inicializar el volumen, las credenciales persistidas pueden seguir siendo las anteriores. Cambiar con `rabbitmqctl change_password admin NUEVA_CLAVE` o resetear datos conscientemente.
- **`PRECONDITION_FAILED` al declarar una cola:** la cola ya existe con propiedades incompatibles; usar la misma configuración o eliminarla manualmente si es seguro.
- **Los mensajes desaparecen:** puede haber un consumidor activo que los confirma automáticamente.
- **Docker no inicia:** abrir Docker Desktop o iniciar el daemon y repetir.

## Seguridad

Configuración solo para pruebas en máquina local. Para producción usar secretos, credenciales únicas, TLS, políticas de acceso, límites de recursos, monitoreo y estrategia de backup. No publicar los puertos en todas las interfaces sin controles adicionales.
