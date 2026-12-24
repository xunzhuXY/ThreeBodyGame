"""Generate subtle NMS-style organic detail + normal maps for vegetation.

The tree shader samples these with world-space triplanar projection. They are
deliberately low-contrast because the forms and palette are carried by the
smooth meshes + vertex colors; the maps only add bark/leaf/rock surface grain.
"""
from pathlib import Path

import numpy as np
from PIL import Image

OUT = Path(__file__).resolve().parent.parent / "assets" / "vegetation"
SIZE = 256


def periodic_noise(n: int, rng: np.random.Generator, sigma: float) -> np.ndarray:
    white = rng.standard_normal((n, n))
    spectrum = np.fft.fft2(white)
    fy = np.fft.fftfreq(n)[:, None]
    fx = np.fft.fftfreq(n)[None, :]
    radius = np.sqrt(fx * fx + fy * fy)
    filtered = spectrum * np.exp(-((radius / sigma) ** 2))
    out = np.real(np.fft.ifft2(filtered))
    out -= out.mean()
    out /= max(out.std(), 1e-6)
    return np.clip(out / 2.2, -1.0, 1.0)


def smoothstep(a: float, b: float, x: np.ndarray) -> np.ndarray:
    t = np.clip((x - a) / (b - a), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


def normal_from_height(height: np.ndarray, strength: float) -> Image.Image:
    dx = (np.roll(height, -1, axis=1) - np.roll(height, 1, axis=1)) * 0.5
    dy = (np.roll(height, -1, axis=0) - np.roll(height, 1, axis=0)) * 0.5
    nx = -dx * strength
    ny = -dy * strength
    nz = np.ones_like(height)
    length = np.sqrt(nx * nx + ny * ny + nz * nz)
    normal = np.stack((nx / length, ny / length, nz / length), axis=-1)
    return Image.fromarray(np.uint8(np.clip(normal * 0.5 + 0.5, 0.0, 1.0) * 255.0), "RGB")


def save_gray(arr: np.ndarray, name: str) -> None:
    arr = np.clip(arr, 0.0, 1.0)
    Image.fromarray(np.uint8(arr * 255.0), "L").save(OUT / name)


def make_bark(rng: np.random.Generator) -> None:
    low = periodic_noise(SIZE, rng, 0.010)
    mid = periodic_noise(SIZE, rng, 0.035)
    fine = periodic_noise(SIZE, rng, 0.12)
    # Subtle vertical grain, periodic in both axes.
    y = np.linspace(0.0, 1.0, SIZE, endpoint=False)[:, None]
    x = np.linspace(0.0, 1.0, SIZE, endpoint=False)[None, :]
    ridges = 0.5 + 0.5 * np.sin((x * 18.0 + low * 0.45 + mid * 0.12) * 2.0 * np.pi)
    height = 0.35 * mid + 0.25 * fine + 0.25 * (ridges - 0.5) + 0.15 * low
    detail = 0.82 + 0.10 * low + 0.07 * (ridges - 0.5) + 0.04 * fine
    save_gray(detail, "bark_detail.png")
    normal_from_height(height, 4.2).save(OUT / "bark_normal.png")


def make_leaf(rng: np.random.Generator) -> None:
    low = periodic_noise(SIZE, rng, 0.018)
    mid = periodic_noise(SIZE, rng, 0.055)
    fine = periodic_noise(SIZE, rng, 0.18)
    cells = 1.0 - np.abs(periodic_noise(SIZE, rng, 0.035))
    height = 0.35 * mid + 0.25 * fine + 0.30 * (cells - 0.7) + 0.10 * low
    detail = 0.84 + 0.08 * low + 0.06 * (cells - 0.7) + 0.04 * fine
    save_gray(detail, "leaf_detail.png")
    normal_from_height(height, 3.4).save(OUT / "leaf_normal.png")


def make_rock(rng: np.random.Generator) -> None:
    low = periodic_noise(SIZE, rng, 0.012)
    mid = periodic_noise(SIZE, rng, 0.040)
    fine = periodic_noise(SIZE, rng, 0.14)
    ridge = 1.0 - np.abs(periodic_noise(SIZE, rng, 0.025))
    cracks = smoothstep(0.82, 1.0, ridge)
    height = 0.35 * mid + 0.25 * fine + 0.25 * (ridge - 0.7) - 0.18 * cracks
    detail = 0.80 + 0.10 * low + 0.08 * (ridge - 0.7) - 0.10 * cracks + 0.03 * fine
    save_gray(detail, "rock_detail.png")
    normal_from_height(height, 5.0).save(OUT / "rock_normal.png")


def main() -> None:
    rng = np.random.default_rng(241211)
    OUT.mkdir(parents=True, exist_ok=True)
    make_bark(rng)
    make_leaf(rng)
    make_rock(rng)
    print("Wrote vegetation detail/normal maps to", OUT)


if __name__ == "__main__":
    main()
