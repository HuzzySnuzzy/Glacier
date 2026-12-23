#!/usr/bin/env python3
"""The Depot's splash: a page of an old horror comic, inked from the map
itself -- its own parts (ink/depot.py), the pack's four and the dead posed in
them (ink/figures.py), traced (ink/trace.c) and drawn in black, dots and flat
tints (ink/ink.py) on torn paper.

    python3 tools/art/depot_splash.py [out folder] [scale] [panels, as ABCDE]

Writes Zombies_Depot_Splash.png (1024 x 576: what Roblox keeps) and
Zombies_Depot_Splash_Large.png (2048 x 1152) into art/maps, or the folder
given. scale 0.5 is a quick look. Needs a C compiler, numpy, scipy, Pillow.
Upload the small one and put its id on the map's MapImage (build_depot.py).
"""
import math
import os
import random
import sys
import tempfile
from concurrent.futures import ThreadPoolExecutor

import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont
from scipy import ndimage as nd

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "ink"))
import depot  # noqa: E402
import ink  # noqa: E402
from figures import BONE, CLOTH, COAT, GLOW, GUN, HAIR, HAT, LEATHER, LIGHT, SKIN, Fig, gun, person, shamble  # noqa: E402

OUT = sys.argv[1] if len(sys.argv) > 1 else os.path.join(HERE, "..", "..", "art", "maps")
K = float(sys.argv[2]) if len(sys.argv) > 2 else 1.0
ONLY = sys.argv[3] if len(sys.argv) > 3 else "ABCDE"
PW, PH = int(2048 * K), int(1152 * K)
INK = np.array([20, 16, 15], np.float32)
PAPER = np.array([219, 203, 168], np.float32)
FIG = ink.FIGS


def rgb(h):
    return np.array([int(h[i:i + 2], 16) for i in (1, 3, 5)], np.float32)


# What each wears: skin, coat, cloth, leather, gun, hat, light things, hair.
DEAD = [("#a9ad83", "#6f7350", "#5d5a4b", "#5a4634"), ("#b3a98a", "#77694c", "#535648", "#4d3c2e"), ("#9aa58c", "#5e6a5a", "#6a604c", "#54402f")]
WHO = {
    "einar": {SKIN: "#d9a37c", COAT: "#a8402f", CLOTH: "#5f6b78", LEATHER: "#6d4a30", HAT: "#7a5636", HAIR: "#b9a78c", LIGHT: "#d8cdb0", GUN: "#5c5f63"},
    "maude": {SKIN: "#e0ab86", COAT: "#7d4f2c", CLOTH: "#6b7350", LEATHER: "#7a4a28", LEATHER + 10: "#8a5229", HAT: "#7a4a28", HAIR: "#b8632c", LIGHT: "#d9c79a", GUN: "#5c5f63"},
    "horst": {SKIN: "#dfa47e", COAT: "#d8cfb8", CLOTH: "#5a4c43", LEATHER: "#7a3a2a", HAT: "#5a4c43", HAIR: "#8a5c30", LIGHT: "#dcd3bb", GUN: "#54585c"},
    "gerrit": {SKIN: "#dcaa86", COAT: "#b08a3e", CLOTH: "#5d6a63", LEATHER: "#5e4430", HAT: "#6f6a4c", HAIR: "#8d8573", LIGHT: "#e6ecd8", GUN: "#5c5f63"},
}


def palette(who, i):
    if who in WHO:
        return {m: rgb(c) for m, c in WHO[who].items()}
    s, c, l, b = DEAD[i % 3]
    return {SKIN: rgb(s), COAT: rgb(c), CLOTH: rgb(l), LEATHER: rgb(b), GUN: rgb("#55575a"), HAT: rgb("#59604c"), LIGHT: rgb("#c9c2a2"), HAIR: rgb("#4a4238"),
            GLOW: rgb("#ffcf4a"), BONE: rgb("#e5d9b4")}


ALBEDO = {SKIN: 1.0, COAT: 0.74, CLOTH: 0.66, LEATHER: 0.5, LEATHER + 10: 0.72, GUN: 0.42, HAT: 0.62, LIGHT: 1.05, GLOW: 9, BONE: 1.1, HAIR: 0.55, BONE + 20: 0.0,
          40: 0.8, 41: 0.7, 42: 0.72, 43: 0.75, 44: 9, 45: 0.8, 46: 0.66, 47: 0.6, 48: 0.8}


