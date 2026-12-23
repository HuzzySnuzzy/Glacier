"""Draws the pictures rain and snow use (Player/Rain) into assets/rain/:

    streaks.png  512   falling drops, white on transparency: one particle is
                       a whole picture of them
    splash.png   512   a drop bursting: four frames, 2 x 2 (a flipbook)
    ripple.png   256   the ring it leaves on the ground
    beads.png    512   water beaded on a body or a gun; tiles
    drip.png      64   a drop falling off one
    snow.png     512   snowflakes, near and far: one particle is a whole
                       picture of them, turning slowly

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


def beads():
    """Drops standing on a surface: faint, a dark foot, a lit edge, a glint.
    Laid out round the edges, so it tiles."""
    n = 512
    A, S, placed = np.zeros((n, n)), np.full((n, n), 0.7), []
    for _ in range(6000):
        r = 2.2 + 15 * rng.random() ** 5
        x, y = rng.uniform(0, n), rng.uniform(0, n)
        gap = lambda a, b: min(abs(a - b), n - abs(a - b))
        if any(math.hypot(gap(x, a), gap(y, b)) < (r + c) * 1.15 for a, b, c in placed):
            continue
        placed.append((x, y, r))
        if len(placed) >= 330:
            break
    ax = np.arange(n) + 0.5
    for x, y, r in placed:
        wob = [(rng.normal(0, 0.09) / k, k, rng.uniform(0, 6)) for k in range(2, 5)]
        dx = ((ax - x + n / 2) % n - n / 2)[None, :] / r
        dy = ((ax - y + n / 2) % n - n / 2)[:, None] / (r * 1.12)
        near = (np.abs(dx) < 1.5) & (np.abs(dy) < 1.5)
        dx, dy = np.broadcast_to(dx, (n, n))[near], np.broadcast_to(dy, (n, n))[near]
        th = np.arctan2(dy, dx)
        d = np.hypot(dx, dy) / (1 + sum(a * np.sin(k * th + p) for a, k, p in wob))
        inside = 1 - step(0.86, 1.08, d)
        glint = np.exp(-(((dx + 0.3) / 0.24) ** 2 + ((dy + 0.4) / 0.2) ** 2))
        lit = step(0.25, 0.9, dy) * (1 - step(0.8, 1.0, d))
        dark = step(0.5, 0.95, d) * step(-0.9, 0.4, -dy)
        a = inside * np.clip(0.10 + 0.95 * glint + 0.5 * lit + 0.4 * dark, 0, 1)
        A[near] = np.maximum(A[near], a)
        S[near] = np.where(inside > 0.01, np.clip(0.55 + 0.6 * glint + 0.35 * lit - 0.5 * dark, 0.05, 1), S[near])
    return A, S


def drip():
    X, Y = grid(64)
    w = 0.1 + 0.26 * step(-0.9, 0.45, Y)
    foot = np.hypot(X / 0.36, (Y - 0.45) / 0.36)
    tail = (1 - step(0.5, 1.0, np.abs(X) / w)) * step(-0.9, 0.2, Y) * (Y < 0.45)
    return np.maximum(tail * 0.75, (1 - step(0.75, 1.0, foot)) * 0.85)


def snow():
    """Soft tufts, never two alike: a few near ones with some shape to them, the
    rest little more than blurs. Kept off the edges, so it can turn."""
    n, size = 512, 512
    A, placed = np.zeros((n, n)), []
    ax = np.arange(n) + 0.5
    X, Y = np.meshgrid(ax, ax)
    radii = [9.5, 8.5, 8, 7.2, 6.6, 6.2, 5.6, 5.2, 4.8, 4.5] + list(rng.uniform(2.4, 4.2, 16))
    for r in radii:
        for _ in range(400):
            a, d = rng.uniform(0, 2 * math.pi), 0.9 * size / 2 * math.sqrt(rng.random())
            x, y = size / 2 + d * math.cos(a), size / 2 + d * math.sin(a)
            if all(math.hypot(x - u, y - v) > 34 + r + w for u, v, w in placed):
                break
        placed.append((x, y, r))
        near = (np.abs(X - x) < r * 3) & (np.abs(Y - y) < r * 3)
        dx, dy = (X[near] - x) / r, (Y[near] - y) / r
        # Clumped: a few soft lumps leaning on each other.
        a = np.exp(-(dx ** 2 + dy ** 2) / 0.42) * 0.85
        for _ in range(5 if r > 4.4 else 2):
            t, o, w = rng.uniform(0, 2 * math.pi), rng.uniform(0.35, 0.75), rng.uniform(0.22, 0.42)
            a = over(a, rng.uniform(0.35, 0.7) * np.exp(-((dx - o * math.cos(t)) ** 2 + (dy - o * math.sin(t)) ** 2) / w ** 2))
        a *= 1 - step(1.5, 2.6, np.hypot(dx, dy))
        A[near] = over(A[near], a * (0.95 if r > 4.4 else 0.7))
    return A


if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    save("streaks", streaks())
    save("splash", splash())
    save("ripple", ripple())
    save("beads", *beads())
    save("drip", drip())
    save("snow", snow())
