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

LOG_FILE="/var/log/create-user.log"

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
.\" Manpage for Create-User-TUI.sh
.TH CREATE_USER_TUI 1 "October 2026" "1.0" "User Commands"
.SH NAME
Create-User-TUI.sh \- Terminal User Interface (TUI) for user account provisioning and access management
.SH SYNOPSIS
.B Create-User-TUI.sh
.RI [ options ]
.SH DESCRIPTION
Create-User-TUI.sh provides an interactive, menu-driven ncurses interface
powered by dialog and whiptail to create, configure, audit, lock, and manage
user accounts across Debian, Ubuntu, RHEL, CentOS, AlmaLinux, Rocky Linux,
Fedora, and Arch Linux.
.SH OPTIONS
.TP
.B \-\-prefer\-whiptail
Force usage of whiptail even if dialog is installed.
.TP
.B \-\-prefer\-dialog
Force usage of dialog (will offer to install dialog if absent).
.TP
.BI \-\-log\-file " <PATH>"
Specify custom log file destination (default: /var/log/create-user.log).
.TP
.B \-\-help, \-h
Display this manual page.
.SH USAGE
Run with root privileges:
.B sudo ./Create-User-TUI.sh
.SH OUTPUT
Interactive dialog menus and /var/log/create-user.log audit records.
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

tui_passwordbox() {
    local title="$1"
    local text="$2"
    local height="${3:-10}"
    local width="${4:-60}"
    if [ "$TUI_BIN" = "dialog" ]; then
        dialog --title "$title" --insecure --passwordbox "$text" "$height" "$width" 3>&1 1>&2 2>&3
    else
        whiptail --title "$title" --passwordbox "$text" "$height" "$width" 3>&1 1>&2 2>&3
    fi
}

tui_textbox() {
    local title="$1"
    local file="$2"
    local height="${3:-20}"
    local width="${4:-75}"
    "$TUI_BIN" --title "$title" --textbox "$file" "$height" "$width"
}

resolve_admin_group() {
    if [ "$DISTRO" = "ubuntu" ] || [ "$DISTRO" = "debian" ]; then
        if grep -q "^sudo:" /etc/group 2>/dev/null; then
            echo "sudo"
            return 0
        fi
    fi
    if grep -q "^wheel:" /etc/group 2>/dev/null; then
        echo "wheel"
        return 0
    fi
    echo "sudo"
}

# ==============================================================================
# TUI Action Handlers
# ==============================================================================

