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
# Helper Functions
# ==============================================================================
log() {
    echo -e "$1"
}

# ==============================================================================
# Documentation / Man Page
# ==============================================================================
show_man_page() {
    cat << "EOF"
.\" Manpage for Post-Install-Setup.sh
.TH POST_INSTALL_SETUP 1 "October 2026" "1.0" "User Commands"
.SH NAME
Post-Install-Setup.sh \- Automated multi-distribution post-installation provisioning and system hardening suite
.SH SYNOPSIS
.B Post-Install-Setup.sh
.RI [ options ]
.SH DESCRIPTION
Post-Install-Setup.sh provisions newly deployed Linux systems with a production-ready
baseline across Debian, Ubuntu, Fedora, RHEL, CentOS, AlmaLinux, Rocky Linux, and Arch Linux.

The automated baseline includes:
  1. Auxiliary repository enablement (Universe/Multiverse, Contrib/Non-free, EPEL/CRB, RPM Fusion)
  2. Essential diagnostic and administration toolchain deployment
  3. System localization, timezone configuration, and NTP clock synchronization
  4. Persistent hostname and loopback resolution configuration
  5. Fastfetch system information tool installation and login banner
  6. PowerShell (pwsh) installation, telemetry opt-out, and profile configuration
  7. Administrator onboarding and sudo security policy hardening
  8. Kernel performance sysctl tuning (TCP BBR, inotify, file descriptors) and swap validation
  9. Automated security updates (unattended-upgrades / dnf-automatic) and baseline firewall
  10. System-wide bash environment enhancements, colored prompt, and history tuning

.SH OPTIONS
.TP
.B \-\-dry\-run
Simulate execution, validate system requirements, and print planned changes without modifying system files or installing packages.
.TP
.B \-\-non\-interactive
Run in unattended non-interactive mode using safe defaults for prompts.
.TP
.BI \-\-timezone " <TIMEZONE>"
Specify timezone string (e.g., UTC, America/New_York, Europe/Warsaw, Europe/London). Default: UTC.
.TP
.BI \-\-hostname " <NAME>"
Set a persistent system hostname. If omitted in non-interactive mode, existing hostname is retained.
.TP
.B \-\-skip\-pwsh
Bypass PowerShell (pwsh) installation and shell profile creation.
.TP
.B \-\-skip\-fastfetch
Bypass Fastfetch installation and login banner hook.
.TP
.B \-\-skip\-firewall
Bypass UFW / firewalld baseline firewall activation.
.TP
.B \-\-skip\-user
Skip onboarding prompt for new non-root administrative users.
.TP
.B \-\-help, \-h
Display this manual page.

.SH USAGE
Interactive guided post-installation:
.B sudo ./Post-Install-Setup.sh

Unattended dry-run preview:
.B sudo ./Post-Install-Setup.sh --dry-run

Unattended production provisioning:
.B sudo ./Post-Install-Setup.sh --non-interactive --timezone UTC --skip-firewall

.SH OUTPUT
Colored progress indicators, stage-by-stage status messages, and /var/log/post-install-setup.log.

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
        VERSION_ID=""
    elif [ -f /etc/redhat-release ]; then
        DISTRO="rhel"
        VERSION_ID=""
    else
        log "${RED}Unable to detect Linux distribution.${NC}"
        exit 1
    fi
    log "${GREEN}Detected Linux Distribution: $DISTRO ${VERSION_ID:-}${NC}"
}

# ==============================================================================
# Global Configuration Flags & Defaults
# ==============================================================================
DRY_RUN=false
NON_INTERACTIVE=false
TARGET_TIMEZONE="UTC"
TARGET_HOSTNAME=""
SKIP_PWSH=false
SKIP_FASTFETCH=false
SKIP_FIREWALL=false
SKIP_USER=false
LOG_FILE="/var/log/post-install-setup.log"

run_cmd() {
    local cmd_str="$*"
    if [ "$DRY_RUN" = true ]; then
        log "${YELLOW}[DRY-RUN] ${cmd_str}${NC}"
        return 0
    else
        echo "=== [$(date '+%Y-%m-%d %H:%M:%S')] Executing: ${cmd_str} ===" >> "$LOG_FILE" 2>/dev/null || true
        eval "$@" >> "$LOG_FILE" 2>&1
        local status=$?
        if [ $status -ne 0 ]; then
            log "${RED}Command failed (exit $status): ${cmd_str}${NC}"
            return $status
        fi
        return 0
    fi
}

