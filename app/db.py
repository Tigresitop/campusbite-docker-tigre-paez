import os
from pathlib import Path

import psycopg
from psycopg.rows import dict_row


COLUMNAS = "id, cliente, productos, total, estado, factura, cobro, error"


def conectar() -> psycopg.Connection:
    archivo = os.environ.get("DB_PASSWORD_FILE")
    clave = Path(archivo).read_text().strip() if archivo else None
    return psycopg.connect(password=clave, autocommit=True, row_factory=dict_row)


def a_pedido(fila: dict[str, object]) -> dict[str, object]:
    pedido = {campo: valor for campo, valor in fila.items() if valor is not None}
    pedido["total"] = f"{fila['total']:.2f}"
    return pedido
