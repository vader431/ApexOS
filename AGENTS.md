# Project Rules & Guidelines: Custom Fedora Spins

## 1. Project Overview & Scope
This repository houses configuration, kickstart profiles, custom RPM packaging specifications, and desktop schema overrides for generating customized Live ISO Spins under the **Apex OS** family:
- **Apex Edge**: Fedora 44 baseline (Workstation [GNOME 48/50], KDE Plasma 6, XFCE, and Server [Cockpit, Podman 5, Btrfs]).
- **Apex Iron**: Rocky Linux 9 enterprise baseline (Workstation [GNOME 40], XFCE, and Enterprise Server [LVM/XFS, KVM Virtualization]).
- **Apex Core**: AlmaLinux 9 community enterprise baseline (Workstation [GNOME 40], XFCE, and Cloud/Compute Server).
- **Apex Velocity**: Arch Linux rolling baseline (Workstation [GNOME 48], Calamares installer, PipeWire, built with `archiso`).
- **Apex Horizon**: Debian 13 baseline (Workstation [GNOME 48], Calamares installer, built with `live-build`).
- **Apex Pulse**: Ubuntu LTS baseline (Workstation [GNOME 48 & KDE Plasma 6/Wayland], Flatpak-first & native deb Firefox, Calamares installer, built with `live-build`).

The live and server images are constructed using `livemedia-creator` (part of Lorax) for RPM targets, `mkarchiso` for Arch targets, and `live-build` for Debian and Ubuntu targets.

---

## 2. Repository Structure & Key Components

- **Kickstart Profiles (`kickstarts/`)**:
  - Structured profiles adhering to `<distro>-<release>-<desktop>-custom.ks` (e.g. `fedora-44-workstation-custom.ks`, `fedora-44-kde-custom.ks`, `rocky-el9-workstation-custom.ks`).
  - `snippets/`: Reusable, modular kickstart include files for storage, branding, codecs, and services.
  - `archive/f31-legacy/`: Archived legacy F31 kickstart profiles kept for recipe and package reference.
  - `fedora-kickstarts/`: Submodule/reference tree of upstream Fedora kickstarts.
- **Archiso Profiles (`archiso/`)**:
  - `apex-velocity/`: Arch Linux rolling release profile definitions (`profiledef.sh`, `packages.x86_64`, `airootfs/`).
- **Live-Build Profiles (`livebuild/`)**:
  - `apex-horizon/`: Debian 13 Trixie profile definitions (`auto/config`, `package-lists/`, `includes.chroot/`).
  - `apex-pulse/`: Ubuntu LTS Noble/Resolute GNOME profile definitions (`auto/config`, `package-lists/`, `archives/`, `includes.chroot/`).
  - `apex-pulse-kde/`: Ubuntu LTS Noble/Resolute KDE Plasma profile definitions (`auto/config`, `package-lists/`, `archives/`, `includes.chroot/`).
- **RPM Packaging (`rpmbuild/`)**:
  - `SPECS/`: RPM `.spec` files for custom assets (wallpapers, web launchers, fonts, scripts).
  - `SOURCES/`, `BUILD/`, `RPMS/`, `SRPMS/`: Standard RPM build trees.
- **Desktop Schema Overrides (`Schemas/`)**:
  - GLib/dconf `.gschema.override` files for desktop background, screensaver, terminal profile, and GDM login branding.
- **Build Scripts (`scripts/`)**:
  - `build-iso.sh`: Universal Fedora/EL image builder.
  - `build-arch-iso.sh`: Arch Linux / Apex Velocity image builder (`mkarchiso`).
  - `build-debian-iso.sh`: Debian / Apex Horizon image builder (`live-build`).
  - `build-ubuntu-iso.sh`: Ubuntu LTS / Apex Pulse image builder (`live-build`).
  - `build-rpms.sh` & `update-repo.sh`: RPM asset packaging and AppStream repo maintenance.

---

## 3. Kickstart (`.ks`) Development Rules

1. **Syntax & Directives**:
   - Maintain clear separation between kickstart directives, `%packages`, and `%post` blocks.
   - Explicitly define package groups with `@` (e.g. `@base-x`, `@workstation-product-environment`, `@kde-desktop`).
   - Explicitly exclude unwanted default packages using `-<package_name>`.
2. **Post-Installation Scripts (`%post`)**:
   - Distinguish `%post` (runs chrooted inside the target root filesystem) from `%post --nochroot` (runs in the host/installer environment).
   - Always run `glib-compile-schemas /usr/share/glib-2.0/schemas/` in `%post` whenever adding or modifying `.gschema.override` files.
   - All shell scripts embedded in `%post` blocks must be valid POSIX/Bash with clean heredocs (`cat > /path/to/file << 'EOF'`).
   - Set proper file permissions explicitly (`chmod 755` for executables/profile scripts, `chmod 644` for configs/schemas).
