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
.\" Manpage for Upgrade-Linux-Distribution.sh
.TH UPGRADE_LINUX_DISTRIBUTION 1 "September 2026" "1.0" "User Commands"
.SH NAME
Upgrade-Linux-Distribution.sh \- Automated major distribution release upgrade with safety pre-flight checks
.SH SYNOPSIS
.B Upgrade-Linux-Distribution.sh
.RI [ options ]
.SH DESCRIPTION
Performs major version release upgrades for supported Linux distributions:
Debian, Ubuntu, Fedora, RHEL/CentOS/AlmaLinux, and Arch Linux.
Includes pre-flight safety validations for root privileges, available disk
space (/ and /boot), terminal multiplexer detection (tmux/screen), and package
database health before executing upgrades.
.SH OPTIONS
.TP
.B \-\-check\-only, \-c
Run pre-flight checks and check for available release upgrades without modifying system state.
.TP
.BI \-\-target\-ver " <VERSION>"
Specify the target major release version or codename (for Debian, Ubuntu, Fedora, or RHEL upgrades).
.TP
.B \-\-non\-interactive
Run in non-interactive mode; assumes default answers to prompts where safe.
.TP
.B \-\-devel, \-d
Allow upgrading to development or interim releases (Ubuntu do-release-upgrade -d).
.TP
.B \-\-prompt\-normal
Configure /etc/update-manager/release-upgrades Prompt=normal (check for interim releases).
.TP
.B \-\-prompt\-lts
Configure /etc/update-manager/release-upgrades Prompt=lts (only upgrade to LTS releases).
.TP
.B \-\-native\-apt
Perform direct APT sources & dist-upgrade (bypasses do-release-upgrade quirks).
.TP
.B \-\-allow\-third\-party
Allow keeping third-party package repositories during Ubuntu release upgrade.
.TP
.B \-\-skip\-tmux\-warn
Bypass the warning when running over an SSH session without tmux or screen.
.TP
.B \-\-tui, \-t
Launch interactive Terminal User Interface (dialog / whiptail).
.TP
.B \-\-help, \-h
Display this manual page.
.SH USAGE
Run with root privileges:
.B sudo ./Upgrade-Linux-Distribution.sh
.PP
Pre-flight check only:
.B sudo ./Upgrade-Linux-Distribution.sh --check-only
.SH OUTPUT
Colored progress logging, pre-flight safety reports, and post-upgrade reboot status.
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
    elif [ -f /etc/debian_version ]; then
        DISTRO="debian"
        VERSION_ID=$(cat /etc/debian_version)
    elif [ -f /etc/redhat-release ]; then
        DISTRO="rhel"
    else
        log "${RED}Unable to detect Linux distribution.${NC}"
        exit 1
    fi
    log "${GREEN}Detected Linux Distribution: $DISTRO ${VERSION_ID:-} (${VERSION_CODENAME:-unknown})${NC}"
}

# ==============================================================================
# Pre-Flight Safety & Validation Functions
# ==============================================================================
check_session_safety() {
    if [ -n "${SSH_CONNECTION:-}" ] || [ -n "${SSH_TTY:-}" ]; then
        if [ -z "${TMUX:-}" ] && [ -z "${STY:-}" ]; then
            log "${YELLOW}============================================================${NC}"
            log "${YELLOW}WARNING: Active SSH session detected without tmux or screen!${NC}"
            log "${YELLOW}If your network disconnects during a major upgrade, your${NC}"
            log "${YELLOW}system may be left in an unbootable state.${NC}"
            log "${YELLOW}============================================================${NC}"
            if [ "$SKIP_TMUX_WARN" = "false" ] && [ "$NON_INTERACTIVE" = "false" ]; then
                read -p "Do you want to proceed anyway? (y/N): " confirm_session
                if [[ ! "$confirm_session" =~ ^[Yy]$ ]]; then
                    log "${RED}Aborted upgrade for session safety. Please run inside tmux or screen.${NC}"
                    exit 1
                fi
            fi
        else
            log "${GREEN}[PASS] Running inside terminal multiplexer (${TMUX:+tmux}${STY:+screen}).${NC}"
        fi
    fi
}

