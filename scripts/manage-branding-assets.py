#!/usr/bin/env python3
"""
Apex OS: Unified Branding Asset Management Tool
Manage, add, and synchronize avatars, profile pictures, and wallpapers across
Fedora, Enterprise Linux, Debian, Ubuntu, and Arch Linux spins.

Usage:
  python scripts/manage-branding-assets.py list
  python scripts/manage-branding-assets.py add-avatar <image_file> [--name <name>] [--default]
  python scripts/manage-branding-assets.py add-wallpaper <image_file> [--name <name>] [--mode dark|light]
  python scripts/manage-branding-assets.py sync
"""

import sys
import os
import shutil
import argparse
import zipfile
import xml.etree.ElementTree as ET
from PIL import Image, ImageDraw, ImageOps

SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
PROJECT_ROOT = os.path.dirname(SCRIPT_DIR)
BRANDING_SRC = os.path.join(PROJECT_ROOT, "rpmbuild", "SOURCES", "apex-branding-1.0")
FACES_DIR = os.path.join(BRANDING_SRC, "faces")
WALLPAPERS_DIR = os.path.join(BRANDING_SRC, "wallpapers")
XML_CATALOG = os.path.join(WALLPAPERS_DIR, "apex-wallpapers.xml")
WEBSITE_ASSETS = os.path.join(PROJECT_ROOT, "website", "assets")
CUSTOM_ASSETS_DIR = os.path.join(PROJECT_ROOT, "custom-assets")

OVERLAY_TARGETS = [
    os.path.join(PROJECT_ROOT, "archiso", "apex-velocity", "airootfs"),
    os.path.join(PROJECT_ROOT, "livebuild", "apex-horizon", "config", "includes.chroot"),
    os.path.join(PROJECT_ROOT, "livebuild", "apex-pulse", "config", "includes.chroot"),
    os.path.join(PROJECT_ROOT, "livebuild", "apex-pulse-kde", "config", "includes.chroot"),
]

def ensure_directories():
    os.makedirs(FACES_DIR, exist_ok=True)
    os.makedirs(WALLPAPERS_DIR, exist_ok=True)
    os.makedirs(os.path.join(WEBSITE_ASSETS, "avatars"), exist_ok=True)
    os.makedirs(os.path.join(WEBSITE_ASSETS, "wallpapers"), exist_ok=True)

def slugify(text):
    return "".join(c if c.isalnum() or c in "-_" else "-" for c in text.lower()).strip("-")

def list_assets():
    print("==================================================================")
    print(" Apex OS: Visual Assets Catalog")
    print("==================================================================")
    
    print("\n--- User Profile Avatars / Faces (/usr/share/pixmaps/faces/) ---")
    if os.path.exists(FACES_DIR):
        faces = [f for f in os.listdir(FACES_DIR) if f.endswith(".png")]
        for face in sorted(faces):
            p = os.path.join(FACES_DIR, face)
            size_kb = os.path.getsize(p) / 1024
            is_def = " [DEFAULT]" if face in ("default.png", "apex-default.png") else ""
            print(f"  • {face:<28} ({size_kb:>5.1f} KB){is_def}")
    else:
        print("  (No faces directory found)")

    print("\n--- Desktop Wallpapers (/usr/share/backgrounds/apex/) ---")
    if os.path.exists(WALLPAPERS_DIR):
        walls = [w for w in os.listdir(WALLPAPERS_DIR) if w.endswith(".png")]
        for wall in sorted(walls):
            p = os.path.join(WALLPAPERS_DIR, wall)
            size_kb = os.path.getsize(p) / 1024
            print(f"  • {wall:<28} ({size_kb:>7.1f} KB)")
    else:
        print("  (No wallpapers directory found)")

    print("==================================================================")

