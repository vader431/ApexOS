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

LOG_FILE="/var/log/update-linux-os.log"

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
.\" Manpage for Update-Linux-OS-TUI.sh
.TH UPDATE_LINUX_OS_TUI 1 "September 2026" "1.0" "User Commands"
.SH NAME
Update-Linux-OS-TUI.sh \- Interactive Terminal User Interface (TUI) for updating Linux distributions
.SH SYNOPSIS
.B Update-Linux-OS-TUI.sh
.RI [ options ]
.SH DESCRIPTION
Update-Linux-OS-TUI.sh provides an interactive, menu-driven dialog interface
for maintaining, checking, and updating system packages. Built on an abstraction
layer supporting both 'dialog' and 'whiptail', it operates in any terminal or
SSH session without requiring a graphic desktop environment.
Supported distributions include Debian, Ubuntu, Fedora, RHEL, CentOS,
AlmaLinux, and Arch Linux.
.SH OPTIONS
.TP
.B \-\-prefer\-whiptail
Force usage of whiptail even if dialog is installed.
.TP
.B \-\-prefer\-dialog
Force usage of dialog (will offer to install dialog if absent).
.TP
.BI \-\-log\-file " <PATH>"
Specify custom log file location (default: /var/log/update-linux-os.log).
.TP
.B \-\-help, \-h
Display this manual page.
.SH USAGE
Run with root privileges:
.B sudo ./Update-Linux-OS-TUI.sh
.SH OUTPUT
Interactive dialog menus, scrollable logs, progress gauges, and /var/log/update-linux-os.log.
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
        VERSION_ID=$VERSION_ID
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
            log "${YELLOW}Neither 'dialog' nor 'whiptail' found.${NC}"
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

