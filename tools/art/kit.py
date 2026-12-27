"""tools/art/kit.py: the engine's plain HUD pictures: what an inventory, a bar or a line of
words is drawn on in any game, whatever its look: dark glass with a light edge.

    python3 tools/art/kit.py [folder]

writes assets/hud/kit.png (and <folder>/kit_look.png, all of it over snow and over dark) and
where each piece is into GlacierModules/HudKit.luau. Wants numpy and Pillow. Seconds.

Upload it (Studio: View > Asset Manager > Bulk Import) and put its id in HudKit.luau (SHEET).
The edges and the icons are white, for the game to tint; the glass stays dark whatever the tint.
"""
import math
import os
import re
import sys

import numpy as np
from PIL import Image, ImageChops, ImageDraw, ImageFilter

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
LUA = os.path.join(ROOT, "src/ReplicatedStorage/GlacierModules/HudKit.luau")
OUT = os.path.join(ROOT, "assets/hud/kit.png")
K = 4                      # drawn so many times as large
ICON = 96


# ---------------------------------------------------------------- the glass
def chamfer(w, h, cut, inset=0.0):
    """A box with its top left and bottom right corners cut off."""
    a, b, c, d = inset, inset, w - inset, h - inset
    k = max(cut - inset * 0.6, 0)
    return [(a + k, b), (c, b), (c, d - k), (c - k, d), (a, d), (a, b + k)]


def mask(w, h, poly):
    im = Image.new("L", (int(w * K), int(h * K)), 0)
    ImageDraw.Draw(im).polygon([(x * K, y * K) for x, y in poly], fill=255)
    return im


def ramp(w, h, fn):
    y, x = np.mgrid[0:h * K, 0:w * K].astype(np.float32)
    return np.clip(fn(x / (w * K), y / (h * K)), 0, 1)


def glass(w, h, cut, edge=2.0, body=0.62, lit=0.0):
    """Dark glass, a light edge brighter at the top, a sheen across it. `lit`: light of its
    own from below and round it (the one in your hands)."""
    room = 5 if lit else 0
    outer = mask(w, h, chamfer(w, h, cut, room))
    inner = mask(w, h, chamfer(w, h, cut, room + edge))
    o, i = np.asarray(outer, np.float32) / 255, np.asarray(inner, np.float32) / 255
    rim = np.clip(o - i, 0, 1)
    top = ramp(w, h, lambda x, y: 1 - 0.55 * y)
    sheen = ramp(w, h, lambda x, y: np.where((x + y * 0.7 > 0.30) & (x + y * 0.7 < 0.62), 0.05, 0.0) + 0.05 * (1 - y))
    glow = ramp(w, h, lambda x, y: lit * np.clip(y - 0.35, 0, 1) ** 1.6 * 1.6)
    shade = np.clip(0.07 + sheen + glow, 0, 1)
    alpha = i * np.clip(body + glow * 0.5, 0, 1)
    colour = i * shade + rim * (0.72 * top + (0.35 if lit else 0.0))
    a = np.clip(alpha * (1 - rim) + rim * (0.55 + 0.4 * top + (0.2 if lit else 0)), 0, 1)
    if lit:
        halo = np.asarray(outer.filter(ImageFilter.GaussianBlur(3.2 * K)), np.float32) / 255
        out = halo * (1 - o) * 0.75
        a = np.maximum(a, out)
        colour = np.where(o > 0.5, colour, 1.0)
    return grey(colour, a, w, h)


def grey(colour, a, w, h):
    c = (np.clip(colour, 0, 1) * 255).astype(np.uint8)
    im = Image.fromarray(np.dstack([c, c, c, (np.clip(a, 0, 1) * 255).astype(np.uint8)]), "RGBA")
    return small(im, w, h)