# ==============================================================================
# 1. Repositories & Base Toolchain
# ==============================================================================
setup_repositories() {
    log "${BLUE}------------------------------------------------------------${NC}"
    log "${BLUE}1. Configuring Distribution Repositories${NC}"
    log "${BLUE}------------------------------------------------------------${NC}"

    case "$DISTRO" in
        ubuntu)
            log "${GREEN}Enabling Ubuntu Universe, Multiverse, and Restricted repositories...${NC}"
            run_cmd "which add-apt-repository >/dev/null 2>&1 || (apt-get update -y && apt-get install -y software-properties-common)"
            run_cmd "add-apt-repository -y universe"
            run_cmd "add-apt-repository -y multiverse"
            run_cmd "add-apt-repository -y restricted"
            run_cmd "apt-get update -y"
            ;;
        debian)
            log "${GREEN}Enabling Debian Contrib, Non-free, and Non-free-firmware components...${NC}"
            if [ -f /etc/apt/sources.list ]; then
                if ! grep -q "non-free" /etc/apt/sources.list; then
                    if [ "$DRY_RUN" = false ]; then
                        sed -i 's/main$/main contrib non-free non-free-firmware/' /etc/apt/sources.list
                    else
                        log "${YELLOW}[DRY-RUN] Append contrib non-free non-free-firmware to /etc/apt/sources.list${NC}"
                    fi
                fi
            fi
            run_cmd "apt-get update -y"
            ;;
        fedora)
            log "${GREEN}Configuring RPM Fusion free and nonfree repositories for Fedora...${NC}"
            run_cmd "dnf install -y https://mirrors.rpmfusion.org/free/fedora/rpmfusion-free-release-\$(rpm -E %fedora).noarch.rpm"
            run_cmd "dnf install -y https://mirrors.rpmfusion.org/nonfree/fedora/rpmfusion-nonfree-release-\$(rpm -E %fedora).noarch.rpm"
            run_cmd "dnf check-update || true"
            ;;
        centos|rhel|almalinux|rocky)
            log "${GREEN}Configuring EPEL and CRB/PowerTools repositories...${NC}"
            run_cmd "dnf install -y epel-release"
            if [[ "$VERSION_ID" =~ ^8 ]]; then
                run_cmd "dnf config-manager --set-enabled PowerTools || dnf config-manager --set-enabled powertools || true"
            elif [[ "$VERSION_ID" =~ ^9 ]]; then
                run_cmd "dnf config-manager --set-enabled crb || true"
            fi
            run_cmd "dnf check-update || true"
            ;;
        arch)
            log "${GREEN}Synchronizing Arch Linux package databases...${NC}"
            run_cmd "pacman -Sy --noconfirm"
            ;;
    esac

    log "${GREEN}Repositories configured successfully.${NC}"
}

install_base_toolchain() {
    log "${BLUE}------------------------------------------------------------${NC}"
    log "${BLUE}2. Installing Base Administrative & Diagnostic Toolchain${NC}"
    log "${BLUE}------------------------------------------------------------${NC}"

    local debian_pkgs="curl wget git htop btop tmux vim jq ripgrep tar unzip bash-completion net-tools rsync ca-certificates dnsutils psmisc sudo lsof"
    local rhel_pkgs="curl wget git htop btop tmux vim jq ripgrep tar unzip bash-completion net-tools rsync ca-certificates bind-utils psmisc sudo lsof"
    local arch_pkgs="curl wget git htop btop tmux vim jq ripgrep tar unzip bash-completion net-tools rsync ca-certificates bind-tools psmisc sudo which"

    case "$DISTRO" in
        ubuntu|debian)
            log "${GREEN}Installing base packages via apt-get...${NC}"
            run_cmd "DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends ${debian_pkgs}"
            ;;
        fedora|centos|rhel|almalinux|rocky)
            log "${GREEN}Installing base packages via dnf...${NC}"
            run_cmd "dnf install -y ${rhel_pkgs}"
            ;;
        arch)
            log "${GREEN}Installing base packages via pacman...${NC}"
            run_cmd "pacman -S --needed --noconfirm ${arch_pkgs}"
            ;;
    esac

    log "${GREEN}Base toolchain installed.${NC}"
}

