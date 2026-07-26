#!/usr/bin/env bash
# apply-disguise-branding.sh — reescreve nome/label do app para o disfarce
# (leitor de notícias) em app/android e app/web depois que
# scripts/bootstrap-platforms.sh gera esses diretórios.
#
# Por quê isso é um script e não passos manuais: app/android e app/web são
# scaffolding gerado, não versionado (mesmo tratamento de app/lib/l10n/gen/,
# ver scripts/bootstrap-platforms.sh) — toda vez que alguém apaga e
# regenera essas pastas, a fachada precisa ser reaplicada, ou o app volta a
# se chamar "dl_news" no launcher/aba do navegador.
#
# Idempotente: seguro rodar de novo a qualquer momento.
#
# NÃO cobre: ícone do launcher Android (res/mipmap-*/ic_launcher.png) nem
# favicon/ícones web (web/icons/, web/favicon.png) — trocar esses PNGs por
# um ícone de disfarce é um passo de design manual, sem asset gerado aqui.
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT/app" 2>/dev/null || { echo "diretório app/ não encontrado — pulando"; exit 0; }

# Nome do disfarce (fonte: app_pt.arb `appTitle`, SPEC do disfarce) — troque
# aqui se o texto de app_pt.arb mudar, os dois devem ficar consistentes.
DISGUISE_LABEL="Notícias"
DISGUISE_DESCRIPTION="Leitor de notícias"

changed=0

manifest="android/app/src/main/AndroidManifest.xml"
if [ -f "$manifest" ]; then
  if grep -q 'android:label="dl_news"' "$manifest"; then
    sed -i "s|android:label=\"dl_news\"|android:label=\"$DISGUISE_LABEL\"|" "$manifest"
    echo "alterado: $manifest (android:label -> $DISGUISE_LABEL)"
    changed=$((changed + 1))
  fi
else
  echo "aviso: $manifest não existe — rode scripts/bootstrap-platforms.sh primeiro"
fi

web_manifest="web/manifest.json"
if [ -f "$web_manifest" ]; then
  if grep -q '"dl_news"' "$web_manifest"; then
    sed -i \
      -e "s|\"name\": \"dl_news\"|\"name\": \"$DISGUISE_LABEL\"|" \
      -e "s|\"short_name\": \"dl_news\"|\"short_name\": \"$DISGUISE_LABEL\"|" \
      -e "s|\"description\": \"A new Flutter project.\"|\"description\": \"$DISGUISE_DESCRIPTION\"|" \
      "$web_manifest"
    echo "alterado: $web_manifest"
    changed=$((changed + 1))
  fi
fi

web_index="web/index.html"
if [ -f "$web_index" ]; then
  if grep -q 'dl_news' "$web_index"; then
    sed -i \
      -e "s|<title>dl_news</title>|<title>$DISGUISE_LABEL</title>|" \
      -e "s|apple-mobile-web-app-title\" content=\"dl_news\"|apple-mobile-web-app-title\" content=\"$DISGUISE_LABEL\"|" \
      -e "s|content=\"A new Flutter project.\"|content=\"$DISGUISE_DESCRIPTION\"|" \
      "$web_index"
    echo "alterado: $web_index"
    changed=$((changed + 1))
  fi
fi

if [ "$changed" -eq 0 ]; then
  echo "nada a alterar — fachada já aplicada ou scaffolding ainda não existe."
else
  echo
  echo "Fachada aplicada. Pendente (manual, sem asset gerado aqui):"
  echo "  - Ícone do launcher Android: android/app/src/main/res/mipmap-*/ic_launcher.png"
  echo "  - Ícones/favicon Web: web/icons/, web/favicon.png"
fi
