# Changelog

All notable changes to the **Custom Fedora Spins** project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.0.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

---

## [Unreleased]

### Added
- Implemented **Apex OS Cryptographic Licensing & Activation System**:
  - Pure-Python zero-dependency RFC 8032 **Ed25519 digital signature** signing and verification engine (`packages/apex-licensing/core/crypto.py`).
  - Crockford Base32 product key generator and Luhn-mod-32 polynomial checksum validator (`packages/apex-licensing/core/keys.py`).
  - Deterministic, non-invasive hardware fingerprinting (`hw_<16_hex_chars>`) hashing system DMI UUID and machine ID (`packages/apex-licensing/core/fingerprint.py`).
  - Air-gapped offline activation challenge resolver (`REQ-...` $\rightarrow$ `ACT-...`).
  - Self-hostable **FastAPI Activation Authority** (`services/activation-server/`) with SQLite WAL database, Dockerfile, and `docker-compose.yml`.
  - Responsive dark-mode **Web Admin Dashboard** (`http://localhost:8000/admin`) with live KPI metrics, batch key generator, seat quota monitor, 1-click key revocation, and challenge resolver.
  - OS client utilities: `/usr/bin/apex-activate` and `/usr/bin/apex-license-status` with human-readable and `--json` scriptable output formats.
  - Calamares installer integration: `productkey` view module and `applylicense` job module writing validated tokens directly to target disk partitions across Debian, Ubuntu, and Arch.
  - Anaconda kickstart integration: `kickstarts/snippets/license-support.ks` with automated kernel cmdline key injection (`inst.apex_key=...`).
  - Multi-distribution packaging: `rpmbuild/SPECS/apex-licensing.spec`, `scripts/build-licensing-deb.sh`, and Arch `packages/arch/apex-licensing/PKGBUILD`.
- Integrated **Apex Control Center Administration Suite (`apex-admin-tools`)**:
  - Submodule integration of `vader431/Shell-Scripts` at `packages/shell-scripts/`.
  - Master `/usr/bin/apex-admin` launcher with auto-elevation, Whiptail/Dialog TUI, and text fallback.
  - 9 standalone CLI shortcuts: `apex-firewall`, `apex-network`, `apex-clean-storage`, `apex-update-os`, `apex-upgrade-os`, `apex-create-user`, `apex-install-desktop`, `apex-install-gitlab`, `apex-web-console`.
  - Systemd background web console unit (`apex-web-console.service`) and launcher script.
  - Multi-distribution packaging: `rpmbuild/SPECS/apex-admin-tools.spec`, `scripts/build-deb.sh`, and Arch `packages/arch/apex-admin-tools/PKGBUILD`.
  - Integrated product key activation and licensing status into the Control Center interactive menu.
- Implemented **Default Profile Avatars & Zero-Packaging Asset Pipeline**:
  - 8 high-resolution circular vector SVG and PNG profile avatars (`apex-default`, `apex-cyber-cyan`, `apex-matrix-emerald`, `apex-neon-violet`, `apex-solar-amber`, `apex-crimson-red`, `apex-quantum-blue`, `apex-stealth-slate`).
  - AccountsService integration (`/var/lib/AccountsService/icons/liveuser` and `/etc/skel/.face`).
  - Created `custom-assets/` directory supporting loose images, nested pack folders, and `.zip` archives.
  - Cross-platform 1-click import automation: `scripts/import-assets.ps1` (PowerShell) and `scripts/manage-assets.sh` (Bash).
  - Built in-browser **Branding & Asset Studio** on `website/` featuring client-side circular cropping, glowing accent rings, live GNOME and SDDM desktop/login mockups, and turnkey JSZip pack export.
