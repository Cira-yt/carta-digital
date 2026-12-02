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

_Pendiente — completar pegando aquí las líneas de log reales capturadas con `docker compose logs`._

## 7. Conclusión

_Pendiente — PASA / NO PASA._

## 8. Hallazgos

_Pendiente — anotar si alguna línea de log incluyó la contraseña, un token, o si falta alguno de los 3 eventos esperados._

## 9. Pendiente

- Ejecutar el script contra el ambiente real, capturar el log y completar las secciones 6-8.
- Adjuntar `log-seguridad.txt` como anexo del informe.
