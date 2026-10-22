#!/usr/bin/env bash
# Apex Velocity (Arch Linux Rolling Baseline) ISO Build Runner
# Path: scripts/build-arch-iso.sh
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"
PROFILE_DIR="${REPO_ROOT}/archiso/apex-velocity"
OUT_DIR="${REPO_ROOT}/out"
WORK_DIR="/var/tmp/archiso-apex"

echo "=== Apex Velocity ISO Build Pipeline ==="

# 1. Privileges & Tool Verification
if [ "${EUID}" -ne 0 ]; then
    echo "Error: Building with mkarchiso requires root privileges. Please run with sudo." >&2
    exit 1
fi

if ! command -v mkarchiso &>/dev/null; then
    echo "Error: mkarchiso not found. Please install the 'archiso' package on your build host." >&2
    exit 1
fi

# 2. Workspace Setup
mkdir -p "${OUT_DIR}"
mkdir -p "${WORK_DIR}"

echo "Profile Directory: ${PROFILE_DIR}"
echo "Output Directory:  ${OUT_DIR}"
echo "Work Directory:    ${WORK_DIR}"

# 3. Compile GSettings Schemas in airootfs if glib-compile-schemas is available
if [ -d "${PROFILE_DIR}/airootfs/usr/share/glib-2.0/schemas" ] && command -v glib-compile-schemas &>/dev/null; then
    echo "Pre-compiling GSettings schemas for airootfs..."
    glib-compile-schemas "${PROFILE_DIR}/airootfs/usr/share/glib-2.0/schemas" || true
fi

# 4. Invoke mkarchiso
echo "Starting mkarchiso build..."
mkarchiso -v -w "${WORK_DIR}" -o "${OUT_DIR}" "${PROFILE_DIR}"

# 5. Generate Checksums
echo "Generating SHA-256 checksums..."
cd "${OUT_DIR}"
for iso in apex-velocity-*.iso; do
    if [ -f "${iso}" ]; then
        sha256sum "${iso}" > "${iso}.sha256"
        echo "Generated: ${iso}.sha256"
    fi
done

echo "Apex Velocity ISO build complete."