def small(im, w, h):
    """Shrunk with its colours weighed by how solid they are (no dark fringe)."""
    p = np.asarray(im, np.float32) / 255
    p[..., :3] *= p[..., 3:]
    planes = [Image.fromarray(p[..., i]).resize((w, h), Image.BOX) for i in range(4)]
    q = np.dstack([np.asarray(c) for c in planes])
    q[..., :3] /= np.maximum(q[..., 3:], 1e-4)
    q[..., :3][q[..., 3] < 1e-3] = 1
    return Image.fromarray((np.clip(q, 0, 1) * 255 + 0.5).astype(np.uint8), "RGBA")


def strip(w, h):
    """What words lie on: solid at the right, gone at the left, a light along its foot."""
    y, x = np.mgrid[0:h * K, 0:w * K].astype(np.float32)
    x, y = x / (w * K), y / (h * K)
    along = np.clip(x / 0.62, 0, 1) ** 1.3
    slant = x + (y - 0.5) * (h / w) * 0.55
    end = np.clip((0.985 - slant) * w * 0.9, 0, 1)
    body = along * end * np.clip(np.minimum(y, 1 - y) * h * 1.2, 0, 1)
    foot = ((y > 0.93) & (y < 0.965)).astype(np.float32) * along ** 1.6 * end
    line = foot * 0.7
    lip = np.clip(1 - np.abs(0.972 - slant) * w * 0.55, 0, 1) * end * (y > 0.05) * (y < 0.965)
    shade = 0.06 + 0.05 * (1 - y)
    a = np.maximum(body * 0.55, np.maximum(line * 0.9, lip * 0.9))
    colour = np.where(np.maximum(line, lip) > 0.02, np.maximum(line, lip) * 0.9 + 0.1, shade)
    return grey(colour, a, w, h)


def bar(w, h, fill):
    slant = h * 0.45
    poly = [(slant, 0), (w, 0), (w - slant, h), (0, h)]
    o = np.asarray(mask(w, h, poly), np.float32) / 255
    if fill:
        shade = ramp(w, h, lambda x, y: np.where(y < 0.42, 1.0, 0.78) - 0.1 * (y > 0.85))
        return grey(shade, o, w, h)
    e = 1.6
    i = np.asarray(mask(w, h, [(slant + e, e), (w - e * 1.8, e), (w - slant - e, h - e), (e * 1.8, h - e)]), np.float32) / 255
    rim = np.clip(o - i, 0, 1)
    return grey(i * 0.06 + rim * 0.75, i * 0.6 + rim * 0.7, w, h)


# ---------------------------------------------------------------- the icons
class Pen:
    """White shapes on a 96 px square, and holes in them."""

    def __init__(self):
        self.im = Image.new("L", (ICON * K, ICON * K), 0)
        self.d = ImageDraw.Draw(self.im)

    def poly(self, pts, on=True):
        self.d.polygon([(x * K, y * K) for x, y in pts], fill=255 if on else 0)

    def line(self, pts, w, on=True):
        f = 255 if on else 0
        self.d.line([(x * K, y * K) for x, y in pts], fill=f, width=int(w * K), joint="curve")
        for x, y in pts:
            self.disc(x, y, w / 2, on)

    def flat(self, pts, w, on=True):
        self.d.line([(x * K, y * K) for x, y in pts], fill=255 if on else 0, width=int(w * K))

    def disc(self, x, y, r, on=True, ry=None):
        ry = ry or r
        self.d.ellipse([(x - r) * K, (y - ry) * K, (x + r) * K, (y + ry) * K], fill=255 if on else 0)

    def ring(self, x, y, r, w, on=True):
        self.disc(x, y, r, on)
        self.disc(x, y, r - w, not on)

    def arc(self, x, y, r, w, a, b):
        self.d.arc([(x - r) * K, (y - r) * K, (x + r) * K, (y + r) * K], a, b, fill=255, width=int(w * K))

    def box(self, x0, y0, x1, y1, r=0, on=True):
        self.d.rounded_rectangle([x0 * K, y0 * K, x1 * K, y1 * K], radius=r * K, fill=255 if on else 0)

    def turn(self, deg):
        self.im = self.im.rotate(deg, Image.BICUBIC)
        self.d = ImageDraw.Draw(self.im)

    def out(self):
        """White, a touch greyer to its foot, on a soft dark edge so it reads over snow."""
        a = np.asarray(self.im, np.float32) / 255
        y = np.mgrid[0:ICON * K, 0:ICON * K][0].astype(np.float32) / (ICON * K)
        edge = np.asarray(self.im.filter(ImageFilter.MaxFilter(2 * K + 1)).filter(ImageFilter.GaussianBlur(1.6 * K)), np.float32) / 255
        colour = np.where(a > 0.02, a * (1.0 - 0.2 * y) + (1 - a) * 0.05, 0.05)
        return grey(colour, np.maximum(a, edge * 0.55), ICON, ICON)


