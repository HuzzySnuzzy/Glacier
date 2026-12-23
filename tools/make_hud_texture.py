"""Draws the sheet the HUD is drawn from into assets/hud/hud.png: brush
smears, blood, the tally marks and figures of the rounds, the rounds in a
magazine, a grenade, a shield, a helmet. Where each goes is read from
src/ReplicatedStorage/GlacierModules/HudImages.luau (PIECES).

    python3 tools/make_hud_texture.py

Upload it (Studio: View > Asset Manager > Bulk Import) and paste the id into
HudImages.luau (SHEET). Needs numpy and Pillow.
"""
import os
import re

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

HERE = os.path.dirname(os.path.abspath(__file__))
LAYOUT = os.path.join(HERE, "../src/ReplicatedStorage/GlacierModules/HudImages.luau")
OUT = os.path.join(HERE, "../assets/hud/hud.png")
N = 1024
PIECES = {m[0]: tuple(int(v) for v in m[1:]) for m in
          re.findall(r"^\t(\w+)\s*= \{ (\d+), (\d+), (\d+), (\d+) \}", open(LAYOUT).read(), re.M)}


def step(a, b, v):
    t = np.clip((v - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def noise(rng, h, w, cells_y, cells_x):
    g = rng.random((int(cells_y) + 3, int(cells_x) + 3))
    y, x = np.meshgrid(np.linspace(0, cells_y, h), np.linspace(0, cells_x, w), indexing="ij")
    return tap(g, y, x)


def tap(g, y, x):
    y, x = np.clip(y, 0, g.shape[0] - 1.001), np.clip(x, 0, g.shape[1] - 1.001)
    j, i = y.astype(int), x.astype(int)
    fy, fx = y - j, x - i
    fy, fx = fy * fy * (3 - 2 * fy), fx * fx * (3 - 2 * fx)
    return (g[j, i] * (1 - fx) + g[j, i + 1] * fx) * (1 - fy) + (g[j + 1, i] * (1 - fx) + g[j + 1, i + 1] * fx) * fy


def curve(points, n=90):
    """A smooth line through the points (Catmull-Rom)."""
    p = np.array(points, float)
    p = np.vstack([2 * p[0] - p[1], p, 2 * p[-1] - p[-2]])
    out = []
    for i in range(1, len(p) - 2):
        t = np.linspace(0, 1, n // (len(p) - 3) + 1)[:, None]
        a, b, c, d = p[i - 1:i + 3]
        out.append(0.5 * ((2 * b) + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t ** 2 + (3 * b - a - 3 * c + d) * t ** 3))
    return np.vstack(out)


def brush(rng, w, h, line, wide, dry=0.45, taper=0.55):
    """One stroke of a loaded brush along a line: ragged edges, drying out in
    streaks toward its end. How solid, 0..1."""
    yy, xx = np.mgrid[0:h, 0:w] + 0.5
    seg = np.r_[0, np.cumsum(np.hypot(*np.diff(line, axis=0).T))]
    d2 = (xx[..., None] - line[:, 0]) ** 2 + (yy[..., None] - line[:, 1]) ** 2
    k = d2.argmin(-1)
    way = np.gradient(line, axis=0)
    way /= np.linalg.norm(way, axis=1)[:, None] + 1e-9
    off = (xx - line[k, 0]) * -way[k, 1] + (yy - line[k, 1]) * way[k, 0]
    past = (xx - line[k, 0]) * way[k, 0] + (yy - line[k, 1]) * way[k, 1]
    s = seg[k] / seg[-1]
    along = seg[k] + past
    g1, g2, g3 = rng.random((40, 60)), rng.random((60, 40)), rng.random((90, 90))
    swell = 0.82 + 0.36 * tap(g1, (off > 0) * 9 + 2.0, along / wide * 0.9 + 2)
    fine = 0.30 * (tap(g1, (off > 0) * 9 + 20.0, along / wide * 6 + 2) - 0.5) + 0.16 * (tap(g3, (off > 0) * 9 + 50.0, along / wide * 14 % 85 + 2) - 0.5)
    half = wide / 2 * (swell + fine) * (1 - (1 - taper) * step(0.55, 1.0, s)) * (0.7 + 0.3 * step(0, 0.06, s))
    r = np.hypot(off, np.where((s <= 0) | (s >= 1), past, 0))
    body = 1 - step(half - 1.8, half + 1.2, r)
    # Bristles: streaks along it, more of them open the drier it gets.
    bristle = tap(g2, off / wide * 11 + 28, along / wide * 0.55 + 2) * 0.7 + 0.3 * tap(g3, off / wide * 24 + 45, along / wide * 1.6 + 2)
    open_ = dry * (0.35 + 0.9 * s) + 0.12 * step(0.5, 1, np.abs(off) / (half + 1e-6))
    grain = tap(g3, yy / 2.6 % 85, xx / 2.6 % 85)
    return body * step(open_ - 0.16, open_ + 0.08, bristle * 0.8 + grain * 0.2 + 0.08)


def drip(d, up, x, y, length, wide):
    """A run of it down from (x, y)."""
    d.polygon([((x - wide * 1.2) * up, y * up), ((x + wide * 1.2) * up, y * up), ((x + wide * 0.4) * up, (y + length * 0.35) * up),
               ((x + wide * 0.4) * up, (y + length) * up), ((x - wide * 0.4) * up, (y + length) * up), ((x - wide * 0.4) * up, (y + length * 0.35) * up)], fill=255)
    r = wide * 0.75
    d.ellipse([(x - r) * up, (y + length - r) * up, (x + r) * up, (y + length + r * 1.5) * up], fill=255)


def runs(w, h, drops):
    up = 4
    img = Image.new("L", (w * up, h * up), 0)
    d = ImageDraw.Draw(img)
    for x, y, length, wide in drops:
        drip(d, up, x, y, length, wide)
    return np.asarray(img.resize((w, h), Image.BOX), float) / 255


def paint(rng, a, low=0.66):
    """White paint of that solidity, uneven, darker where it is thick."""
    h, w = a.shape
    tone = low + (1 - low) * (0.6 * noise(rng, h, w, h / 14, w / 14) + 0.4 * noise(rng, h, w, h / 3, w / 3))
    return np.dstack([tone] * 3 + [a])


def smear(w, h):
    rng = np.random.default_rng(1944)
    a = np.zeros((h, w))
    for i, (y, x0, x1, wide) in enumerate([(0.30, 0.16, 0.945, 0.42), (0.55, 0.05, 0.925, 0.50), (0.76, 0.22, 0.955, 0.36)]):
        # Laid from the right: it dries toward the left.
        line = curve([(x1 * w, y * h), (0.7 * w, (y + 0.02) * h), (0.4 * w, (y - 0.015) * h), (x0 * w, (y + 0.03) * h)], 160)
        a = np.maximum(a, brush(rng, w, h, line, wide * h, 0.40, 0.8))
    xx = np.linspace(0, 1, w)[None]
    return paint(rng, a * (0.25 + 0.75 * step(0.0, 0.6, xx)) * (1 - step(0.985, 1.0, xx)), 0.8)


def blood(w, h):
    rng = np.random.default_rng(1945)
    up = 3
    img = Image.new("L", (w * up, h * up), 0)
    d = ImageDraw.Draw(img)
    cx, cy = 0.60 * w, 0.50 * h
    ang = np.linspace(0, 2 * np.pi, 200, endpoint=False)
    rough = sum(rng.uniform(0.3, 1) / f * np.sin(f * ang + rng.uniform(0, 7)) for f in (2, 3, 5, 7, 11, 17))
    pts = [((cx + np.cos(t) * w * 0.29 * (1 + 0.13 * r)) * up, (cy + np.sin(t) * h * 0.27 * (1 + 0.2 * r)) * up) for t, r in zip(ang, rough)]
    d.polygon(pts, fill=255)
    for _ in range(34):
        # Thrown off it, mostly to the left.
        t = rng.normal(np.pi, 0.75) if rng.random() < 0.7 else rng.uniform(0, 2 * np.pi)
        a0, a1 = 0.85, rng.uniform(1.05, 1.75)
        x0, y0 = cx + np.cos(t) * w * 0.27 * a0, cy + np.sin(t) * h * 0.25 * a0
        x1, y1 = cx + np.cos(t) * w * 0.30 * a1, cy + np.sin(t) * h * 0.25 * min(a1, 1.25)
        wide = rng.uniform(1.5, 8)
        n = np.array([-(y1 - y0), x1 - x0]) / (np.hypot(x1 - x0, y1 - y0) + 1e-6)
        d.polygon([((x0 + n[0] * wide) * up, (y0 + n[1] * wide) * up), ((x0 - n[0] * wide) * up, (y0 - n[1] * wide) * up), (x1 * up, y1 * up)], fill=255)
        r = wide * rng.uniform(0.3, 0.75)
        d.ellipse([(x1 - r * 1.3) * up, (y1 - r) * up, (x1 + r * 1.3) * up, (y1 + r) * up], fill=255)
    for _ in range(60):
        x, y, r = rng.uniform(0.04, 0.96) * w, rng.normal(0.5, 0.2) * h, rng.exponential(1.5) + 0.6
        d.ellipse([(x - r) * up, (y - r) * up, (x + r) * up, (y + r) * up], fill=255)
    a = np.asarray(img.filter(ImageFilter.GaussianBlur(2)).resize((w, h), Image.BOX), float) / 255
    yy, xx = np.mgrid[0:h, 0:w]
    dy, dx = (noise(rng, h, w, 14, 30) - 0.5) * 13, (noise(rng, h, w, 14, 30) - 0.5) * 20
    a = step(0.35, 0.65, tap(a, yy + dy, xx + dx))
    line = curve([(0.93 * w, 0.44 * h), (0.6 * w, 0.52 * h), (0.10 * w, 0.55 * h)], 120)
    a = np.maximum(a, brush(rng, w, h, line, 0.55 * h, 0.62, 0.7))
    edge = step(2, 9, np.minimum(np.minimum(xx, w - 1 - xx), np.minimum(yy, h - 1 - yy)))
    out = paint(rng, a * edge, 0.45)
    out[..., :3] *= (0.75 + 0.25 * noise(rng, h, w, 5, 11))[..., None]
    return out


def mark(i, w, h):
    rng = np.random.default_rng(60 + i)
    if i == 5:
        # Struck up through the four, right to left as a hand does.
        line = curve([(0.955 * w, 0.17 * h), (0.62 * w, 0.42 * h), (0.32 * w, 0.62 * h), (0.045 * w, 0.84 * h)], 160)
        a = brush(rng, w, h, line, 27, 0.66, 0.5)
        a = np.maximum(a, runs(w, h, [(0.72 * w, 0.36 * h, 34, 2.6), (0.24 * w, 0.70 * h, 26, 2.2)]))
        return paint(rng, a, 0.62)
    lean = [-5, 4, -2, 6][i - 1]
    x = w / 2
    line = curve([(x + lean, 0.045 * h), (x + lean * 0.2 + rng.uniform(-3, 3), 0.36 * h), (x - lean * 0.4 + rng.uniform(-3, 3), 0.68 * h), (x - lean, [0.90, 0.86, 0.93, 0.88][i - 1] * h)], 130)
    a = brush(rng, w, h, line, 29, 0.66, 0.55)
    if i in (1, 3, 4):
        a = np.maximum(a, runs(w, h, [(x - lean + rng.uniform(-5, 5), 0.80 * h, 0.13 * h, 2.4)]))
    return paint(rng, a, 0.62)


FIGURES = {
    0: [[(.62, .10), (.30, .12), (.14, .42), (.18, .76), (.46, .92), (.78, .74), (.84, .40), (.66, .12), (.50, .08)]],
    1: [[(.24, .27), (.42, .17), (.56, .07)], [(.56, .07), (.55, .40), (.53, .70), (.54, .93)]],
    2: [[(.17, .27), (.30, .10), (.62, .09), (.78, .28), (.62, .52), (.36, .72), (.17, .88)], [(.17, .89), (.50, .87), (.86, .90)]],
    3: [[(.18, .15), (.46, .07), (.74, .17), (.70, .37), (.42, .47)], [(.42, .47), (.76, .55), (.80, .78), (.52, .93), (.17, .83)]],
    4: [[(.60, .07), (.38, .34), (.13, .63)], [(.13, .64), (.50, .62), (.90, .61)], [(.66, .32), (.65, .62), (.64, .94)]],
    5: [[(.80, .10), (.52, .10), (.26, .12)], [(.26, .12), (.22, .30), (.20, .45)], [(.20, .45), (.52, .38), (.80, .55), (.76, .80), (.48, .93), (.16, .84)]],
    6: [[(.70, .08), (.40, .22), (.18, .52), (.20, .80), (.48, .93), (.78, .80), (.76, .58), (.50, .49), (.22, .62)]],
    7: [[(.14, .12), (.48, .11), (.85, .11)], [(.85, .11), (.62, .42), (.46, .70), (.40, .94)]],
    8: [[(.72, .20), (.48, .08), (.23, .21), (.36, .42), (.66, .56), (.80, .76), (.50, .93), (.20, .76), (.36, .54), (.66, .38), (.74, .20)]],
    9: [[(.78, .22), (.52, .08), (.22, .22), (.24, .43), (.50, .52), (.78, .36)], [(.80, .20), (.78, .50), (.68, .76), (.44, .94)]],
}


def digit(i, w, h):
    rng = np.random.default_rng(300 + i)
    a = np.zeros((h, w))
    for stroke in FIGURES[i]:
        pts = [(4 + x * (w - 8), 3 + y * (h - 6)) for x, y in stroke]
        a = np.maximum(a, brush(rng, w, h, curve(pts, 160), 23, 0.56, 0.68))
    low = max((p for s in FIGURES[i] for p in s), key=lambda p: p[1])
    a = np.maximum(a, runs(w, h, [(4 + low[0] * (w - 8), low[1] * h - 14, 0.07 * h, 2.2)]))
    return paint(rng, a, 0.62)


# ---- the rounds: turned on a lathe ----
BRASS, COPPER, STEEL, RED, OLIVE, BLUE = (214, 166, 74), (190, 104, 58), (176, 182, 190), (176, 42, 32), (92, 100, 62), (120, 190, 255)


def lathe(w, h, parts, rim=1.6):
    """`parts`: (from, to, half width at from, at to, bend, colour), shares of
    the height and of the half width."""
    k = 4
    H, W = h * k, w * k
    y = (np.arange(H) + 0.5) / H
    half, col = np.zeros(H), np.zeros((H, 3))
    for y0, y1, r0, r1, bend, c in parts:
        on = (y >= y0) & (y < y1)
        t = (y[on] - y0) / (y1 - y0)
        half[on] = r0 + (r1 - r0) * t ** bend
        col[on] = c
    half *= W / 2 - 2 * k
    x = np.arange(W) + 0.5 - W / 2
    u = x[None] / np.maximum(half[:, None], 1e-6)
    inside = np.abs(u) < 1
    u = np.clip(u, -1, 1)
    light = 0.30 + 0.75 * np.exp(-((u + 0.35) / 0.42) ** 2) + 0.16 * np.exp(-((u - 0.72) / 0.16) ** 2)
    rgb = col[:, None] / 255 * light[..., None] + 0.45 * np.exp(-((u + 0.38) / 0.10) ** 2)[..., None]
    a = Image.fromarray((inside * 255).astype(np.uint8))
    fat = np.asarray(a.filter(ImageFilter.MaxFilter(2 * int(rim * k / 2) + 1)), float) / 255
    ins = inside.astype(float)[..., None]
    out = np.dstack([np.clip(rgb, 0, 1) * ins, fat])
    small = out.reshape(h, k, w, k, 4).mean((1, 3))
    small[..., :3] /= np.maximum(small[..., 3:], 1e-6)
    return np.clip(small, 0, 1)


ROUNDS = {
    "pistol": [(.03, .36, .0, .74, .42, COPPER), (.36, .90, .86, .88, 1, BRASS), (.90, .925, .66, .66, 1, BRASS), (.925, .975, .92, .92, 1, BRASS)],
    "rifle": [(.02, .24, .0, .52, .55, COPPER), (.24, .34, .56, .56, 1, BRASS), (.34, .41, .56, .86, 1, BRASS), (.41, .93, .86, .92, 1, BRASS), (.93, .95, .66, .66, 1, BRASS), (.95, .985, .94, .94, 1, BRASS)],
    "big": [(.01, .26, .0, .60, .6, STEEL), (.26, .34, .64, .64, 1, BRASS), (.34, .42, .64, .90, 1, BRASS), (.42, .93, .90, .94, 1, BRASS), (.93, .95, .70, .70, 1, BRASS), (.95, .985, .96, .96, 1, BRASS)],
    "shell": [(.03, .07, .70, .90, .5, RED), (.07, .72, .92, .92, 1, RED), (.72, .92, .95, .95, 1, BRASS), (.92, .975, 1, 1, 1, BRASS)],
    "rocket": [(.01, .22, .0, .92, .75, OLIVE), (.22, .34, .92, .86, 1, OLIVE), (.34, .46, .86, .34, 1, OLIVE), (.46, .74, .34, .34, 1, STEEL), (.74, .80, .34, .40, 1, STEEL), (.80, .97, .40, .92, .6, OLIVE)],
    "rod": [(.01, .10, .0, .52, .8, BLUE), (.10, .88, .52, .52, 1, STEEL), (.88, .98, .52, .9, 1, BLUE)],
}


def knife(w, h):
    k = 6
    img = Image.new("RGBA", (w * k, h * k), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    p = lambda *v: [(x * w * k, y * h * k) for x, y in v]
    blade = [(.50, .02), (.74, .16), (.74, .58), (.26, .58), (.26, .22)]
    d.polygon(p((.50, .0), (.82, .15), (.82, .60), (.98, .60), (.98, .68), (.76, .68), (.76, .99), (.24, .99), (.24, .68), (.02, .68), (.02, .60), (.18, .60), (.18, .21)), fill=(0, 0, 0, 255))
    d.polygon(p(*blade), fill=(196, 202, 210, 255))
    d.polygon(p((.50, .02), (.26, .22), (.26, .58), (.44, .58), (.44, .16)), fill=(244, 247, 250, 255))
    d.polygon(p((.08, .615), (.92, .615), (.92, .665), (.08, .665)), fill=(150, 154, 160, 255))
    d.polygon(p((.31, .68), (.69, .68), (.69, .97), (.31, .97)), fill=(116, 74, 44, 255))
    d.polygon(p((.31, .68), (.45, .68), (.45, .97), (.31, .97)), fill=(158, 106, 66, 255))
    return np.asarray(img.resize((w, h), Image.LANCZOS), float) / 255


def icon(name, w, h):
    """White, cut through where it is dark."""
    k = 6
    img = Image.new("L", (w * k, h * k), 0)
    d = ImageDraw.Draw(img)
    s = lambda *v: [(x * w * k, y * h * k) for x, y in v]
    if name == "grenade":
        # A pineapple: cut into squares, a lever down its side, its ring.
        d.ellipse(s((.17, .30), (.75, .97)), fill=255)
        d.rectangle(s((.36, .13), (.58, .30)), fill=255)
        d.rectangle(s((.17, .325), (.75, .355)), fill=0)
        for y in (.46, .60, .74, .87):
            d.arc(s((.02, y - .30), (.90, y)), 20, 160, fill=0, width=int(.026 * w * k))
        for x, bow in ((.33, .10), (.46, 0), (.59, -.10)):
            d.line(s((x + bow * .15, .33), (x - bow * .35, .64), (x + bow * .2, .97)), fill=0, width=int(.026 * w * k), joint="curve")
        d.line(s((.40, .10), (.70, .10), (.84, .26), (.86, .62)), fill=255, width=int(.075 * w * k), joint="curve")
        d.ellipse(s((.08, .04), (.32, .28)), outline=255, width=int(.042 * w * k))
    elif name == "shield":
        out = [(.50, .04), (.66, .13), (.90, .17), (.88, .52), (.74, .78), (.50, .97), (.26, .78), (.12, .52), (.10, .17), (.34, .13)]
        d.polygon(s(*out), fill=255)
        small = [(.5 + (x - .5) * .76, .49 + (y - .49) * .78) for x, y in out]
        d.polygon(s(*small), fill=0)
        small = [(.5 + (x - .5) * .60, .49 + (y - .49) * .63) for x, y in out]
        d.polygon(s(*small), fill=255)
    else:
        # A tin hat: the dome, its rim, the strap.
        d.chord(s((.12, .14), (.88, 1.02)), 180, 360, fill=255)
        d.polygon(s((.12, .57), (.88, .57), (.97, .70), (.90, .73), (.76, .66), (.24, .66), (.10, .73), (.03, .70)), fill=255)
        d.line(s((.14, .575), (.86, .575)), fill=0, width=int(.022 * w * k))
        d.line(s((.24, .68), (.34, .88), (.50, .93), (.66, .88), (.76, .68)), fill=255, width=int(.045 * w * k), joint="curve")
    a = np.asarray(img.resize((w, h), Image.LANCZOS), float) / 255
    return np.dstack([np.ones_like(a)] * 3 + [a])


def main():
    sheet = np.zeros((N, N, 4))
    for name, (x, y, w, h) in PIECES.items():
        if name == "smear":
            p = smear(w, h)
        elif name == "blood":
            p = blood(w, h)
        elif name.startswith("mark"):
            p = mark(int(name[4]), w, h)
        elif name.startswith("digit"):
            p = digit(int(name[5]), w, h)
        elif name in ROUNDS:
            p = lathe(w, h, ROUNDS[name])
        elif name == "knife":
            p = knife(w, h)
        else:
            p = icon(name, w, h)
        sheet[y:y + h, x:x + w] = p
    # The colour under what is clear: that of what is nearest, or white, so no
    # dark line shows round an edge when it is drawn small.
    rgb, a = sheet[..., :3], sheet[..., 3]
    near, solid = rgb.copy(), a > 0.02
    for _ in range(6):
        for dy, dx in ((0, 1), (0, -1), (1, 0), (-1, 0)):
            there = np.roll(solid, (dy, dx), (0, 1)) & ~solid
            near[there] = np.roll(near, (dy, dx), (0, 1))[there]
            solid = solid | there
    fill = np.where((a > 0.02)[..., None], rgb, np.where(solid[..., None], near, 1.0))
    out = np.dstack([fill, a])
    os.makedirs(os.path.dirname(OUT), exist_ok=True)
    Image.fromarray((np.clip(out, 0, 1) * 255 + 0.5).astype(np.uint8), "RGBA").save(OUT, optimize=True)
    print("wrote hud.png", len(PIECES), "pieces")


if __name__ == "__main__":
    main()
