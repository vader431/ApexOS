#!/usr/bin/env bash
# ==============================================================================
# Apex OS: Cryptographic GPG Release Signing Infrastructure
# Path: scripts/setup-gpg.sh
# ==============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
WORKSPACE_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"

# Default Configuration
GPG_NAME="Apex OS Release Signing Key"
GPG_COMMENT="Official Package & ISO Release Signer"
GPG_EMAIL="security@apex-os.org"
GPG_HOME="${APEX_GNUPGHOME:-${WORKSPACE_ROOT}/.gnupg-apex}"
PUBKEY_NAME="RPM-GPG-KEY-apex-release"
TARGET_PUBKEY_FILE="${WORKSPACE_ROOT}/rpmbuild/SOURCES/${PUBKEY_NAME}"
SYSTEM_PUBKEY_DIR="/etc/pki/rpm-gpg"

show_help() {
    cat << EOF
Apex OS GPG Signing Infrastructure Manager
Usage: ./scripts/setup-gpg.sh [COMMAND] [OPTIONS]

Commands:
  --init-key            Generate a new Apex OS release signing keypair (unattended batch)
  --export-pubkey       Export ASCII-armored public key to rpmbuild/SOURCES & /etc/pki/rpm-gpg/
  --sign-rpms <path>    Sign one or more RPM packages with rpmsign
  --sign-repo <dir>     Detach-sign repomd.xml in repository directory
  --sign-iso  <iso>     Generate and sign SHA-256 manifest and detached ISO signature
  --verify    <path>    Verify signature on an RPM, ISO, or repomd.xml.asc
  --status              Display active key details, fingerprints, and keyring status
  -h, --help            Show this help message

Options:
  --gnupghome <dir>     Override GNUPG home directory (default: .gnupg-apex)
  --key-id    <id>      Specify signing key ID/fingerprint explicitly
EOF
    exit 0
}

ensure_gpghome() {
    if [ ! -d "${GPG_HOME}" ]; then
        mkdir -p "${GPG_HOME}"
        chmod 0700 "${GPG_HOME}"
    fi
}

run_gpg() {
    ensure_gpghome
    gpg --homedir "${GPG_HOME}" --no-permission-warning --batch "$@"
}

get_key_id() {
    ensure_gpghome
    local kid
    kid=$(run_gpg --list-secret-keys --with-colons 2>/dev/null | awk -F: '/^sec:/ {print $5}' | head -n 1)
    if [ -z "$kid" ]; then
        kid=$(run_gpg --list-keys --with-colons 2>/dev/null | awk -F: '/^pub:/ {print $5}' | head -n 1)
    fi
    echo "$kid"
}

get_key_fingerprint() {
    ensure_gpghome
    run_gpg --list-secret-keys --with-colons 2>/dev/null | awk -F: '/^fpr:/ {print $10}' | head -n 1
}

init_key() {
    echo "=== Initializing Apex OS Release Signing Key ==="
    ensure_gpghome

    local existing_id
    existing_id="$(get_key_id)"
    if [ -n "$existing_id" ]; then
        echo "A release signing key already exists in ${GPG_HOME}:"
        echo "  Key ID:      ${existing_id}"
        echo "  Fingerprint: $(get_key_fingerprint)"
        echo "Skipping key generation. Use --export-pubkey or --status."
        return 0
    fi

    echo "Generating new Ed25519 signing keypair..."
    cat > "${GPG_HOME}/keygen.conf" << EOF
%echo Generating Apex OS automated release signing key...
Key-Type: EDDSA
Key-Curve: ed25519
Key-Usage: sign
Subkey-Type: ECDH
Subkey-Curve: cv25519
Subkey-Usage: encrypt
Name-Real: ${GPG_NAME}
Name-Comment: ${GPG_COMMENT}
Name-Email: ${GPG_EMAIL}
Expire-Date: 0
%no-protection
%commit
%echo Apex OS signing key generation completed.
EOF

    run_gpg --generate-key "${GPG_HOME}/keygen.conf"
    rm -f "${GPG_HOME}/keygen.conf"

    echo "Key successfully generated!"
    export_pubkey
}

