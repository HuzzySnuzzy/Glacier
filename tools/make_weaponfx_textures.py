"""Draws the pictures the weapon effects use (muzzle flashes, impacts, blasts)
into assets/weaponfx/:

  FLIPBOOKS, 1024 x 1024 (one of Roblox's own pages says a flipbook must be):
    flash.png     2 x 2   four muzzle flashes; each shot shows one of them
    jet.png       2 x 2   four tongues of flame out of the barrel, upright
    puff.png      4 x 4   gun smoke billowing out and thinning to nothing
    haze.png      2 x 2   four drifts of dust hanging in the air
    burst.png     4 x 4   dust kicked off a surface
    blood.png     4 x 4   a spray of blood
    splash.png    4 x 4   a round going into water, from the side
    arcs.png      4 x 4   crackling electricity, every frame a new shape
  STILLS:
    ring.png      256     a shock ring
    spark.png     128     one spark, upright
    chip.png      128     a chip of stone          splinter.png  a sliver of wood
    shard.png     128     a piece of glass         leaf.png      a leaf
    hole_stone.png, hole_metal.png, hole_wood.png, hole_glass.png   256
                          the mark a round leaves in each

    python3 tools/make_weaponfx_textures.py [name ...]
    python3 tools/make_weaponfx_textures.py --examples DIR    a moving example of them all

White or grey on transparency (the holes and the glass are in colour): each
is tinted as it is drawn. Upload them (Studio: View > Asset Manager > Bulk
Import) and paste each id into
src/ReplicatedStorage/GlacierModules/WeaponFXImages.luau. Needs numpy and
Pillow. Your own work as long as they are laid out the same way.
"""
import math
import os
import sys

import numpy as np
from PIL import Image, ImageDraw

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "assets", "weaponfx")


def grid(n):
    ax = (np.arange(n) + 0.5) / n * 2 - 1
    return np.meshgrid(ax, ax)          # x right, y DOWN


