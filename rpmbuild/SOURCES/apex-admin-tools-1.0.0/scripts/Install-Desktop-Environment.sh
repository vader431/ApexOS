#!/bin/bash

# Ensure script is executed in Bash even if invoked with 'sh'
if [ -z "${BASH_VERSION:-}" ]; then
    exec bash "$0" "$@"
fi

# ==============================================================================
# Color Definitions
# ==============================================================================
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No color

# ==============================================================================
# Global Configuration & Defaults
# ==============================================================================
LOG_FILE="/var/log/install-desktop-environment.log"
SELECTED_DE=""
SELECTED_DM="auto"
MINIMAL_INSTALL="false"
DRY_RUN="false"
NO_REBOOT="false"
START_DM="false"

# ==============================================================================
# Helper Functions
# ==============================================================================
log() {
    echo -e "$1"
}

log_to_file() {
    local msg="$1"
    mkdir -p "$(dirname "$LOG_FILE")" 2>/dev/null || true
    echo -e "[$(date '+%Y-%m-%d %H:%M:%S')] $msg" >> "$LOG_FILE"
}

# ==============================================================================
# Documentation / Man Page
# ==============================================================================
show_man_page() {
    cat << "EOF"
.\" Manpage for Install-Desktop-Environment.sh
.TH INSTALL_DESKTOP_ENVIRONMENT 1 "September 2026" "1.0" "User Commands"
.SH NAME
Install-Desktop-Environment.sh \- Multi-distribution Desktop Environment and Display Manager installer
.SH SYNOPSIS
.B Install-Desktop-Environment.sh
.RI [ options ]
.SH DESCRIPTION
Install-Desktop-Environment.sh automates the selection, package deployment,
and systemd configuration of graphical Desktop Environments (DEs) and Display
Managers (DMs) across Debian, Ubuntu, Fedora, RHEL/CentOS/AlmaLinux, and Arch Linux.
.PP
Supported Desktop Environments include:
.B GNOME, KDE Plasma, XFCE, MATE, Cinnamon, LXQt, Budgie, i3,
and
.B Sway.
.PP
Supported Display Managers include:
.B GDM (gdm/gdm3), SDDM, LightDM,
or
.B None
(manual startx / console login).
.SH OPTIONS
.TP
.BI \-\-de ", " \-d " <NAME>"
Specify Desktop Environment: gnome, kde, xfce, mate, cinnamon, lxqt, budgie, i3, sway.
.TP
.BI \-\-dm ", " \-m " <NAME>"
Specify Display Manager: gdm, sddm, lightdm, none, or auto (default: auto).
.TP
.B \-\-minimal
Install minimal/core desktop packages instead of recommended extras and application bundles.
.TP
.BI \-\-list ", " \-l
List all supported Desktop Environments on the detected Linux distribution.
.TP
.B \-\-dry\-run
Preview package management commands and configuration steps without altering the system.
.TP
.B \-\-start\-dm
Attempt to start the display manager service immediately upon completion.
.TP
.B \-\-no\-reboot
Suppress interactive reboot prompt upon completion.
.TP
.B \-\-tui ", " \-t
Launch the interactive Terminal User Interface (whiptail / dialog).
.TP
.B \-\-help ", " \-h
Display this manual page.
.SH USAGE
Run with root privileges:
.B sudo ./Install-Desktop-Environment.sh --de xfce
.PP
Launch interactive TUI:
.B sudo ./Install-Desktop-Environment.sh --tui
.SH OUTPUT
Console status logs and /var/log/install-desktop-environment.log.
.SH AUTHOR
Written by Casey Norhman.
EOF
}

# ==============================================================================
# Distribution Detection
# ==============================================================================
detect_distro() {
    if [ -f /etc/os-release ]; then
        . /etc/os-release
        DISTRO=$ID
        VERSION_ID=${VERSION_ID:-}
        VERSION_CODENAME=${VERSION_CODENAME:-}
        DISTRO_NAME=${PRETTY_NAME:-$ID}
    elif [ -f /etc/debian_version ]; then
        DISTRO="debian"
        VERSION_ID=$(cat /etc/debian_version)
        DISTRO_NAME="Debian $VERSION_ID"
    elif [ -f /etc/redhat-release ]; then
        DISTRO="rhel"
        DISTRO_NAME=$(cat /etc/redhat-release)
    else
        log "${RED}Unable to detect Linux distribution.${NC}"
        exit 1
    fi
    log "${GREEN}Detected Linux Distribution: $DISTRO_NAME (${DISTRO} ${VERSION_ID:-})${NC}"
}