check_disk_space() {
    log "${BLUE}Checking available disk space for upgrade...${NC}"
    local min_root_mb=5000
    local min_boot_mb=150

    local root_free_mb
    root_free_mb=$(df -BM / | awk 'NR==2 {gsub("M",""); print $4}')

    if [ "$root_free_mb" -lt "$min_root_mb" ]; then
        log "${RED}[FAIL] Insufficient disk space on /: ${root_free_mb}MB available, minimum ${min_root_mb}MB required.${NC}"
        if [ "$CHECK_ONLY" = "false" ]; then
            exit 1
        fi
    else
        log "${GREEN}[PASS] Root filesystem (/) has ${root_free_mb}MB free (>= ${min_root_mb}MB).${NC}"
    fi

    # Check /boot (either separate mount or part of /)
    local boot_mount
    boot_mount=$(df -P /boot | awk 'NR==2 {print $6}')
    local boot_free_mb
    boot_free_mb=$(df -BM /boot | awk 'NR==2 {gsub("M",""); print $4}')

    if [ "$boot_free_mb" -lt "$min_boot_mb" ]; then
        log "${RED}[FAIL] Insufficient disk space on /boot (${boot_mount}): ${boot_free_mb}MB available, minimum ${min_boot_mb}MB required.${NC}"
        if [ "$CHECK_ONLY" = "false" ]; then
            exit 1
        fi
    else
        log "${GREEN}[PASS] Boot filesystem (/boot) has ${boot_free_mb}MB free (>= ${min_boot_mb}MB).${NC}"
    fi
}

check_package_manager_health() {
    log "${BLUE}Checking package manager database integrity...${NC}"
    case "$DISTRO" in
        ubuntu|debian)
            if [ -f /var/lib/dpkg/lock ] || [ -f /var/lib/dpkg/lock-frontend ] || [ -f /var/lib/apt/lists/lock ]; then
                # Check if another process is actively holding the lock
                if fuser /var/lib/dpkg/lock-frontend &>/dev/null || fuser /var/lib/apt/lists/lock &>/dev/null; then
                    log "${RED}[FAIL] Another package manager process is currently running.${NC}"
                    exit 1
                fi
            fi
            if ! dpkg --audit &>/dev/null; then
                log "${YELLOW}[WARN] Package database has unconfigured or broken packages.${NC}"
                log "${YELLOW}Attempting to repair with dpkg --configure -a...${NC}"
                if [ "$CHECK_ONLY" = "false" ]; then
                    dpkg --configure -a || true
                fi
            else
                log "${GREEN}[PASS] Debian/Ubuntu package database is consistent.${NC}"
            fi
            ;;
        fedora|centos|rhel|almalinux)
            if command -v dnf &>/dev/null; then
                log "${GREEN}[PASS] DNF package manager detected.${NC}"
            fi
            ;;
        arch)
            if [ -f /var/lib/pacman/db.lck ]; then
                log "${RED}[FAIL] Pacman lock file exists: /var/lib/pacman/db.lck${NC}"
                if [ "$CHECK_ONLY" = "false" ]; then
                    exit 1
                fi
            else
                log "${GREEN}[PASS] Pacman database lock check passed.${NC}"
            fi
            ;;
    esac
}

preflight_checks() {
    log "${YELLOW}============================================================${NC}"
    log "${YELLOW}Running Pre-Flight Safety Validations${NC}"
    log "${YELLOW}============================================================${NC}"

    check_session_safety
    check_disk_space
    check_package_manager_health

    if [ "$CHECK_ONLY" = "true" ]; then
        log "${GREEN}Pre-flight validations completed successfully in check-only mode.${NC}"
        return 0
    fi

    if [ "$NON_INTERACTIVE" = "false" ]; then
        log "${YELLOW}------------------------------------------------------------${NC}"
        log "${YELLOW}IMPORTANT: Major distribution upgrades will replace core system${NC}"
        log "${YELLOW}packages and may take significant time.${NC}"
        log "${YELLOW}------------------------------------------------------------${NC}"
        read -p "Do you have active backups and wish to proceed? (y/N): " confirm_upgrade
        if [[ ! "$confirm_upgrade" =~ ^[Yy]$ ]]; then
            log "${YELLOW}Upgrade cancelled by user.${NC}"
            exit 0
        fi
    fi
}

