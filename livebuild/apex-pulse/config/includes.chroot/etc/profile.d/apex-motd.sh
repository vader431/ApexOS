#!/bin/bash
# Apex Pulse Interactive Shell MOTD
# Path: /etc/profile.d/apex-motd.sh

[ -z "$PS1" ] && return

YELLOW='\033[0;33m'
BOLD='\033[1m'
NC='\033[0m'

echo -e "${YELLOW}${BOLD}"
echo "       /\\         Apex Pulse Workstation"
echo "      /  \\        Base: Ubuntu LTS (Noble/Resolute)"
echo "     /\\   \\       Architecture: $(uname -m)"
echo "    /      \\      Kernel: $(uname -r)"
echo "   /   ,,   \\     Desktop: GNOME 48"
echo "  /   |  |  -\\    Installer: launch 'calamares'"
echo " /_-''    ''-_\\   Documentation: https://apex-os.org"
echo -e "${NC}"
