Name:           apex-kde-branding
Version:        44
Release:        1%{?dist}
Summary:        KDE Plasma 6 Branding Configuration for Apex OS

License:        GPLv3+
URL:            https://github.com/apex-os
BuildArch:      noarch

Requires:       plasma-desktop

%description
Apex OS system information branding and default visual settings for KDE Plasma 6.

%prep
# Nothing to prep

%build
# Nothing to compile

%install
rm -rf %{buildroot}

mkdir -p %{buildroot}%{_sysconfdir}/xdg
mkdir -p %{buildroot}%{_datadir}/pixmaps

# 1. kcm-about-distrorc
cat > %{buildroot}%{_sysconfdir}/xdg/kcm-about-distrorc << 'EOF'
[General]
Name=Apex OS (KDE Plasma)
Version=44
Website=https://github.com/apex-os
LogoPath=/usr/share/pixmaps/apex-logo.png
EOF
chmod 0644 %{buildroot}%{_sysconfdir}/xdg/kcm-about-distrorc

# 2. Global KDE Defaults (kdeglobals)
cat > %{buildroot}%{_sysconfdir}/xdg/kdeglobals << 'EOF'
[General]
ColorScheme=BreezeDark

[Icons]
Theme=breeze-dark
EOF
chmod 0644 %{buildroot}%{_sysconfdir}/xdg/kdeglobals

%files
%config(noreplace) %{_sysconfdir}/xdg/kcm-about-distrorc
%config(noreplace) %{_sysconfdir}/xdg/kdeglobals

%changelog
* Mon Sep 28 2026 Apex OS Maintainers <maintainers@apex-os.org> - 44-1
- Initial release of apex-kde-branding for Plasma 6
