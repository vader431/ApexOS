Name:           apex-licensing
Version:        1.0.0
Release:        1%{?dist}
Summary:        Apex OS Cryptographic Licensing & Device Activation Engine

License:        GPLv3+
URL:            https://github.com/vader431/ApexOS
Source0:        apex-licensing-%{version}.tar.gz
BuildArch:      noarch

Requires:       python3 >= 3.8
Requires:       bash >= 4.0
Requires:       coreutils

Provides:       apex-activation = %{version}-%{release}

%description
Apex OS licensing subsystem providing Ed25519 cryptographic token verification,
deterministic non-invasive hardware fingerprinting, product key validation,
online activation client, and offline air-gapped challenge code resolver.

%prep
%autosetup

%build
# Pure python library and shell wrappers do not require compilation

%install
rm -rf %{buildroot}

# 1. Executable CLI launchers (/usr/bin)
install -d %{buildroot}%{_bindir}
install -p -m 0755 bin/apex-activate %{buildroot}%{_bindir}/apex-activate
install -p -m 0755 bin/apex-license-status %{buildroot}%{_bindir}/apex-license-status

# 2. Python sitelib module (/usr/lib/python3.X/site-packages/apex_licensing)
install -d %{buildroot}%{python3_sitelib}/apex_licensing/core
install -d %{buildroot}%{python3_sitelib}/apex_licensing/cli

install -p -m 0644 apex_licensing/__init__.py %{buildroot}%{python3_sitelib}/apex_licensing/
install -p -m 0644 apex_licensing/core/*.py %{buildroot}%{python3_sitelib}/apex_licensing/core/
install -p -m 0644 apex_licensing/cli/*.py %{buildroot}%{python3_sitelib}/apex_licensing/cli/

# 3. System Configuration (/etc/apex)
install -d %{buildroot}%{_sysconfdir}/apex/keys
install -p -m 0644 config/activation-server.url %{buildroot}%{_sysconfdir}/apex/activation-server.url

# 4. Desktop Application Launcher
install -D -p -m 0644 desktop/apex-license.desktop %{buildroot}%{_datadir}/applications/apex-license.desktop

%files
%license
%{_bindir}/apex-activate
%{_bindir}/apex-license-status
%{python3_sitelib}/apex_licensing/
%dir %{_sysconfdir}/apex
%dir %{_sysconfdir}/apex/keys
%config(noreplace) %{_sysconfdir}/apex/activation-server.url
%{_datadir}/applications/apex-license.desktop

%changelog
* Sat Oct 31 2026 Apex OS Team <support@apexos.org> - 1.0.0-1
- Initial release of Apex OS cryptographic licensing and activation engine.

