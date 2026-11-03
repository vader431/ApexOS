#!/usr/bin/env bash
# ==============================================================================
# Apex OS: ITC Desktop Multi-Distribution Packaging Pipeline (RPM & DEB)
# Path: scripts/build-itc-desktop.sh
# ==============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
WORKSPACE_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"
SOURCES_DIR="${WORKSPACE_ROOT}/rpmbuild/SOURCES"
SUBMODULE_DIR="${WORKSPACE_ROOT}/packages/itc-desktop"
VERSION="0.1.0"
PACKAGE_SRC="${SOURCES_DIR}/itc-desktop-${VERSION}"

echo "=================================================================="
echo " Apex OS: ITC Desktop Multi-Distribution Packaging Pipeline"
echo "=================================================================="
echo "Workspace:     ${WORKSPACE_ROOT}"
echo "Submodule:     ${SUBMODULE_DIR}"
echo "Package Tree:  ${PACKAGE_SRC}"

# 1. Sync updated source files from submodule if present
if [ -d "${SUBMODULE_DIR}" ]; then
    echo "[1/4] Syncing ITC Desktop source from submodule to packaging tree..."
    mkdir -p "${PACKAGE_SRC}/app" "${PACKAGE_SRC}/desktop"
    for item in src src-tauri dist package.json tsconfig.json vite.config.ts README.md; do
        if [ -e "${SUBMODULE_DIR}/${item}" ]; then
            cp -rf "${SUBMODULE_DIR}/${item}" "${PACKAGE_SRC}/app/"
        fi
    done
    if [ -d "${SUBMODULE_DIR}/src-tauri/icons" ]; then
        cp -f "${SUBMODULE_DIR}/src-tauri/icons/32x32.png" "${PACKAGE_SRC}/desktop/32x32.png" 2>/dev/null || true
        cp -f "${SUBMODULE_DIR}/src-tauri/icons/128x128.png" "${PACKAGE_SRC}/desktop/128x128.png" 2>/dev/null || true
        cp -f "${SUBMODULE_DIR}/src-tauri/icons/128x128@2x.png" "${PACKAGE_SRC}/desktop/256x256.png" 2>/dev/null || true
    fi
fi

# 2. Package source directory into tarball for rpmbuild
echo "[2/4] Generating source tarball for rpmbuild..."
cd "${SOURCES_DIR}"
tar -czf "itc-desktop-${VERSION}.tar.gz" "itc-desktop-${VERSION}"
echo "Created: ${SOURCES_DIR}/itc-desktop-${VERSION}.tar.gz"

# 3. Build RPM Package if rpmbuild is available
echo "[3/4] Building RPM package..."
if command -v rpmbuild >/dev/null 2>&1; then
    rpmbuild -ba \
        --define "_topdir ${WORKSPACE_ROOT}/rpmbuild" \
        "${WORKSPACE_ROOT}/rpmbuild/SPECS/itc-desktop.spec"
    echo "RPM build successful."
else
    echo "Notice: rpmbuild not installed on this host. Spec file is ready in rpmbuild/SPECS/itc-desktop.spec."
fi

# 4. Build Debian Package (.deb)
echo "[4/4] Building Debian package (.deb)..."
if [ -f "${SCRIPT_DIR}/build-itc-desktop-deb.sh" ]; then
    bash "${SCRIPT_DIR}/build-itc-desktop-deb.sh" "${WORKSPACE_ROOT}/debbuild"
else
    echo "Warning: scripts/build-itc-desktop-deb.sh not found."
fi

echo "=================================================================="
echo " ITC Desktop packaging pipeline complete!"
echo "   - RPM Spec:  ${WORKSPACE_ROOT}/rpmbuild/SPECS/itc-desktop.spec"
echo "   - Tarball:   ${SOURCES_DIR}/itc-desktop-${VERSION}.tar.gz"
echo "   - DEB Build: ${WORKSPACE_ROOT}/debbuild/"
echo "   - PKGBUILD:  ${WORKSPACE_ROOT}/packages/arch/itc-desktop/PKGBUILD"
echo "=================================================================="

