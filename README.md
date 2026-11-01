# Apex OS: Multi-Distribution Operating System Family

Modern, hardened, and container-ready Live Workstations and Production Server ISO distributions across the **Fedora**, **Enterprise Linux (Rocky & Alma)**, **Arch Linux**, **Debian**, and **Ubuntu LTS** ecosystems.

---

## 🌟 Overview & Distribution Matrix

**Apex OS** provides curated, reproducible Linux operating system distributions engineered for developers, AI practitioners, power users, and infrastructure administrators. The project pairs a unified visual identity and performance optimizations with native image generation pipelines tailored to each distribution's strengths:

| Edition | Upstream Baseline | Desktop Environments | Headless Server Profile | Storage Architecture | Image Builder | VolID (<=32 chars) |
| :--- | :--- | :--- | :--- | :--- | :--- | :--- |
| **Apex Edge** | **Fedora 44** | GNOME 48/50, KDE Plasma 6 (Wayland), XFCE, ComfyUI AI Studio | Cockpit, Podman 5, Tuned | Btrfs subvolumes (`@`, `@home`, `@var`, `@snapshots`) with ZSTD | `livemedia-creator` (Lorax) | `APEX-EDGE-44-WS`<br/>`APEX-EDGE-44-SRV` |
| **Apex Iron** | **Rocky Linux 9** | GNOME 40, XFCE | KVM Virtualization, Enterprise Storage | LVM on XFS / ext4 with thin provisioning | `livemedia-creator` (Lorax) | `APEX-IRON-9-WS`<br/>`APEX-IRON-9-SRV` |
| **Apex Core** | **AlmaLinux 9** | GNOME 40, XFCE | Compute, Cloud & Web Workloads | LVM on XFS with customizable volume groups | `livemedia-creator` (Lorax) | `APEX-CORE-9-WS`<br/>`APEX-CORE-9-SRV` |
| **Apex Velocity** | **Arch Linux** | GNOME 48 (Wayland), Calamares Installer | High-performance rolling development | Btrfs with Snapper integration | `mkarchiso` (Archiso) | `APEX_VELOCITY` |
| **Apex Horizon** | **Debian 13 (Trixie)** | GNOME 48, Calamares Installer | Universal rock-solid Debian baseline | Standard ext4 / Btrfs hybrid | `live-build` | `APEX_HORIZON_13` |
| **Apex Pulse** | **Ubuntu LTS (Noble/Resolute)** | GNOME 48 & KDE Plasma 6 (Wayland), Calamares | Enterprise commercial software compatibility | Casper live overlay with ZRAM | `live-build` | `APEX_PULSE_LTS`<br/>`APEX_PULSE_KDE` |

---

## 🚀 Key Features

