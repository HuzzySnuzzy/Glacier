"""tools/art/holo.py: the hologram in the corner of the HUD (GlacierModules/HudHolo;
Multiplayer has it up): ammo and d-pad drawn in light, for any mode that wants a
clean one. One sheet, in greys the game colours.

    python3 tools/art/holo.py          (a few seconds)

writes assets/hud/holo.png and puts where everything is into GlacierModules/HoloImages
(between its two marks). Wants numpy, scipy and Pillow.

Upload it (Studio: View > Asset Manager > Bulk Import) and put its id in
HoloImages.SHEET.

Drawn flat, four times over and made smaller: LIGHT (lines, and a glow round them)
and SHADE, the dark film behind that lets it be read over snow. The abilities' signs
are those of tools/make_ability_icons.py."""
import math
import os
import sys

import numpy as np
from PIL import Image, ImageDraw
from scipy import ndimage

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
sys.path.insert(0, os.path.dirname(HERE))
import make_ability_icons as abilities        # noqa: E402

LUA = os.path.join(ROOT, "src/ReplicatedStorage/GlacierModules/HoloImages.luau")
OUT = os.path.join(ROOT, "assets/hud/holo.png")
K = 4                                          # drawn this many times larger
BODY = (1024, 560)
C = (774, 292)                                 # the ring's middle on the body
R0, R1, HALF = 122, 208, 36                    # a plate of it: from, to, degrees either side
CUT = 5                                        # what is left out between two plates, px
SLANT = 0.30                                   # how far things lean, across for up


class Pane:
    """Something to draw on: what is light, and what is only shade."""

    def __init__(self, w, h):
        self.w, self.h = w, h
        self.light = np.zeros((h * K, w * K), np.float32)
        self.shade = np.zeros((h * K, w * K), np.float32)

    def mask(self, draw):
        m = Image.new("L", (self.w * K, self.h * K), 0)
        draw(ImageDraw.Draw(m))
        return np.asarray(m, np.float32) / 255

    def lit(self, m, much=1.0):
        self.light = np.maximum(self.light, m * much)

    def dark(self, m, much):
        self.shade = np.maximum(self.shade, m * much)

    def glow(self, size, much):
        """The light there is, spread round itself."""
        self.light = np.minimum(self.light + ndimage.gaussian_filter(self.light, size * K) * much, 1)

    def picture(self):
        a = self.light + self.shade * (1 - self.light)
        c = np.where(a > 0, self.light / np.maximum(a, 1e-6), 1)
        # (Made smaller with the colour weighed by how much is there.)
        def small(x):
            return x.reshape(self.h, K, self.w, K).mean((1, 3))
        a1, ca = small(a), small(c * a)
        c1 = np.where(a1 > 1e-4, ca / np.maximum(a1, 1e-4), 1)
        g = (c1 * 255 + 0.5).astype(np.uint8)
        return Image.fromarray(np.dstack([g, g, g, (np.clip(a1, 0, 1) * 255 + 0.5).astype(np.uint8)]), "RGBA")


def k(p):
    return [(x * K, y * K) for x, y in p]


def polar(c, r, deg):
    """`deg` from the top, clockwise."""
    a = math.radians(deg)
    return c[0] + r * math.sin(a), c[1] - r * math.cos(a)


def bow(c, r, a, b, n=60):
    return [polar(c, r, a + (b - a) * i / n) for i in range(n + 1)]


def sector(c, r0, r1, mid, half, cut=0.0, chamfer=0.0):
    """A plate of a ring, its sides square to it by `cut`, its outer corners cut off."""
    a0 = half - math.degrees(cut / r0)
    a1 = half - math.degrees(cut / r1)
    ch = math.degrees(chamfer / r1)
    out = bow(c, r1, mid - a1 + ch, mid + a1 - ch)
    if chamfer:
        out.append(polar(c, r1 - chamfer, mid + a1))
    out += bow(c, r0, mid + a0, mid - a0)
    if chamfer:
        out.append(polar(c, r1 - chamfer, mid - a1))
    return out