def add_avatar(image_path, name=None, is_default=False):
    ensure_directories()
    if not os.path.exists(image_path):
        print(f"Error: Image '{image_path}' not found.", file=sys.stderr)
        sys.exit(1)

    base_name = os.path.splitext(os.path.basename(image_path))[0]
    slug = slugify(name or base_name)
    if not slug.startswith("apex-"):
        slug = f"apex-avatar-{slug}"

    print(f"Processing avatar from: {image_path}")
    print(f"Target identifier:      {slug}")

    # Load and square-crop
    img = Image.open(image_path).convert("RGBA")
    w, h = img.size
    min_dim = min(w, h)
    left = (w - min_dim) // 2
    top = (h - min_dim) // 2
    img = img.crop((left, top, left + min_dim, top + min_dim))

    # Resize to 1024x1024 for supersampling
    img = img.resize((1024, 1024), Image.Resampling.LANCZOS)

    # Circular mask
    mask = Image.new("L", (1024, 1024), 0)
    draw_mask = ImageDraw.Draw(mask)
    draw_mask.ellipse([16, 16, 1008, 1008], fill=255)

    circular = Image.new("RGBA", (1024, 1024), (0, 0, 0, 0))
    circular.paste(img, (0, 0), mask=mask)

    # Add subtle accent ring
    draw_circ = ImageDraw.Draw(circular)
    draw_circ.ellipse([16, 16, 1008, 1008], outline=(0, 180, 216, 220), width=12)

    # Downsample to standard 256x256
    final_avatar = circular.resize((256, 256), Image.Resampling.LANCZOS)

    dest_png = os.path.join(FACES_DIR, f"{slug}.png")
    final_avatar.save(dest_png, "PNG")
    print(f"[OK] Saved avatar to: {dest_png}")

    # Copy to website assets
    web_png = os.path.join(WEBSITE_ASSETS, "avatars", f"{slug}.png")
    final_avatar.save(web_png, "PNG")

    if is_default:
        default_png = os.path.join(FACES_DIR, "default.png")
        liveuser_png = os.path.join(FACES_DIR, "liveuser.png")
        final_avatar.save(default_png, "PNG")
        final_avatar.save(liveuser_png, "PNG")
        print("[OK] Set as active default avatar (default.png & liveuser.png)")

    sync_overlays()

def add_wallpaper(image_path, name=None, mode="dark"):
    ensure_directories()
    if not os.path.exists(image_path):
        print(f"Error: Wallpaper '{image_path}' not found.", file=sys.stderr)
        sys.exit(1)

    base_name = os.path.splitext(os.path.basename(image_path))[0]
    slug = slugify(name or base_name)
    if not slug.startswith("apex-"):
        slug = f"apex-{slug}"

    print(f"Processing wallpaper: {image_path}")
    print(f"Target identifier:   {slug}")

    img = Image.open(image_path).convert("RGB")
    dest_png = os.path.join(WALLPAPERS_DIR, f"{slug}.png")
    img.save(dest_png, "PNG")
    print(f"[OK] Saved wallpaper to: {dest_png}")

    # Copy to website assets
    web_png = os.path.join(WEBSITE_ASSETS, "wallpapers", f"{slug}.png")
    img.save(web_png, "PNG")

    # Update XML Catalog
    display_title = name or base_name.replace("-", " ").title()
    update_gnome_xml_catalog(display_title, dest_png, mode)
    sync_overlays()