# ==============================================================================
# Distribution-Specific Upgrade Engines
# ==============================================================================

# ------------------------------------------------------------------------------
# Debian Upgrade Engine
# ------------------------------------------------------------------------------
upgrade_debian() {
    local current_codename="${VERSION_CODENAME:-}"
    if [ -z "$current_codename" ] && [ -f /etc/os-release ]; then
        current_codename=$(grep -oP 'VERSION_CODENAME=\K\w+' /etc/os-release 2>/dev/null || echo "")
    fi

    # Determine target codename
    local target_codename="$TARGET_VER"
    if [ -z "$target_codename" ]; then
        case "$current_codename" in
            bullseye) target_codename="bookworm" ;;
            bookworm) target_codename="trixie" ;;
            trixie)   target_codename="forky" ;;
            *)
                log "${YELLOW}Could not automatically determine next Debian release from '${current_codename}'.${NC}"
                if [ "$NON_INTERACTIVE" = "false" ]; then
                    read -p "Please enter the target Debian codename (e.g., bookworm, trixie): " target_codename
                fi
                ;;
        esac
    fi

    if [ -z "$target_codename" ]; then
        log "${RED}Target Debian release codename not specified. Aborting.${NC}"
        exit 1
    fi

    log "${GREEN}Starting Debian upgrade: ${current_codename:-current} -> ${target_codename}${NC}"

    export DEBIAN_FRONTEND=noninteractive
    export DEBIAN_PRIORITY=critical
    export NEEDRESTART_MODE=a
    export APT_LISTCHANGES_FRONTEND=none
    export UCF_FORCE_CONFFOLD=1

    local dpkg_opts=(-o Dpkg::Options::="--force-confdef" -o Dpkg::Options::="--force-confold" -o Dpkg::Use-Pty=0)

    # Step 1: Update current system first
    log "${YELLOW}Step 1/5: Updating current packages before release migration...${NC}"
    apt-get update -y
    apt-get upgrade -y "${dpkg_opts[@]}"
    apt-get autoremove --purge -y "${dpkg_opts[@]}"

    # Step 2: Backup sources
    local backup_ts
    backup_ts=$(date +%Y%m%d_%H%M%S)
    log "${YELLOW}Step 2/5: Backing up APT sources to /etc/apt/sources.list.backup.${backup_ts}...${NC}"
    if [ -f /etc/apt/sources.list ]; then
        cp /etc/apt/sources.list "/etc/apt/sources.list.backup.${backup_ts}"
    fi
    if [ -d /etc/apt/sources.list.d ]; then
        tar -czf "/etc/apt/sources.list.d.backup.${backup_ts}.tar.gz" -C /etc/apt sources.list.d 2>/dev/null || true
    fi

    # Step 3: Update sources codename
    log "${YELLOW}Step 3/5: Updating APT sources for '${target_codename}'...${NC}"
    if [ -n "$current_codename" ] && [ -f /etc/apt/sources.list ]; then
        sed -i "s/${current_codename}/${target_codename}/g" /etc/apt/sources.list
    fi
    # Also handle deb822 .sources files if present (Debian 12+)
    if compgen -G "/etc/apt/sources.list.d/*.sources" > /dev/null; then
        for src in /etc/apt/sources.list.d/*.sources; do
            if [ -n "$current_codename" ]; then
                sed -i "s/${current_codename}/${target_codename}/g" "$src"
            fi
        done
    fi

    # Step 4: Two-stage Debian upgrade procedure
    log "${YELLOW}Step 4/5: Fetching new release index and performing two-stage upgrade...${NC}"
    apt-get update -y

    log "${YELLOW}Stage 4a: Performing minimal package upgrade...${NC}"
    apt-get upgrade --without-new-pkgs -y "${dpkg_opts[@]}"

    log "${YELLOW}Stage 4b: Performing full distribution upgrade (dist-upgrade)...${NC}"
    apt-get dist-upgrade -y "${dpkg_opts[@]}"

    # Step 5: Cleanup
    log "${YELLOW}Step 5/5: Removing orphaned and obsolete packages...${NC}"
    apt-get autoremove --purge -y "${dpkg_opts[@]}"
    apt-get clean

    log "${GREEN}Debian distribution upgrade to '${target_codename}' completed!${NC}"
}

# ------------------------------------------------------------------------------
# Ubuntu Upgrade Engine
# ------------------------------------------------------------------------------
upgrade_ubuntu() {
    log "${GREEN}Preparing Ubuntu release upgrade...${NC}"

    export DEBIAN_FRONTEND=noninteractive
    export DEBIAN_PRIORITY=critical
    export NEEDRESTART_MODE=a
    export APT_LISTCHANGES_FRONTEND=none
    export UCF_FORCE_CONFFOLD=1
    export PYTHONUNBUFFERED=1
    export RELEASE_UPGRADER_ALLOW_THIRD_PARTY=1

    local dpkg_opts=(-o Dpkg::Options::="--force-confdef" -o Dpkg::Options::="--force-confold" -o Dpkg::Use-Pty=0)

    # Configure /etc/update-manager/release-upgrades if requested
    if [ "${PROMPT_NORMAL:-false}" = "true" ] && [ -f /etc/update-manager/release-upgrades ]; then
        log "${YELLOW}Setting Prompt=normal in /etc/update-manager/release-upgrades...${NC}"
        sed -i 's/^[[:space:]]*Prompt=.*/Prompt=normal/' /etc/update-manager/release-upgrades
    elif [ "${PROMPT_LTS:-false}" = "true" ] && [ -f /etc/update-manager/release-upgrades ]; then
        log "${YELLOW}Setting Prompt=lts in /etc/update-manager/release-upgrades...${NC}"
        sed -i 's/^[[:space:]]*Prompt=.*/Prompt=lts/' /etc/update-manager/release-upgrades
    fi

    # Check if Native APT upgrade is requested or if TARGET_VER was supplied
    if [ "${NATIVE_APT:-false}" = "true" ] || [ -n "$TARGET_VER" ]; then
        local current_codename="${VERSION_CODENAME:-}"
        local target_codename="$TARGET_VER"

        if [ -z "$target_codename" ]; then
            case "$current_codename" in
                bionic)   target_codename="focal" ;;
                focal)    target_codename="jammy" ;;
                jammy)    target_codename="noble" ;;
                noble)    target_codename="oracular" ;;
                oracular) target_codename="plucky" ;;
                plucky)   target_codename="resolute" ;;
                *)
                    if [ "$NON_INTERACTIVE" = "false" ]; then
                        read -p "Please enter the target Ubuntu codename (e.g., noble, oracular, resolute): " target_codename
                    fi
                    ;;
            esac
        fi

        if [ -z "$target_codename" ]; then
            log "${RED}Target Ubuntu release codename not specified. Aborting.${NC}"
            exit 1
        fi

        log "${GREEN}Starting Native APT Ubuntu upgrade: ${current_codename:-current} -> ${target_codename}${NC}"

        # Step 1: Update current system first
        log "${YELLOW}Step 1/5: Updating current packages before release migration...${NC}"
        apt-get update -y
        apt-get upgrade -y "${dpkg_opts[@]}"
        apt-get autoremove --purge -y "${dpkg_opts[@]}"

        # Step 2: Backup sources
        local backup_ts
        backup_ts=$(date +%Y%m%d_%H%M%S)
        log "${YELLOW}Step 2/5: Backing up APT sources to /etc/apt/sources.list.backup.${backup_ts}...${NC}"
        if [ -f /etc/apt/sources.list ]; then
            cp /etc/apt/sources.list "/etc/apt/sources.list.backup.${backup_ts}"
        fi
        if [ -d /etc/apt/sources.list.d ]; then
            tar -czf "/etc/apt/sources.list.d.backup.${backup_ts}.tar.gz" -C /etc/apt sources.list.d 2>/dev/null || true
        fi

        # Step 3: Update sources codename in sources.list and deb822 sources
        log "${YELLOW}Step 3/5: Updating APT sources for '${target_codename}'...${NC}"
        if [ -n "$current_codename" ] && [ -f /etc/apt/sources.list ]; then
            sed -i "s/${current_codename}/${target_codename}/g" /etc/apt/sources.list
        fi
        if compgen -G "/etc/apt/sources.list.d/*.sources" > /dev/null; then
            for src in /etc/apt/sources.list.d/*.sources; do
                if [ -n "$current_codename" ]; then
                    sed -i "s/${current_codename}/${target_codename}/g" "$src"
                fi
            done
        fi
        if compgen -G "/etc/apt/sources.list.d/*.list" > /dev/null; then
            for src in /etc/apt/sources.list.d/*.list; do
                if [ -n "$current_codename" ]; then
                    sed -i "s/${current_codename}/${target_codename}/g" "$src"
                fi
            done
        fi

        # Step 4: Two-stage Ubuntu package upgrade
        log "${YELLOW}Step 4/5: Fetching new release index and performing two-stage upgrade...${NC}"
        apt-get update -y

        log "${YELLOW}Stage 4a: Performing minimal package upgrade...${NC}"
        apt-get upgrade --without-new-pkgs -y "${dpkg_opts[@]}"

        log "${YELLOW}Stage 4b: Performing full distribution upgrade (dist-upgrade)...${NC}"
        apt-get dist-upgrade -y "${dpkg_opts[@]}"

        # Step 5: Cleanup
        log "${YELLOW}Step 5/5: Removing orphaned and obsolete packages...${NC}"
        apt-get autoremove --purge -y "${dpkg_opts[@]}"
        apt-get clean

        log "${GREEN}Ubuntu distribution upgrade to '${target_codename}' completed!${NC}"
        return 0
    fi

    # Official do-release-upgrade engine path
    if ! command -v do-release-upgrade &>/dev/null; then
        log "${YELLOW}Installing ubuntu-release-upgrader-core...${NC}"
        apt-get update -y
        apt-get install -y "${dpkg_opts[@]}" ubuntu-release-upgrader-core
    fi

    local current_prompt="lts"
    if [ -f /etc/update-manager/release-upgrades ]; then
        current_prompt=$(grep -E '^[[:space:]]*Prompt=' /etc/update-manager/release-upgrades | cut -d= -f2 | tr -d ' ' || echo "lts")
    fi

    local do_release_upgrade_flags=""
    [ "${DEVEL_RELEASE:-false}" = "true" ] && do_release_upgrade_flags="-d"

    # Check for available upgrades
    log "${YELLOW}Checking for available Ubuntu release upgrades (Prompt=${current_prompt})...${NC}"
    local check_cmd="do-release-upgrade -c ${do_release_upgrade_flags}"
    local check_output
    check_output=$($check_cmd 2>&1 || true)
    log "${BLUE}${check_output}${NC}"

    local no_release_detected=false
    if echo "$check_output" | grep -qiE "(No new release found|There is no development version of an LTS available|Prompt is set to never|Upgrades to the development release are only available)"; then
        no_release_detected=true
    fi

    if [ "$no_release_detected" = "true" ]; then
        log "${YELLOW}No new release found via current channel configuration (Prompt=${current_prompt}).${NC}"
        if [ "$current_prompt" = "lts" ]; then
            log "${YELLOW}Notice: When Prompt=lts, Ubuntu only offers upgrades after the .1 point release of the next LTS.${NC}"
            log "${YELLOW}To upgrade to interim releases or next version before point release, use Prompt=normal or -d.${NC}"
        fi

        if [ "$NON_INTERACTIVE" = "false" ]; then
            echo ""
            log "${GREEN}Alternative Upgrade Options:${NC}"
            echo "1) Switch to Prompt=normal (check for interim/regular releases)"
            echo "2) Check with -d (development/early release flag)"
            echo "3) Perform Native APT distribution upgrade (specify target codename)"
            echo "4) Abort and keep current release"
            read -p "Choose an option [1-4]: " alt_choice
            case "$alt_choice" in
                1)
                    sed -i 's/^[[:space:]]*Prompt=.*/Prompt=normal/' /etc/update-manager/release-upgrades
                    PROMPT_NORMAL=true
                    upgrade_ubuntu
                    return $?
                    ;;
                2)
                    DEVEL_RELEASE=true
                    upgrade_ubuntu
                    return $?
                    ;;
                3)
                    NATIVE_APT=true
                    upgrade_ubuntu
                    return $?
                    ;;
                *)
                    log "${GREEN}System remains on current release channel.${NC}"
                    return 0
                    ;;
            esac
        else
            log "${YELLOW}Non-interactive run: No new release available on channel Prompt=${current_prompt}. Exiting cleanly.${NC}"
            return 0
        fi
    fi

    # Execute upgrade with third-party flag and non-interactive frontend
    log "${YELLOW}Executing Ubuntu do-release-upgrade...${NC}"
    local upgrader_opts=("--allow-third-party")
    [ -n "$do_release_upgrade_flags" ] && upgrader_opts+=("$do_release_upgrade_flags")

    if [ "$NON_INTERACTIVE" = "true" ]; then
        upgrader_opts+=("-f" "DistUpgradeViewNonInteractive")
    fi

    do-release-upgrade "${upgrader_opts[@]}"
}

