#!/usr/bin/env bash
# ==============================================================================
# Apex OS: Automated RPM Package Builder
# Path: scripts/build-rpms.sh
# ==============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
WORKSPACE_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"
RPMBUILD_DIR="${WORKSPACE_ROOT}/rpmbuild"
SPECS_DIR="${RPMBUILD_DIR}/SPECS"
SOURCES_DIR="${RPMBUILD_DIR}/SOURCES"
DEST_REPO="${1:-/var/www/html/Extras}"

echo "=== Apex OS RPM Packaging Pipeline ==="
echo "Workspace: ${WORKSPACE_ROOT}"
echo "Specs Directory: ${SPECS_DIR}"
echo "Destination Repo: ${DEST_REPO}"

# 1. Package source directories into tarballs if needed
echo "[1/4] Preparing source archives in ${SOURCES_DIR}..."
cd "${SOURCES_DIR}"
for dir in */; do
    [ -d "${dir}" ] || continue
    tarname="${dir%/}.tar.gz"
    if [ ! -f "${tarname}" ]; then
        echo "Creating archive: ${tarname} from ${dir}"
        tar -czf "${tarname}" "${dir%/}"
    fi
done

# 2. Spec validation via rpmlint
if command -v rpmlint >/dev/null 2>&1; then
    echo "[2/4] Validating spec files with rpmlint..."
    rpmlint "${SPECS_DIR}"/*.spec || echo "Notice: rpmlint completed with warnings."
else
    echo "[2/4] rpmlint not detected, skipping lint check."
fi

# 3. Build RPM packages
echo "[3/4] Building RPM packages..."
for spec in "${SPECS_DIR}"/*.spec; do
    [ -f "${spec}" ] || continue
    specname="$(basename "${spec}")"
    echo "--- Building: ${specname} ---"
    rpmbuild -ba \
        --define "_topdir ${RPMBUILD_DIR}" \
        "${spec}"
done

# 4. Copy built RPMs to destination repo
echo "[4/4] Deploying built RPMs to ${DEST_REPO}..."
if [ -d "${DEST_REPO}" ]; then
    find "${RPMBUILD_DIR}/RPMS" -type f -name "*.rpm" -exec sudo cp -v "{}" "${DEST_REPO}/" \;
    echo "Syncing repository metadata..."
    "${SCRIPT_DIR}/update-repo.sh" "${DEST_REPO}"
else
    echo "Notice: ${DEST_REPO} does not exist. RPMs remain in ${RPMBUILD_DIR}/RPMS/."
fi

echo "RPM build pipeline finished successfully."
