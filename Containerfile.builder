# ==============================================================================
# Apex OS: Containerized ISO Build Appliance
# File: Containerfile.builder
# ==============================================================================
FROM registry.fedoraproject.org/fedora:44

LABEL maintainer="Apex OS Maintainers <maintainers@apex-os.org>" \
      description="Hermetic container appliance for building Apex OS Live and Server ISOs"

# Install build dependencies, packaging tools, filesystem utilities & pykickstart
RUN dnf install -y --setopt=install_weak_deps=False \
    lorax \
    lorax-lmc-novirt \
    createrepo_c \
    appstream-builder \
    rpm-sign \
    rpm-build \
    rpmlint \
    gnupg2 \
    mock \
    dosfstools \
    pykickstart \
    util-linux \
    e2fsprogs \
    btrfs-progs \
    xfsprogs \
    squashfs-tools \
    xorriso \
    isomd5sum \
    syslinux \
    grub2-tools \
    grub2-efi-x64 \
    grub2-pc \
    shim-x64 \
    tar \
    gzip \
    xz \
    zstd \
    findutils \
    which \
    sudo \
    procps-ng \
    iproute && \
    dnf clean all

# Enable keepcache for container internal DNF operations
RUN echo "keepcache=1" >> /etc/dnf/dnf.conf

# Setup working directory and persistent mount points
WORKDIR /workspace
VOLUME ["/workspace", "/dev", "/var/cache/apex-build", "/out"]

# Set default environment
ENV LANG=en_US.UTF-8 \
    LC_ALL=en_US.UTF-8 \
    APEX_CONTAINER_BUILD=1

CMD ["/bin/bash"]
