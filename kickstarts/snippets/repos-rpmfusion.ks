# Apex OS - RPM Fusion Free & Nonfree Repositories Snippet
# Product: Apex Edge (Fedora Baseline)
# Path: kickstarts/snippets/repos-rpmfusion.ks

# RPM Fusion Free & Updates Repositories
repo --name=rpmfusion-free --metalink=https://mirrors.rpmfusion.org/metalink?repo=free-fedora-$releasever&arch=$basearch --gpgkey=file:///etc/pki/rpm-gpg/RPM-GPG-KEY-rpmfusion-free-fedora-$releasever
repo --name=rpmfusion-free-updates --metalink=https://mirrors.rpmfusion.org/metalink?repo=free-fedora-updates-released-$releasever&arch=$basearch --gpgkey=file:///etc/pki/rpm-gpg/RPM-GPG-KEY-rpmfusion-free-fedora-$releasever

# RPM Fusion Nonfree & Updates Repositories
repo --name=rpmfusion-nonfree --metalink=https://mirrors.rpmfusion.org/metalink?repo=nonfree-fedora-$releasever&arch=$basearch --gpgkey=file:///etc/pki/rpm-gpg/RPM-GPG-KEY-rpmfusion-nonfree-fedora-$releasever
repo --name=rpmfusion-nonfree-updates --metalink=https://mirrors.rpmfusion.org/metalink?repo=nonfree-fedora-updates-released-$releasever&arch=$basearch --gpgkey=file:///etc/pki/rpm-gpg/RPM-GPG-KEY-rpmfusion-nonfree-fedora-$releasever

%packages
rpmfusion-free-release
rpmfusion-nonfree-release
%end

%post --erroronfail
echo "=== Configuring RPM Fusion Repositories & GPG Keys ==="
if [ -d /etc/pki/rpm-gpg ]; then
    rpm --import /etc/pki/rpm-gpg/RPM-GPG-KEY-rpmfusion-free-fedora-* 2>/dev/null || true
    rpm --import /etc/pki/rpm-gpg/RPM-GPG-KEY-rpmfusion-nonfree-fedora-* 2>/dev/null || true
fi

# Enable repository files in DNF configuration
if command -v dnf >/dev/null 2>&1; then
    dnf config-manager setopt rpmfusion-free.enabled=1 2>/dev/null || true
    dnf config-manager setopt rpmfusion-nonfree.enabled=1 2>/dev/null || true
fi
%end
