#!/usr/bin/env bash
# dellbridge — diagnóstico de un Mac donde las teclas han dejado de funcionar.
#
# No modifica nada: lee la versión del sistema, la firma de la app, si está
# corriendo, qué pantallas ve y el registro que la propia app escribe en
# /tmp/dellbridge-media.log (ahí queda si el tap se creó, si hay permiso de
# accesibilidad y qué código de tecla llegó).
#
# Uso:
#   bash scripts/diagnose.sh
#
# Pega la salida tal cual: no contiene datos personales más allá del modelo de
# Mac y el nombre de las pantallas conectadas.
set -uo pipefail

APP="${DELLBRIDGE_APP:-/Applications/DellBridge.app}"
if [[ ! -d "$APP" ]]; then
  # La app puede vivir en un dist/ del repo: se busca antes de darla por ausente.
  APP="$(mdfind "kMDItemFSName == 'DellBridge.app'" 2>/dev/null | head -1)"
fi
LOG="${DELLBRIDGE_LOG:-/tmp/dellbridge-media.log}"

echo "== sistema"
sw_vers
echo "arquitectura: $(uname -m)"
echo

echo "== app instalada"
if [[ -d "$APP" ]]; then
  echo "ruta: $APP"
  /usr/bin/codesign -dv --verbose=2 "$APP" 2>&1 | sed -n '1,12p'
  echo "-- gatekeeper"
  /usr/sbin/spctl -a -vv "$APP" 2>&1 | sed -n '1,4p'
else
  echo "no está en $APP (usa DELLBRIDGE_APP=/otra/ruta)"
fi
echo

echo "== arranque automático"
if launchctl print "gui/$(id -u)/es.elcanosail.dellbridge" >/dev/null 2>&1; then
  launchctl print "gui/$(id -u)/es.elcanosail.dellbridge" 2>/dev/null | grep -E "^\s*(state|pid) " | head -3
else
  echo "sin LaunchAgent: la app no arranca sola al iniciar sesión (scripts/install-login-item.sh)"
fi
echo

echo "== proceso"
if pgrep -fl "DellBridge" >/dev/null 2>&1; then
  pgrep -fl "DellBridge"
else
  echo "no está corriendo"
fi
echo

echo "== pantallas"
/usr/sbin/system_profiler SPDisplaysDataType 2>/dev/null \
  | grep -E "Resolution|Display Type|Connection Type|Main Display|^ {8}[A-Za-z].*:$" \
  | head -20
echo

echo "== registro de teclas ($LOG)"
if [[ -f "$LOG" ]]; then
  echo "líneas totales: $(wc -l <"$LOG" | tr -d ' ')"
  echo "últimas 30:"
  tail -30 "$LOG"
else
  echo "no existe: la app no ha arrancado desde la actualización, o no pudo escribir."
fi
echo

echo "== permisos registrados para la app (puede requerir Acceso Total al Disco)"
DB="$HOME/Library/Application Support/com.apple.TCC/TCC.db"
if [[ -r "$DB" ]]; then
  /usr/bin/sqlite3 "$DB" \
    "select service, client, auth_value, datetime(last_modified,'unixepoch') from access where client like '%dellbridge%';" \
    2>/dev/null || echo "sqlite3 no pudo leer la base de TCC (normal sin Acceso Total al Disco)"
else
  echo "sin acceso a TCC.db (normal): el estado real queda en la línea «start trusted=…» del registro."
fi
