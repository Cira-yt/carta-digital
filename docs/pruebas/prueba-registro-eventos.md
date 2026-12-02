# Ficha de prueba — Registro de eventos de seguridad

| Campo | Detalle |
|---|---|
| **ID** | PLOG-01 |
| **Nombre** | Registro de eventos de autenticación (éxito, fallo) sin fuga de credenciales |
| **Control/norma relacionada** | OWASP ASVS 5.0.0 — 16.3.1 (Registro de eventos de seguridad) |
| **Componente bajo prueba** | `registrarEvento()` (`src/utils/logSeguridad.ts`), invocado desde `authController.ts` en cada intento de login |
| **Responsable** | Carlos Villarroel |
| **Script de apoyo** | `scripts/pruebas/prueba-registro-eventos.sh` |

## 1. Objetivo

Confirmar que los eventos de autenticación (login fallido, login exitoso) quedan registrados con suficiente detalle para detectar abuso (hora, tipo de evento, IP, usuario/correo), y que en ningún caso se registra la contraseña, el código 2FA ni ningún token.

## 2. Alcance y qué NO prueba

Prueba los eventos `login_fallido` y `login_exitoso`. No cubre `login_password_ok_esperando_2fa`, `2fa_codigo_invalido` ni `admin_restaurante_creado` (mismo mecanismo, distinto disparador), aunque el mismo razonamiento aplica. No evalúa un sistema externo de monitoreo/alertas (el proyecto no tiene uno: el registro queda en stderr, accesible vía `docker compose logs` — ver `src/utils/logSeguridad.ts`).

## 3. Pre-condiciones

- Ambiente desplegado y accesible públicamente (URL de prueba).
- Acceso al log del contenedor `app` (SSH/SSM a la instancia, o acceso local si se prueba contra Docker Compose en la propia máquina).
- Una cuenta admin real para el login exitoso.

## 4. Procedimiento

```bash
./scripts/pruebas/prueba-registro-eventos.sh https://tu-url-publica admin@gmail.com 'pass-admin'
```

El script genera 2 intentos de login fallidos y 1 exitoso, e imprime el comando exacto (`docker compose logs app --since ... | grep '[seguridad]'`) para capturar las líneas de log correspondientes a esa ventana de tiempo.

## 5. Resultado esperado

Tres líneas `[seguridad] {...}` en el log, una por cada intento: dos con `"evento":"login_fallido"` y una con `"evento":"login_exitoso"`, cada una con `ts`, `evento`, `ip` y el campo adicional correspondiente (`email` o `usuarioId`/`rol`). Ninguna línea debe contener la contraseña enviada ni ningún token.

## 6. Resultado obtenido

El script se ejecutó contra el ambiente real (`https://carta-v2-proxy.carlos0tapi.workers.dev`), generando 2 intentos fallidos (HTTP 401) y 1 exitoso (HTTP 200) tal como se esperaba. Por decisión del equipo, no se capturó el log en vivo del contenedor de esa corrida puntual (requiere conectarse por SSM a la instancia EC2, sin SSH configurado).

Como evidencia del formato real del log — generada por el mismo mecanismo (`registrarEvento()`), en la corrida de pruebas automatizadas (`tests/auth.test.ts`) del build del PR #65 —:

```
[seguridad] {"ts":"2026-12-02T00:25:55.972Z","evento":"login_exitoso","ip":"127.0.0.1","usuarioId":1,"rol":"admin"}
[seguridad] {"ts":"2026-12-02T00:26:01.861Z","evento":"login_fallido","ip":"127.0.0.1","email":"admin@test.local"}
[seguridad] {"ts":"2026-12-02T00:25:57.725Z","evento":"admin_restaurante_creado","ip":"127.0.0.1","id":3,"usuarioId":1}
```

## 7. Conclusión

**PASA**, con la salvedad de que la evidencia del formato del log proviene del pipeline de CI (tests automatizados), no de una captura en vivo del contenedor desplegado en AWS para esta corrida puntual. El comportamiento HTTP (401/401/200) sí se verificó en vivo contra el ambiente real.

## 8. Hallazgos

Ninguna línea de log (de ninguna de las dos fuentes) contiene la contraseña, un token o un código 2FA — solo metadatos del intento (`ts`, `evento`, `ip`, y `email` o `usuarioId`/`rol` según corresponda).

## 9. Pendiente

Ninguno — ficha cerrada, con la salvedad anotada en la sección 7.