# ==============================================================================
# Pre-Flight Safety Validations
# ==============================================================================
check_disk_space() {
    local required_mb=3072 # Default 3 GB
    case "${SELECTED_DE,,}" in
        gnome|kde)
            required_mb=5120 # 5 GB for GNOME or KDE Plasma
            ;;
    esac

    local root_free_mb
    root_free_mb=$(df -BM / | awk 'NR==2 {gsub("M",""); print $4}')

    if [ "$root_free_mb" -lt "$required_mb" ]; then
        log "${RED}[FAIL] Insufficient disk space on /: ${root_free_mb}MB free, but at least ${required_mb}MB is required for ${SELECTED_DE}.${NC}"
        log_to_file "ERROR: Disk space check failed on / (${root_free_mb}MB available, ${required_mb}MB required)."
        if [ "$DRY_RUN" = "false" ]; then
            exit 1
        fi
    else
        log "${GREEN}[PASS] Disk space verification passed (${root_free_mb}MB free on /, minimum ${required_mb}MB required).${NC}"
    fi
}

check_package_manager_health() {
    case "$DISTRO" in
        ubuntu|debian)
            if fuser /var/lib/dpkg/lock-frontend &>/dev/null || fuser /var/lib/apt/lists/lock &>/dev/null; then
                log "${RED}[FAIL] Another package manager process is currently holding the dpkg/apt lock.${NC}"
                exit 1
            fi
            ;;
        arch)
            if [ -f /var/lib/pacman/db.lck ]; then
                log "${RED}[FAIL] Pacman lock file exists: /var/lib/pacman/db.lck${NC}"
                exit 1
            fi
            ;;
    esac
    log "${GREEN}[PASS] Package manager database lock check passed.${NC}"
}

check_network() {
    if ! ping -c 1 -W 3 1.1.1.1 &>/dev/null && ! ping -c 1 -W 3 8.8.8.8 &>/dev/null; then
        log "${YELLOW}[WARN] Unable to ping public DNS servers. Package downloads may fail if offline.${NC}"
    else
        log "${GREEN}[PASS] Network connectivity verified.${NC}"
    fi
}

# ==============================================================================
# Desktop Environment Listing & Resolution
# ==============================================================================
list_supported_des() {
    log "${BLUE}Supported Desktop Environments on ${DISTRO_NAME:-Linux}:${NC}"
    echo ""
    printf "%-12s %-20s %-15s %s\n" "CODE" "ENVIRONMENT" "RESOURCE USAGE" "RECOMMENDED DM"
    echo "-------------------------------------------------------------------------------"
    printf "%-12s %-20s %-15s %s\n" "gnome" "GNOME Desktop" "High (Modern)" "GDM"
    printf "%-12s %-20s %-15s %s\n" "kde" "KDE Plasma" "Medium-High" "SDDM"
    printf "%-12s %-20s %-15s %s\n" "xfce" "XFCE Desktop" "Low (Lightweight)" "LightDM"
    printf "%-12s %-20s %-15s %s\n" "mate" "MATE Desktop" "Low-Medium" "LightDM"
    printf "%-12s %-20s %-15s %s\n" "cinnamon" "Cinnamon Desktop" "Medium" "LightDM"
    printf "%-12s %-20s %-15s %s\n" "lxqt" "LXQt Desktop" "Very Low" "SDDM"
    case "$DISTRO" in
        centos|rhel|almalinux)
            # Budgie and Sway may have limited official availability on enterprise distros
            ;;
        *)
            printf "%-12s %-20s %-15s %s\n" "budgie" "Budgie Desktop" "Medium" "LightDM"
            printf "%-12s %-20s %-15s %s\n" "sway" "Sway (Wayland WM)" "Minimal" "None / LightDM"
            ;;
    esac
    printf "%-12s %-20s %-15s %s\n" "i3" "i3 (Tiling WM)" "Minimal" "LightDM / None"
    echo ""
}

