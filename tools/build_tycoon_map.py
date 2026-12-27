#!/usr/bin/env python3
"""Builds the Tycoon pack's map from this one script:

    python3 tools/build_tycoon_map.py && python3 tools/check_tycoon_map.py

writes src/ServerStorage/Packs/Tycoon/Maps/TY_IceWorks.model.json. Change it
here and run it again rather than editing the JSON by hand -- or build your own
in Studio: every piece is a plain box, to swap for your own models.

TY_ICEWORKS   six plots, three a side of a street in the snow. Each is an ice
              works: saws drop blocks on a belt, a polisher and an engraver
              make them worth more, a hall goes up round it, stairs, a floor over
              it with a deep drill that feeds the same belt, a gun rack each on
              both floors, and a beacon when it is all done. Ice crystals in the
              street pay whoever shoots them.

A plot is written once (`plot`), its middle at 0, its front to the street at +z,
and put down six times, the south side turned half round. What a button buys is
a Model named so in the plot (docs/TYCOON.md).
"""
import json
import math
import os

from build_mp_maps import DECOR, IDENT, INVISIBLE, ROOT, Map, light, rgb, yaw_to

OUT = os.path.join(ROOT, "src", "ServerStorage", "Packs", "Tycoon", "Maps")

SNOW, ICE, DEEP = rgb(232, 240, 248), rgb(170, 214, 240), rgb(74, 150, 206)
STEEL, DARK, PALE = rgb(92, 104, 118), rgb(44, 50, 58), rgb(150, 164, 178)
TIMBER, PLANK, GROUND = rgb(104, 76, 54), rgb(138, 102, 72), rgb(150, 160, 172)
WARM, GOLD, RED, CYAN = rgb(255, 206, 140), rgb(255, 206, 84), rgb(235, 80, 66), rgb(110, 226, 255)
ACCENTS = [rgb(196, 62, 54), rgb(222, 146, 44), rgb(74, 160, 92), rgb(48, 150, 170), rgb(62, 104, 196), rgb(136, 84, 186)]

FLOOR2 = 14          # the upper floor
BELT_X = -18


class Works(Map):
    """A Map whose pieces can go in models, and be put down turned."""

    def __init__(self, name):
        super().__init__(name)
        self.at, self.turned = (0, 0), False

    def part(self, name, pos, size, color, material, ori=None, **kw):
        ori = ori or IDENT
        if self.turned:
            pos = (-pos[0], pos[1], -pos[2])
            ori = [[-v + 0.0 for v in ori[0]], ori[1], [-v + 0.0 for v in ori[2]]]
        return super().part(name, (pos[0] + self.at[0], pos[1], pos[2] + self.at[1]), size, color, material, ori=ori, **kw)

    def one(self, *a, **kw):
        self.box(*a, twice=False, **kw)

    def model(self, name, tags=None, attrs=None):
        return Inside(self, name, tags, attrs)

    def write(self, attrs):
        count = [0]

        def look(nodes, where):
            names = [n["name"] for n in nodes]
            twice = sorted({n for n in names if names.count(n) > 1})
            assert not twice, "two of a name in %s: %s" % (where, twice)
            for n in nodes:
                count[0] += n["className"] in ("Part", "WedgePart")
                look([c for c in n.get("children", []) if "Size" in c.get("properties", {}) or c["className"] == "Model"], n["name"])
        look(self.parts, self.name)
        os.makedirs(OUT, exist_ok=True)
        path = os.path.join(OUT, self.name + ".model.json")
        with open(path, "w") as f:
            f.write(json.dumps({"className": "Folder", "attributes": attrs, "children": self.parts}, indent=1))
            f.write("\n")
        print("wrote %s: %d parts" % (os.path.relpath(path, ROOT), count[0]))


class Inside:
    """`with m.model("Saw1"):` -- what is put down within goes into that Model."""

    def __init__(self, m, name, tags, attrs):
        self.m = m
        self.node = {"name": name, "className": "Model", "children": []}
        if tags:
            self.node["properties"] = {"Tags": {"Tags": list(tags)}}
        if attrs:
            self.node["attributes"] = attrs

    def __enter__(self):
        self.outer = self.m.parts
        self.outer.append(self.node)
        self.m.parts = self.node["children"]

    def __exit__(self, *_):
        self.m.parts = self.outer


