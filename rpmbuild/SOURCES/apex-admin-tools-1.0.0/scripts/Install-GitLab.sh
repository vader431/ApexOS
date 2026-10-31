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
LOG_FILE="/var/log/install-gitlab.log"
GITLAB_EDITION="ce"
EXTERNAL_URL_ARG=""
SKIP_FIREWALL="false"
SKIP_POSTFIX="false"
NON_INTERACTIVE="false"
DRY_RUN="false"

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
.\" Manpage for Install-GitLab.sh
.TH INSTALL_GITLAB 1 "October 2026" "1.0" "User Commands"
.SH NAME
Install-GitLab.sh \- Multi-distribution automated GitLab Omnibus installation and configuration suite
.SH SYNOPSIS
.B Install-GitLab.sh
.RI [ options ]
.SH DESCRIPTION
Install-GitLab.sh automates the pre-flight verification, package repository
configuration, dependency deployment, and initialization of GitLab Omnibus
(Community Edition or Enterprise Edition).
.PP
Supported distributions include:
.B Debian, Ubuntu, RHEL, CentOS, AlmaLinux, Rocky Linux, Fedora,
and
.B Arch Linux.
.SH OPTIONS
.TP
.BI \-\-url ", " \-u " <URL>"
Specify the external URL for GitLab (e.g., http://gitlab.example.com or http://192.168.1.50).
If omitted, prompts interactively or defaults to the host's primary IPv4 address.
.TP
.BI \-\-edition ", " \-e " <ce|ee>"
Select GitLab edition:
.B ce
(Community Edition, default, free and open-source) or
.B ee
(Enterprise Edition).
.TP
.B \-\-skip\-firewall
Do not configure or open HTTP (80) and HTTPS (443) ports in UFW or firewalld.
.TP
.B \-\-skip\-postfix
Do not install local Postfix MTA dependency for notification emails.
.TP
.B \-\-dry\-run
Validate system requirements, pre-flight checks, and display planned actions without modifying system state.
.TP
.B \-\-non\-interactive
Run unattended; accepts all defaults and skips confirmation prompts.
.TP
.B \-\-tui, \-t
Launch interactive Terminal User Interface (dialog / whiptail).
.TP
.B \-\-help, \-h
Display this manual page.
.SH HARDWARE REQUIREMENTS
.TP
.B Memory
Minimum 4 GB RAM required; 8 GB+ RAM strongly recommended for production.
.TP
.B CPU
Minimum 2 CPU cores (4+ cores recommended).
.TP
.B Storage
Minimum 10 GB free space on /opt and /var for package installation and repository databases.
.SH USAGE
Interactive installation with prompts:
.B sudo ./Install-GitLab.sh
.PP
Unattended Community Edition deployment:
.B sudo ./Install-GitLab.sh --url http://git.internal.net --edition ce --non-interactive
.PP
Interactive Terminal User Interface:
.B sudo ./Install-GitLab.sh --tui
.SH OUTPUT
Terminal logs, /etc/gitlab/initial_root_password credentials, and /var/log/install-gitlab.log.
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
    log "${GREEN}Detected Linux Distribution: ${DISTRO_NAME}${NC}"
    log_to_file "Detected distribution: $DISTRO ($DISTRO_NAME, version: ${VERSION_ID:-unknown})"
}