# ------------------------------------------------------------------------------
# Fedora Upgrade Engine
# ------------------------------------------------------------------------------
upgrade_fedora() {
    local current_ver="${VERSION_ID:-}"
    local target_ver="$TARGET_VER"

    if [ -z "$target_ver" ]; then
        local cur_num
        cur_num=$(echo "${current_ver:-}" | grep -oP '^[0-9]+' || true)
        if [ -n "$cur_num" ]; then
            target_ver=$((cur_num + 1))
        else
            if [ "$NON_INTERACTIVE" = "false" ]; then
                read -p "Enter target Fedora release number (e.g., 41): " target_ver
            else
                log "${RED}Target Fedora release version not specified.${NC}"
                exit 1
            fi
        fi
    fi

    log "${GREEN}Preparing Fedora upgrade: ${current_ver} -> ${target_ver}${NC}"

    # Step 1: Update current packages
    log "${YELLOW}Step 1/3: Updating current Fedora packages...${NC}"
    dnf --refresh upgrade -y

    # Step 2: Ensure system-upgrade plugin is installed
    log "${YELLOW}Step 2/3: Ensuring DNF system-upgrade plugin is installed...${NC}"
    if ! dnf plugin --help 2>&1 | grep -q "system-upgrade"; then
        dnf install -y 'dnf-command(system-upgrade)' || dnf install -y python3-dnf-plugin-system-upgrade || true
    fi

    # Step 3: Download packages for the target release
    log "${YELLOW}Step 3/3: Downloading packages for Fedora ${target_ver}...${NC}"
    dnf system-upgrade download --releasever="$target_ver" -y || dnf system-upgrade download --releasever="$target_ver" -y --allowerasing

    log "${GREEN}============================================================${NC}"
    log "${GREEN}Packages downloaded successfully for Fedora ${target_ver}!${NC}"
    log "${YELLOW}To complete the upgrade, the system must trigger an upgrade reboot:${NC}"
    log "${YELLOW}  dnf system-upgrade reboot${NC}"
    log "${GREEN}============================================================${NC}"

    if [ "$NON_INTERACTIVE" = "false" ]; then
        read -p "Do you want to trigger the system-upgrade reboot now? (y/N): " confirm_reboot
        if [[ "$confirm_reboot" =~ ^[Yy]$ ]]; then
            log "${YELLOW}Rebooting into Fedora system-upgrade...${NC}"
            dnf system-upgrade reboot
        fi
    fi
}

