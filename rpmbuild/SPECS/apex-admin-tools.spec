Name:           apex-admin-tools
Version:        1.0.0
Release:        1%{?dist}
Summary:        Apex OS System Administration Toolkit & Control Center

License:        GPLv3+
URL:            https://github.com/vader431/Shell-Scripts
Source0:        apex-admin-tools-%{version}.tar.gz
BuildArch:      noarch

Requires:       bash >= 4.0
Requires:       coreutils
Requires:       util-linux
Requires:       systemd
Requires:       (newt or dialog)

Recommends:     firewalld
Recommends:     NetworkManager
Recommends:     polkit

Provides:       apex-control-center = %{version}-%{release}

%description
Apex OS administration suite providing interactive TUI and CLI tooling for
multi-distribution firewall configuration (firewalld/ufw/nftables), static
networking, deep system storage reclamation, safe updates and major release
upgrades, user account management, desktop environment deployment, and baseline
security hardening.

%prep
%autosetup

%build
# Scripts and configuration files do not require compilation

%install
rm -rf %{buildroot}

# 1. Internal scripts directory (/usr/libexec/apex-admin)
install -d %{buildroot}%{_libexecdir}/apex-admin
install -p -m 0755 scripts/*.sh %{buildroot}%{_libexecdir}/apex-admin/

# 2. Master launcher and CLI wrappers (/usr/bin)
install -d %{buildroot}%{_bindir}
install -p -m 0755 bin/apex-admin %{buildroot}%{_bindir}/apex-admin
install -p -m 0755 bin/apex-firewall %{buildroot}%{_bindir}/apex-firewall
install -p -m 0755 bin/apex-network %{buildroot}%{_bindir}/apex-network
install -p -m 0755 bin/apex-clean-storage %{buildroot}%{_bindir}/apex-clean-storage
install -p -m 0755 bin/apex-update-os %{buildroot}%{_bindir}/apex-update-os
install -p -m 0755 bin/apex-upgrade-os %{buildroot}%{_bindir}/apex-upgrade-os
install -p -m 0755 bin/apex-create-user %{buildroot}%{_bindir}/apex-create-user
install -p -m 0755 bin/apex-install-desktop %{buildroot}%{_bindir}/apex-install-desktop
install -p -m 0755 bin/apex-install-gitlab %{buildroot}%{_bindir}/apex-install-gitlab
install -p -m 0755 bin/apex-post-install %{buildroot}%{_bindir}/apex-post-install
install -p -m 0755 bin/apex-web-console %{buildroot}%{_bindir}/apex-web-console

# 3. Systemd Services
install -D -p -m 0644 systemd/apex-web-console.service %{buildroot}%{_unitdir}/apex-web-console.service

# 3. Desktop Application Launcher
install -D -p -m 0644 desktop/apex-admin.desktop %{buildroot}%{_datadir}/applications/apex-admin.desktop

# 4. Application Icons
install -D -p -m 0644 desktop/apex-admin.svg %{buildroot}%{_datadir}/icons/hicolor/scalable/apps/apex-admin.svg
install -D -p -m 0644 desktop/apex-admin.png %{buildroot}%{_datadir}/icons/hicolor/256x256/apps/apex-admin.png

# 5. Polkit Rules
install -D -p -m 0644 polkit/49-apex-admin.rules %{buildroot}%{_datadir}/polkit-1/rules.d/49-apex-admin.rules

%files
%license
%{_bindir}/apex-admin
%{_bindir}/apex-firewall
%{_bindir}/apex-network
%{_bindir}/apex-clean-storage
%{_bindir}/apex-update-os
%{_bindir}/apex-upgrade-os
%{_bindir}/apex-create-user
%{_bindir}/apex-install-desktop
%{_bindir}/apex-install-gitlab
%{_bindir}/apex-post-install
%{_bindir}/apex-web-console
%{_unitdir}/apex-web-console.service
%{_libexecdir}/apex-admin
%{_datadir}/applications/apex-admin.desktop
%{_datadir}/icons/hicolor/scalable/apps/apex-admin.svg
%{_datadir}/icons/hicolor/256x256/apps/apex-admin.png
%{_datadir}/polkit-1/rules.d/49-apex-admin.rules

%changelog
* Sat Oct 31 2026 Casey Norhman <vader431@gmail.com> - 1.0.0-1
- Initial packaging of Apex Control Center & Administration Tools
- Added universal multi-distribution firewall, network, and storage scripts
- Added master interactive TUI launcher and CLI shortcuts
