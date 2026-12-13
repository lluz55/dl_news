#!/usr/bin/env bash
# check-web-bundle.sh — build web e valida o tamanho (gzip) do bundle.
# Problema alvo: o first-load do Flutter web crescer sem controle.
#
# Env:
#   WEB_BUDGET_KB   orçamento em KB para o total gzip do bundle (default 5120)
#   SKIP_BUILD=1    usa build/web já existente, sem rebuildar
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT/app" 2>/dev/null || { echo "diretório app/ não encontrado — pulando"; exit 0; }

# 5120: inclui o sqlite3.wasm do store Web (IndexedDB, ~350 KB gzip).
BUDGET_KB="${WEB_BUDGET_KB:-5120}"

if ! command -v flutter >/dev/null 2>&1; then
  echo "flutter não encontrado — pulando (entre no devShell app-linux)"; exit 0
fi

if [ "${SKIP_BUILD:-0}" != "1" ]; then
  [ -d web ] || bash "$ROOT/scripts/bootstrap-platforms.sh"
  echo "flutter build web --release ..."
  flutter build web --release --wasm \
    || flutter build web --release \
    || { echo "build web falhou"; exit 1; }
fi

OUT="build/web"
[ -d "$OUT" ] || { echo "sem build/web"; exit 1; }

# Calcula o pior caso de rede para um único usuário (gzip):
# 1. Todos os arquivos no root da build (excluindo a duplicata do main.dart.js/wasm)
# 2. O maior entre main.dart.js e main.dart.wasm
# 3. O maior arquivo .wasm do canvaskit (já que o navegador só baixa um)
root_sz=0
while IFS= read -r -d '' f; do
  sz=$(gzip -c "$f" | wc -c)
  root_sz=$((root_sz + sz))
done < <(find "$OUT" -maxdepth 1 -type f \( -name '*.js' -o -name '*.css' -o -name '*.html' \) ! -name 'main.dart.js' ! -name 'main.dart.wasm' -print0)

main_js_sz=0
if [ -f "$OUT/main.dart.js" ]; then
  main_js_sz=$(gzip -c "$OUT/main.dart.js" | wc -c)
fi

main_wasm_sz=0
if [ -f "$OUT/main.dart.wasm" ]; then
  main_wasm_sz=$(gzip -c "$OUT/main.dart.wasm" | wc -c)
fi

main_sz=$(( main_js_sz > main_wasm_sz ? main_js_sz : main_wasm_sz ))

# sqlite3.wasm do store local Web (sempre baixado ao abrir o banco).
sqlite_sz=0
if [ -f "$OUT/sqlite3.wasm" ]; then
  sqlite_sz=$(gzip -c "$OUT/sqlite3.wasm" | wc -c)
fi

max_ck_sz=0
while IFS= read -r -d '' f; do
  sz=$(gzip -c "$f" | wc -c)
  if [ "$sz" -gt "$max_ck_sz" ]; then
    max_ck_sz="$sz"
  fi
done < <(find "$OUT/canvaskit" -type f -name '*.wasm' -print0)

total=$((root_sz + main_sz + max_ck_sz + sqlite_sz))
total_kb=$(( total / 1024 ))

echo "Pior cenário de download único de rede (gzip):"
echo "  - Arquivos base/bootstrap: $((root_sz / 1024)) KB"
echo "  - Código principal (main.dart): $((main_sz / 1024)) KB"
echo "  - Renderer (CanvasKit/SkWasm): $((max_ck_sz / 1024)) KB"
echo "  - SQLite Web (sqlite3.wasm): $((sqlite_sz / 1024)) KB"
echo "Total estimado por usuário: ${total_kb} KB — orçamento ${BUDGET_KB} KB"

if [ "$total_kb" -gt "$BUDGET_KB" ]; then
  echo "ACIMA do orçamento. Investigue: ícones sem tree-shake, deps pesadas, assets."
  exit 1
fi

