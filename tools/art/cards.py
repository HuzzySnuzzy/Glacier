"""tools/art/cards.py: the cards' pictures (GlacierModules.CardSettings has the
cards, CardImages where each is; docs/CARDS.md). A small scene for each, built of what the
game's thumbnails are (key/kit.py), in a frame by its rarity; and the one back
they all have.

    python3 tools/art/cards.py scenes <folder> [--draft] [id ...]
        renders the scenes there, some seconds each: <folder>/<id>.png, and
        Back.png. (Wants Blender as a package, numpy, scipy and Pillow: as
        key_art.py.)
    python3 tools/art/cards.py sheets <folder>
        frames them: assets/cards/cards_1.png and cards_2.png, five across and
        three down, in CardSettings' order and the back after the last; and
        <folder>/board.png, all of them on one page. (numpy and Pillow.)

Upload the two sheets as images and put their ids in CardImages.SHEETS. A card
has no words on it: the game writes its name on the plate.

No blood, nothing gory, no gun at the viewer (Roblox looks at every picture),
and nothing off a playing card or a casino: no suits, dice, reels or chips."""
import math
import os
import random
import re
import sys

import numpy as np
from PIL import Image, ImageDraw, ImageFont

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
SETTINGS = open(os.path.join(ROOT, "src/ReplicatedStorage/GlacierModules/CardSettings.luau")).read()
CARDS = re.findall(r'\{ id = "(\w+)", rarity = "(\w+)", name = "([^"]+)"', SETTINGS)
RARITY = {m[0]: (tuple(int(v) for v in m[1:]), i) for i, m in
          enumerate(re.findall(r'\{ id = "(\w+)", name = "\w+", [^{}]*colour = \{ (\d+), (\d+), (\d+) \}', SETTINGS))}
W, H, ACROSS, DOWN, SHEET = 204, 341, 5, 3, 1024
PIC = (8, 8, 188, 277)              # where its picture is on a card: x, y, wide, high
PLATE = (14, 283, 176, 46)          # and the plate its name goes on
UP = 2                              # scenes are rendered this much larger


def hexof(c):
    return "#%02x%02x%02x" % tuple(c)


