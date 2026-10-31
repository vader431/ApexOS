#!/bin/bash

# Ensure script is executed in Bash even if invoked with 'sh'
if [ -z "${BASH_VERSION:-}" ]; then
    exec bash "$0" "$@"
fi

# Define color variables for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m' # No color

# Function to print messages to the terminal
log() {
    echo -e "$1"
}

# Function to display the man page
show_man_page() {
    cat << "EOF"
.\" Manpage for Update-Linux-OS.sh
.TH UPDATE_LINUX_OS 1 "October 2026" "1.0" "User Commands"
.SH NAME
Update-Linux-OS.sh \- Automatically update system packages for various Linux distributions
.SH SYNOPSIS
.B Update-Linux-OS.sh
.RI [ options ]
.SH DESCRIPTION
This script automatically detects the Linux distribution and updates the system packages accordingly.
It supports Debian, Ubuntu, Fedora, RHEL, CentOS, AlmaLinux, and Arch Linux.
It also supports package cache clearing and simulated update checks.

.SH OPTIONS
--clean-cache     Clean package manager download caches and temporary index data
--check-only, -c  Simulate and check for available updates without applying changes
--dry-run         Alias for --check-only
--tui, -t         Launch interactive Terminal User Interface (dialog / whiptail)
--allow-non-root  Allow execution in unprivileged/container test environments
--help, -h        Display this manual page

.SH USAGE
Run with root privileges:
.B sudo ./Update-Linux-OS.sh [options]

.SH OUTPUT
The script provides colored output indicating the progress and results of the operations.

.SH AUTHOR
Written by Casey Norhman.
EOF
}

# Function to detect Linux distribution
detect_distro() {
    if [ -f /etc/os-release ]; then
        . /etc/os-release
        DISTRO=$ID
        VERSION_ID=$VERSION_ID
    else
        log "${RED}Unable to detect Linux distribution.${NC}"
        exit 1
    fi
    log "${GREEN}Detected Linux Distribution: $DISTRO $VERSION_ID${NC}"
}

# ===== Red Hat-based system functions =====

# Function to modify dnf.conf for optimizations
modify_dnf_conf() {
    log "${YELLOW}Modifying dnf.conf for optimization...${NC}"

    sed -i '/^fastestmirror=/c\fastestmirror=True' /etc/dnf/dnf.conf || echo "fastestmirror=True" | tee -a /etc/dnf/dnf.conf
    sed -i '/^max_parallel_downloads=/c\max_parallel_downloads=10' /etc/dnf/dnf.conf || echo "max_parallel_downloads=10" | tee -a /etc/dnf/dnf.conf
    sed -i '/^keepcache=/c\keepcache=True' /etc/dnf/dnf.conf || echo "keepcache=True" | tee -a /etc/dnf/dnf.conf
    sed -i '/^gpgcheck=/c\gpgcheck=True' /etc/dnf/dnf.conf || echo "gpgcheck=True" | tee -a /etc/dnf/dnf.conf
    sed -i '/^clean_requirements_on_remove=/c\clean_requirements_on_remove=True' /etc/dnf/dnf.conf || echo "clean_requirements_on_remove=True" | tee -a /etc/dnf/dnf.conf

    log "${GREEN}dnf.conf modifications completed.${NC}"
}

# Function to add necessary repositories for Red Hat-based systems
add_repositories_rhel() {
    if [[ "$DISTRO" != "fedora" ]]; then
        log "${YELLOW}Adding EPEL repository...${NC}"
        dnf install -y epel-release
    fi

    if [[ "$DISTRO" == "fedora" ]]; then
        log "${YELLOW}Adding RPM Fusion repositories for Fedora...${NC}"
        dnf install https://mirrors.rpmfusion.org/free/fedora/rpmfusion-free-release-$(rpm -E %fedora).noarch.rpm -y
        dnf install https://mirrors.rpmfusion.org/nonfree/fedora/rpmfusion-nonfree-release-$(rpm -E %fedora).noarch.rpm -y
    else
        log "${YELLOW}Adding RPM Fusion and ELRepo repositories...${NC}"
        dnf install https://mirrors.rpmfusion.org/free/el/rpmfusion-free-release-$(rpm -E %rhel).noarch.rpm -y
        dnf install https://mirrors.rpmfusion.org/nonfree/el/rpmfusion-nonfree-release-$(rpm -E %rhel).noarch.rpm -y
        dnf install https://www.elrepo.org/elrepo-release-$(rpm -E %rhel).el$(rpm -E %rhel).elrepo.noarch.rpm -y
    fi
}