# ------------------------------------------------------------------------------
# RHEL / CentOS / AlmaLinux Upgrade Engine
# ------------------------------------------------------------------------------
upgrade_rhel() {
    log "${GREEN}Starting Enterprise Linux package and distribution update...${NC}"

    # Refresh and apply current channel updates
    log "${YELLOW}Applying latest updates on current release channel...${NC}"
    dnf upgrade --refresh -y

    local major_ver="${VERSION_ID%%.*}"
    if [ "$major_ver" = "8" ] || [ "$major_ver" = "9" ]; then
        log "${BLUE}Major release detected: Enterprise Linux ${major_ver}.${NC}"
        log "${YELLOW}For cross-major in-place upgrades (e.g. EL8 -> EL9), the ELevate / Leapp framework is used.${NC}"

        if [ "$NON_INTERACTIVE" = "false" ]; then
            read -p "Do you want to run Leapp pre-upgrade assessment for cross-major migration? (y/N): " run_leapp
            if [[ "$run_leapp" =~ ^[Yy]$ ]]; then
                if ! command -v leapp &>/dev/null; then
                    log "${YELLOW}Installing ELevate / Leapp packages...${NC}"
                    dnf install -y http://repo.almalinux.org/elevate/elevate-release-latest-el"${major_ver}".noarch.rpm 2>/dev/null || true
                    dnf install -y leapp-upgrade leapp-data-"${DISTRO}" 2>/dev/null || dnf install -y leapp-upgrade leapp-data-almalinux 2>/dev/null || true
                fi

                if command -v leapp &>/dev/null; then
                    log "${YELLOW}Running leapp preupgrade...${NC}"
                    leapp preupgrade || true
                    log "${GREEN}Leapp preupgrade report generated at /var/log/leapp/leapp-report.txt.${NC}"
                    log "${YELLOW}Please inspect the report for any migration inhibitors before executing 'leapp upgrade'.${NC}"
                else
                    log "${YELLOW}Leapp toolchain not available for direct automated install.${NC}"
                fi
            fi
        fi
    fi

    log "${GREEN}Enterprise Linux update process completed.${NC}"
}

