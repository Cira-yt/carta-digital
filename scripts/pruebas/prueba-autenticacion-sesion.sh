#!/bin/bash
# =============================================================================
# Carta Digital — prueba de autenticación y gestión de sesión (ASVS V6/V7)
#
# Qué demuestra, en un solo flujo con la MISMA cookie de sesión:
#   1. Sin login, /admin/restaurantes está protegido (403).
#   2. Con login, /admin/restaurantes responde (200) — la sesión autentica.
#   3. Tras /api/logout, la MISMA cookie vuelve a estar bloqueada (403) —
#      la sesión se invalida de verdad en el servidor (no solo se borra la
#      cookie en el navegador).
#   4. El login regenera el id de sesión (session.regenerate() en
#      completarSesion(), src/controllers/authController.ts) — se
#      compara el valor de la cookie "cartaSid" antes y después del login
#      para confirmar que cambió (mitiga session fixation).
#
# Cómo se usa:
#   ./prueba-autenticacion-sesion.sh https://tu-url-publica admin@gmail.com 'pass-admin'
# =============================================================================
set -uo pipefail

URL="${1:?Uso: ./prueba-autenticacion-sesion.sh https://tu-url-publica email password}"
URL="${URL%/}"
EMAIL="${2:?Falta el email}"
PASSWORD="${3:?Falta la contraseña}"

SALIDA_DIR="${SALIDA_DIR:-resultado-autenticacion-sesion-$(date +%Y%m%d-%H%M%S)}"
mkdir -p "$SALIDA_DIR"
COOKIES="$SALIDA_DIR/cookies.txt"

echo "== Prueba de autenticación y sesión (ASVS V6/V7) — Carta Digital =="
echo "Objetivo: $URL"
echo "Evidencia: $SALIDA_DIR/"
echo ""

cartaSid_de() {
  grep -i 'cartaSid' "$COOKIES" 2>/dev/null | tail -1 | awk '{print $7}'
}

echo "-- Paso 1: sin sesión, ¿se puede ver el panel de admin?"
: > "$COOKIES"
http1=$(curl -s -b "$COOKIES" -c "$COOKIES" -o "$SALIDA_DIR/01-admin-sin-login.html" -w '%{http_code}' "$URL/admin/restaurantes")
echo "   GET /admin/restaurantes (sin login) -> HTTP $http1"
sid_antes=$(cartaSid_de)
echo "   cartaSid antes del login: ${sid_antes:0:16}..."
echo ""

echo "-- Paso 2: obtener CSRF e iniciar sesión"
csrf=$(curl -s -b "$COOKIES" -c "$COOKIES" "$URL/api/csrf" | python3 -c 'import sys,json; print(json.load(sys.stdin).get("csrfToken",""))' 2>/dev/null)
http2=$(curl -s -b "$COOKIES" -c "$COOKIES" -o "$SALIDA_DIR/02-login.json" -w '%{http_code}' \
  -X POST "$URL/api/login" \
  -H "Content-Type: application/json" \
  -d "{\"csrfToken\":\"$csrf\",\"email\":\"$EMAIL\",\"password\":\"$PASSWORD\"}")
echo "   POST /api/login -> HTTP $http2 — $(cat "$SALIDA_DIR/02-login.json")"
sid_despues=$(cartaSid_de)
echo "   cartaSid después del login: ${sid_despues:0:16}..."
if [ -n "$sid_antes" ] && [ -n "$sid_despues" ] && [ "$sid_antes" != "$sid_despues" ]; then
  echo "   OK: el id de sesión cambió tras el login (session.regenerate())."
elif [ -z "$sid_antes" ] || [ -z "$sid_despues" ]; then
  echo "   AVISO: no se pudo leer cartaSid de alguna de las dos cookies — revisa $COOKIES a mano."
else
  echo "   ALERTA: el id de sesión NO cambió tras el login (posible session fixation) — anotar en Hallazgos."
fi
echo ""

echo "-- Paso 3: con sesión ya autenticada, ¿se puede ver el panel de admin?"
http3=$(curl -s -b "$COOKIES" -c "$COOKIES" -o "$SALIDA_DIR/03-admin-con-login.html" -w '%{http_code}' "$URL/admin/restaurantes")
echo "   GET /admin/restaurantes (con login) -> HTTP $http3"
echo ""

echo "-- Paso 4: cerrar sesión"
csrf2=$(curl -s -b "$COOKIES" -c "$COOKIES" "$URL/api/csrf" | python3 -c 'import sys,json; print(json.load(sys.stdin).get("csrfToken",""))' 2>/dev/null)
http4=$(curl -s -b "$COOKIES" -c "$COOKIES" -o "$SALIDA_DIR/04-logout.json" -w '%{http_code}' \
  -X POST "$URL/api/logout" \
  -H "Content-Type: application/json" \
  -d "{\"csrfToken\":\"$csrf2\"}")
echo "   POST /api/logout -> HTTP $http4 — $(cat "$SALIDA_DIR/04-logout.json")"
echo ""

echo "-- Paso 5: con la MISMA cookie, tras logout, ¿se puede ver el panel de admin?"
http5=$(curl -s -b "$COOKIES" -c "$COOKIES" -o "$SALIDA_DIR/05-admin-tras-logout.html" -w '%{http_code}' "$URL/admin/restaurantes")
echo "   GET /admin/restaurantes (tras logout, misma cookie) -> HTTP $http5"
echo ""

echo "== Resumen =="
echo "  Paso 1 (sin login):        HTTP $http1  (esperado 403)"
echo "  Paso 2 (login):            HTTP $http2  (esperado 200, ok:true)"
echo "  Paso 3 (con login):        HTTP $http3  (esperado 200)"
echo "  Paso 4 (logout):           HTTP $http4  (esperado 200, ok:true)"
echo "  Paso 5 (tras logout):      HTTP $http5  (esperado 403 -- la sesión se invalidó de verdad)"
echo "Si el paso 5 da 200, la sesión sigue viva después del logout: anotarlo en 'Hallazgos' (fallo de ASVS V7 — invalidación de sesión)."
