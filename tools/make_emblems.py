#!/usr/bin/env python3
"""The rank emblems (GlacierModules.Emblems; docs/CAREER.md): eleven ranks in
each of prestiges 0 to 10, cut out of metal here, and the sign of a credit.

    python3 tools/make_emblems.py          -> assets/emblems/emblems_1.png, _2.png
    python3 tools/make_emblems.py --board FILE     also all of them on one page

Upload the two sheets as images and put their ids in Emblems.SHEETS. 8 x 8
cells of 128 pixels: prestige * 11 + rank - 1, the credit after the last.

A RANK is its shapes (rank_shapes): a bar, chevrons, rockers, a framed bar,
wings, a star. A PRESTIGE is what they are made of (LOOKS): plain gunmetal,
bronze, silver and gold; then the glacier comes in, each its own way. Four is
cobalt with the first frost on it, five steel white with it; six the polar
night, a snow crystal behind it; seven the aurora; eight sapphire ice in a
wreath of frozen leaves; nine all ice, crowned with it. Ten is black ice with
an ember in it, and its last rank a red star in barbed wire.
"""
import math
import multiprocessing
import os
import sys

import numpy as np
from PIL import Image, ImageDraw, ImageFont

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "assets", "emblems")
RANKS, PRESTIGES, ACROSS, CELL = 11, 11, 8, 128
CREDIT = RANKS * PRESTIGES
K = 4                                   # drawn this many times larger
N = CELL * K
PX = 2.0 / N                            # a pixel, in the drawing's measure: -1 to 1, y up
gy, gx = np.mgrid[0:N, 0:N].astype(np.float32)
X, Y = (gx + 0.5) * PX - 1, 1 - (gy + 0.5) * PX
AX = np.abs(X)


# ---- shapes: how far each place is from an edge, below 0 inside ----

def poly(points, x=None, y=None):
    x, y = X if x is None else x, Y if y is None else y      # (as they are now: `sized` changes them)
    d = np.full(x.shape, 1e9, np.float32)
    inside = np.zeros(x.shape, bool)
    for i in range(len(points)):
        (ax, ay), (bx, by) = points[i], points[i - 1]
        ex, ey = bx - ax, by - ay
        wx, wy = x - ax, y - ay
        t = np.clip((wx * ex + wy * ey) / (ex * ex + ey * ey + 1e-12), 0, 1)
        d = np.minimum(d, (wx - ex * t) ** 2 + (wy - ey * t) ** 2)
        inside ^= ((ay > y) != (by > y)) & (x < (bx - ax) * (y - ay) / (by - ay + 1e-12) + ax)
    return np.where(inside, -1, 1) * np.sqrt(d)


def both(points):
    """A shape on the right, and its like on the left."""
    return poly(points, AX, Y)


def chevron(at, wide, thick, k=0.5, up=1):
    """Pointing up (or down): its middle line crosses x = 0 at `at`."""
    run = math.sqrt(1 + k * k)
    d = np.abs(Y + up * k * AX - at) / run - thick / 2
    return np.maximum(d, (AX - up * 0.25 * (Y + up * k * AX - at)) - wide)


def groove(at, wide, thick, k=0.5, up=1):
    return np.maximum(np.abs(Y + up * k * AX - at) / math.sqrt(1 + k * k) - thick / 2, AX - wide)


def ring(r, w, x, y):
    return np.abs(np.hypot(x, y) - r) - w / 2


def hexagon(r):
    """Standing on a point."""
    return poly([(r * math.sin(math.pi / 3 * i), r * math.cos(math.pi / 3 * i)) for i in range(6)])


def star(r, inner, x=0, y=0, turn=0.0):
    p = []
    for i in range(10):
        a = math.pi / 5 * i + turn
        q = r if i % 2 == 0 else inner
        p.append((x + q * math.sin(a), y + q * math.cos(a)))
    return poly(p)


def blur(a, r):
    """A gaussian of r (in the drawing's measure), by box sums: near enough."""
    n = max(1, int(r / PX * 0.87 + 0.5))
    for axis in (0, 1):
        for _ in range(3):
            pad = [(0, 0), (0, 0)]
            pad[axis] = (n + 1, n)
            c = np.cumsum(np.pad(a, pad), axis=axis, dtype=np.float64)
            hi = np.take(c, range(2 * n + 1, c.shape[axis]), axis=axis)
            lo = np.take(c, range(0, c.shape[axis] - 2 * n - 1), axis=axis)
            a = ((hi - lo) / (2 * n + 1)).astype(np.float32)
    return a


def fill(d, soft=1.0):
    return np.clip(0.5 - d / (PX * soft), 0, 1)


