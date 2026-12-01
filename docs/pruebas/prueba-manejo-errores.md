# Ficha de prueba — Manejo de errores ante caída de la base de datos

| Campo | Detalle |
|---|---|
| **ID** | PME-01 |
| **Nombre** | Manejo de errores de la app cuando RDS deja de responder |
| **Control / norma relacionada** | OWASP ASVS v4 — **V7.4** (manejo de errores sin divulgar información interna) y **V1.1.1** (resiliencia ante fallas de un componente dependiente); equivalente al VUL-17 del informe pnkSecurity |
| **Componente bajo prueba** | Pool de conexiones a RDS (`src/config/db.ts`) + manejador de errores genérico (`src/middlewares/errorHandler.ts`) |
| **Responsable de ejecución** | Carlos Villarroel |
| **Script de apoyo** | [`scripts/pruebas/prueba-manejo-errores.sh`](../../scripts/pruebas/prueba-manejo-errores.sh) |

## 1. Objetivo

Demostrar que, si la base de datos (RDS) deja de estar disponible, la app:

1. No se cae ni deja de responder por completo (el proceso sigue vivo).
2. Devuelve al cliente un error genérico (HTTP 500 con un mensaje fijo),
   sin filtrar detalles internos (stack trace, ruta de archivos, mensaje
   nativo del driver de PostgreSQL, host/usuario/contraseña de la base de
   datos).
3. Se recupera sola en cuanto la base de datos vuelve a estar accesible,
   sin necesidad de reiniciar ni redesplegar la app.

## 2. Alcance y qué NO prueba

- Prueba la **capa de datos** (RDS). No prueba la caída de una instancia de
  la app — esa es la prueba de continuidad
  ([`prueba-continuidad.md`](./prueba-continuidad.md)).
- No mide cuántas peticiones se pierden (no es una prueba de disponibilidad
  con % objetivo); mide el *comportamiento* ante el error: qué código HTTP
  devuelve, qué contenido lleva la respuesta, y si se recupera solo.

## 3. Pre-condiciones

- Entorno desplegado y sano: `/api/restaurantes` responde `200` antes de
  empezar.
- Identificar el security group de RDS y el de las instancias de la app
  (cambian si se recrea la infraestructura; confirmar antes de cada
  ejecución):
  ```bash
  aws rds describe-db-instances --query 'DBInstances[0].VpcSecurityGroups[0].VpcSecurityGroupId' --output text
  aws ec2 describe-security-groups --filters Name=group-name,Values=carta-v2-app-sg \
    --query 'SecurityGroups[0].GroupId' --output text
  ```
  (según el despliegue más reciente: SG de RDS `sg-0a9b5836948c6bd2c`, SG
  de la app `sg-0e62739ce46649a04` — **verificar igual con los comandos de
  arriba**, por si cambiaron).
- Conocer la URL pública (el proxy de Cloudflare), por ejemplo
  `https://carta-v2-proxy.carlos0tapi.workers.dev`.
- **Importante — por qué se corta el acceso a nivel de red y no se detiene
  la instancia de RDS directamente:** `aws rds stop-db-instance` tarda
  varios minutos en parar y en volver a levantar, y en AWS Academy puede
  quedar bloqueado por permisos o reiniciarse solo. Revocar y restablecer
  una regla de security group es inmediato en ambos sentidos y no toca el
  estado ni los datos de la instancia de RDS.

## 4. Procedimiento

1. **Terminal 1 — cualquier máquina con `bash` y `curl`** (no necesita
   credenciales de AWS):
   ```bash
   bash scripts/pruebas/prueba-manejo-errores.sh https://carta-v2-proxy.carlos0tapi.workers.dev
   ```
   Queda pidiendo `/health` y `/api/restaurantes` una vez por segundo,
   mostrando ambos códigos HTTP y revisando el cuerpo de la respuesta de
   `/api/restaurantes` en busca de señales de fuga de información.