def step(a, b, v):
    t = np.clip((v - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def freqs(n):
    f = np.fft.fftfreq(n)
    return np.meshgrid(f, f)


def noise(n, rng, scale, power=1.8):
    """Soft tiling noise, -1..1: `scale` is its largest feature, of the picture."""
    fx, fy = freqs(n)
    r = np.hypot(fx, fy) * n
    amp = np.where(r > 0, 1 / np.maximum(r, 1 / scale) ** power, 0)
    f = np.fft.fft2(rng.standard_normal((n, n))) * amp
    v = np.real(np.fft.ifft2(f))
    return v / (np.abs(v).max() + 1e-9)


def blur(v, px):
    if px <= 0:
        return v
    n = v.shape[0]
    fx, fy = freqs(n)
    return np.real(np.fft.ifft2(np.fft.fft2(v) * np.exp(-2 * (math.pi * px) ** 2 * (fx ** 2 + fy ** 2))))


def window(n, inner=0.80, outer=0.96):
    """Nothing at a cell's edge: its neighbours would bleed in."""
    x, y = grid(n)
    return 1 - step(inner, outer, np.maximum(np.abs(x), np.abs(y)))


def rgba(lum, a):
    lum = np.clip(lum, 0, 1)
    if lum.ndim == 2:
        lum = np.repeat(lum[..., None], 3, -1)
    out = np.dstack([lum, np.clip(a, 0, 1)])
    return (out * 255 + 0.5).astype(np.uint8)


def save(name, img):
    os.makedirs(OUT, exist_ok=True)
    Image.fromarray(img, "RGBA").save(os.path.join(OUT, name + ".png"), optimize=True)
    print("wrote %s.png  %d x %d" % (name, img.shape[1], img.shape[0]))


def sheet(frames, across):
    rows = [np.hstack(frames[i:i + across]) for i in range(0, len(frames), across)]
    return np.vstack(rows)


# ----------------------------------------------------------------- the smoke
def tap(q, x, y):
    """The tiling picture `q` read at x, y (1 is once across), smoothly."""
    n = q.shape[0]
    x, y = (x * n) % n, (y * n) % n
    x0, y0 = np.floor(x).astype(int), np.floor(y).astype(int)
    tx, ty = x - x0, y - y0
    tx, ty = tx * tx * (3 - 2 * tx), ty * ty * (3 - 2 * ty)
    x0, y0, x1, y1 = x0 % n, y0 % n, (x0 + 1) % n, (y0 + 1) % n
    return ((q[y0, x0] * (1 - tx) + q[y0, x1] * tx) * (1 - ty)
            + (q[y1, x0] * (1 - tx) + q[y1, x1] * tx) * ty)


def cloud(n, balls, size, t, rough, warp, fields):
    """Smoke `size` across at time `t`: soft balls { x, y, radius, weight },
    broken up by noise that swells as the smoke does (so its billows grow
    instead of sliding through it) and slowly turns over."""
    x, y = grid(n)
    big, mid, fine = fields
    u, v = x / size, y / size
    wx = tap(big, u * 0.25 + 0.05 * t, v * 0.25)
    wy = tap(big, u * 0.25 + 0.5, v * 0.25 - 0.05 * t)
    px, py = x + warp * size * wx, y + warp * size * wy
    d = np.zeros((n, n))
    for bx, by, br, w in balls:
        d += w * np.exp(-((px - bx) ** 2 + (py - by) ** 2) / (br * br))
    u, v = u + 0.18 * wx, v + 0.18 * wy
    lumps = tap(mid, u * 0.30 + 0.03 * t, v * 0.30 + 0.02 * t)
    curls = 1 - np.abs(tap(fine, u * 0.42 - 0.04 * t, v * 0.42 + 0.05 * t)) * 2.4     # ridges: cauliflower
    d = d * (1 + rough * (0.95 * lumps + 0.42 * (curls - 0.45)))
    return np.clip(d, 0, 2.2), curls


def fields(rng, n=256):
    return (noise(n, rng, 0.40, 2.4), noise(n, rng, 0.22, 1.9), noise(n, rng, 0.14, 1.9))


def layered(n, balls, size, t, fs, soft, eaten):
    """Smoke as painters build it: soft see-through puffs laid over each
    other, back to front, each lit from above, its edge eaten away by noise
    (`eaten`, more as it thins). `balls`: { x, y, radius, how thick, its own
    patch of the noise }. Returns its brightness and how much it covers."""
    x, y = grid(n)
    big, mid, fine = fs
    lum, a = np.full((n, n), 0.70), np.zeros((n, n))
    # The whole of it pushed about, so no puff is a circle.
    u, v = x / size, y / size
    px = x + 0.20 * size * tap(big, u * 0.22 + 0.04 * t, v * 0.22)
    py = y + 0.20 * size * tap(big, u * 0.22 + 0.5, v * 0.22 - 0.04 * t)
    for bx, by, br, thick, patch in balls:
        dx, dy = (px - bx) / br, (py - by) / br
        r = np.hypot(dx, dy)
        near = r < 1.7
        if not near.any():
            continue
        gu, gv = dx * 0.11 + patch + 0.05 * t, dy * 0.11 + patch * 1.7 - 0.04 * t
        bumps = tap(mid, gu, gv) + 0.45 * tap(fine, gu * 1.7, gv * 1.7)
        cover = step(0, soft, 1.0 - r + 0.62 * bumps - eaten) * thick * near
        light = np.clip(-0.62 * dy - 0.34 * dx + 0.55 * bumps, -1, 1)
        own = 0.74 + 0.30 * light
        lum = lum * (1 - cover) + own * cover
        a = 1 - (1 - a) * (1 - cover)
    return np.clip(lum, 0.2, 1), a


def puff():
    """Rolling out from the middle and thinning into wisps."""
    n, rng = 256, np.random.default_rng(7)
    balls = [(rng.uniform(0, 6.28), rng.uniform(0, 1) ** 0.55, rng.uniform(0.6, 1.2), rng.uniform(-0.6, 0.6), rng.uniform(0, 1))
             for _ in range(30)]
    fs = fields(rng)
    frames = []
    for i in range(16):
        t = i / 15
        size = 0.28 + 0.52 * (1 - math.exp(-2.6 * t)) / (1 - math.exp(-2.6))
        at = [(math.cos(a + turn * t) * k * size * 0.72, math.sin(a + turn * t) * k * size * 0.72, w * size * 0.47, 0.66 - 0.24 * t, patch)
              for a, k, w, turn, patch in balls]
        lum, a = layered(n, at, size, t, fs, 0.70, -0.10 + 0.66 * t ** 1.3)
        a = a * (1 - step(0.55, 1.06, t)) * window(n, 0.80, 0.98)
        frames.append(rgba(lum, a))
    save("puff", sheet(frames, 4))


def haze():
    """Dust hanging in the air: soft, uneven, no edge to it anywhere."""
    n, rng = 512, np.random.default_rng(41)
    x, y = grid(n)
    cells = []
    for i in range(4):
        big, mid = noise(n, rng, 0.60, 2.6), noise(n, rng, 0.34, 2.3)
        # A few banks of it run together, pushed out of round.
        px, py = x + 0.16 * big, y + 0.16 * np.roll(big, n // 3, 1)
        d = np.zeros((n, n))
        for _ in range(9):
            turn, out, wide = rng.uniform(0, 6.283), rng.uniform(0, 0.42), rng.uniform(0.20, 0.36)
            d += rng.uniform(0.35, 0.8) * np.exp(-((px - math.cos(turn) * out) ** 2 + (py - math.sin(turn) * out * 0.8) ** 2) / wide ** 2)
        a = 1 - np.exp(-0.75 * d * np.clip(1 + 0.75 * mid, 0.2, 2))
        lum = 0.90 + 0.12 * mid - 0.06 * y
        cells.append(rgba(np.clip(lum, 0, 1), a * np.exp(-(np.hypot(x, y) / 0.80) ** 5) * window(n, 0.72, 0.97)))
    save("haze", sheet(cells, 2))


def flung(n, t, bits, fast, wide):
    """Drops (or grit) flung out from the middle and slowing: how much of
    each point they cover. `bits`: { angle, how far, size }."""
    N = n * 3
    img = Image.new("L", (N, N), 0)
    dr = ImageDraw.Draw(img)
    far, near = 1 - math.exp(-fast * (t + 0.05)), 1 - math.exp(-fast * max(t - 0.03, 0))
    c = N / 2
    for ang, reach, size in bits:
        s = size * wide * (1 - 0.5 * t)
        at = [(c * (1 + math.cos(ang) * reach * k * 0.86), c * (1 + math.sin(ang) * reach * k * 0.86)) for k in (near, far)]
        dr.line(at, fill=255, width=max(1, int(s)))
        dr.ellipse([at[1][0] - s, at[1][1] - s, at[1][0] + s, at[1][1] + s], fill=255)
    return np.asarray(img.resize((n, n), Image.LANCZOS)) / 255 * window(n)


def fingers(rng, count, knots):
    """Plumes thrown out from the middle: { angle, how far along (0..1),
    reach, girth } for each ball of each plume."""
    out = []
    for i in range(count):
        a = (i + rng.uniform(-0.35, 0.35)) * 6.283 / count
        reach, girth = rng.uniform(0.45, 1.0), rng.uniform(0.7, 1.25)
        for k in range(knots):
            u = (k + rng.uniform(0, 0.8)) / knots
            out.append((a + rng.normal(0, 0.10), u, reach, girth))
    return out


def burst():
    """Dust kicked off a hard surface: plumes first, then a hanging haze."""
    n, rng = 256, np.random.default_rng(23)
    grit = [(rng.uniform(0, 6.28), rng.uniform(0.35, 0.98), rng.uniform(1.0, 3.0)) for _ in range(54)]
    plumes = [q + (rng.uniform(0, 1),) for q in fingers(rng, 9, 5)]
    fs = fields(rng)
    frames = []
    for i in range(16):
        t = i / 15
        go = 1 - math.exp(-4.4 * (t + 0.05))
        size = 0.20 + 0.56 * go
        at = [(math.cos(a) * u * reach * go * 0.80, math.sin(a) * u * reach * go * 0.80,
               girth * (0.055 + 0.19 * go * (0.55 + 0.45 * u)), 0.72 - 0.30 * t, patch) for a, u, reach, girth, patch in plumes]
        lum, a = layered(n, at, size, t, fs, 0.58, -0.08 + 0.72 * t ** 1.2)
        a = a * (1 - step(0.50, 1.06, t)) * window(n, 0.80, 0.98)
        g = flung(n, t, grit, 3.4, 1.15) * (1 - step(0.5, 0.95, t))
        frames.append(rgba(lum * (1 - 0.45 * g), 1 - (1 - a) * (1 - 0.85 * g)))
    save("burst", sheet(frames, 4))


def blood():
    """A mist, threads torn out of it, and drops flung past both."""
    n, rng = 256, np.random.default_rng(5)
    drops = [(rng.uniform(0, 6.28), rng.uniform(0.25, 1.0) ** 0.8, rng.uniform(0.9, 4.6)) for _ in range(110)]
    plumes = fingers(rng, 15, 9)
    fs = fields(rng)
    frames = []
    for i in range(16):
        t = i / 15
        go = 1 - math.exp(-3.6 * (t + 0.05))
        size = 0.16 + 0.56 * go
        # Threads: beads along each plume, smaller further out, pulled apart.
        at = [(math.cos(a) * (0.15 * go + u * reach * go * 0.80), math.sin(a) * (0.15 * go + u * reach * go * 0.80),
               girth * (0.040 + 0.030 * go) * (1.25 - 0.7 * u), 0.85) for a, u, reach, girth in plumes]
        d, curls = cloud(n, at, size, t, 1.25, 0.20, fs)
        cut = 0.32 + 0.55 * t
        wet = step(cut, cut + 0.12, d)
        haze = [(bx * 0.9, by * 0.9, br * 2.1, 0.13) for bx, by, br, _ in at]
        m, _ = cloud(n, haze, size, t, 1.0, 0.30, fs)
        mist = (1 - np.exp(-np.clip(m - 0.10 - 0.45 * t, 0, None) * 1.7)) * 0.72 * (1 - step(0.35, 0.95, t))
        g = flung(n, t, drops, 3.0, 1.25)
        body = 1 - (1 - wet) * (1 - g)
        gy, gx = np.gradient(blur(body, 1.3))
        shine = np.clip(-(gx + gy) * 4.0, 0, 1) ** 1.5
        lum = 0.60 + 0.12 * (curls - 0.5) + 0.50 * shine + 0.16 * mist * (1 - body)
        a = 1 - (1 - body * 0.95) * (1 - mist)
        frames.append(rgba(lum, a * (1 - step(0.60, 1.0, t)) * window(n)))
    save("blood", sheet(frames, 4))


def splash():
    """From the side, its middle the water line: a crown and a spike rising
    out of it, breaking into drops and falling back."""
    n, up = 256, 3
    rng = np.random.default_rng(12)
    N = n * up
    drops = []
    for _ in range(120):
        side = rng.uniform(-1, 1)
        drops.append((side * rng.uniform(0.25, 0.62), rng.uniform(0.9, 1.9) * (1 - 0.35 * abs(side)), rng.uniform(1.4, 4.2), rng.uniform(0, 0.10)))
    for _ in range(46):
        drops.append((rng.uniform(-0.10, 0.10), rng.uniform(1.7, 2.45), rng.uniform(2, 5.5), rng.uniform(0, 0.16)))
    fall = 3.6
    x, y = grid(n)
    frames = []
    for i in range(16):
        t = (i + 0.6) / 16
        img = Image.new("L", (N, N), 0)
        dr = ImageDraw.Draw(img)
        for vx, vy, size, late in drops:
            for back, bright in ((0.05, 90), (0.025, 170), (0.0, 255)):
                tt = t - late - back
                if tt <= 0:
                    continue
                px, py = vx * tt, vy * tt - 0.5 * fall * tt * tt
                if py < -0.02:
                    continue
                s = size * (1 - 0.45 * t) * (1 if back == 0 else 0.75)
                cx, cy = N / 2 * (1 + px * 1.25), N / 2 * (1 - py * 1.62)
                dr.ellipse([cx - s, cy - s * 1.5, cx + s, cy + s * 1.5], fill=bright)
        g = np.asarray(img.resize((n, n), Image.LANCZOS)) / 255
        g = np.clip(g + 0.8 * blur(g, 2.2), 0, 1)
        # The sheet of water under the drops: a column that rises and falls.
        h = max(2.05 * t - 0.5 * fall * t * t, 0) * 1.35
        w = 0.055 + 0.16 * t
        rough = noise(n, np.random.default_rng(100 + i), 0.12, 1.4)
        col = step(1.0, 0.25, np.abs(x) / (w * (1.15 - 0.65 * np.clip(-y / max(h, 1e-3), 0, 1))) + rough * 0.45) \
            * step(-h - 0.02, -h + 0.16, y + rough * 0.05) * step(0.03, -0.02, y)
        # The foam it leaves on the surface, seen edge-on.
        foam = step(1.0, 0.5, np.hypot(x / (0.12 + 0.62 * t), y / 0.055) + rough * 0.35) * (1 - t)
        a = 1 - (1 - g) * (1 - 0.85 * col * (1 - step(0.45, 0.9, t))) * (1 - 0.8 * foam)
        a *= (1 - step(0.72, 1.0, t)) * window(n)
        lum = 0.80 + 0.2 * g + 0.25 * rough * col
        frames.append(rgba(lum, a))
    save("splash", sheet(frames, 4))


def flash():
    """Seen down or across the barrel: a hot heart, ragged lobes of burning
    gas and thin spikes. Four, so no two shots in a row look alike."""
    n = 512
    x, y = grid(n)
    r, th = np.hypot(x, y), np.arctan2(y, x)
    frames = []
    for k in range(4):
        rng = np.random.default_rng(200 + k)
        warp = noise(n, rng, 0.30, 1.9)
        fine = noise(n, rng, 0.10, 1.5)
        t2 = th + 0.55 * warp * np.clip(r * 1.4, 0, 1)
        arms = rng.integers(5, 8)
        turn = rng.uniform(0, 6.28)
        reach = np.zeros_like(r)
        for j in range(arms):
            a = turn + j * 6.283 / arms + rng.uniform(-0.30, 0.30)
            width = rng.uniform(0.16, 0.34)
            length = rng.uniform(0.42, 0.92)
            da = np.angle(np.exp(1j * (t2 - a)))
            reach = np.maximum(reach, length * np.exp(-(da / width) ** 2))
        reach = np.maximum(reach, 0.27 + 0.10 * warp)
        q = r / reach
        body = np.clip(1.08 - q + 0.30 * fine * np.clip(r * 3, 0, 1), 0, 1)
        body = body ** 1.25
        spikes = np.zeros_like(r)
        for _ in range(7):
            a = rng.uniform(0, 6.28)
            da = np.angle(np.exp(1j * (th - a)))
            L = rng.uniform(0.55, 0.93)
            spikes += np.exp(-(da * r / 0.0065) ** 2) * np.clip(1 - r / L, 0, 1) ** 1.3 * (np.cos(da) > 0)
        heart = np.exp(-(r / 0.13) ** 2)
        glow = 0.35 * np.exp(-(r / 0.33) ** 2)
        v = 1 - (1 - np.clip(body * 1.15, 0, 1)) * (1 - np.clip(spikes * 0.9, 0, 1)) * (1 - heart) * (1 - glow)
        v *= 1 - step(0.80, 0.96, r)
        frames.append(rgba(0.42 + 0.58 * np.clip(v * 1.25, 0, 1), v))
    save("flash", sheet(frames, 2))


def jet():
    """A tongue of flame, upright, its middle in the middle: thin at both
    ends, so it is right whichever way up Roblox lays it along its flight."""
    n = 512
    x, y = grid(n)
    frames = []
    for k in range(4):
        rng = np.random.default_rng(310 + k)
        w1 = noise(n, rng, 0.5, 2.2)
        w2 = noise(n, rng, 0.13, 1.6)
        px = x + 0.045 * w1 + 0.022 * w2
        s = y / 0.88
        prof = np.clip(1 - s * s, 0, 1) ** 0.85
        knots = 1 + 0.30 * np.cos(s * rng.uniform(8, 11) + rng.uniform(0, 6.28)) * (1 - np.abs(s))   # shock diamonds
        width = 0.250 * prof * knots + 1e-4
        q = np.abs(px) / width
        body = np.clip(1.15 - q + 0.55 * w2 * np.clip(q, 0, 1), 0, 1) * step(0, 0.16, prof)
        core = np.exp(-(px / (0.085 * prof * knots + 1e-3)) ** 2) * step(0.05, 0.6, prof)
        licks = np.clip(noise(n, rng, 0.14, 1.6) * 1.8 - 0.35 - np.abs(q - 1.1) * 0.7, 0, 1) * prof
        v = 1 - (1 - body ** 1.4 * 0.92) * (1 - core) * (1 - licks * 0.8)
        v *= window(n, 0.84, 0.97)
        frames.append(rgba(0.40 + 0.60 * np.clip(v * 1.2, 0, 1), v))
    save("jet", sheet(frames, 2))


def bolt(dr, p, q, rng, width, scale, forks, bright=255):
    """A jagged line, split over and over sideways; some of its kinks fork."""
    pts = [p, q]
    off = math.dist(p, q) * 0.23
    while len(pts) < 34:
        new = [pts[0]]
        for a, b in zip(pts, pts[1:]):
            L = math.dist(a, b) or 1
            nx, ny = -(b[1] - a[1]) / L, (b[0] - a[0]) / L
            k = rng.normal(0, 0.5) * off
            new += [((a[0] + b[0]) / 2 + nx * k, (a[1] + b[1]) / 2 + ny * k), b]
        pts = new
        off *= 0.52
    dr.line(pts, fill=bright, width=max(1, int(width * scale)), joint="curve")
    for _ in range(forks):
        a = pts[rng.integers(6, len(pts) - 6)]
        base = math.atan2(q[1] - p[1], q[0] - p[0]) + rng.choice([-1, 1]) * rng.uniform(0.35, 0.95)
        L = math.dist(p, q) * rng.uniform(0.22, 0.5)
        bolt(dr, a, (a[0] + math.cos(base) * L, a[1] + math.sin(base) * L), rng, width * 0.55, scale, 0, int(bright * 0.8))


def arcs():
    n, up = 256, 4
    N = n * up
    frames = []
    for i in range(16):
        rng = np.random.default_rng(900 + i)
        img = Image.new("L", (N, N), 0)
        dr = ImageDraw.Draw(img)
        turn = rng.uniform(0, 6.28)
        count = int(rng.integers(3, 6))
        for j in range(count):
            a = turn + j * 6.283 / count + rng.uniform(-0.5, 0.5)
            L = rng.uniform(0.45, 0.86) * N / 2
            s = rng.uniform(0, 0.10) * N / 2
            bolt(dr, (N / 2 + math.cos(a) * s, N / 2 + math.sin(a) * s),
                 (N / 2 + math.cos(a) * L, N / 2 + math.sin(a) * L), rng, 2.6, up, int(rng.integers(1, 4)))
        g = np.asarray(img.resize((n, n), Image.LANCZOS)) / 255
        x, y = grid(n)
        near = blur(g, 2.4) * 1.9
        far = blur(g, 9) * 2.0
        heart = 0.5 * np.exp(-(np.hypot(x, y) / 0.10) ** 2)
        v = 1 - (1 - np.clip(g * 1.15, 0, 1)) * (1 - np.clip(near, 0, 0.75)) * (1 - np.clip(far, 0, 0.35)) * (1 - heart)
        frames.append(rgba(0.45 + 0.55 * np.clip(g * 1.3 + near * 0.5, 0, 1), v * window(n)))
    save("arcs", sheet(frames, 4))


# ------------------------------------------------------------------ stills
def ring():
    n = 256
    x, y = grid(n)
    r = np.hypot(x, y)
    soft = noise(n, np.random.default_rng(4), 0.3, 1.8)
    edge = 0.86 + 0.008 * soft
    # Sharp outside, trailing off inwards: the front of a wave.
    v = step(edge + 0.05, edge, r) * np.exp(-np.clip(edge - r, 0, None) / 0.13) * (0.8 + 0.25 * soft)
    v += 0.10 * step(0.86, 0.5, r)
    save("ring", rgba(np.full_like(r, 1.0), np.clip(v, 0, 1) * (1 - step(0.92, 0.99, r))))


def spark():
    n = 128
    x, y = grid(n)
    prof = np.clip(1 - np.abs(y) / 0.94, 0, 1)
    core = np.exp(-(x / (0.050 * prof ** 0.7 + 1e-3)) ** 2) * prof ** 0.5
    glow = 0.45 * np.exp(-(x / (0.20 * prof ** 0.8 + 1e-3)) ** 2) * prof
    v = 1 - (1 - core) * (1 - glow)
    save("spark", rgba(0.55 + 0.45 * core, v))


def faceted(n, pts, rng, facets, base=0.72, spread=0.24):
    """A flat polygon broken into facets, each its own shade."""
    up = 4
    N = n * up
    shade = Image.new("L", (N, N), int(base * 255))
    mask = Image.new("L", (N, N), 0)
    P = [((px + 1) / 2 * N, (py + 1) / 2 * N) for px, py in pts]
    ImageDraw.Draw(mask).polygon(P, fill=255)
    dr = ImageDraw.Draw(shade)
    c = (N / 2 + rng.uniform(-0.1, 0.1) * N, N / 2 + rng.uniform(-0.1, 0.1) * N)
    for i in range(len(P)):
        a, b = P[i], P[(i + 1) % len(P)]
        nx, ny = (a[1] + b[1]) / 2 - c[1], (a[0] + b[0]) / 2 - c[0]
        light = (-nx - 0.5 * ny) / (math.hypot(nx, ny) + 1e-6)
        dr.polygon([a, b, c], fill=int(np.clip(base + spread * light, 0, 1) * 255))
    for _ in range(facets):
        a, b = P[rng.integers(len(P))], P[rng.integers(len(P))]
        dr.line([a, b], fill=int(np.clip(base - spread, 0, 1) * 255), width=up)
    size = (n, n)
    return np.asarray(shade.resize(size, Image.LANCZOS)) / 255, np.asarray(mask.resize(size, Image.LANCZOS)) / 255


def chip():
    n, rng = 128, np.random.default_rng(6)
    pts = [(math.cos(a) * r, math.sin(a) * r) for a, r in
           zip(np.linspace(0, 6.283, 8)[:-1] + rng.uniform(-0.25, 0.25, 7), rng.uniform(0.45, 0.88, 7))]
    lum, a = faceted(n, pts, rng, 1)
    save("chip", rgba(lum + 0.14 * noise(n, rng, 0.2, 1.2), a))


def splinter():
    n, rng = 128, np.random.default_rng(8)
    x, y = grid(n)
    pts = [(-0.10, -0.92), (0.03, -0.80), (0.14, -0.30), (0.10, 0.25), (0.15, 0.55), (0.02, 0.94),
           (-0.04, 0.62), (-0.13, 0.35), (-0.09, -0.2), (-0.16, -0.55)]
    _, a = faceted(n, pts, rng, 0)
    grain = np.sin(x * 70 + 2.5 * noise(n, rng, 0.8, 2)) * 0.13
    save("splinter", rgba(0.74 + grain + 0.55 * x, a))


def shard():
    n, rng = 128, np.random.default_rng(10)
    up = 4
    N = n * up
    pts = [(-0.35, -0.86), (0.42, -0.42), (0.62, 0.30), (-0.05, 0.88), (-0.60, 0.12)]
    P = [((px + 1) / 2 * N, (py + 1) / 2 * N) for px, py in pts]
    fill = Image.new("L", (N, N), 0)
    ImageDraw.Draw(fill).polygon(P, fill=255)
    edge = Image.new("L", (N, N), 0)
    dr = ImageDraw.Draw(edge)
    for i, w in enumerate((3, 6, 2, 5, 3)):
        dr.line([P[i], P[(i + 1) % 5]], fill=255, width=w * up // 2)
    dr.line([P[0], ((P[2][0] + P[3][0]) / 2, (P[2][1] + P[3][1]) / 2)], fill=150, width=up)
    f = np.asarray(fill.resize((n, n), Image.LANCZOS)) / 255
    e = np.asarray(edge.resize((n, n), Image.LANCZOS)) / 255
    x, y = grid(n)
    gleam = np.exp(-((x - y * 0.6 + 0.12) / 0.10) ** 2) * f
    save("shard", rgba(0.62 + 0.38 * np.clip(e + gleam, 0, 1), np.clip(f * 0.30 + e * 0.95 + gleam * 0.55, 0, 1)))


def leaf():
    n, rng = 128, np.random.default_rng(14)
    x, y = grid(n)
    s = np.clip((y + 0.88) / 1.62, 0, 1)
    bend = 0.16 * np.sin(s * 2.4)
    w = 0.36 * np.sin(math.pi * s ** 0.8) ** 0.9 * (y > -0.88) * (y < 0.74)
    px = x - bend
    a = step(0.02, -0.02, np.abs(px) - w) * (w > 0.004)
    stem = step(0.045, 0.02, np.abs(px)) * (y > 0.4) * (y < 0.92)
    vein = np.exp(-(px / 0.03) ** 2) + 0.6 * np.exp(-((np.mod(y * 5 + np.abs(px) * 5, 1) - 0.5) / 0.10) ** 2)
    lum = 0.70 + 0.10 * noise(n, rng, 0.3) + 0.17 * np.clip(vein, 0, 1) - 0.18 * (px > 0)
    save("leaf", rgba(lum, np.maximum(a, stem)))


def ragged(n, rng, radius, rough, scale=0.35):
    """An uneven round edge: how far inside it each point is (+ in, - out)."""
    x, y = grid(n)
    return radius + rough * noise(n, rng, scale, 1.7) - np.hypot(x, y)


def over(rgb, a, colour, cover):
    """`colour` painted over what is there."""
    colour = np.asarray(colour, float)
    if colour.ndim == 1:
        colour = np.broadcast_to(colour, rgb.shape)
    cover = np.clip(cover, 0, 1)
    out = a + cover * (1 - a)
    rgb[:] = (colour * cover[..., None] + rgb * (a * (1 - cover))[..., None]) / np.maximum(out, 1e-4)[..., None]
    a[:] = out


def relief(h, strength):
    gy, gx = np.gradient(h)
    return np.clip(-(gx + gy) * strength, -1, 1)


def canvas(n, colour):
    return np.broadcast_to(np.asarray(colour, float), (n, n, 3)).copy(), np.zeros((n, n))


def hole_stone():
    n, rng = 256, np.random.default_rng(41)
    rgb, a = canvas(n, (0.45, 0.43, 0.40))
    dust = ragged(n, rng, 0.74, 0.55, 0.3)
    over(rgb, a, (0.80, 0.78, 0.74), step(-0.05, 0.40, dust) * 0.50)
    flake = ragged(n, rng, 0.47, 0.42, 0.28)                 # the crater where the face came away
    g = relief(blur(np.clip(flake, 0, 0.3), 1.2) + 0.03 * noise(n, rng, 0.08, 1.1), 26)
    face = np.clip(0.60 + 0.34 * g, 0, 1)[..., None] * np.array([1.0, 0.97, 0.92])
    over(rgb, a, face, step(0, 0.035, flake) * 0.96)
    x, y = grid(n)
    th, r = np.arctan2(y, x), np.hypot(x, y)
    cracks = np.zeros((n, n))
    for _ in range(6):
        ang, L = rng.uniform(0, 6.28), rng.uniform(0.6, 0.92)
        da = np.angle(np.exp(1j * (th - ang - 0.35 * noise(n, rng, 0.4, 2))))
        cracks = np.maximum(cracks, np.exp(-(da * r / 0.011) ** 2) * (np.cos(da) > 0) * step(L, L * 0.6, r))
    over(rgb, a, (0.16, 0.15, 0.14), cracks * 0.8)
    pit = ragged(n, rng, 0.19, 0.12, 0.25)
    over(rgb, a, (0.24, 0.22, 0.20), step(-0.07, 0.03, pit) * 0.85)
    over(rgb, a, (0.03, 0.03, 0.03), step(0, 0.05, pit))
    save("hole_stone", rgba(rgb, a * window(n, 0.86, 0.99)))


def hole_metal():
    n, rng = 256, np.random.default_rng(43)
    rgb, a = canvas(n, (0.2, 0.2, 0.2))
    x, y = grid(n)
    r, th = np.hypot(x, y), np.arctan2(y, x)
    over(rgb, a, (0.10, 0.09, 0.09), np.exp(-(r / 0.50) ** 2) * 0.62)                       # soot
    scr = np.clip(noise(n, rng, 0.05, 1.2) * np.cos(th * 34 + 6 * noise(n, rng, 0.3)) * 2.4 - 0.55, 0, 1)
    over(rgb, a, (0.86, 0.87, 0.90), scr * step(0.78, 0.35, r) * step(0.25, 0.36, r) * 0.75)  # paint scraped off
    lip = 0.315 + 0.028 * noise(n, rng, 0.25, 1.8) + 0.012 * np.cos(th * 7 + 1)
    ridge = np.exp(-((r - lip) / 0.052) ** 2)                 # the edge pushed up round it
    light = 0.60 + 0.40 * np.cos(th + 2.35) * np.sign(r - lip) * -1
    over(rgb, a, np.clip(light, 0.12, 1)[..., None] * np.array([0.90, 0.92, 0.96]), ridge * 1.25)
    over(rgb, a, (0.02, 0.02, 0.025), step(lip - 0.02, lip - 0.075, r))
    save("hole_metal", rgba(rgb, a * window(n, 0.86, 0.99)))


def hole_wood():
    n, rng = 256, np.random.default_rng(47)
    rgb, a = canvas(n, (0.45, 0.33, 0.21))
    x, y = grid(n)
    # Wood tears along its grain (up and down here).
    tear = np.zeros((n, n))
    grain = noise(n, rng, 0.5, 2)
    col = np.interp(x[0], np.linspace(-1, 1, 44), rng.uniform(0.15, 1.0, 44))
    reach = 0.20 + 0.66 * col * np.exp(-(x / 0.30) ** 2)
    tear = step(1.0, 0.86, np.abs(y) / np.maximum(reach, 1e-3)) * step(0.46, 0.38, np.abs(x) + 0.05 * grain)
    fibre = 0.5 + 0.5 * np.sin(x * 120 + 5 * grain + 1.5 * noise(n, rng, 0.1))
    pale = (0.66 + 0.26 * fibre)[..., None] * np.array([1.0, 0.80, 0.56])
    over(rgb, a, (0.13, 0.08, 0.05), blur(tear, 4) * 0.55)
    over(rgb, a, pale, tear * 0.95)
    pit = 0.17 + 0.07 * noise(n, rng, 0.2) - np.hypot(x * 1.15, y * 0.8)
    over(rgb, a, (0.22, 0.13, 0.07), step(-0.08, 0.02, pit) * 0.9)
    over(rgb, a, (0.035, 0.02, 0.012), step(0, 0.045, pit))
    save("hole_wood", rgba(rgb, a * window(n, 0.86, 0.99)))


def hole_glass():
    n, up = 256, 4
    rng = np.random.default_rng(53)
    N = n * up
    img = Image.new("L", (N, N), 0)
    dr = ImageDraw.Draw(img)
    def crack(r, a, L, width, bright):
        """Out from the middle, all but straight; some split on the way."""
        P = [(r, a)]
        while r < L:
            r += rng.uniform(0.05, 0.13)
            a += rng.normal(0, 0.022) / (0.4 + r)
            P.append((min(r, L), a))
            if width > 0.8 and rng.random() < 0.20:
                crack(r, a + rng.choice([-1, 1]) * 0.05, min(L, r + rng.uniform(0.15, 0.4)), width * 0.6, int(bright * 0.8))
                a += rng.choice([-1, 1]) * rng.uniform(0.02, 0.07)
        q = [(N / 2 * (1 + math.cos(b) * k), N / 2 * (1 + math.sin(b) * k)) for k, b in P]
        for i, (p0, p1) in enumerate(zip(q, q[1:])):
            t = i / len(q)
            dr.line([p0, p1], fill=int(bright * (1 - 0.5 * t)), width=max(1, int(up * width * (1 - 0.6 * t))))
        return P

    spokes = [crack(0.06, a, rng.uniform(0.38, 0.95), rng.uniform(1.0, 1.9), 255)
              for a in np.linspace(0, 6.283, 20)[:-1] + rng.uniform(-0.14, 0.14, 19)]
    for r0, chance in ((0.20, 0.75), (0.33, 0.35)):          # short cracks round it, near the middle
        for i in range(19):
            if rng.random() < chance:
                a0, a1 = spokes[i][0][1], spokes[(i + 1) % 19][0][1]
                k0, k1 = r0 + rng.uniform(-0.05, 0.05), r0 + rng.uniform(-0.05, 0.05)
                dr.line([(N / 2 * (1 + math.cos(a0) * k0), N / 2 * (1 + math.sin(a0) * k0)),
                         (N / 2 * (1 + math.cos(a1) * k1), N / 2 * (1 + math.sin(a1) * k1))], fill=170, width=up)
    c = np.asarray(img.resize((n, n), Image.LANCZOS)) / 255
    x, y = grid(n)
    r = np.hypot(x, y)
    rgb, a = canvas(n, (0.90, 0.96, 1.0))
    crush = step(0.24, 0.08, r + 0.10 * noise(n, rng, 0.1, 1.3))
    over(rgb, a, (0.86, 0.93, 0.98), np.exp(-(r / 0.40) ** 2) * 0.22)
    over(rgb, a, (0.95, 0.985, 1.0), np.clip(c * 1.1, 0, 1) * 0.92)
    over(rgb, a, np.clip(0.80 + 0.35 * noise(n, rng, 0.05, 1.0), 0, 1)[..., None] * np.array([0.95, 0.98, 1.0]), crush * 0.92)
    over(rgb, a, (0.05, 0.06, 0.07), step(0.075, 0.05, r + 0.02 * noise(n, rng, 0.2)))
    save("hole_glass", rgba(rgb, a * window(n, 0.90, 0.995)))


ALL = [flash, jet, puff, haze, burst, blood, splash, arcs, ring, spark, chip, splinter, shard, leaf,
       hole_stone, hole_metal, hole_wood, hole_glass]

if __name__ == "__main__":
    if len(sys.argv) > 2 and sys.argv[1] == "--examples":     # what they look like in use
        from art import weaponfx_examples
        weaponfx_examples.main(sys.argv[2])
        sys.exit()
    want = set(sys.argv[1:])
    for fn in ALL:
        if not want or fn.__name__ in want:
            fn()
