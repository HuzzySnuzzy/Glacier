#!/usr/bin/env python3
"""Builds the Tycoon pack's map from this one script:

    python3 tools/build_tycoon_map.py && python3 tools/check_tycoon_map.py

writes src/ServerStorage/Packs/Tycoon/Maps/TY_IceWorks.model.json. Change it
here and run it again rather than editing the JSON by hand -- or build your own
in Studio: every piece is a plain box, to swap for your own models.

TY_ICEWORKS   a glacier field with an ice works on each side of it, three and three.
              Glacier ice stands right outside every gate. West, under the mountain,
              the Deep Frost Cave (it melts half as fast in there); east, in the open,
              a crater of volcanic permafrost (it melts faster, and takes a better
              pick). In the middle, rings of stones where cosmic ice comes down while
              a blizzard blows.

A PLOT        a hopper over the start of a belt, there from the start. Everything else
              is bought: sleds, picks, machines over the belt, drones that bring ice by
              themselves, a hall round it all, a floor over that, a beacon.

A plot is written once (`plot`), its middle at 0, its front to the field at +z,
and put down six times, the south side turned half round. What a button buys is
a Model named so in the plot (docs/TYCOON.md).
"""
import json
import math
import os
import random

from build_mp_maps import DECOR, IDENT, INVISIBLE, ROOT, Map, light, rgb, yaw_to

OUT = os.path.join(ROOT, "src", "ServerStorage", "Packs", "Tycoon", "Maps")

SNOW, ICE, DEEP = rgb(232, 240, 248), rgb(176, 220, 245), rgb(74, 150, 206)
STEEL, DARK, PALE = rgb(92, 104, 118), rgb(44, 50, 58), rgb(150, 164, 178)
TIMBER, PLANK, GROUND = rgb(104, 76, 54), rgb(138, 102, 72), rgb(150, 160, 172)
WARM, GOLD, RED, CYAN = rgb(255, 206, 140), rgb(255, 206, 84), rgb(235, 80, 66), rgb(110, 226, 255)
PINK, EMBER, VIOLET = rgb(255, 120, 220), rgb(255, 112, 36), rgb(186, 120, 255)
BASALT, COAL, GLACIER = rgb(66, 60, 64), rgb(46, 42, 46), rgb(150, 190, 220)
ACCENTS = [rgb(196, 62, 54), rgb(222, 146, 44), rgb(74, 160, 92), rgb(48, 150, 170), rgb(62, 104, 196), rgb(136, 84, 186)]

FLOOR2 = 14                  # the upper floor
BELT_X = -18
X, Z = 216, 116              # as far as it goes
FIELD, WIDE = 110, 46        # the field ends there, and the cave and the crater begin; how wide those are
ROWS = 84                    # the middle of a plot, from the middle of the field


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


def spin(a, lean=0.0):
    """Turned `a` about the upright, then leant over sideways by `lean`."""
    c, s, cl, sl = math.cos(a), math.sin(a), math.cos(lean), math.sin(lean)
    return [[round(v, 5) + 0.0 for v in row] for row in ((c * cl, -c * sl, s), (sl, cl, 0), (-s * cl, s * sl, c))]


def words(face, text, color, size=40):
    return {"name": "Words", "className": "SurfaceGui", "properties": {"Face": face, "SizingMode": "PixelsPerStud", "PixelsPerStud": size, "LightInfluence": 0.4},
            "children": [{"name": "Text", "className": "TextLabel", "properties": {
                "Size": {"UDim2": [[0.94, 0], [0.9, 0]]}, "Position": {"UDim2": [[0.03, 0], [0.05, 0]]}, "BackgroundTransparency": 1,
                "Text": text, "TextScaled": True, "TextColor3": color, "Font": "Oswald"}}]}


# ---------------------------------------------------------------- what is on a plot

def machine(m, name, z, times, makes, color, accent):
    """An upgrader: something the ice goes through on the belt."""
    with m.model(name):
        for k, x in (("L", BELT_X - 2.9), ("R", BELT_X + 2.9)):
            m.one("Post_" + k, x - 0.4, x + 0.4, 0, 5.4, z - 1.9, z + 1.9, STEEL, "Metal")
        m.one("Top", BELT_X - 3.3, BELT_X + 3.3, 5.4, 6.4, z - 2.2, z + 2.2, accent, "Metal")
        m.part("Field", (BELT_X, 3.6, z), (4.8, 3.2, 0.9), color, "Neon", tags=["tycoon_upgrader"], attrs={"Times": times, "Makes": makes}, Transparency=0.55, **DECOR)
        if name == "Crusher":
            for k, dz in (("A", -0.9), ("B", 0.9)):
                m.part("Roller_" + k, (BELT_X, 5, z + dz), (4.8, 1.7, 1.7), PALE, "DiamondPlate", Shape="Cylinder", CanCollide=False)
            m.one("Motor", BELT_X + 0.6, BELT_X + 3, 6.4, 8.2, z - 1.2, z + 1.2, DARK, "Metal")
            m.one("Stack", BELT_X - 2.6, BELT_X - 1.4, 6.4, 9.4, z - 0.6, z + 0.6, DARK, "Metal")
        elif name == "Melter":
            m.part("Tank", (BELT_X, 8.4, z), (4.2, 4, 4), color, "Glass", ori=spin(0, math.pi / 2), Shape="Cylinder", Transparency=0.3, CastShadow=False)
            m.part("Lid", (BELT_X, 10.8, z), (0.5, 4.4, 4.4), DARK, "Metal", ori=spin(0, math.pi / 2), Shape="Cylinder")
            m.one("Pipe", BELT_X - 3.2, BELT_X - 2.2, 6.4, 9.6, z - 0.5, z + 0.5, GOLD, "Metal")
            m.one("Burner", BELT_X - 2.4, BELT_X + 2.4, 5.1, 5.4, z - 1.6, z + 1.6, EMBER, "Neon", **DECOR)
        else:
            for k, x in (("L", -1.5), ("M", 0), ("R", 1.5)):
                m.one("Cutter_" + k, BELT_X + x - 0.25, BELT_X + x + 0.25, 4.6, 5.4, z - 1.4, z - 0.9, DARK, "Metal", CanCollide=False)
            m.one("Desk", BELT_X + 3.3, BELT_X + 4.6, 0, 3, z - 1.6, z + 1.6, STEEL, "Metal")
            m.one("Screen", BELT_X + 3.5, BELT_X + 3.7, 3, 4.8, z - 1.3, z + 1.3, color, "Neon", **DECOR)
            m.part("Prize", (BELT_X, 7.6, z), (1.3, 2.4, 1.3), color, "Glass", ori=spin(0.7), Transparency=0.2, CastShadow=False)