export_pubkey() {
    echo "=== Exporting Apex OS Public GPG Key ==="
    ensure_gpghome
    local kid
    kid="$(get_key_id)"
    if [ -z "$kid" ]; then
        echo "Error: No release signing key found. Run --init-key first." >&2
        exit 1
    fi

    mkdir -p "$(dirname "${TARGET_PUBKEY_FILE}")"
    run_gpg --armor --export "${GPG_EMAIL}" > "${TARGET_PUBKEY_FILE}"
    echo "Exported public key to: ${TARGET_PUBKEY_FILE}"

    if [ -d "${SYSTEM_PUBKEY_DIR}" ] && [ -w "${SYSTEM_PUBKEY_DIR}" ]; then
        cp -f "${TARGET_PUBKEY_FILE}" "${SYSTEM_PUBKEY_DIR}/${PUBKEY_NAME}"
        chmod 0644 "${SYSTEM_PUBKEY_DIR}/${PUBKEY_NAME}"
        echo "Installed system public key to: ${SYSTEM_PUBKEY_DIR}/${PUBKEY_NAME}"
    elif command -v sudo >/dev/null 2>&1 && sudo -n true 2>/dev/null; then
        sudo mkdir -p "${SYSTEM_PUBKEY_DIR}"
        sudo cp -f "${TARGET_PUBKEY_FILE}" "${SYSTEM_PUBKEY_DIR}/${PUBKEY_NAME}"
        sudo chmod 0644 "${SYSTEM_PUBKEY_DIR}/${PUBKEY_NAME}"
        echo "Installed system public key (via sudo) to: ${SYSTEM_PUBKEY_DIR}/${PUBKEY_NAME}"
    fi

    echo "Key Fingerprint: $(get_key_fingerprint)"
}

