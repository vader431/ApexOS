# Apex OS - Modular Btrfs Subvolume Storage Layout Snippet
# Target: Apex Edge (Fedora 44)
# Path: kickstarts/snippets/storage-btrfs.ks

# Bootloader & Clear Partitions
bootloader --location=mbr --timeout=1
zerombr
clearpart --all --initlabel

# EFI System Partition & Standard /boot
part /boot/efi --fstype="efi" --size=600
part /boot --fstype="ext4" --size=1024

# Btrfs Volume & Standard Subvolume Hierarchy (@, @home, @var, @snapshots)
part btrfs.01 --size=20480 --grow
btrfs none --label=apex_root btrfs.01
btrfs / --subvol --name=root apex_root
btrfs /home --subvol --name=home apex_root
btrfs /var --subvol --name=var apex_root
btrfs /.snapshots --subvol --name=snapshots apex_root

%packages
btrfs-progs
%end