- **Multi-Distribution Unified Architecture**: Consistent user experience, shell tooling, console branding, and dark-mode aesthetics across Fedora, Enterprise Linux, Arch, Debian, and Ubuntu.
- **Apex Control Center (`apex-admin`)**: Master system administration suite featuring an interactive terminal GUI (Whiptail/Dialog) and 9 individual CLI shortcuts (`apex-firewall`, `apex-network`, `apex-clean-storage`, `apex-update-os`, `apex-upgrade-os`, `apex-create-user`, `apex-install-desktop`, `apex-install-gitlab`, `apex-web-console`) packaged as native RPM, DEB, and Arch PKGBUILD.
- **Cryptographic Licensing & Activation Server**: Self-hostable, high-performance FastAPI activation authority (`services/activation-server/`) powered by pure-Python Ed25519 digital signatures (RFC 8032), Crockford Base32 keys with Luhn-mod-32 checksums (`APEX-PRO-XXXX-XXXX-XXX`), deterministic hardware fingerprinting (`hw_<16_hex_chars>`), and native Calamares & Anaconda installer integration with air-gapped offline challenge support.
- **Default Profile Avatars & Asset Management**: 8 custom circular vector/PNG profile avatars synced to AccountsService and `/etc/skel/.face`, supported by a `custom-assets/` pack pipeline with 1-click import scripts (`import-assets.ps1` on Windows, `manage-assets.sh` on Linux) and an in-browser Asset Studio.
- **Turnkey Generative AI Studio**: Out-of-the-box **ComfyUI** workstation profiles with automated hardware detection (NVIDIA CUDA 12.4, AMD ROCm 6.2, or CPU fallback), PyTorch acceleration, model download CLI (`apex-fetch-model`), and native systemd/Quadlet execution.
- **Flatpak-First & Native Debs on Ubuntu**: Bypasses slow Snap startup overhead on Apex Pulse with pre-configured Flathub catalog and official Mozilla APT repository for native `.deb` Firefox.
- **Dynamic Terminal Experience**: Smart pre-login banners (`/etc/issue`, `/etc/issue.net`) displaying live DHCP IP addresses and management URLs, alongside an interactive ANSI shell MOTD (`apex-motd.sh`) showing real-time CPU/memory utilization, storage health, and container stats.
- **Memory & Performance Optimization**: Dynamic **ZRAM swap** (100% RAM allocation with `zstd` compression) preventing out-of-memory kernel locks during live sessions and memory-intensive builds.
- **Cockpit Web Management Out-of-the-Box**: Integrated headless administration with modules for containers (`cockpit-podman`), virtual machines (`cockpit-machines`), storage (`cockpit-storaged`), and network configuration.
- **Modern Container Runtime**: Native rootless container stack featuring **Podman 5**, Buildah, Skopeo, `crun`, and `netavark` network configuration.
- **Security Hardening**: Enforced SHA-512 / yescrypt password hashing, root login locked by default with `wheel`/`sudo` administrative user provisioning, OpenSSH drop-in security rules, `authselect` integration, and kernel network sysctl parameters.

---

## 📂 Repository Directory Layout