def dock(m, name, z, kind, every, color, accent, y=6.4):
    """Where a drone lets go of what it brings: over the belt, open to the sky."""
    with m.model(name):
        m.one("Post", BELT_X - 3.4, BELT_X - 2.8, 0, y + 0.3, z - 0.4, z + 0.4, STEEL, "Metal")
        m.one("Arm", BELT_X - 3.4, BELT_X - 1.3, y - 0.3, y + 0.1, z - 0.3, z + 0.3, STEEL, "Metal", CanCollide=False)
        m.part("Dock", (BELT_X, y, z), (2.6, 0.5, 2.2), accent, "Metal", tags=["tycoon_dropper"], attrs={"Drone": kind, "Every": every}, CanCollide=False)
        m.part("Ring", (BELT_X, y + 0.35, z), (1.9, 0.2, 1.6), color, "Neon", **DECOR)


def bench(m, name, z, y, color, perk):
    """A better pick, on its board over the bench it was made on."""
    with m.model(name, tags=["tycoon_perk"], attrs=perk):
        m.one("Bench", 21.6, 25, y, y + 2.8, z - 2.8, z + 2.8, TIMBER, "Wood")
        m.one("Board", 25, 25.4, y + 2.8, y + 8.6, z - 2.8, z + 2.8, PLANK, "WoodPlanks")
        m.part("Haft", (24.8, y + 5.6, z), (0.3, 4.6, 0.35), TIMBER, "Wood", ori=[[1, 0, 0], [0, 0.819, -0.574], [0, 0.574, 0.819]], CanCollide=False)
        m.part("Head", (24.75, y + 7.4, z + 1.3), (0.35, 0.6, 3.4), color, "Metal", ori=[[1, 0, 0], [0, 0.819, -0.574], [0, 0.574, 0.819]], CanCollide=False)
        m.one("Vice", 22, 22.8, y + 2.8, y + 3.6, z - 2, z - 1, DARK, "Metal", CanCollide=False)
        m.part("Glow", (24.7, y + 8.3, z), (0.3, 0.25, 4.6), color, "Neon", **DECOR)


# (As Systems/Tycoon/Shapes draws them behind you: where, how big, colour, material.)
SLEDS = {
    "Wood": [((0, .75, 0), (3, .25, 4.8), PLANK, "WoodPlanks"), ((-1.2, .3, 0), (.25, .5, 5.6), TIMBER, "Wood"), ((1.2, .3, 0), (.25, .5, 5.6), TIMBER, "Wood"),
             ((0, 1.15, 2.6), (2.65, .25, .25), TIMBER, "Wood"), ((-1.2, .85, 2.6), (.25, .9, .25), TIMBER, "Wood"), ((1.2, .85, 2.6), (.25, .9, .25), TIMBER, "Wood")],
    "Steel": [((0, .8, 0), (3.4, .25, 5.6), STEEL, "DiamondPlate"), ((-1.4, .35, 0), (.25, .6, 6.6), DARK, "Metal"), ((1.4, .35, 0), (.25, .6, 6.6), DARK, "Metal"),
              ((-1.7, 1.15, 0), (.2, .5, 5.6), PALE, "Metal"), ((1.7, 1.15, 0), (.2, .5, 5.6), PALE, "Metal"), ((0, 1.5, 2.9), (3.4, .25, .3), RED, "Metal")],
    "Insulated": [((0, .8, 0), (3.8, .4, 6.2), SNOW, "SmoothPlastic"), ((-1.5, .4, 0), (.3, .7, 7), DARK, "Metal"), ((1.5, .4, 0), (.3, .7, 7), DARK, "Metal"),
                  ((-1.9, 1.5, 0), (.35, 1.1, 6.2), SNOW, "SmoothPlastic"), ((1.9, 1.5, 0), (.35, 1.1, 6.2), SNOW, "SmoothPlastic"),
                  ((-1.9, 2.1, 0), (.4, .18, 6.3), CYAN, "Neon"), ((1.9, 2.1, 0), (.4, .18, 6.3), CYAN, "Neon")],
    "Motor": [((0, .9, 0), (4, .5, 7.4), DARK, "Metal"), ((0, .4, -.6), (.9, .7, 6), rgb(24, 26, 30), "Fabric"), ((-1.7, .35, .4), (.3, .6, 7.6), PALE, "Metal"), ((1.7, .35, .4), (.3, .6, 7.6), PALE, "Metal"),
              ((-2, 1.6, .4), (.35, 1, 6), RED, "SmoothPlastic"), ((2, 1.6, .4), (.35, 1, 6), RED, "SmoothPlastic"), ((0, 1.7, 3.7), (4.2, 1.2, .8), RED, "SmoothPlastic"),
              ((0, 1.7, -3.3), (2.4, 1.3, 1.2), STEEL, "Metal"), ((0, 1.9, 4.15), (2.6, .3, .2), WARM, "Neon")],
}


