#!/usr/bin/env bash
# sign-release.sh — gera checksums.txt (SHA-256) e assina os artefatos de
# release com minisign (SPEC.md §15/§18, decisão registrada:
# minisign em vez de GPG/cosign — chave pequena, sem infraestrutura de
# anel de confiança, verificação de uma linha para quem baixa).
#
# Uso:
#   scripts/sign-release.sh build/app-release.apk build/app-linux.tar.gz ...
#
# Gera, ao lado de cada artefato:
#   <artefato>.minisig   — assinatura minisign
# E na pasta do primeiro artefato:
#   checksums.txt         — SHA-256 de todos os artefatos passados
#   checksums.txt.minisig — assinatura do checksums.txt
#
# A chave secreta (minisign.key, nunca versionada — ver .gitignore) NÃO é
# a mesma chave de assinatura do Android (keystore.properties) nem
# qualquer chave de cifra/identidade Nostr do usuário — propósitos
# diferentes, chaves diferentes (knowledge/concepts/security.md).
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
KEY_FILE="$ROOT/minisign.key"
PUB_FILE="$ROOT/minisign.pub"

if ! command -v minisign >/dev/null 2>&1; then
  echo "minisign não encontrado — entre em 'nix develop .#tools'" >&2
  exit 1
fi

if [ "$#" -eq 0 ]; then
  echo "Uso: $0 <artefato1> [artefato2 ...]" >&2
  exit 1
fi

if [ ! -f "$KEY_FILE" ]; then
  echo "Nenhuma chave minisign em $KEY_FILE ainda."
  echo "Gerando uma nova (vai pedir uma senha — guarde-a, sem ela a chave é inútil):"
  minisign -G -p "$PUB_FILE" -s "$KEY_FILE"
  echo
  echo "IMPORTANTE: publique $PUB_FILE (ex.: no README) para quem baixar poder"
  echo "verificar os releases. $KEY_FILE nunca sai desta máquina/CI secret store."
fi

for artifact in "$@"; do
  if [ ! -f "$artifact" ]; then
    echo "aviso: $artifact não existe — pulando" >&2
    continue
  fi
  minisign -S -s "$KEY_FILE" -m "$artifact"
  echo "assinado: $artifact.minisig"
done

checksums_dir="$(dirname "$1")"
checksums_file="$checksums_dir/checksums.txt"
sha256sum "$@" > "$checksums_file"
minisign -S -s "$KEY_FILE" -m "$checksums_file"
echo "gerado: $checksums_file (+ .minisig)"

echo
echo "Verificação para quem baixa (precisa de $PUB_FILE):"
echo "  minisign -V -p minisign.pub -m checksums.txt"
echo "  sha256sum -c checksums.txt"
