"""Draws the zombies' faces into assets/faces/:

    zombieface.png      512   rotting, its eyes burning orange
    zombieface_ice.png  512   the ice zombie's: frozen, its eyes blue

    python3 tools/make_face_textures.py [--examples DIR]

Skin shows through where they are clear, so one picture does for every skin
colour. Upload them (Studio: View > Asset Manager > Bulk Import) and paste each
id into src/ServerStorage/Packs/Zombies/Gamemodes/Zombies/Faces.luau. Needs
numpy and Pillow. --examples also draws them on a head, by day and in the dark
(a drawing, not the game).

EYES, where the eyes are, is also in GlacierModules/NPCLook, whose glow lies
over them: change both (tools/test_npc_look.lua checks).
"""
import math
import os
import sys

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "assets", "faces")
EYES = (0.145, 0.10)      # shares of the picture, out from its middle and up from it
N = 1024                  # drawn at, then halved
SIZE = 512

LOOKS = {
    "zombieface": {
        "seed": 7, "deep": (17, 9, 8), "bruise": (74, 26, 34), "shade": (38, 32, 20), "vein": (62, 34, 58),
        "flesh": (122, 24, 20), "gum": (104, 34, 32), "tooth": (196, 178, 128), "rot": (92, 66, 32),
        "blood": (96, 6, 6), "wet": (186, 40, 30), "crack": None,
        "eye": [(196, 44, 4), (255, 118, 8), (255, 196, 58), (255, 250, 214)], "cast": (255, 98, 12),
    },
    "zombieface_ice": {
        "seed": 11, "deep": (8, 18, 34), "bruise": (34, 62, 104), "shade": (40, 78, 118), "vein": (70, 128, 178),
        "flesh": (58, 104, 150), "gum": (64, 100, 140), "tooth": (214, 234, 246), "rot": (120, 160, 190),
        "blood": (70, 126, 176), "wet": (206, 238, 255), "crack": (226, 246, 255),
        "eye": [(10, 72, 200), (40, 150, 255), (130, 218, 255), (240, 252, 255)], "cast": (60, 160, 255),
    },
}


def noise(rng, cells, octaves=4):
    out, amp, total = np.zeros((N, N)), 1.0, 0.0
    for _ in range(octaves):
        g = rng.random((cells + 1, cells + 1)).astype(np.float32)
        out += np.asarray(Image.fromarray(g).resize((N, N), Image.BICUBIC)) * amp
        total += amp
        cells, amp = cells * 2, amp * 0.5
    return np.clip(out / total, 0, 1)


