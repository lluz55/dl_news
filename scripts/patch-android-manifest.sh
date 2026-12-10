#!/usr/bin/env bash
# patch-android-manifest.sh — aplica ao AndroidManifest.xml gerado (não
# versionado) as customizações do app. Idempotente.
#
# Hoje: intent-filter `SEND text/plain` (share target, roadmap #23): o app
# aparece em "Compartilhar" e o link recebido vira item "ler depois"
# (pacote receive_sharing_intent; launchMode singleTop já é o padrão do
# template Flutter).
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
MANIFEST="$ROOT/app/android/app/src/main/AndroidManifest.xml"

[ -f "$MANIFEST" ] || { echo "AndroidManifest.xml não encontrado — pulando"; exit 0; }

if ! grep -q 'android.intent.action.SEND"' "$MANIFEST"; then

  # Insere o intent-filter logo antes do </activity> da MainActivity.
tmp="$(mktemp)"
awk '
  /<\/activity>/ && !done {
    print "            <!-- Share target (roadmap #23): texto/URL compartilhado -> ler depois -->"
    print "            <intent-filter>"
    print "                <action android:name=\"android.intent.action.SEND\"/>"
    print "                <category android:name=\"android.intent.category.DEFAULT\"/>"
    print "                <data android:mimeType=\"text/plain\"/>"
    print "            </intent-filter>"
    done = 1
  }
  { print }
' "$MANIFEST" > "$tmp" && mv "$tmp" "$MANIFEST"
echo "share target adicionado ao AndroidManifest.xml."
else
  echo "share target já presente no AndroidManifest.xml."
fi

# compileSdk 37: receive_sharing_intent >=1.9 exige compilar contra a API 37
# (platforms-android-37-0 no flake.nix); o padrão do Flutter 3.44 é 36.
GRADLE="$ROOT/app/android/app/build.gradle.kts"
if [ -f "$GRADLE" ] && grep -q 'compileSdk = flutter.compileSdkVersion' "$GRADLE"; then
  sed -i 's|compileSdk = flutter.compileSdkVersion|compileSdk = 37|' "$GRADLE"
  echo "compileSdk = 37 aplicado em build.gradle.kts."
fi
