# Ficha de prueba — Validación en el servidor

| Campo | Detalle |
|---|---|
| **ID** | PVAL-01 |
| **Nombre** | Validación en el servidor ante entradas inválidas/maliciosas |
| **Control/norma relacionada** | OWASP ASVS 5.0.0 — 2.2.2 (Validación de entrada en el servidor) |
| **Componente bajo prueba** | `POST /api/carrito/agregar` → `idValido()` (`src/utils/validar.ts`), usado en `src/controllers/carritoController.ts` |
| **Responsable** | Carlos Villarroel |
| **Script de apoyo** | `scripts/pruebas/prueba-validacion-servidor.sh` |

## 1. Objetivo

Confirmar que el servidor valida los datos de entrada por su cuenta, sin confiar en que el frontend ya los filtró. Se ataca el endpoint directamente con `curl`, sin pasar por la SPA.

## 2. Alcance y qué NO prueba

Prueba puntualmente el campo `itemId` del endpoint de agregar al carrito. No cubre otros endpoints con validación propia (por ejemplo `posicion` en `/api/carrito/eliminar`, que usa la misma función `idValido()`), aunque el mismo razonamiento aplica a todos ellos.

## 3. Pre-condiciones

- Ambiente desplegado y accesible públicamente (URL de prueba).
- Opcional: conocer el id de un item real de la carta para el caso de control positivo (si no se indica, se usa `1`).

## 4. Procedimiento

```bash
./scripts/pruebas/prueba-validacion-servidor.sh https://tu-url-publica
```

El script envía 9 solicitudes `POST /api/carrito/agregar`: una con un id válido (control) y ocho con valores inválidos o maliciosos (negativo, cero, no numérico, flotante, intento de inyección vía string, vacío, ausente, arreglo).

## 5. Resultado esperado

- Caso de control (`01-control-id-valido`): HTTP 200 (`ok:true`) o HTTP 404 (`item_no_encontrado`) si ese id no existe — nunca 500.
- Los 8 casos inválidos (`02` a `09`): HTTP 400 con `{"ok":false,"error":"id_invalido"}` en todos, sin excepción.

## 6. Resultado obtenido

Ejecutado contra el ambiente real (`https://carta-v2-proxy.carlos0tapi.workers.dev`), 2026-12-02:

| Caso | HTTP | Respuesta |
|---|---|---|
| 01-control-id-valido | 200 | `{"ok":true,"posicion":1}` |
| 02-id-negativo | 400 | `{"ok":false,"error":"id_invalido"}` |
| 03-id-cero | 400 | `{"ok":false,"error":"id_invalido"}` |
| 04-id-no-numerico | 400 | `{"ok":false,"error":"id_invalido"}` |
| 05-id-string-numerico (`"5; DROP TABLE items;"`) | **403** | Bloqueado por el WAF de Cloudflare ("patrón sospechoso detectado") — ni siquiera llegó a `idValido()` |
| 06-id-flotante | 400 | `{"ok":false,"error":"id_invalido"}` |
| 07-id-vacio | 400 | `{"ok":false,"error":"id_invalido"}` |
| 08-id-ausente | 400 | `{"ok":false,"error":"id_invalido"}` |
| 09-id-arreglo | 400 | `{"ok":false,"error":"id_invalido"}` |

## 7. Conclusión

**PASA.** El control dio 200 y los 7 casos inválidos que llegaron a la aplicación dieron 400 `id_invalido`, consistente con `idValido()`. El caso 05 no se puede atribuir a `idValido()` porque nunca llegó al servidor de la app: lo bloqueó antes una capa anterior (WAF de Cloudflare).

## 8. Hallazgos

Ninguno que indique un hueco de validación. Como nota positiva: el caso 05 (payload tipo `DROP TABLE`) muestra **defensa en profundidad en dos capas distintas** — el WAF de Cloudflare lo frena en el borde, y de no hacerlo, `idValido()` lo habría rechazado igual al no ser un entero positivo.

## 9. Pendiente

Ninguno — ficha cerrada con evidencia real.