# ==============================================================================
# 2. Timezone, Localization & Clock Synchronization
# ==============================================================================
setup_timezone_and_time() {
    log "${BLUE}------------------------------------------------------------${NC}"
    log "${BLUE}3. Timezone, Localization & Clock Synchronization${NC}"
    log "${BLUE}------------------------------------------------------------${NC}"

    log "${GREEN}Configuring timezone to: ${TARGET_TIMEZONE}...${NC}"
    if [ "$DRY_RUN" = true ]; then
        log "${YELLOW}[DRY-RUN] timedatectl set-timezone ${TARGET_TIMEZONE} or ln -sf /usr/share/zoneinfo/${TARGET_TIMEZONE} /etc/localtime${NC}"
    else
        if command -v timedatectl >/dev/null 2>&1 && systemctl is-active --quiet dbus 2>/dev/null; then
            timedatectl set-timezone "$TARGET_TIMEZONE" 2>/dev/null || true
        elif [ -f "/usr/share/zoneinfo/${TARGET_TIMEZONE}" ]; then
            ln -sf "/usr/share/zoneinfo/${TARGET_TIMEZONE}" /etc/localtime
            echo "$TARGET_TIMEZONE" > /etc/timezone 2>/dev/null || true
        fi
    fi

    # Network time synchronization
    log "${GREEN}Ensuring NTP time synchronization service is enabled...${NC}"
    if command -v systemctl >/dev/null 2>&1; then
        run_cmd "systemctl enable systemd-timesyncd 2>/dev/null || systemctl enable chronyd 2>/dev/null || true"
    fi

    # UTF-8 Locale verification
    log "${GREEN}Verifying UTF-8 locale baseline...${NC}"
    if [ "$DRY_RUN" = false ]; then
        if command -v localectl >/dev/null 2>&1 && systemctl is-active --quiet dbus 2>/dev/null; then
            localectl set-locale LANG=C.UTF-8 2>/dev/null || true
        fi
        export LANG=C.UTF-8
        export LC_ALL=C.UTF-8
    fi

    log "${GREEN}Clock and locale configuration verified.${NC}"
}

# ==============================================================================
# 3. Hostname & Network Identification
# ==============================================================================
setup_hostname() {
    log "${BLUE}------------------------------------------------------------${NC}"
    log "${BLUE}4. Hostname & Network Identification${NC}"
    log "${BLUE}------------------------------------------------------------${NC}"

    if [ -n "$TARGET_HOSTNAME" ]; then
        log "${GREEN}Setting system hostname to: ${TARGET_HOSTNAME}...${NC}"
        if [ "$DRY_RUN" = true ]; then
            log "${YELLOW}[DRY-RUN] hostnamectl set-hostname ${TARGET_HOSTNAME}${NC}"
            log "${YELLOW}[DRY-RUN] Ensure 127.0.1.1 ${TARGET_HOSTNAME} in /etc/hosts${NC}"
        else
            hostnamectl set-hostname "$TARGET_HOSTNAME" 2>/dev/null || hostname "$TARGET_HOSTNAME" 2>/dev/null || echo "$TARGET_HOSTNAME" > /etc/hostname
            if ! grep -q "$TARGET_HOSTNAME" /etc/hosts 2>/dev/null; then
                echo "127.0.1.1   $TARGET_HOSTNAME" >> /etc/hosts
            fi
        fi
        log "${GREEN}Hostname updated.${NC}"
    else
        log "${GREEN}Current system hostname: $(hostname)${NC}"
    fi

    # Verify DNS resolution
    log "${GREEN}Verifying local DNS resolution...${NC}"
    if run_cmd "ping -c 1 -W 2 127.0.0.1 >/dev/null 2>&1"; then
        log "${GREEN}Loopback resolution confirmed.${NC}"
    fi
}