def update_gnome_xml_catalog(display_name, image_path, mode):
    filename = f"/usr/share/backgrounds/apex/{os.path.basename(image_path)}"
    
    xml_header = '<?xml version="1.0" encoding="UTF-8"?>\n<!DOCTYPE wallpapers SYSTEM "gnome-wp-list.dtd">\n<wallpapers>\n'
    entry = f"""  <wallpaper deleted="false">
    <name>{display_name}</name>
    <filename>{filename}</filename>
    <filename-dark>{filename}</filename-dark>
    <options>zoom</options>
    <shade_type>solid</shade_type>
    <pcolor>#1a1b26</pcolor>
    <scolor>#1a1b26</scolor>
  </wallpaper>
"""
    if os.path.exists(XML_CATALOG):
        with open(XML_CATALOG, "r", encoding="utf-8") as f:
            content = f.read()
        if filename not in content:
            content = content.replace("</wallpapers>", f"{entry}</wallpapers>")
            with open(XML_CATALOG, "w", encoding="utf-8") as f:
                f.write(content)
            print(f"[OK] Added '{display_name}' to GNOME wallpapers catalog: {XML_CATALOG}")
    else:
        with open(XML_CATALOG, "w", encoding="utf-8") as f:
            f.write(f"{xml_header}{entry}</wallpapers>\n")
        print(f"[OK] Created GNOME wallpapers catalog: {XML_CATALOG}")

def sync_overlays():
    print("\nSynchronizing assets across build overlays...")

    # 1. Update tarball for rpmbuild
    sources_dir = os.path.dirname(BRANDING_SRC)
    tarball = os.path.join(sources_dir, "apex-branding-1.0.tar.gz")
    try:
        shutil.make_archive(os.path.join(sources_dir, "apex-branding-1.0"), "gztar", sources_dir, "apex-branding-1.0")
        print(f"[OK] Refreshed RPM source tarball: {tarball}")
    except Exception as e:
        print(f"Notice: Tarball generation: {e}")

    # 2. Deploy to Debian/Ubuntu and Arch overlays
    for overlay in OVERLAY_TARGETS:
        if not os.path.exists(os.path.dirname(overlay)):
            continue
        
        # Deploy pixmaps faces
        faces_target = os.path.join(overlay, "usr", "share", "pixmaps", "faces")
        os.makedirs(faces_target, exist_ok=True)
        for face_file in os.listdir(FACES_DIR):
            src = os.path.join(FACES_DIR, face_file)
            shutil.copy2(src, os.path.join(faces_target, face_file))

        # Deploy /etc/skel/.face default avatar
        skel_target = os.path.join(overlay, "etc", "skel")
        os.makedirs(skel_target, exist_ok=True)
        def_face = os.path.join(FACES_DIR, "default.png")
        if os.path.exists(def_face):
            shutil.copy2(def_face, os.path.join(skel_target, ".face"))
            shutil.copy2(def_face, os.path.join(skel_target, ".face.icon"))

        # Deploy wallpapers
        walls_target = os.path.join(overlay, "usr", "share", "backgrounds", "apex")
        os.makedirs(walls_target, exist_ok=True)
        for wall_file in os.listdir(WALLPAPERS_DIR):
            if wall_file.endswith(".png"):
                shutil.copy2(os.path.join(WALLPAPERS_DIR, wall_file), os.path.join(walls_target, wall_file))

        print(f"[OK] Synchronized assets -> {overlay}")

    print("[OK] Multi-distribution branding sync complete!")

