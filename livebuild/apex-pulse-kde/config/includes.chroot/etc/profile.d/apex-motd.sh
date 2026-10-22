#!/bin/bash
# Apex Pulse KDE Interactive Shell MOTD
# Path: /etc/profile.d/apex-motd.sh

[ -z "$PS1" ] && return

BLUE='\033[0;34m'
BOLD='\033[1m'
NC='\033[0m'

echo -e "${BLUE}${BOLD}"
echo "       /\\         Apex Pulse (KDE Plasma Edition)"
echo "      /  \\        Base: Ubuntu LTS with KDE Plasma"
echo "     /\\   \\       Architecture: $(uname -m)"
echo "    /      \\      Kernel: $(uname -r)"
echo "   /   ,,   \\     Desktop: KDE Plasma (Wayland Session)"
echo "  /   |  |  -\\    Installer: launch 'calamares'"
echo " /_-''    ''-_\\   Documentation: https://apex-os.org"
echo -e "${NC}"
