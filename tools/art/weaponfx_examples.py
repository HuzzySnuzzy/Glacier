"""What the weapon effects look like, moving: the painted flipbooks thrown
about as the game throws them (its counts, speeds and sizes), into one GIF
and one still. A drawing, not a recording of the game.

    python3 tools/make_weaponfx_textures.py --examples DIR
"""
import math
import multiprocessing
import os
import subprocess
import tempfile

import numpy as np
from PIL import Image, ImageDraw, ImageFont

ART = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "assets", "weaponfx")
W, H, FPS, FRAMES = 320, 240, 25, 50
GRID = {"flash": 2, "jet": 2, "haze": 2, "puff": 4, "burst": 4, "blood": 4, "splash": 4, "arcs": 4}
WARM = ((255, 215, 150), (255, 196, 120))
_sheets, _cells = {}, {}


def cell(name, k):
    if (name, k) not in _cells:
        if name not in _sheets:
            _sheets[name] = Image.open(os.path.join(ART, name + ".png")).convert("RGBA")
        im, g = _sheets[name], GRID.get(name, 1)
        s = im.width // g
        _cells[name, k] = im.crop((k % g * s, k // g * s, k % g * s + s, k // g * s + s))
    return _cells[name, k]


def glow_sprite():
    ax = np.linspace(-1, 1, 64)
    r = np.hypot(*np.meshgrid(ax, ax))
    a = np.clip(np.exp(-(r / 0.42) ** 2) - 0.004, 0, 1)
    return Image.fromarray((np.dstack([np.ones((64, 64, 3)), a]) * 255).astype(np.uint8), "RGBA")


class Stage:
    """`px` pixels a stud, its middle at (cx, cy); y goes up."""

    def __init__(self, back, px, cx, cy, seed):
        self.back, self.px, self.cx, self.cy = back, px, cx, cy
        self.rng = np.random.default_rng(seed)
        self.bits, self.lights, self.marks = [], [], []

    def throw(self, name, count, at, born, life, speed=(0, 0), aim=0.0, spread=180.0, size=(1, 1), fade=(0, 1), color=(255, 255, 255),
              to=None, fall=0.0, drag=0.0, glow=0.0, along=False, spin=(0, 0), turn=True, lie=None, ease=0.0):
        """As a ParticleEmitter's Emit. `aim`: degrees, 0 to the right."""
        rng = self.rng
        for _ in range(int(count)):
            a = math.radians(aim + rng.uniform(-spread, spread))
            v = rng.uniform(*speed)
            self.bits.append(dict(name=name, x=at[0], y=at[1], vx=math.cos(a) * v, vy=math.sin(a) * v, born=born, life=rng.uniform(*life),
                                  size=size, vary=rng.uniform(0.85, 1.15), fade=fade, a=color, b=to or color, fall=fall, drag=drag, glow=glow,
                                  along=along, lie=lie, spin=rng.uniform(*spin), rot=rng.uniform(0, 360) if turn else 0,
                                  pick=int(rng.integers(0, 16)), ease=ease))

    def light(self, at, born, life, reach, color, power):
        self.lights.append((at, born, life, reach, np.array(color) / 255, power))

    def mark(self, name, at, born, size, rot=0):
        self.marks.append((name, at, born, size, rot))

    def paste(self, img, sprite, x, y, w, h, rot, a, colour, glow):
        w, h = max(int(round(w)), 1), max(int(round(h)), 1)
        s = sprite.resize((w, h), Image.BILINEAR)
        if rot:
            s = s.rotate(rot, Image.BILINEAR, expand=True)
        p = np.asarray(s).astype(np.float32) / 255
        x0, y0 = int(round(x - p.shape[1] / 2)), int(round(y - p.shape[0] / 2))
        X0, Y0, X1, Y1 = max(x0, 0), max(y0, 0), min(x0 + p.shape[1], W), min(y0 + p.shape[0], H)
        if X0 >= X1 or Y0 >= Y1:
            return
        p = p[Y0 - y0:Y1 - y0, X0 - x0:X1 - x0]
        cover, c = p[..., 3:] * a, p[..., :3] * colour
        under = img[Y0:Y1, X0:X1]
        img[Y0:Y1, X0:X1] = under * (1 - cover * (1 - glow)) + c * cover

    def frame(self, t):
        img = self.back.copy()
        for name, at, born, size, rot in self.marks:
            if t >= born:
                self.paste(img, cell(name, 0), self.cx + at[0] * self.px, self.cy - at[1] * self.px, size * self.px, size * self.px, rot, 1, np.ones(3), 0)
        for at, born, life, reach, color, power in self.lights:
            k = (t - born) / life
            if 0 <= k < 1:
                yy, xx = np.mgrid[0:H, 0:W]
                d = np.hypot(xx - self.cx - at[0] * self.px, yy - self.cy + at[1] * self.px) / (reach * self.px)
                img = img * (1 + power * (1 - k) * np.clip(1 - d, 0, 1)[..., None] ** 2 * color)
        for b in sorted(self.bits, key=lambda q: q["glow"]):
            age = t - b["born"]
            if age < 0 or age >= b["life"]:
                continue
            k = age / b["life"]
            gone = (1 - math.exp(-b["drag"] * age)) / b["drag"] if b["drag"] else age
            slow = math.exp(-b["drag"] * age)
            x, y = b["x"] + b["vx"] * gone, b["y"] + b["vy"] * gone - 0.5 * b["fall"] * age * age
            size = (b["size"][0] + (b["size"][1] - b["size"][0]) * k) * b["vary"]
            a = 1 - (b["fade"][0] + (b["fade"][1] - b["fade"][0]) * k)
            if b["ease"]:
                a *= min(k / b["ease"], 1) * min((1 - k) * 2, 1)
            colour = (np.array(b["a"]) + (np.array(b["b"]) - np.array(b["a"])) * k) / 255 * (2.3 if b["glow"] else 1)
            name = b["name"]
            g = GRID.get(name, 1)
            if name == "glow":
                sprite = GLOW
            elif name in ("flash", "jet", "haze"):
                sprite = cell(name, b["pick"] % 4)
            elif name == "arcs":
                sprite = cell(name, (b["pick"] + int(age * 24)) % 16)
            else:
                sprite = cell(name, min(int(k * g * g), g * g - 1))
            w = h = size * self.px
            rot = b["rot"] + b["spin"] * age
            if b["along"]:
                rot = math.degrees(math.atan2(b["vy"] * slow - b["fall"] * age, b["vx"] * slow)) - 90
            if b["lie"] is not None:
                rot, h = 0, h * b["lie"]
            self.paste(img, sprite, self.cx + x * self.px, self.cy - y * self.px, w, h, rot, max(a, 0), colour, b["glow"])
        return np.clip(img, 0, 1)


GLOW = glow_sprite()


def wall(colour, seed, grain=0.10, planks=0, tiles=0):
    rng = np.random.default_rng(seed)
    n = Image.fromarray((rng.random((H // 3, W // 3)) * 255).astype(np.uint8)).resize((W, H), Image.BICUBIC)
    fine = rng.random((H, W))
    v = 1 + grain * ((np.asarray(n) / 255 - 0.5) + 0.5 * (fine - 0.5))
    yy, xx = np.mgrid[0:H, 0:W]
    if planks:
        v = v * (1 + 0.10 * np.sin(xx * 0.9 + 3 * np.sin(yy * 0.02))) * np.where(xx % planks < 2, 0.55, 1)
    if tiles:
        v = v * np.where((xx % tiles < 2) | (yy % tiles < 2), 0.72, 1)
    v = v * (1.04 - 0.28 * np.hypot((xx - W / 2) / W, (yy - H / 2) / H) * 1.6)
    return np.clip(v[..., None] * np.array(colour) / 255, 0, 1).astype(np.float32)


def ground(sky, earth, seed, line=0.80):
    yy = np.mgrid[0:H, 0:W][0] / H
    img = np.array(sky) / 255 * (0.65 + 0.5 * yy)[..., None]
    low = wall(earth, seed, 0.25)
    m = (yy > line)[..., None]
    return np.where(m, low * (0.75 + 0.5 * (yy - line)[..., None]), img).astype(np.float32)


def dark(seed=1):
    yy, xx = np.mgrid[0:H, 0:W]
    v = 0.13 + 0.05 * (1 - np.hypot((xx - W * 0.6) / W, (yy - H * 0.5) / H))
    return (v[..., None] * np.array([0.95, 1.0, 1.12])).astype(np.float32)


def barrel(back, long=1.5, thick=0.09, px=70, cx=110, cy=120, body=(58, 60, 66), pump=False):
    im = Image.fromarray((back * 255).astype(np.uint8))
    d = ImageDraw.Draw(im)
    def box(x0, y0, x1, y1, c):
        d.rectangle([cx + x0 * px, cy - y1 * px, cx + x1 * px, cy - y0 * px], fill=c)
    light = tuple(min(c + 34, 255) for c in body)
    box(-long, -thick * 0.5, 0, thick * 0.5, body)
    box(-long, thick * 0.12, 0, thick * 0.34, light)
    box(-2.4, -0.20, -long * 0.62, 0.13, body)
    box(-2.4, 0.06, -long * 0.62, 0.13, light)
    if pump:
        box(-long * 0.55, -0.19, -long * 0.16, -0.06, (96, 66, 40))
    else:
        box(-0.13, -thick * 0.75, 0, thick * 0.75, body)
        box(-long * 0.62, -0.13, -long * 0.3, 0.09, body)
    return np.asarray(im).astype(np.float32) / 255


def flash_of(s, t, size, jet, side, sparks, gas, thick, spread=9, color=WARM, arcs=False):
    """Player/MuzzleFlash, from the side."""
    s.light((0.2, 0), t, 0.07, 3.6, color[1], 1.5)
    s.throw("flash", 1, (0.05, 0), t, (0.06, 0.07), size=(1.25 * size, 0.75 * size), fade=(0, 0.6), color=color[0], to=color[1], glow=1)
    s.throw("jet", 1, (jet * 0.42, 0), t, (0.05, 0.06), speed=(0.01, 0.01), spread=0, size=(jet * 1.15, jet * 0.7), fade=(0, 0.8), color=color[0], to=color[1], glow=1, along=True)
    if side:
        s.throw("jet", 1, (0, 0), t, (0.045, 0.05), speed=(0.01, 0.01), aim=90, spread=0, size=(side * 1.1, side * 0.6), fade=(0.1, 0.9), color=color[0], to=color[1], glow=1, along=True)
    s.throw("spark", sparks, (0.05, 0), t, (0.07, 0.24), speed=(10, 34), spread=spread, size=(0.42, 0.06), fade=(0, 0.4), color=(255, 235, 200), to=color[1], fall=26, drag=5, glow=1, along=True)
    s.throw("puff", gas, (0.1, 0), t, (0.5, 1.0), speed=(2, 7 + 8 * thick), spread=14, size=(0.45 * size, 1.25 * size), fade=(1 - thick, 1.3 - thick), color=(196, 194, 190), drag=6)
    if arcs:
        s.throw("arcs", 1, (0.05, 0), t, (0.09, 0.16), size=(0.8 * size, 1.15 * size), fade=(0.05, 0.7), color=color[0], to=color[1], glow=1)


def rifle():
    s = Stage(barrel(dark()), 70, 110, 120, 3)
    for i in range(6):
        flash_of(s, 0.12 + i * 0.12, 1, 1.1, 0.8, 2 + i % 2, i % 2, 0.15 * 1.6)
    return s


def shotgun():
    s = Stage(barrel(dark(), 1.7, 0.10, pump=True), 70, 110, 120, 5)
    for t in (0.12, 1.05):
        flash_of(s, t, 1.35, 1.5, 0, 12, 3, 0.42, 17)
    return s


def upgraded():
    s = Stage(barrel(dark(), body=(30, 26, 38)), 70, 110, 120, 8)
    for i in range(6):
        flash_of(s, 0.12 + i * 0.12, 1, 1.1, 0.8, 3, i % 2, 0.24, color=((205, 160, 255), (150, 60, 255)), arcs=True)
    return s


def charge():
    s = Stage(barrel(dark(), 1.8, 0.13, body=(66, 72, 80)), 70, 110, 120, 11)
    blue = ((215, 235, 255), (120, 185, 255))
    t = 0.05
    while t < 1.25:
        k = t / 1.25
        wide = 0.22 + 0.75 * k
        s.throw("arcs", 1, (0, 0), t, (0.08, 0.18), size=(wide, wide * 1.2), fade=(0.1, 0.8), color=blue[0], to=blue[1], glow=1)
        s.throw("spark", 1 + (k > 0.5), (0, 0), t, (0.15, 0.35), speed=(1, 3.5), size=(0.24, 0.03), fade=(0, 0.6), color=(255, 255, 255), to=blue[1], glow=1, along=True)
        s.light((0, 0), t, 0.08, 1.2 + 2 * k, blue[1], 0.4 + 1.2 * k)
        t += 1 / (8 + 26 * k)
    flash_of(s, 1.3, 1.2, 1.6, 0, 5, 1, 0.3, color=blue, arcs=True)
    return s


def hits(back, sheet, scale, do, seed, upright=False, px=78):
    """Looking at a wall as five rounds land on it."""
    s = Stage(back, px, W / 2, H / 2 - 6, seed)
    spots = [(-1.0, 0.55), (0.85, 0.75), (0.1, -0.1), (-0.95, -0.7), (1.05, -0.55)]
    for i, at in enumerate(spots):
        t = 0.08 + i * 0.17
        rot = (s.rng.uniform(-6, 6) if upright else s.rng.uniform(0, 360))
        if sheet:
            s.mark(sheet, at, t, 0.25 * scale * s.rng.uniform(0.95, 1.2), rot)
        do(s, at, t)
    return s


def dusty(color, big=1.0):
    def do(s, at, t):
        s.throw("puff", 1, at, t, (1.2, 2), speed=(0.2, 0.8), size=(1.1 * big, 2.4 * big), fade=(0.82, 0.96), color=color, drag=2)
        s.throw("burst", 1, at, t, (0.5, 0.8), speed=(0, 0.5), size=(1.5 * big, 2.1 * big), fade=(0.55, 0.85), color=color)
    return do


def concrete():
    def do(s, at, t):
        dusty((178, 172, 162))(s, at, t)
        s.throw("chip", 7, at, t, (0.4, 0.8), speed=(2, 11), size=(0.15, 0.13), fade=(0, 0.05), color=(118, 114, 108), fall=55, spin=(-720, 720))
        s.throw("spark", 1, at, t, (0.08, 0.2), speed=(8, 22), size=(0.55, 0.12), fade=(0, 0.3), color=(255, 225, 160), to=(255, 120, 40), glow=1, along=True)
    return hits(wall((146, 142, 134), 2, 0.16, tiles=118), "hole_stone", 2.4, do, 21)


def metal():
    def do(s, at, t):
        s.light(at, t, 0.09, 1.5, (255, 200, 130), 0.9)
        s.throw("flash", 1, at, t, (0.05, 0.07), size=(1.0, 0.6), fade=(0.1, 1), color=(255, 210, 140), glow=1)
        s.throw("spark", 12, at, t, (0.12, 0.4), speed=(5, 28), size=(0.95, 0.15), fade=(0, 0.2), color=(255, 235, 170), to=(255, 120, 40), fall=70, glow=1, along=True)
        s.throw("burst", 1, at, t, (0.5, 0.8), size=(0.9, 1.26), fade=(0.3, 0.6), color=(95, 95, 98))
        s.throw("glow", 1, at, t, (0.8, 1.1), size=(0.32, 0.18), fade=(0.05, 1), color=(255, 190, 100), to=(255, 45, 8), glow=1)
    return hits(wall((92, 98, 108), 3, 0.07, tiles=150), "hole_metal", 1.8, do, 22)


def wood():
    def do(s, at, t):
        dusty((160, 128, 92), 0.75)(s, at, t)
        s.throw("splinter", 8, at, t, (0.4, 0.8), speed=(2, 10), size=(0.34, 0.28), fade=(0, 0.05), color=(150, 112, 72), fall=45, spin=(-640, 640))
    return hits(wall((132, 94, 58), 4, 0.12, planks=64), "hole_wood", 2.1, do, 23, True)


def glass():
    def do(s, at, t):
        s.throw("shard", 14, at, t, (0.5, 1.0), speed=(2, 11), size=(0.24, 0.18), fade=(0, 0.25), color=(215, 232, 255), fall=50, spin=(-760, 760), glow=0.35)
        s.throw("burst", 1, at, t, (0.5, 0.8), size=(0.9, 1.26), fade=(0.4, 0.7), color=(225, 230, 235))
    yy, xx = np.mgrid[0:H, 0:W]
    back = np.array([0.33, 0.47, 0.56]) * (0.75 + 0.35 * (1 - yy / H))[..., None] + (0.10 * np.exp(-((xx - yy * 0.8 - 70) / 26.0) ** 2))[..., None]
    return hits(back.astype(np.float32), "hole_glass", 3.6, do, 24)


def water():
    yy = np.mgrid[0:H, 0:W][0]
    back = np.where((yy > 158)[..., None], np.array([0.16, 0.30, 0.38]) * (0.7 + 0.6 * (yy / H))[..., None], np.array([0.42, 0.50, 0.57]) * (0.7 + 0.4 * yy / H)[..., None])
    s = Stage(back.astype(np.float32), 58, W / 2, 178, 25)
    for i, at in enumerate(((-1.5, 0.1), (1.35, 0.05), (0, -0.25))):
        t = 0.08 + i * 0.3
        s.throw("splash", 1, at, t, (0.7, 0.8), size=(3.4, 3.4), fade=(0, 0.2), color=(225, 238, 250), turn=False)
        s.throw("ring", 1, at, t, (0.7, 0.9), size=(0.2, 2.8), fade=(0.45, 1), color=(235, 245, 255), lie=0.22)
    return s


def grass():
    s = Stage(ground((120, 146, 170), (74, 88, 46), 6, 0.72), 58, W / 2, 180, 26)
    for i, at in enumerate(((-1.4, 0.0), (1.3, 0.05), (0.1, -0.2))):
        t = 0.08 + i * 0.3
        s.throw("puff", 1, at, t, (1.2, 2), speed=(0.8, 2), aim=90, spread=25, size=(1.1, 2.4), fade=(0.62, 0.9), color=(140, 118, 92), drag=2)
        s.throw("burst", 1, at, t, (0.5, 0.8), speed=(1, 2.5), aim=90, spread=20, size=(1.8, 2.5), fade=(0.08, 0.45), color=(120, 104, 78))
        s.throw("chip", 9, at, t, (0.4, 0.8), speed=(8, 16), aim=90, spread=24, size=(0.17, 0.13), fade=(0, 0.05), color=(88, 70, 50), fall=50, spin=(-500, 500))
        s.throw("leaf", 7, at, t, (0.8, 1.5), speed=(5, 10), aim=90, spread=40, size=(0.28, 0.24), fade=(0, 0.1), color=(104, 158, 64), fall=20, drag=2, spin=(-300, 300))
    return s


def flesh():
    s = Stage(wall((126, 128, 124), 7, 0.10), 78, W / 2, H / 2, 27)
    for i, at in enumerate(((-0.95, 0.25), (0.9, 0.35), (0, -0.35))):
        t = 0.08 + i * 0.3
        s.throw("blood", 1 + i % 2, at, t, (0.4, 0.6), speed=(0, 1), size=(1.4, 2.3), fade=(0, 0.25), color=(178, 18, 18))
        s.throw("puff", 1, at, t, (0.5, 0.7), size=(0.8, 1.3), fade=(0.7, 1), color=(150, 30, 28))
    return s


def blast():
    s = Stage(ground((58, 66, 82), (96, 88, 76), 9, 0.80), 13, W / 2, 190, 28)
    t, R = 0.15, 8.0
    s.light((0, 1.5), t, 0.45, 13, (255, 170, 90), 2.4)
    s.throw("ring", 1, (0, 0), t, (0.38, 0.38), size=(R * 0.2, R * 2.1), fade=(0.25, 1), color=(255, 236, 205), to=(190, 180, 168), glow=0.6, lie=0.2, turn=False)
    s.throw("burst", 8, (0, 0.3), t, (0.9, 1.6), speed=(R * 0.5, R * 1.1), aim=90, spread=88, size=(R * 0.45, R * 0.7), fade=(0.15, 0.6), color=(150, 140, 126), drag=4)
    s.throw("puff", 7, (0, 1), t + 0.1, (1.5, 2.2), speed=(4, 11), aim=90, spread=60, size=(R * 0.55, R * 1.1), fade=(0.1, 0.7), color=(70, 66, 62), to=(120, 116, 112), fall=-2.5, drag=0.8)
    s.throw("flash", 3, (0, 1.2), t, (0.12, 0.3), size=(R * 1.1, R * 1.5), fade=(0, 0.9), color=(255, 215, 150), to=(255, 110, 40), glow=1)
    s.throw("spark", 26, (0, 0.8), t, (0.5, 1.3), speed=(18, 46), aim=90, spread=85, size=(2.6, 0.4), color=(255, 200, 120), to=(255, 120, 40), fade=(0, 0.6), fall=50, drag=1.5, glow=1, along=True)
    s.throw("glow", 22, (0, 1), t, (1.1, 1.8), speed=(R * 0.35, R * 1.2), aim=90, spread=75, size=(0.6, 0.2), fade=(0, 1), color=(255, 205, 120), to=(255, 70, 15), fall=5, drag=2.2, glow=1)
    return s


PANELS = [("Rifle", rifle), ("Shotgun", shotgun), ("Upgraded gun", upgraded), ("Charge gun", charge),
          ("Concrete", concrete), ("Metal", metal), ("Wood", wood), ("Glass", glass),
          ("Water", water), ("Grass", grass), ("Bodies", flesh), ("Explosion", blast)]


def font(size):
    for path in ("/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf", "/usr/share/fonts/truetype/liberation/LiberationSans-Bold.ttf"):
        if os.path.exists(path):
            return ImageFont.truetype(path, size)
    return ImageFont.load_default()


def reel(i):
    name, make = PANELS[i]
    s, f, out = make(), font(15), []
    for k in range(FRAMES):
        im = Image.fromarray((s.frame(k / FPS) * 255).astype(np.uint8))
        d = ImageDraw.Draw(im)
        d.text((10, H - 25), name, font=f, fill=(255, 255, 255), stroke_width=2, stroke_fill=(0, 0, 0))
        out.append(np.asarray(im))
    return out


# THE DUST A BIG GUN RAISES (Player/MuzzleDust), with whoever fired it.
DW, DH, DPX, DFRAMES, DFPS = 520, 300, 30, 84, 20


def shooter(back, long, floor, crouched=False):
    """Somebody in black, side on, aiming to the right: the muzzle at 0."""
    im = Image.fromarray((np.clip(back, 0, 1) * 255).astype(np.uint8))
    k = 3
    im = im.resize((W * k, H * k), Image.BICUBIC)
    d = ImageDraw.Draw(im)
    cx, dark, mid = W / 2, (30, 32, 36), (44, 47, 52)
    def at(x, y):
        return ((cx + x * DPX) * k, (floor - y * DPX) * k)
    def limb(points, wide, c):
        d.line([at(*q) for q in points], fill=c, width=int(wide * DPX * k), joint="curve")
        for q in points:
            r = wide * DPX * k / 2
            p = at(*q)
            d.ellipse([p[0] - r, p[1] - r, p[0] + r, p[1] + r], fill=c)
    h = 4.25
    b = -long - 0.55                       # where the shoulder is
    limb([(b - 0.2, 2.35), (b + 0.45, 1.25), (b + 0.35, 0.12), (b + 0.7, 0.1)], 0.46, dark)
    limb([(b - 0.3, 2.35), (b - 0.75, 1.25), (b - 1.15, 0.12), (b - 0.8, 0.1)], 0.46, mid)
    limb([(b - 0.25, 2.5), (b, 3.75)], 0.95, dark)
    limb([(b + 0.1, 4.75), (b + 0.12, 4.85)], 0.72, mid)
    limb([(-long - 0.75, h - 0.02), (-long * 0.55, h)], 0.24, (22, 23, 26))
    limb([(-long * 0.6, h + 0.02), (0, h + 0.02)], 0.10, (22, 23, 26))
    limb([(b + 0.05, 3.95), (b + 0.35, 3.3), (b + 0.75, h - 0.2)], 0.34, mid)
    limb([(b + 0.2, 3.95), (b + 0.95, 3.45), (-long * 0.55, h - 0.12)], 0.34, dark)
    return np.asarray(im.resize((W, H), Image.LANCZOS)).astype(np.float32) / 255


def raised(s, t, power, level, color, grit, much, wet=False, low=0.2, size=1.0, height=4.25):
    """One shot's worth, as MuzzleDust.Shot has it. Returns the gun's level."""
    rng = s.rng
    fresh = max(1 - level / min(max(power * 1.5, 0.2), 1), 0)
    k = power * min((10 - height) / 6.5, 1) * fresh * much
    def some(n):
        return int(n) + (rng.random() < n % 1)
    for _ in range(some(9 * k)):
        s.throw("haze", 1, (rng.uniform(-6.5, 6.5), low), t, (0.9, 1.8) if wet else (2.6, 5), speed=(3, 9) if wet else (2, 8), aim=90, spread=48,
                size=(4.6, 10), fade=(0.83, 0.89), color=color, fall=5 if wet else -0.2, drag=1.5, spin=(-12, 12), ease=0.1)
    s.throw("haze", some(5 * k), (0, low), t, (0.5, 1.1), speed=(7, 17), aim=90, spread=84, size=(0.9, 4.2), fade=(0.66, 1), color=color, fall=9 if wet else 3, drag=5)
    for _ in range(some(9 * k)):
        s.throw("spark" if wet else "chip", 1, (rng.uniform(-6.5, 6.5), low), t, (0.3, 0.6), speed=(4, 12), aim=90, spread=24, size=(0.16, 0.12), fade=(0, 0.2), color=grit, fall=42)
    return level + min(power, 1.5) * 0.3 * fresh


def dust_scene(i):
    global W, H
    W, H = DW, DH
    floor, line = 246, 246 / 300
    title, power, times, style, look = [
        ("Sniper rifle, dry earth", 1.0, (0.3, 1.9, 3.3), (1.4, 1.6, 1.8, 6, 3, 0.4), ((152, 130, 102), (92, 72, 52), 1.1)),
        ("Machine gun, sand", 0.4, tuple(0.3 + 0.08 * n for n in range(28)), (1.15, 1.3, 0.9, 3, 0.45, 0.2), ((218, 200, 156), (196, 174, 124), 1.4)),
        ("Shotgun, indoors", 0.65, (0.3, 1.2, 2.1, 3.0), (1.35, 1.5, 0, 9, 3, 0.42), ((184, 179, 170), (118, 114, 108), 0.75)),
        ("Sniper rifle, in the rain", 1.0, (0.3, 1.9, 3.3), (1.4, 1.6, 1.8, 6, 3, 0.4), ((196, 206, 214), (225, 235, 245), 0.8)),
    ][i]
    if i == 2:
        back = wall((112, 110, 106), 31, 0.10, tiles=104)
        yy = np.mgrid[0:H, 0:W][0]
        back = np.where((yy > floor)[..., None], wall((84, 82, 80), 32, 0.16), back)
        back = np.where((yy < 14)[..., None], wall((70, 68, 66), 33, 0.12), back).astype(np.float32)
    else:
        sky, earth = [((150, 170, 190), (112, 94, 72)), ((172, 178, 178), (190, 170, 126)), None, ((86, 94, 104), (66, 62, 56))][i]
        back = ground(sky, earth, 30 + i, line)
    long = (2.3, 1.7, 1.6, 2.3)[i]
    s = Stage(shooter(back, long, floor), DPX, W / 2, floor, 60 + i)
    level, was = 0.0, 0.0
    size, jet, side, sparks, gas, thick = style
    for t in times:
        # (flash_of draws at 0, 0; the muzzle is up here.)
        n = len(s.bits)
        flash_of(s, t, size, jet, side, sparks if i != 1 else s.rng.integers(0, 4), gas if gas >= 1 else int(s.rng.random() < gas), thick)
        for b in s.bits[n:]:
            b["y"] += 4.27
        at, *rest = s.lights[-1]
        s.lights[-1] = ((at[0], 4.27), *rest)
        level = raised(s, t, power, level * math.exp(-0.5 * (t - was)), *look, wet=i == 3)
        was = t
        if i == 2:                          # and a little off the ceiling
            s.throw("haze", 1 + int(s.rng.random() < 0.4), (s.rng.uniform(-3, 3), 7.6), t, (2.6, 5), speed=(2, 8), aim=-90, spread=48, size=(4.6, 10), fade=(0.66, 0.8), color=look[0], fall=-0.2, drag=1.5, ease=0.1)
            s.throw("chip", 5, (0, 7.6), t, (0.4, 0.6), speed=(4, 9), aim=-90, spread=50, size=(0.14, 0.1), fade=(0, 0.2), color=look[1], fall=42)
    f, out, rng = font(17), [], np.random.default_rng(5)
    for k in range(DFRAMES):
        img = s.frame(k / DFPS)
        im = Image.fromarray((img * 255).astype(np.uint8))
        d = ImageDraw.Draw(im, "RGBA")
        if i == 3:
            for _ in range(70):
                x, y, n = rng.uniform(0, W), rng.uniform(-20, H), rng.uniform(14, 34)
                d.line([x, y, x - n * 0.06, y + n], fill=(200, 215, 230, 60), width=1)
        d.text((12, H - 29), title, font=f, fill=(255, 255, 255), stroke_width=2, stroke_fill=(0, 0, 0))
        out.append(np.asarray(im.convert("RGB")))
    return out


def dust(where):
    with multiprocessing.Pool(4) as pool:
        reels = pool.map(dust_scene, range(4), chunksize=1)
    pad = lambda a: np.pad(a, ((2, 2), (2, 2), (0, 0)), constant_values=14)
    frames = [Image.fromarray(np.vstack([np.hstack([pad(reels[r * 2 + c][k]) for c in range(2)]) for r in range(2)])) for k in range(DFRAMES)]
    os.makedirs(where, exist_ok=True)
    frames[46].save(os.path.join(where, "muzzle_dust.png"))
    gif(frames, os.path.join(where, "muzzle_dust.gif"), DFPS, 960)
    print("wrote muzzle_dust.gif and .png in", where)


def gif(frames, path, fps=FPS, wide=1040):
    # (ffmpeg keeps only what changes from frame to frame: a tenth the size.)
    with tempfile.TemporaryDirectory() as tmp:
        for k, f in enumerate(frames):
            f.save(os.path.join(tmp, "%03d.png" % k))
        subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-framerate", str(fps), "-i", os.path.join(tmp, "%03d.png"),
                        "-vf", "scale=%d:-1:flags=lanczos,split[a][b];[a]palettegen=stats_mode=full[p];[b][p]paletteuse=dither=none:diff_mode=rectangle" % wide,
                        path], check=True)


# When each panel is at its best, for the still.
BEST = (3, 3, 6, 28, 21, 19, 21, 21, 13, 14, 18, 14)


def main(where):
    with multiprocessing.Pool(3) as pool:
        reels = pool.map(reel, range(len(PANELS)), chunksize=1)

    def lay(pick):
        rows = []
        for r in range(3):
            rows.append(np.hstack([np.pad(reels[r * 4 + c][pick(r * 4 + c)], ((2, 2), (2, 2), (0, 0)), constant_values=14) for c in range(4)]))
        return Image.fromarray(np.vstack(rows))

    os.makedirs(where, exist_ok=True)
    lay(lambda i: BEST[i]).save(os.path.join(where, "weapon_effects.png"))
    frames = [lay(lambda i, k=k: k) for k in range(FRAMES)]
    gif(frames, os.path.join(where, "weapon_effects.gif"))
    print("wrote weapon_effects.gif and .png in", where)
    dust(where)