# Action 1: Interactive User Creation Wizard
action_create_user_wizard() {
    local admin_grp
    admin_grp=$(resolve_admin_group)

    # 1. Username Prompt
    local username=""
    while true; do
        username=$(tui_inputbox "New Account Username" \
            "Enter the login username for the new account:\n(lowercase letters, numbers, hyphens, and underscores)" "" 11 65)
        if [ $? -ne 0 ] || [ -z "$username" ]; then
            return 0
        fi
        username="${username,,}"

        if [[ ! "$username" =~ ^[a-z_][a-z0-9_-]*[$]?$ ]]; then
            tui_msgbox "Invalid Username" "Username must start with a letter/underscore and contain only valid POSIX characters." 8 60
            continue
        fi

        if id "$username" &>/dev/null; then
            tui_msgbox "User Already Exists" "An account with the username '$username' already exists on this system." 8 60
            continue
        fi

        break
    done

    # 2. Full Name / Comment Prompt
    local full_name
    full_name=$(tui_inputbox "Full Name / Description" \
        "Enter the full name or description for '${username}' (optional):" "" 10 65)
    [ $? -ne 0 ] && return 0

    # 3. Administrative Privileges (sudo / wheel)
    local is_admin="false"
    if tui_yesno "Administrative Privileges" \
        "Grant administrative superuser privileges to '${username}'?\n\n(Adds user to the '${admin_grp}' group)" 10 60; then
        is_admin="true"
    fi

    # 4. Login Shell Selection
    local user_shell
    user_shell=$(tui_menu "Login Shell Selection" \
        "Choose the default login shell for '${username}':" 14 65 5 \
        "/bin/bash"     "Bash - Standard Bourne-Again Shell (Recommended)" \
        "/bin/zsh"      "Zsh - Z Shell (Advanced command line)" \
        "/bin/sh"       "Sh - POSIX Standard Shell" \
        "/usr/bin/fish" "Fish - Friendly Interactive Shell" \
        "/sbin/nologin" "No-Login - Restrict to non-interactive / FTP / SFTP only")
    if [ $? -ne 0 ] || [ -z "$user_shell" ]; then
        user_shell="/bin/bash"
    fi

    # 5. Home Directory Prompt
    local home_dir
    home_dir=$(tui_inputbox "Home Directory Location" \
        "Confirm or customize the home directory path for '${username}':" "/home/${username}" 10 65)
    [ $? -ne 0 ] && return 0
    [ -z "$home_dir" ] && home_dir="/home/${username}"

    # 6. Secondary Groups Prompt
    local sec_groups
    sec_groups=$(tui_inputbox "Secondary Group Assignments" \
        "Enter any additional secondary groups (comma-separated, e.g., docker,kvm,audio):\n(Leave empty for none)" "" 11 68)
    [ $? -ne 0 ] && return 0

    # 7. SSH Public Key Prompt
    local ssh_key
    ssh_key=$(tui_inputbox "SSH Public Key Authentication" \
        "Paste a public SSH key (ssh-ed25519 / ssh-rsa) or enter a path to a .pub file:\n(Leave empty to skip SSH key deployment)" "" 12 70)
    [ $? -ne 0 ] && return 0

    # 8. Account Password Prompt
    local user_pass=""
    while true; do
        user_pass=$(tui_passwordbox "Account Password" \
            "Enter password for '${username}' (leave empty to skip setting password now):" 10 60)
        [ $? -ne 0 ] && return 0

        if [ -n "$user_pass" ]; then
            local confirm_pass
            confirm_pass=$(tui_passwordbox "Confirm Password" \
                "Re-enter password for '${username}' to confirm:" 10 60)
            [ $? -ne 0 ] && return 0

            if [ "$user_pass" = "$confirm_pass" ]; then
                break
            else
                tui_msgbox "Password Mismatch" "Passwords did not match. Please try again." 8 50
            fi
        else
            break
        fi
    done

    # 9. Password Aging / Force Expiration
    local expire_pass="false"
    if [ -n "$user_pass" ]; then
        if tui_yesno "Password Expiration Policy" \
            "Require '${username}' to change their password on first login?" 8 55; then
            expire_pass="true"
        fi
    fi

    # 10. Confirmation Summary Modal
    local summary="Account Creation Summary:\n\n"
    summary+="  - Username:       ${username}\n"
    [ -n "$full_name" ] && summary+="  - Full Name:      ${full_name}\n"
    summary+="  - Home Directory: ${home_dir}\n"
    summary+="  - Login Shell:    ${user_shell}\n"
    summary+="  - Admin Rights:   $([ "$is_admin" = "true" ] && echo "YES (${admin_grp})" || echo "NO")\n"
    [ -n "$sec_groups" ] && summary+="  - Groups:         ${sec_groups}\n"
    summary+="  - Password:       $([ -n "$user_pass" ] && echo "Configured" || echo "None (Locked)")\n"
    [ "$expire_pass" = "true" ] && summary+="  - Password Aging: Expire on first login\n"
    [ -n "$ssh_key" ] && summary+="  - SSH Key:        Configured\n\n"
    summary+="Proceed with account creation?"

    if ! tui_yesno "Confirm User Provisioning" "$summary" 18 68; then
        tui_msgbox "Cancelled" "Account creation was cancelled by the user." 7 45
        return 0
    fi

    # 11. Execute Create-User.sh CLI engine
    local script_dir
    script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
    local cli_script="${script_dir}/Create-User.sh"

    local cli_args=(--username "$username" --home "$home_dir" --shell "$user_shell" --non-interactive)
    [ -n "$full_name" ] && cli_args+=(--full-name "$full_name")
    [ "$is_admin" = "true" ] && cli_args+=(--admin)
    [ -n "$sec_groups" ] && cli_args+=(--groups "$sec_groups")
    [ -n "$ssh_key" ] && cli_args+=(--ssh-key "$ssh_key")
    [ -n "$user_pass" ] && cli_args+=(--password "$user_pass")
    [ "$expire_pass" = "true" ] && cli_args+=(--expire-password)

    local tmp_out
    tmp_out=$(mktemp)

    bash "$cli_script" "${cli_args[@]}" > "$tmp_out" 2>&1
    local ret=$?

    if [ $ret -eq 0 ]; then
        tui_textbox "Account Successfully Created" "$tmp_out" 20 75
    else
        tui_textbox "Account Creation Failed (Exit: $ret)" "$tmp_out" 20 75
    fi
    rm -f "$tmp_out"
}