class Panel:
    """One panel: `poly` its frame on the page (2048 x 1152), the view into
    the map, who is there, how it is lit and tinted."""

    def __init__(self, key, poly, eye, aim, fov, light, tint, sky, near=None, reach=260, bleed=70, roll=0.0, skip=()):
        self.key, self.poly = key, [(x * K, y * K) for x, y in poly]
        xs, ys = [p[0] for p in self.poly], [p[1] for p in self.poly]
        b = bleed * K
        self.x0, self.y0 = max(int(min(xs) - b), 0), max(int(min(ys) - b), 0)
        self.x1, self.y1 = min(int(max(xs) + b), PW), min(int(max(ys) + b), PH)
        self.w, self.h = self.x1 - self.x0, self.y1 - self.y0
        self.eye, self.aim, self.roll = eye, aim, roll
        # fov is the frame's own height; the bleed adds to it.
        self.fov = 2 * math.degrees(math.atan(math.tan(math.radians(fov / 2)) * self.h / (max(ys) - min(ys))))
        self.light, self.tint, self.sky = light, tint, sky
        self.ps = depot.parts(near or eye, reach, skip)
        self.figs, self.pal, self.out_of_frame = [], {}, set()
        self.extra = []
        self.rimmed = None

    def add(self, f, who, breaks=False):
        self.figs.append(f)
        self.pal[f.id] = palette(who, f.id)
        if breaks:
            self.out_of_frame.add(f.id)
        return f

    def id(self):
        return FIG + len(self.figs)

    def rays(self):
        fw = np.array(self.aim, float) - np.array(self.eye, float)
        fw /= np.linalg.norm(fw)
        rt = np.cross(fw, (0, 1, 0))
        rt /= np.linalg.norm(rt)
        up = np.cross(rt, fw)
        c, s = math.cos(self.roll), math.sin(self.roll)
        return fw, rt * c + up * s, up * c - rt * s, math.tan(math.radians(self.fov / 2))

    def spot(self, ahead, right, y):
        """A place on the ground, so far ahead of the view and to its right."""
        d = np.array((self.aim[0] - self.eye[0], 0, self.aim[2] - self.eye[2]), float)
        d /= np.linalg.norm(d)
        q = np.array(self.eye, float) + d * ahead + np.array((-d[2], 0, d[0])) * right
        return (q[0], y, q[2])

    def toward(self, turn=0):
        """The yaw of someone coming at the view (0) or going from it (180)."""
        return math.degrees(math.atan2(self.aim[0] - self.eye[0], self.aim[2] - self.eye[2])) + turn

    def at(self, p):
        """Where a point of the world is in this panel's picture."""
        fw, r, u, half = self.rays()
        d = np.array(p, float) - np.array(self.eye, float)
        z = max(d @ fw, 1e-3)
        return ((d @ r / z / (half * self.w / self.h) + 1) / 2 * self.w, (1 - d @ u / z / half) / 2 * self.h)

    def trace(self, exe):
        L = ["view %d %d %s %s %g %g" % (self.w, self.h, " ".join(map(str, self.eye)), " ".join(map(str, self.aim)), self.fov, self.roll), self.light]
        L += depot.lines(self.ps) + self.extra
        for f in self.figs:
            L += f.lines
        self.g = ink.trace(exe, L)
        fw, r, u, half = self.rays()
        x = ((np.arange(self.w) + 0.5) / self.w * 2 - 1) * half * self.w / self.h
        y = (1 - (np.arange(self.h) + 0.5) / self.h * 2) * half
        d = fw + x[None, :, None] * r + y[:, None, None] * u
        d /= np.linalg.norm(d, axis=-1, keepdims=True)
        self.P = np.array(self.eye) + d * self.g["t"][..., None]
        self.per = 2 * half / self.h * self.g["t"]       # studs a pixel is, there

    def grain(self):
        """The stuff things are made of, in fine pen: bricks, boards, sheet
        metal, stony ground."""
        g, P = self.g, self.P
        n, mat = np.abs(g["n"]), g["mat"]
        floor = n[..., 1] > 0.6
        u = np.where(floor, P[..., 0], np.where(n[..., 2] > n[..., 0], P[..., 0], P[..., 2]))
        v = np.where(floor, P[..., 2], P[..., 1])
        px = self.per * 1.15 * max(K, 0.55)
        patch = ink.fuzz(u.shape, 60 * K, 11)
        out = np.zeros(u.shape, np.float32)

        def rule(x, gap, w=1.0):
            d = np.abs(x / gap - np.round(x / gap)) * gap
            return np.clip(w - d / np.maximum(px, 1e-4), 0, 1) * (px < gap * 0.16)
        course = np.floor(v / 0.9)
        brick = np.maximum(rule(v, 0.9, 0.8), rule(u + (course % 2) * 1.1, 2.2, 0.8)) * (patch > 0.45)
        out = np.where((mat == 42) & ~floor, brick, out)
        board = np.maximum(rule(np.where(floor, u, v), 1.1, 0.8), 0)
        out = np.where(mat == 41, board * (patch > 0.25), out)
        out = np.where(((mat == 46) | (mat == 40)) & ~floor, np.maximum(rule(v, 3.0, 0.7), rule(u, 5.0, 0.7)) * (patch > 0.55) * 0.8, out)
        rng = ink.fuzz(u.shape, (3 * K + 1, 34 * K), 21, 2)
        dash = np.clip((rng - 0.80) * 9, 0, 1)
        out = np.where(floor & (mat != 48), np.maximum(out, dash * 0.75), out)
        out = np.where(mat == 48, np.clip((ink.fuzz(u.shape, (4 * K + 1, 60 * K), 23, 2) - 0.62) * 9, 0, 1), out)
        return out

    def draw(self):
        g, tint = self.g, self.tint
        t, ids, mat = g["t"], g["id"], g["mat"]
        shape = t.shape
        who, sky = ids >= FIG, ids < 0
        alb = np.zeros(shape, np.float32)
        for m, a in ALBEDO.items():
            alb[mat == m] = tint.get("alb", {}).get(m, a)
        lit = np.where(g["sun"] > 0, np.clip(g["cos"], 0, 1), 0)
        sides = self.fill(g)
        v = alb * (lit * tint.get("sun", 1.0) + sides)
        wob = ink.fuzz(shape, 7 * K + 1, 1) - 0.5
        cut = tint.get("cut", 0.2)
        y, x = np.mgrid[0:shape[0], 0:shape[1]].astype(np.float32)
        # The frame's corners sink into black.
        vx, vy = (x / shape[1] - 0.5) * 2, (y / shape[0] - 0.5) * 2
        vig = np.clip((np.maximum(vx ** 2, 0) * 0.6 + vy ** 2 * 0.6) - 0.62, 0, 1) * tint.get("vignette", 0.8)
        v = np.where(who, v, v - vig * 0.55)
        black = np.clip((cut + wob * np.where(who, 0.10, 0.025) - v) * 26 + 0.5, 0, 1)
        half = np.clip((cut + 0.34 - v) / 0.34, 0, 1)
        hatch = ink.lines(shape, half ** 1.4 * 0.95, 6.5 * K + 0.6, 58, 3) * (v < cut + 0.3)
        dots = ink.dots(shape, np.clip((cut + 0.5 - v) / 0.5, 0, 1) * 0.5, 5.6 * K + 1.2, 38)
        fogged = np.clip(1 - t / tint.get("fog", 400), 0.12, 1)
        mark = np.where(who, np.maximum(hatch * 0.95, dots * 0.55), np.maximum(dots * 0.75, self.grain() * 0.8)) * np.where(who, 1, fogged)
        lines = ink.edges(g, (1.55 * K + 0.25), tint.get("far", 70), self.per) * np.where(who, 1, np.clip(fogged * 1.25, 0, 1))
        inked = np.maximum(np.maximum(black * np.where(who, 1, np.clip(fogged * 1.5, 0, 1)), mark), lines)
        inked = np.where((mat == GLOW) | (mat == 44), lines * 0.8 * (mat == 44), inked)
        inked = np.where(sky, lines, inked)
        # Flat tints: the map's own colours, faded into the panel's.
        n = len(self.ps)
        cols = np.array([p[2] for p in self.ps] + [[0.5] * 3], np.float32)
        lum = cols.mean(-1, keepdims=True)
        cols = np.clip((cols - lum) * 1.1 + lum, 0, 1)
        cols = np.clip(cols / np.maximum(lum, 0.12) * (0.42 + 0.42 * lum), 0, 1) * 255
        base = cols[np.where((ids >= 0) & (ids < n), ids, n)]
        base = base * (1 - tint["mix"]) + tint["ground"] * tint["mix"]
        for fid, pal in self.pal.items():
            on = ids == fid
            for m, c in pal.items():
                base[on & (mat == m)] = c * tint.get("on", np.array([1, 1, 1.0]))
        shade = np.where(v < cut + 0.24, 0.70, 1.0) * np.where(v > 0.95, 1.13, 1.0)
        base = base * shade[..., None] * np.where(who, 1.0, 0.92)[..., None]
        haze = np.clip(t / tint.get("haze", 700), 0, 0.75)[..., None] * ~who[..., None]
        base = base * (1 - haze) + tint["air"] * haze
        base = np.where(sky[..., None], self.sky(self, x, y), base)
        self.inked, self.v = inked, v
        if "back" in tint:         # light from behind them, along their edges
            c, src, much = tint["back"]
            e = self.P - np.array(self.eye)
            e /= np.linalg.norm(e, axis=-1, keepdims=True)
            to = np.array(src, float) - self.P
            to /= np.linalg.norm(to, axis=-1, keepdims=True)
            k = (1 - np.abs((g["n"] * e).sum(-1))) ** 1.3 * np.clip((g["n"] * to).sum(-1) + 0.25, 0, 1)
            k = np.clip((k + wob * 0.05 - (1 - much)) * 22, 0, 1) * who * np.isin(ids, list(self.rimmed or self.pal))
            line_ = ink.edges(g, 0.8 * K + 0.2, tint.get("far", 70), self.per)
            k = k * (1 - line_)
            base = base * (1 - k[..., None]) + rgb(c) * k[..., None]
            inked = inked * (1 - k)
        img = base * (1 - inked[..., None]) + INK * inked[..., None]
        self.who = who
        self.img = np.clip(img, 0, 255)

    def fill(self, g):
        """A little light from the side, so blacks have shape in them."""
        n = g["n"]
        s = self.tint.get("rim", (0.8, 0.2, -0.5))
        k = self.tint.get("rimk", 0.25)
        s = np.array(s, float) / np.linalg.norm(s)
        return np.clip(n @ s, 0, 1) ** 1.5 * k + self.tint.get("ambient", 0.08)

    # What is drawn over it.
    def paint(self, fn, blend="over", behind=False):
        """fn(draw, layer) on a layer four times finer; `behind`: figures
        stay in front."""
        ss = 2
        im = Image.new("RGBA", (self.w * ss, self.h * ss), (0, 0, 0, 0))
        fn(ImageDraw.Draw(im), ss)
        im = im.resize((self.w, self.h), Image.LANCZOS)
        a = np.asarray(im, np.float32)
        m = a[..., 3:] / 255
        if behind:
            m = m * ~self.who[..., None]
        if blend == "over":
            self.img = self.img * (1 - m) + a[..., :3] * m
        else:            # light: brightens the paper, leaves the ink
            self.img = np.clip(self.img + (255 - self.img) * m * a[..., :3] / 255 * (1 - self.inked[..., None] * (0.35 if blend == "light" else 0.9)), 0, 255)

    def rain(self, seed, slant=0.22, many=1.0, ink_part=0.3):
        rng = random.Random(seed)

        def go(d, s):
            for _ in range(int(230 * many)):
                x, y = rng.uniform(-0.1, 1.1) * self.w * s, rng.uniform(-0.1, 1) * self.h * s
                ln = rng.uniform(30, 120) * K * s
                w = max(1, int(rng.uniform(0.8, 2.0) * K * s))
                c = (22, 18, 16, 190) if rng.random() < ink_part else (240, 236, 214, 205)
                d.line([(x, y), (x - ln * slant, y + ln)], fill=c, width=w)
        self.paint(go)

    def mask(self):
        """Its frame, and whoever steps out of it."""
        s = 3
        m = Image.new("L", (self.w * s, self.h * s), 0)
        pts = [((x - self.x0) * s, (y - self.y0) * s) for x, y in self.poly]
        ImageDraw.Draw(m).polygon(pts, fill=255)
        inside = np.asarray(m.resize((self.w, self.h), Image.LANCZOS), np.float32) / 255
        out = np.zeros((self.h, self.w), bool)
        for f in self.out_of_frame:
            out |= self.g["id"] == f
        d = nd.distance_transform_edt(~out)
        over = np.clip(3.4 * K + 0.5 - d, 0, 1) if out.any() else np.zeros_like(inside)
        return inside, over


