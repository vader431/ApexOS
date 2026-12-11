# Project TODO List: Custom Fedora Spins & Enterprise Linux

Task list and technical roadmap for custom Fedora (F43/F44) and Enterprise Linux (Rocky 9 / AlmaLinux 9) Live ISO Spins.

---

## 🚀 High Priority & Security

- [x] **Cross-Platform Git Attributes**
  - Add a `.gitattributes` file enforcing `* text eol=lf` to prevent Windows CRLF conversions from corrupting Linux shell scripts, kickstarts, and spec files.
- [x] **Credential Hardening Across All Kickstarts**
  - Enforce encrypted SHA-512 / yescrypt password hashes (`--iscrypted`) in all new kickstart files.
  - Zero out or lock root passwords (`rootpw --lock`) by default where liveuser/custom user with `wheel` sudo access is provisioned.
- [x] **Audit & Clean Up Legacy Kickstarts**
  - Removed obsolete and divergent `flat-*.ks` files from root.
  - Safely relocated legacy `f31-*.ks` profiles to [`archive/f31-legacy/`](./archive/f31-legacy/) to preserve theme, font, and application recipes for reference.

---

## 🛠️ Modern Kickstarts from Scratch (`kickstarts/`)

- [x] **Kickstart Modular Architecture & Shared Snippets**
  - [x] Create `kickstarts/snippets/live-base.ks`: Standard live system initialization service (`apex-livesys`), hostname setup, and volatile journald optimization.
  - [x] Create `kickstarts/snippets/live-user.ks`: Live user provisioning, passwordless sudo, and Polkit administration rules (`49-apex-liveuser.rules`).
  - [x] Create `kickstarts/snippets/storage-live.ks`: Ephemeral squashfs storage layout for `livemedia-creator`.
  - [x] Create `kickstarts/snippets/storage-btrfs.ks`: Modular Fedora Btrfs subvolumes layout (`@`, `@home`, `@var`, `@snapshots`).
  - [x] Create `kickstarts/snippets/storage-lvm.ks`: Modular EL9 LVM on XFS storage layout with thin provisioning support.
  - [x] Create `kickstarts/snippets/zram-swap.ks`: Dynamic ZRAM swap memory optimization (100% RAM allocation with zstd).
  - [x] Create `kickstarts/snippets/cleanup-minimization.ks`: Explicit removal of redundant fonts, documentation packages, and unused hardware drivers.
  - [x] Create `kickstarts/snippets/multimedia-codecs.ks`: Comprehensive modern audio/video codec stack (PipeWire, FFmpeg, GStreamer, VA-API).
  - [x] Create `kickstarts/snippets/repos-rpmfusion.ks`: Modular RPM Fusion Free & Nonfree repo definitions.
  - [x] Create `kickstarts/snippets/repos-developer.ks` & `developer-tools.ks`: VS Code, Chrome, PowerShell, and modern CLI tools.
  - [x] Create `kickstarts/snippets/desktop-gnome.ks`: GNOME 48/50 environment, GDM autologin hook, and GSettings schema compilation.
  - [x] Create `kickstarts/snippets/desktop-kde.ks`: KDE Plasma 6 environment, SDDM Wayland autologin, and BreezeDark styling.
  - [x] Create `kickstarts/snippets/desktop-xfce.ks`: XFCE desktop environment, LightDM autologin, and terminal settings.
  - [x] Create `kickstarts/snippets/repos-cuda.ks`: NVIDIA official CUDA network repository definitions.
  - [x] Create `kickstarts/snippets/ai-base-packages.ks`: Python dev headers, C/C++ compilation toolchain (`gcc-c++`, `cmake`, `ninja`), FFmpeg, and OpenGL/Vulkan runtime libraries.
  - [x] Create `kickstarts/snippets/ai-comfyui-native.ks`: Native systemd ComfyUI service (`comfyui.service`), virtualenv bootstrapper with GPU autodetection (CUDA/ROCm/CPU), firewalld service, and desktop launcher.
  - [x] Create `kickstarts/snippets/ai-comfyui-container.ks`: Headless containerized ComfyUI using Podman 5 Quadlets with CDI GPU passthrough.
  - [x] Create `kickstarts/snippets/ai-comfyui-models-cache.ks`: Standard `/var/lib/comfyui/models/` tree, shared wheel permissions, and `apex-fetch-model` CLI downloader utility.
- [x] **Apex Edge AI Workstation (ComfyUI Edition)**
  - [x] `kickstarts/apex-edge-44-ai-workstation.ks`: Full turnkey live workstation profile combining GNOME desktop, PipeWire multimedia, NVIDIA CUDA, and native ComfyUI stack.
