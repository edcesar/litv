#!/usr/bin/env bash
# Envia teclas do controle: tools/key.sh up down ok back home menu play ff rew
# Nomes desconhecidos sao enviados como KEYCODE_<NOME> (ou numero).
set -euo pipefail
ADB="${ANDROID_HOME:-$HOME/Android/Sdk}/platform-tools/adb"
[ $# -gt 0 ] || { echo "uso: $0 up|down|left|right|ok|back|home|menu|play|ff|rew|... [mais teclas]"; exit 1; }
for k in "$@"; do
  case "${k,,}" in
    up) c=KEYCODE_DPAD_UP ;;
    down) c=KEYCODE_DPAD_DOWN ;;
    left) c=KEYCODE_DPAD_LEFT ;;
    right) c=KEYCODE_DPAD_RIGHT ;;
    ok|enter|select|center) c=KEYCODE_DPAD_CENTER ;;
    back) c=KEYCODE_BACK ;;
    home) c=KEYCODE_HOME ;;
    menu|options) c=KEYCODE_MENU ;;
    play|pause|playpause) c=KEYCODE_MEDIA_PLAY_PAUSE ;;
    ff|fastforward|fwd) c=KEYCODE_MEDIA_FAST_FORWARD ;;
    rew|rewind) c=KEYCODE_MEDIA_REWIND ;;
    *) if [[ "$k" =~ ^[0-9]+$ ]]; then c="$k"; else c="KEYCODE_${k^^}"; fi ;;
  esac
  "$ADB" shell input keyevent "$c"
done
