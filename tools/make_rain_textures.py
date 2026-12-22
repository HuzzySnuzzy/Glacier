"""Draws the pictures rain uses (Player/Rain) into assets/rain/:

    streaks.png  512   falling drops, white on transparency: one particle is
                       a whole picture of them
    splash.png   512   a drop bursting: four frames, 2 x 2 (a flipbook)
    ripple.png   256   the ring it leaves on the ground
    lens.png    1024   water on the lens, 2 x 2: a round bead | an uneven one
                       / fine spatter | the trail a running bead leaves

    python3 tools/make_rain_textures.py

Upload them (Studio: View > Asset Manager > Bulk Import) and paste each id
into src/ReplicatedStorage/GlacierModules/RainImages.luau. Needs numpy. Your
own work as long as they are laid out the same way.
"""
import math
import os

import numpy as np

from make_flare_textures import write_png

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "assets", "rain")
rng = np.random.default_rng(1944)


def grid(n):
    ax = (np.arange(n) + 0.5) / n * 2 - 1
    return np.meshgrid(ax, ax)


def step(a, b, v):
    t = np.clip((v - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def over(a, b):
    return 1 - (1 - a) * (1 - np.clip(b, 0, 1))


def save(name, alpha, shade=None):
    n = alpha.shape[0]
    out = np.full((n, n, 4), 255, np.uint8)
    if shade is not None:
        out[..., :3] = (np.clip(shade, 0, 1) * 255 + 0.5).astype(np.uint8)[..., None]
    out[..., 3] = (np.clip(alpha, 0, 1) * 255 + 0.5).astype(np.uint8)
    write_png(os.path.join(OUT, name + ".png"), n, n, [row.tobytes() for row in out])
    print("wrote", name + ".png", n)


def streaks():
    X, Y = grid(512)
    img = np.zeros_like(X)
    columns = rng.permutation(16)
    for i in range(16):
        x = -0.88 + 1.76 * (columns[i] + rng.uniform(0.2, 0.8)) / 16
        half = rng.uniform(0.14, 0.42)
        y = rng.uniform(-0.94 + half, 0.94 - half)
        t = (Y - y) / half                      # -1 its tail (up), 1 its head
        along = step(-1, 0.55, t) * (1 - step(0.8, 1, t))
        width = rng.uniform(0.0035, 0.0075)
        img = over(img, rng.uniform(0.3, 0.9) * along * np.exp(-((X - x) / width) ** 2))
    return img


def splash_frame(age):
    """age 0..1: a crown thrown up from the bottom middle, coming apart."""
    X, Y = grid(256)
    r = np.random.default_rng(7)
    up = (0.8 - Y)                              # height over the ground line
    img = np.zeros_like(X)
    fade = 1 - age ** 1.6
    # The crown: a thin wall of water, wider and lower as it goes.
    wide, tall = 0.16 + 0.42 * age, 0.55 * math.sin(math.pi * min(age * 0.9 + 0.18, 1))
    for s in (-1, 1):
        lean = X - s * wide * (0.55 + 0.6 * np.clip(up / max(tall, 0.05), 0, 1.4))
        img = over(img, 0.75 * fade * np.exp(-(lean / 0.035) ** 2) * step(-0.02, 0.03, up) * (1 - step(tall * 0.5, tall, up)))
    img = over(img, 0.3 * fade * np.exp(-(X / wide) ** 4) * step(0, 0.03, up) * (1 - step(tall * 0.15, tall * 0.7, up)))
    # Drops off its rim, each on its own arc.
    for _ in range(17):
        vx, vy, size = r.uniform(-0.85, 0.85), r.uniform(0.9, 2.3), r.uniform(0.014, 0.034)
        t = 0.12 + age * 0.85
        x, y = vx * t, vy * t - 1.75 * t * t
        if y > 0:
            d = np.hypot(X - x, (up - y) * 0.85)
            img = over(img, (0.95 - 0.5 * age) * (1 - step(size * 0.5, size * 1.3, d)))
    return img * (1 - step(0.9, 1, np.abs(X))) * (1 - step(0.92, 1, np.abs(Y)))


def splash():
    f = [splash_frame(a) for a in (0.08, 0.34, 0.62, 0.9)]
    return np.vstack([np.hstack(f[:2]), np.hstack(f[2:])])


def ripple():
    X, Y = grid(256)
    r, th = np.hypot(X, Y), np.arctan2(Y, X)
    uneven = 0.75 + 0.25 * np.sin(3 * th + 1) * np.sin(2 * th)
    return (0.8 * np.exp(-((r - 0.84) / 0.05) ** 2) * uneven + 0.4 * np.exp(-((r - 0.52) / 0.05) ** 2)
            + 0.08 * (1 - step(0.7, 0.85, r))) * (1 - step(0.94, 1, r))


def bead(X, Y, cx, cy, r, wobble):
    """(alpha, shade) of one drop: it shows the scene upside down, so the sky
    is at its foot; dark at its rim, a glint near its top."""
    dx, dy = (X - cx) / r, (Y - cy) / r
    th = np.arctan2(dy, dx)
    d = np.hypot(dx, dy) / (1 + sum(a * np.sin(k * th + p) for a, k, p in wobble))
    inside = 1 - step(0.94, 1.02, d)
    shade = 0.16 + 0.62 * step(-0.35, 0.95, dy) * (1 - step(0.72, 1, d))
    alpha = inside * (0.20 + 0.45 * step(0.45, 0.98, d) + 0.35 * step(0.1, 0.8, dy) * (1 - step(0.75, 1, d)))
    glint = np.exp(-(((dx + 0.34) / 0.17) ** 2 + ((dy + 0.46) / 0.11) ** 2))
    small = 0.6 * np.exp(-(((dx - 0.3) / 0.3) ** 2 + ((dy - 0.62) / 0.09) ** 2))
    g = np.clip(glint + small, 0, 1) * inside
    return np.maximum(alpha, g * 0.95), shade * (1 - g) + g


def wobble(amount):
    return [(rng.normal(0, amount) / k, k, rng.uniform(0, 6)) for k in range(2, 6)]


def many(places, amount):
    X, Y = grid(512)
    A, S = np.zeros_like(X), np.full_like(X, 0.5)
    for x, y, r in places:
        a, s = bead(X, Y, x, y, r, wobble(amount))
        S = np.where(a > 0.004, s, S)
        A = np.maximum(A, a)
    return A, S


def lens():
    round_ = many([(0, 0, 0.8)], 0.05)
    uneven = many([(-0.2, 0.2, 0.56), (0.5, -0.5, 0.27), (0.66, 0.42, 0.13), (-0.55, -0.66, 0.11)], 0.2)
    spots = []
    for _ in range(900):
        r = 0.012 + 0.06 * rng.random() ** 3
        t, q = rng.uniform(0, math.tau), 0.86 * math.sqrt(rng.random())
        x, y = q * math.cos(t), q * math.sin(t)
        if all(math.hypot(x - a, y - b) > (r + c) * 1.25 for a, b, c in spots):
            spots.append((x, y, r))
        if len(spots) >= 85:
            break
    spatter = many(spots, 0.12)
    # The trail: a wet line, thinner toward its top, with beads left along it.
    X, Y = grid(512)
    mid = 0.05 * np.sin(Y * 5) + 0.02 * np.sin(Y * 13 + 1)
    w = 0.05 + 0.13 * step(-1, 1, Y)
    d = np.abs(X - mid) / w
    ends = step(-1, -0.5, Y) * (1 - step(0.94, 1, Y))
    A = ends * (0.10 * (1 - step(0.8, 1, d)) + 0.34 * np.exp(-((d - 0.9) / 0.16) ** 2))
    S = np.where(X > mid, 0.75, 0.3)
    for y in np.linspace(-0.88, 0.7, 11):
        r = rng.uniform(0.02, 0.05)
        a, s = bead(X, Y, 0.05 * math.sin(y * 5) + rng.uniform(-0.03, 0.03), y, r, wobble(0.1))
        S, A = np.where(a > 0.004, s, S), np.maximum(A, a)
    cells = (round_, uneven, spatter, (A, S))
    lay = lambda k: np.vstack([np.hstack([cells[0][k], cells[1][k]]), np.hstack([cells[2][k], cells[3][k]])])
    return lay(0), lay(1)


if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    save("streaks", streaks())
    save("splash", splash())
    save("ripple", ripple())
    save("lens", *lens())
