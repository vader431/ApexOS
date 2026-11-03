#!/bin/bash
# ==============================================================================
# ITC Desktop - Automated Self-Updater
# Checks for and installs latest upstream source from vader431/ITC-Desktop
# Supports both Git (SSH/HTTPS for private repos) and GitHub API fallbacks.
# ==============================================================================
set -e

REPO_SSH="git@github.com:vader431/ITC-Desktop.git"
REPO_HTTPS="https://github.com/vader431/ITC-Desktop.git"
REPO_API="https://api.github.com/repos/vader431/ITC-Desktop/commits/main"
REPO_ARCHIVE="https://github.com/vader431/ITC-Desktop/archive/refs/heads/main.tar.gz"

SHARE_DIR="/usr/share/itc-desktop"
LIBEXEC_DIR="/usr/libexec/itc-desktop"
STATE_FILE="${SHARE_DIR}/.commit"
VERSION_FILE="${SHARE_DIR}/.version"

CHECK_ONLY=0
ASSUME_YES=0
REBUILD_NATIVE=0

while [ $# -gt 0 ]; do
    case "$1" in
        --check) CHECK_ONLY=1; shift ;;
        -y|--yes) ASSUME_YES=1; shift ;;
        --rebuild) REBUILD_NATIVE=1; shift ;;
        -h|--help)
            echo "Usage: itc-desktop --self-update [options]"
            echo "Options:"
            echo "  --check    Check for updates without downloading"
            echo "  -y, --yes  Automatically proceed with update without prompting"
            echo "  --rebuild  Recompile native Rust/Tauri binary after updating"
            exit 0
            ;;
        *) shift ;;
    esac
done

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
echo "               ITC Desktop: Self-Update Subsystem                 "
echo "=================================================================="

LOCAL_SHA="unknown"
if [ -f "$STATE_FILE" ]; then
    LOCAL_SHA=$(cat "$STATE_FILE" | tr -d '\r\n')
fi
SHORT_LOCAL="${LOCAL_SHA:0:7}"

echo "[*] Checking for latest upstream commits (vader431/ITC-Desktop)..."

REMOTE_SHA=""
UPDATE_METHOD=""

# 1. Primary Engine: Git (Supports SSH and private repositories)
if command -v git >/dev/null 2>&1; then
    REMOTE_SHA=$(git ls-remote "$REPO_SSH" HEAD 2>/dev/null | awk '{print $1}')
    if [ -n "$REMOTE_SHA" ]; then
        UPDATE_METHOD="git-ssh"
    else
        REMOTE_SHA=$(git ls-remote "$REPO_HTTPS" HEAD 2>/dev/null | awk '{print $1}')
        if [ -n "$REMOTE_SHA" ]; then
            UPDATE_METHOD="git-https"
        fi
    fi
fi

# 2. Fallback Engine: GitHub API
if [ -z "$REMOTE_SHA" ]; then
    AUTH_HEADER=""
    if [ -n "${GITHUB_TOKEN:-}" ]; then
        AUTH_HEADER="Authorization: token ${GITHUB_TOKEN}"
    elif command -v gh >/dev/null 2>&1 && gh auth token >/dev/null 2>&1; then
        AUTH_HEADER="Authorization: token $(gh auth token)"
    fi

    if command -v curl >/dev/null 2>&1; then
        if [ -n "$AUTH_HEADER" ]; then
            REMOTE_SHA=$(curl -fsSL -H "$AUTH_HEADER" -H "Accept: application/vnd.github.v3+json" -H "User-Agent: ITCDesktop-Updater" "${REPO_API}" 2>/dev/null | grep -m 1 '"sha":' | awk -F '"' '{print $4}' || true)
        else
            REMOTE_SHA=$(curl -fsSL -H "Accept: application/vnd.github.v3+json" -H "User-Agent: ITCDesktop-Updater" "${REPO_API}" 2>/dev/null | grep -m 1 '"sha":' | awk -F '"' '{print $4}' || true)
        fi
        if [ -n "$REMOTE_SHA" ]; then UPDATE_METHOD="api-curl"; fi
    fi
fi

if [ -z "$REMOTE_SHA" ]; then
    echo "[!] Notice: Unable to query upstream repository."
    echo "[*] Ensure SSH key or network connectivity is available for vader431/ITC-Desktop."
    exit 1
fi

SHORT_REMOTE="${REMOTE_SHA:0:7}"

if [ "$LOCAL_SHA" = "$REMOTE_SHA" ]; then
    echo "[OK] ITC Desktop is already up to date!"
    echo "     Current Commit: ${SHORT_LOCAL}"
    echo "=================================================================="
    exit 0
fi

echo "[*] Update available!"
echo "     Installed: ${SHORT_LOCAL}"
echo "     Available: ${SHORT_REMOTE} (via ${UPDATE_METHOD})"

if [ "$CHECK_ONLY" -eq 1 ]; then
    exit 0
fi

if [ "$ASSUME_YES" -eq 0 ]; then
    read -r -p "Do you want to download and install the latest ITC Desktop update? [Y/n] " response
    case "$response" in
        [nN][oO]|[nN])
            echo "[*] Update cancelled by user."
            exit 0
            ;;
        *)
            ;;
    esac
fi

TMP_DIR=$(mktemp -d /tmp/itc-desktop-update-XXXXXX)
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
    curl -fsSL -L -o "${TMP_DIR}/main.tar.gz" "${REPO_ARCHIVE}"
    tar -xzf "${TMP_DIR}/main.tar.gz" -C "${TMP_DIR}"
    SRC_DIR=$(find "${TMP_DIR}" -mindepth 1 -maxdepth 1 -type d | head -n 1)
fi

if [ ! -d "${SRC_DIR}" ]; then
    echo "[!] Error: Failed to retrieve source files." >&2
    exit 1
fi

mkdir -p "${SHARE_DIR}"
echo "[*] Syncing updated application files to ${SHARE_DIR}..."
cp -rf "${SRC_DIR}/src" "${SRC_DIR}/src-tauri" "${SHARE_DIR}/" 2>/dev/null || true
for f in package.json tsconfig.json vite.config.ts README.md; do
    if [ -f "${SRC_DIR}/${f}" ]; then
        cp -f "${SRC_DIR}/${f}" "${SHARE_DIR}/${f}"
    fi
done

echo "${REMOTE_SHA}" > "${STATE_FILE}"
date -u +"%Y-%m-%d %H:%M:%S UTC" > "${VERSION_FILE}"

if [ "$REBUILD_NATIVE" -eq 1 ] || [ -x "${LIBEXEC_DIR}/itc-desktop-bin" ]; then
    if command -v cargo >/dev/null 2>&1; then
        echo "[*] Rebuilding native Tauri v2 binary..."
        /usr/bin/itc-desktop --build-native || echo "[!] Warning: Native rebuild skipped or failed."
    fi
fi

echo "=================================================================="
echo " [SUCCESS] ITC Desktop successfully updated!"
echo "     Active Commit: ${SHORT_REMOTE}"
echo "     Target Path:   ${SHARE_DIR}"
echo "=================================================================="

