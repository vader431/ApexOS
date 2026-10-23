Name:           apex-plymouth-theme
Version:        44
Release:        1%{?dist}
Summary:        Custom Plymouth Boot Splash Theme for Apex OS

License:        GPLv3+
URL:            https://github.com/apex-os
BuildArch:      noarch

Requires:       plymouth
Requires:       plymouth-plugin-two-step
Requires:       plymouth-scripts

%description
Minimal dark-mode boot splash spinner theme featuring Apex OS vector emblem and cyan loading indicators.

%prep
# Nothing to prep

%build
# Nothing to compile

%install
rm -rf %{buildroot}

mkdir -p %{buildroot}%{_datadir}/plymouth/themes/apex

# 1. Plymouth Theme Configuration File
cat > %{buildroot}%{_datadir}/plymouth/themes/apex/apex.plymouth << 'EOF'
[Plymouth Theme]
Name=Apex OS Dark Spinner
Description=Cybernetic dark-mode boot splash with glowing cyan spinner
ModuleName=two-step

[two-step]
ImageDir=/usr/share/plymouth/themes/apex
ScriptFile=/usr/share/plymouth/themes/apex/apex.script
BackgroundStartColor=0x07090e
BackgroundEndColor=0x0d121c
ProgressBarBackgroundColor=0x131b2a
ProgressBarForegroundColor=0x00b4d8
EOF
chmod 0644 %{buildroot}%{_datadir}/plymouth/themes/apex/apex.plymouth

# 2. Plymouth Script Engine Definition
cat > %{buildroot}%{_datadir}/plymouth/themes/apex/apex.script << 'EOF'
# Apex OS Plymouth Animation Script
Window.SetBackgroundTopColor(0.027, 0.035, 0.055);
Window.SetBackgroundBottomColor(0.051, 0.071, 0.110);

logo.image = Image("apex-mark.png");
logo.sprite = Sprite(logo.image);
logo.sprite.SetX(Window.GetWidth() / 2 - logo.image.GetWidth() / 2);
logo.sprite.SetY(Window.GetHeight() / 2 - logo.image.GetHeight() / 2 - 40);

status_text.sprite = Sprite();
status_text.sprite.SetPosition(Window.GetWidth() / 2 - 100, Window.GetHeight() / 2 + 60);

fun refresh_callback () {
    # Smooth rotation or spinner logic
}
Plymouth.SetRefreshFunction (refresh_callback);
EOF
chmod 0644 %{buildroot}%{_datadir}/plymouth/themes/apex/apex.script

# Copy logo PNG into theme directory if present
if [ -f "%{_sourcedir}/apex-branding-1.0/icons/apex-mark.svg" ]; then
    cp "%{_sourcedir}/apex-branding-1.0/icons/apex-logo.png" %{buildroot}%{_datadir}/plymouth/themes/apex/apex-mark.png 2>/dev/null || true
fi

%post
if [ -x %{_sbindir}/plymouth-set-default-theme ]; then
    %{_sbindir}/plymouth-set-default-theme apex || true
fi
if [ -x %{_sbindir}/dracut ]; then
    %{_sbindir}/dracut -f --regenerate-all || true
fi

%files
%dir %{_datadir}/plymouth/themes/apex
%{_datadir}/plymouth/themes/apex/apex.plymouth
%{_datadir}/plymouth/themes/apex/apex.script
%{_datadir}/plymouth/themes/apex/*.png

%changelog
* Mon Sep 28 2026 Apex OS Maintainers <maintainers@apex-os.org> - 44-1
- Initial release of apex-plymouth-theme
