Name:           apex-installer-branding
Version:        44
Release:        1%{?dist}
Summary:        Anaconda Live Installer Customization and Storage Profiles for Apex OS

License:        GPLv3+
URL:            https://github.com/apex-os
BuildArch:      noarch

Requires:       glib2

%description
Apex OS Anaconda live installer customization bundle. Provides branded product configuration
profiles, automated Btrfs/LVM storage presets, live session desktop shortcuts, and GNOME/KDE
launcher pinning overrides.

%prep
# No source tarball needed for generated profile templates

%build
# Static asset and configuration packaging

%install
rm -rf %{buildroot}

mkdir -p %{buildroot}%{_sysconfdir}/anaconda/conf.d
mkdir -p %{buildroot}%{_sysconfdir}/anaconda/product.d
mkdir -p %{buildroot}%{_sysconfdir}/sysconfig
mkdir -p %{buildroot}%{_datadir}/applications
mkdir -p %{buildroot}%{_datadir}/glib-2.0/schemas

# 1. Modular Product Profile
cat > %{buildroot}%{_sysconfdir}/anaconda/product.d/apex.conf << 'EOF'
[Product]
product_name = Apex Edge Workstation
version = 44
bugurl = https://github.com/apex-os/issues
is_final = True
EOF
chmod 0644 %{buildroot}%{_sysconfdir}/anaconda/product.d/apex.conf

# 2. Modular Configuration Drop-in with Storage Presets
cat > %{buildroot}%{_sysconfdir}/anaconda/conf.d/10-apex.conf << 'EOF'
[Product]
product_name = Apex Edge Workstation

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
chmod 0644 %{buildroot}%{_sysconfdir}/anaconda/conf.d/10-apex.conf

# 3. Suppress Redundant Spokes in Live Session
cat > %{buildroot}%{_sysconfdir}/sysconfig/anaconda << 'EOF'
[NetworkSpoke]
visited=1

[PasswordSpoke]
visited=1

[UserSpoke]
visited=1
EOF
chmod 0644 %{buildroot}%{_sysconfdir}/sysconfig/anaconda

# 4. Live Installer Desktop Shortcut
cat > %{buildroot}%{_datadir}/applications/liveinst.desktop << 'EOF'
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
chmod 0644 %{buildroot}%{_datadir}/applications/liveinst.desktop

# 5. GNOME Shell Favorite Apps Override
cat > %{buildroot}%{_datadir}/glib-2.0/schemas/50_org.gnome.shell.liveinst.apex.gschema.override << 'EOF'
[org.gnome.shell]
favorite-apps=['firefox.desktop', 'org.gnome.Nautilus.desktop', 'ptyxis.desktop', 'gnome-terminal.desktop', 'liveinst.desktop']
EOF
chmod 0644 %{buildroot}%{_datadir}/glib-2.0/schemas/50_org.gnome.shell.liveinst.apex.gschema.override

%post
if [ -x %{_bindir}/glib-compile-schemas ]; then
    %{_bindir}/glib-compile-schemas %{_datadir}/glib-2.0/schemas/ &> /dev/null || :
fi

%postun
if [ -x %{_bindir}/glib-compile-schemas ]; then
    %{_bindir}/glib-compile-schemas %{_datadir}/glib-2.0/schemas/ &> /dev/null || :
fi

%files
%dir %{_sysconfdir}/anaconda/conf.d
%dir %{_sysconfdir}/anaconda/product.d
%config(noreplace) %{_sysconfdir}/anaconda/conf.d/10-apex.conf
%config(noreplace) %{_sysconfdir}/anaconda/product.d/apex.conf
%config(noreplace) %{_sysconfdir}/sysconfig/anaconda
%{_datadir}/applications/liveinst.desktop
%{_datadir}/glib-2.0/schemas/50_org.gnome.shell.liveinst.apex.gschema.override

%changelog
* Mon Sep 28 2026 Apex OS Maintainers <maintainers@apex-os.org> - 44-1
- Initial release of apex-installer-branding with Btrfs presets and live installer shortcuts