# ================================================================ the scenes
def scenes(out, draft, only):
    sys.path[:0] = [HERE, os.path.join(HERE, "key")]
    import key_art as A
    import kit as K
    from mathutils import Euler, Matrix, Vector
    w, h = (int(PIC[2] * UP), int(PIC[3] * UP)) if not draft else (PIC[2], PIC[3])
    spp = 34 if not draft else 14
    ICE, WARM = "#4fc0ff", "#ff9a42"

    def mats():
        return dict(gold=K.mat("gold", "#e0a12e", 0.24, 1.0, wear=0.25, coat=0.3), brass=K.mat("brass", "#c08a35", 0.26, 1.0, wear=0.2),
                    copper=K.mat("copper", "#b4623a", 0.3, 1.0, wear=0.2), steel=K.mat("steel", "#8f98a4", 0.3, 0.95, wear=0.35),
                    dark=K.mat("dark2", "#1c2026", 0.55, 0.3, wear=0.3), wood=K.mat("wood", "#7a5432", 0.8, wear=0.5, bump=0.5, bump_scale=6),
                    snow=K.mat("heap", "#e6f1fb", 0.7, bump=0.8, bump_scale=4), olive=K.mat("olive", "#56603e", 0.6, 0.2, wear=0.45, bump=0.15))

    def stage(glow, rim=ICE, key="#fff0dc", world="#23456a", snow=0.5, ground=True, power=1.0, at=3.0):
        K.clear()
        K.SNOW[0] = snow
        K.world(world, 0.45)
        if ground:
            K.ground(60, 130, 0.35, 5, lambda x, y: max(0, y - 9) * 0.12)
        K.area((-5, -8, at + 5), (0, 0, at), 3.5, 900 * power, key)
        K.area((5.5, 4, at + 3), (0, 0, at), 3, 1300 * power, glow)
        K.area((-5.5, 4, at + 2), (0, 0, at), 3, 1100 * power, rim)
        return mats()

    def coin(m, at, rot, r=0.8, parent=None, half=None):
        """A coin of the glacier's: a rim, and a snow crystal on it. half: only that side of it (1, -1)."""
        e = K.empty(parent, at, rot)
        parts = [K.cyl(r, 0.16 * r, m, e, bevel=0.02, n=64), K.ring(r * 0.93, 0.05 * r, m, e, (0, 0, 0.09 * r), squash=(1, 1, 0.7)), K.ring(r * 0.93, 0.05 * r, m, e, (0, 0, -0.09 * r), squash=(1, 1, 0.7))]
        for i in range(3):
            parts.append(K.box((r * 1.3, r * 0.1, 0.24 * r), m, e, rot=(0, 0, i * 60), bevel=0.015))
        for i in range(6):
            a = math.radians(i * 60)
            for s in (-1, 1):
                parts.append(K.box((r * 0.3, r * 0.07, 0.22 * r), m, e, (math.cos(a) * r * 0.5 + 0.06 * r * math.cos(a), math.sin(a) * r * 0.5, 0), (0, 0, i * 60 + s * 48), 0.01))
        if half:
            cut = K.box((4 * r, 4 * r, 4 * r), None, e, (2 * r * -half + 0.06 * half, 0, 0), (0, 0, 9), bevel=0)
            cut.hide_render = True
            for p in parts:
                b = p.modifiers.new("cut", "BOOLEAN")
                b.object, b.operation = cut, "DIFFERENCE"
        return e

    def round_(m, at, rot=(0, 0, 0), s=1.0, tip=None):
        e = K.empty(None, at, rot)
        K.cyl(0.36 * s, 1.7 * s, m["brass"], e, (0, 0, 0.85 * s), bevel=0.02)
        K.cyl(0.36 * s, 0.24 * s, m["brass"], e, (0, 0, 1.8 * s), r2=0.27 * s, bevel=0.01)
        K.cyl(0.4 * s, 0.1 * s, m["brass"], e, (0, 0, 0.03 * s), bevel=0.02)
        K.cyl(0.3 * s, 0.07 * s, m["dark"], e, (0, 0, 0.14 * s))
        t = tip or m["copper"]
        K.cyl(0.27 * s, 0.35 * s, t, e, (0, 0, 2.08 * s))
        for i in range(8):
            a, b = i / 8, (i + 1) / 8
            r = lambda v: 0.27 * s * math.sqrt(max(1 - v ** 1.7, 0.004))
            K.cyl(r(a), 0.8 * s / 8, t, e, (0, 0, (2.255 + 0.8 * (a + b) / 2) * s), r2=r(b), bevel=0, smooth=True)
        return e

    def mag(m, at, rot, skin, s=1.0):
        e = K.empty(None, at, rot)
        for i in range(5):
            K.box((0.62 * s, 1.15 * s, 0.62 * s), skin, e, (0, -0.03 * i * i * s, (1.2 - i * 0.55) * s), (-3.2 * i, 0, 0), 0.05)
            K.box((0.66 * s, 0.7 * s, 0.08 * s), m["dark"], e, (0, -0.03 * i * i * s, (1.2 - i * 0.55) * s), (-3.2 * i, 0, 0), 0.02)
        K.box((0.74 * s, 1.35 * s, 0.16 * s), m["dark"], e, (0, -0.52 * s, -1.36 * s), (-14, 0, 0), 0.04)
        for i in range(2):
            K.cyl(0.17 * s, 1.0 * s, m["brass"], e, (0, 0.05 * s, (1.6 + 0.2 * i) * s), (90, 0, 0), n=20)
            K.cyl(0.13 * s, 0.4 * s, m["copper"], e, (0, 0.7 * s, (1.6 + 0.2 * i) * s), (-90, 0, 0), r2=0.02, n=20)
        return e

    def grenade(m, at, rot, s=1.0):
        e = K.empty(None, at, rot)
        K.ball((0.62 * s, 0.62 * s, 0.76 * s), m["olive"], e)
        for i in range(5):
            z = (-0.44 + i * 0.22) * s
            K.ring(0.63 * s * math.sqrt(max(1 - (z / (0.78 * s)) ** 2, 0.05)), 0.035 * s, m["dark"], e, (0, 0, z))
        K.cyl(0.26 * s, 0.34 * s, m["steel"], e, (0, 0, 0.84 * s))
        K.box((0.2 * s, 0.75 * s, 0.09 * s), m["steel"], e, (0, 0.24 * s, 1.03 * s), (-10, 0, 0), 0.02)
        K.box((0.2 * s, 0.09 * s, 1.0 * s), m["steel"], e, (0, 0.68 * s, 0.52 * s), (10, 0, 0), 0.02)
        K.ring(0.22 * s, 0.03 * s, m["brass"], e, (-0.42 * s, 0, 0.9 * s), (90, 0, 20))
        return e

    def bottle(at, colour, s=1.0, rot=(0, 0, 0), strength=2.6):
        """A perk's: a small bottle of something bright, a cap and a label."""
        e = K.empty(None, at, rot)
        drink = K.mat("drink" + colour, colour, 0.08, 0.0, emit=colour, strength=strength, coat=1.0)
        tops = [(0.0, 0.42), (0.1, 0.5), (1.25, 0.5), (1.6, 0.4), (2.0, 0.2), (2.55, 0.17)]
        for (z0, r0), (z1, r1) in zip(tops, tops[1:]):
            K.cyl(r0 * s, (z1 - z0) * s, drink, e, (0, 0, (z0 + z1) / 2 * s), r2=r1 * s, bevel=0, smooth=True)
        K.cyl(0.24 * s, 0.2 * s, K.mat("cap", "#cfd6de", 0.25, 0.9), e, (0, 0, 2.62 * s), n=18)
        K.cyl(0.515 * s, 0.62 * s, K.mat("label", "#f2f4ee", 0.6), e, (0, 0, 0.68 * s), bevel=0)
        for i in range(3):
            K.box((0.52 * s, 0.06 * s, 0.08 * s), drink, e, (0, -0.5 * s, 0.68 * s), (0, 60 * i, 0), 0.0)
        return e

    def streaks(seed, n, y, box_, long, colour="#dff2ff", power=4.0, tilt=0.0, thick=0.02):
        q = random.Random(seed)
        m = K.mat("streak" + colour, "#000000", emit=colour, strength=power)
        for _ in range(n):
            K.box((q.uniform(0.4, 1) * long, thick, thick * q.uniform(0.6, 1.8)), m, None, (q.uniform(-box_[0], box_[0]), y + q.uniform(-1, 1.5), q.uniform(box_[1], box_[2])), (0, tilt + q.uniform(-3, 3), 0), 0)

    def chips(seed, n, at, spread, size, m=None):
        """Bits of ice in the air."""
        q = random.Random(seed)
        for i in range(n):
            a, r = q.uniform(0, math.tau), spread * q.uniform(0.35, 1)
            s = size * q.uniform(0.3, 1)
            o = K.shard((at[0] + math.cos(a) * r, at[1] + q.uniform(-1.2, 1.2), at[2] + math.sin(a) * r), s, s * 0.28, (q.uniform(-180, 180), q.uniform(-180, 180)), seed * 50 + i, m)
            o.rotation_euler = (q.uniform(0, 6), q.uniform(0, 6), q.uniform(0, 6))

    def cam(z=3.0, back=13.0, lens=62, to=None, x=0.0, up=0.0, blur=None, roll=0.0):
        K.camera((x, -back, z + up), to or (0, 0, z), lens, blur, back, roll)

    LOW = [None]

    def plain(top, mid, low, glow, at=(0.5, 0.42), r=0.34, power=1.3, rays=0.0, clouds=0.6, seed=3):
        """What is behind it all: a sky, its light, and rays out of that."""
        LOW[0] = tuple(np.array(K.lin(low)) * 0.8 + np.array(K.lin(glow)) * 0.12)
        sky = A.grade(w, h, (0, top, 1), (0.55, mid, 1), (1, low, 1)) * (1 - clouds / 2 + clouds * A.cloud(w, h, h / 2.4, seed))[..., None]
        sky = sky + A.glow(w, h, at, r, glow, power)
        if rays:
            v, u = np.mgrid[0:h, 0:w].astype(np.float32)
            a = np.arctan2(v / h - at[1], (u / w - at[0]) * w / h)
            q = random.Random(seed)
            f = sum(np.maximum(np.cos(a * q.choice((3, 5, 7, 9, 13)) + q.uniform(0, 6.3)), 0) ** 6 * q.uniform(0.3, 1) for _ in range(5))
            d = np.hypot((u / w - at[0]) * w / h, v / h - at[1])
            sky = sky + (f * rays * np.exp(-d / 0.45) * 0.35)[..., None] * np.array(K.lin(glow), np.float32)
        return sky

    def snowing(seed, n=70, wind=(1.0, 1.4), power=0.6):
        return [(A.flakes(w, h, seed, n, 4.0, wind, 1.6, power), (0.85, 0.95, 1)), (A.flakes(w, h, seed + 1, 7, 15, wind, 9, power * 0.6), (0.8, 0.92, 1))]

    def shoot(sky, fog=None, fogs=(18, 14, 0.7), snow=(), exposure=1.0, sat=1.18, vig=0.5, bloom=0.5):
        col, far = K.render(w, h, spp, out + "/_")
        return A.finish(col, far, sky, K.lin(fog) if fog else LOW[0] or K.lin("#2f86c8"), fogs, 4, bloom, snow, exposure, sat, vig)

    S = {}

    # ---- common ----
    def LooseChange():
        m = stage(WARM, snow=0.0)
        q = random.Random(8)
        silver = K.mat("silver", "#c4ccd6", 0.22, 1.0, wear=0.2)
        z = 0.15
        for i in range(10):
            coin(silver if i % 4 == 1 else m["gold"], (-0.95 + q.uniform(-0.08, 0.08), 0.2, z + i * 0.2), (q.uniform(-2, 2), q.uniform(-2, 2), q.uniform(0, 60)), 1.15)
        for i in range(5):
            coin(m["gold"] if i % 3 else silver, (1.35 + q.uniform(-0.1, 0.1), -0.2, z + i * 0.2), (q.uniform(-2, 2), q.uniform(-2, 2), q.uniform(0, 60)), 1.1)
        for at, rot in (((0.3, -1.9, 0.25), (8, 10, 0)), ((-1.8, -1.6, 0.2), (-6, 6, 0)), ((1.2, -0.3, 2.5), (62, 24, 10)), ((-0.9, 0, 3.7), (74, -30, 0)), ((0.7, 0.3, 5.0), (40, 50, 0)), ((-0.6, 0.6, 5.9), (100, 20, 0))):
            coin(m["gold"], at, rot, 1.05)
        cam(2.9, 13, 62, up=1.2)
        return shoot(plain("#07131f", "#1d3a4e", "#254a5e", WARM, (0.5, 0.4), 0.36, 0.9), snow=snowing(3, 40))

    def SpareRounds():
        m = stage(WARM, snow=0.25)
        for x, y, s, r in ((-1.25, 0.2, 1.35, (0, -5, 0)), (0.15, -0.2, 1.55, (0, 2, 0)), (1.5, 0.3, 1.3, (0, 7, 0))):
            round_(m, (x, y, 0.1), r, s)
        round_(m, (-1.7, -2.2, 0.45), (0, 82, 25), 0.9)
        round_(m, (0.6, -2.6, 0.45), (0, 84, -18), 0.9)
        cam(2.6, 13, 66, up=0.6)
        return shoot(plain("#07131f", "#20384a", "#2c4c5e", WARM, (0.5, 0.45), 0.34, 0.8), snow=snowing(5, 50))

    def ThickCoat():
        stage(WARM, snow=0.75, ground=False, at=4.2)
        a = K.soldier((0, 0, 0), 8, coat="arctic", vest="#5a4630", scarf="#c84a1c", glass="#ff8a2a", helmet="#dfe6ee", pack=True)
        fur = K.mat("fur", "#d8cdbb", 0.95, bump=1.2, bump_scale=30, sheen=0.6)
        K.ring(0.98, 0.42, fur, a.neck, (0, 0.06, 0.06), (4, 0, 0), (1.25, 0.95, 0.8), 0.6, 3)
        a.reach(-1, (0.7, -1.3, 0.1))
        a.reach(1, (-0.75, -1.42, -0.2))
        a.look(8, -6, 3)
        cam(4.15, 13, 66, up=0.3)
        return shoot(plain("#0a1a2c", "#2b5578", "#4a7ea0", WARM, (0.52, 0.42), 0.32, 0.9), snow=snowing(7, 150, (2.4, 1.0), 0.8))

    def Tailwind():
        stage(ICE, WARM, snow=0.4, at=3.0)
        a = K.soldier((-0.2, 0, 0.35), 78, scarf="#2f8fd8", glass="#7fe0ff", lean=24, pack=False)
        a.swing(-1, 52, 0)
        a.swing(1, -48, 0)
        a.reach(-1, (-1.5, 1.1, -0.6))
        a.reach(1, (1.4, -1.4, 0.4))
        a.look(-14, 0, 0)
        for i in range(5):
            K.box((0.9, 0.05, 0.42 - i * 0.05), K.mat("scarf#2f8fd8"), None, (-1.5 - i * 0.62, 0.05 * i, 5.05 + 0.16 * math.sin(i * 1.4)), (0, 9 * math.sin(i * 1.4 + 1), 0), 0.03)
        streaks(4, 34, -0.5, (4.5, 0.6, 6.4), 3.4, power=2.2, tilt=0)
        cam(3.2, 13, 60, up=-0.4)
        return shoot(plain("#081a2c", "#1f5a86", "#5aa6cc", "#8fdcff", (0.6, 0.45), 0.36, 0.7), snow=snowing(9, 120, (5.0, 0.6), 0.7))

    def BoardedIn():
        m = stage(WARM, snow=0.3, ground=False)
        brick, mortar = K.mat("brick", "#6f4a3c", 0.9, wear=0.5, bump=0.5, bump_scale=6), K.mat("mortar", "#30302f", 0.95)
        K.box((14, 0.6, 14), mortar, None, (0, 1.4, 3), bevel=0)
        q = random.Random(2)
        for r in range(16):
            for c in range(-6, 7):
                x, z = c * 1.25 + (r % 2) * 0.62, -1.5 + r * 0.62
                if abs(x) < 2.0 and 0.5 < z < 5.7:
                    continue
                K.box((1.17, 0.5, 0.54), brick, None, (x, 1.1 + q.uniform(-0.04, 0.04), z), bevel=0.03)
        K.box((3.5, 0.2, 5.3), K.mat("night", "#000000", emit="#ff9438", strength=2.6), None, (0, 0.98, 3.1), bevel=0)
        for x in (-1.75, 1.75):
            K.box((0.36, 1.0, 5.6), m["wood"], None, (x, 0.9, 3.1), bevel=0.04)
        for z in (0.4, 5.8):
            K.box((4.0, 1.1, 0.36), m["wood"], None, (0, 0.85, z), bevel=0.04)
        pale = K.mat("plank", "#a87a48", 0.8, wear=0.5, bump=0.6, bump_scale=5)
        for z, a in ((1.2, 5), (2.15, -7), (3.1, 4), (4.05, -4), (5.0, 8)):
            K.box((4.7, 0.16, 0.66), pale, None, (q.uniform(-0.1, 0.1), 0.22 + q.uniform(-0.05, 0.05), z), (0, a, 0), 0.03)
            for x in (-1.8, 1.8):
                K.cyl(0.08, 0.12, m["steel"], None, (x, 0.1, z - math.tan(math.radians(a)) * x), (90, 0, 0), n=14)
        cam(3.1, 13, 66)
        return shoot(plain("#07131f", "#1d3a4e", "#254a5e", WARM), snow=snowing(11, 60))

    def SteadyHand():
        m = stage(ICE, WARM, snow=0.55)
        bag = K.mat("bag", "#8d8468", 0.95, bump=0.7, bump_scale=30, wear=0.35)
        q = random.Random(4)
        for r, n in ((0, 5), (1, 4), (2, 3)):
            for i in range(n):
                K.ball((0.92, 0.6, 0.36), bag, None, ((i - (n - 1) / 2) * 1.5 + q.uniform(-0.08, 0.08), 0.2, 0.3 + r * 0.6), (0, q.uniform(-4, 4), q.uniform(-6, 6)))
        b = Matrix.Translation((-1.5, 0, 2.55)) @ Euler((0, 0, math.radians(-90))).to_matrix().to_4x4() @ Euler((math.radians(3), 0, 0)).to_matrix().to_4x4()
        K.rifle(None, b, camo="arctic", glow=None, size=1.28)
        cam(2.75, 13, 62, up=0.5)
        return shoot(plain("#081522", "#1e4560", "#3f7c9c", "#a5e0ff", (0.5, 0.4), 0.34, 0.8), snow=snowing(13, 70))

    def FullPockets():
        m = stage(WARM, snow=0.25)
        for at, rot, s in (((-1.15, 0.2, 1.0), (4, 6, 200), 1.35), ((1.1, 0.3, 1.0), (-4, -8, 160), 1.35), ((0.0, 0.3, 3.0), (6, 4, 185), 1.45), ((0.1, -1.9, 0.7), (76, 0, 60), 1.0)):
            grenade(m, at, rot, s)
        cam(2.5, 13, 66, up=0.8)
        return shoot(plain("#07131f", "#24402f", "#335c4a", WARM, (0.5, 0.42), 0.34, 0.7), snow=snowing(15, 50))

    # ---- uncommon ----
    def SlickMags():
        m = stage("#6fe0a0", snow=0.0, ground=False)
        skin = K.mat("magskin", "#2c343c", 0.35, 0.6, wear=0.3, coat=0.5)
        mag(m, (-1.35, 0.6, 3.3), (0, -24, 68), skin, 1.15)
        mag(m, (1.35, 0.6, 3.3), (0, 24, 68), skin, 1.15)
        mag(m, (0, -0.6, 3.5), (0, 0, 68), K.mat("magskin2", "#3f6f58", 0.3, 0.5, wear=0.3, coat=0.6), 1.35)
        streaks(6, 26, 1.8, (3.6, 0.4, 6.0), 2.6, "#9ff0c0", 2.0, 78)
        cam(3.1, 13, 66)
        return shoot(plain("#06140f", "#12402e", "#1c5a42", "#7ff0b0", (0.5, 0.45), 0.36, 0.9, 0.7))

    def KeenEye():
        stage(ICE, WARM, snow=0.55, ground=False, at=4.6)
        a = K.soldier((0, 0, 0), -14, glass="#54e08a", scarf="#2c5a44", helmet="#b9c6c0", vest="#36493f")
        a.look(2, 8, 0)
        cam(4.7, 9, 96, x=-0.3, to=(0.05, 0, 4.75))
        return shoot(plain("#07140f", "#17402f", "#2a6a52", "#8ff0b8", (0.5, 0.42), 0.36, 0.8, 0.8), snow=snowing(17, 60))

    def Haggle():
        m = stage(WARM, snow=0.0, ground=False)
        coin(m["gold"], (-0.42, 0, 3.5), (74, -9, 0), 1.72, half=-1)
        coin(m["gold"], (0.42, 0.1, 2.95), (104, 9, 0), 1.72, half=1)
        chips(9, 20, (0, 0, 3.2), 2.6, 0.55, m["gold"])
        cam(3.2, 13, 62)
        return shoot(plain("#06140f", "#14402f", "#1e5a44", "#ffd070", (0.5, 0.45), 0.34, 1.0, 0.8))

    def ColdSnap():
        stage(ICE, "#8fdcff", key="#d8f0ff", snow=0.5)
        z = K.dead((0, 0.4, 0.1), 4, 6, ice=True, eyes=30, lean=6, reach=(1.7, 1.0))
        z.look(4, -4, 6)
        for i in range(16):
            a = i / 16 * math.tau
            q = random.Random(i)
            K.shard((math.cos(a) * 1.9, 0.4 + math.sin(a) * 1.4, -0.2), q.uniform(1.6, 3.4) * (0.62 if math.sin(a) < -0.2 else 1.25), q.uniform(0.3, 0.5), (math.cos(a) * 16, math.sin(a) * 14), i)
        chips(5, 26, (0, -0.5, 3.4), 3.2, 0.4)
        cam(3.0, 13, 62, up=0.2)
        return shoot(plain("#071c2c", "#145070", "#2f8aa8", "#a9ecff", (0.5, 0.4), 0.36, 1.0, 0.6), snow=snowing(19, 90))

    def FieldMedic():
        m = stage("#6fe0a0", WARM, snow=0.5)
        case, white = K.mat("case", "#2f7f62", 0.5, 0.1, wear=0.3, bump=0.1), K.mat("whitemark", "#f4faf6", 0.5)
        e = K.empty(None, (0, 0.2, 0.05), (0, 0, -14))
        K.box((4.0, 1.9, 2.7), case, e, (0, 0, 1.4), bevel=0.22, seg=5)
        K.box((4.06, 1.96, 0.12), m["dark"], e, (0, 0, 1.95), bevel=0.02)
        for x in (-1.3, 1.3):
            K.box((0.5, 0.2, 0.7), m["steel"], e, (x, -1.0, 1.95), bevel=0.05)
        K.box((1.5, 0.08, 0.46), white, e, (0, -0.98, 1.05), bevel=0.02)
        K.box((0.46, 0.08, 1.5), white, e, (0, -0.98, 1.05), bevel=0.02)
        K.box((1.7, 0.3, 0.22), m["dark"], e, (0, 0, 3.15), bevel=0.08)
        for x in (-0.75, 0.75):
            K.box((0.22, 0.3, 0.5), m["dark"], e, (x, 0, 2.92), bevel=0.05)
        lamp = K.mat("lampgreen", "#000000", emit="#8fffc0", strength=9)
        K.ball((0.17, 0.17, 0.17), lamp, e, (1.65, -0.7, 2.85))
        for x, r, z in ((-1.7, 9, 0.35), (1.9, -12, 0.35)):
            K.cyl(0.35, 1.3, K.mat("roll", "#eef2f0", 0.95, bump=0.8, bump_scale=40), None, (x, -2.0, z), (90, 0, 70 + r))
        cam(2.1, 13, 66, up=1.0)
        return shoot(plain("#06140f", "#164a38", "#2f7a60", "#a0ffcf", (0.5, 0.4), 0.36, 0.9, 0.7), snow=snowing(21, 70))

    def LongNight():
        m = stage(ICE, "#8fb8ff", key="#e4eeff", snow=0.35, power=0.8)
        for z in (0.3, 5.7):
            K.cyl(1.7, 0.36, m["wood"], None, (0, 0, z), bevel=0.08)
            K.cyl(1.45, 0.2, m["brass"], None, (0, 0, z + (0.26 if z < 3 else -0.26)), bevel=0.05)
        for i in range(4):
            a = math.radians(45 + i * 90)
            K.cyl(0.13, 5.2, m["wood"], None, (math.cos(a) * 1.42, math.sin(a) * 1.42, 3.0), bevel=0.02)
        glass = K.mat("bulb", "#dff2ff", 0.03, 0.0, through=1.0, coat=1.0)
        sand = K.mat("sand", "#ffffff", 0.7, emit="#9fd4ff", strength=1.3)
        prof = [(0, 1.15), (0.5, 1.2), (1.1, 1.0), (1.7, 0.55), (2.15, 0.13)]
        for s in (-1, 1):
            for (a, r0), (b, r1) in zip(prof, prof[1:]):
                z0, z1 = 3 + s * (2.3 - a), 3 + s * (2.3 - b)
                lo, hi = (z0, z1) if z0 < z1 else (z1, z0)
                K.cyl(r0 if z0 < z1 else r1, hi - lo, glass, None, (0, 0, (lo + hi) / 2), r2=r1 if z0 < z1 else r0, bevel=0, smooth=True, n=48)
        K.cyl(1.05, 0.9, sand, None, (0, 0, 1.2), r2=0.35, bevel=0, smooth=True)
        K.cyl(0.18, 1.0, sand, None, (0, 0, 3.75), r2=0.85, bevel=0, smooth=True)
        K.cyl(0.035, 2.4, sand, None, (0, 0, 2.6), bevel=0)
        cam(3.0, 13, 62, up=0.3)
        sky = plain("#030712", "#0c1d3c", "#1c3c62", "#cfe4ff", (0.62, 0.30), 0.10, 3.0, clouds=0.5)
        v, u = np.mgrid[0:h, 0:w].astype(np.float32)
        moon = np.clip((0.15 - np.hypot((u / w - 0.62) * w / h, v / h - 0.30)) * h / 1.5, 0, 1)
        sky = sky * (1 - moon[..., None]) + moon[..., None] * np.array((0.95, 1.05, 1.25), np.float32) * (0.55 + 0.7 * A.cloud(w, h, h / 9, 5))[..., None]
        return shoot(sky, "#1c4a80", snow=snowing(23, 80, power=0.5), exposure=1.05)

    # ---- rare ----
    def Whiteout():
        stage("#e8f4ff", "#e8f4ff", key="#eef6ff", world="#9fc4dc", snow=0.9, power=0.7)
        a = K.soldier((0, 0, 0), -6, coat="arctic", vest="#6d7c8c", scarf="#5a7c98", glass="#bfe8ff", helmet="#eef4fa", lean=8)
        a.reach(-1, (0.6, -1.5, 1.1))
        a.reach(1, (1.3, -0.9, -0.9))
        a.swing(-1, 16, 2)
        a.swing(1, -18, 2)
        for i, (x, y) in enumerate(((-3.2, 8), (3.4, 9.5), (-1.2, 12.5))):
            K.dead((x, y, 0), -x * 2, 50 + i, ice=False, eyes=60, reach=(0.5, 1.4), lean=14)
        cam(3.0, 13, 62)
        sky = A.grade(w, h, (0, "#9cc3da", 1), (0.6, "#d4e8f4", 1), (1, "#eaf5fc", 1))
        s = [(A.flakes(w, h, 1, 900, 2.6, (9, 2.0), 1.4, 0.45), (1, 1, 1)), (A.flakes(w, h, 2, 120, 7, (10, 2.4), 4, 0.6), (1, 1, 1)), (A.flakes(w, h, 3, 16, 24, (5, 1.4), 12, 0.6), (1, 1, 1))]
        return shoot(sky, "#c6e0ee", (11.0, 3.6, 0.93), s, 0.82, 1.05, 0.35)

    def GlassJaw():
        stage(ICE, "#7fb8ff", key="#e8f4ff", snow=0.0, ground=False, at=3.2)
        z = K.dead((0, 0, -7.2), -14, 5, ice=True, eyes=40, lean=0, size=2.2, reach=(0.2, 0.2))
        z.look(-4, 0, 5)
        q = random.Random(6)
        for i in range(12):
            a = math.radians(q.uniform(-70, 20))
            K.shard((1.2 + math.cos(a) * 0.4, -1.0, 2.1 + math.sin(a) * 0.5), q.uniform(0.9, 2.0), q.uniform(0.16, 0.34), (math.degrees(math.cos(a)) * 1.2, 0), i)
        chips(7, 46, (1.0, -1.2, 2.4), 2.8, 0.8)
        cam(3.4, 13, 62)
        return shoot(plain("#050f22", "#0f3a78", "#1d5cb0", "#8fc8ff", (0.42, 0.42), 0.36, 1.2, 1.0))

    def Payday():
        m = stage(WARM, snow=0.0)
        bar = lambda at, a: K.box((2.1, 1.0, 0.72), m["gold"], None, at, (0, 0, a), 0.06, taper=(0.82, 0.68))
        for r, n in ((0, 3), (1, 2), (2, 1)):
            for i in range(n):
                bar((0.0 + (i - (n - 1) / 2) * 1.55, 0.6 - r * 0.02, 0.45 + r * 0.74), 90 if r % 2 else 84 + i * 6)
        for i, x in enumerate((-1.0, 1.0)):
            bar((x * 0.95, -1.4, 0.45), 8 * x)
        q = random.Random(3)
        for i in range(15):
            coin(m["gold"], (q.uniform(-2.3, 2.3), q.uniform(-0.6, 1.8), 2.9 + i * 0.27), (q.uniform(0, 180), q.uniform(0, 180), 0), q.uniform(0.42, 0.68))
        cam(3.1, 13, 62, up=0.9)
        return shoot(plain("#060f20", "#123c74", "#1d5aa0", "#ffcf6a", (0.5, 0.42), 0.36, 1.2, 1.1), snow=snowing(25, 30, power=0.4))

    def SupplyDrop():
        m = stage(ICE, WARM, snow=0.35, ground=False, at=2.4)
        K.SNOW[0] = 0
        A.crate((0, 0, 0.2), 2.3, 28, color="#7d6038")
        cloth = [K.mat("chute%d" % i, c, 0.8, bump=0.2) for i, c in enumerate(("#e8eef4", "#2f7fd0"))]
        n = 14
        for i in range(n):
            a0, a1 = i / n * math.tau, (i + 1) / n * math.tau
            K.bmesh.new().free()
            bm = K.bmesh.new()
            rows = []
            for j in range(9):
                t = j / 8 * math.pi / 2 * 0.94
                rows.append([bm.verts.new((math.cos(a) * 2.75 * math.sin(t) * (1 if k != 1 else 1.05), math.sin(a) * 2.75 * math.sin(t) * (1 if k != 1 else 1.05), 5.0 + 1.75 * math.cos(t) + (0.05 if k == 1 else 0))) for k, a in enumerate((a0, (a0 + a1) / 2, a1))])
            for p, r in zip(rows, rows[1:]):
                for k in range(2):
                    bm.faces.new((p[k], p[k + 1], r[k + 1], r[k]))
            K.bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=0.001)
            K.add(bm, cloth[i % 2], None, smooth=True)
            x, y, z = math.cos(a0) * 2.7, math.sin(a0) * 2.7, 5.1
            d = Vector((x, y, z)) - Vector((0, 0, 2.6))
            K.cyl(0.018, d.length, m["dark"], None, basis=Matrix.Translation(Vector((0, 0, 2.6)) + d / 2) @ d.to_track_quat("Z", "Y").to_matrix().to_4x4(), n=6, bevel=0)
        cam(3.35, 13, 60, up=-0.8)
        return shoot(plain("#0a2448", "#2f74b8", "#8fc4e4", "#dff2ff", (0.5, 0.40), 0.40, 0.6, 0.6, 0.9), snow=snowing(27, 110, (1.6, 0.9)))

    def Bulwark():
        m = stage(ICE, WARM, snow=0.45)
        plate = K.mat("shieldplate", "#4d5a68", 0.42, 0.7, wear=0.5, bump=0.2)
        e = K.empty(None, (0, 0, 0.2), (-7, 3, 10))
        for i in range(-3, 4):
            K.box((0.62, 0.2, 5.2 - abs(i) * 0.12), plate, e, (i * 0.56, abs(i) ** 1.6 * 0.09, 2.6), (0, 0, i * -7), 0.05)
        for z in (0.7, 2.4, 4.5):
            for i in range(-3, 4):
                K.box((0.6, 0.12, 0.34), m["dark"], e, (i * 0.56, abs(i) ** 1.6 * 0.09 - 0.14, z), (0, 0, i * -7), 0.03)
                K.ball((0.075, 0.06, 0.075), m["steel"], e, (i * 0.56, abs(i) ** 1.6 * 0.09 - 0.22, z), n=16)
        K.box((1.5, 0.1, 0.42), K.mat("slit", "#0a1a22", 0.08, emit="#6fd8ff", strength=2.6), e, (0, -0.12, 3.8), bevel=0.04)
        K.shards((-1.9, -0.4, -0.2), 7, 0.8, 2.6, 4, lean=26)
        K.shards((2.0, -0.2, -0.2), 7, 0.8, 3.2, 9, lean=26)
        chips(3, 12, (0, -1, 3.6), 3.0, 0.3)
        cam(2.9, 13, 62, up=0.3)
        return shoot(plain("#050f22", "#113c78", "#2a6cb4", "#9fd4ff", (0.5, 0.42), 0.36, 1.1, 0.9), snow=snowing(29, 80))

    # ---- epic ----
    def Avalanche():
        K.clear()
        K.SNOW[0] = 0.8
        K.world("#4a4a90", 0.5)
        rock = K.mat("rock", "#4a4f66", 0.9, wear=0.4, bump=0.6, bump_scale=2)
        q = random.Random(5)
        for x, y, t, r in ((0, 30, 24, 0.42), (-13, 32, 17, 0.5), (13, 33, 19, 0.46), (-6, 25, 12, 0.6), (8, 26, 12, 0.6)):
            K.shard((x, y, -1), t, t * r, (0, 0), int(abs(x)) + 3, rock, 9)
        puff = K.mat("puff", "#f0f4ff", 0.95, bump=1.0, bump_scale=3)
        puff.node_tree.nodes["Principled BSDF"].inputs["Subsurface Weight"].default_value = 0.4
        for i in range(120):
            d = q.random()
            y = 4 + d * 20
            r = (0.5 + 1.5 * q.random()) * (0.75 + 0.7 * d)
            K.ball((r, r, r * 0.9), puff, None, (q.uniform(-5.5, 5.5) * (0.8 + d * 0.7), y, 0.2 + d * 7.5 + 1.6 * math.sin(q.uniform(0, 3.1)) * (1 - d * 0.6)), n=24)
        for i, (x, y, z, r) in enumerate(((-1.6, 3.4, 3.6, 70), (1.5, 3.0, 2.0, -100), (0.4, 5.4, 6.0, 160))):
            b = K.dead((x, y, z), 20 * i, 60 + i, eyes=26, reach=(1.9, 1.6), lean=20)
            b.root.rotation_euler = (math.radians(30 * i), math.radians(r), math.radians(20 * i))
        chips(8, 40, (0, 1.5, 3), 3.4, 0.7, K.mat("clod", "#ffffff", 0.9))
        K.area((-9, -6, 14), (0, 8, 4), 6, 5200, "#fff0e6")
        K.area((10, 12, 14), (0, 9, 4), 6, 7000, "#a46cff")
        K.area((-10, 14, 10), (0, 9, 4), 6, 4200, "#5fb0ff")
        K.camera((0, -10, 2.2), (0, 6, 4.6), 44)
        return shoot(plain("#0d0a26", "#3a2f7c", "#8a78c8", "#d8b8ff", (0.5, 0.2), 0.34, 0.8), "#8f8ad8", (24, 30, 0.6), snowing(31, 200, (1.6, 3.4), 0.8), 0.95, 1.25)

    def OnTheHouse():
        m = stage("#b46cff", ICE, snow=0.0)
        body, trim = K.mat("machine", "#5a2f86", 0.4, 0.4, wear=0.35, coat=0.4), K.mat("chrome", "#c8ced8", 0.18, 1.0)
        K.box((4.2, 2.2, 7.4), body, None, (0, 2.6, 3.7), bevel=0.3, seg=6)
        K.box((3.5, 0.3, 2.0), K.mat("sign", "#000000", emit="#d59bff", strength=3.4), None, (0, 1.45, 6.0), bevel=0.1)
        K.box((3.7, 0.24, 0.14), trim, None, (0, 1.4, 4.85), bevel=0.04)
        K.box((3.0, 0.3, 2.6), K.mat("hatch", "#1a1026", 0.3), None, (0, 1.5, 3.0), bevel=0.08)
        for x in (-1.75, 1.75):
            K.box((0.14, 0.24, 6.6), trim, None, (x, 1.42, 3.6), bevel=0.04)
        bottle((0, -0.6, 0.35), "#b45cff", 1.75, (0, 5, 0), 3.0)
        K.ring(1.15, 0.3, m["snow"], None, (0, -0.6, 0.15), squash=(1.2, 0.9, 0.6), lumps=0.7)
        chips(12, 14, (0, -0.8, 3.0), 2.6, 0.32)
        cam(3.2, 13, 62, up=0.4)
        return shoot(plain("#0b0620", "#2f1a5c", "#4c2f86", "#c890ff", (0.5, 0.42), 0.36, 1.0), "#5a3a9c", snow=snowing(33, 60, power=0.5))

    def ColdForge():
        m = stage("#b46cff", ICE, snow=0.0)
        iron = K.mat("iron", "#3a3f48", 0.45, 0.85, wear=0.5, bump=0.25)
        K.box((2.3, 1.7, 0.6), iron, None, (0, 0, 0.35), bevel=0.1, taper=(0.75, 0.75))
        K.box((1.25, 1.0, 0.9), iron, None, (0, 0, 1.0), bevel=0.1)
        K.box((3.3, 1.3, 0.75), iron, None, (0.15, 0, 1.75), bevel=0.08)
        K.cyl(0.42, 1.4, iron, None, (-2.1, 0, 1.85), (0, -90, 0), r2=0.06, bevel=0.02)
        b = Matrix.Translation((-1.2, -0.1, 3.8)) @ Euler((0, 0, math.radians(-90))).to_matrix().to_4x4() @ Euler((math.radians(14), 0, 0)).to_matrix().to_4x4()
        K.rifle(None, b, camo="obsidian", glow=("#b45cff", 16.0), size=1.02)
        q = random.Random(3)
        for i, c in enumerate(("#d9a8ff", "#8fdcff")):
            s = K.mat("spark" + c, "#000000", emit=c, strength=26)
            for _ in range(44):
                a, r = q.uniform(0.15, math.pi - 0.15), q.uniform(0.5, 3.3)
                K.box((q.uniform(0.08, 0.34), 0.03, 0.03), s, None, (math.cos(a) * r, q.uniform(-1.2, 1), 2.2 + math.sin(a) * r), (0, -math.degrees(a), 0), 0)
        K.area((0, -1, 2.4), (0, 0, 5), 1.6, 300, "#c890ff")
        cam(2.95, 13, 62, up=0.4)
        return shoot(plain("#0b0620", "#2f1a5c", "#4c2f86", "#c890ff", (0.5, 0.42), 0.36, 1.1, 1.0), "#5a3a9c", snow=snowing(35, 40, power=0.4), bloom=0.6)

    def NotToday():
        m = stage("#b46cff", ICE, snow=0.55)
        a = K.Body((0.2, 0.2, -2.0), 160, 0)
        cloth, glove, dark = K.mat("coat", "#dfe8f2", 0.85, camo="arctic", tile=2.3, bump=0.25, bump_scale=14), K.mat("glove", "#3b424c", 0.65, bump=0.3, bump_scale=40, wear=0.25), K.mat("dark")
        e = K.empty(None, (0, 0, 0), (-6, 8, 24))
        K.box((1.35, 1.35, 3.2), cloth, e, (0, 0, 1.5), bevel=0.12)
        K.box((1.46, 1.46, 0.3), dark, e, (0, 0, 2.75), bevel=0.06)
        K.box((1.44, 1.44, 1.15), glove, e, (0, 0, 3.55), bevel=0.16, seg=5)
        for i in range(4):
            K.box((0.36, 0.42, 0.62), glove, e, (-0.54 + i * 0.36, -0.66, 3.85), (0, 0, 0), 0.12, seg=4)
        K.box((0.42, 0.9, 0.4), glove, e, (0.62, -0.62, 3.35), (0, 0, 30), 0.13, seg=4)
        K.ring(1.35, 0.62, m["snow"], None, (0, 0, 0.1), squash=(1.2, 0.95, 0.75), lumps=0.8, seed=3)
        chips(14, 34, (0, -0.4, 2.0), 2.6, 0.5, m["snow"])
        cam(2.7, 13, 64, up=0.2)
        return shoot(plain("#0b0620", "#36206a", "#7a5cc0", "#e6c8ff", (0.5, 0.46), 0.36, 1.3, 1.2), "#7a62c8", snow=snowing(37, 90))

    # ---- legendary ----
    PERKS = ("#e23a32", "#3cc85a", "#f0aa28", "#46aaff", "#a05ae0", "#f4f4f4")

    def TheWorks():
        m = stage(WARM, "#ffd27a", snow=0.0)
        stand = K.mat("plinth", "#2b2622", 0.35, 0.3, wear=0.3)
        K.cyl(3.0, 0.5, stand, None, (0, 1.0, 0.25), bevel=0.08, n=64)
        K.cyl(2.1, 0.9, stand, None, (0, 1.5, 0.9), bevel=0.08, n=64)
        for z, r, y in ((0.52, 2.98, 1.0), (1.36, 2.08, 1.5)):
            K.ring(r, 0.05, m["gold"], None, (0, y, z))
        for x, y, z, c, s in ((-1.15, 1.6, 1.4, 4, 1.35), (0, 1.9, 1.4, 5, 1.6), (1.15, 1.6, 1.4, 3, 1.35), (-1.55, -0.6, 0.5, 0, 1.3), (0.0, -1.2, 0.5, 2, 1.4), (1.55, -0.6, 0.5, 1, 1.3)):
            bottle((x, y, z), PERKS[c], s, strength=2.0)
        chips(16, 24, (0, 0, 3.6), 3.3, 0.35, m["gold"])
        cam(2.95, 13, 62, up=0.9)
        return shoot(plain("#1a0d04", "#5a3410", "#8a5418", "#ffd070", (0.5, 0.36), 0.36, 1.5, 1.5), "#a8661c", snow=(), sat=1.22)

    def DeadOfWinter():
        stage(ICE, "#ffcf7a", key="#ffeacb", snow=0.65)
        q = random.Random(4)
        for i, (x, y, r) in enumerate(((0, 0.6, (1.9, 1.2)), (-2.2, 3.2, (0.6, 1.8)), (2.3, 3.0, (1.7, 0.4)), (-0.6, 6.2, (1.4, 1.4)), (3.6, 7.0, (0.4, 1.7)), (-4.2, 7.4, (1.8, 0.8)), (1.3, 9.5, (1.2, 0.5)))):
            z = K.dead((x, y, 0), -x * 3, 70 + i, ice=True, eyes=34, reach=r, lean=q.uniform(4, 12))
            for k in range(7):
                a = k / 7 * math.tau + i
                K.shard((x + math.cos(a) * 1.25, y + math.sin(a) * 0.95, -0.2), q.uniform(1.0, 2.6), q.uniform(0.2, 0.36), (math.cos(a) * 18, math.sin(a) * 16), i * 10 + k)
        for i in range(17):
            t = (i + 0.5) / 17 * 180
            K.shard((0, 16, 1), q.uniform(9, 15), q.uniform(0.7, 1.1), (90 - t, q.uniform(-8, 8)), 200 + i)
        K.area((0, 13, 5), (0, 16, 8), 5, 2600, "#ffb84a")
        cam(3.4, 13, 58, up=0.3)
        return shoot(plain("#0a1424", "#4a3a2a", "#a8763a", "#ffd890", (0.5, 0.34), 0.3, 1.6, 1.4), "#c8964a", (15, 16, 0.55), snowing(39, 160))

    def Sunrise():
        K.clear()
        K.SNOW[0] = 0.55
        K.world("#7a5a3a", 0.5)
        K.ground(90, 160, 0.4, 7, lambda x, y: max(0, y - 12) * 0.06)
        q = random.Random(2)
        for x, y, t in ((-9, 26, 9), (9, 27, 11), (-14, 30, 14), (15, 31, 13), (-5, 33, 6), (5, 34, 7)):
            K.shard((x, y, -1), t, t * 0.35, (q.uniform(-10, 10), 0), int(x) + 40)
        for i, (x, y, yaw, sc) in enumerate(((0.0, 0.3, 172, "#e8641c"), (-2.3, 2.2, 160, "#c89a2a"), (2.3, 2.4, 196, "#3a7ec0"))):
            a = K.soldier((x, y, 0.05), yaw, scarf=sc, pack=i != 0, seed=i)
            if i == 0:
                a.reach(-1, (-1.9, -0.6, 2.6))
                a.reach(1, (1.6, -0.5, -1.0))
            else:
                a.reach(-1, (-1.6, -0.5, -1.0))
                a.reach(1, (1.6, -0.5, -1.0))
            a.swing(-1, 4, 5)
            a.swing(1, -4, 5)
        K.area((0, 22, 6), (0, 0, 3), 9, 12000, "#ffb24a")
        K.area((-6, -8, 8), (0, 0, 3), 5, 700, "#bcd8ff")
        K.camera((0, -13, 3.0), (0, 0, 3.7), 60)
        return shoot(plain("#1a2444", "#c86a34", "#ffc060", "#ffe0a0", (0.5, 0.50), 0.16, 5.0, 2.6, 0.7), "#ffa850", (16, 18, 0.7), snowing(41, 90, power=0.5), 1.0, 1.2)

    # ---- exotic ----
    HOT, NIGHT = "#ff5aa8", ("#14061e", "#4a1a52", "#8a3468")

    def tint(before, make):
        """Everything made since `before`, in other materials."""
        import bpy
        for o in bpy.data.objects:
            if o.name not in before and o.type == "MESH" and o.data.materials:
                for i, old in enumerate(o.data.materials):
                    o.data.materials[i] = make(old)

    def there():
        import bpy
        return {o.name for o in bpy.data.objects}

    def confetti(seed, n, box_, size=0.2):
        q = random.Random(seed)
        ms = [K.mat("bit" + c, c, 0.45, emit=c, strength=0.5) for c in ("#ff4f9a", "#ffd23f", "#3fd0ff", "#7cff6b", "#b46cff", "#ff7a3a")]
        for _ in range(n):
            K.box((size * q.uniform(0.6, 1.3), size * q.uniform(0.5, 0.9), 0.02), q.choice(ms), None,
                  (q.uniform(-box_[0], box_[0]), q.uniform(-2.2, 2.0), q.uniform(box_[1], box_[2])), (q.uniform(0, 360), q.uniform(0, 360), q.uniform(0, 360)), 0)

    def Featherweight():
        stage(HOT, ICE, key="#ffe6f0", world="#8a5a8a", snow=0.0, ground=False, at=3.4, power=1.5)
        for i, (x, y, z, rx, ry, s) in enumerate(((-0.7, 0, 1.1, -26, 20, 0.86), (2.6, 5.5, 4.2, -40, -28, 0.8), (-3.4, 7.0, 4.4, -30, 40, 0.8))):
            b = K.dead((x, y, z), 0, 80 + i, eyes=20, reach=(1.5, 1.6), lean=0, size=s)
            b.root.rotation_euler = (math.radians(rx), math.radians(ry), math.radians(-8 + 9 * i))
        white = K.mat("feather", "#fff6fa", 0.9, emit="#ffd8ea", strength=0.25)
        q = random.Random(12)
        for _ in range(17):
            e = K.empty(None, (q.uniform(-2.6, 2.6), q.uniform(-3, 2.4), q.uniform(0.3, 6.6)), (q.uniform(-60, 60), q.uniform(0, 360), q.uniform(0, 360)))
            s = q.uniform(0.5, 1.0)
            for k in range(7):
                K.box((0.34 * s * math.sin((k + 1) / 8 * math.pi), 0.02, 0.2 * s), white, e, (0, 0.03 * s * math.sin(k * 0.6), (k - 3) * 0.17 * s), (k * 3 - 9, 0, 0), 0.0)
            K.cyl(0.018 * s, 1.5 * s, white, e, (0, 0, -0.1 * s))
        cam(3.2, 13, 62)
        return shoot(plain("#241038", "#7a3a80", "#f08ab8", "#ffd0e4", (0.5, 0.75), 0.4, 0.8, clouds=0.9), snow=snowing(51, 26, (0.4, -0.8), 0.4))

    def Haymaker():
        stage(HOT, WARM, key="#fff0ea", snow=0.0, ground=False, at=3.2)
        red, cuff = K.mat("glove", "#c81e32", 0.28, wear=0.12, coat=0.7), K.mat("cuff", "#f2ece4", 0.7)
        e = K.empty(None, (-1.25, -2.6, 2.0), (0, 48, 20))
        K.ball((0.98, 0.92, 1.15), red, e, (0, 0, 0.55))
        K.ball((0.36, 0.42, 0.72), red, e, (0.72, -0.42, 0.3), (0, 18, 0))
        K.cyl(0.62, 0.9, red, e, (0, 0, -0.65), r2=0.8, bevel=0.08)
        K.cyl(0.72, 0.5, cuff, e, (0, 0, -1.2), bevel=0.08)
        K.cyl(0.5, 3.0, K.mat("sleeve", "#30415a", 0.95, bump=0.5, bump_scale=20), e, (0, 0, -2.9))
        b = K.dead((-0.1, 1.4, 3.1), 0, 21, eyes=30, reach=(2.2, 1.9), lean=0, size=0.7)
        b.root.rotation_euler = (math.radians(6), math.radians(38), math.radians(-14))
        b.swing(-1, 46, 6)
        b.swing(1, 14, 10)
        star = K.mat("star", "#fff2c0", emit="#ffe07a", strength=5)
        for i in range(12):
            a = i / 12 * math.tau
            K.cyl(0.09, 0.8 + 0.5 * (i % 2), star, None, (-0.05 + math.cos(a) * 1.0, -1.2, 3.1 + math.sin(a) * 1.0), (0, 90 - math.degrees(a), 0), r2=0.0, n=6, bevel=0)
        streaks(14, 30, 2.4, (3.6, 0.4, 6.2), 3.0, "#ffb0d0", 2.4, -32)
        cam(3.1, 13, 62)
        return shoot(plain(NIGHT[0], NIGHT[1], NIGHT[2], "#ff9ac8", (0.45, 0.48), 0.36, 1.0, 1.2))

    def Porcelain():
        stage(HOT, ICE, key="#ffffff", world="#6a4a6a", snow=0.0, ground=False, at=3.2)
        china, gold = K.mat("china", "#f6f3ee", 0.08, coat=1.0), K.mat("goldline", "#e0a12e", 0.2, 1.0)
        blue = K.mat("blueline", "#2a4fa8", 0.12, coat=1.0)
        was = there()
        z = K.dead((-0.2, 0, -6.4), -12, 5, eyes=8, lean=0, size=2.05, reach=(0.2, 0.2))
        z.look(-4, 0, 4)
        tint(was, lambda m: m if m and "face" in m.name else blue if m and "rag" in m.name else china)
        for x, zz, r, l in ((-0.9, 4.0, 24, 1.2), (-0.6, 3.1, -38, 1.0), (-1.4, 3.3, 62, 0.8), (-0.2, 4.4, -12, 1.1)):
            K.box((0.05, 0.05, l), gold, None, (x, -1.36, zz), (0, r, 0), 0)
        chips(27, 60, (1.2, -1.0, 3.2), 2.9, 0.95, china)
        chips(28, 12, (1.0, -1.4, 2.6), 2.6, 0.8, blue)
        cam(3.4, 13, 62)
        return shoot(plain("#1c0c24", "#5a2a5c", "#b05a8a", "#ffc4de", (0.5, 0.42), 0.36, 1.0, 0.9))

    def DiscoDead():
        K.clear()
        K.SNOW[0] = 0.0
        K.world("#1c0c30", 0.3)
        cols = ("#ff4f9a", "#3fd0ff", "#ffd23f", "#7cff6b", "#b46cff")
        q = random.Random(5)
        for x in range(-4, 5):
            for y in range(-3, 8):
                c = q.choice(cols)
                K.box((1.42, 1.42, 0.2), K.mat("tile" + c, c, 0.2, emit=c, strength=q.choice((0.25, 0.9, 1.8)), coat=0.6), None, (x * 1.5, y * 1.5, -0.1), bevel=0.05)
        for i, (x, y, yaw, r) in enumerate(((0, 0.2, 8, (2.3, 0.6)), (-2.3, 3.6, 24, (0.8, 2.2)), (2.4, 3.4, -20, (2.1, 2.1)))):
            K.dead((x, y, 0), yaw, 90 + i, eyes=26, reach=r, lean=0)
        ball = K.mat("mirror", "#eef2ff", 0.05, 1.0)
        lit = [K.mat("mirror" + c, c, 0.1, 0.6, emit=c, strength=0.9) for c in ("#ffd0ec", "#c8ecff", "#ffffff")]
        e = K.empty(None, (0.7, 1.6, 6.6), (12, 0, 20))
        for i in range(1, 12):
            a = i / 12 * math.pi
            n = max(int(26 * math.sin(a)), 4)
            for k in range(n):
                b = k / n * math.tau
                K.box((0.24, 0.05, 0.24), ball if q.random() < 0.6 else lit[q.randrange(3)], e, (math.cos(b) * math.sin(a) * 1.05, math.sin(b) * math.sin(a) * 1.05, math.cos(a) * 1.05), (math.degrees(math.pi / 2 - a), 0, math.degrees(b) - 90), 0.0)
        K.cyl(0.03, 3, K.mat("wire", "#222222"), None, (0.7, 1.6, 9))
        K.area((-6, -7, 8), (0, 0, 3), 2.5, 1400, "#ff4f9a")
        K.area((6, -7, 8), (0, 0, 3), 2.5, 1400, "#3fd0ff")
        K.area((0, 9, 8), (0, 0, 3), 3, 2200, "#ffd23f")
        cam(3.4, 13, 60, up=0.3)
        sky = plain("#12062a", "#3a1466", "#6a2a86", "#ff8ad0", (0.62, 0.16), 0.3, 1.6, 2.6)
        return shoot(sky, "#5a2a8a", (15, 14, 0.5))

    def PartyPopper():
        stage(HOT, "#3fd0ff", key="#fff4ea", snow=0.0, ground=False, at=3.0)
        e = K.empty(None, (-1.4, -1.2, 0.9), (0, 38, 0))
        cone, band = K.mat("cone", "#7a35c8", 0.4, coat=0.5), K.mat("cband", "#ffd23f", 0.3, 0.6)
        K.cyl(0.14, 2.6, cone, e, (0, 0, 0), r2=0.95, bevel=0.0, smooth=True, n=48)
        for z, r in ((-0.55, 0.42), (0.25, 0.68), (1.05, 0.93)):
            K.ring(r, 0.07, band, e, (0, 0, z))
        for i in range(7):
            m = K.mat("paper%d" % i, ("#ff4f9a", "#3fd0ff", "#ffd23f", "#7cff6b", "#ff7a3a", "#ffffff", "#b46cff")[i], 0.5, emit=("#ff4f9a", "#3fd0ff", "#ffd23f", "#7cff6b", "#ff7a3a", "#ffffff", "#b46cff")[i], strength=0.35)
            a, k = -0.42 + i * 0.14, 22
            for t in range(k):
                u = t / k
                r = 1.4 + u * 4.2
                th = math.radians(52) + a * (1 + u * 0.8) + 0.14 * math.sin(u * 17 + i)
                K.box((0.17, 0.02, 0.27), m, None, (-1.4 + math.cos(th) * r, -1.2 + 0.3 * math.sin(u * 14 + i * 2), 0.9 + math.sin(th) * r - u * u * 1.2), (40 * math.sin(u * 17 + i), 90 - math.degrees(th), 0), 0)
        confetti(8, 150, (2.9, 1.6, 6.9), 0.24)
        cam(3.2, 13, 62)
        return shoot(plain(NIGHT[0], NIGHT[1], NIGHT[2], "#ffc0dc", (0.42, 0.42), 0.36, 1.2, 1.2))

    def Helium():
        stage(HOT, ICE, key="#fff0f4", world="#4a4a7a", snow=0.35, at=3.4)
        a = K.dead((-0.1, 0.4, 0), 6, 44, eyes=30, reach=(2.5, 2.5), lean=2)
        a.look(14, -6, 0)
        cols = ("#ff3f6e", "#3fb8ff", "#ffd23f")
        for i, (x, y, z, r) in enumerate(((-2.0, -0.4, 6.5, 0.72), (-0.85, 0.5, 7.0, 0.68), (1.55, -0.2, 6.7, 0.78))):
            m = K.mat("balloon%d" % i, cols[i], 0.12, coat=1.0, emit=cols[i], strength=0.12)
            K.ball((r, r, r * 1.18), m, None, (x, y, z))
            K.cyl(0.02, 0.16, m, None, (x, y, z - r * 1.2), r2=0.1, bevel=0)
            hand = Vector((-1.5 if x < 0 else 1.6, -0.75, 4.85))
            top = Vector((x, y, z - r * 1.25))
            for k in range(9):
                p, n = hand.lerp(top, k / 9), hand.lerp(top, (k + 1) / 9)
                mid, d = (p + n) / 2, n - p
                c = K.cyl(0.016, d.length * 1.05, K.mat("string", "#f4f4f4", 0.8), None, tuple(mid), bevel=0)
                c.rotation_euler = d.to_track_quat("Z", "Y").to_euler()
        cam(3.7, 13, 58, up=0.2)
        return shoot(plain("#141436", "#4a4a96", "#c878b0", "#ffc4de", (0.5, 0.4), 0.38, 0.9, 0.8), snow=snowing(53, 70))

    def Back():
        """A snow crystal of the glacier's, the same either way up."""
        stage(ICE, "#8fdcff", key="#d8f0ff", snow=0.0, ground=False, at=0, power=0.9)
        e = K.empty(None, (0, 0, 0), (90, 0, 0))
        m, pale = K.ice(), K.ice("pale", "#2f8fd8", "#ffffff", 0.5)
        lit = K.mat("heart", "#000000", emit="#bff0ff", strength=7)

        def arm(a, r0, r1, wide, mm, z=0.0, deep=0.3):
            bm = K.bmesh.new()
            pts = [(-wide, r0 + wide), (0, r0), (wide, r0 + wide), (wide * 0.8, r1 - wide * 1.4), (0, r1), (-wide * 0.8, r1 - wide * 1.4)]
            low, top = [bm.verts.new((x, y, -deep / 2)) for x, y in pts], [bm.verts.new((x * 0.35, r0 + (y - r0) * 0.94 + wide * 0.2, deep / 2)) for x, y in pts]
            bm.faces.new(top)
            for i in range(6):
                bm.faces.new((low[i], low[(i + 1) % 6], top[(i + 1) % 6], top[i]))
            K.bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
            return K.add(bm, mm, a, (0, 0, z))
        for i in range(6):
            a = K.empty(e, (0, 0, 0), (0, 0, i * 60))
            arm(a, 0.55, 2.75, 0.17, pale, 0.1)
            for at, long in ((1.15, 0.75), (1.65, 0.62), (2.1, 0.42)):
                for s in (-1, 1):
                    arm(K.empty(a, (0, at, 0), (0, 0, s * 58)), 0.1, long, 0.1, m, 0.05, 0.22)
            b = K.empty(e, (0, 0, 0), (0, 0, i * 60 + 30))
            arm(b, 0.5, 1.35, 0.2, m, 0, 0.26)
        K.cyl(0.46, 0.4, lit, e, (0, 0, 0.1), n=6, bevel=0.03)
        K.ring(3.05, 0.05, K.mat("backring", "#9fc8e4", 0.25, 1.0), e, (0, 0, 0))
        K.camera((0, -13, 0), (0, 0, 0), 62)
        sky = A.grade(w, h, (0, "#04101e", 1), (0.5, "#0c2c4c", 1), (1, "#04101e", 1)) + A.glow(w, h, (0.5, 0.5), 0.3, "#2f9ae0", 0.9)
        return shoot(sky, vig=0.6)

    S = {k: v for k, v in locals().items() if callable(v) and (k == "Back" or any(k == c[0] for c in CARDS))}
    missing = [c[0] for c in CARDS if c[0] not in S]
    assert not missing, missing
    os.makedirs(out, exist_ok=True)
    for name in [c[0] for c in CARDS] + ["Back"]:
        if not only or name in only:
            S[name]().save(os.path.join(out, name + ".png"))
            print("drawn", name, flush=True)


