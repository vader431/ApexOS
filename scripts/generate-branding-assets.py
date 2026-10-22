#!/usr/bin/env python3
"""
Apex OS: Visual Identity & Asset Generation Pipeline
Generates SVG vector marks, desktop wallpapers, and PNG icons.
"""

import os
import math
from PIL import Image, ImageDraw, ImageFont

SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
PROJECT_ROOT = os.path.dirname(SCRIPT_DIR)
ASSET_DIR = os.path.join(PROJECT_ROOT, "rpmbuild", "SOURCES", "apex-branding-1.0")

os.makedirs(ASSET_DIR, exist_ok=True)
os.makedirs(os.path.join(ASSET_DIR, "wallpapers"), exist_ok=True)
os.makedirs(os.path.join(ASSET_DIR, "icons"), exist_ok=True)
os.makedirs(os.path.join(ASSET_DIR, "cockpit"), exist_ok=True)

# ------------------------------------------------------------------------------
# 1. Generate Vector SVGs
# ------------------------------------------------------------------------------

APEX_MARK_SVG = """<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 512 512" width="100%" height="100%">
  <defs>
    <linearGradient id="apexGrad" x1="0%" y1="0%" x2="100%" y2="100%">
      <stop offset="0%" stop-color="#00b4d8" />
      <stop offset="100%" stop-color="#0077b6" />
    </linearGradient>
    <linearGradient id="coreGrad" x1="0%" y1="0%" x2="100%" y2="100%">
      <stop offset="0%" stop-color="#90e0ef" />
      <stop offset="100%" stop-color="#00b4d8" />
    </linearGradient>
  </defs>
  <!-- Outer Delta / Peak -->
  <polygon points="256,48 464,440 376,440 256,220 136,440 48,440" fill="url(#apexGrad)" />
  <!-- Inner Floating Apex Core -->
  <polygon points="256,270 326,400 186,400" fill="url(#coreGrad)" />
</svg>
"""

APEX_FULL_LOGO_SVG = """<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 800 240" width="100%" height="100%">
  <defs>
    <linearGradient id="apexGrad" x1="0%" y1="0%" x2="100%" y2="100%">
      <stop offset="0%" stop-color="#00b4d8" />
      <stop offset="100%" stop-color="#0077b6" />
    </linearGradient>
    <linearGradient id="coreGrad" x1="0%" y1="0%" x2="100%" y2="100%">
      <stop offset="0%" stop-color="#90e0ef" />
      <stop offset="100%" stop-color="#00b4d8" />
    </linearGradient>
  </defs>
  <g transform="translate(40, 20) scale(0.38)">
    <polygon points="256,48 464,440 376,440 256,220 136,440 48,440" fill="url(#apexGrad)" />
    <polygon points="256,270 326,400 186,400" fill="url(#coreGrad)" />
  </g>
  <text x="260" y="145" font-family="-apple-system, BlinkMacSystemFont, 'Inter', 'Segoe UI', sans-serif" font-weight="800" font-size="88" fill="#f8fafc" letter-spacing="4">APEX</text>
  <text x="560" y="145" font-family="-apple-system, BlinkMacSystemFont, 'Inter', 'Segoe UI', sans-serif" font-weight="300" font-size="88" fill="#00b4d8" letter-spacing="4">OS</text>
</svg>
"""

with open(os.path.join(ASSET_DIR, "icons", "apex-mark.svg"), "w", encoding="utf-8") as f:
    f.write(APEX_MARK_SVG)

with open(os.path.join(ASSET_DIR, "icons", "apex-logo.svg"), "w", encoding="utf-8") as f:
    f.write(APEX_FULL_LOGO_SVG)

with open(os.path.join(ASSET_DIR, "cockpit", "logo.svg"), "w", encoding="utf-8") as f:
    f.write(APEX_FULL_LOGO_SVG)

print("SVGs generated successfully.")

# ------------------------------------------------------------------------------
# 2. Render PNG Icons (512x512 and 256x256)
# ------------------------------------------------------------------------------

def draw_apex_icon(size):
    img = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    draw = ImageDraw.Draw(img)

    scale = size / 512.0
    outer_poly = [
        (256 * scale, 48 * scale),
        (464 * scale, 440 * scale),
        (376 * scale, 440 * scale),
        (256 * scale, 220 * scale),
        (136 * scale, 440 * scale),
        (48 * scale, 440 * scale)
    ]
    draw.polygon(outer_poly, fill=(0, 180, 216, 255))

    inner_poly = [
        (256 * scale, 270 * scale),
        (326 * scale, 400 * scale),
        (186 * scale, 400 * scale)
    ]
    draw.polygon(inner_poly, fill=(144, 224, 239, 255))
    return img

icon_512 = draw_apex_icon(512)
icon_512.save(os.path.join(ASSET_DIR, "icons", "apex-logo-512.png"), "PNG")

