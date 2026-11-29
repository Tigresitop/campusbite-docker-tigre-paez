param([string]$Servicio = "api")

Set-Location (Split-Path (Split-Path $PSScriptRoot -Parent) -Parent)
$salida = "docs\evidencias\E4_detener_$Servicio.txt"
Remove-Item $salida -ErrorAction SilentlyContinue
$api = "http://localhost:8080"
$corrida = Get-Date -Format "HHmmss"

function Log($texto) {
    Write-Host $texto
    Add-Content -Path $salida -Value $texto -Encoding utf8
}

function Crear-Pedido($clave, $numero) {
    $cuerpo = '{"cliente":"E4-' + $corrida + '-' + $numero + '","productos":[{"nombre":"Cafe","cantidad":1,"precio":"1.00"}]}'
    $inicio = Get-Date
    try {
        $pedido = Invoke-RestMethod -Method Post -Uri "$api/pedidos" -ContentType "application/json" `
            -Headers @{ "Idempotency-Key" = $clave } -Body $cuerpo -TimeoutSec 15
        $resultado = "OK $($pedido.id)"
    } catch {
        $resultado = "FALLO $($_.Exception.Message)"
    }
    $ms = [int]((Get-Date) - $inicio).TotalMilliseconds
    return "$resultado ($ms ms)"
}

$contenedor = docker compose ps -q $Servicio | Select-Object -First 1
$nombre = (docker inspect --format '{{.Name}}' $contenedor).TrimStart('/')
Log "== Se crean 20 pedidos y en el 6 se detiene $nombre =="
$claves = @{}
for ($i = 1; $i -le 20; $i++) {
    if ($i -eq 6) {
        Start-Process docker -ArgumentList "stop", $contenedor -NoNewWindow
        Log "-- docker stop $nombre --"
    }
    $claves[$i] = [guid]::NewGuid().ToString()
    Log "Pedido $i : $(Crear-Pedido $claves[$i] $i)"
    Start-Sleep -Milliseconds 300
}

Log "== Se vuelve a levantar $Servicio =="
docker compose up -d 2>$null
for ($i = 0; $i -lt 60; $i++) {
    try { Invoke-RestMethod "$api/estadisticas" -TimeoutSec 2 | Out-Null; break } catch { Start-Sleep 1 }
}
docker compose ps --format "{{.Name}} {{.Status}}" | ForEach-Object { Log $_ }

Log "== Reenvio de los 20 pedidos con la misma Idempotency-Key =="
for ($i = 1; $i -le 20; $i++) {
    Log "Pedido $i : $(Crear-Pedido $claves[$i] $i)"
}

Start-Sleep 8
Log "== Estado final =="
$todos = Invoke-RestMethod "$api/pedidos"
$pedidos = @($todos | Where-Object { $_.cliente -like "E4-$corrida-*" })
Log "Pedidos E4 guardados: $($pedidos.Count) (se enviaron 20 distintos)"
$pedidos | Group-Object estado | ForEach-Object { Log "  $($_.Name): $($_.Count)" }
