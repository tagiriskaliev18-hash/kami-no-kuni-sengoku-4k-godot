"""
Generate seamlessly tiled 4096x4096 AAA PBR + POM Terrain Maps for Godot 4.7+.

Reads the 5 source terrain layers from:
    game/public/assets/textures/terrain/{grass,mud,road,rock,sand}_{albedo.jpg,normal.png,rough.jpg}

Outputs 20 seamlessly tiled 4096x4096 PNGs into:
    godot_remaster/assets/textures_4k/terrain/
        <layer>_albedo.png  (4096x4096 sRGB RGB)
        <layer>_normal.png  (4096x4096 Linear OpenGL +Y RGB)
        <layer>_height.png  (4096x4096 Grayscale L for Parallax Occlusion Mapping)
        <layer>_rough.png   (4096x4096 Grayscale L)
"""

from __future__ import annotations

import os
import time
from pathlib import Path
import numpy as np
import cv2
from PIL import Image


ROOT = Path(__file__).resolve().parents[2]
SRC_DIR = ROOT / "game" / "public" / "assets" / "textures" / "terrain"
OUT_DIR = ROOT / "godot_remaster" / "assets" / "textures_4k" / "terrain"
TARGET_SIZE = 4096
LAYERS = ("grass", "mud", "road", "rock", "sand")


def upscale_periodic(arr: np.ndarray, size: int = TARGET_SIZE) -> np.ndarray:
    """Seamlessly upscale a tileable 2D/3D float32 image using periodic wrap padding."""
    pad = 16
    if arr.ndim == 2:
        padded = np.pad(arr, ((pad, pad), (pad, pad)), mode="wrap")
    else:
        padded = np.pad(arr, ((pad, pad), (pad, pad), (0, 0)), mode="wrap")
    scale = size / arr.shape[0]
    new_pad = int(round(pad * scale))
    up_padded = cv2.resize(
        padded,
        (size + 2 * new_pad, size + 2 * new_pad),
        interpolation=cv2.INTER_CUBIC,
    )
    return up_padded[new_pad : new_pad + size, new_pad : new_pad + size].astype(np.float32)


def periodic_gaussian(arr: np.ndarray, sigma: float) -> np.ndarray:
    """Strictly periodic Gaussian blur via wrap-padding + cv2.GaussianBlur."""
    ksize = max(3, int(round(sigma * 6)) | 1)
    ksize = min(ksize, 127)
    pad = ksize // 2
    if arr.ndim == 2:
        padded = np.pad(arr, ((pad, pad), (pad, pad)), mode="wrap")
    else:
        padded = np.pad(arr, ((pad, pad), (pad, pad), (0, 0)), mode="wrap")
    blurred = cv2.GaussianBlur(padded, (ksize, ksize), sigmaX=sigma, sigmaY=sigma)
    return blurred[pad:-pad, pad:-pad]


def periodic_fbm(
    size: int,
    rng: np.random.Generator,
    octaves: list[tuple[int, float]],
    aniso: tuple[float, float] = (1.0, 1.0),
) -> np.ndarray:
    """
    Generate strictly tileable multi-octave smooth value noise in [0, 1].
    Each octave (freq, weight) generates a (freq x freq) periodic lattice upscaled
    with wrap-padded bicubic interpolation for crisp, seamless 4K synthesis.
    """
    acc = np.zeros((size, size), dtype=np.float32)
    w_sum = 0.0
    ax, ay = aniso
    for freq, weight in octaves:
        fx = max(2, int(round(freq * ax)))
        fy = max(2, int(round(freq * ay)))
        grid = rng.standard_normal((fy, fx)).astype(np.float32)
        pad = 2
        padded = np.pad(grid, ((pad, pad), (pad, pad)), mode="wrap")
        up_h = int(round(size * (fy + 2 * pad) / fy))
        up_w = int(round(size * (fx + 2 * pad) / fx))
        up = cv2.resize(padded, (up_w, up_h), interpolation=cv2.INTER_CUBIC)
        y0 = int(round(size * pad / fy))
        x0 = int(round(size * pad / fx))
        layer = up[y0 : y0 + size, x0 : x0 + size]
        acc += layer * weight
        w_sum += abs(weight)
    acc /= max(w_sum, 1e-6)
    mn, mx = float(acc.min()), float(acc.max())
    return (acc - mn) / max(mx - mn, 1e-6)