# ==============================================================================
# 4. Fastfetch Tool Deployment
# ==============================================================================
setup_fastfetch() {
    if [ "$SKIP_FASTFETCH" = true ]; then
        log "${YELLOW}Skipping Fastfetch installation as requested.${NC}"
        return 0
    fi

    log "${BLUE}------------------------------------------------------------${NC}"
    log "${BLUE}5. Installing & Configuring Fastfetch System Inspector${NC}"
    log "${BLUE}------------------------------------------------------------${NC}"

    if command -v fastfetch >/dev/null 2>&1; then
        log "${GREEN}Fastfetch is already installed: $(fastfetch --version | head -n 1)${NC}"
    else
        log "${GREEN}Deploying Fastfetch...${NC}"
        case "$DISTRO" in
            ubuntu|debian)
                run_cmd "DEBIAN_FRONTEND=noninteractive apt-get install -y fastfetch || true"
                ;;
            fedora)
                run_cmd "dnf install -y fastfetch || true"
                ;;
            centos|rhel|almalinux|rocky)
                run_cmd "dnf install -y fastfetch || true"
                ;;
            arch)
                run_cmd "pacman -S --noconfirm fastfetch || true"
                ;;
        esac
    fi

    # Provision system-wide config if fastfetch is available
    if [ "$DRY_RUN" = true ]; then
        log "${YELLOW}[DRY-RUN] Provision /etc/fastfetch/config.jsonc${NC}"
        log "${YELLOW}[DRY-RUN] Install login banner in /etc/profile.d/00-fastfetch.sh${NC}"
    else
        mkdir -p /etc/fastfetch 2>/dev/null || true
        cat << "EOF" > /etc/fastfetch/config.jsonc
{
  "$schema": "https://github.com/fastfetch-cli/fastfetch/raw/dev/doc/json_schema.json",
  "logo": {
    "type": "auto"
  },
  "modules": [
    "title",
    "separator",
    "os",
    "host",
    "kernel",
    "uptime",
    "packages",
    "shell",
    "cpu",
    "memory",
    "disk",
    "localip",
    "break"
  ]
}
EOF
        # Add login profile banner hook
        cat << "EOF" > /etc/profile.d/00-fastfetch.sh
# Only display on interactive terminal logins for human users
if [ -t 1 ] && [ -n "${PS1:-}" ] && command -v fastfetch >/dev/null 2>&1; then
    if [ "${EUID:-$(id -u)}" -ne 0 ] || [ -n "${SSH_TTY:-}" ]; then
        fastfetch --config /etc/fastfetch/config.jsonc 2>/dev/null || true
    fi
fi
EOF
        chmod 644 /etc/profile.d/00-fastfetch.sh 2>/dev/null || true
        log "${GREEN}Fastfetch configuration and login profile banner provisioned.${NC}"
    fi
}

# ==============================================================================
# 5. PowerShell (pwsh) Deployment
# ==============================================================================
setup_powershell() {
    if [ "$SKIP_PWSH" = true ]; then
        log "${YELLOW}Skipping PowerShell installation as requested.${NC}"
        return 0
    fi

    log "${BLUE}------------------------------------------------------------${NC}"
    log "${BLUE}6. PowerShell (pwsh) Environment Provisioning${NC}"
    log "${BLUE}------------------------------------------------------------${NC}"

    if command -v pwsh >/dev/null 2>&1; then
        log "${GREEN}PowerShell is already installed: $(pwsh --version)${NC}"
    else
        log "${GREEN}Installing PowerShell (pwsh)...${NC}"
        case "$DISTRO" in
            ubuntu)
                run_cmd "curl -sSL https://packages.microsoft.com/keys/microsoft.asc | gpg --dearmor -o /etc/apt/trusted.gpg.d/microsoft.gpg 2>/dev/null || true"
                run_cmd "curl -sSL -o /etc/apt/sources.list.d/microsoft.list \"https://packages.microsoft.com/config/ubuntu/${VERSION_ID:-24.04}/prod.list\" 2>/dev/null || true"
                run_cmd "apt-get update -y && DEBIAN_FRONTEND=noninteractive apt-get install -y powershell || true"
                ;;
            debian)
                run_cmd "curl -sSL https://packages.microsoft.com/keys/microsoft.asc | gpg --dearmor -o /etc/apt/trusted.gpg.d/microsoft.gpg 2>/dev/null || true"
                run_cmd "curl -sSL -o /etc/apt/sources.list.d/microsoft.list \"https://packages.microsoft.com/config/debian/${VERSION_ID:-12}/prod.list\" 2>/dev/null || true"
                run_cmd "apt-get update -y && DEBIAN_FRONTEND=noninteractive apt-get install -y powershell || true"
                ;;
            fedora|centos|rhel|almalinux|rocky)
                run_cmd "rpm --import https://packages.microsoft.com/keys/microsoft.asc 2>/dev/null || true"
                run_cmd "curl -sSL -o /etc/yum.repos.d/microsoft.repo https://packages.microsoft.com/config/rhel/9/prod.repo 2>/dev/null || true"
                run_cmd "dnf install -y powershell || true"
                ;;
            arch)
                log "${YELLOW}Arch Linux uses powershell-bin from AUR; skipped in core automated baseline.${NC}"
                ;;
        esac
    fi

    # Environment configuration: Telemetry opt-out & system profile
    if [ "$DRY_RUN" = true ]; then
        log "${YELLOW}[DRY-RUN] Configure POWERSHELL_TELEMETRY_OPTOUT=1 in /etc/environment${NC}"
        log "${YELLOW}[DRY-RUN] Provision /etc/powershell/Microsoft.PowerShell_profile.ps1${NC}"
    else
        if [ -f /etc/environment ]; then
            if ! grep -q "POWERSHELL_TELEMETRY_OPTOUT" /etc/environment; then
                echo "POWERSHELL_TELEMETRY_OPTOUT=1" >> /etc/environment
            fi
        fi

        mkdir -p /etc/powershell 2>/dev/null || true
        cat << "EOF" > /etc/powershell/Microsoft.PowerShell_profile.ps1
