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

get_avail_kb() {
    df --output=avail -k / | tail -n 1 | tr -d ' '
}

format_kb() {
    local kb="$1"
    if [ "$kb" -ge 1048576 ]; then
        echo "$((kb / 1048576)) GB"
    elif [ "$kb" -ge 1024 ]; then
        echo "$((kb / 1024)) MB"
    else
        echo "${kb} KB"
    fi
}

# ==============================================================================
# Documentation / Man Page
# ==============================================================================
show_man_page() {
    cat << "EOF"
.\" Manpage for Clean-System-Storage.sh
.TH CLEAN_SYSTEM_STORAGE 1 "September 2026" "1.0" "User Commands"
.SH NAME
Clean-System-Storage.sh \- Deep clean system journals, package caches, temporary files, and container storage
.SH SYNOPSIS
.B Clean-System-Storage.sh
.RI [ options ]
.SH DESCRIPTION
Clean-System-Storage.sh frees up disk space by vacuuming systemd journal logs,
cleaning package manager caches (APT, DNF, Pacman), purging old crash dumps and
temporary files, pruning disabled Snap revisions and unused Flatpaks, and
optionally pruning unused Docker/Podman container data.

Supports Debian, Ubuntu, Fedora, RHEL, CentOS, AlmaLinux, and Arch Linux.
.SH OPTIONS
--help            Display this manual page
--docker-prune    Enable pruning of unused Docker/Podman container data without prompting
--dry-run         Show current disk usage breakdown without deleting files
--allow-non-root  Allow execution in unprivileged/container test environments without root
.SH USAGE
Run with root privileges:
.B sudo ./Clean-System-Storage.sh
.SH OUTPUT
Colored progress indicators, per-stage cleanup status, and disk space reclaimed summary.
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
    log "${GREEN}Detected Linux Distribution: $DISTRO ${VERSION_ID:-}${NC}"
}

# ==============================================================================
# Dry-Run Storage Inspection
# ==============================================================================
run_dry_run() {
    log "${BLUE}============================================================${NC}"
    log "${BLUE}Storage Usage Inspection (Dry-Run)${NC}"
    log "${BLUE}============================================================${NC}"

    log "\n${YELLOW}Filesystem Status (/):${NC}"
    df -h /

    if command -v journalctl &>/dev/null; then
        log "\n${YELLOW}Systemd Journal Usage:${NC}"
        journalctl --disk-usage 2>/dev/null || true
    fi

    log "\n${YELLOW}Package Cache Directories:${NC}"
    for dir in /var/cache/apt /var/cache/dnf /var/cache/yum /var/cache/pacman; do
        if [ -d "$dir" ]; then
            du -sh "$dir" 2>/dev/null || true
        fi
    done

    log "\n${YELLOW}Temporary Directories:${NC}"
    du -sh /tmp /var/tmp 2>/dev/null || true

    if [ -d /var/lib/systemd/coredump ] || [ -d /var/crash ]; then
        log "\n${YELLOW}Core Dumps & Crash Logs:${NC}"
        du -sh /var/lib/systemd/coredump /var/crash 2>/dev/null || true
    fi

    if [ -S /run/snapd.socket ] && command -v snap &>/dev/null; then
        log "\n${YELLOW}Disabled Snap Revisions:${NC}"
        local snaps
        snaps="$(timeout 5s snap list --all 2>/dev/null | awk '/disabled/{print $1, $3}')"
        if [ -n "$snaps" ]; then
            echo "$snaps"
        else
            echo "None"
        fi
    fi

    if [ -S /var/run/docker.sock ] && command -v docker &>/dev/null; then
        log "\n${YELLOW}Docker Disk Usage:${NC}"
        timeout 5s docker system df 2>/dev/null || true
    fi

    if command -v podman &>/dev/null; then
        log "\n${YELLOW}Podman Disk Usage:${NC}"
        timeout 5s podman system df 2>/dev/null || true
    fi

    log "\n${GREEN}Dry-run completed. No files were deleted.${NC}"
}

# ==============================================================================
# Cleanup Subroutines
# ==============================================================================

