#!/bin/bash
# ==============================================================================
# Apex Control Center - Automated Self-Updater
# Checks for and installs latest upstream scripts from vader431/Shell-Scripts
# Supports both Git (SSH/HTTPS for private repos) and GitHub API fallbacks.
# ==============================================================================
set -e

REPO_SSH="git@github.com:vader431/Shell-Scripts.git"
REPO_HTTPS="https://github.com/vader431/Shell-Scripts.git"
REPO_API="https://api.github.com/repos/vader431/Shell-Scripts/commits/main"
REPO_ARCHIVE="https://github.com/vader431/Shell-Scripts/archive/refs/heads/main.tar.gz"

LIBEXEC_DIR="/usr/libexec/apex-admin"
STATE_FILE="${LIBEXEC_DIR}/.commit"
VERSION_FILE="${LIBEXEC_DIR}/.version"

CHECK_ONLY=0
ASSUME_YES=0

# Parse arguments
while [ $# -gt 0 ]; do
    case "$1" in
        --check) CHECK_ONLY=1; shift ;;
        -y|--yes) ASSUME_YES=1; shift ;;
        -h|--help)
            echo "Usage: apex-admin --self-update [options]"
            echo "Options:"
            echo "  --check    Check for updates without downloading"
            echo "  -y, --yes  Automatically proceed with update without prompting"
            exit 0
            ;;
        *) shift ;;
    esac
done

# Ensure root privileges when actually applying updates
if [ "$CHECK_ONLY" -eq 0 ] && [ "${EUID:-$(id -u)}" -ne 0 ]; then
    if command -v sudo >/dev/null 2>&1; then
        exec sudo "$0" "$@"
    elif command -v pkexec >/dev/null 2>&1; then
        exec pkexec "$0" "$@"
    else
        echo "[!] Error: Self-update requires root privileges. Please run with sudo." >&2
        exit 1
    fi
fi

echo "=================================================================="
echo "          Apex Control Center: Self-Update Subsystem              "
echo "=================================================================="

# Read local commit SHA
LOCAL_SHA="unknown"
if [ -f "$STATE_FILE" ]; then
    LOCAL_SHA=$(cat "$STATE_FILE" | tr -d '\r\n')
fi
SHORT_LOCAL="${LOCAL_SHA:0:7}"

echo "[*] Checking for latest upstream scripts..."

REMOTE_SHA=""
UPDATE_METHOD=""

# 1. Primary Engine: Git (Supports SSH and private repositories)
if command -v git >/dev/null 2>&1; then
    # Try SSH first (for authorized machines with key)
    REMOTE_SHA=$(git ls-remote "$REPO_SSH" HEAD 2>/dev/null | awk '{print $1}')
    if [ -n "$REMOTE_SHA" ]; then
        UPDATE_METHOD="git-ssh"
    else
        # Try HTTPS
        REMOTE_SHA=$(git ls-remote "$REPO_HTTPS" HEAD 2>/dev/null | awk '{print $1}')
        if [ -n "$REMOTE_SHA" ]; then
            UPDATE_METHOD="git-https"
        fi
    fi
fi

# 2. Fallback Engine: GitHub API (if token provided or repo public)
if [ -z "$REMOTE_SHA" ]; then
    AUTH_HEADER=""
    if [ -n "${GITHUB_TOKEN:-}" ]; then
        AUTH_HEADER="Authorization: token ${GITHUB_TOKEN}"
    elif command -v gh >/dev/null 2>&1 && gh auth token >/dev/null 2>&1; then
        AUTH_HEADER="Authorization: token $(gh auth token)"
    fi

    if command -v curl >/dev/null 2>&1; then
        if [ -n "$AUTH_HEADER" ]; then
            REMOTE_SHA=$(curl -fsSL -H "$AUTH_HEADER" -H "Accept: application/vnd.github.v3+json" -H "User-Agent: ApexAdmin-Updater" "${REPO_API}" 2>/dev/null | grep -m 1 '"sha":' | awk -F '"' '{print $4}' || true)
        else
            REMOTE_SHA=$(curl -fsSL -H "Accept: application/vnd.github.v3+json" -H "User-Agent: ApexAdmin-Updater" "${REPO_API}" 2>/dev/null | grep -m 1 '"sha":' | awk -F '"' '{print $4}' || true)
        fi
        if [ -n "$REMOTE_SHA" ]; then UPDATE_METHOD="api-curl"; fi
    fi
fi