def button(m, buys, x, z, price, after=None, label=None, y=0):
    attrs = {"Buys": buys, "Price": price}
    if after:
        attrs["After"] = after
    if label:
        attrs["Label"] = label
    m.part("Button_" + buys, (x, y + 0.1, z), (3.6, 0.2, 3.6), RED, "Neon", tags=["tycoon_button"], attrs=attrs, CanCollide=False, CastShadow=False)


def saw(m, n, z, value, every, accent, twin=False):
    """An ice saw over the belt: a block of ice on top, a blade in it."""
    with m.model("Saw%d" % n):
        for k, x in (("L", BELT_X - 3.1), ("R", BELT_X + 3.1)):
            m.one("Leg_" + k, x - 0.35, x + 0.35, 0, 7, z - 0.8, z + 0.8, STEEL, "Metal")
            m.one("Foot_" + k, x - 0.7, x + 0.7, 0, 0.4, z - 1.3, z + 1.3, DARK, "Metal")
        m.one("Bed", BELT_X - 3.6, BELT_X + 3.6, 7, 7.8, z - 1.6, z + 1.6, accent, "Metal")
        m.one("Block", BELT_X - 2.6, BELT_X + 0.2, 7.8, 10.6, z - 1.2, z + 1.2, ICE, "Ice", CastShadow=False)
        for k, x in enumerate((1.2, -1.2) if twin else (1.2,), 1):
            m.part("Blade_%d" % k, (BELT_X + x, 9, z), (0.25, 4.4, 4.4), PALE, "DiamondPlate", Shape="Cylinder", CanCollide=False)
        m.one("Motor", BELT_X + 1.7, BELT_X + 3.4, 7.8, 9.6, z - 1, z + 1, DARK, "Metal")
        m.part("Chute", (BELT_X, 6.4, z), (1.9, 1.2, 1.9), DARK, "Metal", tags=["tycoon_dropper"],
               attrs={"Value": value, "Every": every, "BlockColor": {"Color3": ICE}})


def gate(m, name, z, times, color, accent):
    """An upgrader: a lit arch the blocks go through."""
    with m.model(name):
        for k, x in (("L", BELT_X - 2.9), ("R", BELT_X + 2.9)):
            m.one("Post_" + k, x - 0.4, x + 0.4, 0, 5.4, z - 0.7, z + 0.7, STEEL, "Metal")
        m.one("Top", BELT_X - 3.3, BELT_X + 3.3, 5.4, 6.6, z - 1, z + 1, accent, "Metal")
        m.part("Lamp", (BELT_X, 6.8, z), (4, 0.4, 0.8), color, "Neon", **DECOR)
        m.part("Field", (BELT_X, 3.6, z), (4.8, 3.2, 0.9), color, "Neon", tags=["tycoon_upgrader"], attrs={"Times": times},
               Transparency=0.55, **{k: v for k, v in DECOR.items()})


def rack(m, name, weapon, x, y, z):
    """Guns on a wall, and the case one is taken from."""
    with m.model(name):
        m.one("Board", x + 1.6, x + 2, y + 1, y + 8, z - 3.4, z + 3.4, TIMBER, "WoodPlanks")
        for k in range(3):
            m.one("Gun_%d" % (k + 1), x + 1.3, x + 1.6, y + 4.6 + k, y + 5 + k, z - 2, z + 1.4, DARK, "Metal", CanCollide=False)
            m.one("Grip_%d" % (k + 1), x + 1.3, x + 1.6, y + 4.1 + k, y + 4.6 + k, z - 1.8, z - 1.2, DARK, "Metal", CanCollide=False)
        m.part("Case", (x, y + 1.4, z), (3, 2.8, 6), rgb(70, 84, 70), "Metal", tags=["GlacierUse", "tycoon_giver"],
               attrs={"Weapon": weapon, "UseVerb": "Take", "UseLabel": weapon})
        m.part("Glow", (x - 0.2, y + 2.9, z), (2.2, 0.2, 5), CYAN, "Neon", **DECOR)


