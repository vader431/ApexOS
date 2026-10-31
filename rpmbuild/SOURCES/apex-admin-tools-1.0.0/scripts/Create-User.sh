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
LOG_FILE="/var/log/create-user.log"
USERNAME=""
FULL_NAME=""
USER_SHELL="/bin/bash"
HOME_DIR=""
IS_ADMIN="false"
SECONDARY_GROUPS=""
SSH_KEY=""
USER_PASSWORD=""
EXPIRE_PASSWORD="false"
IS_SYSTEM_USER="false"
ENABLE_SAMBA="false"
NON_INTERACTIVE="false"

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
.\" Manpage for Create-User.sh
.TH CREATE_USER 1 "October 2026" "1.0" "User Commands"
.SH NAME
Create-User.sh \- Multi-distribution automated user account provisioning and access management
.SH SYNOPSIS
.B Create-User.sh
.RI [ options ]
.SH DESCRIPTION
Create-User.sh automates user account creation across Debian, Ubuntu,
RHEL, CentOS, AlmaLinux, Rocky Linux, Fedora, and Arch Linux.
It handles multi-distro administrative privilege assignment (sudo vs wheel),
home directory scaffolding, shell assignment, SSH authorized_keys deployment,
password policies, and optional Samba database synchronization.
.SH OPTIONS
.TP
.BI \-\-username ", " \-u " <NAME>"
Login username for the new account (lowercase alphanumeric, underscores, hyphens).
.TP
.BI \-\-full\-name ", " \-c " <NAME>"
Full name or description for the GECOS user information field.
.TP
.BI \-\-shell ", " \-s " <PATH>"
Login shell path (default: /bin/bash).
.TP
.BI \-\-home ", " \-d " <PATH>"
Custom home directory path (default: /home/<username>).
.TP
.B \-\-admin ", " \-a
Grant administrative privileges (adds user to 'sudo' on Debian/Ubuntu, or 'wheel' on RHEL/Fedora/Arch).
.TP
.BI \-\-groups ", " \-g " <LIST>"
Comma-separated secondary groups to assign to the user (e.g., docker,kvm,developers).
.TP
.BI \-\-ssh\-key ", " \-k " <KEY_OR_PATH>"
Public SSH key string or path to a public key file to append to ~/.ssh/authorized_keys.
.TP
.BI \-\-password ", " \-p " <PASS>"
Initial account password (if omitted, prompts interactively).
.TP
.B \-\-expire\-password
Force user to change password on first login.
.TP
.B \-\-system
Create as an unprivileged system user account (no aging, UID < 1000).
.TP
.B \-\-samba
Also add the user account to Samba's user database via smbpasswd (if Samba is installed).
.TP
.B \-\-non\-interactive
Run in non-interactive mode; fails if mandatory fields (--username) are missing.
.TP
.B \-\-tui, \-t
Launch interactive Terminal User Interface (dialog / whiptail).
.TP
.B \-\-help, \-h
Display this manual page.
.SH USAGE
Interactive guided account creation:
.B sudo ./Create-User.sh
.PP
Interactive Terminal User Interface:
.B sudo ./Create-User.sh --tui
.PP
Create standard user with SSH key:
.B sudo ./Create-User.sh --username alice --full-name "Alice Smith" --ssh-key ~/.ssh/id_rsa.pub
.PP
Create administrative user non-interactively:
.B sudo ./Create-User.sh -u bob -c "Bob Jones" --admin --groups docker --expire-password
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
# Administrative Group Resolution
# ==============================================================================
resolve_admin_group() {
    # Debian/Ubuntu uses 'sudo', RHEL/Fedora/CentOS/Arch uses 'wheel'
    if [ "$DISTRO" = "ubuntu" ] || [ "$DISTRO" = "debian" ]; then
        if grep -q "^sudo:" /etc/group 2>/dev/null; then
            echo "sudo"
            return 0
        fi
    fi

    if grep -q "^wheel:" /etc/group 2>/dev/null; then
        echo "wheel"
        return 0
    elif grep -q "^sudo:" /etc/group 2>/dev/null; then
        echo "sudo"
        return 0
    fi

    # Fallback to wheel or sudo
    echo "wheel"
}

