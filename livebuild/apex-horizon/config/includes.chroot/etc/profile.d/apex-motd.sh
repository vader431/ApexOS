#!/bin/bash
# Apex Horizon Interactive Shell MOTD
# Path: /etc/profile.d/apex-motd.sh

[ -z "$PS1" ] && return

MAGENTA='\033[0;35m'
BOLD='\033[1m'
NC='\033[0m'

echo -e "${MAGENTA}${BOLD}"
echo "       /\\         Apex Horizon Universal Workstation"
echo "      /  \\        Base: Debian 13 (Trixie Baseline)"
echo "     /\\   \\       Architecture: $(uname -m)"
echo "    /      \\      Kernel: $(uname -r)"
echo "   /   ,,   \\     Desktop: GNOME 48"
echo "  /   |  |  -\\    Installer: launch 'calamares'"
echo " /_-''    ''-_\\   Documentation: https://apex-os.org"
echo -e "${NC}"
