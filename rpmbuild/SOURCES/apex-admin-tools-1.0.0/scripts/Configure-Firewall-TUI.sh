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

LOG_FILE="/var/log/configure-firewall.log"
BACKUP_BASE_DIR="/var/backups/firewall-config"
TUI_ENGINE=""
SCRIPT_DIR=""

# ==============================================================================
# Helper Functions
# ==============================================================================
log() {
    echo -e "$1"
}

log_to_file() {
    local msg="$1"
    mkdir -p "$(dirname "$LOG_FILE")" 2>/dev/null || true
    echo -e "[$(date '+%Y-%m-%d %H:%M:%S')] [TUI] $msg" >> "$LOG_FILE" 2>/dev/null || true
}

# ==============================================================================
# Documentation / Man Page
# ==============================================================================
show_man_page() {
    cat << "EOF"
.\" Manpage for Configure-Firewall-TUI.sh
.TH CONFIGURE_FIREWALL_TUI 1 "October 2026" "1.0" "User Commands"
.SH NAME
Configure-Firewall-TUI.sh \- Terminal User Interface for multi-distribution Linux firewall administration
.SH SYNOPSIS
.B Configure-Firewall-TUI.sh
.RI [ options ]
.SH DESCRIPTION
Configure-Firewall-TUI.sh provides an interactive ncurses interface powered by whiptail
or dialog to manage Linux firewall configurations across Debian, Ubuntu, Fedora,
CentOS, RHEL, AlmaLinux, Rocky Linux, and Arch Linux.

It seamlessly abstracts ufw, firewalld, and nftables, offering:
  - Live firewall status, policy, and rule table viewer
  - Turnkey application security profiles (Web, Mail, DB, WireGuard, Workstation)
  - Interactive rule creator for port, protocol, and CIDR subnet restrictions
  - Dedicated SSH brute-force rate-limiting wizard
  - Automatic SSH lockout protection safeguards
  - Snapshot backup browser and instant rollback manager

.SH OPTIONS
.TP
.B \-\-engine <whiptail|dialog>
Force specific ncurses dialogue engine instead of automatic detection.
.TP
.B \-\-help, \-h
Display this manual page.

.SH USAGE
Run with root privileges:
.B sudo ./Configure-Firewall-TUI.sh

.SH AUTHOR
Written by Casey Norhman.
EOF
}

# ==============================================================================
# Distribution Detection
# ==============================================================================
detect_distro() {
    if [ -f /etc/os-release ]; then
        # shellcheck disable=SC1091
        . /etc/os-release
        DISTRO=$ID
        VERSION_ID=$VERSION_ID
    elif [ -f /etc/debian_version ]; then
        DISTRO="debian"
        VERSION_ID=""
    elif [ -f /etc/redhat-release ]; then
        DISTRO="rhel"
        VERSION_ID=""
    else
        log "${RED}Unable to detect Linux distribution.${NC}"
        exit 1
    fi
}

# ==============================================================================
# TUI Dialog Engine Detection & Wrapper
# ==============================================================================
detect_tui_engine() {
    if [ -n "$TUI_ENGINE" ]; then
        return 0
    fi

    if command -v whiptail >/dev/null 2>&1; then
        TUI_ENGINE="whiptail"
    elif command -v dialog >/dev/null 2>&1; then
        TUI_ENGINE="dialog"
    else
        log "${YELLOW}Neither whiptail nor dialog found. Attempting automatic installation...${NC}"
        case "$DISTRO" in
            ubuntu|debian)
                export DEBIAN_FRONTEND=noninteractive
                apt-get update -y && apt-get install -y whiptail
                ;;
            fedora|centos|rhel|almalinux|rocky)
                local pkg_mgr="dnf"
                command -v dnf >/dev/null 2>&1 || pkg_mgr="yum"
                $pkg_mgr install -y newt
                ;;
            arch)
                pacman -Sy --noconfirm libnewt
                ;;
        esac

        if command -v whiptail >/dev/null 2>&1; then
            TUI_ENGINE="whiptail"
        elif command -v dialog >/dev/null 2>&1; then
            TUI_ENGINE="dialog"
        else
            log "${RED}Failed to install dialogue engine (whiptail/dialog). Please install manually.${NC}"
            exit 1
        fi
    fi
}