# Action 2: List Existing System Users
action_list_users() {
    local tmp_out
    tmp_out=$(mktemp)

    {
        echo "================================================================================"
        echo "                    SYSTEM USERS OVERVIEW (/etc/passwd)                        "
        echo "================================================================================"
        printf "%-18s %-6s %-6s %-24s %-20s\n" "USERNAME" "UID" "GID" "HOME DIRECTORY" "SHELL"
        echo "--------------------------------------------------------------------------------"
        echo ">>> REGULAR / HUMAN USERS (UID >= 1000):"
        awk -F: '$3 >= 1000 && $1 != "nobody" { printf "%-18s %-6s %-6s %-24s %-20s\n", $1, $3, $4, $6, $7 }' /etc/passwd
        echo ""
        echo ">>> SYSTEM / SERVICE ACCOUNTS (UID < 1000):"
        awk -F: '$3 < 1000 { printf "%-18s %-6s %-6s %-24s %-20s\n", $1, $3, $4, $6, $7 }' /etc/passwd
        echo "================================================================================"
    } > "$tmp_out"

    tui_textbox "System User List" "$tmp_out" 22 82
    rm -f "$tmp_out"
}

# Action 3: Inspect User Account Details
action_inspect_user() {
    local target_user
    target_user=$(tui_inputbox "Inspect User Account" \
        "Enter the username to inspect in detail:" "" 10 55)
    if [ $? -ne 0 ] || [ -z "$target_user" ]; then
        return 0
    fi

    if ! id "$target_user" &>/dev/null; then
        tui_msgbox "User Not Found" "User account '${target_user}' does not exist on this system." 8 50
        return 0
    fi

    local tmp_out
    tmp_out=$(mktemp)

    {
        echo "================================================================================"
        echo "                    ACCOUNT AUDIT: ${target_user}                               "
        echo "================================================================================"
        echo ""
        echo "Identity & Groups:"
        id "$target_user"
        echo ""
        echo "Password Entry (/etc/passwd):"
        getent passwd "$target_user"
        echo ""
        echo "Password Aging & Expiration (chage):"
        chage -l "$target_user" 2>/dev/null || echo "Unable to query chage policies."
        echo ""
        echo "Home Directory Status:"
        local hdir
        hdir=$(getent passwd "$target_user" | cut -d: -f6)
        if [ -d "$hdir" ]; then
            ls -ld "$hdir"
            echo "SSH Authorized Keys:"
            if [ -f "${hdir}/.ssh/authorized_keys" ]; then
                wc -l "${hdir}/.ssh/authorized_keys" | awk '{print $1 " public key(s) installed."}'
            else
                echo "No authorized_keys file present."
            fi
        else
            echo "Home directory does not exist ($hdir)."
        fi
        echo "================================================================================"
    } > "$tmp_out"

    tui_textbox "User Details: ${target_user}" "$tmp_out" 22 80
    rm -f "$tmp_out"
}

# Action 4: Lock or Unlock User Account
action_lock_unlock_user() {
    local target_user
    target_user=$(tui_inputbox "Lock / Unlock Account" \
        "Enter the username to lock or unlock:" "" 10 55)
    [ $? -ne 0 ] || [ -z "$target_user" ] && return 0

    if ! id "$target_user" &>/dev/null; then
        tui_msgbox "User Not Found" "User account '${target_user}' does not exist." 8 50
        return 0
    fi

    local action
    action=$(tui_menu "Account Lock Control: ${target_user}" \
        "Select lock operation for '${target_user}':" 12 60 2 \
        "lock"   "Lock Account (passwd -l - disables password logins)" \
        "unlock" "Unlock Account (passwd -u - enables password logins)")
    [ $? -ne 0 ] || [ -z "$action" ] && return 0

    if [ "$action" = "lock" ]; then
        passwd -l "$target_user"
        log_to_file "Locked account $target_user"
        tui_msgbox "Account Locked" "User account '${target_user}' has been locked." 8 50
    else
        passwd -u "$target_user"
        log_to_file "Unlocked account $target_user"
        tui_msgbox "Account Unlocked" "User account '${target_user}' has been unlocked." 8 50
    fi
}

