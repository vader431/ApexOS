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
PREFER_WHIPTAIL="false"
PREFER_DIALOG="false"
TUI_BIN=""

SELECTED_DE=""
SELECTED_DM="auto"
MINIMAL_INSTALL="false"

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
.\" Manpage for Install-Desktop-Environment-TUI.sh
.TH INSTALL_DESKTOP_ENVIRONMENT_TUI 1 "September 2026" "1.0" "User Commands"
.SH NAME
Install-Desktop-Environment-TUI.sh \- Interactive Terminal User Interface (TUI) for Desktop Environment installation
.SH SYNOPSIS
.B Install-Desktop-Environment-TUI.sh
.RI [ options ]
.SH DESCRIPTION
Install-Desktop-Environment-TUI.sh provides a menu-driven, dialog-based terminal
interface for selecting, customizing, and installing Desktop Environments (DEs)
and Display Managers (DMs) across Debian, Ubuntu, Fedora, RHEL/CentOS/AlmaLinux,
and Arch Linux.
.PP
Built on a dual-compatibility abstraction layer supporting both 'dialog' and
'whiptail', it runs inside any terminal console or remote SSH session.
.SH OPTIONS
.TP
.B \-\-prefer\-whiptail
Force usage of whiptail even if dialog is installed.
.TP
.B \-\-prefer\-dialog
Force usage of dialog (will offer to install dialog if absent).
.TP
.BI \-\-log\-file " <PATH>"
Specify custom log file location (default: /var/log/install-desktop-environment.log).
.TP
.B \-\-help, \-h
Display this manual page.
.SH USAGE
Run with root privileges:
.B sudo ./Install-Desktop-Environment-TUI.sh
.SH OUTPUT
Interactive dialog menus, pre-flight safety checks, and /var/log/install-desktop-environment.log.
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
}

# ==============================================================================
# TUI Backend Abstraction (dialog / whiptail)
# ==============================================================================
init_tui_backend() {
    TUI_BIN=""
    if [ "$PREFER_WHIPTAIL" = "true" ] && command -v whiptail &>/dev/null; then
        TUI_BIN="whiptail"
    elif [ "$PREFER_DIALOG" = "true" ]; then
        if command -v dialog &>/dev/null; then
            TUI_BIN="dialog"
        else
            log "${YELLOW}dialog requested but not found. Falling back to whiptail or installing...${NC}"
            if command -v whiptail &>/dev/null; then
                TUI_BIN="whiptail"
            fi
        fi
    fi

    if [ -z "$TUI_BIN" ]; then
        if command -v dialog &>/dev/null; then
            TUI_BIN="dialog"
        elif command -v whiptail &>/dev/null; then
            TUI_BIN="whiptail"
        else
            install_tui_tool
        fi
    fi
}

install_tui_tool() {
    log "${YELLOW}Attempting to install 'whiptail' or 'dialog'...${NC}"
    case "$DISTRO" in
        ubuntu|debian)
            apt-get update -y && apt-get install -y whiptail || apt-get install -y dialog
            ;;
        fedora|centos|rhel|almalinux)
            dnf install -y newt || dnf install -y dialog
            ;;
        arch)
            pacman -Sy --noconfirm libnewt || pacman -Sy --noconfirm dialog
            ;;
    esac

    if command -v dialog &>/dev/null; then
        TUI_BIN="dialog"
    elif command -v whiptail &>/dev/null; then
        TUI_BIN="whiptail"
    else
        log "${RED}Could not install whiptail or dialog. Please install one manually.${NC}"
        exit 1
    fi
}

tui_msgbox() {
    local title="$1"
    local text="$2"
    local height="${3:-12}"
    local width="${4:-65}"
    "$TUI_BIN" --title "$title" --msgbox "$text" "$height" "$width"
}

tui_yesno() {
    local title="$1"
    local text="$2"
    local height="${3:-10}"
    local width="${4:-60}"
    "$TUI_BIN" --title "$title" --yesno "$text" "$height" "$width"
}