```
.
├── .agents/
│   └── skills/
│       └── fedora-spin-builder/        # Agent skill procedures & build cheatsheet
├── archiso/
│   └── apex-velocity/                  # Arch Linux rolling release profile
│       ├── profiledef.sh               # Archiso build definition (zstd compression)
│       ├── packages.x86_64             # Curated rolling package manifest
│       ├── pacman.conf                 # Core, Extra, and Multilib configuration
│       └── airootfs/                   # Overlays (MOTD, issue, GDM, Calamares, ZRAM)
├── custom-assets/
│   ├── avatars/                        # Drop-in custom avatars (nested packs & zips supported)
│   └── wallpapers/                     # Drop-in custom wallpapers (nested packs & zips supported)
├── livebuild/
│   ├── apex-horizon/                   # Debian 13 (Trixie) live-build profile
│   ├── apex-pulse/                     # Ubuntu LTS GNOME live-build profile
│   └── apex-pulse-kde/                 # Ubuntu LTS KDE Plasma live-build profile
├── kickstarts/
│   ├── snippets/                       # Modular, reusable kickstart snippets
│   │   ├── repos-fedora44.ks           # Fedora 44 base & RPM Fusion repos
│   │   ├── repos-rocky9.ks             # Rocky Linux 9 BaseOS, AppStream, CRB, EPEL 9
│   │   ├── repos-alma9.ks              # AlmaLinux 9 BaseOS, AppStream, CRB, EPEL 9
│   │   ├── repos-rpmfusion.ks          # Standalone RPM Fusion Free & Nonfree
│   │   ├── repos-cuda.ks               # Official NVIDIA CUDA network repository
│   │   ├── repos-developer.ks          # VS Code, Google Chrome, Microsoft repos
│   │   ├── storage-btrfs.ks            # Modular Btrfs subvolumes (@, @home, @var)
│   │   ├── storage-lvm.ks              # Enterprise LVM on XFS partitioning
│   │   ├── storage-live.ks             # Ephemeral squashfs live storage layout
│   │   ├── live-base.ks                # Native livesys.service & volatile journald
│   │   ├── live-user.ks                # liveuser account, sudoers, and Polkit rules
│   │   ├── zram-swap.ks                # Dynamic ZRAM swap memory optimization
│   │   ├── cleanup-minimization.ks     # Package pruning & footprint reduction
│   │   ├── multimedia-codecs.ks        # PipeWire, FFmpeg, GStreamer, VA-API
│   │   ├── developer-tools.ks          # VS Code, PowerShell, modern CLI tools
│   │   ├── desktop-gnome.ks            # GNOME 48/50 environment & GSettings triggers
│   │   ├── desktop-kde.ks              # KDE Plasma 6 Wayland & BreezeDark defaults
│   │   ├── desktop-xfce.ks             # XFCE environment & LightDM setup
│   │   ├── license-support.ks          # Automated product key injection & activation hook
│   │   ├── server-base-packages.ks     # Headless utilities & performance diagnostics
│   │   ├── server-cockpit.ks           # Cockpit web console & socket activation
│   │   ├── server-containers.ks        # Podman 5, registries & container tooling
│   │   ├── server-hardening.ks         # SSH, firewalld, sysctl & authselect
│   │   ├── server-console-branding.ks  # Dynamic /etc/issue and interactive MOTD
│   │   ├── ai-base-packages.ks         # Python dev, C/C++ toolchain, Vulkan, GL
│   │   ├── ai-comfyui-native.ks        # Native systemd ComfyUI service & launcher
│   │   ├── ai-comfyui-container.ks     # Podman 5 Quadlet container configuration
│   │   └── ai-comfyui-models-cache.ks  # Model hierarchy & apex-fetch-model CLI
│   ├── apex-edge-44-server.ks          # Master Kickstart: Apex Edge Server (Fedora 44)
│   ├── apex-edge-44-ai-workstation.ks  # Master Kickstart: Apex Edge AI Studio (ComfyUI)
│   ├── apex-iron-9-server.ks           # Master Kickstart: Apex Iron Server (Rocky 9)
│   └── apex-core-9-server.ks           # Master Kickstart: Apex Core Server (Alma 9)
├── packages/
│   ├── apex-licensing/                 # Ed25519 licensing core, CLI tools & test suites
│   ├── arch/                           # Arch Linux PKGBUILD definitions
│   └── shell-scripts/                  # Apex Control Center administration suite submodule
├── services/
│   └── activation-server/              # Self-hostable FastAPI activation authority & web console
│       ├── Dockerfile                  # Lightweight container build (~60MB)
│       ├── docker-compose.yml          # Production 1-command deployment
│       └── admin/index.html            # Dark-mode Web Admin Dashboard
├── website/                            # Showcase web portal, matrix, terminal & Asset Studio
├── rpmbuild/
│   ├── SPECS/                          # Custom RPM specs (branding, control center, licensing)
│   └── SOURCES/                        # Source archives, icons, and configuration assets
├── Schemas/                            # GLib/dconf GSettings schema overrides
├── scripts/
│   ├── build-iso.sh                    # Universal Fedora/EL image builder
│   ├── build-arch-iso.sh               # Arch Linux / Apex Velocity runner (mkarchiso)
│   ├── build-debian-iso.sh             # Debian / Apex Horizon runner (live-build)
│   ├── build-ubuntu-iso.sh             # Ubuntu LTS / Apex Pulse runner (live-build)
│   ├── build-rpms.sh                   # RPM packaging automation
│   ├── build-deb.sh                    # Debian (.deb) builder for apex-admin-tools
│   ├── build-licensing-deb.sh          # Debian (.deb) builder for apex-licensing
│   ├── generate-avatars.py             # Circular vector & PNG avatar generator
│   ├── generate-branding-assets.py     # 4K SVG/PNG wallpapers and icon generator
│   ├── import-assets.ps1               # 1-click asset pack importer (Windows)
│   ├── manage-assets.sh                # 1-click asset pack importer (Linux)
│   └── update-repo.sh                  # AppStream & repository metadata updater
├── docs/                               # Architecture blueprints and migration guides
├── AGENTS.md                           # Strict project guidelines, conventions & rules
├── CHANGELOG.md                        # Versioned record of modifications
└── TODO.md                             # Comprehensive project roadmap & task status
```

