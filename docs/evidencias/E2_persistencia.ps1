Set-Location (Split-Path (Split-Path $PSScriptRoot -Parent) -Parent)
$salida = "docs\evidencias\E2_persistencia.txt"
Remove-Item $salida -ErrorAction SilentlyContinue
$api = "http://localhost:8080"

function Log($texto) {
    Write-Host $texto
    Add-Content -Path $salida -Value $texto -Encoding utf8
}

function Esperar-Api {
    for ($i = 0; $i -lt 60; $i++) {
        try { Invoke-RestMethod "$api/health" -TimeoutSec 2 | Out-Null; return } catch { Start-Sleep 1 }
    }
}

function Crear-Pedido($clave, $cliente) {
    $cuerpo = '{"cliente":"' + $cliente + '","productos":[{"nombre":"Cafe","cantidad":2,"precio":"1.50"}]}'
    Invoke-RestMethod -Method Post -Uri "$api/pedidos" -ContentType "application/json" `
        -Headers @{ "Idempotency-Key" = $clave } -Body $cuerpo
}

Log "== 1) Crear un pedido y esperar a que cocina lo deje listo =="
Esperar-Api
$clave = [guid]::NewGuid().ToString()
$pedido = Crear-Pedido $clave "Persistencia"
Start-Sleep 5
$antes = Invoke-RestMethod "$api/pedidos/$($pedido.id)"
Log "Pedido: $($antes.id) | estado: $($antes.estado) | factura: $($antes.factura)"
Log ("Estadisticas: " + (Invoke-RestMethod "$api/estadisticas" | ConvertTo-Json -Compress))

Log "== 2) docker compose down (sin -v) =="
docker compose down 2>$null
Log "Contenedores corriendo: $((docker compose ps -q | Measure-Object).Count)"
Log "Volumenes que quedan: $((docker volume ls --format '{{.Name}}' | Select-String 'pgdata|secreto') -join ', ')"

Log "== 3) docker compose up -d =="
docker compose up -d 2>$null
Esperar-Api
$despues = Invoke-RestMethod "$api/pedidos/$($pedido.id)"
Log "Pedido: $($despues.id) | estado: $($despues.estado) | factura: $($despues.factura)"
Log ("Estadisticas: " + (Invoke-RestMethod "$api/estadisticas" | ConvertTo-Json -Compress))
$repetido = Crear-Pedido $clave "Persistencia"
Log "Reenvio con la misma Idempotency-Key: id = $($repetido.id) | mismo pedido: $($repetido.id -eq $pedido.id)"

Log "== 4) Tabla pedidos dentro de la base de datos =="
docker compose exec -T db psql -U campusbite -d campusbite -c "SELECT id, cliente, total, estado, factura FROM pedidos ORDER BY creado" | ForEach-Object { Log $_ }

Log "== 5) Pedido nuevo despues de reiniciar =="
$nuevo = Crear-Pedido ([guid]::NewGuid().ToString()) "Despues del reinicio"
Start-Sleep 5
$nuevo = Invoke-RestMethod "$api/pedidos/$($nuevo.id)"
Log "Pedido: $($nuevo.id) | estado: $($nuevo.estado) | factura: $($nuevo.factura)"
