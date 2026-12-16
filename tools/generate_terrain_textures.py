#!/usr/bin/env python3
"""Generates seamlessly tileable 512x512 PBR terrain textures (albedo, normal, roughness)
for Altrieds Hub and the 6-zone Quarry Expedition using pure NumPy + zlib/struct PNG.
"""
from __future__ import annotations

import os
import struct
import zlib
import numpy as np

OUT_DIR = os.path.join(
    os.path.dirname(os.path.dirname(os.path.abspath(__file__))),
    "assets",
    "textures",
    "terrain",
)
SIZE = 512


def write_png(path: str, arr: np.ndarray) -> None:
    """Write uint8 RGB (H, W, 3) or grayscale (H, W) array as PNG."""
    if arr.ndim == 2:
        h, w = arr.shape
        color_type = 0
        raw = np.ascontiguousarray(arr, dtype=np.uint8)
    elif arr.ndim == 3 and arr.shape[2] == 3:
        h, w, _ = arr.shape
        color_type = 2
        raw = np.ascontiguousarray(arr, dtype=np.uint8)
    else:
        raise ValueError(f"Unsupported shape: {arr.shape}")

    row_bytes = raw.reshape(h, -1)
    # Prepend filter byte 0 to each scanline
    filtered = np.hstack([np.zeros((h, 1), dtype=np.uint8), row_bytes])
    compressed = zlib.compress(filtered.tobytes(), level=6)

    def chunk(tag: bytes, data: bytes) -> bytes:
        crc = zlib.crc32(tag + data) & 0xFFFFFFFF
        return struct.pack("!I", len(data)) + tag + data + struct.pack("!I", crc)

    ihdr = struct.pack("!IIBBBBB", w, h, 8, color_type, 0, 0, 0)
    png = b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", ihdr) + chunk(b"IDAT", compressed) + chunk(b"IEND", b"")
    with open(path, "wb") as f:
        f.write(png)


def tileable_noise(shape: tuple[int, int], octaves: list[tuple[int, float]], seed: int) -> np.ndarray:
    """Periodic Fourier/value noise guaranteed to wrap seamlessly across [0, 1)."""
    rng = np.random.default_rng(seed)
    h, w = shape
    y = np.linspace(0.0, 2.0 * np.pi, h, endpoint=False)[:, None]
    x = np.linspace(0.0, 2.0 * np.pi, w, endpoint=False)[None, :]
    acc = np.zeros((h, w), dtype=np.float32)
    weight_sum = 0.0
    for freq, amp in octaves:
        # Band-limited periodic grid via bilinear upsampling + random phase waves
        grid = rng.random((freq, freq), dtype=np.float32)
        gy = np.linspace(0.0, freq, h, endpoint=False)
        gx = np.linspace(0.0, freq, w, endpoint=False)
        iy0 = np.floor(gy).astype(np.int32) % freq
        ix0 = np.floor(gx).astype(np.int32) % freq
        iy1 = (iy0 + 1) % freq
        ix1 = (ix0 + 1) % freq
        fy = (gy - np.floor(gy)).astype(np.float32)
        fx = (gx - np.floor(gx)).astype(np.float32)
        fy = fy * fy * (3.0 - 2.0 * fy)
        fx = fx * fx * (3.0 - 2.0 * fx)

        c00 = grid[iy0[:, None], ix0[None, :]]
        c10 = grid[iy1[:, None], ix0[None, :]]
        c01 = grid[iy0[:, None], ix1[None, :]]
        c11 = grid[iy1[:, None], ix1[None, :]]
        n = (
            c00 * (1.0 - fy[:, None]) * (1.0 - fx[None, :])
            + c10 * fy[:, None] * (1.0 - fx[None, :])
            + c01 * (1.0 - fy[:, None]) * fx[None, :]
            + c11 * fy[:, None] * fx[None, :]
        )
        # Blend in a slight diagonal harmonic for organic non-axis feel
        ph1 = rng.uniform(0.0, 2.0 * np.pi)
        ph2 = rng.uniform(0.0, 2.0 * np.pi)
        diag = 0.5 + 0.25 * np.sin(freq * x + freq * y + ph1) + 0.25 * np.cos(freq * x - freq * y + ph2)
        acc += amp * (0.82 * n + 0.18 * diag)
        weight_sum += amp
    return np.clip(acc / max(weight_sum, 1e-6), 0.0, 1.0)


