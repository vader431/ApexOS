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
LOG_FILE="/var/log/configure-static-network.log"
BACKUP_BASE_DIR="/var/backups/network-config"
TARGET_IFACE=""
STATIC_IPV4=""
SUBNET_CIDR=""
NETMASK=""
GATEWAY_IPV4=""
DNS_SERVERS=""
SEARCH_DOMAINS=""
STATIC_IPV6=""
GATEWAY_IPV6=""
DNS_IPV6=""
SELECTED_MANAGER="auto"
DETECTED_MANAGER=""
TIMEOUT_SECONDS=30
ENABLE_ROLLBACK="true"
DRY_RUN="false"
NON_INTERACTIVE="false"
LIST_MODE="false"

# Current session rollback state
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

# Convert netmask (e.g. 255.255.255.0) to CIDR prefix (e.g. 24)
netmask_to_cidr() {
    local mask="$1"
    local cidr=0
    local octet
    local -a octets
    IFS='.' read -r -a octets <<< "$mask"
    for octet in "${octets[@]}"; do
        case "$octet" in
            255) cidr=$((cidr + 8)) ;;
            254) cidr=$((cidr + 7)) ;;
            252) cidr=$((cidr + 6)) ;;
            248) cidr=$((cidr + 5)) ;;
            240) cidr=$((cidr + 4)) ;;
            224) cidr=$((cidr + 3)) ;;
            192) cidr=$((cidr + 2)) ;;
            128) cidr=$((cidr + 1)) ;;
            0)   cidr=$((cidr + 0)) ;;
            *)   return 1 ;;
        esac
    done
    echo "$cidr"
}

# Convert CIDR prefix (e.g. 24) to netmask (e.g. 255.255.255.0)
cidr_to_netmask() {
    local cidr="$1"
    local mask=""
    local full_octets=$((cidr / 8))
    local partial_bits=$((cidr % 8))

    for ((i=0; i<4; i++)); do
        if [ "$i" -lt "$full_octets" ]; then
            mask="${mask}255"
        elif [ "$i" -eq "$full_octets" ]; then
            case "$partial_bits" in
                1) mask="${mask}128" ;;
                2) mask="${mask}192" ;;
                3) mask="${mask}224" ;;
                4) mask="${mask}240" ;;
                5) mask="${mask}248" ;;
                6) mask="${mask}252" ;;
                7) mask="${mask}254" ;;
                *) mask="${mask}0" ;;
            esac
        else
            mask="${mask}0"
        fi
        [ "$i" -lt 3 ] && mask="${mask}."
    done
    echo "$mask"
}

# Validate standard IPv4 format
is_valid_ipv4() {
    local ip="$1"
    local rx='^([0-9]{1,3})\.([0-9]{1,3})\.([0-9]{1,3})\.([0-9]{1,3})$'
    if [[ "$ip" =~ $rx ]]; then
        for octet in "${BASH_REMATCH[1]}" "${BASH_REMATCH[2]}" "${BASH_REMATCH[3]}" "${BASH_REMATCH[4]}"; do
            if [ "$octet" -gt 255 ]; then
                return 1
            fi
        done
        return 0
    fi
    return 1
}

# ==============================================================================
# Documentation / Man Page
# ==============================================================================
show_man_page() {
    cat << "EOF"
.\" Manpage for Configure-Static-Network.sh
.TH CONFIGURE_STATIC_NETWORK 1 "October 2026" "1.0" "System Administration"
.SH NAME
Configure-Static-Network.sh \- Multi-distribution network manager abstraction with automated rollback protection
.SH SYNOPSIS
.B Configure-Static-Network.sh
.RI [ options ]
.SH DESCRIPTION
Configure-Static-Network.sh automates configuring persistent static IPv4 and IPv6 network parameters
across Linux distributions (Debian, Ubuntu, RHEL, CentOS, AlmaLinux, Rocky Linux, Fedora, and Arch Linux).

It detects and abstracts the active networking stack on the system:
  - NetworkManager (via nmcli)
  - systemd-networkd (via .network unit profiles)
  - Netplan (Ubuntu/Debian yaml renderer)
  - Debian ifupdown (/etc/network/interfaces)

A safety-first rollback safeguard creates timestamped configuration backups before applying changes,
runs pre-flight ping and DNS tests, and initiates an automatic countdown rollback if gateway verification
fails or if the user fails to confirm the configuration.

.SH OPTIONS
.TP
.BI \-\-interface " <IFACE>", \-i " <IFACE>"
Target network interface name (e.g., eth0, ens33, enp0s3).
.TP
.BI \-\-ip " <IP/CIDR>"
Static IPv4 address with subnet CIDR (e.g., 192.168.1.50/24 or 10.0.0.10/24).
.TP
.BI \-\-gateway " <IP>", \-g " <IP>"
Default IPv4 gateway address (e.g., 192.168.1.1).
.TP
.BI \-\-dns " <DNS1,DNS2...>", \-d " <DNS1,DNS2...>"
Comma-separated list of IPv4 DNS nameservers (e.g., 1.1.1.1,8.8.8.8).
.TP
.BI \-\-domains " <SEARCH_DOMAINS>"
Optional DNS search domains (e.g., lan, corp.local).
.TP
.BI \-\-ipv6 " <IP6/PREFIX>"
Optional static IPv6 address with prefix (e.g., 2001:db8::50/64).
.TP
.BI \-\-ipv6-gateway " <IP6_GW>"
Optional IPv6 gateway address.
.TP
.BI \-\-ipv6-dns " <DNS6>"
Optional IPv6 DNS nameservers.
.TP
.BI \-\-manager " <nmcli|networkd|netplan|auto>", \-m " <MANAGER>"
Explicitly select the network backend manager (default: auto).
.TP
.BI \-\-timeout " <SECONDS>"
Seconds to wait for user confirmation before executing automatic rollback (default: 30).
.TP
.B \-\-no-rollback
Disable automated rollback safeguard (for automated unattended provisioning pipelines).
.TP
.B \-\-dry-run
Simulate network configuration, validate inputs, and display generated files without modifying system.
.TP
.B \-\-status, \-\-list, \-s
List available network interfaces, active link states, IP addresses, and detected network managers.
.TP
.B \-\-tui, \-t
Launch interactive Terminal User Interface (dialog / whiptail).
.TP
.B \-\-help, \-h
Display this manual page.

.SH USAGE
Interactive wizard:
.B sudo ./Configure-Static-Network.sh

Non-interactive automated provisioning:
.B sudo ./Configure-Static-Network.sh --interface eth0 --ip 192.168.1.50/24 --gateway 192.168.1.1 --dns 1.1.1.1,8.8.8.8

Check current interfaces and network stack:
.B sudo ./Configure-Static-Network.sh --status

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
    log_to_file "Detected Linux distribution: $DISTRO ${VERSION_ID:-}"
}

