# ADR-01 · Dónde vive el estado y qué base de datos

## Contexto

Con 2 réplicas, cada una guardaba sus pedidos en memoria: el mismo pedido daba
`404` o `200` y una clave repetida creó dos pedidos ([E1](EVIDENCIAS.md#e1-api-con-2-réplicas-y-pedidos-en-memoria)).

## Decisión

Pedidos y claves en **PostgreSQL** (`db`, volumen `pgdata`), con la clave como
columna `UNIQUE`. La contraseña la genera `clave-db` en el volumen `secreto`:
no se sube al repositorio ni hay pasos manuales.

## Alternativas

| Alternativa | Por qué no |
| --- | --- |
| Sesiones fijas en Nginx | Los datos seguirían repartidos y se perderían al reiniciar. |
| SQLite | Varios contenedores escribiendo un mismo archivo no es seguro. |
| Redis | La persistencia y las consultas hay que armarlas aparte. |
| Contraseña en `.env` o en el compose | Paso manual o credencial subida al repositorio. |

## Justificación

Los datos sobreviven a `down`/`up` ([E2](EVIDENCIAS.md#e2-los-datos-persisten-al-bajar-y-volver-a-levantar-el-sistema))
y reenviar 20 pedidos no creó duplicados ([E4](EVIDENCIAS.md#e4-detener-un-contenedor-mientras-se-crean-pedidos)).

## Consecuencias

- Todas las réplicas ven los mismos datos y la API se puede escalar.
- Cocina sigue en memoria: al reiniciar repite la factura `F-00001` (E2).

## Estado

Aceptado y aplicado.

## Relación con los escenarios de calidad

- [Reintentos sin duplicación](practica01/escenarios-calidad.md#reintentos-sin-duplicación): `UNIQUE` evita duplicados entre réplicas.
- [Consulta del estado del pedido](practica01/escenarios-calidad.md#consulta-del-estado-del-pedido): cualquier réplica responde lo mismo.
