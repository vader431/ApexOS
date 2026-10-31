# Apex Edge Server 44 (Fedora 44 Baseline) Master Kickstart
# Project: Apex OS
# Product: Apex Edge Server
# Architecture: x86_64
# Path: kickstarts/apex-edge-44-server.ks

# Keyboard & Language
keyboard us
lang en_US.UTF-8
timezone UTC --utc

# Network Configuration
network --bootproto=dhcp --device=link --activate --onboot=yes

# Security & Authentication
authselect select sssd with-mkhomedir --force
selinux --enforcing
firewall --enabled --service=ssh,cockpit

# Root & Initial Administrative User
# Default locked root, provision 'apexadmin' with sudo (wheel) privilege
rootpw --lock
user --name=apexadmin --groups=wheel --password=$6$ApexEdgeSalt$iO4w3h7C5uMv2z6e0y1q4pL7.rT3k8.jH5m4o9P0wQ1x2y3z4a5b6c7d8e9f0g1 --iscrypted

# Storage Configuration (Modular Btrfs Subvolumes)
%include snippets/storage-btrfs.ks

# Memory Optimization (ZRAM Swap)
%include snippets/zram-swap.ks

# Services State
services --enabled=sshd,NetworkManager,chronyd,cockpit.socket,apex-issue-generator

# Repositories Definition
%include snippets/repos-fedora44.ks

# Core Server Packages & Utilities
%include snippets/server-base-packages.ks

# Cockpit Web Console Stack
%include snippets/server-cockpit.ks

# Container Runtime Stack (Podman 5, Buildah, Skopeo)
%include snippets/server-containers.ks

# Security Hardening & Sysctl Rules
%include snippets/server-hardening.ks

# Dynamic Pre-Login Issue Banner & Interactive MOTD
%include snippets/server-console-branding.ks
%include snippets/license-support.ks

%packages
@server-product-environment
dnf5
dnf5-plugins
%end

%post --erroronfail
echo "=== Finalizing Apex Edge Server Configuration ==="

# Enforce multi-user text target as default runlevel
systemctl set-default multi-user.target

# Optimize tuned profile for server throughput
if [ -x /usr/sbin/tuned-adm ]; then
    tuned-adm profile throughput-performance || true
fi

echo "Apex Edge Server 44 setup complete."
%end