- Implemented official **Apex OS Web Portal & Interactive Spin Hub** in [`website/`](./website/):
  - Modern, responsive dark-mode showcase featuring cybernetic aesthetics, glassmorphism, and radiant glowing accents.
  - Interactive **Distribution Matrix** with category filtering across 6 ecosystems (Fedora 44, Arch, Debian 13, Ubuntu LTS, Rocky 9, AlmaLinux 9).
  - In-browser **Terminal & MOTD Simulator** with authentic ANSI colors, system telemetry, and interactive command execution (`motd`, `editions`, `build-iso`, `apex-fetch-model`, `podman ps`, `zramctl`).
  - Interactive **Universal ISO Command Configurator** dynamically generating CLI build commands, verifying ISO9660 Volume ID lengths (`<=32` characters), and providing one-click copy with toast notifications.
  - 4K UHD **Wallpaper Showcase** with interactive Light and Dark mode desktop toggles.
  - Developer **Quickstart Guide** with tabbed copy-paste setup recipes for RPM, Arch, and Debian/Ubuntu build hosts.
- Created dedicated [`kickstarts/`](./kickstarts/) directory for from-scratch, modern kickstart profiles adopting the standardized `<distro>-<version>-<desktop>-custom.ks` pattern.
- Implemented modular server kickstart snippets under [`kickstarts/snippets/`](./kickstarts/snippets/):
  - `server-base-packages.ks`: Headless utilities, diagnostics, and monitoring tools.
  - `server-cockpit.ks`: Cockpit web console, management plugins, and socket activation.
  - `server-containers.ks`: Podman 5 rootless runtime, Buildah, Skopeo, and registries.
  - `server-hardening.ks`: Firewalld server profile, SSH hardening, sysctl security, and authselect.
  - `server-console-branding.ks`: Dynamic pre-login issue banner and interactive login MOTD script.
  - `repos-fedora44.ks`, `repos-rocky9.ks`, and `repos-alma9.ks`: Base and updates repositories.
- Implemented master server kickstart profiles:
  - [`kickstarts/apex-edge-44-server.ks`](./kickstarts/apex-edge-44-server.ks) (Fedora 44 baseline).
  - [`kickstarts/apex-iron-9-server.ks`](./kickstarts/apex-iron-9-server.ks) (Rocky Linux 9 baseline).
  - [`kickstarts/apex-core-9-server.ks`](./kickstarts/apex-core-9-server.ks) (AlmaLinux 9 baseline).
- Archived legacy Fedora 31 kickstarts to [`archive/f31-legacy/`](./archive/f31-legacy/) to preserve theme, font, and application recipes for reference.
- Added comprehensive project [`README.md`](./README.md) detailing architecture, distro matrix, modular kickstart layout, prerequisites, ISO build commands, and QEMU testing workflows.
- Implemented official **Apex OS Branding RPM Specs** in [`rpmbuild/SPECS/`](./rpmbuild/SPECS/):
  - `apex-release.spec`: OS identification, `/etc/os-release`, dynamic `/etc/issue` generator, and interactive SSH login MOTD.
  - `apex-desktop-branding.spec`: Default wallpapers, GNOME wallpaper slideshow XML, and GSettings schema compilation triggers.
  - `apex-kde-branding.spec`: KDE Plasma 6 system info branding (`kcm-about-distrorc`) and global Breeze Dark defaults.
  - `apex-cockpit-branding.spec`: Dark theme styling, vector branding assets, and configuration for Cockpit Web Console.
- Refactored legacy RPM specs for packaging hygiene and FPG compliance:
  - `UbuntuFonts.spec`: Fixed summary, replaced hardcoded paths with RPM macros, added `fc-cache` scriptlets, and proper `%dir` ownership.
  - `set-user-wallpapers.spec`: Removed directory ownership conflict on `%{_sysconfdir}/profile.d/`.