# ==============================================================================
# Network Stack & Manager Detection
# ==============================================================================
detect_network_manager() {
    if [ "$SELECTED_MANAGER" != "auto" ]; then
        DETECTED_MANAGER="$SELECTED_MANAGER"
        log "${CYAN}Using user-specified network manager:${NC} ${BOLD}$DETECTED_MANAGER${NC}"
        return 0
    fi

    # 1. Check NetworkManager
    if command -v nmcli &>/dev/null && systemctl is-active --quiet NetworkManager 2>/dev/null; then
        DETECTED_MANAGER="nmcli"
    # 2. Check systemd-networkd
    elif systemctl is-active --quiet systemd-networkd 2>/dev/null; then
        DETECTED_MANAGER="networkd"
    # 3. Check Netplan on Debian/Ubuntu
    elif command -v netplan &>/dev/null && [ -d /etc/netplan ] && [ "$(find /etc/netplan -name '*.yaml' 2>/dev/null | wc -l)" -gt 0 ]; then
        DETECTED_MANAGER="netplan"
    # 4. Check NetworkManager installed (even if inactive)
    elif command -v nmcli &>/dev/null; then
        DETECTED_MANAGER="nmcli"
    # 5. Check systemd-networkd directory exists
    elif [ -d /etc/systemd/network ] && command -v networkctl &>/dev/null; then
        DETECTED_MANAGER="networkd"
    # 6. Check Debian ifupdown (/etc/network/interfaces)
    elif [ -f /etc/network/interfaces ]; then
        DETECTED_MANAGER="ifupdown"
    else
        # Default modern fallback
        if command -v nmcli &>/dev/null; then
            DETECTED_MANAGER="nmcli"
        else
            DETECTED_MANAGER="networkd"
        fi
    fi

    log "${CYAN}Detected Active Network Manager:${NC} ${BOLD}$DETECTED_MANAGER${NC}"
    log_to_file "Detected active network manager: $DETECTED_MANAGER"
}