---

## 🛠️ Build Prerequisites

ISO image creation requires a Linux build host matching your target distribution family with `sudo` privileges:

### 1. Fedora / Enterprise Linux (RPM Targets)
First, install the RPM Fusion Free and Nonfree release packages on the host to enable multimedia and hardware driver repositories during ISO chroot builds:
```bash
# Fedora Build Host (Fedora 43 / 44):
sudo dnf install -y \
  https://mirrors.rpmfusion.org/free/fedora/rpmfusion-free-release-$(rpm -E %fedora).noarch.rpm \
  https://mirrors.rpmfusion.org/nonfree/fedora/rpmfusion-nonfree-release-$(rpm -E %fedora).noarch.rpm

# Enterprise Linux 9 Build Host (Rocky Linux 9 / AlmaLinux 9):
# sudo dnf install -y epel-release https://mirrors.rpmfusion.org/free/el/rpmfusion-free-release-9.noarch.rpm https://mirrors.rpmfusion.org/nonfree/el/rpmfusion-nonfree-release-9.noarch.rpm
```

Next, install Lorax, repo creation utilities, and QEMU smoke-testing tools:
```bash
sudo dnf install -y \
  lorax \
  lorax-lmc-novirt \
  createrepo_c \
  appstream-builder \
  libappstream-glib \
  rpmdevtools \
  qemu-system-x86 \
  qemu-img \
  pykickstart
```

### 2. Arch Linux (Apex Velocity Target)
```bash
sudo pacman -S --needed archiso qemu-desktop ovmf
```

### 3. Debian / Ubuntu (Apex Horizon & Pulse Targets)
```bash
sudo apt update && sudo apt install -y live-build debootstrap xorriso isolinux
```

> [!IMPORTANT]
> Ensure sufficient storage space (**at least 25 GB free** in `/var/tmp` and output directories) and verify available loop devices (`losetup -f`).

---

## 💿 Building ISO Images

### 1. Fedora & Enterprise Linux Editions (`livemedia-creator`)

#### Apex Edge Server (Fedora 44)
```bash
sudo setenforce 0
sudo livemedia-creator \
  --ks kickstarts/apex-edge-44-server.ks \
  --no-virt \
  --resultdir ~/ISO-Edge-Server \
  --project "Apex Edge Server" \
  --make-iso \
  --volid "APEX-EDGE-44-SRV" \
  --iso-only \
  --iso-name "Apex-Edge-Server-44-$(date +'%d.%m.%Y')_x86_64.iso" \
  --releasever 44 \
  --title "Apex Edge Server 44"
```

#### Apex Edge AI Workstation (ComfyUI Edition)
```bash
sudo setenforce 0
sudo livemedia-creator \
  --ks kickstarts/apex-edge-44-ai-workstation.ks \
  --no-virt \
  --resultdir ~/ISO-Edge-AI \
  --project "Apex Edge AI Workstation" \
  --make-iso \
  --volid "APEX-EDGE-44-AI" \
  --iso-only \
  --iso-name "Apex-Edge-AI-Workstation-44-$(date +'%d.%m.%Y')_x86_64.iso" \
  --releasever 44 \
  --title "Apex Edge AI Workstation 44"
```

#### Apex Iron Server (Rocky Linux 9)
```bash
sudo setenforce 0
sudo livemedia-creator \
  --ks kickstarts/apex-iron-9-server.ks \
  --no-virt \
  --resultdir ~/ISO-Iron-Server \
  --project "Apex Iron Server" \
  --make-iso \
  --volid "APEX-IRON-9-SRV" \
  --iso-only \
  --iso-name "Apex-Iron-Server-9-$(date +'%d.%m.%Y')_x86_64.iso" \
  --releasever 9 \
  --title "Apex Iron Server 9"
```

---

### 2. Arch Linux Edition (`Apex Velocity`)
Run the automated `mkarchiso` build runner:
```bash
sudo ./scripts/build-arch-iso.sh
```