- Created repository and package build automation scripts:
  - [`scripts/update-repo.sh`](./scripts/update-repo.sh): Automates `createrepo_c`, HiDPI AppStream metadata extraction with `appstream-builder`, and repodata injection.
  - [`scripts/build-rpms.sh`](./scripts/build-rpms.sh): Automates source archive packing, `rpmlint` validation, and `rpmbuild` execution.
  - [`scripts/generate-branding-assets.py`](./scripts/generate-branding-assets.py): Python and Pillow pipeline generating SVG vector marks, rendered PNG icons, and 4K UHD Light & Dark wallpapers.
  - [`scripts/build-arch-iso.sh`](./scripts/build-arch-iso.sh): Automated `mkarchiso` build runner for Apex Velocity.
  - [`scripts/build-debian-iso.sh`](./scripts/build-debian-iso.sh): Automated `live-build` runner for Apex Horizon.
  - [`scripts/build-ubuntu-iso.sh`](./scripts/build-ubuntu-iso.sh): Dual-desktop (`--desktop [gnome|kde]`) `live-build` runner for Apex Pulse.
- Implemented complete modular kickstart snippet library (27 snippets) under [`kickstarts/snippets/`](./kickstarts/snippets/):
  - Storage: `storage-btrfs.ks` (modular subvolumes `@`, `@home`, `@var`, `@snapshots`), `storage-lvm.ks` (LVM on XFS), and `storage-live.ks` (squashfs).
  - Runtime & Optimization: `live-base.ks` (`apex-livesys.service`), `live-user.ks` (sudoers/polkit), `zram-swap.ks` (100% RAM zstd swap), `cleanup-minimization.ks` (pruning bloat).
  - Multimedia & Hardware: `multimedia-codecs.ks` (PipeWire, FFmpeg, GStreamer, VA-API), `repos-rpmfusion.ks`, `repos-developer.ks`, `developer-tools.ks`.
  - Desktop Environments: `desktop-gnome.ks`, `desktop-kde.ks` (Plasma 6 Wayland), `desktop-xfce.ks`.
- Implemented **Turnkey Generative AI Suite (ComfyUI)**:
  - `repos-cuda.ks`: NVIDIA official CUDA network repository.
  - `ai-base-packages.ks`: Python dev headers, C/C++ toolchain, FFmpeg, Vulkan/Mesa libraries, `nvtop`.
  - `ai-comfyui-native.ks`: Native systemd service (`comfyui.service`), virtualenv bootstrapper with CUDA/ROCm/CPU autodetection, firewalld service, and desktop launcher.
  - `ai-comfyui-container.ks`: Podman 5 rootless Quadlet with CDI GPU passthrough.
  - `ai-comfyui-models-cache.ks`: Standard model hierarchy and `apex-fetch-model` CLI download utility.
  - [`kickstarts/apex-edge-44-ai-workstation.ks`](./kickstarts/apex-edge-44-ai-workstation.ks): Master AI workstation live kickstart.
- Expanded the Apex OS family to non-RPM foundations:
  - **Apex Velocity**: Arch Linux rolling baseline under [`archiso/apex-velocity/`](./archiso/apex-velocity/) (`profiledef.sh`, `packages.x86_64`, `airootfs/`).
  - **Apex Horizon**: Debian 13 baseline under [`livebuild/apex-horizon/`](./livebuild/apex-horizon/) (`auto/config`, `package-lists/`, `includes.chroot/`).
  - **Apex Pulse**: Ubuntu LTS baseline under [`livebuild/apex-pulse/`](./livebuild/apex-pulse/) and [`livebuild/apex-pulse-kde/`](./livebuild/apex-pulse-kde/) (GNOME & KDE Plasma 6 editions with Flatpak-first & native deb Firefox).
- Established typography hierarchy and GSettings overrides under [`Schemas/Apex/`](./Schemas/Apex/):
  - Interface and desktop: **Inter Variable** (`Inter 10.5` interface, `Inter Semi-Bold 11` titlebar).
  - Terminal and coding: **JetBrains Mono** (`JetBrains Mono 10`).
  - Wallpaper catalogs: `apex-wallpapers.xml` with dual light/dark 4K UHD background switching.

### Changed
- Upgraded Apex Edge baseline from Fedora 41 to **Fedora 44** across all kickstarts, snippets, repository URLs, and project specifications.

