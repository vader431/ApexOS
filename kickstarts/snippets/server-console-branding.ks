# Apex OS Server - Dynamic Issue Banner & MOTD Snippet
# Path: kickstarts/snippets/server-console-branding.ks

%post --erroronfail
echo "=== Installing Apex Server Dynamic Banners & MOTD ==="

# 1. Dynamic /etc/issue and /etc/issue.net Generator Script
cat > /usr/local/sbin/apex-generate-issue << 'EOF'
#!/bin/bash
# Dynamic pre-login issue generator for Apex OS Server

IP_LIST=$(ip -4 -o addr show scope global | awk '{print $4}' | cut -d/ -f1 | paste -sd ", " -)
[ -z "$IP_LIST" ] && IP_LIST="DHCP pending / No active IPv4"

cat > /etc/issue << INNER_EOF

       /\        Apex OS Server (\m)
      /  \       Kernel \r on \l
     /\  /\      IP: \4
    /  \/  \     Cockpit: https://\4:9090 (or https://localhost:9090)
   /___/\___\    Docs: https://apex-os.internal

INNER_EOF

# Plaintext banner for SSH pre-auth (/etc/issue.net)
cat > /etc/issue.net << INNER_EOF
---------------------------------------------------------------
                 Apex OS Server Edition
 Unauthorized access prohibited. All sessions are logged and monitored.
 Management Web Console: https://${IP_LIST}:9090
---------------------------------------------------------------
INNER_EOF
EOF

chmod 755 /usr/local/sbin/apex-generate-issue

# 2. Systemd Service to regenerate issue on network online
cat > /etc/systemd/system/apex-issue-generator.service << 'EOF'
[Unit]
Description=Generate Apex OS Dynamic Issue Banner
After=network.target network-online.target
Wants=network-online.target

[Service]
Type=oneshot
ExecStart=/usr/local/sbin/apex-generate-issue
RemainAfterExit=yes

[Install]
WantedBy=multi-user.target
EOF

chmod 644 /etc/systemd/system/apex-issue-generator.service
systemctl enable apex-issue-generator.service

# Run once initially to seed issue
/usr/local/sbin/apex-generate-issue || true

# 3. Interactive MOTD Status Script for SSH/Console Logins
cat > /etc/profile.d/apex-server-motd.sh << 'EOF'
#!/bin/bash
# Print dynamic system overview upon interactive login

[ -z "$PS1" ] && return

if [ "$(id -u)" -eq 0 ]; then
    USER_TYPE="ADMINISTRATOR (root)"
else
    USER_TYPE="Standard User ($(whoami))"
fi

UPTIME=$(uptime -p 2>/dev/null || uptime | awk -F'( |,|:)+' '{print $6,"hrs",$7,"min"}')
LOAD=$(awk '{print $1", "$2", "$3}' /proc/loadavg)
MEM_TOTAL=$(free -m | awk '/Mem:/ {print $2}')
MEM_USED=$(free -m | awk '/Mem:/ {print $3}')
DISK_ROOT=$(df -h / | awk 'NR==2 {print $3 "/" $2 " (" $5 ")"}')

echo ""
echo -e "\e[1;36m       /\     \e[1;37m Apex OS Server Edition\e[0m"
echo -e "\e[1;36m      /  \    \e[0m Hostname: \e[1;32m$(hostname -s)\e[0m | Session: ${USER_TYPE}"
echo -e "\e[1;36m     /\  /\   \e[0m Kernel:   $(uname -r) ($(uname -m))"
echo -e "\e[1;36m    /  \/  \  \e[0m Uptime:   ${UPTIME}"
echo -e "\e[1;36m   /___/\___\ \e[0m Load:     ${LOAD} | Memory: ${MEM_USED}MB / ${MEM_TOTAL}MB"
echo -e "              Root FS:   ${DISK_ROOT}"

if command -v podman >/dev/null 2>&1; then
    CONTAINERS_RUNNING=$(podman ps -q 2>/dev/null | wc -l)
    echo -e "              Containers: \e[1;33m${CONTAINERS_RUNNING} active\e[0m"
fi

FAILED_UNITS=$(systemctl --failed --no-legend 2>/dev/null | wc -l)
if [ "${FAILED_UNITS}" -gt 0 ]; then
    echo -e "              Alert:     \e[1;31m${FAILED_UNITS} systemd unit(s) in failed state!\e[0m"
fi

echo -e "              Cockpit:   \e[1;34mhttps://$(hostname -I 2>/dev/null | awk '{print $1}'):9090\e[0m"
echo ""
EOF

chmod 755 /etc/profile.d/apex-server-motd.sh
echo "Apex Server dynamic banners and MOTD configured successfully."
%end
