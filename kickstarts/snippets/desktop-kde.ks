# Apex OS - KDE Plasma 6 Desktop Environment Snippet
# Target: Apex Edge KDE (Fedora 44)
# Path: kickstarts/snippets/desktop-kde.ks

%packages
# KDE Desktop Environment & Applications
@kde-desktop-environment
@kde-apps
@kde-media

# Modern Wayland Plasma 6 Tools
spectacle
dolphin
kate
konsole
plasma-nm
plasma-pa
plasma-workspace-wayland
sddm-kcm
sddm-wayland-plasma
%end

%post --erroronfail
echo "=== Configuring KDE Plasma 6 Desktop Defaults ==="

# Global XDG Plasma defaults permissions
mkdir -p /etc/xdg
if [ -f /etc/xdg/kcm-about-distrorc ]; then
    chmod 644 /etc/xdg/kcm-about-distrorc
fi

# Set default graphical target
systemctl set-default graphical.target

echo "KDE Plasma 6 setup complete."
%end