def bolt(d, a, b, w, rng, fill, rough=0.16, depth=5, fork=0.35):
    """Lightning, as points halved and pushed aside."""
    pts = [a, b]
    for k in range(depth):
        q = [pts[0]]
        for p, n in zip(pts, pts[1:]):
            l = math.hypot(n[0] - p[0], n[1] - p[1])
            o = rng.uniform(-1, 1) * l * rough
            q += [((p[0] + n[0]) / 2 - (n[1] - p[1]) / (l + 1e-6) * o, (p[1] + n[1]) / 2 + (n[0] - p[0]) / (l + 1e-6) * o), n]
        pts = q
    d.line(pts, fill=fill, width=max(1, int(w)), joint="curve")
    if fork > 0:
        for i in range(3, len(pts) - 6, 5):
            if rng.random() < fork:
                p, n = pts[i], pts[min(i + 6, len(pts) - 1)]
                a2 = math.atan2(n[1] - p[1], n[0] - p[0]) + rng.choice((-1, 1)) * rng.uniform(0.4, 1.0)
                l = math.hypot(b[0] - a[0], b[1] - a[1]) * rng.uniform(0.1, 0.25)
                bolt(d, p, (p[0] + l * math.cos(a2), p[1] + l * math.sin(a2)), w * 0.55, rng, fill, rough * 1.2, 3, 0)