tui_checklist() {
    local title="$1"
    local text="$2"
    local height="$3"
    local width="$4"
    local list_height="$5"
    shift 5
    "$TUI_BIN" --title "$title" --checklist "$text" "$height" "$width" "$list_height" "$@" 3>&1 1>&2 2>&3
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
    local stage_label="${3:-Processing}"
    local count=0
    local esc=$'\x1b'
    shopt -s extglob

    while IFS= read -r raw_line; do
        echo "$raw_line" >> "$LOG_FILE"
        [ -n "${CURRENT_STAGE_LOG:-}" ] && echo "$raw_line" >> "$CURRENT_STAGE_LOG"

        # Fast in-process ANSI code and carriage return stripping
        local line="${raw_line//${esc}\[*([0-9;])@([a-zA-Z])/}"
        line="${line//$'\r'/}"

        local msg=""
        local pct=""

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
# Distribution System Operations
# ==============================================================================

# Modify dnf.conf for optimizations
modify_dnf_conf() {
    log_to_file "Modifying dnf.conf for optimization..."
    sed -i '/^fastestmirror=/c\fastestmirror=True' /etc/dnf/dnf.conf 2>/dev/null || echo "fastestmirror=True" >> /etc/dnf/dnf.conf
    sed -i '/^max_parallel_downloads=/c\max_parallel_downloads=10' /etc/dnf/dnf.conf 2>/dev/null || echo "max_parallel_downloads=10" >> /etc/dnf/dnf.conf
    sed -i '/^keepcache=/c\keepcache=True' /etc/dnf/dnf.conf 2>/dev/null || echo "keepcache=True" >> /etc/dnf/dnf.conf
    sed -i '/^gpgcheck=/c\gpgcheck=True' /etc/dnf/dnf.conf 2>/dev/null || echo "gpgcheck=True" >> /etc/dnf/dnf.conf
    sed -i '/^clean_requirements_on_remove=/c\clean_requirements_on_remove=True' /etc/dnf/dnf.conf 2>/dev/null || echo "clean_requirements_on_remove=True" >> /etc/dnf/dnf.conf
}

# Add necessary repositories for Red Hat-based systems
add_repositories_rhel() {
    log_to_file "Configuring RHEL/Fedora repositories..."
    if [[ "$DISTRO" != "fedora" ]]; then
        dnf install -y epel-release >> "$LOG_FILE" 2>&1 || true
    fi

    if [[ "$DISTRO" == "fedora" ]]; then
        dnf install https://mirrors.rpmfusion.org/free/fedora/rpmfusion-free-release-$(rpm -E %fedora).noarch.rpm -y >> "$LOG_FILE" 2>&1 || true
        dnf install https://mirrors.rpmfusion.org/nonfree/fedora/rpmfusion-nonfree-release-$(rpm -E %fedora).noarch.rpm -y >> "$LOG_FILE" 2>&1 || true
    else
        dnf install https://mirrors.rpmfusion.org/free/el/rpmfusion-free-release-$(rpm -E %rhel).noarch.rpm -y >> "$LOG_FILE" 2>&1 || true
        dnf install https://mirrors.rpmfusion.org/nonfree/el/rpmfusion-nonfree-release-$(rpm -E %rhel).noarch.rpm -y >> "$LOG_FILE" 2>&1 || true
        dnf install https://www.elrepo.org/elrepo-release-$(rpm -E %rhel).el$(rpm -E %rhel).elrepo.noarch.rpm -y >> "$LOG_FILE" 2>&1 || true
    fi
}

# Enable PowerTools/CRB for CentOS/RHEL/AlmaLinux
enable_powertools_crb() {
    if [[ "$DISTRO" == "centos" || "$DISTRO" == "rhel" || "$DISTRO" == "almalinux" ]]; then
        if [[ "$VERSION_ID" =~ ^8 ]]; then
            dnf config-manager --set-enabled PowerTools >> "$LOG_FILE" 2>&1 || true
        elif [[ "$VERSION_ID" =~ ^9 ]]; then
            dnf config-manager --set-enabled crb >> "$LOG_FILE" 2>&1 || true
        fi
    fi
}

# ==============================================================================
# TUI Menu Actions
# ==============================================================================

# Action 1: Full System Update
action_full_update() {
    export DEBIAN_FRONTEND=noninteractive
    export DEBIAN_PRIORITY=critical
    export NEEDRESTART_MODE=a
    export APT_LISTCHANGES_FRONTEND=none
    export UCF_FORCE_CONFFOLD=1

    local dpkg_opts=(-o Dpkg::Options::="--force-confdef" -o Dpkg::Options::="--force-confold" -o Dpkg::Use-Pty=0)

    log_to_file "Starting Action: Full System Update"

    run_full_update_stream() {
        echo "XXX"; echo "5"; echo "Stage 1/4: Refreshing package indexes..."; echo "XXX"
        case "$DISTRO" in
            ubuntu|debian)
                apt-get update -y 2>&1 < /dev/null | parse_package_progress 5 15 "Indexes"
                echo "XXX"; echo "20"; echo "Stage 2/4: Upgrading system packages..."; echo "XXX"
                apt-get upgrade -y "${dpkg_opts[@]}" 2>&1 < /dev/null | parse_package_progress 20 35 "Upgrading"
                echo "XXX"; echo "55"; echo "Stage 2/4: Performing distribution upgrade..."; echo "XXX"
                apt-get dist-upgrade -y "${dpkg_opts[@]}" 2>&1 < /dev/null | parse_package_progress 55 20 "Dist-Upgrading"
                echo "XXX"; echo "75"; echo "Stage 3/4: Removing obsolete packages..."; echo "XXX"
                apt-get autoremove -y "${dpkg_opts[@]}" 2>&1 < /dev/null | parse_package_progress 75 15 "Autoremoving"
                apt-get autoclean -y >> "$LOG_FILE" 2>&1 < /dev/null || true
                ;;
            fedora)
                modify_dnf_conf
                add_repositories_rhel
                dnf makecache -y 2>&1 < /dev/null | parse_package_progress 5 15 "Indexes"
                echo "XXX"; echo "20"; echo "Stage 2/4: Upgrading system packages..."; echo "XXX"
                dnf update -y 2>&1 < /dev/null | parse_package_progress 20 55 "Upgrading"
                echo "XXX"; echo "75"; echo "Stage 3/4: Removing obsolete packages..."; echo "XXX"
                dnf autoremove -y 2>&1 < /dev/null | parse_package_progress 75 20 "Autoremoving"
                ;;
            centos|rhel|almalinux)
                modify_dnf_conf
                add_repositories_rhel
                enable_powertools_crb
                dnf makecache -y 2>&1 < /dev/null | parse_package_progress 5 15 "Indexes"
                echo "XXX"; echo "20"; echo "Stage 2/4: Upgrading system packages..."; echo "XXX"
                dnf update -y 2>&1 < /dev/null | parse_package_progress 20 55 "Upgrading"
                echo "XXX"; echo "75"; echo "Stage 3/4: Removing obsolete packages..."; echo "XXX"
                dnf autoremove -y 2>&1 < /dev/null | parse_package_progress 75 20 "Autoremoving"
                ;;
            arch)
                pacman -Sy --noconfirm 2>&1 < /dev/null | parse_package_progress 5 15 "Indexes"
                echo "XXX"; echo "20"; echo "Stage 2/4: Upgrading system packages..."; echo "XXX"
                pacman -Su --noconfirm 2>&1 < /dev/null | parse_package_progress 20 55 "Upgrading"
                echo "XXX"; echo "75"; echo "Stage 3/4: Checking orphaned packages..."; echo "XXX"
                local orphans
                orphans=$(pacman -Qdtq 2>/dev/null || true)
                if [ -n "$orphans" ]; then
                    pacman -Rns $orphans --noconfirm 2>&1 < /dev/null | parse_package_progress 75 20 "Removing" || true
                fi
                ;;
        esac
        echo "XXX"; echo "100"; echo "Stage 4/4: System update completed successfully!"; echo "XXX"
    }

    run_full_update_stream | "$TUI_BIN" --title "System Update in Progress" \
        --gauge "Initializing package update process..." 10 75 0

    stty sane 2>/dev/null || true

    tui_msgbox "Update Completed" "Full system update and cleanup finished.\nDetails written to: $LOG_FILE" 9 60
}

