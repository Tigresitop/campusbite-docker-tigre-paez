# ADR-03 · Qué servicios se pueden escalar

## Contexto

El compose permite tener varias réplicas de un servicio (`deploy.replicas` o
`docker compose up --scale`). Un servicio solo se puede replicar si sus réplicas
no guardan cada una su propio estado, porque Nginx o Docker reparten las
peticiones entre ellas. En E1 vimos qué pasa si no se cumple: pedidos que aparecen
y desaparecen, y cobros duplicados.

## Decisión

| Servicio | Réplicas | Por qué |
| --- | --- | --- |
| `api` | 2 (`API_REPLICAS`) | Desde ADR-01 los pedidos y las claves están en PostgreSQL. Cualquier réplica atiende cualquier petición REST. |
| `cocina` | 1 | Guarda caja, facturas y pedidos ya preparados en memoria. |
| `db` | 1 | PostgreSQL es una sola base primaria. Replicarla necesita configuración de réplica, que no entra en esta práctica. |
| `proxy` | 1 | Es la única entrada y publica el puerto 8080; dos contenedores no pueden publicar el mismo puerto. |

**Cocina no se escala.** Si hubiera 2 réplicas, Docker devolvería las dos
direcciones para el nombre `cocina` y cada pedido podría ir a cualquiera:
- Cada réplica numeraría sus facturas desde `F-00001`: habría números repetidos.
- La idempotencia de cocina es por réplica: un reintento que cae en la otra cobraría dos veces.
- `consultar_resumen` solo vería los pedidos de una de ellas.

Para escalarla habría que mover caja y facturas a la base de datos, igual que se hizo con los pedidos.

**El problema del WebSocket.** Las conexiones WebSocket no se pueden guardar en
una base de datos: cada navegador queda conectado a una réplica concreta, y
`ConnectionManager` solo conoce a sus propios clientes. El aviso de "pedido listo"
lo envía la réplica que procesó el pedido, es decir, la que recibió el `POST`:

- Si el navegador está conectado por WebSocket a `api-1` y su `POST` cae en `api-2`,
  `api-2` avisa a sus clientes y el navegador no recibe nada.
- En los logs de E1 se ve: el WebSocket quedó abierto en `api-2` y los `POST`
  se repartieron entre `api-1` y `api-2`.
- La página no se rompe: el pedido sigue guardado y aparece como `listo` al pulsar
  "Actualizar". Lo que se pierde es el aviso en tiempo real.

Por ahora aceptamos esa limitación y mantenemos 2 réplicas. La solución que
elegimos para cuando se implemente es `LISTEN/NOTIFY` de PostgreSQL: la réplica que
deja un pedido listo hace `NOTIFY`, todas las réplicas escuchan con `LISTEN`, y cada
una lo reenvía a sus propios clientes WebSocket. No necesita un servicio nuevo.

## Alternativas

| Alternativa | Por qué no |
| --- | --- |
| Una sola réplica de la API | No hay problema de avisos, pero se pierde lo que pide la práctica: escalar y tolerar la caída de una réplica (E4). |
| Sesiones fijas con `ip_hash` en Nginx | Cada navegador recibiría los avisos de sus propios pedidos, pero no los de pedidos de otros navegadores conectados a la otra réplica. Además, todo el tráfico de una misma IP iría a una sola réplica. |
| Redis pub/sub | Funciona igual que `LISTEN/NOTIFY`, pero agrega un servicio más que mantener. |
| Que la página consulte cada pocos segundos | Funciona con cualquier réplica, pero deja de ser un aviso en tiempo real y multiplica las peticiones. |

## Consecuencias

**Ventajas**
- Si se detiene una réplica de la API, la otra sigue atendiendo con los mismos datos; en E4 ningún pedido falló.
- Se puede subir `API_REPLICAS` sin cambiar código.

**Limitaciones**
- Los avisos WebSocket llegan solo si el navegador y el `POST` caen en la misma
  réplica, hasta implementar `LISTEN/NOTIFY`.
- Nginx resuelve `api` al arrancar: al cambiar las réplicas hay que reiniciar el proxy (ADR-02).
- Cocina, `db` y el proxy siguen siendo puntos únicos de fallo.
- Si una réplica se detiene mientras procesa un pedido, ese pedido puede quedar en
  `en_cocina`, porque nadie retoma el procesamiento.

## Relación con los escenarios de calidad

**Consulta del estado del pedido:** cualquier réplica responde lo mismo (ADR-01).
**Cliente WebSocket desconectado:** la página se reconecta sola, pero al reconectarse
puede caer en otra réplica; los avisos dependen de dónde caiga, como se explica arriba.
**Fallo del servicio de cocina:** con una sola réplica de cocina, los pedidos que llegan
mientras está detenida quedan en `error_cocina` y no se reintentan cuando vuelve. Además,
Cocina ignora la señal de parada, así que `docker stop` la termina a la fuerza y corta los
pedidos que estaba preparando (E4).