def auto_import():
    ensure_directories()
    custom_avatars = os.path.join(CUSTOM_ASSETS_DIR, "avatars")
    custom_wallpapers = os.path.join(CUSTOM_ASSETS_DIR, "wallpapers")
    
    found_any = False
    valid_img_exts = (".png", ".jpg", ".jpeg", ".webp")

    # Helper: Auto-extract any .zip archives found in custom-assets
    def extract_zips(base_dir):
        if not os.path.exists(base_dir):
            return
        for root, dirs, files in os.walk(base_dir):
            for fname in files:
                if fname.lower().endswith(".zip"):
                    zip_path = os.path.join(root, fname)
                    pack_name = os.path.splitext(fname)[0]
                    target_extract = os.path.join(root, pack_name)
                    print(f"[Extracting ZIP Archive] {fname} -> {pack_name}/")
                    try:
                        with zipfile.ZipFile(zip_path, 'r') as zf:
                            zf.extractall(target_extract)
                        os.remove(zip_path)
                    except Exception as e:
                        print(f"Warning: Failed to extract {fname}: {e}")

    extract_zips(custom_avatars)
    extract_zips(custom_wallpapers)

    # 1. Process custom avatars recursively (supports subfolders like avatars/PackA/...)
    if os.path.exists(custom_avatars):
        for root, dirs, files in os.walk(custom_avatars):
            for fname in sorted(files):
                if fname.lower().endswith(valid_img_exts):
                    found_any = True
                    fpath = os.path.join(root, fname)
                    rel_dir = os.path.relpath(root, custom_avatars)
                    base_stem = os.path.splitext(fname)[0]
                    is_def = base_stem.lower() in ("default", "liveuser")

                    if rel_dir == ".":
                        name = base_stem
                    else:
                        pack_prefix = rel_dir.replace(os.sep, " - ")
                        name = f"{pack_prefix} - {base_stem}"

                    print(f"[Importing Avatar] {name} ({fpath})...")
                    add_avatar(fpath, name=name, is_default=is_def)

    # 2. Process custom wallpapers recursively (supports subfolders like wallpapers/PackX/...)
    if os.path.exists(custom_wallpapers):
        for root, dirs, files in os.walk(custom_wallpapers):
            for fname in sorted(files):
                if fname.lower().endswith(valid_img_exts):
                    found_any = True
                    fpath = os.path.join(root, fname)
                    rel_dir = os.path.relpath(root, custom_wallpapers)
                    base_stem = os.path.splitext(fname)[0]
                    mode = "light" if "light" in fname.lower() else "dark"

                    if rel_dir == ".":
                        name = base_stem.replace("-", " ").replace("_", " ").title()
                    else:
                        pack_prefix = rel_dir.replace(os.sep, " - ")
                        clean_stem = base_stem.replace("-", " ").replace("_", " ").title()
                        name = f"{pack_prefix} - {clean_stem}"

                    print(f"[Importing Wallpaper] {name} [{mode}] ({fpath})...")
                    add_wallpaper(fpath, name=name, mode=mode)

    if not found_any:
        print("No new images found in custom-assets/avatars/ or custom-assets/wallpapers/.")
        print("Tip: Subdirectories (e.g. wallpapers/PackX/) and .zip archives are supported!")
        print("Simply drop your folders or images there and run this command again!")
    else:
        sync_overlays()
        print("[OK] All custom assets imported and synchronized across all Linux spins!")

def main():
    parser = argparse.ArgumentParser(description="Apex OS Visual Asset & Identity Manager")
    subparsers = parser.add_subparsers(dest="command")

    # list
    subparsers.add_parser("list", help="List all installed branding assets")

    # auto-import
    subparsers.add_parser("auto-import", help="Automatically import all files dropped in custom-assets/")

    # add-avatar
    avatar_p = subparsers.add_parser("add-avatar", help="Add a new profile picture / avatar")
    avatar_p.add_argument("file", help="Path to input avatar image")
    avatar_p.add_argument("--name", help="Display name or identifier")
    avatar_p.add_argument("--default", action="store_true", help="Set as system default avatar")

    # add-wallpaper
    wall_p = subparsers.add_parser("add-wallpaper", help="Add a new desktop wallpaper")
    wall_p.add_argument("file", help="Path to input wallpaper image")
    wall_p.add_argument("--name", help="Display title")
    wall_p.add_argument("--mode", choices=["dark", "light"], default="dark", help="Color scheme category")

    # sync
    subparsers.add_parser("sync", help="Synchronize assets across RPM, DEB, and Arch build trees")

    args = parser.parse_args()

    if args.command == "list" or not args.command:
        list_assets()
    elif args.command == "auto-import":
        auto_import()
    elif args.command == "add-avatar":
        add_avatar(args.file, args.name, args.default)
    elif args.command == "add-wallpaper":
        add_wallpaper(args.file, args.name, args.mode)
    elif args.command == "sync":
        sync_overlays()

if __name__ == "__main__":
    main()
