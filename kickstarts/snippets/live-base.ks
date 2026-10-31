# Apex OS Live - Base Live Engine & System Initialization Snippet
# Path: kickstarts/snippets/live-base.ks

%packages
dracut-live
livesys-scripts
e2fsprogs
dosfstools
newt
tar
gzip
%end

%post --erroronfail
echo "=== Initializing Apex OS Live System Engine ==="

# 1. Volatile Journald Configuration (prevents RAM exhaustion during live sessions)
mkdir -p /etc/systemd/journald.conf.d
cat > /etc/systemd/journald.conf.d/10-apex-live.conf << 'EOF'
[Journal]
Storage=volatile
RuntimeMaxUse=128M
EOF
chmod 644 /etc/systemd/journald.conf.d/10-apex-live.conf

# 2. Apex Live Initialization Script
mkdir -p /usr/libexec
cat > /usr/libexec/apex-livesys << 'EOF'
#!/bin/bash
# Apex OS Live Environment Startup Hook
set -e

# Only execute when booted as a live image
if ! grep -q "rd.live.image" /proc/cmdline; then
    exit 0
fi

# Detect and activate swap partitions if available
for dev in $(blkid -t TYPE=swap -o device 2>/dev/null || true); do
    swapon "$dev" 2>/dev/null || true
done

# Initialize live hostname if not set
if [ "$(hostname)" = "localhost" ] || [ -z "$(hostname)" ]; then
    hostnamectl set-hostname "apex-live"
fi

exit 0
EOF
chmod 755 /usr/libexec/apex-livesys

# 3. Systemd Service for Apex Live Engine
cat > /etc/systemd/system/apex-livesys.service << 'EOF'
[Unit]
Description=Apex OS Live System Initialization
Before=display-manager.service multi-user.target
After=systemd-udev-settle.service local-fs.target
ConditionKernelCommandLine=rd.live.image

[Service]
Type=oneshot
ExecStart=/usr/libexec/apex-livesys
RemainAfterExit=yes

[Install]
WantedBy=multi-user.target
EOF
chmod 644 /etc/systemd/system/apex-livesys.service

# Enable the service
systemctl enable apex-livesys.service || true

echo "Live system engine configured."
%end
