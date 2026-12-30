#!/usr/bin/env python3
"""Builds the official Steam + itch.io store capsule kit and comic word pop PNGs.

All capsules use the verified cel-shaded key art paired with the crisp
transparent title.png logo, strictly adhering to Steamworks 2025/2026
capsule dimensions and safe-zone typography guidelines.
"""

import math
import os
from pathlib import Path
from PIL import Image, ImageDraw, ImageFilter, ImageFont

ROOT = Path(__file__).resolve().parents[1]
STORE_DIR = ROOT / "assets" / "store"
UI_DIR = ROOT / "assets" / "ui"
TITLE_LOGO = UI_DIR / "title.png"
FONT_PATH = ROOT / "assets" / "fonts" / "Jua-Regular.ttf"

ART_WIDE = Path(os.environ.get("KEY_ART_WIDE", str(STORE_DIR / "key_art_wide.png")))
ART_VERT = Path(os.environ.get("KEY_ART_VERT", str(STORE_DIR / "key_art_vertical.png")))

INK = (39, 25, 52, 255)
PAPER = (255, 248, 229, 255)
YELLOW = (255, 205, 57, 255)
MINT = (95, 225, 176, 255)
CORAL = (255, 121, 102, 255)
SKY = (121, 206, 255, 255)


def cover_crop(img: Image.Image, target_w: int, target_h: int, anchor_x: float = 0.5, anchor_y: float = 0.5) -> Image.Image:
    src_w, src_h = img.size
    scale = max(target_w / src_w, target_h / src_h)
    nw, nh = int(round(src_w * scale)), int(round(src_h * scale))
    resized = img.resize((nw, nh), Image.Resampling.LANCZOS)
    x0 = int(round((nw - target_w) * anchor_x))
    y0 = int(round((nh - target_h) * anchor_y))
    x0 = max(0, min(nw - target_w, x0))
    y0 = max(0, min(nh - target_h, y0))
    return resized.crop((x0, y0, x0 + target_w, y0 + target_h)).convert("RGBA")