sign_rpms() {
    local target="$1"
    echo "=== Signing RPM Packages ==="
    ensure_gpghome
    local kid
    kid="$(get_key_id)"
    if [ -z "$kid" ]; then
        echo "Error: No release signing key found. Run --init-key first." >&2
        exit 1
    fi

    if ! command -v rpmsign >/dev/null 2>&1; then
        echo "Error: 'rpmsign' command not found. Please install rpm-sign package." >&2
        exit 1
    fi

    # Prepare temporary rpm macros for signing with custom GNUPGHOME
    local rpmmacros="${GPG_HOME}/.rpmmacros"
    cat > "${rpmmacros}" << EOF
%_signature gpg
%_gpg_path ${GPG_HOME}
%_gpg_name ${GPG_EMAIL}
%_gpg_digest_algo sha256
EOF

    local files=()
    if [ -d "$target" ]; then
        while IFS= read -r -d '' rpmfile; do
            files+=("$rpmfile")
        done < <(find "$target" -type f -name "*.rpm" -print0)
    elif [ -f "$target" ]; then
        files+=("$target")
    else
        echo "Error: Target '${target}' does not exist." >&2
        exit 1
    fi

    if [ ${#files[@]} -eq 0 ]; then
        echo "Notice: No RPM packages found in '${target}'."
        return 0
    fi

    echo "Found ${#files[@]} package(s) to sign with key ${kid}:"
    for rpm in "${files[@]}"; do
        echo "  Signing: $(basename "${rpm}")"
        HOME="${GPG_HOME}" RPM_CONFIGDIR="/usr/lib/rpm" rpmsign --addsign \
            --define "_signature gpg" \
            --define "_gpg_path ${GPG_HOME}" \
            --define "_gpg_name ${GPG_EMAIL}" \
            --define "_gpg_digest_algo sha256" \
            "${rpm}"
    done
    echo "All packages signed successfully."
}

sign_repo() {
    local repo_dir="$1"
    echo "=== Signing Repository repomd.xml ==="
    ensure_gpghome
    local repomd="${repo_dir}/repodata/repomd.xml"
    if [ ! -f "${repomd}" ]; then
        # Try direct directory
        if [ -f "${repo_dir}/repomd.xml" ]; then
            repomd="${repo_dir}/repomd.xml"
        else
            echo "Error: repomd.xml not found in '${repo_dir}' or '${repo_dir}/repodata/'" >&2
            exit 1
        fi
    fi

    local repomd_asc="${repomd}.asc"
    rm -f "${repomd_asc}"
    run_gpg --detach-sign --armor --output "${repomd_asc}" "${repomd}"
    echo "Repository metadata signed: ${repomd_asc}"
}

sign_iso() {
    local iso_file="$1"
    echo "=== Signing Apex OS ISO & Manifest ==="
    ensure_gpghome
    if [ ! -f "${iso_file}" ]; then
        echo "Error: ISO file '${iso_file}' not found." >&2
        exit 1
    fi

    local iso_dir
    iso_dir="$(cd "$(dirname "${iso_file}")" && pwd)"
    local iso_name
    iso_name="$(basename "${iso_file}")"
    local sha_manifest="${iso_dir}/SHA256SUMS.txt"
    local sha_manifest_asc="${iso_dir}/SHA256SUMS.txt.asc"

    cd "${iso_dir}"
    echo "Generating SHA-256 for ${iso_name}..."
    sha256sum "${iso_name}" > "${iso_name}.sha256"
    sha256sum "${iso_name}" > "${sha_manifest}"

    echo "Signing SHA256SUMS manifest..."
    rm -f "${sha_manifest_asc}"
    run_gpg --clearsign --output "${sha_manifest_asc}" "${sha_manifest}"

    echo "Generating detached GPG signature for ISO..."
    rm -f "${iso_name}.asc"
    run_gpg --detach-sign --armor --output "${iso_name}.asc" "${iso_name}"

    echo "ISO signing complete:"
    echo "  ISO:             ${iso_file}"
    echo "  Detached Sig:    ${iso_dir}/${iso_name}.asc"
    echo "  Signed Manifest: ${sha_manifest_asc}"
}

verify_target() {
    local target="$1"
    echo "=== Verifying Signature ==="
    ensure_gpghome

    if [[ "$target" == *.rpm ]]; then
        echo "Verifying RPM package payload & headers: ${target}"
        rpm -K "${target}" || {
            echo "Attempting verification with Apex GNUPG keyring..."
            rpm --define "_gpg_path ${GPG_HOME}" -K "${target}"
        }
    elif [[ "$target" == *.asc ]]; then
        echo "Verifying ASCII armored signature: ${target}"
        run_gpg --verify "${target}"
    elif [ -f "${target}.asc" ]; then
        echo "Verifying detached signature: ${target}.asc on ${target}"
        run_gpg --verify "${target}.asc" "${target}"
    else
        echo "Error: Cannot determine signature verification method for '${target}'" >&2
        exit 1
    fi
}

show_status() {
    echo "=========================================================="
    echo " Apex OS GPG Signing Infrastructure Status"
    echo "=========================================================="
    echo "GNUPG Home:       ${GPG_HOME}"
    echo "Public Key File:  ${TARGET_PUBKEY_FILE}"
    echo "System Key File:  ${SYSTEM_PUBKEY_DIR}/${PUBKEY_NAME}"
    echo ""

    local kid
    kid="$(get_key_id)"
    if [ -z "$kid" ]; then
        echo "Status: NO SIGNING KEY FOUND."
        echo "Run './scripts/setup-gpg.sh --init-key' to generate a release keypair."
    else
        echo "Status: KEY ACTIVE"
        echo "Key ID:           ${kid}"
        echo "Fingerprint:      $(get_key_fingerprint)"
        echo ""
        echo "Key Details:"
        run_gpg --list-secret-keys
    fi
    echo "=========================================================="
}

# CLI Argument Router
if [ $# -eq 0 ]; then
    show_help
fi

while [[ $# -gt 0 ]]; do
    case "$1" in
        --init-key)
            init_key
            shift
            ;;
        --export-pubkey)
            export_pubkey
            shift
            ;;
        --sign-rpms)
            if [ -z "${2:-}" ]; then
                echo "Error: --sign-rpms requires a path." >&2
                exit 1
            fi
            sign_rpms "$2"
            shift 2
            ;;
        --sign-repo)
            if [ -z "${2:-}" ]; then
                echo "Error: --sign-repo requires a repository directory." >&2
                exit 1
            fi
            sign_repo "$2"
            shift 2
            ;;
        --sign-iso)
            if [ -z "${2:-}" ]; then
                echo "Error: --sign-iso requires an ISO file path." >&2
                exit 1
            fi
            sign_iso "$2"
            shift 2
            ;;
        --verify)
            if [ -z "${2:-}" ]; then
                echo "Error: --verify requires a file path." >&2
                exit 1
            fi
            verify_target "$2"
            shift 2
            ;;
        --status)
            show_status
            shift
            ;;
        --gnupghome)
            GPG_HOME="$2"
            shift 2
            ;;
        -h|--help)
            show_help
            ;;
        *)
            echo "Unknown option: $1" >&2
            show_help
            ;;
    esac
done