# Action 2: Check Available Updates
action_check_updates() {
    local tmp_out
    tmp_out=$(mktemp)

    (
        echo "50"
        echo "XXX"
        echo "Querying available package updates for $DISTRO..."
        echo "XXX"
        case "$DISTRO" in
            ubuntu|debian)
                apt-get update -qq 2>/dev/null || true
                apt list --upgradable 2>/dev/null > "$tmp_out" || true
                ;;
            fedora|centos|rhel|almalinux)
                dnf check-update 2>/dev/null > "$tmp_out" || true
                ;;
            arch)
                if command -v checkupdates &>/dev/null; then
                    checkupdates > "$tmp_out" 2>/dev/null || true
                else
                    pacman -Qu > "$tmp_out" 2>/dev/null || true
                fi
                ;;
        esac
        echo "100"
        sleep 1
    ) | "$TUI_BIN" --title "Checking Updates" --gauge "Fetching upgradable package list..." 8 65 0

    if [ ! -s "$tmp_out" ] || grep -q "^Listing... Done$" "$tmp_out"; then
        tui_msgbox "Up to Date" "Your system packages are fully up-to-date!\nNo pending updates found." 8 50
    else
        tui_textbox "Available Updates" "$tmp_out" 22 75
    fi
    rm -f "$tmp_out"
}

