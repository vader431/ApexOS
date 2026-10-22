# Apex OS - System Minimization & Footprint Optimization Snippet
# Path: kickstarts/snippets/cleanup-minimization.ks

%packages
# Exclude bulky non-essential firmware (preserving essential Intel, Realtek, AMD/Linux firmware)
-*-firmware
linux-firmware
iwl*-firmware
realtek-firmware

# Exclude documentation and manual pages translations
-man-pages-*
-man-db
-info

# Exclude legacy fonts replaced by modern Variable font stack
-cjkuni-*-fonts
-vlgothic-*-fonts
-lohit-*-fonts
-sil-padauk-fonts

# Exclude speech/braille accessibility if not specifically required
-espeak-ng
-brltty
%end

%post
echo "=== Running Apex OS Footprint Minimization ==="

# Clean package manager cache to reduce image size
if [ -x /usr/bin/dnf5 ]; then
    dnf5 clean all || true
elif [ -x /usr/bin/dnf ]; then
    dnf clean all || true
fi

# Clean temporary directories and truncate build logs
rm -rf /var/cache/dnf/* /var/cache/yum/*
rm -rf /var/tmp/* /tmp/*
find /var/log -type f -name "*.log" -exec truncate -s 0 {} \; 2>/dev/null || true

echo "Minimization tasks completed."
%end
