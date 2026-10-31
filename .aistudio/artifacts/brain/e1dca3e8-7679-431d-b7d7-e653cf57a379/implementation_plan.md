# RPM Fusion Host Build Dependencies Implementation Plan

Update the 'Build Dependencies' section in both `README.md` and `website/index.html` quickstart guide tabs to include clear, copy-paste instructions for installing and configuring RPM Fusion release packages (`rpmfusion-free-release` and `rpmfusion-nonfree-release`) on the host build system using direct `dnf` package URLs, accompanied by Enterprise Linux 9 (EPEL 9 / RPM Fusion EL9) host setup notes.

---

## User Review & Critical Decisions

> [!IMPORTANT]
> The following choices were confirmed in Phase 1:

- **Target Files**: Update both `README.md` and the interactive web portal (`website/index.html`).
- **Command Syntax**: Use direct `dnf install` URLs for `rpmfusion-free-release` and `rpmfusion-nonfree-release` packages so the build host immediately configures repository definitions and imports GPG keys without needing pre-existing repo files.
- **Enterprise Linux 9 Alignment**: Include clear sub-notes for Rocky Linux 9 / AlmaLinux 9 host preparation using EPEL 9 and RPM Fusion EL9 releases.

---

## 1. Overview & Core Concept

When building custom Apex Edge (Fedora 44 baseline) or Apex Iron/Core (EL9 baseline) live ISO images using `livemedia-creator` (Lorax), the host system requires access to RPM Fusion packages (such as multimedia codecs, FFmpeg, and GPU utilities) during chroot package resolution. Providing direct `dnf` host installation commands ensures seamless first-time ISO builds.

---

## 2. Proposed Documentation & UI Changes

### A. `README.md` (`## 🛠️ Build Prerequisites` Section)
- Update Section `1. Fedora / Enterprise Linux (RPM Targets)` to include direct `dnf install` commands for RPM Fusion Free & Nonfree release packages for Fedora 44 (and EL9 notes).
- Provide copy-paste terminal commands:
  ```bash
  # Install RPM Fusion Free & Non-Free Repositories on Fedora Host:
  sudo dnf install -y \
    https://mirrors.rpmfusion.org/free/fedora/rpmfusion-free-release-$(rpm -E %fedora).noarch.rpm \
    https://mirrors.rpmfusion.org/nonfree/fedora/rpmfusion-nonfree-release-$(rpm -E %fedora).noarch.rpm

  # For Enterprise Linux 9 (Rocky / AlmaLinux) Hosts:
  # sudo dnf install -y epel-release https://mirrors.rpmfusion.org/free/el/rpmfusion-free-release-9.noarch.rpm https://mirrors.rpmfusion.org/nonfree/el/rpmfusion-nonfree-release-9.noarch.rpm
  ```
- Keep existing Lorax, `createrepo_c`, `appstream-builder`, `qemu-system-x86`, and `pykickstart` host dependencies intact.

### B. Interactive Web Portal (`website/index.html`)
- In `section#quickstart` -> tab `qs-fedora` -> Step 1 `Install Build Dependencies`:
  - Expand the code box and instructions to include the direct RPM Fusion release installation command alongside Lorax and build tools.
  - Add inline documentation notes highlighting EL9 EPEL & RPM Fusion host commands.

---

## 3. Technical Architecture & Component Flow

```
┌────────────────────────────────────────────────────────────────────────┐
│                          RPM Fusion Host Setup                         │
└──────────────────────────────────┬─────────────────────────────────────┘
                                   │
               ┌───────────────────┴───────────────────┐
               ▼                                       ▼
 ┌───────────────────────────┐           ┌───────────────────────────┐
 │   README.md Prerequisites │           │  website/index.html (UI)  │
 │  - Direct DNF package URLs│           │  - Step 1 Code Box Update │
 │  - Fedora 44 + EL9 Notes  │           │  - Copy-paste ready setup │
 └───────────────────────────┘           └───────────────────────────┘
```

---

## 4. Verification & Testing Strategy

1. **Build Compilation**: Run `compile_applet` to ensure no syntax errors were introduced in the web app static files.
2. **Visual & Functional Inspection**: Verify that the Quickstart tab in `website/index.html` displays the updated RPM Fusion setup command cleanly with zero visual clipping and working "Copy" button functionality.
3. **Documentation Consistency**: Cross-check `README.md` and `website/index.html` to guarantee identical dependency command syntax.
