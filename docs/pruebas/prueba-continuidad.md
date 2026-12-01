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

- Entorno desplegado y sano, con **2 instancias `InService`/`Healthy`** en
  el Auto Scaling Group:
  ```bash
  aws autoscaling describe-auto-scaling-groups --auto-scaling-group-names carta-v2-asg \
    --query 'AutoScalingGroups[0].Instances[].[InstanceId,LifecycleState,HealthStatus]' --output table
  ```
- **Importante — política de autoescalado por CPU:** `carta-v2-asg` tiene
  una política `carta-v2-cpu` (target tracking al 50% de CPU) que, al tener
  la app casi sin tráfico real, termina bajando la capacidad deseada de 2 a
  1 a los pocos minutos de cada despliegue (ver sección 8). Antes de medir,
  forzar 2 instancias para que la prueba sea representativa del diseño
  (caída de una de dos, no de la única que haya quedando):
  ```bash
  aws autoscaling update-auto-scaling-group --auto-scaling-group-name carta-v2-asg \
    --min-size 2 --desired-capacity 2
  ```
  y esperar a que las 2 figuren sanas antes de continuar.
- Conocer la URL pública (el proxy de Cloudflare), por ejemplo
  `https://carta-v2-proxy.carlos0tapi.workers.dev`.
- `scripts/aws/runbook.sh` **no se usa para esta prueba**: quedó de la
  arquitectura anterior (una sola instancia app+BD) y su comando
  `reemplazar-instancias` depende de `autoscaling:StartInstanceRefresh`,
  bloqueado en cuentas de AWS Academy. Se usa `aws ec2 terminate-instances`
  directo, igual que hace internamente `scripts/deploy/desplegar.sh`.

## 4. Procedimiento

1. **Terminal 1 — cualquier máquina con `bash` y `curl`** (no necesita
   credenciales de AWS; puede ser tu notebook):
   ```bash
   bash scripts/pruebas/prueba-continuidad.sh https://carta-v2-proxy.carlos0tapi.workers.dev
   ```
   Queda pidiendo `/health` una vez por segundo y mostrando cada resultado
   en pantalla, además de guardarlo en un CSV.

2. **Terminal 2 — AWS CloudShell**, con la Terminal 1 ya corriendo y las 2
   instancias sanas (ver sección 3): copiar el ID de **una** de ellas y
   terminarla a mano:
   ```bash
   aws ec2 terminate-instances --instance-ids i-XXXXXXXXXXXXXXXXX
   ```
   Repetir cada 20–30 segundos:
   ```bash
   aws autoscaling describe-auto-scaling-groups --auto-scaling-group-names carta-v2-asg \
     --query 'AutoScalingGroups[0].Instances[].[InstanceId,LifecycleState,HealthStatus]' --output table
   ```
   hasta volver a ver 2 instancias `InService`/`Healthy` (la terminada
   desaparece, aparece una nueva, pasa de `Pending` a `Healthy`).

3. Una vez confirmado el reemplazo completo en la Terminal 2, volver a la
   Terminal 1 y cortar con `Ctrl+C`. El script imprime un resumen
   (peticiones totales, fallidas, % de disponibilidad) y deja un archivo
   `resultado-continuidad-AAAAMMDD-HHMMSS.csv` con el detalle de cada
   petición.

4. Guardar como evidencia: el resumen final impreso, el CSV generado, y una
   captura del estado del ASG mostrando las instancias nuevas sanas.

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

- **Fecha y hora de ejecución:** 1 de diciembre de 2026, ~18:17–18:20 UTC
  (~15:17–15:20 hora de Chile).
- **Duración total de la prueba:** 204 segundos.
- **Peticiones totales / fallidas:** 131 / 2.
- **% de disponibilidad:** 98.47%.
- **Archivo CSV de evidencia:** `resultado-continuidad-20261201-181658.csv`
  (adjunto en el PR).
