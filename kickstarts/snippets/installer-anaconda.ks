# Apex OS Live - Anaconda Installer Customization & Storage Presets Snippet
# Target: All Live Desktop Spins (Workstation/GNOME, KDE Plasma, XFCE)
# Path: kickstarts/snippets/installer-anaconda.ks

%packages
# Core Anaconda Installer and Live Engine Dependencies
anaconda
anaconda-live
anaconda-install-env-deps
anaconda-gui
%end

%post --erroronfail
echo "=== Configuring Apex OS Anaconda Installer & Storage Presets ==="

# 1. Determine Distribution Identity
DISTRO_ID="fedora"
DISTRO_VER="44"

if [ -f /etc/os-release ]; then
    . /etc/os-release
    DISTRO_ID="${ID:-fedora}"
    DISTRO_VER="${VERSION_ID:-44}"
fi

case "${DISTRO_ID}" in
    fedora|apex-edge)
        PRODUCT_NAME="Apex Edge Workstation"
        BUG_URL="https://github.com/apex-os/issues"
        DEFAULT_SCHEME="BTRFS"
        DEFAULT_FS="btrfs"
        IS_BTRFS=1
        ;;
    rocky|apex-iron)
        PRODUCT_NAME="Apex Iron Workstation"
        BUG_URL="https://github.com/apex-os/issues"
        DEFAULT_SCHEME="LVM"
        DEFAULT_FS="xfs"
        IS_BTRFS=0
        ;;
    almalinux|alma|apex-core)
        PRODUCT_NAME="Apex Core Workstation"
        BUG_URL="https://github.com/apex-os/issues"
        DEFAULT_SCHEME="LVM"
        DEFAULT_FS="xfs"
        IS_BTRFS=0
        ;;
    *)
        PRODUCT_NAME="Apex OS Workstation"
        BUG_URL="https://github.com/apex-os/issues"
        DEFAULT_SCHEME="BTRFS"
        DEFAULT_FS="btrfs"
        IS_BTRFS=1
        ;;
esac

echo "Target Product: ${PRODUCT_NAME} ${DISTRO_VER} (Storage: ${DEFAULT_SCHEME}/${DEFAULT_FS})"

# 2. Inject Anaconda .buildstamp File
cat > /.buildstamp << EOF
[Main]
Product=${PRODUCT_NAME}
Version=${DISTRO_VER}
BugURL=${BUG_URL}
IsFinal=True
EOF
chmod 644 /.buildstamp

# 3. Inject Modular Product Profile (/etc/anaconda/product.d/apex.conf)
mkdir -p /etc/anaconda/product.d
cat > /etc/anaconda/product.d/apex.conf << EOF
# Apex OS Anaconda Product Configuration
[Product]
product_name = ${PRODUCT_NAME}
version = ${DISTRO_VER}
bugurl = ${BUG_URL}
is_final = True
EOF
chmod 644 /etc/anaconda/product.d/apex.conf

# 4. Inject Anaconda Modular Configuration Drop-in (/etc/anaconda/conf.d/10-apex.conf)
mkdir -p /etc/anaconda/conf.d
if [ "${IS_BTRFS}" -eq 1 ]; then
cat > /etc/anaconda/conf.d/10-apex.conf << EOF
# Apex Edge Storage & Partitioning Configuration (Fedora 44 Baseline)
[Product]
product_name = ${PRODUCT_NAME}

[Storage]
default_scheme = BTRFS
default_filesystem = btrfs
btrfs_subvolumes = root:/,home:/home
default_partitioning =
    /boot      (min 1024 MiB, max 1024 MiB, fstype ext4)
    /boot/efi  (min 600 MiB, max 600 MiB, fstype efi)
    /          (btrfs, subvolume @, mountpoint /)
    /home      (btrfs, subvolume @home, mountpoint /home)

[User Interface]
hidden_spokes =
EOF
else
cat > /etc/anaconda/conf.d/10-apex.conf << EOF
# Apex Iron / Core Storage & Partitioning Configuration (EL9 Baseline)
[Product]
product_name = ${PRODUCT_NAME}

[Storage]
default_scheme = LVM
default_filesystem = xfs
default_partitioning =
    /boot      (min 1024 MiB, max 1024 MiB, fstype xfs)
    /boot/efi  (min 600 MiB, max 600 MiB, fstype efi)
    /          (min 10 GiB, grow, fstype xfs)

[User Interface]
hidden_spokes =
EOF
fi
chmod 644 /etc/anaconda/conf.d/10-apex.conf

# 5. Suppress Redundant Spokes During Live Installation
mkdir -p /etc/sysconfig
cat > /etc/sysconfig/anaconda << 'EOF'
[NetworkSpoke]
visited=1

[PasswordSpoke]
visited=1

[UserSpoke]
visited=1
EOF
chmod 644 /etc/sysconfig/anaconda

# 6. Customize Live Desktop Installer Shortcut (liveinst.desktop)
mkdir -p /usr/share/applications
cat > /usr/share/applications/liveinst.desktop << 'EOF'
[Desktop Entry]
Name=Install Apex OS
GenericName=Live System Installer
Comment=Install Apex OS permanently to your computer's hard drive or SSD
Exec=liveinst
Icon=system-software-install
Terminal=false
Type=Application
Categories=System;Utility;GTK;
StartupNotify=true
NoDisplay=false
X-Desktop-File-Install-Version=0.26
Keywords=install;installer;harddrive;setup;system;
EOF
chmod 644 /usr/share/applications/liveinst.desktop

# Ensure compatibility symlink for environments expecting anaconda.desktop
ln -sf liveinst.desktop /usr/share/applications/anaconda.desktop

# 7. Pin Installer to GNOME Shell Dash
mkdir -p /usr/share/glib-2.0/schemas
cat > /usr/share/glib-2.0/schemas/50_org.gnome.shell.liveinst.apex.gschema.override << 'EOF'
[org.gnome.shell]
favorite-apps=['firefox.desktop', 'org.gnome.Nautilus.desktop', 'ptyxis.desktop', 'gnome-terminal.desktop', 'liveinst.desktop']
EOF
chmod 644 /usr/share/glib-2.0/schemas/50_org.gnome.shell.liveinst.apex.gschema.override

if [ -x /usr/bin/glib-compile-schemas ]; then
    glib-compile-schemas /usr/share/glib-2.0/schemas/ || true
fi

# 8. Deploy Desktop Shortcut for Live User (GNOME, KDE Plasma, XFCE)
mkdir -p /home/liveuser/Desktop
cp -a /usr/share/applications/liveinst.desktop /home/liveuser/Desktop/
chmod 755 /home/liveuser/Desktop/liveinst.desktop
chown -R 1000:1000 /home/liveuser/Desktop 2>/dev/null || true

# Trust desktop file if gio command is available
if command -v gio >/dev/null 2>&1; then
    gio set /home/liveuser/Desktop/liveinst.desktop "metadata::trusted" yes 2>/dev/null || true
fi

# 9. Configure KDE Plasma Favorites
if [ -d /etc/xdg ]; then
    mkdir -p /etc/xdg
    cat >> /etc/xdg/kdeglobals << 'EOF'

[General]
FavoriteURLs=/usr/share/applications/firefox.desktop,/usr/share/applications/org.kde.dolphin.desktop,/usr/share/applications/org.kde.konsole.desktop,/usr/share/applications/liveinst.desktop
EOF
fi

echo "Anaconda live installer customized successfully."
%end
