#!/usr/bin/env bash
# Build sem Gradle: aapt2 -> javac -> d8 -> zipalign -> apksigner
# Saida: out/tabuleiros.apk
set -euo pipefail
cd "$(dirname "$0")"

SDK="${ANDROID_HOME:-$HOME/Android/Sdk}"
API="${API:-34}"
BT="${BUILD_TOOLS:-34.0.0}"
BTD="$SDK/build-tools/$BT"
JAR="$SDK/platforms/android-$API/android.jar"
KS="debug.keystore"
OUT="out"

# d8 do build-tools 34 (R8 8.2) quebra com classes do javac 21; prefere o d8 mais novo do cmdline-tools
D8="$SDK/cmdline-tools/latest/bin/d8"
[ -x "$D8" ] || D8="$BTD/d8"

for f in "$BTD/aapt2" "$D8" "$BTD/zipalign" "$BTD/apksigner" "$JAR"; do
  [ -e "$f" ] || { echo "faltando: $f" >&2; exit 1; }
done

rm -rf "$OUT"
mkdir -p "$OUT/res" "$OUT/gen" "$OUT/classes" "$OUT/dex"

# Gera banner/icone se ainda nao existirem
if [ ! -f app/res/drawable-xhdpi/banner.png ] || [ ! -f app/res/drawable-xhdpi/icon.png ]; then
  python3 tools/gerar_banner.py
fi

# 1) Recursos
"$BTD/aapt2" compile --dir app/res -o "$OUT/res/compiled.zip"
"$BTD/aapt2" link -o "$OUT/unsigned.apk" \
  -I "$JAR" \
  --manifest app/AndroidManifest.xml \
  --min-sdk-version 21 --target-sdk-version "$API" \
  --version-code 1 --version-name 1.0 \
  -A app/assets \
  --java "$OUT/gen" \
  "$OUT/res/compiled.zip"

# 2) Java -> .class
find app/src "$OUT/gen" -name '*.java' > "$OUT/sources.txt"
javac --release 8 -nowarn -Xlint:-options -encoding UTF-8 \
  -classpath "$JAR" -d "$OUT/classes" @"$OUT/sources.txt"

# 3) .class -> classes.dex
"$D8" --release --min-api 21 --lib "$JAR" --output "$OUT/dex" \
  $(find "$OUT/classes" -name '*.class')

# 4) Adiciona dex ao APK
( cd "$OUT/dex" && zip -q -j ../unsigned.apk classes.dex )

# 5) Alinha e assina
"$BTD/zipalign" -f -p 4 "$OUT/unsigned.apk" "$OUT/aligned.apk"
if [ ! -f "$KS" ]; then
  keytool -genkeypair -keystore "$KS" -storepass android -keypass android \
    -alias androiddebugkey -keyalg RSA -keysize 2048 -validity 10000 \
    -dname "CN=Android Debug,O=Android,C=US" >/dev/null 2>&1
fi
"$BTD/apksigner" sign --ks "$KS" --ks-pass pass:android --key-pass pass:android \
  --ks-key-alias androiddebugkey --out "$OUT/tabuleiros.apk" "$OUT/aligned.apk"
rm -f "$OUT/unsigned.apk" "$OUT/aligned.apk" "$OUT/tabuleiros.apk.idsig"

APK="$(pwd)/$OUT/tabuleiros.apk"
echo "APK: $APK ($(du -h "$APK" | cut -f1), $(stat -c %s "$APK") bytes)"