def voronoi_tileable(shape: tuple[int, int], cells: int, jitter: float, seed: int) -> tuple[np.ndarray, np.ndarray, np.ndarray]:
    """Periodic Voronoi returning (edge_dist, cell_id_norm, f1)."""
    rng = np.random.default_rng(seed)
    h, w = shape
    pts_y = (np.arange(cells)[:, None] + 0.5 + (rng.random((cells, cells)) - 0.5) * jitter) / cells
    pts_x = (np.arange(cells)[None, :] + 0.5 + (rng.random((cells, cells)) - 0.5) * jitter) / cells
    cell_vals = rng.random((cells, cells), dtype=np.float32)

    gy = (np.arange(h, dtype=np.float32) + 0.5) / h
    gx = (np.arange(w, dtype=np.float32) + 0.5) / w
    yy, xx = np.meshgrid(gy, gx, indexing="ij")

    ci = np.floor(yy * cells).astype(np.int32)
    cj = np.floor(xx * cells).astype(np.int32)

    d1 = np.full((h, w), 10.0, dtype=np.float32)
    d2 = np.full((h, w), 10.0, dtype=np.float32)
    cid = np.zeros((h, w), dtype=np.float32)

    for di in (-1, 0, 1):
        for dj in (-1, 0, 1):
            ni = (ci + di) % cells
            nj = (cj + dj) % cells
            py = pts_y[ni, nj]
            px = pts_x[ni, nj]
            dy = yy - py
            dx = xx - px
            # Wrap shortest torus distance
            dy = dy - np.round(dy)
            dx = dx - np.round(dx)
            dist = np.sqrt(dx * dx + dy * dy) * cells
            val = cell_vals[ni, nj]

            closer1 = dist < d1
            closer2 = (~closer1) & (dist < d2)
            d2 = np.where(closer1, d1, np.where(closer2, dist, d2))
            d1 = np.where(closer1, dist, d1)
            cid = np.where(closer1, val, cid)

    edge = np.clip(d2 - d1, 0.0, 1.5)
    return edge, cid, np.clip(d1, 0.0, 1.5)


def height_to_normal(height: np.ndarray, strength: float = 3.2) -> np.ndarray:
    """Convert periodic heightmap [0..1] to OpenGL tangent-space normal RGB uint8."""
    dx = (np.roll(height, -1, axis=1) - np.roll(height, 1, axis=1)) * 0.5 * strength
    dy = (np.roll(height, -1, axis=0) - np.roll(height, 1, axis=0)) * 0.5 * strength
    nx = -dx
    ny = -dy
    nz = np.ones_like(height, dtype=np.float32)
    norm = np.sqrt(nx * nx + ny * ny + nz * nz) + 1e-6
    r = ((nx / norm) * 0.5 + 0.5) * 255.0
    g = ((ny / norm) * 0.5 + 0.5) * 255.0
    b = ((nz / norm) * 0.5 + 0.5) * 255.0
    return np.stack([r, g, b], axis=-1).clip(0, 255).astype(np.uint8)


def lerp_color(c0: tuple[float, float, float], c1: tuple[float, float, float], t: np.ndarray) -> np.ndarray:
    t3 = t[..., None]
    a = np.array(c0, dtype=np.float32)[None, None, :]
    b = np.array(c1, dtype=np.float32)[None, None, :]
    return a * (1.0 - t3) + b * t3


def save_pbr_set(name: str, albedo: np.ndarray, height: np.ndarray, roughness: np.ndarray, normal_strength: float = 3.5) -> None:
    alb_u8 = np.clip(albedo * 255.0, 0, 255).astype(np.uint8)
    nrm_u8 = height_to_normal(height, strength=normal_strength)
    rgh_u8 = np.clip(roughness * 255.0, 0, 255).astype(np.uint8)
    write_png(os.path.join(OUT_DIR, f"{name}_albedo.png"), alb_u8)
    write_png(os.path.join(OUT_DIR, f"{name}_normal.png"), nrm_u8)
    write_png(os.path.join(OUT_DIR, f"{name}_rough.png"), rgh_u8)
    print(f"Generated {name} PBR set")


