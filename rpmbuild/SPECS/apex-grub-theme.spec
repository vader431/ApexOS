Name:           apex-grub-theme
Version:        44
Release:        1%{?dist}
Summary:        Custom GRUB2 Dark Bootloader Theme for Apex OS

License:        GPLv3+
URL:            https://github.com/apex-os
BuildArch:      noarch

Requires:       grub2-common

%description
GRUB2 dark-mode theme featuring cyan highlights, JetBrains Mono boot text, and Apex OS visual identity.

%prep
# Nothing to prep

%build
# Nothing to compile

%install
rm -rf %{buildroot}

mkdir -p %{buildroot}%{_datadir}/grub/themes/apex
mkdir -p %{buildroot}/boot/grub2/themes/apex

# 1. GRUB2 Theme Configuration File
cat > %{buildroot}%{_datadir}/grub/themes/apex/theme.txt << 'EOF'
# Apex OS GRUB2 Dark Theme Specification
title-text: "Apex OS Multi-Distribution Family"
title-font: "JetBrains Mono Bold 18"
title-color: "#00b4d8"
desktop-image: "background.png"
desktop-color: "#07090e"
terminal-font: "JetBrains Mono Regular 14"
terminal-box: "terminal_box.png"

# Boot Menu Component
+ boot_menu {
  left = 20%
  width = 60%
  top = 30%
  height = 50%
  item_font = "JetBrains Mono Regular 14"
  item_color = "#94a3b8"
  selected_item_color = "#ffffff"
  selected_item_font = "JetBrains Mono Bold 14"
  item_height = 36
  item_spacing = 8
  icon_width = 24
  icon_height = 24
}

# Progress Bar Component
+ progress_bar {
  id = "__timeout__"
  left = 20%
  width = 60%
  top = 85%
  height = 10
  text_color = "#00b4d8"
  bar_properties {
    bg_color = "#131b2a"
    fg_color = "#00b4d8"
    border_color = "#00b4d8"
  }
}
EOF
chmod 0644 %{buildroot}%{_datadir}/grub/themes/apex/theme.txt

# Duplicate to /boot/grub2/themes/apex for live ISO mounting
cp -r %{buildroot}%{_datadir}/grub/themes/apex/* %{buildroot}/boot/grub2/themes/apex/ 2>/dev/null || true

%post
if [ -f /etc/default/grub ]; then
    if grep -q "^GRUB_THEME=" /etc/default/grub; then
        sed -i 's|^GRUB_THEME=.*|GRUB_THEME="/usr/share/grub/themes/apex/theme.txt"|' /etc/default/grub
    else
        echo 'GRUB_THEME="/usr/share/grub/themes/apex/theme.txt"' >> /etc/default/grub
    fi
fi

%files
%dir %{_datadir}/grub/themes/apex
%{_datadir}/grub/themes/apex/*
%dir /boot/grub2/themes/apex
/boot/grub2/themes/apex/*

%changelog
* Mon Sep 28 2026 Apex OS Maintainers <maintainers@apex-os.org> - 44-1
- Initial release of apex-grub-theme