# ================================================================ the frames
K_ = 4       # drawn this many times larger


def sdf_box(x, y, cx, cy, hw, hh, r):
    qx, qy = np.abs(x - cx) - hw + r, np.abs(y - cy) - hh + r
    return np.hypot(np.maximum(qx, 0), np.maximum(qy, 0)) + np.minimum(np.maximum(qx, qy), 0) - r


def sdf_cut(x, y, cx, cy, hw, hh, c):
    """A box with its corners cut off."""
    qx, qy = np.abs(x - cx) - hw, np.abs(y - cy) - hh
    return np.maximum(np.maximum(qx, qy), (qx + qy + c) / math.sqrt(2))


def ramp(stops, t):
    t = np.clip(t, 0, 1)
    return np.stack([np.interp(t, [s[0] for s in stops], [s[1][k] for s in stops]) for k in range(3)], -1)


METAL = {
    "common": [(0, (22, 28, 36)), (0.35, (84, 98, 112)), (0.68, (156, 172, 186)), (1, (236, 244, 250))],
    "uncommon": [(0, (6, 34, 28)), (0.35, (34, 112, 84)), (0.68, (108, 196, 146)), (1, (226, 255, 236))],
    "rare": [(0, (4, 16, 56)), (0.35, (22, 74, 172)), (0.68, (82, 160, 250)), (1, (224, 242, 255))],
    "epic": [(0, (26, 8, 60)), (0.35, (94, 44, 176)), (0.68, (178, 118, 248)), (1, (244, 228, 255))],
    "legendary": [(0, (70, 34, 2)), (0.35, (182, 112, 16)), (0.68, (250, 190, 66)), (1, (255, 246, 196))],
    "exotic": [(0, (58, 6, 40)), (0.35, (172, 30, 108)), (0.68, (255, 124, 190)), (1, (255, 234, 246))],
    "back": [(0, (8, 24, 44)), (0.35, (48, 96, 136)), (0.68, (130, 190, 224)), (1, (240, 250, 255))],
}


