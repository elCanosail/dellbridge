#!/usr/bin/env bash
# dellbridge — arrancar la app al iniciar sesión.
#
# La app no se registra sola: sin esto, cada reinicio (y cada actualización de
# macOS reinicia) la deja apagada y las teclas de brillo y volumen dejan de
# hacer nada, aunque el código esté bien. Esto es justo lo que pasó el
# 2026-12-01 tras pasar a macOS 27.2.1.
#
# Uso:
#   bash scripts/install-login-item.sh                      # /Applications/DellBridge.app
#   bash scripts/install-login-item.sh ~/dellbridge/dist/DellBridge.app
#   bash scripts/install-login-item.sh --uninstall
set -euo pipefail

LABEL="es.elcanosail.dellbridge"
PLIST="$HOME/Library/LaunchAgents/$LABEL.plist"
UID_NUM="$(id -u)"

if [[ "${1:-}" == "--uninstall" ]]; then
  launchctl bootout "gui/$UID_NUM/$LABEL" 2>/dev/null || true
  rm -f "$PLIST"
  echo "desinstalado el arranque automático (la app sigue donde estaba)."
  exit 0
fi

APP="${1:-${DELLBRIDGE_APP:-/Applications/DellBridge.app}}"
APP="${APP%/}"

if [[ ! -d "$APP" ]]; then
  echo "no existe esa app: $APP" >&2
  echo "pásame la ruta: bash scripts/install-login-item.sh /ruta/DellBridge.app" >&2
  exit 1
fi

BIN="$APP/Contents/MacOS/DellBridge"
if [[ ! -x "$BIN" ]]; then
  echo "la app no tiene ejecutable en $BIN" >&2
  exit 1
fi

mkdir -p "$HOME/Library/LaunchAgents"

# KeepAlive sólo si sale con error: si el usuario la cierra desde el menú, no
# debe resucitar; si se cae, sí.
cat >"$PLIST" <<PLISTEOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>Label</key>
  <string>$LABEL</string>
  <key>ProgramArguments</key>
  <array>
    <string>$BIN</string>
  </array>
  <key>RunAtLoad</key>
  <true/>
  <key>KeepAlive</key>
  <dict>
    <key>SuccessfulExit</key>
    <false/>
  </dict>
  <key>ProcessType</key>
  <string>Interactive</string>
  <key>LimitLoadToSessionType</key>
  <string>Aqua</string>
</dict>
</plist>
PLISTEOF

# Reemplazo limpio: bootout del anterior (si lo había) y bootstrap del nuevo.
launchctl bootout "gui/$UID_NUM/$LABEL" 2>/dev/null || true
launchctl bootstrap "gui/$UID_NUM" "$PLIST"
launchctl enable "gui/$UID_NUM/$LABEL"

echo "arranque automático instalado:"
echo "  app:    $APP"
echo "  plist:  $PLIST"
echo
echo "comprobación:  launchctl print gui/$UID_NUM/$LABEL | grep -E 'state|pid'"
echo "deshacer:      bash scripts/install-login-item.sh --uninstall"