# ==============================================================================
# Pre-Flight System Requirements Verification
# ==============================================================================
check_system_resources() {
    log "${YELLOW}Performing pre-flight hardware and resource validation...${NC}"

    # 1. Total RAM verification (GitLab minimum 4GB, recommended 8GB)
    local total_ram_mb=0
    if [ -f /proc/meminfo ]; then
        total_ram_mb=$(awk '/MemTotal/ {print int($2 / 1024)}' /proc/meminfo)
    fi

    if [ "$total_ram_mb" -lt 3600 ]; then
        log "${RED}WARNING: Low RAM detected (${total_ram_mb} MB). GitLab Omnibus requires at least 4 GB RAM.${NC}"
        log "${YELLOW}Running with less than 4 GB RAM may lead to out-of-memory errors and service failures.${NC}"
        if [ "$NON_INTERACTIVE" = "false" ] && [ "$DRY_RUN" = "false" ]; then
            read -p "Do you wish to continue despite low memory? (y/N): " confirm_ram
            if [[ ! "$confirm_ram" =~ ^[Yy]$ ]]; then
                log "${RED}Installation cancelled due to insufficient RAM.${NC}"
                exit 1
            fi
        fi
    else
        log "${GREEN}RAM Check: PASS (${total_ram_mb} MB detected).${NC}"
    fi

    # 2. CPU cores verification
    local cpu_cores=1
    if command -v nproc &>/dev/null; then
        cpu_cores=$(nproc)
    fi

    if [ "$cpu_cores" -lt 2 ]; then
        log "${YELLOW}WARNING: Single CPU core detected. GitLab recommends at least 2 CPU cores.${NC}"
    else
        log "${GREEN}CPU Cores Check: PASS (${cpu_cores} cores detected).${NC}"
    fi

    # 3. Available disk space on / (minimum 10 GB)
    local root_free_mb
    root_free_mb=$(df -m / | awk 'NR==2 {print $4}')
    if [ "$root_free_mb" -lt 10240 ]; then
        log "${RED}WARNING: Less than 10 GB free space on root filesystem (${root_free_mb} MB free).${NC}"
        log "${YELLOW}GitLab packages and initialization require at least 10 GB free space.${NC}"
        if [ "$NON_INTERACTIVE" = "false" ] && [ "$DRY_RUN" = "false" ]; then
            read -p "Do you wish to continue despite low disk space? (y/N): " confirm_disk
            if [[ ! "$confirm_disk" =~ ^[Yy]$ ]]; then
                log "${RED}Installation cancelled due to insufficient disk space.${NC}"
                exit 1
            fi
        fi
    else
        log "${GREEN}Disk Space Check: PASS (${root_free_mb} MB free on /).${NC}"
    fi

    # 4. Port 80 and 443 conflict inspection
    if command -v ss &>/dev/null; then
        local port_80_busy port_443_busy
        port_80_busy=$(ss -tulpn 2>/dev/null | grep -E ':(80|http)[[:space:]]' || true)
        port_443_busy=$(ss -tulpn 2>/dev/null | grep -E ':(443|https)[[:space:]]' || true)

        if [ -n "$port_80_busy" ] || [ -n "$port_443_busy" ]; then
            log "${YELLOW}Notice: Another web server or service is currently listening on port 80 or 443:${NC}"
            [ -n "$port_80_busy" ] && log "  Port 80:  $port_80_busy"
            [ -n "$port_443_busy" ] && log "  Port 443: $port_443_busy"
            log "${YELLOW}GitLab's bundled Nginx will require these ports or need a custom port in /etc/gitlab/gitlab.rb.${NC}"
        fi
    fi
}