def poly(pane, p, much=1.0, dark=0.0):
    m = pane.mask(lambda d: d.polygon(k(p), fill=255))
    if much:
        pane.lit(m, much)
    if dark:
        pane.dark(m, dark)
    return m


def stroke(pane, p, w, much=1.0, closed=False):
    p = list(p) + ([p[0], p[1]] if closed else [])
    pane.lit(pane.mask(lambda d: d.line(k(p), fill=255, width=max(int(w * K), 1), joint="curve")), much)


def band(pane, c, r, a, b, w, much=1.0):
    """Part of a ring, `w` thick about `r`, from `a` to `b` degrees."""
    n = max(int(abs(b - a)), 8)
    poly(pane, bow(c, r + w / 2, a, b, n) + bow(c, r - w / 2, b, a, n), much)


def fade(pane, m, x0, x1):
    """`m`, none of it at x0 and all at x1."""
    x = np.arange(pane.w * K, dtype=np.float32) / K
    return m * np.clip((x - x0) / (x1 - x0), 0, 1)[None, :]


# ---- what it is made of ----

PANEL = {"left": 34, "right": 560, "top": 176, "low": 408}


def body():
    p = Pane(*BODY)
    # The plates, unlit: a film, a fine edge, a brighter one outside.
    for mid in (0, 90, 180, 270):
        shape = sector(C, R0, R1, mid, 45, CUT, 16)
        poly(p, shape, 0.05, 0.50)
        stroke(p, shape, 1.6, 0.42, True)
        band(p, C, R1 - 1, mid - 24, mid + 24, 4, 0.85)
        # A nick at the inside, pointing at the middle.
        a, b, c = polar(C, R0 + 3, mid - 4), polar(C, R0 + 3, mid + 4), polar(C, R0 - 7, mid)
        poly(p, [a, b, c], 0.8)
    # The middle: a film, the track the lights go round on.
    m = p.mask(lambda d: d.ellipse(k([(C[0] - 112, C[1] - 112), (C[0] + 112, C[1] + 112)])[0] + k([(C[0] + 112, C[1] + 112)])[0], fill=255))
    p.dark(m, 0.42)
    band(p, C, 113, 0, 360, 1.6, 0.45)
    band(p, C, 84, 0, 360, 1.2, 0.30)
    # Outside: brackets at the corners of it.
    for a in (45, 135, 225, 315):
        band(p, C, 224, a - 13, a + 13, 2, 0.55)
        band(p, C, 231, a - 5, a + 5, 6, 0.9)
    # The pane the ammo stands in: leaning, open to the left, where it fades away.
    left, right, top, low = PANEL["left"], PANEL["right"], PANEL["top"], PANEL["low"]
    lean = (low - top) * SLANT
    shape = [(left + lean, top), (right - 8, top), (right - lean * 0.5, low), (left, low)]
    m = p.mask(lambda d: d.polygon(k(shape), fill=255))
    m = fade(p, m, left, left + 190)
    # (Not over the ring's own.)
    ring = p.mask(lambda d: d.ellipse(k([(C[0] - 236, C[1] - 236)])[0] + k([(C[0] + 236, C[1] + 236)])[0], fill=255))
    m = m * (1 - ring)
    p.dark(m, 0.46)
    p.lit(m, 0.035)
    # In it a net, hardly there.
    net = np.zeros_like(m)
    yy, xx = np.mgrid[0:p.h * K, 0:p.w * K].astype(np.float32) / K
    for i in range(3):
        a = math.radians(60 * i + 30)
        u = (xx * math.cos(a) + yy * math.sin(a)) % 22
        net = np.maximum(net, np.clip(1.1 - np.abs(u - 11), 0, 1))
    glowing = np.clip((yy - top) / (low - top), 0, 1) ** 1.6
    p.lit(net * m * glowing, 0.16)
    # Its lines: along the top, under the name; and along the bottom, on into the ring.
    m = p.mask(lambda d: d.line(k([(left + lean, top), (right - 2, top)]), fill=255, width=int(2 * K)))
    p.lit(fade(p, m * (1 - ring), left + 60, right - 60), 0.85)
    foot = [(left, low), (right + 26, low), (right + 52, low + 26), (C[0] - 150, low + 26)]
    m = p.mask(lambda d: d.line(k(foot), fill=255, width=int(2.6 * K), joint="curve"))
    p.lit(fade(p, m, left, left + 240), 0.95)
    poly(p, [(C[0] - 158, low + 20), (C[0] - 146, low + 20), (C[0] - 142, low + 32), (C[0] - 154, low + 32)], 1)
    # The mark at the start of the name's line.
    x = right - 60
    poly(p, [(x, top - 6), (x + 40, top - 6), (x + 38, top - 1), (x - 1.5, top - 1)], 0.95)
    # Between what is in the gun and what is left: a slash.
    poly(p, [(337, 226), (343, 226), (318, 352), (312, 352)], 0.62)
    # Down the left end of it: a fine scale.
    for i in range(9):
        y = low - 14 - i * 12
        x = left + (low - y) * SLANT + 58
        stroke(p, [(x, y), (x + (14 if i % 4 == 0 else 7), y)], 1.6, 0.45)
    p.glow(5, 0.55)
    return p.picture()