def plot(m, n, x, z, turned):
    accent = ACCENTS[n - 1]
    m.at, m.turned = (x, z), turned
    with m.model("Plot%d" % n, tags=["tycoon_plot"], attrs={"Order": n}):
        # ---- there from the start --------------------------------------------
        m.one("Ground", -30, 30, -1, 0, -30, 30, GROUND, "Concrete")
        m.one("Yard", -30, 30, 0, 0.05, 11, 30, SNOW, "Snow", CanCollide=False)
        m.one("Bank_W", -31, -30, -1, 2.4, -31, 30, SNOW, "Snow")
        m.one("Bank_E", 30, 31, -1, 2.4, -31, 30, SNOW, "Snow")
        m.one("Bank_N", -30, 30, -1, 2.4, -31, -30, SNOW, "Snow")
        m.part("Spawn", (0, 0.1, 25), (5, 0.2, 5), CYAN, "Neon", tags=["tycoon_spawn"], Transparency=0.5, **DECOR)
        for k, px in (("L", -8.4), ("R", 8.4)):
            m.one("SignPost_" + k, px - 0.5, px + 0.5, 0, 15.4, 28.6, 29.6, TIMBER, "Wood")
        # (Its front to the street.)
        m.part("Sign", (0, 13, 29.1), (15.8, 4, 0.5), DARK, "Metal", ori=yaw_to(0, -1), tags=["tycoon_sign"], attrs={"Text": "%s'S ICE WORKS"})
        m.one("SignTrim", -8.9, 8.9, 15.2, 15.8, 28.4, 29.8, accent, "Metal")

        m.part("Belt", (BELT_X, 1.75, -5.7), (4, 0.5, 42.6), DARK, "DiamondPlate", ori=yaw_to(0, -1), tags=["tycoon_conveyor"], attrs={"Speed": 8})
        for k, bx in (("L", BELT_X - 2.2), ("R", BELT_X + 2.2)):
            m.one("Rail_" + k, bx - 0.2, bx + 0.2, 1.4, 2.4, -27, 15, accent, "Metal")
        for k, bz in enumerate((-26, -15.5, -5, 5, 13), 1):
            m.one("BeltLeg_%d" % k, BELT_X - 1.6, BELT_X + 1.6, 0, 1.5, bz - 0.4, bz + 0.4, STEEL, "Metal")
        m.part("Collector", (BELT_X, 2.8, 17.4), (7, 5.6, 4.8), STEEL, "Metal", tags=["tycoon_collector"])
        m.one("Mouth", BELT_X - 2.2, BELT_X + 2.2, 1.6, 4.4, 14.9, 15.2, DARK, "Neon", **DECOR)
        m.one("CollectorTop", BELT_X - 3.8, BELT_X + 3.8, 5.6, 6.2, 14.7, 20.1, accent, "Metal")
        m.part("Pad", (BELT_X, 0.1, 23.4), (6, 0.2, 5), GOLD, "Neon", tags=["tycoon_pad"], CanCollide=False, CastShadow=False)

        # ---- the line ----------------------------------------------------------
        saw(m, 1, -8, 4, 2, accent)
        saw(m, 2, -13, 4, 2, accent)
        saw(m, 3, -18, 8, 2, accent)
        saw(m, 4, -23, 20, 2, accent, twin=True)
        button(m, "Saw1", -11, -8, 0, label="Ice Saw")
        button(m, "Saw2", -11, -13, 30, "Saw1", "Second Saw")
        button(m, "Saw3", -11, -18, 90, "Saw2", "Better Saw")
        button(m, "Saw4", -11, -23, 900, "Saw3, Walls", "Twin Saw")
        gate(m, "Polisher", 3, 1.5, CYAN, accent)
        gate(m, "Engraver", 7, 2, rgb(255, 120, 220), accent)
        button(m, "Polisher", -11, 3, 400, "Walls", "Polisher x1.5")
        button(m, "Engraver", -11, 7, 10000, "Polisher, Roof", "Engraver x2")
        with m.model("AutoCollector"):
            m.part("Tank", (-26, 3, 17.4), (4.4, 6, 4.4), PALE, "Metal", tags=["tycoon_auto"])
            m.one("TankTop", -28.4, -23.6, 6, 6.5, 15, 19.8, accent, "Metal")
            m.one("Pipe", -24, -21.4, 3.4, 4.6, 16.8, 18, DARK, "Metal")
            m.part("TankLight", (-26, 6.8, 17.4), (1.4, 0.6, 1.4), GOLD, "Neon", **DECOR)
        button(m, "AutoCollector", -26, 23.6, 8000, "Polisher", "Collects By Itself")

        # ---- the hall ----------------------------------------------------------
        with m.model("Walls"):
            for name, axis, at, a0, a1, gaps in (
                    ("Front", "x", 10, -26, 26, [(8, 8, 0, 10), (BELT_X, 5.6, 0, 6.8), (-5, 7, 4, 9), (20, 6, 4, 9)]),
                    ("Back", "x", -28, -26, 26, [(0, 12, 5, 10)]),
                    ("West", "z", -26, -27.5, 9.5, [(-16, 8, 5, 10)]),
                    ("East", "z", 26, -27.5, 9.5, [(-16, 6, 5, 10)])):
                m.wall(name, axis, at, a0, a1, 0, 13, gaps, PLANK, "WoodPlanks", twice=False)
            m.one("Glass_1", -8.5, -1.5, 4, 9, 9.9, 10.1, ICE, "Glass", Transparency=0.6, CastShadow=False)
            m.one("Glass_2", 17, 23, 4, 9, 9.9, 10.1, ICE, "Glass", Transparency=0.6, CastShadow=False)
            m.one("Glass_3", -6, 6, 5, 10, -28.1, -27.9, ICE, "Glass", Transparency=0.6, CastShadow=False)
            m.one("Glass_4", -26.1, -25.9, 5, 10, -20, -12, ICE, "Glass", Transparency=0.6, CastShadow=False)
            m.one("Glass_5", 25.9, 26.1, 5, 10, -19, -13, ICE, "Glass", Transparency=0.6, CastShadow=False)
            m.one("Lintel", 3.4, 12.6, 10, 10.8, 9.2, 10.8, accent, "Metal")
        button(m, "Walls", 16, 16, 150, "Saw2", "Walls")
        with m.model("Lamps"):
            for k, (lx, lz) in enumerate(((-25, -4), (25, -4), (-25, -24), (25, -24)), 1):
                m.part("Lamp_%d" % k, (lx, 10.8, lz), (0.8, 0.8, 4), WARM, "Neon", children=[light(1.3, 30, WARM)], **DECOR)
        button(m, "Lamps", 2, 3, 250, "Walls")
        with m.model("Roof"):
            m.one("Slab", -26.5, 26.5, 13, FLOOR2, -28.5, 10.5, STEEL, "Metal")
            for k, bx in enumerate((-9, 9), 1):
                m.one("Beam_%d" % k, bx - 0.5, bx + 0.5, 12, 13, -27.5, 9.5, TIMBER, "Wood")
        button(m, "Roof", 2, -20, 1500, "Lamps, Saw3")
        rack(m, "Armory", "M1911", 23.4, 0, -5)
        button(m, "Armory", 18, -5, 1000, "Walls", "Pistol Case")

        # ---- the floor over it ------------------------------------------------
        with m.model("Stairs"):
            m.ramp("Ramp", 26.5, 30, -18, 8, 0, FLOOR2, "n", TIMBER, "WoodPlanks", twice=False)
            m.one("Landing", 26.5, 30, 13, FLOOR2, -24, -18, TIMBER, "WoodPlanks")
            m.one("LandingPost", 29, 30, 0, 13, -24, -23, TIMBER, "Wood")
        button(m, "Stairs", 22, 16, 2000, "Roof")
        with m.model("UpperFloor"):
            for name, axis, at, a0, a1, gaps in (
                    ("Front2", "x", 10, -26, 26, [(-12, 14, 17, 23), (12, 14, 17, 23)]),
                    ("Back2", "x", -28, -26, 26, [(-12, 10, 17, 23), (12, 10, 17, 23)]),
                    ("West2", "z", -26, -27.5, 9.5, [(-9, 14, 17, 23)]),
                    ("East2", "z", 26, -27.5, 9.5, [(-21, 6, FLOOR2, 23), (0, 10, 17, 23)])):
                m.wall(name, axis, at, a0, a1, FLOOR2, 26, gaps, PALE, "Metal", twice=False)
            for k, (a, b, at) in enumerate(((-19, -5, 10), (5, 19, 10), (-17, -7, -28), (7, 17, -28)), 1):
                m.one("Pane_%d" % k, a, b, 17, 23, at - 0.1, at + 0.1, ICE, "Glass", Transparency=0.6, CastShadow=False)
            m.one("Pane_5", -26.1, -25.9, 17, 23, -16, -2, ICE, "Glass", Transparency=0.6, CastShadow=False)
            m.one("Pane_6", 25.9, 26.1, 17, 23, -5, 5, ICE, "Glass", Transparency=0.6, CastShadow=False)
            m.one("Top", -27.5, 27.5, 26, 27, -29.5, 11.5, accent, "Metal")
            m.one("TopSnow", -27, 27, 27, 27.4, -29, 11, SNOW, "Snow")
            for k, lx in enumerate((-14, 14), 1):
                m.part("Light_%d" % k, (lx, 25.7, -12), (8, 0.4, 1.2), rgb(214, 238, 255), "Neon", children=[light(1.2, 34, rgb(214, 238, 255))], **DECOR)
        button(m, "UpperFloor", 18, -21, 3000, "Stairs", "Upper Floor", y=FLOOR2)
        with m.model("Drill"):
            y = FLOOR2
            m.part("DrillBelt", (-5.7, y + 1.75, -2), (3.4, 0.5, 23.4), DARK, "DiamondPlate", ori=yaw_to(1, 0), tags=["tycoon_conveyor"], attrs={"Speed": 8})
            for k, bz in (("N", -3.9), ("S", -0.1)):
                m.one("DrillRail_" + k, -17.4, 6, y + 1.4, y + 2.4, bz - 0.2, bz + 0.2, accent, "Metal")
            for k, bx in enumerate((-15, -6, 3), 1):
                m.one("DrillLeg_%d" % k, bx - 0.4, bx + 0.4, y, y + 1.5, -3.2, -0.8, STEEL, "Metal")
            m.one("Tube", BELT_X - 1.7, BELT_X + 1.3, 5, y + 1.8, -3.6, -0.4, CYAN, "Glass", Transparency=0.7, CanCollide=False, CanQuery=False, CastShadow=False)
            for k, (px, pz) in enumerate(((0.6, -4.8), (5.4, -4.8), (0.6, 0.8), (5.4, 0.8)), 1):
                m.one("Tower_%d" % k, px - 0.4, px + 0.4, y, y + 9, pz - 0.4, pz + 0.4, STEEL, "Metal")
            m.one("TowerTop", 0, 6, y + 9, y + 10, -5.4, 1.4, accent, "Metal")
            m.part("Bit", (3, y + 6, -2), (2.6, 1.6, 2.6), DARK, "Metal", tags=["tycoon_dropper"],
                   attrs={"Value": 75, "Every": 2.5, "BlockSize": 1.6, "BlockColor": {"Color3": DEEP}})
            m.part("Shaft", (3, y + 7.9, -2), (2.2, 1.6, 1.6), PALE, "Metal", ori=[[0, -1, 0], [1, 0, 0], [0, 0, 1]], Shape="Cylinder")
        button(m, "Drill", -2, 5, 6000, "UpperFloor", "Deep Drill", y=FLOOR2)
        rack(m, "RifleRack", "M4A1", 23.4, FLOOR2, -10)
        button(m, "RifleRack", 18, -10, 12000, "UpperFloor, Armory", "Rifle Case", y=FLOOR2)
        with m.model("Beacon"):
            m.part("Base", (0, 28.2, -9), (7, 1.6, 7), DARK, "Metal")
            m.part("Mast", (0, 35, -9), (1.4, 12, 1.4), STEEL, "Metal")
            m.part("Flame", (0, 43, -9), (4.4, 4.4, 4.4), CYAN, "Neon", Shape="Ball", children=[light(3, 60, CYAN)], CastShadow=False)
            m.part("Beam", (0, 145, -9), (1.6, 200, 1.6), accent, "Neon", Transparency=0.6, **DECOR)
        button(m, "Beacon", 2, -20, 25000, "Drill, Engraver", y=FLOOR2)
    m.at, m.turned = (0, 0), False


