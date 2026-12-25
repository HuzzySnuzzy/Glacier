"""tools/art/medals.py: the medals (GlacierModules/Medals has what each is for; Player/
MedalStrip moves them across the screen), struck out of metal and frozen over: a coin
for a way of killing, a hexagon for several at once, a scalloped seal for a streak, an
octagon for a turn of events, a shield for an objective, an arch for the undead. What it
is worth is in what it is made of: iron, copper, silver, gold, and ice.

    python3 tools/art/medals.py [--draft] [folder]     (two minutes; a draft, a quarter of one)

writes assets/hud/medals.png (a draft into <folder>). Wants Blender as a package (bpy),
numpy, scipy, shapely and Pillow.

Upload it (Studio: View > Asset Manager > Bulk Import) and put its id in
ReplicatedStorage/GlacierModules/MedalImages.SHEET.

Sheets of 36, six across, 170 px each, in Medals.List's order: medals.png, medals2.png.
--sheet 2 draws that one only."""
import math
import os
import re
import sys

import numpy as np
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
sys.path[:0] = [HERE, os.path.join(HERE, "key")]
import bpy  # noqa: E402,I001
from mathutils import Matrix  # noqa: E402
from shapely import affinity as A  # noqa: E402
from shapely.geometry import LineString, Point, Polygon, box as rect  # noqa: E402
from shapely.ops import unary_union  # noqa: E402

import kit as K  # noqa: E402
from dial import blur, flat, srgb  # noqa: E402

CELL, ACROSS, SHEET = 170, 6, 36
HALF = 1.16                    # a cell, from its middle to its edge
LUA = open(os.path.join(ROOT, "src/ReplicatedStorage/GlacierModules/Medals.luau")).read()


# ---------------------------------------------------------------- shapes, flat
def ln(points, w, cap="round", join="round"):
    return LineString(points).buffer(w / 2, cap_style=cap, join_style=join)


def pg(points):
    return Polygon(points).buffer(0)


def ci(x, y, r):
    return Point(x, y).buffer(r, 32)


def curve(x, y, r, a, b, n=28):
    return [(x + r * math.cos(math.radians(a + (b - a) * i / n)), y + r * math.sin(math.radians(a + (b - a) * i / n))) for i in range(n + 1)]


def arc(x, y, r, a, b, w, cap="round"):
    return ln(curve(x, y, r, a, b), w, cap)


def turn(g, deg, at=(0, 0)):
    return A.rotate(g, deg, origin=at)


def mv(g, x=0, y=0, k=1.0):
    return A.translate(A.scale(g, k, k, origin=(0, 0)), x, y)


def al(*g):
    return unary_union([q for q in g if q is not None])


def ring(r0, r1):
    return ci(0, 0, r1).difference(ci(0, 0, r0))


def star(n, r, inner, spin=90):
    return pg([(math.cos(math.radians(spin + 180 * i / n)) * (r if i % 2 == 0 else inner), math.sin(math.radians(spin + 180 * i / n)) * (r if i % 2 == 0 else inner)) for i in range(2 * n)])


def flake(r, w, arms=((0.45, 0.30), (0.72, 0.22)), n=6):
    one = [ln([(0, 0), (0, r)], w)]
    for at, long in arms:
        for s in (-1, 1):
            one.append(ln([(0, at * r), (s * long * r * 0.87, at * r + long * r * 0.6)], w * 0.85))
    return al(*[turn(g, 360 / n * i) for i in range(n) for g in one])


def head(tip, back, w):
    """An arrow's head: at `tip`, coming from `back`."""
    dx, dy = tip[0] - back[0], tip[1] - back[1]
    d = math.hypot(dx, dy)
    dx, dy = dx / d, dy / d
    return pg([tip, (tip[0] - dx * w - dy * w * 0.72, tip[1] - dy * w + dx * w * 0.72), (tip[0] - dx * w + dy * w * 0.72, tip[1] - dy * w - dx * w * 0.72)])


def round_(h=0.9, w=0.24):
    """A cartridge, standing: its middle at 0."""
    a, b = w / 2, h / 2
    nose = [(a * math.cos(t) ** 0.8, b * 0.28 + (b * 0.72) * math.sin(t)) for t in np.linspace(0, math.pi / 2 - 0.001, 12)]
    tip = nose + [(-x, y) for x, y in reversed(nose)]
    return al(pg(tip), pg([(-a, b * 0.16), (a, b * 0.16), (a * 1.12, b * 0.02), (a * 1.12, -b * 0.78), (-a * 1.12, -b * 0.78), (-a * 1.12, b * 0.02)]),
              rect(-a * 1.2, -b, a * 1.2, -b * 0.88))