# ------------------------------------------------------------------------------
# Arch Linux Upgrade Engine
# ------------------------------------------------------------------------------
upgrade_arch() {
    log "${GREEN}Starting Arch Linux system-wide release upgrade...${NC}"

    # Step 1: Refresh keyring first to avoid signature errors on older systems
    log "${YELLOW}Step 1/3: Updating archlinux-keyring...${NC}"
    pacman -Sy --noconfirm archlinux-keyring

    # Step 2: Full system synchronization
    log "${YELLOW}Step 2/3: Synchronizing all packages (pacman -Su)...${NC}"
    pacman -Su --noconfirm

    # Step 3: Check for .pacnew and .pacsave configuration diffs
    log "${YELLOW}Step 3/3: Checking for configuration file updates (.pacnew / .pacsave)...${NC}"
    local pacnew_files
    pacnew_files=$(find /etc -name "*.pacnew" -o -name "*.pacsave" 2>/dev/null || true)
    if [ -n "$pacnew_files" ]; then
        log "${YELLOW}Notice: The following configuration merge files were detected:${NC}"
        echo "$pacnew_files"
        log "${YELLOW}It is recommended to run 'pacdiff' or merge them to ensure proper configuration.${NC}"
    else
        log "${GREEN}No pending .pacnew or .pacsave files found.${NC}"
    fi

    # Orphan package notice
    local orphans
    orphans=$(pacman -Qdtq 2>/dev/null || true)
    if [ -n "$orphans" ]; then
        log "${YELLOW}Orphaned packages detected:${NC}"
        echo "$orphans"
        log "${YELLOW}You can clean them by running: Clean-System-Storage.sh or pacman -Rns \$(pacman -Qdtq)${NC}"
    fi

    log "${GREEN}Arch Linux system upgrade completed successfully!${NC}"
}

