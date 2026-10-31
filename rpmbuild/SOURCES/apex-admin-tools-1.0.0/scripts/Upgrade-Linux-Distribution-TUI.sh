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

LOG_FILE="/var/log/upgrade-linux-distribution.log"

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
.\" Manpage for Upgrade-Linux-Distribution-TUI.sh
.TH UPGRADE_LINUX_DISTRIBUTION_TUI 1 "September 2026" "1.0" "User Commands"
.SH NAME
Upgrade-Linux-Distribution-TUI.sh \- Interactive Terminal User Interface (TUI) for major Linux distribution upgrades
.SH SYNOPSIS
.B Upgrade-Linux-Distribution-TUI.sh
.RI [ options ]
.SH DESCRIPTION
Upgrade-Linux-Distribution-TUI.sh provides a menu-driven, dialog-based terminal
interface for safely planning, inspecting, and executing major distribution release
upgrades. Built on a dual-compatibility abstraction layer supporting both
'dialog' and 'whiptail', it runs inside any terminal or SSH session.
Supported distributions include Debian, Ubuntu, Fedora, RHEL/CentOS/AlmaLinux,
and Arch Linux.
.SH OPTIONS
.TP
.B \-\-prefer\-whiptail
Force usage of whiptail even if dialog is installed.
.TP
.B \-\-prefer\-dialog
Force usage of dialog (will offer to install dialog if absent).
.TP
.BI \-\-log\-file " <PATH>"
Specify custom log file location (default: /var/log/upgrade-linux-distribution.log).
.TP
.B \-\-help, \-h
Display this manual page.
.SH USAGE
Run with root privileges:
.B sudo ./Upgrade-Linux-Distribution-TUI.sh
.SH OUTPUT
Interactive dialog menus, pre-flight safety reports, and /var/log/upgrade-linux-distribution.log.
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

