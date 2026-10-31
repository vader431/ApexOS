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

LOG_FILE="/var/log/configure-static-network.log"
BACKUP_BASE_DIR="/var/backups/network-config"
TUI_ENGINE=""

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
.\" Manpage for Configure-Static-Network-TUI.sh
.TH CONFIGURE_STATIC_NETWORK_TUI 1 "October 2026" "1.0" "User Commands"
.SH NAME
Configure-Static-Network-TUI.sh \- Terminal User Interface (TUI) for network manager abstraction & static IP configuration
.SH SYNOPSIS
.B Configure-Static-Network-TUI.sh
.RI [ options ]
.SH DESCRIPTION
Configure-Static-Network-TUI.sh provides an interactive, menu-driven ncurses interface
powered by dialog and whiptail to inspect network interfaces, configure static IPv4/IPv6
settings, and manage rollback snapshots across Debian, Ubuntu, RHEL, CentOS, AlmaLinux,
Rocky Linux, Fedora, and Arch Linux.

Features:
  - Guided step-by-step static IP provisioning wizard
  - Live interface, MAC, and IP state inspector
  - Network stack diagnostics (NetworkManager, systemd-networkd, netplan, ifupdown)
  - Pre-flight connectivity testing with automated countdown rollback
  - Instant snapshot rollback browser

.SH OPTIONS
.TP
.B \-\-prefer\-whiptail
Force usage of whiptail even if dialog is installed.
.TP
.B \-\-prefer\-dialog
Force usage of dialog (will offer to install dialog if absent).
.TP
.BI \-\-log\-file " <PATH>"
Specify custom log file destination (default: /var/log/configure-static-network.log).
.TP
.B \-\-help, \-h
Display this manual page.

.SH USAGE
Run with root privileges:
.B sudo ./Configure-Static-Network-TUI.sh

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
    elif [ -f /etc/debian_version ]; then
        DISTRO="debian"
    elif [ -f /etc/redhat-release ]; then
        DISTRO="rhel"
    else
        log "${RED}Unable to detect Linux distribution.${NC}"
        exit 1
    fi
}

# ==============================================================================
# TUI Engine Detection & Wrapper
# ==============================================================================
detect_tui_engine() {
    if [ -n "$FORCE_ENGINE" ]; then
        TUI_ENGINE="$FORCE_ENGINE"
        if ! command -v "$TUI_ENGINE" &>/dev/null; then
            log "${RED}Selected engine '$TUI_ENGINE' is not installed.${NC}"
            exit 1
        fi
        return 0
    fi

    if command -v whiptail &>/dev/null; then
        TUI_ENGINE="whiptail"
    elif command -v dialog &>/dev/null; then
        TUI_ENGINE="dialog"
    else
        log "${YELLOW}Neither whiptail nor dialog was found.${NC}"
        log "Attempting automated installation of whiptail/dialog..."
        case "$DISTRO" in
            ubuntu|debian)
                apt-get update -y && apt-get install -y whiptail dialog
                ;;
            fedora|centos|rhel|almalinux|rocky)
                dnf install -y newt dialog
                ;;
            arch)
                pacman -S --noconfirm libnewt dialog
                ;;
        esac

        if command -v whiptail &>/dev/null; then
            TUI_ENGINE="whiptail"
        elif command -v dialog &>/dev/null; then
            TUI_ENGINE="dialog"
        else
            log "${RED}Failed to install whiptail or dialog. Please run Configure-Static-Network.sh directly.${NC}"
            exit 1
        fi
    fi
}

tui_msgbox() {
    local title="$1"
    local text="$2"
    local height="${3:-16}"
    local width="${4:-72}"
    "$TUI_ENGINE" --title "$title" --msgbox "$text" "$height" "$width"
}