def sled(m, kind, x, z, perk):
    """Parked in the yard, its front to the field. (The one behind you is drawn: Haul.)"""
    with m.model(kind + "Sled", tags=["tycoon_perk"], attrs=dict(perk, Sled=kind)):
        for k, (at, size, color, material) in enumerate(SLEDS[kind], 1):
            m.part("Piece_%d" % k, (x + at[0], at[1], z + at[2]), size, color, material)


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
        # (Its front to the field.)
        m.part("Sign", (0, 13, 29.1), (15.8, 4, 0.5), DARK, "Metal", ori=yaw_to(0, -1), tags=["tycoon_sign"], attrs={"Text": "%s'S ICE WORKS"})
        m.one("SignTrim", -8.9, 8.9, 15.2, 15.8, 28.4, 29.8, accent, "Metal")

        # The belt, from the hopper by the gate to the loading bay at the back.
        m.part("Belt", (BELT_X, 1.75, 1.7), (4, 0.5, 50.6), DARK, "DiamondPlate", tags=["tycoon_conveyor"], attrs={"Speed": 9})
        for k, bx in (("L", BELT_X - 2.2), ("R", BELT_X + 2.2)):
            m.one("Rail_" + k, bx - 0.2, bx + 0.2, 1.4, 2.4, -22, 27, accent, "Metal")
        for k, bz in enumerate((-20.5, -10, -1, 8, 24), 1):
            m.one("BeltLeg_%d" % k, BELT_X - 1.6, BELT_X + 1.6, 0, 1.5, bz - 0.4, bz + 0.4, STEEL, "Metal")
        m.part("Hopper", (BELT_X, 5.2, 24.2), (3.6, 0.6, 3.6), DARK, "DiamondPlate", tags=["tycoon_hopper"], attrs={"Reach": 8})
        for k, (dx, dz) in enumerate(((-2.6, -2.2), (2.6, -2.2), (-2.6, 2.2), (2.6, 2.2)), 1):
            m.one("HopperLeg_%d" % k, BELT_X + dx - 0.3, BELT_X + dx + 0.3, 0, 5, 24.2 + dz - 0.3, 24.2 + dz + 0.3, STEEL, "Metal")
        for k, (dx, dz, w, l) in enumerate(((-2.4, 0, 0.5, 5.3), (2.4, 0, 0.5, 5.3), (0, -2.4, 4.3, 0.5), (0, 2.4, 4.3, 0.5)), 1):
            m.part("HopperSide_%d" % k, (BELT_X + dx, 6.2, 24.2 + dz), (w, 2.6, l), accent, "Metal")
        m.part("Bay", (BELT_X, 2.9, -25), (7, 5.8, 4.8), STEEL, "Metal", tags=["tycoon_collector"])
        m.one("Mouth", BELT_X - 2.2, BELT_X + 2.2, 1.6, 4.4, -22.6, -22.3, DARK, "Neon", **DECOR)
        m.one("BayTop", BELT_X - 3.8, BELT_X + 3.8, 5.8, 6.4, -27.4, -22.3, accent, "Metal")
        for k, (cx, cz, cy) in enumerate(((-11.6, -25.4, 0), (-8.2, -25.4, 0), (-10, -25.4, 2.6)), 1):
            m.one("Crate_%d" % k, cx - 1.3, cx + 1.3, cy, cy + 2.6, cz - 1.3, cz + 1.3, PLANK, "WoodPlanks")

        # ---- sleds, in the yard ------------------------------------------------
        sled(m, "Wood", 12, 24.5, {"Carry": 6})
        sled(m, "Steel", 16.6, 24.5, {"Carry": 10, "Melt": 0.7})
        sled(m, "Insulated", 21.4, 24.5, {"Carry": 16, "Melt": 0})
        sled(m, "Motor", 26.6, 24.5, {"Carry": 24, "Melt": 0, "Speed": 1.35})
        button(m, "WoodSled", 12, 18.4, 40, label="Wooden Sled")
        button(m, "SteelSled", 16.6, 18.4, 800, "WoodSled, SteelPick", "Steel Sled")
        button(m, "InsulatedSled", 21.4, 18.4, 17000, "SteelSled, Melter", "Insulated Sled")
        button(m, "MotorSled", 26.4, 18.4, 75000, "InsulatedSled, Sculptor", "Motor Sled")

        # ---- the line ----------------------------------------------------------
        machine(m, "Crusher", 4, 1.5, "Cubes", CYAN, accent)
        machine(m, "Melter", -5, 2, "Water", rgb(96, 186, 240), accent)
        machine(m, "Sculptor", -14.5, 2.5, "Sculpture", PINK, accent)
        button(m, "Crusher", -11, 4, 110, "WoodSled", "Crusher x1.5")
        button(m, "Melter", -11, -5, 2200, "Crusher, Walls", "Melter x2")
        button(m, "Sculptor", -10, -14.5, 42000, "Melter, Roof", "Sculptor x2.5")
        with m.model("FastHopper", tags=["tycoon_perk"], attrs={"Feed": 0.25}):
            m.one("Drive", BELT_X - 5.2, BELT_X - 3, 4.6, 6.6, 22.8, 25.6, DARK, "Metal")
            m.one("DriveLeg", BELT_X - 4.6, BELT_X - 3.8, 0, 4.6, 23.8, 24.6, STEEL, "Metal")
            m.part("DriveLight", (BELT_X - 4.1, 6.8, 24.2), (1.4, 0.4, 1.4), CYAN, "Neon", **DECOR)
        button(m, "FastHopper", -9.6, 20, 450, "SteelPick", "Fast Hopper")
        dock(m, "IceDrone", 19.4, "common", 3, ICE, accent)
        dock(m, "CaveDrone", 16.2, "uncommon", 4, rgb(60, 225, 255), accent)
        button(m, "IceDrone", -11, 15, 1200, "FastHopper", "Ice Drone")
        button(m, "CaveDrone", -6.4, 15, 11000, "IceDrone, ReinforcedPick", "Cave Drone")

        # ---- picks, on the east wall ---------------------------------------------
        bench(m, "SteelPick", 3.6, 0, PALE, {"Pick": 2, "Power": 2})
        bench(m, "ReinforcedPick", -5.4, 0, GOLD, {"Pick": 3, "Power": 4})
        bench(m, "CrystalPick", -14.4, 0, CYAN, {"Pick": 4, "Power": 8})
        button(m, "SteelPick", 17.6, 3.6, 260, "Crusher", "Steel Pick")
        button(m, "ReinforcedPick", 17.6, -5.4, 7000, "SteelPick, Walls", "Reinforced Pick")
        button(m, "CrystalPick", 17.6, -14.4, 100000, "ReinforcedPick, UpperFloor", "Crystal Pick")

        # ---- the hall ----------------------------------------------------------
        with m.model("Walls"):
            for name, axis, at, a0, a1, gaps in (
                    ("Front", "x", 10, -26, 26, [(6, 12, 0, 10), (BELT_X, 5.6, 0, 6.8), (-7, 7, 4, 9), (20, 6, 4, 9)]),
                    ("Back", "x", -28, -26, 26, [(0, 12, 5, 10)]),
                    ("West", "z", -26, -27.5, 9.5, [(-10, 12, 5, 10)]),
                    ("East", "z", 26, -27.5, 9.5, [])):
                m.wall(name, axis, at, a0, a1, 0, 13, gaps, PLANK, "WoodPlanks", twice=False)
            m.one("Glass_1", -10.5, -3.5, 4, 9, 9.9, 10.1, ICE, "Glass", Transparency=0.6, CastShadow=False)
            m.one("Glass_2", 17, 23, 4, 9, 9.9, 10.1, ICE, "Glass", Transparency=0.6, CastShadow=False)
            m.one("Glass_3", -6, 6, 5, 10, -28.1, -27.9, ICE, "Glass", Transparency=0.6, CastShadow=False)
            m.one("Glass_4", -26.1, -25.9, 5, 10, -16, -4, ICE, "Glass", Transparency=0.6, CastShadow=False)
            m.one("Lintel", -0.6, 12.6, 10, 10.8, 9.2, 10.8, accent, "Metal")
        button(m, "Walls", 6, 15, 160, "Crusher", "Walls")
        with m.model("Lamps"):
            for k, (lx, lz) in enumerate(((-25, -1), (25, -1), (-25, -20), (25, -20)), 1):
                m.part("Lamp_%d" % k, (lx, 10.8, lz), (0.8, 0.8, 4), WARM, "Neon", children=[light(1.3, 30, WARM)], **DECOR)
        button(m, "Lamps", 3, 3, 320, "Walls")
        with m.model("Roof"):
            m.one("Slab", -26.5, 26.5, 13, FLOOR2, -28.5, 10.5, STEEL, "Metal")
            for k, bx in enumerate((-9, 9), 1):
                m.one("Beam_%d" % k, bx - 0.5, bx + 0.5, 12, 13, -27.5, 9.5, TIMBER, "Wood")
        button(m, "Roof", 3, -12, 3500, "Lamps")
        # Something hot: whoever has it runs that bit quicker.
        with m.model("Cocoa", tags=["tycoon_perk"], attrs={"Speed": 1.12}):
            m.one("Counter", 3, 11, 0, 3, -26.8, -24.4, TIMBER, "Wood")
            m.one("CounterTop", 2.8, 11.2, 3, 3.3, -27, -24.2, PLANK, "WoodPlanks")
            m.part("Kettle", (5, 4.2, -25.6), (1.8, 1.7, 1.7), RED, "Metal", ori=spin(0, math.pi / 2), Shape="Cylinder", CanCollide=False)
            m.part("Hob", (5, 3.4, -25.6), (1.8, 0.2, 1.8), EMBER, "Neon", **DECOR)
            for k, cx in enumerate((8, 9.2, 10.2), 1):
                m.part("Mug_%d" % k, (cx, 3.7, -25.4), (0.8, 0.7, 0.7), SNOW, "SmoothPlastic", ori=spin(0, math.pi / 2), Shape="Cylinder", CanCollide=False)
        button(m, "Cocoa", 7, -20, 4500, "Roof", "Hot Cocoa")

        # ---- the floor over it ------------------------------------------------
        with m.model("Stairs"):
            m.ramp("Ramp", 26.5, 30, -18, 8, 0, FLOOR2, "n", TIMBER, "WoodPlanks", twice=False)
            m.one("Landing", 26.5, 30, 13, FLOOR2, -24, -18, TIMBER, "WoodPlanks")
            m.one("LandingPost", 29, 30, 0, 13, -24, -23, TIMBER, "Wood")
        button(m, "Stairs", 15, 13.4, 9000, "Roof, Melter")
        with m.model("UpperFloor"):
            for name, axis, at, a0, a1, gaps in (
                    ("Front2", "x", 10, -26, 26, [(-9, 14, 17, 23), (12, 14, 17, 23)]),
                    ("Back2", "x", -28, -26, 26, [(-12, 10, 17, 23), (12, 10, 17, 23)]),
                    ("West2", "z", -26, -27.5, 9.5, [(-9, 14, 17, 23)]),
                    ("East2", "z", 26, -27.5, 9.5, [(-21, 6, FLOOR2, 23), (0, 10, 17, 23)])):
                m.wall(name, axis, at, a0, a1, FLOOR2, 26, gaps, PALE, "Metal", twice=False)
            for k, (a, b, at) in enumerate(((-16, -2, 10), (5, 19, 10), (-17, -7, -28), (7, 17, -28)), 1):
                m.one("Pane_%d" % k, a, b, 17, 23, at - 0.1, at + 0.1, ICE, "Glass", Transparency=0.6, CastShadow=False)
            m.one("Pane_5", -26.1, -25.9, 17, 23, -16, -2, ICE, "Glass", Transparency=0.6, CastShadow=False)
            m.one("Pane_6", 25.9, 26.1, 17, 23, -5, 5, ICE, "Glass", Transparency=0.6, CastShadow=False)
            m.one("Top", -27.5, 27.5, 26, 27, -29.5, 11.5, accent, "Metal")
            m.one("TopSnow", -27, 27, 27, 27.4, -29, 11, SNOW, "Snow")
            for k, lx in enumerate((-10, 14), 1):
                m.part("Light_%d" % k, (lx, 25.7, -12), (8, 0.4, 1.2), rgb(214, 238, 255), "Neon", children=[light(1.2, 34, rgb(214, 238, 255))], **DECOR)
            # (What it is all for: the best of it, on show.)
            for k, (sx, sz, color) in enumerate(((-6, -24, ICE), (0, -24, rgb(60, 225, 255)), (6, -24, EMBER), (12, -24, VIOLET)), 1):
                m.one("Plinth_%d" % k, sx - 1.2, sx + 1.2, FLOOR2, FLOOR2 + 2.4, sz - 1.2, sz + 1.2, DARK, "Metal")
                m.part("Piece_%d" % k, (sx, FLOOR2 + 4.4, sz), (1.5, 4, 1.5), color, "Glass", ori=spin(0.5 * k, 0.12), Transparency=0.15, CanCollide=False, CastShadow=False)
        button(m, "UpperFloor", 18, -21, 22000, "Stairs", "Upper Floor", y=FLOOR2)
        # Its drone lands on the roof, and what it brings falls down a tube to the belt.
        with m.model("VolcanoDrone"):
            m.one("Pad", BELT_X - 3, BELT_X + 3, 27.4, 27.8, 4.6, 9.8, DARK, "Metal")
            m.part("Dock", (BELT_X, 28.4, 7.4), (2.8, 0.6, 2.8), accent, "Metal", tags=["tycoon_dropper"], attrs={"Drone": "rare", "Every": 6}, CanCollide=False)
            m.part("Ring", (BELT_X, 28.8, 7.4), (2, 0.2, 2), EMBER, "Neon", **DECOR)
            m.one("Tube", BELT_X - 1.5, BELT_X + 1.5, 6.9, 27.4, 5.9, 8.9, ICE, "Glass", Transparency=0.7, CanCollide=False, CanQuery=False, CastShadow=False)
        button(m, "VolcanoDrone", -10, 3, 160000, "UpperFloor, CaveDrone, CrystalPick", "Volcanic Drone", y=FLOOR2)
        with m.model("Beacon"):
            m.part("Base", (6, 28.2, -9), (7, 1.6, 7), DARK, "Metal")
            m.part("Mast", (6, 35, -9), (1.4, 12, 1.4), STEEL, "Metal")
            m.part("Flame", (6, 43, -9), (4.4, 4.4, 4.4), CYAN, "Neon", Shape="Ball", children=[light(3, 60, CYAN)], CastShadow=False)
            m.part("Beam", (6, 145, -9), (1.6, 200, 1.6), accent, "Neon", Transparency=0.6, **DECOR)
        button(m, "Beacon", 6, -12, 350000, "VolcanoDrone, MotorSled", "Glacier Beacon", y=FLOOR2)
    m.at, m.turned = (0, 0), False


