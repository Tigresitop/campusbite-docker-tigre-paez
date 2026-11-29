# Código generado con IA (Claude Code, modelo Claude Opus 5.5).
# Ver docs/bitacora-ia.md.

from fastapi import APIRouter

from .db import conectar


router = APIRouter()


@router.get("/estadisticas")
def estadisticas() -> dict[str, object]:
    with conectar() as conexion:
        fila = conexion.execute(
            "SELECT count(*) AS listos, coalesce(sum(total), 0) AS importe "
            "FROM pedidos WHERE estado = 'listo'"
        ).fetchone()
    return {"pedidos_listos": fila["listos"], "importe_total": f"{fila['importe']:.2f}"}