icon_256 = draw_apex_icon(256)
icon_256.save(os.path.join(ASSET_DIR, "icons", "apex-logo-256.png"), "PNG")
icon_256.save(os.path.join(ASSET_DIR, "icons", "apex-logo.png"), "PNG")

# Also copy to root pixmaps for KDE about
icon_256.save(os.path.join(PROJECT_ROOT, "rpmbuild", "SOURCES", "apex-logo.png"), "PNG")
print("PNG icons rendered successfully.")

# ------------------------------------------------------------------------------
# 3. Generate 4K Desktop Wallpapers (3840x2160)
# ------------------------------------------------------------------------------

def create_dark_wallpaper():
    w, h = 3840, 2160
    img = Image.new("RGB", (w, h), (9, 13, 22))
    draw = ImageDraw.Draw(img)

    # 1. Subtle radial ambient glow in the center
    cx, cy = w // 2, h // 2
    for r in range(900, 0, -10):
        alpha = int(22 * (1 - r / 900))
        color = (9 + alpha // 2, 13 + alpha, 22 + int(alpha * 1.8))
        draw.ellipse([cx - r * 1.6, cy - r, cx + r * 1.6, cy + r], fill=color)

    # 2. Geometric Apex Summit Centerpiece
    scale = 2.2
    ox, oy = cx, cy - 50

    p_top = (ox, oy - 260 * scale)
    p_rb = (ox + 220 * scale, oy + 200 * scale)
    p_lb = (ox - 220 * scale, oy + 200 * scale)
    p_mid = (ox, oy - 20 * scale)
    p_in_rb = (ox + 130 * scale, oy + 200 * scale)
    p_in_lb = (ox - 130 * scale, oy + 200 * scale)

    # Left outer facet
    draw.polygon([p_top, p_mid, p_in_lb, p_lb], fill=(0, 150, 199))
    # Right outer facet (highlighted)
    draw.polygon([p_top, p_rb, p_in_rb, p_mid], fill=(0, 180, 216))

    # Inner core chevron
    ic_top = (ox, oy + 40 * scale)
    ic_rb = (ox + 75 * scale, oy + 170 * scale)
    ic_lb = (ox - 75 * scale, oy + 170 * scale)
    draw.polygon([ic_top, ic_rb, ic_lb], fill=(144, 224, 239))

    # Ambient grid / horizon accents
    grid_y = h - 220
    draw.line([(0, grid_y), (w, grid_y)], fill=(30, 41, 59), width=2)
    draw.line([(cx - 600, grid_y + 40), (cx + 600, grid_y + 40)], fill=(0, 180, 216), width=3)

    return img

def create_light_wallpaper():
    w, h = 3840, 2160
    img = Image.new("RGB", (w, h), (241, 245, 249))
    draw = ImageDraw.Draw(img)

    cx, cy = w // 2, h // 2
    # Ambient soft radial
    for r in range(900, 0, -10):
        factor = (1 - r / 900)
        c_val = int(241 - 10 * factor)
        draw.ellipse([cx - r * 1.6, cy - r, cx + r * 1.6, cy + r], fill=(c_val, c_val + 3, c_val + 8))

    scale = 2.2
    ox, oy = cx, cy - 50

    p_top = (ox, oy - 260 * scale)
    p_rb = (ox + 220 * scale, oy + 200 * scale)
    p_lb = (ox - 220 * scale, oy + 200 * scale)
    p_mid = (ox, oy - 20 * scale)
    p_in_rb = (ox + 130 * scale, oy + 200 * scale)
    p_in_lb = (ox - 130 * scale, oy + 200 * scale)

    # Clean architectural slate facets
    draw.polygon([p_top, p_mid, p_in_lb, p_lb], fill=(30, 41, 59))
    draw.polygon([p_top, p_rb, p_in_rb, p_mid], fill=(15, 23, 42))

    # Cyan accent core
    ic_top = (ox, oy + 40 * scale)
    ic_rb = (ox + 75 * scale, oy + 170 * scale)
    ic_lb = (ox - 75 * scale, oy + 170 * scale)
    draw.polygon([ic_top, ic_rb, ic_lb], fill=(0, 180, 216))

    # Crisp baseline accent
    grid_y = h - 220
    draw.line([(0, grid_y), (w, grid_y)], fill=(203, 213, 225), width=2)
    draw.line([(cx - 600, grid_y + 40), (cx + 600, grid_y + 40)], fill=(0, 119, 182), width=3)

    return img

print("Rendering 4K Dark Wallpaper...")
dark_wp = create_dark_wallpaper()
dark_wp.save(os.path.join(ASSET_DIR, "wallpapers", "apex-default-dark.png"), "PNG")

print("Rendering 4K Light Wallpaper...")
light_wp = create_light_wallpaper()
light_wp.save(os.path.join(ASSET_DIR, "wallpapers", "apex-default-light.png"), "PNG")

print(f"All assets successfully created under: {ASSET_DIR}")