- [x] **Fedora 44 Custom Spins (Modernized Baseline)**
  - [x] **`kickstarts/apex-edge-44-workstation.ks`** (GNOME 48/50):
    - [x] DNF 5 repo directives with `--metalink`.
    - [x] PipeWire + WirePlumber modern audio stack.
    - [x] GNOME Light & Dark wallpaper GSettings schema overrides.
    - [x] Developer productivity suite (VS Code, Chrome, PowerShell, Git tools).
  - [x] **`kickstarts/apex-edge-44-kde.ks`** (KDE Plasma 6):
    - [x] Plasma 6 Wayland session default with SDDM.
    - [x] Modern KDE Plasma 6 config layout (`kdeglobals`, `kcm-about-distrorc`).
    - [x] Wayland-native screen capture and display management packages.
  - [x] **`kickstarts/apex-edge-44-xfce.ks`** (XFCE 4.18/4.20):
    - [x] LightDM display manager with greeter configuration.
    - [x] Automated Xfconf channel deployment via `%post`.
- [x] **Kickstart Validation Automation**
  - [x] Add pre-build automated linting via `ksvalidator -v F44 kickstarts/apex-*.ks` and integrated CI workflow `.github/workflows/kickstart-lint.yml`.

---

## ⚡ Multi-Distribution Family Expansion (Non-RPM Baselines)

- [x] **Apex Velocity (Arch Linux Rolling Baseline)**
  - [x] Created `archiso/apex-velocity/profiledef.sh` with custom ISO naming (`APEX_VELOCITY`), compression options (`zstd`), and permission map.
  - [x] Created `archiso/apex-velocity/packages.x86_64` (Linux kernel, GNOME 48, PipeWire, Calamares, GPU drivers, ZRAM, AI runtime).
  - [x] Created `archiso/apex-velocity/pacman.conf` with Core, Extra, and Multilib repositories.
  - [x] Created `archiso/apex-velocity/airootfs/` overlays:
    - [x] Console issue banner (`/etc/issue`, `/etc/issue.net`) and interactive MOTD (`/etc/profile.d/apex-motd.sh`).
    - [x] Live session sudoers (`liveuser`) and Polkit rules (`49-apex-liveuser.rules`).
    - [x] ZRAM memory optimization (`/etc/systemd/zram-generator.conf.d/10-apex-zram.conf`).
    - [x] GNOME 48 dark mode GSettings schema override.
  - [x] Created `scripts/build-arch-iso.sh` automated runner using `mkarchiso`.

- [x] **Apex Horizon (Debian 13 Trixie Baseline)**
  - [x] Created `livebuild/apex-horizon/auto/config` with Debian Trixie (testing/13), non-free firmware, and hybrid ISO configuration.
  - [x] Created `livebuild/apex-horizon/config/package-lists/apex-horizon.list.chroot` (GNOME desktop, PipeWire, Calamares, firmware).
  - [x] Created `livebuild/apex-horizon/config/includes.chroot/` overlays:
    - [x] Console issue banner and interactive MOTD script.
    - [x] Live session sudoers and Polkit elevation rules.
    - [x] GDM3 autologin daemon configuration.
    - [x] GNOME dark theme GSettings schema overrides.
    - [x] Chroot hook `0100-compile-schemas.hook.chroot` for schema compilation.
  - [x] Created `scripts/build-debian-iso.sh` automated runner using `live-build`.

- [x] **Apex Pulse (Ubuntu LTS Baseline)**
  - [x] Created `livebuild/apex-pulse/auto/config` with Ubuntu LTS (Noble 24.04 / Resolute 26.04), Casper live boot, and hybrid ISO configuration.
  - [x] Created `livebuild/apex-pulse/config/package-lists/apex-pulse.list.chroot` (HWE kernel, GNOME desktop, PipeWire, Calamares, Flatpak).
  - [x] Created `livebuild/apex-pulse/config/archives/` for Mozilla official APT repository and pinning preferences for native `.deb` Firefox.
  - [x] Created `livebuild/apex-pulse/config/includes.chroot/` overlays:
    - [x] Console issue banner (`/etc/issue`, `/etc/issue.net`) and interactive shell MOTD.
    - [x] Live session sudoers and Polkit administrative rules.
    - [x] GDM3 autologin daemon configuration.
    - [x] GNOME dark theme GSettings schema overrides (`10_apex_pulse.gschema.override`).
    - [x] ZRAM swap memory configuration (`10-apex-zram.conf`).
  - [x] Created `livebuild/apex-pulse/config/hooks/live/` for GSettings schema compilation and Flathub repository enablement.
  - [x] Created `scripts/build-ubuntu-iso.sh` automated runner supporting `--desktop [gnome|kde]`.

