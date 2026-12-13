#!/usr/bin/env bash
# setup-web-sqlite.sh — coloca em app/web/ o worker do sqflite
# (sqflite_sw.js) e o sqlite3.wasm usados pelo store local na Web
# (IndexedDB via sqflite_common_ffi_web, ver knowledge/concepts/sync.md).
#
# app/web/ não é versionado (gerado por bootstrap-platforms.sh), então estes
# binários também não são. O setup do pacote baixa um sqlite3.wasm de versão
# fixa; aqui ele é trocado pelo da release que casa com o `sqlite3` do
# pubspec.lock (versões diferentes podem quebrar em runtime).
#
# Idempotente: não faz nada se os dois arquivos já existem (use --force
# para regerar após atualizar o pacote sqlite3).
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT/app"
[ -d web ] || { echo "app/web/ não existe — rode scripts/bootstrap-platforms.sh"; exit 0; }

if [ "${1:-}" != "--force" ] && [ -f web/sqflite_sw.js ] && [ -f web/sqlite3.wasm ]; then
  echo "sqflite_sw.js e sqlite3.wasm já existem em app/web — nada a fazer."
  exit 0
fi
command -v flutter >/dev/null || { echo "flutter não encontrado — pulando (entre no devShell app-linux)"; exit 0; }

version="$(awk '/^  sqlite3:$/{f=1} f && /version:/{gsub(/"/,"",$2); print $2; exit}' pubspec.lock)"
[ -n "$version" ] || { echo "versão do sqlite3 não encontrada no pubspec.lock"; exit 1; }

flutter pub run sqflite_common_ffi_web:setup --force
curl -fsSL -o web/sqlite3.wasm \
  "https://github.com/simolus3/sqlite3.dart/releases/download/sqlite3-${version}/sqlite3.wasm"
echo "app/web: sqflite_sw.js + sqlite3.wasm (sqlite3 ${version}) prontos."
