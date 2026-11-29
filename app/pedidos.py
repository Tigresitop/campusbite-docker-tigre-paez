import logging
from collections.abc import Callable
from typing import Annotated
from uuid import uuid4

from fastapi import APIRouter, BackgroundTasks, Header, HTTPException, Request, Response, status
from fastapi.exceptions import RequestValidationError
from fastapi.responses import JSONResponse
from psycopg.types.json import Jsonb
from starlette.background import BackgroundTask

from .db import COLUMNAS, a_pedido, conectar
from .modelos import PedidoNuevo, TextoRequerido


logger = logging.getLogger(__name__)
router = APIRouter(prefix="/pedidos")


async def datos_invalidos(_request: Request, error: RequestValidationError) -> JSONResponse:
    detalles = [
        {"loc": detalle["loc"], "msg": detalle["msg"], "type": detalle["type"]}
        for detalle in error.errors()
    ]
    return JSONResponse(status_code=422, content={"detail": detalles})


async def procesar_en_segundo_plano(procesar: Callable[[str], object], pedido_id: str) -> None:
    try:
        await BackgroundTask(procesar, pedido_id)()
    except Exception:
        with conectar() as conexion:
            conexion.execute(
                "UPDATE pedidos SET estado = 'error_cocina' WHERE id = %s AND estado <> 'listo'",
                (pedido_id,),
            )
        logger.exception("Fallo al procesar el pedido %s", pedido_id)


def preparar_pedido(datos: PedidoNuevo, pedido_id: str) -> dict[str, object]:
    productos = []
    total_centavos = 0
    for producto in datos.productos:
        precio = f"{producto.precio:.2f}"
        total_centavos += producto.cantidad * int(producto.precio * 100)
        productos.append({
            "nombre": producto.nombre,
            "cantidad": producto.cantidad,
            "precio": precio,
        })

    unidades, centavos = divmod(total_centavos, 100)
    return {
        "id": pedido_id,
        "cliente": datos.cliente,
        "productos": productos,
        "total": f"{unidades}.{centavos:02d}",
        "estado": "pendiente",
    }


@router.post(
    "",
    status_code=status.HTTP_201_CREATED,
    responses={
        200: {
            "model": dict[str, object],
            "description": "Pedido existente devuelto por idempotencia",
        },
        409: {"description": "Clave reutilizada con datos diferentes"},
    },
)
def crear_pedido(
    datos: PedidoNuevo,
    solicitud: Request,
    respuesta: Response,
    tareas: BackgroundTasks,
    clave: Annotated[TextoRequerido, Header(alias="Idempotency-Key")],
) -> dict[str, object]:
    pedido = preparar_pedido(datos, str(uuid4()))
    with conectar() as conexion:
        fila = conexion.execute(
            f"""INSERT INTO pedidos (id, clave, cliente, productos, total, estado)
                VALUES (%s, %s, %s, %s, %s, %s)
                ON CONFLICT (clave) DO NOTHING
                RETURNING {COLUMNAS}""",
            (pedido["id"], clave, pedido["cliente"], Jsonb(pedido["productos"]),
             pedido["total"], pedido["estado"]),
        ).fetchone()
        if fila is None:
            fila = conexion.execute(
                f"SELECT {COLUMNAS} FROM pedidos WHERE clave = %s", (clave,)
            ).fetchone()
            if (fila["cliente"], fila["productos"]) != (pedido["cliente"], pedido["productos"]):
                raise HTTPException(
                    status_code=status.HTTP_409_CONFLICT,
                    detail="Idempotency-Key ya usada con datos diferentes",
                )
            respuesta.status_code = status.HTTP_200_OK
            return a_pedido(fila)

    procesar_pedido = getattr(solicitud.app.state, "procesar_pedido", None)
    if procesar_pedido is not None:
        tareas.add_task(procesar_en_segundo_plano, procesar_pedido, fila["id"])
    return a_pedido(fila)


# Generado con IA (Claude Code). Ver docs/bitacora-ia.md.
@router.get("")
def listar_pedidos() -> list[dict[str, object]]:
    with conectar() as conexion:
        filas = conexion.execute(f"SELECT {COLUMNAS} FROM pedidos ORDER BY creado").fetchall()
    return [a_pedido(fila) for fila in filas]


@router.get("/{id}")
def consultar_pedido(id: str) -> dict[str, object]:
    with conectar() as conexion:
        fila = conexion.execute(f"SELECT {COLUMNAS} FROM pedidos WHERE id = %s", (id,)).fetchone()
    if fila is None:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Pedido no encontrado")
    return a_pedido(fila)
