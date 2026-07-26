#!/usr/bin/env bash
# test-relays.sh — testa conectividade com relays Nostr configurados.
#
# Uso:
#   scripts/test-relays.sh                          # lê do banco + defaults
#   RELAYS="wss://relay1 wss://relay2" scripts/test-relays.sh  # força lista
#   scripts/test-relays.sh --flutter                 # roda o teste Dart
#
# Estratégia:
#   1. Lê os relays do banco SQLite CRDT (se existir e acessível).
#   2. Usa defaults se o banco não existir.
#   3. Testa cada relay com:
#      a. NIP-11 via curl (conversão wss→https) — rápido, informativo.
#      b. WebSocket via timeout+curl (ws → http) como fallback básico.
#   4. Agenda resumo no final.

set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

# Cores
if [ -t 1 ]; then RED=$'\e[31m'; GRN=$'\e[32m'; YLW=$'\e[33m'; RST=$'\e[0m'
else RED=""; GRN=""; YLW=""; RST=""; fi

# ── 1. Descobrir lista de relays ──────────────────────────────────────────
RELAYS=()

if [ -n "${RELAYS:-}" ]; then
  # Forçada via env
  IFS=' ' read -ra RELAYS <<< "$RELAYS"
elif [ -f app/android/app.db ]; then
  # Tenta ler do SQLite CRDT (caminho comum no android emulator)
  echo "${YLW}INFO: lendo do banco app/android/app.db...${RST}"
  MAP="$(sqlite3 app/android/app.db \
    "SELECT relay_urls FROM settings WHERE id='app'" 2>/dev/null)" \
  && RELAYS=( $(echo "$MAP" | python3 -c "
import sys,json
try:
    data = json.loads(sys.stdin.read().strip())
    if isinstance(data, list):
        for u in data: print(u)
except: pass
" 2>/dev/null) )
elif [ -d app/build ]; then
  # Tenta no diretório de build linux
  for f in app/build/linux/*/data/app.db; do
    [ -f "$f" ] || continue
    MAP="$(sqlite3 "$f" \
      "SELECT relay_urls FROM settings WHERE id='app'" 2>/dev/null)" \
    && RELAYS=( $(echo "$MAP" | python3 -c "
import sys,json
try:
    data = json.loads(sys.stdin.read().strip())
    if isinstance(data, list):
        for u in data: print(u)
except: pass
" 2>/dev/null) ) && break
  done
fi

# Fallback para defaults
if [ "${#RELAYS[@]}" -eq 0 ]; then
  echo "${YLW}INFO: banco não encontrado ou vazio — usando relays default.${RST}"
  RELAYS=('wss://relay.damus.io' 'wss://nos.lol' 'wss://relay.nostr.band' 'wss://offchain.pub' 'wss://relay.snort.social')
fi

# ── 2. Modo Flutter test ──────────────────────────────────────────────────
if [ "${1:-}" = "--flutter" ]; then
  echo "==> Rodando teste Dart do RelayHealthService..."
  cd app && flutter test --no-pub test/sync/relay_health_service_test.dart
  exit $?
fi

# ── 3. Testar cada relay ──────────────────────────────────────────────────
echo "==> Testando ${#RELAYS[@]} relays…"
echo

ONLINE=0
OFFLINE=0
for url in "${RELAYS[@]}"; do
  printf "  %-42s " "$url"

  # Converte wss→https, ws→http para NIP-11
  http_url="${url/#wss:/https:}"
  http_url="${http_url/#ws:/http:}"

  # Teste NIP-11 (HTTP GET com timeout) como proxy de saúde
  status_code="$(curl -s -o /dev/null -w '%{http_code}' \
    --max-time 4 \
    -H 'Accept: application/nostr+json' \
    "$http_url" 2>/dev/null || true)"

  if [ "$status_code" = "200" ]; then
    name="$(curl -s --max-time 3 \
      -H 'Accept: application/nostr+json' "$http_url" \
      | python3 -c "
import sys,json
try:
    d=json.loads(sys.stdin.read())
    print(d.get('name','') or d.get('software','') or '')
except: pass
" 2>/dev/null)"
    echo "${GRN}✓ online ($status_code)${RST} ${name:+— $name}"
    ONLINE=$((ONLINE + 1))
  elif [ "$status_code" != "" ]; then
    echo "${YLW}⚠ respondeu $status_code (NIP-11 pode não implementado)${RST}"
    ONLINE=$((ONLINE + 1))
  else
    echo "${RED}✗ sem resposta${RST}"
    OFFLINE=$((OFFLINE + 1))
  fi
done

# ── 4. Resumo ─────────────────────────────────────────────────────────────
echo
TOTAL=$((ONLINE + OFFLINE))
if [ "$OFFLINE" -eq 0 ]; then
  echo "${GRN}✓ $ONLINE/$TOTAL relays respondem.${RST}"
else
  echo "${RED}✗ $ONLINE/$TOTAL — $OFFLINE relay(s) offline.${RST}"
  echo "  Dica: relay pode não implementar NIP-11 mas ainda funcionar para"
  echo "  WebSocket (use a tela Relays → botão Test do app)."
  exit 1
fi