def periodic_ridged(size: int, rng: np.random.Generator, octaves: list[tuple[int, float]], aniso=(1.0, 1.0)) -> np.ndarray:
    """Tileable ridged noise (cracks, strata, cobblestone mortar, crisp folds)."""
    acc = np.zeros((size, size), dtype=np.float32)
    w_sum = 0.0
    ax, ay = aniso
    for freq, weight in octaves:
        fx = max(2, int(round(freq * ax)))
        fy = max(2, int(round(freq * ay)))
        grid = rng.standard_normal((fy, fx)).astype(np.float32)
        pad = 2
        padded = np.pad(grid, ((pad, pad), (pad, pad)), mode="wrap")
        up_h = int(round(size * (fy + 2 * pad) / fy))
        up_w = int(round(size * (fx + 2 * pad) / fx))
        up = cv2.resize(padded, (up_w, up_h), interpolation=cv2.INTER_CUBIC)
        y0 = int(round(size * pad / fy))
        x0 = int(round(size * pad / fx))
        val = up[y0 : y0 + size, x0 : x0 + size]
        ridge = 1.0 - np.clip(np.abs(val) * 0.65, 0.0, 1.0)
        acc += (ridge * ridge) * weight
        w_sum += weight
    acc /= max(w_sum, 1e-6)
    mn, mx = float(acc.min()), float(acc.max())
    return (acc - mn) / max(mx - mn, 1e-6)


def periodic_voronoi_stones(size: int, n_cells: int, rng: np.random.Generator, jitter: float = 0.72) -> tuple[np.ndarray, np.ndarray]:
    """
    Fast strictly periodic Voronoi cell distance & edge-crack field (tileable across edges).
    Computed at 1024 resolution and periodically upscaled with crisp edge preservation to 4096.
    Returns (cell_height [0..1], mortar_mask [0..1 where 1=crack]).
    """
    work = 1024
    # Regular jittered grid of cell seeds in [0, n_cells)
    gx, gy = np.meshgrid(np.arange(n_cells), np.arange(n_cells))
    sx = (gx + 0.5 + (rng.random((n_cells, n_cells)) - 0.5) * jitter) * (work / n_cells)
    sy = (gy + 0.5 + (rng.random((n_cells, n_cells)) - 0.5) * jitter) * (work / n_cells)
    cell_elev = rng.uniform(0.62, 1.0, size=(n_cells, n_cells)).astype(np.float32)

    py, px = np.mgrid[0:work, 0:work].astype(np.float32)
    cell_size = work / n_cells
    ix = np.floor(px / cell_size).astype(np.int32) % n_cells
    iy = np.floor(py / cell_size).astype(np.int32) % n_cells

    d1 = np.full((work, work), 1e9, dtype=np.float32)
    d2 = np.full((work, work), 1e9, dtype=np.float32)
    best_elev = np.zeros((work, work), dtype=np.float32)

    for dy in (-1, 0, 1):
        ny = (iy + dy) % n_cells
        for dx in (-1, 0, 1):
            nx = (ix + dx) % n_cells
            cx = sx[ny, nx]
            cy = sy[ny, nx]
            ddx = px - cx
            ddy = py - cy
            # Periodic shortest wrap distance
            ddx -= np.round(ddx / work) * work
            ddy -= np.round(ddy / work) * work
            dist = np.sqrt(ddx * ddx + ddy * ddy)
            closer1 = dist < d1
            d2 = np.where(closer1, d1, np.minimum(d2, dist))
            d1 = np.where(closer1, dist, d1)
            best_elev = np.where(closer1, cell_elev[ny, nx], best_elev)

    edge_dist = (d2 - d1) / (cell_size * 0.35)
    bevel = np.clip(edge_dist, 0.0, 1.0)
    bevel = bevel * bevel * (3.0 - 2.0 * bevel)  # smoothstep cobble crown
    stone_h = best_elev * (0.28 + 0.72 * bevel)
    mortar = np.clip(1.0 - edge_dist * 3.5, 0.0, 1.0)
    return upscale_periodic(stone_h, size), upscale_periodic(mortar, size)


