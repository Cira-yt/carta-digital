#!/bin/bash
# =============================================================================
# Carta Digital — prueba de manejo de errores ante caída de la base de datos
#
# Qué demuestra: qué le pasa a la app cuando RDS deja de responder —
# si devuelve un error genérico (sin filtrar detalles internos) en vez de
# romperse, y si el servicio se recupera solo al restablecer la conexión.
#
# A diferencia de la prueba de continuidad (que mata una instancia de la
# app), acá la app sigue viva: lo que se corta es su acceso a la base de
# datos, revocando temporalmente la regla del security group de RDS que
# permite el tráfico desde las instancias de la app.
#
# Cómo se usa (dos terminales a la vez):
#
#   Terminal 1 (esta máquina, no necesita credenciales de AWS):
#     ./prueba-manejo-errores.sh https://carta-v2-proxy.carlos0tapi.workers.dev
#
#   Terminal 2 (AWS CloudShell, con credenciales): revocar y luego
#   restablecer la regla del security group de RDS (ver
#   docs/pruebas/prueba-manejo-errores.md, sección "Procedimiento").
#
# Este script pide /health (no depende de la base de datos) y
# /api/restaurantes (sí depende) en cada vuelta, y revisa el cuerpo de la
# respuesta de /api/restaurantes en busca de señales de fuga de información
# (stack traces, rutas de archivo, credenciales). Dejarlo corriendo desde
# antes de revocar la regla, y cortarlo (Ctrl+C) recién después de
# restablecerla y confirmar que /api/restaurantes volvió a responder 200.
# =============================================================================
set -uo pipefail

URL="${1:?Uso: ./prueba-manejo-errores.sh https://tu-url-publica (sin barra final)}"
URL="${URL%/}"
INTERVALO="${INTERVALO:-1}"            # segundos entre vueltas
TIMEOUT="${TIMEOUT:-15}"               # máximo a esperar por /api/restaurantes (segundos)
SALIDA="${SALIDA:-resultado-manejo-errores-$(date +%Y%m%d-%H%M%S).csv}"

echo "== Prueba de manejo de errores (caída de RDS) — Carta Digital =="
echo "Objetivo: $URL"
echo "Intervalo: cada ${INTERVALO}s · timeout por petición a /api/restaurantes: ${TIMEOUT}s"
echo "Evidencia: $SALIDA"
echo "Ctrl+C para terminar y ver el resumen."
echo ""
echo "timestamp,http_health,http_api,tiempo_api_s,fuga_sospechosa" > "$SALIDA"

total=0
api_fallidas=0
fugas=0
t_inicio=$(date +%s)

resumen() {
  local t_fin dur
  t_fin=$(date +%s)
  dur=$((t_fin - t_inicio))
  echo ""
  echo "== Resumen =="
  echo "Duración:                 ${dur}s"
  echo "Vueltas totales:          $total"
  echo "/api/restaurantes fallidas: $api_fallidas"
  echo "Posibles fugas de info:   $fugas"
  echo "Evidencia guardada en:    $SALIDA"
  if [ "$fugas" -gt 0 ]; then
    echo "Resultado: revisar YA las filas con fuga_sospechosa=si en $SALIDA — podrían estar filtrando detalles internos al cliente."
  elif [ "$api_fallidas" -eq 0 ]; then
    echo "Resultado: /api/restaurantes nunca falló (¿se llegó a cortar la base de datos?)."
  else
    echo "Resultado: /api/restaurantes falló de forma genérica (sin fuga de información aparente) mientras la base de datos estuvo inaccesible."
  fi
  exit 0
}
trap resumen INT TERM

while true; do
  total=$((total + 1))
  ts=$(date -u +%Y-%m-%dT%H:%M:%SZ)

  http_health=$(curl -s -o /dev/null -w '%{http_code}' --max-time 5 "$URL/health" 2>/dev/null)
  http_health="${http_health:-000}"

  cuerpo_api=/tmp/prueba-manejo-errores-body.$$
  respuesta=$(curl -s -o "$cuerpo_api" -w '%{http_code},%{time_total}' --max-time "$TIMEOUT" "$URL/api/restaurantes" 2>/dev/null)
  http_api="${respuesta%%,*}"
  tiempo_api="${respuesta##*,}"
  http_api="${http_api:-000}"

  # Señales de que se filtró algo que no debería salir en la respuesta al
  # cliente: ruta de archivo fuente, stack trace de Node, o credenciales.
  fuga="no"
  if [ -s "$cuerpo_api" ] && grep -qiE '\.ts:[0-9]|at Object\.|at Module\.|node_modules|ECONNREFUSED|ETIMEDOUT|PGPASSWORD|carta_app' "$cuerpo_api" 2>/dev/null; then
    fuga="si"
    fugas=$((fugas + 1))
  fi
  rm -f "$cuerpo_api"

  if [ "$http_api" != "200" ]; then
    api_fallidas=$((api_fallidas + 1))
  fi

  printf '[%s] /health=%s  /api/restaurantes=%-5s tiempo=%ss  fuga=%s\n' \
    "$ts" "$http_health" "$http_api" "${tiempo_api:-?}" "$fuga"
  echo "$ts,$http_health,$http_api,${tiempo_api:-},$fuga" >> "$SALIDA"

  sleep "$INTERVALO"
done
