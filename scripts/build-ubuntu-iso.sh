#!/usr/bin/env bash
# Apex Pulse (Ubuntu LTS Baseline) Live ISO Build Runner
# Supports both GNOME and KDE Plasma Desktop Editions
# Path: scripts/build-ubuntu-iso.sh
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"
OUT_DIR="${REPO_ROOT}/out"
DESKTOP="gnome"

show_help() {
    echo "Apex Pulse ISO Build Runner"
    echo "Usage: sudo ./scripts/build-ubuntu-iso.sh [--desktop gnome|kde]"
    echo ""
    echo "Options:"
    echo "  --desktop gnome   Build Apex Pulse GNOME Edition (default)"
    echo "  --desktop kde     Build Apex Pulse KDE Plasma Edition"
    echo "  -h, --help        Show this help message"
    exit 0
}

# Parse CLI Arguments
while [[ $# -gt 0 ]]; do
    case "$1" in
        --desktop)
            DESKTOP="$2"
            shift 2
            ;;
        -h|--help)
            show_help
            ;;
        *)
            echo "Unknown argument: $1"
            show_help
            ;;
    esac
done

case "$DESKTOP" in
    gnome)
        BUILD_DIR="${REPO_ROOT}/livebuild/apex-pulse"
        IMAGE_LABEL="apex-pulse-gnome"
        ;;
    kde|plasma)
        BUILD_DIR="${REPO_ROOT}/livebuild/apex-pulse-kde"
        IMAGE_LABEL="apex-pulse-kde"
        ;;
    *)
        echo "Error: Unsupported desktop '$DESKTOP'. Choose 'gnome' or 'kde'." >&2
        exit 1
        ;;
esac

echo "=== Apex Pulse (Ubuntu LTS - ${DESKTOP^^} Edition) ISO Build Pipeline ==="

# 1. Privileges & Tool Verification
if [ "${EUID}" -ne 0 ]; then
    echo "Error: Building with live-build requires root privileges. Please run with sudo." >&2
    exit 1
fi

if ! command -v lb &>/dev/null; then
    echo "Error: 'lb' (live-build) not found. Please install 'live-build' on your Ubuntu build host." >&2
    exit 1
fi

# 2. Workspace Setup
mkdir -p "${OUT_DIR}"
cd "${BUILD_DIR}"

echo "Profile Directory: ${BUILD_DIR}"
echo "Output Directory:  ${OUT_DIR}"

# 3. Clean and Configure
echo "Cleaning prior live-build state..."
lb clean --purge

echo "Configuring live-build for Ubuntu LTS (${DESKTOP^^})..."
lb config

# 4. Build ISO
echo "Starting live-build pipeline..."
lb build

# 5. Move and Checksum Artefacts
echo "Collecting generated ISO image..."
for iso in live-image-amd64.hybrid.iso apex-pulse*.iso; do
    if [ -f "${iso}" ]; then
        DEST="${OUT_DIR}/${IMAGE_LABEL}-lts-live-$(date +'%Y.%m.%d')_amd64.iso"
        mv -v "${iso}" "${DEST}"
        sha256sum "${DEST}" > "${DEST}.sha256"
        echo "Generated: ${DEST}"
        echo "Checksum:  ${DEST}.sha256"
    fi
done

echo "Apex Pulse ${DESKTOP^^} Ubuntu LTS ISO build complete."