resolve_recommended_dm() {
    local de="${1,,}"
    case "$de" in
        gnome)
            if [[ "$DISTRO" == "ubuntu" || "$DISTRO" == "debian" ]]; then
                echo "gdm3"
            else
                echo "gdm"
            fi
            ;;
        kde|lxqt)
            echo "sddm"
            ;;
        xfce|mate|cinnamon|budgie|i3)
            echo "lightdm"
            ;;
        sway)
            echo "none"
            ;;
        *)
            echo "lightdm"
            ;;
    esac
}

# ==============================================================================
# Execution Runner (Dry-Run aware)
# ==============================================================================
run_cmd() {
    local cmd="$*"
    log_to_file "EXECUTING: $cmd"
    if [ "$DRY_RUN" = "true" ]; then
        log "${YELLOW}[DRY-RUN] ${cmd}${NC}"
        return 0
    fi
    eval "$cmd"
}

# ==============================================================================
# Distribution-Specific Installation Engines
# ==============================================================================

# ------------------------------------------------------------------------------
# Debian / Ubuntu Engine
# ------------------------------------------------------------------------------
install_debian_ubuntu() {
    local de="${SELECTED_DE,,}"
    local pkgs=()

    log "${BLUE}Resolving Debian/Ubuntu package groups for ${de}...${NC}"

    # Auxiliary graphics and font baseline
    pkgs+=("xorg" "fonts-dejavu" "pipewire" "pipewire-pulse")

    case "$de" in
        gnome)
            if [ "$DISTRO" = "ubuntu" ]; then
                if [ "$MINIMAL_INSTALL" = "true" ]; then
                    pkgs+=("ubuntu-desktop-minimal")
                else
                    pkgs+=("ubuntu-desktop")
                fi
            else
                if [ "$MINIMAL_INSTALL" = "true" ]; then
                    pkgs+=("gnome-core")
                else
                    pkgs+=("task-gnome-desktop")
                fi
            fi
            ;;
        kde)
            if [ "$DISTRO" = "ubuntu" ]; then
                if [ "$MINIMAL_INSTALL" = "true" ]; then
                    pkgs+=("kde-plasma-desktop")
                else
                    pkgs+=("kubuntu-desktop")
                fi
            else
                if [ "$MINIMAL_INSTALL" = "true" ]; then
                    pkgs+=("kde-plasma-desktop")
                else
                    pkgs+=("task-kde-desktop")
                fi
            fi
            ;;
        xfce)
            if [ "$DISTRO" = "ubuntu" ] && [ "$MINIMAL_INSTALL" = "false" ]; then
                pkgs+=("xubuntu-desktop")
            else
                pkgs+=("xfce4" "xfce4-terminal")
                if [ "$MINIMAL_INSTALL" = "false" ]; then
                    pkgs+=("xfce4-goodies")
                fi
            fi
            ;;
        mate)
            if [ "$DISTRO" = "ubuntu" ] && [ "$MINIMAL_INSTALL" = "false" ]; then
                pkgs+=("ubuntu-mate-desktop")
            else
                if [ "$MINIMAL_INSTALL" = "true" ]; then
                    pkgs+=("mate-desktop-environment-core")
                else
                    pkgs+=("task-mate-desktop" "mate-desktop-environment-extras")
                fi
            fi
            ;;
        cinnamon)
            if [ "$MINIMAL_INSTALL" = "true" ]; then
                pkgs+=("cinnamon-core")
            else
                pkgs+=("cinnamon-desktop-environment")
            fi
            ;;
        lxqt)
            if [ "$DISTRO" = "ubuntu" ] && [ "$MINIMAL_INSTALL" = "false" ]; then
                pkgs+=("lubuntu-desktop")
            else
                if [ "$MINIMAL_INSTALL" = "true" ]; then
                    pkgs+=("lxqt-core")
                else
                    pkgs+=("task-lxqt-desktop" "lxqt")
                fi
            fi
            ;;
        budgie)
            if [ "$DISTRO" = "ubuntu" ]; then
                pkgs+=("ubuntu-budgie-desktop")
            else
                pkgs+=("budgie-desktop" "budgie-indicator-applet" "lightdm")
            fi
            ;;
        i3)
            pkgs+=("i3" "i3status" "dmenu" "rxvt-unicode" "feh" "rofi")
            ;;
        sway)
            pkgs+=("sway" "swaylock" "swayidle" "waybar" "foot" "wofi")
            ;;
        *)
            log "${RED}Unsupported desktop environment '${de}' on Debian/Ubuntu.${NC}"
            exit 1
            ;;
    esac

    # Display manager package
    if [ "$TARGET_DM" != "none" ]; then
        pkgs+=("$TARGET_DM")
        if [ "$TARGET_DM" = "lightdm" ]; then
            pkgs+=("lightdm-gtk-greeter")
        fi
    fi

    log "${BLUE}Updating APT package caches...${NC}"
    export DEBIAN_FRONTEND=noninteractive
    export DEBIAN_PRIORITY=critical
    export NEEDRESTART_MODE=a
    export APT_LISTCHANGES_FRONTEND=none
    export UCF_FORCE_CONFFOLD=1

    # Pre-seed debconf for display managers to prevent interactive blocking
    if command -v debconf-set-selections &>/dev/null && [ "$TARGET_DM" != "none" ]; then
        echo "$TARGET_DM shared/default-x-display-manager select $TARGET_DM" | debconf-set-selections 2>/dev/null || true
        echo "lightdm shared/default-x-display-manager select lightdm" | debconf-set-selections 2>/dev/null || true
        echo "sddm shared/default-x-display-manager select sddm" | debconf-set-selections 2>/dev/null || true
        echo "gdm3 shared/default-x-display-manager select gdm3" | debconf-set-selections 2>/dev/null || true
    fi

    run_cmd "apt-get update"

    log "${GREEN}Installing Desktop Environment packages: ${pkgs[*]}${NC}"
    run_cmd "apt-get install -y --no-install-recommends -o Dpkg::Options::=\"--force-confdef\" -o Dpkg::Options::=\"--force-confold\" -o Dpkg::Use-Pty=0 < /dev/null ${pkgs[*]}"
}

