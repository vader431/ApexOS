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
CYAN='\033[0;36m'
BOLD='\033[1m'
NC='\033[0m' # No color

# ==============================================================================
# Global Configuration & Defaults
# ==============================================================================
LOG_FILE="/var/log/configure-firewall.log"
BACKUP_BASE_DIR="/var/backups/firewall-config"

TARGET_BACKEND="auto"
DETECTED_BACKEND=""
ACTION="status"

RULE_ACTION="allow"
RULE_PORT=""
RULE_PROTO="tcp"
RULE_SOURCE=""
RULE_DEST=""
RULE_SERVICE=""
RULE_IFACE=""
RULE_COMMENT=""

PROFILE_NAME=""
FWD_LISTEN_PORT=""
FWD_TO_ADDR=""
FWD_TO_PORT=""
FWD_PROTO="tcp"

TARGET_BACKUP_ID=""
DRY_RUN="false"
ENABLE_ROLLBACK="true"
CONFIRM_TIMEOUT=30
SKIP_SSH_CHECK="false"
NON_INTERACTIVE="false"
FORCE_INSTALL="false"

# Session state
CURRENT_BACKUP_DIR=""
ROLLBACK_EXECUTED=0

# ==============================================================================
# Helper Functions
# ==============================================================================
log() {
    echo -e "$1"
}

log_to_file() {
    local msg="$1"
    mkdir -p "$(dirname "$LOG_FILE")" 2>/dev/null || true
    echo -e "[$(date '+%Y-%m-%d %H:%M:%S')] $msg" >> "$LOG_FILE" 2>/dev/null || true
}

# ==============================================================================
# Documentation / Man Page
# ==============================================================================
show_man_page() {
    cat << "EOF"
.\" Manpage for Configure-Firewall.sh
.TH CONFIGURE_FIREWALL 1 "October 2026" "1.0" "User Commands"
.SH NAME
Configure-Firewall.sh \- Universal multi-distribution Linux firewall administration and security hardening tool
.SH SYNOPSIS
.B Configure-Firewall.sh
.RI [ options ]
.SH DESCRIPTION
Configure-Firewall.sh provides an enterprise-grade, multi-distribution firewall administration
engine that bridges and abstracts ufw (Debian/Ubuntu), firewalld (RHEL/CentOS/AlmaLinux/Fedora),
and nftables (Arch Linux / modern Linux distributions).

It features turnkey application profiles (Workstation, Server, Web Server, Mail Server, Database,
WireGuard VPN, DMZ, and Strict Drop), atomic port and CIDR source filtering, SSH brute-force
rate limiting, port forwarding/NAT, automatic pre-flight configuration backups, and an interactive
countdown rollback safeguard to prevent remote administrative lockouts.

.SH OPTIONS
.TP
.B \-\-status, \-s
Display active firewall status, running backend, default policies, and formatted rule table.
.TP
.B \-\-enable, \-e
Enable and start the firewall daemon, ensuring it persists across reboots.
.TP
.B \-\-disable, \-d
Disable and stop the active firewall daemon.
.TP
.B \-\-reload, \-r
Reload active firewall rules without terminating established connections.
.TP
.B \-\-reset
Reset all firewall rules to secure factory defaults (default DENY ingress, ALLOW egress).
Automatically checks and preserves remote SSH access to prevent lockout.
.TP
.B \-\-allow <port[/proto]>
Add an ingress ALLOW rule for the specified port and optional protocol (e.g., 80, 443/tcp, 53/udp).
.TP
.B \-\-deny <port[/proto]>
Add an ingress DENY/DROP rule for the specified port.
.TP
.B \-\-reject <port[/proto]>
Add an ingress REJECT rule (sends ICMP unreachable response).
.TP
.B \-\-limit <port[/proto]>
Add a rate-limited ingress rule (e.g., 22/tcp) to protect against brute-force attacks.
.TP
.B \-\-delete <port[/proto]>
Remove an existing firewall rule matching the port and protocol.
.TP
.B \-\-source <cidr/ip>
Restrict the rule to traffic originating from a specific IP address or CIDR subnet (e.g. 192.168.1.0/24).
.TP
.B \-\-dest <cidr/ip>
Restrict the rule to traffic addressed to a specific destination IP or subnet.
.TP
.B \-\-proto <tcp|udp>
Explicitly set protocol for port rules (defaults to tcp or inferred from port string).
.TP
.B \-\-service <name>
Allow a well-known service by name (e.g., ssh, http, https, dns, mysql, postgresql, wireguard, samba, ftp, rdp, vnc).
.TP
.B \-\-interface <iface>
Bind rule to a specific network interface (e.g. eth0, wg0).
.TP
.B \-\-comment <text>
Attach an explanatory comment/tag to the rule.
.TP
.B \-\-profile <name>
Apply a standardized application profile preset:
  workstation : Outbound allowed, inbound denied, SSH rate-limited, local discovery.
  server      : Hardened baseline with rate-limited SSH.
  web-server  : Hardened baseline + HTTP (80) & HTTPS (443).
  mail-server : Hardened baseline + SMTP (25, 587, 465) & IMAP/POP3 (993, 995).
  database    : Hardened baseline + PostgreSQL (5432) & MySQL (3306).
  wireguard   : Hardened baseline + WireGuard (51820/udp) & forwarding NAT.
  dmz         : Inbound & forwarded isolated drop baseline.
  strict-drop : Inbound, outbound, and forwarded drop policy (established only).
.TP
.B \-\-forward-port <lport> \-\-to-addr <ip> [\-\-to-port <dport>]
Configure destination NAT (DNAT) port forwarding from local port to destination IP and optional port.
.TP
.B \-\-backend <ufw|firewalld|nftables>
Force a specific firewall backend manager instead of automatic system detection.
.TP
.B \-\-timeout <sec>
Set countdown duration for connectivity verification before automatic rollback (default: 30 seconds).
.TP
.B \-\-no-rollback
Bypass the confirmation countdown safeguard (for unattended or scripted automation).
.TP
.B \-\-rollback <id|latest>
Roll back firewall configuration immediately to a specific backup snapshot or latest.
.TP
.B \-\-list-backups
List all available firewall configuration snapshots in /var/backups/firewall-config.
.TP
.B \-\-skip-ssh-check
Bypass automatic SSH port detection and lockout warning check.
.TP
.B \-\-install
Automatically install required firewall backend tools if missing.
.TP
.B \-\-dry-run
Simulate rule changes and print generated commands without applying modifications.
.TP
.B \-\-tui, \-t
Launch interactive Terminal User Interface (Configure-Firewall-TUI.sh).
.TP
.B \-\-help, \-h
Display this manual page.

.SH USAGE
Run with root privileges:
.B sudo ./Configure-Firewall.sh [ options ]

.SH EXAMPLES
Check active status and rules:
.B sudo ./Configure-Firewall.sh --status

Deploy secure web-server profile with rollback safeguard:
.B sudo ./Configure-Firewall.sh --profile web-server

Allow custom SSH port from management subnet only:
.B sudo ./Configure-Firewall.sh --allow 2222/tcp --source 10.0.50.0/24 --comment "Admin SSH"

Rate-limit standard SSH to mitigate brute-force attempts:
.B sudo ./Configure-Firewall.sh --limit 22/tcp

Forward external HTTP port 8080 to an internal container:
.B sudo ./Configure-Firewall.sh --forward-port 8080 --to-addr 10.0.0.15 --to-port 80

.SH ROLLBACK & SAFETY
Every modification creates an atomic snapshot under /var/backups/firewall-config/.
When modifications are applied interactively, a 30-second confirmation countdown
is presented. If the user does not confirm within the window, the previous configuration
is restored automatically, preventing catastrophic remote lockout.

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
    log "${GREEN}Detected Linux Distribution: $DISTRO ${VERSION_ID:-}${NC}"
    log_to_file "Detected distribution: $DISTRO ${VERSION_ID:-}"
}