def frame(kind, picture, rank, colour):
    """One card, W x H: its picture in its frame. rank: how many stones it has."""
    w, h = W * K_, H * K_
    gy, gx = np.mgrid[0:h, 0:w].astype(np.float32)
    x, y = (gx + 0.5) / K_, (gy + 0.5) / K_
    cx = W / 2
    fill = lambda d, s=1.0: np.clip(0.5 - d * K_ / s, 0, 1)[..., None]
    back = kind == "back"
    px, py, pw, ph = PIC if not back else (8, 8, W - 16, H - 16)
    out = np.zeros((h, w, 3), np.float32) + np.array((7, 10, 15), np.float32)
    pic = picture.convert("RGB")
    k = max(pw / pic.width, ph / pic.height)
    pic = pic.resize((round(pic.width * k * K_), round(pic.height * k * K_)), Image.LANCZOS)
    ox, oy = (pic.width - pw * K_) // 2, (pic.height - ph * K_) // 2
    pic = np.asarray(pic.crop((ox, oy, ox + pw * K_, oy + ph * K_)), np.float32)
    out[py * K_:(py + ph) * K_, px * K_:(px + pw) * K_] = pic
    whole = sdf_box(x, y, cx, H / 2, W / 2 - 1, H / 2 - 1, 13)
    hole = sdf_box(x, y, cx, py + ph / 2, pw / 2, ph / 2, 7)
    if back:
        # Its corners, and lines round it.
        for inset, a in ((7, 0.9), (11, 0.45)):
            d = np.abs(sdf_cut(x, y, cx, H / 2, pw / 2 - inset, ph / 2 - inset, 26)) - 0.6
            out = out * (1 - fill(d) * a) + np.array((150, 214, 246)) * fill(d) * a
    # The picture darkens towards the plate.
    if not back:
        out *= 1 - 0.75 * np.clip((y - (PLATE[1] - 34)) / 40, 0, 1)[..., None] ** 1.5
    rim = np.maximum(whole, -hole)
    plate = sdf_cut(x, y, cx, PLATE[1] + PLATE[3] / 2, PLATE[2] / 2, PLATE[3] / 2, 9)

    def metal(d, bevel, dim=1.0):
        gyy, gxx = np.gradient(d, 1 / K_)
        on = np.clip((bevel + d) / 0.8, 0, 1)
        nx, ny = gxx * on, gyy * on
        diff = np.clip((-0.45 * nx - 0.68 * ny + 0.6) / np.sqrt(nx * nx + ny * ny + 1) / 0.95, 0, 1)
        sheen = 0.5 + 0.5 * np.sin(0.045 * (y * 1.2 + x * 0.7) + 3 * ny)
        return ramp(METAL[kind], 0.05 + dim * (0.68 * diff + 0.3 * sheen * diff))

    edge = np.array((3, 5, 8), np.float32)
    out = out * (1 - fill(rim - 1.4) * 0.8) + edge * fill(rim - 1.4) * 0.8
    out = out * (1 - fill(rim)) + metal(rim, 2.4) * fill(rim)
    glow = np.exp(-np.maximum(-hole, 0) / 5) * (hole < 0)
    out = 255 - (255 - np.clip(out, 0, 255)) * (1 - np.array(colour) / 255 * (glow * 0.5)[..., None])
    if not back:
        out = out * (1 - fill(plate - 2.6) * 0.9) + edge * fill(plate - 2.6) * 0.9
        out = out * (1 - fill(plate - 1.4)) + metal(plate - 1.4, 2.0) * fill(plate - 1.4)
        inner = np.array(METAL[kind][0][1], np.float32) * 0.45 + np.array((8, 11, 16)) * 0.6
        shade = inner * (0.8 + 0.5 * np.clip((y - PLATE[1]) / PLATE[3], 0, 1))[..., None]
        out = out * (1 - fill(plate + 1.6)) + shade * fill(plate + 1.6)
        # Its stones, one for each step up: over the plate's top edge.
        for i in range(rank):
            sx, sy, r = cx + (i - (rank - 1) / 2) * 15, PLATE[1] - 1, 6.4
            d = (np.abs(x - sx) + np.abs(y - sy) - r) / math.sqrt(2)
            out = out * (1 - fill(d - 1.8)) + edge * fill(d - 1.8)
            out = out * (1 - fill(d - 0.9)) + metal(d - 0.9, 0.9) * fill(d - 0.9)
            side = np.where(x < sx, np.where(y < sy, 1.25, 0.8), np.where(y < sy, 0.95, 0.5))
            gem = np.clip(np.array(colour) * side[..., None] + 40 * (y < sy)[..., None], 0, 255)
            out = out * (1 - fill(d + 0.6)) + gem * fill(d + 0.6)
    a = fill(whole)
    im = np.concatenate([np.clip(out, 0, 255) * a, a * 255], -1).reshape(H, K_, W, K_, 4).mean((1, 3))
    al = im[..., 3:]
    im[..., :3] = np.where(al > 0.5, im[..., :3] * 255 / np.maximum(al, 0.5), (7, 10, 15))
    return Image.fromarray(np.clip(im + 0.5, 0, 255).astype(np.uint8), "RGBA")


