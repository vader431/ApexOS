#!/usr/bin/env bash
# ==============================================================================
# Apex OS: Local Repository & AppStream Metadata Synchronizer
# Path: scripts/update-repo.sh
# ==============================================================================
set -euo pipefail

REPO_DIR="${1:-/var/www/html/Extras}"
ORIGIN="${2:-apex-os}"

echo "=== Updating RPM Repository Metadata ==="
echo "Target Directory: ${REPO_DIR}"
echo "AppStream Origin: ${ORIGIN}"

if [ ! -d "${REPO_DIR}" ]; then
    echo "Creating repository directory: ${REPO_DIR}"
    sudo mkdir -p "${REPO_DIR}"
fi

# 1. Update repodata with createrepo_c
echo "[1/3] Generating repodata with createrepo_c..."
sudo createrepo_c --no-database --simple-md-filenames "${REPO_DIR}"

# 2. Build AppStream metadata if appstream-builder is installed
if command -v appstream-builder >/dev/null 2>&1; then
    echo "[2/3] Building AppStream metadata..."
    ASB_CACHE=$(mktemp -d -t asb-cache-XXXXXX)
    ASB_MD=$(mktemp -d -t asb-md-XXXXXX)
    ASB_ICONS=$(mktemp -d -t asb-icons-XXXXXX)

    trap 'sudo rm -rf "${ASB_CACHE}" "${ASB_MD}" "${ASB_ICONS}"' EXIT

    sudo appstream-builder \
        --origin="${ORIGIN}" \
        --basename=appstream \
        --cache-dir="${ASB_CACHE}" \
        --enable-hidpi \
        --max-threads=2 \
        --min-icon-size=32 \
        --output-dir="${ASB_MD}" \
        --packages-dir="${REPO_DIR}" \
        --temp-dir="${ASB_ICONS}" || echo "Warning: appstream-builder reported non-fatal issues."

    # 3. Inject AppStream metadata into repodata
    echo "[3/3] Injecting AppStream metadata into repodata..."
    if [ -f "${ASB_MD}/appstream.xml.gz" ]; then
        sudo modifyrepo_c --no-compress --simple-md-filenames "${ASB_MD}/appstream.xml.gz" "${REPO_DIR}/repodata/"
    fi
    if [ -f "${ASB_MD}/appstream-icons.tar.gz" ]; then
        sudo modifyrepo_c --no-compress --simple-md-filenames "${ASB_MD}/appstream-icons.tar.gz" "${REPO_DIR}/repodata/"
    fi
else
    echo "Notice: appstream-builder not found. Skipping AppStream metadata generation."
fi

echo "Repository update completed successfully."