def rounds(n):
    if n == 1:
        return round_()
    step, w = {2: (0.36, 0.25), 3: (0.32, 0.23), 4: (0.27, 0.19), 5: (0.235, 0.165)}[n]
    out = []
    for i in range(n):
        k = i - (n - 1) / 2
        out.append(turn(mv(round_(0.98 - 0.05 * abs(k) * (n > 2), w), k * step, -0.045 * k * k), -k * (22 / n)))
    return al(*out)


def heart(k=1.0):
    p = []
    for i in range(80):
        t = 2 * math.pi * i / 80
        p.append((0.034 * 16 * math.sin(t) ** 3 * k, 0.034 * (13 * math.cos(t) - 5 * math.cos(2 * t) - 2 * math.cos(3 * t) - math.cos(4 * t)) * k + 0.05))
    return pg(p)


def stone(w=0.5, h=0.75):
    """A headstone, its foot at 0."""
    r = w / 2
    return al(rect(-r, 0, r, h - r), ci(0, h - r, r))


def crest(w, h, tip=0.36):
    """A shield, its middle at 0."""
    p = [(-w, h), (0, h * 1.10), (w, h)]
    for t in np.linspace(0, 1, 16):
        p.append((w * math.cos(t * math.pi / 2) ** 0.75, h * (1 - 0.62) - t * h * (2 - 0.62) * (0.7 + 0.3 * t)))
    q = p + [(-x, y) for x, y in reversed(p[3:])]
    return pg(q)


# ---------------------------------------------------------------- the signs
def headshot():
    man = al(ci(0, 0.13, 0.22), pg([(-0.10, 0), (0.10, 0), (0.10, -0.14), (0.36, -0.24), (0.42, -0.42), (-0.42, -0.42), (-0.36, -0.24), (-0.10, -0.14)]))
    aim = al(*[turn(rect(-0.045, 0.40, 0.045, 0.66), 90 * i) for i in (0, 1, 3)], *[arc(0, 0, 0.53, 22 + 90 * i, 68 + 90 * i, 0.075) for i in range(4)])
    return al(man, aim.difference(man.buffer(0.05)))


def longshot():
    b = turn(round_(0.86, 0.30), -90)
    return al(mv(b, 0.16, 0), *[rect(-0.62 + d, y - 0.035, -0.34 + d * 0.3, y + 0.035) for y, d in ((0.12, 0.10), (0, 0.0), (-0.12, 0.10))],
              ln([(-0.42, 0.40), (0.0, 0.52), (0.42, 0.40)], 0.055), ln([(-0.42, -0.40), (0.0, -0.52), (0.42, -0.40)], 0.055))


def melee():
    knife = al(pg([(-0.10, -0.06), (0.10, -0.06), (0.10, 0.44), (0, 0.72), (-0.06, 0.58), (-0.10, 0.44)]).difference(ln([(0.03, 0.04), (0.03, 0.40)], 0.035)),
               rect(-0.21, -0.15, 0.21, -0.07), pg([(-0.075, -0.16), (0.075, -0.16), (0.095, -0.54), (-0.095, -0.54)]).difference(al(rect(-0.2, -0.27, 0.2, -0.235), rect(-0.2, -0.38, 0.2, -0.345))),
               rect(-0.12, -0.64, 0.12, -0.555))
    return al(turn(mv(knife, 0, -0.02), -42), mv(flake(0.17, 0.035, ((0.6, 0.34),)), -0.38, 0.36), mv(flake(0.12, 0.03, ((0.6, 0.34),)), 0.42, -0.34))


def thinice():
    crack = al(ln([(0.02, 0.60), (-0.09, 0.27), (0.10, 0.10), (-0.07, -0.13), (0.05, -0.30), (0, -0.62)], 0.075, "flat", "mitre"),
               ln([(0.10, 0.10), (0.30, 0.19), (0.38, 0.12)], 0.05, "flat", "mitre"), ln([(-0.07, -0.13), (-0.26, -0.06), (-0.33, 0.06)], 0.05, "flat", "mitre"))
    return heart(1.08).difference(crack)


def blast():
    q = [(math.radians(90 + 22.5 * i), (0.68, 0.33, 0.50, 0.30)[i % 4]) for i in range(16)]
    return pg([(r * math.cos(a), r * math.sin(a)) for a, r in q]).difference(ci(0, 0, 0.17)).union(ci(0, 0, 0.085))


def peaks():
    return pg([(-0.66, -0.36), (-0.30, 0.22), (-0.18, 0.06), (0.10, 0.56), (0.66, -0.36)])


