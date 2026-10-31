# Apex OS Server - Core Headless & Management Packages Snippet
# Path: kickstarts/snippets/server-base-packages.ks

%packages
# Base Core & Standard Groups
@core
@standard
@hardware-support

# System Management & Daemons
chrony
systemd-resolved
NetworkManager
NetworkManager-tui
firewalld
tuned
newt
zram-generator

# Administration, Monitoring & Performance Diagnostics
htop
btop
iotop-c
sysstat
smartmontools
nvme-cli
pciutils
usbutils
lsof
ethtool
iproute
tcpdump
bind-utils
nmap-ncat
jq
tmux
screen

# Storage, Filesystem & Archive Utilities
e2fsprogs
xfsprogs
dosfstools
parted
tar
rsync
curl
wget
bzip2
gzip
xz
zstd

# Exclude unnecessary desktop/GUI packages on headless servers
-initial-setup-gui
-generic-release*
-plymouth*
%end
