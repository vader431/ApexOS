# Apex Edge AI Workstation 44 (Fedora 44 Baseline) Master Kickstart
# Project: Apex OS
# Product: Apex Edge AI Workstation
# Architecture: x86_64
# Path: kickstarts/apex-edge-44-ai-workstation.ks

# Keyboard & Language
keyboard us
lang en_US.UTF-8
timezone UTC --utc

# Network Configuration
network --bootproto=dhcp --device=link --activate --onboot=yes

# Security & Authentication
selinux --enforcing
firewall --enabled --service=mdns,comfyui

# Repositories Definition
%include snippets/repos-fedora44.ks
%include snippets/repos-rpmfusion.ks
%include snippets/repos-cuda.ks

# Storage Layout (Live Squashfs)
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

# Generative AI Toolchain & ComfyUI Native Stack
%include snippets/ai-base-packages.ks
%include snippets/ai-comfyui-native.ks
%include snippets/ai-comfyui-models-cache.ks

%packages
@development-tools
%end

%post --erroronfail
echo "=== Finalizing Apex Edge AI Workstation 44 Configuration ==="

# Set graphical target as default
systemctl set-default graphical.target

echo "Apex Edge AI Workstation setup complete."
%end