# ==============================================================================
# Interactive Input Prompting
# ==============================================================================
prompt_interactive_details() {
    log "${GREEN}==============================================================================${NC}"
    log "${GREEN}               Linux User Account Provisioning Wizard                         ${NC}"
    log "${GREEN}==============================================================================${NC}"

    # Prompt Username
    while [ -z "$USERNAME" ]; do
        read -p "Enter Username (lowercase alphanumeric, e.g., jsmith): " input_user
        input_user="${input_user,,}" # Lowercase
        if [[ "$input_user" =~ ^[a-z_][a-z0-9_-]*[$]?$ ]]; then
            if id "$input_user" &>/dev/null; then
                log "${RED}Error: User '$input_user' already exists on this system.${NC}"
            else
                USERNAME="$input_user"
            fi
        else
            log "${RED}Invalid username format. Must start with a letter/underscore and contain only letters, numbers, hyphens, and underscores.${NC}"
        fi
    done

    # Prompt Full Name / Comment
    if [ -z "$FULL_NAME" ]; then
        read -p "Enter Full Name / Description (e.g., John Smith): " FULL_NAME
    fi

    # Prompt Administrative Rights
    if [ "$IS_ADMIN" = "false" ]; then
        local admin_grp
        admin_grp=$(resolve_admin_group)
        read -p "Grant administrative (${admin_grp}) privileges? (y/N): " confirm_admin
        if [[ "$confirm_admin" =~ ^[Yy]$ ]]; then
            IS_ADMIN="true"
        fi
    fi

    # Prompt Login Shell
    read -p "Enter Login Shell [default: ${USER_SHELL}]: " input_shell
    if [ -n "$input_shell" ]; then
        USER_SHELL="$input_shell"
    fi

    # Prompt Secondary Groups
    if [ -z "$SECONDARY_GROUPS" ]; then
        read -p "Enter additional secondary groups (comma-separated, optional): " SECONDARY_GROUPS
    fi

    # Prompt SSH Key
    if [ -z "$SSH_KEY" ]; then
        read -p "Enter Public SSH Key or path to .pub file (optional): " input_ssh
        if [ -n "$input_ssh" ]; then
            SSH_KEY="$input_ssh"
        fi
    fi

    # Prompt Password
    if [ -z "$USER_PASSWORD" ]; then
        while true; do
            read -s -p "Enter Password for ${USERNAME} (leave blank to set interactively later): " p1
            echo ""
            if [ -z "$p1" ]; then
                break
            fi
            read -s -p "Confirm Password: " p2
            echo ""
            if [ "$p1" = "$p2" ]; then
                USER_PASSWORD="$p1"
                break
            else
                log "${RED}Passwords do not match. Please try again.${NC}"
            fi
        done
    fi
}