# Function to enable PowerTools/CRB for CentOS/RHEL/AlmaLinux
enable_powertools_crb() {
    if [[ "$DISTRO" == "centos" || "$DISTRO" == "rhel" || "$DISTRO" == "almalinux" ]]; then
        if [[ "$VERSION_ID" =~ ^8 ]]; then
            log "${YELLOW}Enabling PowerTools for CentOS/RHEL 8...${NC}"
            dnf config-manager --set-enabled PowerTools
        elif [[ "$VERSION_ID" =~ ^9 ]]; then
            log "${YELLOW}Enabling CRB for CentOS/RHEL 9...${NC}"
            dnf config-manager --set-enabled crb
        else
            log "${YELLOW}Skipping PowerTools/CRB enabling.${NC}"
        fi
    fi
}

# Function to install kernel-ml from ELRepo (optional, not for Fedora)
install_kernel_ml() {
    if [[ "$DISTRO" != "fedora" ]]; then
        read -p "Do you want to install the latest mainline kernel (kernel-ml) from ELRepo? (y/n): " install_kernel
        if [[ "$install_kernel" == "y" || "$install_kernel" == "Y" ]]; then
            log "${YELLOW}Installing kernel-ml from ELRepo...${NC}"
            dnf --enablerepo=elrepo-kernel install kernel-ml -y
            log "${GREEN}kernel-ml installed successfully.${NC}"
        else
            log "${YELLOW}Skipped kernel-ml installation.${NC}"
        fi
    fi
}

# Function to update and clean Red Hat-based systems
update_system_rhel() {
    log "${YELLOW}Updating system packages...${NC}"
    dnf update -y
    log "${GREEN}System updated successfully.${NC}"

    log "${YELLOW}Running autoremove...${NC}"
    dnf autoremove -y
    log "${GREEN}Autoremove completed successfully.${NC}"
}

# Function to clean package cache for Red Hat-based systems
clean_cache_rhel() {
    log "${YELLOW}Cleaning DNF package caches and metadata...${NC}"
    dnf clean all
    log "${GREEN}DNF package caches cleaned successfully.${NC}"
}

# Function to check for updates on Red Hat-based systems
check_updates_rhel() {
    log "${YELLOW}Checking for Red Hat/Fedora/CentOS package updates...${NC}"
    dnf check-update || true
    log "${GREEN}Package update check completed.${NC}"
}

# ===== Ubuntu/Debian system functions (using apt-get) =====

# Function to update Debian/Ubuntu-based systems using apt-get
update_debian() {
    export DEBIAN_FRONTEND=noninteractive
    export DEBIAN_PRIORITY=critical
    export NEEDRESTART_MODE=a
    export APT_LISTCHANGES_FRONTEND=none
    export UCF_FORCE_CONFFOLD=1

    local dpkg_opts=(-o Dpkg::Options::="--force-confdef" -o Dpkg::Options::="--force-confold" -o Dpkg::Use-Pty=0)

    log "${YELLOW}Running apt-get update...${NC}"
    apt-get update -y

    log "${YELLOW}Running apt-get upgrade...${NC}"
    apt-get upgrade -y "${dpkg_opts[@]}"

    log "${YELLOW}Running apt-get dist-upgrade...${NC}"
    apt-get dist-upgrade -y "${dpkg_opts[@]}"

    log "${YELLOW}Running apt-get autoremove...${NC}"
    apt-get autoremove -y "${dpkg_opts[@]}"

    log "${GREEN}System updated and cleaned successfully.${NC}"
}

# Function to clean package cache for Debian/Ubuntu systems
clean_cache_debian() {
    log "${YELLOW}Cleaning APT cache and package archives...${NC}"
    apt-get clean
    apt-get autoclean -y 2>/dev/null || true
    log "${GREEN}APT package cache cleaned successfully.${NC}"
}

# Function to check for updates on Debian/Ubuntu systems
check_updates_debian() {
    export DEBIAN_FRONTEND=noninteractive
    log "${YELLOW}Checking for Debian/Ubuntu package updates (simulation)...${NC}"
    apt-get update -y
    apt-get --just-print upgrade
    log "${GREEN}Package update check completed.${NC}"
}

# ===== Arch system functions =====