def hand(p):
    for x, top in ((33, 27), (44, 19), (55, 21), (66, 29)):
        p.line([(x, 52), (x, top)], 9)
    p.poly([(28, 48), (70.5, 48), (70, 66), (62, 80), (40, 80), (31, 70)])
    p.line([(33, 66), (20, 52)], 9.5)


def pick(p):
    p.line([(26, 78), (62, 30)], 8)
    p.poly([(28, 26), (44, 15), (62, 17), (78, 32), (85, 52), (74, 42), (62, 34), (50, 27), (40, 25)])


def pistol(p):
    p.box(14, 28, 80, 45, 3)
    p.box(74, 24, 79, 30, 1)
    p.poly([(20, 44), (42, 44), (36, 76), (15, 76)])
    p.ring(47, 50, 9, 4)
    p.poly([(20, 30), (42, 30), (42, 43), (20, 43)])
    p.flat([(48, 36), (76, 36)], 2, False)


def rifle(p):
    p.box(8, 41, 90, 48, 1)
    p.box(28, 36, 62, 52, 2)
    p.poly([(4, 41), (28, 42), (28, 50), (20, 52), (4, 60)])
    p.poly([(47, 50), (58, 50), (62, 70), (52, 72)])
    p.poly([(33, 50), (41, 50), (38, 64), (30, 64)])
    p.box(74, 34, 78, 42)
    p.box(36, 30, 50, 34, 1)
    p.turn(22)


def shotgun(p):
    p.box(20, 38, 92, 43, 1)
    p.box(24, 45, 82, 50, 1)
    p.box(52, 43, 72, 53, 3)
    p.poly([(4, 48), (24, 38), (34, 38), (34, 51), (24, 52), (6, 62)])
    p.turn(22)


def sniper(p):
    p.box(6, 45, 94, 49, 1)
    p.box(26, 41, 60, 52, 2)
    p.poly([(2, 44), (26, 43), (26, 52), (14, 53), (2, 60)])
    p.box(32, 30, 58, 37, 3)
    p.box(36, 36, 40, 42)
    p.box(50, 36, 54, 42)
    p.poly([(40, 51), (50, 51), (50, 62), (42, 62)])
    p.box(88, 43, 95, 51, 1)
    p.turn(22)


def launcher(p):
    p.box(10, 38, 84, 52, 4)
    p.poly([(4, 33), (16, 38), (16, 52), (4, 57)])
    p.poly([(82, 34), (92, 41), (94, 45), (92, 49), (82, 56)])
    p.box(38, 50, 45, 68, 2)
    p.box(54, 50, 60, 62, 2)
    p.box(44, 30, 56, 38, 2)
    p.turn(22)


def knife(p):
    p.poly([(12, 44), (58, 40), (58, 54), (30, 54), (17, 50)])
    p.box(57, 34, 62, 60, 1)
    p.box(62, 41, 88, 53, 4)
    p.turn(-40)


