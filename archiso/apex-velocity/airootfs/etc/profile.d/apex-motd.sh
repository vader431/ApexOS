#!/bin/bash
# Apex Velocity Interactive Shell MOTD
# Path: /etc/profile.d/apex-motd.sh

[ -z "$PS1" ] && return

CYAN='\033[0;36m'
BOLD='\033[1m'
GREEN='\033[0;32m'
NC='\033[0m'

echo -e "${CYAN}${BOLD}"
echo "       /\\         Apex Velocity Rolling Workstation"
echo "      /  \\        Base: Arch Linux (Rolling Baseline)"
echo "     /\\   \\       Architecture: $(uname -m)"
echo "    /      \\      Kernel: $(uname -r)"
echo "   /   ,,   \\     Desktop: GNOME 48/Wayland"
echo "  /   |  |  -\\    Installer: launch 'calamares'"
echo " /_-''    ''-_\\   Documentation: https://apex-os.org"
echo -e "${NC}"
