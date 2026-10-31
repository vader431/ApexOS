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

LOG_FILE="/var/log/install-gitlab.log"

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
.\" Manpage for Install-GitLab-TUI.sh
.TH INSTALL_GITLAB_TUI 1 "October 2026" "1.0" "User Commands"
.SH NAME
Install-GitLab-TUI.sh \- Terminal User Interface (TUI) for GitLab Omnibus installation and lifecycle management
.SH SYNOPSIS
.B Install-GitLab-TUI.sh
.RI [ options ]
.SH DESCRIPTION
Install-GitLab-TUI.sh provides an interactive, menu-driven ncurses interface
powered by dialog and whiptail to configure, install, audit, and manage
GitLab Omnibus instances across Debian, Ubuntu, RHEL, CentOS, AlmaLinux,
Rocky Linux, Fedora, and Arch Linux.
.SH OPTIONS
.TP
.B \-\-prefer\-whiptail
Force usage of whiptail even if dialog is installed.
.TP
.B \-\-prefer\-dialog
Force usage of dialog (will offer to install dialog if absent).
.TP
.BI \-\-log\-file " <PATH>"
Specify custom log file destination (default: /var/log/install-gitlab.log).
.TP
.B \-\-help, \-h
Display this manual page.
.SH USAGE
Run with root privileges:
.B sudo ./Install-GitLab-TUI.sh
.SH OUTPUT
Interactive menus, real-time installation progress gauges, and /var/log/install-gitlab.log.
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
    if [ "${PREFER_WHIPTAIL:-false}" = "true" ] && command -v whiptail &>/dev/null; then
        TUI_BIN="whiptail"
    elif [ "${PREFER_DIALOG:-false}" = "true" ]; then
        if command -v dialog &>/dev/null; then
            TUI_BIN="dialog"
        elif command -v whiptail &>/dev/null; then
            TUI_BIN="whiptail"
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
        fedora|centos|rhel|almalinux|rocky)
            local pkg_mgr="dnf"
            command -v dnf &>/dev/null || pkg_mgr="yum"
            $pkg_mgr install -y newt || $pkg_mgr install -y dialog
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

        # 1. High-level Milestone progress from GitLab installer
        if [[ "$line" =~ (Performing[[:space:]]+pre-flight|hardware[[:space:]]+and[[:space:]]+resource) ]]; then
            msg="Running hardware pre-flight validations..."
            pct=$(( phase_base + 3 ))
        elif [[ "$line" =~ (Installing[[:space:]]+required[[:space:]]+dependencies|Step[[:space:]]+1/4) ]]; then
            msg="Installing prerequisite dependencies..."
            pct=$(( phase_base + 8 ))
        elif [[ "$line" =~ (Installing[[:space:]]+Postfix|postfix) ]]; then
            msg="Configuring mail transfer agent (Postfix)..."
            pct=$(( phase_base + 16 ))
        elif [[ "$line" =~ (Configuring[[:space:]]+official[[:space:]]+GitLab|Step[[:space:]]+2/4|packages\.gitlab\.com) ]]; then
            msg="Fetching official GitLab repository keys & index..."
            pct=$(( phase_base + 24 ))
        elif [[ "$line" =~ (Downloading[[:space:]]+and[[:space:]]+installing|Step[[:space:]]+3/4) ]]; then
            msg="Downloading GitLab Omnibus package..."
            pct=$(( phase_base + 35 ))
        elif [[ "$line" =~ (recipe\[gitlab::|gitlab-ctl[[:space:]]+reconfigure|Initializing[[:space:]]+omnibus) ]]; then
            msg="Configuring GitLab Omnibus services (Chef)..."
            pct=$(( phase_base + 70 ))
        elif [[ "$line" =~ (Configuring[[:space:]]+UFW|Configuring[[:space:]]+firewalld|Step[[:space:]]+4/4) ]]; then
            msg="Configuring firewall access rules..."
            pct=$(( phase_base + phase_span - 5 ))
        elif [[ "$line" =~ Installation[[:space:]]+Completed[[:space:]]+Successfully ]]; then
            msg="GitLab installation completed successfully!"
            pct=$(( phase_base + phase_span ))
        fi

        # 2. Package manager output parsing
        if [ -z "$msg" ]; then
            case "$DISTRO" in
                ubuntu|debian)
                    if [[ "$line" =~ Get:[[:space:]]*([0-9]+) ]]; then
                        local num="${BASH_REMATCH[1]}"
                        local parts=($line)
                        local pkg=""
                        if [ "${#parts[@]}" -ge 6 ]; then
                            pkg="${parts[4]}"
                        else
                            pkg="${parts[2]:-pkg-${num}}"
                        fi
                        msg="Downloading: ${pkg}"
                        pct=$(( phase_base + 25 + (num * 3) % 40 ))
                    elif [[ "$line" =~ (Preparing[[:space:]]+to[[:space:]]+unpack|Unpacking)[[:space:]]+([^[:space:]]+) ]]; then
                        local pkg="${BASH_REMATCH[2]##*/}"
                        pkg="${pkg%%_*}"
                        msg="Unpacking: ${pkg}"
                        pct=$(( phase_base + 55 ))
                    elif [[ "$line" =~ Setting[[:space:]]+up[[:space:]]+([^[:space:]]+) ]]; then
                        local pkg="${BASH_REMATCH[1]}"
                        msg="Setting up: ${pkg}"
                        pct=$(( phase_base + 65 ))
                    fi
                    ;;
                fedora|centos|rhel|almalinux|rocky)
                    if [[ "$line" =~ (\(|\[)[[:space:]]*([0-9]+)/([0-9]+)(\)|\]):?[[:space:]]*([a-zA-Z]+[[:space:]]+)?([^[:space:]|]+) ]]; then
                        local cur="${BASH_REMATCH[2]}"
                        local tot="${BASH_REMATCH[3]}"
                        local action="${BASH_REMATCH[5]:-Downloading}"
                        action="${action// /}"
                        local pkg="${BASH_REMATCH[6]%:}"
                        pkg="${pkg##*/}"
                        msg="${action^} (${cur}/${tot}): ${pkg}"
                        [ "$tot" -gt 0 ] && pct=$(( phase_base + 25 + (cur * 40) / tot ))
                    elif [[ "$line" =~ (Installing|Upgrading)[[:space:]]*:[[:space:]]*([^[:space:]]+) ]]; then
                        local pkg="${BASH_REMATCH[2]%:}"
                        msg="Installing: ${pkg##*/}"
                        pct=$(( phase_base + 65 ))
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
# TUI Action Handlers
# ==============================================================================

