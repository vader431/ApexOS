---
name: fedora-spin-builder
description: >-
  Builds, modifies, and troubleshoots custom Fedora Live ISO spins (Workstation/GNOME, KDE, XFCE).
  Use this skill when preparing kickstarts, packaging custom RPMs with rpmbuild, updating local
  repositories with createrepo_c, compiling GSettings schemas, or generating ISO images with livemedia-creator.
---

# Fedora Spin Builder Skill

This skill provides step-by-step procedures for customizing and building Fedora Live ISO spins using `livemedia-creator`, kickstart configurations, custom RPM packages, and desktop environment customizations.

---

## 1. Workflow Overview

```
+-----------------------------------------------------------+
| 1. Package Assets into RPMs (rpmbuild/SPECS/*.spec)       |
+-----------------------------------------------------------+
                              |
                              v
+-----------------------------------------------------------+
| 2. Generate Local Repo & AppStream Metadata (createrepo_c)|
+-----------------------------------------------------------+
                              |
                              v
+-----------------------------------------------------------+
| 3. Configure / Flatten Kickstart (*.ks -> flat-*.ks)      |
+-----------------------------------------------------------+
                              |
                              v
+-----------------------------------------------------------+
| 4. Build Live ISO Image (livemedia-creator --no-virt)     |
+-----------------------------------------------------------+
```

---

## 2. Step-by-Step Procedures

### Step 1: Package Custom Assets with `rpmbuild`
When introducing wallpapers, application launchers, fonts, or configuration scripts:
1. Place source files (e.g. tarballs, images, desktop files) into `rpmbuild/SOURCES/`.
2. Edit or create the `.spec` file in `rpmbuild/SPECS/`.
   - Ensure `BuildArch: noarch` is set for scripts/assets.
   - Use RPM macros (`%{buildroot}`, `%{_datadir}`, `%{_bindir}`).
   - Verify all installed files are enumerated in the `%files` section.
3. Build the binary RPM:
   ```bash
   rpmbuild -ba --define "_topdir $(pwd)/rpmbuild" rpmbuild/SPECS/<package>.spec
   ```
4. Copy the resulting RPMs from `rpmbuild/RPMS/noarch/` into your local repo directory (e.g., `/var/www/html/Extras/`).

### Step 2: Refresh Local Repository Metadata
Update package and AppStream metadata for the local repository:
```bash
# 1. Update RPM repository repodata
sudo createrepo_c --no-database --simple-md-filenames /var/www/html/Extras/

# 2. Build AppStream metadata
sudo appstream-builder \
  --origin=custom-fedora \
  --basename=appstream \
  --cache-dir=/tmp/asb-cache \
  --enable-hidpi \
  --max-threads=1 \
  --min-icon-size=32 \
  --output-dir=/tmp/asb-md \
  --packages-dir=/var/www/html/Extras \
  --temp-dir=/tmp/asb-icons

# 3. Inject AppStream metadata into repodata
sudo modifyrepo_c --no-compress --simple-md-filenames /tmp/asb-md/appstream.xml.gz /var/www/html/Extras/repodata/
sudo modifyrepo_c --no-compress --simple-md-filenames /tmp/asb-md/appstream-icons.tar.gz /var/www/html/Extras/repodata/
```

### Step 3: Kickstart Profile Setup
1. **Desktop Selection (`kickstarts/`)**:
   - GNOME Workstation: `kickstarts/fedora-44-workstation-custom.ks`
   - KDE Plasma: `kickstarts/fedora-44-kde-custom.ks`
   - XFCE: `kickstarts/fedora-44-xfce-custom.ks`
   - Enterprise Linux (EL9): `kickstarts/rocky-el9-workstation-custom.ks`, `kickstarts/alma-el9-workstation-custom.ks`
2. **Schema Overrides & `%post` Hooks**:
   - Ensure GLib schema overrides are placed into `/usr/share/glib-2.0/schemas/`.
   - Always run `glib-compile-schemas /usr/share/glib-2.0/schemas/` in the `%post` block after copying or generating overrides.
   - For XFCE, apply settings via `xfconf-query` or deploy XML files under `/etc/xdg/xfce4/xfconf/xfce-perchannel-xml/`.
   - For KDE, place defaults in `/etc/xdg/kcm-about-distrorc` or `/etc/xdg/kdeglobals`.

### Step 4: Build the Live ISO
Run `livemedia-creator` with the appropriate parameters on a Fedora / EL build host:

```bash
# Permissive SELinux is recommended when running with --no-virt
sudo setenforce 0

sudo livemedia-creator \
  --ks kickstarts/fedora-44-workstation-custom.ks \
  --no-virt \
  --resultdir ~/ISO \
  --project "Fedora-Workstation-Live" \
  --make-iso \
  --volid "Fedora-WS-44" \
  --iso-only \
  --iso-name "Fedora-Workstation-Live-44-$(date +'%d.%m.%Y')_x86_64.iso" \
  --releasever 44 \
  --title "Fedora-Workstation-Live"
```

---

## 3. Verification & Troubleshooting

### Verification Checklist
- [ ] **Line Endings**: Verify kickstarts and spec files use LF:
  ```bash
  file <filename> | grep -v 'CRLF'
  ```
- [ ] **Kickstart Syntax**: Validate with `ksvalidator`:
  ```bash
  ksvalidator <filename.ks>
  ```
- [ ] **ISO Creation Success**: Check `~/ISO` for the generated `.iso` and verify logs in `~/ISO/livemedia.log` and `~/ISO/program.log`.

### Common Failure Modes & Solutions
1. **Loop Device Exhaustion**:
   - *Symptom*: `losetup: cannot find an unused loop device`.
   - *Fix*: Free loop devices with `sudo losetup -D` or increase loop device pool (`max_loop=64` kernel parameter).
2. **Disk Space in `/var/tmp`**:
   - *Symptom*: `No space left on device` during squashfs or filesystem creation.
   - *Fix*: Mount a dedicated partition with at least 25GB free space on `/var/tmp`.
3. **GSettings Schema Invalidation**:
   - *Symptom*: Live desktop fails to apply background or theme overrides.
   - *Fix*: Ensure key names and enum values match installed schemas, and verify `glib-compile-schemas` was executed in `%post`.