tui_menu() {
    local title="$1"
    local text="$2"
    local height="$3"
    local width="$4"
    local menu_height="$5"
    shift 5
    "$TUI_BIN" --title "$title" --menu "$text" "$height" "$width" "$menu_height" "$@" 3>&1 1>&2 2>&3
}

tui_radiolist() {
    local title="$1"
    local text="$2"
    local height="$3"
    local width="$4"
    local list_height="$5"
    shift 5
    "$TUI_BIN" --title "$title" --radiolist "$text" "$height" "$width" "$list_height" "$@" 3>&1 1>&2 2>&3
}

tui_textbox() {
    local title="$1"
    local file="$2"
    local height="${3:-20}"
    local width="${4:-75}"
    "$TUI_BIN" --title "$title" --textbox "$file" "$height" "$width"
}

# ==============================================================================
# Live Package Progress Stream Parser
# ==============================================================================
parse_package_progress() {
    local phase_base="${1:-0}"
    local phase_span="${2:-100}"
    local stage_label="${3:-Installing}"
    local count=0
    local esc=$'\x1b'
    shopt -s extglob

    while IFS= read -r raw_line; do
        echo "$raw_line" >> "$LOG_FILE"

        # Fast in-process ANSI code and carriage return stripping
        local line="${raw_line//${esc}\[*([0-9;])@([a-zA-Z])/}"
        line="${line//$'\r'/}"

        local msg=""
        local pct=""

        # 1. High-level Milestone progress from installer / system scripts
        if [[ "$line" =~ (Disk[[:space:]]+space[[:space:]]+verification|Selected[[:space:]]+Desktop) ]]; then
            msg="Running pre-flight checks..."
            pct=$(( phase_base + 3 ))
        elif [[ "$line" =~ (Updating[[:space:]]+APT[[:space:]]+package|Loading[[:space:]]+package|Repositories[[:space:]]+loaded|Verifying[[:space:]]+EPEL) ]]; then
            msg="Updating package repository caches..."
            pct=$(( phase_base + 6 ))
        elif [[ "$line" =~ Resolving[[:space:]]+.*package[[:space:]]+groups ]]; then
            msg="Resolving desktop environment packages..."
            pct=$(( phase_base + 10 ))
        elif [[ "$line" =~ Installing[[:space:]]+Desktop[[:space:]]+Environment[[:space:]]+packages ]]; then
            msg="Starting package deployment..."
            pct=$(( phase_base + 15 ))
        elif [[ "$line" =~ Configuring[[:space:]]+display[[:space:]]+manager:[[:space:]]*([^[:space:]]+) ]]; then
            local dm_name="${BASH_REMATCH[1]}"
            dm_name="${dm_name%\.*}"
            msg="Configuring display manager (${dm_name})..."
            pct=$(( phase_base + phase_span - 5 ))
        elif [[ "$line" =~ Setting[[:space:]]+graphical\.target ]]; then
            msg="Setting default boot to graphical.target..."
            pct=$(( phase_base + phase_span - 2 ))
        elif [[ "$line" =~ Installation[[:space:]]+Completed[[:space:]]+Successfully ]]; then
            msg="Installation completed successfully!"
            pct=$(( phase_base + phase_span ))
        fi

        # 2. Distribution-specific package manager output parsing
        if [ -z "$msg" ]; then
            case "$DISTRO" in
                ubuntu|debian)
                    if [[ "$line" =~ Get:[[:space:]]*([0-9]+) ]]; then
                        local num="${BASH_REMATCH[1]}"
                        local parts=($line)
                        local pkg=""
                        local sz=""
                        if [ "${#parts[@]}" -ge 6 ]; then
                            pkg="${parts[4]}"
                        else
                            pkg="${parts[2]:-pkg-${num}}"
                        fi
                        if [[ "$line" =~ \[([^]]+)\] ]]; then
                            sz=" (${BASH_REMATCH[1]})"
                        fi
                        msg="Downloading: ${pkg}${sz}"
                        pct=$(( phase_base + (num * 2) % (phase_span / 2) ))
                    elif [[ "$line" =~ Hit:[[:space:]]*([0-9]+)[[:space:]]+([^[:space:]]+) ]]; then
                        local pkg="${BASH_REMATCH[2]}"
                        msg="Checked: ${pkg}"
                        pct=$(( phase_base + 5 ))
                    elif [[ "$line" =~ Inst[[:space:]]+([^[:space:]]+) ]]; then
                        ((count++)) || true
                        msg="Resolving: ${BASH_REMATCH[1]}"
                        pct=$(( phase_base + (count % 10) ))
                    elif [[ "$line" =~ (Preparing[[:space:]]+to[[:space:]]+unpack|Unpacking)[[:space:]]+([^[:space:]]+) ]]; then
                        local pkg="${BASH_REMATCH[2]}"
                        pkg="${pkg##*/}"
                        pkg="${pkg%%_*}"
                        ((count++)) || true
                        msg="Unpacking: ${pkg}"
                        pct=$(( phase_base + (phase_span / 2) + (count * 2) % (phase_span / 2) ))
                    elif [[ "$line" =~ Setting[[:space:]]+up[[:space:]]+([^[:space:]]+) ]]; then
                        local pkg="${BASH_REMATCH[1]}"
                        ((count++)) || true
                        msg="Configuring: ${pkg}"
                        pct=$(( phase_base + (phase_span / 2) + (count * 2) % (phase_span / 2) ))
                    elif [[ "$line" =~ Processing[[:space:]]+triggers[[:space:]]+for[[:space:]]+([^[:space:]]+) ]]; then
                        local pkg="${BASH_REMATCH[1]}"
                        msg="Triggers: ${pkg}"
                        pct=$(( phase_base + phase_span - 2 ))
                    elif [[ "$line" =~ Removing[[:space:]]+([^[:space:]]+) ]]; then
                        local pkg="${BASH_REMATCH[1]}"
                        ((count++)) || true
                        msg="Removing: ${pkg}"
                        pct=$(( phase_base + (count * 3) % phase_span ))
                    fi
                    ;;
                fedora|centos|rhel|almalinux)
                    # DNF 4 / DNF 5 downloads & installs with counters: [ 1/42] or ( 1/42)
                    if [[ "$line" =~ (\(|\[)[[:space:]]*([0-9]+)/([0-9]+)(\)|\]):?[[:space:]]*([a-zA-Z]+[[:space:]]+)?([^[:space:]|]+) ]]; then
                        local cur="${BASH_REMATCH[2]}"
                        local tot="${BASH_REMATCH[3]}"
                        local action="${BASH_REMATCH[5]:-Downloading}"
                        action="${action// /}"
                        local pkg="${BASH_REMATCH[6]}"
                        pkg="${pkg%:}"
                        pkg="${pkg##*/}"
                        msg="${action^} (${cur}/${tot}): ${pkg}"
                        if [[ "${action,,}" =~ ^(install|upgrad|clean|verif) ]]; then
                            [ "$tot" -gt 0 ] && pct=$(( phase_base + (phase_span / 2) + (cur * (phase_span / 2)) / tot ))
                        else
                            [ "$tot" -gt 0 ] && pct=$(( phase_base + (cur * (phase_span / 2)) / tot ))
                        fi
                    # DNF transaction operations with leading spaces: Installing : <pkg>
                    elif [[ "$line" =~ (Installing|Upgrading|Cleanup|Verifying|Running[[:space:]]+scriptlet)[[:space:]]*:[[:space:]]*([^[:space:]]+) ]]; then
                        local action="${BASH_REMATCH[1]}"
                        local pkg="${BASH_REMATCH[2]}"
                        pkg="${pkg%:}"
                        pkg="${pkg##*/}"
                        ((count++)) || true
                        msg="${action}: ${pkg}"
                        pct=$(( phase_base + (phase_span / 2) + (count % (phase_span / 2)) ))
                    fi
                    ;;
                arch)
                    # Pacman operations with counters: ( 1/45) installing <pkg>
                    if [[ "$line" =~ (\(|\[)[[:space:]]*([0-9]+)/([0-9]+)(\)|\])[[:space:]]+([a-zA-Z]+)[[:space:]]+(.*) ]]; then
                        local cur="${BASH_REMATCH[2]}"
                        local tot="${BASH_REMATCH[3]}"
                        local action="${BASH_REMATCH[5]}"
                        local pkg="${BASH_REMATCH[6]}"
                        msg="${action^} (${cur}/${tot}): ${pkg}"
                        [ "$tot" -gt 0 ] && pct=$(( phase_base + (cur * phase_span) / tot ))
                    elif [[ "$line" =~ downloading[[:space:]]+([^[:space:]]+) ]]; then
                        local pkg="${BASH_REMATCH[1]}"
                        msg="Downloading: ${pkg}"
                        pct=$(( phase_base + (count * 2) % (phase_span / 2) ))
                        ((count++)) || true
                    fi
                    ;;
            esac
        fi

        if [ -n "$msg" ]; then
            [ -z "$pct" ] && pct="$phase_base"
            [ "$pct" -gt 99 ] && pct=99
            [ "$pct" -lt 0 ] && pct=0

            if [ "${#msg}" -gt 58 ]; then
                msg="${msg:0:55}..."
            fi

            echo "XXX"
            echo "$pct"
            echo "${stage_label}: ${msg}"
            echo "XXX"
        fi
    done
}

