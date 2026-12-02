#!/bin/bash
# =============================================================================
# Carta Digital — prueba de validación en el servidor (ASVS 2.2.2)
#
# Qué demuestra: que el servidor valida los datos de entrada por su cuenta
# (con idValido(), src/utils/validar.ts) y nunca confía en lo que mande el
# cliente, aunque el frontend ya filtre esos mismos casos. Se ataca
# directamente el endpoint con curl, saltándose el frontend por completo.
#
# Endpoint bajo prueba: POST /api/carrito/agregar (src/controllers/carritoController.ts)
# itemId pasa por idValido(): rechaza undefined/null/"", no-enteros y <= 0.
#
# Cómo se usa:
#   ./prueba-validacion-servidor.sh https://tu-url-publica
#
# No necesita sesión iniciada (el carrito es por sesión anónima), pero sí
# necesita el token CSRF de la sesión (igual que cualquier POST del sitio).
# =============================================================================
set -uo pipefail

URL="${1:?Uso: ./prueba-validacion-servidor.sh https://tu-url-publica (sin barra final)}"
URL="${URL%/}"
ITEM_VALIDO="${2:-1}"   # id de un item real de la carta, para el caso de control
SALIDA_DIR="${SALIDA_DIR:-resultado-validacion-servidor-$(date +%Y%m%d-%H%M%S)}"
COOKIES="$SALIDA_DIR/cookies.txt"

mkdir -p "$SALIDA_DIR"

echo "== Prueba de validación en el servidor (ASVS 2.2.2) — Carta Digital =="
echo "Objetivo: $URL"
echo "Evidencia: $SALIDA_DIR/"
echo ""

echo "-- Obteniendo sesión y token CSRF..."
csrf_json=$(curl -s -c "$COOKIES" "$URL/api/csrf")
csrf=$(echo "$csrf_json" | python3 -c 'import sys,json; print(json.load(sys.stdin).get("csrfToken",""))' 2>/dev/null)
if [ -z "$csrf" ]; then
  echo "No se pudo obtener csrfToken desde $URL/api/csrf. Respuesta: $csrf_json"
  exit 1
fi
echo "   csrfToken obtenido."
echo ""

intentar() {
  local etiqueta="$1" cuerpo="$2"
  local archivo="$SALIDA_DIR/$etiqueta.json"
  echo "-- Caso: $etiqueta"
  echo "   Cuerpo enviado: $cuerpo"
  http=$(curl -s -b "$COOKIES" -c "$COOKIES" -o "$archivo" -w '%{http_code}' \
    -X POST "$URL/api/carrito/agregar" \
    -H "Content-Type: application/json" \
    -d "{\"csrfToken\":\"$csrf\",$cuerpo}")
  echo "   HTTP $http — respuesta guardada en $archivo"
  echo "   $(cat "$archivo")"
  echo ""
}

# Caso de control: un id válido debería aceptarse (200) o, si no existe ese
# item, devolver 404 "item_no_encontrado" — en ningún caso un error 500.
intentar "01-control-id-valido"        "\"itemId\":$ITEM_VALIDO"

# Casos maliciosos/inválidos que el frontend normalmente nunca enviaría,
# pero que cualquiera puede mandar directo con curl/Postman:
intentar "02-id-negativo"              "\"itemId\":-1"
intentar "03-id-cero"                  "\"itemId\":0"
intentar "04-id-no-numerico"           "\"itemId\":\"abc\""
intentar "05-id-string-numerico"       "\"itemId\":\"5; DROP TABLE items;\""
intentar "06-id-flotante"              "\"itemId\":1.5"
intentar "07-id-vacio"                 "\"itemId\":\"\""
intentar "08-id-ausente"               "\"otraCosa\":1"
intentar "09-id-arreglo"               "\"itemId\":[1,2,3]"

echo "== Resumen =="
echo "Revisa cada *.json en $SALIDA_DIR/:"
echo "  - 01-control-id-valido.json   debería dar HTTP 200 (ok) o 404 (item_no_encontrado)."
echo "  - Los casos 02 a 09            deberían dar TODOS HTTP 400 con {\"ok\":false,\"error\":\"id_invalido\"}."
echo "Si alguno de 02-09 da 200, o un HTTP 500 (en vez de 400 controlado), la validación del servidor tiene un hueco: anótalo en la ficha (sección 'Hallazgos')."