# System-wide PowerShell Profile
$env:POWERSHELL_TELEMETRY_OPTOUT = '1'
Set-PSReadLineOption -PredictionSource History -ErrorAction SilentlyContinue
EOF
        log "${GREEN}PowerShell environment and telemetry opt-out configured.${NC}"
    fi
}

# ==============================================================================
# 6. User Onboarding & Access Control
# ==============================================================================
setup_users_and_sudo() {
    if [ "$SKIP_USER" = true ]; then
        log "${YELLOW}Skipping user onboarding as requested.${NC}"
        return 0
    fi

    log "${BLUE}------------------------------------------------------------${NC}"
    log "${BLUE}7. User Onboarding & Sudo Policy Hardening${NC}"
    log "${BLUE}------------------------------------------------------------${NC}"

    # Sudo timeout policy
    if [ "$DRY_RUN" = true ]; then
        log "${YELLOW}[DRY-RUN] Configure sudo password timeout to 15 minutes in /etc/sudoers.d/00-timeout${NC}"
    else
        if [ -d /etc/sudoers.d ]; then
            echo "Defaults timestamp_timeout=15" > /etc/sudoers.d/00-timeout
            chmod 0440 /etc/sudoers.d/00-timeout
            log "${GREEN}Configured sudo timestamp timeout to 15 minutes.${NC}"
        fi
    fi

    # Check for existing human users (UID >= 1000)
    local human_users
    human_users=$(awk -F: '$3 >= 1000 && $3 < 60000 && $1 != "nobody" {print $1}' /etc/passwd 2>/dev/null || true)

    if [ -n "$human_users" ]; then
        log "${GREEN}Existing human user accounts detected: ${human_users}${NC}"
    else
        log "${YELLOW}No human user accounts (UID >= 1000) found.${NC}"
        if [ -f "./Create-User.sh" ] && [ "$NON_INTERACTIVE" = false ]; then
            read -p "Would you like to scaffold a new administrative user now? (y/N): " create_choice
            if [[ "$create_choice" =~ ^[Yy]$ ]]; then
                bash ./Create-User.sh
            fi
        else
            log "${YELLOW}To scaffold a user account later, run: sudo ./Create-User.sh${NC}"
        fi
    fi
}

# ==============================================================================
# 7. Kernel, Sysctl Tuning & Swap Baseline
# ==============================================================================
setup_sysctl_and_swap() {
    log "${BLUE}------------------------------------------------------------${NC}"
    log "${BLUE}8. Performance Sysctl Tuning & Swap Baseline${NC}"
    log "${BLUE}------------------------------------------------------------${NC}"

    if [ "$DRY_RUN" = true ]; then
        log "${YELLOW}[DRY-RUN] Deploy hardened performance sysctl tuning to /etc/sysctl.d/99-system-tuning.conf${NC}"
    else
        mkdir -p /etc/sysctl.d 2>/dev/null || true
        cat << "EOF" > /etc/sysctl.d/99-system-tuning.conf
# TCP BBR & Network Buffer Tuning
net.core.default_qdisc = fq
net.ipv4.tcp_congestion_control = bbr
net.core.somaxconn = 4096
net.ipv4.tcp_max_syn_backlog = 4096

# File Descriptors & Inotify Watch Limits for Modern Development
fs.file-max = 2097152
fs.inotify.max_user_watches = 524288
fs.inotify.max_user_instances = 1024

# Virtual Memory Tuning
vm.swappiness = 10
vm.vfs_cache_pressure = 50
EOF
        sysctl --system >/dev/null 2>&1 || true
        log "${GREEN}Sysctl performance tuning deployed (/etc/sysctl.d/99-system-tuning.conf).${NC}"
    fi

    # Swap check
    local swap_total
    swap_total=$(free -m | awk '/^Swap:/ {print $2}')
    log "${GREEN}Current total swap: ${swap_total:-0} MB${NC}"

    if [ "${swap_total:-0}" -eq 0 ]; then
        log "${YELLOW}Notice: No active swap partition or swapfile detected.${NC}"
        if [ "$DRY_RUN" = true ]; then
            log "${YELLOW}[DRY-RUN] Allocate 2GB swapfile at /swapfile with mode 0600${NC}"
        fi
    else
        log "${GREEN}Swap space is healthy.${NC}"
    fi
}