# Function to update Arch Linux systems
update_arch() {
    log "${YELLOW}Running pacman -Syu...${NC}"
    pacman -Syu --noconfirm
    log "${GREEN}pacman update completed successfully.${NC}"

    log "${YELLOW}Running pacman autoremove...${NC}"
    ORPHANS=$(pacman -Qdtq)
    if [ -n "$ORPHANS" ]; then
        pacman -Rns $ORPHANS --noconfirm
        log "${GREEN}Autoremove completed successfully.${NC}"
    else
        log "${GREEN}No orphaned packages to remove.${NC}"
    fi
}

# Function to clean package cache for Arch Linux systems
clean_cache_arch() {
    log "${YELLOW}Cleaning Pacman cache...${NC}"
    pacman -Sc --noconfirm
    log "${GREEN}Pacman cache cleaned successfully.${NC}"
}

# Function to check for updates on Arch Linux systems
check_updates_arch() {
    log "${YELLOW}Checking for Arch Linux package updates...${NC}"
    if command -v checkupdates >/dev/null 2>&1; then
        checkupdates || true
    else
        pacman -Syup || true
    fi
    log "${GREEN}Package update check completed.${NC}"
}

# ===== Main script execution logic =====

main() {
    local clean_cache=false
    local check_only=false
    local allow_non_root=false

    for arg in "$@"; do
        case "$arg" in
            --clean-cache)
                clean_cache=true
                ;;
            --check-only|--dry-run|-c)
                check_only=true
                ;;
            --allow-non-root)
                allow_non_root=true
                ;;
        esac
    done

    if [ "${EUID:-$(id -u)}" -ne 0 ] && [ "$allow_non_root" != "true" ] && [ "${ALLOW_NON_ROOT:-}" != "1" ]; then
        log "${RED}Please run the script as root.${NC}"
        exit 1
    fi

    detect_distro

    if [ "$clean_cache" = "true" ]; then
        log "${GREEN}Detected $DISTRO. Executing package cache cleanup...${NC}"
        case "$DISTRO" in
            ubuntu|debian)
                clean_cache_debian
                ;;
            arch)
                clean_cache_arch
                ;;
            fedora|centos|rhel|almalinux)
                clean_cache_rhel
                ;;
            *)
                log "${RED}Unsupported distribution: $DISTRO.${NC}"
                exit 1
                ;;
        esac
        log "${GREEN}Package cache cleanup completed successfully!${NC}"
        return 0
    fi

    if [ "$check_only" = "true" ]; then
        log "${GREEN}Detected $DISTRO. Checking for available updates...${NC}"
        case "$DISTRO" in
            ubuntu|debian)
                check_updates_debian
                ;;
            arch)
                check_updates_arch
                ;;
            fedora|centos|rhel|almalinux)
                check_updates_rhel
                ;;
            *)
                log "${RED}Unsupported distribution: $DISTRO.${NC}"
                exit 1
                ;;
        esac
        log "${GREEN}Update check completed successfully!${NC}"
        return 0
    fi

    # Determine the appropriate update logic based on detected distribution
    case "$DISTRO" in
        ubuntu|debian)
            log "${GREEN}Detected $DISTRO. Proceeding with update...${NC}"
            update_debian
            ;;
        arch)
            log "${GREEN}Detected Arch Linux. Proceeding with update...${NC}"
            update_arch
            ;;
        fedora)
            log "${GREEN}Detected Fedora. Proceeding with update...${NC}"
            modify_dnf_conf
            add_repositories_rhel
            update_system_rhel
            ;;
        centos|rhel|almalinux)
            log "${GREEN}Detected $DISTRO. Proceeding with update...${NC}"
            modify_dnf_conf
            add_repositories_rhel
            enable_powertools_crb
            install_kernel_ml
            update_system_rhel
            ;;
        *)
            log "${RED}Unsupported distribution: $DISTRO.${NC}"
            exit 1
            ;;
    esac

    log "${GREEN}System update and cleanup completed successfully!${NC}"
}

# ==============================================================================
# CLI Dispatcher
# ==============================================================================
if [[ "${1:-}" == "--help" || "${1:-}" == "-h" ]]; then
    show_man_page
elif [[ "${1:-}" == "--tui" || "${1:-}" == "-t" ]]; then
    SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
    exec bash "${SCRIPT_DIR}/Update-Linux-OS-TUI.sh" "${@:2}"
else
    main "$@"
fi