- [x] **Apex Pulse KDE (Ubuntu LTS Baseline with KDE Plasma 6/Wayland)**
  - [x] Created `livebuild/apex-pulse-kde/auto/config` with Ubuntu LTS and `APEX_PULSE_KDE` volume ID.
  - [x] Created `livebuild/apex-pulse-kde/config/package-lists/apex-pulse-kde.list.chroot` (KDE Plasma, Dolphin, Konsole, Kate, Spectacle, PipeWire, Discover Flatpak).
  - [x] Created `livebuild/apex-pulse-kde/config/archives/` for Mozilla native `.deb` Firefox APT repository.
  - [x] Created `livebuild/apex-pulse-kde/config/includes.chroot/` overlays:
    - [x] Console issue banner and interactive shell MOTD highlighting KDE Plasma.
    - [x] SDDM autologin configuration (`/etc/sddm.conf.d/10-autologin.conf`) for `liveuser` on Wayland.
    - [x] Global BreezeDark theming defaults (`/etc/xdg/kdeglobals`) with Inter and JetBrains Mono fonts.
    - [x] Apex OS identity in KDE Info Center (`/etc/xdg/kcm-about-distrorc`).
    - [x] Live session sudoers, Polkit elevation, and ZRAM swap configuration.
  - [x] Created `livebuild/apex-pulse-kde/config/hooks/live/0200-setup-flathub.hook.chroot` for Discover Flathub integration.

---

## 🌐 Enterprise Linux Expansion (Rocky Linux 9 & AlmaLinux 9)

- [x] **EL9 Repository Profiles & Modular Kickstarts**
  - [x] Created `kickstarts/snippets/repos-rocky9.ks` (`BaseOS`, `AppStream`, `CRB`, `EPEL 9`).
  - [x] Created `kickstarts/snippets/repos-alma9.ks` (`BaseOS`, `AppStream`, `CRB`, `EPEL 9`).
  - [x] **`kickstarts/apex-iron-9-workstation.ks`**:
    - [x] GNOME 40 enterprise environment with PipeWire sound server.
    - [x] Single `picture-uri` schema overrides for GNOME 40 compatibility.
    - [x] Rocky branding integration.
  - [x] **`kickstarts/apex-core-9-workstation.ks`**:
    - [x] AlmaLinux 9 enterprise workstation baseline.
- [ ] **SELinux & Live Chroot Compatibility**
---

## 🖥️ Apex OS Server Editions (Edge, Iron & Core Server)

- [x] **Server Modular Snippets (`kickstarts/snippets/`)**
  - [x] `kickstarts/snippets/server-base-packages.ks`: Core headless tools, monitoring (`htop`, `btop`, `iotop-c`, `sysstat`), and networking utilities.
  - [x] `kickstarts/snippets/server-cockpit.ks`: Cockpit web console, socket activation (`systemctl enable cockpit.socket`), and management plugins (`cockpit-podman`, `cockpit-machines`, `cockpit-storaged`).
  - [x] `kickstarts/snippets/server-containers.ks`: Podman 5 rootless container runtime, `buildah`, `skopeo`, `crun`, `netavark`, and registries configuration.
  - [x] `kickstarts/snippets/server-hardening.ks`: SSH hardening (ed25519, root password login disabled), firewalld server defaults (SSH + Cockpit), sysctl network security.
  - [x] `kickstarts/snippets/server-console-branding.ks`: Dynamic pre-login issue banner (`/etc/issue`, `/etc/issue.net`) and interactive SSH MOTD script.
  - [x] `kickstarts/snippets/storage-btrfs.ks`: Modular Fedora Btrfs subvolumes layout (`@`, `@home`, `@var`, `@snapshots`).
  - [x] `kickstarts/snippets/storage-lvm.ks`: Modular EL9 LVM on XFS storage layout with thin provisioning support.
- [x] **Master Server Kickstarts**
  - [x] `kickstarts/apex-edge-44-server.ks`: Fedora 44 Server baseline with modern kernel, DNF 5, Btrfs, and Podman 5 (`VOLID: APEX-EDGE-44-SRV`).
  - [x] `kickstarts/apex-iron-9-server.ks`: Rocky Linux 9 enterprise server baseline with LVM/XFS, KVM virtualization (`VOLID: APEX-IRON-9-SRV`).
  - [x] `kickstarts/apex-core-9-server.ks`: AlmaLinux 9 community server baseline for compute, web, and cloud workloads (`VOLID: APEX-CORE-9-SRV`).