def grenade(p):
    p.disc(46, 58, 24, True, 26)
    p.box(37, 21, 55, 35, 2)
    p.line([(54, 24), (70, 34), (72, 52)], 5)
    p.ring(29, 24, 10, 4)
    for y in (48, 60, 72):
        p.flat([(24, y), (68, y)], 2.2, False)
    for x in (38, 54):
        p.flat([(x, 38), (x, 84)], 2.2, False)


def shield(p):
    p.poly([(48, 12), (80, 22), (78, 50), (66, 70), (48, 84), (30, 70), (18, 50), (16, 22)])
    p.poly([(48, 21), (71, 28), (69, 49), (60, 64), (48, 74)], False)


def helmet(p):
    p.disc(48, 52, 32, True, 32)
    p.d.rectangle([0, 56 * K, ICON * K, ICON * K], fill=0)
    p.box(10, 53, 86, 62, 4)
    p.box(24, 62, 30, 78, 2)
    p.box(66, 62, 72, 78, 2)


def heart(p):
    p.disc(34, 36, 18)
    p.disc(62, 36, 18)
    p.poly([(18, 44), (78, 44), (48, 82)])


def torch(p):
    p.box(38, 42, 58, 86, 3)
    p.poly([(32, 28), (64, 28), (58, 44), (38, 44)])
    for a in (-34, 0, 34):
        c, s = math.sin(math.radians(a)), -math.cos(math.radians(a))
        p.line([(48 + c * 24, 40 + s * 24), (48 + c * 34, 40 + s * 34)], 5)
    p.disc(48, 58, 4, False)


def medkit(p):
    p.box(14, 30, 82, 78, 6)
    p.box(34, 18, 62, 32, 5)
    p.box(41, 25, 55, 32, 2, False)
    p.box(43, 39, 53, 69, 1, False)
    p.box(33, 49, 63, 59, 1, False)


def food(p):
    p.disc(37, 56, 21, True, 25)
    p.disc(59, 56, 21, True, 25)
    p.line([(48, 34), (52, 18)], 5)
    p.poly([(53, 26), (74, 12), (72, 30)])


def tool(p):
    p.line([(30, 74), (62, 38)], 12)
    p.disc(66, 32, 19)
    p.poly([(66, 32), (92, 24), (76, 4)], False)
    p.disc(30, 74, 9)
    p.disc(30, 74, 3.5, False)


def box(p):
    p.poly([(48, 10), (84, 28), (48, 46), (12, 28)])
    p.poly([(12, 34), (45, 51), (45, 88), (12, 70)])
    p.poly([(84, 34), (51, 51), (51, 88), (84, 70)])


def key(p):
    p.ring(32, 34, 20, 9)
    p.line([(45, 47), (78, 80)], 9)
    p.line([(66, 68), (76, 58)], 8)
    p.line([(76, 78), (84, 70)], 8)


def flask(p):
    p.box(30, 30, 66, 86, 7)
    p.box(35, 10, 61, 26, 4)
    p.ring(70, 54, 13, 5)
    p.box(30, 30, 66, 86, 7)
    p.box(30, 40, 66, 44, 0, False)
    p.box(30, 72, 66, 76, 0, False)


def dynamite(p):
    for x in (24, 41, 58):
        p.box(x, 34, x + 14, 86, 3)
    p.box(20, 52, 76, 64, 2)
    p.box(23, 56, 73, 60, 0, False)
    p.line([(48, 34), (50, 22), (62, 16)], 4)
    for a in range(0, 360, 60):
        p.line([(68, 14), (68 + 11 * math.cos(math.radians(a)), 14 + 11 * math.sin(math.radians(a)))], 3)


def sled(p):
    p.line([(10, 74), (72, 74), (84, 66), (84, 54)], 6)
    p.box(16, 52, 76, 60, 2)
    p.box(24, 58, 30, 74)
    p.box(60, 58, 66, 74)
    p.box(24, 28, 46, 50, 3)
    p.box(49, 36, 68, 50, 3)