# Action 3: Selective Update Checklist
action_selective_update() {
    local choices
    choices=$(tui_checklist "Selective Update Options" \
        "Select the update actions to execute:" 16 65 6 \
        "REFRESH" "Refresh package repository indexes" "ON" \
        "UPGRADE" "Upgrade existing installed packages" "ON" \
        "DIST_UPGRADE" "Kernel and full distribution upgrade" "OFF" \
        "AUTOREMOVE" "Remove orphaned/unused dependencies" "ON" \
        "CLEAN" "Purge downloaded package cache files" "OFF" \
        "OPTIMIZE" "Apply DNF download optimizations (RHEL/Fedora)" "OFF")

    if [ -z "$choices" ]; then
        return 0
    fi

    log_to_file "Executing selective updates: $choices"

    export DEBIAN_FRONTEND=noninteractive
    export DEBIAN_PRIORITY=critical
    export NEEDRESTART_MODE=a
    export APT_LISTCHANGES_FRONTEND=none
    export UCF_FORCE_CONFFOLD=1

    local dpkg_opts=(-o Dpkg::Options::="--force-confdef" -o Dpkg::Options::="--force-confold" -o Dpkg::Use-Pty=0)

    local tmp_log
    tmp_log=$(mktemp)
    export CURRENT_STAGE_LOG="$tmp_log"

    run_selective_stream() {
        echo "XXX"; echo "5"; echo "Preparing selected update operations..."; echo "XXX"
        for choice in $choices; do
            choice=$(echo "$choice" | tr -d '"')
            case "$choice" in
                OPTIMIZE)
                    echo "XXX"; echo "15"; echo "Applying DNF optimizations..."; echo "XXX"
                    if [[ "$DISTRO" =~ ^(fedora|centos|rhel|almalinux)$ ]]; then
                        modify_dnf_conf
                    fi
                    ;;
                REFRESH)
                    echo "XXX"; echo "20"; echo "Refreshing repository indexes..."; echo "XXX"
                    case "$DISTRO" in
                        ubuntu|debian) apt-get update -y 2>&1 < /dev/null | parse_package_progress 20 20 "Indexes" ;;
                        fedora|centos|rhel|almalinux) dnf makecache -y 2>&1 < /dev/null | parse_package_progress 20 20 "Indexes" ;;
                        arch) pacman -Sy --noconfirm 2>&1 < /dev/null | parse_package_progress 20 20 "Indexes" ;;
                    esac
                    ;;
                UPGRADE)
                    echo "XXX"; echo "40"; echo "Upgrading system packages..."; echo "XXX"
                    case "$DISTRO" in
                        ubuntu|debian) apt-get upgrade -y "${dpkg_opts[@]}" 2>&1 < /dev/null | parse_package_progress 40 25 "Upgrading" ;;
                        fedora|centos|rhel|almalinux) dnf upgrade -y 2>&1 < /dev/null | parse_package_progress 40 25 "Upgrading" ;;
                        arch) pacman -Su --noconfirm 2>&1 < /dev/null | parse_package_progress 40 25 "Upgrading" ;;
                    esac
                    ;;
                DIST_UPGRADE)
                    echo "XXX"; echo "65"; echo "Performing distribution upgrade..."; echo "XXX"
                    case "$DISTRO" in
                        ubuntu|debian) apt-get dist-upgrade -y "${dpkg_opts[@]}" 2>&1 < /dev/null | parse_package_progress 65 20 "Dist-Upgrade" ;;
                        fedora|centos|rhel|almalinux) dnf upgrade --refresh -y 2>&1 < /dev/null | parse_package_progress 65 20 "Dist-Upgrade" ;;
                        arch) pacman -Syu --noconfirm 2>&1 < /dev/null | parse_package_progress 65 20 "Dist-Upgrade" ;;
                    esac
                    ;;
                AUTOREMOVE)
                    echo "XXX"; echo "85"; echo "Removing unused dependencies..."; echo "XXX"
                    case "$DISTRO" in
                        ubuntu|debian) apt-get autoremove -y "${dpkg_opts[@]}" 2>&1 < /dev/null | parse_package_progress 85 10 "Autoremoving" ;;
                        fedora|centos|rhel|almalinux) dnf autoremove -y 2>&1 < /dev/null | parse_package_progress 85 10 "Autoremoving" ;;
                        arch)
                            local orphans
                            orphans=$(pacman -Qdtq 2>/dev/null || true)
                            [ -n "$orphans" ] && pacman -Rns $orphans --noconfirm 2>&1 < /dev/null | parse_package_progress 85 10 "Removing" || true
                            ;;
                    esac
                    ;;
                CLEAN)
                    echo "XXX"; echo "95"; echo "Purging package cache..."; echo "XXX"
                    case "$DISTRO" in
                        ubuntu|debian) apt-get clean >> "$LOG_FILE" 2>&1 ;;
                        fedora|centos|rhel|almalinux) dnf clean all >> "$LOG_FILE" 2>&1 ;;
                        arch) pacman -Sc --noconfirm >> "$LOG_FILE" 2>&1 ;;
                    esac
                    ;;
            esac
        done
        echo "XXX"; echo "100"; echo "Selected operations completed!"; echo "XXX"
    }

    run_selective_stream | "$TUI_BIN" --title "Selective Update in Progress" \
        --gauge "Processing selected actions..." 10 75 0

    stty sane 2>/dev/null || true
    unset CURRENT_STAGE_LOG

    cat "$tmp_log" >> "$LOG_FILE"
    tui_textbox "Execution Result" "$tmp_log" 20 75
    rm -f "$tmp_log"
}

