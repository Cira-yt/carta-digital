# Ficha de prueba — Autenticación y gestión de sesión

| Campo | Detalle |
|---|---|
| **ID** | PSES-01 |
| **Nombre** | Ciclo completo de autenticación, protección de sesión y cierre de sesión |
| **Control/norma relacionada** | OWASP ASVS 5.0.0 — V6 (Autenticación) y V7 (Gestión de sesión) |
| **Componente bajo prueba** | `authController.ts` (`login`, `logout`, `completarSesion`), `src/middlewares/session.ts`, `src/middlewares/auth.ts` |
| **Responsable** | Carlos Villarroel |
| **Script de apoyo** | `scripts/pruebas/prueba-autenticacion-sesion.sh` |

## 1. Objetivo

Demostrar, con una sola cookie de sesión de principio a fin, que: (a) sin login no se puede entrar al panel de admin, (b) con login sí, (c) el id de sesión cambia al loguearse (mitigación de session fixation, vía `req.session.regenerate()`), y (d) tras cerrar sesión la MISMA cookie deja de servir — la sesión se invalida de verdad en el servidor, no solo se borra en el navegador.

## 2. Alcance y qué NO prueba

Prueba el flujo estándar de login/logout con contraseña (sin 2FA). No cubre el flujo con segundo factor (`verificar2fa`), aunque usa la misma función `completarSesion()` para terminar de armar la sesión. No prueba expiración por tiempo (`maxAge: 4 horas` en `session.ts`), que requeriría esperar 4 horas o manipular el reloj del cliente.

## 3. Pre-condiciones

- Ambiente desplegado y accesible públicamente (URL de prueba).
- Una cuenta con rol `admin` y 2FA desactivado (o completar el 2FA a mano si está activo).

## 4. Procedimiento

```bash
./scripts/pruebas/prueba-autenticacion-sesion.sh https://tu-url-publica admin@gmail.com 'pass-admin'
```

El script ejecuta, en orden y con el mismo archivo de cookies: GET al panel sin login, login, GET al panel con login, logout, GET al panel otra vez con la misma cookie tras el logout.

## 5. Resultado esperado

- Paso 1 (sin login): HTTP 403.
- Paso 2 (login): HTTP 200, `ok:true`, y el valor de la cookie `cartaSid` cambia respecto al que había antes del login.
- Paso 3 (con login): HTTP 200.
- Paso 4 (logout): HTTP 200, `ok:true`.
- Paso 5 (tras logout, misma cookie): HTTP 403 — la sesión ya no es válida en el servidor.

## 6. Resultado obtenido

Ejecutado contra el ambiente real (`https://carta-v2-proxy.carlos0tapi.workers.dev`), 2026-12-02:

| Paso | HTTP | Detalle |
|---|---|---|
| 1 — sin login | 403 | — |
| 2 — login | 200 | `{"ok":true,"nombre":"Administrador","rol":"admin",...}`; el valor de la cookie `cartaSid` cambió respecto al que tenía antes del login |
| 3 — con login | 200 | — |
| 4 — logout | 200 | `{"ok":true}` |
| 5 — tras logout, misma cookie | 403 | — |

Como evidencia complementaria, el mismo flujo de login/logout ya está cubierto por pruebas automatizadas en `tests/auth.test.ts` ("logout destruye la sesión (ya no se puede entrar a /admin después)"), verificadas en verde en el build del PR #65.

## 7. Conclusión

**PASA.** Los 5 pasos dieron exactamente lo esperado: la sesión se regenera al loguearse (mitigación de session fixation) y se invalida de verdad en el servidor al cerrar sesión — la misma cookie deja de servir.

## 8. Hallazgos

Ninguno.

## 9. Pendiente

Ninguno — ficha cerrada con evidencia real.
