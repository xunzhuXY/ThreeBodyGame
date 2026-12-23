"""Generate seamless terrain albedo/normal/macro textures for the voxel planet.

Pure procedural (numpy + Pillow), no external downloads. The same script can be
re-run to re-tune the palette. Textures are written to:
    assets/terrain/<name>_albedo.png
    assets/terrain/<name>_normal.png
    assets/terrain/macro_noise.png
"""
from __future__ import annotations

import math
from pathlib import Path

import numpy as np
from PIL import Image

OUT = Path(__file__).resolve().parent.parent / "assets" / "terrain"
SIZE = 512


def periodic_noise(n: int, rng: np.random.Generator, sigma: float) -> np.ndarray:
    """Band-limited periodic noise in [-1, 1]. sigma is a fraction of the tile."""
    white = rng.standard_normal((n, n))
    spectrum = np.fft.fft2(white)
    fy = np.fft.fftfreq(n)[:, None]
    fx = np.fft.fftfreq(n)[None, :]
    radius = np.sqrt(fx * fx + fy * fy)
    filtered = spectrum * np.exp(-((radius / sigma) ** 2))
    out = np.real(np.fft.ifft2(filtered))
    out -= out.mean()
    out /= max(out.std(), 1e-6)
    # Soft-clip some extreme tails so the look stays predictable.
    return np.clip(out / 2.2, -1.0, 1.0)


def anisotropic_noise(
    n: int, rng: np.random.Generator, sigma_x: float, sigma_y: float
) -> np.ndarray:
    """Periodic noise with different horizontal/vertical correlation lengths."""
    white = rng.standard_normal((n, n))
    spectrum = np.fft.fft2(white)
    fy = np.fft.fftfreq(n)[:, None]
    fx = np.fft.fftfreq(n)[None, :]
    filtered = spectrum * np.exp(-((fx / sigma_x) ** 2 + (fy / sigma_y) ** 2))
    out = np.real(np.fft.ifft2(filtered))
    out -= out.mean()
    out /= max(out.std(), 1e-6)
    return np.clip(out / 2.2, -1.0, 1.0)