# ==============================================================================
# TUI Screens & Flow
# ==============================================================================

# 1. Welcome & System Pre-flight Status Screen
show_welcome_screen() {
    local root_free_mb
    root_free_mb=$(df -BM / | awk 'NR==2 {gsub("M",""); print $4}')
    local current_target
    current_target=$(systemctl get-default 2>/dev/null || echo "multi-user.target")
    local kernel_ver
    kernel_ver=$(uname -r)

    local status_text="Operating System:  ${DISTRO_NAME} (${DISTRO})\n"
    status_text+="Running Kernel:    ${kernel_ver}\n"
    status_text+="Systemd Target:    ${current_target}\n"
    status_text+="Root Free Space:   ${root_free_mb} MB available\n"
    status_text+="Active TUI Engine: ${TUI_BIN}\n\n"
    status_text+="This wizard will guide you through selecting a Desktop Environment,\n"
    status_text+="choosing a Display Manager, and configuring your graphical workstation."

    tui_msgbox "Desktop Environment Setup Wizard" "$status_text" 15 72
}

# 2. Desktop Environment Selection Screen
select_desktop_environment() {
    local de_options=()
    de_options+=(
        "xfce"     "XFCE: Lightweight & traditional (Low RAM usage)"      "ON"
        "kde"      "KDE Plasma: Feature-rich & modern (Medium-High RAM)"   "OFF"
        "gnome"    "GNOME: Modern full-featured desktop (High RAM usage)" "OFF"
        "mate"     "MATE: Classic GNOME 2 fork (Low-Medium RAM)"          "OFF"
        "cinnamon" "Cinnamon: Elegant traditional layout (Medium RAM)"    "OFF"
        "lxqt"     "LXQt: Extremely lightweight Qt desktop (Very Low RAM)" "OFF"
    )

    case "$DISTRO" in
        centos|rhel|almalinux)
            # Enterprise Linux limitations
            de_options+=(
                "i3"   "i3: Lightweight tiling window manager (Minimal RAM)" "OFF"
            )
            ;;
        *)
            de_options+=(
                "budgie" "Budgie: Modern refined GNOME-based (Medium RAM)"      "OFF"
                "i3"     "i3: Lightweight X11 tiling window manager (Minimal)"  "OFF"
                "sway"   "Sway: Modern Wayland tiling window manager (Minimal)" "OFF"
            )
            ;;
    esac

    SELECTED_DE=$(tui_radiolist "Select Desktop Environment" \
        "Choose the desktop environment or window manager to install:" \
        18 76 9 "${de_options[@]}")

    if [ -z "$SELECTED_DE" ]; then
        return 1
    fi
    return 0
}

