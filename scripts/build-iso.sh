#!/usr/bin/env bash
# Apex OS Unified ISO Build Runner (Fedora & Enterprise Linux Targets)
# Path: scripts/build-iso.sh
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"
OUT_DIR="${REPO_ROOT}/out"

DISTRO="fedora"
SPIN="workstation"
RELEASE=""

show_help() {
    echo "Apex OS Universal Image Builder"
    echo "Usage: sudo ./scripts/build-iso.sh [OPTIONS]"
    echo ""
    echo "Options:"
    echo "  --distro  [fedora|rocky|alma]      Upstream distribution baseline (default: fedora)"
    echo "  --spin    [workstation|kde|xfce|server|ai] Target edition/spin (default: workstation)"
    echo "  --release [44|9]                   Release version (default: auto: 44 for fedora, 9 for rocky/alma)"
    echo "  --outdir  <dir>                    ISO output directory (default: ./out)"
    echo "  -h, --help                         Show this help message"
    echo ""
    echo "Examples:"
    echo "  sudo ./scripts/build-iso.sh --distro fedora --spin workstation"
    echo "  sudo ./scripts/build-iso.sh --distro fedora --spin ai"
    echo "  sudo ./scripts/build-iso.sh --distro fedora --spin kde"
    echo "  sudo ./scripts/build-iso.sh --distro rocky  --spin server"
    exit 0
}

# Parse Command-Line Options
while [[ $# -gt 0 ]]; do
    case "$1" in
        --distro)
            DISTRO="$2"
            shift 2
            ;;
        --spin)
            SPIN="$2"
            shift 2
            ;;
        --release)
            RELEASE="$2"
            shift 2
            ;;
        --outdir)
            OUT_DIR="$2"
            shift 2
            ;;
        -h|--help)
            show_help
            ;;
        *)
            echo "Unknown option: $1"
            show_help
            ;;
    esac
done

# Auto-detect default release if not specified
if [ -z "$RELEASE" ]; then
    case "$DISTRO" in
        fedora) RELEASE="44" ;;
        rocky|alma) RELEASE="9" ;;
        *) echo "Error: Unknown distro '$DISTRO'"; exit 1 ;;
    esac
fi

# Pre-flight Check 1: Root Privileges
if [ "${EUID}" -ne 0 ]; then
    echo "Error: livemedia-creator requires root privileges. Please run with sudo." >&2
    exit 1
fi

# Pre-flight Check 2: livemedia-creator installed
if ! command -v livemedia-creator &>/dev/null; then
    echo "Error: 'livemedia-creator' not found. Please install lorax (lorax-lmc-novirt)." >&2
    exit 1
fi

# Pre-flight Check 3: Available Loop Devices
LOOP_DEV=$(losetup -f 2>/dev/null || true)
if [ -z "$LOOP_DEV" ]; then
    echo "Error: No free loop devices available. Free devices with 'losetup -D' or increase pool." >&2
    exit 1
fi
echo "[Check] Loop device available: ${LOOP_DEV}"

# Pre-flight Check 4: Disk Space (>25GB free in /var/tmp)
AVAIL_KB=$(df --output=avail /var/tmp | tail -n 1)
AVAIL_GB=$(( AVAIL_KB / 1024 / 1024 ))
if [ "$AVAIL_GB" -lt 20 ]; then
    echo "Warning: Less than 20GB free in /var/tmp (${AVAIL_GB}GB detected). ISO creation may exhaust space." >&2
fi
echo "[Check] /var/tmp free space: ${AVAIL_GB} GB"

# Pre-flight Check 5: Permissive SELinux for --no-virt
if command -v getenforce &>/dev/null; then
    if [ "$(getenforce)" = "Enforcing" ]; then
        echo "[Notice] Temporarily setting SELinux to Permissive for --no-virt livemedia-creator execution..."
        setenforce 0 || true
    fi
fi

