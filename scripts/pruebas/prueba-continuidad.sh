#!/bin/bash
# =============================================================================
# Carta Digital — prueba de continuidad / disponibilidad
#
# Qué demuestra: que el sitio sigue respondiendo sin cortes cuando se cae (o
# se reemplaza) una instancia de la app, porque hay más de una detrás del
# Load Balancer y el Auto Scaling Group las repone solo.
#
# Cómo se usa (dos terminales a la vez):
#
#   Terminal 1 (esta máquina, no necesita credenciales de AWS):
#     ./prueba-continuidad.sh https://carta-v2-proxy.carlos0tapi.workers.dev
#
#   Terminal 2 (CloudShell, con runbook.sh ya subido):
#     ./runbook.sh reemplazar-instancias
#     ./runbook.sh estado        # repetir hasta ver las instancias nuevas "healthy"
#
# Dejar este script corriendo desde antes de lanzar el reemplazo en la
# Terminal 2, y cortarlo (Ctrl+C) recién cuando "estado" confirme que todas
# las instancias nuevas están sanas. El resumen final y el archivo CSV son
# la evidencia de la prueba.
# =============================================================================
set -uo pipefail

URL="${1:?Uso: ./prueba-continuidad.sh https://tu-url-publica (sin barra final)}"
URL="${URL%/}/health"
INTERVALO="${INTERVALO:-1}"          # segundos entre peticiones
SALIDA="${SALIDA:-resultado-continuidad-$(date +%Y%m%d-%H%M%S).csv}"

echo "== Prueba de continuidad — Carta Digital =="
echo "Objetivo: $URL"
echo "Intervalo: cada ${INTERVALO}s"
echo "Evidencia: $SALIDA"
echo "Ctrl+C para terminar y ver el resumen."
echo ""
echo "timestamp,http_code,tiempo_total_s,commit" > "$SALIDA"

total=0
fallidas=0
t_inicio=$(date +%s)

resumen() {
  local t_fin dur disponibilidad
  t_fin=$(date +%s)
  dur=$((t_fin - t_inicio))
  echo ""
  echo "== Resumen =="
  echo "Duración:          ${dur}s"
  echo "Peticiones totales: $total"
  echo "Peticiones fallidas: $fallidas"
  if [ "$total" -gt 0 ]; then
    disponibilidad=$(awk -v t="$total" -v f="$fallidas" 'BEGIN { printf "%.2f", (t - f) / t * 100 }')
    echo "Disponibilidad:     ${disponibilidad}%"
  fi
  echo "Evidencia guardada en: $SALIDA"
  if [ "$fallidas" -eq 0 ]; then
    echo "Resultado: SIN CORTES — ninguna petición falló durante la prueba."
  else
    echo "Resultado: hubo $fallidas petición(es) fallida(s) — revisar las filas con http_code distinto de 200 en $SALIDA."
  fi
  exit 0
}
trap resumen INT TERM

while true; do
  total=$((total + 1))
  ts=$(date -u +%Y-%m-%dT%H:%M:%SZ)
  respuesta=$(curl -s -o /tmp/prueba-continuidad-body.$$ -w '%{http_code},%{time_total}' --max-time 5 "$URL" 2>/dev/null)
  codigo="${respuesta%%,*}"
  tiempo="${respuesta##*,}"
  commit=$(grep -o '"commit"[[:space:]]*:[[:space:]]*"[^"]*"' /tmp/prueba-continuidad-body.$$ 2>/dev/null | cut -d'"' -f4)
  rm -f /tmp/prueba-continuidad-body.$$

  if [ "$codigo" = "200" ]; then
    marca="OK"
  else
    marca="FALLÓ"
    fallidas=$((fallidas + 1))
    codigo="${codigo:-000}"
  fi
  printf '[%s] %-5s http=%s tiempo=%ss\n' "$ts" "$marca" "$codigo" "${tiempo:-?}"
  echo "$ts,$codigo,${tiempo:-},${commit:-}" >> "$SALIDA"

  sleep "$INTERVALO"
done