# Action 1: Guided Installation Wizard
action_install_wizard() {
    # 1. Select Edition
    local edition_choice
    edition_choice=$(tui_menu "GitLab Edition Selection" \
        "Choose the GitLab edition to deploy:\n\n(Tip: Community Edition is 100% free and open-source)" \
        13 65 2 \
        "ce" "Community Edition (Free & Open Source - Recommended)" \
        "ee" "Enterprise Edition (Proprietary / Paid license features)")
    if [ $? -ne 0 ] || [ -z "$edition_choice" ]; then
        return 0
    fi

    # 2. Detect & Prompt External URL
    local primary_ip=""
    if command -v ip &>/dev/null; then
        primary_ip=$(ip route get 1.1.1.1 2>/dev/null | awk '{for(i=1;i<=NF;i++) if($i=="src") print $(i+1)}')
    fi
    if [ -z "$primary_ip" ]; then
        primary_ip=$(hostname -I 2>/dev/null | awk '{print $1}')
    fi
    [ -z "$primary_ip" ] && primary_ip="127.0.0.1"

    local default_url="http://${primary_ip}"
    local target_url
    target_url=$(tui_inputbox "GitLab External URL" \
        "Enter the fully-qualified domain name or IP URL for GitLab:\n\n(This URL is used for generating web links, clone URIs, and webhooks)" \
        "$default_url" 12 68)
    if [ $? -ne 0 ] || [ -z "$target_url" ]; then
        return 0
    fi

    # Ensure protocol scheme is present
    if [[ ! "$target_url" =~ ^https?:// ]]; then
        target_url="http://${target_url}"
    fi

    # 3. Postfix Mailer Option
    local skip_postfix_flag=""
    if ! tui_yesno "Outgoing Email Notification Setup" \
        "Would you like to install and configure local Postfix MTA for GitLab notification emails?" 9 65; then
        skip_postfix_flag="--skip-postfix"
    fi

    # 4. Hardware Verification & Summary
    local ram_mb=0
    [ -f /proc/meminfo ] && ram_mb=$(awk '/MemTotal/ {print int($2 / 1024)}' /proc/meminfo)
    local cpu_cores=1
    command -v nproc &>/dev/null && cpu_cores=$(nproc)
    local root_free_mb
    root_free_mb=$(df -m / | awk 'NR==2 {print $4}')

    local summary="GitLab Deployment Configuration Summary:\n\n"
    summary+="  - Edition:         GitLab ${edition_choice^^}\n"
    summary+="  - External URL:    ${target_url}\n"
    summary+="  - Mailer:          $([ -z "$skip_postfix_flag" ] && echo "Install Postfix" || echo "Skip Postfix")\n\n"
    summary+="System Resources:\n"
    summary+="  - Detected RAM:    ${ram_mb} MB $([ "$ram_mb" -ge 3600 ] && echo "(PASS)" || echo "(LOW: >=4GB recommended)")\n"
    summary+="  - CPU Cores:       ${cpu_cores} cores $([ "$cpu_cores" -ge 2 ] && echo "(PASS)" || echo "(LOW: >=2 recommended)")\n"
    summary+="  - Disk Space (/):  ${root_free_mb} MB free $([ "$root_free_mb" -ge 10240 ] && echo "(PASS)" || echo "(LOW: >=10GB recommended)")\n\n"
    summary+="Proceed with GitLab installation now?"

    if ! tui_yesno "Confirm GitLab Installation" "$summary" 18 72; then
        tui_msgbox "Installation Cancelled" "GitLab deployment was cancelled by the user." 8 50
        return 0
    fi

    local script_dir
    script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
    local cli_script="${script_dir}/Install-GitLab.sh"

    if [ ! -f "$cli_script" ]; then
        tui_msgbox "Error" "Core GitLab installation engine script not found at:\n$cli_script" 8 60
        return 1
    fi

    local exit_code_file
    exit_code_file=$(mktemp)

    # Launch CLI installation engine inside subshell piped to progress gauge
    (
        echo "XXX"; echo "5"; echo "Stage 1/4: Initializing GitLab Deployment Engine..."; echo "XXX"
        bash "$cli_script" --non-interactive --edition "$edition_choice" --url "$target_url" $skip_postfix_flag 2>&1 < /dev/null | parse_package_progress 5 90 "Deploying GitLab"
        local cli_exit=${PIPESTATUS[0]}
        echo "$cli_exit" > "$exit_code_file"
        if [ "$cli_exit" -eq 0 ]; then
            echo "XXX"; echo "100"; echo "GitLab installation completed successfully!"; echo "XXX"
        else
            echo "XXX"; echo "100"; echo "GitLab installation stopped with error (status: $cli_exit)"; echo "XXX"
        fi
    ) | "$TUI_BIN" --title "GitLab Omnibus Deployment (${DISTRO_NAME})" \
        --gauge "Preparing system for GitLab..." 10 75 0

    stty sane 2>/dev/null || true

    local install_status
    install_status=$(cat "$exit_code_file" 2>/dev/null || echo "1")
    rm -f "$exit_code_file"

    if [ "$install_status" -ne 0 ]; then
        if tui_yesno "Installation Error Encountered" \
            "GitLab installation exited with error status ($install_status).\n\nWould you like to inspect the installation log file now?" 11 65; then
            tui_textbox "GitLab Installation Log" "$LOG_FILE" 22 78
        fi
        return 1
    fi

    # Read initial root password if generated
    local root_pass=""
    if [ -f /etc/gitlab/initial_root_password ]; then
        root_pass=$(grep -E '^Password:' /etc/gitlab/initial_root_password | awk '{print $2}' || true)
    elif [ -f /srv/gitlab/config/initial_root_password ]; then
        root_pass=$(grep -E '^Password:' /srv/gitlab/config/initial_root_password | awk '{print $2}' || true)
    fi

    local success_msg="GitLab has been successfully installed and configured!\n\n"
    success_msg+="Web Access URL:\n  ${target_url}\n\n"
    success_msg+="Initial Administrator Credentials:\n"
    success_msg+="  Username: root\n"
    if [ -n "$root_pass" ]; then
        success_msg+="  Password: ${root_pass}\n\n"
        success_msg+="IMPORTANT: The password file (/etc/gitlab/initial_root_password)\nwill be automatically deleted in 24 hours. Please log in and\nchange your root password immediately!"
    else
        success_msg+="  Password: (Check /etc/gitlab/initial_root_password)"
    fi

    tui_msgbox "Installation Successful!" "$success_msg" 16 72
}

# Action 2: Pre-Flight Hardware & System Health Audit
action_run_audit() {
    local ram_mb=0
    [ -f /proc/meminfo ] && ram_mb=$(awk '/MemTotal/ {print int($2 / 1024)}' /proc/meminfo)
    local swap_mb=0
    [ -f /proc/meminfo ] && swap_mb=$(awk '/SwapTotal/ {print int($2 / 1024)}' /proc/meminfo)
    local cpu_cores=1
    command -v nproc &>/dev/null && cpu_cores=$(nproc)
    local root_free_mb
    root_free_mb=$(df -m / | awk 'NR==2 {print $4}')

    local ram_status="PASS"
    [ "$ram_mb" -lt 3600 ] && ram_status="WARN: Less than 4 GB RAM"

    local cpu_status="PASS"
    [ "$cpu_cores" -lt 2 ] && cpu_status="WARN: Single CPU core"

    local disk_status="PASS"
    [ "$root_free_mb" -lt 10240 ] && disk_status="WARN: Less than 10 GB free space"

    local port_status="PASS"
    if command -v ss &>/dev/null; then
        local p80 p443
        p80=$(ss -tulpn 2>/dev/null | grep -E ':(80|http)[[:space:]]' || true)
        p443=$(ss -tulpn 2>/dev/null | grep -E ':(443|https)[[:space:]]' || true)
        if [ -n "$p80" ] || [ -n "$p443" ]; then
            port_status="NOTICE: Port 80 or 443 occupied"
        fi
    fi

    local report="GitLab Pre-Flight System Audit Report:\n\n"
    report+="  1. Distribution:      ${DISTRO_NAME}\n"
    report+="  2. Memory (RAM):      ${ram_status} (${ram_mb} MB RAM, ${swap_mb} MB Swap)\n"
    report+="  3. Processor (CPU):   ${cpu_status} (${cpu_cores} cores)\n"
    report+="  4. Disk Storage (/):  ${disk_status} (${root_free_mb} MB free)\n"
    report+="  5. Ports (80 / 443):  ${port_status}\n\n"
    report+="Recommendations:\n"
    report+="  - Production GitLab instances recommend >= 8 GB RAM and 4+ CPU cores.\n"
    report+="  - If running in a virtual machine, configure at least 4 GB RAM and 4 GB swap."

    tui_msgbox "Pre-Flight System Audit" "$report" 18 72
}

# Action 3: Inspect Service Status
action_check_status() {
    local tmp_file
    tmp_file=$(mktemp)

    if command -v gitlab-ctl &>/dev/null; then
        gitlab-ctl status > "$tmp_file" 2>&1 || true
        tui_textbox "GitLab Service Status" "$tmp_file" 20 75
    else
        tui_msgbox "GitLab Not Installed" \
            "The 'gitlab-ctl' command was not found on this system.\n\nPlease install GitLab first using Option 1 in the menu." 9 60
    fi
    rm -f "$tmp_file"
}

# Action 4: Retrieve Initial Root Password
action_show_root_password() {
    local pass_file=""
    if [ -f /etc/gitlab/initial_root_password ]; then
        pass_file="/etc/gitlab/initial_root_password"
    elif [ -f /srv/gitlab/config/initial_root_password ]; then
        pass_file="/srv/gitlab/config/initial_root_password"
    fi

    if [ -n "$pass_file" ]; then
        local pass_content
        pass_content=$(cat "$pass_file")
        tui_msgbox "Initial Root Password" "$pass_content" 16 72
    else
        tui_msgbox "Password Not Found" \
            "Initial root password file not found.\n\nNote: GitLab automatically deletes /etc/gitlab/initial_root_password\n24 hours after the initial installation.\n\nTo reset your root password at any time, run:\n  sudo gitlab-rake \"gitlab:password:reset[root]\"" 13 65
    fi
}

# Action 5: Service Management Controls
action_service_controls() {
    if ! command -v gitlab-ctl &>/dev/null; then
        tui_msgbox "GitLab Not Installed" "GitLab services are not installed on this system." 8 55
        return 0
    fi

    local svc_choice
    svc_choice=$(tui_menu "GitLab Service Management" \
        "Select service maintenance action to execute:" 14 65 4 \
        "restart"     "Restart all GitLab Omnibus services" \
        "reconfigure" "Reconfigure GitLab (apply changes from gitlab.rb)" \
        "start"       "Start all GitLab services" \
        "stop"        "Stop all GitLab services")
    [ $? -ne 0 ] || [ -z "$svc_choice" ] && return 0

    local tmp_out
    tmp_out=$(mktemp)
    log_to_file "User triggered gitlab-ctl $svc_choice"

    (
        gitlab-ctl "$svc_choice" > "$tmp_out" 2>&1 || true
    ) | "$TUI_BIN" --title "GitLab Service Control" --infobox "Executing 'gitlab-ctl $svc_choice'... Please wait." 7 60

    stty sane 2>/dev/null || true
    tui_textbox "Service Operation Result" "$tmp_out" 20 75
    rm -f "$tmp_out"
}

# Action 6: View Log History
action_view_log() {
    if [ -f "$LOG_FILE" ]; then
        tui_textbox "GitLab Installation Log" "$LOG_FILE" 22 78
    else
        tui_msgbox "Log File" "No installation log file found at $LOG_FILE yet." 8 50
    fi
}

# ==============================================================================
# Main Interactive Dashboard
# ==============================================================================
run_dashboard() {
    while true; do
        local choice
        choice=$(tui_menu "GitLab Omnibus Administration (TUI)" \
            "Operating System: ${DISTRO_NAME}\nSelect an administration task:" \
            17 72 7 \
            "1" "Install GitLab Omnibus (Interactive Deployment Wizard)" \
            "2" "Pre-Flight Hardware & System Health Audit" \
            "3" "Inspect Active GitLab Services (gitlab-ctl status)" \
            "4" "Display Initial Root Password Credentials" \
            "5" "Service Maintenance Controls (Restart, Reconfigure, Stop)" \
            "6" "View GitLab Installation Log History" \
            "7" "Exit")
        local ret=$?

        if [ $ret -ne 0 ] || [ "$choice" = "7" ] || [ -z "$choice" ]; then
            clear
            log "${GREEN}Exiting GitLab TUI. Have a productive day!${NC}"
            exit 0
        fi

        case "$choice" in
            1) action_install_wizard ;;
            2) action_run_audit ;;
            3) action_check_status ;;
            4) action_show_root_password ;;
            5) action_service_controls ;;
            6) action_view_log ;;
        esac
    done
}

# ==============================================================================
# Main Controller & CLI Dispatcher
# ==============================================================================
main() {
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
                if [ -n "${2:-}" ]; then
                    LOG_FILE="$2"
                    shift 2
                else
                    log "${RED}Error: --log-file requires a path.${NC}"
                    exit 1
                fi
                ;;
            --help|-h)
                show_man_page
                exit 0
                ;;
            *)
                log "${RED}Unknown option: $1${NC}"
                exit 1
                ;;
        esac
    done

    if [ "${EUID:-$(id -u)}" -ne 0 ] && [ "${ALLOW_NON_ROOT:-}" != "1" ]; then
        log "${RED}Please run this script as root.${NC}"
        log "Example: sudo $0"
        exit 1
    fi

    detect_distro
    init_tui_backend
    run_dashboard
}

# ==============================================================================
# Script Entry Point
# ==============================================================================
main "$@"
