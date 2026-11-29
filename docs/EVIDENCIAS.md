# Evidencias del comportamiento

## E1: API con 2 réplicas y pedidos en memoria

**Objetivo:** ver qué pasa al escalar la API a 2 réplicas detrás de Nginx cuando los pedidos
y las claves de idempotencia todavía se guardan en memoria (antes de agregar la base de datos).

**Cómo se hizo:**
1. `docker compose up -d --build` con `API_REPLICAS=2` (valor por defecto).
2. Desde la página (`http://localhost:8080`) se creó un pedido y se pulsó "Actualizar" varias veces.
3. Con PowerShell se creó un pedido, se consultó 6 veces con `GET /pedidos/{id}`
   y se repitió 4 veces el mismo `POST /pedidos` con la misma `Idempotency-Key`.

**Resultado:**
- Las consultas al mismo pedido alternaron entre `404` y `200`.
- El mismo pedido se envió 5 veces con la misma `Idempotency-Key` (desde PowerShell).
  Aun asi quedaron **dos pedidos distintos** (`86e8b28a...` y `1389d157...`)
  y Cocina emitió **dos facturas** (`F-00002` y `F-00003`): un cobro duplicado.
- En la página, una vez las estadísticas mostraban 1 pedido con la tabla vacía,
  y otra vez la tabla mostraba el pedido con las estadísticas en 0.

**Explicación:** Nginx reparte las peticiones en turnos entre `api-1` y `api-2`.
Cada réplica guarda los pedidos y las claves de idempotencia en su propia memoria,
así que una no conoce lo que creó la otra. En los logs se ve que el pedido se creó en `api-2`
y que las consultas que llegaron a `api-1` respondieron `404`. La clave repetida llegó a `api-1`,
que no la conocía, y creó otro pedido. Por eso la API solo se puede escalar si el estado
vive en un lugar compartido (ver ADR-01 y ADR-03).

**Resultado inesperado:** al pulsar "Actualizar" en la página, la tabla no cambiaba aunque se
pulsara varias veces. La página hace 2 peticiones por clic (`/pedidos` y `/estadisticas`), y con
el reparto en turnos cada una caía siempre en la misma réplica. El orden solo cambió cuando
otra petición se coló en medio.

**Archivos:**
- [Salida de los comandos](evidencias/E1_api_replicas_memoria.txt)
- [Logs de la API y cocina](evidencias/E1_logs.txt)
- [Página: estadísticas con 1 pedido y tabla vacía](evidencias/E1_tabla_vacia.png)
- [Página: tabla con el pedido y estadísticas en 0](evidencias/E1_estadisticas_en_cero.png)


## E2: Los datos persisten al bajar y volver a levantar el sistema

**Objetivo:** comprobar que los pedidos y las claves de idempotencia sobreviven a
`docker compose down` y `docker compose up -d`, ahora que viven en PostgreSQL.

**Cómo se hizo:** con el sistema levantado se ejecutó, desde la raíz del repositorio:

```powershell
powershell -ExecutionPolicy Bypass -File docs\evidencias\E2_persistencia.ps1
```

El script:
1. Crea un pedido y espera a que cocina lo deje `listo`.
2. Ejecuta `docker compose down` (sin `-v`) y muestra que los volúmenes `pgdata` y `secreto` siguen.
3. Ejecuta `docker compose up -d`, consulta el mismo pedido y las estadísticas, y reenvía
   el `POST` con la misma `Idempotency-Key`.
4. Muestra la tabla `pedidos` desde dentro del contenedor `db`.
5. Crea un pedido nuevo para ver qué factura le da cocina después del reinicio.

**Resultado:**
- El pedido `2aa90861...` estaba `listo` con factura `F-00001` antes de bajar el sistema,
  y siguió igual después de volver a levantarlo.
- Las estadísticas fueron las mismas antes y después: 1 pedido listo, importe `3.00`.
- Tras `docker compose down` no quedó ningún contenedor, pero los volúmenes
  `campusbite-docker-tigre-paez_pgdata` y `campusbite-docker-tigre-paez_secreto` seguían.
  En la lista también salen volúmenes de otros proyectos del equipo, porque el filtro busca
  cualquier nombre con `pgdata`.
- Reenviar el `POST` con la misma `Idempotency-Key` devolvió el mismo pedido (`mismo pedido: True`).
- La tabla `pedidos` dentro de `db` tenía ese pedido.
- **Resultado inesperado:** el pedido nuevo creado después del reinicio recibió también la
  factura `F-00001`.

**Explicación:** los pedidos y las claves de idempotencia están en PostgreSQL, y sus datos
viven en el volumen `pgdata`. `docker compose down` borra los contenedores pero no los
volúmenes, así que al levantar de nuevo la base tiene lo mismo que antes. Como la clave también
quedó guardada, el reenvío no creó otro pedido. La contraseña tampoco cambió, porque está en el
volumen `secreto` y `clave-db` solo la genera si no existe.

