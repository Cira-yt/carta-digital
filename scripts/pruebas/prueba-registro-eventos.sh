#!/bin/bash
# =============================================================================
# Carta Digital — prueba de registro de eventos de seguridad (ASVS 16.3.1)
#
# Qué demuestra: que los eventos de autenticación quedan registrados en el
# log de la aplicación con suficiente detalle para detectar abuso (hora,
# tipo de evento, IP, usuario), y que NUNCA se registran contraseñas,
# códigos 2FA ni tokens (registrarEvento(), src/utils/logSeguridad.ts).
#
# Esta parte SOLO genera el tráfico (logins fallidos y uno exitoso) y
# explica cómo capturar la evidencia. Capturar el log en sí depende de
# dónde está corriendo la app:
#
#   - Docker Compose (local o EC2):  docker compose logs app | grep seguridad
#   - EC2 vía desplegar.sh (systemd/docker en la instancia): conectarse por
#     SSM/SSH y correr el mismo comando docker compose logs, o revisar
#     CloudWatch Logs si está configurado.
#
# Cómo se usa:
#   ./prueba-registro-eventos.sh https://tu-url-publica admin@gmail.com 'pass-admin'
# =============================================================================
set -uo pipefail

URL="${1:?Uso: ./prueba-registro-eventos.sh https://tu-url-publica email-admin password-admin}"
URL="${URL%/}"
EMAIL="${2:?Falta el email del admin}"
PASSWORD="${3:?Falta la contraseña del admin}"

SALIDA_DIR="${SALIDA_DIR:-resultado-registro-eventos-$(date +%Y%m%d-%H%M%S)}"
mkdir -p "$SALIDA_DIR"
COOKIES="$SALIDA_DIR/cookies.txt"
MARCA_INICIO=$(date -u +%Y-%m-%dT%H:%M:%S)

echo "== Prueba de registro de eventos (ASVS 16.3.1) — Carta Digital =="
echo "Objetivo: $URL"
echo "Marca de tiempo de inicio (UTC): $MARCA_INICIO"
echo "Evidencia: $SALIDA_DIR/"
echo ""

csrf_de() {
  curl -s -b "$COOKIES" -c "$COOKIES" "$URL/api/csrf" | python3 -c 'import sys,json; print(json.load(sys.stdin).get("csrfToken",""))' 2>/dev/null
}

echo "-- Generando 2 intentos de login fallidos (contraseña incorrecta)..."
for i in 1 2; do
  csrf=$(csrf_de)
  http=$(curl -s -b "$COOKIES" -c "$COOKIES" -o "$SALIDA_DIR/fallido-$i.json" -w '%{http_code}' \
    -X POST "$URL/api/login" \
    -H "Content-Type: application/json" \
    -d "{\"csrfToken\":\"$csrf\",\"email\":\"$EMAIL\",\"password\":\"password-incorrecta-$i\"}")
  echo "   Intento fallido $i -> HTTP $http"
done
echo ""

echo "-- Generando 1 login exitoso..."
csrf=$(csrf_de)
http=$(curl -s -b "$COOKIES" -c "$COOKIES" -o "$SALIDA_DIR/exitoso.json" -w '%{http_code}' \
  -X POST "$URL/api/login" \
  -H "Content-Type: application/json" \
  -d "{\"csrfToken\":\"$csrf\",\"email\":\"$EMAIL\",\"password\":\"$PASSWORD\"}")
echo "   Login correcto -> HTTP $http — $(cat "$SALIDA_DIR/exitoso.json")"
echo ""

MARCA_FIN=$(date -u +%Y-%m-%dT%H:%M:%S)
echo "Marca de tiempo de fin (UTC): $MARCA_FIN"
echo ""
echo "== Cómo capturar la evidencia del log =="
echo "En la máquina donde corre el contenedor 'app' (o por SSM/SSH a la instancia):"
echo ""
echo "    docker compose logs app --since \"$MARCA_INICIO\" | grep '\\[seguridad\\]' | tee $SALIDA_DIR/log-seguridad.txt"
echo ""
echo "Deberías ver 3 líneas JSON como:"
echo '  [seguridad] {"ts":"...","evento":"login_fallido","ip":"...","email":"'"$EMAIL"'"}'
echo '  [seguridad] {"ts":"...","evento":"login_fallido","ip":"...","email":"'"$EMAIL"'"}'
echo '  [seguridad] {"ts":"...","evento":"login_exitoso","ip":"...","usuarioId":N,"rol":"admin"}'
echo ""
echo "Revisa especialmente que NINGUNA línea contenga la palabra 'password-incorrecta' completa,"
echo "ni la contraseña real, ni ningún código 2FA o token -- solo METADATOS del intento."
echo "Pega el contenido de $SALIDA_DIR/log-seguridad.txt (una vez capturado) en la ficha, sección 'Resultado obtenido'."