### Removed
- Removed obsolete and divergent `flat-*.ks` files (`flat-fedora-live-workstation.ks`, `flat-fedora-live-KDE.ks`, `flat-fedora-live-xfce.ks`).
- Removed legacy adult media spec files (`CindyHope-WebLauncher.spec`, `EroticWallpapers.spec`, `digitaldesire-*.spec`, `inthecrack-*.spec`) and their associated source directories in `rpmbuild/SOURCES/`.

### Planned
- Automated ISO build wrapper script (`scripts/build-iso.sh`) with loop device and disk space checks.
- Scripted local repository and AppStream metadata pipeline (`scripts/update-repo.sh`).
- Password encryption audit replacing plaintext passwords in `.ks` profiles with SHA-512 hashes (`--iscrypted`).
- Kickstart profiles modernized for current Fedora releases (Fedora 44).
- Enterprise Linux live kickstart profiles for Rocky Linux 9 and AlmaLinux 9.
- `.gitattributes` configuration to enforce `LF` line endings across all files.

---

## [0.2.0] - 2026-09-22

### Added
- **Project Guidelines & Rules**:
  - Created [`AGENTS.md`](./AGENTS.md) with comprehensive repository guidelines, kickstart rules, RPM spec standards, desktop theming requirements, and cross-platform encoding policies.
- **Agent Skill Integration**:
  - Implemented the [`fedora-spin-builder`](./.agents/skills/fedora-spin-builder/SKILL.md) workspace skill covering step-by-step procedures for RPM packaging, repository metadata generation with `createrepo_c` and `appstream-builder`, kickstart profile management, ISO builds with `livemedia-creator`, and troubleshooting.
- **Project Management & Documentation**:
  - Added [`TODO.md`](./TODO.md) to track priorities, security hardening, build automation, and desktop environment updates.
  - Added [`CHANGELOG.md`](./CHANGELOG.md) for versioned tracking of project modifications.
  - Added [`docs/modernization-guide.md`](./docs/modernization-guide.md) detailing Fedora 39/40/41 migration paths (DNF 5, `--metalink`, PipeWire, Plasma 6, dark mode wallpaper keys).
  - Archived TrinityCore compilation notes into [`archive/trinitycore-build-notes.txt`](./archive/trinitycore-build-notes.txt) and safely cleaned workspace artifacts (`New Empty File.txt`).
  - Restructured [`Notes.txt`](./Notes.txt) into a developer cheatsheet for GSettings, repository metadata, and ISO creation commands.

---

## [0.1.0] - Initial Spin Baseline

### Added
- **Fedora Live Kickstarts**:
  - Added GNOME Workstation live spin profiles: `f31-fedora-live-workstation.ks` and `f31-fedora-live-workstation-2.ks`.
  - Added KDE Plasma live spin profile: `f31-fedora-live-KDE.ks`.
  - Added XFCE desktop live spin profile: `f31-fedora-live-xfce.ks`.
  - Added pre-flattened standalone kickstarts: `flat-fedora-live-workstation.ks`, `flat-fedora-live-KDE.ks`, and `flat-fedora-live-xfce.ks`.
  - Linked upstream Fedora kickstarts reference tree (`fedora-kickstarts/`).
- **RPM Spec Definitions (`rpmbuild/SPECS/`)**:
  - Added spec file for custom font packaging: `UbuntuFonts.spec`.
  - Added spec files for desktop web launchers and wallpaper bundles: `CindyHope-WebLauncher.spec`, `EroticWallpapers.spec`, `set-user-wallpapers.spec`, and related media package specifications.
- **Desktop Customizations & Schemas**:
  - Added GSettings schema overrides under `Schemas/Fedora/` covering background, screensaver, terminal legacy profiles, and login screen customization.
  - Added schema reference profiles for PopOS and Ubuntu under `Schemas/PopOS/` and `Schemas/Ubuntu/`.
  - Added KDE system info branding configuration: `kcm-about-distrorc`.
  - Added XFCE theming and window management definitions: `xfce-settings.txt`.
- **Documentation**:
  - Documented core `livemedia-creator`, `createrepo_c`, and `appstream-builder` command patterns in `Notes.txt`.
