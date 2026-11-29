# ADR-02 · Exposición de servicios y organización de redes

## Contexto

Al escalar la API a 2 replicas, no podíamos publicar un puerto por replica:
las dos usan el 8000 y en el PC un puerto solo puede tenerlo un contenedor.
Además, el usuario no tendría por qué saber a qué replica conectarse.
    
El navegador solo necesita la página, la API REST y el WebSocket, y todo eso
lo sirve la API. Cocina y la base de datos solo las usa la API. El enunciado
pide que el proxy sea la única entrada y que la base de datos y los servicios
internos no se puedan alcanzar desde fuera.

## Decisión

Solo proxy publica un puerto: ${PROXY_PUERTO:-8080}:80.
Dos redes: frontend (proxy y api) y backend (api, cocina y db), con
backend en internal: true.
La API está en las dos redes y es la única que habla con Cocina y la base
de datos.
Nginx reenvía HTTP y WebSocket con las cabeceras Upgrade y Connection.
Subimos proxy_read_timeout a 3600 s porque Nginx, por defecto, cierra una
conexión a los 60 s si no recibe nada, y el WebSocket puede pasar más tiempo
sin mensajes.

## Alternativas

| Alternativa | Por qué no |
| --- | --- |
| Publicar el puerto de cada servicio | Con 2 replicas no se puede publicar el mismo puerto, y Cocina y la base de datos quedarían expuestas. |
| Una sola red (default) | El proxy podría ver a Cocina y a la base de datos. |
| Publicar la base de datos para administrarla | Queda expuesta. Podemos revisarla con docker compose exec. |
| Traefik o HAProxy | También sirven, pero ya conocíamos Nginx y su configuración es corta. |

## Justificación

Lo comprobamos en la [evidencia E3](EVIDENCIAS.md#e3-los-servicios-internos-no-se-alcanzan-desde-fuera):

Solo proxy publica un puerto (8080). Desde el PC, el 8080 responde y el
8000 y el 9000 no.
Desde el proxy, conectar con Cocina da nc: bad address 'cocina', porque
no está en la red backend.
Desde la API, la conexión con Cocina sí funciona.

## Consecuencias

**Ventajas**
- Solo hay un puerto expuesto, y si está ocupado basta con cambiar
  PROXY_PUERTO.
- Cocina y la base de datos solo son accesibles desde la API.
- Se puede cambiar el número de réplicas sin que el usuario note nada: sigue
  entrando por la misma dirección.

**Limitaciones**
- Nginx resuelve api al arrancar: si cambian las replicas, hay que reiniciar
  el proxy. Lo tuvimos en cuenta al probar el cambio de replicas.
- El proxy es un punto único de fallo.
- Para revisar la base de datos hay que entrar con docker compose exec.

## Estado

Aceptado y aplicado.

## Relación con los escenarios de calidad

**Fallo del servicio de cocina:** Cocina solo es accesible desde la API, que
ya maneja su caída con un plazo máximo y deja el pedido en error_cocina.
**Consulta del estado del pedido:** todas las consultas entran por el mismo
proxy. Con los pedidos en memoria, la respuesta depende de la réplica (E1);
eso lo resolvemos con la base de datos compartida (ADR-01).
**Cliente WebSocket desconectado:** la página se reconecta sola a la misma
dirección cada 2 s. Pero al reconectarse puede caer en otra réplica y no
recibir el aviso de un pedido que procesó la otra. Eso lo analizamos en el
ADR-03 (escalado).