# 3. Package Profile Selection Screen
select_package_profile() {
    local profile_choice
    profile_choice=$(tui_radiolist "Package Installation Profile" \
        "Select package footprint for ${SELECTED_DE^^}:" \
        13 65 2 \
        "full"    "Standard / Full (Utilities, text editor, media tools)" "ON" \
        "minimal" "Minimal / Core (Windowing shell and essential files only)" "OFF")

    if [ -z "$profile_choice" ]; then
        return 1
    fi

    if [ "$profile_choice" = "minimal" ]; then
        MINIMAL_INSTALL="true"
    else
        MINIMAL_INSTALL="false"
    fi
    return 0
}

# 4. Display Manager Selection Screen
select_display_manager() {
    local recommended_dm="lightdm"
    case "$SELECTED_DE" in
        gnome)
            if [[ "$DISTRO" == "ubuntu" || "$DISTRO" == "debian" ]]; then
                recommended_dm="gdm3"
            else
                recommended_dm="gdm"
            fi
            ;;
        kde|lxqt)
            recommended_dm="sddm"
            ;;
        sway)
            recommended_dm="none"
            ;;
    esac

    local dm_options=()
    dm_options+=(
        "auto"    "Auto-detect recommended (${recommended_dm})" "ON"
    )

    if [[ "$DISTRO" == "ubuntu" || "$DISTRO" == "debian" ]]; then
        dm_options+=("gdm3" "GDM3: GNOME Display Manager" "OFF")
    else
        dm_options+=("gdm" "GDM: GNOME Display Manager" "OFF")
    fi

    dm_options+=(
        "sddm"    "SDDM: Simple Desktop Display Manager (KDE / Qt)" "OFF"
        "lightdm" "LightDM: Cross-desktop lightweight display manager" "OFF"
        "none"    "None: Console login (manual startx or Wayland launch)" "OFF"
    )

    SELECTED_DM=$(tui_radiolist "Select Display Manager" \
        "Choose a display login manager to handle graphical user logins:" \
        16 70 5 "${dm_options[@]}")

    if [ -z "$SELECTED_DM" ]; then
        return 1
    fi
    return 0
}

