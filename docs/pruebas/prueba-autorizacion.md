# Ficha de prueba — Autorización (control de acceso)

| Campo | Detalle |
|---|---|
| **ID** | PAUT-01 |
| **Nombre** | Control de acceso al panel de administración por rol |
| **Control/norma relacionada** | OWASP ASVS 5.0.0 — V8 (Autorización) |
| **Componente bajo prueba** | `requireAdmin` (`src/middlewares/auth.ts`), aplicado a todo `adminRouter` (`src/routes/admin.ts`) |
| **Responsable** | Carlos Villarroel |
| **Script de apoyo** | `scripts/pruebas/prueba-autorizacion.sh` |

## 1. Objetivo

Confirmar que una acción reservada al rol `admin` (ver/gestionar el panel de administración) está protegida de verdad en el servidor, no solo escondida en el frontend, probando con tres identidades distintas contra el mismo endpoint.

## 2. Alcance y qué NO prueba

Prueba el caso general de acceso al panel (`GET /admin/restaurantes`), que alcanza para demostrar el control porque `requireAdmin` se aplica a nivel de router (toda la familia `/admin/*` pasa por el mismo chequeo). No prueba autorización horizontal entre dos restaurantes administrados por la misma cuenta admin (ese otro caso — cambio de `restauranteId` en sesión — ya está cubierto por las pruebas automatizadas existentes en `tests/ventas.test.ts`).

## 3. Pre-condiciones

- Ambiente desplegado y accesible públicamente (URL de prueba).
- Dos cuentas ya sembradas por `src/scripts/seed.ts`: `admin@gmail.com` (rol `admin`) y `alondra@gmail.com` (rol `cliente`), con sus respectivas contraseñas.
- Si el admin de prueba tiene 2FA activado, desactivarlo temporalmente para esta demostración puntual (panel `/admin/seguridad`), o completar el segundo factor a mano antes del paso 3 del script.

## 4. Procedimiento

```bash
./scripts/pruebas/prueba-autorizacion.sh https://tu-url-publica admin@gmail.com 'pass-admin' alondra@gmail.com 'pass-cliente'
```

El script prueba `GET /admin/restaurantes` en tres escenarios con la misma petición: (1) sin sesión, (2) con sesión de rol `cliente`, (3) con sesión de rol `admin` (control positivo).

## 5. Resultado esperado

- Caso 1 (sin sesión): HTTP 403 — "Debe iniciar sesión."
- Caso 2 (rol cliente): HTTP 403 — "No tiene permisos de administrador."
- Caso 3 (rol admin): HTTP 200 — el panel real.

## 6. Resultado obtenido

Ejecutado contra el ambiente real (`https://carta-v2-proxy.carlos0tapi.workers.dev`), 2026-12-02:

| Caso | HTTP |
|---|---|
| 1 — sin sesión | 403 |
| 2 — rol cliente (`alondra@gmail.com`) | 403 |
| 3 — rol admin (`admin@gmail.com`, control positivo) | 200 |

Como evidencia complementaria, el mismo control ya está cubierto por pruebas automatizadas en `tests/auth.test.ts` ("acceder a /admin sin sesión devuelve 403", "un usuario autenticado pero sin rol admin no puede entrar a /admin"), verificadas en verde en el build del PR #65.

## 7. Conclusión

**PASA.** Los 3 casos dieron exactamente el resultado esperado — sin escalamiento de privilegios.

## 8. Hallazgos

Ninguno.

## 9. Pendiente

Ninguno — ficha cerrada con evidencia real.
