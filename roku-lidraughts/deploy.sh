#!/usr/bin/env bash
# Empacota e instala o Lidraughts TV na Roku TV (substitui o app de desenvolvedor atual) (modo desenvolvedor precisa estar ativo).
# Uso: ROKU_PASS=suasenha ./deploy.sh [ip]
set -euo pipefail
ROKU_IP="${1:-192.168.100.6}"
: "${ROKU_PASS:?Defina ROKU_PASS com a senha do modo desenvolvedor}"
cd "$(dirname "$0")"
rm -f out/app.zip && mkdir -p out
zip -qr out/app.zip manifest source components images sounds data
curl -sS --digest -u "rokudev:$ROKU_PASS" \
  -F "mysubmit=Install" -F "archive=@out/app.zip" \
  "http://$ROKU_IP/plugin_install" | grep -oE "Install Success|Identical to previous version|Install Failure[^<]*|Unauthorized" || true