def bolts(panel, pairs, colour, seed, w=5.0, behind=False, rough=0.16):
    """Inked lightning: black round a colour round white."""
    for k, (c, ww) in enumerate((((20, 14, 26, 255), w * 2.3), (tuple(int(q) for q in rgb(colour)) + (255,), w * 1.45), ((255, 252, 240, 255), w * 0.6))):
        def go(d, s, c=c, ww=ww):
            rng = random.Random(seed)
            for a, b in pairs:
                bolt(d, (a[0] * s, a[1] * s), (b[0] * s, b[1] * s), ww * K * s, rng, c, rough)
        panel.paint(go, behind=behind)


def cloudy(top, low, streak, moon=None, seed=2, angle=0.35, heavy=0.55):
    """A sky: two tints, brushed ink clouds across it, a moon."""
    def sky(p, x, y):
        h, w = x.shape
        f = (y / h)[..., None]
        c = rgb(top) * (1 - f) + rgb(low) * f
        yy = y + x * angle
        n = ink.fuzz((h * 2, w), (16 * K + 1, 150 * K), seed, 3)
        n = n[np.clip(yy.astype(int), 0, h * 2 - 1), np.arange(w)[None, :]]
        c = np.where((n > heavy)[..., None], rgb(streak), c)
        line = np.clip(1 - np.abs(n - heavy) * 60, 0, 1) * 0.85
        solid = np.clip((n - heavy - 0.22) * 14, 0, 1)
        hatch = ink.lines((h, w), np.clip((n - heavy) * 3.2, 0, 0.8), 6 * K + 0.8, 14, 8)
        k = np.maximum(np.maximum(line, solid), hatch * (n > heavy))
        if moon:
            mx, my, r = moon[0] * w, moon[1] * h, moon[2] * h
            d = np.hypot(x - mx, y - my)
            on = d < r
            pock = ink.fuzz((h, w), 26 * K + 2, 31)
            c = np.where(on[..., None], rgb("#efe6c4") * np.where(pock > 0.66, 0.86, 1)[..., None], c)
            k = np.where(on, np.clip((n - heavy - 0.25) * 14, 0, 1) * 0.9, k)
            k = np.maximum(k, np.clip(1.6 * K + 0.6 - np.abs(d - r), 0, 1))
            halo = (d > r) & (d < r * 1.28)
            c = np.where(halo[..., None], c * 0.45 + rgb("#efe6c4") * 0.55, c)
        return c * (1 - k[..., None]) + INK * k[..., None]
    return sky


def flat(colour):
    return lambda p, x, y: np.broadcast_to(rgb(colour), x.shape + (3,)).astype(np.float32)


# --- the five ------------------------------------------------------------

def panel_a():
    """The coal pit: the dead come out from under the Tipple."""
    p = Panel("A", [(112, 98), (668, 88), (690, 494), (106, 506)], (-176, -8.9, 20), (-158, -5.6, -25), 46, "lamp -170.5 -5.2 27",
              dict(mix=0.5, ground=rgb("#a39d6c"), air=rgb("#ddcf98"), cut=0.17, rimk=0.35, rim=(0.9, 0.4, 0.4), ambient=0.17, far=45, haze=62, fog=70, vignette=0.4),
              cloudy("#8a8f6a", "#d2bd7e", "#6f7558", moon=(0.27, 0.34, 0.15), seed=5, heavy=0.6))
    for who, f, s, dy, kw in (("zhelmet", 8.4, -0.4, 8, dict(reach=0.95, seed=4, step=0.9, gape=1.0)), ("zcap", 11.0, 3.4, -14, dict(reach=0.6, seed=12, step=0.7)),
                              ("zhair", 13.5, -4.6, 16, dict(reach=0.95, seed=6, step=0.8)), ("z", 18.5, 0.9, -4, dict(reach=0.4, seed=31, step=0.7)),
                              ("z", 23, 7.4, -14, dict(reach=0.95, seed=8)), ("zcap", 27, -5.4, 8, dict(reach=0.5, seed=22)), ("zhelmet", 33, 3.5, 0, dict(reach=0.9, seed=23))):
        p.add(shamble(p.id(), p.spot(f, s, -12), p.toward(dy), who, **kw), who)
    return p


def panel_b():
    """Off the lake's jump pad, up to the Viaduct."""
    p = Panel("B", [(692, 88), (1290, 96), (1268, 500), (714, 494)], (-70, 9.6, -204), (-37, 22.5, -160), 52, "sun -0.35 0.6 -0.75",
              dict(mix=0.35, ground=rgb("#8fa09a"), air=rgb("#d99a56"), cut=0.18, rimk=0.3, rim=(-0.9, 0.2, -0.4), ambient=0.14, far=75, haze=420),
              cloudy("#c9713a", "#e8b264", "#a5512c", seed=9, angle=-0.3, heavy=0.55))
    # Maude, flung: her back to us, a rifle in one hand, the other out for balance.
    q = p.spot(10.0, -2.9, 11.4)
    f = Fig(p.id(), q, yaw=p.toward(168), size=1.0, tilt=-16)
    person(f, "maude", hips=(0, 3.0, 0), lean=(20, 20, 10), look=(-16, 40, 6), weapon="m4", hands=((1.55, 5.3, -0.7), (-1.75, 5.5, 0.1)), aim=(0.75, 0.32, -0.6),
           feet=((0.8, 0.7, 1.5), (-0.55, 1.75, -0.35)), toes=(20, -14), knees=((0.5, 0, -1), (-0.6, 0.1, -1)), elbows=((0.7, -0.5, 0.4), (-0.5, -0.6, 0.6)), spread=1.0, curl=0.1, seed=3)
    p.add(f, "maude", breaks=True)
    p.feet = f.at + f.R @ np.array((0.2, 0.9, 0.8))
    for x, z, dy, who, sd in ((-46.5, -168.6, 0, "zcap", 3), (-51.5, -168.4, 14, "zhelmet", 5), (-56, -168.4, -12, "zhair", 9), (-60.5, -168.5, 8, "z", 14)):
        p.add(shamble(p.id(), (x, 26.1, z), 20 + dy, who, reach=1.0, seed=sd, lean=34), who)
    return p


