#!/usr/bin/env python3
"""Paints the pixel-art grass for Shards (ground tiles + scatter sprites).

Run from the repo root:  python3 tools/pixel_grass/paint_grass.py
Needs Pillow. Output is deterministic (fixed seeds), so re-running only changes files
when this script changes.

Ground tiles: 64 x 64 art pixels, seamless, upscaled x4 (nearest) to 256 x 256 so they stay
drop-in for resources/Textures/grass_*.png. With texture_repeats_per_tile = 0.5 one texture spans
2 x 2 GridMap tiles = 32 art pixels per tile, the pixel_ground shader's texel grid.

Sprites: an atlas of 8 cells, 32 x 32 art pixels each (resources/grass/pixel_grass_atlas.png),
drawn bottom-anchored for the billboard grass in Shaders/environment/pixel_grass.gdshader.
All colours come from Shaders/environment/palettes/forest_20.png plus a few flower accents.
"""
from __future__ import annotations

import math
import os
import random

from PIL import Image

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))

PAL = {
    "g0": "#18241c", "g1": "#22361e", "g2": "#2e4620", "g3": "#3a5424", "g4": "#466028",
    "g5": "#546e2e", "g6": "#647c34", "g7": "#7c9240",
    "o0": "#3e482c", "o1": "#4c5634", "o2": "#5c643e", "o3": "#70744a",
    "b0": "#30241c", "b1": "#4e3a28", "b2": "#6c5236", "b3": "#8c6c48", "b4": "#ac8a5c", "b5": "#ccac7a",
    "s0": "#565650", "s1": "#8c8a7c",
    # Flower accents (sprites only; muted so they sit in the forest palette).
    "fy": "#d8b84c", "fy2": "#a88a30", "fw": "#d8d4bc", "fw2": "#a09c88", "fv": "#8c6ca0", "fv2": "#5c4870",
    "fr": "#b4584a", "fr2": "#7c3a34",
}


def rgb(name: str) -> tuple[int, int, int, int]:
    h = PAL[name].lstrip("#")
    return (int(h[0:2], 16), int(h[2:4], 16), int(h[4:6], 16), 255)


BAYER4 = [[0, 8, 2, 10], [12, 4, 14, 6], [3, 11, 1, 9], [15, 7, 13, 5]]


# --------------------------------------------------------------------------- ground tiles

def wrap_value_noise(size: int, cells: int, rng: random.Random) -> list[list[float]]:
    """Seamless value noise: lattice of cells x cells random values, smooth-interpolated."""
    lat = [[rng.random() for _ in range(cells)] for _ in range(cells)]
    out = [[0.0] * size for _ in range(size)]
    for y in range(size):
        for x in range(size):
            fx = x * cells / size
            fy = y * cells / size
            x0, y0 = int(fx), int(fy)
            tx, ty = fx - x0, fy - y0
            tx = tx * tx * (3 - 2 * tx)
            ty = ty * ty * (3 - 2 * ty)
            x1, y1 = (x0 + 1) % cells, (y0 + 1) % cells
            a = lat[y0][x0] * (1 - tx) + lat[y0][x1] * tx
            b = lat[y1][x0] * (1 - tx) + lat[y1][x1] * tx
            out[y][x] = a * (1 - ty) + b * ty
    return out


def fbm(size: int, rng: random.Random) -> list[list[float]]:
    a = wrap_value_noise(size, 4, rng)
    b = wrap_value_noise(size, 8, rng)
    c = wrap_value_noise(size, 16, rng)
    return [[a[y][x] * 0.55 + b[y][x] * 0.3 + c[y][x] * 0.15 for x in range(size)] for y in range(size)]


def banded(n: float, x: int, y: int, bands: list[str], dither: float = 0.6) -> str:
    """Quantise n (0..1) into len(bands) colours with a 4x4 Bayer edge between neighbours."""
    k = len(bands)
    v = n * k + (BAYER4[y % 4][x % 4] / 16.0 - 0.5) * dither
    i = max(0, min(k - 1, int(v)))
    return bands[i]


