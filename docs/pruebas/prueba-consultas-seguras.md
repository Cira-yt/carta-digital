# Ficha de prueba — Consultas seguras (parametrizadas)

| Campo | Detalle |
|---|---|
| **ID** | PSQL-01 |
| **Nombre** | Consultas parametrizadas ante un valor legítimo con apóstrofo |
| **Control/norma relacionada** | OWASP ASVS 5.0.0 — 1.2.4 (Uso de consultas parametrizadas / prepared statements) |
| **Componente bajo prueba** | `POST /api/login` → `buscarPorEmail()` (`src/models/usuarioModel.ts:18-19`, `WHERE email = $1`) |
| **Responsable** | Carlos Villarroel |
| **Script de apoyo** | `scripts/pruebas/prueba-consultas-seguras.sh` |

## 1. Objetivo

Demostrar que un valor de entrada "legítimo" (un correo con apóstrofo, como lo tendría alguien apellidado O'Higgins) no rompe la consulta SQL ni produce un error 500, porque la consulta usa un parámetro (`$1`) y no concatenación de texto.

## 2. Alcance y qué NO prueba

Esta ficha es el contraste directo de PSEM-01 (`docs/pruebas/prueba-semgrep-sqli-crossfile.md`): allá se demuestra qué pasa cuando SÍ se concatena texto sin parametrizar (se puede filtrar datos vía UNION); acá se demuestra que, parametrizando, ni un caso límite normal (un apóstrofo) causa un comportamiento anómalo. No prueba el resto de las consultas del proyecto (aunque las 3 funciones de `usuarioModel.ts` siguen el mismo patrón), ni cubre inyección en otros puntos.

## 3. Pre-condiciones

- Ambiente desplegado y accesible públicamente (URL de prueba).
- No requiere una cuenta real con apóstrofo en el correo: el objetivo es que el login falle igual (401) tanto con el correo normal como con el que tiene apóstrofo, nunca que se rompa.

## 4. Procedimiento

```bash
./scripts/pruebas/prueba-consultas-seguras.sh https://tu-url-publica
```

El script intenta `POST /api/login` tres veces: un caso de control sin apóstrofo, uno con un apóstrofo simple en el correo, y uno con doble apóstrofo (intento de escape manual).

## 5. Resultado esperado

Los 3 casos deben dar HTTP 401 con `{"ok":false,"error":"credenciales_invalidas"}`, sin diferencia de comportamiento entre ellos: ni HTTP 500, ni demora anormal, ni mensaje de error de PostgreSQL en la respuesta.

## 6. Resultado obtenido

Ejecutado contra el ambiente real (`https://carta-v2-proxy.carlos0tapi.workers.dev`), 2026-12-02:

| Caso | HTTP | Respuesta |
|---|---|---|
| 01-control-sin-apostrofo (`no-existe@test.local`) | 401 | `{"ok":false,"error":"credenciales_invalidas"}` |
| 02-email-con-apostrofo (`o'higgins@test.local`) | 401 | `{"ok":false,"error":"credenciales_invalidas"}` |
| 03-email-doble-apostrofo (`o''brien@test.local`) | 401 | `{"ok":false,"error":"credenciales_invalidas"}` |

## 7. Conclusión

**PASA.** Los 3 casos dieron exactamente el mismo resultado (401, sin diferencia de comportamiento ni demora), confirmando que `buscarPorEmail()` (`WHERE email = $1`) maneja el apóstrofo de forma segura por estar parametrizada.

## 8. Hallazgos

Ninguno. Ningún caso devolvió HTTP 500 ni expuso un mensaje de error de PostgreSQL.

## 9. Pendiente

Ninguno — ficha cerrada con evidencia real.