def plate():
    """The top one, lit; it is turned for the others."""
    pad = 22
    w, h = 304, 156
    c = (w / 2, pad + R1)
    p = Pane(w, h)
    shape = sector(c, R0, R1, 0, 45, CUT, 16)
    m = p.mask(lambda d: d.polygon(k(shape), fill=255))
    yy = np.mgrid[0:p.h * K, 0:p.w * K][0].astype(np.float32) / K
    p.lit(m * np.clip(1.05 - (yy - pad) / 120, 0.25, 1), 0.42)
    stroke(p, shape, 2.6, 1, True)
    band(p, c, R1 - 1, -26, 26, 7, 1)
    p.glow(8, 0.9)
    return p.picture(), (w / 2, pad)


def orbit():
    """The scale round all of it, that turns with you: north the arrow on it."""
    n, r = 372, 246
    s = (n - 12) / 2 / (r + 8)                 # (drawn smaller than it is shown)
    p, c = Pane(n, n), (n / 2, n / 2)
    for i in range(120):
        deg = i * 3
        long_ = 9 if i % 10 == 0 else (5.5 if i % 5 == 0 else 3)
        stroke(p, [polar(c, r * s, deg), polar(c, (r - long_ * 1.5) * s, deg)], 1.5 if i % 10 == 0 else 1.0, 0.8 if i % 10 == 0 else 0.4)
    for a in (90, 180, 270):
        band(p, c, (r + 4) * s, a - 7, a + 7, 1.8, 0.7)
    a, b, d = polar(c, (r + 8) * s, 0), polar(c, (r - 7) * s, -3.4), polar(c, (r - 7) * s, 3.4)
    poly(p, [a, b, d], 1)
    p.glow(2.5, 0.5)
    return p.picture(), 2 * n / 2 / s


def spin():
    """What goes round in the middle."""
    n = 208
    p, c = Pane(n, n), (n / 2, n / 2)
    for a, half in ((0, 46), (120, 46), (240, 46)):
        band(p, c, 94, a - half, a + half, 2, 0.85)
        band(p, c, 90, a - 12, a + 12, 5, 0.95)
    for a in (60, 180, 300):
        poly(p, [polar(c, 97, a), polar(c, 88, a - 5), polar(c, 88, a + 5)], 0.9)
    p.glow(4, 0.6)
    return p.picture()


def halo():
    n = 128
    y, x = np.mgrid[0:n, 0:n].astype(np.float32) - (n - 1) / 2
    r = np.hypot(x, y) / (n / 2)
    a = np.clip(1 - r, 0, 1) ** 1.8
    g = np.full((n, n), 255, np.uint8)
    return Image.fromarray(np.dstack([g, g, g, (a * 255).astype(np.uint8)]), "RGBA")