# ------------------------------------------------------------------------------
# Fedora Engine
# ------------------------------------------------------------------------------
install_fedora() {
    local de="${SELECTED_DE,,}"

    log "${BLUE}Resolving Fedora package groups for ${de}...${NC}"

    case "$de" in
        gnome)
            if [ "$MINIMAL_INSTALL" = "true" ]; then
                run_cmd "dnf install -y gnome-shell nautilus gnome-terminal gdm"
            else
                run_cmd "dnf groupinstall -y 'Fedora Workstation' || dnf groupinstall -y 'GNOME Desktop'"
            fi
            ;;
        kde)
            if [ "$MINIMAL_INSTALL" = "true" ]; then
                run_cmd "dnf install -y plasma-workspace plasma-desktop konsole dolphin sddm"
            else
                run_cmd "dnf groupinstall -y 'KDE Plasma Workspaces'"
            fi
            ;;
        xfce)
            if [ "$MINIMAL_INSTALL" = "true" ]; then
                run_cmd "dnf install -y xfce4-panel xfce4-session xfdesktop thunar xfce4-terminal lightdm lightdm-gtk"
            else
                run_cmd "dnf groupinstall -y 'Xfce Desktop'"
            fi
            ;;
        mate)
            if [ "$MINIMAL_INSTALL" = "true" ]; then
                run_cmd "dnf install -y mate-session-manager marco caja mate-terminal lightdm lightdm-gtk"
            else
                run_cmd "dnf groupinstall -y 'MATE Desktop'"
            fi
            ;;
        cinnamon)
            if [ "$MINIMAL_INSTALL" = "true" ]; then
                run_cmd "dnf install -y cinnamon nemo gnome-terminal lightdm lightdm-gtk"
            else
                run_cmd "dnf groupinstall -y 'Cinnamon Desktop'"
            fi
            ;;
        lxqt)
            if [ "$MINIMAL_INSTALL" = "true" ]; then
                run_cmd "dnf install -y lxqt-session pcmanfm-qt qterminal sddm"
            else
                run_cmd "dnf groupinstall -y 'LXQt Desktop'"
            fi
            ;;
        budgie)
            if [ "$MINIMAL_INSTALL" = "true" ]; then
                run_cmd "dnf install -y budgie-desktop nemo gnome-terminal lightdm lightdm-gtk"
            else
                run_cmd "dnf groupinstall -y 'Budgie Desktop'"
            fi
            ;;
        i3)
            run_cmd "dnf groupinstall -y 'i3 desktop' || dnf install -y i3 i3status dmenu rxvt-unicode lightdm lightdm-gtk"
            ;;
        sway)
            run_cmd "dnf groupinstall -y 'Sway Desktop' || dnf install -y sway waybar foot wofi"
            ;;
        *)
            log "${RED}Unsupported desktop environment '${de}' on Fedora.${NC}"
            exit 1
            ;;
    esac

    # Ensure display manager package is installed if specified
    if [ "$TARGET_DM" != "none" ]; then
        run_cmd "dnf install -y ${TARGET_DM}"
    fi
}