# ---------------------------------------------------------------- out on the glacier

def pine(m, n, x, z, s):
    g = rgb(52, 92, 72)
    with m.model("Pine%d" % n):
        m.part("Trunk", (x, 2 * s, z), (1.1 * s, 5 * s, 1.1 * s), TIMBER, "Wood")
        for k, (y, w) in enumerate(((5, 7), (8, 5.2), (10.8, 3.2)), 1):
            ori = yaw_to(math.sin(n * 1.7 + k), math.cos(n * 1.7 + k))
            m.part("Needles_%d" % k, (x, y * s, z), (w * s, 2.4 * s, w * s), g, "Grass", ori=ori, CanCollide=False)
            m.part("Snow_%d" % k, (x, (y + 1.35) * s, z), (w * s * 0.86, 0.4 * s, w * s * 0.86), SNOW, "Snow", ori=ori, CanCollide=False, CastShadow=False)


ICES = {
    # colour, material, see-through; the rock it stands on, and what glows at its foot
    "common": (ICE, "Ice", 0, GLACIER, "Glacier", None),
    "uncommon": (rgb(60, 225, 255), "Neon", 0, rgb(34, 58, 88), "Slate", rgb(60, 225, 255)),
    "rare": (rgb(74, 40, 52), "Glass", 0.05, COAL, "Basalt", EMBER),
    "mythic": (rgb(178, 120, 255), "ForceField", 0, rgb(46, 32, 74), "Slate", VIOLET),
}


