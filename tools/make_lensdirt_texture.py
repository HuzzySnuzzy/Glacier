"""Draws the lens dirt Player/Flares lights up into assets/flares/dirt.png:
one 1024 x 1024 sheet, white on transparency, four pictures of 512 --

    dust      | smudges          (top left     | top right)
    scratches | dried droplets   (bottom left  | bottom right)

each fading out before its edge, so they overlap on screen without a seam.

    python3 tools/make_lensdirt_texture.py

Upload it (Studio: View > Asset Manager > Bulk Import) and paste its id as
`dirt` in src/ReplicatedStorage/GlacierModules/FlareImages.luau. Needs numpy.
A sheet of your own works as long as it is laid out the same way.
"""
import math
import os

import numpy as np

from make_flare_textures import OUT, write_png

N = 512
rng = np.random.default_rng(7413)
AX = (np.arange(N) + 0.5) / N * 2 - 1
X, Y = np.meshgrid(AX, AX)


def step(a, b, v):
    t = np.clip((v - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def noise(cells, cells_y=None):
    """Smooth value noise, 0..1, `cells` across (and `cells_y` down)."""
    cy = cells_y or cells
    grid = rng.random((cy + 2, cells + 2))
    u, v = (AX + 1) / 2 * cells, (AX + 1) / 2 * cy
    iu, iv = u.astype(int), v.astype(int)
    fu, fv = u - iu, v - iv
    fu, fv = fu * fu * (3 - 2 * fu), (fv * fv * (3 - 2 * fv))[:, None]
    top = grid[iv][:, iu] * (1 - fu) + grid[iv][:, iu + 1] * fu
    low = grid[iv + 1][:, iu] * (1 - fu) + grid[iv + 1][:, iu + 1] * fu
    return top * (1 - fv) + low * fv


def clouds(cells, octaves=5):
    total, weight = 0, 0
    for o in range(octaves):
        total = total + noise(cells * 2 ** o) * 0.55 ** o
        weight += 0.55 ** o
    return total / weight


def over(a, b):
    return 1 - (1 - a) * (1 - np.clip(b, 0, 1))


EDGE = 1 - step(0.62, 0.97, np.hypot(X, Y) + (clouds(4) - 0.5) * 0.25)


def spread():
    """A place in the picture, thinner toward its edge."""
    r, t = 0.9 * math.sqrt(rng.random()), rng.uniform(0, math.tau)
    return r * math.cos(t), r * math.sin(t)


def stamp(img, x, y, reach, draw):
    """draw(dx, dy) over the pixels within `reach` of x, y only."""
    px = lambda v: int((v + 1) / 2 * N)
    i0, i1 = max(px(x - reach), 0), min(px(x + reach) + 2, N)
    j0, j1 = max(px(y - reach), 0), min(px(y + reach) + 2, N)
    if i0 < i1 and j0 < j1:
        s = (slice(j0, j1), slice(i0, i1))
        img[s] = over(img[s], draw(X[s] - x, Y[s] - y))


def grain(img, x, y, r, a, soft):
    """A speck: not round, its edge sharp or `soft` (out of focus)."""
    p, q, turn = rng.uniform(0, 6), rng.uniform(0, 6), rng.uniform(0, 3.14)
    k, m = rng.uniform(0, 0.12), rng.uniform(0, 0.12)
    squash = rng.uniform(0.5, 1)
    def draw(dx, dy):
        u = dx * math.cos(turn) + dy * math.sin(turn)
        v = (-dx * math.sin(turn) + dy * math.cos(turn)) / squash
        d = np.hypot(u, v) / (r * (1 + k * np.sin(3 * np.arctan2(v, u) + p) + m * np.sin(5 * np.arctan2(v, u) + q)))
        return a * (1 - step(1 - soft, 1 + soft, d))
    stamp(img, x, y, r * (1.5 + soft), draw)


def line(img, points, width, alpha):
    """A thin stroke through `points`, its strength given along it."""
    for (x0, y0), (x1, y1), a in zip(points, points[1:], alpha):
        cx, cy = (x0 + x1) / 2, (y0 + y1) / 2
        dx0, dy0 = x1 - x0, y1 - y0
        L2 = dx0 * dx0 + dy0 * dy0 + 1e-12
        def draw(dx, dy):
            px, py = dx + cx - x0, dy + cy - y0
            t = np.clip((px * dx0 + py * dy0) / L2, 0, 1)
            return a * np.exp(-((px - t * dx0) ** 2 + (py - t * dy0) ** 2) / width ** 2)
        s = (slice(None), slice(None))
        reach = math.sqrt(L2) / 2 + width * 3
        # The brighter of the two, so joints do not show as beads.
        px = lambda v: int((v + 1) / 2 * N)
        i0, i1 = max(px(cx - reach), 0), min(px(cx + reach) + 2, N)
        j0, j1 = max(px(cy - reach), 0), min(px(cy + reach) + 2, N)
        if i0 < i1 and j0 < j1:
            s = (slice(j0, j1), slice(i0, i1))
            img[s] = np.maximum(img[s], draw(X[s] - cx, Y[s] - cy))


def dust():
    img = 0.10 * step(0.45, 0.85, clouds(5))            # a film of fine grey
    for _ in range(900):
        x, y = spread()
        grain(img, x, y, 0.0035 + 0.006 * rng.random() ** 3, rng.uniform(0.25, 0.95), 0.45)
    for _ in range(46):
        x, y = spread()
        grain(img, x, y, rng.uniform(0.010, 0.021), rng.uniform(0.3, 0.75), 0.35)
    for _ in range(16):                                  # out of focus
        x, y = spread()
        grain(img, x, y, rng.uniform(0.03, 0.065), rng.uniform(0.06, 0.14), 0.3)
    for _ in range(9):                                   # lint
        x, y = spread()
        t, bend, pts = rng.uniform(0, math.tau), rng.uniform(-0.35, 0.35), []
        for _ in range(14):
            pts.append((x, y))
            x, y = x + math.cos(t) * 0.011, y + math.sin(t) * 0.011
            t += bend + rng.normal(0, 0.12)
        line(img, pts, 0.0032, [rng.uniform(0.4, 0.7)] * 13)
    return img


def smudges():
    # A wipe of a greasy cloth: bands of fine lines along an arc.
    r = np.hypot(X + 0.25, Y - 1.7)
    bands = np.interp(r.ravel() * 210 % 700, np.arange(701), rng.random(701)).reshape(r.shape)
    wide = np.interp(r.ravel() * 34 % 90, np.arange(91), rng.random(91)).reshape(r.shape)
    wipe = step(0.35, 0.95, 0.45 * bands + 0.55 * wide) * step(0.42, 0.72, clouds(3))
    img = 0.42 * wipe * (0.6 + 0.4 * noise(90))
    img = over(img, 0.12 * step(0.5, 0.8, clouds(3)))
    # And a drier one across it, the other way.
    r2 = np.hypot(X - 1.9, Y + 0.6)
    fine = np.interp(r2.ravel() * 260 % 800, np.arange(801), rng.random(801)).reshape(r2.shape)
    broad = np.interp(r2.ravel() * 26 % 80, np.arange(81), rng.random(81)).reshape(r2.shape)
    img = over(img, 0.26 * step(0.4, 0.95, 0.5 * fine + 0.5 * broad) * step(0.45, 0.75, clouds(3)) * (0.5 + 0.5 * clouds(14, 3)))
    for _ in range(150):
        x, y = spread()
        grain(img, x, y, rng.uniform(0.003, 0.007), rng.uniform(0.2, 0.6), 0.45)
    return img


def scratches():
    img = 0.05 * step(0.5, 0.85, clouds(4))
    for i in range(46):
        x, y = spread()
        long = i < 12
        n = 60 if long else 18
        t = rng.normal(0.5, 0.5) if rng.random() < 0.75 else rng.uniform(0, math.pi)
        bend, seg = rng.normal(0, 0.006), (rng.uniform(0.012, 0.022) if long else rng.uniform(0.005, 0.014))
        x, y = x - math.cos(t) * seg * n / 2, y - math.sin(t) * seg * n / 2
        pts, a, base = [], [], rng.uniform(0.2, 0.75) * (1 if long else 0.7)
        skip = rng.uniform(0, 6)
        for k in range(n + 1):
            pts.append((x, y))
            x, y, t = x + math.cos(t) * seg, y + math.sin(t) * seg, t + bend
            a.append(base * math.sin(math.pi * (k + 0.5) / (n + 1)) * (0.65 + 0.35 * math.sin(k * 0.6 + skip)))
        line(img, pts, rng.uniform(0.0022, 0.0038), a)
    for _ in range(90):
        x, y = spread()
        grain(img, x, y, rng.uniform(0.003, 0.008), rng.uniform(0.2, 0.6), 0.45)
    return img


def droplets():
    # Dried water: a bright broken rim, a thin film and grit inside it.
    img = 0.04 * step(0.5, 0.85, clouds(4))
    film = clouds(12, 4)
    broken = clouds(9, 3)
    placed = []
    for _ in range(420):
        r = 0.012 + 0.085 * rng.random() ** 3.5
        x, y = spread()
        x, y = x * 0.88, y * 0.88
        if any(math.hypot(x - a, y - b) < (r + c) * 1.08 for a, b, c in placed):
            continue
        placed.append((x, y, r))
        terms = [(rng.normal(0, 0.035) * 2 / k, k, rng.uniform(0, 6)) for k in range(2, 7)]
        rim, inside = rng.uniform(0.12, 0.5), rng.uniform(0.04, 0.16)
        d = np.hypot(X - x, Y - y) / r
        th = np.arctan2(Y - y, X - x)
        d = d / (1 + sum(a * np.sin(k * th + p) for a, k, p in terms))
        w = max(0.0045 / r, 0.045)
        ring = np.exp(-((d - 0.93) / w) ** 2) * (0.25 + 0.75 * step(0.35, 0.65, broken))
        soft = 0.25 * np.exp(-((d - 0.85) / (w * 3)) ** 2) * (d < 1)
        img = over(img, rim * (ring + soft) + inside * (1 - step(0.9, 1.0, d)) * step(0.3, 0.8, film))
        if len(placed) >= 80:
            break
    for _ in range(160):
        x, y = spread()
        grain(img, x, y, rng.uniform(0.003, 0.007), rng.uniform(0.2, 0.7), 0.45)
    return img


if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    sheet = np.vstack([np.hstack([dust(), smudges()]), np.hstack([scratches(), droplets()])])
    sheet = np.clip(sheet * np.tile(EDGE, (2, 2)), 0, 1)
    rgba = np.full((2 * N, 2 * N, 4), 255, np.uint8)
    rgba[..., 3] = (sheet * 255 + 0.5).astype(np.uint8)
    write_png(os.path.join(OUT, "dirt.png"), 2 * N, 2 * N, [row.tobytes() for row in rgba])
    print("wrote dirt.png", 2 * N, "x", 2 * N)