# ------------------------------------------------------------------------------
# RHEL / CentOS / AlmaLinux Engine
# ------------------------------------------------------------------------------
install_rhel() {
    local de="${SELECTED_DE,,}"

    log "${BLUE}Verifying EPEL repository for Enterprise Linux...${NC}"
    if ! rpm -q epel-release &>/dev/null; then
        log "${YELLOW}Installing epel-release for desktop packages...${NC}"
        run_cmd "dnf install -y epel-release"
    fi

    # Enable CodeReady Builder (CRB) or PowerTools if available
    if command -v crb &>/dev/null; then
        run_cmd "crb enable" || true
    elif command -v dnf &>/dev/null; then
        run_cmd "dnf config-manager --set-enabled crb 2>/dev/null || dnf config-manager --set-enabled powertools 2>/dev/null || true"
    fi

    case "$de" in
        gnome)
            if [ "$MINIMAL_INSTALL" = "true" ]; then
                run_cmd "dnf install -y gnome-shell nautilus gnome-terminal gdm"
            else
                run_cmd "dnf groupinstall -y 'Server with GUI' || dnf groupinstall -y 'Workstation'"
            fi
            ;;
        kde)
            run_cmd "dnf groupinstall -y 'KDE Plasma Workspaces' || dnf install -y plasma-workspace sddm konsole dolphin"
            ;;
        xfce)
            run_cmd "dnf groupinstall -y 'Xfce' || dnf install -y xfce4-panel xfce4-session xfdesktop thunar xfce4-terminal lightdm lightdm-gtk"
            ;;
        mate)
            run_cmd "dnf groupinstall -y 'MATE Desktop' || dnf install -y mate-session-manager marco caja mate-terminal lightdm lightdm-gtk"
            ;;
        cinnamon)
            run_cmd "dnf install -y cinnamon nemo gnome-terminal lightdm lightdm-gtk"
            ;;
        lxqt)
            run_cmd "dnf install -y lxqt-session pcmanfm-qt qterminal sddm"
            ;;
        i3)
            run_cmd "dnf install -y i3 i3status dmenu xorg-x11-server-Xorg lightdm lightdm-gtk"
            ;;
        *)
            log "${RED}Unsupported desktop environment '${de}' on RHEL/CentOS/AlmaLinux.${NC}"
            exit 1
            ;;
    esac

    if [ "$TARGET_DM" != "none" ]; then
        run_cmd "dnf install -y ${TARGET_DM}"
    fi
}

# ------------------------------------------------------------------------------
# Arch Linux Engine
# ------------------------------------------------------------------------------
install_arch() {
    local de="${SELECTED_DE,,}"
    local pkgs=()

    log "${BLUE}Resolving Arch Linux package groups for ${de}...${NC}"

    # Base graphics and audio stack
    pkgs+=("xorg-server" "xorg-xinit" "ttf-dejavu" "pipewire" "pipewire-pulse" "wireplumber")

    case "$de" in
        gnome)
            if [ "$MINIMAL_INSTALL" = "true" ]; then
                pkgs+=("gnome-shell" "nautilus" "gnome-terminal" "gdm")
            else
                pkgs+=("gnome" "gnome-extra")
            fi
            ;;
        kde)
            if [ "$MINIMAL_INSTALL" = "true" ]; then
                pkgs+=("plasma-desktop" "konsole" "dolphin" "sddm")
            else
                pkgs+=("plasma-meta" "kde-applications-meta")
            fi
            ;;
        xfce)
            pkgs+=("xfce4")
            if [ "$MINIMAL_INSTALL" = "false" ]; then
                pkgs+=("xfce4-goodies")
            fi
            ;;
        mate)
            pkgs+=("mate")
            if [ "$MINIMAL_INSTALL" = "false" ]; then
                pkgs+=("mate-extra")
            fi
            ;;
        cinnamon)
            pkgs+=("cinnamon" "nemo-fileroller" "gnome-terminal")
            ;;
        lxqt)
            pkgs+=("lxqt" "breeze-icons" "sddm")
            ;;
        budgie)
            pkgs+=("budgie-desktop" "budgie-desktop-view" "budgie-control-center" "gnome-terminal")
            ;;
        i3)
            pkgs+=("i3-wm" "i3status" "dmenu" "rxvt-unicode" "feh" "rofi")
            ;;
        sway)
            pkgs+=("sway" "swaylock" "swayidle" "waybar" "foot" "wofi")
            ;;
        *)
            log "${RED}Unsupported desktop environment '${de}' on Arch Linux.${NC}"
            exit 1
            ;;
    esac

    # Display manager package
    if [ "$TARGET_DM" != "none" ]; then
        pkgs+=("$TARGET_DM")
        if [ "$TARGET_DM" = "lightdm" ]; then
            pkgs+=("lightdm-gtk-greeter")
        fi
    fi

    log "${BLUE}Updating Pacman package database...${NC}"
    run_cmd "pacman -Sy"

    log "${GREEN}Installing Arch Linux packages: ${pkgs[*]}${NC}"
    run_cmd "pacman -S --noconfirm --needed ${pkgs[*]}"
}

