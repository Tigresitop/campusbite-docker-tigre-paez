# ADR-03 · Qué servicios se pueden escalar

## Contexto

Un servicio solo se puede replicar si sus réplicas no guardan estado propio.

## Decisión

| Servicio | Réplicas | Razón |
| --- | --- | --- |
| API (REST) | 2 | Su estado está en PostgreSQL (ADR-01). |
| Cocina (TCP) | 1 | Guarda facturas en memoria: con 2 se repetirían números y cobros. |
| Base de datos | 1 | Una sola base principal. |
| Proxy | 1 | Es el único que publica el puerto. |

El WebSocket queda atado a una réplica: si el pedido lo procesa la otra, el
aviso no llega. Se acepta por ahora; la solución elegida es `LISTEN/NOTIFY`.

## Alternativas

| Alternativa | Por qué no |
| --- | --- |
| Una sola réplica de la API | Se pierde el escalado. |
| Sesiones fijas (`ip_hash`) | Solo llegarían los avisos de los pedidos propios. |
| Redis pub/sub | Agrega otro servicio. |

## Justificación

Al detener `api-1`, Nginx pasó la petición a `api-2` y ninguno de los 20
pedidos falló ([E4](EVIDENCIAS.md#e4-detener-un-contenedor-mientras-se-crean-pedidos)).

## Consecuencias

- La API tolera la caída de una réplica.
- Cocina, base y proxy son puntos únicos de fallo.
- Avisos WebSocket incompletos hasta implementar `LISTEN/NOTIFY`.

## Estado

Aceptado. `LISTEN/NOTIFY` pendiente.

## Relación con los escenarios de calidad

- [Consulta del estado del pedido](practica01/escenarios-calidad.md#consulta-del-estado-del-pedido): sigue funcionando si cae una réplica.
- [Fallo del servicio de cocina](practica01/escenarios-calidad.md#fallo-del-servicio-de-cocina): con una sola cocina, si se detiene, los pedidos quedan en `error_cocina`.
- [Cliente WebSocket desconectado](practica01/escenarios-calidad.md#cliente-websocket-desconectado): al reconectarse puede caer en otra réplica y perder avisos.