def tick():
    w, h = 40, 32
    p = Pane(w, h)
    poly(p, [(9, 9), (31, 9), (29, 23), (11, 23)], 1)
    p.glow(3, 0.8)
    return p.picture()


def seg():
    """One of the lights that stand for the magazine."""
    w, h = 44, 44
    p = Pane(w, h)
    lean = 22 * SLANT
    poly(p, [(12 + lean, 11), (28 + lean, 11), (28, 33), (12, 33)], 1)
    p.glow(3, 0.7)
    return p.picture()


def sweep():
    """A line of light that goes over it now and then."""
    w, h = 256, 40
    y, x = np.mgrid[0:h, 0:w].astype(np.float32)
    a = np.clip(1 - np.abs(y - 28) / 1.6, 0, 1) * 0.9 + np.clip(y / 28, 0, 1) ** 3 * (y < 28) * 0.32
    a = a * np.clip(x / 70, 0, 1) * np.clip((w - 1 - x) / 70, 0, 1)
    g = np.full((h, w), 255, np.uint8)
    return Image.fromarray(np.dstack([g, g, g, (np.clip(a, 0, 1) * 255).astype(np.uint8)]), "RGBA")


# ---- the icons, 256 across as make_ability_icons has them ----
line, disc, arc, pts, AK = abilities.line, abilities.disc, abilities.arc, abilities.pts, abilities.K


def box(d, x0, y0, x1, y1, fill=255):
    d.rectangle((x0 * AK, y0 * AK, x1 * AK, y1 * AK), fill=fill)


def scores(d):
    """A table of who is where."""
    for i, (y, w) in enumerate(((58, 150), (112, 112), (166, 78))):
        d.polygon(pts([(40, y), (66, y), (58, y + 34), (32, y + 34)]), fill=255)
        d.polygon(pts([(80, y), (80 + w, y), (72 + w, y + 34), (72, y + 34)]), fill=255)


def person(d):
    """Somebody, seen from outside."""
    disc(d, 128, 92, 27)
    d.polygon(pts([(80, 186), (84, 152), (104, 132), (152, 132), (172, 152), (176, 186)]), fill=255)
    for x, y, sx, sy in ((36, 46, 1, 1), (220, 46, -1, 1), (36, 210, 1, -1), (220, 210, -1, -1)):
        line(d, [(x + 34 * sx, y), (x, y), (x, y + 34 * sy)], 12)


def drop(d):
    """A gun, and down."""
    d.polygon(pts([(30, 66), (74, 62), (74, 80), (42, 96), (30, 96)]), fill=255)
    d.polygon(pts([(70, 58), (164, 58), (164, 84), (70, 84)]), fill=255)
    d.polygon(pts([(120, 84), (146, 84), (154, 118), (130, 122)]), fill=255)
    d.polygon(pts([(84, 84), (102, 84), (94, 112), (76, 112)]), fill=255)
    box(d, 164, 62, 228, 72)
    line(d, [(128, 142), (128, 196)], 15)
    line(d, [(98, 176), (128, 206), (158, 176)], 15)


def classes(d):
    """What you go in with: cards of it, one before the other."""
    line(d, [(92, 40), (212, 40), (212, 164)], 11)
    line(d, [(66, 66), (186, 66), (186, 190)], 11)
    box(d, 36, 88, 164, 218)
    d.polygon(pts([(52, 128), (76, 126), (76, 136), (58, 146), (52, 146)]), fill=0)
    box(d, 74, 122, 122, 138, 0)
    box(d, 122, 125, 150, 131, 0)
    d.polygon(pts([(98, 138), (112, 138), (116, 156), (103, 158)]), fill=0)
    box(d, 54, 178, 146, 186, 0)
    box(d, 54, 194, 116, 202, 0)


