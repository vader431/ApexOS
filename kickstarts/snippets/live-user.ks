# Apex OS Live - Live User Provisioning & Autologin Snippet
# Path: kickstarts/snippets/live-user.ks

# Create liveuser account with locked password and wheel group
user --name=liveuser --gecos="Apex Live User" --groups=wheel --homedir=/home/liveuser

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

echo "Live user setup completed."
%end
