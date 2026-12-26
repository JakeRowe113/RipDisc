#!/usr/bin/env bash
# Launch RipDisc standalone Electron GUI on Linux.
# Caches Electron locally in ~/.local/share/ripdisc-gui so node_modules is never written to SMB.
set -euo pipefail

APP_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
RUNTIME_DIR="${HOME}/.local/share/ripdisc-gui"
ELECTRON_BIN="${RUNTIME_DIR}/node_modules/.bin/electron"

if [[ ! -x "${ELECTRON_BIN}" ]]; then
    if ! command -v npm >/dev/null 2>&1; then
        echo "Error: Node.js / npm is required to run RipDisc GUI." >&2
        echo "Install with: sudo apt install -y nodejs npm" >&2
        exit 1
    fi
    echo "First-time setup: installing Electron runtime into ${RUNTIME_DIR}..."
    mkdir -p "${RUNTIME_DIR}"
    if [[ ! -f "${RUNTIME_DIR}/package.json" ]]; then
        printf '{"name":"ripdisc-gui-runtime","private":true}\n' > "${RUNTIME_DIR}/package.json"
    fi
    (cd "${RUNTIME_DIR}" && npm install --no-audit --no-fund electron)
fi

SANDBOX_ARGS=()
CHROME_SANDBOX="${RUNTIME_DIR}/node_modules/electron/dist/chrome-sandbox"
if [[ ! -u "${CHROME_SANDBOX}" ]]; then
    SANDBOX_ARGS+=(--no-sandbox)
fi

exec "${ELECTRON_BIN}" "${APP_DIR}" "${SANDBOX_ARGS[@]}" "$@"