clean_journal_logs() {
    log "${YELLOW}[1/6] Vacuuming systemd journal logs...${NC}"
    if command -v journalctl &>/dev/null; then
        journalctl --disk-usage 2>/dev/null || true
        journalctl --vacuum-time=7d 2>/dev/null || true
        journalctl --vacuum-size=200M 2>/dev/null || true
        log "${GREEN}Journal logs cleaned.${NC}"
    else
        log "${YELLOW}journalctl not found. Skipping journal cleanup.${NC}"
    fi
}

clean_package_cache() {
    log "${YELLOW}[2/6] Cleaning package manager caches and orphan packages...${NC}"
    case "$DISTRO" in
        ubuntu|debian)
            log "Running apt-get autoremove..."
            apt-get autoremove -y 2>/dev/null || true
            log "Running apt-get autoclean and clean..."
            apt-get autoclean -y 2>/dev/null || true
            apt-get clean 2>/dev/null || true
            ;;
        fedora|centos|rhel|almalinux|rocky)
            if command -v dnf &>/dev/null; then
                log "Running dnf autoremove..."
                dnf autoremove -y 2>/dev/null || true
                log "Running dnf clean all..."
                dnf clean all 2>/dev/null || true
            elif command -v yum &>/dev/null; then
                log "Running yum clean all..."
                yum clean all 2>/dev/null || true
            fi
            ;;
        arch)
            local orphans
            orphans="$(pacman -Qdtq 2>/dev/null || true)"
            if [ -n "$orphans" ]; then
                log "Removing orphaned packages: $orphans"
                pacman -Rns $orphans --noconfirm 2>/dev/null || true
            else
                log "${GREEN}No orphaned packages found.${NC}"
            fi
            log "Cleaning pacman package cache..."
            if command -v paccache &>/dev/null; then
                paccache -r 2>/dev/null || true
            else
                pacman -Sc --noconfirm 2>/dev/null || true
            fi
            ;;
    esac
    log "${GREEN}Package caches cleaned.${NC}"
}

clean_temp_and_dumps() {
    log "${YELLOW}[3/6] Cleaning temporary files, core dumps, and crash logs...${NC}"
    if [ -d /var/lib/systemd/coredump ]; then
        find /var/lib/systemd/coredump -type f -mtime +3 -delete 2>/dev/null || true
    fi
    if [ -d /var/crash ]; then
        find /var/crash -type f -mtime +7 -delete 2>/dev/null || true
    fi

    # Clean old files in /tmp and /var/tmp (older than 7 days, skip sockets and pipes)
    find /tmp -mindepth 1 -mtime +7 -not -type s -not -type p -delete 2>/dev/null || true
    find /var/tmp -mindepth 1 -mtime +7 -not -type s -not -type p -delete 2>/dev/null || true

    # Clean thumbnail cache across home and root
    find /home -maxdepth 3 -type d -name ".thumbnails" -exec rm -rf {} + 2>/dev/null || true
    find /root -maxdepth 2 -type d -name ".thumbnails" -exec rm -rf {} + 2>/dev/null || true

    log "${GREEN}Temporary files and crash logs cleaned.${NC}"
}

clean_snaps_and_flatpaks() {
    log "${YELLOW}[4/6] Checking for unused Snap and Flatpak data...${NC}"
    if [ -S /run/snapd.socket ] && command -v snap &>/dev/null; then
        local disabled_snaps
        disabled_snaps="$(timeout 5s snap list --all 2>/dev/null | awk '/disabled/{print $1, $3}')"
        if [ -n "$disabled_snaps" ]; then
            log "Removing disabled snap revisions..."
            echo "$disabled_snaps" | while read -r snapname revision; do
                if [ -n "$snapname" ] && [ -n "$revision" ]; then
                    timeout 30s snap remove "$snapname" --revision="$revision" 2>/dev/null || true
                fi
            done
        else
            log "${GREEN}No disabled snap revisions found.${NC}"
        fi
    else
        log "${GREEN}Snapd daemon socket not active. Skipping Snap check.${NC}"
    fi

    if command -v flatpak &>/dev/null; then
        log "Uninstalling unused Flatpak runtimes..."
        timeout 30s flatpak uninstall --unused -y 2>/dev/null || true
    fi
    log "${GREEN}Snap/Flatpak check completed.${NC}"
}