def avalanche():
    snow = pg([(-0.10, 0.20), (0.10, 0.56), (0.33, 0.18), (0.22, 0.09), (0.14, 0.18), (0.06, 0.05), (-0.02, 0.17)])
    seam = snow.buffer(0.035).difference(snow.buffer(-0.002))
    slide = al(*[ci(x, y, r) for x, y, r in ((-0.44, -0.36, 0.17), (-0.18, -0.44, 0.20), (0.12, -0.40, 0.17), (0.38, -0.44, 0.19), (0.58, -0.36, 0.12), (-0.62, -0.42, 0.10))])
    return al(peaks().difference(seam).difference(slide.buffer(0.045)), slide, ci(-0.52, -0.04, 0.055), ci(0.56, 0.02, 0.05), ci(-0.60, -0.16, 0.035))


def streak5():
    return flake(0.64, 0.085)


def blizzard():
    def gust(y, x0, x1, r, up):
        s = 1 if up else -1
        return al(ln([(x0, y), (x1, y)], 0.085), arc(x1, y + s * r, r, -90 * s, 150 * s, 0.085))
    return al(gust(0.10, -0.60, 0.22, 0.20, True), gust(-0.10, -0.46, 0.38, 0.17, False), gust(0.29, -0.40, -0.12, 0.13, True), gust(-0.29, -0.58, -0.10, 0.13, False),
              mv(flake(0.13, 0.03, ((0.6, 0.34),)), 0.50, 0.44), mv(flake(0.11, 0.028, ((0.6, 0.34),)), -0.50, -0.50))


def whiteout():
    arm = []
    for i in range(3):
        p = [((0.12 + 0.52 * t) * math.cos(math.radians(120 * i + 235 * t)), (0.12 + 0.52 * t) * math.sin(math.radians(120 * i + 235 * t))) for t in np.linspace(0, 1, 40)]
        w = [0.10 + 0.06 * math.sin(math.pi * t) - 0.05 * t for t in np.linspace(0, 1, 40)]
        arm.append(al(*[ln(p[k:k + 2], w[k]) for k in range(39)]))
    return al(*arm, ci(0, 0, 0.13)).difference(ci(0, 0, 0.055))


def iceage():
    skull = al(ci(0, 0.32, 0.28), pg([(-0.29, 0.30), (0.29, 0.30), (0.17, -0.12), (-0.17, -0.12)]))
    ears = al(*[pg([(s * 0.27, 0.40), (s * 0.46, 0.40), (s * 0.50, 0.20), (s * 0.40, 0.08), (s * 0.26, 0.14)]).buffer(0.02) for s in (-1, 1)],
              *[pg([(x - 0.07, 0.56), (x + 0.07, 0.56), (x * 1.5, 0.74 - abs(x) * 0.5)]) for x in (-0.13, 0, 0.13)])
    trunk = al(*[ln([(0, 0.0 - 0.07 * i), (0, -0.07 - 0.07 * i)], 0.20 - 0.013 * i) for i in range(9)])
    tusks = al(*[A.scale(al(*[ln(curve(0.37, -0.10, 0.24, 160 + 14 * i, 174 + 14 * i, 4), 0.125 - 0.007 * i) for i in range(14)]), s, 1, origin=(0, 0)) for s in (-1, 1)])
    eyes = al(*[ci(s * 0.12, 0.17, 0.035) for s in (-1, 1)])
    body = al(skull, trunk).difference(eyes)
    return al(ears.difference(skull.buffer(0.035)), body.difference(tusks.buffer(0.03)), tusks)


def zero():
    """A thermometer with nothing left in it."""
    x = -0.24
    glass = al(ln([(x, 0.54), (x, -0.30)], 0.26), ci(x, -0.42, 0.21))
    bore = al(ln([(x, 0.54), (x, -0.30)], 0.13), ci(x, -0.42, 0.145))
    left = al(ci(x, -0.42, 0.095))
    marks = al(*[ln([(x + 0.20, 0.50 - 0.16 * i), (x + (0.36 if i % 2 == 0 else 0.29), 0.50 - 0.16 * i)], 0.07) for i in range(4)])
    return al(glass.difference(bore), left, marks, mv(flake(0.27, 0.078, ((0.58, 0.36),)), 0.31, -0.25))


def nuclear():
    """The trefoil, and winter between its blades."""
    blades = al(*[turn(pg([(0, 0)] + curve(0, 0, 0.64, 62, 118, 16)), 120 * i) for i in range(3)]).difference(ci(0, 0, 0.21))
    arm = al(ln([(0, 0.24), (0, 0.62)], 0.075), *[ln([(0, a), (s * 0.13, a + 0.11)], 0.066) for a in (0.32, 0.46) for s in (-1, 1)])
    return al(blades, ci(0, 0, 0.125), *[turn(arm, 60 + 120 * i) for i in range(3)])