def smooth(a, b, v):
    t = np.clip((v - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def noise(seed, cells):
    r = np.random.RandomState(seed)
    g = r.rand(cells + 2, cells + 2).astype(np.float32)
    u, v = gx / N * cells, gy / N * cells
    i, j = u.astype(int), v.astype(int)
    fu, fv = u - i, v - j
    fu, fv = fu * fu * (3 - 2 * fu), fv * fv * (3 - 2 * fv)
    return (g[j, i] * (1 - fu) + g[j, i + 1] * fu) * (1 - fv) + (g[j + 1, i] * (1 - fu) + g[j + 1, i + 1] * fu) * fv


def ramp(stops, t):
    t = np.clip(t, 0, 1)
    at = [s[0] for s in stops]
    return np.stack([np.interp(t, at, [s[1][k] for s in stops]) for k in range(3)], -1).astype(np.float32) / 255


# ---- what they are made of ----

def steel(dark, mid, light, white):
    return [(0, dark), (0.34, mid), (0.66, light), (0.92, white), (1, (255, 255, 255))]


GUNMETAL = steel((24, 27, 31), (78, 85, 94), (138, 147, 158), (206, 213, 221))
BRONZE = steel((44, 20, 8), (140, 78, 36), (208, 136, 74), (255, 214, 160))
SILVER = steel((38, 46, 58), (124, 138, 154), (196, 208, 220), (246, 250, 255))
GOLD = steel((66, 34, 4), (178, 116, 20), (244, 190, 62), (255, 240, 170))
COBALT = steel((8, 20, 52), (32, 74, 148), (86, 142, 214), (196, 226, 255))
COLD = steel((18, 40, 66), (74, 118, 158), (150, 190, 220), (232, 246, 255))
NIGHT = steel((8, 11, 20), (42, 52, 76), (102, 120, 158), (212, 228, 250))
DAWN = steel((3, 36, 34), (10, 122, 104), (84, 222, 168), (222, 255, 234))
DUSK = steel((28, 8, 62), (104, 52, 184), (186, 130, 244), (244, 226, 255))
SAPPHIRE = [(0, (2, 10, 52)), (0.32, (10, 48, 156)), (0.66, (44, 126, 240)), (0.88, (150, 210, 255)), (1, (236, 248, 255))]
SNOW = [(0, (70, 112, 158)), (0.3, (150, 192, 224)), (0.6, (222, 240, 252)), (1, (255, 255, 255))]
ICE = [(0, (10, 58, 112)), (0.3, (40, 134, 200)), (0.58, (124, 210, 244)), (0.82, (214, 246, 255)), (1, (255, 255, 255))]
BLACK = [(0, (3, 4, 7)), (0.4, (22, 25, 34)), (0.7, (62, 68, 84)), (0.92, (166, 176, 196)), (1, (240, 244, 255))]
CLOT = [(0, (12, 2, 4)), (0.4, (66, 8, 12)), (0.72, (168, 24, 26)), (1, (255, 150, 130))]
RED = [(0, (70, 0, 4)), (0.35, (176, 6, 12)), (0.66, (244, 36, 30)), (0.9, (255, 134, 104)), (1, (255, 226, 206))]

# metal: its ramp (and `high`: another, that it turns into upwards); ice: the
# ramp of its facets, where it is ice; core: the light in its grooves (none:
# only cut); lit: how strongly; frost: how much has settled on it; and what is
# behind it: flake (a snow crystal), aurora, wreath (leaves), icicles, crown
# (crystals): how many, where they are counted. size: how large it is drawn,
# to leave room for that; plate: and the two that would cover it
LOOKS = [
    dict(metal=GUNMETAL),
    dict(metal=BRONZE, core=(255, 176, 92), lit=0.25),
    dict(metal=SILVER, core=(190, 226, 255), lit=0.45),
    dict(metal=GOLD, core=(255, 236, 150), lit=0.5),
    dict(metal=COBALT, core=(110, 200, 255), lit=0.6, frost=0.35),
    dict(metal=COLD, core=(130, 220, 255), lit=0.7, frost=0.8),
    dict(metal=NIGHT, core=(120, 236, 255), lit=1.0, frost=0.55, flake=4, size=0.82, plate=0.74),
    dict(metal=DAWN, high=DUSK, core=(196, 255, 214), lit=1.0, icicles=6, aurora=3, size=0.88, plate=0.80),
    dict(metal=SAPPHIRE, ice=SAPPHIRE, core=(240, 250, 255), lit=0.9, wreath=9, size=0.82, plate=0.72),
    dict(metal=ICE, ice=ICE, core=(214, 252, 255), lit=1.15, frost=0.6, icicles=7, crown=19, size=0.84),
    dict(metal=BLACK, core=(255, 52, 34), lit=0.8, crown=15, dark=True, size=0.86),
]


class Canvas:
    def __init__(self):
        self.rgb = np.zeros((N, N, 3), np.float32)      # (as much of it as there is)
        self.a = np.zeros((N, N), np.float32)

    def put(self, colour, a):
        colour = np.asarray(colour, np.float32)
        self.rgb = self.rgb * (1 - a[..., None]) + colour * a[..., None]
        self.a = self.a * (1 - a) + a

    def light(self, colour, a):
        """Light: brightens what is there, and shows by itself where nothing is."""
        a = np.clip(a, 0, 1)
        c = np.asarray(colour, np.float32) / 255
        self.rgb = 1 - (1 - np.clip(self.rgb, 0, 1)) * (1 - c * a[..., None])
        self.a = np.maximum(self.a, a * 0.9 + self.a * (1 - a))

    def light_as(self, colour, a):
        """The same, each place its own colour."""
        a = np.clip(a, 0, 1)
        self.rgb = 1 - (1 - np.clip(self.rgb, 0, 1)) * (1 - colour * a[..., None])
        self.a = np.maximum(self.a, a * 0.9 + self.a * (1 - a))


LIGHT = np.array([-0.42, 0.66, 0.62], np.float32)
LIGHT /= np.linalg.norm(LIGHT)
CRACKS = None


def tone(d, bevel, lean=1.0):
    """How bright each place of a chiselled shape is, 0 to 1."""
    dy, dx = np.gradient(d, PX)
    dy = -dy
    on = smooth(0, PX * 3, bevel + d)                   # 1 on the slope, 0 on the flat top
    nx, ny = dx * on * lean, dy * on * lean
    nz = 1 / np.sqrt(nx * nx + ny * ny + 1)
    diff = np.clip((nx * LIGHT[0] + ny * LIGHT[1] + LIGHT[2]) * nz, 0, 1)
    sheen = 0.5 + 0.5 * np.sin(5.2 * (Y * 0.9 - X * 0.35) + 3.4 * ny * nz + 0.6)
    return 0.04 + 0.62 * diff ** 1.4 + 0.24 * sheen * (0.5 + 0.5 * diff) + 0.35 * np.clip(diff - 0.86, 0, 1) * 4 * on


def chips(seed):
    """Facets, for ice: each a tone of its own, and the lines between them."""
    r = np.random.RandomState(seed)
    p = r.rand(46, 2) * 2.3 - 1.15
    own = r.rand(46)
    small = 2                                            # (worked out at half the size)
    x, y = X[::small, ::small], Y[::small, ::small]
    d = np.stack([(x - a) ** 2 + ((y - b) * 0.8) ** 2 for a, b in p])
    order = np.partition(d, 1, axis=0)
    shade = own[d.argmin(0)].astype(np.float32)
    crack = np.exp(-(np.sqrt(order[1]) - np.sqrt(order[0])) / 0.012).astype(np.float32)

    def big(a):
        return np.repeat(np.repeat(a, small, 0), small, 1)
    return big(shade), blur(big(crack), PX * 1.2)


def shard(c, x, y, angle, long, wide, made, bright=1.0):
    """A crystal, from (x, y) out along `angle` (0: up), two sides to it."""
    s, co = math.sin(angle), math.cos(angle)
    u, v = (X - x) * co - (Y - y) * s, (X - x) * s + (Y - y) * co
    body = poly([(-wide, long * 0.12), (0, -0.05), (wide, long * 0.12), (wide * 0.72, long * 0.62), (0, long), (-wide * 0.72, long * 0.62)], u, v)
    c.put((0.0, 0.02, 0.05), fill(body - 0.018) * 0.85)
    side = np.where(u < 0, 0.72, 0.34) if co * 0.4 - s >= -0.2 else np.where(u < 0, 0.34, 0.72)
    t = side * bright + 0.24 * np.clip(v / long, 0, 1) + 0.18 * np.exp(-np.abs(u) / 0.012)
    t = t + 0.25 * np.exp(-np.abs(body + 0.012) / 0.01)
    c.put(ramp(made, t), fill(body))


def flake(c, y0, long, branches):
    """A snow crystal: six arms, each with its branches, thinner outwards."""
    d = np.full((N, N), 1e9, np.float32)
    for i in range(6):
        a = math.pi / 3 * i
        u, v = np.abs(X * math.cos(a) - (Y - y0) * math.sin(a)), X * math.sin(a) + (Y - y0) * math.cos(a)
        stem = np.maximum(u - (0.040 - 0.016 * v / long), np.maximum(-v, v - long + u * 1.4))
        d = np.minimum(d, stem)
        for b in range(branches):
            at = long * (0.90 - 0.155 * b)               # the outermost first
            reach = 0.10 + 0.055 * b
            w = v - at - u * 0.577 + 0.09                # (sixty degrees off the arm)
            d = np.minimum(d, np.maximum(np.abs(w) / 1.155 - 0.022, u - reach))
        d = np.minimum(d, np.maximum(np.abs(u) + np.abs(v - long * 0.97) - 0.055, 0) + np.minimum(np.abs(u) + np.abs(v - long * 0.97) - 0.055, 0))
    c.light((120, 214, 255), blur(fill(d - 0.01), 0.04) * 0.55)
    c.put((0.0, 0.03, 0.07), fill(d - 0.020) * 0.9)
    c.put(ramp(SNOW, 0.25 + 0.85 * tone(d, 0.03)), fill(d))


def aurora(c, y0, bands, r):
    """Curtains of light, each hanging from its own wave: sharp and green along
    the foot, going up through teal into violet, in rays."""
    rays = noise(r.randint(1 << 20), 34)[0:1, :]          # one to a column
    fine = noise(r.randint(1 << 20), 80)[0:1, :]
    for b in range(bands):
        phase = r.uniform(0, 6.28)
        foot = y0 + (0.30, -0.12, -0.50)[b] + 0.13 * np.sin(X * 3.4 + phase) + 0.05 * np.sin(X * 8 + phase * 2)
        up = Y - foot
        high = (0.62, 0.70, 0.74)[b] * (0.65 + 0.7 * rays)
        t = np.clip(up / high, 0, 1)
        a = np.where(up > 0, (1 - t) ** 1.1, np.exp(np.minimum(up, 0) / 0.018)) * (0.45 + 0.75 * fine)
        a = a * smooth(1.0, 0.72, np.hypot(X * 1.0, (Y - y0) * 0.98))
        c.light_as(ramp([(0, (150, 255, 170)), (0.22, (40, 240, 170)), (0.5, (30, 170, 220)), (0.78, (130, 70, 240)), (1, (190, 60, 220))], t), a * 0.95)


def wreath(c, n):
    """Two branches of frozen leaves, from the foot up round either side."""
    for i in reversed(range(n)):
        turn = math.radians(168 - 118 * i / 8)            # round from straight down
        for side in (-1, 1):
            x, y = side * 0.80 * math.sin(turn), 0.80 * math.cos(turn) + 0.02
            way = side * (turn - math.pi / 2)             # along the branch, upwards
            k = 1 - 0.035 * i
            shard(c, x, y, way + side * 0.62, 0.27 * k, 0.062 * k, SNOW, 0.75)
            shard(c, x, y, way - side * 0.50, 0.23 * k, 0.055 * k, SNOW, 0.62)


def lowest(solid):
    """For each column, how low the shape goes (y), or None."""
    out = []
    for i in range(N):
        rows = np.nonzero(solid[:, i])[0]
        out.append(1 - (rows[-1] + 0.5) * PX if len(rows) else None)
    return out


def sized(k, make, *args):
    """make(*args), its shapes k times the size."""
    global X, Y, AX
    was = X, Y, AX
    X, Y = X / k, Y / k
    AX = np.abs(X)
    pieces, cores, centre = make(*args)
    X, Y, AX = was
    return [(d * k, bevel * k) for d, bevel in pieces], [d * k for d in cores], centre * k


def frosted(c, d, look, rag, fine):
    """Frost on a piece: on what faces up, ragged; and creeping in from its edges."""
    f = look["frost"]
    deep = int((0.018 + 0.05 * f) / PX)
    above = np.full_like(d, 1.0)
    above[deep:] = d[:-deep]                             # (what is that much higher up)
    cap = smooth(-0.012, 0.03, above + (rag - 0.5) * 0.13 + (fine - 0.5) * 0.03) * fill(d)
    near = smooth(-0.07 * f, 0, d + (rag - 0.62) * 0.12) * fill(d) * 0.55 * f
    c.put(ramp([(0, (150, 196, 226)), (1, (255, 255, 255))], 0.35 + 0.9 * fine), np.clip(cap * 0.95 + near, 0, 1))


def draw(pieces, cores, look, seed, strong=1.0, centre=0.0):
    """pieces: [(shape, bevel)], back to front; cores: shapes of light."""
    c = Canvas()
    whole = np.minimum.reduce([p[0] for p in pieces])
    r = np.random.RandomState(seed)
    core = np.array(look.get("core") or (0, 0, 0), np.float32)
    lit = look.get("lit", 0) * (strong if look.get("dark") else 1)
    if lit > 0.6:
        c.light(core, blur(fill(whole - 0.02), 0.075) * 0.42 * min(1.2, lit))

    # What is behind it.
    if look.get("aurora"):
        aurora(c, 0.0, look["aurora"], np.random.RandomState(4))
    if look.get("flake"):
        flake(c, 0.0, 0.93, look["flake"])
    if look.get("wreath"):
        wreath(c, look["wreath"])
    n = look.get("crown", 0)
    for i in sorted(range(n), key=lambda i: abs(i - (n - 1) / 2), reverse=True):
        a = (i / max(n - 1, 1) - 0.5) * 2 * math.radians(140)
        long = (0.95 if i % 2 == 0 else 0.80) + r.uniform(-0.04, 0.02)
        shard(c, 0, centre, a, long, 0.10 + r.uniform(0, 0.03), CLOT if look.get("dark") else ICE, 0.8)

    # Icicles off its lower edges.
    n = look.get("icicles", 0)
    if n:
        low = lowest(whole < 0)
        have = [i for i in range(N) if low[i] is not None]
        first, last = have[0], have[-1]
        for i in range(n):
            col = int(first + (last - first) * (i + 0.5 + r.uniform(-0.25, 0.25)) / n)
            if low[col] is None:
                continue
            x, y = X[0, col], low[col] + 0.05
            long = min(r.uniform(0.16, 0.34), y + 0.985)
            if long > 0.08:
                d = poly([(x - 0.035, y), (x + 0.035, y), (x + 0.004, y - long), (x - 0.004, y - long)])
                c.put((0.0, 0.05, 0.12), fill(d - 0.014) * 0.7)
                c.put(ramp(ICE, 0.5 + 0.5 * np.clip((x + 0.02 - X) / 0.05, -0.4, 1)), fill(d))

    c.put((0.012, 0.016, 0.024), fill(whole - 0.045))
    shade, crack = chips(seed)
    grain = noise(seed + 9, 90)
    ice = look.get("ice")
    rag, fine = noise(seed + 1, 13), noise(seed + 2, 60)
    for d, bevel in pieces:
        c.put((0.012, 0.016, 0.024), fill(d - 0.024))
        t = tone(d, bevel)
        metal = ramp(look["metal"], t + (grain - 0.5) * 0.05)
        if look.get("high"):
            up = smooth(-0.55, 0.55, Y + 0.18 * np.sin(X * 4 + 1))[..., None]
            metal = metal * (1 - up) + ramp(look["high"], t + (grain - 0.5) * 0.05) * up
        if ice:
            t2 = 0.25 + 0.5 * t + 0.34 * (shade - 0.42) + 0.3 * np.exp(d / 0.02)
            metal = ramp(ice, t2) + crack[..., None] * 0.32
        elif look.get("dark"):
            # Black ice: glass over dark, cracked, the ember showing through.
            metal = metal + crack[..., None] * (np.array([0.75, 0.10, 0.06]) * (0.10 + 0.55 * strong) + 0.04) + 0.05 * (shade[..., None] - 0.4)
        c.put(np.clip(metal, 0, 1), fill(d))
        c.light((255, 255, 255), fill(np.abs(d + 0.012) - 0.004, 2) * np.clip(t - 0.35, 0, 1) * 0.55)
        if look.get("frost"):
            frosted(c, d, look, rag, fine)

    # The grooves, and what light is in them.
    if cores:
        g = np.minimum.reduce(cores)
        c.put((0.01, 0.014, 0.02), fill(g - 0.016) * 0.9)
        if lit > 0:
            c.put(core / 255 * min(1, 0.45 + lit * 0.6), fill(g))
            c.light((255, 255, 255), fill(g + 0.012, 3) * min(0.85, lit * 0.75))
            c.light(core, blur(fill(g), 0.05) * 0.75 * lit)
    return c


def feather(x0, y0, x1, y1, thick):
    return both([(x0, y0 + thick), (x1 - 0.05, y1 + 0.02), (x1, y1 - 0.05), (x1 - 0.13, y1 - thick * 1.25), (x0, y0 - thick)])


def rank_shapes(rank):
    """pieces, cores, the middle's height."""
    if rank == 1:
        bar = poly([(-0.62, 0.15), (-0.50, 0.27), (0.62, 0.27), (0.74, 0.15), (0.62, -0.17), (0.50, -0.29), (-0.62, -0.29), (-0.74, -0.17)])
        return [(bar, 0.07)], [poly([(-0.42, 0.045), (0.46, 0.045), (0.42, -0.065), (-0.46, -0.065)])], 0
    if rank <= 6:
        w, t, at, down, stud = {
            2: (0.78, 0.36, [0.24], [], None),
            3: (0.76, 0.28, [0.46, 0.04], [], None),
            4: (0.74, 0.215, [0.62, 0.29, -0.04], [], None),
            5: (0.70, 0.18, [0.79, 0.515, 0.24], [-0.64], None),
            6: (0.68, 0.155, [0.87, 0.635, 0.40], [-0.52, -0.755], (0, -0.07, 0.15, 0.25)),
        }[rank]
        pieces = [(chevron(y, w, t), 0.05) for y in at] + [(chevron(y, w, t, 0.5, -1), 0.05) for y in down]
        cores = [groove(y, w - 0.14, t * 0.2) for y in at] + [groove(y, w - 0.14, t * 0.2, 0.5, -1) for y in down]
        if stud:
            x, y, a, b = stud
            pieces.append((poly([(x - a, y), (x, y + b), (x + a, y), (x, y - b)]), 0.2))
        return pieces, cores, 0.0
    if rank <= 8:
        frame = np.maximum(hexagon(0.9), -hexagon(0.68))
        plate = hexagon(0.72)
        bars = [0.0] if rank == 7 else [-0.2, 0.2]
        h, w = 0.38, 0.135 if rank == 7 else 0.12
        pieces, cores = [(plate, 0.0), (frame, 0.06)], []
        for x in bars:
            pieces.append((poly([(x - w, h - 0.06), (x, h + 0.04), (x + w, h - 0.06), (x + w, -h + 0.06), (x, -h - 0.04), (x - w, -h + 0.06)]), 0.05))
            cores.append(np.maximum(np.abs(X - x) - 0.028, np.abs(Y) - 0.25))
        # Notches of light at the frame's corners.
        for i in (1, 2, 4, 5):
            a = math.pi / 3 * i
            cores.append(np.hypot(X - 0.79 * math.sin(a), Y - 0.79 * math.cos(a)) - 0.035)
        return pieces, cores, 0.0
    if rank == 9:
        wings = [(feather(0.16, -0.30, 0.74, -0.06, 0.11), 0.045), (feather(0.16, -0.02, 0.94, 0.36, 0.13), 0.05)]
        spear = poly([(0, 0.90), (0.32, -0.36), (0.16, -0.52), (0, -0.40), (-0.16, -0.52), (-0.32, -0.36)])
        tail = poly([(0, -0.46), (0.13, -0.60), (0, -0.88), (-0.13, -0.60)])
        return wings + [(tail, 0.12), (spear, 0.16)], [both([(0.30, 0.03), (0.72, 0.245), (0.70, 0.19), (0.30, -0.03)]),
                poly([(0, 0.42), (0.055, -0.08), (0, -0.22), (-0.055, -0.08)])], 0.0
    if rank == 10:
        wings = [(feather(0.12, -0.48, 0.60, -0.36, 0.10), 0.045), (feather(0.14, -0.22, 0.80, 0.0, 0.115), 0.045), (feather(0.14, 0.08, 0.97, 0.46, 0.14), 0.05)]
        frame = np.maximum(poly([(0, 0.90), (0.42, 0.10), (0, -0.90), (-0.42, 0.10)]), -poly([(0, 0.60), (0.26, 0.08), (0, -0.58), (-0.26, 0.08)]))
        back = poly([(0, 0.64), (0.28, 0.08), (0, -0.62), (-0.28, 0.08)])
        gem = poly([(0, 0.44), (0.17, 0.07), (0, -0.40), (-0.17, 0.07)])
        return wings + [(back, 0.0), (frame, 0.06), (gem, 0.3)], [both([(0.44, 0.17), (0.78, 0.33), (0.76, 0.28), (0.44, 0.12)]),
                both([(0.40, -0.15), (0.64, -0.065), (0.62, -0.11), (0.40, -0.195)]),
                poly([(0, 0.24), (0.075, 0.05), (0, -0.20), (-0.075, 0.05)])], 0.0
    # A star in a hoop, wings either side of it and a point below.
    wings = [(feather(0.30, -0.34, 0.72, -0.34, 0.10), 0.045), (feather(0.30, -0.08, 0.88, 0.04, 0.115), 0.045), (feather(0.30, 0.20, 0.98, 0.46, 0.135), 0.05)]
    hoop = (ring(0.53, 0.13, X, Y - 0.06), 0.05)
    point = (poly([(0, -0.38), (0.17, -0.56), (0, -0.92), (-0.17, -0.56)]), 0.16)
    s = (star(0.80, 0.33, 0, 0.09), 0.5)
    return wings + [point, hoop, s], [both([(0.68, 0.295), (0.85, 0.36), (0.84, 0.31), (0.68, 0.24)]), both([(0.66, -0.03), (0.77, -0.01), (0.76, -0.05), (0.66, -0.075)]),
            star(0.17, 0.075, 0, 0.09)], 0.04


# ---- the last one ----

def wire(path, twist, thick, over=None):
    """Two strands wound round each other along `path` ([(x, y)]), and how
    bright they are: (shape, tone)."""
    p = np.array(path, np.float32)
    along = np.concatenate([[0], np.cumsum(np.hypot(*(p[1:] - p[:-1]).T))])
    d_all, t_all = np.full((N, N), 1e9, np.float32), np.zeros((N, N), np.float32)
    way = np.gradient(p, axis=0)
    way /= np.maximum(np.linalg.norm(way, axis=1, keepdims=True), 1e-6)
    side = np.stack([-way[:, 1], way[:, 0]], -1)
    for strand in (0, 1):
        phase = along * twist + math.pi * strand
        q = p + side * (np.sin(phase) * thick * 0.62)[:, None]
        front = np.cos(phase)
        for i in range(len(q) - 1):
            if over is not None and not over(i / (len(q) - 1)):
                continue
            (ax, ay), (bx, by) = q[i], q[i + 1]
            x0, x1 = int((min(ax, bx) - 0.08 + 1) / PX), int((max(ax, bx) + 0.08 + 1) / PX) + 1
            y0, y1 = int((1 - max(ay, by) - 0.08) / PX), int((1 - min(ay, by) + 0.08) / PX) + 1
            sl = (slice(max(0, y0), min(N, y1)), slice(max(0, x0), min(N, x1)))
            x, y = X[sl] - ax, Y[sl] - ay
            ex, ey = bx - ax, by - ay
            k = np.clip((x * ex + y * ey) / (ex * ex + ey * ey + 1e-9), 0, 1)
            ox, oy = x - ex * k, y - ey * k
            d = np.hypot(ox, oy) - thick / 2 - front[i] * thick * 0.08
            # Round: lit from up and to the left.
            t = 0.38 + 0.62 * np.clip((ox * -0.5 + oy * 0.85) / (thick / 2), -0.6, 1) + 0.12 * front[i]
            near = d < d_all[sl]
            d_all[sl] = np.where(near, d, d_all[sl])
            t_all[sl] = np.where(near, t, t_all[sl])
    return d_all, t_all


WIRE = [(0, (16, 14, 18)), (0.35, (70, 72, 82)), (0.65, (150, 156, 170)), (0.9, (232, 238, 248)), (1, (255, 255, 255))]


def strung(c, path, thick, barbs, over=None, twist=30):
    d, t = wire(path, twist, thick, over)
    knots, ends = np.full((N, N), 1e9, np.float32), np.full((N, N), 1e9, np.float32)
    p = np.array(path)
    for b in barbs:
        if over is not None and not over(b):
            continue
        i = min(len(p) - 2, int(b * (len(p) - 1)))
        x, y = p[i]
        a = math.atan2(p[i + 1][1] - y, p[i + 1][0] - x)
        for off, lean in ((-0.026, 0.62), (0.026, -0.62)):
            kx, ky = x + math.cos(a) * off, y + math.sin(a) * off
            u, v = (X - kx) * math.cos(a) + (Y - ky) * math.sin(a), -(X - kx) * math.sin(a) + (Y - ky) * math.cos(a)
            knots = np.minimum(knots, np.maximum(np.abs(u) - 0.016, np.abs(v) - thick * 1.35))
            u = u - lean * v                              # a spike out of each side, leaning
            ends = np.minimum(ends, (np.abs(u) - 0.024 * (1 - np.abs(v) / 0.165)) * 0.8 + np.maximum(np.abs(v) - 0.165, 0))
    whole = np.minimum(np.minimum(d, knots), ends)
    c.put((0.02, 0.0, 0.01), fill(whole - 0.02) * 0.92)
    c.put(ramp(WIRE, t), fill(d))
    dy, dx = np.gradient(ends, PX)
    c.put(ramp(WIRE, 0.45 + 0.35 * np.clip(-dy * 0.8 - dx * 0.5, -1, 1)), fill(ends))
    c.put(ramp(WIRE, 0.4 + 0.45 * np.clip((Y - np.median(p[:, 1])) * 0 + tone(knots, 0.03) - 0.3, 0, 1)), fill(knots))
    return whole


def red_star():
    c = Canvas()
    at = 0.02
    body = star(0.86, 0.37, 0, at)
    c.light((255, 22, 14), blur(fill(body - 0.03), 0.055) * 0.85)
    c.light((255, 60, 30), blur(fill(body), 0.035) * 0.5)

    def loop(rx, ry, turn, start, end, n=150, wave=0.02):
        out = []
        for i in range(n + 1):
            a = math.radians(start + (end - start) * i / n)
            r = 1 + wave * math.sin(a * 5 + 1)
            x, y = rx * r * math.cos(a), ry * r * math.sin(a)
            out.append((x * math.cos(turn) - y * math.sin(turn), x * math.sin(turn) + y * math.cos(turn) + at - 0.02))
        return out
    # Behind it: the far halves of the coils.
    big = loop(0.86, 0.30, math.radians(27), 180, -180)
    low = loop(0.80, 0.27, math.radians(-24), 180, -180)
    big = [(x, y + 0.13) for x, y in big]
    low = [(x, y - 0.06) for x, y in low]
    for path in (big, low):
        strung(c, path, 0.036, [0.12, 0.26, 0.4], lambda k: k <= 0.5, 22)
    c.put((0.05, 0.0, 0.004), fill(body - 0.05))
    t = tone(body, 0.6, 1.15)
    shade, crack = chips(77)
    red = ramp(RED, 0.06 + 0.86 * t + 0.10 * (shade - 0.5)) + crack[..., None] * np.array([0.30, 0.10, 0.07])
    hot = np.exp(-np.hypot(X, Y - at) / 0.26)
    c.put(np.clip(red + hot[..., None] * np.array([0.55, 0.26, 0.16]), 0, 1), fill(body))
    c.light((255, 220, 200), fill(np.abs(body + 0.016) - 0.006, 2) * 0.6)
    # In front: the near halves.
    for path in (big, low):
        strung(c, path, 0.042, [0.56, 0.68, 0.80, 0.92], lambda k: k >= 0.5, 22)
    c.light((255, 40, 24), blur(fill(body), 0.06) * 0.22)
    # A glint on two of its points.
    for x, y, s in ((0.0, 0.80, 0.16), (-0.75, 0.25, 0.11)):
        dx, dy = np.abs(X - x) / s, np.abs(Y - y) / s
        c.light((255, 236, 226), np.clip(1 - np.maximum(dx, dy), 0, 1) ** 1.5 * np.exp(-np.minimum(dx, dy) / 0.06))
    return c


def credit():
    """A coin of ice: a hexagon, a snow crystal cut in it."""
    c = Canvas()
    outer = hexagon(0.92)
    c.put((0.012, 0.016, 0.024), fill(outer - 0.05))
    c.put(ramp(GOLD, tone(np.maximum(outer, -hexagon(0.72)), 0.09)), fill(outer))
    plate = hexagon(0.70)
    c.put((0.16, 0.07, 0.0), fill(plate))
    c.put(ramp(GOLD, 0.30 + 0.24 * (Y + 0.7)), fill(plate + 0.03))
    d = np.full((N, N), 1e9, np.float32)
    for i in range(3):
        a = math.pi / 3 * i
        u, v = X * math.cos(a) + Y * math.sin(a), -X * math.sin(a) + Y * math.cos(a)
        d = np.minimum(d, np.maximum(np.abs(u) - 0.055, np.abs(v) - 0.52))
        w = np.abs(v) - 0.27
        d = np.minimum(d, np.maximum(np.abs(w - np.abs(u) * 0.8) / 1.28 - 0.045, np.abs(u) - 0.19))
    c.put((0.14, 0.06, 0.0), fill(d - 0.03))
    c.put(ramp(SILVER, 0.35 + 0.6 * tone(d, 0.05)), fill(d))
    return c


def small(c):
    """At its own size, straight alpha."""
    pre = np.concatenate([c.rgb * 1.0, c.a[..., None]], -1)
    pre = pre.reshape(CELL, K, CELL, K, 4).mean((1, 3))
    a = pre[..., 3:]
    rgb = np.where(a > 1e-4, pre[..., :3] / np.maximum(a, 1e-4), 0)
    return (np.clip(np.concatenate([rgb, a], -1), 0, 1) * 255 + 0.5).astype(np.uint8)


def emblem(index):
    if index == CREDIT:
        return small(credit())
    prestige, rank = index // RANKS, index % RANKS + 1
    if index == CREDIT - 1:
        return small(red_star())
    look = dict(LOOKS[prestige])
    pieces, cores, centre = sized(look.get("plate" if rank in (7, 8) else "size", look.get("size", 1)), rank_shapes, rank)
    # Within a prestige it grows too: what there is of the ice, with the rank.
    grown = 0.55 + 0.45 * (rank - 1) / 10
    for key in ("flake", "aurora", "wreath", "icicles", "crown"):
        if look.get(key):
            n = max(2, round(look[key] * grown))
            look[key] = n + 1 if key == "crown" and n % 2 == 0 else n
    return small(draw(pieces, cores, look, 100 + index, 0.35 + 0.9 * (rank - 1) / 10, centre))


def board(cells, path, size=96):
    names = ["Recruit", "Private", "Corporal", "Sergeant", "Staff Sgt", "Master Sgt", "Lieutenant", "Captain", "Major", "Colonel", "General"]
    f = ImageFont.truetype("/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf", 12)
    w, h = 110 + RANKS * (size + 10), 34 + PRESTIGES * (size + 10)
    img = Image.new("RGB", (w, h), (20, 23, 29))
    d = ImageDraw.Draw(img)
    for r in range(RANKS):
        d.text((110 + r * (size + 10) + size / 2, 18), names[r], font=f, fill=(170, 184, 200), anchor="mm")
    for p in range(PRESTIGES):
        d.text((100, 34 + p * (size + 10) + size / 2), "No prestige" if p == 0 else "Prestige %d" % p, font=f, fill=(170, 184, 200), anchor="rm")
        for r in range(RANKS):
            one = Image.fromarray(cells[p * RANKS + r], "RGBA").resize((size, size), Image.LANCZOS)
            img.paste(one, (110 + r * (size + 10), 34 + p * (size + 10)), one)
    img.save(path)


def main():
    args = sys.argv[1:]
    with multiprocessing.Pool(min(4, os.cpu_count() or 1)) as pool:
        cells = pool.map(emblem, range(CREDIT + 1), chunksize=4)
    os.makedirs(OUT, exist_ok=True)
    for sheet in range(2):
        img = Image.new("RGBA", (ACROSS * CELL, ACROSS * CELL), (0, 0, 0, 0))
        for i in range(ACROSS * ACROSS):
            at = sheet * ACROSS * ACROSS + i
            if at < len(cells):
                img.paste(Image.fromarray(cells[at], "RGBA"), (i % ACROSS * CELL, i // ACROSS * CELL))
        path = os.path.join(OUT, "emblems_%d.png" % (sheet + 1))
        img.save(path, optimize=True)
        print("wrote %s  %d KB" % (os.path.relpath(path, ROOT), os.path.getsize(path) // 1024))
    if "--board" in args:
        board(cells, args[args.index("--board") + 1])


if __name__ == "__main__":
    main()