3. **Password Security**:
   - Avoid plain-text passwords in committed kickstarts. Prefer encrypted hashes (e.g., `rootpw --iscrypted $6$...` or `user --iscrypted ...`).
4. **Flattening Kickstarts**:
   - When generating standalone `flat-*.ks` files from modular includes, use `ksflatten`:
     ```bash
     ksflatten -c <input.ks> -o <flat-output.ks>
     ```

---

## 4. RPM Packaging (`rpmbuild/`) Standards

1. **Spec File Conventions**:
   - Store all `.spec` files in `rpmbuild/SPECS/`.
   - Include standard preamble tags: `Name`, `Version`, `Release`, `Summary`, `License`, and `BuildArch: noarch` for assets/scripts.
   - Use RPM macros (`%{buildroot}`, `%{_datadir}`, `%{_bindir}`, `%{_sysconfdir}`) instead of hardcoded paths.
   - In `%install`, use `install -D -p -m <mode> <source> %{buildroot}<target>` to preserve timestamps and guarantee directory creation.
   - In `%files`, explicitly list all installed files or directories to prevent unpackaged file build failures (`Installed (but unpackaged) file(s) found`).
2. **Local Repository & Metadata Generation**:
   - Generate repository metadata:
     ```bash
     sudo createrepo_c --no-database --simple-md-filenames /var/www/html/Extras/
     ```
   - Generate and compress AppStream metadata:
     ```bash
     sudo appstream-builder --origin=<company_or_origin> --basename=appstream \
       --cache-dir=/tmp/asb-cache --enable-hidpi --max-threads=1 --min-icon-size=32 \
       --output-dir=/tmp/asb-md --packages-dir=/var/www/html/Extras --temp-dir=/tmp/asb-icons

     sudo modifyrepo_c --no-compress --simple-md-filenames /tmp/asb-md/appstream.xml.gz /var/www/html/Extras/repodata/
     sudo modifyrepo_c --no-compress --simple-md-filenames /tmp/asb-md/appstream-icons.tar.gz /var/www/html/Extras/repodata/
     ```

---

## 5. Desktop Environment & Theming Guidelines

1. **GNOME / GDM**:
   - Place schema overrides in `/usr/share/glib-2.0/schemas/` with appropriate numerical prefixes (e.g., `10_org.gnome.desktop.background.fedora.gschema.override`).
   - Validate keys and enum values against upstream schema definitions prior to deployment.
2. **KDE Plasma**:
   - Place global defaults under `/etc/xdg/` (e.g., `kcm-about-distrorc`, `kdeglobals`, `plasmarc`).
3. **XFCE**:
   - Use `xfconf-query` commands or default XML channel configs in `/etc/xdg/xfce4/xfconf/xfce-perchannel-xml/`.

---

## 6. ISO Build Workflow (`livemedia-creator`)

When initiating an ISO build, invoke `livemedia-creator` with the established **Apex OS** project conventions:

```bash
# Example: Apex Edge (Fedora 44 Workstation)
sudo livemedia-creator \
  --ks kickstarts/apex-edge-44-workstation.ks \
  --no-virt \
  --resultdir ~/ISO \
  --project "Apex Edge Workstation" \
  --make-iso \
  --volid "APEX-EDGE-44-WS" \
  --iso-only \
  --iso-name "Apex-Edge-Workstation-Live-44-$(date +'%d.%m.%Y')_x86_64.iso" \
  --releasever 44 \
  --title "Apex Edge Workstation Live"
```

- Ensure volume IDs remain **<= 32 characters** (e.g. `APEX-EDGE-44-WS`, `APEX-EDGE-44-SRV`, `APEX-IRON-9-SRV`, `APEX-CORE-9-SRV`).
- Ensure sufficient disk space and loop device availability on the Linux build host (`/var/tmp` and `resultdir`).
- Run `setenforce 0` or ensure permissive SELinux if building with `--no-virt` on a host system that may block chrooted mount operations.

---

## 7. Cross-Platform & File Encoding Rules

- **Line Endings (CRITICAL)**:
  - Even though this workspace resides on a Windows drive (`e:\WindowsPowerShell\...`), all files destined for Linux execution (`.ks`, `.spec`, `.sh`, `.override`, `.xml`, `.rc`) **MUST use UNIX line endings (`LF`, `\n`)**.
  - Never commit files with Windows CRLF endings into `%post` blocks or shell scripts, as `\r` causes silent failure or syntax errors in Linux shells.
- **Encoding**:
  - All files must be saved with UTF-8 encoding without BOM.
- **Pathing**:
  - Always use POSIX forward slashes (`/`) in scripts, kickstarts, and spec files.