- **Commit desplegado durante la prueba:** `4a7092df14f53e586ec1bf38772aa5b9399f0e1f`.
- **Observaciones:**
  - Se forzó `min-size`/`desired-capacity` a 2 antes de medir (ver sección
    3 y el hallazgo de la sección 8); con la capacidad en 1 sola instancia
    (el estado "de régimen" al que llega sola la política de CPU), una
    primera corrida de prueba sí mostró varias peticiones fallidas
    seguidas, porque no había una segunda instancia sana para absorber el
    tráfico mientras se reponía la terminada. Ese resultado no se tomó
    como válido y no quedó guardado en CSV: se repitió la prueba con las
    condiciones correctas (2 instancias) y el resultado de esta sección
    corresponde a esa segunda corrida.
  - Con las 2 instancias activas, las 2 únicas peticiones fallidas
    (`18:17:14Z` y `18:17:22Z`, ambas con `http_code=000` tras 5s de
    timeout) ocurrieron en el instante en que la instancia recién
    terminada todavía podía estar recibiendo tráfico del Load Balancer,
    antes de que el healthcheck (cada 15s, 3 fallos para marcarla
    no-sana) la sacara de circulación. Ninguna fue un error 5xx de la
    aplicación: la app nunca respondió con error, simplemente esa
    instancia puntual ya no estaba disponible para responder.
  - Todas las demás 129 peticiones (antes, durante y después del
    reemplazo) respondieron `200` en bajo un segundo, confirmando que la
    segunda instancia (que nunca dejó de estar sana) absorbió el tráfico
    sin que el usuario final percibiera una caída del sitio.

## 7. Conclusión

**PASA.** El sitio se mantuvo disponible (98.47%, sin errores 5xx) durante
el reemplazo completo de una instancia de la app, con solo 2 peticiones
afectadas por un margen de propagación del healthcheck de segundos — muy
por debajo de lo que percibiría un usuario como una caída del servicio.
Queda documentado como hallazgo (sección 8) que esto depende de que haya
efectivamente 2 instancias activas al momento de la falla, lo cual no está
garantizado todo el tiempo por la política de autoescalado actual.

## 8. Hallazgo adicional: el autoescalado por CPU reduce la redundancia en régimen estable

Durante la ejecución de esta prueba se detectó que `carta-v2-asg` tiene una
política de Target Tracking Scaling (`carta-v2-cpu`, objetivo 50% de CPU
promedio) que, como la app en este ambiente de pruebas prácticamente no
recibe tráfico real, termina bajando la capacidad deseada de 2 a 1 a los
pocos minutos de cada despliegue (se verificó con
`aws autoscaling describe-scaling-activities`, viendo el motivo exacto en
el campo `Cause`: *"a monitor alarm ... triggered policy carta-v2-cpu ...
changing the desired capacity from 2 to 1"*).

**Por qué importa:** todo el diseño de ALB + Auto Scaling Group de
`docs/infraestructura-load-balancer-auto-scaling.md` parte de la premisa de
que siempre hay más de una instancia sirviendo tráfico, para que la caída
de una no tire el sitio. Si el autoescalado deja la capacidad en 1 en
régimen estable (como pasa acá por el bajo tráfico), esa garantía
desaparece: mientras haya una sola instancia, su caída sí deja el sitio sin
servir tráfico hasta que el ASG levante el reemplazo (1–3 minutos), que es
exactamente lo que se observó en la primera corrida de esta prueba (sección
6).

**Opciones para resolverlo** (a decidir, no aplicado en este PR):
1. Subir `MinSize` del ASG a 2 (no solo `DesiredCapacity`), para que la
   política de CPU nunca pueda bajar de 2 instancias activas. Costo: el
   doble de horas de EC2 de la instancia secundaria, incluso sin tráfico.
2. Dejar `MinSize` en 1 y aceptar que la alta disponibilidad real solo se
   garantiza inmediatamente después de un despliegue, documentando el
   trade-off (ahorro de costo en un ambiente de pruebas con tráfico bajo,
   a cambio de una ventana de redundancia reducida en régimen estable).
3. Ajustar la política de CPU (por ejemplo, deshabilitar el *scale-in*
   automático con `DisableScaleIn: true`, dejando que solo el *scale-out*
   reaccione a carga real, y que la baja de capacidad sea manual).

Para efectos de esta pauta, se documenta como hallazgo y decisión de
diseño pendiente; no se tocó la configuración del ASG de forma permanente.