- [ ] **Console Experience & Headless Branding**
  - [x] Dynamic pre-login issue banner (`/etc/issue`, `/etc/issue.net`) displaying host IP addresses and Cockpit URL (`https://<IP>:9090`).
  - [x] Interactive SSH MOTD script (`/etc/profile.d/apex-motd.sh`) showing ASCII logo, system load, memory, active containers, and failed systemd units.
  - [x] Cockpit branding theme package (`apex-cockpit-branding`).
- [x] **Server Build & Verification Integration**
  - [x] Update `scripts/build-iso.sh` with `--spin server` and support for installer ISO vs live rescue ISO targets.
  - [x] Add headless QEMU serial console smoke test (`-nographic -serial mon:stdio`) in `scripts/test-iso.sh`.

---

## 📦 RPM Packaging & Local Repository Pipeline

- [x] **Dual-Platform Spec File Portability (`rpmbuild/SPECS`)**
  - [x] Refactored `UbuntuFonts.spec` with correct font metadata, directory ownership, and `fc-cache` scriptlets.
  - [x] Refactored `set-user-wallpapers.spec` resolving `/etc/profile.d` filesystem ownership conflicts.
  - [x] Purged legacy adult media spec files and sources (`CindyHope*`, `EroticWallpapers*`, `inthecrack*`, `digitaldesire*`).
  - [x] Verify build compatibility in EL9 mock chroot (`mock -r rockylinux-9-x86_64`) via `scripts/mock-build-el9.sh`.
- [x] **Dedicated Distro Branding RPMs (`apex-branding`)**
  - [x] Created `apex-release.spec` providing OS identification, dynamic issue banner generator, and MOTD script.
  - [x] Created `apex-desktop-branding.spec` with GNOME wallpapers XML and GSettings schema compilation triggers.
  - [x] Created `apex-kde-branding.spec` integrating `kcm-about-distrorc` and global Plasma 6 Breeze Dark defaults.
  - [x] Created `apex-cockpit-branding.spec` delivering custom CSS, vector branding, and dark mode for Cockpit.
- [x] **Repository Sync & AppStream Automation Script (`scripts/update-repo.sh`)**
  - [x] Automate `createrepo_c --no-database --simple-md-filenames`.
  - [x] Generate HiDPI AppStream metadata and icons via `appstream-builder`.
  - [x] Inject compressed metadata using `modifyrepo_c`.
  - [x] Created `scripts/build-rpms.sh` to automate source archive packing and RPM package building.
  - [x] Support isolated repository roots for Fedora (`/var/www/html/Extras/fedora/44/x86_64`) and EL9 (`/var/www/html/Extras/el9/x86_64`) via `scripts/update-repo.sh` and `scripts/build-rpms.sh`.
- [x] **Integrated Administration Tools Suite (`apex-admin-tools` / `vader431/Shell-Scripts`)**
  - [x] Submodule integration: linked `https://github.com/vader431/Shell-Scripts` at `packages/shell-scripts/`.
  - [x] RPM package specification: created `rpmbuild/SPECS/apex-admin-tools.spec` and source archive generator `apex-admin-tools-1.0.0.tar.gz`.
  - [x] Debian package pipeline: created `scripts/build-deb.sh` generating `apex-admin-tools_1.0.0-1_all.deb` and deploying to `livebuild/*/config/packages.chroot/`.
  - [x] Arch Linux package definition: created `packages/arch/apex-admin-tools/PKGBUILD`.
  - [x] Master interactive Control Center launcher: created `/usr/bin/apex-admin` with auto-elevation, Whiptail/Dialog TUI, and terminal text fallback.
  - [x] Individual CLI wrapper commands: `apex-firewall`, `apex-network`, `apex-clean-storage`, `apex-update-os`, `apex-upgrade-os`, `apex-create-user`, `apex-install-desktop`, `apex-install-gitlab`, `apex-post-install`.
  - [x] Desktop & Polkit integration: `apex-admin.desktop`, scalable SVG/PNG icons, and `49-apex-admin.rules`.
  - [x] Multi-distribution build orchestrator: created `scripts/build-admin-tools.sh`.
