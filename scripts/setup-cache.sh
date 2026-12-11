#!/usr/bin/env bash
# ==============================================================================
# Apex OS: Multi-Distribution Package Cache & Build Accelerator
# Path: scripts/setup-cache.sh
# Manages persistent DNF, APT, Pacman, and Mock package caches to accelerate
# repeated ISO builds across livemedia-creator, live-build, and mkarchiso.
# ==============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
WORKSPACE_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"

CACHE_ROOT="${APEX_CACHE_DIR:-/var/cache/apex-build}"
DNF_CACHE="${CACHE_ROOT}/dnf"
APT_CACHE="${CACHE_ROOT}/apt"
PACMAN_CACHE="${CACHE_ROOT}/pacman"
MOCK_CACHE="${CACHE_ROOT}/mock"

show_help() {
    cat << EOF
Apex OS Package Cache Manager
Usage: sudo ./scripts/setup-cache.sh [COMMAND] [OPTIONS]

Commands:
  --init             Initialize persistent cache directories with shared permissions
  --status           Display cache sizes, package counts, and disk utilization
  --configure-dnf    Enable keepcache=1 in system/builder DNF configuration
  --prune <target>   Prune specific cache: [dnf|apt|pacman|mock|all]
  --clean            Clear all cached packages in CACHE_ROOT to reclaim disk space
  --proxy-guide      Display Squid / apt-cacher-ng network proxy recipes
  -h, --help         Show this help message

Options:
  --cache-dir <dir>  Override root cache directory (default: /var/cache/apex-build)
EOF
    exit 0
}

run_privileged() {
    if [ "${EUID}" -eq 0 ] || [ -w "${CACHE_ROOT}" ] || [ -w "$(dirname "${CACHE_ROOT}")" ]; then
        "$@"
    elif command -v sudo >/dev/null 2>&1; then
        sudo "$@"
    else
        "$@"
    fi
}

ensure_cache_dirs() {
    echo "=== Initializing Apex OS Package Caches ==="
    echo "Cache Root: ${CACHE_ROOT}"

    run_privileged mkdir -p "${DNF_CACHE}" "${APT_CACHE}/archives/partial" "${PACMAN_CACHE}" "${MOCK_CACHE}"
    # Set sticky bit and group permissions for container and unprivileged runner access
    run_privileged chmod -R 1777 "${CACHE_ROOT}"
    echo "Initialized:"
    echo "  - DNF (Fedora 44 / EL9):    ${DNF_CACHE}"
    echo "  - APT (Debian 13 / Ubuntu): ${APT_CACHE}"
    echo "  - Pacman (Apex Velocity):   ${PACMAN_CACHE}"
    echo "  - Mock (Chroot Builds):     ${MOCK_CACHE}"
    echo "All cache directories configured with shared read/write permissions."
}

show_status() {
    echo "=========================================================="
    echo " Apex OS Package Cache Status"
    echo "=========================================================="
    echo "Cache Root: ${CACHE_ROOT}"
    echo ""

    if [ ! -d "${CACHE_ROOT}" ]; then
        echo "Status: Cache not initialized. Run '--init' to create."
        echo "=========================================================="
        return 0
    fi

    # Disk usage summary
    local total_size
    total_size=$(du -sh "${CACHE_ROOT}" 2>/dev/null | awk '{print $1}')
    echo "Total Cache Utilization: ${total_size}"
    echo ""

    # DNF Cache details
    if [ -d "${DNF_CACHE}" ]; then
        local dnf_size dnf_count
        dnf_size=$(du -sh "${DNF_CACHE}" 2>/dev/null | awk '{print $1}')
        dnf_count=$(find "${DNF_CACHE}" -type f -name "*.rpm" 2>/dev/null | wc -l)
        echo "  [DNF / RPM]   Size: ${dnf_size} | Cached Packages: ${dnf_count} RPMs"
    fi

    # APT Cache details
    if [ -d "${APT_CACHE}" ]; then
        local apt_size apt_count
        apt_size=$(du -sh "${APT_CACHE}" 2>/dev/null | awk '{print $1}')
        apt_count=$(find "${APT_CACHE}" -type f -name "*.deb" 2>/dev/null | wc -l)
        echo "  [APT / DEB]   Size: ${apt_size} | Cached Packages: ${apt_count} DEBs"
    fi

    # Pacman Cache details
    if [ -d "${PACMAN_CACHE}" ]; then
        local pac_size pac_count
        pac_size=$(du -sh "${PACMAN_CACHE}" 2>/dev/null | awk '{print $1}')
        pac_count=$(find "${PACMAN_CACHE}" -type f -name "*.pkg.tar.*" 2>/dev/null | wc -l)
        echo "  [Pacman / PKG] Size: ${pac_size} | Cached Packages: ${pac_count} PKGs"
    fi

    # Mock Cache details
    if [ -d "${MOCK_CACHE}" ]; then
        local mock_size
        mock_size=$(du -sh "${MOCK_CACHE}" 2>/dev/null | awk '{print $1}')
        echo "  [Mock Root]   Size: ${mock_size}"
    fi

    echo "=========================================================="
}