def pine(m, n, x, z, s):
    g = rgb(52, 92, 72)
    with m.model("Pine%d" % n):
        m.part("Trunk", (x, 2 * s, z), (1.1 * s, 5 * s, 1.1 * s), TIMBER, "Wood")
        for k, (y, w) in enumerate(((5, 7), (8, 5.2), (10.8, 3.2)), 1):
            ori = yaw_to(math.sin(n * 1.7 + k), math.cos(n * 1.7 + k))
            m.part("Needles_%d" % k, (x, y * s, z), (w * s, 2.4 * s, w * s), g, "Grass", ori=ori, CanCollide=False)
            m.part("Snow_%d" % k, (x, (y + 1.35) * s, z), (w * s * 0.86, 0.4 * s, w * s * 0.86), SNOW, "Snow", ori=ori, CanCollide=False, CastShadow=False)


def crystal(m, n, x, z, big=False):
    s = 1.7 if big else 1
    with m.model("Crystal%d" % n, tags=["Destructible", "tycoon_bounty"],
                 attrs={"MaxHealth": 700 if big else 130, "RespawnTime": 120 if big else 60, "BreakEffect": "shatter", "Worth": 600 if big else 100}):
        for k, (dx, dz, w, h, lean) in enumerate(((0, 0, 2.6, 6.4, 0.12), (1.6, 0.8, 1.7, 4, -0.36), (-1.3, 1.1, 1.5, 3.4, 0.42)), 1):
            c, si = math.cos(lean), math.sin(lean)
            ori = [[round(c, 5), round(-si, 5), 0], [round(si, 5), round(c, 5), 0], [0, 0, 1]]
            m.part("Shard_%d" % k, (x + dx * s, h * s / 2 - 0.5, z + dz * s), (w * s, h * s, w * s), DEEP if big else ICE, "Glass" if k == 1 else "Ice",
                   ori=ori, Transparency=0.15, CastShadow=False)


