#!/usr/bin/env python3
"""The abilities' pictures (GlacierModules.Abilities; docs/HUB.md): one sheet of
eight cells, four across, each a steel plate with its sign on it.

    python3 tools/make_ability_icons.py        -> assets/menu/abilities.png

Upload it as one image, and put its id in Abilities.SHEET. A new ability takes
the next cell: a function here, its number as `icon` there.
"""
import math
import os

from PIL import Image, ImageChops, ImageDraw, ImageFilter

CELL, ACROSS, DOWN, K = 256, 4, 2, 4        # K: drawn this many times larger
N = CELL * K
PALE, SHADE = (236, 244, 250), (150, 172, 190)


def mask():
    m = Image.new("L", (N, N), 0)
    return m, ImageDraw.Draw(m)


def pts(list_):
    return [(x * K, y * K) for x, y in list_]


def line(d, list_, w, fill=255):
    p = pts(list_)
    d.line(p, fill=fill, width=int(w * K), joint="curve")
    for x, y in (p[0], p[-1]):
        r = w * K / 2
        d.ellipse((x - r, y - r, x + r, y + r), fill=fill)


def disc(d, x, y, r, fill=255):
    d.ellipse(((x - r) * K, (y - r) * K, (x + r) * K, (y + r) * K), fill=fill)


def arc(x, y, r, a, b, n=40):
    return [(x + r * math.cos(math.radians(a + (b - a) * i / n)), y + r * math.sin(math.radians(a + (b - a) * i / n))) for i in range(n + 1)]


# ---- the signs: each draws white on black, about (128, 128) ----

def light_foot(d):
    """A boot, with a wing at its heel."""
    d.polygon(pts([(116, 62), (158, 62), (158, 124), (170, 140), (202, 152), (208, 176), (112, 176), (110, 150), (118, 128)]), fill=255)
    d.rectangle((110 * K, 182 * K, 210 * K, 192 * K), fill=255)
    line(d, [(122, 78), (152, 78)], 5, 0)
    line(d, [(126, 98), (152, 98)], 5, 0)
    for i, (y, x) in enumerate(((96, 40), (118, 50), (140, 62))):
        d.polygon(pts([(104, y + 8), (x + 22, y + 2), (x, y - 12), (x + 14, y + 12), (x + 40, y + 20), (104, y + 22)]), fill=255)


def long_wind(d):
    """Three gusts, curling over at the end."""
    line(d, [(50, 106)] + [(150, 106)] + arc(150, 84, 22, 90, -170), 13)
    line(d, [(44, 134)] + [(182, 134)] + arc(182, 112, 22, 90, -150), 13)
    line(d, [(62, 162)] + [(140, 162)] + arc(140, 182, 20, -90, 150), 13)


def deft_hands(d):
    """A magazine, and the way round to a full one."""
    d.polygon(pts([(108, 74), (148, 74), (146, 112), (154, 148), (166, 178), (128, 186), (114, 152), (108, 112)]), fill=255)
    for y, x0, x1 in ((98, 114, 142), (120, 115, 143), (142, 119, 148), (163, 126, 156)):
        line(d, [(x0, y), (x1, y - 2)], 5, 0)
    line(d, arc(130, 130, 78, 150, 262), 12)
    line(d, arc(130, 130, 78, -30, 82), 12)
    for a in (262, 82):
        x, y = 130 + 78 * math.cos(math.radians(a)), 130 + 78 * math.sin(math.radians(a))
        s = 1 if a == 262 else -1
        d.polygon(pts([(x + 26 * s, y - 2 * s), (x - 4 * s, y - 20 * s), (x - 4 * s, y + 18 * s)]), fill=255)


def deep_pockets(d):
    """A grenade, and one more."""
    disc(d, 112, 146, 42)
    d.rectangle((98 * K, 86 * K, 126 * K, 110 * K), fill=255)
    line(d, [(100, 86), (144, 82), (164, 122)], 9)
    line(d, arc(88, 92, 13, 0, 360), 6)
    for x in (92, 112, 132):
        line(d, [(x, 112), (x, 182)], 4, 0)
    for y in (130, 148, 166):
        line(d, [(72, y), (152, y)], 4, 0)
    line(d, [(188, 152), (188, 196)], 13)
    line(d, [(166, 174), (210, 174)], 13)


def head_start(d):
    """A stopwatch, already running."""
    line(d, arc(134, 140, 52, 0, 360), 13)
    d.rectangle((124 * K, 62 * K, 144 * K, 84 * K), fill=255)
    line(d, [(112, 62), (156, 62)], 11)
    line(d, [(178, 92), (188, 82)], 11)
    d.polygon(pts([(134, 140), (134, 104), (166, 128)]), fill=255)
    disc(d, 134, 140, 8)
    for y, x in ((114, 50), (138, 40), (162, 50)):
        line(d, [(x, y), (72, y)], 9)