def make_flagstone() -> None:
    shape = (SIZE, SIZE)
    n_coarse = tileable_noise(shape, [(4, 1.0), (8, 0.5), (16, 0.25), (32, 0.15)], seed=101)
    n_fine = tileable_noise(shape, [(24, 0.7), (48, 0.4), (96, 0.25)], seed=102)
    yy, xx = np.meshgrid(np.linspace(0, 1, SIZE, endpoint=False), np.linspace(0, 1, SIZE, endpoint=False), indexing="ij")

    # Running-bond cut flagstone blocks (6 rows x 4 cols)
    rows, cols = 6, 4
    wy = yy * rows + 0.04 * (n_coarse - 0.5)
    row_idx = np.floor(wy).astype(np.int32) % rows
    wx = xx * cols + (row_idx % 2) * 0.5 + 0.04 * (n_fine - 0.5)
    col_idx = np.floor(wx).astype(np.int32) % cols

    fy = wy - np.floor(wy)
    fx = wx - np.floor(wx)
    edge_y = np.minimum(fy, 1.0 - fy)
    edge_x = np.minimum(fx, 1.0 - fx)
    joint_dist = np.minimum(edge_y * (cols / rows), edge_x)
    mortar = np.clip((0.065 - joint_dist) / 0.035, 0.0, 1.0)

    # Per-stone shade hash
    stone_hash = ((row_idx * 37 + col_idx * 91) % 13) / 12.0
    bevel = np.clip((joint_dist - 0.03) / 0.08, 0.0, 1.0)

    height = 0.78 * bevel + 0.14 * n_coarse + 0.08 * n_fine - 0.45 * mortar
    stone_col = lerp_color((0.45, 0.44, 0.43), (0.60, 0.58, 0.54), np.clip(0.35 + 0.45 * stone_hash + 0.25 * n_coarse, 0.0, 1.0))
    # Subtle warm weathered dust in crevices
    mortar_col = np.array([0.22, 0.20, 0.19], dtype=np.float32)[None, None, :]
    albedo = stone_col * (1.0 - 0.75 * mortar[..., None]) + mortar_col * (0.75 * mortar[..., None])
    albedo *= (0.90 + 0.18 * n_fine[..., None])
    roughness = 0.72 + 0.14 * n_fine + 0.18 * mortar
    save_pbr_set("flagstone", albedo, height, roughness, normal_strength=4.2)


def make_slate_ground() -> None:
    shape = (SIZE, SIZE)
    n_macro = tileable_noise(shape, [(3, 1.0), (6, 0.6), (12, 0.35), (24, 0.2)], seed=201)
    n_grit = tileable_noise(shape, [(32, 0.8), (64, 0.5), (128, 0.3)], seed=202)
    edge, cid, _ = voronoi_tileable(shape, cells=8, jitter=0.82, seed=203)
    crack = np.clip((0.085 - edge) / 0.065, 0.0, 1.0)
    cobble = np.clip(edge / 0.16, 0.0, 1.0)

    height = 0.48 * cobble + 0.32 * n_macro + 0.20 * n_grit - 0.32 * crack
    base = lerp_color((0.26, 0.27, 0.29), (0.42, 0.40, 0.38), np.clip(0.3 * cid + 0.5 * n_macro + 0.2 * n_grit, 0.0, 1.0))
    # Quarry dust & pebbles in cracks
    dust = np.array([0.19, 0.18, 0.17], dtype=np.float32)[None, None, :]
    albedo = base * (1.0 - 0.6 * crack[..., None]) + dust * (0.6 * crack[..., None])
    roughness = 0.78 + 0.14 * n_grit + 0.10 * crack
    save_pbr_set("slate_ground", albedo, height, roughness, normal_strength=4.6)