- [x] **ITC Desktop Application Integration (`itc-desktop` / `vader431/ITC-Desktop`)**
  - [x] Submodule integration: linked `https://github.com/vader431/ITC-Desktop` at `packages/itc-desktop/`.
  - [x] RPM package specification: created `rpmbuild/SPECS/itc-desktop.spec` and source archive `rpmbuild/SOURCES/itc-desktop-0.1.0.tar.gz`.
  - [x] Debian package pipeline: created `scripts/build-itc-desktop-deb.sh` generating `itc-desktop_0.1.0-1_all.deb` and deploying to `livebuild/*/config/packages.chroot/`.
  - [x] Arch Linux package definition: created `packages/arch/itc-desktop/PKGBUILD`.
  - [x] Universal launcher & Self-Updater: created `/usr/bin/itc-desktop` (native Tauri v2 + isolated app-mode fallback + `--build-native`) and `/usr/libexec/itc-desktop/Self-Update.sh` integrated with `apex-admin --self-update`.
  - [x] Multi-distribution build orchestrator: created `scripts/build-itc-desktop.sh`.

---

## 🖥️ Desktop Environments, Theming & GSettings Schemas

- [x] **GNOME Modernization (F44 & EL9)**
  - [x] Dual light/dark wallpaper keys (`picture-uri` and `picture-uri-dark`) for Fedora 44 (Apex Edge).
  - [x] Typography system overrides (`Inter 10.5` interface, `JetBrains Mono 10` monospace, `Inter Semi-Bold 11` titlebar).
  - [x] Enterprise GNOME 40 single-key fallback override for EL9 (Apex Iron / Apex Core).
  - [x] Ensure `glib-compile-schemas` is consistently invoked in `%post` blocks across all variants.
- [ ] **XFCE Automated Configuration**
  - [ ] Convert manual commands from `xfce-settings.txt` into an automated configuration script in `%post` or deploy preconfigured XML channels to `/etc/xdg/xfce4/xfconf/xfce-perchannel-xml/`.
- [x] **Multi-Desktop Schema Organization**
  - [x] Reorganized theme overlays under `Schemas/Apex/` (`interface`, `background`, and `wm.preferences`).
  - [x] Created `scripts/generate-branding-assets.py` producing vector SVGs, PNG icons, and 4K UHD Light & Dark wallpapers.
- [x] **Default User Avatars & Profile Pictures System**
  - [x] Created `scripts/generate-avatars.py` generating 8 curated circular 256x256 anti-aliased avatars in PNG and vector SVG formats.
  - [x] Package integration: updated `apex-desktop-branding.spec` installing avatars to `/usr/share/pixmaps/faces/` and `/etc/skel/.face`.
  - [x] Live session & AccountsService integration: updated `kickstarts/snippets/live-user.ks` configuring `/var/lib/AccountsService/icons/liveuser` and `/home/liveuser/.face`.
  - [x] Automated asset manager: created `scripts/manage-branding-assets.py` and `scripts/manage-assets.sh` for one-command adding and syncing of custom avatars and wallpapers (`add-avatar`, `add-wallpaper`, `list`, `sync`).
  - [x] Website showcase: integrated interactive 8-avatar showcase gallery in `website/index.html`.

---

## ⚙️ Build Automation, Infrastructure & Caching

- [x] **Unified ISO Build Runner Script (`scripts/build-iso.sh`)**
  - [x] CLI flags: `--distro [fedora|rocky|alma]`, `--release [44|9]`, `--spin [workstation|kde|xfce|server|ai]`.
  - [x] Automatic Apex OS branding mapping:
    - `fedora` -> `Apex Edge` (`VOLID: APEX-EDGE-<REL>-<SPIN>`)
    - `rocky`  -> `Apex Iron` (`VOLID: APEX-IRON-<REL>-<SPIN>`)
    - `alma`   -> `Apex Core` (`VOLID: APEX-CORE-<REL>-<SPIN>`)
  - [x] Pre-flight checks:
    - [x] Loop device check (`losetup -f`) and warning if pool exhausted.
    - [x] Storage capacity check (at least 20GB free in `/var/tmp` and resultdir).
    - [x] SELinux state check (`setenforce 0` verification for `--no-virt`).
    - [x] Root/sudo execution privileges check.
  - [x] Automatic timestamped ISO naming (`Apex-<Distro>-<Spin>-Live-<Release>-$(date +"%Y.%m.%d")_x86_64.iso`) and SHA-256 generation.
- [x] **Package Cache Optimization**
  - [x] Configure persistent multi-distro package caching (/var/cache/apex-build/{dnf,apt,pacman,mock}), DNF `keepcache=1` automation, and local caching proxy recipes via `scripts/setup-cache.sh`.

---

## 🧪 Testing, Quality Assurance & Verification