def panel_c():
    """The hill: Einar holds the signal box."""
    p = Panel("C", [(1312, 96), (1940, 90), (1934, 506), (1290, 500)], (188.5, 21.2, -11.5), (189.6, 21.6, -42), 44, "sun -0.75 0.45 -0.5",
              dict(mix=0.55, ground=rgb("#a9a35c"), air=rgb("#b9b574"), cut=0.2, rimk=0.75, rim=(0.75, 0.55, 0.55), ambient=0.15, far=60, haze=300, back=("#f7dca0", (170, 30, -60), 0.80)),
              cloudy("#55665e", "#b5b077", "#465048", moon=(0.3, 0.32, 0.14), seed=14, angle=0.12, heavy=0.56))
    f = Fig(p.id(), (191.4, 18.0, -20.4), yaw=26, size=1.0)
    person(f, "einar", hips=(0, 1.75, 0), lean=(16, 10, 0), look=(8, 4, -8), weapon="m14", hands=((0.42, 3.05, -0.85), None), aim=(-0.06, 0.02, -1),
           feet=((0.55, 0.0, 1.15), (-0.5, 0, -1.05)), toes=(10, -10), knees=((0.35, -1.0, -0.25), (-0.2, 0.6, -1)), elbows=((1, -0.4, 0.3), (-0.4, -1, 0)), seed=2)
    p.add(f, "einar", breaks=True)
    p.muzzle = f.muzzle
    for a, r, dy, who, kw in ((17.5, -3.4, -12, "zcap", dict(reach=1.0, seed=41, lean=8)), (23, -7.6, -6, "zhair", dict(reach=1.0, seed=3)), (30, -2.6, 0, "z", dict(reach=0.6, seed=17)),
                              (33, -9.5, -4, "zhelmet", dict(reach=0.9, seed=18)), (38, -6.0, 0, "z", dict(reach=0.95, seed=26))):
        p.add(shamble(p.id(), p.spot(a, r, 18), p.toward(dy), who, **kw), who)
    return p


def panel_d():
    """The roundhouse: the four on the turntable, and not alone."""
    p = Panel("D", [(106, 530), (1246, 522), (1222, 1056), (114, 1062)], (3.2, 5.4, -31.5), (0.7, 4.0, -55), 35, "lamp -1.5 5.6 -45",
              dict(mix=0.62, ground=rgb("#6f9fb4"), air=rgb("#8fc3d2"), cut=0.16, rimk=0.24, rim=(-0.6, 0.6, 0.8), ambient=0.1, far=48, haze=260, vignette=1.0, sun=1.1,
                   on=np.array([0.95, 1.0, 1.04]), back=("#c9f2fb", (0, 7, -55), 0.80)), flat("#2b3a44"), bleed=100)
    for who, x, z, yaw, kw in (
        ("horst", 0.75, -53.6, 172, dict(size=1.1, weapon="negev", hands=((0.6, 2.95, -0.55), None), aim=(-0.55, 0.02, -1), lean=(-2, -14, 0), look=(2, 10, 0), feet=((0.7, 0, 0.3), (-0.7, 0, -0.35)))),
        ("einar", 3.0, -54.6, 205, dict(weapon="m14", hands=((0.45, 4.2, -0.8), None), aim=(0.05, 0.02, -1), lean=(6, -14, 0), look=(6, 0, 10), feet=((0.5, 0, 0.6), (-0.4, 0, -0.55)))),
        ("maude", -3.1, -53.8, 152, dict(weapon="m4", hands=((0.42, 3.9, -0.85), None), aim=(-0.05, 0.02, -1), lean=(5, -10, 0), look=(4, 0, 0), feet=((0.6, 0, 0.45), (-0.45, 0, -0.5)))),
        ("gerrit", -1.15, -56.4, 182, dict(weapon="trench", hands=((0.5, 4.3, -0.65), None), aim=(-0.1, 0.55, -1), lean=(2, -10, 0), look=(-4, 12, 0), feet=((0.45, 0, 0.3), (-0.45, 0, -0.35)))),
    ):
        kw = dict(kw)
        f = Fig(p.id(), (x, 0.55, z), yaw=yaw, size=kw.pop("size", 1.0))
        p.add(person(f, who, **kw), who)
    p.heroes = list(p.figs)
    for a, r, dy, who, br, kw in (
        (10.4, -5.3, 160, "zcap", True, dict(reach=0.95, seed=44, step=0.5, lean=10)), (11.6, 5.6, 200, "zhelmet", True, dict(reach=1.0, seed=52, step=0.5, lean=12)),
        (20.5, -7.6, 118, "z", False, dict(reach=1.0, seed=7, step=0.8)), (24.5, 8.4, 255, "zhair", False, dict(reach=0.95, seed=11, step=0.8)),
        (36, -8, 30, "zcap", False, dict(reach=0.8, seed=15)), (37, 7.5, -20, "z", False, dict(reach=0.9, seed=19)),
    ):
        f = p.add(shamble(p.id(), p.spot(a, r, 0.02), p.toward(dy), who, **kw), who, breaks=br)
        p.rimmed = (p.rimmed or set()) | {f.id}
    return p