tui_inputbox() {
    local title="$1"
    local text="$2"
    local default_val="$3"
    local height="${4:-10}"
    local width="${5:-60}"
    "$TUI_BIN" --title "$title" --inputbox "$text" "$height" "$width" "$default_val" 3>&1 1>&2 2>&3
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
    local stage_label="${3:-Upgrading}"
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

        # 1. High-level Milestone progress from upgrade engine
        if [[ "$line" =~ (Preparing[[:space:]]+.*upgrade|Starting[[:space:]]+Linux[[:space:]]+Distribution) ]]; then
            msg="Initializing release upgrade engine..."
            pct=$(( phase_base + 3 ))
        elif [[ "$line" =~ (Updating[[:space:]]+archlinux-keyring|Refreshing[[:space:]]+keyring) ]]; then
            msg="Refreshing distribution keyring..."
            pct=$(( phase_base + 6 ))
        elif [[ "$line" =~ (Updating[[:space:]]+current|Synchronizing[[:space:]]+all[[:space:]]+packages|Applying[[:space:]]+latest[[:space:]]+updates|Checking[[:space:]]+for[[:space:]]+available[[:space:]]+Ubuntu) ]]; then
            msg="Synchronizing release repositories..."
            pct=$(( phase_base + 10 ))
        elif [[ "$line" =~ (Step[[:space:]]+1/5|Updating[[:space:]]+current[[:space:]]+packages) ]]; then
            msg="Step 1/5: Updating current packages..."
            pct=$(( phase_base + 12 ))
        elif [[ "$line" =~ (Step[[:space:]]+2/5|Backing[[:space:]]+up[[:space:]]+APT) ]]; then
            msg="Step 2/5: Backing up APT sources..."
            pct=$(( phase_base + 18 ))
        elif [[ "$line" =~ (Step[[:space:]]+3/5|Updating[[:space:]]+APT[[:space:]]+sources) ]]; then
            msg="Step 3/5: Updating sources for target release..."
            pct=$(( phase_base + 24 ))
        elif [[ "$line" =~ (Step[[:space:]]+4/5|Fetching[[:space:]]+new[[:space:]]+release[[:space:]]+index) ]]; then
            msg="Step 4/5: Fetching release index..."
            pct=$(( phase_base + 30 ))
        elif [[ "$line" =~ (Stage[[:space:]]+4a|minimal[[:space:]]+package[[:space:]]+upgrade) ]]; then
            msg="Stage 4a: Minimal package upgrade..."
            pct=$(( phase_base + 40 ))
        elif [[ "$line" =~ (Stage[[:space:]]+4b|full[[:space:]]+distribution[[:space:]]+upgrade) ]]; then
            msg="Stage 4b: Full distribution upgrade..."
            pct=$(( phase_base + 60 ))
        elif [[ "$line" =~ (Step[[:space:]]+5/5|Removing[[:space:]]+orphaned[[:space:]]+and[[:space:]]+obsolete) ]]; then
            msg="Step 5/5: Removing obsolete packages..."
            pct=$(( phase_base + 90 ))
        elif [[ "$line" =~ (Calculating[[:space:]]+the[[:space:]]+changes) ]]; then
            msg="Calculating package dependencies & changes..."
            pct=$(( phase_base + 22 ))
        elif [[ "$line" =~ (Downloading[[:space:]]+packages[[:space:]]+for|Starting[[:space:]]+Arch[[:space:]]+Linux|Executing[[:space:]]+Ubuntu[[:space:]]+do-release-upgrade) ]]; then
            msg="Downloading release upgrade packages..."
            pct=$(( phase_base + 26 ))
        elif [[ "$line" =~ (Checking[[:space:]]+for[[:space:]]+configuration|Checking[[:space:]]+orphaned|Searching[[:space:]]+for[[:space:]]+obsolete) ]]; then
            msg="Checking package configuration merges..."
            pct=$(( phase_base + phase_span - 5 ))
        elif [[ "$line" =~ (Packages[[:space:]]+downloaded[[:space:]]+successfully|system[[:space:]]+upgrade[[:space:]]+completed|System[[:space:]]+upgrade[[:space:]]+is[[:space:]]+complete) ]]; then
            msg="Upgrade operations completed successfully!"
            pct=$(( phase_base + phase_span ))
        fi

        # 2. Distribution-specific package manager output parsing
        if [ -z "$msg" ]; then
            case "$DISTRO" in
                ubuntu|debian)
                    if [[ "$line" =~ [fF]etched[[:space:]]+([^[:space:]]+)[[:space:]]+\(([0-9]+)/100\) ]]; then
                        local pkg="${BASH_REMATCH[1]##*/}"
                        local pct_val="${BASH_REMATCH[2]}"
                        msg="Fetched: ${pkg} (${pct_val}%)"
                        [ "$pct_val" -gt 0 ] && pct=$(( phase_base + (pct_val * (phase_span / 2)) / 100 ))
                    elif [[ "$line" =~ [fF]etched[[:space:]]+([^[:space:]]+) ]]; then
                        local pkg="${BASH_REMATCH[1]##*/}"
                        ((count++)) || true
                        msg="Fetched: ${pkg}"
                        pct=$(( phase_base + (count * 2) % (phase_span / 2) ))
                    elif [[ "$line" =~ Get:[[:space:]]*([0-9]+) ]]; then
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
# Pre-Flight Safety Functions (TUI Adaptations)
# ==============================================================================
run_preflight_tui() {
    local root_free_mb
    root_free_mb=$(df -BM / | awk 'NR==2 {gsub("M",""); print $4}')
    local boot_free_mb
    boot_free_mb=$(df -BM /boot | awk 'NR==2 {gsub("M",""); print $4}')

    local session_status="PASS: Local session"
    if [ -n "${SSH_CONNECTION:-}" ] || [ -n "${SSH_TTY:-}" ]; then
        if [ -n "${TMUX:-}" ] || [ -n "${STY:-}" ]; then
            session_status="PASS: SSH inside multiplexer (${TMUX:+tmux}${STY:+screen})"
        else
            session_status="WARN: Raw SSH session (recommend tmux/screen)"
        fi
    fi

    local disk_root_status="PASS"
    [ "$root_free_mb" -lt 5000 ] && disk_root_status="FAIL (<5GB)"

    local disk_boot_status="PASS"
    [ "$boot_free_mb" -lt 150 ] && disk_boot_status="FAIL (<150MB)"

    local pkg_status="PASS: Consistent"
    case "$DISTRO" in
        ubuntu|debian)
            if ! dpkg --audit &>/dev/null; then
                pkg_status="WARN: Unconfigured packages"
            fi
            ;;
        arch)
            if [ -f /var/lib/pacman/db.lck ]; then
                pkg_status="FAIL: Lock file present"
            fi
            ;;
    esac

    local summary="Pre-Flight Safety Assessment Results:\n\n"
    summary+="  1. Root Privilege:      PASS (UID 0)\n"
    summary+="  2. Session Safety:      $session_status\n"
    summary+="  3. Root Disk (/):       $disk_root_status (${root_free_mb}MB free)\n"
    summary+="  4. Boot Disk (/boot):   $disk_boot_status (${boot_free_mb}MB free)\n"
    summary+="  5. Package Database:    $pkg_status\n\n"

    if [ "$disk_root_status" != "PASS" ] || [ "$disk_boot_status" != "PASS" ]; then
        summary+="Result: CRITICAL INSUFFICIENT DISK SPACE. Upgrade blocked."
        tui_msgbox "Pre-Flight Check Failed" "$summary" 16 70
        return 1
    fi

    tui_msgbox "Pre-Flight Check Report" "$summary" 16 70
    return 0
}