def outcrop(m, name, x, z, tier, s=1.0, chunks=6, regrow=8, y=-0.4):
    """Ice to mine: a rock that stays, and as many shards round it as there are pieces
    to be had. They go one at a time, and grow back."""
    color, material, clear, rock, stone, glow = ICES[tier]
    r = random.Random(name)
    slim = tier in ("uncommon", "mythic")
    with m.model(name, tags=["tycoon_ice"], attrs={"Tier": tier, "Chunks": chunks, "Regrow": regrow}):
        m.part("Rock", (x, y + 1.1 * s, z), (4.4 * s, 2.6 * s, 4.4 * s), rock, stone, ori=spin(r.uniform(0, 1.5)))
        m.part("Rock_2", (x + 0.3 * s, y + 1.6 * s, z - 0.2 * s), (2.6 * s, 3.4 * s, 2.6 * s), rock, stone, ori=spin(r.uniform(0, 1.5)))
        if glow:
            m.part("Glow", (x, y + 0.5, z), (6.4 * s, 0.25, 6.4 * s), glow, "Neon", ori=spin(r.uniform(0, 1.5)), Transparency=0.35,
                   children=[light(1.6, 18, glow)], **DECOR)
        for k in range(1, chunks + 1):
            # (The last to go stands up in the middle; the rest lean out all round it.)
            a = k * 2.399 + r.uniform(-0.2, 0.2)
            if k == 1:
                out, high, wide, lean = 0.0, 7.2, 2.2, 0.06
            else:
                out, high, wide, lean = r.uniform(1.9, 2.5), r.uniform(3.6, 5.6), r.uniform(1.5, 2.1), r.uniform(0.24, 0.5)
            if slim:
                high, wide = high * 1.12, wide * 0.68
            # Leant away from the middle: sideways, once it is turned to face out.
            m.part("Shard%d" % k, (x + math.cos(a) * out * s, y + high * 0.42 * s, z + math.sin(a) * out * s), (wide * s, high * s, wide * s * r.uniform(0.75, 1)),
                   VIOLET if tier == "mythic" and k == 1 else color, "Neon" if tier == "mythic" and k == 1 else material,
                   ori=spin(-a, -lean), Transparency=clear, CanCollide=False, CastShadow=False)