def thick_skin(d):
    """A heart behind a plate."""
    d.polygon(pts([(128, 48), (196, 70), (192, 132), (168, 176), (128, 204), (88, 176), (64, 132), (60, 70)]), fill=255)
    d.polygon(pts([(128, 62), (182, 79), (179, 129), (158, 166), (128, 188), (98, 166), (77, 129), (74, 79)]), fill=0)
    disc(d, 111, 109, 20)
    disc(d, 145, 109, 20)
    d.polygon(pts([(94, 118), (162, 118), (128, 162)]), fill=255)


def scavenger(d):
    """A gun lying there, and its rounds coming up out of it."""
    for x, y in ((92, 104), (128, 84), (164, 104)):
        d.polygon(pts([(x - 11, y), (x - 9, y - 16), (x, y - 34), (x + 9, y - 16), (x + 11, y)]), fill=255)
        d.rectangle(((x - 11) * K, (y + 5) * K, (x + 11) * K, (y + 38) * K), fill=255)
        d.rectangle(((x - 14) * K, (y + 42) * K, (x + 14) * K, (y + 49) * K), fill=255)
    # The gun: stock, body, magazine, barrel.
    d.polygon(pts([(42, 170), (84, 166), (84, 180), (50, 194), (42, 194)]), fill=255)
    d.polygon(pts([(80, 164), (160, 164), (160, 182), (80, 182)]), fill=255)
    d.polygon(pts([(122, 182), (144, 182), (152, 212), (132, 216)]), fill=255)
    d.polygon(pts([(92, 182), (106, 182), (100, 204), (86, 204)]), fill=255)
    d.rectangle((160 * K, 167 * K, 214 * K, 175 * K), fill=255)
    d.rectangle((196 * K, 158 * K, 202 * K, 168 * K), fill=255)


SIGNS = [light_foot, long_wind, deft_hands, deep_pockets, head_start, thick_skin, scavenger]
TINTS = [(58, 128, 168), (58, 128, 168), (64, 132, 104), (150, 102, 46), (150, 102, 46), (136, 58, 52), (64, 132, 104)]
PLATE = [(128, 14), (222, 48), (226, 142), (192, 206), (128, 244), (64, 206), (30, 142), (34, 48)]


def shrink(list_, by):
    return [(128 + (x - 128) * by, 128 + (y - 128) * by) for x, y in list_]


def down(top, low):
    """A picture going from one colour to another, top to bottom."""
    strip = Image.new("RGB", (1, N))
    for y in range(N):
        t = y / (N - 1)
        strip.putpixel((0, y), tuple(int(a + (b - a) * t) for a, b in zip(top, low)))
    return strip.resize((N, N))


def cell(sign, tint):
    out = Image.new("RGBA", (N, N), (0, 0, 0, 0))
    rim, d = mask()
    d.polygon(pts(PLATE), fill=255)
    out.paste(down((206, 216, 224), (70, 80, 90)), (0, 0), rim)
    edge, d = mask()
    d.polygon(pts(shrink(PLATE, 0.945)), fill=255)
    out.paste((16, 20, 26), (0, 0), edge)
    inner, d = mask()
    d.polygon(pts(shrink(PLATE, 0.91)), fill=255)
    out.paste(down(tuple(int(c * 1.15) for c in tint), tuple(int(c * 0.28) for c in tint)), (0, 0), inner)
    # Light across its top left, as off steel.
    gloss, d = mask()
    d.polygon(pts([(0, 0), (190, 0), (60, 256), (0, 256)]), fill=34)
    out.paste((255, 255, 255), (0, 0), ImageChops.multiply(gloss, inner))

    s, d = mask()
    sign(d)
    small = s.resize((int(N * 0.86),) * 2, Image.LANCZOS)
    s = Image.new("L", (N, N), 0)
    s.paste(small, (int(N * 0.07), int(N * 0.07)))
    s = ImageChops.multiply(s, inner)
    shadow = ImageChops.offset(s, 0, 5 * K).filter(ImageFilter.GaussianBlur(5 * K))
    out.paste((0, 0, 0), (0, 0), ImageChops.multiply(shadow, inner).point(lambda v: int(v * 0.8)))
    out.paste(down(PALE, SHADE), (0, 0), s)
    return out.resize((CELL, CELL), Image.LANCZOS)


def main():
    here = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
    sheet = Image.new("RGBA", (CELL * ACROSS, CELL * DOWN), (0, 0, 0, 0))
    for i, (sign, tint) in enumerate(zip(SIGNS, TINTS)):
        sheet.paste(cell(sign, tint), (i % ACROSS * CELL, i // ACROSS * CELL))
    to = os.path.join(here, "assets", "menu")
    os.makedirs(to, exist_ok=True)
    sheet.save(os.path.join(to, "abilities.png"), optimize=True)
    print("assets/menu/abilities.png", sheet.size)


if __name__ == "__main__":
    main()
