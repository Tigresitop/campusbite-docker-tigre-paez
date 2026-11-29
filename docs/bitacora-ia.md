# Bitácora de IA · Práctica de Dockerización

La bitácora de la Práctica 01 está en [practica01/bitacora-ia.md](practica01/bitacora-ia.md).

## PostgreSQL y evidencias E2 y E4 (Mateo)

Fecha: 2026-11-28. Herramienta: Claude (modelo Claude Opus 5.5).

- **Uso.** Se pidió a la IA pasar los pedidos y las claves de idempotencia de memoria a PostgreSQL, agregar `db` al compose (red `backend`, sin puertos, volumen `pgdata`, `healthcheck`, `depends_on` y `restart`), preparar las evidencias E2 y E4. Se pidió además que el código fuera lo más sencillo posible.

- **Decisiones revisadas**
  - Una sola tabla `pedidos` con la clave de idempotencia como columna `UNIQUE`, e `INSERT ... ON CONFLICT DO NOTHING` para que dos réplicas no creen el mismo pedido.
  - El esquema en `db/init.sql`, que PostgreSQL ejecuta solo la primera vez. Así las dos réplicas no compiten creando la tabla al arrancar.
  - La contraseña la genera el servicio `clave-db` en un volumen, en lugar de dejarla en `.env` o en el compose.
  - Una conexión a la base por petición, sin pool, por sencillez.

- **Ejecucion**
  - La IA adaptó las 28 pruebas para usar la base de datos y las ejecutó contra un PostgreSQL local: pasaron todas.
  - Levantó dos procesos de la API y cocina sobre la misma base. Las consultas alternadas dieron siempre `200`, la clave repetida devolvió el mismo pedido, y 20 `POST` simultáneos con la misma clave crearon un solo pedido.
  - No pudo construir ni levantar los contenedores, porque en su entorno no tenía acceso a Docker Hub. Validó el compose con `docker compose config`.
  - Los scripts de E2 y E4 los ejecuta el equipo en su PC, y los resultados se completan con esas salidas.

- **Casos donde la IA se equivoco**
  - Dentro del proyecto la IA cometió principalmente un error: presentar suposiciones como hechos. Concretamente, que cocina tardaba 10 segundos en morir porque Python ignora la señal de parada fue una deducción de la IA. Encajaba con los datos, pero la IA no lo midió. Esto se verificó después y la explicación se dejó en el código como una "buena respuesta" ante los datos.

## Dockerfiles, compose, Nginx, ADR-02 y evidencias E1 y E3 (John)

| # | Qué le pedí | Qué me respondió | Qué hice yo |
| --- | --- | --- | --- |
| 1 | Que me ayudara a comparar cuál de los dos proyectos (el mío con RMI o el de Mateo con TCP) servía mejor de base para este trabajo. | Recomendó el de Mateo, porque RMI es más complicado de llevar a contenedores y su sistema tiene menos servicios. | Lo revisamos con Mateo y decidimos usar su proyecto. |
| 2 | Cómo empezar a partir del proyecto de Mateo. | Sugirió clonarlo con todo su historial y subirlo a un repositorio nuevo, ya que el enunciado pide partir del proyecto anterior. | Lo cloné con sus commits y lo subí a nuestro repositorio. En el README aclaramos de dónde viene el código. |
| 3 | Ayuda con los Dockerfiles de la API y de Cocina. | Me ayudo con los Dockerfiles. | Los revise, intente hacer cambios (me dieron errores y volví a la versión que funcionaba) y comprobé que corren sin root (`whoami` devuelve `appuser`) y que `/health` responde. |
| 4 | Ayuda con el docker-compose, Nginx y las réplicas. | Me ayudo con la configuración del compose y de Nginx. | La probé y con eso saqué las evidencias E1 y E3. |
| 5 | Le pasé el ADR-02 que escribí (contexto, decisión, alternativas, justificación, consecuencias y escenarios) para que lo revisara y corrigiera la ortografía. | Corrigió la ortografía y me marcó partes que afirmaban cosas no comprobadas (el corte del WebSocket a los 60 s y "lo vimos al probar"), un número de ADR equivocado y que faltaba completar el escenario del WebSocket. | Corregí esas partes: expliqué el timeout sin decir que lo vimos, cambié ADR-03 por ADR-01 y completé el escenario del WebSocket. |
| 6 | Que revisara lo que subió Mateo y qué faltaba según el enunciado. | Señaló que solo la base de datos tenía healthcheck, que el proxy arrancaba antes que la API (en la E4 aparecía `no live upstreams`) y me ayudo con los healthchecks de la API y de Cocina. | Los agregué al compose (al principio con la sangría mal; `docker compose config` lo detectó), comprobé el orden de arranque y lo guardé como evidencia E5. |

### Casos en que la IA se equivocó o no aplicaba

- No tuvo en cuenta que el `.gitignore` del proyecto de Mateo ignoraba `.env.example`, y al hacer `git add` salió el error. Lo arreglamos agregando `!.env.example`.
- No menciono desde el inicio que Nginx resuelve el nombre `api` solo al arrancar, y que al cambiar el número de replicas hay que reiniciar el proxy. Lo notamos despues, al revisar la configuración del cambio de réplicas.
- Al revisar el ADR-02 me sugirio probar lo de Nginx con 3 réplicas para poder decir "lo vimos al probar"; no lo hicimos, así que dejamos la frase como "lo tuvimos en cuenta".