def panel_e():
    """The room at the other end: the Upgrader at work."""
    p = Panel("E", [(1268, 530), (1934, 530), (1940, 1052), (1244, 1058)], (458.6, 4.4, -32.5), (459.7, 6.0, -56), 53, "lamp 460 9.5 -50.5",
              dict(mix=0.5, ground=rgb("#8a86b0"), air=rgb("#7f78a8"), cut=0.15, rimk=0.2, rim=(-0.4, 0.8, 0.5), ambient=0.16, far=50, haze=200, vignette=1.0, sun=1.1, alb={GUN: 1.6, LEATHER: 1.6}), flat("#241f33"), bleed=60)
    # What comes out of the machine.
    g = Fig(p.id(), (460, 8.0, -52.0), yaw=90, size=3.5)
    gun(g, np.array((0, 0, 0.45)), np.array((0, 0.2, -1.0)), "m4")
    p.add(g, "maude")
    p.pal[g.id] = {GUN: rgb("#b77bff"), LEATHER: rgb("#ff9a3c")}
    return p


def letters(text, size, slant, seed):
    """Big cut letters, each a bit off: an L image."""
    path = None
    for q in ("/usr/share/fonts", "/usr/local/share/fonts", os.path.expanduser("~/.fonts")):
        for root, _, fs in os.walk(q):
            for f in fs:
                if "InterDisplay-Black.otf" in f or "InterDisplay-Black.ttf" in f or f in ("Inter-Black.otf", "Inter-Black.ttf"):
                    path = path or os.path.join(root, f)
    font = ImageFont.truetype(path, size) if path else ImageFont.truetype("DejaVuSans-Bold.ttf", size)
    rng = random.Random(seed)
    W, H = int(size * 0.95 * len(text) + size * 2), int(size * 2.6)
    im = Image.new("L", (W, H), 0)
    x = size * 0.6
    for i, ch in enumerate(text):
        g = Image.new("L", (int(size * 1.7), int(size * 2.2)), 0)
        ImageDraw.Draw(g).text((size * 0.35, size * 0.35), ch, font=font, fill=255)
        k = 1.0 + 0.16 * math.sin(i * 1.9 + 0.6)
        g = g.resize((int(g.width * 0.92), int(g.height * 1.18 * k)), Image.LANCZOS)
        g = g.rotate(rng.uniform(-9, 9), Image.BICUBIC)
        im.paste(255, (int(x - size * 0.3), int(H / 2 - g.height * 0.5 + rng.uniform(-0.06, 0.06) * size)), g)
        x += font.getlength(ch) * 0.86
    im = im.transform(im.size, Image.AFFINE, (1, slant, -slant * H / 2, 0, 1, 0), Image.BICUBIC)
    a = np.asarray(im, np.float32) / 255
    # Cut with a knife, not a machine.
    wx, wy = ink.fuzz(a.shape, size * 0.35, seed, 2) - 0.5, ink.fuzz(a.shape, size * 0.35, seed + 1, 2) - 0.5
    y, xx = np.mgrid[0:a.shape[0], 0:a.shape[1]]
    return nd.map_coordinates(a, [y + wy * size * 0.10, xx + wx * size * 0.10], order=1)


def shout(page, text, cx, cy, size, slant, turn, fill, seed):
    """A sound, drawn on the page: dotted colour, a pale rim, a black one."""
    a = letters(text, int(size * K), slant, seed)
    a = np.asarray(Image.fromarray((np.clip(a, 0, 1) * 255).astype(np.uint8)).rotate(turn, Image.BICUBIC, expand=True), np.float32) / 255
    h, w = a.shape
    d = nd.distance_transform_edt(a < 0.5)
    rim, line = np.clip(5.0 * K + 0.5 - d, 0, 1), np.clip(11 * K + 0.5 - d, 0, 1)
    drop = np.roll(np.roll(line, int(9 * K), 0), int(7 * K), 1)
    y, x = np.mgrid[0:h, 0:w]
    grad = np.clip((y / h - 0.25) * 1.3, 0, 0.75)
    dd = ink.dots((h, w), grad, 9 * K, 45)
    col = rgb(fill)[None, None] * (1 - dd[..., None] * 0.45)
    x0, y0 = int(cx * K - w / 2), int(cy * K - h / 2)
    ys, xs = slice(max(y0, 0), min(y0 + h, PH)), slice(max(x0, 0), min(x0 + w, PW))
    cut = (slice(ys.start - y0, ys.stop - y0), slice(xs.start - x0, xs.stop - x0))
    for m, c in ((np.maximum(line, drop), INK), (rim, rgb("#f3e7c2")), (np.clip((a - 0.5) * 6 + 0.5, 0, 1), col)):
        mm = m[cut][..., None]
        cc = c[cut] if getattr(c, "ndim", 1) == 3 else c
        page[ys, xs] = page[ys, xs] * (1 - mm) + cc * mm