# Action 4: Repository Management & Mainline Kernel
action_repo_options() {
    case "$DISTRO" in
        fedora|centos|rhel|almalinux)
            local repo_choice
            repo_choice=$(tui_menu "Repository & Kernel Configuration" \
                "Select a repository configuration task:" 14 65 4 \
                "1" "Enable EPEL and RPM Fusion repositories" \
                "2" "Enable PowerTools / CRB repository" \
                "3" "Install Mainline Kernel (kernel-ml via ELRepo)" \
                "4" "Apply DNF performance optimizations")

            case "$repo_choice" in
                1)
                    add_repositories_rhel
                    tui_msgbox "Repositories" "EPEL and RPM Fusion repositories configured." 8 55
                    ;;
                2)
                    enable_powertools_crb
                    tui_msgbox "PowerTools/CRB" "PowerTools/CRB configuration applied." 8 55
                    ;;
                3)
                    if [ "$DISTRO" != "fedora" ]; then
                        if tui_yesno "Install Mainline Kernel" "Install latest mainline kernel (kernel-ml) from ELRepo?"; then
                            dnf --enablerepo=elrepo-kernel install kernel-ml -y >> "$LOG_FILE" 2>&1
                            tui_msgbox "Kernel-ML" "Mainline kernel installed successfully." 8 50
                        fi
                    else
                        tui_msgbox "Kernel-ML" "ELRepo kernel-ml is not intended for Fedora." 8 55
                    fi
                    ;;
                4)
                    modify_dnf_conf
                    tui_msgbox "DNF Optimization" "Fastestmirror and parallel downloads enabled." 8 55
                    ;;
            esac
            ;;
        ubuntu|debian)
            local deb_choice
            deb_choice=$(tui_menu "Debian/Ubuntu Repositories" \
                "Select a repository action:" 12 60 2 \
                "1" "Enable universe & multiverse components" \
                "2" "Update APT package lists")
            case "$deb_choice" in
                1)
                    if command -v add-apt-repository &>/dev/null; then
                        add-apt-repository -y universe >> "$LOG_FILE" 2>&1 || true
                        add-apt-repository -y multiverse >> "$LOG_FILE" 2>&1 || true
                        tui_msgbox "Repositories" "Universe and Multiverse enabled." 8 45
                    else
                        tui_msgbox "Error" "add-apt-repository tool not installed." 8 45
                    fi
                    ;;
                2)
                    apt-get update -y >> "$LOG_FILE" 2>&1
                    tui_msgbox "Repositories" "APT indexes refreshed." 8 45
                    ;;
            esac
            ;;
        arch)
            tui_msgbox "Arch Repositories" "Arch Linux manages official repositories via /etc/pacman.conf.\nPacman mirrors can be ranked via 'reflector'." 9 60
            ;;
    esac
}

# Action 5: Clean Cache & Storage
action_clean_storage() {
    if tui_yesno "Clean Package Storage" "Purge package manager caches and obsolete archives?"; then
        case "$DISTRO" in
            ubuntu|debian)
                apt-get clean >> "$LOG_FILE" 2>&1
                apt-get autoclean >> "$LOG_FILE" 2>&1
                ;;
            fedora|centos|rhel|almalinux)
                dnf clean all >> "$LOG_FILE" 2>&1
                ;;
            arch)
                pacman -Sc --noconfirm >> "$LOG_FILE" 2>&1
                ;;
        esac
        tui_msgbox "Storage Cleaned" "Package manager cache purge completed." 8 50
    fi
}