configure_dnf() {
    echo "=== Configuring DNF Package Caching ==="
    local dnf_conf="/etc/dnf/dnf.conf"
    if [ -w "${dnf_conf}" ] || (command -v sudo >/dev/null 2>&1 && sudo -n true 2>/dev/null); then
        echo "Configuring keepcache=1 in ${dnf_conf}..."
        if grep -q "^keepcache=" "${dnf_conf}" 2>/dev/null; then
            sudo sed -i 's/^keepcache=.*/keepcache=1/' "${dnf_conf}"
        else
            echo "keepcache=1" | sudo tee -a "${dnf_conf}" >/dev/null
        fi
        echo "DNF keepcache=1 successfully enabled on host."
    else
        echo "Notice: Cannot modify ${dnf_conf} directly. Add the following to your /etc/dnf/dnf.conf:"
        echo ""
        echo "[main]"
        echo "keepcache=1"
        echo "cachedir=${DNF_CACHE}"
        echo ""
    fi
}

prune_target() {
    local target="${1:-}"
    case "${target}" in
        dnf)
            echo "=== Pruning DNF Package Cache (${DNF_CACHE}) ==="
            if [ -d "${DNF_CACHE}" ]; then
                run_privileged find "${DNF_CACHE}" -mindepth 1 -maxdepth 1 -exec rm -rf -- {} +
                run_privileged mkdir -p "${DNF_CACHE}"
                run_privileged chmod 1777 "${DNF_CACHE}"
                echo "DNF cache pruned successfully."
            else
                echo "Notice: DNF cache directory ${DNF_CACHE} does not exist."
            fi
            ;;
        apt)
            echo "=== Pruning APT Package Cache (${APT_CACHE}) ==="
            if [ -d "${APT_CACHE}" ]; then
                run_privileged find "${APT_CACHE}" -mindepth 1 -maxdepth 1 -exec rm -rf -- {} +
                run_privileged mkdir -p "${APT_CACHE}/archives/partial"
                run_privileged chmod -R 1777 "${APT_CACHE}"
                echo "APT cache pruned successfully."
            else
                echo "Notice: APT cache directory ${APT_CACHE} does not exist."
            fi
            ;;
        pacman)
            echo "=== Pruning Pacman Package Cache (${PACMAN_CACHE}) ==="
            if [ -d "${PACMAN_CACHE}" ]; then
                run_privileged find "${PACMAN_CACHE}" -mindepth 1 -maxdepth 1 -exec rm -rf -- {} +
                run_privileged mkdir -p "${PACMAN_CACHE}"
                run_privileged chmod 1777 "${PACMAN_CACHE}"
                echo "Pacman cache pruned successfully."
            else
                echo "Notice: Pacman cache directory ${PACMAN_CACHE} does not exist."
            fi
            ;;
        mock)
            echo "=== Pruning Mock Chroot Cache (${MOCK_CACHE}) ==="
            if [ -d "${MOCK_CACHE}" ]; then
                run_privileged find "${MOCK_CACHE}" -mindepth 1 -maxdepth 1 -exec rm -rf -- {} +
                run_privileged mkdir -p "${MOCK_CACHE}"
                run_privileged chmod 1777 "${MOCK_CACHE}"
                echo "Mock cache pruned successfully."
            else
                echo "Notice: Mock cache directory ${MOCK_CACHE} does not exist."
            fi
            ;;
        all)
            clean_cache
            ;;
        *)
            echo "Error: Unknown prune target '${target}'. Expected: dnf, apt, pacman, mock, or all." >&2
            exit 1
            ;;
    esac
}

