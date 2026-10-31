#!/usr/bin/env bash
# ==============================================================================
# Apex OS: Visual Asset & Branding Management CLI
# Path: scripts/manage-assets.sh
# ==============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PYTHON_BIN="python3"

if ! command -v python3 >/dev/null 2>&1; then
    if command -v python >/dev/null 2>&1; then
        PYTHON_BIN="python"
    else
        echo "Error: Python 3 with Pillow is required to run asset management." >&2
        exit 1
    fi
fi

exec "$PYTHON_BIN" "${SCRIPT_DIR}/manage-branding-assets.py" "$@"