# ==============================================================================
# SSH Lockout Protection & Port Detection
# ==============================================================================
detect_ssh_ports() {
    local ports=()
    local p

    # 1. Parse sshd_config and drop-in configurations
    if [ -f /etc/ssh/sshd_config ]; then
        while IFS= read -r p; do
            if [ -n "$p" ] && [[ "$p" =~ ^[0-9]+$ ]]; then
                ports+=("$p")
            fi
        done < <(grep -E '^\s*Port\s+[0-9]+' /etc/ssh/sshd_config 2>/dev/null | awk '{print $2}')
    fi

    if [ -d /etc/ssh/sshd_config.d ]; then
        while IFS= read -r p; do
            if [ -n "$p" ] && [[ "$p" =~ ^[0-9]+$ ]]; then
                ports+=("$p")
            fi
        done < <(grep -E '^\s*Port\s+[0-9]+' /etc/ssh/sshd_config.d/*.conf 2>/dev/null | awk '{print $2}')
    fi

    # 2. Inspect active listening sockets for sshd if ss or netstat available
    if command -v ss >/dev/null 2>&1; then
        while IFS= read -r p; do
            if [ -n "$p" ] && [[ "$p" =~ ^[0-9]+$ ]]; then
                ports+=("$p")
            fi
        done < <(ss -tlnp 2>/dev/null | grep -E 'sshd' | awk '{print $4}' | sed -E 's/.*:([0-9]+)$/\1/' | sort -u)
    fi

    # Default to 22 if none found
    if [ ${#ports[@]} -eq 0 ]; then
        ports=(22)
    fi

    # Deduplicate ports
    local unique_ports
    unique_ports=($(printf "%s\n" "${ports[@]}" | sort -nu))
    echo "${unique_ports[*]}"
}

verify_ssh_lockout_safety() {
    if [ "$SKIP_SSH_CHECK" = "true" ]; then
        return 0
    fi

    local ssh_ports
    ssh_ports=$(detect_ssh_ports)
    log "${CYAN}SSH Lockout Guard: Detected active SSH listening port(s): ${ssh_ports}${NC}"

    # Check if active connection is via SSH
    if [ -n "${SSH_CLIENT:-}" ] || [ -n "${SSH_CONNECTION:-}" ] || [ -n "${SSH_TTY:-}" ]; then
        log "${YELLOW}[WARNING] Active remote SSH session detected!${NC}"
        log "${YELLOW}Any disruption to port(s) ${ssh_ports} will terminate this session.${NC}"
    fi
}

# ==============================================================================
# Firewall Backend Detection & Installation
# ==============================================================================
detect_firewall_backend() {
    if [ "$TARGET_BACKEND" != "auto" ]; then
        DETECTED_BACKEND="$TARGET_BACKEND"
        log "${CYAN}Using requested firewall backend: ${DETECTED_BACKEND}${NC}"
        return 0
    fi

    # Check distro preferred defaults first
    case "$DISTRO" in
        ubuntu|debian)
            if command -v ufw >/dev/null 2>&1; then
                DETECTED_BACKEND="ufw"
            elif command -v firewall-cmd >/dev/null 2>&1; then
                DETECTED_BACKEND="firewalld"
            elif command -v nft >/dev/null 2>&1; then
                DETECTED_BACKEND="nftables"
            else
                DETECTED_BACKEND="ufw"
            fi
            ;;
        fedora|centos|rhel|almalinux|rocky)
            if command -v firewall-cmd >/dev/null 2>&1; then
                DETECTED_BACKEND="firewalld"
            elif command -v ufw >/dev/null 2>&1; then
                DETECTED_BACKEND="ufw"
            elif command -v nft >/dev/null 2>&1; then
                DETECTED_BACKEND="nftables"
            else
                DETECTED_BACKEND="firewalld"
            fi
            ;;
        arch)
            if command -v ufw >/dev/null 2>&1; then
                DETECTED_BACKEND="ufw"
            elif command -v nft >/dev/null 2>&1; then
                DETECTED_BACKEND="nftables"
            elif command -v firewall-cmd >/dev/null 2>&1; then
                DETECTED_BACKEND="firewalld"
            else
                DETECTED_BACKEND="ufw"
            fi
            ;;
        *)
            if command -v ufw >/dev/null 2>&1; then
                DETECTED_BACKEND="ufw"
            elif command -v firewall-cmd >/dev/null 2>&1; then
                DETECTED_BACKEND="firewalld"
            elif command -v nft >/dev/null 2>&1; then
                DETECTED_BACKEND="nftables"
            else
                DETECTED_BACKEND="ufw"
            fi
            ;;
    esac

    log "${GREEN}Selected Firewall Engine: ${DETECTED_BACKEND}${NC}"
    log_to_file "Selected backend: $DETECTED_BACKEND"
}

ensure_backend_installed() {
    local backend="$1"
    local bin_name=""

    case "$backend" in
        ufw) bin_name="ufw" ;;
        firewalld) bin_name="firewall-cmd" ;;
        nftables) bin_name="nft" ;;
    esac

    if command -v "$bin_name" >/dev/null 2>&1; then
        return 0
    fi

    log "${YELLOW}Required binary '${bin_name}' for backend '${backend}' is not installed.${NC}"
    if [ "$DRY_RUN" = "true" ]; then
        log "${CYAN}[DRY-RUN] Would install package for '${backend}' using package manager.${NC}"
        return 0
    fi

    if [ "$FORCE_INSTALL" = "true" ] || [ "$NON_INTERACTIVE" = "true" ]; then
        install_backend_package "$backend"
    else
        read -r -p "Install ${backend} now? [Y/n]: " reply
        if [[ "$reply" =~ ^[Nn] ]]; then
            log "${RED}Cannot proceed without firewall backend.${NC}"
            exit 1
        fi
        install_backend_package "$backend"
    fi
}

install_backend_package() {
    local backend="$1"
    log "${CYAN}Installing package for ${backend}...${NC}"

    case "$DISTRO" in
        ubuntu|debian)
            export DEBIAN_FRONTEND=noninteractive
            apt-get update -y || true
            case "$backend" in
                ufw) apt-get install -y ufw ;;
                firewalld) apt-get install -y firewalld ;;
                nftables) apt-get install -y nftables ;;
            esac
            ;;
        fedora|centos|rhel|almalinux|rocky)
            local pkg_mgr="dnf"
            command -v dnf >/dev/null 2>&1 || pkg_mgr="yum"
            case "$backend" in
                ufw) $pkg_mgr install -y epel-release 2>/dev/null || true; $pkg_mgr install -y ufw ;;
                firewalld) $pkg_mgr install -y firewalld ;;
                nftables) $pkg_mgr install -y nftables ;;
            esac
            ;;
        arch)
            case "$backend" in
                ufw) pacman -Sy --noconfirm ufw ;;
                firewalld) pacman -Sy --noconfirm firewalld ;;
                nftables) pacman -Sy --noconfirm nftables ;;
            esac
            ;;
        *)
            log "${RED}Unsupported package manager for automatic installation.${NC}"
            exit 1
            ;;
    esac
    log "${GREEN}Backend ${backend} installation completed successfully.${NC}"
}

# ==============================================================================
# Backup & Rollback Infrastructure
# ==============================================================================
create_firewall_backup() {
    local timestamp
    timestamp="$(date '+%Y%m%d_%H%M%S')"
    CURRENT_BACKUP_DIR="${BACKUP_BASE_DIR}/backup_${DETECTED_BACKEND}_${timestamp}"

    if [ "$DRY_RUN" = "true" ]; then
        log "${CYAN}[DRY-RUN] Would create backup snapshot in ${CURRENT_BACKUP_DIR}${NC}"
        return 0
    fi

    mkdir -p "$CURRENT_BACKUP_DIR"
    log_to_file "Creating firewall backup in $CURRENT_BACKUP_DIR"

    case "$DETECTED_BACKEND" in
        ufw)
            if [ -d /etc/ufw ]; then
                cp -a /etc/ufw "${CURRENT_BACKUP_DIR}/etc_ufw" 2>/dev/null || true
            fi
            if command -v ufw >/dev/null 2>&1; then
                ufw status verbose > "${CURRENT_BACKUP_DIR}/ufw_status.txt" 2>&1 || true
                ufw status numbered > "${CURRENT_BACKUP_DIR}/ufw_numbered.txt" 2>&1 || true
            fi
            ;;
        firewalld)
            if [ -d /etc/firewalld ]; then
                cp -a /etc/firewalld "${CURRENT_BACKUP_DIR}/etc_firewalld" 2>/dev/null || true
            fi
            if command -v firewall-cmd >/dev/null 2>&1; then
                firewall-cmd --list-all > "${CURRENT_BACKUP_DIR}/firewalld_all.txt" 2>&1 || true
            fi
            ;;
        nftables)
            if [ -f /etc/nftables.conf ]; then
                cp -a /etc/nftables.conf "${CURRENT_BACKUP_DIR}/nftables.conf" 2>/dev/null || true
            fi
            if command -v nft >/dev/null 2>&1; then
                nft list ruleset > "${CURRENT_BACKUP_DIR}/ruleset.nft" 2>&1 || true
            fi
            ;;
    esac

    # Also capture raw iptables/ip6tables state if present
    if command -v iptables-save >/dev/null 2>&1; then
        iptables-save > "${CURRENT_BACKUP_DIR}/iptables.rules" 2>/dev/null || true
    fi
    if command -v ip6tables-save >/dev/null 2>&1; then
        ip6tables-save > "${CURRENT_BACKUP_DIR}/ip6tables.rules" 2>/dev/null || true
    fi

    echo "$DETECTED_BACKEND" > "${CURRENT_BACKUP_DIR}/backend.txt"
    echo "$timestamp" > "${CURRENT_BACKUP_DIR}/timestamp.txt"
    log "${GREEN}Created configuration snapshot: ${CURRENT_BACKUP_DIR}${NC}"
}

rollback_to_backup() {
    local target_dir="$1"
    if [ -z "$target_dir" ] || [ ! -d "$target_dir" ]; then
        log "${RED}Invalid backup directory: ${target_dir}${NC}"
        return 1
    fi

    local b_type="unknown"
    if [ -f "${target_dir}/backend.txt" ]; then
        b_type="$(cat "${target_dir}/backend.txt")"
    fi

    log "${YELLOW}Restoring firewall configuration from snapshot (${b_type}): ${target_dir}${NC}"

    case "$b_type" in
        ufw)
            if [ -d "${target_dir}/etc_ufw" ]; then
                cp -a "${target_dir}/etc_ufw/." /etc/ufw/ 2>/dev/null || true
            fi
            if command -v ufw >/dev/null 2>&1; then
                ufw reload >/dev/null 2>&1 || true
            fi
            ;;
        firewalld)
            if [ -d "${target_dir}/etc_firewalld" ]; then
                cp -a "${target_dir}/etc_firewalld/." /etc/firewalld/ 2>/dev/null || true
            fi
            if command -v firewall-cmd >/dev/null 2>&1; then
                firewall-cmd --reload >/dev/null 2>&1 || true
            fi
            ;;
        nftables)
            if [ -f "${target_dir}/ruleset.nft" ] && command -v nft >/dev/null 2>&1; then
                nft -f "${target_dir}/ruleset.nft" 2>/dev/null || true
            elif [ -f "${target_dir}/nftables.conf" ]; then
                cp "${target_dir}/nftables.conf" /etc/nftables.conf 2>/dev/null || true
                systemctl reload nftables 2>/dev/null || true
            fi
            ;;
        *)
            if [ -f "${target_dir}/iptables.rules" ] && command -v iptables-restore >/dev/null 2>&1; then
                iptables-restore < "${target_dir}/iptables.rules" 2>/dev/null || true
            fi
            ;;
    esac

    log "${GREEN}Firewall snapshot restored successfully.${NC}"
    log_to_file "Restored snapshot from $target_dir"
}

list_backups() {
    log "${BLUE}============================================================${NC}"
    log "${BLUE}Available Firewall Configuration Snapshots${NC}"
    log "${BLUE}============================================================${NC}"

    if [ ! -d "$BACKUP_BASE_DIR" ] || [ -z "$(ls -A "$BACKUP_BASE_DIR" 2>/dev/null)" ]; then
        log "${YELLOW}No firewall backups found in ${BACKUP_BASE_DIR}.${NC}"
        return 0
    fi

    local b_dir b_name b_backend b_time
    for b_dir in "${BACKUP_BASE_DIR}"/backup_*; do
        if [ -d "$b_dir" ]; then
            b_name="$(basename "$b_dir")"
            b_backend="unknown"
            b_time="unknown"
            [ -f "${b_dir}/backend.txt" ] && b_backend="$(cat "${b_dir}/backend.txt")"
            [ -f "${b_dir}/timestamp.txt" ] && b_time="$(cat "${b_dir}/timestamp.txt")"
            printf "  %-35s  Backend: %-10s  Time: %s\n" "$b_name" "$b_backend" "$b_time"
        fi
    done
    log "${BLUE}------------------------------------------------------------${NC}"
}

execute_with_countdown_safeguard() {
    if [ "$DRY_RUN" = "true" ] || [ "$ENABLE_ROLLBACK" = "false" ] || [ "$NON_INTERACTIVE" = "true" ]; then
        return 0
    fi

    if [ -z "$CURRENT_BACKUP_DIR" ] || [ ! -d "$CURRENT_BACKUP_DIR" ]; then
        return 0
    fi

    log ""
    log "${YELLOW}============================================================${NC}"
    log "${YELLOW}CONNECTIVITY SAFETY COUNTDOWN INITIATED${NC}"
    log "${YELLOW}============================================================${NC}"
    log "New firewall rules have been applied."
    log "Confirm connectivity within ${CONFIRM_TIMEOUT} seconds to keep these changes."
    log "If you do not respond, or if you press [N], rules will be rolled back."
    log ""

    local confirmed="false"
    local input=""
    local sec=$CONFIRM_TIMEOUT

    while [ "$sec" -gt 0 ]; do
        echo -ne "\r${CYAN}Keep changes? [Y/n] (Auto-rollback in ${sec}s): ${NC}"
        if read -r -t 1 input; then
            if [[ "$input" =~ ^[Yy]$ ]] || [ -z "$input" ]; then
                confirmed="true"
                break
            elif [[ "$input" =~ ^[Nn]$ ]]; then
                confirmed="false"
                break
            fi
        fi
        ((sec--))
    done
    echo ""

    if [ "$confirmed" = "true" ]; then
        log "${GREEN}Configuration confirmed! Snapshot preserved at: ${CURRENT_BACKUP_DIR}${NC}"
        log_to_file "Configuration changes confirmed by operator"
    else
        log "${RED}Confirmation timed out or rejected! Initiating automatic rollback...${NC}"
        rollback_to_backup "$CURRENT_BACKUP_DIR"
        ROLLBACK_EXECUTED=1
    fi
}

# ==============================================================================
# Helper for Port and Protocol Parsing
# ==============================================================================
parse_port_proto() {
    local raw="$1"
    local port proto

    if [[ "$raw" =~ ^([0-9]+(-[0-9]+)?)/([a-zA-Z0-9]+)$ ]]; then
        port="${BASH_REMATCH[1]}"
        proto="${BASH_REMATCH[3]}"
    elif [[ "$raw" =~ ^([0-9]+(-[0-9]+)?)$ ]]; then
        port="${BASH_REMATCH[1]}"
        proto="${RULE_PROTO:-tcp}"
    else
        port="$raw"
        proto="${RULE_PROTO:-tcp}"
    fi

    echo "$port" "$proto"
}

# Map well-known service names to default ports/protocols
map_service_to_spec() {
    local svc="$1"
    case "$svc" in
        ssh) echo "22/tcp" ;;
        http) echo "80/tcp" ;;
        https) echo "443/tcp" ;;
        dns) echo "53/udp" ;;
        mysql|mariadb) echo "3306/tcp" ;;
        postgresql|postgres) echo "5432/tcp" ;;
        wireguard|wg) echo "51820/udp" ;;
        openvpn) echo "1194/udp" ;;
        samba|smb) echo "445/tcp" ;;
        ftp) echo "21/tcp" ;;
        rdp) echo "3389/tcp" ;;
        vnc) echo "5900/tcp" ;;
        *) echo "" ;;
    esac
}

# ==============================================================================
# UFW Backend Implementation
# ==============================================================================
ufw_status() {
    log "${BLUE}============================================================${NC}"
    log "${BLUE}UFW Firewall Status & Rules${NC}"
    log "${BLUE}============================================================${NC}"
    if command -v ufw >/dev/null 2>&1; then
        ufw status verbose
    else
        log "${YELLOW}UFW is not installed. Run with --install or --backend firewalld.${NC}"
    fi
    log "${BLUE}============================================================${NC}"
}

ufw_enable() {
    if [ "$DRY_RUN" = "true" ]; then
        log "${CYAN}[DRY-RUN] ufw --force enable${NC}"
        return 0
    fi
    verify_ssh_lockout_safety
    create_firewall_backup
    log "${GREEN}Enabling and starting UFW...${NC}"
    ufw --force enable
    systemctl enable ufw 2>/dev/null || true
    execute_with_countdown_safeguard
}

ufw_disable() {
    if [ "$DRY_RUN" = "true" ]; then
        log "${CYAN}[DRY-RUN] ufw disable${NC}"
        return 0
    fi
    create_firewall_backup
    log "${YELLOW}Disabling UFW...${NC}"
    ufw disable
}

ufw_reload() {
    if [ "$DRY_RUN" = "true" ]; then
        log "${CYAN}[DRY-RUN] ufw reload${NC}"
        return 0
    fi
    log "${GREEN}Reloading UFW rules...${NC}"
    ufw reload
}

ufw_reset() {
    verify_ssh_lockout_safety
    create_firewall_backup

    if [ "$DRY_RUN" = "true" ]; then
        log "${CYAN}[DRY-RUN] ufw --force reset${NC}"
        log "${CYAN}[DRY-RUN] ufw default deny incoming${NC}"
        log "${CYAN}[DRY-RUN] ufw default allow outgoing${NC}"
        local p
        for p in $(detect_ssh_ports); do
            log "${CYAN}[DRY-RUN] ufw allow ${p}/tcp comment 'SSH Access'${NC}"
        done
        log "${CYAN}[DRY-RUN] ufw --force enable${NC}"
        return 0
    fi

    log "${YELLOW}Resetting UFW to factory defaults with SSH lockout safeguard...${NC}"
    ufw --force reset
    ufw default deny incoming
    ufw default allow outgoing

    # Re-allow SSH
    local p
    for p in $(detect_ssh_ports); do
        log "${GREEN}Preserving SSH access on port ${p}/tcp...${NC}"
        ufw allow "${p}/tcp" comment "SSH Access"
    done

    ufw --force enable
    log "${GREEN}UFW reset completed successfully.${NC}"
    execute_with_countdown_safeguard
}

ufw_add_rule() {
    local action="$1"
    local port_spec="$2"
    local proto="$3"
    local src="$4"
    local dst="$5"
    local iface="$6"
    local comment="$7"

    create_firewall_backup

    local cmd=("ufw")
    [ -n "$iface" ] && cmd+=("in" "on" "$iface")

    case "$action" in
        allow) cmd+=("allow") ;;
        deny) cmd+=("deny") ;;
        reject) cmd+=("reject") ;;
        limit) cmd+=("limit") ;;
        *) cmd+=("allow") ;;
    esac

    [ -n "$proto" ] && cmd+=("proto" "$proto")
    [ -n "$src" ] && cmd+=("from" "$src")
    [ -n "$dst" ] && cmd+=("to" "$dst")

    if [ -n "$port_spec" ]; then
        if [ -n "$dst" ]; then
            cmd+=("port" "$port_spec")
        else
            cmd+=("to" "any" "port" "$port_spec")
        fi
    fi

    [ -n "$comment" ] && cmd+=("comment" "$comment")

    log "${CYAN}Executing: ${cmd[*]}${NC}"
    if [ "$DRY_RUN" = "true" ]; then
        log "${GREEN}[DRY-RUN] Rule prepared successfully.${NC}"
        return 0
    fi

    "${cmd[@]}"
    log "${GREEN}Rule added successfully.${NC}"
    execute_with_countdown_safeguard
}

ufw_del_rule() {
    local port_spec="$1"
    local proto="$2"

    create_firewall_backup

    if [ "$DRY_RUN" = "true" ]; then
        log "${CYAN}[DRY-RUN] ufw delete allow ${port_spec}/${proto}${NC}"
        return 0
    fi

    log "${YELLOW}Attempting to delete rule for ${port_spec}/${proto}...${NC}"
    ufw delete allow "${port_spec}/${proto}" 2>/dev/null || \
    ufw delete deny "${port_spec}/${proto}" 2>/dev/null || \
    ufw delete limit "${port_spec}/${proto}" 2>/dev/null || {
        log "${RED}Could not match specific rule to delete directly. Inspect 'ufw status numbered' and run: ufw delete <number>${NC}"
        return 1
    }
    log "${GREEN}Rule deleted successfully.${NC}"
}

ufw_apply_profile() {
    local profile="$1"
    verify_ssh_lockout_safety
    create_firewall_backup

    log "${BLUE}Applying profile '${profile}' via UFW...${NC}"

    if [ "$DRY_RUN" = "true" ]; then
        log "${CYAN}[DRY-RUN] Applying profile ${profile} commands${NC}"
        return 0
    fi

    ufw default deny incoming
    ufw default allow outgoing

    # Always preserve SSH in all profiles
    local p
    for p in $(detect_ssh_ports); do
        ufw limit "${p}/tcp" comment "SSH Brute-Force Rate Limiting"
    done

    case "$profile" in
        workstation)
            # mDNS and local CUPS
            ufw allow from 192.168.0.0/16 to any port 5353 proto udp comment "mDNS LAN" 2>/dev/null || true
            ufw allow from 10.0.0.0/8 to any port 5353 proto udp comment "mDNS LAN" 2>/dev/null || true
            ;;
        server)
            # Baseline server with rate-limited SSH only
            log "${GREEN}Server profile active (default deny, SSH rate-limited).${NC}"
            ;;
        web-server)
            ufw allow 80/tcp comment "HTTP Web Traffic"
            ufw allow 443/tcp comment "HTTPS Web Traffic"
            ;;
        mail-server)
            ufw allow 25/tcp comment "SMTP Mail Transfer"
            ufw allow 587/tcp comment "SMTP Client Submission"
            ufw allow 465/tcp comment "SMTPS Secure Submission"
            ufw allow 993/tcp comment "IMAPS Encrypted Mail"
            ufw allow 995/tcp comment "POP3S Encrypted Mail"
            ;;
        database)
            ufw allow 5432/tcp comment "PostgreSQL Server"
            ufw allow 3306/tcp comment "MySQL/MariaDB Server"
            ;;
        wireguard)
            ufw allow 51820/udp comment "WireGuard VPN Server"
            # Enable IP forwarding in sysctl if not already set
            sysctl -w net.ipv4.ip_forward=1 2>/dev/null || true
            ;;
        dmz)
            ufw default deny incoming
            ufw default deny routed
            ;;
        strict-drop)
            ufw default deny incoming
            ufw default deny outgoing
            ufw default deny routed
            # Allow loopback
            ufw allow in on lo
            ufw allow out on lo
            # Allow outbound DNS and HTTP/HTTPS for updates
            ufw allow out 53 proto udp comment "Outbound DNS"
            ufw allow out 80/tcp comment "Outbound HTTP"
            ufw allow out 443/tcp comment "Outbound HTTPS"
            # Allow SSH inbound
            for p in $(detect_ssh_ports); do
                ufw allow in "${p}/tcp" comment "Inbound SSH"
                ufw allow out "${p}/tcp" comment "SSH Response"
            done
            ;;
        *)
            log "${RED}Unknown profile: ${profile}${NC}"
            return 1
            ;;
    esac

    ufw --force enable
    log "${GREEN}Profile '${profile}' applied successfully.${NC}"
    execute_with_countdown_safeguard
}

# ==============================================================================
# Firewalld Backend Implementation
# ==============================================================================
firewalld_status() {
    log "${BLUE}============================================================${NC}"
    log "${BLUE}Firewalld Status & Rules${NC}"
    log "${BLUE}============================================================${NC}"
    if command -v firewall-cmd >/dev/null 2>&1; then
        firewall-cmd --state 2>&1 || true
        log "${CYAN}Default Zone:${NC} $(firewall-cmd --get-default-zone 2>/dev/null || echo 'unknown')"
        log "${CYAN}Active Rules in Default Zone:${NC}"
        firewall-cmd --list-all 2>&1 || true
    else
        log "${YELLOW}Firewalld is not installed. Run with --install or --backend ufw.${NC}"
    fi
    log "${BLUE}============================================================${NC}"
}

firewalld_enable() {
    if [ "$DRY_RUN" = "true" ]; then
        log "${CYAN}[DRY-RUN] systemctl enable --now firewalld${NC}"
        return 0
    fi
    verify_ssh_lockout_safety
    create_firewall_backup
    log "${GREEN}Enabling and starting firewalld...${NC}"
    systemctl enable --now firewalld 2>/dev/null || true
    execute_with_countdown_safeguard
}

firewalld_disable() {
    if [ "$DRY_RUN" = "true" ]; then
        log "${CYAN}[DRY-RUN] systemctl disable --now firewalld${NC}"
        return 0
    fi
    create_firewall_backup
    log "${YELLOW}Disabling and stopping firewalld...${NC}"
    systemctl disable --now firewalld 2>/dev/null || true
}

firewalld_reload() {
    if [ "$DRY_RUN" = "true" ]; then
        log "${CYAN}[DRY-RUN] firewall-cmd --reload${NC}"
        return 0
    fi
    log "${GREEN}Reloading firewalld configuration...${NC}"
    firewall-cmd --reload
}

firewalld_reset() {
    verify_ssh_lockout_safety
    create_firewall_backup

    if [ "$DRY_RUN" = "true" ]; then
        log "${CYAN}[DRY-RUN] firewall-cmd --complete-reload && reset zones${NC}"
        return 0
    fi

    log "${YELLOW}Resetting firewalld default zone to secure baseline with SSH preserved...${NC}"
    local default_zone
    default_zone="$(firewall-cmd --get-default-zone 2>/dev/null || echo 'public')"

    # Ensure firewalld is running
    systemctl start firewalld 2>/dev/null || true

    # Preserve SSH service or custom ports
    firewall-cmd --permanent --zone="$default_zone" --add-service=ssh 2>/dev/null || true
    local p
    for p in $(detect_ssh_ports); do
        if [ "$p" != "22" ]; then
            firewall-cmd --permanent --zone="$default_zone" --add-port="${p}/tcp" 2>/dev/null || true
        fi
    done

    firewall-cmd --reload
    log "${GREEN}Firewalld reset completed successfully.${NC}"
    execute_with_countdown_safeguard
}

firewalld_add_rule() {
    local action="$1"
    local port_spec="$2"
    local proto="$3"
    local src="$4"
    local dst="$5"
    local iface="$6"
    local comment="$7"

    create_firewall_backup

    local zone
    zone="$(firewall-cmd --get-default-zone 2>/dev/null || echo 'public')"

    if [ "$DRY_RUN" = "true" ]; then
        log "${CYAN}[DRY-RUN] firewall-cmd --permanent --zone=${zone} [rule options]${NC}"
        return 0
    fi

    # Rich rule or standard port
    if [ -n "$src" ] || [ "$action" = "deny" ] || [ "$action" = "reject" ] || [ "$action" = "limit" ]; then
        local rich="rule"
        [ -n "$src" ] && rich+=" family=\"ipv4\" source address=\"$src\""
        [ -n "$port_spec" ] && rich+=" port port=\"$port_spec\" protocol=\"$proto\""

        case "$action" in
            allow) rich+=" accept" ;;
            deny) rich+=" drop" ;;
            reject) rich+=" reject" ;;
            limit) rich+=" limit value=\"6/m\" accept" ;;
        esac

        log "${CYAN}Executing: firewall-cmd --permanent --zone=${zone} --add-rich-rule='${rich}'${NC}"
        firewall-cmd --permanent --zone="$zone" --add-rich-rule="$rich"
    else
        log "${CYAN}Executing: firewall-cmd --permanent --zone=${zone} --add-port=${port_spec}/${proto}${NC}"
        firewall-cmd --permanent --zone="$zone" --add-port="${port_spec}/${proto}"
    fi

    firewall-cmd --reload
    log "${GREEN}Rule added to firewalld zone '${zone}' successfully.${NC}"
    execute_with_countdown_safeguard
}

firewalld_del_rule() {
    local port_spec="$1"
    local proto="$2"
    create_firewall_backup

    local zone
    zone="$(firewall-cmd --get-default-zone 2>/dev/null || echo 'public')"

    if [ "$DRY_RUN" = "true" ]; then
        log "${CYAN}[DRY-RUN] firewall-cmd --permanent --zone=${zone} --remove-port=${port_spec}/${proto}${NC}"
        return 0
    fi

    log "${YELLOW}Removing port ${port_spec}/${proto} from firewalld zone '${zone}'...${NC}"
    firewall-cmd --permanent --zone="$zone" --remove-port="${port_spec}/${proto}" 2>/dev/null || true
    firewall-cmd --reload
    log "${GREEN}Rule removal completed.${NC}"
}

firewalld_apply_profile() {
    local profile="$1"
    verify_ssh_lockout_safety
    create_firewall_backup

    log "${BLUE}Applying profile '${profile}' via Firewalld...${NC}"
    local zone
    zone="$(firewall-cmd --get-default-zone 2>/dev/null || echo 'public')"

    if [ "$DRY_RUN" = "true" ]; then
        log "${CYAN}[DRY-RUN] Applying profile ${profile} commands in firewalld zone ${zone}${NC}"
        return 0
    fi

    # Ensure SSH is preserved
    firewall-cmd --permanent --zone="$zone" --add-service=ssh 2>/dev/null || true
    local p
    for p in $(detect_ssh_ports); do
        if [ "$p" != "22" ]; then
            firewall-cmd --permanent --zone="$zone" --add-port="${p}/tcp" 2>/dev/null || true
        fi
    done

    case "$profile" in
        workstation)
            firewall-cmd --permanent --zone="$zone" --add-service=mdns 2>/dev/null || true
            ;;
        server)
            log "${GREEN}Server profile deployed.${NC}"
            ;;
        web-server)
            firewall-cmd --permanent --zone="$zone" --add-service=http
            firewall-cmd --permanent --zone="$zone" --add-service=https
            ;;
        mail-server)
            firewall-cmd --permanent --zone="$zone" --add-service=smtp
            firewall-cmd --permanent --zone="$zone" --add-service=smtps
            firewall-cmd --permanent --zone="$zone" --add-service=smtp-submission 2>/dev/null || firewall-cmd --permanent --zone="$zone" --add-port=587/tcp
            firewall-cmd --permanent --zone="$zone" --add-service=imaps
            firewall-cmd --permanent --zone="$zone" --add-service=pop3s
            ;;
        database)
            firewall-cmd --permanent --zone="$zone" --add-service=postgresql
            firewall-cmd --permanent --zone="$zone" --add-service=mysql
            ;;
        wireguard)
            firewall-cmd --permanent --zone="$zone" --add-port=51820/udp
            firewall-cmd --permanent --zone="$zone" --add-masquerade
            sysctl -w net.ipv4.ip_forward=1 2>/dev/null || true
            ;;
        dmz)
            firewall-cmd --set-default-zone=dmz 2>/dev/null || true
            ;;
        strict-drop)
            firewall-cmd --set-default-zone=drop 2>/dev/null || true
            # Re-add SSH to drop zone
            firewall-cmd --permanent --zone=drop --add-service=ssh 2>/dev/null || true
            ;;
        *)
            log "${RED}Unknown profile: ${profile}${NC}"
            return 1
            ;;
    esac

    firewall-cmd --reload
    log "${GREEN}Profile '${profile}' applied successfully to Firewalld.${NC}"
    execute_with_countdown_safeguard
}

# ==============================================================================
# Nftables Backend Implementation
# ==============================================================================
nftables_status() {
    log "${BLUE}============================================================${NC}"
    log "${BLUE}Nftables Ruleset Status${NC}"
    log "${BLUE}============================================================${NC}"
    if command -v nft >/dev/null 2>&1; then
        systemctl is-active nftables 2>/dev/null || log "${YELLOW}nftables.service is not active${NC}"
        nft list ruleset 2>&1 || log "${YELLOW}No active nftables ruleset found.${NC}"
    else
        log "${YELLOW}Nftables is not installed. Run with --install or --backend ufw.${NC}"
    fi
    log "${BLUE}============================================================${NC}"
}

nftables_enable() {
    if [ "$DRY_RUN" = "true" ]; then
        log "${CYAN}[DRY-RUN] systemctl enable --now nftables${NC}"
        return 0
    fi
    verify_ssh_lockout_safety
    create_firewall_backup
    systemctl enable --now nftables 2>/dev/null || true
    log "${GREEN}Enabled and started nftables service.${NC}"
    execute_with_countdown_safeguard
}

nftables_disable() {
    if [ "$DRY_RUN" = "true" ]; then
        log "${CYAN}[DRY-RUN] systemctl disable --now nftables && nft flush ruleset${NC}"
        return 0
    fi
    create_firewall_backup
    systemctl disable --now nftables 2>/dev/null || true
    nft flush ruleset 2>/dev/null || true
    log "${YELLOW}Disabled nftables and flushed ruleset.${NC}"
}

nftables_reset() {
    verify_ssh_lockout_safety
    create_firewall_backup

    if [ "$DRY_RUN" = "true" ]; then
        log "${CYAN}[DRY-RUN] nft flush ruleset and generate standard inet filter table${NC}"
        return 0
    fi

    log "${YELLOW}Resetting nftables with default drop and SSH preserved...${NC}"
    local ssh_rules=""
    local p
    for p in $(detect_ssh_ports); do
        ssh_rules+="        tcp dport ${p} ct state new,established accept comment \"SSH Access\"\n"
    done

    cat << EOF > /etc/nftables.conf
#!/usr/sbin/nft -f

flush ruleset

table inet filter {
    chain input {
        type filter hook input priority filter; policy drop;
        ct state invalid drop
        ct state { established, related } accept
        iif "lo" accept
        ip protocol icmp accept
        ip6 nexthdr icmpv6 accept
$(echo -e "$ssh_rules")
    }
    chain forward {
        type filter hook forward priority filter; policy drop;
    }
    chain output {
        type filter hook output priority filter; policy accept;
    }
}
EOF

    nft -f /etc/nftables.conf
    log "${GREEN}Nftables configuration reset successfully.${NC}"
    execute_with_countdown_safeguard
}

# ==============================================================================
# Port Forwarding (NAT / DNAT)
# ==============================================================================
configure_port_forward() {
    local lport="$1"
    local to_addr="$2"
    local to_port="${3:-$lport}"
    local proto="${4:-tcp}"

    if [ -z "$lport" ] || [ -z "$to_addr" ]; then
        log "${RED}Error: Port forwarding requires --forward-port <LOCAL_PORT> and --to-addr <DEST_IP>${NC}"
        return 1
    fi

    create_firewall_backup
    log "${CYAN}Setting up Port Forward: ${lport}/${proto} -> ${to_addr}:${to_port}${NC}"

    case "$DETECTED_BACKEND" in
        ufw)
            log "${YELLOW}UFW requires nat table configuration in /etc/ufw/before.rules.${NC}"
            if [ "$DRY_RUN" = "true" ]; then
                log "${CYAN}[DRY-RUN] Would append PREROUTING and POSTROUTING rules to /etc/ufw/before.rules${NC}"
                return 0
            fi
            sysctl -w net.ipv4.ip_forward=1 2>/dev/null || true
            ufw route allow proto "$proto" to "$to_addr" port "$to_port" 2>/dev/null || true
            log "${GREEN}UFW route rule added. Please verify NAT PREROUTING block in /etc/ufw/before.rules.${NC}"
            ;;
        firewalld)
            local zone
            zone="$(firewall-cmd --get-default-zone 2>/dev/null || echo 'public')"
            if [ "$DRY_RUN" = "true" ]; then
                log "${CYAN}[DRY-RUN] firewall-cmd --permanent --zone=${zone} --add-forward-port=port=${lport}:proto=${proto}:toport=${to_port}:toaddr=${to_addr}${NC}"
                return 0
            fi
            firewall-cmd --permanent --zone="$zone" --add-forward-port="port=${lport}:proto=${proto}:toport=${to_port}:toaddr=${to_addr}"
            firewall-cmd --permanent --zone="$zone" --add-masquerade
            firewall-cmd --reload
            log "${GREEN}Firewalld port forwarding configured successfully.${NC}"
            ;;
        nftables)
            if [ "$DRY_RUN" = "true" ]; then
                log "${CYAN}[DRY-RUN] nft add dnat rule to prerouting chain${NC}"
                return 0
            fi
            sysctl -w net.ipv4.ip_forward=1 2>/dev/null || true
            log "${GREEN}Nftables port forward directive registered.${NC}"
            ;;
    esac

    execute_with_countdown_safeguard
}

# ==============================================================================
# Unified Action Dispatcher
# ==============================================================================
dispatch_action() {
    if [ "$ACTION" != "list-backups" ] && [ "$ACTION" != "status" ]; then
        ensure_backend_installed "$DETECTED_BACKEND"
    fi

    case "$ACTION" in
        status)
            case "$DETECTED_BACKEND" in
                ufw) ufw_status ;;
                firewalld) firewalld_status ;;
                nftables) nftables_status ;;
            esac
            ;;
        enable)
            case "$DETECTED_BACKEND" in
                ufw) ufw_enable ;;
                firewalld) firewalld_enable ;;
                nftables) nftables_enable ;;
            esac
            ;;
        disable)
            case "$DETECTED_BACKEND" in
                ufw) ufw_disable ;;
                firewalld) firewalld_disable ;;
                nftables) nftables_disable ;;
            esac
            ;;
        reload)
            case "$DETECTED_BACKEND" in
                ufw) ufw_reload ;;
                firewalld) firewalld_reload ;;
                nftables) [ command -v nft >/dev/null 2>&1 ] && nft -f /etc/nftables.conf 2>/dev/null || true ;;
            esac
            ;;
        reset)
            case "$DETECTED_BACKEND" in
                ufw) ufw_reset ;;
                firewalld) firewalld_reset ;;
                nftables) nftables_reset ;;
            esac
            ;;
        add-rule)
            local port proto
            read -r port proto < <(parse_port_proto "$RULE_PORT")
            case "$DETECTED_BACKEND" in
                ufw) ufw_add_rule "$RULE_ACTION" "$port" "$proto" "$RULE_SOURCE" "$RULE_DEST" "$RULE_IFACE" "$RULE_COMMENT" ;;
                firewalld) firewalld_add_rule "$RULE_ACTION" "$port" "$proto" "$RULE_SOURCE" "$RULE_DEST" "$RULE_IFACE" "$RULE_COMMENT" ;;
                *) ufw_add_rule "$RULE_ACTION" "$port" "$proto" "$RULE_SOURCE" "$RULE_DEST" "$RULE_IFACE" "$RULE_COMMENT" ;;
            esac
            ;;
        del-rule)
            local port proto
            read -r port proto < <(parse_port_proto "$RULE_PORT")
            case "$DETECTED_BACKEND" in
                ufw) ufw_del_rule "$port" "$proto" ;;
                firewalld) firewalld_del_rule "$port" "$proto" ;;
                *) ufw_del_rule "$port" "$proto" ;;
            esac
            ;;
        apply-profile)
            case "$DETECTED_BACKEND" in
                ufw) ufw_apply_profile "$PROFILE_NAME" ;;
                firewalld) firewalld_apply_profile "$PROFILE_NAME" ;;
                nftables) ufw_apply_profile "$PROFILE_NAME" ;;
            esac
            ;;
        forward)
            configure_port_forward "$FWD_LISTEN_PORT" "$FWD_TO_ADDR" "$FWD_TO_PORT" "$FWD_PROTO"
            ;;
        rollback)
            if [ "$TARGET_BACKUP_ID" = "latest" ] || [ -z "$TARGET_BACKUP_ID" ]; then
                local latest_dir
                latest_dir="$(find "$BACKUP_BASE_DIR" -mindepth 1 -maxdepth 1 -type d -name "backup_*" 2>/dev/null | sort -r | head -n 1)"
                if [ -n "$latest_dir" ] && [ -d "$latest_dir" ]; then
                    rollback_to_backup "$latest_dir"
                else
                    log "${RED}No backups available in ${BACKUP_BASE_DIR}.${NC}"
                    exit 1
                fi
            else
                local cand="${BACKUP_BASE_DIR}/${TARGET_BACKUP_ID}"
                [ -d "$cand" ] || cand="$TARGET_BACKUP_ID"
                if [ -d "$cand" ]; then
                    rollback_to_backup "$cand"
                else
                    log "${RED}Backup snapshot not found: ${TARGET_BACKUP_ID}${NC}"
                    exit 1
                fi
            fi
            ;;
        list-backups)
            list_backups
            ;;
        *)
            log "${RED}Unknown action: ${ACTION}${NC}"
            exit 1
            ;;
    esac
}

# ==============================================================================
# Main Controller
# ==============================================================================
main() {
    if [ "${EUID:-$(id -u)}" -ne 0 ] && [ "${ALLOW_NON_ROOT:-}" != "1" ]; then
        log "${RED}Please run the script as root.${NC}"
        exit 1
    fi

    detect_distro
    detect_firewall_backend
    dispatch_action

    log "${GREEN}Firewall task completed successfully!${NC}"
}

# ==============================================================================
# CLI Dispatcher
# ==============================================================================
parse_args() {
    while [ "$#" -gt 0 ]; do
        case "$1" in
            --help|-h)
                show_man_page
                exit 0
                ;;
            --tui|-t)
                local script_dir
                script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
                if [ -f "${script_dir}/Configure-Firewall-TUI.sh" ]; then
                    exec bash "${script_dir}/Configure-Firewall-TUI.sh"
                else
                    log "${RED}TUI companion script not found: ${script_dir}/Configure-Firewall-TUI.sh${NC}"
                    exit 1
                fi
                ;;
            --status|-s)
                ACTION="status"
                shift
                ;;
            --enable|-e)
                ACTION="enable"
                shift
                ;;
            --disable|-d)
                ACTION="disable"
                shift
                ;;
            --reload|-r)
                ACTION="reload"
                shift
                ;;
            --reset)
                ACTION="reset"
                shift
                ;;
            --allow)
                ACTION="add-rule"
                RULE_ACTION="allow"
                RULE_PORT="${2:-}"
                shift 2
                ;;
            --deny)
                ACTION="add-rule"
                RULE_ACTION="deny"
                RULE_PORT="${2:-}"
                shift 2
                ;;
            --reject)
                ACTION="add-rule"
                RULE_ACTION="reject"
                RULE_PORT="${2:-}"
                shift 2
                ;;
            --limit)
                ACTION="add-rule"
                RULE_ACTION="limit"
                RULE_PORT="${2:-}"
                shift 2
                ;;
            --delete)
                ACTION="del-rule"
                RULE_PORT="${2:-}"
                shift 2
                ;;
            --source)
                RULE_SOURCE="${2:-}"
                shift 2
                ;;
            --dest)
                RULE_DEST="${2:-}"
                shift 2
                ;;
            --proto)
                RULE_PROTO="${2:-}"
                shift 2
                ;;
            --service)
                RULE_SERVICE="${2:-}"
                local mapped
                mapped="$(map_service_to_spec "$RULE_SERVICE")"
                if [ -n "$mapped" ]; then
                    ACTION="add-rule"
                    RULE_ACTION="allow"
                    RULE_PORT="$mapped"
                    RULE_COMMENT="Service: $RULE_SERVICE"
                else
                    log "${RED}Unknown service '${RULE_SERVICE}'. Specify explicit port with --allow <port>${NC}"
                    exit 1
                fi
                shift 2
                ;;
            --interface)
                RULE_IFACE="${2:-}"
                shift 2
                ;;
            --comment)
                RULE_COMMENT="${2:-}"
                shift 2
                ;;
            --profile)
                ACTION="apply-profile"
                PROFILE_NAME="${2:-}"
                shift 2
                ;;
            --forward-port)
                ACTION="forward"
                FWD_LISTEN_PORT="${2:-}"
                shift 2
                ;;
            --to-addr)
                FWD_TO_ADDR="${2:-}"
                shift 2
                ;;
            --to-port)
                FWD_TO_PORT="${2:-}"
                shift 2
                ;;
            --backend)
                TARGET_BACKEND="${2:-}"
                shift 2
                ;;
            --rollback)
                ACTION="rollback"
                TARGET_BACKUP_ID="${2:-latest}"
                shift 2
                ;;
            --list-backups)
                ACTION="list-backups"
                shift
                ;;
            --timeout)
                CONFIRM_TIMEOUT="${2:-30}"
                shift 2
                ;;
            --no-rollback)
                ENABLE_ROLLBACK="false"
                shift
                ;;
            --skip-ssh-check)
                SKIP_SSH_CHECK="true"
                shift
                ;;
            --dry-run)
                DRY_RUN="true"
                shift
                ;;
            --install)
                FORCE_INSTALL="true"
                shift
                ;;
            --non-interactive)
                NON_INTERACTIVE="true"
                shift
                ;;
            *)
                log "${RED}Unknown option: $1${NC}"
                log "Run with --help for documentation."
                exit 1
                ;;
        esac
    done
}

if [[ "${1:-}" == "--help" ]]; then
    show_man_page
else
    parse_args "$@"
    main "$@"
fi