# ==============================================================================
# TUI Menu Actions
# ==============================================================================

# Action 1: Execute Distribution Release Upgrade
action_execute_upgrade() {
    if ! run_preflight_tui; then
        return 1
    fi

    if ! tui_yesno "Confirm Backup Status" \
        "IMPORTANT: Major distribution upgrades replace core libraries, kernels,\nand system software.\n\nDo you have an active system backup or VM snapshot ready?"; then
        tui_msgbox "Upgrade Cancelled" "Please ensure you have active backups before upgrading." 8 55
        return 0
    fi

    local script_dir
    script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
    local cli_script="${script_dir}/Upgrade-Linux-Distribution.sh"

    if [ ! -f "$cli_script" ]; then
        tui_msgbox "Error" "Core upgrade engine script not found at:\n$cli_script" 8 60
        return 1
    fi

    local target_args=()
    local target_desc="Default distribution channel"
    if [ "$DISTRO" = "ubuntu" ]; then
        local ub_mode
        ub_mode=$(tui_menu "Ubuntu Upgrade Channel & Mode" \
            "Select the release upgrade method for ${DISTRO_NAME}:\n\n(Tip: Native APT provides direct upgrade to the target codename with full stream logs)" \
            16 72 4 \
            "1" "Native APT Upgrade (Direct to target codename, e.g. noble)" \
            "2" "Official LTS Channel (Prompt=lts via do-release-upgrade)" \
            "3" "Official Normal Channel (Prompt=normal via do-release-upgrade)" \
            "4" "Development Release (do-release-upgrade -d)")
        local menu_ret=$?
        if [ $menu_ret -ne 0 ] || [ -z "$ub_mode" ]; then
            tui_msgbox "Upgrade Cancelled" "Release channel selection was cancelled." 8 50
            return 0
        fi

        case "$ub_mode" in
            1)
                local default_target=""
                case "${VERSION_CODENAME:-}" in
                    bionic)   default_target="focal" ;;
                    focal)    default_target="jammy" ;;
                    jammy)    default_target="noble" ;;
                    noble)    default_target="oracular" ;;
                    oracular) default_target="plucky" ;;
                    plucky)   default_target="resolute" ;;
                    *)        default_target="noble" ;;
                esac
                local user_target
                user_target=$(tui_inputbox "Target Ubuntu Codename" \
                    "Enter the target Ubuntu release codename (e.g. jammy, noble, oracular, plucky):" "$default_target")
                if [ $? -ne 0 ] || [ -z "$user_target" ]; then
                    tui_msgbox "Upgrade Cancelled" "Target codename entry was cancelled." 8 50
                    return 0
                fi
                target_args=(--target-ver "$user_target" --native-apt)
                target_desc="Native APT Upgrade -> $user_target"
                ;;
            2)
                target_args=(--prompt-lts)
                target_desc="Official LTS Channel (Prompt=lts)"
                ;;
            3)
                target_args=(--prompt-normal)
                target_desc="Official Normal Channel (Prompt=normal)"
                ;;
            4)
                target_args=(--devel)
                target_desc="Development / Early Release (-d)"
                ;;
        esac
    elif [ "$DISTRO" = "debian" ] || [ "$DISTRO" = "fedora" ]; then
        local default_target=""
        case "$DISTRO" in
            debian)
                case "${VERSION_CODENAME:-}" in
                    bullseye) default_target="bookworm" ;;
                    bookworm) default_target="trixie" ;;
                    trixie)   default_target="forky" ;;
                    *)        default_target="bookworm" ;;
                esac
                ;;
            fedora)
                local cur_num
                cur_num=$(echo "${VERSION_ID:-}" | grep -oP '^[0-9]+' || true)
                [ -z "$cur_num" ] && cur_num=40
                default_target=$((cur_num + 1))
                ;;
        esac

        local user_target
        user_target=$(tui_inputbox "Target Release Version" \
            "Confirm or enter the target major release version/codename for ${DISTRO_NAME}:" "$default_target")
        local input_ret=$?

        if [ $input_ret -ne 0 ] || [ -z "$user_target" ]; then
            tui_msgbox "Upgrade Cancelled" "Target version selection was cancelled." 8 50
            return 0
        fi

        target_args=(--target-ver "$user_target")
        target_desc="Target Release: $user_target"
    fi

    if ! tui_yesno "Confirm System Upgrade" \
        "Are you ready to initiate the distribution upgrade for ${DISTRO_NAME}?\n\nDetails:\n - Mode: Distribution Major Upgrade\n - Target: ${target_desc}\n - Log File: ${LOG_FILE}\n\nPackage operations will run in background and display live progress." 14 68; then
        tui_msgbox "Upgrade Cancelled" "System upgrade was cancelled by user." 8 50
        return 0
    fi

    log_to_file "Initiating distribution upgrade from TUI with args: ${target_args[*]:-none}"

    local exit_code_file
    exit_code_file=$(mktemp)

    (
        echo "XXX"; echo "5"; echo "Stage 1/3: Initializing Distribution Upgrade Engine..."; echo "XXX"
        export PYTHONUNBUFFERED=1
        bash "$cli_script" --skip-tmux-warn --non-interactive "${target_args[@]}" 2>&1 < /dev/null | parse_package_progress 5 90 "Upgrading"
        local cli_exit=${PIPESTATUS[0]}
        echo "$cli_exit" > "$exit_code_file"
        if [ "$cli_exit" -eq 0 ]; then
            echo "XXX"; echo "100"; echo "Upgrade operations completed successfully!"; echo "XXX"
        else
            echo "XXX"; echo "100"; echo "Upgrade operations stopped with error (exit code: $cli_exit)"; echo "XXX"
        fi
    ) | "$TUI_BIN" --title "Distribution Release Upgrade (${DISTRO_NAME})" \
        --gauge "Preparing system upgrade..." 10 75 0

    stty sane 2>/dev/null || true

    local upgrade_status
    upgrade_status=$(cat "$exit_code_file" 2>/dev/null || echo "1")
    rm -f "$exit_code_file"

    if [ "$upgrade_status" -ne 0 ]; then
        if tui_yesno "Upgrade Error Encountered" \
            "The distribution upgrade process exited with error status ($upgrade_status).\n\nWould you like to inspect the upgrade log file now to investigate?" 12 65; then
            tui_textbox "Upgrade Error Log" "$LOG_FILE" 22 78
        fi
        return 1
    fi

    if [ "$DISTRO" = "fedora" ]; then
        if tui_yesno "Fedora Upgrade Packages Staged" \
            "All packages for Fedora have been successfully downloaded and verified!\n\nTo finalize the upgrade, Fedora requires an offline system reboot via:\n  dnf system-upgrade reboot\n\nWould you like to trigger 'dnf system-upgrade reboot' now?" 14 68; then
            log_to_file "User approved dnf system-upgrade reboot."
            dnf system-upgrade reboot
        else
            tui_msgbox "Upgrade Staged" \
                "Fedora packages are staged. When ready, finalize the upgrade by running:\n\n  sudo dnf system-upgrade reboot" 10 65
        fi
    else
        tui_msgbox "Upgrade Complete" \
            "The distribution release upgrade process completed successfully!\n\nNext, checking whether a system reboot is recommended..." 9 62
        action_reboot
    fi
}