def effects(p):
    if p.key == "A":
        p.rain(3, 0.25, 0.8)
    elif p.key == "B":
        # The pad's jet under her, from the lake.
        a, b = p.at((-64, 7.5, -192)), p.at(p.feet)

        def jet(d, s):
            rng = random.Random(4)
            for i in range(46):
                k = rng.random()
                o, q = rng.uniform(-1, 1) * 26 * K, rng.uniform(0.55, 1)
                x0, y0 = a[0] + (b[0] - a[0]) * k * 0.6 + o * (1 - 0.6 * k), a[1] + (b[1] - a[1]) * k * 0.6
                x1, y1 = a[0] + (b[0] - a[0]) * q + o * 0.35, a[1] + (b[1] - a[1]) * q
                d.line([(x0 * s, y0 * s), (x1 * s, y1 * s)], fill=(250, 244, 220, 235) if i % 4 else (20, 16, 15, 230), width=max(1, int(rng.uniform(1.4, 4) * K * s)))
        p.paint(jet, behind=True)
        p.rain(7, 0.25, 0.7)
    elif p.key == "C":
        m = p.at(p.muzzle)

        def flash(d, s):
            rng = random.Random(8)
            for r0, c in ((46, (20, 16, 15, 255)), (39, (240, 160, 50, 255)), (22, (255, 248, 214, 255))):
                pts = []
                rng = random.Random(8)
                for i in range(22):
                    an = i / 22 * 2 * math.pi
                    r = r0 * K * (1.35 if i % 2 == 0 else 0.5) * rng.uniform(0.7, 1.25)
                    pts.append(((m[0] + r * math.cos(an)) * s, (m[1] + r * math.sin(an)) * s))
                d.polygon(pts, fill=c)
        p.paint(flash)
        p.rain(9, 0.25, 0.9)
    elif p.key == "D":
        # The beam: a column of light up from the pad, in front of the wall and
        # behind whoever is nearer.
        base, wide = p.at((0, 0.6, -55)), abs(p.at((4.6, 0.6, -55))[0] - p.at((-4.6, 0.6, -55))[0]) / 2
        near = np.isin(p.g["id"], [f.id for f in p.figs if f not in p.heroes]) & (p.g["t"] < 20)
        hero = np.isin(p.g["id"], [f.id for f in p.heroes])
        y, x = np.mgrid[0:p.h, 0:p.w].astype(np.float32)
        u = (x - base[0]) / wide
        inside = (np.abs(u) < 1) & (y < base[1] + wide * 0.2 * np.sqrt(np.clip(1 - u * u, 0, 1)))
        col = np.where(np.abs(u)[..., None] > 0.86, rgb("#e9fbff"), rgb("#a9e4f4"))
        streak = ink.fuzz((p.h, p.w), (220 * K, 7 * K + 1), 17, 2)
        k = np.where(hero, 0.0, 0.66 + 0.3 * (streak > 0.62))
        k = np.where(inside & ~near, k, 0)
        self_ink = np.clip((streak - 0.86) * 12, 0, 1) * inside * ~near * ~hero
        p.img = p.img * (1 - k[..., None]) + col * k[..., None]
        p.img = p.img * (1 - self_ink[..., None] * 0.8) + rgb("#1c4a63") * self_ink[..., None] * 0.8
        rim = np.clip(2.2 * K - np.abs(np.abs(u) - 1) * wide, 0, 1) * (y < base[1]) * ~near
        p.img = p.img * (1 - rim[..., None]) + INK * rim[..., None]
        # Rays from it over the floor and walls: paper-white strokes.

        def rays(d, s):
            rng = random.Random(21)
            c = (base[0], base[1] - wide * 1.0)
            for i in range(60):
                an = rng.uniform(0, 2 * math.pi)
                r0, r1 = wide * rng.uniform(1.35, 1.9), wide * rng.uniform(2.1, 4.2)
                w = rng.uniform(1.0, 3.2) * K * s
                q = [(c[0] + r * math.cos(an), c[1] + r * 0.8 * math.sin(an)) for r in (r0, r1)]
                d.line([(a * s, b * s) for a, b in q], fill=(226, 247, 250, 210), width=max(1, int(w)))
        save = p.who
        p.paint(rays, behind=True)
        p.who = np.isin(p.g["id"], [f.id for f in p.figs])
        bolts(p, [((base[0] - wide * 0.95, -10 * K), (base[0] - wide * 1.02, base[1])), ((base[0] + wide * 0.95, -10 * K), (base[0] + wide * 1.0, base[1] + 4 * K)),
                  ((base[0] - wide, p.h * 0.2), (base[0] - wide * 2.6, p.h * 0.36)), ((base[0] + wide, p.h * 0.16), (base[0] + wide * 2.5, p.h * 0.30))], "#58c8ee", 12, 4.2, behind=True)
        p.who = save
    elif p.key == "E":
        l, r, m = p.at((448, 11.6, -56)), p.at((472, 11.6, -56)), p.at((460, 8.4, -52.2))
        up = p.at((460, 5.6, -54.4))

        def glow(d, s):
            for i in range(9, 0, -1):
                q = i / 9
                d.ellipse([(m[0] - 250 * K * q) * s, (m[1] - 170 * K * q) * s, (m[0] + 250 * K * q) * s, (m[1] + 170 * K * q) * s], fill=(214, 160, 255, int(26 + 14 * (9 - i))))
        p.paint(glow, blend="light", behind=True)

        def burst(d, s):
            rng = random.Random(5)
            for c, k in (((20, 14, 26, 255), 1.0), ((178, 96, 246, 255), 0.93), ((250, 238, 255, 255), 0.66)):
                rng = random.Random(5)
                pts = []
                for i in range(44):
                    an = i / 44 * 2 * math.pi
                    q = (1.0 if i % 2 == 0 else 0.62) * rng.uniform(0.8, 1.15) * k
                    pts.append(((m[0] + 200 * K * q * math.cos(an)) * s, (m[1] + 118 * K * q * math.sin(an)) * s))
                d.polygon(pts, fill=c)
        p.paint(burst, behind=True)
        bolts(p, [(l, (m[0] - 90 * K, m[1] - 40 * K)), (r, (m[0] + 100 * K, m[1] - 40 * K)), (l, (up[0] - 40 * K, up[1] + 60 * K)), (r, (up[0] + 40 * K, up[1] + 60 * K)),
                  (l, (l[0] - 170 * K, l[1] + 230 * K)), (r, (r[0] + 120 * K, r[1] + 260 * K)), ((m[0], m[1] + 90 * K), (m[0] - 210 * K, m[1] + 250 * K)),
                  ((m[0] + 40 * K, m[1] + 90 * K), (m[0] + 240 * K, m[1] + 240 * K))], "#a65cf5", 30, 5.0, behind=True)