def endless():
    """Round and round, with snow in it."""
    p = []
    for k in range(97):
        t = 2 * math.pi * k / 96
        d = 1 + math.sin(t) ** 2
        p.append((0.66 * math.cos(t) / d, 0.92 * math.sin(t) * math.cos(t) / d))
    loop = ln(p, 0.125)
    gap = ln([(-0.12, 0.13), (0.12, -0.13)], 0.20, cap="flat")
    under = loop.difference(gap)
    over = ln([(-0.17, -0.20), (0.17, 0.20)], 0.001)
    return al(under, loop.intersection(over.buffer(0.066)), mv(flake(0.155, 0.064, ()), -0.385, 0), mv(flake(0.155, 0.064, ()), 0.385, 0),
              mv(flake(0.21, 0.072, ((0.62, 0.36),)), 0, 0.47), mv(flake(0.21, 0.072, ((0.62, 0.36),)), 0, -0.47))


def first():
    one = pg([(-0.05, 0.50), (0.12, 0.50), (0.12, -0.30), (0.24, -0.30), (0.24, -0.44), (-0.22, -0.44), (-0.22, -0.30), (-0.07, -0.30), (-0.07, 0.26), (-0.22, 0.18), (-0.22, 0.34)])
    leaves = []
    for s in (-1, 1):
        for i in range(6):
            a = math.radians(-70 + 25 * i)
            x, y = 0.55 * math.cos(a), 0.55 * math.sin(a)
            leaf = A.scale(ci(0, 0, 0.115), 0.45, 1)
            leaves.append(A.scale(mv(turn(leaf, math.degrees(a) + 28), x, y), s, 1, origin=(0, 0)))
    return al(one, *leaves)


def payback():
    out = []
    for i in range(2):
        a = al(arc(0, 0, 0.45, 25, 158, 0.125, "flat"), head((0.45 * math.cos(math.radians(4)) + 0.02, 0.45 * math.sin(math.radians(4)) - 0.06), (0.45 * math.cos(math.radians(32)), 0.45 * math.sin(math.radians(32))), 0.27))
        out.append(turn(a, 180 * i))
    return al(*out, star(4, 0.21, 0.075))


def comeback():
    return al(ln([(-0.34, 0.42), (-0.34, -0.10)], 0.15, "flat"), arc(0, -0.10, 0.34, 180, 360, 0.15, "flat"), ln([(0.34, -0.11), (0.34, 0.18)], 0.15, "flat"), head((0.34, 0.62), (0.34, 0.1), 0.36))


def meltdown():
    top = mv(flake(0.50, 0.075), 0, 0.16).intersection(rect(-1, -0.02, 1, 1))

    def drop(x, y, r):
        return al(ci(x, y, r), pg([(x - r * 0.9, y + r * 0.42), (x + r * 0.9, y + r * 0.42), (x, y + r * 2.3)]))
    return al(top, ln([(-0.46, -0.06), (0.46, -0.06)], 0.075), drop(-0.28, -0.34, 0.085), drop(0.02, -0.48, 0.115), drop(0.30, -0.32, 0.075))


def defender():
    s = crest(0.44, 0.52)
    return al(s.difference(s.buffer(-0.085)), s.buffer(-0.15).intersection(rect(-1, -1, 0, 1)), star(5, 0.0001, 0.00005))


def assault():
    wall = al(*[rect(0.10, y, 0.27, y + h) for y, h in ((0.30, 0.26), (-0.56, 0.26))], turn(rect(0.40, 0.18, 0.54, 0.32), 28, (0.47, 0.25)), turn(rect(0.42, -0.36, 0.53, -0.24), 50, (0.47, -0.3)))
    return al(wall, rect(-0.58, -0.085, 0.20, 0.085), head((0.60, 0), (0, 0), 0.36), rect(-0.50, 0.19, -0.14, 0.25), rect(-0.50, -0.25, -0.14, -0.19))


def sticks():
    s = al(*[rect(-0.36 + 0.245 * i, -0.40, -0.36 + 0.245 * i + 0.215, 0.20).buffer(0.012) for i in range(3)])
    clock = rect(-0.24, -0.23, 0.24, 0.05)
    return al(s.difference(clock.buffer(0.045)), clock.difference(al(rect(-0.165, -0.15, -0.03, -0.03), rect(0.03, -0.15, 0.165, -0.03))))


def planted():
    return mv(al(sticks(), ln([(-0.25, 0.20), (-0.25, 0.38), (0.02, 0.50), (0.24, 0.36), (0.40, 0.48)], 0.055), mv(star(8, 0.17, 0.07), 0.45, 0.52)), -0.02, -0.04)