def drone(p):
    p.box(32, 42, 64, 62, 6)
    for x in (18, 78):
        p.line([(48, 48), (x, 32)], 6)
        p.disc(x, 26, 17, True, 4)
        p.box(x - 3, 26, x + 3, 38, 1)
    p.disc(48, 52, 5, False)
    p.line([(40, 62), (36, 76)], 4)
    p.line([(56, 62), (60, 76)], 4)


def coin(p):
    p.disc(48, 48, 36)
    p.ring(48, 48, 29, 3, False)
    p.arc(48, 40, 12, 6.5, 90, 330)
    p.im = ImageChops.subtract(p.im, Image.new("L", p.im.size, 0))
    q = Pen()
    q.arc(48, 39.5, 11, 6, 100, 330)
    q.arc(48, 56.5, 11, 6, 280, 510)
    q.box(45.5, 22, 50.5, 74, 1)
    p.im = ImageChops.subtract(p.im, q.im)
    p.d = ImageDraw.Draw(p.im)


def gear(p):
    for i in range(8):
        a = math.radians(i * 45)
        p.flat([(48, 48), (48 + 39 * math.cos(a), 48 + 39 * math.sin(a))], 15)
    p.disc(48, 48, 29)
    p.disc(48, 48, 12, False)


def rebirth(p):
    p.arc(48, 48, 34, 10, -60, 100)
    p.arc(48, 48, 34, 10, 120, 280)
    for a in (100, 280):
        c, s = math.cos(math.radians(a)), math.sin(math.radians(a))
        x, y = 48 + 29 * c, 48 + 29 * s
        tx, ty = -s, c
        p.poly([(x + c * 15, y + s * 15), (x - c * 15, y - s * 15), (x + tx * 19, y + ty * 19)])
    p.disc(48, 48, 9)


def book(p):
    p.poly([(8, 24), (28, 18), (46, 26), (46, 80), (28, 72), (8, 78)])
    p.poly([(88, 24), (68, 18), (50, 26), (50, 80), (68, 72), (88, 78)])
    for y in (36, 48, 60):
        p.flat([(16, y), (38, y + 1)], 3, False)
        p.flat([(58, y + 1), (80, y)], 3, False)


def pin(p):
    p.disc(48, 36, 26)
    p.poly([(25, 48), (71, 48), (48, 88)])
    p.disc(48, 36, 10, False)


def star(p):
    pts = []
    for i in range(10):
        r = 40 if i % 2 == 0 else 17
        a = math.radians(-90 + i * 36)
        pts.append((48 + r * math.cos(a), 51 + r * math.sin(a)))
    p.poly(pts)


def lock(p):
    p.arc(48, 38, 19, 8, 180, 360)
    p.box(29, 36, 37, 50)
    p.box(59, 36, 67, 50)
    p.box(20, 46, 76, 84, 5)
    p.disc(48, 62, 6, False)
    p.box(45.5, 62, 50.5, 74, 1, False)


def check(p):
    p.line([(18, 52), (40, 72), (78, 26)], 12)


def arrow(p):
    p.poly([(48, 10), (82, 48), (62, 48), (62, 86), (34, 86), (34, 48), (14, 48)])


def flake(p):
    for i in range(6):
        a = math.radians(i * 60 + 30)
        c, s = math.cos(a), math.sin(a)
        p.line([(48, 48), (48 + 38 * c, 48 + 38 * s)], 5.5)
        for t in (-1, 1):
            b = a + t * math.radians(48)
            x, y = 48 + 22 * c, 48 + 22 * s
            p.line([(x, y), (x + 13 * math.cos(b), y + 13 * math.sin(b))], 4.5)


def flame(p):
    p.poly([(50, 8), (62, 26), (76, 44), (77, 62), (66, 80), (48, 87), (30, 80), (19, 63), (22, 44), (34, 48), (38, 28)])
    p.poly([(49, 46), (60, 60), (57, 74), (48, 79), (38, 74), (37, 60)], False)