# ==============================================================================
# User Provisioning Engine
# ==============================================================================
create_user_account() {
    # 1. Validation checks
    if [ -z "$USERNAME" ]; then
        log "${RED}Error: Username cannot be empty.${NC}"
        exit 1
    fi

    if [[ ! "$USERNAME" =~ ^[a-z_][a-z0-9_-]*[$]?$ ]]; then
        log "${RED}Error: Username '${USERNAME}' contains invalid characters.${NC}"
        exit 1
    fi

    if id "$USERNAME" &>/dev/null; then
        log "${RED}Error: User account '${USERNAME}' already exists.${NC}"
        exit 1
    fi

    # Verify shell validity
    if [ ! -x "$USER_SHELL" ] && [ -f /etc/shells ]; then
        if ! grep -Fxq "$USER_SHELL" /etc/shells; then
            log "${YELLOW}Warning: Shell '${USER_SHELL}' not found in /etc/shells. Falling back to /bin/bash.${NC}"
            USER_SHELL="/bin/bash"
        fi
    fi

    # 2. Build group list
    local target_groups=()

    if [ "$IS_ADMIN" = "true" ]; then
        local admin_grp
        admin_grp=$(resolve_admin_group)
        target_groups+=("$admin_grp")
        log "${GREEN}Administrative privileges enabled (group: ${admin_grp}).${NC}"
    fi

    if [ -n "$SECONDARY_GROUPS" ]; then
        IFS=',' read -ra grp_arr <<< "$SECONDARY_GROUPS"
        for grp in "${grp_arr[@]}"; do
            # Trim whitespace
            grp="$(echo "$grp" | tr -d ' ')"
            [ -z "$grp" ] && continue

            if grep -q "^${grp}:" /etc/group 2>/dev/null; then
                target_groups+=("$grp")
            else
                log "${YELLOW}Group '${grp}' does not exist. Creating group...${NC}"
                groupadd "$grp" 2>/dev/null || true
                target_groups+=("$grp")
            fi
        done
    fi

    # 3. Assemble useradd command arguments
    local useradd_args=(-m -s "$USER_SHELL")

    if [ -n "$FULL_NAME" ]; then
        useradd_args+=(-c "$FULL_NAME")
    fi

    if [ -n "$HOME_DIR" ]; then
        useradd_args+=(-d "$HOME_DIR")
    fi

    if [ "$IS_SYSTEM_USER" = "true" ]; then
        useradd_args+=(-r)
    fi

    if [ "${#target_groups[@]}" -gt 0 ]; then
        local group_str
        group_str=$(IFS=,; echo "${target_groups[*]}")
        useradd_args+=(-G "$group_str")
    fi

    log "${YELLOW}Creating user account '${USERNAME}'...${NC}"
    log_to_file "Running useradd ${useradd_args[*]} $USERNAME"

    useradd "${useradd_args[@]}" "$USERNAME"
    local useradd_ret=$?

    if [ $useradd_ret -ne 0 ]; then
        log "${RED}Failed to create user account '${USERNAME}' (exit status: ${useradd_ret}).${NC}"
        exit $useradd_ret
    fi

    log "${GREEN}User account '${USERNAME}' created successfully.${NC}"

    # Resolve home directory
    local actual_home
    actual_home=$(getent passwd "$USERNAME" | cut -d: -f6)
    [ -z "$actual_home" ] && actual_home="/home/${USERNAME}"

    # 4. Password configuration
    if [ -n "$USER_PASSWORD" ]; then
        log "${YELLOW}Setting account password...${NC}"
        echo "${USERNAME}:${USER_PASSWORD}" | chpasswd
        log "${GREEN}Password set successfully.${NC}"
    elif [ "$NON_INTERACTIVE" = "false" ]; then
        log "${YELLOW}Setting password for '${USERNAME}'...${NC}"
        passwd "$USERNAME"
    else
        log "${YELLOW}Notice: No password set. Account is locked until a password or SSH key is configured.${NC}"
    fi

    # Force password expiration if requested
    if [ "$EXPIRE_PASSWORD" = "true" ]; then
        log "${YELLOW}Configuring mandatory password change on first login...${NC}"
        chage -d 0 "$USERNAME" 2>/dev/null || passwd --expire "$USERNAME" 2>/dev/null || true
    fi

    # 5. SSH Key Deployment
    if [ -n "$SSH_KEY" ]; then
        local ssh_key_content=""
        if [ -f "$SSH_KEY" ]; then
            ssh_key_content=$(cat "$SSH_KEY")
        else
            ssh_key_content="$SSH_KEY"
        fi

        if [ -n "$ssh_key_content" ]; then
            log "${YELLOW}Deploying authorized SSH key for '${USERNAME}'...${NC}"
            local ssh_dir="${actual_home}/.ssh"
            local auth_keys_file="${ssh_dir}/authorized_keys"

            mkdir -p "$ssh_dir"
            chmod 700 "$ssh_dir"
            echo "$ssh_key_content" >> "$auth_keys_file"
            chmod 600 "$auth_keys_file"
            chown -R "${USERNAME}:$(id -gn "$USERNAME")" "$ssh_dir"
            log "${GREEN}SSH key deployed to ${auth_keys_file}.${NC}"
            log_to_file "Deployed SSH key for $USERNAME"
        fi
    fi

    # 6. Samba integration (optional)
    if [ "$ENABLE_SAMBA" = "true" ] && command -v smbpasswd &>/dev/null; then
        log "${YELLOW}Adding user '${USERNAME}' to Samba user database...${NC}"
        if [ -n "$USER_PASSWORD" ]; then
            (echo "$USER_PASSWORD"; echo "$USER_PASSWORD") | smbpasswd -s -a "$USERNAME"
        else
            smbpasswd -a "$USERNAME"
        fi
        log "${GREEN}Samba user configured.${NC}"
    fi

    # 7. Print summary report
    print_summary "$actual_home"
}