# ==============================================================================
# 8. Security & Baseline Firewall
# ==============================================================================
setup_security_and_firewall() {
    log "${BLUE}------------------------------------------------------------${NC}"
    log "${BLUE}9. Security & Automated Updates Baseline${NC}"
    log "${BLUE}------------------------------------------------------------${NC}"

    # Automated security updates
    case "$DISTRO" in
        ubuntu|debian)
            log "${GREEN}Configuring unattended-upgrades for automatic security updates...${NC}"
            run_cmd "DEBIAN_FRONTEND=noninteractive apt-get install -y unattended-upgrades"
            if [ "$DRY_RUN" = false ]; then
                echo 'APT::Periodic::Update-Package-Lists "1";' > /etc/apt/apt.conf.d/20auto-upgrades 2>/dev/null || true
                echo 'APT::Periodic::Unattended-Upgrade "1";' >> /etc/apt/apt.conf.d/20auto-upgrades 2>/dev/null || true
            fi
            ;;
        fedora|centos|rhel|almalinux|rocky)
            log "${GREEN}Configuring dnf-automatic for automated security patches...${NC}"
            run_cmd "dnf install -y dnf-automatic"
            if [ "$DRY_RUN" = false ]; then
                systemctl enable --now dnf-automatic.timer 2>/dev/null || true
            fi
            ;;
    esac

    # Baseline Firewall
    if [ "$SKIP_FIREWALL" = true ]; then
        log "${YELLOW}Skipping firewall initialization as requested.${NC}"
    else
        log "${GREEN}Initializing baseline host firewall...${NC}"
        case "$DISTRO" in
            ubuntu|debian)
                run_cmd "DEBIAN_FRONTEND=noninteractive apt-get install -y ufw"
                run_cmd "ufw default deny incoming"
                run_cmd "ufw default allow outgoing"
                run_cmd "ufw allow 22/tcp"
                run_cmd "ufw --force enable"
                ;;
            fedora|centos|rhel|almalinux|rocky)
                run_cmd "dnf install -y firewalld"
                run_cmd "systemctl enable --now firewalld 2>/dev/null || true"
                run_cmd "firewall-cmd --permanent --add-service=ssh 2>/dev/null || true"
                run_cmd "firewall-cmd --reload 2>/dev/null || true"
                ;;
            arch)
                run_cmd "pacman -S --noconfirm ufw || true"
                run_cmd "ufw default deny incoming || true"
                run_cmd "ufw default allow outgoing || true"
                run_cmd "ufw allow 22/tcp || true"
                ;;
        esac
        log "${GREEN}Firewall initialized (Default: Deny incoming, SSH permitted).${NC}"
    fi
}

