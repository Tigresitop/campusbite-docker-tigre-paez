from pathlib import Path

from app.db import conectar


ESQUEMA = Path(__file__).parent.parent / "db" / "init.sql"


def vaciar_bd() -> None:
    with conectar() as conexion:
        conexion.execute(ESQUEMA.read_text())
        conexion.execute("TRUNCATE pedidos")


def contar_pedidos() -> int:
    with conectar() as conexion:
        return conexion.execute("SELECT count(*) AS n FROM pedidos").fetchone()["n"]