def defused():
    cut = al(ln([(-0.25, 0.20), (-0.25, 0.40), (-0.12, 0.46)], 0.055), ln([(0.25, 0.20), (0.25, 0.32), (0.17, 0.42)], 0.055))
    tick = ln([(-0.26, -0.12), (-0.04, -0.36), (0.42, 0.24)], 0.15, "flat", "mitre")
    return al(mv(al(sticks(), cut), 0, 0.02).difference(tick.buffer(0.055)), tick)


def captured():
    top, low = [], []
    for t in np.linspace(0, 1, 20):
        x = -0.24 + 0.78 * t
        wave = 0.07 * math.sin(t * 2 * math.pi)
        top.append((x, 0.50 + wave))
        low.append((x, 0.02 + wave))
    return al(rect(-0.36, -0.58, -0.27, 0.62), ci(-0.315, 0.64, 0.07), pg(top + low[::-1]).difference(mv(star(5, 0.17, 0.07), 0.13, 0.26)), rect(-0.50, -0.62, -0.13, -0.53))


def clutch():
    crown = pg([(-0.50, -0.18), (-0.58, 0.30), (-0.28, 0.06), (0, 0.48), (0.28, 0.06), (0.58, 0.30), (0.50, -0.18)])
    return al(crown.difference(mv(star(4, 0.13, 0.05), 0, 0.02)), rect(-0.50, -0.40, 0.50, -0.25), ci(0, 0.55, 0.075), ci(-0.60, 0.37, 0.06), ci(0.60, 0.37, 0.06))


def final():
    aim = al(ring(0.50, 0.58).difference(al(*[turn(rect(-0.10, 0.3, 0.10, 0.8), 90 * i) for i in range(4)])), *[turn(pg([(-0.055, 0.68), (0.055, 0.68), (0, 0.42)]), 90 * i) for i in range(4)])
    return al(aim, star(5, 0.37, 0.155))


def carrier():
    case = al(rect(-0.50, -0.40, 0.50, 0.24).buffer(0.03), al(rect(-0.18, 0.24, 0.18, 0.44).buffer(0.02)).difference(rect(-0.11, 0.2, 0.11, 0.37)))
    slash = ln([(-0.56, 0.54), (0.56, -0.54)], 0.12, "flat")
    return al(case.difference(al(rect(-0.6, -0.08, 0.6, -0.035), slash.buffer(0.055))), slash)


def pileup():
    a, b, c = mv(turn(stone(0.42, 0.66), 14), -0.36, -0.40), mv(turn(stone(0.42, 0.66), -14), 0.36, -0.40), mv(stone(0.50, 0.86), 0, -0.44)
    c = c.difference(al(rect(-0.13, 0.12, 0.13, 0.17), rect(-0.13, 0.02, 0.13, 0.07)))
    return al(al(a, b).difference(c.convex_hull.buffer(0.05)), c, rect(-0.66, -0.52, 0.66, -0.43))


def landslide():
    slope = pg([(-0.62, 0.36), (0.62, -0.44), (-0.62, -0.44)])

    def rock(x, y, r, s):
        return mv(turn(pg([(math.cos(math.radians(60 * i + (i * 37 + s) % 25)) * r * (1 - ((i * 7 + s) % 5) * 0.05), math.sin(math.radians(60 * i + (i * 37 + s) % 25)) * r) for i in range(6)]), s), x, y)
    rocks = al(rock(-0.28, 0.40, 0.15, 3), rock(0.08, 0.26, 0.20, 11), rock(0.47, 0.02, 0.17, 7), rock(-0.02, 0.60, 0.08, 5), rock(0.42, 0.38, 0.09, 9))
    return al(slope.difference(rocks.buffer(0.05)).difference(al(*[ln([(-0.7 + 0.20 * i, 0.16 - 0.18 * i), (0.7 + 0.20 * i, -0.75 - 0.18 * i)], 0.045) for i in range(2)])), rocks)


def wipeout():
    body = pg([(-0.64, -0.42), (0.64, -0.42)] + curve(0.34, -0.42, 0.30, 0, 0, 1) + [(0.40, -0.30)] + curve(0.12, 0.10, 0.44, -62, -200, 20)[::-1][:0] + [(0.18, -0.28), (-0.02, -0.12), (-0.08, 0.10), (0.02, 0.30), (0.22, 0.34), (0.38, 0.20), (0.34, 0.02), (0.56, 0.20), (0.50, 0.46), (0.20, 0.62), (-0.16, 0.54), (-0.42, 0.24), (-0.54, -0.12)]).buffer(0.03).buffer(-0.02)
    foam = al(ci(0.42, 0.02, 0.05), ci(0.60, 0.06, 0.045), ci(0.24, 0.02, 0.04), ci(0.62, 0.36, 0.05))
    lines = al(ln([(-0.40, -0.26), (-0.34, 0.06), (-0.16, 0.34), (0.10, 0.47)], 0.045), ln([(-0.20, -0.28), (-0.20, 0.02)], 0.04))
    return al(body.difference(lines), foam)


