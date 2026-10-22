# Apex OS - GNOME Desktop Environment Snippet
# Target: Apex Edge Workstation (Fedora 44) & Apex Iron/Core Workstation (EL9)
# Path: kickstarts/snippets/desktop-gnome.ks

%packages
# Core Workstation & GNOME Environment
@workstation-product-environment
@gnome-desktop
@base-x

# GNOME Applications & Terminal Tools
gnome-terminal
gnome-tweaks
nautilus
ptyxis
xdg-user-dirs-gtk

# Exclude initial welcome tour in customized spins
-gnome-tour
%end

%post --erroronfail
echo "=== Configuring GNOME Desktop & GSettings Schemas ==="

# Compile GSettings schemas in /usr/share/glib-2.0/schemas
if [ -x /usr/bin/glib-compile-schemas ]; then
    glib-compile-schemas /usr/share/glib-2.0/schemas/ || true
fi

# Ensure default graphical target is enabled
systemctl set-default graphical.target

echo "GNOME desktop setup complete."
%end