# Action 6: View Update Log
action_view_log() {
    if [ -f "$LOG_FILE" ]; then
        tui_textbox "Update Log: $LOG_FILE" "$LOG_FILE" 22 78
    else
        tui_msgbox "Log File" "No log file found at $LOG_FILE yet." 8 50
    fi
}

# Action 7: Reboot Assessment
action_reboot() {
    local reboot_needed=false
    local reason=""

    if [ -f /var/run/reboot-required ]; then
        reboot_needed=true
        reason="/var/run/reboot-required is present"
    fi

    if command -v needs-restarting &>/dev/null; then
        if ! needs-restarting -r &>/dev/null; then
            reboot_needed=true
            reason="Core services/kernel updated (needs-restarting -r)"
        fi
    fi

    local msg="Current Running Kernel: $(uname -r)\n\n"
    if [ "$reboot_needed" = "true" ]; then
        msg+="Reboot Status: REBOOT RECOMMENDED\nReason: $reason\n\nDo you want to reboot now?"
        if tui_yesno "Reboot System" "$msg" 12 60; then
            reboot
        fi
    else
        msg+="Reboot Status: NO REBOOT REQUIRED\nSystem is running the active kernel version.\n\nDo you still wish to reboot?"
        if tui_yesno "Reboot System" "$msg" 12 60; then
            reboot
        fi
    fi
}

# ==============================================================================
# Main Interactive Dashboard Loop
# ==============================================================================
run_dashboard() {
    local running_kernel
    running_kernel=$(uname -r)
    local uptime_str
    uptime_str=$(uptime -p 2>/dev/null || uptime | awk '{print $3,$4}')

    while true; do
        local banner="System: $DISTRO_NAME | Kernel: $running_kernel | Uptime: $uptime_str\nBackend: $TUI_BIN | Log: $LOG_FILE"
        local choice
        choice=$(tui_menu "Linux OS Update Manager (TUI)" "$banner" 18 72 7 \
            "1" "Full System Update (Sync, Upgrade & Autoremove)" \
            "2" "Check Available Updates (Inspect Upgradable Packages)" \
            "3" "Selective Update (Custom Component Checklist)" \
            "4" "Repository & Kernel Configuration" \
            "5" "Clean Package Cache & Reclaim Disk Space" \
            "6" "View Update Log History" \
            "7" "Reboot Assessment & System Reboot" \
            "8" "Exit to Shell")

        case "$choice" in
            1) action_full_update ;;
            2) action_check_updates ;;
            3) action_selective_update ;;
            4) action_repo_options ;;
            5) action_clean_storage ;;
            6) action_view_log ;;
            7) action_reboot ;;
            8|"") break ;;
        esac
    done
}

# ==============================================================================
# Main Controller
# ==============================================================================
main() {
    PREFER_WHIPTAIL=false
    PREFER_DIALOG=false

    while [[ $# -gt 0 ]]; do
        case "$1" in
            --prefer-whiptail)
                PREFER_WHIPTAIL=true
                shift
                ;;
            --prefer-dialog)
                PREFER_DIALOG=true
                shift
                ;;
            --log-file)
                LOG_FILE="${2:-$LOG_FILE}"
                shift 2
                ;;
            --help|-h)
                show_man_page
                exit 0
                ;;
            *)
                log "${RED}Unknown option: $1${NC}"
                log "Run with --help for usage information."
                exit 1
                ;;
        esac
    done

    # Enforce root privileges
    if [ "${EUID:-$(id -u)}" -ne 0 ] && [ "${ALLOW_NON_ROOT:-}" != "1" ]; then
        log "${RED}Please run the script as root.${NC}"
        exit 1
    fi

    detect_distro
    init_tui_backend
    run_dashboard

    log "${GREEN}Exited Update-Linux-OS-TUI. Goodbye!${NC}"
}

# ==============================================================================
# CLI Dispatcher
# ==============================================================================
if [[ "${1:-}" == "--help" || "${1:-}" == "-h" ]]; then
    show_man_page
else
    main "$@"
fi