# ==============================================================================
# Interface Discovery & Status
# ==============================================================================
get_available_interfaces() {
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

show_status() {
    log "${BLUE}============================================================${NC}"
    log "${BLUE}               System Network Interfaces Status            ${NC}"
    log "${BLUE}============================================================${NC}"
    detect_network_manager
    echo ""

    local ifaces
    read -r -a ifaces <<< "$(get_available_interfaces)"

    if [ ${#ifaces[@]} -eq 0 ]; then
        log "${YELLOW}No physical or virtual network interfaces found (excluding loopback).${NC}"
        return 0
    fi

    printf "%-14s %-10s %-18s %-20s %-12s\n" "INTERFACE" "STATE" "MAC ADDRESS" "IPv4 ADDRESS" "DRIVER/SPEED"
    printf "%-14s %-10s %-18s %-20s %-12s\n" "--------------" "----------" "------------------" "--------------------" "------------"

    for iface in "${ifaces[@]}"; do
        local state="DOWN"
        local mac="unknown"
        local ipv4="none"
        local speed="N/A"

        if [ -f "/sys/class/net/$iface/operstate" ]; then
            state=$(cat "/sys/class/net/$iface/operstate" 2>/dev/null | tr '[:lower:]' '[:upper:]')
        fi

        if [ -f "/sys/class/net/$iface/address" ]; then
            mac=$(cat "/sys/class/net/$iface/address" 2>/dev/null)
        fi

        if command -v ip &>/dev/null; then
            ipv4=$(ip -o -4 addr show dev "$iface" 2>/dev/null | awk '{print $4}' | head -n 1)
            [ -z "$ipv4" ] && ipv4="none"
        fi

        if [ -f "/sys/class/net/$iface/speed" ]; then
            local sp
            sp=$(cat "/sys/class/net/$iface/speed" 2>/dev/null)
            if [ -n "$sp" ] && [ "$sp" -gt 0 ] 2>/dev/null; then
                speed="${sp}Mbps"
            fi
        fi

        local state_colored="$state"
        if [ "$state" == "UP" ]; then
            state_colored="${GREEN}UP${NC}"
        else
            state_colored="${RED}$state${NC}"
        fi

        printf "%-14s %-19b %-18s %-20s %-12s\n" "$iface" "$state_colored" "$mac" "$ipv4" "$speed"
    done

    echo ""
    log "${CYAN}Current Default Gateway:${NC} $(ip route show default 2>/dev/null | awk '{print $3}' || echo 'none')"
    log "${CYAN}System DNS Resolvers:${NC}   $(grep '^nameserver' /etc/resolv.conf 2>/dev/null | awk '{print $2}' | tr '\n' ' ' || echo 'none')"
    log "${BLUE}============================================================${NC}"
}

# ==============================================================================
# Backup & Rollback Engine
# ==============================================================================
create_configuration_backup() {
    local timestamp
    timestamp=$(date '+%Y%m%d_%H%M%S')
    CURRENT_BACKUP_DIR="${BACKUP_BASE_DIR}/backup_${timestamp}"
    mkdir -p "$CURRENT_BACKUP_DIR"

    log "${YELLOW}Creating network configuration backup in:${NC} $CURRENT_BACKUP_DIR"
    log_to_file "Creating configuration backup in $CURRENT_BACKUP_DIR"

    # Save IP and routing state
    ip addr show > "$CURRENT_BACKUP_DIR/ip_addr_state.txt" 2>/dev/null || true
    ip route show > "$CURRENT_BACKUP_DIR/ip_route_state.txt" 2>/dev/null || true
    [ -f /etc/resolv.conf ] && cp -L /etc/resolv.conf "$CURRENT_BACKUP_DIR/resolv.conf.bak" 2>/dev/null || true

    case "$DETECTED_MANAGER" in
        nmcli)
            mkdir -p "$CURRENT_BACKUP_DIR/nm_connections"
            if [ -d /etc/NetworkManager/system-connections ]; then
                cp -a /etc/NetworkManager/system-connections/* "$CURRENT_BACKUP_DIR/nm_connections/" 2>/dev/null || true
            fi
            nmcli connection show > "$CURRENT_BACKUP_DIR/nm_connections_list.txt" 2>/dev/null || true
            ;;
        networkd)
            mkdir -p "$CURRENT_BACKUP_DIR/systemd_network"
            if [ -d /etc/systemd/network ]; then
                cp -a /etc/systemd/network/* "$CURRENT_BACKUP_DIR/systemd_network/" 2>/dev/null || true
            fi
            ;;
        netplan)
            mkdir -p "$CURRENT_BACKUP_DIR/netplan"
            if [ -d /etc/netplan ]; then
                cp -a /etc/netplan/* "$CURRENT_BACKUP_DIR/netplan/" 2>/dev/null || true
            fi
            ;;
        ifupdown)
            mkdir -p "$CURRENT_BACKUP_DIR/ifupdown"
            [ -f /etc/network/interfaces ] && cp /etc/network/interfaces "$CURRENT_BACKUP_DIR/ifupdown/interfaces.bak" 2>/dev/null || true
            if [ -d /etc/network/interfaces.d ]; then
                cp -a /etc/network/interfaces.d/* "$CURRENT_BACKUP_DIR/ifupdown/" 2>/dev/null || true
            fi
            ;;
    esac

    # Generate an executable self-contained rollback script
    cat > "$CURRENT_BACKUP_DIR/restore.sh" << EOF
#!/bin/bash
echo "[*] Initiating emergency network rollback..."

case "$DETECTED_MANAGER" in
    nmcli)
        if [ -d "$CURRENT_BACKUP_DIR/nm_connections" ]; then
            rm -f /etc/NetworkManager/system-connections/*
            cp -a "$CURRENT_BACKUP_DIR/nm_connections"/* /etc/NetworkManager/system-connections/ 2>/dev/null || true
            chmod 600 /etc/NetworkManager/system-connections/* 2>/dev/null || true
            nmcli connection reload 2>/dev/null || true
            nmcli device reapply "$TARGET_IFACE" 2>/dev/null || nmcli connection up ifname "$TARGET_IFACE" 2>/dev/null || true
        fi
        ;;
    networkd)
        rm -f "/etc/systemd/network/10-static-$TARGET_IFACE.network"
        if [ -d "$CURRENT_BACKUP_DIR/systemd_network" ]; then
            cp -a "$CURRENT_BACKUP_DIR/systemd_network"/* /etc/systemd/network/ 2>/dev/null || true
        fi
        networkctl reload 2>/dev/null || systemctl restart systemd-networkd 2>/dev/null || true
        networkctl reconfigure "$TARGET_IFACE" 2>/dev/null || true
        ;;
    netplan)
        rm -f "/etc/netplan/99-static-$TARGET_IFACE.yaml"
        if [ -d "$CURRENT_BACKUP_DIR/netplan" ]; then
            cp -a "$CURRENT_BACKUP_DIR/netplan"/* /etc/netplan/ 2>/dev/null || true
        fi
        netplan apply 2>/dev/null || true
        ;;
    ifupdown)
        if [ -f "$CURRENT_BACKUP_DIR/ifupdown/interfaces.bak" ]; then
            cp "$CURRENT_BACKUP_DIR/ifupdown/interfaces.bak" /etc/network/interfaces
            ifdown "$TARGET_IFACE" 2>/dev/null || true
            ifup "$TARGET_IFACE" 2>/dev/null || true
        fi
        ;;
esac

if [ -f "$CURRENT_BACKUP_DIR/resolv.conf.bak" ]; then
    cp "$CURRENT_BACKUP_DIR/resolv.conf.bak" /etc/resolv.conf 2>/dev/null || true
fi

echo "[*] Rollback completed."
EOF
    chmod +x "$CURRENT_BACKUP_DIR/restore.sh"
    log "${GREEN}Backup snapshot created successfully.${NC}"
}

execute_rollback() {
    if [ "$ROLLBACK_EXECUTED" -eq 1 ]; then
        return 0
    fi
    ROLLBACK_EXECUTED=1

    log "${RED}============================================================${NC}"
    log "${RED}   [ROLLBACK TRIGGERED] Reverting Network Changes...        ${NC}"
    log "${RED}============================================================${NC}"
    log_to_file "Rollback triggered! Restoring previous network configuration."

    if [ -n "$CURRENT_BACKUP_DIR" ] && [ -x "$CURRENT_BACKUP_DIR/restore.sh" ]; then
        bash "$CURRENT_BACKUP_DIR/restore.sh"
        log "${YELLOW}Network configuration restored from backup:${NC} $CURRENT_BACKUP_DIR"
    else
        log "${RED}Error: Backup restoration script not found. Attempting manual interface restart...${NC}"
        ip addr flush dev "$TARGET_IFACE" 2>/dev/null || true
    fi

    # Verification of restored connectivity
    sleep 2
    local test_gw
    test_gw=$(ip route show default 2>/dev/null | awk '{print $3}')
    if [ -n "$test_gw" ]; then
        log "${GREEN}Default route restored via ${test_gw}.${NC}"
    fi

    log "${RED}Rollback process complete.${NC}"
}

# ==============================================================================
# Configuration Application Engines
# ==============================================================================
apply_networkmanager_config() {
    log "${CYAN}Applying static configuration using NetworkManager (nmcli)...${NC}"
    log_to_file "Configuring NetworkManager on $TARGET_IFACE: IP=$STATIC_IPV4/$SUBNET_CIDR, GW=$GATEWAY_IPV4, DNS=$DNS_SERVERS"

    if [ "$DRY_RUN" == "true" ]; then
        log "${YELLOW}[DRY-RUN] Would configure NetworkManager for $TARGET_IFACE:${NC}"
        log "  nmcli connection modify <conn> ipv4.addresses \"$STATIC_IPV4/$SUBNET_CIDR\""
        log "  nmcli connection modify <conn> ipv4.gateway \"$GATEWAY_IPV4\""
        log "  nmcli connection modify <conn> ipv4.dns \"${DNS_SERVERS//,/;}\""
        [ -n "$SEARCH_DOMAINS" ] && log "  nmcli connection modify <conn> ipv4.dns-search \"$SEARCH_DOMAINS\""
        log "  nmcli connection modify <conn> ipv4.method manual"
        log "  nmcli connection up <conn>"
        return 0
    fi

    # Find existing connection associated with interface
    local conn_name
    conn_name=$(nmcli -t -f NAME,DEVICE connection show | grep ":$TARGET_IFACE$" | cut -d: -f1 | head -n 1)

    if [ -z "$conn_name" ]; then
        conn_name="static-$TARGET_IFACE"
        log "${YELLOW}Creating new NetworkManager profile:${NC} $conn_name"
        nmcli connection add type ethernet ifname "$TARGET_IFACE" con-name "$conn_name" autoconnect yes || {
            log "${RED}Failed to create NetworkManager connection.${NC}"
            return 1
        }
    else
        log "${YELLOW}Modifying existing NetworkManager connection:${NC} $conn_name"
    fi

    # Format DNS for nmcli (can be space or semicolon separated)
    local nm_dns="${DNS_SERVERS//,/ }"

    nmcli connection modify "$conn_name" \
        ipv4.addresses "$STATIC_IPV4/$SUBNET_CIDR" \
        ipv4.gateway "$GATEWAY_IPV4" \
        ipv4.dns "$nm_dns" \
        ipv4.method manual || {
            log "${RED}Error setting IPv4 parameters on $conn_name.${NC}"
            return 1
        }

    if [ -n "$SEARCH_DOMAINS" ]; then
        nmcli connection modify "$conn_name" ipv4.dns-search "${SEARCH_DOMAINS//,/ }" 2>/dev/null || true
    fi

    # Optional IPv6
    if [ -n "$STATIC_IPV6" ]; then
        log "${CYAN}Configuring IPv6 parameters...${NC}"
        nmcli connection modify "$conn_name" ipv6.addresses "$STATIC_IPV6" ipv6.method manual || true
        [ -n "$GATEWAY_IPV6" ] && nmcli connection modify "$conn_name" ipv6.gateway "$GATEWAY_IPV6" 2>/dev/null || true
        [ -n "$DNS_IPV6" ] && nmcli connection modify "$conn_name" ipv6.dns "${DNS_IPV6//,/ }" 2>/dev/null || true
    fi

    # Reactivate connection
    log "${YELLOW}Activating connection ${conn_name}...${NC}"
    nmcli connection up "$conn_name" || {
        log "${RED}Failed to bring up connection $conn_name.${NC}"
        return 1
    }

    log "${GREEN}NetworkManager configuration successfully applied.${NC}"
    return 0
}

apply_systemd_networkd_config() {
    log "${CYAN}Applying static configuration using systemd-networkd...${NC}"
    local net_file="/etc/systemd/network/10-static-$TARGET_IFACE.network"
    log_to_file "Configuring systemd-networkd profile: $net_file"

    local dns_entries=""
    local -a dns_array
    IFS=',' read -r -a dns_array <<< "$DNS_SERVERS"
    for d in "${dns_array[@]}"; do
        dns_entries="${dns_entries}DNS=${d}\n"
    done

    local domains_line=""
    [ -n "$SEARCH_DOMAINS" ] && domains_line="Domains=${SEARCH_DOMAINS//,/ }\n"

    local ipv6_block=""
    if [ -n "$STATIC_IPV6" ]; then
        ipv6_block="Address=${STATIC_IPV6}\n"
        [ -n "$GATEWAY_IPV6" ] && ipv6_block="${ipv6_block}Gateway=${GATEWAY_IPV6}\n"
        [ -n "$DNS_IPV6" ] && ipv6_block="${ipv6_block}DNS=${DNS_IPV6}\n"
    fi

    local config_content
    config_content=$(cat << EOF
[Match]
Name=$TARGET_IFACE

[Network]
DHCP=no
Address=$STATIC_IPV4/$SUBNET_CIDR
Gateway=$GATEWAY_IPV4
$(echo -e "$dns_entries")$(echo -e "$domains_line")$(echo -e "$ipv6_block")
EOF
)

    if [ "$DRY_RUN" == "true" ]; then
        log "${YELLOW}[DRY-RUN] Target configuration for $net_file:${NC}"
        echo "$config_content"
        return 0
    fi

    mkdir -p /etc/systemd/network
    echo "$config_content" > "$net_file"
    chmod 644 "$net_file"

    # Reload systemd-networkd
    log "${YELLOW}Reloading systemd-networkd service...${NC}"
    if systemctl is-enabled --quiet systemd-networkd 2>/dev/null || systemctl is-active --quiet systemd-networkd 2>/dev/null; then
        systemctl reload systemd-networkd 2>/dev/null || systemctl restart systemd-networkd 2>/dev/null || true
    else
        systemctl enable --now systemd-networkd 2>/dev/null || true
    fi

    if command -v networkctl &>/dev/null; then
        networkctl reconfigure "$TARGET_IFACE" 2>/dev/null || networkctl reload 2>/dev/null || true
    fi

    # Static DNS fallback for systems where systemd-resolved is inactive
    if ! systemctl is-active --quiet systemd-resolved 2>/dev/null; then
        log "${CYAN}Directly updating /etc/resolv.conf fallback...${NC}"
        {
            echo "# Generated by Configure-Static-Network.sh"
            for d in "${dns_array[@]}"; do
                echo "nameserver $d"
            done
            [ -n "$SEARCH_DOMAINS" ] && echo "search ${SEARCH_DOMAINS//,/ }"
        } > /etc/resolv.conf 2>/dev/null || true
    fi

    log "${GREEN}systemd-networkd profile written and applied.${NC}"
    return 0
}

apply_netplan_config() {
    log "${CYAN}Applying static configuration using Netplan...${NC}"
    local netplan_file="/etc/netplan/99-static-$TARGET_IFACE.yaml"
    log_to_file "Configuring Netplan profile: $netplan_file"

    local dns_yaml="["
    local -a dns_array
    IFS=',' read -r -a dns_array <<< "$DNS_SERVERS"
    for i in "${!dns_array[@]}"; do
        dns_yaml="${dns_yaml}\"${dns_array[$i]}\""
        [ "$i" -lt $((${#dns_array[@]} - 1)) ] && dns_yaml="${dns_yaml}, "
    done
    dns_yaml="${dns_yaml}]"

    local search_yaml="[]"
    if [ -n "$SEARCH_DOMAINS" ]; then
        search_yaml="["
        local -a search_array
        IFS=',' read -r -a search_array <<< "$SEARCH_DOMAINS"
        for i in "${!search_array[@]}"; do
            search_yaml="${search_yaml}\"${search_array[$i]}\""
            [ "$i" -lt $((${#search_array[@]} - 1)) ] && search_yaml="${search_yaml}, "
        done
        search_yaml="${search_yaml}]"
    fi

    local config_content
    config_content=$(cat << EOF
network:
  version: 2
  renderer: networkd
  ethernets:
    $TARGET_IFACE:
      dhcp4: no
      dhcp6: no
      addresses:
        - $STATIC_IPV4/$SUBNET_CIDR
      routes:
        - to: default
          via: $GATEWAY_IPV4
      nameservers:
        addresses: $dns_yaml
        search: $search_yaml
EOF
)

    if [ "$DRY_RUN" == "true" ]; then
        log "${YELLOW}[DRY-RUN] Target YAML configuration for $netplan_file:${NC}"
        echo "$config_content"
        return 0
    fi

    mkdir -p /etc/netplan
    echo "$config_content" > "$netplan_file"
    chmod 600 "$netplan_file"

    log "${YELLOW}Executing 'netplan apply'...${NC}"
    netplan apply || {
        log "${RED}Failed to execute netplan apply.${NC}"
        return 1
    }

    log "${GREEN}Netplan configuration applied successfully.${NC}"
    return 0
}

apply_ifupdown_config() {
    log "${CYAN}Applying static configuration using Debian ifupdown (/etc/network/interfaces)...${NC}"
    local iface_file="/etc/network/interfaces.d/$TARGET_IFACE"
    log_to_file "Configuring ifupdown stanza for $TARGET_IFACE"

    local dns_line="${DNS_SERVERS//,/ }"
    local domains_line="${SEARCH_DOMAINS//,/ }"

    local config_content
    config_content=$(cat << EOF
# Configuration generated by Configure-Static-Network.sh
auto $TARGET_IFACE
iface $TARGET_IFACE inet static
    address $STATIC_IPV4
    netmask $NETMASK
    gateway $GATEWAY_IPV4
    dns-nameservers $dns_line
EOF
)
    [ -n "$domains_line" ] && config_content="${config_content}\n    dns-search $domains_line"

    if [ "$DRY_RUN" == "true" ]; then
        log "${YELLOW}[DRY-RUN] Target configuration stanza:${NC}"
        echo -e "$config_content"
        return 0
    fi

    mkdir -p /etc/network/interfaces.d
    echo -e "$config_content" > "$iface_file"

    # Ensure source line exists in /etc/network/interfaces
    if [ -f /etc/network/interfaces ] && ! grep -q "source /etc/network/interfaces.d/\*" /etc/network/interfaces; then
        echo -e "\nsource /etc/network/interfaces.d/*" >> /etc/network/interfaces
    fi

    log "${YELLOW}Restarting interface $TARGET_IFACE...${NC}"
    ifdown "$TARGET_IFACE" 2>/dev/null || ip link set "$TARGET_IFACE" down 2>/dev/null || true
    ifup "$TARGET_IFACE" 2>/dev/null || ip link set "$TARGET_IFACE" up 2>/dev/null || true

    log "${GREEN}ifupdown configuration applied.${NC}"
    return 0
}

# ==============================================================================
# Pre-Flight Connectivity Testing & Countdown Rollback
# ==============================================================================
run_preflight_and_safeguard() {
    if [ "$DRY_RUN" == "true" ]; then
        log "${YELLOW}[DRY-RUN] Skipping live connectivity tests and rollback countdown.${NC}"
        return 0
    fi

    log "${BLUE}============================================================${NC}"
    log "${BLUE}            Pre-Flight Connectivity Verification            ${NC}"
    log "${BLUE}============================================================${NC}"
    log "${YELLOW}Allowing 3 seconds for link convergence and carrier negotiation...${NC}"
    sleep 3

    local test_failed=0

    # 1. Ping Gateway test
    log -n "1. Testing Default Gateway reachability ($GATEWAY_IPV4)... "
    if ping -c 2 -W 3 "$GATEWAY_IPV4" &>/dev/null; then
        echo -e "${GREEN}[OK]${NC}"
        log_to_file "Gateway test passed ($GATEWAY_IPV4)"
    else
        echo -e "${RED}[FAILED]${NC}"
        log_to_file "Gateway ping test failed ($GATEWAY_IPV4)"
        test_failed=1
    fi

    # 2. Ping Public Nameserver test (1.1.1.1 or 8.8.8.8)
    local test_target="1.1.1.1"
    [[ "$GATEWAY_IPV4" == "1.1.1.1" ]] && test_target="8.8.8.8"

    log -n "2. Testing Internet IP routing (${test_target})... "
    if ping -c 2 -W 3 "$test_target" &>/dev/null; then
        echo -e "${GREEN}[OK]${NC}"
        log_to_file "Internet IP ping test passed ($test_target)"
    else
        echo -e "${YELLOW}[WARNING / UNREACHABLE]${NC} (Check external gateway routing)"
        log_to_file "Internet IP ping failed ($test_target)"
        # Note: isolated lab networks may not reach public internet, so gateway ping is the primary blocker
    fi

    # 3. DNS resolution test
    log -n "3. Testing Domain Name System (DNS) resolution... "
    if getent hosts one.one.one.one &>/dev/null || ping -c 1 -W 3 google.com &>/dev/null; then
        echo -e "${GREEN}[OK]${NC}"
        log_to_file "DNS resolution test passed"
    else
        echo -e "${YELLOW}[WARNING / UNRESOLVED]${NC} (Verify nameservers: $DNS_SERVERS)"
        log_to_file "DNS resolution test warning"
    fi

    echo ""

    # If gateway is completely unreachable, trigger immediate automated rollback
    if [ "$test_failed" -eq 1 ]; then
        log "${RED}CRITICAL: Default gateway ($GATEWAY_IPV4) is unreachable.${NC}"
        if [ "$ENABLE_ROLLBACK" == "true" ]; then
            log "${RED}Initiating automatic emergency rollback to prevent lockout!${NC}"
            execute_rollback
            return 1
        else
            log "${YELLOW}Rollback was explicitly disabled (--no-rollback). Keeping new configuration.${NC}"
            return 1
        fi
    fi

    # Automated Countdown Rollback Safeguard
    if [ "$ENABLE_ROLLBACK" == "true" ] && [ "$NON_INTERACTIVE" != "true" ]; then
        log "${GREEN}Pre-flight connectivity passed!${NC}"
        log "${YELLOW}============================================================${NC}"
        log "${BOLD}${YELLOW}  AUTOMATED COUNTDOWN ROLLBACK SAFEGUARD IS ACTIVE (${TIMEOUT_SECONDS}s)  ${NC}"
        log "${YELLOW}============================================================${NC}"
        log "If you are connected via SSH and lose terminal access, wait ${TIMEOUT_SECONDS}s"
        log "and the system will automatically revert to your previous network settings."
        echo ""
        log "Press ${GREEN}[ENTER]${NC} to ${BOLD}CONFIRM AND KEEP${NC} this configuration,"
        log "or press ${RED}[R]${NC} to ${BOLD}ROLLBACK IMMEDIATELY${NC}."
        echo ""

        local confirmed=0
        local seconds_left=$TIMEOUT_SECONDS

        while [ "$seconds_left" -gt 0 ]; do
            echo -ne "\r${YELLOW}Time remaining: ${BOLD}${seconds_left}s${NC}${YELLOW} [Press Enter to keep, 'r' to revert]: ${NC}"
            
            # Read 1 character with 1-second timeout
            local user_key=""
            read -t 1 -n 1 user_key || true

            if [ "$user_key" == "r" ] || [ "$user_key" == "R" ]; then
                echo ""
                log "${RED}Manual rollback requested by operator.${NC}"
                execute_rollback
                return 1
            fi

            # Check if user pressed Enter (empty string when read triggers on newline)
            if [ -z "$user_key" ] && [ "$seconds_left" -lt "$TIMEOUT_SECONDS" ]; then
                # An actual Enter press returns instantly before the 1-second timeout expires
                confirmed=1
                break
            fi

            ((seconds_left--))
        done

        echo ""

        if [ "$confirmed" -eq 1 ]; then
            log "${GREEN}Configuration confirmed by operator. Permanent changes retained.${NC}"
            log_to_file "Configuration explicitly confirmed by operator."
        else
            log "${RED}Confirmation timed out after ${TIMEOUT_SECONDS} seconds without operator response.${NC}"
            execute_rollback
            return 1
        fi
    else
        log "${GREEN}Pre-flight verification completed.${NC}"
        log_to_file "Pre-flight checks passed in non-interactive/no-rollback mode."
    fi

    return 0
}

# ==============================================================================
# Interactive Guided Wizard
# ==============================================================================
run_interactive_wizard() {
    log "${BLUE}============================================================${NC}"
    log "${BLUE}      Configure Static Network - Interactive Wizard         ${NC}"
    log "${BLUE}============================================================${NC}"
    echo ""

    local ifaces
    read -r -a ifaces <<< "$(get_available_interfaces)"

    if [ ${#ifaces[@]} -eq 0 ]; then
        log "${RED}No available network interfaces detected.${NC}"
        exit 1
    fi

    log "${BOLD}Detected Interfaces:${NC}"
    for i in "${!ifaces[@]}"; do
        local ifc="${ifaces[$i]}"
        local st
        st=$(cat "/sys/class/net/$ifc/operstate" 2>/dev/null || echo "unknown")
        local cur_ip
        cur_ip=$(ip -o -4 addr show dev "$ifc" 2>/dev/null | awk '{print $4}' | head -n1 || echo "none")
        echo -e "  $((i+1))) ${CYAN}${ifc}${NC} (Status: ${st^^}, Current IP: ${cur_ip})"
    done
    echo ""

    # 1. Interface selection
    local selected_idx=1
    while true; do
        read -p "Select target interface [1-${#ifaces[@]}] (default 1): " choice
        [ -z "$choice" ] && choice=1
        if [[ "$choice" =~ ^[0-9]+$ ]] && [ "$choice" -ge 1 ] && [ "$choice" -le "${#ifaces[@]}" ]; then
            TARGET_IFACE="${ifaces[$((choice-1))]}"
            break
        else
            log "${RED}Invalid selection. Please enter a number between 1 and ${#ifaces[@]}.${NC}"
        fi
    done
    log "${GREEN}Selected Interface:${NC} ${BOLD}$TARGET_IFACE${NC}"
    echo ""

    # Current settings as hints
    local hint_ip="192.168.1.150/24"
    local hint_gw="192.168.1.1"
    local cur_gw
    cur_gw=$(ip route show default 2>/dev/null | awk '{print $3}')
    [ -n "$cur_gw" ] && hint_gw="$cur_gw"

    # 2. IPv4 and CIDR
    while true; do
        read -p "Enter Static IPv4 Address with CIDR (e.g., $hint_ip): " input_ip
        [ -z "$input_ip" ] && input_ip="$hint_ip"

        if [[ "$input_ip" == *"/"* ]]; then
            STATIC_IPV4="${input_ip%%/*}"
            SUBNET_CIDR="${input_ip##*/}"
        else
            STATIC_IPV4="$input_ip"
            read -p "Enter Subnet Mask or CIDR prefix [default /24]: " input_cidr
            [ -z "$input_cidr" ] && input_cidr="24"
            input_cidr="${input_cidr#/}"
            if [[ "$input_cidr" == *"."* ]]; then
                SUBNET_CIDR=$(netmask_to_cidr "$input_cidr")
            else
                SUBNET_CIDR="$input_cidr"
            fi
        fi

        if is_valid_ipv4 "$STATIC_IPV4" && [[ "$SUBNET_CIDR" =~ ^[0-9]+$ ]] && [ "$SUBNET_CIDR" -ge 1 ] && [ "$SUBNET_CIDR" -le 32 ]; then
            NETMASK=$(cidr_to_netmask "$SUBNET_CIDR")
            break
        else
            log "${RED}Invalid IPv4 address or CIDR mask. Please re-enter.${NC}"
        fi
    done
    log "${GREEN}Configured IPv4:${NC} ${BOLD}$STATIC_IPV4/$SUBNET_CIDR (Netmask: $NETMASK)${NC}"
    echo ""

    # 3. Default Gateway
    while true; do
        read -p "Enter Default Gateway IPv4 [default: $hint_gw]: " input_gw
        [ -z "$input_gw" ] && input_gw="$hint_gw"

        if is_valid_ipv4 "$input_gw"; then
            GATEWAY_IPV4="$input_gw"
            break
        else
            log "${RED}Invalid IPv4 gateway address. Please re-enter.${NC}"
        fi
    done
    log "${GREEN}Configured Gateway:${NC} ${BOLD}$GATEWAY_IPV4${NC}"
    echo ""

    # 4. DNS Nameservers
    local hint_dns="1.1.1.1,8.8.8.8"
    read -p "Enter DNS Nameservers (comma-separated) [default: $hint_dns]: " input_dns
    [ -z "$input_dns" ] && input_dns="$hint_dns"
    DNS_SERVERS="$input_dns"
    log "${GREEN}Configured DNS:${NC} ${BOLD}$DNS_SERVERS${NC}"
    echo ""

    # 5. Search Domains (optional)
    read -p "Enter Search Domains (optional, comma-separated, or Enter to skip): " input_dom
    SEARCH_DOMAINS="$input_dom"

    # 6. IPv6 (optional)
    read -p "Do you want to configure static IPv6 as well? (y/n) [default: n]: " conf_ipv6
    if [[ "$conf_ipv6" =~ ^[Yy]$ ]]; then
        read -p "Enter Static IPv6 address with prefix (e.g. 2001:db8::10/64): " STATIC_IPV6
        read -p "Enter IPv6 Gateway (or press Enter to skip): " GATEWAY_IPV6
        read -p "Enter IPv6 DNS (e.g. 2606:4700:4700::1111): " DNS_IPV6
    fi
    echo ""

    # Review summary
    log "${BLUE}------------------------------------------------------------${NC}"
    log "${BOLD}Summary of Proposed Network Configuration:${NC}"
    log "  Interface:       ${BOLD}$TARGET_IFACE${NC}"
    log "  IPv4 Address:    ${BOLD}$STATIC_IPV4/$SUBNET_CIDR${NC} ($NETMASK)"
    log "  Default Gateway: ${BOLD}$GATEWAY_IPV4${NC}"
    log "  DNS Servers:     ${BOLD}$DNS_SERVERS${NC}"
    [ -n "$SEARCH_DOMAINS" ] && log "  Search Domains:  ${BOLD}$SEARCH_DOMAINS${NC}"
    [ -n "$STATIC_IPV6" ] && log "  IPv6 Address:    ${BOLD}$STATIC_IPV6${NC}"
    log "  Network Manager: ${BOLD}$DETECTED_MANAGER${NC}"
    log "  Rollback Guard:  ${BOLD}${ENABLE_ROLLBACK}${NC} (${TIMEOUT_SECONDS}s safeguard)"
    log "${BLUE}------------------------------------------------------------${NC}"
    echo ""

    read -p "Apply this configuration now? (y/n) [default: y]: " confirm_apply
    [ -z "$confirm_apply" ] && confirm_apply="y"
    if [[ ! "$confirm_apply" =~ ^[Yy]$ ]]; then
        log "${YELLOW}Operation cancelled by user. No modifications made.${NC}"
        exit 0
    fi
}

# ==============================================================================
# Main Controller
# ==============================================================================
main() {
    # 1. Enforce root privileges
    if [ "${EUID:-$(id -u)}" -ne 0 ] && [ "${ALLOW_NON_ROOT:-}" != "1" ]; then
        log "${RED}Please run the script as root.${NC}"
        exit 1
    fi

    # 2. Parse CLI Arguments
    while [[ $# -gt 0 ]]; do
        case "$1" in
            --interface|-i)
                TARGET_IFACE="$2"
                shift 2
                ;;
            --ip)
                local raw_ip="$2"
                if [[ "$raw_ip" == *"/"* ]]; then
                    STATIC_IPV4="${raw_ip%%/*}"
                    SUBNET_CIDR="${raw_ip##*/}"
                else
                    STATIC_IPV4="$raw_ip"
                fi
                shift 2
                ;;
            --cidr)
                SUBNET_CIDR="${2#/}"
                shift 2
                ;;
            --netmask)
                NETMASK="$2"
                SUBNET_CIDR=$(netmask_to_cidr "$NETMASK")
                shift 2
                ;;
            --gateway|-g)
                GATEWAY_IPV4="$2"
                shift 2
                ;;
            --dns|-d)
                DNS_SERVERS="$2"
                shift 2
                ;;
            --domains)
                SEARCH_DOMAINS="$2"
                shift 2
                ;;
            --ipv6)
                STATIC_IPV6="$2"
                shift 2
                ;;
            --ipv6-gateway)
                GATEWAY_IPV6="$2"
                shift 2
                ;;
            --ipv6-dns)
                DNS_IPV6="$2"
                shift 2
                ;;
            --manager|-m)
                SELECTED_MANAGER="$2"
                shift 2
                ;;
            --timeout)
                TIMEOUT_SECONDS="$2"
                shift 2
                ;;
            --no-rollback)
                ENABLE_ROLLBACK="false"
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
            --status|--list|-s)
                LIST_MODE="true"
                shift
                ;;
            --tui|-t)
                local script_dir
                script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
                if [ -f "$script_dir/Configure-Static-Network-TUI.sh" ]; then
                    exec "$script_dir/Configure-Static-Network-TUI.sh" "$@"
                else
                    log "${RED}TUI companion script Configure-Static-Network-TUI.sh not found.${NC}"
                    exit 1
                fi
                ;;
            --help|-h)
                show_man_page
                exit 0
                ;;
            *)
                log "${RED}Unknown argument: $1${NC}"
                log "Run '$0 --help' for usage instructions."
                exit 1
                ;;
        esac
    done

    # 3. Detect Distribution
    detect_distro

    # 4. Handle List / Status Mode
    if [ "$LIST_MODE" == "true" ]; then
        show_status
        exit 0
    fi

    # 5. Detect Network Stack
    detect_network_manager

    # 6. Check if CLI parameters provided or if interactive wizard required
    if [ -z "$TARGET_IFACE" ] || [ -z "$STATIC_IPV4" ] || [ -z "$GATEWAY_IPV4" ]; then
        if [ "$NON_INTERACTIVE" == "true" ]; then
            log "${RED}Error: --interface, --ip, and --gateway are required in non-interactive mode.${NC}"
            exit 1
        fi
        run_interactive_wizard
    else
        # Normalize and validate CLI inputs
        [ -z "$SUBNET_CIDR" ] && SUBNET_CIDR="24"
        [ -z "$NETMASK" ] && NETMASK=$(cidr_to_netmask "$SUBNET_CIDR")
        [ -z "$DNS_SERVERS" ] && DNS_SERVERS="1.1.1.1,8.8.8.8"

        if ! is_valid_ipv4 "$STATIC_IPV4"; then
            log "${RED}Error: Invalid IPv4 address: $STATIC_IPV4${NC}"
            exit 1
        fi

        if ! is_valid_ipv4 "$GATEWAY_IPV4"; then
            log "${RED}Error: Invalid Gateway IPv4 address: $GATEWAY_IPV4${NC}"
            exit 1
        fi
    fi

    # 7. Distribution Compatibility and Warning checks
    case "$DISTRO" in
        ubuntu|debian)
            log "${GREEN}Proceeding with Debian/Ubuntu network configuration...${NC}"
            ;;
        arch)
            log "${GREEN}Proceeding with Arch Linux network configuration...${NC}"
            ;;
        fedora)
            log "${GREEN}Proceeding with Fedora network configuration...${NC}"
            ;;
        centos|rhel|almalinux|rocky)
            log "${GREEN}Proceeding with RHEL/CentOS/AlmaLinux network configuration...${NC}"
            ;;
        *)
            log "${YELLOW}Detected distro: $DISTRO. Applying standard networking stack ($DETECTED_MANAGER)...${NC}"
            ;;
    esac

    # 8. Create Backup Snapshot prior to any changes
    if [ "$DRY_RUN" != "true" ]; then
        create_configuration_backup
    fi

    # 9. Apply configuration according to active manager
    local apply_status=0
    case "$DETECTED_MANAGER" in
        nmcli)
            apply_networkmanager_config || apply_status=1
            ;;
        networkd)
            apply_systemd_networkd_config || apply_status=1
            ;;
        netplan)
            apply_netplan_config || apply_status=1
            ;;
        ifupdown)
            apply_ifupdown_config || apply_status=1
            ;;
        *)
            log "${RED}Unsupported or unrecognized network manager: $DETECTED_MANAGER.${NC}"
            exit 1
            ;;
    esac

    if [ "$apply_status" -ne 0 ]; then
        log "${RED}Failed to apply network configuration.${NC}"
        if [ "$ENABLE_ROLLBACK" == "true" ] && [ "$DRY_RUN" != "true" ]; then
            execute_rollback
        fi
        exit 1
    fi

    # 10. Run Pre-flight verification and countdown safeguard
    run_preflight_and_safeguard || exit 1

    log "${GREEN}Task completed successfully! Static network configuration is active.${NC}"
    log_to_file "Task completed successfully for interface $TARGET_IFACE"
}

# ==============================================================================
# CLI Dispatcher
# ==============================================================================
if [[ "${1:-}" == "--help" ]] || [[ "${1:-}" == "-h" ]]; then
    show_man_page
else
    main "$@"
fi