- [x] **Automated QEMU / KVM Smoke-Testing Script (`scripts/test-iso.sh`)**
  - [x] BIOS boot testing: legacy fallback supported.
  - [x] UEFI boot testing: automated multi-distro OVMF firmware detection.
  - [x] Headless smoke testing flag for CI / server verification (`--serial`, `--nographic`).
  - [x] Graphical live desktop smoke testing (`--gui`, `--vga virtio`).
- [ ] **ISO & Filesystem Integrity Verification**
  - [x] Generate SHA-256 checksums (`sha256sum <iso> > <iso>.sha256`) and verification instructions.
  - [ ] Script commands for mounting and inspecting nested `squashfs.img` and `rootfs.img` without booting.

---

## 🎨 Bootloader, Splash & Installer Branding (`apex-branding`)

- [x] **Plymouth Boot Splash Theme (`apex-plymouth-theme.spec`)**
  - [x] Design minimal, dark-mode Apex OS Plymouth spinner and logo asset.
  - [x] Include `%post` trigger to rebuild initramfs (`dracut -f`) with `plymouth-set-default-theme apex`.
- [x] **GRUB2 Bootloader Theming**
  - [x] Custom GRUB2 background asset (1920x1080 PNG) with Apex OS typography via `apex-grub-theme.spec` and `bootloader-branding.ks`.
  - [x] Configure `GRUB_THEME`, timeout, and terminal font settings in kickstart post-install.
- [x] **Anaconda Live Installer Customization (`kickstarts/snippets/installer-anaconda.ks`, `apex-installer-branding.spec`)**
  - [x] Customize live desktop installer shortcut (`liveinst.desktop` with branded title, icon, and GNOME/KDE Dash pinning).
  - [x] Inject custom Anaconda `.buildstamp` (Product: "Apex OS" / "Apex Edge Workstation", Bug URL, Version ID) and `/etc/anaconda/product.d/apex.conf`.
  - [x] Preset recommended storage partitioning via `/etc/anaconda/conf.d/10-apex.conf` (Btrfs subvolumes `@` and `@home` for Apex Edge, XFS/LVM for Apex Iron & Apex Core).
- [x] **Calamares Live Installer Customization (Debian & Ubuntu Baselines: `apex-horizon`, `apex-pulse`, `apex-pulse-kde`)**
  - [x] Modular Calamares configurations (`settings.conf`, `welcome`, `partition`, `unpackfs`, `packages`, `finished`).
  - [x] Dark-mode branding suites (`branding.desc`, `stylesheet.qss`, and rich HTML feature slideshow).
  - [x] Automated storage presets: Btrfs subvolumes (`@` and `@home`) for Apex Pulse, Ext4/Btrfs for Apex Horizon.
  - [x] Live desktop shortcuts and favorites integration (`calamares.desktop`, `/etc/skel/Desktop/`, GNOME Dash schema overrides, KDE Kickoff `FavoriteURLs`).
  - [x] Passwordless execution rule via Polkit (`49-apex-calamares.rules`).

---

## ⚡ Live Session Engine & Runtime Optimization

- [x] **Live User Experience & Polkit Permissions**
  - [x] Deploy `/etc/polkit-1/rules.d/49-apex-liveuser.rules` allowing `liveuser` full administration without password prompts during live sessions.
  - [ ] Automatic Wayland display resolution detection and fractional scaling defaults on HiDPI displays.
- [ ] **Storage & USB Persistence**
  - [ ] Validate boot compatibility with **Ventoy** (UEFI with Secure Boot and Legacy BIOS).
  - [ ] Document and verify persistent overlay scripts (`livecd-iso-to-disk --overlay-size-mb 4096 --home-size-mb 4096`).
- [x] **ZRAM & Memory Optimization**
  - [x] Configure `zram-generator` defaults (100% RAM allocation with `zstd` compression) to prevent OOM errors during live usage on low-memory test hardware (via `kickstarts/snippets/zram-swap.ks`, Archiso, and Live-Build overlays).

---

## 🧩 Software Repositories, Codecs & Hardware Enablement

- [x] **Third-Party Repository Ecosystem**
  - [x] Create `kickstarts/snippets/repos-rpmfusion.ks` (Free & Nonfree repos for Apex Edge).
  - [ ] Automate Flathub repository injection (`flatpak remote-add --if-not-exists flathub https://dl.flathub.org/repo/flathub.flatpakrepo`).
  - [x] Automate EPEL 9 and CRB (CodeReady Builder) enablement in `kickstarts/snippets/repos-rocky9.ks` and `repos-alma9.ks`.
