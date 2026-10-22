# Apex OS Server - Security Hardening & Network Defaults Snippet
# Path: kickstarts/snippets/server-hardening.ks

%packages
firewalld
openssh-server
openssh-clients
crypto-policies
authselect
%end

%post --erroronfail
echo "=== Applying Server Hardening Profiles ==="

# 1. Firewalld Configuration
if [ -x /usr/bin/firewall-offline-cmd ]; then
    firewall-offline-cmd --set-default-zone=public
    firewall-offline-cmd --add-service=ssh
    firewall-offline-cmd --add-service=cockpit
fi

# 2. OpenSSH Daemon Hardening
mkdir -p /etc/ssh/sshd_config.d
cat > /etc/ssh/sshd_config.d/50-apex-server-hardening.conf << 'EOF'
# Apex OS Server SSH Hardening
PermitRootLogin prohibit-password
MaxAuthTries 4
MaxSessions 10
ClientAliveInterval 300
ClientAliveCountMax 2
X11Forwarding no
Banner /etc/issue.net
EOF
chmod 600 /etc/ssh/sshd_config.d/50-apex-server-hardening.conf

# 3. Kernel Sysctl Network Hardening
mkdir -p /etc/sysctl.d
cat > /etc/sysctl.d/99-apex-server-hardening.conf << 'EOF'
# Apex OS Server Network & Kernel Security Parameters
net.ipv4.tcp_syncookies = 1
net.ipv4.conf.all.rp_filter = 1
net.ipv4.conf.default.rp_filter = 1
net.ipv4.conf.all.accept_redirects = 0
net.ipv4.conf.default.accept_redirects = 0
net.ipv4.conf.all.send_redirects = 0
net.ipv4.conf.default.send_redirects = 0
net.ipv4.conf.all.accept_source_route = 0
net.ipv4.conf.default.accept_source_route = 0
net.ipv4.icmp_echo_ignore_broadcasts = 1
net.ipv6.conf.all.accept_redirects = 0
net.ipv6.conf.default.accept_redirects = 0
net.ipv6.conf.all.accept_source_route = 0
net.ipv6.conf.default.accept_source_route = 0
fs.protected_hardlinks = 1
fs.protected_symlinks = 1
fs.protected_regular = 2
fs.protected_fifos = 2
EOF
chmod 644 /etc/sysctl.d/99-apex-server-hardening.conf

# 4. Authselect Profile Setup
if [ -x /usr/bin/authselect ]; then
    authselect select sssd with-mkhomedir --force || authselect select minimal with-mkhomedir --force
fi

echo "Server security hardening applied successfully."
%end