# ==============================================================================
# Post-Upgrade Reporting & Reboot Orchestration
# ==============================================================================
post_upgrade() {
    log "${YELLOW}============================================================${NC}"
    log "${YELLOW}Post-Upgrade Summary & Reboot Assessment${NC}"
    log "${YELLOW}============================================================${NC}"

    local reboot_required=false

    # Check for Debian/Ubuntu reboot indicator
    if [ -f /var/run/reboot-required ]; then
        reboot_required=true
        log "${YELLOW}System flag: /var/run/reboot-required is present.${NC}"
        if [ -f /var/run/reboot-required.pkgs ]; then
            log "${BLUE}Packages requiring reboot:${NC}"
            cat /var/run/reboot-required.pkgs | sed 's/^/  - /'
        fi
    fi

    # Check for RHEL/Fedora reboot indicator
    if command -v needs-restarting &>/dev/null; then
        if ! needs-restarting -r &>/dev/null; then
            reboot_required=true
            log "${YELLOW}System flag: DNF indicates reboot is required for updated kernel/systemd.${NC}"
        fi
    fi

    # Check for Fedora staged system-upgrade
    if [ "$DISTRO" = "fedora" ] && ( [ -d /var/lib/dnf/system-upgrade ] || [ -d /var/lib/system-upgrade ] ); then
        reboot_required=true
        log "${YELLOW}System flag: Fedora system-upgrade packages downloaded and ready for offline installation.${NC}"
    fi

    # Compare current running kernel with installed boot images
    local current_kernel
    current_kernel=$(uname -r)
    log "${BLUE}Running Kernel: ${current_kernel}${NC}"

    if [ "$reboot_required" = "true" ]; then
        log "${YELLOW}A system reboot is strongly recommended to finalize the upgrade.${NC}"
        if [ "$NON_INTERACTIVE" = "false" ]; then
            read -p "Would you like to reboot the system now? (y/N): " do_reboot
            if [[ "$do_reboot" =~ ^[Yy]$ ]]; then
                log "${GREEN}Initiating system reboot...${NC}"
                if [ "$DISTRO" = "fedora" ] && ( [ -d /var/lib/dnf/system-upgrade ] || [ -d /var/lib/system-upgrade ] ); then
                    dnf system-upgrade reboot
                else
                    reboot
                fi
            else
                log "${YELLOW}Reboot deferred. Please remember to reboot when convenient.${NC}"
            fi
        fi
    else
        log "${GREEN}No immediate reboot required. System is ready.${NC}"
    fi
}