def sheets(folder):
    os.makedirs(os.path.join(ROOT, "assets/cards"), exist_ok=True)
    made = [frame(r, Image.open(os.path.join(folder, i + ".png")), RARITY[r][1] + 1, RARITY[r][0]) for i, r, _ in CARDS]
    made.append(frame("back", Image.open(os.path.join(folder, "Back.png")), 0, (120, 210, 255)))
    per = ACROSS * DOWN
    for n in range(math.ceil(len(made) / per)):
        rows = math.ceil(len(made[n * per:(n + 1) * per]) / ACROSS)
        sheet = Image.new("RGBA", (SHEET, SHEET if rows == DOWN else rows * H), (7, 10, 15, 0))
        for i, c in enumerate(made[n * per:(n + 1) * per]):
            sheet.paste(c, (i % ACROSS * W, i // ACROSS * H))
        p = os.path.join(ROOT, "assets/cards", "cards_%d.png" % (n + 1))
        sheet.save(p, optimize=True)
        print(p, os.path.getsize(p) // 1024, "KB")
    # All of them on a page, named as the game does.
    f = os.environ.get("FONT", "/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf")
    cols, gap = 9, 14
    rows = math.ceil(len(made) / cols)
    page = Image.new("RGB", (cols * (W + gap) + gap, rows * (H + gap) + gap), (13, 17, 23))
    d = ImageDraw.Draw(page)
    for i, c in enumerate(made):
        at = (gap + i % cols * (W + gap), gap + i // cols * (H + gap))
        page.paste(c, at, c)
        if i < len(CARDS):
            name = CARDS[i][2].upper()
            size = 23
            while ImageFont.truetype(f, size).getlength(name) > PLATE[2] - 16:
                size -= 1
            d.text((at[0] + W / 2, at[1] + PLATE[1] + PLATE[3] / 2 + 1), name, (240, 246, 252), ImageFont.truetype(f, size), "mm")
    page.save(os.path.join(folder, "board.png"))


if __name__ == "__main__":
    args = [a for a in sys.argv[1:] if a != "--draft"]
    if args[0] == "scenes":
        scenes(os.path.abspath(args[1]), "--draft" in sys.argv, args[2:])
    else:
        sheets(os.path.abspath(args[1]))
