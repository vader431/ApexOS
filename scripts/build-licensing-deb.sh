#!/usr/bin/env bash
# ==============================================================================
# Apex OS: Automated Licensing Debian Package Builder (.deb)
# Path: scripts/build-licensing-deb.sh
# ==============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
WORKSPACE_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"
SRC_DIR="${WORKSPACE_ROOT}/rpmbuild/SOURCES/apex-licensing-1.0.0"
OUTPUT_DIR="${1:-${WORKSPACE_ROOT}/debbuild}"
VERSION="1.0.0"
REVISION="1"
PKG_NAME="apex-licensing"
FULL_NAME="${PKG_NAME}_${VERSION}-${REVISION}_all"
STAGING_DIR="/tmp/${FULL_NAME}"

echo "=== Apex OS Licensing Debian (.deb) Packaging Pipeline ==="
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

# 1. CLI Launchers (/usr/bin)
mkdir -p "${STAGING_DIR}/usr/bin"
cp -p "${SRC_DIR}/bin/apex-activate" "${STAGING_DIR}/usr/bin/"
cp -p "${SRC_DIR}/bin/apex-license-status" "${STAGING_DIR}/usr/bin/"
chmod 0755 "${STAGING_DIR}/usr/bin/"*

# 2. Python module (/usr/lib/python3/dist-packages/apex_licensing)
PYTHON_DIST_DIR="${STAGING_DIR}/usr/lib/python3/dist-packages/apex_licensing"
mkdir -p "${PYTHON_DIST_DIR}/core" "${PYTHON_DIST_DIR}/cli"
cp -p "${SRC_DIR}/apex_licensing/__init__.py" "${PYTHON_DIST_DIR}/"
cp -p "${SRC_DIR}/apex_licensing/core/"*.py "${PYTHON_DIST_DIR}/core/"
cp -p "${SRC_DIR}/apex_licensing/cli/"*.py "${PYTHON_DIST_DIR}/cli/"
chmod -R 0644 "${PYTHON_DIST_DIR}/"*.py "${PYTHON_DIST_DIR}/core/"*.py "${PYTHON_DIST_DIR}/cli/"*.py

# 3. System Configuration (/etc/apex)
mkdir -p "${STAGING_DIR}/etc/apex/keys"
cp -p "${SRC_DIR}/config/activation-server.url" "${STAGING_DIR}/etc/apex/"
chmod 0644 "${STAGING_DIR}/etc/apex/activation-server.url"

# 4. Desktop Application Launcher
mkdir -p "${STAGING_DIR}/usr/share/applications"
cp -p "${SRC_DIR}/desktop/apex-license.desktop" "${STAGING_DIR}/usr/share/applications/"
chmod 0644 "${STAGING_DIR}/usr/share/applications/apex-license.desktop"

# 5. Debian metadata (DEBIAN/control & postinst)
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
Maintainer: Apex OS Team <support@apexos.org>
Depends: python3 (>= 3.8), bash (>= 4.0), coreutils
Homepage: https://github.com/vader431/ApexOS
Description: Apex OS Cryptographic Licensing & Device Activation Engine
 Apex OS licensing subsystem providing Ed25519 cryptographic token verification,
 deterministic non-invasive hardware fingerprinting, product key validation,
 online activation client, and offline air-gapped challenge code resolver.
EOF
chmod 0644 "${STAGING_DIR}/DEBIAN/control"

cat > "${STAGING_DIR}/DEBIAN/postinst" << 'EOF'
#!/bin/sh
set -e
if command -v update-desktop-database >/dev/null 2>&1; then
    update-desktop-database -q || true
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
    TMP_BUILD="/tmp/deb-build-${FULL_NAME}"
    rm -rf "${TMP_BUILD}"
    mkdir -p "${TMP_BUILD}"

    echo "2.0" > "${TMP_BUILD}/debian-binary"
    tar --numeric-owner --owner=0 --group=0 -czf "${TMP_BUILD}/control.tar.gz" -C "${STAGING_DIR}/DEBIAN" .
    tar --numeric-owner --owner=0 --group=0 -czf "${TMP_BUILD}/data.tar.gz" -C "${STAGING_DIR}" usr etc

    if command -v ar >/dev/null 2>&1; then
        (cd "${TMP_BUILD}" && ar rcs "${TARGET_DEB}" debian-binary control.tar.gz data.tar.gz)
    else
        python3 -c "
import sys, os, tarfile
tdeb = sys.argv[1]
tb = sys.argv[2]
with open(tdeb, 'wb') as deb:
    deb.write(b'!<arch>\n')
    for fname in ['debian-binary', 'control.tar.gz', 'data.tar.gz']:
        fpath = os.path.join(tb, fname)
        size = os.path.getsize(fpath)
        header = f'{fname:<16}0           0     0     100644  {size:<10}\`\n'.encode('ascii')
        deb.write(header)
        with open(fpath, 'rb') as f:
            deb.write(f.read())
        if size % 2 != 0:
            deb.write(b'\n')
" "${TARGET_DEB}" "${TMP_BUILD}"
    fi
    rm -rf "${TMP_BUILD}"
fi

echo "[4/4] Deploying to livebuild chroot package caches..."
for DEPLOY_TARGET in \
    "${WORKSPACE_ROOT}/livebuild/apex-pulse/config/packages.chroot" \
    "${WORKSPACE_ROOT}/livebuild/apex-pulse-kde/config/packages.chroot" \
    "${WORKSPACE_ROOT}/livebuild/apex-horizon/config/packages.chroot"; do
    mkdir -p "${DEPLOY_TARGET}"
    cp -p "${TARGET_DEB}" "${DEPLOY_TARGET}/"
    echo "  -> Deployed to ${DEPLOY_TARGET}/$(basename "${TARGET_DEB}")"
done

echo "Package successfully generated: ${TARGET_DEB}"