if [ -z "$REMOTE_SHA" ]; then
    echo "[!] Notice: Unable to query upstream repository."
    echo "[*] Ensure SSH key or network connectivity is available for vader431/Shell-Scripts."
    exit 1
fi

SHORT_REMOTE="${REMOTE_SHA:0:7}"

if [ "$LOCAL_SHA" = "$REMOTE_SHA" ]; then
    echo "[OK] Apex Control Center is already up to date!"
    echo "     Current Commit: ${SHORT_LOCAL}"
    echo "=================================================================="
    if [ -x "/usr/libexec/itc-desktop/Self-Update.sh" ]; then
        ITC_ARGS=()
        [ "$CHECK_ONLY" -eq 1 ] && ITC_ARGS+=("--check")
        [ "$ASSUME_YES" -eq 1 ] && ITC_ARGS+=("-y")
        /usr/libexec/itc-desktop/Self-Update.sh "${ITC_ARGS[@]}" || true
    fi
    exit 0
fi

echo "[*] Update available!"
echo "     Installed: ${SHORT_LOCAL}"
echo "     Available: ${SHORT_REMOTE} (via ${UPDATE_METHOD})"

if [ "$CHECK_ONLY" -eq 1 ]; then
    if [ -x "/usr/libexec/itc-desktop/Self-Update.sh" ]; then
        /usr/libexec/itc-desktop/Self-Update.sh --check || true
    fi
    exit 0
fi

# Prompt confirmation unless -y specified
if [ "$ASSUME_YES" -eq 0 ]; then
    read -r -p "Do you want to download and install the latest updates? [Y/n] " response
    case "$response" in
        [nN][oO]|[nN])
            echo "[*] Update cancelled by user."
            exit 0
            ;;
        *)
            ;;
    esac
fi

TMP_DIR=$(mktemp -d /tmp/apex-admin-update-XXXXXX)
cleanup() {
    rm -rf "${TMP_DIR}"
}
trap cleanup EXIT INT TERM

echo "[*] Fetching update package..."
if [ "$UPDATE_METHOD" = "git-ssh" ]; then
    git clone --depth 1 "$REPO_SSH" "${TMP_DIR}/repo" 2>/dev/null
    SRC_DIR="${TMP_DIR}/repo"
elif [ "$UPDATE_METHOD" = "git-https" ]; then
    git clone --depth 1 "$REPO_HTTPS" "${TMP_DIR}/repo" 2>/dev/null
    SRC_DIR="${TMP_DIR}/repo"
else
    # Tarball download fallback
    curl -fsSL -L -o "${TMP_DIR}/main.tar.gz" "${REPO_ARCHIVE}"
    tar -xzf "${TMP_DIR}/main.tar.gz" -C "${TMP_DIR}"
    SRC_DIR=$(find "${TMP_DIR}" -mindepth 1 -maxdepth 1 -type d | head -n 1)
fi

if [ ! -d "${SRC_DIR}" ]; then
    echo "[!] Error: Failed to retrieve source files." >&2
    exit 1
fi

# Target installation path
TARGET_DIR="${LIBEXEC_DIR}"
if [ ! -d "${TARGET_DIR}" ]; then
    mkdir -p "${TARGET_DIR}"
fi

echo "[*] Installing updated administrative scripts to ${TARGET_DIR}..."
UPDATED_COUNT=0
for script in "${SRC_DIR}"/*.sh; do
    if [ -f "$script" ]; then
        sname="$(basename "$script")"
        tr -d '\r' < "$script" > "${TARGET_DIR}/${sname}"
        chmod 0755 "${TARGET_DIR}/${sname}"
        UPDATED_COUNT=$((UPDATED_COUNT + 1))
        echo "  -> Updated: ${sname}"
    fi
done

# Save updated state
echo "${REMOTE_SHA}" > "${STATE_FILE}"
date -u +"%Y-%m-%d %H:%M:%S UTC" > "${VERSION_FILE}"

echo "=================================================================="
echo " [SUCCESS] Apex Control Center successfully updated!"
echo "     Scripts Updated: ${UPDATED_COUNT}"
echo "     Active Commit:   ${SHORT_REMOTE}"
echo "     Target Path:     ${TARGET_DIR}"
echo "=================================================================="

if [ -x "/usr/libexec/itc-desktop/Self-Update.sh" ]; then
    ITC_ARGS=()
    [ "$ASSUME_YES" -eq 1 ] && ITC_ARGS+=("-y")
    /usr/libexec/itc-desktop/Self-Update.sh "${ITC_ARGS[@]}" || true
fi
