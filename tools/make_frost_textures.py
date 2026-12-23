"""Draws the pictures the freeze uses (Player/Wetness, Player/FrostEdge) into
assets/frost/:

    frost.png      512         ice crystals grown over a body or a gun; tiles
    frostedge.png  1024 x 576  frost creeping in from the edges of the screen

    python3 tools/make_frost_textures.py [--examples DIR]

Upload them (Studio: View > Asset Manager > Bulk Import) and paste each id
into src/ReplicatedStorage/GlacierModules/RainImages.luau. Needs numpy and
Pillow. --examples also draws frost growing over a gun (a drawing, not the
game).

SEEDS, where the crystals of frost.png start, are also in Player/Wetness,
which has them grow outward from there: change both (tools/test_wetness.lua
checks).
"""
import math
import os
import sys

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "assets", "frost")
# Shares of the tile, from its top left.
SEEDS = [(0.13, 0.16), (0.47, 0.08), (0.82, 0.22), (0.29, 0.43), (0.64, 0.41),
         (0.95, 0.57), (0.12, 0.72), (0.45, 0.70), (0.77, 0.80), (0.30, 0.93)]


def step(a, b, v):
    t = np.clip((v - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def noise(rng, w, h, cells, wrap=True):
    """Smooth, 0..1; tiles."""
    gh, gw = max(2, round(cells * h / w)), cells
    g = rng.random((gh, gw))
    y, x = np.meshgrid(np.arange(h) / h * gh, np.arange(w) / w * gw, indexing="ij")
    x0, y0 = np.floor(x).astype(int), np.floor(y).astype(int)
    fx, fy = x - x0, y - y0
    fx, fy = fx * fx * (3 - 2 * fx), fy * fy * (3 - 2 * fy)
    at = lambda i, j: g[j % gh, i % gw]
    return (at(x0, y0) * (1 - fx) + at(x0 + 1, y0) * fx) * (1 - fy) + (at(x0, y0 + 1) * (1 - fx) + at(x0 + 1, y0 + 1) * fx) * fy


def fern(rng, x, y, turn, length, out, wide=1.0, depth=0, curl=0.0, k=1.0):
    """One plume of ice: a spine that curls, needles off both sides leaning
    toward its tip, needles off those. Into `out`: (x0, y0, x1, y1, width,
    strength)."""
    every = [3.6, 3.0][min(depth, 1)]
    n = max(3, int(length / every))
    px, py, a = x, y, turn
    lean = math.radians(rng.uniform(38, 56))
    wave, off = rng.uniform(0.02, 0.05), rng.uniform(0, 6)
    for i in range(n):
        t = i / n
        nx, ny = px + math.cos(a) * every, py + math.sin(a) * every
        out.append((px, py, nx, ny, wide * [1.5 - 1.0 * t, 0.7][min(depth, 1)], k * [0.95 - 0.35 * t, 0.62][min(depth, 1)]))
        if depth < 2 and i > 0:
            reach = length * (0.42 if depth == 0 else 0.3) * (1 - t) ** 0.7 * min(1, 0.3 + t * 3.2)
            for side in (-1, 1):
                r = reach * rng.uniform(0.45, 1.1)
                if r > 2.5 and rng.random() < 0.9:
                    b = a + side * lean * rng.uniform(0.85, 1.15)
                    if depth == 0 and r > 10:
                        fern(rng, nx, ny, b, r, out, wide, 1, -side * 0.5 / max(r, 1), k)
                    else:
                        out.append((nx, ny, nx + math.cos(b) * r, ny + math.sin(b) * r, wide * 0.55, k * rng.uniform(0.3, 0.6)))
        px, py = nx, ny
        a += curl * every + rng.normal(0, 0.03) + wave * math.sin(off + i * 0.35)


def draw(lines, w, h, wrap, up=3):
    """The lines, strongest on top, as strength 0..1."""
    img = Image.new("L", (w * up, h * up), 0)
    d = ImageDraw.Draw(img)
    for x0, y0, x1, y1, wide, k in sorted(lines, key=lambda l: l[5]):
        for ox in ((-w, 0, w) if wrap else (0,)):
            for oy in ((-h, 0, h) if wrap else (0,)):
                a = ((x0 + ox) * up, (y0 + oy) * up, (x1 + ox) * up, (y1 + oy) * up)
                if max(a[0], a[2]) > -9 and min(a[0], a[2]) < w * up + 9 and max(a[1], a[3]) > -9 and min(a[1], a[3]) < h * up + 9:
                    d.line(a, fill=int(255 * min(k, 1)), width=max(1, round(wide * up)))
    return np.asarray(img.resize((w, h), Image.BOX), float) / 255


def soft(a, r, wrap):
    if wrap:
        a = np.pad(a, 24, mode="wrap")
    b = np.asarray(Image.fromarray((np.clip(a, 0, 1) * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(r)), float) / 255
    return b[24:-24, 24:-24] if wrap else b


def ice(strength, grain, wrap):
    """How crystals look: white ridges lit from above, a blue foot."""
    high = soft(strength, 1.0, wrap)
    lit = np.clip((np.roll(high, -1, 0) - np.roll(high, 1, 0)) * 2.4, -1, 1)
    v = np.clip(0.62 + 0.34 * strength + 0.3 * lit + 0.1 * (grain - 0.5), 0, 1)[..., None]
    deep, pale = np.array([140, 182, 226.0]), np.array([250, 253, 255.0])
    return deep + (pale - deep) * v


def save(name, rgb, alpha):
    a = (np.clip(alpha, 0, 1) * 255 + 0.5).astype(np.uint8)
    img = np.dstack([np.clip(rgb, 0, 255).astype(np.uint8), a])
    Image.fromarray(img, "RGBA").save(os.path.join(OUT, name + ".png"), optimize=True)
    print("wrote", name + ".png", img.shape[1], "x", img.shape[0], "covers %d%%" % (100 * (a > 40).mean()))


def frost():
    n = 512
    rng = np.random.default_rng(1911)
    lines = []
    for i, (sx, sy) in enumerate(SEEDS):
        # A few plumes fanning out one way, one big, not a star.
        turn, arms, fan = rng.uniform(0, 2 * math.pi), rng.integers(4, 7), rng.uniform(2.4, 4.6)
        big = rng.integers(0, arms)
        for j in range(arms):
            fern(rng, sx * n, sy * n, turn + fan * (j / (arms - 1) - 0.5) + rng.normal(0, 0.15),
                 rng.uniform(130, 210) if j == big else rng.uniform(44, 125), lines, 1.0, 0,
                 rng.choice((-1, 1)) * rng.uniform(0.002, 0.011), rng.uniform(0.75, 1.0))
    s = draw(lines, n, n, True)
    fine = soft(rng.random((n, n)), 0.75, True)
    coarse = soft(rng.random((n, n)), 1.7, True)
    patch = noise(rng, n, n, 6) * 0.55 + noise(rng, n, n, 15) * 0.45
    # Rime between and under them, in grains: thick close to them, worn thin
    # in patches.
    near = soft(s, 9, True)
    thick = np.clip(0.30 + 1.15 * near + 0.8 * (patch - 0.45), 0.05, 0.9)
    rime = thick * (0.42 + 0.5 * step(0.45, 0.58, fine) + 0.4 * step(0.47, 0.56, coarse))
    alpha = 1 - (1 - np.clip(s, 0, 0.95)) * (1 - np.clip(rime, 0, 0.8))
    return ice(np.maximum(s, rime * 0.85), fine, True), np.clip(alpha * 1.2 - 0.03, 0, 0.97)


def frostedge():
    w, h = 1024, 576
    rng = np.random.default_rng(78)
    lines = []

    def corner(x, y):
        return min(math.hypot((x - cx) / w * 1.6, (y - cy) / h) for cx in (0, w) for cy in (0, h))
    around, at = 2 * (w + h), 0.0
    while at < around:
        if at < w: x, y, a = at, -14, 90
        elif at < w + h: x, y, a = w + 14, at - w, 180
        elif at < 2 * w + h: x, y, a = 2 * w + h - at, h + 14, 270
        else: x, y, a = -14, around - at, 0
        # Longest at the corners, leaning and curling along the edge as much
        # as in.
        big = 1.45 - 1.0 * min(corner(x, y) / 0.5, 1)
        side = rng.choice((-1, 1))
        fern(rng, x, y, math.radians(a + side * rng.uniform(5, 52)), big * rng.uniform(50, 165), lines, 1.0, 0,
             -side * rng.uniform(0.0, 0.009), rng.uniform(0.5, 1.0))
        at += rng.uniform(7, 30)
    s = draw(lines, w, h, False, 2)
    y, x = np.meshgrid(np.arange(h), np.arange(w), indexing="ij")
    # How far in from the edge, 0 at it; the corners cut round.
    u, v = np.abs(x / (w - 1) * 2 - 1), np.abs(y / (h - 1) * 2 - 1)
    inn = 1 - (u ** 4 + v ** 4) ** 0.25
    patch = noise(rng, w, h, 9) * 0.6 + noise(rng, w, h, 27) * 0.4
    fine = soft(rng.random((h, w)), 0.8, False)
    coarse = soft(rng.random((h, w)), 2.0, False)
    haze = (1 - step(-0.08, 0.30, inn + 0.3 * (patch - 0.5))) ** 1.7
    rime = haze * (0.5 + 0.4 * step(0.45, 0.58, fine) + 0.35 * step(0.47, 0.55, coarse)) * 0.8
    ridge = s * (1 - step(0.08, 0.5, inn + 0.16 * (patch - 0.5)))
    alpha = 1 - (1 - np.clip(ridge * 1.15, 0, 0.92)) * (1 - np.clip(rime + 0.35 * soft(ridge, 6, False), 0, 0.85))
    return ice(np.maximum(ridge, rime * 0.85), fine, False), alpha * 0.95


if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    save("frost", *frost())
    save("frostedge", *frostedge())
    if "--examples" in sys.argv:
        sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "art"))
        import frost_examples
        frost_examples.main(sys.argv[sys.argv.index("--examples") + 1])
