#!/usr/bin/env bash
# Apex Horizon (Debian 13 Baseline) Live ISO Build Runner
# Path: scripts/build-debian-iso.sh
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"
BUILD_DIR="${REPO_ROOT}/livebuild/apex-horizon"
OUT_DIR="${REPO_ROOT}/out"

echo "=== Apex Horizon ISO Build Pipeline ==="

# 1. Privileges & Tool Verification
if [ "${EUID}" -ne 0 ]; then
    echo "Error: Building with live-build requires root privileges. Please run with sudo." >&2
    exit 1
fi

if ! command -v lb &>/dev/null; then
    echo "Error: 'lb' (live-build) not found. Please install 'live-build' on your Debian/Ubuntu build host." >&2
    exit 1
fi

# 2. Workspace Setup
mkdir -p "${OUT_DIR}"
cd "${BUILD_DIR}"

# 3. Clean and Configure
echo "Cleaning prior live-build state..."
lb clean --purge

echo "Configuring live-build..."
lb config

# 4. Build ISO
echo "Starting live-build pipeline..."
lb build

# 5. Move and Checksum Artefacts
echo "Collecting generated ISO image..."
for iso in live-image-amd64.hybrid.iso apex-horizon-live*.iso; do
    if [ -f "${iso}" ]; then
        DEST="${OUT_DIR}/apex-horizon-live-13-$(date +'%Y.%m.%d')_amd64.iso"
        mv -v "${iso}" "${DEST}"
        sha256sum "${DEST}" > "${DEST}.sha256"
        echo "Generated: ${DEST}"
        echo "Checksum:  ${DEST}.sha256"
    fi
done

echo "Apex Horizon ISO build complete."