msgbox() {
    local title="$1"
    local text="$2"
    local height="${3:-16}"
    local width="${4:-72}"
    "$TUI_ENGINE" --title "$title" --msgbox "$text" "$height" "$width"
}

textbox() {
    local title="$1"
    local file="$2"
    local height="${3:-20}"
    local width="${4:-76}"
    "$TUI_ENGINE" --title "$title" --textbox "$file" "$height" "$width"
}

yesno() {
    local title="$1"
    local text="$2"
    local height="${3:-10}"
    local width="${4:-65}"
    "$TUI_ENGINE" --title "$title" --yesno "$text" "$height" "$width"
}

inputbox() {
    local title="$1"
    local text="$2"
    local init="$3"
    local height="${4:-10}"
    local width="${5:-65}"
    "$TUI_ENGINE" --title "$title" --inputbox "$text" "$height" "$width" "$init" 3>&1 1>&2 2>&3
}

menu() {
    local title="$1"
    local text="$2"
    local height="$3"
    local width="$4"
    local menu_height="$5"
    shift 5
    "$TUI_ENGINE" --title "$title" --menu "$text" "$height" "$width" "$menu_height" "$@" 3>&1 1>&2 2>&3
}

# ==============================================================================
# Helper to Invoke CLI Script
# ==============================================================================
call_cli() {
    local cli_script="${SCRIPT_DIR}/Configure-Firewall.sh"
    if [ ! -f "$cli_script" ]; then
        msgbox "Error" "Core CLI script not found: ${cli_script}" 10 65
        return 1
    fi
    bash "$cli_script" "$@"
}

# ==============================================================================
# TUI Workflows
# ==============================================================================

# 1. View Live Status & Rules
tui_view_status() {
    local tmp_file
    tmp_file="$(mktemp /tmp/firewall_status.XXXXXX)"
    
    call_cli --status --no-rollback > "$tmp_file" 2>&1 || true

    # Strip ANSI color escape codes for clean display in textbox
    sed -i -r "s/\x1B\[([0-9]{1,2}(;[0-9]{1,2})?)?[mGK]//g" "$tmp_file" 2>/dev/null || true

    textbox "Firewall Status & Active Rules" "$tmp_file" 22 78
    rm -f "$tmp_file"
}

# 2. Preset Security Profiles
tui_apply_profile() {
    local choice
    choice=$(menu "Security Profiles" "Choose a standardized firewall profile:" 18 72 8 \
        "server" "Default-deny inbound, allow outbound, rate-limit SSH" \
        "web-server" "Server baseline + HTTP (80) & HTTPS (443)" \
        "workstation" "Client mode: local subnet mDNS, SSH rate-limited" \
        "mail-server" "Server baseline + SMTP (25/587/465) & IMAPS/POP3S" \
        "database" "Server baseline + PostgreSQL (5432) & MySQL (3306)" \
        "wireguard" "Server baseline + WireGuard (51820/udp) & NAT masquerade" \
        "dmz" "Demilitarized zone: isolated drop for ingress & routed" \
        "strict-drop" "Strict isolate: drop ingress, egress & routed (SSH kept)")

    if [ -z "$choice" ]; then
        return 0
    fi

    if yesno "Confirm Profile" "Apply the '${choice}' profile?\n\nThis will configure default policies and rules with automatic SSH lockout protection and rollback safeguard." 12 68; then
        local tmp_file
        tmp_file="$(mktemp /tmp/fw_profile.XXXXXX)"
        call_cli --profile "$choice" --no-rollback > "$tmp_file" 2>&1 || true
        sed -i -r "s/\x1B\[([0-9]{1,2}(;[0-9]{1,2})?)?[mGK]//g" "$tmp_file" 2>/dev/null || true
        textbox "Profile Applied" "$tmp_file" 20 76
        rm -f "$tmp_file"
    fi
}

