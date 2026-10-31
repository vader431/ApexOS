#!/usr/bin/env python3
"""
Apex OS: Default Profile Pictures & Avatar Generation Engine
Generates 256x256 circular anti-aliased avatars and SVG vector faces
for GDM, GNOME Settings, SDDM, LightDM, and /etc/skel/.face
"""

import os
import math
from PIL import Image, ImageDraw, ImageFilter

SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
PROJECT_ROOT = os.path.dirname(SCRIPT_DIR)
FACES_DIR = os.path.join(PROJECT_ROOT, "rpmbuild", "SOURCES", "apex-branding-1.0", "faces")
WEBSITE_AVATARS_DIR = os.path.join(PROJECT_ROOT, "website", "assets", "avatars")

os.makedirs(FACES_DIR, exist_ok=True)
os.makedirs(WEBSITE_AVATARS_DIR, exist_ok=True)

AVATAR_THEMES = [
    {
        "id": "apex-default",
        "name": "Apex Flagship",
        "primary": (0, 180, 216),      # Cyan
        "secondary": (144, 224, 239),   # Light Cyan
        "glow": (0, 119, 182),          # Deep Cyan
        "is_default": True
    },
    {
        "id": "apex-cyber-cyan",
        "name": "Cyber Cyan",
        "primary": (0, 245, 212),       # Bright Turquoise
        "secondary": (155, 246, 255),   # Pastel Cyan
        "glow": (0, 187, 249),
        "is_default": False
    },
    {
        "id": "apex-neon-violet",
        "name": "Neon Violet",
        "primary": (114, 9, 183),       # Deep Purple
        "secondary": (181, 23, 158),    # Neon Violet
        "glow": (76, 201, 240),
        "is_default": False
    },
    {
        "id": "apex-matrix-emerald",
        "name": "Matrix Emerald",
        "primary": (16, 185, 129),      # Emerald Green
        "secondary": (110, 231, 183),   # Mint
        "glow": (5, 150, 105),
        "is_default": False
    },
    {
        "id": "apex-solar-amber",
        "name": "Solar Amber",
        "primary": (245, 158, 11),      # Amber
        "secondary": (252, 211, 77),    # Golden
        "glow": (217, 119, 6),
        "is_default": False
    },
    {
        "id": "apex-crimson-red",
        "name": "Sentinel Crimson",
        "primary": (239, 68, 68),       # Crimson Red
        "secondary": (252, 165, 165),   # Coral
        "glow": (185, 28, 28),
        "is_default": False
    },
    {
        "id": "apex-stealth-slate",
        "name": "Stealth Slate",
        "primary": (100, 116, 139),     # Slate Grey
        "secondary": (203, 213, 225),   # Titanium White
        "glow": (51, 65, 85),
        "is_default": False
    },
    {
        "id": "apex-quantum-blue",
        "name": "Quantum Blue",
        "primary": (59, 130, 246),      # Electric Blue
        "secondary": (147, 197, 253),   # Ice Blue
        "glow": (29, 78, 216),
        "is_default": False
    }
]