# Action 2: Run Pre-Flight Health & Safety Audit
action_run_audit() {
    run_preflight_tui
}

# Action 3: Inspect Available Release Channels
action_check_channels() {
    local tmp_out
    tmp_out=$(mktemp)

    case "$DISTRO" in
        ubuntu)
            local current_prompt="unknown"
            if [ -f /etc/update-manager/release-upgrades ]; then
                current_prompt=$(grep -E '^[[:space:]]*Prompt=' /etc/update-manager/release-upgrades | cut -d= -f2 | tr -d ' ' || echo "unknown")
            fi
            echo "Current Ubuntu Release: ${DISTRO_NAME:-Ubuntu} (${VERSION_CODENAME:-unknown})" > "$tmp_out"
            echo "Release Channel Setting: Prompt=${current_prompt} (/etc/update-manager/release-upgrades)" >> "$tmp_out"
            echo "" >> "$tmp_out"
            echo "--- Channel 1: Standard Release Check (do-release-upgrade -c) ---" >> "$tmp_out"
            if command -v do-release-upgrade &>/dev/null; then
                do-release-upgrade -c 2>&1 >> "$tmp_out" || true
            else
                echo "ubuntu-release-upgrader-core is not currently installed." >> "$tmp_out"
            fi
            echo "" >> "$tmp_out"
            echo "--- Channel 2: Development / Early Check (do-release-upgrade -c -d) ---" >> "$tmp_out"
            if command -v do-release-upgrade &>/dev/null; then
                do-release-upgrade -c -d 2>&1 >> "$tmp_out" || true
            fi
            echo "" >> "$tmp_out"
            echo "--- Channel 3: Native APT Direct Migration Paths ---" >> "$tmp_out"
            echo "  - Ubuntu 20.04 (focal)    -> Ubuntu 22.04 (jammy)" >> "$tmp_out"
            echo "  - Ubuntu 22.04 (jammy)    -> Ubuntu 24.04 (noble)" >> "$tmp_out"
            echo "  - Ubuntu 24.04 (noble)    -> Ubuntu 24.10 (oracular)" >> "$tmp_out"
            echo "  - Ubuntu 24.10 (oracular) -> Ubuntu 25.04 (plucky)" >> "$tmp_out"
            echo "" >> "$tmp_out"
            echo "LTS Lifecycle Notice:" >> "$tmp_out"
            echo "  When Prompt=lts, Ubuntu holds back major upgrades until the first point release" >> "$tmp_out"
            echo "  (e.g., 24.04.1) is released. If Prompt=lts reports 'no release found', you can" >> "$tmp_out"
            echo "  select 'Native APT Upgrade' or 'Normal Channel' in the upgrade menu." >> "$tmp_out"
            ;;
        debian)
            echo "Current Debian Release: ${VERSION_ID:-unknown} (${VERSION_CODENAME:-unknown})" > "$tmp_out"
            echo "" >> "$tmp_out"
            echo "Debian Standard Upgrade Lifecycle Paths:" >> "$tmp_out"
            echo "  - Debian 11 (bullseye) -> Debian 12 (bookworm)" >> "$tmp_out"
            echo "  - Debian 12 (bookworm) -> Debian 13 (trixie)" >> "$tmp_out"
            echo "  - Debian 13 (trixie)   -> Debian 14 (forky)" >> "$tmp_out"
            ;;
        fedora)
            local cur_fedora_num
            cur_fedora_num=$(echo "${VERSION_ID:-}" | grep -oP '^[0-9]+' || true)
            local next_fedora="Rawhide"
            if [ -n "$cur_fedora_num" ]; then
                next_fedora="$((cur_fedora_num + 1))"
            fi
            echo "Current Fedora Release: ${VERSION_ID:-unknown}" > "$tmp_out"
            echo "Next Upstream Release:  $next_fedora" >> "$tmp_out"
            echo "" >> "$tmp_out"
            echo "Upgrade plugin status: dnf-command(system-upgrade)" >> "$tmp_out"
            ;;
        centos|rhel|almalinux)
            echo "Current Enterprise Linux Release: $VERSION_ID" > "$tmp_out"
            echo "Cross-major upgrades (e.g. EL8 -> EL9) are supported via ELevate/Leapp." >> "$tmp_out"
            if command -v leapp &>/dev/null; then
                echo "Leapp status: INSTALLED" >> "$tmp_out"
            else
                echo "Leapp status: NOT INSTALLED (will be installed during upgrade)" >> "$tmp_out"
            fi
            ;;
        arch)
            echo "Arch Linux Distribution Release Model: Rolling Release" > "$tmp_out"
            echo "Current Kernel: $(uname -r)" >> "$tmp_out"
            echo "Arch releases updates continuously via official repositories." >> "$tmp_out"
            ;;
    esac

    tui_textbox "Available Release Channels" "$tmp_out" 16 70
    rm -f "$tmp_out"
}