# 3. Add Custom Firewall Rule
tui_add_rule() {
    local action
    action=$(menu "Rule Action" "Select rule policy action:" 14 65 4 \
        "allow" "Allow matching ingress traffic" \
        "deny" "Silently drop matching traffic" \
        "reject" "Reject traffic with ICMP response" \
        "limit" "Rate-limit connections (anti-brute-force)")
    [ -z "$action" ] && return 0

    local port_input
    port_input=$(inputbox "Port & Protocol" "Enter port or port/protocol (e.g. 8080, 443/tcp, 53/udp):" "")
    [ -z "$port_input" ] && return 0

    local source_input
    source_input=$(inputbox "Source Restriction (Optional)" "Enter allowed source IP or CIDR (leave empty for any):" "")

    local comment_input
    comment_input=$(inputbox "Rule Comment (Optional)" "Enter descriptive tag/comment for this rule:" "")

    local cli_args=("--${action}" "$port_input" "--no-rollback")
    [ -n "$source_input" ] && cli_args+=("--source" "$source_input")
    [ -n "$comment_input" ] && cli_args+=("--comment" "$comment_input")

    local tmp_file
    tmp_file="$(mktemp /tmp/fw_rule.XXXXXX)"
    call_cli "${cli_args[@]}" > "$tmp_file" 2>&1 || true
    sed -i -r "s/\x1B\[([0-9]{1,2}(;[0-9]{1,2})?)?[mGK]//g" "$tmp_file" 2>/dev/null || true
    textbox "Rule Execution Result" "$tmp_file" 18 74
    rm -f "$tmp_file"
}

# 4. Rate-Limit SSH (Anti-Brute-Force)
tui_rate_limit_ssh() {
    local detected_ports
    detected_ports=$(bash "${SCRIPT_DIR}/Configure-Firewall.sh" --help >/dev/null 2>&1 || true)
    
    local port_choice
    port_choice=$(inputbox "Rate-Limit SSH" "Specify the SSH port to rate-limit against brute-force attacks:" "22")
    [ -z "$port_choice" ] && return 0

    if yesno "Apply SSH Rate Limiting" "Apply connection rate limiting on port ${port_choice}/tcp?\n\nThis permits standard logins while throttling rapid automated dictionary attacks." 12 65; then
        local tmp_file
        tmp_file="$(mktemp /tmp/fw_ssh.XXXXXX)"
        call_cli --limit "${port_choice}/tcp" --comment "SSH Brute-Force Rate Limiting" --no-rollback > "$tmp_file" 2>&1 || true
        sed -i -r "s/\x1B\[([0-9]{1,2}(;[0-9]{1,2})?)?[mGK]//g" "$tmp_file" 2>/dev/null || true
        textbox "SSH Rate Limiting Configured" "$tmp_file" 16 72
        rm -f "$tmp_file"
    fi
}

# 5. Delete Rule
tui_delete_rule() {
    local port_input
    port_input=$(inputbox "Delete Firewall Rule" "Enter port or port/protocol of rule to remove (e.g. 8080/tcp):" "")
    [ -z "$port_input" ] && return 0

    if yesno "Confirm Rule Deletion" "Are you sure you want to delete rules matching '${port_input}'?" 10 65; then
        local tmp_file
        tmp_file="$(mktemp /tmp/fw_del.XXXXXX)"
        call_cli --delete "$port_input" --no-rollback > "$tmp_file" 2>&1 || true
        sed -i -r "s/\x1B\[([0-9]{1,2}(;[0-9]{1,2})?)?[mGK]//g" "$tmp_file" 2>/dev/null || true
        textbox "Rule Deletion Result" "$tmp_file" 16 72
        rm -f "$tmp_file"
    fi
}