2. **Terminal 2 — AWS CloudShell**, con la Terminal 1 ya corriendo y
   confirmando `/api/restaurantes=200`: revocar el acceso de la app a RDS:
   ```bash
   aws ec2 revoke-security-group-ingress \
     --group-id sg-0a9b5836948c6bd2c \
     --protocol tcp --port 5432 \
     --source-group sg-0e62739ce46649a04
   ```

3. Observar la Terminal 1 durante 1–2 minutos. Se espera ver `/health`
   seguir en `200` mientras `/api/restaurantes` pasa a fallar (ver sección
   5). Anotar cuánto tarda en aparecer el primer fallo y si `fuga=si`
   aparece en algún momento (no debería).

4. Restablecer el acceso:
   ```bash
   aws ec2 authorize-security-group-ingress \
     --group-id sg-0a9b5836948c6bd2c \
     --protocol tcp --port 5432 \
     --source-group sg-0e62739ce46649a04
   ```

5. Seguir observando hasta que `/api/restaurantes` vuelva a `200` por sí
   solo (sin reiniciar nada). Cortar con `Ctrl+C` en la Terminal 1.

6. Guardar como evidencia: el resumen final impreso, el CSV generado, y
   (opcional) una captura de una respuesta de `/api/restaurantes` durante
   la caída mostrando el mensaje de error genérico.

## 5. Resultado esperado

- `/health` se mantiene en `200 {"ok":true,...}` durante toda la caída de
  RDS, porque no consulta la base de datos — se documenta como hallazgo
  (sección 8), no como parte del criterio de aprobación de esta prueba.
- `/api/restaurantes` pasa a responder `500` con el cuerpo fijo
  `{"ok":false,"error":"Error interno del servidor."}` (es el mismo
  `errorHandler.ts` que ya cubre el resto de la app) — sin stack trace, sin
  ruta de archivos (`*.ts:línea`), sin `ECONNREFUSED`/`ETIMEDOUT` del
  driver, sin credenciales.
- El proceso de la app no se reinicia ni se cae (los logs de la instancia,
  si son accesibles, no muestran un *crash*; `/health` nunca deja de
  responder).
- Al restablecer la regla del security group, `/api/restaurantes` vuelve a
  `200` sin intervención manual adicional (el pool de `pg` reconecta solo
  en la siguiente consulta).

## 6. Resultado obtenido

_Pendiente de ejecutar contra el entorno real — completar esta sección con
el resumen del script, el CSV adjunto y las observaciones tras la
ejecución._

## 7. Conclusión

_Pendiente — se completa después de ejecutar la prueba._

## 8. Hallazgos esperados a documentar (confirmar con el resultado real)

1. **`/health` no refleja el estado real de la base de datos.** El
   healthcheck que usa el Target Group del ALB (y Docker) solo verifica que
   el proceso de Node esté vivo, no que pueda hablar con RDS. Esto significa
   que, ante una caída de la base de datos, el Load Balancer seguiría
   marcando las instancias como sanas y enviándoles tráfico normalmente,
   aunque todas las rutas que dependen de la base de datos devuelvan 500.
   Ninguna instancia sería retirada de circulación ni habría alerta
   automática por este medio. **Opciones (a decidir, no aplicado en este
   PR):** agregar un `pingDb()` opcional a `/health` con timeout corto, o
   dejar `/health` como *liveness* puro y agregar un endpoint de
   *readiness* separado para monitoreo.
2. **El pool de `pg` no tiene `connectionTimeoutMillis` configurado**
   (`src/config/db.ts`), por lo que ante una base de datos inalcanzable (en
   vez de un rechazo inmediato) cada intento de conexión puede demorar lo
   que tarde el sistema operativo en descartar el paquete TCP, en vez de
   fallar rápido. Confirmar con el tiempo real medido en la columna
   `tiempo_api_s` del CSV de esta prueba; si resulta alto (varios segundos
   o más), documentar como hallazgo y evaluar agregar un timeout explícito
   corto (p. ej. 3–5 segundos) para que los errores sean rápidos y no
   dejen conexiones/clientes esperando innecesariamente.
