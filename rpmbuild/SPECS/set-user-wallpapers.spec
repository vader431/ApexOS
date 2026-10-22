Name:           set-user-wallpapers
Version:        1.0
Release:        1%{?dist}
Summary:        Login Session Script to Initialize User Desktop Wallpapers

License:        GPLv2+
BuildArch:      noarch
URL:            https://github.com/apex-os
Source0:        set-user-wallpapers-1.0.tar.gz

%description
Provides an /etc/profile.d/ login script that copies and initializes user desktop
wallpapers and configuration assets upon first graphical session login.

%prep
%autosetup -n set-user-wallpapers-1

%build
# Shell script; no compilation needed

%install
rm -rf %{buildroot}
install -m 0755 -d %{buildroot}%{_sysconfdir}/profile.d
install -p -m 0644 user_wallpapers.sh %{buildroot}%{_sysconfdir}/profile.d/user_wallpapers.sh

%files
%{_sysconfdir}/profile.d/user_wallpapers.sh

%changelog
* Mon Sep 28 2026 Apex OS Maintainers <maintainers@apex-os.org> - 1.0-1
- Modernized spec, fixed profile.d filesystem ownership conflict, and added description
* Tue Jul 23 2019 Radical - 1.0
- Initial rpm release
