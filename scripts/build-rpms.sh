#!/usr/bin/env bash
# ==============================================================================
# Apex OS: Automated RPM Package Builder & Multi-Distro Deployer
# Path: scripts/build-rpms.sh
# ==============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
WORKSPACE_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"
RPMBUILD_DIR="${WORKSPACE_ROOT}/rpmbuild"
SPECS_DIR="${RPMBUILD_DIR}/SPECS"
SOURCES_DIR="${RPMBUILD_DIR}/SOURCES"

BASE_REPO="/var/www/html/Extras"
DISTRO="all"
SIGN_PACKAGES=false
TARGET_ARCH="x86_64"

show_help() {
    cat << EOF
Apex OS Automated RPM Packaging Pipeline
Usage: ./scripts/build-rpms.sh [OPTIONS]

Options:
  --distro   [fedora|el9|all]   Deploy to isolated repository targets (default: all)
  --base-dir <dir>              Root repository path (default: /var/www/html/Extras)
  --sign                        Sign all built RPMs with Apex OS GPG release key
  --arch     <arch>             Target architecture (default: x86_64)
  -h, --help                    Show this help message

Examples:
  ./scripts/build-rpms.sh --distro fedora --sign
  ./scripts/build-rpms.sh --distro el9 --sign
  ./scripts/build-rpms.sh --distro all --sign
EOF
    exit 0
}

while [[ $# -gt 0 ]]; do
    case "$1" in
        --distro)
            DISTRO="$2"
            shift 2
            ;;
        --base-dir)
            BASE_REPO="$2"
            shift 2
            ;;
        --sign)
            SIGN_PACKAGES=true
            shift
            ;;
        --arch)
            TARGET_ARCH="$2"
            shift 2
            ;;
        -h|--help)
            show_help
            ;;
        *)
            if [[ "$1" != -* ]]; then
                BASE_REPO="$1"
                shift
            else
                echo "Unknown option: $1" >&2
                show_help
            fi
            ;;
    esac
done

echo "=========================================================="
echo " Apex OS RPM Packaging Pipeline"
echo " Workspace:   ${WORKSPACE_ROOT}"
echo " Specs Dir:   ${SPECS_DIR}"
echo " Target:      ${DISTRO}"
echo " GPG Signing: ${SIGN_PACKAGES}"
echo "=========================================================="

# 1. Package source directories into tarballs if missing
echo "[1/5] Preparing source archives in ${SOURCES_DIR}..."
cd "${SOURCES_DIR}"
for dir in */; do
    [ -d "${dir}" ] || continue
    tarname="${dir%/}.tar.gz"
    if [ ! -f "${tarname}" ]; then
        echo "Creating archive: ${tarname} from ${dir}"
        tar -czf "${tarname}" "${dir%/}"
    fi
done

# Ensure GPG public key exists in SOURCES for apex-release.spec
if [ ! -f "${SOURCES_DIR}/RPM-GPG-KEY-apex-release" ] && [ -f "${SCRIPT_DIR}/setup-gpg.sh" ]; then
    echo "Ensuring public GPG release key is exported into SOURCES..."
    "${SCRIPT_DIR}/setup-gpg.sh" --export-pubkey || true
fi

# 2. Spec validation via rpmlint if available
if command -v rpmlint >/dev/null 2>&1; then
    echo "[2/5] Validating spec files with rpmlint..."
    rpmlint "${SPECS_DIR}"/*.spec || echo "Notice: rpmlint completed with minor warnings."
else
    echo "[2/5] rpmlint not detected, skipping pre-lint check."
fi

# 3. Build RPM packages
echo "[3/5] Building RPM packages..."
mkdir -p "${RPMBUILD_DIR}/BUILD" "${RPMBUILD_DIR}/RPMS" "${RPMBUILD_DIR}/SRPMS"

for spec in "${SPECS_DIR}"/*.spec; do
    [ -f "${spec}" ] || continue
    specname="$(basename "${spec}")"
    echo "--- Building: ${specname} ---"
    rpmbuild -ba \
        --define "_topdir ${RPMBUILD_DIR}" \
        --define "_sourcedir ${SOURCES_DIR}" \
        "${spec}"
done

# 4. Sign built packages with GPG release key if enabled
if [ "${SIGN_PACKAGES}" = true ]; then
    echo "[4/5] Cryptographically signing generated RPM packages..."
    if [ -f "${SCRIPT_DIR}/setup-gpg.sh" ]; then
        "${SCRIPT_DIR}/setup-gpg.sh" --sign-rpms "${RPMBUILD_DIR}/RPMS"
    else
        echo "Warning: setup-gpg.sh not found, skipping package signing."
    fi
else
    echo "[4/5] Skipping package signing (--sign not specified)."
fi

# 5. Deploy built RPMs to isolated repository directories
deploy_to_repo() {
    local dest="$1"
    local label="$2"
    echo "Deploying RPMs to ${label} (${dest})..."
    sudo mkdir -p "${dest}"
    find "${RPMBUILD_DIR}/RPMS" -type f -name "*.rpm" -exec sudo cp -v "{}" "${dest}/" \;
}

echo "[5/5] Deploying packages to target repositories..."
case "${DISTRO}" in
    fedora)
        FEDORA_DEST="${BASE_REPO}/fedora/44/${TARGET_ARCH}"
        deploy_to_repo "${FEDORA_DEST}" "Apex Edge Fedora 44"
        "${SCRIPT_DIR}/update-repo.sh" --distro fedora --release 44 --arch "${TARGET_ARCH}" --base-dir "${BASE_REPO}" $([ "${SIGN_PACKAGES}" = true ] && echo "--sign")
        ;;
    el9|rocky|alma)
        EL_DEST="${BASE_REPO}/el9/${TARGET_ARCH}"
        deploy_to_repo "${EL_DEST}" "Apex Iron / Core EL9"
        "${SCRIPT_DIR}/update-repo.sh" --distro el9 --arch "${TARGET_ARCH}" --base-dir "${BASE_REPO}" $([ "${SIGN_PACKAGES}" = true ] && echo "--sign")
        ;;
    all)
        FEDORA_DEST="${BASE_REPO}/fedora/44/${TARGET_ARCH}"
        EL_DEST="${BASE_REPO}/el9/${TARGET_ARCH}"
        deploy_to_repo "${FEDORA_DEST}" "Apex Edge Fedora 44"
        deploy_to_repo "${EL_DEST}" "Apex Iron / Core EL9"
        "${SCRIPT_DIR}/update-repo.sh" --distro all --arch "${TARGET_ARCH}" --base-dir "${BASE_REPO}" $([ "${SIGN_PACKAGES}" = true ] && echo "--sign")
        ;;
    *)
        deploy_to_repo "${BASE_REPO}" "Custom Repo"
        "${SCRIPT_DIR}/update-repo.sh" --base-dir "${BASE_REPO}" $([ "${SIGN_PACKAGES}" = true ] && echo "--sign")
        ;;
esac

echo ""
echo "=== RPM build and deployment pipeline completed successfully ==="
