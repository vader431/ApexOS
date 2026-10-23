# Apex OS - GRUB2 & Plymouth Bootloader Branding Snippet
# Path: kickstarts/snippets/bootloader-branding.ks

%packages
plymouth
plymouth-plugin-two-step
grub2-tools
grub2-common
%end

%post --erroronfail
echo "=== Applying Apex OS Bootloader & Plymouth Branding ==="

# 1. Configure Plymouth Boot Theme
if [ -x /usr/sbin/plymouth-set-default-theme ]; then
    echo "Setting default Plymouth theme to apex..."
    /usr/sbin/plymouth-set-default-theme apex || true
fi

# 2. Configure GRUB2 Theme in /etc/default/grub
if [ -f /etc/default/grub ]; then
    echo "Configuring GRUB2 dark theme in /etc/default/grub..."
    if grep -q "^GRUB_THEME=" /etc/default/grub; then
        sed -i 's|^GRUB_THEME=.*|GRUB_THEME="/usr/share/grub/themes/apex/theme.txt"|' /etc/default/grub
    else
        echo 'GRUB_THEME="/usr/share/grub/themes/apex/theme.txt"' >> /etc/default/grub
    fi

    # Enforce dark terminal colors and timeout
    if ! grep -q "^GRUB_COLOR_NORMAL=" /etc/default/grub; then
        echo 'GRUB_COLOR_NORMAL="light-gray/black"' >> /etc/default/grub
        echo 'GRUB_COLOR_HIGHLIGHT="cyan/black"' >> /etc/default/grub
    fi
fi

# 3. Regenerate dracut initramfs with theme assets
if [ -x /usr/sbin/dracut ]; then
    echo "Regenerating dracut initramfs with Plymouth boot theme..."
    /usr/sbin/dracut -f --regenerate-all || true
fi

echo "Bootloader and Plymouth branding setup completed."
%end