clean_containers() {
    local auto_prune="$1"
    log "${YELLOW}[5/6] Checking container storage (Docker / Podman)...${NC}"

    local found_engine=false

    if [ -S /var/run/docker.sock ] && command -v docker &>/dev/null; then
        found_engine=true
        local do_docker=false
        if [ "$auto_prune" = "true" ]; then
            do_docker=true
        else
            read -p "Do you want to prune unused Docker containers, networks, volumes, and images? (y/n): " confirm_docker
            if [[ "$confirm_docker" =~ ^[Yy]$ ]]; then
                do_docker=true
            fi
        fi

        if [ "$do_docker" = "true" ]; then
            log "Pruning Docker system..."
            timeout 60s docker system prune -af --volumes 2>/dev/null || true
            log "${GREEN}Docker prune completed.${NC}"
        else
            log "${YELLOW}Skipped Docker pruning.${NC}"
        fi
    fi

    if command -v podman &>/dev/null; then
        found_engine=true
        local do_podman=false
        if [ "$auto_prune" = "true" ]; then
            do_podman=true
        else
            read -p "Do you want to prune unused Podman containers, networks, volumes, and images? (y/n): " confirm_podman
            if [[ "$confirm_podman" =~ ^[Yy]$ ]]; then
                do_podman=true
            fi
        fi

        if [ "$do_podman" = "true" ]; then
            log "Pruning Podman system..."
            timeout 60s podman system prune -af --volumes 2>/dev/null || true
            log "${GREEN}Podman prune completed.${NC}"
        else
            log "${YELLOW}Skipped Podman pruning.${NC}"
        fi
    fi

    if [ "$found_engine" = "false" ]; then
        log "${GREEN}No active container engines detected. Skipping container cleanup.${NC}"
    fi
}

# ==============================================================================
# Main Controller
# ==============================================================================
main() {
    local docker_prune=false
    local dry_run=false
    local allow_non_root=false

    for arg in "$@"; do
        case "$arg" in
            --docker-prune)
                docker_prune=true
                ;;
            --dry-run)
                dry_run=true
                ;;
            --allow-non-root)
                allow_non_root=true
                ;;
        esac
    done

    if [ "$dry_run" = "true" ]; then
        run_dry_run
        exit 0
    fi

    if [ "${EUID:-$(id -u)}" -ne 0 ] && [ "$allow_non_root" != "true" ] && [ "${ALLOW_NON_ROOT:-}" != "1" ]; then
        log "${RED}Please run the script as root.${NC}"
        exit 1
    fi

    detect_distro

    local start_kb
    start_kb="$(get_avail_kb)"
    log "${BLUE}Starting available storage on (/): $(format_kb "$start_kb")${NC}"

    clean_journal_logs
    clean_package_cache
    clean_temp_and_dumps
    clean_snaps_and_flatpaks
    clean_containers "$docker_prune"

    local end_kb
    end_kb="$(get_avail_kb)"
    local reclaimed_kb=$((end_kb - start_kb))

    log "\n${BLUE}============================================================${NC}"
    log "${BLUE}Storage Cleanup Summary${NC}"
    log "${BLUE}============================================================${NC}"
    log "Initial Available : $(format_kb "$start_kb")"
    log "Current Available : $(format_kb "$end_kb")"
    if [ "$reclaimed_kb" -gt 0 ]; then
        log "${GREEN}Reclaimed Space   : $(format_kb "$reclaimed_kb")${NC}"
    else
        log "${GREEN}Reclaimed Space   : System was already clean.${NC}"
    fi
    log "${GREEN}Task completed successfully!${NC}"
}

# ==============================================================================
# CLI Dispatcher
# ==============================================================================
if [[ "${1:-}" == "--help" ]]; then
    show_man_page
else
    main "$@"
fi