- [x] **Hardware & Multimedia Codec Stack**
  - [x] Add comprehensive media codec packages: `gstreamer1-plugins-ugly`, `gstreamer1-vaapi`, `ffmpeg`, `pipewire-codec-aptx` (in `kickstarts/snippets/multimedia-codecs.ks`).
  - [ ] Ensure broad wireless chip firmware coverage (`broadcom-wl`, `linux-firmware` optimization).
  - [ ] Post-install helper script or notification for proprietary NVIDIA graphics drivers.

---

## 🔒 GPG Signing, Security Hardening & Repositories

- [x] **GPG Key Infrastructure**
  - [x] Generate dedicated Apex OS release signing key (`RPM-GPG-KEY-apex-release`) via `scripts/setup-gpg.sh --init-key`.
  - [x] Add GPG package signing step (`rpmsign --addsign`) to repository build pipeline via `scripts/setup-gpg.sh --sign-rpms`.
  - [x] Embed public GPG key into `/etc/pki/rpm-gpg/` via `apex-release.spec`.
  - [x] Detach-sign repository metadata (`repomd.xml.asc`) via `scripts/setup-gpg.sh --sign-repo`.
  - [x] Sign ISO checksum manifests (`SHA256SUMS.txt.asc`) via `scripts/setup-gpg.sh --sign-iso`.
- [ ] **Security Defaults & Network Hardening**
  - [ ] Set `firewalld` default zone to `FedoraWorkstation` (Apex Edge) and `workstation` (Apex Iron / Apex Core).
  - [ ] Configure hardened SSH daemon defaults (`PermitRootLogin no`, `PasswordAuthentication no` if public keys present).

---

## 🔑 Licensing, Product Keys & Activation System

- [x] **Core Cryptographic & Licensing Engine (`packages/apex-licensing/core/`)**
  - [x] Implemented Crockford Base32 product key generator and Luhn-mod-32 checksum validator (`APEX-<TIER>-<XXXX>-<XXXX>-<XXX>`).
  - [x] Implemented deterministic, non-invasive hardware fingerprinting (`hw_<16_hex_chars>`) combining `/sys/class/dmi/id/product_uuid` and `/etc/machine-id`.
  - [x] Built pure-Python zero-dependency RFC 8032 Ed25519 digital signature signing and verification engine.
  - [x] Automated unit test suite with 100% pass rate (`packages/apex-licensing/tests/test_licensing_core.py`).
- [x] **Self-Hostable Activation Server (`services/activation-server/`)**
  - [x] Built high-performance async FastAPI activation authority with SQLite (WAL mode) and PostgreSQL support.
  - [x] Implemented REST endpoints: `/api/v1/activate`, `/api/v1/verify`, `/api/v1/deactivate`, `/api/v1/offline-challenge`, and `/api/v1/public-key`.
  - [x] Implemented device seat limits (default 3 seats per key) and duplicate machine re-activation handling.
  - [x] Built responsive, dark-mode Web Admin Dashboard (`services/activation-server/admin/index.html`) with live KPI metrics, batch key generator, search table, 1-click revocation, and offline challenge resolver.
  - [x] Containerized deployment with multi-stage `Dockerfile` and `docker-compose.yml`.
  - [x] Automated API integration test suite with 100% pass rate (`services/activation-server/tests/test_api.py`).
- [x] **Client CLI & Control Center Integration (`packages/apex-licensing/cli/`)**
  - [x] Built `/usr/bin/apex-activate` CLI supporting online activation, offline air-gapped challenge generation, unlock code application, and seat deactivation.
  - [x] Built `/usr/bin/apex-license-status` status viewer with human-readable and `--json` scriptable output formats.
  - [x] Integrated product key activation and license status into `/usr/bin/apex-admin` master Control Center.
- [x] **Installer Integration (Calamares & Kickstart)**
  - [x] Built Calamares `productkey` view module (`usr/share/calamares/modules/productkey/`) supporting Community Edition, Product Key entry, and Offline Challenge options.
  - [x] Built Calamares `applylicense` job module writing validated license tokens to `/etc/apex/license.json` on the target root filesystem.
  - [x] Configured `settings.conf` across `apex-pulse`, `apex-pulse-kde`, `apex-horizon`, and `apex-velocity`.
  - [x] Built Anaconda kickstart snippet `kickstarts/snippets/license-support.ks` with automated kernel cmdline key injection (`inst.apex_key=...`) across all Workstation and Server profiles.
- [x] **Distribution Packaging**
  - [x] Built RPM package specification: `rpmbuild/SPECS/apex-licensing.spec`.
  - [x] Built Debian `.deb` automated builder: `scripts/build-licensing-deb.sh`.
  - [x] Built Arch Linux PKGBUILD: `packages/arch/apex-licensing/PKGBUILD`.


