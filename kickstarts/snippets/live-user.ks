# Apex OS Live - Live User Provisioning & Autologin Snippet
# Path: kickstarts/snippets/live-user.ks

# Root & Live User Provisioning
rootpw --lock
user --name=liveuser --gecos="Apex Live User" --groups=wheel --homedir=/home/liveuser --password=$6$ApexLiveUserSalt$3q8w9e0r1t2y3u4i5o6p7a8s9d0f1g2h3j4k5l6z7x8c9v0b1n2m3 --iscrypted

%packages
sudo
polkit
%end

%post --erroronfail
echo "=== Configuring Apex Live User Privileges & Autologin ==="

# 1. Passwordless Sudo for liveuser
mkdir -p /etc/sudoers.d
cat > /etc/sudoers.d/liveuser << 'EOF'
liveuser ALL=(ALL) NOPASSWD: ALL
EOF
chmod 440 /etc/sudoers.d/liveuser

# 2. Polkit Rule: Passwordless Administrative Actions for liveuser
mkdir -p /etc/polkit-1/rules.d
cat > /etc/polkit-1/rules.d/49-apex-liveuser.rules << 'EOF'
/* Apex OS Live User Administration Privileges */
polkit.addRule(function(action, subject) {
    if (subject.isInGroup("wheel") || subject.user === "liveuser") {
        return polkit.Result.YES;
    }
});
EOF
chmod 644 /etc/polkit-1/rules.d/49-apex-liveuser.rules

# 3. GDM Autologin Configuration (for GNOME)
if [ -d /etc/gdm ]; then
    cat > /etc/gdm/custom.conf << 'EOF'
[daemon]
AutomaticLoginEnable=True
AutomaticLogin=liveuser
WaylandEnable=true
EOF
fi

# 4. SDDM Autologin Configuration (for KDE)
mkdir -p /etc/sddm.conf.d
cat > /etc/sddm.conf.d/10-autologin.conf << 'EOF'
[Autologin]
User=liveuser
Session=plasmawayland
EOF

# 5. LightDM Autologin Configuration (for XFCE)
mkdir -p /etc/lightdm/lightdm.conf.d
cat > /etc/lightdm/lightdm.conf.d/10-autologin.conf << 'EOF'
[Seat:*]
autologin-user=liveuser
autologin-user-timeout=0
EOF

# 6. Default User Avatar & AccountsService Profile Picture
mkdir -p /var/lib/AccountsService/icons
mkdir -p /var/lib/AccountsService/users
if [ -f /usr/share/pixmaps/faces/default.png ]; then
    cp -p /usr/share/pixmaps/faces/default.png /var/lib/AccountsService/icons/liveuser
    chmod 644 /var/lib/AccountsService/icons/liveuser
fi

cat > /var/lib/AccountsService/users/liveuser << 'EOF'
[User]
Icon=/var/lib/AccountsService/icons/liveuser
Session=gnome
XSession=gnome
SystemAccount=false
EOF
chmod 644 /var/lib/AccountsService/users/liveuser

# Pre-populate ~/.face in live user home and skeleton
mkdir -p /home/liveuser
if [ -f /usr/share/pixmaps/faces/default.png ]; then
    cp -p /usr/share/pixmaps/faces/default.png /home/liveuser/.face
    cp -p /usr/share/pixmaps/faces/default.png /home/liveuser/.face.icon
    chown -R liveuser:liveuser /home/liveuser/.face* 2>/dev/null || true
fi

echo "Live user setup completed."
%end
