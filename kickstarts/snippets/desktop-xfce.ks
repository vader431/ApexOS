# Apex OS - XFCE Desktop Environment Snippet
# Target: Apex Edge, Apex Iron & Apex Core XFCE Spins
# Path: kickstarts/snippets/desktop-xfce.ks

%packages
# XFCE Desktop Environment & Essential Utilities
@xfce-desktop-environment
@xfce-apps
@xfce-media

# Display Manager & Core Tools
lightdm
lightdm-gtk-greeter
lightdm-gtk-greeter-settings
xfce4-terminal
xfce4-screenshooter
thunar
thunar-archive-plugin
%end

%post --erroronfail
echo "=== Configuring XFCE Desktop Defaults ==="

# Set default graphical target
systemctl set-default graphical.target

echo "XFCE setup complete."
%end