def render_avatar_hi_res(theme, target_size=256):
    """
    Renders high-resolution (1024x1024) avatar with ambient backdrop,
    circular mask, glowing outer ring, and vector chevron, then downsamples
    to target_size (256x256) via LANCZOS filter for smooth anti-aliasing.
    """
    canvas_size = target_size * 4  # 1024x1024
    img = Image.new("RGBA", (canvas_size, canvas_size), (0, 0, 0, 0))
    draw = ImageDraw.Draw(img)

    cx, cy = canvas_size // 2, canvas_size // 2
    outer_radius = (canvas_size // 2) - 16

    # 1. Dark radial gradient backdrop within circle
    for r in range(outer_radius, 0, -8):
        factor = (1.0 - (r / outer_radius))
        # Deep dark blue-black gradient
        base_r = int(10 + 15 * factor)
        base_g = int(14 + 20 * factor)
        base_b = int(24 + 35 * factor)
        draw.ellipse([cx - r, cy - r, cx + r, cy + r], fill=(base_r, base_g, base_b, 255))

    # 2. Glowing outer accent ring
    p_color = theme["primary"]
    ring_thickness = 18
    for i in range(ring_thickness):
        alpha = int(255 * (1.0 - (i / ring_thickness) * 0.5))
        r = outer_radius - i
        draw.ellipse([cx - r, cy - r, cx + r, cy + r], outline=(p_color[0], p_color[1], p_color[2], alpha), width=2)

    # 3. Inner ambient glow near the emblem
    glow_color = theme["glow"]
    glow_radius = int(canvas_size * 0.32)
    for r in range(glow_radius, 0, -12):
        alpha = int(35 * (1.0 - (r / glow_radius)))
        draw.ellipse([cx - r, cy - r + 30, cx + r, cy + r + 30], fill=(glow_color[0], glow_color[1], glow_color[2], alpha))

    # 4. Geometric Apex Emblem (Delta Peak + Inner Core)
    scale = canvas_size / 512.0
    ox, oy = cx, cy - 25 * scale

    # Outer Peak Facets
    p_top = (ox, oy - 140 * scale)
    p_rb = (ox + 130 * scale, oy + 120 * scale)
    p_lb = (ox - 130 * scale, oy + 120 * scale)
    p_mid = (ox, oy - 15 * scale)
    p_in_rb = (ox + 75 * scale, oy + 120 * scale)
    p_in_lb = (ox - 75 * scale, oy + 120 * scale)

    # Left darker facet
    left_color = (
        max(0, int(p_color[0] * 0.75)),
        max(0, int(p_color[1] * 0.75)),
        max(0, int(p_color[2] * 0.75)),
        255
    )
    draw.polygon([p_top, p_mid, p_in_lb, p_lb], fill=left_color)

    # Right brighter facet
    draw.polygon([p_top, p_rb, p_in_rb, p_mid], fill=(p_color[0], p_color[1], p_color[2], 255))

    # Inner Core Chevron (Lighter secondary highlight)
    s_color = theme["secondary"]
    ic_top = (ox, oy + 20 * scale)
    ic_rb = (ox + 45 * scale, oy + 95 * scale)
    ic_lb = (ox - 45 * scale, oy + 95 * scale)
    draw.polygon([ic_top, ic_rb, ic_lb], fill=(s_color[0], s_color[1], s_color[2], 255))

    # 5. Circular clipping mask
    mask = Image.new("L", (canvas_size, canvas_size), 0)
    mask_draw = ImageDraw.Draw(mask)
    mask_draw.ellipse([cx - outer_radius, cy - outer_radius, cx + outer_radius, cy + outer_radius], fill=255)

    result = Image.new("RGBA", (canvas_size, canvas_size), (0, 0, 0, 0))
    result.paste(img, (0, 0), mask=mask)

    # Downsample to target size with Lanczos filter for smooth edges
    final_img = result.resize((target_size, target_size), Image.Resampling.LANCZOS)
    return final_img

def generate_svg_avatar(theme):
    p = theme["primary"]
    s = theme["secondary"]
    p_hex = f"#{p[0]:02x}{p[1]:02x}{p[2]:02x}"
    s_hex = f"#{s[0]:02x}{s[1]:02x}{s[2]:02x}"

    svg = f"""<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 256 256" width="100%" height="100%">
  <defs>
    <radialGradient id="bgGrad" cx="50%" cy="50%" r="50%">
      <stop offset="0%" stop-color="#1e293b" />
      <stop offset="100%" stop-color="#090d16" />
    </radialGradient>
    <linearGradient id="facetGrad" x1="0%" y1="0%" x2="100%" y2="100%">
      <stop offset="0%" stop-color="{p_hex}" />
      <stop offset="100%" stop-color="{s_hex}" />
    </linearGradient>
    <clipPath id="circleClip">
      <circle cx="128" cy="128" r="120" />
    </clipPath>
  </defs>
  <circle cx="128" cy="128" r="120" fill="url(#bgGrad)" stroke="{p_hex}" stroke-width="4" />
  <g clip-path="url(#circleClip)">
    <!-- Ambient Horizon -->
    <circle cx="128" cy="140" r="70" fill="{p_hex}" opacity="0.15" />
    <!-- Outer Delta Facets -->
    <polygon points="128,58 63,188 100,188 128,120" fill="{p_hex}" opacity="0.8" />
    <polygon points="128,58 193,188 156,188 128,120" fill="url(#facetGrad)" />
    <!-- Inner Floating Apex Core -->
    <polygon points="128,138 105,176 151,176" fill="{s_hex}" />
  </g>
</svg>
"""
    return svg

def main():
    print("=== Apex OS Default Avatar Generation Engine ===")
    print(f"Target Faces Directory:   {FACES_DIR}")
    print(f"Website Assets Directory: {WEBSITE_AVATARS_DIR}")

    for theme in AVATAR_THEMES:
        theme_id = theme["id"]
        name = theme["name"]
        print(f"Generating avatar: {theme_id} ({name})...")

        # 1. Render PNG Avatar (256x256)
        avatar_img = render_avatar_hi_res(theme, 256)
        png_path = os.path.join(FACES_DIR, f"{theme_id}.png")
        avatar_img.save(png_path, "PNG")

        # Copy to website assets for browser showcase
        web_png_path = os.path.join(WEBSITE_AVATARS_DIR, f"{theme_id}.png")
        avatar_img.save(web_png_path, "PNG")

        # 2. Render SVG Vector Avatar
        svg_content = generate_svg_avatar(theme)
        svg_path = os.path.join(FACES_DIR, f"{theme_id}.svg")
        with open(svg_path, "w", encoding="utf-8") as f:
            f.write(svg_content)
        web_svg_path = os.path.join(WEBSITE_AVATARS_DIR, f"{theme_id}.svg")
        with open(web_svg_path, "w", encoding="utf-8") as f:
            f.write(svg_content)

        # 3. If default, also create default.png and liveuser.png
        if theme.get("is_default"):
            avatar_img.save(os.path.join(FACES_DIR, "default.png"), "PNG")
            avatar_img.save(os.path.join(FACES_DIR, "liveuser.png"), "PNG")
            with open(os.path.join(FACES_DIR, "default.svg"), "w", encoding="utf-8") as f:
                f.write(svg_content)

    print("\n[OK] All 8 default avatars generated successfully in PNG and SVG formats!")

if __name__ == "__main__":
    main()
