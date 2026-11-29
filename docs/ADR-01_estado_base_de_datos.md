# ADR-01 · Dónde vive el estado y por qué PostgreSQL

## Contexto

En la Práctica 01 los pedidos y las claves de idempotencia se guardaban en
diccionarios de Python dentro del proceso de la API. Con una sola API funcionaba,
pero al poner 2 réplicas detrás de Nginx (E1) cada réplica tenía su propia copia:

- Un mismo pedido respondía `200` en una réplica y `404` en la otra.
- La misma `Idempotency-Key` creó dos pedidos distintos y Cocina emitió dos facturas.
- La tabla y las estadísticas de la página no coincidían.

Además, todo se perdía al reiniciar el contenedor. El enunciado pide que los datos
persistan y que la base de datos no sea accesible desde fuera.

## Decisión

Los pedidos y las claves de idempotencia viven en PostgreSQL 17 (servicio `db`).
La API ya no guarda estado propio: cualquier réplica puede atender cualquier petición.

- Una tabla `pedidos` creada por `db/init.sql`. La clave de idempotencia es una
  columna `clave` con `UNIQUE`.
- `POST /pedidos` usa `INSERT ... ON CONFLICT (clave) DO NOTHING`. Si la clave ya
  existe, se lee el pedido guardado y se devuelve `200`, o `409` si los datos son otros.
  La base decide quién llega primero, así que dos réplicas no pueden crear el mismo pedido.
- El procesador de cocina guarda cada cambio de estado (`en_cocina`, `listo`,
  `error_cocina`) con un `UPDATE`.
- `GET /estadisticas` es un `count` y un `sum` sobre los pedidos `listo`.
- Los datos están en el volumen `pgdata` y sobreviven a `docker compose down`.
- `db` solo está en la red `backend` y no publica puertos (ADR-02).
- Contraseña: el servicio `clave-db` la genera al azar la primera vez y la escribe en
  el volumen `secreto`. `db` la lee con `POSTGRES_PASSWORD_FILE` y la API con
  `DB_PASSWORD_FILE`. No está en el repositorio ni en `.env`, y no hay pasos manuales.
- `db` tiene `healthcheck` con `pg_isready`, y la API espera a que esté sana
  (`depends_on` con `condition: service_healthy`).

## Alternativas

| Alternativa | Por qué no |
| --- | --- |
| Seguir en memoria | Es lo que falla en E1 y no persiste. |
| Sesiones fijas en Nginx (`ip_hash`) | Cada navegador vería siempre la misma réplica, pero los datos seguirían repartidos y se perderían al reiniciar. |
| SQLite en un volumen | Dos contenedores escribiendo el mismo archivo por un volumen no es seguro. |
| Redis | Es rápido, pero la persistencia hay que configurarla aparte, y las estadísticas y la comparación de datos habría que programarlas a mano. |
| MySQL | También sirve; elegimos PostgreSQL porque ya lo conocíamos y tiene `JSONB` para los productos. |
| Contraseña en `.env` | Hay que copiar `.env.example` y escribirla a mano antes de levantar. |
| Contraseña por defecto en el compose | Quedaría subida al repositorio. |

## Justificación

- Con dos procesos de la API sobre la misma base: las consultas del mismo pedido
  dieron siempre `200`, la clave repetida devolvió siempre el mismo pedido, y 20
  `POST` simultáneos con la misma clave crearon un solo pedido.
- Las 28 pruebas pasan con PostgreSQL.
- La persistencia se comprueba en la [evidencia E2](EVIDENCIAS.md#e2-los-datos-persisten-al-bajar-y-volver-a-levantar-el-sistema).

## Consecuencias

**Ventajas**
- La API se puede escalar: todas las réplicas ven los mismos pedidos (ADR-03).
- La idempotencia funciona entre réplicas y después de reiniciar.
- No hay contraseña que guardar ni pasos manuales.

**Limitaciones**
- Se abre una conexión a la base por cada petición. Es simple, pero con mucha carga
  convendría un pool de conexiones.
- Si `db` se cae, la API responde error en las rutas de pedidos.
- Cocina sigue guardando caja y facturas en memoria. Si su contenedor se reinicia,
  la numeración de facturas vuelve a `F-00001` (E2).
- Si se borra el volumen `secreto` pero no `pgdata`, la contraseña nueva no coincide
  con la de la base. Por eso se borran juntos con `docker compose down -v`.
- Las conexiones WebSocket siguen en la memoria de cada réplica (ADR-03).

## Relación con los escenarios de calidad

**Pedido duplicado:** la restricción `UNIQUE` sobre la clave evita duplicados aunque
los reintentos lleguen a réplicas distintas o después de un reinicio.
**Consulta del estado del pedido:** cualquier réplica responde lo mismo.
**Fallo del servicio de cocina:** el pedido queda guardado como `error_cocina` con el
motivo, y se puede consultar desde cualquier réplica.