# ==============================================================================
# External URL Resolution
# ==============================================================================
resolve_external_url() {
    if [ -n "$EXTERNAL_URL_ARG" ]; then
        TARGET_URL="$EXTERNAL_URL_ARG"
        log "${GREEN}Using specified external URL: ${TARGET_URL}${NC}"
        return 0
    fi

    # Auto-detect primary host IPv4 address
    local primary_ip=""
    if command -v ip &>/dev/null; then
        primary_ip=$(ip route get 1.1.1.1 2>/dev/null | awk '{for(i=1;i<=NF;i++) if($i=="src") print $(i+1)}')
    fi
    if [ -z "$primary_ip" ]; then
        primary_ip=$(hostname -I 2>/dev/null | awk '{print $1}')
    fi
    [ -z "$primary_ip" ] && primary_ip="127.0.0.1"

    local default_url="http://${primary_ip}"

    if [ "$NON_INTERACTIVE" = "true" ]; then
        TARGET_URL="$default_url"
        log "${GREEN}Non-interactive mode: Defaulting external URL to ${TARGET_URL}${NC}"
        return 0
    fi

    echo ""
    log "${YELLOW}GitLab requires an External URL to generate links and webhooks.${NC}"
    log "Detected primary server IP: ${GREEN}${primary_ip}${NC}"
    read -p "Enter GitLab External URL [default: ${default_url}]: " user_url
    if [ -n "$user_url" ]; then
        TARGET_URL="$user_url"
    else
        TARGET_URL="$default_url"
    fi

    # Ensure URL has protocol scheme
    if [[ ! "$TARGET_URL" =~ ^https?:// ]]; then
        TARGET_URL="http://${TARGET_URL}"
    fi

    log "${GREEN}Configured GitLab External URL: ${TARGET_URL}${NC}"
    log_to_file "Configured external URL: $TARGET_URL"
}

# ==============================================================================
# Distribution-Specific Installation Engines
# ==============================================================================

# Debian / Ubuntu Installation Engine
install_debian_ubuntu() {
    log "${GREEN}Starting Debian/Ubuntu GitLab (${GITLAB_PKG}) deployment...${NC}"

    export DEBIAN_FRONTEND=noninteractive
    export DEBIAN_PRIORITY=critical
    export NEEDRESTART_MODE=a
    export APT_LISTCHANGES_FRONTEND=none
    export UCF_FORCE_CONFFOLD=1
    local dpkg_opts=(-o Dpkg::Options::="--force-confdef" -o Dpkg::Options::="--force-confold" -o Dpkg::Use-Pty=0)

    if [ "$DRY_RUN" = "true" ]; then
        log "${BLUE}[DRY-RUN] Would install dependencies: curl openssh-server ca-certificates tzdata perl${NC}"
        [ "$SKIP_POSTFIX" = "false" ] && log "${BLUE}[DRY-RUN] Would install postfix MTA${NC}"
        log "${BLUE}[DRY-RUN] Would fetch repository script: https://packages.gitlab.com/install/repositories/gitlab/${GITLAB_PKG}/script.deb.sh${NC}"
        log "${BLUE}[DRY-RUN] Would run: EXTERNAL_URL='${TARGET_URL}' apt-get install -y ${GITLAB_PKG}${NC}"
        return 0
    fi

    # Step 1: Install prerequisites
    log "${YELLOW}Step 1/4: Installing required dependencies...${NC}"
    apt-get update -y
    apt-get install -y "${dpkg_opts[@]}" curl openssh-server ca-certificates tzdata perl

    if [ "$SKIP_POSTFIX" = "false" ]; then
        log "${YELLOW}Installing Postfix mail transfer agent...${NC}"
        # Preseed postfix debconf to internet site non-interactively
        debconf-set-selections <<< "postfix postfix/mailname string $(hostname -f 2>/dev/null || echo 'localhost')"
        debconf-set-selections <<< "postfix postfix/main_mailer_type string 'Internet Site'"
        apt-get install -y "${dpkg_opts[@]}" postfix || true
    fi

    # Step 2: Add official GitLab package repository
    log "${YELLOW}Step 2/4: Configuring official GitLab package repository...${NC}"
    local repo_script_url="https://packages.gitlab.com/install/repositories/gitlab/${GITLAB_PKG}/script.deb.sh"
    curl -fsSL "$repo_script_url" | bash
    log_to_file "Configured GitLab APT repository via $repo_script_url"

    # Step 3: Install GitLab package with EXTERNAL_URL
    log "${YELLOW}Step 3/4: Downloading and installing ${GITLAB_PKG} (this may take several minutes)...${NC}"
    EXTERNAL_URL="${TARGET_URL}" apt-get install -y "${dpkg_opts[@]}" "${GITLAB_PKG}"

    # Step 4: Firewall configuration
    if [ "$SKIP_FIREWALL" = "false" ] && command -v ufw &>/dev/null; then
        if ufw status | grep -qw "active"; then
            log "${YELLOW}Step 4/4: Configuring UFW firewall rules...${NC}"
            ufw allow http comment 'GitLab HTTP' || true
            ufw allow https comment 'GitLab HTTPS' || true
            ufw allow OpenSSH comment 'GitLab SSH' || true
            log "${GREEN}UFW rules updated (ports 80, 443, 22 allowed).${NC}"
        fi
    fi
}

# RHEL / CentOS / AlmaLinux / Rocky Linux Engine
install_rhel() {
    log "${GREEN}Starting Enterprise Linux GitLab (${GITLAB_PKG}) deployment...${NC}"

    local pkg_mgr="dnf"
    command -v dnf &>/dev/null || pkg_mgr="yum"

    if [ "$DRY_RUN" = "true" ]; then
        log "${BLUE}[DRY-RUN] Would install dependencies: curl policycoreutils-python-utils openssh-server perl${NC}"
        log "${BLUE}[DRY-RUN] Would fetch repository script: https://packages.gitlab.com/install/repositories/gitlab/${GITLAB_PKG}/script.rpm.sh${NC}"
        log "${BLUE}[DRY-RUN] Would run: EXTERNAL_URL='${TARGET_URL}' ${pkg_mgr} install -y ${GITLAB_PKG}${NC}"
        return 0
    fi

    # Step 1: Install dependencies
    log "${YELLOW}Step 1/4: Installing required dependencies...${NC}"
    local selinux_pkg="policycoreutils-python-utils"
    # On RHEL/CentOS 7, package was named policycoreutils-python
    if [[ "${VERSION_ID:-}" =~ ^7 ]]; then
        selinux_pkg="policycoreutils-python"
    fi
    $pkg_mgr install -y curl "$selinux_pkg" openssh-server perl

    systemctl enable --now sshd 2>/dev/null || true

    if [ "$SKIP_POSTFIX" = "false" ]; then
        log "${YELLOW}Installing Postfix mail transfer agent...${NC}"
        $pkg_mgr install -y postfix
        systemctl enable --now postfix 2>/dev/null || true
    fi

    # Step 2: Add official GitLab package repository
    log "${YELLOW}Step 2/4: Configuring official GitLab package repository...${NC}"
    local repo_script_url="https://packages.gitlab.com/install/repositories/gitlab/${GITLAB_PKG}/script.rpm.sh"
    curl -fsSL "$repo_script_url" | bash
    log_to_file "Configured GitLab RPM repository via $repo_script_url"

    # Step 3: Install GitLab package
    log "${YELLOW}Step 3/4: Downloading and installing ${GITLAB_PKG} (this may take several minutes)...${NC}"
    EXTERNAL_URL="${TARGET_URL}" $pkg_mgr install -y "${GITLAB_PKG}"

    # Step 4: Firewall configuration
    if [ "$SKIP_FIREWALL" = "false" ] && command -v firewall-cmd &>/dev/null; then
        if systemctl is-active --quiet firewalld; then
            log "${YELLOW}Step 4/4: Configuring firewalld rules...${NC}"
            firewall-cmd --permanent --add-service=http || true
            firewall-cmd --permanent --add-service=https || true
            firewall-cmd --permanent --add-service=ssh || true
            firewall-cmd --reload || true
            log "${GREEN}Firewalld rules reloaded (services http, https, ssh allowed).${NC}"
        fi
    fi
}

# Fedora Engine (Uses compatible RHEL stream or Docker guidance)
install_fedora() {
    log "${GREEN}Starting Fedora GitLab (${GITLAB_PKG}) deployment...${NC}"
    log "${YELLOW}Note: GitLab distributes RPM packages compiled for Enterprise Linux (EL).${NC}"
    log "${YELLOW}Configuring EL repository stream for Fedora package compatibility...${NC}"

    if [ "$DRY_RUN" = "true" ]; then
        log "${BLUE}[DRY-RUN] Would configure EL repository stream and install dependencies on Fedora.${NC}"
        return 0
    fi

    # Step 1: Install dependencies
    log "${YELLOW}Step 1/4: Installing required dependencies...${NC}"
    dnf install -y curl policycoreutils-python-utils openssh-server perl

    systemctl enable --now sshd 2>/dev/null || true

    # Step 2: Add repository script
    log "${YELLOW}Step 2/4: Configuring GitLab package repository...${NC}"
    curl -fsSL "https://packages.gitlab.com/install/repositories/gitlab/${GITLAB_PKG}/script.rpm.sh" | bash

    # Step 3: Install GitLab package
    log "${YELLOW}Step 3/4: Installing ${GITLAB_PKG}...${NC}"
    EXTERNAL_URL="${TARGET_URL}" dnf install -y --allowerasing "${GITLAB_PKG}"

    # Step 4: Firewall configuration
    if [ "$SKIP_FIREWALL" = "false" ] && command -v firewall-cmd &>/dev/null; then
        if systemctl is-active --quiet firewalld; then
            firewall-cmd --permanent --add-service=http || true
            firewall-cmd --permanent --add-service=https || true
            firewall-cmd --reload || true
        fi
    fi
}

# Arch Linux Engine
install_arch() {
    log "${GREEN}Starting Arch Linux GitLab deployment...${NC}"
    log "${YELLOW}Notice: Official Omnibus packages are maintained for Debian/Ubuntu and RHEL.${NC}"
    log "${YELLOW}On Arch Linux, GitLab is distributed either through native AUR packages or Docker.${NC}"

    if [ "$DRY_RUN" = "true" ]; then
        log "${BLUE}[DRY-RUN] Would verify Docker/Podman availability or native Arch packages.${NC}"
        return 0
    fi

    if command -v docker &>/dev/null; then
        log "${GREEN}Docker detected on Arch Linux. Deploying official GitLab Omnibus container...${NC}"
        local container_img="gitlab/${GITLAB_PKG}:latest"

        # Create persistent GitLab directories
        mkdir -p /srv/gitlab/config /srv/gitlab/logs /srv/gitlab/data

        docker run --detach \
            --hostname "$(hostname -f 2>/dev/null || echo 'gitlab.local')" \
            --publish 443:443 --publish 80:80 --publish 2222:22 \
            --name gitlab \
            --restart always \
            --volume /srv/gitlab/config:/etc/gitlab \
            --volume /srv/gitlab/logs:/var/log/gitlab \
            --volume /srv/gitlab/data:/var/opt/gitlab \
            --env GITLAB_OMNIBUS_CONFIG="external_url '${TARGET_URL}';" \
            --shm-size 256m \
            "$container_img"

        log "${GREEN}GitLab Docker container started successfully!${NC}"
    else
        log "${RED}Docker is not installed on Arch Linux.${NC}"
        log "${YELLOW}To run GitLab on Arch, please install Docker first or run:${NC}"
        log "  sudo pacman -S --noconfirm docker"
        log "  sudo systemctl enable --now docker"
        exit 1
    fi
}

# ==============================================================================
# Post-Installation & Verification
# ==============================================================================
post_install() {
    if [ "$DRY_RUN" = "true" ]; then
        log "${GREEN}[DRY-RUN] Pre-flight checks passed successfully! Ready for installation.${NC}"
        return 0
    fi

    log ""
    log "${GREEN}==============================================================================${NC}"
    log "${GREEN}           GitLab (${GITLAB_PKG}) Installation Completed Successfully!        ${NC}"
    log "${GREEN}==============================================================================${NC}"
    log ""
    log "  1. Web Interface Access:"
    log "     ${GREEN}${TARGET_URL}${NC}"
    log ""
    log "  2. Administrator Credentials:"
    log "     Username: ${GREEN}root${NC}"

    if [ -f /etc/gitlab/initial_root_password ]; then
        local initial_pass
        initial_pass=$(grep -E '^Password:' /etc/gitlab/initial_root_password | awk '{print $2}' || true)
        if [ -n "$initial_pass" ]; then
            log "     Password: ${YELLOW}${initial_pass}${NC}"
            log "     ${YELLOW}(Stored in: /etc/gitlab/initial_root_password - expires in 24 hours!)${NC}"
        fi
    elif [ -f /srv/gitlab/config/initial_root_password ]; then
        local initial_pass
        initial_pass=$(grep -E '^Password:' /srv/gitlab/config/initial_root_password | awk '{print $2}' || true)
        log "     Password: ${YELLOW}${initial_pass}${NC}"
        log "     ${YELLOW}(Stored in: /srv/gitlab/config/initial_root_password)${NC}"
    else
        log "     ${YELLOW}Initial root password will be stored in: /etc/gitlab/initial_root_password${NC}"
    fi

    log ""
    log "  3. Service Management:"
    log "     Check Status:    ${BLUE}sudo gitlab-ctl status${NC}"
    log "     Restart Services:${BLUE}sudo gitlab-ctl restart${NC}"
    log "     Reconfigure:     ${BLUE}sudo gitlab-ctl reconfigure${NC}"
    log "     View Logs:       ${BLUE}sudo gitlab-ctl tail${NC}"
    log ""
    log "  4. Log File:"
    log "     Installation logs saved to: ${BLUE}${LOG_FILE}${NC}"
    log "${GREEN}==============================================================================${NC}"
    log ""

    log_to_file "GitLab installation finished successfully. External URL: $TARGET_URL"
}

# ==============================================================================
# CLI Argument Parser
# ==============================================================================
parse_args() {
    while [[ $# -gt 0 ]]; do
        case "$1" in
            --url|-u)
                if [ -n "${2:-}" ] && [[ ! "$2" =~ ^-- ]]; then
                    EXTERNAL_URL_ARG="$2"
                    shift 2
                else
                    log "${RED}Error: --url requires a valid URL argument.${NC}"
                    exit 1
                fi
                ;;
            --edition|-e)
                if [ -n "${2:-}" ] && [[ "$2" =~ ^(ce|ee)$ ]]; then
                    GITLAB_EDITION="${2,,}"
                    shift 2
                else
                    log "${RED}Error: --edition must be either 'ce' or 'ee'.${NC}"
                    exit 1
                fi
                ;;
            --skip-firewall)
                SKIP_FIREWALL="true"
                shift
                ;;
            --skip-postfix)
                SKIP_POSTFIX="true"
                shift
                ;;
            --dry-run)
                DRY_RUN="true"
                shift
                ;;
            --non-interactive)
                NON_INTERACTIVE="true"
                shift
                ;;
            --tui|-t)
                SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
                if [ -f "${SCRIPT_DIR}/Install-GitLab-TUI.sh" ]; then
                    shift
                    exec bash "${SCRIPT_DIR}/Install-GitLab-TUI.sh" "$@"
                else
                    log "${RED}TUI script not found: ${SCRIPT_DIR}/Install-GitLab-TUI.sh${NC}"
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
        log "Example: sudo $0 --edition ce"
        exit 1
    fi

    # Map edition to package name
    if [ "$GITLAB_EDITION" = "ee" ]; then
        GITLAB_PKG="gitlab-ee"
    else
        GITLAB_PKG="gitlab-ce"
    fi

    log "${GREEN}Starting GitLab Omnibus (${GITLAB_PKG^^}) Installation Suite...${NC}"
    log_to_file "Started GitLab installation suite. Edition: $GITLAB_PKG"

    detect_distro
    check_system_resources
    resolve_external_url

    case "$DISTRO" in
        ubuntu|debian)
            install_debian_ubuntu
            ;;
        centos|rhel|almalinux|rocky)
            install_rhel
            ;;
        fedora)
            install_fedora
            ;;
        arch)
            install_arch
            ;;
        *)
            log "${RED}Unsupported Linux distribution: $DISTRO${NC}"
            exit 1
            ;;
    esac

    post_install
}

# ==============================================================================
# CLI Dispatcher
# ==============================================================================
main "$@"
