# Apex OS Server - Modular LVM on XFS Storage Layout Snippet
# Target: Apex Iron & Apex Core (EL9)
# Path: kickstarts/snippets/storage-lvm.ks

# Bootloader & Clear Partitions
bootloader --location=mbr --timeout=1
zerombr
clearpart --all --initlabel

# EFI System Partition & Standard /boot
part /boot/efi --fstype="efi" --size=600
part /boot --fstype="xfs" --size=1024

# LVM Physical Volume, Volume Group & Logical Volumes
part pv.01 --size=20480 --grow
volgroup vg_apex pv.01
logvol / --vgname=vg_apex --size=15360 --name=lv_root --fstype=xfs
logvol /var --vgname=vg_apex --size=10240 --name=lv_var --fstype=xfs
logvol /home --vgname=vg_apex --size=10240 --grow --name=lv_home --fstype=xfs

%packages
lvm2
xfsprogs
%end