def clock(p):
    p.ring(48, 48, 38, 8)
    p.line([(48, 48), (48, 26)], 6)
    p.line([(48, 48), (64, 56)], 6)


def cup(p):
    p.poly([(26, 14), (70, 14), (66, 44), (56, 56), (40, 56), (30, 44)])
    p.arc(24, 28, 14, 6, 80, 280)
    p.arc(72, 28, 14, 6, 260, 460)
    p.box(44, 54, 52, 72)
    p.box(30, 72, 66, 84, 2)


def bag(p):
    p.box(18, 32, 78, 86, 10)
    p.arc(48, 32, 18, 7, 180, 360)
    p.box(28, 56, 68, 60, 0, False)
    p.box(43, 52, 53, 66, 2, False)


ICONS = [hand, pick, pistol, rifle, shotgun, sniper, launcher, knife, grenade, shield,
         helmet, heart, torch, medkit, food, tool, box, key, flask, dynamite,
         sled, drone, coin, gear, rebirth, book, pin, star, lock, check,
         arrow, flake, flame, clock, cup, bag]
PLATES = {
    "strip": ((0, 0), lambda: strip(512, 96)),
    "panel": ((516, 0), lambda: glass(192, 128, 16, body=0.7)),
    "slot": ((712, 0), lambda: glass(128, 128, 14, body=0.7)),
    "slot_on": ((844, 0), lambda: glass(128, 128, 18, edge=3.2, body=0.76, lit=0.5)),
    "bar": ((0, 100), lambda: bar(256, 24, False)),
    "fill": ((0, 128), lambda: bar(256, 24, True)),
    "key": ((260, 100), lambda: glass(56, 56, 8, edge=2.4, body=0.8)),
}
# What stays as it is at the edges of a piece that is stretched: left, top, right, bottom.
SLICES = {"panel": (22, 22, 22, 22), "slot": (22, 22, 22, 22), "slot_on": (30, 30, 30, 30), "key": (14, 14, 14, 14),
          "bar": (16, 8, 16, 8), "fill": (16, 8, 16, 8)}


def main():
    sheet = Image.new("RGBA", (1024, 640), (255, 255, 255, 0))
    at = {}
    for name, (pos, make) in PLATES.items():
        im = make()
        sheet.paste(im, pos)
        at[name] = (*pos, *im.size)
    for i, fn in enumerate(ICONS):
        p = Pen()
        fn(p)
        pos = (i % 10 * 100, 160 + i // 10 * 100)
        sheet.paste(p.out(), pos)
        at["icon_" + fn.__name__] = (*pos, ICON, ICON)
    os.makedirs(os.path.dirname(OUT), exist_ok=True)
    sheet.save(OUT, optimize=True)
    lua = open(LUA).read()
    rows = "".join("\t%s = { %d, %d, %d, %d },\n" % (k, *v) for k, v in at.items())
    cuts = "".join("\t%s = { %d, %d, %d, %d },\n" % (k, *v) for k, v in SLICES.items())
    new = re.sub(r"(-- \(kit\.py writes from here\n).*?(-- to here\.\))",
                 lambda m: m.group(1) + "HudKit.PIECES = {\n" + rows + "}\nHudKit.SLICES = {\n" + cuts + "}\n" + m.group(2), lua, flags=re.S)
    open(LUA, "w").write(new)
    print("kit.png: %d pieces" % len(at))
    if len(sys.argv) > 1:
        look = Image.new("RGB", (1024, 1280), (226, 236, 244))
        look.paste((26, 34, 44), (0, 640, 1024, 1280))
        look.paste(sheet, (0, 0), sheet)
        look.paste(sheet, (0, 640), sheet)
        look.save(os.path.join(sys.argv[1], "kit_look.png"))


if __name__ == "__main__":
    main()