def paper(exe):
    """The page: old paper, torn round, on the dark of a machine room."""
    y, x = np.mgrid[0:PH, 0:PW].astype(np.float32)
    # What is behind: the map from above, as a blueprint gone black.
    bg = np.zeros((PH, PW, 3), np.float32) + rgb("#15130f")
    # Its own lines, straight down, at half the size.
    w, h = PW // 2, PH // 2
    g = ink.trace(exe, ["view %d %d 8 1500 -52 8 0 -52.2 9.6 0.12" % (w, h), "sun 0 1 0"] + depot.lines(depot.parts()))
    e = np.zeros((h, w), bool)
    for ax in (0, 1):
        e |= np.abs(g["t"] - np.roll(g["t"], 1, ax)) > 0.35
    e = np.asarray(Image.fromarray((e * 255).astype(np.uint8)).resize((PW, PH), Image.BICUBIC), np.float32) / 255
    bg += nd.gaussian_filter(e, 0.7 * K)[..., None] * rgb("#5a4f3b") * 0.75
    bg *= (0.6 + 0.6 * ink.fuzz((PH, PW), 200 * K, 2))[..., None]
    # The sheet: a little off square, its edge torn.
    quad = [(46, 52), (2010, 34), (2000, 1106), (58, 1122)]
    m = Image.new("L", (PW, PH), 0)
    ImageDraw.Draw(m).polygon([(a * K, b * K) for a, b in quad], fill=255)
    d = nd.distance_transform_edt(np.asarray(m) > 127)
    tear = (ink.fuzz((PH, PW), 70 * K, 41, 5) * 16 + ink.fuzz((PH, PW), 9 * K + 1, 43, 3) * 7) * K
    on = np.clip(d - tear, 0, 1)
    core = np.clip((d - tear - (3 + 8 * ink.fuzz((PH, PW), 30 * K, 44)) * K) / (2 * K), 0, 1)
    age = ink.fuzz((PH, PW), 260 * K, 51, 5)
    fibre = ink.fuzz((PH, PW), (2, 9), 52, 2)
    p = PAPER * (0.86 + 0.16 * age + 0.05 * (fibre - 0.5))[..., None]
    edge = np.clip(1 - (d - tear) / (95 * K), 0, 1) ** 1.6
    p = p * (1 - edge[..., None] * 0.42 * np.array([0.7, 1.0, 1.35]))
    spots = ink.fuzz((PH, PW), 14 * K + 1, 57, 2) * ink.fuzz((PH, PW), 160 * K, 58)
    p = p * (1 - np.clip((spots - 0.66) * 2.0, 0, 0.13)[..., None])
    p = np.where(core[..., None] < 1, p * core[..., None] + rgb("#efe2c0") * (1 - core[..., None]), p)
    sh = nd.gaussian_filter(np.roll(np.roll(on, int(10 * K), 0), int(8 * K), 1), 9 * K)
    bg = bg * (1 - 0.8 * sh[..., None])
    return bg, p, on, age, edge


def main():
    os.makedirs(OUT, exist_ok=True)
    exe = ink.build(os.environ.get("TMPDIR") or tempfile.gettempdir())
    panels = [f() for k, f in (("A", panel_a), ("B", panel_b), ("C", panel_c), ("E", panel_e), ("D", panel_d)) if k in ONLY]
    for p in panels:
        p.trace(exe)

    def ink_it(p):
        p.draw()
        effects(p)
    with ThreadPoolExecutor(4) as pool:
        list(pool.map(ink_it, panels))
    bg, sheet, on, age, edge = paper(exe)
    art = np.ones((PH, PW, 3), np.float32) * 255
    has = np.zeros((PH, PW), np.float32)
    late = []
    for p in panels:
        inside, over = p.mask()
        w = (slice(p.y0, p.y1), slice(p.x0, p.x1))
        s = 3
        m = Image.new("L", (p.w * s, p.h * s), 0)
        pts = [((x - p.x0) * s, (y - p.y0) * s) for x, y in p.poly]
        ImageDraw.Draw(m).line(pts + pts[:2], fill=255, width=int(7 * K * s), joint="curve")
        line = np.asarray(m.resize((p.w, p.h), Image.LANCZOS), np.float32) / 255
        a = inside[..., None]
        art[w] = art[w] * (1 - a) + p.img * a
        art[w] = art[w] * (1 - line[..., None]) + INK * line[..., None]
        has[w] = np.maximum(has[w], np.maximum(inside, line))
        late.append((w, p, over))
    for w, p, over in late:       # whoever steps out of their frame, over the rest
        art[w] = art[w] * (1 - over[..., None]) + p.img * over[..., None]
        has[w] = np.maximum(has[w], over)
    if "E" in ONLY:
        both = art * has[..., None] + 255 * (1 - has[..., None])
        before = both.copy()
        shout(both, "KRZZAK!", 1545, 566, 136, 0.22, 7, "#d8402a", 3)
        moved = np.abs(both - before).sum(-1) > 2
        has = np.where(moved, 1, has)
        art = np.where(moved[..., None], both, art)
    # Printed on it: the paper shows through every tint.
    tone = art / 255
    tone = tone * 0.93 + 0.045
    print_ = sheet * np.clip(tone ** 0.88 * np.array([1.15, 1.17, 1.21]), 0, 1.18)
    worn = np.clip((ink.fuzz((PH, PW), 5 * K + 1, 71, 2) * ink.fuzz((PH, PW), 90 * K, 72) - 0.66) * 5, 0, 0.5)
    print_ = print_ * (1 - worn[..., None]) + sheet * worn[..., None]
    page = sheet * (1 - has[..., None]) + print_ * has[..., None]
    page = bg * (1 - on[..., None]) + page * on[..., None]
    im = Image.fromarray(np.clip(page, 0, 255).astype(np.uint8))
    if ONLY != "ABCDE" or K != 1:
        im.save(os.path.join(OUT, "splash_look.png"))
        return
    im.save(os.path.join(OUT, "Zombies_Depot_Splash_Large.png"), optimize=True)
    im.resize((1024, 576), Image.LANCZOS).filter(ImageFilter.UnsharpMask(0.8, 60, 2)).save(os.path.join(OUT, "Zombies_Depot_Splash.png"), optimize=True)


if __name__ == "__main__":
    main()