def make_cliff_rock() -> None:
    shape = (SIZE, SIZE)
    n_broad = tileable_noise(shape, [(4, 1.0), (8, 0.6), (16, 0.35)], seed=301)
    n_detail = tileable_noise(shape, [(24, 0.8), (48, 0.5), (96, 0.3)], seed=302)
    yy, xx = np.meshgrid(np.linspace(0, 1, SIZE, endpoint=False), np.linspace(0, 1, SIZE, endpoint=False), indexing="ij")

    # Stratified sedimentary bands slightly warped by noise
    strata_phase = yy * 9.0 + 1.2 * n_broad + 0.35 * np.sin(xx * 2.0 * np.pi * 2.0)
    strata = 0.5 + 0.5 * np.sin(strata_phase * 2.0 * np.pi)
    ledge = np.clip((np.abs(np.sin(strata_phase * np.pi)) - 0.25) / 0.75, 0.0, 1.0)
    edge, cid, _ = voronoi_tileable(shape, cells=6, jitter=0.9, seed=303)
    fissure = np.clip((0.09 - edge) / 0.07, 0.0, 1.0)

    height = 0.35 * ledge + 0.35 * strata + 0.20 * n_broad + 0.15 * n_detail - 0.35 * fissure
    rock_col = lerp_color((0.23, 0.21, 0.20), (0.43, 0.38, 0.34), np.clip(0.45 * strata + 0.35 * n_broad + 0.2 * cid, 0.0, 1.0))
    crevice = np.array([0.13, 0.12, 0.12], dtype=np.float32)[None, None, :]
    albedo = rock_col * (1.0 - 0.65 * fissure[..., None]) + crevice * (0.65 * fissure[..., None])
    roughness = 0.82 + 0.15 * n_detail
    save_pbr_set("cliff_rock", albedo, height, roughness, normal_strength=5.2)


def make_moss_terrace() -> None:
    shape = (SIZE, SIZE)
    n_patch = tileable_noise(shape, [(3, 1.0), (6, 0.65), (12, 0.35)], seed=401)
    n_blade = tileable_noise(shape, [(32, 0.9), (64, 0.6), (128, 0.4)], seed=402)
    edge, cid, _ = voronoi_tileable(shape, cells=7, jitter=0.75, seed=403)

    # Exposed slate stone patches peeking through foothill moss/grass
    moss_mask = np.clip((n_patch - 0.26) / 0.22, 0.0, 1.0)
    stone_height = 0.45 * np.clip(edge / 0.2, 0.0, 1.0) + 0.25 * n_blade
    moss_height = 0.55 + 0.25 * n_patch + 0.20 * n_blade
    height = stone_height * (1.0 - moss_mask) + moss_height * moss_mask

    stone_col = lerp_color((0.30, 0.31, 0.32), (0.44, 0.43, 0.40), 0.5 * cid + 0.5 * n_blade)
    moss_col = lerp_color((0.18, 0.29, 0.15), (0.34, 0.45, 0.21), 0.45 * n_patch + 0.55 * n_blade)
    albedo = stone_col * (1.0 - moss_mask[..., None]) + moss_col * moss_mask[..., None]
    roughness = 0.86 + 0.10 * n_blade - 0.08 * (1.0 - moss_mask)
    save_pbr_set("moss_terrace", albedo, height, roughness, normal_strength=3.6)


def make_timber_wood() -> None:
    shape = (SIZE, SIZE)
    yy, xx = np.meshgrid(np.linspace(0, 1, SIZE, endpoint=False), np.linspace(0, 1, SIZE, endpoint=False), indexing="ij")
    n_grain = tileable_noise(shape, [(4, 0.7), (16, 0.5), (48, 0.8), (96, 0.4)], seed=501)
    n_warp = tileable_noise(shape, [(6, 1.0), (12, 0.5)], seed=502)

    planks = 6
    py = yy * planks
    p_idx = np.floor(py).astype(np.int32) % planks
    fy = py - np.floor(py)
    seam = np.clip((0.055 - np.minimum(fy, 1.0 - fy)) / 0.035, 0.0, 1.0)

    # Elongated wood grain along X
    grain_ring = np.sin((yy * 28.0 + (p_idx * 0.37) + 0.7 * n_warp + 0.2 * n_grain) * 2.0 * np.pi)
    grain = 0.5 + 0.5 * grain_ring
    plank_tone = ((p_idx * 29) % 7) / 6.0

    height = 0.65 + 0.18 * grain + 0.12 * n_grain - 0.5 * seam
    albedo = lerp_color((0.26, 0.17, 0.11), (0.44, 0.31, 0.20), np.clip(0.35 * plank_tone + 0.40 * grain + 0.25 * n_grain, 0.0, 1.0))
    albedo *= (1.0 - 0.70 * seam[..., None])
    roughness = 0.74 + 0.18 * (1.0 - grain) + 0.12 * seam
    save_pbr_set("timber_wood", albedo, height, roughness, normal_strength=3.4)