def integrate_normal_to_height_fft(normal_rgb: np.ndarray) -> np.ndarray:
    """
    Integrate a tileable OpenGL (+Y up) normal map into a seamless periodic heightfield
    via exact 2D FFT Poisson solver.
    OpenGL +Y convention:
      nx = -dH/dx => dH/dcol = -nx / nz
      ny = +dH/drow => dH/drow = +ny / nz
    """
    nx = normal_rgb[:, :, 0] * 2.0 - 1.0
    ny = normal_rgb[:, :, 1] * 2.0 - 1.0
    nz = np.clip(normal_rgb[:, :, 2] * 2.0 - 1.0, 0.25, 1.0)

    px = -nx / nz
    py = ny / nz
    # Remove any slight DC tilt in source normal map for periodic integrability
    px -= float(px.mean())
    py -= float(py.mean())

    h, w = px.shape
    kx = 2.0 * np.pi * np.fft.fftfreq(w).astype(np.float32)
    ky = 2.0 * np.pi * np.fft.fftfreq(h).astype(np.float32)
    kx2d, ky2d = np.meshgrid(kx, ky)
    denom = kx2d * kx2d + ky2d * ky2d
    denom[0, 0] = 1.0

    px_f = np.fft.fft2(px)
    py_f = np.fft.fft2(py)
    h_f = (-1j * kx2d * px_f - 1j * ky2d * py_f) / denom
    h_f[0, 0] = 0.0
    height = np.fft.ifft2(h_f).real.astype(np.float32)

    # Robust percentile normalization to avoid single-pixel spikes compressing POM range
    lo, hi = np.percentile(height, [0.5, 99.5])
    return np.clip((height - lo) / max(hi - lo, 1e-6), 0.0, 1.0)


def height_to_normal_opengl(height: np.ndarray, strength: float) -> np.ndarray:
    """
    Compute crisp periodic Scharr OpenGL (+Y up) tangent-space normal vector field (H, W, 3) in [-1, 1].
    """
    # Wrap-padded Scharr derivatives (3x3 kernel normalized by 32)
    pad = 1
    hp = np.pad(height, ((pad, pad), (pad, pad)), mode="wrap")
    gx = cv2.Scharr(hp, cv2.CV_32F, 1, 0)[pad:-pad, pad:-pad] / 32.0
    gy = cv2.Scharr(hp, cv2.CV_32F, 0, 1)[pad:-pad, pad:-pad] / 32.0

    nx = -gx * strength
    ny = gy * strength  # OpenGL +Y: top of raised bump (dH/drow > 0) has +ny (bright green)
    nz = np.ones_like(nx)
    inv_len = 1.0 / np.sqrt(nx * nx + ny * ny + nz * nz + 1e-8)
    return np.stack((nx * inv_len, ny * inv_len, nz * inv_len), axis=-1)


def blend_normals_rnm(n_base: np.ndarray, n_detail: np.ndarray) -> np.ndarray:
    """Reoriented Normal Mapping (RNM) blending of two unit-length normal fields in [-1, 1]."""
    tx = n_base[:, :, 0]
    ty = n_base[:, :, 1]
    tz = n_base[:, :, 2] + 1.0
    ux = -n_detail[:, :, 0]
    uy = -n_detail[:, :, 1]
    uz = n_detail[:, :, 2]
    dot = tx * ux + ty * uy + tz * uz
    inv_tz = 1.0 / np.maximum(tz, 1e-4)
    rx = tx * dot * inv_tz - ux
    ry = ty * dot * inv_tz - uy
    rz = tz * dot * inv_tz - uz
    inv_len = 1.0 / np.sqrt(rx * rx + ry * ry + rz * rz + 1e-8)
    return np.stack((rx * inv_len, ry * inv_len, np.maximum(rz * inv_len, 0.05)), axis=-1)


