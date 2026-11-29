# CampusBite en contenedores

Práctica de Dockerización de Sistemas Distribuidos (UPS).
Integrantes: John Tigre y Mateo Páez.

## Origen del código
Este repositorio parte del CampusBite de la Práctica 01 del grupo Cobos, Párraga y Páez
(https://github.com/MattxPz/mecanismos-comunicacion-cobos-parraga-paez).
Los commits hasta el 19/11/2026 corresponden a esa práctica. Desde el 28/11/2026,
los commits son de esta práctica. La documentación anterior está en `docs/practica01/`.

## Requisitos
- Docker Desktop (Docker Engine y Docker Compose v2) abierto.

## Levantar el sistema
Desde la raíz del repositorio:

```powershell
docker compose up -d --build
```

Luego abre **http://localhost:8080**.

Para ver el estado y los logs:

```powershell
docker compose ps
docker compose logs -f
```

Para detenerlo:

```powershell
docker compose down
```

## Servicios
| Servicio | Qué hace | Puerto | Publicado en el PC |
| --- | --- | --- | --- |
| `proxy` | Nginx. Única entrada; reparte entre las réplicas de la API | 80 | Sí, `8080` |
| `api` | FastAPI: REST, página web y WebSocket. 2 réplicas | 8000 | No |
| `cocina` | Servidor TCP: prepara el pedido, cobra y factura | 9000 | No |
| `db` | PostgreSQL 17: guarda los pedidos y las claves de idempotencia | 5432 | No |
| `clave-db` | Genera la contraseña de la base la primera vez y termina | - | No |

## Configuración
Las variables tienen valores por defecto en `docker-compose.yml`. Para cambiarlas,
copia `.env.example` como `.env` y edítalo:

| Variable | Por defecto | Para qué |
| --- | --- | --- |
| `PROXY_PUERTO` | 8080 | Puerto del sistema en el PC |
| `API_REPLICAS` | 2 | Número de réplicas de la API |
| `COCINA_PUERTO` | 9000 | Puerto TCP de cocina (lo usan cocina y la API) |
| `COCINA_TIEMPO_ESPERA` | 5 | Segundos que la API espera a cocina |
| `COCINA_DEMORA` | 2 | Segundos que tarda cocina en preparar un pedido |

Después de cambiar `.env`, aplica con `docker compose up -d`. Si cambias
`API_REPLICAS`, reinicia también el proxy: `docker compose restart proxy`.

## Base de datos
No hay que configurar nada ni copiar ninguna contraseña. La primera vez que se
levanta el sistema, el servicio `clave-db` genera una contraseña aleatoria en el
volumen `secreto`, y `db` y `api` la leen de ahí. La contraseña no está en el
repositorio ni en `.env`.

Los datos viven en el volumen `pgdata`, así que `docker compose down` no los borra.
Para empezar con la base vacía (borra pedidos y contraseña):

```powershell
docker compose down -v
```

Para revisar la base:

```powershell
docker compose exec db psql -U campusbite -d campusbite -c "SELECT * FROM pedidos"
```

## Pruebas
Las pruebas necesitan un PostgreSQL. Se puede usar uno temporal:

```powershell
docker run -d --name campusbite-pruebas -e POSTGRES_PASSWORD=pruebas -p 5432:5432 postgres:17.2-alpine
$env:PGHOST="localhost"; $env:PGUSER="postgres"; $env:PGPASSWORD="pruebas"
python -m unittest tests.test_pedidos tests.test_cocina_tcp tests.test_avisos
docker rm -f campusbite-pruebas
```

## Documentación
- [Diagrama de despliegue](docs/diagrama-despliegue.png)
- [ADR-01: estado y base de datos](docs/ADR-01_estado_base_de_datos.md)
- [ADR-02: redes y exposición de servicios](docs/ADR-02_redes_y_exposicion.md)
- [ADR-03: escalado](docs/ADR-03_escalado.md)
- [Evidencias](docs/EVIDENCIAS.md)
- [Bitácora de IA](docs/bitacora-ia.md)