def make_wallbounce_rune() -> None:
    shape = (SIZE, SIZE)
    yy, xx = np.meshgrid(np.linspace(0, 1, SIZE, endpoint=False), np.linspace(0, 1, SIZE, endpoint=False), indexing="ij")
    n_stone = tileable_noise(shape, [(6, 0.8), (16, 0.5), (48, 0.35)], seed=601)

    # Carved basalt frame + chevron auracite rune channels (reads super clearly on wall-bounce pillars)
    fx = np.abs(xx - 0.5)
    fy = np.abs(yy - 0.5)
    border = np.clip((np.maximum(fx, fy) - 0.42) / 0.04, 0.0, 1.0)
    # Upward chevron pattern repeating cleanly
    chev = np.abs((yy * 2.0 + np.abs(xx - 0.5) * 1.8) % 1.0 - 0.5)
    rune_line = np.clip((0.06 - chev) / 0.03, 0.0, 1.0) * (1.0 - border)
    center_ring = np.clip((0.035 - np.abs(np.sqrt((xx - 0.5) ** 2 + (yy - 0.5) ** 2) - 0.22)) / 0.02, 0.0, 1.0)
    rune = np.maximum(rune_line, center_ring)

    height = 0.65 + 0.15 * n_stone + 0.18 * border - 0.35 * rune
    basalt = lerp_color((0.14, 0.18, 0.24), (0.24, 0.29, 0.37), n_stone)
    rune_col = np.array([0.32, 0.82, 0.96], dtype=np.float32)[None, None, :]
    albedo = basalt * (1.0 - rune[..., None]) + rune_col * rune[..., None]
    roughness = 0.62 + 0.20 * n_stone - 0.35 * rune
    save_pbr_set("wallbounce_rune", albedo, height, roughness, normal_strength=4.0)


def make_basin_obsidian() -> None:
    shape = (SIZE, SIZE)
    n_macro = tileable_noise(shape, [(4, 1.0), (8, 0.6), (24, 0.35)], seed=701)
    n_shard = tileable_noise(shape, [(32, 0.8), (64, 0.5)], seed=702)
    edge, cid, _ = voronoi_tileable(shape, cells=7, jitter=0.92, seed=703)

    crack = np.clip((0.065 - edge) / 0.045, 0.0, 1.0)
    vein = np.clip((0.04 - np.abs(n_macro - 0.52)) / 0.035, 0.0, 1.0) * np.clip(n_shard * 1.2, 0.0, 1.0)
    facet = np.clip(edge / 0.18, 0.0, 1.0)

    height = 0.50 * facet + 0.30 * n_macro + 0.20 * n_shard - 0.40 * crack
    obsidian = lerp_color((0.12, 0.12, 0.15), (0.24, 0.22, 0.27), 0.4 * cid + 0.4 * n_macro + 0.2 * n_shard)
    blight_vein = np.array([0.45, 0.24, 0.56], dtype=np.float32)[None, None, :]
    albedo = obsidian * (1.0 - 0.55 * vein[..., None]) + blight_vein * (0.55 * vein[..., None])
    albedo *= (1.0 - 0.45 * crack[..., None])
    roughness = 0.46 + 0.28 * n_shard + 0.25 * crack
    save_pbr_set("basin_obsidian", albedo, height, roughness, normal_strength=5.0)


def main() -> None:
    os.makedirs(OUT_DIR, exist_ok=True)
    make_flagstone()
    make_slate_ground()
    make_cliff_rock()
    make_moss_terrace()
    make_timber_wood()
    make_wallbounce_rune()
    make_basin_obsidian()
    print(f"All 7 terrain PBR texture sets saved to {OUT_DIR}")


if __name__ == "__main__":
    main()
