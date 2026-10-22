Name:           apex-cockpit-branding
Version:        44
Release:        1%{?dist}
Summary:        Custom Cockpit Web Console Theme and Branding for Apex OS

License:        GPLv3+
URL:            https://github.com/apex-os
BuildArch:      noarch

Requires:       cockpit-bridge
Requires:       cockpit-system

%description
Apex OS custom theme, color palettes, and branding assets for the Cockpit Web Administration Console.

%prep
# Nothing to prep

%build
# Nothing to compile

%install
rm -rf %{buildroot}

mkdir -p %{buildroot}%{_datadir}/cockpit/branding/apex
mkdir -p %{buildroot}%{_sysconfdir}/cockpit

# 1. Cockpit Branding XML
cat > %{buildroot}%{_datadir}/cockpit/branding/apex/brand.xml << 'EOF'
<?xml version="1.0" encoding="utf-8"?>
<brand>
  <name>Apex OS</name>
  <logo>logo.svg</logo>
</brand>
EOF
chmod 0644 %{buildroot}%{_datadir}/cockpit/branding/apex/brand.xml

# 2. Cockpit Branding CSS (Sleek dark theme with cyan accent)
cat > %{buildroot}%{_datadir}/cockpit/branding/apex/branding.css << 'EOF'
/* Apex OS Cockpit Custom Styling */
:root {
  --pf-v5-global--primary-color--100: #00b4d8;
  --pf-v5-global--primary-color--200: #0077b6;
  --pf-v5-global--BackgroundColor--100: #0f172a;
  --pf-v5-global--BackgroundColor--200: #1e293b;
}

#brand {
  font-weight: 700;
  letter-spacing: 0.05em;
  color: #00b4d8;
}
EOF
chmod 0644 %{buildroot}%{_datadir}/cockpit/branding/apex/branding.css

# 3. Cockpit Configuration snippet
cat > %{buildroot}%{_sysconfdir}/cockpit/cockpit.conf << 'EOF'
[WebService]
Origins = https://localhost:9090
AllowUnencrypted = false
ProtocolHeader = X-Forwarded-Proto

[Branding]
name = apex
EOF
chmod 0644 %{buildroot}%{_sysconfdir}/cockpit/cockpit.conf

%files
%dir %{_datadir}/cockpit/branding/apex
%{_datadir}/cockpit/branding/apex/brand.xml
%{_datadir}/cockpit/branding/apex/branding.css
%config(noreplace) %{_sysconfdir}/cockpit/cockpit.conf

%changelog
* Mon Sep 28 2026 Apex OS Maintainers <maintainers@apex-os.org> - 44-1
- Initial release of apex-cockpit-branding
