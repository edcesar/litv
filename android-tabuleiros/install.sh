#!/usr/bin/env bash
# Instala e abre o app. Uso: ./install.sh [serial|IP[:5555]] [url-de-teste]
#   ./install.sh                      -> unico device/emulador conectado
#   ./install.sh 192.168.0.50         -> TV real (faz adb connect IP:5555)
#   ./install.sh emulator-5554 file:///android_asset/www/bridge-test.html
set -euo pipefail
cd "$(dirname "$0")"
ADB="${ANDROID_HOME:-$HOME/Android/Sdk}/platform-tools/adb"
ARGS=()
if [ "${1:-}" != "" ]; then
  DEV="$1"
  if [[ "$DEV" =~ ^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+(:[0-9]+)?$ ]]; then
    [[ "$DEV" == *:* ]] || DEV="$DEV:5555"
    "$ADB" connect "$DEV"
  fi
  ARGS=(-s "$DEV")
fi
[ -f out/tabuleiros.apk ] || ./build.sh
"$ADB" "${ARGS[@]}" install -r out/tabuleiros.apk
"$ADB" "${ARGS[@]}" shell am force-stop br.tv.tabuleiros || true
if [ "${2:-}" != "" ]; then
  "$ADB" "${ARGS[@]}" shell am start -n br.tv.tabuleiros/.MainActivity --es url "$2"
else
  "$ADB" "${ARGS[@]}" shell am start -n br.tv.tabuleiros/.MainActivity
fi