# ==============================================================================
# Display Manager & Systemd Target Configuration
# ==============================================================================
configure_display_manager() {
    log "${YELLOW}------------------------------------------------------------${NC}"
    log "${YELLOW}Configuring Display Manager & Systemd Graphical Target${NC}"
    log "${YELLOW}------------------------------------------------------------${NC}"

    if [ "$TARGET_DM" = "none" ]; then
        log "${YELLOW}Display manager set to 'none'. Skipping display manager enablement.${NC}"
        log "${YELLOW}You can start your graphical session manually via startx or Wayland compositor.${NC}"
        return 0
    fi

    # Disable potential conflicting display managers
    local known_dms=("gdm" "gdm3" "sddm" "lightdm" "lxdm" "nodm")
    for dm in "${known_dms[@]}"; do
        if [ "$dm" != "$TARGET_DM" ]; then
            if systemctl is-enabled "$dm.service" &>/dev/null; then
                log "${YELLOW}Disabling existing display manager: ${dm}${NC}"
                run_cmd "systemctl disable $dm.service" || true
            fi
        fi
    done

    # Enable chosen display manager
    log "${GREEN}Enabling Display Manager service: ${TARGET_DM}...${NC}"
    run_cmd "systemctl enable ${TARGET_DM}.service"

    # Set default systemd target to graphical.target
    local current_target
    current_target=$(systemctl get-default 2>/dev/null || echo "multi-user.target")
    if [ "$current_target" != "graphical.target" ]; then
        log "${GREEN}Setting systemd default target to graphical.target...${NC}"
        run_cmd "systemctl set-default graphical.target"
    else
        log "${GREEN}Systemd default target is already graphical.target.${NC}"
    fi

    if [ "$START_DM" = "true" ]; then
        log "${GREEN}Starting display manager service: ${TARGET_DM}...${NC}"
        run_cmd "systemctl start ${TARGET_DM}.service" || true
    fi
}

# ==============================================================================
# Post-Installation & User Prompts
# ==============================================================================
post_install() {
    log "${GREEN}============================================================${NC}"
    log "${GREEN}Desktop Environment Installation Completed Successfully!${NC}"
    log "${GREEN}Installed Environment: ${SELECTED_DE}${NC}"
    log "${GREEN}Display Manager:       ${TARGET_DM}${NC}"
    log "${GREEN}Systemd Target:        graphical.target${NC}"
    log "${GREEN}============================================================${NC}"

    log_to_file "Desktop Environment '${SELECTED_DE}' and Display Manager '${TARGET_DM}' installed successfully."

    if [ "$NO_REBOOT" = "false" ] && [ "$START_DM" = "false" ] && [ "$DRY_RUN" = "false" ]; then
        read -p "Would you like to reboot the system now to launch the graphical desktop? (y/N): " reboot_choice
        if [[ "$reboot_choice" =~ ^[Yy]$ ]]; then
            log "${YELLOW}Rebooting system...${NC}"
            sync
            reboot
        else
            log "${YELLOW}Please reboot when convenient or run: sudo systemctl start ${TARGET_DM}${NC}"
        fi
    fi
}