def bomb(d):
    """Three sticks, a clock on them, its wires."""
    for x in (62, 106, 150):
        d.rounded_rectangle((x * AK, 86 * AK, (x + 38) * AK, 214 * AK), 9 * AK, fill=255)
    box(d, 48, 118, 202, 182, 0)
    box(d, 56, 126, 194, 174)
    for x in (72, 98, 134, 160):
        box(d, x, 136, x + 16, 164, 0)
    for y in (144, 154):
        box(d, 122, y - 3, 127, y + 3, 0)
    line(d, [(81, 88), (81, 60), (124, 44), (168, 60), (168, 88)], 9)


ICONS = [("scores", scores), ("person", person), ("drop", drop), ("classes", classes), ("bomb", bomb)]
ICONS += [(f.__name__, f) for f in abilities.SIGNS]


def icon(sign, size=96, pad=5):
    s, d = abilities.mask()
    sign(d)
    m = np.asarray(s, np.float32) / 255
    # (As large as it goes, whatever room it was drawn with.)
    ys, xs = np.nonzero(m > 0.02)
    m = m[ys.min():ys.max() + 1, xs.min():xs.max() + 1]
    n = max(m.shape)
    sq = np.zeros((n, n), np.float32)
    y, x = (n - m.shape[0]) // 2, (n - m.shape[1]) // 2
    sq[y:y + m.shape[0], x:x + m.shape[1]] = m
    inner = size - 2 * pad
    small = np.asarray(Image.fromarray((sq * 255).astype(np.uint8)).resize((inner, inner), Image.LANCZOS), np.float32) / 255
    a = np.zeros((size, size), np.float32)
    a[pad:pad + inner, pad:pad + inner] = small
    a = np.minimum(a + ndimage.gaussian_filter(a, 2.4) * 0.35, 1)
    g = np.full((size, size), 255, np.uint8)
    return Image.fromarray(np.dstack([g, g, g, (a * 255).astype(np.uint8)]), "RGBA")


def main():
    sheet = Image.new("RGBA", (1024, 1024), (255, 255, 255, 0))
    at = {}

    def put(name, image, x, y):
        assert x + image.width <= 1024 and y + image.height <= 1024, name
        sheet.paste(image, (x, y))
        at[name] = (x, y, image.width, image.height)

    put("body", body(), 0, 0)
    orb, across = orbit()
    put("orbit", orb, 0, 562)
    lit, _ = plate()
    put("plate", lit, 374, 562)
    put("spin", spin(), 680, 562)
    put("halo", halo(), 890, 562)
    put("sweep", sweep(), 374, 722)
    put("tick", tick(), 634, 772 - 50)
    put("seg", seg(), 890, 700)
    for i, (name, sign) in enumerate(ICONS):
        put("icon_" + name, icon(sign), 374 + i % 6 * 100, 776 + i // 6 * 100)
    os.makedirs(os.path.dirname(OUT), exist_ok=True)
    sheet.save(OUT, optimize=True)

    lines = ["HoloImages.PIECES = {"]
    for name, (x, y, w, h) in at.items():
        lines.append("\t%s = { %d, %d, %d, %d }," % (name, x, y, w, h))
    lines.append("}")
    lines.append("-- On the body, in its px: the ring's middle, how far out its plates are (their top")
    lines.append("-- edge, and the icon on one), the lights, how wide the scale round it all is.")
    lines.append("HoloImages.RING = { x = %d, y = %d, plate = %.1f, icon = %d, ticks = %d, orbit = %.1f }" % (C[0], C[1], R1 + 22 - lit.height / 2, (R0 + R1) // 2, 100, across))
    if os.path.exists(LUA):
        s = open(LUA).read()
        a, b = s.index("-- (holo.py writes from here"), s.index("-- (to here)")
        s = s[:s.index("\n", a) + 1] + "\n".join(lines) + "\n" + s[b:]
        open(LUA, "w").write(s)
    print("assets/hud/holo.png", os.path.getsize(OUT) // 1024, "KB")
    print("\n".join(lines))


if __name__ == "__main__":
    main()