def lifeline():
    beat = ln([(-0.75, -0.02), (-0.24, -0.02), (-0.13, 0.20), (0.02, -0.26), (0.15, 0.10), (0.21, -0.02), (0.75, -0.02)], 0.075, "flat", "mitre")
    return heart(1.10).difference(beat)


def untouched():
    gem = pg([(-0.36, 0.44), (0.36, 0.44), (0.60, 0.12), (0, -0.60), (-0.60, 0.12)])
    cuts = al(ln([(-0.7, 0.12), (0.7, 0.12)], 0.045), ln([(-0.21, 0.12), (0, -0.62)], 0.045), ln([(0.21, 0.12), (0, -0.62)], 0.045), ln([(-0.36, 0.46), (-0.21, 0.12), (0, 0.46), (0.21, 0.12), (0.36, 0.46)], 0.045))
    return gem.difference(cuts)


def held():
    bars = al(*[rect(-0.46 + 0.27 * i, -0.46, -0.46 + 0.27 * i + 0.115, 0.46) for i in range(4)])
    cross = ln([(-0.62, -0.30), (0.62, 0.30)], 0.125, "flat")
    return al(bars.difference(cross.buffer(0.05)), cross)


def power():
    return pg([(0.10, 0.68), (-0.36, -0.08), (-0.06, -0.08), (-0.14, -0.68), (0.38, 0.14), (0.06, 0.14), (0.26, 0.68)])


def last():
    s = mv(stone(0.64, 0.92), 0, -0.42)
    one = pg([(-0.02, 0.32), (0.09, 0.32), (0.09, -0.16), (-0.03, -0.16), (-0.03, 0.16), (-0.13, 0.10), (-0.13, 0.22)])
    return al(s.difference(one), rect(-0.60, -0.54, 0.60, -0.42), pg([(-0.60, -0.44), (-0.48, -0.20), (-0.42, -0.44)]), pg([(0.60, -0.44), (0.52, -0.24), (0.42, -0.44)]))


def exterminator():
    axe = al(rect(-0.05, -0.66, 0.05, 0.50), pg([(-0.05, 0.36), (-0.05, 0.56), (0.08, 0.56), (0.32, 0.50), (0.54, 0.28), (0.30, 0.38)]), pg([(-0.05, 0.36), (-0.05, 0.56), (-0.24, 0.52), (-0.24, 0.40)]),
             pg([(-0.05, -0.62), (0.05, -0.62), (0, -0.78)]))
    a = turn(axe, 38)
    b = A.scale(a, -1, 1, origin=(0, 0))
    return mv(al(a.difference(b.buffer(0.05).intersection(rect(-0.3, -0.3, 0.3, 0.3))), b), 0, 0.02, 0.92)


def sharpshooter():
    holes = al(ci(0.02, 0.07, 0.055), ci(-0.08, -0.06, 0.055), ci(0.09, -0.05, 0.055))
    return al(ring(0.52, 0.62), ring(0.30, 0.41), ci(0, 0, 0.21).difference(holes), *[turn(rect(-0.04, 0.60, 0.04, 0.72), 90 * i) for i in range(4)])


SIGNS = dict(headshot=headshot, longshot=longshot, melee=melee, thinice=thinice, blast=blast,
             double=lambda: rounds(2), triple=lambda: rounds(3), quad=lambda: rounds(4), penta=lambda: rounds(5), avalanche=avalanche,
             streak5=streak5, streak10=blizzard, streak15=whiteout, streak20=iceage, streak25=zero, streak30=nuclear, streak31=endless,
             first=first, payback=payback, comeback=comeback, meltdown=meltdown,
             defender=defender, assault=assault, planted=planted, defused=defused, captured=captured, clutch=clutch, final=final, carrier=carrier,
             pileup=pileup, landslide=landslide, wipeout=wipeout, lifeline=lifeline, untouched=untouched, rounds=held, power=power,
             last=last, exterminator=exterminator, sharpshooter=sharpshooter)


# ---------------------------------------------------------------- what they are on
def base(family):
    if family == "kill":
        return ci(0, 0, 0.88)
    if family == "multi":
        return pg([(0.93 * math.cos(math.radians(30 + 60 * i)), 0.93 * math.sin(math.radians(30 + 60 * i))) for i in range(6)]).buffer(-0.07).buffer(0.07)
    if family == "streak":
        return pg([((0.87 + 0.045 * math.cos(math.radians(16 * a))) * math.cos(math.radians(a)), (0.87 + 0.045 * math.cos(math.radians(16 * a))) * math.sin(math.radians(a))) for a in np.arange(0, 360, 1.5)])
    if family == "turn":
        return pg([(0.93 * math.cos(math.radians(22.5 + 45 * i)), 0.93 * math.sin(math.radians(22.5 + 45 * i))) for i in range(8)]).buffer(-0.04).buffer(0.04)
    if family == "goal":
        return mv(crest(0.82, 0.84), 0, 0.02).buffer(-0.05).buffer(0.05)
    arch = al(ci(0, 0.10, 0.80), pg([(-0.80, 0.10), (0.80, 0.10), (0.74, -0.62), (0, -0.98), (-0.74, -0.62)]))
    return arch.buffer(-0.05).buffer(0.05)


