# Fedora Spin Modernization Guide (Fedora 31 -> Fedora 41/44)

This guide documents the technical differences, deprecated syntax, package group changes, and migration steps for updating the kickstart profiles in this repository from Fedora 30/31 to modern Fedora releases (Fedora 41 through 44).

---

## 1. Summary of Major Changes

| Category | Fedora 30 / 31 (Legacy) | Fedora 41 - 44 (Modern) | Impact / Action Needed |
| :--- | :--- | :--- | :--- |
| **Package Manager** | DNF 4 / Yum | DNF 5 default across all editions | Modern commands handle `--repofrompath` and faster repodata parsing. |
| **Repository Mirrors** | `--mirrorlist=https://...` | `--metalink=https://...` | Replace `--mirrorlist` with `--metalink` for integrity and speed. |
| **Authentication** | `auth --useshadow --passalgo=sha512` | `authselect` command (`authselect select ...`) | Anaconda deprecated `auth`; use `authselect` or configure in `%post`. |
| **Audio Subsystem** | PulseAudio | PipeWire + WirePlumber | Remove `pulseaudio-*` dependencies; include `pipewire`, `wireplumber`. |
| **Filesystem Default** | ext4 | Btrfs (with zram swap) | Live images can remain squashfs/ext4 or use btrfs for installed targets. |
| **KDE Plasma Version**| Plasma 5 (X11 default) | Plasma 6 (Wayland default in F40+) | Package groups updated; SDDM runs under Wayland. |
| **GNOME Theme Keys** | `picture-uri` only | `picture-uri` + `picture-uri-dark` | Update GSettings overrides to set both keys for dark mode support. |
| **Font Packaging** | Legacy noto packages | Font Packaging 2.0 (`*-fonts` split) | Audit font package lists (`google-noto-sans-vf-fonts`, etc.). |

---

## 2. Kickstart Syntax & Directive Updates

### A. Repositories (Metalink vs Mirrorlist)
Modern Fedora kickstarts prefer `--metalink` rather than `--mirrorlist` to ensure cryptographically verified metadata:

```kickstart
# Modern Fedora 40/41 Repository Directives
repo --name="fedora" --metalink="https://mirrors.fedoraproject.org/metalink?repo=fedora-$releasever&arch=$basearch"
repo --name="updates" --metalink="https://mirrors.fedoraproject.org/metalink?repo=updates-released-f$releasever&arch=$basearch"

# Third-party repositories
repo --name="google-chrome" --baseurl="https://dl.google.com/linux/chrome/rpm/stable/x86_64"
repo --name="Visual-Studio-Code" --baseurl="https://packages.microsoft.com/yumrepos/vscode"
```

### B. Authentication
The legacy directive:
```kickstart
auth --useshadow --passalgo=sha512 # DEPRECATED in modern Anaconda
```
Should be replaced by invoking `authselect` in `%post`:
```kickstart
%post
authselect select minimal --force
%end
```

### C. Password Security
Avoid plaintext `--password=...` entries. Generate encrypted hashes:
```bash
# Generate SHA-512 crypt hash
python3 -c 'import crypt, getpass; print(crypt.crypt(getpass.getpass(), crypt.mksalt(crypt.METHOD_SHA512)))'
```
Use the hash in your kickstart:
```kickstart
rootpw --iscrypted $6$rounds=5000$saltsalt$encryptedhashstring...
user --name=customuser --groups=wheel --iscrypted --password=$6$rounds=5000$...
```

---

## 3. Desktop Environment Package Groups

### GNOME Workstation
- **Product Environment**: `@workstation-product-environment`
- **Core Groups**:
  - `@base-x`
  - `@gnome-desktop`
  - `@core`
  - `@standard`
- **Audio & Media**: Ensure `pipewire-pulseaudio` is used instead of legacy `pulseaudio`.

### KDE Plasma (Fedora 40+ with Plasma 6)
- **Product Environment**: `@kde-desktop-environment`
- **Core Groups**:
  - `@kde-desktop`
  - `@kde-apps`
  - `@kde-media`
- **Display Manager**: `sddm` (Wayland backend enabled by default).

### XFCE
- **Product Environment**: `@xfce-desktop-environment`
- **Core Groups**:
  - `@xfce-desktop`
  - `@xfce-apps`
  - `@xfce-media`
- **Display Manager**: `lightdm` with `lightdm-gtk-greeter`.

---

## 4. GSettings Overrides Modernization (GNOME 42+)

In modern GNOME, users can toggle between Light and Dark styles. If only `picture-uri` is set, dark mode will fall back to default wallpapers.

Update `10_org.gnome.desktop.background.fedora.gschema.override` to:

```ini
[org.gnome.desktop.background]
picture-uri='file:///usr/share/backgrounds/default.jpg'
picture-uri-dark='file:///usr/share/backgrounds/default-dark.jpg'
picture-options='zoom'

[org.gnome.desktop.screensaver]
picture-uri='file:///usr/share/backgrounds/default.jpg'

[org.gnome.desktop.interface]
color-scheme='prefer-dark'
```

---

## 5. Live Media Creation Commands for Modern Fedora

When invoking `livemedia-creator` for Fedora 44:

```bash
sudo setenforce 0

sudo livemedia-creator \
  --ks kickstarts/fedora-44-workstation-custom.ks \
  --no-virt \
  --resultdir ~/ISO-F44 \
  --project "Fedora Workstation Custom" \
  --make-iso \
  --volid "Fedora-WS-44" \
  --iso-only \
  --iso-name "Fedora-Workstation-Live-44-$(date +'%Y%m%d')_x86_64.iso" \
  --releasever 44 \
  --title "Fedora Workstation Live 44"
```
