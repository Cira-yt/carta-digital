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

_Pendiente — completar después de correr el script contra el ambiente desplegado, pegando los códigos HTTP y respuestas reales de cada archivo `*.json` generado en la carpeta de evidencia._

## 7. Conclusión

_Pendiente — PASA / NO PASA, según el resultado obtenido._

## 8. Hallazgos

_Pendiente — anotar aquí cualquier caso que haya devuelto HTTP 200 o 500 en vez de 400._

## 9. Pendiente

- Ejecutar el script contra el ambiente real y completar las secciones 6-8.
- Adjuntar la carpeta de evidencia (`resultado-validacion-servidor-*/`) como anexo del informe.
