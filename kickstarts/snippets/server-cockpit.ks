# Apex OS Server - Cockpit Web Console Integration Snippet
# Path: kickstarts/snippets/server-cockpit.ks

%packages
cockpit
cockpit-bridge
cockpit-system
cockpit-ws
cockpit-networkmanager
cockpit-storaged
cockpit-podman
cockpit-packagekit
cockpit-machines
%end

%post --erroronfail
echo "=== Configuring Cockpit Web Console ==="

# Enable Cockpit socket activation
systemctl enable cockpit.socket

# Configure firewalld service for Cockpit (port 9090) if firewalld is present
if [ -x /usr/bin/firewall-offline-cmd ]; then
    firewall-offline-cmd --add-service=cockpit
fi

# Ensure Cockpit config directory exists
mkdir -p /etc/cockpit

cat > /etc/cockpit/cockpit.conf << 'EOF'
[WebService]
Origins = https://localhost:9090
ProtocolHeader = X-Forwarded-Proto
AllowUnencrypted = false
MaxStartups = 10
EOF

chmod 644 /etc/cockpit/cockpit.conf
echo "Cockpit configuration completed successfully."
%end
