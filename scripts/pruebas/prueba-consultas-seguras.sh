#!/bin/bash
# =============================================================================
# Carta Digital — prueba de consultas seguras / parametrizadas (ASVS 1.2.4)
#
# Qué demuestra: que un valor "legítimo" que incluye un apóstrofo (como
# puede pasarle a un apellido tipo O'Higgins, o a alguien que se equivoca
# al tipear su correo) NO rompe la consulta SQL ni produce un error 500,
# porque buscarPorEmail() usa un parámetro ($1) en vez de concatenar texto.
#
# Esto es, a propósito, el contraste directo con la prueba de SQLi
# (docs/pruebas/prueba-semgrep-sqli-crossfile.md / prueba-sqli-slug.sh):
# allá se demuestra qué pasa SIN parametrizar (se puede filtrar datos);
# acá se demuestra que CON parametrizar, ni siquiera un apóstrofo normal
# causa un comportamiento anómalo.
#
# Endpoint bajo prueba: POST /api/login (src/controllers/authController.ts)
# Consulta: src/models/usuarioModel.ts:18-19 — WHERE email = $1
#
# Cómo se usa:
#   ./prueba-consultas-seguras.sh https://tu-url-publica
# =============================================================================
set -uo pipefail

URL="${1:?Uso: ./prueba-consultas-seguras.sh https://tu-url-publica (sin barra final)}"
URL="${URL%/}"
SALIDA_DIR="${SALIDA_DIR:-resultado-consultas-seguras-$(date +%Y%m%d-%H%M%S)}"
COOKIES="$SALIDA_DIR/cookies.txt"

mkdir -p "$SALIDA_DIR"

echo "== Prueba de consultas seguras (ASVS 1.2.4) — Carta Digital =="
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

intentar_login() {
  local etiqueta="$1" email="$2" password="$3"
  local archivo="$SALIDA_DIR/$etiqueta.json"
  echo "-- Caso: $etiqueta (email=\"$email\")"
  http=$(curl -s -b "$COOKIES" -c "$COOKIES" -o "$archivo" -w '%{http_code}' \
    -X POST "$URL/api/login" \
    -H "Content-Type: application/json" \
    -d "{\"csrfToken\":\"$csrf\",\"email\":\"$email\",\"password\":\"$password\"}")
  echo "   HTTP $http — respuesta guardada en $archivo"
  echo "   $(cat "$archivo")"
  echo ""
}

# Caso de control: credenciales que no existen, SIN apóstrofo — debería dar
# 401 "credenciales_invalidas" de forma normal.
intentar_login "01-control-sin-apostrofo" "no-existe@test.local" "cualquiera"

# Caso bajo prueba: un correo "legítimo" (con el formato normal de un
# email) que incluye un apóstrofo, como el que tendría alguien apellidado
# O'Higgins, O'Brien, O'Connor, etc. Con consultas parametrizadas, esto
# debe comportarse EXACTAMENTE igual que el caso de control: 401 normal,
# nunca un error 500 ni un cuelgue del servidor.
intentar_login "02-email-con-apostrofo"  "o'higgins@test.local" "cualquiera"

# Variante con doble apóstrofo / intento de escape manual, para confirmar
# que tampoco hay un camino alternativo sin parametrizar en el mismo flujo.
intentar_login "03-email-doble-apostrofo" "o''brien@test.local" "cualquiera"

echo "== Resumen =="
echo "Revisa cada *.json en $SALIDA_DIR/:"
echo "  - Los TRES casos deberían dar HTTP 401 con {\"ok\":false,\"error\":\"credenciales_invalidas\"}."
echo "  - Ninguno debería dar HTTP 500, ni demorarse de forma anormal, ni devolver un stack trace o mensaje de error de PostgreSQL."
echo "Si el caso 02 o 03 da un HTTP 500 (o la respuesta incluye texto de error SQL), la consulta no está realmente parametrizada: anótalo en 'Hallazgos'."