# 5. Confirmation Screen
confirm_installation() {
    local summary="Desktop Environment: ${SELECTED_DE^^}\n"
    summary+="Installation Profile: $( [ "$MINIMAL_INSTALL" = "true" ] && echo "Minimal" || echo "Standard / Full" )\n"
    summary+="Display Manager:      ${SELECTED_DM}\n"
    summary+="Systemd Target:       graphical.target (set as default)\n\n"
    summary+="Packages will be downloaded and installed. This operation may take\n"
    summary+="several minutes depending on network bandwidth and system hardware.\n\n"
    summary+="Do you wish to proceed with the installation?"

    if tui_yesno "Confirm Installation Settings" "$summary" 15 70; then
        return 0
    else
        return 1
    fi
}

# 6. Installation Execution & Log Display
execute_installation() {
    local script_dir
    script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
    local cli_script="${script_dir}/Install-Desktop-Environment.sh"

    if [ ! -f "$cli_script" ]; then
        tui_msgbox "Error" "Backend installation script not found:\n${cli_script}" 10 60
        exit 1
    fi

    local cli_args=(
        "--de" "$SELECTED_DE"
        "--dm" "$SELECTED_DM"
        "--no-reboot"
    )
    if [ "$MINIMAL_INSTALL" = "true" ]; then
        cli_args+=("--minimal")
    fi

    export DEBIAN_FRONTEND=noninteractive
    export DEBIAN_PRIORITY=critical
    export NEEDRESTART_MODE=a
    export APT_LISTCHANGES_FRONTEND=none
    export UCF_FORCE_CONFFOLD=1

    log_to_file "Initiating Desktop Environment Installation: ${SELECTED_DE^^}"

    local exit_code_file
    exit_code_file=$(mktemp)

    (
        echo "XXX"; echo "5"; echo "Initializing ${SELECTED_DE^^} environment deployment..."; echo "XXX"
        bash "$cli_script" "${cli_args[@]}" 2>&1 < /dev/null | parse_package_progress 10 85 "Installing"
        local exit_code="${PIPESTATUS[0]}"
        echo "$exit_code" > "$exit_code_file"
        if [ "$exit_code" -eq 0 ]; then
            echo "XXX"; echo "100"; echo "${SELECTED_DE^^} installation completed successfully!"; echo "XXX"
        else
            echo "XXX"; echo "99"; echo "Installation stopped with exit code: $exit_code"; echo "XXX"
        fi
    ) | "$TUI_BIN" --title "Installing Desktop Environment (${SELECTED_DE^^})" \
        --gauge "Starting installation..." 10 75 0

    stty sane 2>/dev/null || true

    local install_status
    install_status=$(cat "$exit_code_file" 2>/dev/null || echo "1")
    rm -f "$exit_code_file"

    if [ "$install_status" -eq 0 ] && grep -q "Desktop Environment Installation Completed Successfully" "$LOG_FILE" 2>/dev/null; then
        tui_msgbox "Installation Succeeded" \
            "Desktop Environment (${SELECTED_DE^^}) installed and configured successfully!\n\nDefault target has been set to graphical.target." \
            10 65
        offer_post_install_actions
    else
        tui_msgbox "Installation Warning / Notice" \
            "The installation process exited with status $install_status.\n\nPlease inspect the log file for full details:\n${LOG_FILE}" \
            12 65
        if tui_yesno "View Installation Log" "Would you like to review the installation log now?" 10 60; then
            tui_textbox "Installation Log: ${LOG_FILE}" "$LOG_FILE" 22 78
        fi
        offer_post_install_actions
    fi
}