# 6. Service Controls (Enable / Disable / Reload / Reset)
tui_service_controls() {
    local action
    action=$(menu "Firewall Service Controls" "Select administrative operation:" 16 65 5 \
        "status" "Check active service status" \
        "reload" "Reload rules without dropping active sessions" \
        "enable" "Enable and start firewall on system boot" \
        "disable" "Disable and stop active firewall service" \
        "reset" "Factory reset (default-deny with SSH safety)")
    [ -z "$action" ] && return 0

    case "$action" in
        status)
            tui_view_status
            ;;
        reload)
            local tmp_file
            tmp_file="$(mktemp /tmp/fw_op.XXXXXX)"
            call_cli --reload > "$tmp_file" 2>&1 || true
            sed -i -r "s/\x1B\[([0-9]{1,2}(;[0-9]{1,2})?)?[mGK]//g" "$tmp_file" 2>/dev/null || true
            textbox "Reload Result" "$tmp_file" 14 68
            rm -f "$tmp_file"
            ;;
        enable)
            local tmp_file
            tmp_file="$(mktemp /tmp/fw_op.XXXXXX)"
            call_cli --enable --no-rollback > "$tmp_file" 2>&1 || true
            sed -i -r "s/\x1B\[([0-9]{1,2}(;[0-9]{1,2})?)?[mGK]//g" "$tmp_file" 2>/dev/null || true
            textbox "Enable Result" "$tmp_file" 16 70
            rm -f "$tmp_file"
            ;;
        disable)
            if yesno "Confirm Disable" "Disabling the firewall removes all active packet filtering.\n\nAre you sure you want to continue?" 11 65; then
                local tmp_file
                tmp_file="$(mktemp /tmp/fw_op.XXXXXX)"
                call_cli --disable > "$tmp_file" 2>&1 || true
                sed -i -r "s/\x1B\[([0-9]{1,2}(;[0-9]{1,2})?)?[mGK]//g" "$tmp_file" 2>/dev/null || true
                textbox "Disable Result" "$tmp_file" 14 68
                rm -f "$tmp_file"
            fi
            ;;
        reset)
            if yesno "Confirm Factory Reset" "Resetting will clear custom rules, set default deny ingress,\nand automatically preserve SSH access.\n\nProceed with reset?" 12 68; then
                local tmp_file
                tmp_file="$(mktemp /tmp/fw_op.XXXXXX)"
                call_cli --reset --no-rollback > "$tmp_file" 2>&1 || true
                sed -i -r "s/\x1B\[([0-9]{1,2}(;[0-9]{1,2})?)?[mGK]//g" "$tmp_file" 2>/dev/null || true
                textbox "Reset Result" "$tmp_file" 18 72
                rm -f "$tmp_file"
            fi
            ;;
    esac
}