# ==============================================================================
# Main Controller
# ==============================================================================
main() {
    CHECK_ONLY=false
    TARGET_VER=""
    NON_INTERACTIVE=false
    SKIP_TMUX_WARN=false
    DEVEL_RELEASE=false
    PROMPT_NORMAL=false
    PROMPT_LTS=false
    NATIVE_APT=false
    ALLOW_THIRD_PARTY=false

    # Parse CLI Arguments
    while [[ $# -gt 0 ]]; do
        case "$1" in
            --check-only|-c)
                CHECK_ONLY=true
                shift
                ;;
            --target-ver)
                TARGET_VER="${2:-}"
                shift 2
                ;;
            --non-interactive)
                NON_INTERACTIVE=true
                shift
                ;;
            --skip-tmux-warn)
                SKIP_TMUX_WARN=true
                shift
                ;;
            --devel|-d)
                DEVEL_RELEASE=true
                shift
                ;;
            --prompt-normal)
                PROMPT_NORMAL=true
                shift
                ;;
            --prompt-lts)
                PROMPT_LTS=true
                shift
                ;;
            --native-apt)
                NATIVE_APT=true
                shift
                ;;
            --allow-third-party)
                ALLOW_THIRD_PARTY=true
                shift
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
    preflight_checks

    if [ "$CHECK_ONLY" = "true" ]; then
        exit 0
    fi

    case "$DISTRO" in
        debian)
            log "${GREEN}Proceeding with Debian release upgrade...${NC}"
            upgrade_debian
            ;;
        ubuntu)
            log "${GREEN}Proceeding with Ubuntu release upgrade...${NC}"
            upgrade_ubuntu
            ;;
        fedora)
            log "${GREEN}Proceeding with Fedora release upgrade...${NC}"
            upgrade_fedora
            ;;
        centos|rhel|almalinux)
            log "${GREEN}Proceeding with RHEL/CentOS/AlmaLinux release update...${NC}"
            upgrade_rhel
            ;;
        arch)
            log "${GREEN}Proceeding with Arch Linux release upgrade...${NC}"
            upgrade_arch
            ;;
        *)
            log "${RED}Unsupported distribution for distribution upgrade: $DISTRO.${NC}"
            exit 1
            ;;
    esac

    post_upgrade
    log "${GREEN}Distribution upgrade process completed successfully!${NC}"
}

# ==============================================================================
# CLI Dispatcher
# ==============================================================================
if [[ "${1:-}" == "--help" || "${1:-}" == "-h" ]]; then
    show_man_page
elif [[ "${1:-}" == "--tui" || "${1:-}" == "-t" ]]; then
    SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
    exec bash "${SCRIPT_DIR}/Upgrade-Linux-Distribution-TUI.sh" "${@:2}"
else
    main "$@"
fi

