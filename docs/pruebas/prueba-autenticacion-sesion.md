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

_Pendiente — completar con los códigos HTTP reales de cada paso y si el id de sesión efectivamente cambió tras el login._

## 7. Conclusión

_Pendiente — PASA / NO PASA._

## 8. Hallazgos

_Pendiente — anotar si el paso 5 dio HTTP 200 (sesión no invalidada) o si el id de sesión no cambió en el paso 2 (posible session fixation)._

## 9. Pendiente

- Ejecutar el script contra el ambiente real y completar las secciones 6-8.
- Adjuntar la carpeta de evidencia como anexo del informe.
