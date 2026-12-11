Name:           apex-release
Version:        44
Release:        1%{?dist}
Summary:        Apex OS Release Identity and System Information

License:        GPLv3+
URL:            https://github.com/apex-os
BuildArch:      noarch
Source0:        RPM-GPG-KEY-apex-release

Provides:       system-release = %{version}-%{release}
Provides:       base-release = %{version}-%{release}

%description
Apex OS release configuration, OS identification files, dynamic pre-login issue
banners, and interactive telemetry login status scripts.

%package -n apex-edge-release
Summary:        Apex Edge (Fedora Baseline) Release Identity
Provides:       apex-release = %{version}-%{release}
Provides:       fedora-release = %{version}

%description -n apex-edge-release
Apex Edge release identification files and system configuration for Fedora-based spins.

%prep
# No source unpacking needed for template-generated config files

%build
# Nothing to compile for static configs and scripts

%install
rm -rf %{buildroot}

# 1. Directories setup
mkdir -p %{buildroot}%{_sysconfdir}
mkdir -p %{buildroot}%{_prefix}/lib
mkdir -p %{buildroot}%{_sbindir}
mkdir -p %{buildroot}%{_unitdir}
mkdir -p %{buildroot}%{_sysconfdir}/profile.d
mkdir -p %{buildroot}%{_sysconfdir}/pki/rpm-gpg

# Install GPG release signing public key
if [ -f "%{_sourcedir}/RPM-GPG-KEY-apex-release" ]; then
    install -D -p -m 0644 %{_sourcedir}/RPM-GPG-KEY-apex-release %{buildroot}%{_sysconfdir}/pki/rpm-gpg/RPM-GPG-KEY-apex-release
fi

# 2. Base /usr/lib/os-release
cat > %{buildroot}%{_prefix}/lib/os-release << 'EOF'
NAME="Apex Edge"
VERSION="44"
ID=apex-edge
ID_LIKE="fedora"
VERSION_ID=44
VERSION_CODENAME="Edge"
PRETTY_NAME="Apex Edge 44 (Fedora Baseline)"
ANSI_COLOR="0;36"
LOGO="apex-logo"
CPE_NAME="cpe:/o:apex:edge:44"
HOME_URL="https://github.com/apex-os"
DOCUMENTATION_URL="https://github.com/apex-os/docs"
SUPPORT_URL="https://github.com/apex-os/support"
BUG_REPORT_URL="https://github.com/apex-os/issues"
EOF

# Symlink /etc/os-release -> /usr/lib/os-release
ln -s ../usr/lib/os-release %{buildroot}%{_sysconfdir}/os-release

# 3. Dynamic Issue Generator (/usr/sbin/apex-generate-issue)
cat > %{buildroot}%{_sbindir}/apex-generate-issue << 'EOF'
#!/bin/bash
# Generate dynamic /etc/issue and /etc/issue.net on boot/network change
IP_LIST=$(ip -4 -o addr show scope global | awk '{print $4}' | cut -d/ -f1 | paste -sd ", " -)
[ -z "$IP_LIST" ] && IP_LIST="DHCP pending / No active IPv4"

cat > /etc/issue << INNER_EOF

       /\        Apex OS (\m)
      /  \       Kernel \r on \l
     /\  /\      IP: \4
    /  \/  \     Cockpit: https://\4:9090 (or https://localhost:9090)
   /___/\___\    Docs: https://github.com/apex-os

INNER_EOF

cat > /etc/issue.net << INNER_EOF
---------------------------------------------------------------
                 Apex OS System Access
 Unauthorized access prohibited. All sessions are logged and monitored.
 Management Web Console: https://${IP_LIST}:9090
---------------------------------------------------------------
INNER_EOF
EOF
chmod 0755 %{buildroot}%{_sbindir}/apex-generate-issue

# 4. Systemd Unit for Issue Generator
cat > %{buildroot}%{_unitdir}/apex-issue-generator.service << 'EOF'
[Unit]
Description=Generate Apex OS Dynamic Issue Banner
After=network.target network-online.target
Wants=network-online.target

[Service]
Type=oneshot
ExecStart=/usr/sbin/apex-generate-issue
RemainAfterExit=yes

[Install]
WantedBy=multi-user.target
EOF
chmod 0644 %{buildroot}%{_unitdir}/apex-issue-generator.service

# 5. Interactive MOTD Script
cat > %{buildroot}%{_sysconfdir}/profile.d/apex-motd.sh << 'EOF'
#!/bin/bash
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
echo -e "\e[1;36m       /\     \e[1;37m Apex OS Edition\e[0m"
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
chmod 0755 %{buildroot}%{_sysconfdir}/profile.d/apex-motd.sh

%post
%systemd_post apex-issue-generator.service

%preun
%systemd_preun apex-issue-generator.service

%postun
%systemd_postun_with_restart apex-issue-generator.service

%files
%{_prefix}/lib/os-release
%{_sysconfdir}/os-release
%{_sbindir}/apex-generate-issue
%{_unitdir}/apex-issue-generator.service
%{_sysconfdir}/profile.d/apex-motd.sh
%{_sysconfdir}/pki/rpm-gpg/RPM-GPG-KEY-apex-release

%files -n apex-edge-release

%changelog
* Mon Sep 28 2026 Apex OS Maintainers <maintainers@apex-os.org> - 44-1
- Initial release package for Apex OS 44
