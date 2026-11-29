CREATE TABLE IF NOT EXISTS pedidos (
    id TEXT PRIMARY KEY,
    clave TEXT NOT NULL UNIQUE,
    cliente TEXT NOT NULL,
    productos JSONB NOT NULL,
    total NUMERIC NOT NULL,
    estado TEXT NOT NULL,
    factura TEXT,
    cobro TEXT,
    error TEXT,
    creado TIMESTAMPTZ NOT NULL DEFAULT now()
);