# 7. Backup & Rollback Browser
tui_backup_browser() {
    if [ ! -d "$BACKUP_BASE_DIR" ] || [ -z "$(ls -A "$BACKUP_BASE_DIR" 2>/dev/null)" ]; then
        msgbox "No Backups" "No firewall backups currently exist in ${BACKUP_BASE_DIR}." 10 65
        return 0
    fi

    local -a menu_items=()
    local b_dir b_name b_backend
    for b_dir in "${BACKUP_BASE_DIR}"/backup_*; do
        if [ -d "$b_dir" ]; then
            b_name="$(basename "$b_dir")"
            b_backend="unknown"
            [ -f "${b_dir}/backend.txt" ] && b_backend="$(cat "${b_dir}/backend.txt")"
            menu_items+=("$b_name" "Backend: ${b_backend}")
        fi
    done

    if [ ${#menu_items[@]} -eq 0 ]; then
        msgbox "No Backups" "No configuration snapshots found." 10 65
        return 0
    fi

    local selected_backup
    selected_backup=$(menu "Firewall Backups" "Select a snapshot to inspect or restore:" 18 75 8 "${menu_items[@]}")
    [ -z "$selected_backup" ] && return 0

    local action
    action=$(menu "Snapshot Action" "Choose action for ${selected_backup}:" 14 65 3 \
        "restore" "Restore this snapshot immediately" \
        "inspect" "Inspect contents & rule files" \
        "delete" "Delete this backup directory")
    [ -z "$action" ] && return 0

    local target_path="${BACKUP_BASE_DIR}/${selected_backup}"

    case "$action" in
        restore)
            if yesno "Confirm Rollback" "Restore firewall state from snapshot ${selected_backup}?" 10 65; then
                local tmp_file
                tmp_file="$(mktemp /tmp/fw_rb.XXXXXX)"
                call_cli --rollback "$selected_backup" > "$tmp_file" 2>&1 || true
                sed -i -r "s/\x1B\[([0-9]{1,2}(;[0-9]{1,2})?)?[mGK]//g" "$tmp_file" 2>/dev/null || true
                textbox "Rollback Result" "$tmp_file" 16 70
                rm -f "$tmp_file"
            fi
            ;;
        inspect)
            local inspect_file
            inspect_file="$(mktemp /tmp/fw_inspect.XXXXXX)"
            echo "Snapshot: ${selected_backup}" > "$inspect_file"
            echo "Directory: ${target_path}" >> "$inspect_file"
            echo "============================================================" >> "$inspect_file"
            ls -la "$target_path" >> "$inspect_file" 2>&1 || true
            echo "============================================================" >> "$inspect_file"
            for f in "${target_path}"/*.txt "${target_path}"/*.rules "${target_path}"/*.conf; do
                if [ -f "$f" ]; then
                    echo "--- File: $(basename "$f") ---" >> "$inspect_file"
                    head -n 25 "$f" >> "$inspect_file" 2>&1 || true
                    echo "" >> "$inspect_file"
                fi
            done
            textbox "Snapshot Inspector" "$inspect_file" 22 78
            rm -f "$inspect_file"
            ;;
        delete)
            if yesno "Confirm Delete" "Permanently remove snapshot directory ${selected_backup}?" 10 65; then
                rm -rf "$target_path"
                msgbox "Deleted" "Snapshot removed." 8 50
            fi
            ;;
    esac
}

# ==============================================================================
# Main Interactive Dashboard Loop
# ==============================================================================
tui_main_loop() {
    local choice
    while true; do
        choice=$(menu "Firewall Configuration Dashboard" "Select an administration category:" 20 74 9 \
            "1" "View Active Firewall Status & Rules" \
            "2" "Deploy Security Profiles (Web, Mail, DB, WireGuard)" \
            "3" "Add Custom Port / Subnet Filter Rule" \
            "4" "Rate-Limit SSH (Anti-Brute-Force Protection)" \
            "5" "Delete Firewall Rule" \
            "6" "Firewall Service Controls (Reload / Enable / Disable / Reset)" \
            "7" "Configuration Snapshots & Rollback Browser" \
            "8" "Firewall Engine & Distro Diagnostics" \
            "9" "Exit")

        case "$choice" in
            1) tui_view_status ;;
            2) tui_apply_profile ;;
            3) tui_add_rule ;;
            4) tui_rate_limit_ssh ;;
            5) tui_delete_rule ;;
            6) tui_service_controls ;;
            7) tui_backup_browser ;;
            8)
                local diag_file
                diag_file="$(mktemp /tmp/fw_diag.XXXXXX)"
                echo "Distribution: ${DISTRO} ${VERSION_ID:-}" > "$diag_file"
                echo "Kernel: $(uname -r 2>/dev/null || echo 'unknown')" >> "$diag_file"
                echo "TUI Engine: ${TUI_ENGINE}" >> "$diag_file"
                echo "============================================================" >> "$diag_file"
                echo "Available Firewall Binaries:" >> "$diag_file"
                which ufw firewall-cmd nft iptables 2>&1 >> "$diag_file" || true
                echo "============================================================" >> "$diag_file"
                textbox "System Diagnostics" "$diag_file" 18 72
                rm -f "$diag_file"
                ;;
            9|"")
                break
                ;;
        esac
    done
}

# ==============================================================================
# Main Controller
# ==============================================================================
main() {
    if [ "${EUID:-$(id -u)}" -ne 0 ] && [ "${ALLOW_NON_ROOT:-}" != "1" ]; then
        log "${RED}Please run the script as root.${NC}"
        exit 1
    fi

    SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
    detect_distro
    detect_tui_engine

    tui_main_loop

    log "${GREEN}Exited Firewall Configuration TUI.${NC}"
}

# ==============================================================================
# CLI Dispatcher
# ==============================================================================
if [[ "${1:-}" == "--help" ]] || [[ "${1:-}" == "-h" ]]; then
    show_man_page
else
    while [ "$#" -gt 0 ]; do
        case "$1" in
            --engine)
                TUI_ENGINE="${2:-}"
                shift 2
                ;;
            *)
                shift
                ;;
        esac
    done
    main "$@"
fi
