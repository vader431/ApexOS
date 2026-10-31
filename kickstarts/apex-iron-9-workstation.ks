# Apex Iron Workstation 9 (Rocky Linux 9 Baseline) Master Kickstart
# Project: Apex OS
# Product: Apex Iron Enterprise Workstation (GNOME 40)
# Architecture: x86_64
# Path: kickstarts/apex-iron-9-workstation.ks

# Keyboard & Language
keyboard us
lang en_US.UTF-8
timezone UTC --utc

# Network Configuration
network --bootproto=dhcp --device=link --activate --onboot=yes

# Security & Authentication
selinux --enforcing
firewall --enabled --service=mdns

# Repositories Definition
%include snippets/repos-rocky9.ks

# Storage Layout (Live SquashFS)
%include snippets/storage-live.ks

# Live Session Runtime & User Provisioning
%include snippets/live-base.ks
%include snippets/live-user.ks

# Anaconda Live Installer Customization & Storage Presets
%include snippets/installer-anaconda.ks
%include snippets/license-support.ks

# System Optimization & Footprint Minimization
%include snippets/zram-swap.ks
%include snippets/cleanup-minimization.ks

# Hardware Acceleration, Multimedia & Desktop Stack
%include snippets/multimedia-codecs.ks
%include snippets/desktop-gnome.ks

%packages
@development-tools
%end

%post --erroronfail
echo "=== Finalizing Apex Iron Workstation 9 Configuration ==="

# Set graphical target
systemctl set-default graphical.target

echo "Apex Iron Workstation 9 setup complete."
%end
