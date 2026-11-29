# Bitácora de IA · Práctica de Dockerización

La bitácora de la Práctica 01 está en [practica01/bitacora-ia.md](practica01/bitacora-ia.md).

## PostgreSQL, ADR-01, ADR-03 y evidencias E2 y E4 (Mateo)

Fecha: 2026-11-28. Herramienta: Claude (modelo Claude Opus 5.5), con acceso a la carpeta del repositorio.

- **Uso.** Se pidió a la IA pasar los pedidos y las claves de idempotencia de memoria a PostgreSQL, agregar `db` al compose (red `backend`, sin puertos, volumen `pgdata`, `healthcheck`, `depends_on` y `restart`), preparar las evidencias E2 y E4, escribir ADR-01 y ADR-03 y completar el README. Se pidió además que el código fuera lo más sencillo posible.
- **Decisiones revisadas.**
  - Una sola tabla `pedidos` con la clave de idempotencia como columna `UNIQUE`, e `INSERT ... ON CONFLICT DO NOTHING` para que dos réplicas no creen el mismo pedido.
  - El esquema en `db/init.sql`, que PostgreSQL ejecuta solo la primera vez. Así las dos réplicas no compiten creando la tabla al arrancar.
  - La contraseña la genera el servicio `clave-db` en un volumen, en lugar de dejarla en `.env` o en el compose.
  - Una conexión a la base por petición, sin pool, por sencillez.
- **Ejecución.**
  - La IA adaptó las 28 pruebas para usar la base de datos y las ejecutó contra un PostgreSQL local: pasaron todas.
  - Levantó dos procesos de la API y cocina sobre la misma base. Las consultas alternadas dieron siempre `200`, la clave repetida devolvió el mismo pedido, y 20 `POST` simultáneos con la misma clave crearon un solo pedido.
  - No pudo construir ni levantar los contenedores, porque en su entorno no tenía acceso a Docker Hub. Validó el compose con `docker compose config`.
  - Los scripts de E2 y E4 los ejecuta el equipo en su PC, y los resultados se completan con esas salidas.
- **Control humano.** Los commits, las ejecuciones de las evidencias y la revisión de los ADR quedan a cargo del equipo.