def synthesize_layer(layer: str, seed: int) -> dict[str, float]:
    t0 = time.perf_counter()
    rng = np.random.default_rng(seed)

    # 1. Load source 1024 maps
    src_albedo = np.asarray(Image.open(SRC_DIR / f"{layer}_albedo.jpg").convert("RGB"), dtype=np.float32) / 255.0
    src_normal = np.asarray(Image.open(SRC_DIR / f"{layer}_normal.png").convert("RGB"), dtype=np.float32) / 255.0
    src_rough = np.asarray(Image.open(SRC_DIR / f"{layer}_rough.jpg").convert("L"), dtype=np.float32) / 255.0

    # 2. Recover seamless base height from 1024 source normal via FFT Poisson solver, then periodically upscale
    base_h_1024 = integrate_normal_to_height_fft(src_normal)
    base_h = upscale_periodic(base_h_1024, TARGET_SIZE)

    albedo = upscale_periodic(src_albedo, TARGET_SIZE)
    base_n_rgb = upscale_periodic(src_normal, TARGET_SIZE)
    rough = upscale_periodic(src_rough, TARGET_SIZE)

    # Normalize upscaled base normal
    base_n = base_n_rgb * 2.0 - 1.0
    # Gently reduce DC tilt artifact while keeping all real relief
    base_n[:, :, 0] -= float(base_n[:, :, 0].mean()) * 0.75
    base_n[:, :, 1] -= float(base_n[:, :, 1].mean()) * 0.75
    base_n[:, :, 2] = np.clip(base_n[:, :, 2], 0.25, 1.0)
    blen = np.sqrt(np.sum(base_n * base_n, axis=-1, keepdims=True) + 1e-8)
    base_n /= blen

    # 3. Synthesize biome-specific 4K multi-octave tileable micro-relief + ukiyo-e pigment craft
    brush_h = periodic_fbm(TARGET_SIZE, rng, [(48, 0.5), (128, 0.35), (320, 0.15)], aniso=(1.8, 0.7))
    grain = periodic_fbm(TARGET_SIZE, rng, [(256, 0.55), (512, 0.45)])

    if layer == "grass":
        # Crisp multi-directional grass blades + clover tuft relief + ukiyo-e botanical vibrancy
        blades_a = periodic_ridged(TARGET_SIZE, rng, [(96, 0.45), (224, 0.35), (448, 0.20)], aniso=(0.55, 2.2))
        blades_b = periodic_ridged(TARGET_SIZE, rng, [(80, 0.45), (192, 0.35), (384, 0.20)], aniso=(1.9, 0.65))
        clumps = periodic_fbm(TARGET_SIZE, rng, [(16, 0.4), (48, 0.35), (128, 0.25)])
        micro_h = 0.42 * blades_a + 0.36 * blades_b + 0.14 * clumps + 0.08 * grain
        height = np.clip(0.58 * base_h + 0.42 * micro_h, 0.0, 1.0)
        detail_n = height_to_normal_opengl(micro_h, strength=18.0)

        # Ukiyo-e mineral green/moss pigment enhancement + blade tip sunlight + root crevice AO
        tip_mask = np.clip((blades_a * 0.6 + blades_b * 0.4 - 0.45) * 1.8, 0.0, 1.0)
        crevice = np.clip((0.50 - height) * 1.4, 0.0, 1.0)
        albedo[:, :, 0] *= (0.94 + 0.10 * tip_mask - 0.12 * crevice + 0.04 * (brush_h - 0.5))
        albedo[:, :, 1] *= (1.06 + 0.14 * tip_mask - 0.10 * crevice + 0.05 * (brush_h - 0.5))
        albedo[:, :, 2] *= (0.92 + 0.04 * tip_mask - 0.08 * crevice)
        rough = np.clip(rough * 0.88 + 0.14 * (1.0 - tip_mask) + 0.06 * (grain - 0.5), 0.45, 0.96)

    elif layer == "mud":
        # Deep organic cracked wet clay + embedded gravel grit + glossy damp puddles
        cracks = periodic_ridged(TARGET_SIZE, rng, [(20, 0.45), (56, 0.35), (144, 0.20)])
        puddles = periodic_fbm(TARGET_SIZE, rng, [(8, 0.55), (24, 0.30), (64, 0.15)])
        pebbles, _ = periodic_voronoi_stones(TARGET_SIZE, n_cells=48, rng=rng, jitter=0.85)
        micro_h = 0.46 * (1.0 - cracks) + 0.28 * pebbles + 0.16 * puddles + 0.10 * grain
        height = np.clip(0.55 * base_h + 0.45 * micro_h, 0.0, 1.0)
        detail_n = height_to_normal_opengl(micro_h, strength=20.0)

        wet_mask = np.clip((0.46 - height) * 2.4, 0.0, 1.0)
        albedo *= (1.0 - 0.24 * wet_mask[:, :, None] + 0.07 * (brush_h[:, :, None] - 0.5))
        # Wet mud depressions get crisp specular sheen (low roughness 0.28), dry ridges stay matte (0.90)
        rough = np.clip(rough * (1.0 - 0.62 * wet_mask) + 0.10 * (grain - 0.5), 0.22, 0.96)

    elif layer == "road":
        # Crisp Sengoku ishidatami cobbles & packed earth/gravel joints + wheel ruts
        cobbles, mortar = periodic_voronoi_stones(TARGET_SIZE, n_cells=22, rng=rng, jitter=0.68)
        gravel = periodic_fbm(TARGET_SIZE, rng, [(128, 0.45), (288, 0.35), (512, 0.20)])
        ruts = periodic_fbm(TARGET_SIZE, rng, [(12, 0.5), (36, 0.5)], aniso=(0.35, 2.4))
        micro_h = 0.54 * cobbles + 0.18 * (1.0 - mortar) + 0.16 * ruts + 0.12 * gravel
        height = np.clip(0.45 * base_h + 0.55 * micro_h, 0.0, 1.0)
        detail_n = height_to_normal_opengl(micro_h, strength=24.0)

        # Warm sunlit worn stone crowns, sumi-ink darkened mortar crevices
        albedo *= (1.04 - 0.26 * mortar[:, :, None] + 0.09 * (cobbles[:, :, None] - 0.5) + 0.05 * (brush_h[:, :, None] - 0.5))
        rough = np.clip(0.62 + 0.28 * mortar + 0.10 * (gravel - 0.5) - 0.10 * (cobbles - 0.5), 0.38, 0.96)

    elif layer == "rock":
        # Sharp volcanic basalt & granite strata fractures + crystalline grain + lichen flecks
        strata = periodic_ridged(TARGET_SIZE, rng, [(16, 0.40), (44, 0.35), (120, 0.25)], aniso=(1.7, 0.65))
        fractures, cracks = periodic_voronoi_stones(TARGET_SIZE, n_cells=18, rng=rng, jitter=0.82)
        crystals = periodic_fbm(TARGET_SIZE, rng, [(192, 0.5), (448, 0.5)])
        micro_h = 0.44 * fractures + 0.32 * strata + 0.14 * (1.0 - cracks) + 0.10 * crystals
        height = np.clip(0.52 * base_h + 0.48 * micro_h, 0.0, 1.0)
        detail_n = height_to_normal_opengl(micro_h, strength=28.0)

        # Crisp granite crevice darkening + mineral highlight on fractured ledges
        albedo *= (1.02 - 0.28 * cracks[:, :, None] + 0.12 * (strata[:, :, None] - 0.5) + 0.06 * (crystals[:, :, None] - 0.5))
        rough = np.clip(rough * 0.90 + 0.18 * cracks - 0.10 * strata + 0.08 * (crystals - 0.5), 0.42, 0.96)

    else:  # sand
        # Crisp wind-blown + wet shore ripple ridges + fine sparkling quartz grain
        y_coord = np.linspace(0.0, 2.0 * np.pi, TARGET_SIZE, endpoint=False, dtype=np.float32)
        x_coord = np.linspace(0.0, 2.0 * np.pi, TARGET_SIZE, endpoint=False, dtype=np.float32)
        xx, yy = np.meshgrid(x_coord, y_coord)
        warp = periodic_fbm(TARGET_SIZE, rng, [(6, 0.6), (18, 0.4)]) * 3.8
        # Strictly periodic integer-cycle waves!
        ripples = 0.5 + 0.5 * np.sin(yy * 18.0 + xx * 4.0 + warp)
        ripples = np.power(ripples, 1.35)
        sub_ripples = 0.5 + 0.5 * np.sin(yy * 36.0 - xx * 8.0 + warp * 1.6)
        quartz = periodic_fbm(TARGET_SIZE, rng, [(256, 0.45), (512, 0.55)])
        micro_h = 0.52 * ripples + 0.22 * sub_ripples + 0.26 * quartz
        height = np.clip(0.48 * base_h + 0.52 * micro_h, 0.0, 1.0)
        detail_n = height_to_normal_opengl(micro_h, strength=16.0)

        # Sun-bleached ripple crests, slightly damp darkened troughs, quartz sparkle
        trough = np.clip(1.0 - ripples, 0.0, 1.0)
        sparkle = np.clip((quartz - 0.72) * 3.5, 0.0, 1.0)
        albedo *= (1.03 - 0.11 * trough[:, :, None] + 0.08 * sparkle[:, :, None] + 0.04 * (brush_h[:, :, None] - 0.5))
        rough = np.clip(0.86 - 0.22 * trough - 0.18 * sparkle + 0.08 * (quartz - 0.5), 0.48, 0.98)

    # 4. Crisp periodic unsharp detail enhancement on Albedo (gives tack-sharp 4K ukiyo-e readability)
    blur_a = periodic_gaussian(albedo, sigma=2.0)
    albedo = np.clip(albedo + 0.35 * (albedo - blur_a), 0.0, 1.0)

    # 5. Reoriented Normal Mapping blend of upscaled base normal + 4K micro-detail normal
    final_n = blend_normals_rnm(base_n, detail_n)
    final_n_rgb = np.clip(final_n * 0.5 + 0.5, 0.0, 1.0)

    # 6. Normalize height cleanly to full [0..1] POM dynamic range
    h_lo, h_hi = np.percentile(height, [0.3, 99.7])
    height = np.clip((height - h_lo) / max(h_hi - h_lo, 1e-6), 0.0, 1.0)

    # 7. Save all 4 4096x4096 PNGs
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    Image.fromarray((albedo * 255.0 + 0.5).astype(np.uint8), mode="RGB").save(
        OUT_DIR / f"{layer}_albedo.png", optimize=False, compress_level=4
    )
    Image.fromarray((final_n_rgb * 255.0 + 0.5).astype(np.uint8), mode="RGB").save(
        OUT_DIR / f"{layer}_normal.png", optimize=False, compress_level=4
    )
    Image.fromarray((height * 255.0 + 0.5).astype(np.uint8), mode="L").save(
        OUT_DIR / f"{layer}_height.png", optimize=False, compress_level=4
    )
    Image.fromarray((rough * 255.0 + 0.5).astype(np.uint8), mode="L").save(
        OUT_DIR / f"{layer}_rough.png", optimize=False, compress_level=4
    )

    dt = time.perf_counter() - t0
    seam_h = float(np.mean(np.abs(albedo[0] - albedo[-1])))
    seam_v = float(np.mean(np.abs(albedo[:, 0] - albedo[:, -1])))
    h_seam = float(np.mean(np.abs(height[0] - height[-1])) + np.mean(np.abs(height[:, 0] - height[:, -1]))) * 0.5
    print(
        f"[4K Terrain] {layer:5s} done in {dt:4.1f}s | "
        f"albedo_seam=({seam_h:.4f},{seam_v:.4f}) height_seam={h_seam:.4f} "
        f"n_z_mean={final_n[:,:,2].mean():.3f} rough_mean={rough.mean():.3f}"
    )
    return {"dt": dt, "seam_h": seam_h, "seam_v": seam_v, "h_seam": h_seam}


def main() -> None:
    print(f"=== Synthesizing 20 Seamless 4096x4096 Terrain PBR+POM Maps -> {OUT_DIR} ===")
    t_all = time.perf_counter()
    for idx, layer in enumerate(LAYERS):
        synthesize_layer(layer, seed=1600 + idx * 137)

    # Strict verification pass
    expected = 0
    for layer in LAYERS:
        for suffix, exp_mode in (("albedo", "RGB"), ("normal", "RGB"), ("height", "L"), ("rough", "L")):
            p = OUT_DIR / f"{layer}_{suffix}.png"
            assert p.exists(), f"Missing {p}"
            with Image.open(p) as im:
                assert im.size == (TARGET_SIZE, TARGET_SIZE), f"Wrong size {p}: {im.size}"
                assert im.mode == exp_mode, f"Wrong mode {p}: {im.mode} != {exp_mode}"
            expected += 1
    print(f"=== VERIFIED: All {expected}/20 terrain maps exist at 4096x4096 in {time.perf_counter() - t_all:.1f}s! ===")


if __name__ == "__main__":
    main()
