#!/bin/bash
# =============================================================================
# Carta Digital — prueba de autorización (ASVS V8 — control de acceso)
#
# Qué demuestra: que una acción reservada al rol "admin" (ver el panel de
# administración y crear/editar restaurantes) está protegida server-side
# para CUALQUIER otro caso, no solo escondida en el frontend:
#   1. sin sesión (anónimo)       -> 403
#   2. con sesión de rol "cliente" -> 403 (escalamiento horizontal/vertical)
#   3. con sesión de rol "admin"   -> 200 (caso de control positivo)
#
# Endpoint bajo prueba: GET /admin/restaurantes (protegido por
# requireAdmin en src/middlewares/auth.ts, aplicado a TODO adminRouter).
#
# Necesita dos cuentas ya sembradas por scripts/seed.ts:
#   admin@gmail.com   (rol admin)
#   alondra@gmail.com (rol cliente)
# y sus contraseñas (las que se usaron al sembrar — ver SEED_ADMIN_PASSWORD /
# SEED_CLIENTE_PASSWORD en deploy.env, o la que se imprimió en consola la
# primera vez que corrió seed.ts).
#
# Cómo se usa:
#   ./prueba-autorizacion.sh https://tu-url-publica admin@gmail.com 'pass-admin' alondra@gmail.com 'pass-cliente'
# =============================================================================
set -uo pipefail

URL="${1:?Uso: ./prueba-autorizacion.sh https://tu-url-publica email-admin pass-admin email-cliente pass-cliente}"
URL="${URL%/}"
EMAIL_ADMIN="${2:?Falta el email del admin}"
PASS_ADMIN="${3:?Falta la contraseña del admin}"
EMAIL_CLIENTE="${4:?Falta el email del cliente}"
PASS_CLIENTE="${5:?Falta la contraseña del cliente}"

SALIDA_DIR="${SALIDA_DIR:-resultado-autorizacion-$(date +%Y%m%d-%H%M%S)}"
mkdir -p "$SALIDA_DIR"

echo "== Prueba de autorización (ASVS V8) — Carta Digital =="
echo "Objetivo: $URL"
echo "Evidencia: $SALIDA_DIR/"
echo ""

csrf_de() {
  local cookies="$1"
  curl -s -c "$cookies" "$URL/api/csrf" | python3 -c 'import sys,json; print(json.load(sys.stdin).get("csrfToken",""))' 2>/dev/null
}

login() {
  local cookies="$1" email="$2" password="$3" csrf="$4"
  curl -s -b "$cookies" -c "$cookies" -o /dev/null -w '%{http_code}' \
    -X POST "$URL/api/login" \
    -H "Content-Type: application/json" \
    -d "{\"csrfToken\":\"$csrf\",\"email\":\"$email\",\"password\":\"$password\"}"
}

probar_admin_panel() {
  local etiqueta="$1" cookies="$2"
  local archivo="$SALIDA_DIR/$etiqueta.html"
  local http
  http=$(curl -s -b "$cookies" -o "$archivo" -w '%{http_code}' "$URL/admin/restaurantes")
  echo "   GET /admin/restaurantes -> HTTP $http (cuerpo guardado en $archivo)"
}

echo "-- Caso 1: sin sesión (anónimo)"
COOKIES_ANON="$SALIDA_DIR/cookies-anonimo.txt"
: > "$COOKIES_ANON"
probar_admin_panel "01-sin-sesion" "$COOKIES_ANON"
echo ""

echo "-- Caso 2: con sesión de rol 'cliente' ($EMAIL_CLIENTE)"
COOKIES_CLIENTE="$SALIDA_DIR/cookies-cliente.txt"
csrf1=$(csrf_de "$COOKIES_CLIENTE")
http_login=$(login "$COOKIES_CLIENTE" "$EMAIL_CLIENTE" "$PASS_CLIENTE" "$csrf1")
echo "   POST /api/login (cliente) -> HTTP $http_login"
probar_admin_panel "02-rol-cliente" "$COOKIES_CLIENTE"
echo ""

echo "-- Caso 3 (control positivo): con sesión de rol 'admin' ($EMAIL_ADMIN)"
COOKIES_ADMIN="$SALIDA_DIR/cookies-admin.txt"
csrf2=$(csrf_de "$COOKIES_ADMIN")
http_login2=$(login "$COOKIES_ADMIN" "$EMAIL_ADMIN" "$PASS_ADMIN" "$csrf2")
echo "   POST /api/login (admin) -> HTTP $http_login2"
if [ "$http_login2" = "200" ]; then
  # Si el admin tiene 2FA activado, este login quedará "pendiente2fa" y
  # /admin/restaurantes seguirá dando 403 hasta completar /api/login/2fa
  # -- en ese caso complétalo a mano antes de este paso, o desactiva el
  # 2FA de prueba para esta demostración puntual.
  probar_admin_panel "03-rol-admin" "$COOKIES_ADMIN"
else
  echo "   No se pudo iniciar sesión como admin (revisa el email/contraseña)."
fi

echo ""
echo "== Resumen =="
echo "Revisa los *.html en $SALIDA_DIR/ y los HTTP de arriba:"
echo "  - Caso 1 (sin sesión):    debería dar HTTP 403 ('Debe iniciar sesión.')."
echo "  - Caso 2 (rol cliente):   debería dar HTTP 403 ('No tiene permisos de administrador.')."
echo "  - Caso 3 (rol admin):     debería dar HTTP 200 (el panel real)."
echo "Si el caso 2 devuelve HTTP 200, hay un escalamiento de privilegios: anótalo en 'Hallazgos'."
