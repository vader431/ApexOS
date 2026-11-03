#!/usr/bin/env bash
# ==============================================================================
# Apex OS: Automated Debian Package Builder (.deb) for ITC Desktop
# Path: scripts/build-itc-desktop-deb.sh
# ==============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
WORKSPACE_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"
SRC_DIR="${WORKSPACE_ROOT}/rpmbuild/SOURCES/itc-desktop-0.1.0"
OUTPUT_DIR="${1:-${WORKSPACE_ROOT}/debbuild}"
VERSION="0.1.0"
REVISION="1"
PKG_NAME="itc-desktop"
FULL_NAME="${PKG_NAME}_${VERSION}-${REVISION}_all"
STAGING_DIR="/tmp/${FULL_NAME}"

echo "=== Apex OS: ITC Desktop Debian (.deb) Packaging Pipeline ==="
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

# 1. Main launcher in /usr/bin
mkdir -p "${STAGING_DIR}/usr/bin"
cp -p "${SRC_DIR}/bin/itc-desktop" "${STAGING_DIR}/usr/bin/itc-desktop"
chmod 0755 "${STAGING_DIR}/usr/bin/itc-desktop"

# 2. Self-updater in /usr/libexec/itc-desktop
mkdir -p "${STAGING_DIR}/usr/libexec/itc-desktop"
cp -p "${SRC_DIR}/libexec/Self-Update.sh" "${STAGING_DIR}/usr/libexec/itc-desktop/Self-Update.sh"
chmod 0755 "${STAGING_DIR}/usr/libexec/itc-desktop/Self-Update.sh"

# 3. Application source & pre-built frontend in /usr/share/itc-desktop
mkdir -p "${STAGING_DIR}/usr/share/itc-desktop"
cp -rp "${SRC_DIR}/app/"* "${STAGING_DIR}/usr/share/itc-desktop/"

# 4. Desktop Application Launcher
mkdir -p "${STAGING_DIR}/usr/share/applications"
cp -p "${SRC_DIR}/desktop/itc-desktop.desktop" "${STAGING_DIR}/usr/share/applications/"
chmod 0644 "${STAGING_DIR}/usr/share/applications/itc-desktop.desktop"

# 5. Application Icons
mkdir -p "${STAGING_DIR}/usr/share/icons/hicolor/scalable/apps"
mkdir -p "${STAGING_DIR}/usr/share/icons/hicolor/32x32/apps"
mkdir -p "${STAGING_DIR}/usr/share/icons/hicolor/128x128/apps"
mkdir -p "${STAGING_DIR}/usr/share/icons/hicolor/256x256/apps"
cp -p "${SRC_DIR}/desktop/itc-desktop.svg" "${STAGING_DIR}/usr/share/icons/hicolor/scalable/apps/itc-desktop.svg"
cp -p "${SRC_DIR}/desktop/32x32.png" "${STAGING_DIR}/usr/share/icons/hicolor/32x32/apps/itc-desktop.png"
cp -p "${SRC_DIR}/desktop/128x128.png" "${STAGING_DIR}/usr/share/icons/hicolor/128x128/apps/itc-desktop.png"
cp -p "${SRC_DIR}/desktop/256x256.png" "${STAGING_DIR}/usr/share/icons/hicolor/256x256/apps/itc-desktop.png"
chmod 0644 "${STAGING_DIR}/usr/share/icons/hicolor/scalable/apps/itc-desktop.svg"
chmod 0644 "${STAGING_DIR}/usr/share/icons/hicolor/32x32/apps/itc-desktop.png"
chmod 0644 "${STAGING_DIR}/usr/share/icons/hicolor/128x128/apps/itc-desktop.png"
chmod 0644 "${STAGING_DIR}/usr/share/icons/hicolor/256x256/apps/itc-desktop.png"

echo "[2/4] Generating Debian control metadata..."
mkdir -p "${STAGING_DIR}/DEBIAN"

INSTALLED_SIZE=$(du -sk "${STAGING_DIR}/usr" | awk '{print $1}')

cat > "${STAGING_DIR}/DEBIAN/control" << EOF
Package: ${PKG_NAME}
Version: ${VERSION}-${REVISION}
Section: web
Priority: optional
Architecture: all
Installed-Size: ${INSTALLED_SIZE}
Maintainer: Casey Norhman <vader431@gmail.com>
Depends: bash (>= 4.0), coreutils, xdg-utils
Recommends: git, curl, chromium | google-chrome-stable | firefox | firefox-esr
Homepage: https://github.com/vader431/ITC-Desktop
Description: Native React + Tauri v2 Desktop Wrapper for inthecrack.com
 ITC Desktop is a distraction-free desktop application wrapper for browsing
 https://inthecrack.com/, built with React 19 and Tauri v2 multi-webview
 isolation. Features a custom frameless navigation toolbar, strict domain and
 popup guards, persistent session/cookie storage, bookmarks manager, site-scoped
 search with autocomplete, privacy blur toggle, boss key panic mode, and an
 automated Git/GitHub API self-updater.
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
rm -rf "${STAGING_DIR}"

echo "[4/4] Deploying to live-build packages.chroot overlays..."
for target_dir in \
    "${WORKSPACE_ROOT}/livebuild/apex-horizon/config/packages.chroot" \
    "${WORKSPACE_ROOT}/livebuild/apex-pulse/config/packages.chroot" \
    "${WORKSPACE_ROOT}/livebuild/apex-pulse-kde/config/packages.chroot"; do
    mkdir -p "${target_dir}"
    cp -v "${TARGET_DEB}" "${target_dir}/"
done

echo "ITC Desktop Debian packaging and live-build deployment completed successfully."