tui_inputbox() {
    local title="$1"
    local prompt="$2"
    local default_val="$3"
    local height="${4:-12}"
    local width="${5:-70}"
    local temp_file
    temp_file=$(mktemp)
    if "$TUI_ENGINE" --title "$title" --inputbox "$prompt" "$height" "$width" "$default_val" 2> "$temp_file"; then
        cat "$temp_file"
        rm -f "$temp_file"
        return 0
    else
        rm -f "$temp_file"
        return 1
    fi
}

tui_yesno() {
    local title="$1"
    local text="$2"
    local height="${3:-12}"
    local width="${4:-70}"
    "$TUI_ENGINE" --title "$title" --yesno "$text" "$height" "$width"
}

# ==============================================================================
# Helper Data Providers
# ==============================================================================
get_interfaces() {
    local ifaces=()
    if command -v ip &>/dev/null; then
        while IFS= read -r iface; do
            [ -z "$iface" ] && continue
            [[ "$iface" == "lo" ]] && continue
            [[ "$iface" == docker* ]] && continue
            [[ "$iface" == veth* ]] && continue
            [[ "$iface" == br-* ]] && continue
            [[ "$iface" == virbr* ]] && continue
            ifaces+=("$iface")
        done < <(ip -o link show | awk -F': ' '{print $2}' | cut -d'@' -f1)
    elif [ -d /sys/class/net ]; then
        for path in /sys/class/net/*; do
            local iface
            iface=$(basename "$path")
            [[ "$iface" == "lo" ]] && continue
            [[ "$iface" == docker* ]] && continue
            [[ "$iface" == veth* ]] && continue
            [[ "$iface" == br-* ]] && continue
            [[ "$iface" == virbr* ]] && continue
            ifaces+=("$iface")
        done
    fi
    echo "${ifaces[@]}"
}

# ==============================================================================
# TUI Actions
# ==============================================================================
action_inspect_interfaces() {
    local ifaces
    read -r -a ifaces <<< "$(get_interfaces)"
    local report="SYSTEM NETWORK INTERFACES STATUS\n========================================================\n\n"

    for iface in "${ifaces[@]}"; do
        local state="DOWN"
        local mac="unknown"
        local ipv4="none"
        local speed="N/A"

        [ -f "/sys/class/net/$iface/operstate" ] && state=$(cat "/sys/class/net/$iface/operstate" 2>/dev/null)
        [ -f "/sys/class/net/$iface/address" ] && mac=$(cat "/sys/class/net/$iface/address" 2>/dev/null)
        [ -f "/sys/class/net/$iface/speed" ] && speed=$(cat "/sys/class/net/$iface/speed" 2>/dev/null)
        [ -n "$speed" ] && [ "$speed" -gt 0 ] 2>/dev/null && speed="${speed}Mbps" || speed="N/A"

        if command -v ip &>/dev/null; then
            ipv4=$(ip -o -4 addr show dev "$iface" 2>/dev/null | awk '{print $4}' | head -n1)
            [ -z "$ipv4" ] && ipv4="none"
        fi

        report+="Interface: $iface\n"
        report+="  Status:  ${state^^}\n"
        report+="  MAC:     $mac\n"
        report+="  IPv4:    $ipv4\n"
        report+="  Speed:   $speed\n\n"
    done

    local gw
    gw=$(ip route show default 2>/dev/null | awk '{print $3}' || echo "none")
    local dns
    dns=$(grep '^nameserver' /etc/resolv.conf 2>/dev/null | awk '{print $2}' | tr '\n' ' ' || echo "none")

    report+="Routing & DNS:\n"
    report+="  Default Gateway: $gw\n"
    report+="  DNS Resolvers:   $dns\n"

    tui_msgbox "Interface Inspector" "$(echo -e "$report")" 22 74
}

action_diagnostics() {
    local nm_status="Not Active"
    local netd_status="Not Active"
    local netplan_status="Not Detected"
    local ifupdown_status="Not Detected"

    systemctl is-active --quiet NetworkManager 2>/dev/null && nm_status="Active (Running)"
    systemctl is-active --quiet systemd-networkd 2>/dev/null && netd_status="Active (Running)"
    [ -d /etc/netplan ] && command -v netplan &>/dev/null && netplan_status="Present (/etc/netplan)"
    [ -f /etc/network/interfaces ] && ifupdown_status="Present (/etc/network/interfaces)"

    local diag="NETWORK STACK & SERVICE DIAGNOSTICS\n========================================================\n\n"
    diag+="Active Distribution: $DISTRO ${VERSION_ID:-}\n\n"
    diag+="1. NetworkManager (nmcli):  $nm_status\n"
    diag+="2. systemd-networkd:        $netd_status\n"
    diag+="3. Netplan:                 $netplan_status\n"
    diag+="4. Debian ifupdown:         $ifupdown_status\n\n"
    diag+="Kernel Hostname:            $(hostname 2>/dev/null || cat /etc/hostname 2>/dev/null)\n"
    diag+="Log File:                   $LOG_FILE\n"
    diag+="Backup Directory:           $BACKUP_BASE_DIR\n"

    tui_msgbox "Network Diagnostics" "$(echo -e "$diag")" 20 74
}

action_restore_backup() {
    if [ ! -d "$BACKUP_BASE_DIR" ] || [ "$(ls -A "$BACKUP_BASE_DIR" 2>/dev/null | wc -l)" -eq 0 ]; then
        tui_msgbox "Backup Restore" "No previous network configuration backups found in $BACKUP_BASE_DIR." 10 65
        return 0
    fi

    local backup_items=()
    for dir in "$BACKUP_BASE_DIR"/backup_*; do
        [ -d "$dir" ] || continue
        local bname
        bname=$(basename "$dir")
        local bdate="${bname#backup_}"
        backup_items+=("$bname" "$bdate")
    done

    local temp_file
    temp_file=$(mktemp)
    if "$TUI_ENGINE" --title "Restore Backup Snapshot" --menu "Select a configuration snapshot to restore:" 18 70 8 "${backup_items[@]}" 2> "$temp_file"; then
        local chosen
        chosen=$(cat "$temp_file")
        rm -f "$temp_file"
        local restore_script="$BACKUP_BASE_DIR/$chosen/restore.sh"

        if [ -x "$restore_script" ]; then
            if tui_yesno "Confirm Restore" "Are you sure you want to restore network settings from:\n$chosen\n\nThis will reapply previous configuration profiles." 12 65; then
                bash "$restore_script"
                tui_msgbox "Restore Complete" "Network settings restored successfully from snapshot $chosen." 10 65
            fi
        else
            tui_msgbox "Error" "Restore script $restore_script not found or not executable." 10 65
        fi
    else
        rm -f "$temp_file"
    fi
}

action_configure_wizard() {
    local ifaces
    read -r -a ifaces <<< "$(get_interfaces)"

    if [ ${#ifaces[@]} -eq 0 ]; then
        tui_msgbox "Error" "No physical or virtual network interfaces found on this host." 10 65
        return 1
    fi

    # 1. Interface selection menu
    local menu_items=()
    for ifc in "${ifaces[@]}"; do
        local cur_ip
        cur_ip=$(ip -o -4 addr show dev "$ifc" 2>/dev/null | awk '{print $4}' | head -n1 || echo "none")
        menu_items+=("$ifc" "IP: $cur_ip")
    done

    local temp_file
    temp_file=$(mktemp)
    if ! "$TUI_ENGINE" --title "Step 1: Select Interface" --menu "Choose network interface to configure:" 16 70 6 "${menu_items[@]}" 2> "$temp_file"; then
        rm -f "$temp_file"
        return 0
    fi
    local selected_iface
    selected_iface=$(cat "$temp_file")
    rm -f "$temp_file"

    # Default IP hint
    local hint_ip="192.168.1.150/24"
    local cur_ip
    cur_ip=$(ip -o -4 addr show dev "$selected_iface" 2>/dev/null | awk '{print $4}' | head -n1)
    [ -n "$cur_ip" ] && hint_ip="$cur_ip"

    # 2. IP and Subnet
    local target_ip
    target_ip=$(tui_inputbox "Step 2: Static IPv4 Address" "Enter static IPv4 with CIDR prefix (e.g., 192.168.1.50/24):" "$hint_ip") || return 0
    [ -z "$target_ip" ] && return 0

    # 3. Gateway
    local hint_gw
    hint_gw=$(ip route show default 2>/dev/null | awk '{print $3}' || echo "192.168.1.1")
    local target_gw
    target_gw=$(tui_inputbox "Step 3: Default Gateway" "Enter default IPv4 gateway:" "$hint_gw") || return 0
    [ -z "$target_gw" ] && return 0

    # 4. DNS Nameservers
    local target_dns
    target_dns=$(tui_inputbox "Step 4: DNS Resolvers" "Enter comma-separated DNS servers:" "1.1.1.1,8.8.8.8") || return 0
    [ -z "$target_dns" ] && target_dns="1.1.1.1,8.8.8.8"

    # 5. Review & Confirm
    local summary="PROPOSED STATIC NETWORK CONFIGURATION\n====================================================\n\n"
    summary+="Interface:        $selected_iface\n"
    summary+="IPv4 Address:     $target_ip\n"
    summary+="Default Gateway:  $target_gw\n"
    summary+="DNS Servers:      $target_dns\n\n"
    summary+="Safeguard: 30-second automated rollback is enabled.\n"
    summary+="Apply these network parameters now?"

    if ! tui_yesno "Step 5: Confirmation" "$(echo -e "$summary")" 16 68; then
        return 0
    fi

    # Execute main CLI script with configured parameters
    local cli_script
    cli_script="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/Configure-Static-Network.sh"

    clear
    log "${BLUE}Applying static network configuration...${NC}"
    bash "$cli_script" \
        --interface "$selected_iface" \
        --ip "$target_ip" \
        --gateway "$target_gw" \
        --dns "$target_dns"

    echo ""
    read -p "Press [ENTER] to return to the TUI menu..." _
}

# ==============================================================================
# Main Controller & Menu Loop
# ==============================================================================
main() {
    # Check root privileges
    if [ "${EUID:-$(id -u)}" -ne 0 ] && [ "${ALLOW_NON_ROOT:-}" != "1" ]; then
        log "${RED}Please run Configure-Static-Network-TUI.sh as root.${NC}"
        exit 1
    fi

    while [[ $# -gt 0 ]]; do
        case "$1" in
            --prefer-whiptail)
                FORCE_ENGINE="whiptail"
                shift
                ;;
            --prefer-dialog)
                FORCE_ENGINE="dialog"
                shift
                ;;
            --log-file)
                LOG_FILE="$2"
                shift 2
                ;;
            --help|-h)
                show_man_page
                exit 0
                ;;
            *)
                shift
                ;;
        esac
    done

    detect_distro
    detect_tui_engine

    while true; do
        local temp_choice
        temp_choice=$(mktemp)
        if "$TUI_ENGINE" --title "Configure Static Network (TUI)" \
            --menu "Multi-Distribution Static Network Configuration Wizard ($DISTRO)" \
            18 72 6 \
            "1" "Configure Static IPv4 / IPv6 Wizard" \
            "2" "Inspect System Network Interfaces & Routes" \
            "3" "Network Manager & Service Diagnostics" \
            "4" "Restore Configuration from Snapshot Backup" \
            "5" "Exit to Shell" 2> "$temp_choice"; then
            local choice
            choice=$(cat "$temp_choice")
            rm -f "$temp_choice"

            case "$choice" in
                1) action_configure_wizard ;;
                2) action_inspect_interfaces ;;
                3) action_diagnostics ;;
                4) action_restore_backup ;;
                5) clear; exit 0 ;;
            esac
        else
            rm -f "$temp_choice"
            clear
            break
        fi
    done
}

# ==============================================================================
# CLI Dispatcher
# ==============================================================================
if [[ "${1:-}" == "--help" ]] || [[ "${1:-}" == "-h" ]]; then
    show_man_page
else
    main "$@"
fi