def paint_ground(kind: str, seed: int) -> Image.Image:
    size = 64
    rng = random.Random(seed)
    field = fbm(size, rng)
    lo = min(min(r) for r in field)
    hi = max(max(r) for r in field)
    field = [[(v - lo) / (hi - lo) for v in r] for r in field]
    patch = fbm(size, rng)  # second field for dirt / clover patches
    plo = min(min(r) for r in patch)
    phi = max(max(r) for r in patch)
    patch = [[(v - plo) / (phi - plo) for v in r] for r in patch]

    if kind == "green":
        bands = ["g2", "g3", "g4", "g5"]
        blade_dark, blade_mid, blade_tip = "g2", "g5", "g6"
        tip_hi = "g7"
        blades = 150
        dirt_bands: list[str] = []
        dirt_cut = 2.0
    elif kind == "mid":
        bands = ["o0", "g3", "o1", "g4"]
        blade_dark, blade_mid, blade_tip = "g2", "g4", "g5"
        tip_hi = "o3"
        blades = 120
        dirt_bands = ["b1", "b2"]
        dirt_cut = 0.86
    else:  # worn
        bands = ["o0", "o1", "o2", "o3"]
        blade_dark, blade_mid, blade_tip = "o0", "g4", "o2"
        tip_hi = "o3"
        blades = 70
        dirt_bands = ["b1", "b2", "b3"]
        dirt_cut = 0.62

    img = Image.new("RGBA", (size, size))
    px = img.load()
    for y in range(size):
        for x in range(size):
            p = patch[y][x]
            if p > dirt_cut and dirt_bands:
                t = min(1.0, (p - dirt_cut) / max(1e-3, 1.0 - dirt_cut))
                px[x, y] = rgb(banded(t, x, y, dirt_bands, 0.8))
            else:
                px[x, y] = rgb(banded(field[y][x], x, y, bands))

    def put(x: int, y: int, c: str) -> None:
        px[x % size, y % size] = rgb(c)

    # Grass blade marks: a dark root pixel, a 1-2 px stem leaning left or right, a lit tip.
    # Viewed top-down / at a low angle these read as clumps of blades, not noise.
    for _ in range(blades):
        x = rng.randrange(size)
        y = rng.randrange(size)
        if dirt_bands and patch[y][x] > dirt_cut - 0.04:
            continue
        lean = rng.choice((-1, 0, 1))
        h = rng.choice((2, 2, 3))
        put(x, y, blade_dark)
        for i in range(1, h):
            put(x + (lean if i == h - 1 else 0), y - i, blade_mid)
        put(x + lean, y - h, tip_hi if rng.random() < 0.35 else blade_tip)
    # Small "v" tufts (two blades from one root).
    for _ in range(blades // 5):
        x = rng.randrange(size)
        y = rng.randrange(size)
        if dirt_bands and patch[y][x] > dirt_cut - 0.04:
            continue
        put(x, y, blade_dark)
        put(x - 1, y - 1, blade_mid)
        put(x + 1, y - 1, blade_mid)
        put(x - 1, y - 2, blade_tip)
        put(x + 1, y - 2, tip_hi)
    # Pebbles / dirt specks.
    specks = {"green": 6, "mid": 14, "worn": 22}[kind]
    for _ in range(specks):
        x = rng.randrange(size)
        y = rng.randrange(size)
        put(x, y, "s0" if rng.random() < 0.5 else "b2")
        if rng.random() < 0.4:
            put(x + 1, y, "s1" if kind != "green" else "b3")
    return img


# --------------------------------------------------------------------------- sprites

CELL = 32


class Canvas:
    def __init__(self) -> None:
        self.img = Image.new("RGBA", (CELL, CELL), (0, 0, 0, 0))
        self.px = self.img.load()

    def put(self, x: int, y: int, c: str) -> None:
        if 0 <= x < CELL and 0 <= y < CELL:
            self.px[x, y] = rgb(c)

    def blade(self, root_x: int, height: int, lean: float, colors: list[str], curl: float = 0.0,
              base_y: int = CELL - 1, width_px: int = 1) -> None:
        """A single blade from the bottom row, coloured dark (root) -> light (tip)."""
        for i in range(height):
            t = i / max(1, height - 1)
            x = root_x + lean * t * height * 0.5 + curl * t * t * height * 0.5
            y = base_y - i
            c = colors[min(len(colors) - 1, int(t * len(colors)))]
            xi = int(round(x))
            self.put(xi, y, c)
            if width_px > 1 and t < 0.55:
                self.put(xi + 1, y, colors[max(0, min(len(colors) - 1, int(t * len(colors)) - 1))])

    def outline(self, color: str = "g1") -> None:
        """1 px dark outline on transparent neighbours (left/right/top only, keeps the base clean)."""
        src = self.img.copy()
        sp = src.load()
        for y in range(CELL):
            for x in range(CELL):
                if sp[x, y][3] != 0:
                    continue
                for dx, dy in ((-1, 0), (1, 0), (0, 1)):
                    nx, ny = x + dx, y + dy
                    if 0 <= nx < CELL and 0 <= ny < CELL and sp[nx, ny][3] != 0:
                        self.put(x, y, color)
                        break


GREENS = ["g1", "g2", "g3", "g4", "g5", "g6", "g7"]


def tuft(rng: random.Random, n: int, hmin: int, hmax: int, spread: int, palette: list[str]) -> Canvas:
    cv = Canvas()
    mid = CELL // 2
    # Back blades darker, front blades lighter: draw back -> front.
    for k in range(n):
        depth = k / max(1, n - 1)
        root = mid + rng.randint(-spread, spread)
        h = rng.randint(hmin, hmax)
        lean = (root - mid) / max(1, spread) * rng.uniform(0.8, 1.5) + rng.uniform(-0.35, 0.35)
        curl = (0.5 if lean > 0 else -0.5) * rng.uniform(0.0, 0.9)
        shift = int(depth * 2)
        cols = palette[shift: shift + 4] if shift + 4 <= len(palette) else palette[-4:]
        cv.blade(root, h, lean, cols, curl, width_px=2 if h > 10 and rng.random() < 0.35 else 1)
    return cv


def flower_head(cv: Canvas, x: int, y: int, petal: str, shade: str, centre: str) -> None:
    cv.put(x, y - 1, petal)
    cv.put(x - 1, y, petal)
    cv.put(x + 1, y, shade)
    cv.put(x, y + 1, shade)
    cv.put(x, y, centre)


def make_sprites() -> list[Image.Image]:
    rng = random.Random(7331)
    out: list[Image.Image] = []

    # 0 short tuft
    cv = tuft(rng, 9, 5, 9, 5, GREENS[1:])
    cv.outline()
    out.append(cv.img)

    # 1 medium tuft
    cv = tuft(rng, 12, 8, 14, 6, GREENS[1:])
    cv.outline()
    out.append(cv.img)

    # 2 long grass: tall arching blades, a couple of seed heads
    cv = tuft(rng, 11, 16, 27, 5, GREENS[1:])
    for _ in range(2):
        sx = CELL // 2 + rng.randint(-5, 5)
        top = CELL - rng.randint(24, 29)
        cv.blade(sx, CELL - top, rng.uniform(-0.3, 0.3), ["o1", "o2", "o3"], 0.0)
        for i in range(3):
            cv.put(sx + (1 if i % 2 else -1) + int(rng.uniform(-0.3, 0.3)), top + i, "b4")
            cv.put(sx, top + i, "b3")
    cv.outline()
    out.append(cv.img)

    # 3 tuft with yellow flowers
    cv = tuft(rng, 10, 6, 12, 6, GREENS[1:])
    for fx in (CELL // 2 - 4, CELL // 2 + 3, CELL // 2 - 1):
        h = rng.randint(12, 17)
        cv.blade(fx, h, rng.uniform(-0.15, 0.15), ["g2", "g3", "g4"], 0.0)
        flower_head(cv, fx, CELL - h - 1, "fy", "fy2", "b2")
    cv.outline()
    out.append(cv.img)

    # 4 tuft with white and violet flowers
    cv = tuft(rng, 8, 5, 10, 6, GREENS[1:])
    for fx, petal, shade in ((CELL // 2 - 5, "fw", "fw2"), (CELL // 2 + 4, "fv", "fv2"), (CELL // 2, "fw", "fw2")):
        h = rng.randint(9, 14)
        cv.blade(fx, h, rng.uniform(-0.15, 0.15), ["g2", "g3", "g4"], 0.0)
        flower_head(cv, fx, CELL - h - 1, petal, shade, "fy2")
    cv.outline()
    out.append(cv.img)

    # 5 clover / broadleaf weed: round leaf clusters low to the ground
    cv = Canvas()
    for _ in range(7):
        cx = CELL // 2 + rng.randint(-8, 8)
        cy = CELL - rng.randint(3, 8)
        cv.blade(cx, CELL - cy, rng.uniform(-0.2, 0.2), ["g2", "g3"], 0.0)
        for dx, dy, c in ((-1, 0, "g4"), (1, 0, "g5"), (0, -1, "g5"), (-1, -1, "g4"), (1, -1, "g6"),
                          (0, 0, "g3"), (-2, 0, "g3"), (2, -1, "g4"), (0, -2, "g6")):
            cv.put(cx + dx, cy + dy, c)
        cv.put(cx + 1, cy - 2, "g7")
    cv.outline()
    out.append(cv.img)

    # 6 dry tuft (olive / straw) for worn ground and variety
    cv = tuft(rng, 11, 7, 15, 6, ["o0", "o1", "o2", "o3", "b4", "b5", "b5"])
    cv.outline("o0")
    out.append(cv.img)

    # 7 fern: arching fronds from one crown, leaflets alternating along each frond
    cv = Canvas()
    crown = CELL // 2
    for ang, length, cols in ((-1.0, 13, ("g3", "g5")), (1.0, 13, ("g3", "g5")), (-0.45, 16, ("g4", "g6")),
                              (0.45, 16, ("g4", "g6")), (0.0, 18, ("g4", "g6"))):
        pts: list[tuple[int, int]] = []
        for i in range(length):
            t = i / (length - 1)
            x = crown + ang * t * length * 0.75 + ang * t * t * length * 0.35
            y = CELL - 1 - (length * 0.9) * math.sin(t * math.pi * (0.55 if abs(ang) > 0.2 else 0.5))
            pts.append((int(round(x)), int(round(y))))
        for i, (x, y) in enumerate(pts):
            cv.put(x, y, "g2" if i < 3 else cols[0])
            if 2 < i < length - 1 and i % 2 == 0:
                cv.put(x - 1, y - 1, cols[1])
                cv.put(x + 1, y - 1, cols[1] if i % 4 else cols[0])
        tx, ty = pts[-1]
        cv.put(tx, ty, "g7")
    cv.outline("g1")
    out.append(cv.img)
    return out


def main() -> None:
    tex_dir = os.path.join(ROOT, "resources", "Textures")
    for kind, seed in (("green", 101), ("mid", 202), ("worn", 303)):
        art = paint_ground(kind, seed)
        art.convert("RGB").resize((256, 256), Image.NEAREST).save(os.path.join(tex_dir, f"grass_{kind}.png"))

    sprites = make_sprites()
    atlas = Image.new("RGBA", (CELL * len(sprites), CELL), (0, 0, 0, 0))
    for i, s in enumerate(sprites):
        atlas.paste(s, (i * CELL, 0))
    grass_dir = os.path.join(ROOT, "resources", "grass")
    os.makedirs(grass_dir, exist_ok=True)
    atlas.save(os.path.join(grass_dir, "pixel_grass_atlas.png"))
    print("painted", len(sprites), "sprites and 3 ground tiles")


if __name__ == "__main__":
    main()