clean_cache() {
    echo "=== Cleaning All Apex OS Package Caches (${CACHE_ROOT}) ==="
    if [ -d "${CACHE_ROOT}" ]; then
        echo "Removing cached packages from ${CACHE_ROOT}..."
        run_privileged find "${CACHE_ROOT}" -mindepth 1 -maxdepth 1 -exec rm -rf -- {} +
        ensure_cache_dirs
        echo "Cache cleaned successfully."
    else
        echo "Notice: Cache root ${CACHE_ROOT} does not exist."
    fi
}

proxy_guide() {
    cat << 'EOF'
==================================================================
 Apex OS Local Network Caching Proxy Guide (Squid / apt-cacher)
==================================================================

1. Quick Local Squid Proxy (Docker / Podman):
   podman run -d --name apex-squid \
     -p 3128:3128 \
     -v /var/cache/apex-build/squid:/var/spool/squid \
     docker.io/ubuntu/squid:latest

2. Kickstart Proxy Integration (inject into kickstarts):
   url --metalink=... --proxy=http://127.0.0.1:3128/

3. Live-Build (Debian / Ubuntu) Proxy:
   lb config --apt-http-proxy "http://127.0.0.1:3128/"

4. Pacman (Arch Linux) Proxy:
   Export in /etc/profile or environment:
   export HTTP_PROXY="http://127.0.0.1:3128/"
==================================================================
EOF
}

# CLI Argument Router
if [ $# -eq 0 ]; then
    show_status
    exit 0
fi

declare -a ACTIONS=()

while [[ $# -gt 0 ]]; do
    case "$1" in
        --init)
            ACTIONS+=("init")
            shift
            ;;
        --status)
            ACTIONS+=("status")
            shift
            ;;
        --configure-dnf)
            ACTIONS+=("configure-dnf")
            shift
            ;;
        --prune)
            if [ $# -lt 2 ] || [ -z "${2:-}" ] || [[ "$2" == -* ]]; then
                echo "Error: --prune requires a target: [dnf|apt|pacman|mock|all]" >&2
                exit 1
            fi
            ACTIONS+=("prune:$2")
            shift 2
            ;;
        --clean)
            ACTIONS+=("clean")
            shift
            ;;
        --proxy-guide)
            ACTIONS+=("proxy-guide")
            shift
            ;;
        --cache-dir)
            if [ $# -lt 2 ] || [ -z "${2:-}" ] || [[ "$2" == -* ]]; then
                echo "Error: --cache-dir requires a valid directory path." >&2
                exit 1
            fi
            if [ "$2" = "/" ]; then
                echo "Error: Refusing to use '/' as CACHE_ROOT." >&2
                exit 1
            fi
            CACHE_ROOT="${2%/}"
            DNF_CACHE="${CACHE_ROOT}/dnf"
            APT_CACHE="${CACHE_ROOT}/apt"
            PACMAN_CACHE="${CACHE_ROOT}/pacman"
            MOCK_CACHE="${CACHE_ROOT}/mock"
            shift 2
            ;;
        -h|--help)
            show_help
            ;;
        *)
            echo "Error: Unknown option '$1'" >&2
            echo "Run '$0 --help' for usage." >&2
            exit 1
            ;;
    esac
done

if [ ${#ACTIONS[@]} -eq 0 ]; then
    show_status
    exit 0
fi

for action in "${ACTIONS[@]}"; do
    case "${action}" in
        init)
            ensure_cache_dirs
            ;;
        status)
            show_status
            ;;
        configure-dnf)
            configure_dnf
            ;;
        prune:*)
            prune_target "${action#prune:}"
            ;;
        clean)
            clean_cache
            ;;
        proxy-guide)
            proxy_guide
            ;;
    esac
done