def iceworks():
    m = Works("TY_IceWorks")
    X, Z = 114, 94
    m.one("Snowfield", -X, X, -3, -0.4, -Z, Z, SNOW, "Snow")
    m.one("Road", -X, X, -0.4, -0.2, -11, 11, rgb(86, 94, 104), "Asphalt", CanCollide=True)
    for k in range(9):
        m.one("RoadLine_%d" % (k + 1), -100 + k * 24, -92 + k * 24, -0.2, -0.15, -0.4, 0.4, rgb(224, 232, 240), "SmoothPlastic", CanCollide=False, CastShadow=False)
    n = 0
    for z, turned in ((-54, False), (54, True)):
        for x in (-72, 0, 72):
            n += 1
            plot(m, n, x, z, turned)
            # (From the plot's front to the road.)
            side = 1 if z < 0 else -1
            m.one("Path_%d" % n, x - 8, x + 8, -0.4, -0.1, min(side * -24, side * -11), max(side * -24, side * -11), GROUND, "Cobblestone")
    for k, (x, z) in enumerate(((-36, 0), (36, 0), (-36, -88), (36, 88), (-108, -40), (108, 40)), 1):
        crystal(m, k, x, z)
    crystal(m, 7, -106, 0, True)
    crystal(m, 8, 106, 0, True)
    for k, (x, z, s) in enumerate(((-36, -36, 1), (36, -40, 1.2), (-36, 40, 1.15), (36, 36, 0.95), (-108, -70, 1.2), (-108, 66, 1), (108, -66, 1.05), (108, 72, 1.2),
                                   (-36, -66, 1.1), (36, 66, 1), (0, -90, 1.1), (0, 90, 1.15)), 1):
        pine(m, k, x, z, s)
    for k, (x, z, dx) in enumerate(((-18, 6, 1), (18, -6, -1), (-54, -6, 1), (54, 6, -1)), 1):
        m.part("SpawnAny_%d" % k, (x, 0, z), (4, 0.4, 4), CYAN, "SmoothPlastic", tags=["spawn_any"], ori=yaw_to(-dx, 0), **INVISIBLE)
    for k, x in enumerate((-54, -18, 18, 54), 1):
        for side in (-1, 1):
            m.one("StreetPost_%d%s" % (k, "N" if side < 0 else "S"), x - 0.4, x + 0.4, -0.4, 13, side * 14 - 0.4, side * 14 + 0.4, DARK, "Metal")
            m.part("StreetLamp_%d%s" % (k, "N" if side < 0 else "S"), (x, 13.2, side * 13), (1.2, 0.5, 3), WARM, "Neon", children=[light(1.2, 36, WARM)], **DECOR)
    m.bounds(X, Z, 18, rgb(150, 196, 226), "Glacier")
    m.region("IceWorks", "Ice Works", {
        "World_Temperature": 6, "World_Wind": 4, "World_WindDirection": 40, "Lighting_ClockTime": 10.4, "Lighting_Brightness": 2.4,
        "Lighting_Ambient": {"Color3": rgb(112, 124, 140)}, "Lighting_OutdoorAmbient": {"Color3": rgb(150, 162, 178)},
        "Lighting_ExposureCompensation": 0, "Lighting_FogColor": {"Color3": rgb(206, 224, 240)}, "Lighting_FogStart": 160, "Lighting_FogEnd": 900,
    })
    m.areas([("The Street", -X, X, -4, 60, -23, 23, 1)])
    m.write({"DisplayName": "Ice Works"})


if __name__ == "__main__":
    iceworks()