La factura repetida pasa porque Cocina todavía guarda caja y facturación en memoria: al
reiniciarse su contenedor, el contador vuelve a empezar. Ahora hay dos pedidos distintos con
`F-00001`. Para evitarlo, las facturas también tendrían que guardarse en la base (ver ADR-01).

**Archivos:**
- [Script](evidencias/E2_persistencia.ps1)
- [Salida del script](evidencias/E2_persistencia.txt)

## E3: Los servicios internos no se alcanzan desde fuera

**Objetivo:** comprobar que el proxy es el único punto de entrada y que las redes separan a los servicios.

**Cómo se hizo:** con el sistema levantado se revisaron los puertos publicados con
`docker compose ps`, se probó la conexión desde el PC con `Test-NetConnection`, y desde dentro
de los contenedores `proxy` y `api` se intentó conectar con Cocina.

**Resultado:**
- Solo `proxy` publica un puerto en el PC (`8080`). La API (`8000`) y Cocina (`9000`) no.
- Desde el PC: `8080` responde, `8000` y `9000` no.
- Desde el contenedor `proxy`: `nc: bad address 'cocina'`; ni siquiera encuentra el nombre.
- Desde un contenedor `api`: se conecta con Cocina sin problema.

**Explicación:** en el compose solo `proxy` tiene `ports`, así que es lo único que se publica.
Hay dos redes: `frontend` (proxy y API) y `backend` (API y Cocina; luego también la base de datos).
El proxy solo está en `frontend`, por eso no puede ver a Cocina. La API está en las dos redes
y es la única que habla con Cocina. Además, `backend` es `internal: true`, así que no tiene salida
a internet (ver ADR-02).

**Archivos:**
- [Salida de las pruebas](evidencias/E3_servicios_internos.txt)

## E4: Detener un contenedor mientras se crean pedidos

**Objetivo:** ver qué pasa con los pedidos cuando un contenedor se detiene a mitad de
una serie de pedidos, y comprobar que reenviarlos con la misma `Idempotency-Key`
no crea duplicados.

**Cómo se hizo:** con el sistema levantado se ejecutó:

```powershell
powershell -ExecutionPolicy Bypass -File docs\evidencias\E4_detener_contenedor.ps1 -Servicio api
powershell -ExecutionPolicy Bypass -File docs\evidencias\E4_detener_contenedor.ps1 -Servicio cocina
```

El script:
1. Envía 20 pedidos seguidos, cada uno con su propia `Idempotency-Key`, y anota el resultado y el tiempo de cada uno.
2. Antes del pedido 6 ejecuta `docker stop` sobre un contenedor del servicio indicado (`api-1` o `cocina-1`).
3. Vuelve a levantar el servicio con `docker compose up -d`.
4. Reenvía los 20 pedidos con las mismas claves.
5. Cuenta cuántos pedidos quedaron guardados y en qué estado.

Después se consultó la tabla `pedidos` y el log de Nginx:

```powershell
docker compose exec -T db psql -U campusbite -d campusbite -c "SELECT cliente, estado, factura, error FROM pedidos WHERE cliente LIKE 'E4-%' ORDER BY creado"
docker compose logs proxy | Select-String "upstream"
```

**Resultado con `api`:**
- Los 20 pedidos respondieron bien, entre 12 y 17 ms; ninguno falló ni tardó más al detener `api-1`.
- En el log de Nginx hay una sola petición afectada: a las 23:32:27 un `POST /pedidos` recibió
  `Connection refused` de `api-1` (`172.23.0.2`), y Nginx la marcó como `temporarily disabled`.
- Tras levantar `api-1` y reenviar los 20 pedidos con sus claves, cada uno devolvió el mismo ID.
- Quedaron 20 pedidos guardados, todos `listo`, con facturas `F-00002` a `F-00021`.

**Resultado con `cocina`:**
- La API respondió bien a los 20 `POST`, también mientras Cocina estaba detenida.
- Quedaron 20 pedidos guardados: 9 `listo` y 11 en `error_cocina`. En la base se ven tres errores distintos:

| Pedidos | Estado | Error guardado |
| --- | --- | --- |
| 1 a 9 | `listo` (`F-00022` a `F-00030`) | - |
| 10 a 15 | `error_cocina` | Cocina cerró la conexión sin responder |
| 16 a 18 | `error_cocina` | Cocina no respondió en 5 s |
| 19 y 20 | `error_cocina` | No se pudo conectar con cocina en cocina:9000 (gaierror) |