# Action 5: Reset User Password
action_reset_password() {
    local target_user
    target_user=$(tui_inputbox "Reset Password" \
        "Enter username to change/reset password for:" "" 10 55)
    [ $? -ne 0 ] || [ -z "$target_user" ] && return 0

    if ! id "$target_user" &>/dev/null; then
        tui_msgbox "User Not Found" "User account '${target_user}' does not exist." 8 50
        return 0
    fi

    local new_pass
    new_pass=$(tui_passwordbox "New Password" "Enter new password for '${target_user}':" 10 55)
    [ $? -ne 0 ] || [ -z "$new_pass" ] && return 0

    local confirm_pass
    confirm_pass=$(tui_passwordbox "Confirm Password" "Re-enter new password to confirm:" 10 55)
    [ $? -ne 0 ] || [ -z "$confirm_pass" ] && return 0

    if [ "$new_pass" != "$confirm_pass" ]; then
        tui_msgbox "Error" "Passwords did not match. Operation cancelled." 8 50
        return 0
    fi

    echo "${target_user}:${new_pass}" | chpasswd
    log_to_file "Password reset for $target_user"
    tui_msgbox "Success" "Password for '${target_user}' was successfully updated!" 8 50
}

# Action 6: Delete User Account
action_delete_user() {
    local target_user
    target_user=$(tui_inputbox "Delete User Account" \
        "Enter the username of the account to DELETE:" "" 10 55)
    [ $? -ne 0 ] || [ -z "$target_user" ] && return 0

    if ! id "$target_user" &>/dev/null; then
        tui_msgbox "User Not Found" "User account '${target_user}' does not exist." 8 50
        return 0
    fi

    if [ "$target_user" = "root" ] || [ "$(id -u "$target_user")" -eq 0 ]; then
        tui_msgbox "Action Denied" "Cannot delete root account!" 8 45
        return 0
    fi

    local del_home=false
    if tui_yesno "Delete Home Directory?" \
        "Would you also like to permanently REMOVE the home directory and mail spool for '${target_user}'?\n\n(Choose No to keep home files on disk)" 10 65; then
        del_home=true
    fi

    if ! tui_yesno "Confirm Deletion" \
        "Are you ABSOLUTELY sure you want to permanently delete user account '${target_user}'?\n\nThis action cannot be undone." 9 60; then
        return 0
    fi

    if [ "$del_home" = "true" ]; then
        userdel -r "$target_user" 2>&1
    else
        userdel "$target_user" 2>&1
    fi
    local ret=$?

    if [ $ret -eq 0 ]; then
        log_to_file "Deleted user $target_user (del_home: $del_home)"
        tui_msgbox "User Deleted" "Account '${target_user}' was successfully removed." 8 50
    else
        tui_msgbox "Deletion Error" "Failed to delete account '${target_user}' (exit code: $ret)." 8 50
    fi
}

# Action 7: View Audit Log History
action_view_log() {
    if [ -f "$LOG_FILE" ]; then
        tui_textbox "Audit Log: $LOG_FILE" "$LOG_FILE" 22 78
    else
        tui_msgbox "Log File" "No log records found at $LOG_FILE yet." 8 50
    fi
}

# ==============================================================================
# Main Interactive Dashboard
# ==============================================================================
run_dashboard() {
    while true; do
        local choice
        choice=$(tui_menu "User Account & Access Manager (TUI)" \
            "Operating System: ${DISTRO_NAME}\nSelect an administrative task:" \
            18 72 8 \
            "1" "Provision New User Account (Interactive Wizard)" \
            "2" "List Existing System Users (/etc/passwd)" \
            "3" "Inspect User Account Details & Groups" \
            "4" "Lock or Unlock User Account" \
            "5" "Reset / Change User Password" \
            "6" "Delete User Account (with optional home cleanup)" \
            "7" "View Account Audit Log History" \
            "8" "Exit")
        local ret=$?

        if [ $ret -ne 0 ] || [ "$choice" = "8" ] || [ -z "$choice" ]; then
            clear
            log "${GREEN}Exiting User Manager TUI. Have a productive day!${NC}"
            exit 0
        fi

        case "$choice" in
            1) action_create_user_wizard ;;
            2) action_list_users ;;
            3) action_inspect_user ;;
            4) action_lock_unlock_user ;;
            5) action_reset_password ;;
            6) action_delete_user ;;
            7) action_view_log ;;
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