# 7. Post-Installation Actions
offer_post_install_actions() {
    local action
    action=$(tui_menu "Post-Installation Actions" \
        "Desktop environment installation complete. What would you like to do?" \
        14 65 3 \
        "reboot"   "Reboot system now to start graphical desktop" \
        "start_dm" "Start Display Manager service immediately without reboot" \
        "shell"    "Return to shell / terminal")

    case "$action" in
        reboot)
            clear
            log "${YELLOW}Rebooting system...${NC}"
            sync
            reboot
            ;;
        start_dm)
            clear
            local target_dm="$SELECTED_DM"
            if [ "$target_dm" = "auto" ]; then
                case "$SELECTED_DE" in
                    gnome) target_dm="gdm" ;;
                    kde|lxqt) target_dm="sddm" ;;
                    *) target_dm="lightdm" ;;
                esac
            fi
            if [ "$target_dm" != "none" ]; then
                log "${GREEN}Starting display manager: ${target_dm}...${NC}"
                systemctl start "${target_dm}.service" || true
            fi
            ;;
        *)
            clear
            log "${GREEN}Installation complete! To launch the desktop later, reboot or run:${NC}"
            log "sudo systemctl start <display-manager>"
            ;;
    esac
}

# ==============================================================================
# CLI Argument Parser
# ==============================================================================
parse_args() {
    while [[ $# -gt 0 ]]; do
        case "$1" in
            --prefer-whiptail)
                PREFER_WHIPTAIL="true"
                shift
                ;;
            --prefer-dialog)
                PREFER_DIALOG="true"
                shift
                ;;
            --log-file)
                LOG_FILE="${2:-}"
                shift 2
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
        log "Example: sudo $0"
        exit 1
    fi

    detect_distro
    init_tui_backend

    # Wizard Steps
    show_welcome_screen

    while true; do
        if ! select_desktop_environment; then
            tui_msgbox "Cancelled" "Desktop environment selection was cancelled. Exiting wizard." 8 50
            exit 0
        fi

        if ! select_package_profile; then
            continue
        fi

        if ! select_display_manager; then
            continue
        fi

        if confirm_installation; then
            execute_installation
            break
        fi
    done
}

# ==============================================================================
# Script Entry Point
# ==============================================================================
main "$@"