print_summary() {
    local home_path="$1"
    local user_info
    user_info=$(id "$USERNAME")

    log ""
    log "${GREEN}==============================================================================${NC}"
    log "${GREEN}                   User Account Successfully Created                          ${NC}"
    log "${GREEN}==============================================================================${NC}"
    log "  - Username:       ${GREEN}${USERNAME}${NC}"
    [ -n "$FULL_NAME" ] && log "  - Full Name:      ${FULL_NAME}"
    log "  - Home Directory: ${home_path}"
    log "  - Login Shell:    ${USER_SHELL}"
    log "  - User Identity:  ${user_info}"
    if [ "$IS_ADMIN" = "true" ]; then
        log "  - Admin Rights:   ${GREEN}YES ($(resolve_admin_group))${NC}"
    else
        log "  - Admin Rights:   NO"
    fi
    [ -n "$SSH_KEY" ] && log "  - SSH Access:     ${GREEN}Authorized key installed${NC}"
    [ "$EXPIRE_PASSWORD" = "true" ] && log "  - Password Aging: ${YELLOW}Must change on first login${NC}"
    log "  - Log File:       ${BLUE}${LOG_FILE}${NC}"
    log "${GREEN}==============================================================================${NC}"
    log ""
}

# ==============================================================================
# CLI Argument Parser
# ==============================================================================
parse_args() {
    while [[ $# -gt 0 ]]; do
        case "$1" in
            --username|-u)
                if [ -n "${2:-}" ] && [[ ! "$2" =~ ^-- ]]; then
                    USERNAME="${2,,}"
                    shift 2
                else
                    log "${RED}Error: --username requires a valid username.${NC}"
                    exit 1
                fi
                ;;
            --full-name|-c)
                if [ -n "${2:-}" ] && [[ ! "$2" =~ ^-- ]]; then
                    FULL_NAME="$2"
                    shift 2
                else
                    log "${RED}Error: --full-name requires a name string.${NC}"
                    exit 1
                fi
                ;;
            --shell|-s)
                if [ -n "${2:-}" ] && [[ ! "$2" =~ ^-- ]]; then
                    USER_SHELL="$2"
                    shift 2
                else
                    log "${RED}Error: --shell requires a shell path.${NC}"
                    exit 1
                fi
                ;;
            --home|-d)
                if [ -n "${2:-}" ] && [[ ! "$2" =~ ^-- ]]; then
                    HOME_DIR="$2"
                    shift 2
                else
                    log "${RED}Error: --home requires a directory path.${NC}"
                    exit 1
                fi
                ;;
            --admin|-a)
                IS_ADMIN="true"
                shift
                ;;
            --groups|-g)
                if [ -n "${2:-}" ] && [[ ! "$2" =~ ^-- ]]; then
                    SECONDARY_GROUPS="$2"
                    shift 2
                else
                    log "${RED}Error: --groups requires a comma-separated list.${NC}"
                    exit 1
                fi
                ;;
            --ssh-key|-k)
                if [ -n "${2:-}" ] && [[ ! "$2" =~ ^-- ]]; then
                    SSH_KEY="$2"
                    shift 2
                else
                    log "${RED}Error: --ssh-key requires a key string or path.${NC}"
                    exit 1
                fi
                ;;
            --password|-p)
                if [ -n "${2:-}" ] && [[ ! "$2" =~ ^-- ]]; then
                    USER_PASSWORD="$2"
                    shift 2
                else
                    log "${RED}Error: --password requires a password string.${NC}"
                    exit 1
                fi
                ;;
            --expire-password)
                EXPIRE_PASSWORD="true"
                shift
                ;;
            --system)
                IS_SYSTEM_USER="true"
                shift
                ;;
            --samba)
                ENABLE_SAMBA="true"
                shift
                ;;
            --non-interactive)
                NON_INTERACTIVE="true"
                shift
                ;;
            --tui|-t)
                SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
                if [ -f "${SCRIPT_DIR}/Create-User-TUI.sh" ]; then
                    shift
                    exec bash "${SCRIPT_DIR}/Create-User-TUI.sh" "$@"
                else
                    log "${RED}TUI script not found: ${SCRIPT_DIR}/Create-User-TUI.sh${NC}"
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
        log "Example: sudo $0 --username newuser"
        exit 1
    fi

    detect_distro

    # If username was not provided via CLI, prompt interactively
    if [ -z "$USERNAME" ]; then
        if [ "$NON_INTERACTIVE" = "true" ]; then
            log "${RED}Error: --username is mandatory in non-interactive mode.${NC}"
            exit 1
        fi
        prompt_interactive_details
    fi

    create_user_account
}

# ==============================================================================
# Script Entry Point
# ==============================================================================
main "$@"