- Al reenviarlos con la misma clave, los 11 pedidos con error siguieron en `error_cocina`.

**Explicación con `api`:** cuando `api-1` dejó de aceptar conexiones, Nginx no pudo
conectarse y pasó la petición a `api-2`. Esto es posible porque la petición todavía no había
llegado a `api-1`; Nginx no reintenta un `POST` que ya entregó. Luego dejó de enviarle tráfico
durante unos segundos. Como los pedidos están en PostgreSQL, `api-2` tenía los mismos datos y el
cliente no notó nada. Esto confirma que la API se puede escalar y tolera la caída de una réplica
(ADR-03).

Las líneas `no live upstreams` de 23:31:59 a 23:32:09 son de E2, no de E4: corresponden a los
segundos posteriores a `docker compose up -d`, cuando las réplicas todavía no aceptaban
conexiones. El script de E2 reintentaba `/health` hasta que respondieron.

**Explicación con `cocina`:** la API guarda el pedido y responde antes de llamar a Cocina,
que se llama en segundo plano. Por eso el cliente siempre recibió respuesta y ningún pedido se
perdió. Los tres errores muestran las etapas de la caída de Cocina:

1. **Pedidos 1 a 9:** Cocina los preparó aunque el `docker stop` ya se había enviado antes del
   pedido 6. Siguió funcionando unos segundos porque Python, como proceso principal del
   contenedor, ignora la señal de parada (SIGTERM). Docker esperó su plazo (10 s por defecto) y lo terminó a la fuerza.
2. **Pedidos 10 a 15:** estaban en preparación (2 s de demora) cuando Cocina fue terminada.
   La conexión se cortó sin respuesta.
3. **Pedidos 16 a 18:** Cocina ya no respondía, y la API esperó los 5 s de `COCINA_TIEMPO_ESPERA` antes de marcar el error.
4. **Pedidos 19 y 20:** el contenedor ya estaba detenido y Docker dejó de resolver el nombre
   `cocina` (`gaierror`).

En todos los casos la API no se cayó y guardó el motivo del error. Pero los pedidos con error no
se recuperan: al reenviarlos, la idempotencia devuelve el pedido ya guardado y no lo vuelve a
mandar a Cocina. Para recuperarlos haría falta un reintento automático, que el sistema no tiene.

**Archivos:**
- [Script](evidencias/E4_detener_contenedor.ps1)
- [Salida con api](evidencias/E4_detener_api.txt)
- [Salida con cocina](evidencias/E4_detener_cocina.txt)
- [Pedidos E4 en la base de datos](evidencias/E4_detalle_bd.txt)
- [Log de Nginx](evidencias/E4_logs_proxy.txt)

## E5: Orden de arranque con healthchecks

**Objetivo:** que ningún servicio empiece a atender antes de que sus dependencias estén listas.

**Como se hizo:** agregamos healthchecks en el compose:
- `api`: pide `/health` dentro del contenedor.
- `cocina`: abre una conexión TCP y le manda `{"tipo": "resumen"}`; si no responde `"ok"`, se marca como no sana.
- `db`: ya tenía `pg_isready`.

Y cambiamos los `depends_on` a `condition: service_healthy`: la `api` espera a `cocina` y a `db`,
y el `proxy` espera a la `api`. Luego levantamos todo desde cero con `docker compose up -d --build`
y buscamos `no live upstreams` en el log del proxy.

**Resultado:** los servicios arrancaron en este orden:

| Servicio | Estado | Tiempo |
| --- | --- | --- |
| `clave-db` | Exited (genero la contraseña) | 1.1 s |
| `cocina` | Healthy | 6.8 s |
| `db` | Healthy | 6.8 s |
| `api-1` y `api-2` | Healthy | 12.7 s |
| `proxy` | Started | 12.7 s |

El proxy arranco recién cuando las dos replicas estaban sanas, y en su log no apareció
ningún `no live upstreams`.

**Comparación:** antes, sin healthchecks, el proxy arrancaba apenas se creaba la API, aunque
Uvicorn todavía no aceptara conexiones. En el log de Nginx que guardamos en E4 se ven líneas
`no live upstreams` de 23:31:59 a 23:32:09, justo después de levantar el sistema (corresponden al
arranque de E2). Con los healthchecks eso ya no pasa.

**Limitación:** esto solo controla el orden al arrancar. Si una réplica se cae después,
`restart: unless-stopped` la vuelve a levantar cuando su proceso termina, y Nginx deja de
enviarle tráfico mientras no responde (ver E4). Pero Docker Compose no reinicia un contenedor
solo porque su healthcheck diga `unhealthy`; eso lo hacen orquestadores como Swarm o Kubernetes.

**Archivos:**
- [Salida de las pruebas](evidencias/E5_healthchecks.txt)