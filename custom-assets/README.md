# Apex OS: Custom Assets Drop-In Folder

You do **NOT** need to edit RPM `.spec` files, Debian control files, XML catalogs, or packaging scripts!
Simply drop your image files here and run the import command.

---

## 📁 How It Works

### 1. Adding Profile Pictures / Avatars
- Drop your pictures (PNG, JPG, or WebP) into:
  `custom-assets/avatars/`
- Example names: `my-avatar.png`, `neon-cyber.jpg`
- If you want an image to be the **default profile picture** for all new users, name it `default.png` (or `liveuser.png`).
- Images are automatically center-cropped and formatted as 256×256 anti-aliased circles with transparent corners.

### 2. Adding Wallpapers
- Drop your wallpapers (PNG, JPG, or WebP) into:
  `custom-assets/wallpapers/`
- Example names: `cyber-city-dark.png`, `minimal-mountains.jpg`
- Wallpapers are automatically added to the GNOME Settings catalog (`apex-wallpapers.xml`) and staged for all spins.

### 3. Subdirectories & Pack Folders (Fully Supported!)
You can organize wallpapers or avatars into **nested pack folders** or drop entire **ZIP archives**:
- **Wallpapers in folders**:
  `custom-assets/wallpapers/PackX/cyberpunk.png`
  `custom-assets/wallpapers/Nature/Mountains/sunset.jpg`
  - The pack name automatically namespaces the file: e.g. `PackX - Cyberpunk` and `Nature - Mountains - Sunset` in the GNOME Backgrounds UI!
- **Avatars in folders**:
  `custom-assets/avatars/AnimePack/character1.png`
  `custom-assets/avatars/Robots/bot.png`
- **ZIP Archives**: Drop `PackX.zip` directly into `custom-assets/wallpapers/` or `custom-assets/avatars/` — the script automatically unzips it into a subfolder and imports everything!

---

## ⚡ How to Import Your Images

### From Windows PowerShell:
```powershell
.\scripts\import-assets.ps1
```

### From Linux Bash:
```bash
./scripts/manage-assets.sh auto-import
```

### Or tell Antigravity in chat:
> *"I added new images into custom-assets, please import them!"*

---

## 🤖 What the System Does Automatically:
1. Resizes, circular-masks, and optimizes the images.
2. Injects wallpapers into the GNOME background settings XML catalog.
3. Packages them into the Fedora / EL9 RPM source tree and refreshes `apex-branding-1.0.tar.gz`.
4. Deploys them into the Debian, Ubuntu, and Arch Linux live build overlays (`airootfs` and `includes.chroot`).
5. Updates the showcase website assets in `website/assets/`.

