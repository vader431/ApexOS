Name:           apex-desktop-branding
Version:        44
Release:        1%{?dist}
Summary:        Desktop Wallpapers, Themes, and GSettings Overrides for Apex OS

License:        CC-BY-SA-4.0 and GPLv3+
URL:            https://github.com/apex-os
Source0:        apex-branding-1.0.tar.gz
BuildArch:      noarch

Requires:       glib2
Requires:       gsettings-desktop-schemas

%description
Apex OS desktop customizations, including light and dark wallpaper bundles,
GNOME background slideshow properties, terminal color profiles, and GSettings overrides.

%prep
# Template-driven assets packaging

%build
# No compilation required

%install
rm -rf %{buildroot}

mkdir -p %{buildroot}%{_datadir}/backgrounds/apex
mkdir -p %{buildroot}%{_datadir}/gnome-background-properties
mkdir -p %{buildroot}%{_datadir}/glib-2.0/schemas
mkdir -p %{buildroot}%{_datadir}/pixmaps/faces
mkdir -p %{buildroot}%{_sysconfdir}/skel

# Copy Wallpapers
if [ -d "%{_sourcedir}/apex-branding-1.0/wallpapers" ]; then
    install -p -m 0644 %{_sourcedir}/apex-branding-1.0/wallpapers/*.png %{buildroot}%{_datadir}/backgrounds/apex/
fi

# Copy User Profile Faces
if [ -d "%{_sourcedir}/apex-branding-1.0/faces" ]; then
    install -p -m 0644 %{_sourcedir}/apex-branding-1.0/faces/*.png %{buildroot}%{_datadir}/pixmaps/faces/
    install -p -m 0644 %{_sourcedir}/apex-branding-1.0/faces/*.svg %{buildroot}%{_datadir}/pixmaps/faces/
    install -p -m 0644 %{_sourcedir}/apex-branding-1.0/faces/default.png %{buildroot}%{_sysconfdir}/skel/.face
    install -p -m 0644 %{_sourcedir}/apex-branding-1.0/faces/default.png %{buildroot}%{_sysconfdir}/skel/.face.icon
fi

# 1. Backgrounds XML Catalog
cat > %{buildroot}%{_datadir}/gnome-background-properties/apex-wallpapers.xml << 'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE wallpapers SYSTEM "gnome-wp-list.dtd">
<wallpapers>
  <wallpaper deleted="false">
    <name>Apex Modern Dark</name>
    <filename>/usr/share/backgrounds/apex/apex-default-dark.png</filename>
    <filename-dark>/usr/share/backgrounds/apex/apex-default-dark.png</filename-dark>
    <options>zoom</options>
    <shade_type>solid</shade_type>
    <pcolor>#1a1b26</pcolor>
    <scolor>#1a1b26</scolor>
  </wallpaper>
  <wallpaper deleted="false">
    <name>Apex Modern Light</name>
    <filename>/usr/share/backgrounds/apex/apex-default-light.png</filename>
    <filename-dark>/usr/share/backgrounds/apex/apex-default-dark.png</filename-dark>
    <options>zoom</options>
    <shade_type>solid</shade_type>
    <pcolor>#f0f2f5</pcolor>
    <scolor>#f0f2f5</scolor>
  </wallpaper>
</wallpapers>
EOF
chmod 0644 %{buildroot}%{_datadir}/gnome-background-properties/apex-wallpapers.xml

# 2. GSettings Overrides
cat > %{buildroot}%{_datadir}/glib-2.0/schemas/10_org.gnome.desktop.background.apex.gschema.override << 'EOF'
[org.gnome.desktop.background]
picture-uri='file:///usr/share/backgrounds/apex/apex-default-light.png'
picture-uri-dark='file:///usr/share/backgrounds/apex/apex-default-dark.png'
picture-options='zoom'
primary-color='#1a1b26'
secondary-color='#1a1b26'

[org.gnome.desktop.screensaver]
picture-uri='file:///usr/share/backgrounds/apex/apex-default-dark.png'
picture-options='zoom'
EOF
chmod 0644 %{buildroot}%{_datadir}/glib-2.0/schemas/10_org.gnome.desktop.background.apex.gschema.override

cat > %{buildroot}%{_datadir}/glib-2.0/schemas/10_org.gnome.desktop.interface.apex.gschema.override << 'EOF'
[org.gnome.desktop.interface]
color-scheme='prefer-dark'
enable-animations=true
font-antialiasing='rgba'
font-hinting='slight'
EOF
chmod 0644 %{buildroot}%{_datadir}/glib-2.0/schemas/10_org.gnome.desktop.interface.apex.gschema.override

%post
if [ -x %{_bindir}/glib-compile-schemas ]; then
    %{_bindir}/glib-compile-schemas %{_datadir}/glib-2.0/schemas/ &> /dev/null || :
fi

%postun
if [ -x %{_bindir}/glib-compile-schemas ]; then
    %{_bindir}/glib-compile-schemas %{_datadir}/glib-2.0/schemas/ &> /dev/null || :
fi

%files
%dir %{_datadir}/backgrounds/apex
%{_datadir}/backgrounds/apex/*.png
%{_datadir}/pixmaps/faces/
%{_sysconfdir}/skel/.face
%{_sysconfdir}/skel/.face.icon
%{_datadir}/gnome-background-properties/apex-wallpapers.xml
%{_datadir}/glib-2.0/schemas/10_org.gnome.desktop.background.apex.gschema.override
%{_datadir}/glib-2.0/schemas/10_org.gnome.desktop.interface.apex.gschema.override

%changelog
* Mon Sep 28 2026 Apex OS Maintainers <maintainers@apex-os.org> - 44-1
- Initial release of apex-desktop-branding with dual light/dark wallpaper support
