#!/usr/bin/env bash
# export.sh — exporta memorias nuevas y las sube al repo de sync
# Uso: ejecutar desde la raíz del repo clonado: ./scripts/export.sh

set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
ENGRAM_DIR="${ENGRAM_DATA_DIR:-$HOME/.engram}"

cd "$REPO_ROOT"

if ! command -v engram &> /dev/null; then
  echo "ERROR: engram no está en el PATH. Instalá Engram primero (ver README)." >&2
  exit 1
fi

if [[ ! -d "$ENGRAM_DIR" ]]; then
  echo "ERROR: no existe $ENGRAM_DIR. ¿Engram está inicializado?" >&2
  exit 1
fi

echo "==> Exportando memorias nuevas..."
engram sync --all

echo "==> Copiando chunks al repo..."
mkdir -p .engram/chunks
cp "$ENGRAM_DIR"/chunks/*.jsonl.gz .engram/chunks/ 2>/dev/null || true
cp "$ENGRAM_DIR"/manifest.json .engram/manifest.json

if git diff --quiet --cached -- .engram/ && git diff --quiet -- .engram/; then
  echo "==> No hay cambios para commitear."
  exit 0
fi

echo "==> Commiteando y pusheando..."
git add .engram/
git commit -m "sync $(date +%Y-%m-%d-%H%M) from $(hostname)"
git push

echo "==> Listo."