SIZE = dict(kill=0.98, multi=0.96, streak=0.98, turn=0.98, goal=0.88, dead=0.94)
SIT = dict(goal=0.10, dead=0.03)
METALS = {      # rim, sign: colour, rough; the ground behind the sign
    1: (("#76828f", 0.34), ("#e4ecf3", 0.26), "#10151d"),
    2: (("#c06a36", 0.30), ("#ffcfa6", 0.24), "#1c0d0a"),
    3: (("#c3d3e3", 0.20), ("#fafdff", 0.16), "#0a1c3c"),
    4: (("#f2a01e", 0.24), ("#ffe69a", 0.20), "#241204"),
    5: (("#58c8ff", 0.14), ("#eefbff", 0.12), "#03183a"),
    6: (("#33205e", 0.16), ("#f1e2ff", 0.12), "#0b0418"),
}
GLOW = {5: ("#2fa8ff", "#0a66c8", "#bfeaff"), 6: ("#8a3dff", "#5a16c8", "#dcb8ff")}      # rim, ground, sign
SHARDS = {1: (0, 0), 2: (0, 0), 3: (7, 0.26), 4: (11, 0.33), 5: (17, 0.42), 6: (21, 0.46)}


def plate(g, deep, m, parent, y, bevel):
    g = g.buffer(-bevel, join_style="mitre", mitre_limit=1.6)
    for one in getattr(g, "geoms", [g]):
        if one.is_empty or one.area < 1e-4:
            continue
        one = one.simplify(0.0015)
        flat([list(one.exterior.coords)[:-1]] + [list(h.coords)[:-1] for h in one.interiors], deep, m, parent, (0, y, 0), bevel)


def sky():
    """What the metal has to shine with: the same from wherever a medal is."""
    w = bpy.data.worlds.new("sky")
    bpy.context.scene.world = w
    w.use_nodes = True
    n, l = w.node_tree.nodes, w.node_tree.links
    tc, sep, ramp = n.new("ShaderNodeTexCoord"), n.new("ShaderNodeSeparateXYZ"), n.new("ShaderNodeValToRGB")
    l.new(tc.outputs["Generated"], sep.inputs[0])
    mr = n.new("ShaderNodeMapRange")
    mr.inputs[1].default_value, mr.inputs[2].default_value = -1, 1
    l.new(sep.outputs[2], mr.inputs[0])
    l.new(mr.outputs[0], ramp.inputs[0])
    e = ramp.color_ramp.elements
    e[0].position, e[0].color = 0.0, (0.02, 0.03, 0.06, 1)
    e[1].position, e[1].color = 1.0, (0.75, 0.9, 1.0, 1)
    for at, c in ((0.36, (0.05, 0.08, 0.14, 1)), (0.46, (0.55, 0.42, 0.34, 1)), (0.50, (0.16, 0.22, 0.32, 1)), (0.62, (0.35, 0.5, 0.7, 1)), (0.74, (1.6, 1.8, 2.0, 1)), (0.82, (0.4, 0.55, 0.8, 1))):
        q = e.new(at)
        q.color = c
    l.new(ramp.outputs[0], n["Background"].inputs[0])
    n["Background"].inputs[1].default_value = 0.85


