"""
Generate authentic Japanese Ukiyo-e / Sumi-e / Gold Maki-e Inno Setup 6 artwork:
  - wizard_side.bmp  (328x628, 24-bit BMP — high-DPI modern Welcome/Finish vertical woodblock art)
  - wizard_small.bmp (110x110, 24-bit BMP — ornate Urushi + Gold-Leaf + Vermilion Hanko header crest)
  - Copy okami.ico into godot_remaster/installer/
"""
from pathlib import Path
import math
import shutil
import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageEnhance

ROOT = Path(__file__).resolve().parents[2]
INST_DIR = ROOT / "godot_remaster" / "installer"
INST_DIR.mkdir(parents=True, exist_ok=True)


def make_washi_noise(h: int, w: int, seed: int = 42) -> np.ndarray:
    rng = np.random.default_rng(seed)
    coarse = rng.normal(0.0, 1.0, (h // 4 + 1, w // 4 + 1)).astype(np.float32)
    coarse_img = Image.fromarray(np.clip((coarse * 40 + 128), 0, 255).astype(np.uint8)).resize((w, h), Image.BILINEAR)
    fine = rng.normal(0.0, 1.0, (h, w)).astype(np.float32)
    return ((np.asarray(coarse_img, dtype=np.float32) - 128.0) / 128.0) * 0.6 + fine * 0.18


def draw_seigaiha_pattern(draw: ImageDraw.ImageDraw, x0: int, y0: int, x1: int, y1: int, color, radius: int = 18):
    step_x = radius * 2
    step_y = radius // 2 + 2
    row = 0
    for cy in range(y0 - radius, y1 + radius * 2, step_y):
        offset = radius if (row % 2 == 1) else 0
        for cx in range(x0 - radius + offset, x1 + radius * 2, step_x):
            for r in (radius, int(radius * 0.68), int(radius * 0.36)):
                draw.arc([cx - r, cy - r, cx + r, cy + r], start=200, end=340, fill=color, width=1)
        row += 1


def draw_kazarikanagu_corner(draw: ImageDraw.ImageDraw, cx: int, cy: int, sx: int, sy: int, gold, dark):
    """Draw traditional Japanese brass corner bracket (kazarikanagu)."""
    arm = 26
    t = 4
    # Outer L bracket
    pts = [
        (cx, cy),
        (cx + sx * arm, cy),
        (cx + sx * (arm - 5), cy + sy * t),
        (cx + sx * t, cy + sy * t),
        (cx + sx * t, cy + sy * (arm - 5)),
        (cx, cy + sy * arm),
    ]
    draw.polygon(pts, fill=gold)
    # Inner lotus notch
    x_a, x_b = sorted((cx + sx * 6, cx + sx * 12))
    y_a, y_b = sorted((cy + sy * 6, cy + sy * 12))
    draw.rectangle([x_a, y_a, x_b, y_b], outline=gold, width=1)
    x_c, x_d = sorted((cx + sx * 7, cx + sx * 11))
    y_c, y_d = sorted((cy + sy * 7, cy + sy * 11))
    draw.ellipse([x_c, y_c, x_d, y_d], fill=dark, outline=gold)


def build_wizard_side():
    W, H = 328, 628
    # Base gradient: Deep Hiroshige indigo twilight -> vermilion dusk -> dark urushi lacquer bottom
    yy = np.linspace(0.0, 1.0, H, dtype=np.float32)[:, None]
    xx = np.linspace(0.0, 1.0, W, dtype=np.float32)[None, :]

    r = np.zeros((H, W), dtype=np.float32)
    g = np.zeros((H, W), dtype=np.float32)
    b = np.zeros((H, W), dtype=np.float32)

    # Twilight stops
    for ch_arr, stops in [
        (r, [(0.0, 18), (0.28, 52), (0.50, 186), (0.64, 218), (0.76, 36), (1.0, 14)]),
        (g, [(0.0, 20), (0.28, 36), (0.50, 74),  (0.64, 128), (0.76, 22), (1.0, 12)]),
        (b, [(0.0, 56), (0.28, 86), (0.50, 62),  (0.64, 68),  (0.76, 32), (1.0, 18)]),
    ]:
        ys = [s[0] for s in stops]
        vs = [s[1] for s in stops]
        ch_arr[:] = np.interp(yy[:, 0], ys, vs)[:, None]

    # Glowing Imperial Setting Sun behind Mt. Fuji
    sun_x, sun_y = 0.50, 0.37
    dist_sun = np.sqrt(((xx - sun_x) * (W / H)) ** 2 + (yy - sun_y) ** 2)
    sun_disc = np.clip((0.155 - dist_sun) / 0.012, 0.0, 1.0)
    sun_halo = np.exp(-dist_sun * 5.2) * 0.65
    r = np.clip(r + sun_halo * 160 + sun_disc * 210, 0, 255)
    g = np.clip(g + sun_halo * 95  + sun_disc * 120, 0, 255)
    b = np.clip(b + sun_halo * 28  + sun_disc * 35,  0, 255)

    # Subtle washi paper texture
    noise = make_washi_noise(H, W, 1337) * 9.0
    rgb = np.stack([np.clip(r + noise, 0, 255), np.clip(g + noise, 0, 255), np.clip(b + noise, 0, 255)], axis=-1).astype(np.uint8)
    img = Image.fromarray(rgb, mode="RGB").convert("RGBA")

    # Blend subtle Kitsune & Oni art medallions if present!
    overlay = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    od = ImageDraw.Draw(overlay)

    # Subtle gold seigaiha wave filigree in upper sky & bottom lacquer base
    draw_seigaiha_pattern(od, 10, 12, W - 10, 175, (232, 192, 108, 28), radius=20)
    draw_seigaiha_pattern(od, 10, 485, W - 10, H - 12, (232, 192, 108, 36), radius=18)

    # Distant indigo mountains + iconic snow-capped Mt. Fuji silhouette
    fuji_pts = [
        (0, 405), (38, 376), (82, 342), (122, 294), (148, 246),
        (164, 241), (180, 246), (206, 294), (246, 342), (290, 376), (W, 405),
        (W, 470), (0, 470)
    ]
    od.polygon(fuji_pts, fill=(24, 24, 52, 245))
    # Fuji snow cap (woodblock jagged snow ridges!)
    snow_pts = [
        (148, 246), (164, 241), (180, 246), (195, 274),
        (184, 278), (174, 268), (164, 284), (154, 270), (144, 280), (134, 274)
    ]
    od.polygon(snow_pts, fill=(250, 236, 212, 235))
    # Warm sunset rim on Fuji slopes
    od.line([(82, 342), (122, 294), (148, 246), (164, 241), (180, 246), (206, 294), (246, 342)], fill=(250, 186, 112, 165), width=2)

    # Foreground dark pine foothills + water reflection strip
    od.polygon([(0, 422), (76, 388), (142, 424), (205, 398), (272, 382), (W, 418), (W, 495), (0, 495)], fill=(18, 16, 28, 255))
    # Hokusai golden water shimmer lines
    for wy in range(446, 488, 7):
        wspan = int(68 - (wy - 446) * 0.9)
        od.line([(W // 2 - wspan, wy), (W // 2 + wspan, wy)], fill=(242, 178, 86, 125), width=2)

    # Monumental Vermilion Torii Gate silhouette in center!
    cx = W // 2
    vermilion = (206, 42, 32, 255)
    vermilion_hi = (242, 82, 56, 255)
    ink = (16, 10, 18, 255)
    gold = (224, 180, 92, 255)

    # Pillars (slight inward korobi taper)
    od.polygon([(cx - 56, 466), (cx - 42, 466), (cx - 46, 314), (cx - 58, 314)], fill=vermilion, outline=ink)
    od.polygon([(cx + 42, 466), (cx + 56, 466), (cx + 58, 314), (cx + 46, 314)], fill=vermilion, outline=ink)
    # Stone pedestal bases
    od.rectangle([cx - 61, 452, cx - 39, 470], fill=(42, 40, 48, 255), outline=ink, width=2)
    od.rectangle([cx + 39, 452, cx + 61, 470], fill=(42, 40, 48, 255), outline=ink, width=2)
    # Lower nuki crossbeam
    od.rectangle([cx - 80, 344, cx + 80, 356], fill=vermilion, outline=ink, width=2)
    # Upper curved kasagi lintel + dark roof cap
    kasagi_bot = [(cx - 102, 312), (cx - 65, 322), (cx, 325), (cx + 65, 322), (cx + 102, 312),
                  (cx + 96, 328), (cx, 335), (cx - 96, 328)]
    od.polygon(kasagi_bot, fill=vermilion_hi, outline=ink)
    kasagi_top = [(cx - 106, 304), (cx - 65, 314), (cx, 317), (cx + 65, 314), (cx + 106, 304),
                  (cx + 102, 314), (cx, 325), (cx - 102, 314)]
    od.polygon(kasagi_top, fill=(26, 22, 30, 255), outline=ink)
    # Center gilded tablet (gakuzuka)
    od.rectangle([cx - 12, 326, cx + 12, 354], fill=(24, 18, 22, 255), outline=gold, width=2)
    # Braided gold shimenawa + white paper shide zigzags
    od.arc([cx - 46, 336, cx + 46, 374], start=10, end=170, fill=(214, 168, 78, 255), width=5)
    for sx in (-28, -10, 10, 28):
        od.polygon([(cx + sx, 366), (cx + sx + 5, 376), (cx + sx - 2, 384), (cx + sx + 4, 396), (cx + sx - 4, 386), (cx + sx + 1, 376)], fill=(252, 245, 232, 245))
    # Two warm glowing chochin paper lanterns hanging from nuki
    for lx in (cx - 64, cx + 64):
        od.ellipse([lx - 14, 358, lx + 14, 392], fill=(255, 196, 112, 95))
        od.ellipse([lx - 8, 363, lx + 8, 385], fill=(255, 228, 176, 245), outline=(188, 48, 36, 255), width=2)

    # Flowering Sakura branch sweeping from top-left + drifting notched petals!
    od.line([(0, 168), (58, 188), (112, 206), (144, 198)], fill=(28, 16, 22, 255), width=7)
    od.line([(58, 188), (88, 152), (116, 134)], fill=(28, 16, 22, 255), width=4)
    od.line([(W, 212), (W - 58, 228), (W - 102, 242)], fill=(28, 16, 22, 255), width=6)

    rng = np.random.default_rng(2026)
    blossom_centers = [
        (26, 164, 24), (56, 176, 28), (88, 152, 24), (114, 138, 20), (104, 196, 24), (138, 196, 18),
        (W - 24, 208, 24), (W - 56, 222, 26), (W - 92, 236, 20),
    ]
    for bx, by, br in blossom_centers:
        for _ in range(12):
            px = int(bx + rng.normal(0, br * 0.48))
            py = int(by + rng.normal(0, br * 0.42))
            pr = int(rng.integers(5, 12))
            col = (255, int(rng.integers(178, 224)), int(rng.integers(202, 238)), int(rng.integers(195, 245)))
            od.ellipse([px - pr, py - pr, px + pr, py + pr], fill=col)

    # Drifting individual sakura petals
    for _ in range(34):
        px = int(rng.integers(18, W - 18))
        py = int(rng.integers(50, 470))
        pr = int(rng.integers(3, 6))
        od.polygon([(px, py - pr), (px + pr, py), (px, py + pr + 1), (px - pr, py)], fill=(255, 206, 224, 215))

    # Dark Urushi Lacquer lower pedestal plaque with Kitsune & Oni brand art mini medallions
    od.rectangle([0, 480, W, H], fill=(15, 13, 19, 242))
    od.line([(16, 482), (W - 16, 482)], fill=gold, width=2)
    od.line([(26, 487), (W - 26, 487)], fill=(224, 180, 92, 110), width=1)

    img = Image.alpha_composite(img, overlay)

    # Paste real branding medallions (art_kitsune.png & art_oni.png) if available!
    brand_dir = ROOT / "godot_remaster" / "assets" / "branding"
    for fname, mx, border_col in [
        ("art_kitsune.png", 56, (245, 200, 88, 255)),
        ("art_oni.png", W - 56, (218, 56, 48, 255)),
    ]:
        p = brand_dir / fname
        if p.exists():
            icon = Image.open(p).convert("RGBA").resize((58, 58), Image.LANCZOS)
            mask = Image.new("L", (58, 58), 0)
            ImageDraw.Draw(mask).ellipse([1, 1, 56, 56], fill=255)
            frame = Image.new("RGBA", (W, H), (0, 0, 0, 0))
            fd = ImageDraw.Draw(frame)
            fd.ellipse([mx - 32, 514, mx + 32, 578], fill=(12, 10, 14, 255), outline=border_col, width=2)
            img = Image.alpha_composite(img, frame)
            img.paste(icon, (mx - 29, 517), mask)

    # Center Vermilion Hanko Wax Seal Stamp between medallions!
    seal = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    sd = ImageDraw.Draw(seal)
    scx, scy = W // 2, 546
    sd.rounded_rectangle([scx - 24, scy - 24, scx + 24, scy + 24], radius=5, fill=(196, 36, 28, 245), outline=(245, 206, 118, 255), width=2)
    sd.rounded_rectangle([scx - 19, scy - 19, scx + 19, scy + 19], radius=3, outline=(250, 232, 204, 220), width=1)
    # Stylized geometric torii/kami seal glyph inside stamp
    sd.line([(scx - 12, scy - 10), (scx + 12, scy - 10)], fill=(252, 242, 226, 240), width=3)
    sd.line([(scx - 10, scy - 3), (scx + 10, scy - 3)], fill=(252, 242, 226, 240), width=2)
    sd.line([(scx - 6, scy - 10), (scx - 6, scy + 12)], fill=(252, 242, 226, 240), width=2)
    sd.line([(scx + 6, scy - 10), (scx + 6, scy + 12)], fill=(252, 242, 226, 240), width=2)
    sd.line([(scx, scy - 10), (scx, scy + 12)], fill=(252, 242, 226, 240), width=2)

    # Outer Maki-e gold double border + 4 Japanese kazarikanagu corner brackets
    sd.rectangle([6, 6, W - 7, H - 7], outline=(218, 174, 88, 230), width=2)
    sd.rectangle([11, 11, W - 12, H - 12], outline=(218, 174, 88, 105), width=1)
    draw_kazarikanagu_corner(sd, 6, 6, 1, 1, gold, ink)
    draw_kazarikanagu_corner(sd, W - 7, 6, -1, 1, gold, ink)
    draw_kazarikanagu_corner(sd, 6, H - 7, 1, -1, gold, ink)
    draw_kazarikanagu_corner(sd, W - 7, H - 7, -1, -1, gold, ink)

    img = Image.alpha_composite(img, seal)

    # Save 200% DPI (328x628) and 100% DPI (164x314) 24-bit BMPs
    img.convert("RGB").save(INST_DIR / "wizard_side_200.bmp", format="BMP")
    img.resize((164, 314), Image.LANCZOS).convert("RGB").save(INST_DIR / "wizard_side.bmp", format="BMP")
    print("Generated wizard_side.bmp (164x314) & wizard_side_200.bmp (328x628)")


def build_wizard_small():
    S = 110
    img = Image.new("RGBA", (S, S), (16, 14, 20, 255))
    d = ImageDraw.Draw(img)
    gold = (224, 180, 92, 255)
    draw_seigaiha_pattern(d, 4, 4, S - 4, S - 4, (224, 180, 92, 42), radius=14)

    icon_src = ROOT / "tools" / "windows_setup" / "app_icon_master.png"
    if icon_src.exists():
        emblem = Image.open(icon_src).convert("RGBA").resize((84, 84), Image.LANCZOS)
        img.paste(emblem, (13, 13), emblem)
    else:
        d.ellipse([18, 18, S - 18, S - 18], fill=(196, 38, 28, 255), outline=gold, width=3)

    d.rectangle([2, 2, S - 3, S - 3], outline=gold, width=2)
    d.rectangle([6, 6, S - 7, S - 7], outline=(224, 180, 92, 110), width=1)
    img.convert("RGB").save(INST_DIR / "wizard_small_200.bmp", format="BMP")
    img.resize((55, 55), Image.LANCZOS).convert("RGB").save(INST_DIR / "wizard_small.bmp", format="BMP")
    print("Generated wizard_small.bmp (55x55) & wizard_small_200.bmp (110x110)")


if __name__ == "__main__":
    build_wizard_side()
    build_wizard_small()
    ico_src = ROOT / "tools" / "windows_setup" / "okami.ico"
    if ico_src.exists():
        shutil.copy2(ico_src, INST_DIR / "okami.ico")
        print("Copied okami.ico into installer/")