# ==============================================================================
# CLI Argument Parser
# ==============================================================================
parse_args() {
    while [[ $# -gt 0 ]]; do
        case "$1" in
            --de|-d)
                SELECTED_DE="${2:-}"
                shift 2
                ;;
            --dm|-m)
                SELECTED_DM="${2:-}"
                shift 2
                ;;
            --minimal)
                MINIMAL_INSTALL="true"
                shift
                ;;
            --list|-l)
                detect_distro
                list_supported_des
                exit 0
                ;;
            --dry-run)
                DRY_RUN="true"
                shift
                ;;
            --no-reboot)
                NO_REBOOT="true"
                shift
                ;;
            --start-dm)
                START_DM="true"
                shift
                ;;
            --tui|-t)
                SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
                if [ -f "${SCRIPT_DIR}/Install-Desktop-Environment-TUI.sh" ]; then
                    exec bash "${SCRIPT_DIR}/Install-Desktop-Environment-TUI.sh" "${@:2}"
                else
                    log "${RED}TUI script not found: ${SCRIPT_DIR}/Install-Desktop-Environment-TUI.sh${NC}"
                    exit 1
                fi
                ;;
            --help|-h)
                show_man_page
                exit 0
                ;;
            *)
                log "${RED}Unknown option: $1${NC}"
                log "Run '${0##*/} --help' for usage."
                exit 1
                ;;
        esac
    done
}

# ==============================================================================
# Main Controller
# ==============================================================================
main() {
    parse_args "$@"

    if [ "${EUID:-$(id -u)}" -ne 0 ] && [ "${ALLOW_NON_ROOT:-}" != "1" ]; then
        log "${RED}Please run this script as root.${NC}"
        log "Example: sudo $0 --de xfce"
        exit 1
    fi

    detect_distro

    # If no desktop environment was specified, offer interactive prompt or launch TUI
    if [ -z "$SELECTED_DE" ]; then
        if [ -t 0 ]; then
            log "${YELLOW}No desktop environment specified via --de.${NC}"
            SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
            if [ -f "${SCRIPT_DIR}/Install-Desktop-Environment-TUI.sh" ]; then
                read -p "Would you like to launch the interactive Terminal UI (TUI)? (Y/n): " launch_tui
                if [[ ! "$launch_tui" =~ ^[Nn]$ ]]; then
                    exec bash "${SCRIPT_DIR}/Install-Desktop-Environment-TUI.sh"
                fi
            fi
            echo ""
            list_supported_des
            read -p "Enter Desktop Environment to install (e.g., xfce, kde, gnome): " SELECTED_DE
        fi
    fi

    if [ -z "$SELECTED_DE" ]; then
        log "${RED}Error: No Desktop Environment specified. Use --de <NAME> or --list.${NC}"
        exit 1
    fi

    # Resolve display manager
    if [[ "$SELECTED_DM" == "auto" || -z "$SELECTED_DM" ]]; then
        TARGET_DM=$(resolve_recommended_dm "$SELECTED_DE")
    else
        TARGET_DM="${SELECTED_DM,,}"
        # Canonicalize gdm on debian/ubuntu
        if [[ "$TARGET_DM" == "gdm" && ( "$DISTRO" == "ubuntu" || "$DISTRO" == "debian" ) ]]; then
            TARGET_DM="gdm3"
        fi
    fi

    log "${GREEN}Selected Desktop Environment: ${SELECTED_DE}${NC}"
    log "${GREEN}Selected Display Manager:     ${TARGET_DM}${NC}"
    log "${GREEN}Minimal Installation:         ${MINIMAL_INSTALL}${NC}"
    log "${GREEN}Dry-Run Mode:                 ${DRY_RUN}${NC}"

    # Run Pre-flight Checks
    check_disk_space
    check_package_manager_health
    check_network

    # Execute distro-specific engine
    case "$DISTRO" in
        ubuntu|debian)
            install_debian_ubuntu
            ;;
        fedora)
            install_fedora
            ;;
        centos|rhel|almalinux)
            install_rhel
            ;;
        arch)
            install_arch
            ;;
        *)
            log "${RED}Unsupported Linux distribution: $DISTRO${NC}"
            exit 1
            ;;
    esac

    # Display manager and systemd target
    configure_display_manager

    # Post-installation
    post_install
}

# ==============================================================================
# Script Entry Point
# ==============================================================================
main "$@"

