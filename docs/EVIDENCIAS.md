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

*Pendiente*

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

*Pendiente*