---

### 3. Debian Edition (`Apex Horizon`)
Run the automated `live-build` runner:
```bash
sudo ./scripts/build-debian-iso.sh
```

---

### 4. Ubuntu LTS Editions (`Apex Pulse`)
Run the multi-desktop `live-build` runner:
```bash
# Build GNOME Workstation edition:
sudo ./scripts/build-ubuntu-iso.sh --desktop gnome

# Build KDE Plasma Workstation edition:
sudo ./scripts/build-ubuntu-iso.sh --desktop kde
```

---

## 🧪 Testing ISOs in QEMU / KVM

### Headless Server Smoke Test (Serial Console)
Test server ISO boots directly in your terminal without requiring a GUI window:
```bash
qemu-system-x86_64 \
  -enable-kvm \
  -m 4G \
  -smp 4 \
  -cdrom ~/ISO-Edge-Server/Apex-Edge-Server-44-*_x86_64.iso \
  -nographic \
  -serial mon:stdio
```

### Desktop Live ISO Test (UEFI Mode)
```bash
qemu-system-x86_64 \
  -enable-kvm \
  -m 4G \
  -smp 4 \
  -bios /usr/share/OVMF/OVMF_CODE.fd \
  -cdrom out/apex-pulse-kde-lts-live-*.iso \
  -vga virtio
```

---

## 🔒 Code Style & Cross-Platform Conventions

- **UNIX Line Endings (`LF`)**: All files intended for Linux execution (`.ks`, `.spec`, `.sh`, `.override`, `.xml`, `.rc`) **MUST** use UNIX `LF` line endings (`\n`). Windows `CRLF` endings cause syntax errors or silent failures during `%post` chroot execution.
- **Encoding**: UTF-8 without Byte Order Mark (BOM).
- **Paths**: Standard POSIX forward slashes (`/`) across all kickstart, live-build, and packaging files.
- **Passwords**: Enforce encrypted SHA-512 / yescrypt hashes (`--iscrypted`) or lock accounts by default (`--lock`).

---

## 🛡️ Apex Control Center (`apex-admin`)

Apex OS comes with a pre-installed, unified administration suite providing both an interactive terminal interface (Whiptail/Dialog TUI) and direct CLI commands across all supported distributions:

```bash
# Launch interactive graphical terminal Control Center
sudo apex-admin
```

### Dedicated CLI Command Shortcuts
| Command | Functionality |
| :--- | :--- |
| `apex-firewall` | Manage firewall profiles, open ports, rate-limiting (`ufw` / `firewalld` / `nftables`) |
| `apex-network` | Configure static IP assignments, subnet masks, gateways, and DNS |
| `apex-clean-storage` | Deep system cleanup: volatile journal logs, package manager caches, and Podman containers |
| `apex-update-os` | Safe, unified OS package upgrades across DNF, APT, and Pacman |
| `apex-upgrade-os` | Major distribution release upgrade orchestrator |
| `apex-create-user` | User account provisioning with automated sudo privilege and SSH key injection |
| `apex-install-desktop`| Automated deployment of alternate desktop environments (GNOME, KDE Plasma, XFCE) |
| `apex-install-gitlab` | Turnkey enterprise GitLab Omnibus deployment |
| `apex-activate` | Product key activation wizard and offline challenge resolver |
| `apex-license-status` | Inspect local machine license tier, hardware fingerprint, and validity |

---

## 🔑 Cryptographic Licensing & Activation Authority

Apex OS features an optional, enterprise-grade cryptographic licensing subsystem. It combines pure-Python Ed25519 digital signatures (RFC 8032) with a self-hostable FastAPI activation authority and seamless installer integration.

```mermaid
flowchart LR
    A[Apex Installer / OS] -->|1. Key + HWID| B(Apex Activation Server)
    B -->|2. Ed25519 Signed Token| A
    A -->|3. Store| C["/etc/apex/license.json"]
    C -->|4. Offline Verification| D[Desktop & Pro Features]
```

