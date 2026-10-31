#!/usr/bin/env bash
# ==============================================================================
# Apex OS: Multi-Distribution Admin Tools Packaging Pipeline (RPM & DEB)
# Path: scripts/build-admin-tools.sh
# ==============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
WORKSPACE_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"
SOURCES_DIR="${WORKSPACE_ROOT}/rpmbuild/SOURCES"
SUBMODULE_DIR="${WORKSPACE_ROOT}/packages/shell-scripts"
PACKAGE_SRC="${SOURCES_DIR}/apex-admin-tools-1.0.0"
VERSION="1.0.0"

echo "=================================================================="
echo " Apex OS: Admin Tools Multi-Distribution Packaging Pipeline"
echo "=================================================================="
echo "Workspace:     ${WORKSPACE_ROOT}"
echo "Submodule:     ${SUBMODULE_DIR}"
echo "Package Tree:  ${PACKAGE_SRC}"

# 1. Sync updated scripts from submodule if present
if [ -d "${SUBMODULE_DIR}" ] && [ "$(ls -A "${SUBMODULE_DIR}"/*.sh 2>/dev/null)" ]; then
    echo "[1/4] Syncing scripts from submodule to packaging tree..."
    mkdir -p "${PACKAGE_SRC}/scripts"
    for script in "${SUBMODULE_DIR}"/*.sh; do
        filename="$(basename "${script}")"
        # Convert CRLF to LF during copy
        tr -d '\r' < "${script}" > "${PACKAGE_SRC}/scripts/${filename}"
        chmod 0755 "${PACKAGE_SRC}/scripts/${filename}"
    done
fi

# 2. Package source directory into tarball for rpmbuild
echo "[2/4] Generating source tarball for rpmbuild..."
cd "${SOURCES_DIR}"
tar -czf "apex-admin-tools-${VERSION}.tar.gz" "apex-admin-tools-${VERSION}"
echo "Created: ${SOURCES_DIR}/apex-admin-tools-${VERSION}.tar.gz"

# 3. Build RPM Package if rpmbuild is available
echo "[3/4] Building RPM package..."
if command -v rpmbuild >/dev/null 2>&1; then
    rpmbuild -ba \
        --define "_topdir ${WORKSPACE_ROOT}/rpmbuild" \
        "${WORKSPACE_ROOT}/rpmbuild/SPECS/apex-admin-tools.spec"
    echo "RPM build successful."
else
    echo "Notice: rpmbuild not installed on this host. Spec file is ready in rpmbuild/SPECS/apex-admin-tools.spec."
fi

# 4. Build Debian Package (.deb)
echo "[4/4] Building Debian package (.deb)..."
if [ -f "${SCRIPT_DIR}/build-deb.sh" ]; then
    bash "${SCRIPT_DIR}/build-deb.sh" "${WORKSPACE_ROOT}/debbuild"
else
    echo "Warning: scripts/build-deb.sh not found."
fi

echo "=================================================================="
echo " Packaging pipeline complete!"
echo "   - RPM Spec:  ${WORKSPACE_ROOT}/rpmbuild/SPECS/apex-admin-tools.spec"
echo "   - Tarball:   ${SOURCES_DIR}/apex-admin-tools-${VERSION}.tar.gz"
echo "   - DEB Build: ${WORKSPACE_ROOT}/debbuild/"
echo "   - PKGBUILD:  ${WORKSPACE_ROOT}/packages/arch/apex-admin-tools/PKGBUILD"
echo "=================================================================="