# Action 4: View Log History
action_view_log() {
    if [ -f "$LOG_FILE" ]; then
        tui_textbox "Upgrade Log: $LOG_FILE" "$LOG_FILE" 22 78
    else
        tui_msgbox "Log History" "No upgrade log file found at $LOG_FILE yet." 8 50
    fi
}

# Action 5: Reboot Assessment & Orchestration
action_reboot() {
    local reboot_needed=false
    local reason=""
    local is_fedora_staged=false

    if [ -f /var/run/reboot-required ]; then
        reboot_needed=true
        reason="/var/run/reboot-required is present"
    fi

    if command -v needs-restarting &>/dev/null; then
        if ! needs-restarting -r &>/dev/null; then
            reboot_needed=true
            reason="Core services or kernel updated (needs-restarting -r)"
        fi
    fi

    if [ "$DISTRO" = "fedora" ] && ( [ -d /var/lib/dnf/system-upgrade ] || [ -d /var/lib/system-upgrade ] ); then
        reboot_needed=true
        is_fedora_staged=true
        reason="Fedora system-upgrade packages staged for offline installation"
    fi

    local msg="Current Running Kernel: $(uname -r)\n\n"
    if [ "$reboot_needed" = "true" ]; then
        msg+="Reboot Status: REBOOT RECOMMENDED\nReason: $reason\n\n"
        if [ "$is_fedora_staged" = "true" ]; then
            msg+="Selecting 'Yes' will trigger: 'dnf system-upgrade reboot' to execute offline upgrade.\n\nDo you want to proceed?"
        else
            msg+="Do you want to reboot the system now?"
        fi

        if tui_yesno "Reboot System" "$msg" 13 65; then
            if [ "$is_fedora_staged" = "true" ]; then
                dnf system-upgrade reboot
            else
                reboot
            fi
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
        choice=$(tui_menu "Linux Distribution Upgrade Manager (TUI)" "$banner" 16 72 6 \
            "1" "Run Major Distribution Release Upgrade" \
            "2" "Run Pre-Flight Safety & Health Audit (Check-Only)" \
            "3" "Inspect Available Release Upgrade Channels" \
            "4" "View Distribution Upgrade Log History" \
            "5" "Reboot Assessment & System Reboot" \
            "6" "Exit to Shell")

        case "$choice" in
            1) action_execute_upgrade ;;
            2) action_run_audit ;;
            3) action_check_channels ;;
            4) action_view_log ;;
            5) action_reboot ;;
            6|"") break ;;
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

    log "${GREEN}Exited Upgrade-Linux-Distribution-TUI. Goodbye!${NC}"
}

# ==============================================================================
# CLI Dispatcher
# ==============================================================================
if [[ "${1:-}" == "--help" || "${1:-}" == "-h" ]]; then
    show_man_page
else
    main "$@"
fi