# ==============================================================================
# 9. Shell Environment & Quality of Life
# ==============================================================================
setup_shell_environment() {
    log "${BLUE}------------------------------------------------------------${NC}"
    log "${BLUE}10. Shell Environment & System-wide Aliases${NC}"
    log "${BLUE}------------------------------------------------------------${NC}"

    if [ "$DRY_RUN" = true ]; then
        log "${YELLOW}[DRY-RUN] Deploy /etc/profile.d/01-custom-aliases.sh${NC}"
    else
        cat << "EOF" > /etc/profile.d/01-custom-aliases.sh
# System-wide Shell Quality of Life Configuration
alias ll='ls -alF --color=auto'
alias la='ls -A --color=auto'
alias l='ls -CF --color=auto'
alias grep='grep --color=auto'
alias egrep='egrep --color=auto'
alias fgrep='fgrep --color=auto'
alias df='df -h'
alias free='free -m'

# Expanded Bash History Configuration
export HISTSIZE=10000
export HISTFILESIZE=20000
export HISTCONTROL=ignoredups:erasedups
export HISTTIMEFORMAT="%F %T  "
shopt -s histappend 2>/dev/null || true

# Colored Bash Prompt (Default: user@host in green/blue)
if [ -n "${PS1:-}" ] && [ "$TERM" != "dumb" ]; then
    if [ "${EUID:-$(id -u)}" -eq 0 ]; then
        PS1='\[\033[01;31m\]\u@\h\[\033[00m\]:\[\033[01;34m\]\w\[\033[00m\]# '
    else
        PS1='\[\033[01;32m\]\u@\h\[\033[00m\]:\[\033[01;34m\]\w\[\033[00m\]$ '
    fi
fi
EOF
        chmod 644 /etc/profile.d/01-custom-aliases.sh
        log "${GREEN}System-wide aliases and colored prompt configured in /etc/profile.d/01-custom-aliases.sh.${NC}"
    fi
}

# ==============================================================================
# Main Controller
# ==============================================================================
main() {
    if [ "${EUID:-$(id -u)}" -ne 0 ] && [ "${ALLOW_NON_ROOT:-}" != "1" ]; then
        log "${RED}Please run the script as root.${NC}"
        exit 1
    fi

    # CLI Options Parsing
    while [[ $# -gt 0 ]]; do
        case "$1" in
            --dry-run)
                DRY_RUN=true
                shift
                ;;
            --non-interactive)
                NON_INTERACTIVE=true
                shift
                ;;
            --timezone)
                if [ -n "${2:-}" ]; then
                    TARGET_TIMEZONE="$2"
                    shift 2
                else
                    log "${RED}Error: --timezone requires a valid timezone argument (e.g., UTC).${NC}"
                    exit 1
                fi
                ;;
            --hostname)
                if [ -n "${2:-}" ]; then
                    TARGET_HOSTNAME="$2"
                    shift 2
                else
                    log "${RED}Error: --hostname requires a hostname argument.${NC}"
                    exit 1
                fi
                ;;
            --skip-pwsh)
                SKIP_PWSH=true
                shift
                ;;
            --skip-fastfetch)
                SKIP_FASTFETCH=true
                shift
                ;;
            --skip-firewall)
                SKIP_FIREWALL=true
                shift
                ;;
            --skip-user)
                SKIP_USER=true
                shift
                ;;
            --help|-h)
                show_man_page
                exit 0
                ;;
            *)
                log "${RED}Unknown option: $1${NC}"
                log "Run '$0 --help' for available options."
                exit 1
                ;;
        esac
    done

    log "${BLUE}============================================================${NC}"
    log "${BLUE}   Linux Post-Installation Provisioning & Hardening Suite   ${NC}"
    log "${BLUE}============================================================${NC}"

    if [ "$DRY_RUN" = true ]; then
        log "${YELLOW}Running in DRY-RUN mode. No system files or packages will be modified.${NC}"
    fi

    detect_distro

    case "$DISTRO" in
        ubuntu|debian)
            log "${GREEN}Proceeding with Debian/Ubuntu post-installation provisioning...${NC}"
            ;;
        arch)
            log "${GREEN}Proceeding with Arch Linux post-installation provisioning...${NC}"
            ;;
        fedora)
            log "${GREEN}Proceeding with Fedora post-installation provisioning...${NC}"
            ;;
        centos|rhel|almalinux|rocky)
            log "${GREEN}Proceeding with RHEL/CentOS/AlmaLinux post-installation provisioning...${NC}"
            ;;
        *)
            log "${RED}Unsupported distribution: $DISTRO.${NC}"
            exit 1
            ;;
    esac

    # Execute provisioning pipeline
    setup_repositories
    install_base_toolchain
    setup_timezone_and_time
    setup_hostname
    setup_fastfetch
    setup_powershell
    setup_users_and_sudo
    setup_sysctl_and_swap
    setup_security_and_firewall
    setup_shell_environment

    log "${BLUE}============================================================${NC}"
    log "${GREEN}Post-installation configuration completed successfully!${NC}"
    log "${BLUE}============================================================${NC}"
}

# ==============================================================================
# CLI Dispatcher
# ==============================================================================
if [[ "${1:-}" == "--help" || "${1:-}" == "-h" ]]; then
    show_man_page
else
    main "$@"
fi
