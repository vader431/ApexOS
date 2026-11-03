# Apex OS Branding, Avatars & Asset Studio Guide

This guide covers how to customize desktop wallpapers, user profile avatars, and visual branding across all Apex OS distributions without requiring manual RPM or DEB packaging steps.

---

## 1. Zero-Packaging Asset Drop-in (`custom-assets/`)

Apex OS includes an automated asset ingestion pipeline located at `custom-assets/`. You can drop raw images, nested folders (packs), or `.zip` archives directly into these folders:

```
custom-assets/
├── avatars/            # Drop profile images here (.png, .svg, .jpg, .webp)
│   ├── Pack1/          # Nested folders are automatically supported
│   │   ├── user1.png
│   │   └── user2.png
│   └── Cyberpunk.zip   # .zip files are automatically extracted during import
└── wallpapers/         # Drop 4K or 1080p desktop backgrounds here
    ├── PackA/
    │   ├── neon-city.png
    │   └── dark-space.png
    └── RetroWave.zip
```

### 1-Click Import Execution
Once you have placed your assets in `custom-assets/`, run the import tool:

**On Windows (PowerShell):**
```powershell
.\scripts\import-assets.ps1
```

**On Linux (Bash):**
```bash
./scripts/manage-assets.sh auto-import
```

### What the Importer Does Automatically:
1. **Archive Extraction**: Unzips any `.zip` archives found in `avatars/` or `wallpapers/`.
2. **Recursive Traversal**: Scans all subdirectories and pack folders.
3. **Format Normalization**: Converts non-standard images to high-quality PNGs, sanitizes file names (lowercase with hyphens), and formats avatars to circular 256×256 pixels.
4. **Multi-Distribution Sync**: Copies the processed assets directly into:
   - RPM build tree: `rpmbuild/SOURCES/apex-branding-1.0/`
   - Arch Linux overlay: `archiso/apex-velocity/airootfs/`
   - Debian overlay: `livebuild/apex-horizon/config/includes.chroot/`
   - Ubuntu GNOME overlay: `livebuild/apex-pulse/config/includes.chroot/`
   - Ubuntu KDE overlay: `livebuild/apex-pulse-kde/config/includes.chroot/`
   - Showcase website: `website/assets/`
5. **Catalog & Spec Updates**: Updates GNOME wallpaper slideshow XML manifests (`apex-wallpapers.xml`) and recompiles schema overrides.

---

## 2. Default Profile Avatars & AccountsService Integration

Apex OS ships with 8 default, high-resolution circular vector and PNG avatars:
- `apex-default.svg` / `.png`: Cyan brand mark on deep slate.
- `apex-cyber-cyan.svg` / `.png`: Cyberpunk electric cyan gradient.
- `apex-matrix-emerald.svg` / `.png`: Hacker emerald terminal glow.
- `apex-neon-violet.svg` / `.png`: Retro synthwave ultraviolet.
- `apex-solar-amber.svg` / `.png`: Solar gold energy core.
- `apex-crimson-red.svg` / `.png`: High-performance crimson racing accent.
- `apex-quantum-blue.svg` / `.png`: Deep quantum sapphire.
- `apex-stealth-slate.svg` / `.png`: Minimalist stealth monochrome.

### How Display Managers Render the Avatar
- **GNOME / GDM**: Loaded via AccountsService at `/var/lib/AccountsService/icons/liveuser` and referenced in `/var/lib/AccountsService/users/liveuser`:
  ```ini
  [User]
  Icon=/var/lib/AccountsService/icons/liveuser
  ```
- **KDE Plasma / SDDM & XFCE / LightDM**: Loaded via `/etc/skel/.face` and `/home/liveuser/.face.icon`.

---

## 3. In-Browser Branding & Asset Studio

For non-developers and visual designers, the project provides a client-side **Asset Studio** integrated directly into the showcase website ([`website/index.html`](../website/index.html)).

### Features:
1. **Interactive Canvas Cropper**:
   - Drag and drop any image (PNG, JPG, SVG, WebP).
   - Real-time zoom and pan with a circular mask preview.
   - Optional glowing accent ring selection (Apex Cyan, Matrix Emerald, Neon Violet, Solar Amber, Crimson Red).
2. **Real-Time Desktop & Login Mockups**:
   - Preview how the avatar and wallpaper will appear on the **GNOME 48 Shell** desktop dock and the **GDM / SDDM** login greeter before building the ISO.
3. **Turnkey `.zip` Export**:
   - Powered by bundled `jszip.min.js`.
   - Packages cropped 256×256 PNGs, vector SVGs, wallpaper manifests, and a pre-generated RPM spec file.
   - Simply drop the exported `.zip` into `custom-assets/` and run the importer!

