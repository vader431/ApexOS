#!/usr/bin/env bash
# Apex OS ISO Smoke-Testing Runner (QEMU / KVM)
# Path: scripts/test-iso.sh
set -euo pipefail

RAM="4G"
SMP="4"
MODE="gui"
BOOT_TYPE="uefi"
VGA="virtio"
ISO_PATH=""

show_help() {
    echo "Apex OS QEMU Smoke-Testing Utility"
    echo "Usage: ./scripts/test-iso.sh <path_to_iso> [OPTIONS]"
    echo ""
    echo "Options:"
    echo "  --serial, --nographic   Headless serial console mode (ideal for server testing)"
    echo "  --gui                   Standard graphical desktop window (default)"
    echo "  --uefi                  Boot with UEFI firmware (default)"
    echo "  --bios                  Boot with legacy BIOS"
    echo "  --ram <size>            Memory allocation (default: 4G)"
    echo "  --smp <cores>           vCPU core count (default: 4)"
    echo "  --vga <driver>          Graphics driver: virtio, std, qxl (default: virtio)"
    echo "  -h, --help              Show this help message"
    echo ""
    echo "Examples:"
    echo "  ./scripts/test-iso.sh out/Apex-Fedora-Workstation-Live-44-*_x86_64.iso"
    echo "  ./scripts/test-iso.sh out/Apex-Fedora-Server-Live-44-*_x86_64.iso --serial"
    exit 0
}

# Parse Arguments
while [[ $# -gt 0 ]]; do
    case "$1" in
        --serial|--nographic)
            MODE="serial"
            shift
            ;;
        --gui)
            MODE="gui"
            shift
            ;;
        --uefi)
            BOOT_TYPE="uefi"
            shift
            ;;
        --bios)
            BOOT_TYPE="bios"
            shift
            ;;
        --ram)
            RAM="$2"
            shift 2
            ;;
        --smp)
            SMP="$2"
            shift 2
            ;;
        --vga)
            VGA="$2"
            shift 2
            ;;
        -h|--help)
            show_help
            ;;
        -*)
            echo "Unknown option: $1"
            show_help
            ;;
        *)
            if [ -z "$ISO_PATH" ]; then
                ISO_PATH="$1"
                shift
            else
                echo "Unexpected argument: $1"
                show_help
            fi
            ;;
    esac
done

if [ -z "$ISO_PATH" ]; then
    echo "Error: No ISO image specified."
    show_help
fi

if [ ! -f "$ISO_PATH" ]; then
    echo "Error: File not found: '$ISO_PATH'" >&2
    exit 1
fi

if ! command -v qemu-system-x86_64 &>/dev/null; then
    echo "Error: qemu-system-x86_64 not found. Please install QEMU." >&2
    exit 1
fi

# Detect KVM Acceleration
KVM_FLAG=()
if [ -c /dev/kvm ] && [ -w /dev/kvm ]; then
    KVM_FLAG=("-enable-kvm")
    echo "[Info] KVM hardware acceleration enabled."
else
    echo "[Notice] KVM hardware acceleration unavailable. Booting in software emulation mode."
fi

# Detect OVMF Firmware for UEFI Boot
OVMF_PATH=""
if [ "$BOOT_TYPE" = "uefi" ]; then
    for candidate in \
        /usr/share/OVMF/OVMF_CODE.fd \
        /usr/share/OVMF/OVMF_CODE_4M.fd \
        /usr/share/edk2-ovmf/x64/OVMF_CODE.fd \
        /usr/share/edk2/ovmf/OVMF_CODE.fd \
        /usr/share/qemu/OVMF.fd; do
        if [ -f "$candidate" ]; then
            OVMF_PATH="$candidate"
            break
        fi
    done

    if [ -n "$OVMF_PATH" ]; then
        echo "[Info] UEFI Firmware detected: ${OVMF_PATH}"
    else
        echo "[Notice] No OVMF firmware found on host. Falling back to legacy BIOS boot."
        BOOT_TYPE="bios"
    fi
fi

# Assemble QEMU Command Line
QEMU_CMD=(
    qemu-system-x86_64
    "${KVM_FLAG[@]}"
    -m "${RAM}"
    -smp "${SMP}"
    -cdrom "${ISO_PATH}"
    -boot d
)

if [ "$BOOT_TYPE" = "uefi" ] && [ -n "$OVMF_PATH" ]; then
    QEMU_CMD+=(-bios "${OVMF_PATH}")
fi

if [ "$MODE" = "serial" ]; then
    echo "[Info] Launching QEMU in headless serial console mode..."
    echo "[Tip] Press 'Ctrl+A' then 'X' to exit QEMU."
    QEMU_CMD+=(-nographic -serial mon:stdio)
else
    echo "[Info] Launching QEMU in graphical window mode (${VGA})..."
    QEMU_CMD+=(-vga "${VGA}")
fi

echo "Running: ${QEMU_CMD[*]}"
exec "${QEMU_CMD[@]}"