def signpost(m, name, x, z, faces, text, color, y=-0.4):
    """A board on two posts, to read from both sides."""
    ori = yaw_to(*faces)
    side = (abs(faces[1]), abs(faces[0]))
    for k, d in (("L", -5), ("R", 5)):
        m.part("%s_Post_%s" % (name, k), (x + side[0] * d, y + 5, z + side[1] * d), (0.8, 10, 0.8), TIMBER, "Wood")
    m.part(name, (x, y + 8.6, z), (12, 3, 0.5), DARK, "Wood", ori=ori, children=[words("Front", text, color), words("Back", text, color)])


def mountains(m):
    """Behind the plots at both ends, and all round the cave and the crater."""
    for k, (name, sx, color, material, top, crest) in enumerate((("West", -1, GLACIER, "Glacier", SNOW, "Snow"), ("East", 1, BASALT, "Basalt", COAL, "Basalt"))):
        for j, sz in enumerate((-1, 1)):
            a, b = sorted((sx * FIELD, sx * X))
            c, d = sorted((sz * WIDE, sz * Z))
            m.one("Mount_%s_%d" % (name, j), a, b, -1, 40, c, d, color, material)
            r = random.Random("%s%d" % (name, j))
            for q in range(5):
                px, pz = sx * (FIELD + 14 + q * 19), sz * r.uniform(WIDE + 18, Z - 18)
                w, h = r.uniform(24, 34), r.uniform(14, 34)
                m.part("Peak_%s_%d%d" % (name, j, q), (px, 40 + h / 2 - 3, pz), (w, h, w), color, material, ori=spin(r.uniform(0, 1.5), r.uniform(-0.16, 0.16)))
                m.part("Crest_%s_%d%d" % (name, j, q), (px, 40 + h - 3, pz), (w * 0.86, 5, w * 0.86), top, crest, ori=spin(r.uniform(0, 1.5), r.uniform(-0.1, 0.1)), CastShadow=False)


CAVE = [(-126, -34), (-128, 32), (-142, -16), (-144, 14), (-150, 37), (-156, -36), (-164, 0), (-168, 24), (-172, -22), (-184, -38), (-186, 38), (-190, 8), (-200, -16), (-201, 24)]
CRATER = [(128, -30), (130, 32), (148, -8), (150, 20), (156, -36), (166, 38), (174, 4), (180, -24), (194, 26), (196, -6)]
STARS = [(-90, 15), (-54, -15), (-18, 15), (18, -15), (54, 15), (90, -15)]


