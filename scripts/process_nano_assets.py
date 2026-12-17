#!/usr/bin/env python3
"""
Converts the Nano Banana 3 generated macOS App Icon JPEG (on white backdrop)
into a pixel-exact transparent-background macOS squircle 1024x1024 PNG + AppIcon.icns,
and converts the Hero Visual into assets/HeroVisual.png.
"""
import os
import sys
import subprocess
from pathlib import Path

try:
    from PIL import Image, ImageDraw, ImageFilter
except ImportError:
    print("Pillow not installed; installing or using CoreGraphics fallback...")
    sys.exit(2)

ROOT = Path(__file__).resolve().parent.parent
ASSETS = ROOT / "assets"
ASSETS.mkdir(parents=True, exist_ok=True)

ICON_SRC = Path(sys.argv[1])
HERO_SRC = Path(sys.argv[2])

# 1. Process App Icon: find exact bounding box of the dark squircle inside white canvas
img = Image.open(ICON_SRC).convert("RGBA")
w, h = img.size
px = img.load()

# Find bounding box where pixel is noticeably darker than pure white backdrop
min_x, min_y, max_x, max_y = w, h, 0, 0
for y in range(h):
    for x in range(w):
        r, g, b, _ = px[x, y]
        # Dark obsidian icon border is < 160 brightness (ignores soft outer white shadow > 220)
        if (r + g + b) / 3.0 < 140:
            if x < min_x: min_x = x
            if y < min_y: min_y = y
            if x > max_x: max_x = x
            if y > max_y: max_y = y

# Slight inward trim (3px) to completely avoid any white anti-aliasing halo at edge
trim = 3
crop_box = (min_x + trim, min_y + trim, max_x - trim + 1, max_y - trim + 1)
squircle_crop = img.crop(crop_box)

# Standard macOS icon geometry: 824x824 squircle centered on 1024x1024 transparent canvas
canvas_size = 1024
icon_size = 824
inset = (canvas_size - icon_size) // 2
corner_radius = 185  # Authentic macOS Big Sur / Sonoma / Sequoia squircle radius

squircle_resized = squircle_crop.resize((icon_size, icon_size), Image.Resampling.LANCZOS)

# Build smooth antialiased rounded-rect mask at 4x supersampling
ss = 4
mask_hi = Image.new("L", (icon_size * ss, icon_size * ss), 0)
draw_hi = ImageDraw.Draw(mask_hi)
draw_hi.rounded_rectangle(
    [0, 0, icon_size * ss - 1, icon_size * ss - 1],
    radius=corner_radius * ss,
    fill=255
)
mask = mask_hi.resize((icon_size, icon_size), Image.Resampling.LANCZOS)

# Compose onto 1024x1024 transparent canvas with subtle authentic macOS drop shadow
final_canvas = Image.new("RGBA", (canvas_size, canvas_size), (0, 0, 0, 0))

shadow_layer = Image.new("RGBA", (canvas_size, canvas_size), (0, 0, 0, 0))
shadow_mask = Image.new("L", (canvas_size, canvas_size), 0)
shadow_mask.paste(mask, (inset, inset + 16))
shadow_fill = Image.new("RGBA", (canvas_size, canvas_size), (0, 0, 0, 96))
shadow_layer.paste(shadow_fill, (0, 0), shadow_mask)
shadow_layer = shadow_layer.filter(ImageFilter.GaussianBlur(radius=22))
final_canvas = Image.alpha_composite(final_canvas, shadow_layer)

icon_layer = Image.new("RGBA", (canvas_size, canvas_size), (0, 0, 0, 0))
icon_layer.paste(squircle_resized, (inset, inset), mask)
final_canvas = Image.alpha_composite(final_canvas, icon_layer)

out_png = ASSETS / "AppIcon-1024.png"
final_canvas.save(out_png, "PNG")
print(f"Saved transparent macOS AppIcon: {out_png} (detected bbox={crop_box})")

# 2. Build .icns via iconutil
iconset = ASSETS / "AppIcon.iconset"
if iconset.exists():
    subprocess.run(["rm", "-rf", str(iconset)], check=True)
iconset.mkdir()

sizes = [
    (16, "icon_16x16.png"),
    (32, "icon_16x16@2x.png"),
    (32, "icon_32x32.png"),
    (64, "icon_32x32@2x.png"),
    (128, "icon_128x128.png"),
    (256, "icon_128x128@2x.png"),
    (256, "icon_256x256.png"),
    (512, "icon_256x256@2x.png"),
    (512, "icon_512x512.png"),
    (1024, "icon_512x512@2x.png"),
]
for sz, name in sizes:
    resized = final_canvas.resize((sz, sz), Image.Resampling.LANCZOS)
    resized.save(iconset / name, "PNG")

icns_out = ASSETS / "AppIcon.icns"
subprocess.run(["iconutil", "-c", "icns", str(iconset), "-o", str(icns_out)], check=True)
subprocess.run(["rm", "-rf", str(iconset)], check=True)
print(f"Built Apple ICNS: {icns_out}")

# 3. Convert HeroVisual to crisp 1024x1024 PNG
hero = Image.open(HERO_SRC).convert("RGBA").resize((1024, 1024), Image.Resampling.LANCZOS)
hero_out = ASSETS / "HeroVisual.png"
hero.save(hero_out, "PNG")
print(f"Saved HeroVisual PNG: {hero_out}")
