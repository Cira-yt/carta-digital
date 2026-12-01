# Ficha de prueba — Continuidad / disponibilidad ante caída de una instancia

| Campo | Detalle |
|---|---|
| **ID** | PC-01 |
| **Nombre** | Continuidad del servicio ante pérdida de una instancia de la app |
| **Control / norma relacionada** | OWASP ASVS v4 — **V1.1.1 / V1.4** (arquitectura resiliente, sin punto único de falla en los componentes que atiende tráfico); principio de **disponibilidad** de la tríada CIA |
| **Componente bajo prueba** | Application Load Balancer + Auto Scaling Group (`carta-v2-alb`, `carta-v2-tg`, `carta-v2-asg`) delante de la app Carta Digital |
| **Responsable de ejecución** | Carlos Villarroel |
| **Script de apoyo** | [`scripts/pruebas/prueba-continuidad.sh`](../../scripts/pruebas/prueba-continuidad.sh) |

## 1. Objetivo

Demostrar que el sitio sigue respondiendo sin interrupción perceptible para
el usuario cuando una instancia EC2 de la aplicación deja de estar
disponible (caída real o reemplazo planificado), porque el tráfico está
repartido entre varias instancias detrás del Load Balancer y el Auto
Scaling Group repone automáticamente la capacidad perdida.

Esto responde directamente al punto de la arquitectura anterior (una sola
instancia hacía de app y de base de datos: "si se cae esa instancia, se cae
todo el sitio") documentado en
[`docs/infraestructura-load-balancer-auto-scaling.md`](../infraestructura-load-balancer-auto-scaling.md).

## 2. Alcance y qué NO prueba

- Prueba la **capa de aplicación** (instancias EC2 detrás del ALB). No
  prueba la caída de la base de datos (RDS) — esa es la prueba de manejo de
  errores (ficha aparte).
- No mide rendimiento bajo carga alta (no es una prueba de estrés), solo
  continuidad: que cada petición individual, espaciada en el tiempo, siga
  recibiendo una respuesta válida.

## 3. Pre-condiciones

- Entorno desplegado y sano: `./runbook.sh estado` muestra el Auto Scaling
  Group con sus instancias en `InService` / `Healthy`, y el Target Group
  con todas en `healthy`.
- `scripts/aws/runbook.sh` y la key SSH ya subidos a AWS CloudShell (ver
  `docs/infraestructura-load-balancer-auto-scaling.md`, sección 6).
- Conocer la URL pública (el proxy de Cloudflare), por ejemplo
  `https://carta-v2-proxy.carlos0tapi.workers.dev`.

## 4. Procedimiento

1. **Terminal 1 — cualquier máquina con `bash` y `curl`** (no necesita
   credenciales de AWS; puede ser tu notebook):
   ```bash
   bash scripts/pruebas/prueba-continuidad.sh https://carta-v2-proxy.carlos0tapi.workers.dev
   ```
   Queda pidiendo `/health` una vez por segundo y mostrando cada resultado
   en pantalla, además de guardarlo en un CSV.

2. **Terminal 2 — AWS CloudShell**, con la Terminal 1 ya corriendo:
   ```bash
   ./runbook.sh estado                  # capturar el estado "antes" (instancias sanas)
   ./runbook.sh reemplazar-instancias   # fuerza el reemplazo de las instancias actuales
   ```
   Repetir `./runbook.sh estado` cada 30–60 segundos hasta que las
   instancias nuevas figuren `InService` / `healthy` y las viejas hayan
   desaparecido.

3. Una vez confirmado el reemplazo completo en la Terminal 2, volver a la
   Terminal 1 y cortar con `Ctrl+C`. El script imprime un resumen
   (peticiones totales, fallidas, % de disponibilidad) y deja un archivo
   `resultado-continuidad-AAAAMMDD-HHMMSS.csv` con el detalle de cada
   petición.

4. Guardar como evidencia: el resumen final impreso, el CSV generado, y una
   captura de `./runbook.sh estado` mostrando las instancias nuevas sanas.

## 5. Resultado esperado

- **Disponibilidad = 100%** (o muy cercana; una única petición con timeout
  justo en el segundo del corte de red se considera aceptable, no un
  defecto) durante todo el reemplazo de instancias.
- El campo `commit` del JSON de `/health` puede variar entre peticiones si
  coincide con el momento exacto en que una instancia nueva reemplaza a una
  vieja con otra versión desplegada — no es un fallo, es evidencia de que
  el tráfico efectivamente se repartió entre instancias distintas.
- Ninguna petición debe devolver error 5xx ni quedarse sin respuesta por
  más de los 5 segundos de timeout configurados en el script.

## 6. Resultado obtenido

> _Completar después de ejecutar la prueba:_

- Fecha y hora de ejecución:
- Duración total de la prueba:
- Peticiones totales / fallidas:
- % de disponibilidad:
- Archivo CSV de evidencia:
- Observaciones:

## 7. Conclusión

> _Completar: PASA / NO PASA, y justificación en una línea._
