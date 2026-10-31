#!/usr/bin/env bash
# ==============================================================================
# Apex OS: Automated Debian Package Builder (.deb)
# Path: scripts/build-deb.sh
# ==============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
WORKSPACE_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"
SRC_DIR="${WORKSPACE_ROOT}/rpmbuild/SOURCES/apex-admin-tools-1.0.0"
OUTPUT_DIR="${1:-${WORKSPACE_ROOT}/debbuild}"
VERSION="1.0.0"
REVISION="1"
PKG_NAME="apex-admin-tools"
FULL_NAME="${PKG_NAME}_${VERSION}-${REVISION}_all"
STAGING_DIR="/tmp/${FULL_NAME}"

echo "=== Apex OS Debian (.deb) Packaging Pipeline ==="
echo "Workspace:     ${WORKSPACE_ROOT}"
echo "Source Assets: ${SRC_DIR}"
echo "Output Target: ${OUTPUT_DIR}"

if [ ! -d "${SRC_DIR}" ]; then
    echo "Error: Source directory '${SRC_DIR}' does not exist." >&2
    exit 1
fi

mkdir -p "${OUTPUT_DIR}"
rm -rf "${STAGING_DIR}"
mkdir -p "${STAGING_DIR}"

echo "[1/4] Staging file hierarchy..."

# 1. Internal scripts in /usr/libexec/apex-admin
mkdir -p "${STAGING_DIR}/usr/libexec/apex-admin"
cp -p "${SRC_DIR}/scripts/"*.sh "${STAGING_DIR}/usr/libexec/apex-admin/"
chmod 0755 "${STAGING_DIR}/usr/libexec/apex-admin/"*.sh

# 2. Master launcher and CLI wrappers in /usr/bin
mkdir -p "${STAGING_DIR}/usr/bin"
cp -p "${SRC_DIR}/bin/"* "${STAGING_DIR}/usr/bin/"
chmod 0755 "${STAGING_DIR}/usr/bin/"*

# 3. Desktop Application Launcher
mkdir -p "${STAGING_DIR}/usr/share/applications"
cp -p "${SRC_DIR}/desktop/apex-admin.desktop" "${STAGING_DIR}/usr/share/applications/"
chmod 0644 "${STAGING_DIR}/usr/share/applications/apex-admin.desktop"

# 4. Application Icons
mkdir -p "${STAGING_DIR}/usr/share/icons/hicolor/scalable/apps"
mkdir -p "${STAGING_DIR}/usr/share/icons/hicolor/256x256/apps"
cp -p "${SRC_DIR}/desktop/apex-admin.svg" "${STAGING_DIR}/usr/share/icons/hicolor/scalable/apps/"
cp -p "${SRC_DIR}/desktop/apex-admin.png" "${STAGING_DIR}/usr/share/icons/hicolor/256x256/apps/"
chmod 0644 "${STAGING_DIR}/usr/share/icons/hicolor/scalable/apps/apex-admin.svg"
chmod 0644 "${STAGING_DIR}/usr/share/icons/hicolor/256x256/apps/apex-admin.png"

# 5. Polkit Rules
mkdir -p "${STAGING_DIR}/usr/share/polkit-1/rules.d"
cp -p "${SRC_DIR}/polkit/49-apex-admin.rules" "${STAGING_DIR}/usr/share/polkit-1/rules.d/"
chmod 0644 "${STAGING_DIR}/usr/share/polkit-1/rules.d/49-apex-admin.rules"

# 6. Systemd Service Unit
mkdir -p "${STAGING_DIR}/lib/systemd/system"
cp -p "${SRC_DIR}/systemd/apex-web-console.service" "${STAGING_DIR}/lib/systemd/system/"
chmod 0644 "${STAGING_DIR}/lib/systemd/system/apex-web-console.service"

# 6. Debian metadata (DEBIAN/control & postinst)
echo "[2/4] Generating Debian control metadata..."
mkdir -p "${STAGING_DIR}/DEBIAN"

INSTALLED_SIZE=$(du -sk "${STAGING_DIR}/usr" | awk '{print $1}')

cat > "${STAGING_DIR}/DEBIAN/control" << EOF
Package: ${PKG_NAME}
Version: ${VERSION}-${REVISION}
Section: admin
Priority: optional
Architecture: all
Installed-Size: ${INSTALLED_SIZE}
Maintainer: Casey Norhman <vader431@gmail.com>
Depends: bash (>= 4.0), coreutils, util-linux, systemd, whiptail | dialog
Recommends: ufw | firewalld, net-tools, iproute2, policykit-1 | polkitd
Homepage: https://github.com/vader431/Shell-Scripts
Description: Apex OS System Administration Toolkit & Control Center
 Apex OS administration suite providing interactive TUI and CLI tooling
 for multi-distribution firewall configuration (ufw/firewalld/nftables),
 static networking, deep system storage reclamation, safe updates and
 major release upgrades, user account management, desktop environment
 deployment, and baseline security hardening.
EOF
chmod 0644 "${STAGING_DIR}/DEBIAN/control"

cat > "${STAGING_DIR}/DEBIAN/postinst" << 'EOF'
#!/bin/sh
set -e
if command -v update-desktop-database >/dev/null 2>&1; then
    update-desktop-database -q || true
fi
if command -v gtk-update-icon-cache >/dev/null 2>&1; then
    gtk-update-icon-cache -q -t -f /usr/share/icons/hicolor || true
fi
exit 0
EOF
chmod 0755 "${STAGING_DIR}/DEBIAN/postinst"

echo "[3/4] Building .deb archive..."
TARGET_DEB="${OUTPUT_DIR}/${FULL_NAME}.deb"

if command -v dpkg-deb >/dev/null 2>&1; then
    dpkg-deb --build --root-owner-group "${STAGING_DIR}" "${TARGET_DEB}"
else
    # Fallback portable deb creation via tar and ar
    echo "Notice: dpkg-deb not found. Creating deb archive via tar & ar fallback..."
    TMP_BUILD="/tmp/deb-build-${FULL_NAME}"
    rm -rf "${TMP_BUILD}"
    mkdir -p "${TMP_BUILD}"

    echo "2.0" > "${TMP_BUILD}/debian-binary"
    tar --numeric-owner --owner=0 --group=0 -czf "${TMP_BUILD}/control.tar.gz" -C "${STAGING_DIR}/DEBIAN" .
    tar --numeric-owner --owner=0 --group=0 -czf "${TMP_BUILD}/data.tar.gz" -C "${STAGING_DIR}" usr

    if command -v ar >/dev/null 2>&1; then
        (cd "${TMP_BUILD}" && ar -rcs "${TARGET_DEB}" debian-binary control.tar.gz data.tar.gz)
    else
        echo "Error: Neither dpkg-deb nor ar is available to package the .deb file." >&2
        exit 1
    fi
    rm -rf "${TMP_BUILD}"
fi

echo "Created package: ${TARGET_DEB}"

# Clean up staging directory
rm -rf "${STAGING_DIR}"

echo "[4/4] Deploying to live-build packages.chroot overlays..."
for target_dir in \
    "${WORKSPACE_ROOT}/livebuild/apex-horizon/config/packages.chroot" \
    "${WORKSPACE_ROOT}/livebuild/apex-pulse/config/packages.chroot" \
    "${WORKSPACE_ROOT}/livebuild/apex-pulse-kde/config/packages.chroot"; do
    mkdir -p "${target_dir}"
    cp -v "${TARGET_DEB}" "${target_dir}/"
done

echo "Debian packaging and live-build deployment completed successfully."