def cave(m):
    a, b = -X + 8, -FIELD
    m.one("Cave_Floor", a, b, -0.4, -0.2, -WIDE, WIDE, rgb(56, 78, 104), "Slate")
    m.one("Cave_End", -X, a, -1, 40, -WIDE, WIDE, GLACIER, "Glacier")
    m.one("Cave_Roof", a, b + 2, 26, 40, -WIDE, WIDE, GLACIER, "Glacier")
    m.wall("Cave_Mouth", "z", b, -WIDE, WIDE, -0.4, 26, [(0, 34, -0.4, 16)], GLACIER, "Glacier", thick=5, twice=False)
    m.one("Cave_Brow", b - 3.4, b + 3.4, 15.4, 18, -19, 19, SNOW, "Snow", CanCollide=False)
    m.one("Cave_Snow", a, b + 1, 40, 41.4, -WIDE, WIDE, SNOW, "Snow")
    r = random.Random("cave")
    for k, (x, z) in enumerate(((-134, 0), (-156, 14), (-157, -14), (-178, -8), (-180, 20), (-196, 38)), 1):
        w = r.uniform(4, 6)
        m.part("Cave_Pillar_%d" % k, (x, 12.8, z), (w, 27, w), rgb(120, 170, 206), "Glacier", ori=spin(r.uniform(0, 1.5), r.uniform(-0.05, 0.05)))
    for k in range(22):
        x, z, h = r.uniform(a + 4, b - 6), r.uniform(-WIDE + 4, WIDE - 4), r.uniform(4, 10)
        m.part("Cave_Icicle_%d" % (k + 1), (x, 26.4 - h / 2, z), (1.3, h, 1.3), ICE, "Glass", ori=spin(r.uniform(0, 1.5), r.uniform(-0.08, 0.08)), Transparency=0.2, **DECOR)
    for k, (x, z) in enumerate(((-122, -44.6), (-140, 44.6), (-158, -44.6), (-176, 44.6), (-194, -44.6), (-206.6, -8), (-206.6, 30)), 1):
        m.part("Cave_Vein_%d" % k, (x, 9, z), (2.4, 9, 2.4), rgb(60, 225, 255), "Neon", ori=spin(k * 0.7, 0.4), children=[light(2, 44, rgb(110, 214, 255))], **DECOR)
    for k, (x, z) in enumerate(CAVE, 1):
        outcrop(m, "Frost%d" % k, x, z, "uncommon", 1.0, 7, 6, y=-0.2)
    m.part("Zone_Cave", ((a + b) / 2, 12, 0), (b - a, 26, 2 * WIDE), CYAN, "ForceField", tags=["tycoon_zone"], attrs={"Melt": 0.5, "Label": "DEEP FROST CAVE"}, CanQuery=False, **INVISIBLE)


def crater(m):
    a, b = FIELD, X - 8
    m.one("Crater_Floor", a, b, -0.4, -0.2, -WIDE, WIDE, BASALT, "Basalt")
    m.one("Crater_End", b, X, -1, 40, -WIDE, WIDE, BASALT, "Basalt")
    m.wall("Crater_Rim", "z", a, -WIDE, WIDE, -0.4, 11, [(0, 34, -0.4, 11)], BASALT, "Basalt", thick=5, twice=False)
    for k, z in enumerate((-20, 20), 1):
        m.part("Crater_Tooth_%d" % k, (a, 8, z), (6, 17, 6), COAL, "Basalt", ori=spin(0.4 * k, 0.1 if z > 0 else -0.1))
    # Where it has run: down the end wall, and pools of it on the ground. (To look at.)
    m.one("Lava_Fall", b - 0.4, b + 0.2, -0.2, 34, -5, 5, EMBER, "Neon", children=[light(3, 60, EMBER)], **DECOR)
    for k, (x, z, w) in enumerate(((203, 0, 18), (164, 14, 13), (140, -26, 11), (186, -40, 12), (141, 40, 9)), 1):
        m.part("Lava_Pool_%d" % k, (x, -0.14, z), (0.2, w, w), EMBER, "Neon", ori=spin(0, math.pi / 2), Shape="Cylinder", children=[light(2, 34, EMBER)], **DECOR)
        m.part("Lava_Crust_%d" % k, (x, -0.17, z), (0.2, w + 2.4, w + 2.4), COAL, "Basalt", ori=spin(0, math.pi / 2), Shape="Cylinder", **DECOR)
    r = random.Random("crater")
    for k in range(9):
        x, z = a + 12 + k * 10.6, (-1) ** k * r.uniform(40, 43)
        w, h = r.uniform(5, 8), r.uniform(6, 15)
        # (Not on top of any ice.)
        x += next(d for d in (0, -8, 8, -12, 12) if all(math.hypot(x + d - ix, z - iz) > w * 0.71 + 5 for ix, iz in CRATER))
        m.part("Crater_Rock_%d" % (k + 1), (x, h / 2 - 1.5, z), (w, h, w), COAL, "Basalt", ori=spin(r.uniform(0, 1.5), r.uniform(-0.2, 0.2)))
    for k, (x, z) in enumerate(CRATER, 1):
        outcrop(m, "Ember%d" % k, x, z, "rare", 1.05, 6, 7, y=-0.2)
    m.part("Zone_Crater", ((a + b) / 2, 20, 0), (b - a, 44, 2 * WIDE), EMBER, "ForceField", tags=["tycoon_zone"], attrs={"Melt": 1.5, "Label": "VOLCANIC PERMAFROST"}, CanQuery=False, **INVISIBLE)