def step(a, b, v):
    t = np.clip((v - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def curve(points, closed=True, n=14):
    """Through `points`, smoothly."""
    p, out = [np.array(q, float) for q in points], []
    k = len(p)
    for i in range(k if closed else k - 1):
        at = lambda j: p[j % k] if closed else p[min(max(j, 0), k - 1)]
        a, b, c, d = at(i - 1), at(i), at(i + 1), at(i + 2)
        for s in range(n):
            t = s / n
            out.append(tuple(0.5 * (2 * b + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t * t + (3 * b - a - 3 * c + d) * t ** 3)))
    if not closed:
        out.append(tuple(p[-1]))
    return out


class Face:
    def __init__(self, look):
        self.look, self.rng = look, np.random.default_rng(look["seed"])
        self.rgb, self.a = np.zeros((N, N, 3)), np.zeros((N, N))
        self.y, self.x = np.meshgrid((np.arange(N) + 0.5) / N, (np.arange(N) + 0.5) / N, indexing="ij")
        self.rough = noise(self.rng, 9), noise(self.rng, 9)
        self.fine = noise(self.rng, 60, 3)

    def over(self, colour, alpha):
        """`colour` (one, or a picture) laid over, `alpha` solid."""
        alpha = np.clip(alpha, 0, 1)
        c = np.asarray(colour, float) if not isinstance(colour, np.ndarray) else colour
        a = alpha + self.a * (1 - alpha)
        safe = np.maximum(a, 1e-6)[..., None]
        self.rgb = (c * alpha[..., None] + self.rgb * (self.a * (1 - alpha))[..., None]) / safe
        self.a = a

    def light(self, colour, k):
        self.rgb = np.clip(self.rgb + np.asarray(colour, float) * k[..., None], 0, 255)

    def shape(self, points, blur=0.0, ragged=0.0, smooth=True):
        """Filled: 0..1. ragged: its edge torn by so much of the picture."""
        im = Image.new("L", (N, N))
        pts = curve(points) if smooth else points
        ImageDraw.Draw(im).polygon([(x * N, y * N) for x, y in pts], fill=255)
        im = im.filter(ImageFilter.GaussianBlur(max(blur * N, 0.8)))
        m = np.asarray(im, float) / 255
        return self.torn(m, ragged) if ragged else m

    def torn(self, m, by):
        ix = np.clip(((self.x + (self.rough[0] - 0.5) * by * 2 + (self.fine - 0.5) * by * 0.7) * N).astype(int), 0, N - 1)
        iy = np.clip(((self.y + (self.rough[1] - 0.5) * by * 2 + (self.fine - 0.5) * by * 0.7) * N).astype(int), 0, N - 1)
        return m[iy, ix]

    def strokes(self, lines, blur=0.0015):
        """Lines that thin to their ends: [(points, width)]."""
        im = Image.new("L", (N, N))
        d = ImageDraw.Draw(im)
        for points, width in lines:
            pts = curve(points, closed=False, n=24)
            for i, (x, y) in enumerate(pts):
                t = i / max(len(pts) - 1, 1)
                r = width * N * (0.18 + 0.82 * math.sin(math.pi * min(t * 1.15 + 0.06, 1)) ** 0.8) / 2
                d.ellipse([x * N - r, y * N - r, x * N + r, y * N + r], fill=255)
        return np.asarray(im.filter(ImageFilter.GaussianBlur(max(blur * N, 0.6))), float) / 255

    def round(self, cx, cy, rx, ry, turn=0.0):
        """0 at its middle, 1 on its edge, and on."""
        dx, dy = self.x - cx, self.y - cy
        c, s = math.cos(turn), math.sin(turn)
        return np.sqrt(((dx * c + dy * s) / rx) ** 2 + ((-dx * s + dy * c) / ry) ** 2)


def branch(rng, x, y, turn, length, width, out, depth=0):
    pts = [(x, y)]
    for _ in range(5):
        turn += rng.uniform(-0.55, 0.55)
        x, y = x + math.cos(turn) * length / 5, y + math.sin(turn) * length / 5
        pts.append((x, y))
        if depth < 2 and rng.random() < 0.5:
            branch(rng, x, y, turn + rng.choice([-1, 1]) * rng.uniform(0.5, 0.95), length * 0.55, width * 0.65, out, depth + 1)
    out.append((pts, width))


def teeth(f, along, down, count, long, look, gaps):
    """A row on the line `along` (left to right), pointing `down` (1) or up (-1)."""
    line = curve(along, closed=False, n=40)
    seg = [0.0]
    for a, b in zip(line, line[1:]):
        seg.append(seg[-1] + math.dist(a, b))
    at = lambda s: line[min(np.searchsorted(seg, s * seg[-1]), len(line) - 1)]
    edges = np.linspace(0, 1, count + 1)
    edges[1:-1] += f.rng.uniform(-0.16, 0.16, count - 1) / count
    for i in range(count):
        big = 1 - 0.5 * abs((i + 0.5) / count * 2 - 1) ** 2
        l = long * big * f.rng.uniform(0.72, 1.18)
        if i in gaps:
            l *= 0.3
        a, b = at(edges[i] + 0.004), at(edges[i + 1] - 0.004)
        w, lean = b[0] - a[0], f.rng.uniform(-0.12, 0.12) * long
        pinch = f.rng.uniform(0.12, 0.3) * w
        tip = f.rng.uniform(-0.18, 0.18) * l
        pts = [(a[0], a[1] - 0.012 * down), (b[0], b[1] - 0.012 * down), (b[0] - pinch * 0.3 + lean * 0.5, b[1] + l * 0.6 * down),
               (b[0] - pinch + lean, b[1] + (l + tip) * down), (a[0] + pinch + lean, a[1] + (l - tip) * down),
               (a[0] + pinch * 0.3 + lean * 0.5, a[1] + l * 0.6 * down)]
        m = f.shape(pts, smooth=False, blur=0.0014)
        f.over(look["deep"], f.shape(pts, smooth=False, blur=0.006) * 0.8)
        mid = (a[0] + b[0]) / 2 + lean * 0.5
        root = step(0, l * 0.75, np.abs(f.y - (a[1] + b[1]) / 2)) if down else 0
        shade = 0.62 + 0.38 * np.clip(1 - ((f.x - mid) / max(w * 0.62, 1e-4)) ** 2, 0, 1)
        c = np.asarray(look["rot"], float) * (1 - root[..., None]) + np.asarray(look["tooth"], float) * root[..., None]
        stain = step(0.5, 0.72, f.rough[i % 2])[..., None] * 0.5
        c = (c * (1 - stain) + np.asarray(look["rot"], float) * stain) * shade[..., None] * f.rng.uniform(0.82, 1.05)
        f.over(np.clip(c, 0, 255), m)


def draw(look):
    f = Face(look)
    rng, L = f.rng, look
    ex, ey = EYES[0], 0.5 - EYES[1]
    left, right = 0.5 - ex, 0.5 + ex
    face = 1 - step(0.72, 1.0, f.round(0.5, 0.51, 0.49, 0.49))      # nothing at the picture's edges

    # THE SKIN: blotches, veins at the temples and jaw.
    f.over(L["shade"], face * step(0.46, 0.72, f.rough[0]) * 0.5)
    f.over(L["bruise"], face * step(0.56, 0.78, f.rough[1]) * 0.42)
    veins = []
    for x, y, turn, long in [(0.13, 0.27, 0.35, 0.2), (0.87, 0.25, 2.75, 0.2), (0.1, 0.56, -0.15, 0.16),
                             (0.9, 0.55, 3.4, 0.17), (0.36, 0.1, 1.2, 0.17), (0.66, 0.09, 1.9, 0.18), (0.2, 0.8, -0.8, 0.13)]:
        branch(rng, x, y, turn, long, 0.0075, veins)
    f.over(L["vein"], f.strokes(veins, 0.002) * face * 0.6)

    # THE BONES: hollow cheeks, the shadow under the brow and down the nose.
    for x, turn in ((0.235, 0.5), (0.765, -0.5)):
        f.over(L["shade"], np.exp(-(f.round(x, 0.625, 0.085, 0.13, turn) ** 2) * 1.5) * 0.72)
    f.over(L["shade"], np.exp(-(f.round(0.5, 0.45, 0.05, 0.12) ** 2) * 1.6) * 0.45)
    f.over(L["shade"], np.exp(-(f.round(0.5, 0.31, 0.27, 0.05) ** 2) * 1.6) * 0.4)

    # THE SOCKETS: sunk deep, bruised round the rim.
    for side, x in ((-1, left), (1, right)):
        turn = 0.2 * side
        r = f.torn(f.round(x, ey + 0.008, 0.115, 0.096, turn), 0.012)
        f.over(L["bruise"], (1 - step(0.72, 1.42, r)) * 0.85)
        f.over(L["deep"], (1 - step(0.5, 1.08, r)) * 0.985)
        # Bags under it.
        for k, a in ((1.1, 0.7), (1.38, 0.45)):
            bag = [(x + math.cos(t) * 0.112 * k, ey + 0.012 + math.sin(t) * 0.094 * k) for t in np.linspace(0.45, math.pi - 0.45, 6)]
            f.over(L["deep"], f.strokes([(bag, 0.009)], 0.0022) * a)

    # THE BROW: heavy, drawn down and in; the forehead creased over it.
    for side, x in ((-1, left), (1, right)):
        ridge = [(x + side * 0.135, ey - 0.062), (x + side * 0.05, ey - 0.108), (x - side * 0.045, ey - 0.078), (x - side * 0.108, ey - 0.006)]
        f.over(L["deep"], f.strokes([(ridge, 0.034)], 0.007) * 0.85)
        f.over(L["shade"], f.strokes([([(px, py - 0.03) for px, py in ridge], 0.016)], 0.005) * 0.7)
    creases = [([(0.455, 0.355), (0.468, 0.30), (0.452, 0.245)], 0.011), ([(0.545, 0.355), (0.533, 0.30), (0.55, 0.25)], 0.011),
               ([(0.5, 0.36), (0.503, 0.32), (0.498, 0.285)], 0.007),
               ([(0.30, 0.235), (0.40, 0.212), (0.5, 0.226), (0.6, 0.208), (0.70, 0.228)], 0.0085),
               ([(0.34, 0.175), (0.44, 0.158), (0.53, 0.17), (0.65, 0.153)], 0.007)]
    f.over(L["deep"], f.torn(f.strokes(creases, 0.0022), 0.004) * 0.72)

    # THE NOSE, rotted to its hole.
    hole = [(0.5, 0.478), (0.524, 0.525), (0.549, 0.571), (0.53, 0.594), (0.505, 0.573), (0.477, 0.596), (0.452, 0.573), (0.478, 0.523)]
    f.over(L["bruise"], f.shape([(0.5 + (x - 0.5) * 1.5, 0.542 + (y - 0.542) * 1.35) for x, y in hole], blur=0.012, ragged=0.008) * 0.9)
    f.over(L["flesh"], f.shape([(0.5 + (x - 0.5) * 1.2, 0.542 + (y - 0.542) * 1.14) for x, y in hole], blur=0.004, ragged=0.006) * 0.9)
    f.over(L["deep"], f.shape(hole, blur=0.003, ragged=0.005))

    # THE MOUTH, torn up one cheek: what it bleeds first, then the hole of it.
    mouth = [(0.285, 0.70), (0.36, 0.683), (0.44, 0.69), (0.5, 0.679), (0.57, 0.688), (0.66, 0.672), (0.735, 0.626), (0.772, 0.606),
             (0.757, 0.655), (0.712, 0.737), (0.655, 0.805), (0.575, 0.842), (0.49, 0.85), (0.405, 0.832), (0.333, 0.775)]
    grow = lambda k: [(0.52 + (x - 0.52) * k, 0.745 + (y - 0.745) * (k + (k - 1) * 0.9)) for x, y in mouth]
    f.over(L["bruise"], f.shape(grow(1.17), blur=0.018, ragged=0.012) * 0.9)
    f.over(L["blood"], f.shape(grow(1.1), blur=0.007, ragged=0.016) * 0.95)
    f.over(L["flesh"], f.shape(grow(1.04), blur=0.003, ragged=0.008))
    inside = f.shape(mouth, blur=0.002, ragged=0.006)
    f.over(L["deep"], inside)
    keep = f.rgb.copy(), f.a.copy()
    f.over(L["gum"], f.shape([(0.29, 0.698), (0.5, 0.676), (0.7, 0.655), (0.76, 0.612), (0.725, 0.683), (0.6, 0.715), (0.45, 0.718), (0.33, 0.72)], blur=0.005))
    f.over(L["gum"], f.shape([(0.34, 0.775), (0.42, 0.815), (0.5, 0.826), (0.6, 0.815), (0.68, 0.765), (0.65, 0.81), (0.5, 0.86), (0.38, 0.83)], blur=0.005))
    teeth(f, [(0.318, 0.703), (0.42, 0.705), (0.52, 0.702), (0.63, 0.69), (0.752, 0.632)], 1, 11, 0.068, L, (3,))
    teeth(f, [(0.352, 0.79), (0.43, 0.827), (0.51, 0.835), (0.6, 0.82), (0.69, 0.752)], -1, 9, 0.05, L, (5,))
    # (The teeth stay in the mouth; strings of what's in there across it.)
    k = np.clip(inside * 1.4 - 0.2, 0, 1)
    f.rgb, f.a = f.rgb * k[..., None] + keep[0] * (1 - k[..., None]), f.a * k + keep[1] * (1 - k)
    strings = [([(0.43, 0.725), (0.437, 0.77), (0.433, 0.82)], 0.0055), ([(0.622, 0.71), (0.617, 0.76), (0.628, 0.80)], 0.005),
               ([(0.70, 0.665), (0.697, 0.70), (0.703, 0.735)], 0.007), ([(0.724, 0.65), (0.722, 0.675), (0.73, 0.70)], 0.006)]
    f.over(L["flesh"], f.strokes(strings) * 0.95)

    # BLOOD (its ice): runs from the lip and the tear, spatter round them.
    runs = []
    for x, y, long, w in [(0.375, 0.815, 0.10, 0.015), (0.43, 0.842, 0.055, 0.011), (0.505, 0.85, 0.115, 0.019), (0.57, 0.845, 0.05, 0.010),
                          (0.635, 0.822, 0.09, 0.014), (0.70, 0.765, 0.075, 0.012), (0.315, 0.745, 0.06, 0.010), (0.752, 0.665, 0.07, 0.010)]:
        runs.append(([(x, y - 0.012), (x + rng.uniform(-0.006, 0.006), y + long * 0.5), (x + rng.uniform(-0.008, 0.008), y + long)], w))
    run = f.strokes(runs, 0.0014)
    for (_, _), (x, y), w in [(p[0], p[-1], w) for p, w in runs]:
        run = np.maximum(run, 1 - step(0.7, 1.05, f.round(x, y, w * 0.62, w * 0.8)))
    drops = np.zeros((N, N))
    for _ in range(46):
        t, d = rng.uniform(0, 2 * math.pi), rng.uniform(0.9, 1.75)
        x, y, r = 0.52 + math.cos(t) * 0.24 * d, 0.75 + math.sin(t) * 0.12 * d, rng.uniform(0.0014, 0.0065) * (2 - d) + 0.001
        drops = np.maximum(drops, 1 - step(0.7, 1.1, f.round(x, y, r, r * rng.uniform(1, 1.7))))
    f.over(L["blood"], np.maximum(run, drops * 0.9) * (1 - step(0.93, 0.99, f.y)))
    shine = f.strokes([([(px - w * 0.2, py + 0.006) for px, py in p], w * 0.24) for p, w in runs], 0.001)
    f.over(L["wet"], shine * 0.6 * (1 - step(0.92, 0.98, f.y)))

    # A GASH over one eye.
    gash = [(0.255, 0.205), (0.29, 0.232), (0.325, 0.272), (0.345, 0.318), (0.318, 0.30), (0.28, 0.262), (0.25, 0.225)]
    f.over(L["bruise"], f.shape([(0.298 + (x - 0.298) * 1.6, 0.262 + (y - 0.262) * 1.25) for x, y in gash], blur=0.011) * 0.85)
    f.over(L["flesh"], f.shape(gash, blur=0.0025, ragged=0.006))
    f.over(L["deep"], f.strokes([([(0.262, 0.215), (0.295, 0.247), (0.322, 0.283), (0.338, 0.31)], 0.012)], 0.002))
    f.over(L["wet"], f.strokes([([(0.27, 0.213), (0.303, 0.243), (0.33, 0.28)], 0.0035)], 0.001) * 0.55)

    # FROZEN: cracks through all of it.
    if L["crack"]:
        lines = []
        for x, y, turn, long in [(0.7, 0.1, 1.9, 0.33), (0.16, 0.42, 0.9, 0.3), (0.86, 0.5, 2.3, 0.3), (0.42, 0.62, 2.7, 0.22)]:
            branch(rng, x, y, turn, long, 0.0058, lines)
        f.over(L["crack"], f.strokes(lines, 0.0008) * face * 0.8)
        f.over(L["crack"], face * step(0.62, 0.86, f.fine) * step(0.45, 0.7, f.rough[0]) * 0.5)

    # THE EYES, last: they burn through everything, and light the sockets.
    c0, c1, c2, c3 = L["eye"]
    for side, x in ((-1, left), (1, right)):
        r = f.round(x, ey, 1, 1)
        f.over(L["cast"], np.exp(-(r / 0.062) ** 2) * 0.62)
        f.light(L["cast"], np.exp(-(r / 0.085) ** 2) * 0.42)
        # An angry slant: the lid cut straight across, lower to the nose.
        k = 1.0 if side < 0 else 0.93
        lid = [(x + side * 0.064 * k, ey - 0.030 * k), (x + side * 0.012, ey - 0.024 * k), (x - side * 0.058 * k, ey + 0.012 * k),
               (x - side * 0.036 * k, ey + 0.032 * k), (x + side * 0.006, ey + 0.040 * k), (x + side * 0.046 * k, ey + 0.020 * k)]
        f.over(c0, f.shape(lid, blur=0.006))
        f.over(c1, f.shape([(x + (px - x) * 0.86, ey + 0.004 + (py - ey - 0.004) * 0.84) for px, py in lid], blur=0.005))
        f.over(c2, f.shape([(x + (px - x) * 0.62, ey + 0.005 + (py - ey - 0.005) * 0.62) for px, py in lid], blur=0.006))
        f.over(c3, np.exp(-(f.round(x, ey + 0.004, 0.021 * k, 0.016 * k) ** 2) * 1.2))

    # Everything's edge is soft where the picture ends, and the colour goes on
    # under the clear parts (no dark rim when it is drawn small).
    a = f.a * (1 - step(0.86, 1.0, np.maximum(np.abs(f.x - 0.5), np.abs(f.y - 0.5)) * 2))
    under = np.asarray(L["shade"], float)
    rgb = np.where(f.a[..., None] > 0.02, f.rgb, under)
    pre = np.dstack([rgb * a[..., None], a * 255])
    small = np.dstack([np.asarray(Image.fromarray(pre[..., i].astype(np.float32)).resize((SIZE, SIZE), Image.LANCZOS)) for i in range(4)])
    sa = np.clip(small[..., 3:4] / 255, 0, 1)
    out = np.where(sa > 0.004, small[..., :3] / np.maximum(sa, 0.004), under)
    return Image.fromarray(np.dstack([np.clip(out, 0, 255), sa * 255]).round().astype(np.uint8), "RGBA")


# ---------------------------------------------------------------------------
# EXAMPLES: on a head, lit, and in the dark with the glow the game lays over.

def on_head(face, skin, light, glow, turn=0.0, px=460):
    """A round head from the front, `turn` radians to one side."""
    v, u = np.meshgrid(np.linspace(-0.78, 0.78, px), np.linspace(-0.78, 0.78, px), indexing="ij")
    R, H = 0.6, 0.6
    soft = 0.14
    # The rounded cylinder a classic head is: its radius drawn in at top and bottom.
    edge = np.clip((np.abs(v) - (H - soft)) / soft, 0, 1)
    rad = R - soft * (1 - np.sqrt(np.clip(1 - edge ** 2, 0, 1)))
    on = (np.abs(v) <= H) & (np.abs(u) <= rad)
    z = np.sqrt(np.clip(rad ** 2 - u ** 2, 0, None))
    nx, nz, ny = u / rad, z / rad, np.sign(v) * edge
    lx = nx * math.cos(turn) - nz * math.sin(turn)
    lz = nx * math.sin(turn) + nz * math.cos(turn)
    x3 = lx * rad
    tex = np.asarray(face.resize((512, 512)), float)
    tx, ty = np.clip(((x3 / (2 * R)) + 0.5) * 512, 0, 511).astype(int), np.clip(((v / (2 * H)) + 0.5) * 512, 0, 511).astype(int)
    t = tex[ty, tx]
    ta = (t[..., 3:4] / 255) * (lz > 0)[..., None]
    base = np.asarray(skin, float) * (1 - ta) + t[..., :3] * ta
    lam = np.clip(nx * -0.45 + ny * -0.55 + nz * 0.7, 0, 1)
    img = base * (light[0] + light[1] * lam)[..., None]
    img = np.where(on[..., None], img, 0)
    bg = np.asarray(light[2], float) * np.ones((px, px, 3))
    out = np.where(on[..., None], img, bg)
    for side in (-1, 1):
        a = math.asin(side * EYES[0] * 2 * R / R) + turn
        cx, cy, face_on = math.sin(a) * R, -EYES[1] * 2 * H, max(math.cos(a), 0)
        d2 = ((u - cx) / max(face_on, 0.25)) ** 2 + (v - cy) ** 2
        out += np.asarray(glow, float) * (np.exp(-d2 / 0.055 ** 2) * 0.75 + np.exp(-d2 / 0.13 ** 2) * 0.35)[..., None] * (face_on > 0.05)
        out += np.asarray([255, 240, 200] if glow[0] > glow[2] else [220, 240, 255], float) * (np.exp(-(((u - cx) / 0.05) ** 2 + ((v - cy) / 0.02) ** 2)) * 0.8)[..., None] * (face_on > 0.05)
    return Image.fromarray(np.clip(out, 0, 255).astype(np.uint8))


def examples(where, faces):
    os.makedirs(where, exist_ok=True)
    day, dusk = (0.42, 0.72, (92, 98, 104)), (0.035, 0.05, (6, 7, 9))
    rows = [("zombieface", [(127, 140, 110), (107, 142, 78), (79, 107, 58)], (255, 120, 20)), ("zombieface_ice", [(176, 216, 240)], (50, 150, 255))]
    cells = []
    for name, skins, glow in rows:
        for i, skin in enumerate(skins):
            cells.append((on_head(faces[name], skin, day, glow, [0, 0.55, -0.5][i % 3]), on_head(faces[name], skin, dusk, glow, [0, 0.55, -0.5][i % 3])))
    w = 460
    sheet = Image.new("RGB", (w * len(cells) + 8 * (len(cells) - 1), w * 2 + 8), (30, 30, 32))
    for i, (a, b) in enumerate(cells):
        sheet.paste(a, (i * (w + 8), 0))
        sheet.paste(b, (i * (w + 8), w + 8))
    sheet.save(os.path.join(where, "zombie_faces.png"))


def main():
    os.makedirs(OUT, exist_ok=True)
    faces = {}
    for name, look in LOOKS.items():
        faces[name] = draw(look)
        faces[name].save(os.path.join(OUT, name + ".png"), optimize=True)
        print("wrote", name + ".png")
    if "--examples" in sys.argv:
        examples(sys.argv[sys.argv.index("--examples") + 1], faces)


if __name__ == "__main__":
    main()
