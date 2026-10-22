#!/usr/bin/env bash
# Apex Velocity (Arch Linux Rolling Baseline) Archiso Profile Definition
# Path: archiso/apex-velocity/profiledef.sh

iso_name="apex-velocity"
iso_label="APEX_VEL_$(date --date="@${SOURCE_DATE_EPOCH:-$(date +%s)}" +%Y%m)"
iso_publisher="Apex OS Project <https://apex-os.org>"
iso_application="Apex Velocity Rolling Workstation"
iso_version="$(date --date="@${SOURCE_DATE_EPOCH:-$(date +%s)}" +%Y.%m.%d)"
install_dir="apex"
build_modes=('iso')
bootmodes=('bios.syslinux.mbr' 'bios.syslinux.eltorito'
           'uefi-x64.systemd-boot.esp' 'uefi-x64.systemd-boot.eltorito')
arch="x86_64"
pacman_conf="pacman.conf"
airootfs_image_type="squashfs"
airootfs_image_tool_options=('-comp' 'zstd' '-Xcompression-level' '15')

file_permissions=(
  ["/etc/shadow"]="0:0:400"
  ["/etc/gshadow"]="0:0:400"
  ["/etc/sudoers.d"]="0:0:750"
  ["/etc/sudoers.d/liveuser"]="0:0:440"
  ["/etc/polkit-1/rules.d/49-apex-liveuser.rules"]="0:0:644"
  ["/etc/profile.d/apex-motd.sh"]="0:0:755"
  ["/root"]="0:0:750"
  ["/usr/local/bin/apex-fetch-model"]="0:0:755"
)