def smoothstep(a: float, b: float, x: np.ndarray) -> np.ndarray:
    t = np.clip((x - a) / (b - a), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


def mix(a: np.ndarray, b: np.ndarray, t: np.ndarray) -> np.ndarray:
    return a * (1.0 - t[..., None]) + b * t[..., None]


def rgb(hex_color: str) -> np.ndarray:
    h = hex_color.lstrip("#")
    return np.array([int(h[i : i + 2], 16) for i in (0, 2, 4)], dtype=np.float32) / 255.0


def normal_from_height(height: np.ndarray, strength: float) -> Image.Image:
    dx = (np.roll(height, -1, axis=1) - np.roll(height, 1, axis=1)) * 0.5
    dy = (np.roll(height, -1, axis=0) - np.roll(height, 1, axis=0)) * 0.5
    nx = -dx * strength
    ny = -dy * strength
    nz = np.ones_like(height)
    length = np.sqrt(nx * nx + ny * ny + nz * nz)
    normal = np.stack((nx / length, ny / length, nz / length), axis=-1)
    return Image.fromarray(np.uint8(np.clip(normal * 0.5 + 0.5, 0.0, 1.0) * 255.0), "RGB")


def save_rgb(arr: np.ndarray, name: str) -> None:
    arr = np.clip(arr, 0.0, 1.0)
    Image.fromarray(np.uint8(arr * 255.0), "RGB").save(OUT / name)


def make_grass(rng: np.random.Generator) -> tuple[Image.Image, Image.Image]:
    # 避免强方向性的条纹：条纹在大面积地形上会形成很明显的菱形网格/摩尔纹。
    # 改用各向同性的多层噪声做草地色块和轻微叶簇。
    low = periodic_noise(SIZE, rng, 0.006)
    mid = periodic_noise(SIZE, rng, 0.020)
    fine = periodic_noise(SIZE, rng, 0.070)
    grain = periodic_noise(SIZE, rng, 0.220)
    mottle = periodic_noise(SIZE, rng, 0.040)

    height = 0.42 * mid + 0.32 * fine + 0.18 * grain + 0.08 * mottle
    # 让整张 tile 的平均色尽量均匀：大块色彩变化交给 shader 的世界空间宏噪声，
    # 避免同一块草地纹理平铺时出现“棋盘格”。
    t = np.clip(0.5 + 0.16 * low + 0.12 * mid, 0.0, 1.0)
    base = mix(
        np.broadcast_to(rgb("#1f3d16"), (SIZE, SIZE, 3)),
        np.broadcast_to(rgb("#3d6324"), (SIZE, SIZE, 3)),
        t,
    )
    base = mix(base, np.broadcast_to(rgb("#6f8f35"), (SIZE, SIZE, 3)), 0.65 * smoothstep(0.0, 1.4, 0.65 * fine + 0.35 * mottle))
    base = mix(base, np.broadcast_to(rgb("#8d9742"), (SIZE, SIZE, 3)), 0.28 * smoothstep(0.4, 1.6, fine + 0.4 * mid))
    # 稀疏的小花/亮叶；比之前更淡、更少，避免远景变成噪点。
    fleck = (periodic_noise(SIZE, rng, 0.15) > 0.92) & (grain > 0.15)
    base[fleck] = base[fleck] * 0.55 + rgb("#b4ae5b") * 0.45
    # 低频暗色草丛斑块，幅度压低。
    roots = smoothstep(0.55, 1.0, 0.55 * low + 0.45 * mottle)
    base = mix(base, np.broadcast_to(rgb("#14270f"), (SIZE, SIZE, 3)), 0.18 * roots)

    save_rgb(base, "grass_albedo.png")
    normal = normal_from_height(height, 3.5)
    normal.save(OUT / "grass_normal.png")
    return normal, Image.fromarray(np.uint8(base * 255.0), "RGB")


def make_rock(rng: np.random.Generator) -> tuple[Image.Image, Image.Image]:
    low = periodic_noise(SIZE, rng, 0.004)
    mid = periodic_noise(SIZE, rng, 0.016)
    fine = periodic_noise(SIZE, rng, 0.060)
    grain = periodic_noise(SIZE, rng, 0.240)
    ridge = 1.0 - np.abs(periodic_noise(SIZE, rng, 0.010))
    ridge2 = 1.0 - np.abs(periodic_noise(SIZE, rng, 0.028))

    y = np.linspace(0.0, 1.0, SIZE, endpoint=False)[:, None]
    strata = 0.5 + 0.5 * np.sin((y * 9.0 + low * 0.55 + mid * 0.20) * 2.0 * math.pi)

    height = 0.35 * mid + 0.25 * fine + 0.20 * grain + 0.12 * ridge + 0.08 * ridge2
    base = mix(
        np.broadcast_to(rgb("#393631"), (SIZE, SIZE, 3)),
        np.broadcast_to(rgb("#6b6359"), (SIZE, SIZE, 3)),
        smoothstep(-0.8, 0.9, 0.45 * low + 0.35 * mid + 0.20 * strata),
    )
    base = mix(base, np.broadcast_to(rgb("#8a8173"), (SIZE, SIZE, 3)), 0.55 * smoothstep(0.1, 1.4, fine + 0.5 * ridge2))
    cracks = smoothstep(0.78, 0.97, ridge) * smoothstep(-0.2, 0.6, ridge2)
    base = mix(base, np.broadcast_to(rgb("#1d1c19"), (SIZE, SIZE, 3)), 0.65 * cracks)
    # Subtle warm/cool banding.
    base *= (0.93 + 0.07 * strata)[..., None]
    base += (grain * 0.025)[..., None]
    save_rgb(base, "rock_albedo.png")
    normal = normal_from_height(height, 6.5)
    normal.save(OUT / "rock_normal.png")
    return normal, Image.fromarray(np.uint8(np.clip(base, 0, 1) * 255.0), "RGB")


def make_sand(rng: np.random.Generator) -> tuple[Image.Image, Image.Image]:
    low = periodic_noise(SIZE, rng, 0.005)
    mid = periodic_noise(SIZE, rng, 0.025)
    fine = periodic_noise(SIZE, rng, 0.095)
    grain = periodic_noise(SIZE, rng, 0.30)

    height = 0.40 * mid + 0.35 * fine + 0.25 * grain
    base = mix(
        np.broadcast_to(rgb("#8e7654"), (SIZE, SIZE, 3)),
        np.broadcast_to(rgb("#c7a97d"), (SIZE, SIZE, 3)),
        smoothstep(-0.9, 1.0, 0.55 * low + 0.45 * mid),
    )
    base = mix(base, np.broadcast_to(rgb("#e3c796"), (SIZE, SIZE, 3)), 0.45 * smoothstep(0.1, 1.3, fine + 0.25 * grain))
    base += (grain * 0.028)[..., None]
    save_rgb(base, "sand_albedo.png")
    normal = normal_from_height(height, 3.2)
    normal.save(OUT / "sand_normal.png")
    return normal, Image.fromarray(np.uint8(np.clip(base, 0, 1) * 255.0), "RGB")


def make_snow(rng: np.random.Generator) -> tuple[Image.Image, Image.Image]:
    low = periodic_noise(SIZE, rng, 0.006)
    mid = periodic_noise(SIZE, rng, 0.025)
    fine = periodic_noise(SIZE, rng, 0.090)
    grain = periodic_noise(SIZE, rng, 0.300)

    height = 0.30 * mid + 0.35 * fine + 0.35 * grain
    base = mix(
        np.broadcast_to(rgb("#aebfd0"), (SIZE, SIZE, 3)),
        np.broadcast_to(rgb("#e3ebf1"), (SIZE, SIZE, 3)),
        smoothstep(-0.8, 0.9, 0.55 * low + 0.45 * mid),
    )
    base = mix(base, np.broadcast_to(rgb("#f6f8fa"), (SIZE, SIZE, 3)), 0.55 * smoothstep(0.0, 1.2, fine + 0.3 * grain))
    sparkle = (periodic_noise(SIZE, rng, 0.25) > 0.82) & (grain > 0.1)
    base[sparkle] = np.minimum(base[sparkle] + 0.08, 1.0)
    save_rgb(base, "snow_albedo.png")
    normal = normal_from_height(height, 2.2)
    normal.save(OUT / "snow_normal.png")
    return normal, Image.fromarray(np.uint8(np.clip(base, 0, 1) * 255.0), "RGB")


def make_macro(rng: np.random.Generator) -> None:
    n = 256
    low = periodic_noise(n, rng, 0.006)
    mid = periodic_noise(n, rng, 0.025)
    fine = periodic_noise(n, rng, 0.09)
    value = 0.55 * low + 0.30 * mid + 0.15 * fine
    value = (value - value.min()) / max(value.max() - value.min(), 1e-6)
    rgba = np.stack((value, value, value, np.ones_like(value)), axis=-1)
    Image.fromarray(np.uint8(np.clip(rgba, 0, 1) * 255.0), "RGBA").save(OUT / "macro_noise.png")


def contact_sheet(images: list[tuple[str, Image.Image]]) -> None:
    cell = 256
    cols = 4
    rows = max(1, math.ceil(len(images) / cols))
    sheet = Image.new("RGB", (cols * cell, rows * cell), (16, 16, 18))
    for i, (_, image) in enumerate(images):
        thumb = image.resize((cell, cell), Image.Resampling.LANCZOS)
        sheet.paste(thumb, ((i % cols) * cell, (i // cols) * cell))
    sheet.save(OUT / "_preview_sheet.jpg", quality=90)


def main() -> None:
    OUT.mkdir(parents=True, exist_ok=True)
    rng = np.random.default_rng(20261223)
    previews: list[tuple[str, Image.Image]] = []
    for name, maker in (("grass", make_grass), ("rock", make_rock), ("sand", make_sand), ("snow", make_snow)):
        normal, albedo = maker(rng)
        previews.append((name, albedo))
    make_macro(rng)
    contact_sheet(previews)
    print(f"Wrote terrain textures to {OUT}")


if __name__ == "__main__":
    main()