- [x] **Containerized Build Appliance (`Containerfile.builder`)**
  - [x] Multi-stage Podman/Docker container with `lorax`, `createrepo_c`, `appstream-builder`, `mock`, `rpm-sign`, and `dosfstools` pre-installed (`Containerfile.builder`).
  - [x] Script to run `livemedia-creator` inside a privileged container with loop devices and persistent package cache mounted safely without host contamination (`scripts/run-container-build.sh`).
- [ ] **Continuous Integration (GitHub Actions / GitLab CI)**
  - [ ] Automated pull request workflow: `ksvalidator` syntax verification on all `.ks` profiles.
  - [ ] Automated RPM spec file validation via `rpmlint rpmbuild/SPECS/*.spec`.
  - [ ] Shell script syntax checking via `shellcheck`.

---

## 📦 Distribution & Release Tooling

- [x] **Release Verification & Manifest Generation**
  - [x] Automatically generate SHA-256 and SHA-512 checksum manifests with GPG signatures (`SHA256SUMS.txt.asc`) via `scripts/setup-gpg.sh --sign-iso`.
  - [ ] Extract full package manifest (`rpm -qa --qf "%{NAME}-%{VERSION}-%{RELEASE}.%{ARCH}\n"`) for each generated ISO.
  - [ ] Generate `.torrent` and `.zsync` files to facilitate efficient community downloading and delta updating.

---

## 📝 Documentation, Cheatsheets & Guides

- [ ] **Cheatsheet Additions in [`Notes.txt`](./Notes.txt)**
  - [ ] Add `ksflatten` modular include one-liners.
  - [ ] Add `ksvalidator` commands per release.
  - [ ] Add password hash generation one-liners (OpenSSL 3 and Python).
  - [x] Add loop device diagnostics (`losetup -a`, `losetup -D`) and cleanup recipes (`/var/tmp/lmc-*`).
  - [ ] Add `livecd-iso-to-disk` USB persistence recipes.
- [ ] **RHEL / Enterprise Linux Spin Guide**
  - [ ] Create `docs/rhel-el9-live-guide.md` covering mirror selection, EPEL dependencies, and Lorax idiosyncrasies.
- [ ] **Apex OS Spin Building & Porting Guide**
  - [ ] Create `docs/apex-os-architecture.md` documenting edition mappings, artwork placement, and repository hierarchy.

---

## 🌐 Web Portal & Community Hub (`website/`)

- [x] **Apex OS Showcase Web Portal & Interactive Spin Hub**
  - [x] Built modern dark-mode responsive web portal in [`website/`](./website/).
  - [x] Implemented interactive **Distribution Matrix** with multi-category filters (Workstations, Servers, AI, Rolling, LTS).
  - [x] Implemented in-browser **Terminal & MOTD Simulator** with authentic ANSI colors and simulated commands (`motd`, `editions`, `build-iso`, `apex-fetch-model`, `podman ps`, `zramctl`).
  - [x] Implemented **Universal ISO Command Configurator** calculating valid VolIDs (`<=32` characters) and producing one-click copyable build runner commands.
  - [x] Built 4K UHD **Wallpaper Showcase** with dynamic Light and Dark mode desktop identity toggles.
  - [x] Built tabbed developer **Quickstart Guide** with host preparation recipes for RPM, Arch, and Debian/Ubuntu systems.
  - [x] Integrated **Apex Control Center Showcase** featuring the unified administration suite, web management console, package formats (.rpm, .deb, Arch PKGBUILD), and interactive terminal simulator commands (`apex-admin`, `apex-firewall`, `apex-clean-storage`).
  - [x] Built in-browser **Branding & Asset Studio** (`website/js/asset-studio.js`) with drag-and-drop image uploads, client-side circular avatar renderer, real-time Desktop and GDM/SDDM Login Screen simulation, turnkey `.zip` package export with pre-generated RPM specs & XML catalogs, and one-click import command generator.
  - [x] Enhanced **Hardware Support Matrix** (`#hardware`) with visual 'Recommended Standard', 'Best Performance', 'Rolling Power User', 'Low-RAM Target', and 'Enterprise Server' badges, column pills (`Primary Platform`, `High Efficiency`, `Emerging Tier`), row accent highlights, and a target key legend.
  - [x] Added **Storage Optimization** panel in **Control Center** (`#admin-tools`) providing one-click shell commands and simulated pruning controls for DNF, APT, and Pacman package caches under `/var/cache/apex-build`, backed by `--prune` support in `scripts/setup-cache.sh`.