def paste_logo_with_shadow(canvas: Image.Image, logo: Image.Image, target_w: int, cx: int, cy: int, rot_deg: float = -3.0) -> None:
    aspect = logo.height / logo.width
    lw = target_w
    lh = int(round(lw * aspect))
    scaled = logo.resize((lw, lh), Image.Resampling.LANCZOS)
    if abs(rot_deg) > 0.01:
        scaled = scaled.rotate(rot_deg, resample=Image.Resampling.BICUBIC, expand=True)
    # Soft warm-plum drop shadow so logo stays razor-readable even at 462x174
    alpha = scaled.getchannel("A")
    shadow = Image.new("RGBA", scaled.size, (39, 25, 52, 0))
    shadow.putalpha(alpha.point(lambda a: int(a * 0.55)))
    shadow = shadow.filter(ImageFilter.GaussianBlur(radius=max(3, lw // 80)))
    x = int(cx - scaled.width // 2)
    y = int(cy - scaled.height // 2)
    canvas.alpha_composite(shadow, (x + max(2, lw // 110), y + max(4, lw // 70)))
    canvas.alpha_composite(scaled, (x, y))


def add_subtle_left_glow(canvas: Image.Image, width_frac: float = 0.52, strength: float = 0.28) -> None:
    w, h = canvas.size
    overlay = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    px = overlay.load()
    max_x = max(1, int(w * width_frac))
    for x in range(max_x):
        t = 1.0 - (x / max_x)
        a = int(255 * strength * (t * t))
        for y in range(h):
            px[x, y] = (255, 244, 214, a)
    canvas.alpha_composite(overlay)


def build_capsules() -> None:
    STORE_DIR.mkdir(parents=True, exist_ok=True)
    wide = Image.open(ART_WIDE).convert("RGBA")
    vert = Image.open(ART_VERT).convert("RGBA")
    logo = Image.open(TITLE_LOGO).convert("RGBA")

    # Save clean raw key arts inside assets/store for press kit & hero use
    wide.convert("RGB").save(STORE_DIR / "key_art_wide.png", optimize=True)
    vert.convert("RGB").save(STORE_DIR / "key_art_vertical.png", optimize=True)

    # 1. Steam Header Capsule (920x430)
    hdr = cover_crop(wide, 920, 430, anchor_x=0.68, anchor_y=0.38)
    add_subtle_left_glow(hdr, 0.54, 0.30)
    paste_logo_with_shadow(hdr, logo, target_w=465, cx=262, cy=218, rot_deg=-3.2)
    hdr.convert("RGB").save(STORE_DIR / "header_capsule_920x430.png", optimize=True)

    # 2. Steam Main Capsule (1232x706)
    main = cover_crop(wide, 1232, 706, anchor_x=0.62, anchor_y=0.45)
    add_subtle_left_glow(main, 0.52, 0.25)
    paste_logo_with_shadow(main, logo, target_w=600, cx=345, cy=325, rot_deg=-3.0)
    main.convert("RGB").save(STORE_DIR / "main_capsule_1232x706.png", optimize=True)

    # 3. Steam Small Capsule (462x174) — extra-bold logo legibility with clear middle-alien face
    small = cover_crop(wide, 462, 174, anchor_x=0.78, anchor_y=0.22)
    add_subtle_left_glow(small, 0.58, 0.40)
    paste_logo_with_shadow(small, logo, target_w=252, cx=136, cy=89, rot_deg=-2.5)
    small.convert("RGB").save(STORE_DIR / "small_capsule_462x174.png", optimize=True)

    # 4. Steam Vertical / Library Capsule (600x900) — crisp breathing room above the fedora
    vc = cover_crop(vert, 600, 900, anchor_x=0.5, anchor_y=0.5)
    paste_logo_with_shadow(vc, logo, target_w=468, cx=300, cy=138, rot_deg=-2.8)
    vc.convert("RGB").save(STORE_DIR / "vertical_capsule_600x900.png", optimize=True)

    # 5. Steam Library Hero (3840x1240) — NO TEXT per Steamworks spec
    hero = cover_crop(wide, 3840, 1240, anchor_x=0.55, anchor_y=0.26)
    hero.convert("RGB").save(STORE_DIR / "library_hero_3840x1240.png", optimize=True)

    # 6. itch.io Cover Image (630x500, landscape 1.26:1) — use wide art so all 3 aliens & clerk shine cleanly
    itch = cover_crop(wide, 630, 500, anchor_x=0.64, anchor_y=0.45)
    add_subtle_left_glow(itch, 0.56, 0.26)
    paste_logo_with_shadow(itch, logo, target_w=345, cx=192, cy=155, rot_deg=-3.2)
    itch.convert("RGB").save(STORE_DIR / "itch_cover_630x500.png", optimize=True)

    for p in sorted(STORE_DIR.glob("*.png")):
        im = Image.open(p)
        print(f"Store asset {p.name:30s} {im.size[0]:4d}x{im.size[1]:4d} ({p.stat().st_size // 1024:4d} KB)")


def draw_starburst(draw: ImageDraw.ImageDraw, cx: float, cy: float, rx: float, ry: float, spikes: int, inner_ratio: float, fill, outline, width: int) -> None:
    pts = []
    for i in range(spikes * 2):
        ang = (i / (spikes * 2)) * math.tau - math.pi * 0.5
        r_mul = 1.0 if i % 2 == 0 else inner_ratio
        # Slight playful irregularity
        jitter = 1.0 + 0.06 * math.sin(i * 2.7)
        pts.append((cx + math.cos(ang) * rx * r_mul * jitter, cy + math.sin(ang) * ry * r_mul * jitter))
    draw.polygon(pts, fill=fill)
    draw.line(pts + [pts[0]], fill=outline, width=width, joint="curve")


def build_comic_pops() -> None:
    """Pre-render crisp comic onomatopoeia PNG stickers (2x supersampled) so Godot renders text identically on all OS."""
    specs = [
        ("pop_bonk.png", "BONK!", YELLOW, PAPER, (255, 84, 70, 255), -6.0, 11),
        ("pop_whoa.png", "WHOA!", SKY, PAPER, YELLOW, 5.0, 10),
        ("pop_splat.png", "SPLAT!", CORAL, YELLOW, PAPER, -5.0, 12),
        ("pop_pop.png", "POP!", CORAL, YELLOW, PAPER, 5.5, 9),
        ("pop_nice.png", "NICE!", MINT, PAPER, YELLOW, -4.0, 12),
    ]
    font_file = str(FONT_PATH) if FONT_PATH.exists() else "/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf"
    for fname, word, outer_col, inner_col, text_col, angle, spikes in specs:
        W, H = 512, 320  # 2x supersample -> downscale to 256x160
        im = Image.new("RGBA", (W, H), (0, 0, 0, 0))
        dr = ImageDraw.Draw(im)
        # Hard comic drop shadow behind burst
        draw_starburst(dr, W * 0.5 + 8, H * 0.52 + 12, W * 0.43, H * 0.42, spikes, 0.72, INK, INK, 10)
        # Outer colored burst + thick #271934 ink border
        draw_starburst(dr, W * 0.5, H * 0.5, W * 0.43, H * 0.42, spikes, 0.72, outer_col, INK, 16)
        # Inner cream/yellow highlight burst
        draw_starburst(dr, W * 0.5, H * 0.5, W * 0.34, H * 0.31, spikes, 0.76, inner_col, inner_col, 2)

        # Render tilted bold comic word on separate layer
        txt_layer = Image.new("RGBA", (W, H), (0, 0, 0, 0))
        tdr = ImageDraw.Draw(txt_layer)
        fsize = 114 if len(word) <= 4 else (98 if len(word) <= 5 else 88)
        font = ImageFont.truetype(font_file, fsize)
        bbox = tdr.textbbox((0, 0), word, font=font, stroke_width=18)
        tw = bbox[2] - bbox[0]
        th = bbox[3] - bbox[1]
        tx = (W - tw) * 0.5 - bbox[0]
        ty = (H - th) * 0.5 - bbox[1] - 4
        # Ink extrusion shadow
        tdr.text((tx + 5, ty + 8), word, font=font, fill=INK, stroke_width=18, stroke_fill=INK)
        # Main bold comic letter
        tdr.text((tx, ty), word, font=font, fill=text_col, stroke_width=16, stroke_fill=INK)
        txt_rot = txt_layer.rotate(angle, resample=Image.Resampling.BICUBIC)
        im.alpha_composite(txt_rot)

        out = im.resize((256, 160), Image.Resampling.LANCZOS)
        out_path = UI_DIR / fname
        out.save(out_path, optimize=True)
        print(f"Comic pop {out_path.name:18s} 256x160 ({out_path.stat().st_size // 1024:3d} KB)")


def main() -> None:
    build_capsules()
    build_comic_pops()


if __name__ == "__main__":
    main()