def star(m, k, x, z):
    """Where cosmic ice comes down: a ring of stones, and nothing in it but in a blizzard."""
    m.part("Star_Bed_%d" % k, (x, -0.3, z), (0.3, 13, 13), rgb(38, 30, 60), "Slate", ori=spin(0, math.pi / 2), Shape="Cylinder", CanCollide=False)
    m.part("Star_Ring_%d" % k, (x, -0.26, z), (0.3, 9, 9), VIOLET, "Neon", ori=spin(0, math.pi / 2), Shape="Cylinder", Transparency=0.5, children=[light(1.2, 16, VIOLET)], **DECOR)
    for j in range(6):
        t = j * math.pi / 3 + 0.3
        m.part("Star_Stone_%d%d" % (k, j), (x + math.cos(t) * 7.4, 0.9, z + math.sin(t) * 7.4), (1.2, 3.4 if j % 2 else 2.4, 0.9), rgb(74, 66, 104), "Slate", ori=spin(-t, 0.1))
    outcrop(m, "Star%d" % k, x, z, "mythic", 1.0, 4, 12)


def iceworks():
    m = Works("TY_IceWorks")
    m.one("Snowfield", -X, X, -3, -0.4, -Z, Z, SNOW, "Snow")
    m.one("Trail", -FIELD, FIELD, -0.4, -0.3, -6, 6, GROUND, "Cobblestone")
    mountains(m)
    n = 0
    for z, turned in ((-ROWS, False), (ROWS, True)):
        for x in (-72, 0, 72):
            n += 1
            plot(m, n, x, z, turned)
            # (From the plot's front to the trail; and its own ice, right outside the gate.)
            side = 1 if z < 0 else -1
            m.one("Path_%d" % n, x - 5, x + 5, -0.4, -0.3, min(side * -(ROWS - 30), side * -6), max(side * -(ROWS - 30), side * -6), GROUND, "Cobblestone")
            for k, (dx, dz, s) in enumerate(((-15, 42, 1.1), (13, 43, 1), (-24, 30, 1.15)), 1):
                outcrop(m, "Ice%d%d" % (n, k), x + dx * side, -side * dz, "common", s, 6, 7)
            for k, (dx, dz) in enumerate(((-8, 48), (8, 26)), 1):
                px, pz = x + dx * side, -side * dz
                m.one("LampPost_%d%d" % (n, k), px - 0.4, px + 0.4, -0.4, 13, pz - 0.4, pz + 0.4, DARK, "Metal")
                m.part("Lamp_%d%d" % (n, k), (px - 1.2 * dx / abs(dx) * side, 13.2, pz), (3, 0.5, 1.2), WARM, "Neon", children=[light(1.2, 36, WARM)], **DECOR)
    cave(m)
    crater(m)
    for k, (x, z) in enumerate(STARS, 1):
        star(m, k, x, z)
    for k, (x, z, s) in enumerate(((-36, 0.0 + 32, 1.1), (36, -32, 1.1), (-36, -34, 1), (36, 34, 1), (-104, 30, 1.1), (-103, -32, 1.05), (104, 32, 1), (103, -30, 1.1),
                                   (-36, -100, 1.1), (36, -98, 1), (-36, 98, 1), (36, 100, 1.15), (-36, -72, 1), (36, 72, 1.05)), 1):
        pine(m, k, x, z, s)
    signpost(m, "Sign_Cave", -100, 13, (1, 0), "DEEP FROST CAVE", CYAN)
    signpost(m, "Sign_Crater", 100, -13, (1, 0), "VOLCANIC PERMAFROST", rgb(255, 150, 80))
    for k, (x, z, dx) in enumerate(((-30, 2, 1), (30, -2, -1), (-66, -2, 1), (66, 2, -1)), 1):
        m.part("SpawnAny_%d" % k, (x, 0, z), (4, 0.4, 4), CYAN, "SmoothPlastic", tags=["spawn_any"], ori=yaw_to(-dx, 0), **INVISIBLE)
    m.bounds(X, Z, 18, rgb(150, 196, 226), "Glacier")
    m.region("IceWorks", "Ice Works", {
        "World_Temperature": 6, "World_Wind": 4, "World_WindDirection": 40, "Lighting_ClockTime": 10.4, "Lighting_Brightness": 2.4,
        "Lighting_Ambient": {"Color3": rgb(112, 124, 140)}, "Lighting_OutdoorAmbient": {"Color3": rgb(150, 162, 178)},
        "Lighting_ExposureCompensation": 0, "Lighting_FogColor": {"Color3": rgb(206, 224, 240)}, "Lighting_FogStart": 160, "Lighting_FogEnd": 900,
    })
    m.areas([("Glacier Field", -FIELD, FIELD, -4, 60, -(ROWS - 30), ROWS - 30, 1), ("Deep Frost Cave", -X, -FIELD, -4, 26, -WIDE, WIDE, 2),
             ("Volcanic Permafrost", FIELD, X, -4, 60, -WIDE, WIDE, 2)])
    m.write({"DisplayName": "Ice Works"})


if __name__ == "__main__":
    iceworks()