# Map Distro & Spin to Product Name, VolID and Kickstart
case "$DISTRO" in
    fedora)
        EDITION="Apex Edge"
        case "$SPIN" in
            workstation)
                KS_FILE="${REPO_ROOT}/kickstarts/apex-edge-44-workstation.ks"
                VOLID="APEX-EDGE-44-WS"
                PROJECT="Apex Edge Workstation"
                ;;
            kde)
                KS_FILE="${REPO_ROOT}/kickstarts/apex-edge-44-kde.ks"
                VOLID="APEX-EDGE-44-KDE"
                PROJECT="Apex Edge KDE"
                ;;
            xfce)
                KS_FILE="${REPO_ROOT}/kickstarts/apex-edge-44-xfce.ks"
                VOLID="APEX-EDGE-44-XFCE"
                PROJECT="Apex Edge XFCE"
                ;;
            server)
                KS_FILE="${REPO_ROOT}/kickstarts/apex-edge-44-server.ks"
                VOLID="APEX-EDGE-44-SRV"
                PROJECT="Apex Edge Server"
                ;;
            ai)
                KS_FILE="${REPO_ROOT}/kickstarts/apex-edge-44-ai-workstation.ks"
                VOLID="APEX-EDGE-44-AI"
                PROJECT="Apex Edge AI Studio"
                ;;
            *)
                echo "Error: Unsupported Fedora spin '$SPIN'"; exit 1 ;;
        esac
        ;;
    rocky)
        EDITION="Apex Iron"
        case "$SPIN" in
            workstation)
                KS_FILE="${REPO_ROOT}/kickstarts/apex-iron-9-workstation.ks"
                VOLID="APEX-IRON-9-WS"
                PROJECT="Apex Iron Workstation"
                ;;
            server)
                KS_FILE="${REPO_ROOT}/kickstarts/apex-iron-9-server.ks"
                VOLID="APEX-IRON-9-SRV"
                PROJECT="Apex Iron Server"
                ;;
            *)
                echo "Error: Unsupported Rocky spin '$SPIN'"; exit 1 ;;
        esac
        ;;
    alma)
        EDITION="Apex Core"
        case "$SPIN" in
            workstation)
                KS_FILE="${REPO_ROOT}/kickstarts/apex-core-9-workstation.ks"
                VOLID="APEX-CORE-9-WS"
                PROJECT="Apex Core Workstation"
                ;;
            server)
                KS_FILE="${REPO_ROOT}/kickstarts/apex-core-9-server.ks"
                VOLID="APEX-CORE-9-SRV"
                PROJECT="Apex Core Server"
                ;;
            *)
                echo "Error: Unsupported Alma spin '$SPIN'"; exit 1 ;;
        esac
        ;;
esac

if [ ! -f "$KS_FILE" ]; then
    echo "Error: Kickstart profile not found at '$KS_FILE'" >&2
    exit 1
fi

DATE_STR="$(date +'%Y.%m.%d')"
ISO_NAME="Apex-${DISTRO^}-${SPIN^}-Live-${RELEASE}-${DATE_STR}_x86_64.iso"
mkdir -p "${OUT_DIR}"

echo "=========================================================="
echo " Starting Build: ${PROJECT} (${RELEASE})"
echo " Kickstart:      ${KS_FILE}"
echo " Volume ID:      ${VOLID}"
echo " ISO Name:       ${ISO_NAME}"
echo " Result Dir:     ${OUT_DIR}"
echo "=========================================================="

livemedia-creator \
    --ks "${KS_FILE}" \
    --no-virt \
    --resultdir "${OUT_DIR}" \
    --project "${PROJECT}" \
    --make-iso \
    --volid "${VOLID}" \
    --iso-only \
    --iso-name "${ISO_NAME}" \
    --releasever "${RELEASE}" \
    --title "${PROJECT} ${RELEASE}"

# Compute Checksum
if [ -f "${OUT_DIR}/${ISO_NAME}" ]; then
    echo "Generating SHA-256 checksum..."
    cd "${OUT_DIR}"
    sha256sum "${ISO_NAME}" > "${ISO_NAME}.sha256"
    echo "Build Complete: ${OUT_DIR}/${ISO_NAME}"
    echo "Checksum File:  ${OUT_DIR}/${ISO_NAME}.sha256"
fi