### 1. Key Specification & Hardware Fingerprinting
- **Product Key Format**: Crockford Base32 with Luhn-mod-32 polynomial checksum: `APEX-<TIER>-<XXXX>-<XXXX>-<XXX>` (e.g. `APEX-PRO-7F2J-172B-F67`).
- **Tiers**: `COMMUNITY`, `CREATOR`, `PRO`, `ENTERPRISE`, `OEM`.
- **Machine Identification**: Privacy-respecting SHA-256 hash (`hw_<16_hex_chars>`) derived from system DMI UUID (`/sys/class/dmi/id/product_uuid` or `/etc/machine-id`).
- **Air-Gapped Offline Activation**: For installations without an internet connection, the system generates a `REQ-...` challenge code that can be entered into the web console on any smartphone or PC to generate an instant `ACT-...` unlock response code.

### 2. Self-Hostable Activation Server (`services/activation-server/`)
The activation authority can be deployed via Docker in seconds:
```bash
cd services/activation-server
docker compose up -d
```
- **Web Admin Dashboard**: Access `http://localhost:8000/admin` to monitor active machines, generate key batches, set seat limits (e.g., 3 devices per key), revoke compromised keys, and resolve offline challenge codes.
- **REST API Endpoints**: `/api/v1/activate`, `/api/v1/verify`, `/api/v1/deactivate`, `/api/v1/offline-challenge`, and `/api/v1/public-key`.

### 3. OS Client Commands
```bash
# Activate online
sudo apex-activate --key APEX-PRO-XXXX-XXXX-XXX

# Air-gapped offline activation request
sudo apex-activate --offline --key APEX-PRO-XXXX-XXXX-XXX

# Apply offline unlock code
sudo apex-activate --apply-unlock ACT-XXXX-XXXX-XXXX-XXXX --key APEX-PRO-XXXX-XXXX-XXX

# Check licensing status
apex-license-status
apex-license-status --json
```

---

## 🎨 Branding & Custom Asset Management

Apex OS allows customization of wallpapers, color palettes, and default user profile avatars without requiring any RPM or DEB packaging experience.

### 1. Zero-Packaging Asset Drop-in (`custom-assets/`)
Drop raw image files, nested folders (packs), or `.zip` archives directly into `custom-assets/`:
- `custom-assets/avatars/`: Drop PNG, SVG, or JPG profile pictures (e.g., `avatars/Pack1/avatar.png`).
- `custom-assets/wallpapers/`: Drop 4K or 1080p desktop wallpapers (e.g., `wallpapers/Cyberpunk/neon.jpg`).

Then run the one-click importer to format, rename, and deploy them across all packaging trees and distro overlays:
```powershell
# On Windows:
.\scripts\import-assets.ps1

# On Linux:
./scripts/manage-assets.sh auto-import
```

### 2. In-Browser Asset Studio
Open [`website/index.html`](./website/index.html) in any web browser and navigate to the **Asset Studio** tab:
- Drag and drop images to auto-crop circular profile avatars with customizable glowing accent rings.
- Live desktop and login screen simulations (GNOME & SDDM).
- One-click export to ready-to-import `.zip` packages with generated RPM spec files and AppStream XML catalogs.

---

## 📖 Documentation & References

- [TODO.md](./TODO.md): Project roadmap, open tasks, and milestones.
- [CHANGELOG.md](./CHANGELOG.md): Detailed release and modification log.
- [AGENTS.md](./AGENTS.md): Strict development standards, naming rules, and packaging guidelines.
- [Notes.txt](./Notes.txt): Technical cheatsheets and reference commands.
- [docs/licensing-and-activation.md](./docs/licensing-and-activation.md): Comprehensive licensing architecture and deployment guide.
- [docs/branding-and-asset-studio.md](./docs/branding-and-asset-studio.md): Branding customization and asset management guide.
- [docs/modernization-guide.md](./docs/modernization-guide.md): Fedora and Enterprise Linux modernization guidelines.
- [docs/modernization-guide.md](./docs/modernization-guide.md): In-depth Fedora modernization reference.