def medal(i, name, family, tier, rows):
    at = i % SHEET
    x, z = (at % ACROSS - (ACROSS - 1) / 2) * 2 * HALF, ((rows - 1) / 2 - at // ACROSS) * 2 * HALF
    e = K.empty(None, (x, 0, z), (-7, 0, 6))
    (rim, rr), (sign, sr), ground = METALS[tier]
    hard = K.mat("rim%d" % tier, rim, rr, 1.0, wear=0.10 if tier < 5 else 0, bump=0.05, bump_scale=22, emit=GLOW[tier][0] if tier >= 5 else None, strength=0.35 if tier == 5 else 0.09)
    field = K.mat("field%d" % tier, ground, 0.50, 0.15, bump=0.14, bump_scale=9, emit=GLOW[tier][1] if tier >= 5 else None, strength=0.10 if tier == 5 else 0.03)
    bright = K.mat("sign%d" % tier, sign, sr, 0.85, emit=GLOW[tier][2] if tier >= 5 else sign, strength=0.45 if tier >= 5 else 0.20)
    b = base(family)
    plate(b, 0.10, hard, e, 0.05, 0.045)
    inner = b.buffer(-0.135)
    plate(b.difference(inner), 0.10, hard, e, -0.055, 0.035)
    plate(inner.buffer(0.02), 0.03, field, e, -0.042, 0.004)
    plate(inner.buffer(-0.035).difference(inner.buffer(-0.062)), 0.03, hard, e, -0.056, 0.006)
    s = mv(SIGNS[name](), 0, SIT.get(family, 0), SIZE[family])
    plate(s, 0.055, bright, e, -0.085, 0.022)
    # The ice it has grown: out from behind it.
    count, long = SHARDS[tier]
    q = np.random.RandomState(40 + i)
    m = K.ice("black", "#2a0a6e", "#c79bff", 0.34) if tier == 6 else K.ice(glow=0.30)
    for k in range(count):
        a = 360 / count * (k + q.uniform(-0.28, 0.28)) + 90
        r = (0.60 + 0.06 * q.rand())
        h = min(long * q.uniform(0.62, 1.0) + 0.24, 1.13 - r)      # (not into the next one's cell)
        o = K.shard((0, 0, 0), h, h * q.uniform(0.15, 0.22), (0, 0), int(q.randint(1 << 30)), m)
        o.parent = e
        t = math.radians(a)
        o.matrix_basis = Matrix.Translation((r * math.cos(t), 0.10, r * math.sin(t))) @ Matrix.Rotation(math.pi / 2 - t, 4, "Y") @ Matrix.Rotation(math.radians(q.uniform(-10, 10)), 4, "X")


def listed():
    """The medals, in the module's order: { id, family, tier }."""
    body = LUA[LUA.index("Medals.List = {"):]
    body = body[:body.index("\n}\n")]
    return [(a, b, int(c)) for a, b, c in re.findall(r'id = "(\w+)".*?family = "(\w+)".*?tier = (\d)', body)]


def main():
    args = [a for a in sys.argv[1:] if a != "--draft"]
    draft = "--draft" in sys.argv
    only = None
    if "--sheet" in args:
        k = args.index("--sheet")
        only = int(args[k + 1])
        del args[k:k + 2]
    tmp = args[0] if args else os.path.join(ROOT, "out")
    os.makedirs(tmp, exist_ok=True)
    all_ = listed()
    assert set(a for a, _, _ in all_) == set(SIGNS), "the signs and Medals.List differ"
    for page in range((len(all_) - 1) // SHEET + 1):
        if only in (None, page + 1):
            sheet(page, all_, tmp, draft)


def sheet(page, all_, tmp, draft):
    some = list(enumerate(all_))[page * SHEET:(page + 1) * SHEET]
    rows = (len(some) - 1) // ACROSS + 1
    K.clear()
    sky()
    for i, (name, family, tier) in some:
        medal(i, name, family, tier, rows)
    K.sun((52, 0, -28), 2.6, "#fff2e0", 6)
    K.sun((70, 0, 60), 1.1, "#7fc4ff", 10)
    cam = K.camera((0, -30, 0), (0, 0, 0))
    cam.data.type, cam.data.ortho_scale = "ORTHO", ACROSS * 2 * HALF
    side, high = CELL * ACROSS, CELL * rows
    k = 1 if draft else 2
    col, _ = K.render(side * k, high * k, 20 if draft else 72, tmp + "/_")
    a = np.clip(col[..., 3], 0, 1)
    rgb = srgb(col[..., :3] / np.maximum(a, 1e-4)[..., None])
    rgb = np.clip((rgb - 0.5) * 1.08 + 0.52, 0, 1)
    shade = np.clip(blur(a, 3.0 * k) * 0.75, 0, 1)      # (so it stands off a bright sky)
    whole = a + shade * (1 - a)
    rgb = np.where(whole[..., None] > 1e-4, rgb * (a / np.maximum(whole, 1e-4))[..., None], 0)
    im = Image.fromarray((np.clip(np.dstack([rgb, whole]), 0, 1) * 255 + 0.5).astype(np.uint8), "RGBA").resize((side, high), Image.LANCZOS)
    # Nothing of one in the next one's cell.
    px = np.array(im)
    px[np.arange(high) % CELL == 0] = 0
    px[:, np.arange(side) % CELL == 0] = 0
    name = "medals%s.png" % (page + 1 if page else "")
    out = os.path.join(tmp, name) if draft else os.path.join(ROOT, "assets/hud", name)
    Image.fromarray(px).save(out, optimize=True)
    print("wrote", out)


if __name__ == "__main__":
    main()
