#!/usr/bin/env bash
# import.sh — baja chunks nuevos del repo y los aplica a la DB local
# Uso: ejecutar desde la raíz del repo clonado: ./scripts/import.sh

set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
ENGRAM_DIR="${ENGRAM_DATA_DIR:-$HOME/.engram}"

cd "$REPO_ROOT"

if ! command -v engram &> /dev/null; then
  echo "ERROR: engram no está en el PATH. Instalá Engram primero (ver README)." >&2
  exit 1
fi

echo "==> Pulleando últimos cambios..."
git pull --ff-only

echo "==> Copiando chunks a $ENGRAM_DIR..."
mkdir -p "$ENGRAM_DIR/chunks"
cp .engram/chunks/*.jsonl.gz "$ENGRAM_DIR/chunks/" 2>/dev/null || true
cp .engram/manifest.json "$ENGRAM_DIR/manifest.json"

echo "==> Importando a la DB local..."
engram sync --import

echo "==> Estado actual:"
engram sync --status || true

echo "==> Listo."
