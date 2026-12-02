# Ficha de prueba — Punto ciego de Semgrep (Community) ante SQLi entre archivos

| Campo | Detalle |
|---|---|
| **ID** | PSEM-01 |
| **Nombre** | Semgrep (edición Community, sin `--pro`) no detecta la inyección SQL de la rama `sqli-no-sano-v2` porque el flujo de dato cruza de archivo |
| **Control / norma relacionada** | OWASP ASVS v4 — **V1.1.3** (uso correcto de herramientas de análisis estático) y A03:2021-Injection; limitación de la herramienta SAST documentada en `docs/jenkins.md`, paso 6 |
| **Componente bajo prueba** | Etapa "Seguridad: OWASP Top 10 (Semgrep)" del `Jenkinsfile` (`semgrep scan --config p/owasp-top-ten --config p/javascript --config p/security-audit`) |
| **Responsable de ejecución** | Carlos Villarroel |
| **Rama/PR de evidencia** | `sqli-no-sano-v2` (PR #60) — vulnerabilidad intencional en `src/models/restauranteModel.ts`, función `obtenerRestaurantePorSlug` |
| **Script de apoyo (explotación en vivo)** | [`scripts/pruebas/prueba-sqli-slug.sh`](../../scripts/pruebas/prueba-sqli-slug.sh) |

## 1. Objetivo

Confirmar si, tras ampliar el ruleset de Semgrep (`p/owasp-top-ten` +
`p/javascript` + `p/security-audit`, ver PR #62), el pipeline de Jenkins
detecta como *blocking finding* la inyección SQL por concatenación directa
de `obtenerRestaurantePorSlug` (PR #60) — y, si no la detecta, entender por
qué.

## 2. Contexto

PR #62 (fusionado a `main`) amplió el Semgrep del pipeline y sí cazó
exitosamente el hallazgo de TLS (`rejectUnauthorized: false` en
`src/config/db.ts`, un patrón contenido en un único archivo). La expectativa
era que, con el mismo ruleset ampliado, el build de PR #60
(`sqli-no-sano-v2`) también fallara por el SQLi.

## 3. Procedimiento

1. Se reconstruyó la rama `sqli-no-sano-v2` desde el `main` ya actualizado
   (con el ruleset ampliado) y se reintrodujo la misma vulnerabilidad:
   concatenación de `slug` dentro del SQL en
   `obtenerRestaurantePorSlug` (`src/models/restauranteModel.ts`).
2. Se corrió el pipeline completo en Jenkins sobre PR #60.
3. Resultado inesperado: **Semgrep reportó 0 findings** (igual que en
   PR #62, pero ahí sí correspondía). Se investigó la causa reproduciendo el
   escenario fuera de Jenkins con el CLI de Semgrep (1.186.0):
   - Se escribió una regla propia en modo `taint` que replica la forma
     típica de una regla de SQLi (fuente: `req.params.$X`/`req.query.$X`;
     sumidero: `$POOL.query(...)`).
   - **Caso A — misma estructura que `sqli-no-sano-v2`:** fuente
     (`req.params.slug`, en `cartaController.ts`) y sumidero
     (`pool.query(... + slug ...)`, en `restauranteModel.ts`) en **archivos
     distintos** → **0 findings**.
   - **Caso B — mismo código, en un único archivo** (fuente y sumidero
     juntos) → **1 finding** (lo detecta sin problema).

## 4. Resultado obtenido

**Confirmado.** La causa no es un error de configuración del pipeline ni una
casualidad: **Semgrep Community (el motor gratuito, sin `--pro` ni login,
que es el que usa `returntocorp/semgrep:latest` en el `Jenkinsfile`) solo
hace seguimiento de dato ("taint tracking") dentro de un mismo archivo.** El
análisis entre archivos ("interfile analysis") es una capacidad de Semgrep
Pro.

En `sqli-no-sano-v2`, el dato no confiable entra en `cartaController.ts`
(`req.params.slug`) y la concatenación insegura ocurre en
`restauranteModel.ts` (capa de modelo, separada por diseño de la capa de
controlador) — exactamente el patrón que el motor gratuito no puede
rastrear. El SQLi de TLS que PR #62 sí detectó estaba contenido en un único
archivo (`db.ts`), por eso ese sí fue visible.

## 5. Conclusión

**PASA (como hallazgo), NO PASA (como expectativa original).** El ruleset
ampliado de Semgrep sigue siendo valioso (cazó el hallazgo de TLS, cubre
patrones de un solo archivo), pero **tiene un punto ciego estructural frente
a arquitecturas en capas** (controller → model), que es precisamente una
buena práctica de diseño — es decir, el propio orden del código reduce la
cobertura de esta herramienta gratuita. Esto se documenta como limitación
conocida de la etapa de SAST del pipeline, no como un defecto a corregir en
el código de la aplicación (el código real, no vulnerable, ya usa consultas
parametrizadas en el 100% de los modelos — ver `docs/OWASP.md`, A03).

La explotación en vivo contra `sqli-no-sano-v2` (sección 6) confirma además
que la vulnerabilidad es real y explotable, no solo un hallazgo teórico de
Semgrep.

## 6. Explotación en vivo (evidencia real)

Se corrió el código de `sqli-no-sano-v2` (PR #60, commit `581b3eb`) en un
ambiente Docker/Postgres local aislado (sin tocar AWS ni datos reales),
cargado con los mismos datos de `db/init.sql`, y se ejecutó
`scripts/pruebas/prueba-sqli-slug.sh` contra `GET /api/restaurantes/:slug`:

1. **Línea base** (`slug=africarestobar`) → HTTP 200, carta normal de
   "Afríca Restobar".
2. **Bypass de tautología** (`x' OR '1'='1' -- x`) → **HTTP 200**, devuelve
   la carta del restaurante id 1 aunque el slug no existe: el `WHERE`
   quedó siempre verdadero. Confirma el punto de inyección.
3. **`UNION SELECT` contra `usuarios`** → **HTTP 200**, y el campo
   `"slug"` de la respuesta JSON contiene
   `$2a$12$gGLgS6Nd0Pkxm6KvftDKBuwh3rQDsdMjDPHsy3DQUfwXLYS.tFFj6` — el
   **hash bcrypt real de la contraseña** del usuario `alondra@gmail.com`
   (rol `cliente`), filtrado desde la tabla `usuarios` a través del
   `UNION`. El campo `"nombre"` muestra el correo (`alondra@gmail.com`) y
   `"fono"` el rol (`cliente`), en las posiciones de columna reutilizadas
   del `SELECT` original.

Esto confirma, con datos reales (no solo con la regla de Semgrep
construida para el diagnóstico), que la vulnerabilidad es explotable de
punta a punta: desde el parámetro de ruta sin sanitizar hasta la
exfiltración de credenciales con hash.

## 7. Pendiente

- Nada pendiente en esta ficha: tanto el diagnóstico del punto ciego de
  Semgrep (sección 3-5) como la explotación en vivo (sección 6) quedaron
  confirmados con evidencia real.
- Evaluar si vale la pena, para una futura fase del proyecto, sumar una
  regla local de Semgrep **no basada en taint** (puramente sintáctica: "toda
  concatenación de string pasada a `.query(...)`") como red de seguridad
  adicional que no dependa de que la herramienta conecte el dato entre
  archivos — o migrar esta etapa a Semgrep Pro / habilitar análisis
  interfile si el proyecto llega a tener licencia.
