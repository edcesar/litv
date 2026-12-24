#!/usr/bin/env bash
# Screenshot do device: tools/shot.sh arquivo.png   (ANDROID_SERIAL=... para escolher o device)
set -euo pipefail
ADB="${ANDROID_HOME:-$HOME/Android/Sdk}/platform-tools/adb"
F="${1:-shot.png}"
"$ADB" exec-out screencap -p > "$F"
echo "$F"
