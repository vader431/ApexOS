#!/usr/bin/env bash
# ==============================================================================
# Apex OS: Multi-Distribution Repository & AppStream Metadata Synchronizer
# Path: scripts/update-repo.sh
# Supports isolated repository paths for Fedora (F44) and Enterprise Linux 9
# ==============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
WORKSPACE_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"

BASE_DIR="/var/www/html/Extras"
DISTRO="all"
FEDORA_REL="44"
EL_REL="9"
ARCH="x86_64"
ORIGIN="apex-os"
SIGN_REPO=false

show_help() {
    cat << EOF
Apex OS Isolated Repository Synchronizer
Usage: sudo ./scripts/update-repo.sh [OPTIONS]

Options:
  --distro   [fedora|el9|all]   Target distribution hierarchy (default: all)
  --release  <version>          Distribution release (default: 44 for fedora, 9 for el9)
  --arch     <arch>             Target CPU architecture (default: x86_64)
  --base-dir <dir>              Base root repository directory (default: /var/www/html/Extras)
  --origin   <name>             AppStream origin identifier (default: apex-os)
  --sign                        Sign repository repomd.xml with GPG release key
  -h, --help                    Show this help message

Examples:
  sudo ./scripts/update-repo.sh --distro fedora --release 44 --sign
  sudo ./scripts/update-repo.sh --distro el9 --sign
  sudo ./scripts/update-repo.sh --distro all --sign
EOF
    exit 0
}

while [[ $# -gt 0 ]]; do
    case "$1" in
        --distro)
            DISTRO="$2"
            shift 2
            ;;
        --release)
            FEDORA_REL="$2"
            EL_REL="$2"
            shift 2
            ;;
        --arch)
            ARCH="$2"
            shift 2
            ;;
        --base-dir)
            BASE_DIR="$2"
            shift 2
            ;;
        --origin)
            ORIGIN="$2"
            shift 2
            ;;
        --sign)
            SIGN_REPO=true
            shift
            ;;
        -h|--help)
            show_help
            ;;
        *)
            # Backward compatibility with positional args: update-repo.sh <dir> <origin>
            if [[ "$1" != -* ]]; then
                BASE_DIR="$1"
                if [ -n "${2:-}" ]; then
                    ORIGIN="$2"
                    shift
                fi
                shift
            else
                echo "Unknown option: $1" >&2
                show_help
            fi
            ;;
    esac
done

update_single_repo() {
    local target_dir="$1"
    local distro_label="$2"

    echo ""
    echo "=========================================================="
    echo " Updating ${distro_label} Repository"
    echo " Directory: ${target_dir}"
    echo " Architecture: ${ARCH}"
    echo "=========================================================="

    if [ ! -d "${target_dir}" ]; then
        echo "Creating target repository directory: ${target_dir}"
        sudo mkdir -p "${target_dir}"
    fi

    # 1. Generate primary repodata with createrepo_c
    echo "[1/3] Generating repodata with createrepo_c..."
    if command -v createrepo_c >/dev/null 2>&1; then
        sudo createrepo_c --no-database --simple-md-filenames "${target_dir}"
    elif command -v createrepo >/dev/null 2>&1; then
        sudo createrepo --no-database --simple-md-filenames "${target_dir}"
    else
        echo "Error: Neither 'createrepo_c' nor 'createrepo' was found." >&2
        exit 1
    fi

    # 2. Build AppStream metadata if appstream-builder is present
    if command -v appstream-builder >/dev/null 2>&1; then
        echo "[2/3] Building AppStream metadata..."
        local asb_cache asb_md asb_icons
        asb_cache=$(mktemp -d -t asb-cache-XXXXXX)
        asb_md=$(mktemp -d -t asb-md-XXXXXX)
        asb_icons=$(mktemp -d -t asb-icons-XXXXXX)

        sudo appstream-builder \
            --origin="${ORIGIN}" \
            --basename=appstream \
            --cache-dir="${asb_cache}" \
            --enable-hidpi \
            --max-threads=2 \
            --min-icon-size=32 \
            --output-dir="${asb_md}" \
            --packages-dir="${target_dir}" \
            --temp-dir="${asb_icons}" || echo "Notice: appstream-builder finished with non-fatal warnings."

        # 3. Inject AppStream metadata into repodata
        echo "[3/3] Injecting AppStream metadata into repodata..."
        if [ -f "${asb_md}/appstream.xml.gz" ]; then
            sudo modifyrepo_c --no-compress --simple-md-filenames "${asb_md}/appstream.xml.gz" "${target_dir}/repodata/"
        fi
        if [ -f "${asb_md}/appstream-icons.tar.gz" ]; then
            sudo modifyrepo_c --no-compress --simple-md-filenames "${asb_md}/appstream-icons.tar.gz" "${target_dir}/repodata/"
        fi

        sudo rm -rf "${asb_cache}" "${asb_md}" "${asb_icons}"
    else
        echo "[2/3] appstream-builder not found. Skipping AppStream metadata generation."
    fi

    # 4. Cryptographic GPG Signing if requested
    if [ "${SIGN_REPO}" = true ]; then
        if [ -f "${SCRIPT_DIR}/setup-gpg.sh" ]; then
            echo "[GPG] Detach-signing repomd.xml..."
            "${SCRIPT_DIR}/setup-gpg.sh" --sign-repo "${target_dir}"
        else
            echo "Warning: setup-gpg.sh not found, skipping repo metadata signing."
        fi
    fi

    echo "Completed sync for ${distro_label}."
}

# Distro Dispatcher
case "${DISTRO}" in
    fedora)
        FEDORA_PATH="${BASE_DIR}/fedora/${FEDORA_REL}/${ARCH}"
        update_single_repo "${FEDORA_PATH}" "Apex Edge (Fedora ${FEDORA_REL})"
        ;;
    el9|rocky|alma)
        EL_PATH="${BASE_DIR}/el9/${ARCH}"
        update_single_repo "${EL_PATH}" "Apex Iron / Core (Enterprise Linux 9)"
        ;;
    all)
        FEDORA_PATH="${BASE_DIR}/fedora/${FEDORA_REL}/${ARCH}"
        EL_PATH="${BASE_DIR}/el9/${ARCH}"
        update_single_repo "${FEDORA_PATH}" "Apex Edge (Fedora ${FEDORA_REL})"
        update_single_repo "${EL_PATH}" "Apex Iron / Core (Enterprise Linux 9)"
        ;;
    *)
        # Fallback to direct directory if custom path provided
        update_single_repo "${BASE_DIR}" "Custom Repository"
        ;;
esac

echo ""
echo "=== All repository metadata updates finished successfully ==="
