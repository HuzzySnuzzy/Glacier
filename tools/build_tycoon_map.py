#!/usr/bin/env python3
"""Builds the Tycoon pack's map from this one script:

    python3 tools/build_tycoon_map.py && python3 tools/check_tycoon_map.py

writes src/ServerStorage/Packs/Tycoon/Maps/TY_IceWorks.model.json. Change it
here and run it again rather than editing the JSON by hand -- or build your own
in Studio: every piece is a plain box, to swap for your own models.

TY_ICEWORKS   a glacier field with an ice works on each side of it, three and three.
              Glacier ice stands right outside every gate; in the middle, rings of
              stones where cosmic ice comes down while a blizzard blows. Round it:

                HARBOUR (3) | LAKE   | plots | GOLD MINE | CRASH SITE (1)
                ABYSS   (2) | CAVE   | field | CRATER    | ABSOLUTE ZERO (7)
                TEMPLE  (4) | FOREST | plots | RIDGE     | STORM PEAK (5)

              (n): behind a gate, for whoever has been reborn that many times. Each has
              ice of its own, its own weather for it (tycoon_zone), an outpost to build
              (tycoon_post) and something old to find (tycoon_relic).

A PLOT        a hopper over the start of a belt, there from the start. Everything else
              is bought: sleds, picks, machines over the belt, drones that bring ice by
              themselves, a hall round it all, a floor over that with a museum on it, a
              beacon; and behind it, one after another, four more halls, each with a line
              of its own that bores feed: COLD STORE, FOUNDRY, LABORATORY, REACTOR.
"""
import json
import math
import os
import random
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.append(os.path.join(ROOT, "..", "Glacier", "tools"))    # (Glacier beside this folder)
from map_build import DECOR, IDENT, INVISIBLE, Map, light, rgb, yaw_to  # noqa: E402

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
HALL, PLOT_DEEP = 36, 174         # one of the halls behind, how long; how far back a plot goes
X, Z = 446, 262              # as far as it goes
FIELD, WIDE = 150, 46        # the field ends there, and the cave and the crater begin; how wide those are
IN, OUT_ = 290, 300          # the near ground ends there, and what is behind the gates begins
ROWS = 84                    # the middle of a plot, from the middle of the field

# What it all costs (tools/test_tycoon.lua plays it through).
COSTS = {
    "WoodSled": 30, "Crusher": 90, "Walls": 150, "SteelPick": 220, "Lamps": 260, "FastHopper": 380, "SteelSled": 720, "IceDrone": 1300, "Melter": 3000, "Roof": 5000, "Cocoa": 7300,
    "ColdStore": 13000, "LakeBore": 9200, "Saw": 18000, "ReinforcedPick": 15000, "CaveDrone": 29000, "Stairs": 24000, "Thermos": 29000, "Polisher": 43000, "AmberBore": 58000,
    "InsulatedSled": 53000, "UpperFloor": 75000, "IceVault": 110000, "Packer": 150000, "ForestDrone": 180000, "Sculptor": 200000, "Foundry": 410000, "EmberBore": 270000, "MotorSled": 460000,
    "Smelter": 610000, "CrystalPick": 2.2e6, "Dynamite": 720000, "Press": 1.2e6, "VolcanoDrone": 1.5e6, "GoldBore": 1.8e6, "Scales": 2.7e6, "Mint": 3.5e6, "Beacon": 4.2e6,
    "MineDrone": 5.4e6, "Laboratory": 2.1e7, "AuroraBore": 1.5e7, "HoverSled": 2.7e7, "Centrifuge": 4e7, "AuroraPick": 7.5e7, "BlackBore": 1.5e8, "Laser": 2e8, "Telescope": 3.8e8,
    "Cutter": 5.3e8, "RidgeDrone": 6.8e8, "ObsidianPick": 1.4e9, "Reactor": 1.3e11, "AncientBore": 9.2e10, "CargoSled": 1.6e11, "Coil": 2.4e11, "Tidebreaker": 4.3e11, "StormBore": 8.7e11,
    "Chamber": 1.5e12, "Singularity": 3.2e12, "Condenser": 6.1e12, "PeakDrone": 8.3e12, "Thunderhead": 2.2e13,
}


class Works(Map):
    """A Map whose pieces can go in models, and be put down turned."""

    def __init__(self, name):
        super().__init__(name, OUT)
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

        # (A line to a part: what changed is still to be seen, at half the size.)
        def lines(node, pad):
            kids = node.get("children", [])
            if node["className"] != "Model":
                return pad + json.dumps(node, separators=(",", ":"))
            head = json.dumps({k: v for k, v in node.items() if k != "children"}, separators=(",", ":"))
            return "%s%s,\"children\":[\n%s\n%s]}" % (pad, head[:-1], ",\n".join(lines(k, pad + " ") for k in kids), pad)
        with open(path, "w") as f:
            f.write("{\"className\":\"Folder\",\"attributes\":%s,\"children\":[\n%s\n]}\n" % (json.dumps(attrs), ",\n".join(lines(n, " ") for n in self.parts)))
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


def button(m, buys, x, z, after=None, label=None, y=0, reborn=0):
    attrs = {"Buys": buys, "Price": int(COSTS[buys])}
    if reborn:
        attrs["Rebirths"] = reborn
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

def machine(m, name, z, times, makes, color, accent, x=BELT_X, h=2.0):
    """An upgrader: something the ice goes through on the belt (its top at `h`)."""
    top = h + 3.4
    with m.model(name):
        for k, px in (("L", x - 2.9), ("R", x + 2.9)):
            m.one("Post_" + k, px - 0.4, px + 0.4, 0, top, z - 1.9, z + 1.9, STEEL, "Metal")
        m.one("Top", x - 3.3, x + 3.3, top, top + 1, z - 2.2, z + 2.2, accent, "Metal")
        m.part("Field", (x, h + 1.6, z), (4.8, 3.2, 0.9), color, "Neon", tags=["tycoon_upgrader"], attrs={"Times": times, "Makes": makes}, Transparency=0.55, **DECOR)
        up = top + 1
        look = MACHINES[name]
        if look == "rollers":
            for k, dz in (("A", -0.9), ("B", 0.9)):
                m.part("Roller_" + k, (x, top - 0.4, z + dz), (4.8, 1.7, 1.7), PALE, "DiamondPlate", Shape="Cylinder", CanCollide=False)
            m.one("Motor", x + 0.6, x + 3, up, up + 1.8, z - 1.2, z + 1.2, DARK, "Metal")
            m.one("Stack", x - 2.6, x - 1.4, up, up + 3, z - 0.6, z + 0.6, DARK, "Metal")
        elif look == "tank":
            m.part("Tank", (x, up + 2, z), (4.2, 4, 4), color, "Glass", ori=spin(0, math.pi / 2), Shape="Cylinder", Transparency=0.3, CastShadow=False)
            m.part("Lid", (x, up + 4.4, z), (0.5, 4.4, 4.4), DARK, "Metal", ori=spin(0, math.pi / 2), Shape="Cylinder")
            m.one("Pipe", x - 3.2, x - 2.2, up, up + 3.2, z - 0.5, z + 0.5, GOLD, "Metal")
            m.one("Burner", x - 2.4, x + 2.4, top - 0.3, top, z - 1.6, z + 1.6, EMBER, "Neon", **DECOR)
        elif look == "blade":
            m.part("Blade", (x, top - 0.5, z), (0.25, 4.4, 4.4), PALE, "Metal", Shape="Cylinder", CanCollide=False)
            m.one("Guard", x - 0.9, x + 0.9, up, up + 1.2, z - 2, z + 2, RED, "Metal")
            m.part("Hub", (x, top - 0.5, z), (1.2, 1, 1), color, "Neon", Shape="Cylinder", **DECOR)
        elif look == "press":
            m.one("Ram", x - 1.8, x + 1.8, top - 0.9, top, z - 1.4, z + 1.4, DARK, "DiamondPlate", CanCollide=False)
            for k, px in (("L", x - 1.5), ("R", x + 1.5)):
                m.part("Piston_" + k, (px, up + 1.4, z), (2.8, 1.1, 1.1), PALE, "Metal", ori=spin(0, math.pi / 2), Shape="Cylinder")
            m.one("Head", x - 2.6, x + 2.6, up + 2.6, up + 3.6, z - 1.2, z + 1.2, color, "Metal")
        elif look == "rings":
            for k, dy in enumerate((0.5, 1.7, 2.9), 1):
                m.part("Ring_%d" % k, (x, up + dy, z), (0.5, 4.2 - k * 0.6, 4.2 - k * 0.6), color if k == 2 else DARK, "Neon" if k == 2 else "Metal", ori=spin(0, math.pi / 2), Shape="Cylinder", CastShadow=False)
            m.part("Ball", (x, up + 4.1, z), (1.8, 1.8, 1.8), color, "Neon", Shape="Ball", children=[light(1.4, 18, color)], **DECOR)
        else:
            for k, dx in (("L", -1.5), ("M", 0), ("R", 1.5)):
                m.one("Cutter_" + k, x + dx - 0.25, x + dx + 0.25, top - 0.8, top, z - 1.4, z - 0.9, DARK, "Metal", CanCollide=False)
            m.one("Desk", x + 3.3, x + 4.6, 0, 3, z - 1.6, z + 1.6, STEEL, "Metal")
            m.one("Screen", x + 3.5, x + 3.7, 3, 4.8, z - 1.3, z + 1.3, color, "Neon", **DECOR)
            m.part("Prize", (x, up + 1.2, z), (1.3, 2.4, 1.3), color, "Glass", ori=spin(0.7), Transparency=0.2, CastShadow=False)


# How each looks: rollers, tank, blade, press, rings, or a cutting table.
MACHINES = {"Crusher": "rollers", "Melter": "tank", "Sculptor": "table", "Saw": "blade", "Polisher": "rollers", "Packer": "press", "Smelter": "tank", "Press": "press", "Mint": "rings",
            "Centrifuge": "rings", "Laser": "blade", "Cutter": "table", "Coil": "rings", "Chamber": "tank", "Condenser": "press"}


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
    "Hover": [((0, 1.3, 0), (4.2, .5, 7.6), DARK, "Metal"), ((0, .85, 0), (3.4, .3, 6.6), rgb(90, 255, 190), "Neon"), ((-2.2, 1.9, 0), (.4, .9, 7), PALE, "Metal"), ((2.2, 1.9, 0), (.4, .9, 7), PALE, "Metal"),
              ((0, 2, 3.8), (4.2, 1.1, .5), PALE, "Metal"), ((-2.2, 1.2, -3.9), (.9, .9, 1.2), rgb(90, 255, 190), "Neon"), ((2.2, 1.2, -3.9), (.9, .9, 1.2), rgb(90, 255, 190), "Neon")],
    "Cargo": [((0, 1.5, 0), (4.8, .6, 9), DARK, "DiamondPlate"), ((0, 1, 0), (3.8, .3, 8), rgb(255, 240, 110), "Neon"), ((-2.5, 2.3, 0), (.4, 1.2, 8.4), GOLD, "Metal"), ((2.5, 2.3, 0), (.4, 1.2, 8.4), GOLD, "Metal"),
              ((0, 2.4, 4.4), (4.8, 1.4, .5), GOLD, "Metal"), ((0, 2.1, -4.7), (3, 1.6, 1), STEEL, "Metal"), ((-1.6, 1.6, -5), (1.1, 1.1, 1), rgb(255, 240, 110), "Neon"), ((1.6, 1.6, -5), (1.1, 1.1, 1), rgb(255, 240, 110), "Neon")],
}


def sled(m, kind, x, z, perk):
    """Parked, its front to the field. (The one behind you is drawn: Haul.)"""
    with m.model(kind + "Sled", tags=["tycoon_perk"], attrs=dict(perk, Sled=kind)):
        for k, (at, size, color, material) in enumerate(SLEDS[kind], 1):
            m.part("Piece_%d" % k, (x + at[0], at[1], z + at[2]), size, color, material)


# ---- the halls behind: a line in each, up and down and up again -----------------------

def bore(m, name, x, z, h, tier, every, color, accent):
    """Brings ice up out of the ground, all day long, onto the belt under it."""
    with m.model(name):
        m.part("Drill", (x - 4, h / 2 + 2, z), (h + 4, 2.2, 2.2), STEEL, "DiamondPlate", ori=spin(0, math.pi / 2), Shape="Cylinder")
        m.part("Collar", (x - 4, 0.6, z), (1.2, 3.4, 3.4), DARK, "Metal", ori=spin(0, math.pi / 2), Shape="Cylinder")
        m.part("Heat", (x - 4, h + 1.4, z), (0.8, 2.5, 2.5), color, "Neon", ori=spin(0, math.pi / 2), Shape="Cylinder", **DECOR)
        m.one("Arm", x - 4.6, x + 1.4, h + 4, h + 5, z - 0.8, z + 0.8, accent, "Metal")
        m.part("Chute", (x, h + 3.2, z), (2.4, 1.6, 2.4), DARK, "Metal", tags=["tycoon_dropper"], attrs={"Ore": tier, "Every": every}, CanCollide=False)
        m.part("ChuteRim", (x, h + 2.5, z), (2.6, 0.25, 2.6), color, "Neon", **DECOR)


def roof_dock(m, name, x, z, h, roof, kind, every, color, accent):
    """A drone's, on the roof: what it brings falls down a tube to the belt."""
    with m.model(name):
        m.one("Pad", x - 2.8, x + 2.8, roof, roof + 0.4, z - 2.8, z + 2.8, DARK, "Metal")
        m.part("Dock", (x, roof + 1, z), (2.6, 0.6, 2.6), accent, "Metal", tags=["tycoon_dropper"], attrs={"Drone": kind, "Every": every}, CanCollide=False)
        m.part("Ring", (x, roof + 1.4, z), (1.9, 0.2, 1.9), color, "Neon", **DECOR)
        m.one("Tube", x - 1.4, x + 1.4, h + 3.4, roof, z - 1.4, z + 1.4, ICE, "Glass", Transparency=0.7, CanCollide=False, CanQuery=False, CastShadow=False)


def shelf(m, name, z, color, perk, look):
    """Something on show against the east wall, that does its owner some good."""
    with m.model(name, tags=["tycoon_perk"], attrs=perk):
        m.one("Stand", 21.8, 25.2, 0, 2.2, z - 2.4, z + 2.4, DARK, "Metal")
        m.one("StandTrim", 21.6, 25.3, 2.2, 2.5, z - 2.6, z + 2.6, color, "Metal")
        if look == "vault":
            m.one("Safe", 22, 25, 2.5, 7.5, z - 2, z + 2, STEEL, "Metal")
            m.part("Dial", (21.9, 5, z), (0.4, 2.4, 2.4), color, "Neon", Shape="Cylinder", **DECOR)
        elif look == "scales":
            m.one("Mast", 23.2, 23.8, 2.5, 7.5, z - 0.3, z + 0.3, GOLD, "Metal")
            m.one("Beam", 23.3, 23.7, 7.1, 7.5, z - 2.2, z + 2.2, GOLD, "Metal")
            for k, dz in (("L", -1.9), ("R", 1.9)):
                m.part("Pan_" + k, (23.5, 5.4, z + dz), (0.3, 1.8, 1.8), GOLD, "Metal", ori=spin(0, math.pi / 2), Shape="Cylinder")
                m.one("Cord_" + k, 23.45, 23.55, 5.5, 7.1, z + dz - 0.05, z + dz + 0.05, PALE, "Metal", **DECOR)
        elif look == "telescope":
            m.one("Leg", 23.2, 23.8, 2.5, 5, z - 0.3, z + 0.3, DARK, "Metal")
            m.part("Barrel", (23.5, 6, z), (4.6, 1.3, 1.3), PALE, "Metal", ori=[[0, -1, 0], [0.5, 0, -0.866], [0.866, 0, 0.5]], Shape="Cylinder")
            m.part("Lens", (23.5, 7.2, z + 2), (0.3, 1.1, 1.1), color, "Neon", ori=[[0, -1, 0], [0.5, 0, -0.866], [0.866, 0, 0.5]], Shape="Cylinder", **DECOR)
        elif look == "core":
            m.part("Hole", (23.5, 5.4, z), (2.6, 2.6, 2.6), rgb(12, 10, 18), "SmoothPlastic", Shape="Ball")
            m.part("Halo", (23.5, 5.4, z), (0.25, 4.6, 4.6), color, "Neon", ori=spin(0.5, 0.5), Shape="Cylinder", Transparency=0.35, children=[light(2, 24, color)], **DECOR)
        elif look == "flask":
            m.part("Flask", (23.5, 4.2, z), (3.2, 1.5, 1.5), color, "Metal", ori=spin(0, math.pi / 2), Shape="Cylinder")
            m.part("Cap", (23.5, 6.1, z), (0.8, 1.2, 1.2), PALE, "Metal", ori=spin(0, math.pi / 2), Shape="Cylinder")
        else:
            for k, (dy, dz) in enumerate(((0, -0.9), (0, 0), (0, 0.9), (0.8, -0.45), (0.8, 0.45)), 1):
                m.part("Stick_%d" % k, (23.5, 3 + dy, z + dz), (2.6, 0.8, 0.8), RED, "SmoothPlastic", Shape="Cylinder", CanCollide=False)
            m.one("Band", 23.2, 23.8, 2.5, 4.3, z - 1.5, z + 1.5, DARK, "Fabric", CanCollide=False)


def hall(m, name, z0, floor, wall, color, last=False):
    """The shell of one, its lights, its belts and where they end. `z0`: its front."""
    back = z0 - HALL
    with m.model(name):
        m.one("Floor", -25.5, 25.5, 0, 0.06, back + 0.5, z0 - 0.5, floor[0], floor[1], CanCollide=False)
        m.wall("West", "z", -26, back + 0.5, z0 - 0.5, 0, 16, [(z0 - 18, 16, 6, 12)], wall[0], wall[1], twice=False)
        m.wall("East", "z", 26, back + 0.5, z0 - 0.5, 0, 16, [], wall[0], wall[1], twice=False)
        m.wall("Back", "x", back, -26.5, 26.5, 0, 16, [] if last else [(18, 8, 0, 10)], wall[0], wall[1], twice=False)
        m.one("Pane", -26.1, -25.9, 6, 12, z0 - 26, z0 - 10, color, "Glass", Transparency=0.55, CastShadow=False)
        m.one("Slab", -26.5, 26.5, 16, 17, back - 0.5, z0 - 0.5, DARK, "Metal")
        m.one("SlabSnow", -26, 26, 17, 17.2, back, z0 - 1, SNOW, "Snow", CanCollide=False, CanQuery=False, CastShadow=False)
        for k, dz in enumerate((-9, -27), 1):
            m.part("Lamp_%d" % k, (16, 15.6, z0 + dz), (10, 0.4, 1.2), color, "Neon", children=[light(1.5, 34, color)], **DECOR)
            m.part("Strip_%d" % k, (-9, 15.7, z0 + dz), (22, 0.3, 0.8), color, "Neon", **DECOR)
        # The line: back along the west wall, across, forward, across and back again.
        for k, (x, z, long, h, to) in enumerate(((-20, z0 - 16.5, 27, 7, (0, -1)), (-16.5, z0 - 32, 11, 6, (1, 0)), (-9, z0 - 20.5, 27, 5, (0, 1)), (-5.5, z0 - 5, 11, 4, (1, 0)), (2, z0 - 16.4, 26.8, 3, (0, -1))), 1):
            m.part("Belt_%d" % k, (x, h - 0.25, z), (4, 0.5, long), DARK, "DiamondPlate", ori=yaw_to(-to[0], -to[1]), tags=["tycoon_conveyor"], attrs={"Speed": 10})
            for q, d in enumerate((-0.42, 0.42), 1):
                lx, lz = x + to[0] * long * d, z + to[1] * long * d
                m.one("BeltLeg_%d%d" % (k, q), lx - 0.5, lx + 0.5, 0, h - 0.5, lz - 0.5, lz + 0.5, STEEL, "Metal")
        m.part("Bay", (2, 2.4, z0 - 31.2), (6.4, 4.8, 5), STEEL, "Metal", tags=["tycoon_collector"])
        m.one("BayMouth", 0, 4, 2.8, 4.6, z0 - 28.7, z0 - 28.5, DARK, "Neon", **DECOR)
        m.one("BayTop", -1.4, 5.4, 4.8, 5.4, z0 - 34, z0 - 28.4, color, "Metal")


ROW = [-4.5, -10.3, -16.1, -21.9, -27.7, -33.2]      # where in a hall its buttons are


def halls(m, accent):
    """The four of them, one behind the other."""
    violet, jade, sun = VIOLET, rgb(90, 255, 190), rgb(255, 240, 110)

    def left(z0, row, buys, after, label, reborn=0):
        button(m, buys, 10.4, z0 + ROW[row], after, label, reborn=reborn)

    def right(z0, row, buys, after, label, reborn=0):
        button(m, buys, 17.6, z0 + ROW[row], after, label, reborn=reborn)

    # ---- COLD STORE ----------------------------------------------------------
    z = -28
    hall(m, "ColdStore", z, (rgb(196, 220, 236), "Ice"), (rgb(176, 204, 224), "Metal"), rgb(150, 214, 255))
    button(m, "ColdStore", 18, -23, "Melter, Roof", "Cold Store")
    bore(m, "LakeBore", -20, z - 6, 7, "blue", 2.4, rgb(96, 160, 255), accent)
    bore(m, "AmberBore", -20, z - 12, 7, "amber", 3, rgb(255, 184, 76), accent)
    roof_dock(m, "ForestDrone", -20, z - 18, 7, 17, "amber", 4, rgb(255, 184, 76), accent)
    machine(m, "Saw", z - 25, 2, "Block", CYAN, accent, -20, 7)
    machine(m, "Polisher", z - 20, 2, "Gem", rgb(150, 214, 255), accent, -9, 5)
    machine(m, "Packer", z - 17, 2, "Crate", WARM, accent, 2, 3)
    left(z, 0, "LakeBore", "ColdStore", "Lake Ice Bore")
    left(z, 1, "Saw", "LakeBore", "Block Saw x2")
    left(z, 2, "AmberBore", "Saw", "Amber Bore")
    left(z, 3, "Polisher", "Saw", "Polisher x2")
    left(z, 4, "Packer", "Polisher", "Packer x2")
    left(z, 5, "ForestDrone", "AmberBore, UpperFloor", "Amber Drone")
    shelf(m, "Thermos", z - 8, RED, {"Item": "Thermos"}, "flask")
    right(z, 1, "Thermos", "ColdStore", "Thermos")
    shelf(m, "IceVault", z - 18, rgb(150, 214, 255), {"Sells": 1.5}, "vault")
    right(z, 3, "IceVault", "Packer", "Ice Vault: all x1.5")

    # ---- FOUNDRY ---------------------------------------------------------------
    z -= HALL
    hall(m, "Foundry", z, (rgb(70, 58, 54), "Slate"), (rgb(112, 74, 58), "Brick"), rgb(255, 170, 96))
    right(-28, 5, "Foundry", "IceVault", "Foundry")
    bore(m, "EmberBore", -20, z - 6, 7, "rare", 2.6, EMBER, accent)
    bore(m, "GoldBore", -20, z - 12, 7, "gold", 3.2, GOLD, accent)
    roof_dock(m, "MineDrone", -20, z - 18, 7, 17, "gold", 4, GOLD, accent)
    machine(m, "Smelter", z - 25, 2, "Ingot", EMBER, accent, -20, 7)
    machine(m, "Press", z - 20, 2, "Ingot", rgb(255, 170, 96), accent, -9, 5)
    machine(m, "Mint", z - 17, 2.5, "Coin", GOLD, accent, 2, 3)
    left(z, 0, "EmberBore", "Foundry", "Permafrost Bore")
    left(z, 1, "Smelter", "EmberBore", "Smelter x2")
    left(z, 2, "GoldBore", "Smelter", "Gold Bore")
    left(z, 3, "Press", "Smelter", "Press x2")
    left(z, 4, "Mint", "Press", "Mint x2.5")
    left(z, 5, "MineDrone", "GoldBore, VolcanoDrone", "Gold Drone")
    shelf(m, "Dynamite", z - 8, RED, {"Item": "Dynamite"}, "sticks")
    right(z, 1, "Dynamite", "Foundry", "Dynamite")
    shelf(m, "Scales", z - 18, GOLD, {"Sells": 2}, "scales")
    right(z, 3, "Scales", "Mint", "Golden Scales: all x2")

    # ---- LABORATORY: for the reborn --------------------------------------------
    z -= HALL
    hall(m, "Laboratory", z, (rgb(206, 214, 222), "Marble"), (rgb(66, 74, 92), "Metal"), jade)
    right(-28 - HALL, 5, "Laboratory", "Scales", "Laboratory", 1)
    bore(m, "AuroraBore", -20, z - 6, 7, "aurora", 2.8, jade, accent)
    bore(m, "BlackBore", -20, z - 12, 7, "black", 3.4, violet, accent)
    roof_dock(m, "RidgeDrone", -20, z - 18, 7, 17, "aurora", 3, jade, accent)
    machine(m, "Centrifuge", z - 25, 2, "Vial", jade, accent, -20, 7)
    machine(m, "Laser", z - 20, 2.5, "Gem", rgb(255, 90, 120), accent, -9, 5)
    machine(m, "Cutter", z - 17, 2.5, "Sculpture", violet, accent, 2, 3)
    left(z, 0, "AuroraBore", "Laboratory", "Aurora Bore", 1)
    left(z, 1, "Centrifuge", "AuroraBore", "Centrifuge x2", 1)
    left(z, 2, "BlackBore", "Centrifuge", "Black Ice Bore", 2)
    left(z, 3, "Laser", "Centrifuge", "Laser x2.5", 1)
    left(z, 4, "Cutter", "Laser", "Gem Cutter x2.5", 2)
    left(z, 5, "RidgeDrone", "AuroraBore, MineDrone", "Aurora Drone", 1)
    sled(m, "Hover", 23, z - 8, {"Carry": 36, "Melt": 0, "Speed": 1.5})
    right(z, 1, "HoverSled", "Laboratory, MotorSled", "Hover Sled", 1)
    shelf(m, "Telescope", z - 16.5, jade, {"Sells": 2}, "telescope")
    right(z, 2, "Telescope", "Laser", "Telescope: all x2", 2)
    bench(m, "AuroraPick", z - 22.6, 0, jade, {"Pick": 5, "Power": 18})
    right(z, 3, "AuroraPick", "Laboratory, CrystalPick", "Aurora Pick", 1)
    bench(m, "ObsidianPick", z - 29, 0, violet, {"Pick": 6, "Power": 42})
    right(z, 4, "ObsidianPick", "AuroraPick", "Obsidian Pick", 3)

    # ---- REACTOR -----------------------------------------------------------------
    z -= HALL
    hall(m, "Reactor", z, (rgb(40, 42, 52), "DiamondPlate"), (rgb(34, 36, 46), "Metal"), sun, last=True)
    right(z + HALL, 5, "Reactor", "Telescope, Cutter", "Reactor", 5)
    bore(m, "AncientBore", -20, z - 6, 7, "ancient", 3, rgb(240, 220, 170), accent)
    bore(m, "StormBore", -20, z - 12, 7, "storm", 3.6, sun, accent)
    roof_dock(m, "PeakDrone", -20, z - 18, 7, 17, "storm", 3, sun, accent)
    machine(m, "Coil", z - 25, 2.5, "Cell", sun, accent, -20, 7)
    machine(m, "Chamber", z - 20, 3, "Core", CYAN, accent, -9, 5)
    machine(m, "Condenser", z - 17, 3, "Core", PINK, accent, 2, 3)
    left(z, 0, "AncientBore", "Reactor", "Ancient Bore", 5)
    left(z, 1, "Coil", "AncientBore", "Tesla Coil x2.5", 5)
    left(z, 2, "StormBore", "Coil", "Thunder Bore", 6)
    left(z, 3, "Chamber", "Coil", "Cold Chamber x3", 5)
    left(z, 4, "Condenser", "Chamber", "Condenser x3", 6)
    left(z, 5, "PeakDrone", "StormBore, RidgeDrone", "Thunder Drone", 6)
    sled(m, "Cargo", 23, z - 8.5, {"Carry": 48, "Melt": 0, "Speed": 1.6})
    right(z, 1, "CargoSled", "Reactor, HoverSled", "Cargo Sled", 5)
    shelf(m, "Singularity", z - 16.8, PINK, {"Sells": 3}, "core")
    right(z, 2, "Singularity", "Chamber", "Singularity: all x3", 6)
    bench(m, "Tidebreaker", z - 22.8, 0, rgb(60, 224, 208), {"Pick": 7, "Power": 100})
    right(z, 3, "Tidebreaker", "Reactor, ObsidianPick", "Tidebreaker", 5)
    bench(m, "Thunderhead", z - 29.2, 0, sun, {"Pick": 8, "Power": 240})
    right(z, 4, "Thunderhead", "Tidebreaker", "Thunderhead", 7)


def plot(m, n, x, z, turned):
    accent = ACCENTS[n - 1]
    m.at, m.turned = (x, z), turned
    with m.model("Plot%d" % n, tags=["tycoon_plot"], attrs={"Order": n}):
        # ---- there from the start --------------------------------------------
        m.one("Ground", -30, 30, -1, 0, -PLOT_DEEP, 30, GROUND, "Concrete")
        m.one("BackYard", -30, 30, 0, 0.05, -PLOT_DEEP, -29, SNOW, "Snow", CanCollide=False)
        m.one("Yard", -30, 30, 0, 0.05, 11, 30, SNOW, "Snow", CanCollide=False)
        m.one("Bank_W", -31, -30, -1, 2.4, -PLOT_DEEP - 1, 30, SNOW, "Snow")
        m.one("Bank_E", 30, 31, -1, 2.4, -PLOT_DEEP - 1, 30, SNOW, "Snow")
        m.one("Bank_N", -30, 30, -1, 2.4, -PLOT_DEEP - 1, -PLOT_DEEP, SNOW, "Snow")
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
        button(m, "WoodSled", 12, 18.4, label="Wooden Sled")
        button(m, "SteelSled", 16.6, 18.4, "WoodSled, SteelPick", "Steel Sled")
        button(m, "InsulatedSled", 21.4, 18.4, "SteelSled, Melter", "Insulated Sled")
        button(m, "MotorSled", 26.4, 18.4, "InsulatedSled, Sculptor", "Motor Sled")

        # ---- the line ----------------------------------------------------------
        machine(m, "Crusher", 4, 1.5, "Cubes", CYAN, accent)
        machine(m, "Melter", -5, 2, "Water", rgb(96, 186, 240), accent)
        machine(m, "Sculptor", -14.5, 2.5, "Sculpture", PINK, accent)
        button(m, "Crusher", -11, 4, "WoodSled", "Crusher x1.5")
        button(m, "Melter", -11, -5, "Crusher, Walls", "Melter x2")
        button(m, "Sculptor", -10, -14.5, "Melter, Roof", "Sculptor x2.5")
        with m.model("FastHopper", tags=["tycoon_perk"], attrs={"Feed": 0.25}):
            m.one("Drive", BELT_X - 5.2, BELT_X - 3, 4.6, 6.6, 22.8, 25.6, DARK, "Metal")
            m.one("DriveLeg", BELT_X - 4.6, BELT_X - 3.8, 0, 4.6, 23.8, 24.6, STEEL, "Metal")
            m.part("DriveLight", (BELT_X - 4.1, 6.8, 24.2), (1.4, 0.4, 1.4), CYAN, "Neon", **DECOR)
        button(m, "FastHopper", -9.6, 20, "SteelPick", "Fast Hopper")
        dock(m, "IceDrone", 19.4, "common", 3, ICE, accent)
        dock(m, "CaveDrone", 16.2, "uncommon", 4, rgb(60, 225, 255), accent)
        button(m, "IceDrone", -11, 15, "FastHopper", "Ice Drone")
        button(m, "CaveDrone", -6.4, 15, "IceDrone, ReinforcedPick", "Cave Drone")

        # ---- picks, on the east wall ---------------------------------------------
        bench(m, "SteelPick", 3.6, 0, PALE, {"Pick": 2, "Power": 2})
        bench(m, "ReinforcedPick", -5.4, 0, GOLD, {"Pick": 3, "Power": 4})
        bench(m, "CrystalPick", -14.4, 0, CYAN, {"Pick": 4, "Power": 8})
        button(m, "SteelPick", 17.6, 3.6, "Crusher", "Steel Pick")
        button(m, "ReinforcedPick", 17.6, -5.4, "SteelPick, Walls", "Reinforced Pick")
        button(m, "CrystalPick", 17.6, -14.4, "ReinforcedPick, UpperFloor, Foundry", "Crystal Pick")

        # ---- the hall ----------------------------------------------------------
        with m.model("Walls"):
            for name, axis, at, a0, a1, gaps in (
                    ("Front", "x", 10, -26, 26, [(6, 12, 0, 10), (BELT_X, 5.6, 0, 6.8), (-7, 7, 4, 9), (20, 6, 4, 9)]),
                    ("Back", "x", -28, -26, 26, [(0, 12, 5, 10), (18, 8, 0, 10)]),
                    ("West", "z", -26, -27.5, 9.5, [(-10, 12, 5, 10)]),
                    ("East", "z", 26, -27.5, 9.5, [])):
                m.wall(name, axis, at, a0, a1, 0, 13, gaps, PLANK, "WoodPlanks", twice=False)
            m.one("Glass_1", -10.5, -3.5, 4, 9, 9.9, 10.1, ICE, "Glass", Transparency=0.6, CastShadow=False)
            m.one("Glass_2", 17, 23, 4, 9, 9.9, 10.1, ICE, "Glass", Transparency=0.6, CastShadow=False)
            m.one("Glass_3", -6, 6, 5, 10, -28.1, -27.9, ICE, "Glass", Transparency=0.6, CastShadow=False)
            m.one("Glass_4", -26.1, -25.9, 5, 10, -16, -4, ICE, "Glass", Transparency=0.6, CastShadow=False)
            m.one("Lintel", -0.6, 12.6, 10, 10.8, 9.2, 10.8, accent, "Metal")
        button(m, "Walls", 6, 15, "Crusher", "Walls")
        with m.model("Lamps"):
            for k, (lx, lz) in enumerate(((-25, -1), (25, -1), (-25, -20), (25, -20)), 1):
                m.part("Lamp_%d" % k, (lx, 10.8, lz), (0.8, 0.8, 4), WARM, "Neon", children=[light(1.3, 30, WARM)], **DECOR)
        button(m, "Lamps", 3, 3, "Walls")
        with m.model("Roof"):
            m.one("Slab", -26.5, 26.5, 13, FLOOR2, -28.5, 10.5, STEEL, "Metal")
            for k, bx in enumerate((-9, 9), 1):
                m.one("Beam_%d" % k, bx - 0.5, bx + 0.5, 12, 13, -27.5, 9.5, TIMBER, "Wood")
        button(m, "Roof", 3, -12, "Lamps")
        # Something hot: whoever has it runs that bit quicker.
        with m.model("Cocoa", tags=["tycoon_perk"], attrs={"Speed": 1.12}):
            m.one("Counter", 3, 11, 0, 3, -26.8, -24.4, TIMBER, "Wood")
            m.one("CounterTop", 2.8, 11.2, 3, 3.3, -27, -24.2, PLANK, "WoodPlanks")
            m.part("Kettle", (5, 4.2, -25.6), (1.8, 1.7, 1.7), RED, "Metal", ori=spin(0, math.pi / 2), Shape="Cylinder", CanCollide=False)
            m.part("Hob", (5, 3.4, -25.6), (1.8, 0.2, 1.8), EMBER, "Neon", **DECOR)
            for k, cx in enumerate((8, 9.2, 10.2), 1):
                m.part("Mug_%d" % k, (cx, 3.7, -25.4), (0.8, 0.7, 0.7), SNOW, "SmoothPlastic", ori=spin(0, math.pi / 2), Shape="Cylinder", CanCollide=False)
        button(m, "Cocoa", 7, -20, "Roof", "Hot Cocoa")

        # ---- the floor over it ------------------------------------------------
        with m.model("Stairs"):
            m.ramp("Ramp", 26.5, 30, -18, 8, 0, FLOOR2, "n", TIMBER, "WoodPlanks", twice=False)
            m.one("Landing", 26.5, 30, 13, FLOOR2, -24, -18, TIMBER, "WoodPlanks")
            m.one("LandingPost", 29, 30, 0, 13, -24, -23, TIMBER, "Wood")
        button(m, "Stairs", 15, 13.4, "Roof, Melter")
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
            # What you have found, on show: each stands on its own plinth once you have it.
            for k in range(1, len(RELICS) + 1):
                px = -13 + (k - 1) * 3.1
                m.one("Stand_%d" % k, px - 0.8, px + 0.8, FLOOR2, FLOOR2 + 2.6, 7, 8.6, DARK, "Marble")
                m.part("StandLight_%d" % k, (px, FLOOR2 + 2.7, 7.8), (1.2, 0.15, 1.2), WARM, "Neon", **DECOR)
                with m.model("Relic_%d" % k, tags=["tycoon_stand"], attrs={"Number": k}):
                    relic_parts(m, k, px, FLOOR2 + 2.8, 7.8, 0.6)
            # (What it is all for: the best of it, on show.)
            for k, (sx, sz, color) in enumerate(((-6, -24, ICE), (0, -24, rgb(60, 225, 255)), (6, -24, EMBER), (12, -24, VIOLET)), 1):
                m.one("Plinth_%d" % k, sx - 1.2, sx + 1.2, FLOOR2, FLOOR2 + 2.4, sz - 1.2, sz + 1.2, DARK, "Metal")
                m.part("Piece_%d" % k, (sx, FLOOR2 + 4.4, sz), (1.5, 4, 1.5), color, "Glass", ori=spin(0.5 * k, 0.12), Transparency=0.15, CanCollide=False, CastShadow=False)
        button(m, "UpperFloor", 18, -21, "Stairs", "Upper Floor", y=FLOOR2)
        # Its drone lands on the roof, and what it brings falls down a tube to the belt.
        with m.model("VolcanoDrone"):
            m.one("Pad", BELT_X - 3, BELT_X + 3, 27.4, 27.8, 4.6, 9.8, DARK, "Metal")
            m.part("Dock", (BELT_X, 28.4, 7.4), (2.8, 0.6, 2.8), accent, "Metal", tags=["tycoon_dropper"], attrs={"Drone": "rare", "Every": 6}, CanCollide=False)
            m.part("Ring", (BELT_X, 28.8, 7.4), (2, 0.2, 2), EMBER, "Neon", **DECOR)
            m.one("Tube", BELT_X - 1.5, BELT_X + 1.5, 6.9, 27.4, 5.9, 8.9, ICE, "Glass", Transparency=0.7, CanCollide=False, CanQuery=False, CastShadow=False)
        button(m, "VolcanoDrone", -10, -1, "UpperFloor, CaveDrone, CrystalPick", "Volcanic Drone", y=FLOOR2)
        with m.model("Beacon", tags=["tycoon_perk"], attrs={"Sells": 1.5}):
            m.part("Base", (6, 28.2, -9), (7, 1.6, 7), DARK, "Metal")
            m.part("Mast", (6, 35, -9), (1.4, 12, 1.4), STEEL, "Metal")
            m.part("Flame", (6, 43, -9), (4.4, 4.4, 4.4), CYAN, "Neon", Shape="Ball", children=[light(3, 60, CYAN)], CastShadow=False)
            m.part("Beam", (6, 145, -9), (1.6, 200, 1.6), accent, "Neon", Transparency=0.6, **DECOR)
        button(m, "Beacon", 6, -12, "VolcanoDrone, MotorSled", "Glacier Beacon", y=FLOOR2)
        halls(m, accent)
    m.at, m.turned = (0, 0), False


# ---------------------------------------------------------------- what there is to find

# (Shapes round where it stands; `s`: how big. Each: name, parts.)
RELICS = ["FROZEN COMPASS", "SHIP'S BELL", "AMBER BEETLE", "MAMMOTH TUSK", "OBSIDIAN HEART", "MINER'S LAMP", "BRASS SEXTANT", "BLACK BOX", "BLIND LANTERN", "HARBOUR KEY", "JADE MASK", "JAR OF LIGHTNING"]


def relic_parts(m, k, x, y, z, s=1.0):
    flat, up = spin(0, math.pi / 2), spin(0.6, 0.2)
    def p(name, at, size, color, material, **kw):
        kw.setdefault("CanCollide", False)
        m.part(name, (x + at[0] * s, y + at[1] * s, z + at[2] * s), [v * s for v in size], color, material, CanQuery=False, CastShadow=False, **kw)
    jade, black = rgb(60, 190, 130), rgb(24, 22, 30)
    if k == 1:
        p("Case", (0, 0.5, 0), (0.5, 2.2, 2.2), GOLD, "Metal", ori=flat, Shape="Cylinder")
        p("Face", (0, 0.8, 0), (0.15, 1.8, 1.8), SNOW, "SmoothPlastic", ori=flat, Shape="Cylinder")
        p("Needle", (0, 0.95, 0), (0.2, 0.12, 1.5), RED, "Neon", ori=spin(0.7))
    elif k == 2:
        p("Bell", (0, 1, 0), (1.6, 2, 2), GOLD, "Metal", ori=flat, Shape="Cylinder")
        p("Crown", (0, 1.8, 0), (1.5, 1.5, 1.5), GOLD, "Metal", Shape="Ball")
        p("Lip", (0, 0.3, 0), (0.3, 2.5, 2.5), WARM, "Metal", ori=flat, Shape="Cylinder")
    elif k == 3:
        p("Amber", (0, 1.1, 0), (2, 2, 2), rgb(255, 170, 50), "Glass", Shape="Ball", Transparency=0.35)
        p("Beetle", (0, 1.1, 0), (0.6, 0.5, 1), black, "SmoothPlastic", ori=up)
    elif k == 4:
        for j, (dx, dy, a) in enumerate(((-0.9, 0.5, 0.9), (-0.2, 1.2, 0.5), (0.7, 1.7, 0.2)), 1):
            p("Tusk_%d" % j, (dx, dy, 0), (0.7 - j * 0.12, 1.4, 0.7 - j * 0.12), rgb(236, 226, 200), "SmoothPlastic", ori=spin(0, -a))
    elif k == 5:
        p("Heart", (0, 1.1, 0), (1.4, 1.6, 1.4), black, "Glass", ori=spin(0.6, 0.7))
        p("Ember", (0, 1.1, 0), (0.7, 1.9, 0.7), EMBER, "Neon", ori=spin(0.6, 0.7))
    elif k == 6:
        p("Foot", (0, 0.2, 0), (0.4, 1.4, 1.4), DARK, "Metal", ori=flat, Shape="Cylinder")
        p("Flame", (0, 1, 0), (1.2, 1, 1), WARM, "Neon", ori=flat, Shape="Cylinder")
        p("Hood", (0, 1.8, 0), (0.4, 1.4, 1.4), DARK, "Metal", ori=flat, Shape="Cylinder")
    elif k == 7:
        p("Arc", (0, 1, 0), (0.25, 2.2, 2.2), GOLD, "Metal", ori=spin(0.5, 0.3), Shape="Cylinder")
        p("Glass", (0, 1.6, 0.4), (1.6, 0.5, 0.5), PALE, "Metal", ori=spin(0.9, 0.3), Shape="Cylinder")
    elif k == 8:
        p("Box", (0, 0.8, 0), (2, 1.3, 1.4), rgb(255, 120, 40), "Metal", ori=spin(0.4))
        p("Light", (0, 1.55, 0), (0.5, 0.25, 0.5), RED, "Neon", ori=spin(0.4))
    elif k == 9:
        p("Cage", (0, 1.1, 0), (1.3, 2, 1.3), black, "Metal", ori=spin(0.3), Transparency=0.3)
        p("Dark", (0, 1.1, 0), (0.9, 0.9, 0.9), VIOLET, "Neon", Shape="Ball")
    elif k == 10:
        p("Bow", (0, 1.9, 0), (0.3, 1.2, 1.2), rgb(60, 224, 208), "Metal", ori=spin(0.4), Shape="Cylinder")
        p("Shank", (0, 0.9, 0), (0.3, 1.7, 0.3), GOLD, "Metal", ori=spin(0.4))
        p("Bit", (0, 0.3, 0.2), (0.3, 0.6, 0.7), GOLD, "Metal", ori=spin(0.4))
    elif k == 11:
        p("Face", (0, 1.2, 0), (1.5, 2.2, 0.6), jade, "Marble", ori=spin(0.3))
        for j, d in enumerate((-0.35, 0.35), 1):
            p("Eye_%d" % j, (d, 1.5, 0.12 if d < 0 else -0.12), (0.35, 0.2, 0.7), rgb(200, 255, 220), "Neon", ori=spin(0.3))
    else:
        p("Jar", (0, 1, 0), (1.8, 1.4, 1.4), ICE, "Glass", ori=flat, Shape="Cylinder", Transparency=0.5)
        p("Bolt", (0, 1, 0), (0.3, 1.4, 0.3), rgb(255, 240, 110), "Neon", ori=up)
        p("Lid", (0, 2, 0), (0.3, 1.5, 1.5), DARK, "Metal", ori=flat, Shape="Cylinder")


def relic(m, k, x, y, z):
    """Lying about where somebody might look. (Each player finds each of them once.)"""
    with m.model("Relic%d" % k, tags=["tycoon_relic"], attrs={"Number": k, "Label": RELICS[k - 1]}):
        relic_parts(m, k, x, y, z)
        m.part("Gleam", (x, y + 1, z), (0.6, 0.6, 0.6), WARM, "Neon", Transparency=1, children=[light(1.6, 12, WARM)], **DECOR)


def post(m, area, label, price, x, z, faces, color, y=-0.4, reborn=0):
    """An outpost: a hut with a counter, its flag down until it is built. `faces`: its front."""
    fx, fz = faces
    ori = yaw_to(-fx, -fz)                         # (its front is -Z, so its counter looks at `faces`)
    def at(r, u, b):                               # to its right, up, behind
        return (x - fz * r - fx * b, y + u, z + fx * r - fz * b)
    with m.model("Post_" + area, tags=["tycoon_post"], attrs={"Area": area, "Label": label, "Price": int(price)}):
        m.part("Pad", at(0, 0.1, -4.5), (7, 0.2, 5), color, "Neon", ori=ori, Transparency=0.5, **DECOR)
        m.part("Floor", at(0, 0.2, 1.5), (10, 0.4, 7), PLANK, "WoodPlanks", ori=ori)
        m.part("Counter", at(0, 1.9, -1.4), (9, 3, 1.2), TIMBER, "Wood", ori=ori)
        m.part("Back", at(0, 4.4, 4.7), (10, 8, 0.6), PLANK, "WoodPlanks", ori=ori)
        for k, d in (("L", -4.7), ("R", 4.7)):
            m.part("Side_" + k, at(d, 4.4, 1.7), (0.6, 8, 6), PLANK, "WoodPlanks", ori=ori)
        m.part("Roof", at(0, 8.7, 0.8), (12, 0.6, 10), DARK, "Metal", ori=ori)
        m.part("RoofSnow", at(0, 9.2, 0.8), (11.4, 0.4, 9.4), SNOW, "Snow", ori=ori, CanCollide=False, CastShadow=False)
        m.part("Mast", at(5.6, 8, 4), (0.4, 16, 0.4), PALE, "Metal", ori=ori)
        m.part("Flag", at(4, 14.6, 4), (3.2, 2, 0.15), RED, "Neon", ori=ori, **DECOR)
        m.part("Board", at(0, 7.4, -2.2), (9, 1.8, 0.3), DARK, "Wood", ori=ori, children=[words("Front", label, color)])


def gate(m, area, label, reborn, axis, at, mid, wide, high, color, y=-0.4):
    """A wall of cold light in a doorway: solid until you have been reborn that often."""
    size = (wide, high, 1) if axis == "x" else (1, high, wide)
    pos = (mid, y + high / 2, at) if axis == "x" else (at, y + high / 2, mid)
    m.part("Gate_" + area, pos, size, color, "ForceField", tags=["tycoon_gate"], attrs={"Rebirths": reborn, "Area": area, "Label": label}, CastShadow=False)
    for k, d in (("A", -wide / 2 - 0.8), ("B", wide / 2 + 0.8)):
        p = (mid + d, y + high / 2 + 0.6, at) if axis == "x" else (at, y + high / 2 + 0.6, mid + d)
        s = (1.6, high + 1.2, 13) if axis == "x" else (13, high + 1.2, 1.6)
        m.part("GatePost_%s_%s" % (area, k), p, s, DARK, "Metal")
        q = (1.8, high, 1) if axis == "x" else (1, high, 1.8)
        for j, off in enumerate((-6.2, 6.2), 1):
            m.part("GateLight_%s_%s%d" % (area, k, j), (p[0], p[1], p[2] + off) if axis == "x" else (p[0] + off, p[1], p[2]), q, color, "Neon", **DECOR)


def zone(m, area, label, x0, x1, y0, y1, z0, z1, melt, color, reborn=0):
    attrs = {"Melt": melt, "Label": label, "Area": area}
    if reborn:
        attrs["Rebirths"] = reborn
    m.part("Zone_" + area, ((x0 + x1) / 2, (y0 + y1) / 2, (z0 + z1) / 2), (x1 - x0, y1 - y0, z1 - z0), color, "ForceField", tags=["tycoon_zone"], attrs=attrs, CanQuery=False, **INVISIBLE)


# ---------------------------------------------------------------- out on the glacier

def pine(m, n, x, z, s, y=0.0, bare=False):
    g = rgb(52, 92, 72)
    with m.model("Pine%s" % n):
        m.part("Trunk", (x, y + 2 * s, z), (1.1 * s, 5 * s, 1.1 * s), TIMBER, "Wood")
        turn = sum(map(ord, str(n)))
        for k, (h, w) in enumerate(((5, 7), (8, 5.2), (10.8, 3.2)), 1):
            ori = yaw_to(math.sin(turn * 1.7 + k), math.cos(turn * 1.7 + k))
            m.part("Needles_%d" % k, (x, y + h * s, z), (w * s, 2.4 * s, w * s), g, "Grass", ori=ori, CanCollide=False)
            if not bare:
                m.part("Snow_%d" % k, (x, y + (h + 1.35) * s, z), (w * s * 0.86, 0.4 * s, w * s * 0.86), SNOW, "Snow", ori=ori, CanCollide=False, CastShadow=False)


ICES = {
    # colour, material, see-through; the rock it stands on, and what glows at its foot
    "common": (ICE, "Ice", 0, GLACIER, "Glacier", None),
    "blue": (rgb(52, 120, 214), "Glass", 0.12, rgb(120, 160, 200), "Glacier", None),
    "uncommon": (rgb(60, 225, 255), "Neon", 0, rgb(34, 58, 88), "Slate", rgb(60, 225, 255)),
    "amber": (rgb(236, 150, 40), "Glass", 0.12, rgb(92, 70, 50), "Ground", rgb(255, 184, 76)),
    "rare": (rgb(74, 40, 52), "Glass", 0.05, COAL, "Basalt", EMBER),
    "gold": (rgb(255, 206, 84), "Foil", 0, rgb(96, 84, 72), "Rock", rgb(255, 206, 84)),
    "mythic": (rgb(178, 120, 255), "ForceField", 0, rgb(46, 32, 74), "Slate", VIOLET),
    "aurora": (rgb(84, 255, 176), "Neon", 0, rgb(40, 66, 74), "Slate", rgb(84, 255, 176)),
    "black": (rgb(22, 20, 34), "Glass", 0, rgb(30, 28, 40), "Basalt", rgb(110, 84, 190)),
    "tide": (rgb(30, 170, 160), "Glass", 0.1, rgb(60, 82, 84), "Rock", rgb(60, 224, 208)),
    "ancient": (rgb(206, 186, 140), "Marble", 0, rgb(120, 106, 82), "Sandstone", rgb(255, 220, 150)),
    "storm": (rgb(250, 240, 120), "Neon", 0, rgb(50, 52, 64), "Basalt", rgb(255, 246, 130)),
    "zero": (rgb(236, 250, 255), "ForceField", 0, rgb(214, 226, 238), "Marble", rgb(255, 255, 255)),
}
SLIM = {"uncommon", "mythic", "aurora", "storm", "zero"}
HEART = {"mythic": VIOLET, "zero": rgb(210, 240, 255)}        # (the middle one of these glows)


def outcrop(m, name, x, z, tier, s=1.0, chunks=6, regrow=8, y=-0.4, always=False):
    """Ice to mine: a rock that stays, and as many shards round it as there are pieces
    to be had. They go one at a time, and grow back."""
    color, material, clear, rock, stone, glow = ICES[tier]
    r = random.Random(name)
    attrs = {"Tier": tier, "Chunks": chunks, "Regrow": regrow}
    if always:
        attrs["Blizzard"] = False
    with m.model(name, tags=["tycoon_ice"], attrs=attrs):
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
            if tier in SLIM:
                high, wide = high * 1.12, wide * 0.68
            heart = k == 1 and tier in HEART
            # Leant away from the middle: sideways, once it is turned to face out.
            m.part("Shard%d" % k, (x + math.cos(a) * out * s, y + high * 0.42 * s, z + math.sin(a) * out * s), (wide * s, high * s, wide * s * r.uniform(0.75, 1)),
                   HEART[tier] if heart else color, "Neon" if heart else material, ori=spin(-a, -lean), Transparency=clear, CanCollide=False, CastShadow=False)


def signpost(m, name, x, z, faces, text, color, y=-0.4):
    """A board on two posts, to read from both sides."""
    ori = yaw_to(*faces)
    side = (abs(faces[1]), abs(faces[0]))
    for k, d in (("L", -5), ("R", 5)):
        m.part("%s_Post_%s" % (name, k), (x + side[0] * d, y + 5, z + side[1] * d), (0.8, 10, 0.8), TIMBER, "Wood")
    m.part(name, (x, y + 8.6, z), (12, 3, 0.5), DARK, "Wood", ori=ori, children=[words("Front", text, color), words("Back", text, color)])


def rock(m, name, x, z, w, h, color, material, y=-1.5, lean=0.2):
    r = random.Random(name)
    m.part(name, (x, y + h / 2, z), (w, h, w * r.uniform(0.8, 1.15)), color, material, ori=spin(r.uniform(0, 1.5), r.uniform(-lean, lean)))


ROCKS = {"glacier": (GLACIER, "Glacier", SNOW, "Snow"), "basalt": (BASALT, "Basalt", COAL, "Basalt"), "earth": (rgb(112, 104, 100), "Rock", SNOW, "Snow"),
         "sand": (rgb(170, 158, 134), "Sandstone", SNOW, "Snow"), "storm": (rgb(70, 76, 92), "Slate", rgb(180, 190, 206), "Snow")}


def mount(m, name, x0, x1, z0, z1, kind, y0=-1, high=40, peaks=None):
    """Solid mountain between two places, with peaks along its longer side."""
    color, material, top, crest = ROCKS[kind]
    m.one("Mount_" + name, x0, x1, y0, high, z0, z1, color, material)
    r = random.Random(name)
    long = x1 - x0 if x1 - x0 >= z1 - z0 else z1 - z0
    n = max(int(long / 34), 1) if peaks is None else peaks
    for q in range(n):
        t = (q + 0.5) / n
        px = x0 + (x1 - x0) * t if x1 - x0 >= z1 - z0 else (x0 + x1) / 2
        pz = z0 + (z1 - z0) * t if x1 - x0 < z1 - z0 else (z0 + z1) / 2
        w, h = min(max(min(x1 - x0, z1 - z0) * 1.1, 16), 36) * r.uniform(0.85, 1.1), r.uniform(12, 32)
        m.part("Peak_%s_%d" % (name, q), (px, high + h / 2 - 3, pz), (w, h, w), color, material, ori=spin(r.uniform(0, 1.5), r.uniform(-0.16, 0.16)))
        m.part("Crest_%s_%d" % (name, q), (px, high + h - 3, pz), (w * 0.86, 5, w * 0.86), top, crest, ori=spin(r.uniform(0, 1.5), r.uniform(-0.1, 0.1)), CastShadow=False)


def rim(m, name, axis, at, a0, a1, gap, kind, thick=10):
    """Mountain with one way through it: `gap` = (middle, wide, high)."""
    color, material, top, crest = ROCKS[kind]
    m.wall("Rim_" + name, axis, at, a0, a1, -1, 40, [(gap[0], gap[1], -1, gap[2])] if gap else [], color, material, thick=thick, twice=False)
    if gap:
        lo, hi = gap[0] - gap[1] / 2, gap[0] + gap[1] / 2
        if axis == "x":
            m.one("Sill_" + name, lo, hi, -1, -0.35, at - thick / 2, at + thick / 2, SNOW, "Snow")
        else:
            m.one("Sill_" + name, at - thick / 2, at + thick / 2, -1, -0.35, lo, hi, SNOW, "Snow")


CAVE = [(-166, -34), (-168, 32), (-182, -16), (-184, 14), (-190, 37), (-196, -36), (-204, 0), (-208, 24), (-212, -22), (-224, -38), (-226, 38), (-230, 8), (-240, -18), (-241, 24)]
CRATER = [(168, -30), (170, 32), (188, -8), (190, 20), (196, -36), (206, 38), (214, 4), (220, -34), (234, 26), (236, -4)]
STARS = [(-125, 15), (-54, -15), (-18, 15), (18, -15), (54, 15), (125, -15)]
END = 248                    # where the cave and the crater end, and what is behind them begins


def cave(m):
    a, b = -END, -FIELD
    m.one("Cave_Floor", a, b, -0.4, -0.2, -WIDE, WIDE, rgb(56, 78, 104), "Slate")
    m.wall("Cave_End", "z", a - 4, -WIDE, WIDE, -1, 40, [(0, 14, -1, 12)], GLACIER, "Glacier", thick=8, twice=False)
    m.one("Cave_EndSill", a - 8, a, -1, -0.2, -7, 7, rgb(56, 78, 104), "Slate")
    m.one("Cave_Roof", a, b + 2, 26, 40, -WIDE, WIDE, GLACIER, "Glacier")
    m.wall("Cave_Mouth", "z", b, -WIDE, WIDE, -0.4, 26, [(0, 34, -0.4, 16)], GLACIER, "Glacier", thick=5, twice=False)
    m.one("Cave_Brow", b - 3.4, b + 3.4, 15.4, 18, -19, 19, SNOW, "Snow", CanCollide=False)
    m.one("Cave_Snow", a, b + 1, 40, 41.4, -WIDE, WIDE, SNOW, "Snow")
    r = random.Random("cave")
    for k, (x, z) in enumerate(((-174, 0), (-196, 14), (-197, -14), (-218, -8), (-220, 20), (-236, 38)), 1):
        w = r.uniform(4, 6)
        m.part("Cave_Pillar_%d" % k, (x, 12.8, z), (w, 27, w), rgb(120, 170, 206), "Glacier", ori=spin(r.uniform(0, 1.5), r.uniform(-0.05, 0.05)))
    for k in range(22):
        x, z, h = r.uniform(a + 4, b - 6), r.uniform(-WIDE + 4, WIDE - 4), r.uniform(4, 10)
        m.part("Cave_Icicle_%d" % (k + 1), (x, 26.4 - h / 2, z), (1.3, h, 1.3), ICE, "Glass", ori=spin(r.uniform(0, 1.5), r.uniform(-0.08, 0.08)), Transparency=0.2, **DECOR)
    for k, (x, z) in enumerate(((-162, -44.6), (-180, 44.6), (-198, -44.6), (-216, 44.6), (-234, -44.6), (-246.6, -22), (-246.6, 30)), 1):
        m.part("Cave_Vein_%d" % k, (x, 9, z), (2.4, 9, 2.4), rgb(60, 225, 255), "Neon", ori=spin(k * 0.7, 0.4), children=[light(2, 44, rgb(110, 214, 255))], **DECOR)
    for k, (x, z) in enumerate(CAVE, 1):
        outcrop(m, "Frost%d" % k, x, z, "uncommon", 1.0, 8, 6, y=-0.2)
    relic(m, 4, -244, -0.2, 42)
    post(m, "cave", "CAVE OUTPOST", 2500, -160, 14, (0, -1), rgb(60, 225, 255), y=-0.2)
    zone(m, "cave", "DEEP FROST CAVE", a, b, -1, 25, -WIDE, WIDE, 0.5, CYAN)


def crater(m):
    a, b = FIELD, END
    m.one("Crater_Floor", a, b, -0.4, -0.2, -WIDE, WIDE, BASALT, "Basalt")
    m.wall("Crater_End", "z", b + 4, -WIDE, WIDE, -1, 40, [(-24, 14, -1, 12)], BASALT, "Basalt", thick=8, twice=False)
    m.one("Crater_EndSill", b, b + 8, -1, -0.2, -31, -17, BASALT, "Basalt")
    m.wall("Crater_Rim", "z", a, -WIDE, WIDE, -0.4, 11, [(0, 34, -0.4, 11)], BASALT, "Basalt", thick=5, twice=False)
    for k, z in enumerate((-20, 20), 1):
        m.part("Crater_Tooth_%d" % k, (a, 8, z), (6, 17, 6), COAL, "Basalt", ori=spin(0.4 * k, 0.1 if z > 0 else -0.1))
    # Where it has run: down the end wall, and pools of it on the ground. (To look at.)
    m.one("Lava_Fall", b - 0.4, b + 0.2, -0.2, 34, -3, 7, EMBER, "Neon", children=[light(3, 60, EMBER)], **DECOR)
    for k, (x, z, w) in enumerate(((243, 4, 18), (204, 14, 13), (180, -26, 11), (226, -44, 9), (181, 40, 9)), 1):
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
        outcrop(m, "Ember%d" % k, x, z, "rare", 1.05, 8, 7, y=-0.2)
    relic(m, 5, 244, -0.2, 42)
    post(m, "crater", "CRATER OUTPOST", 25000, 162, 14, (0, -1), EMBER, y=-0.2)
    zone(m, "crater", "VOLCANIC PERMAFROST", a, b, -2, 42, -WIDE, WIDE, 1.5, EMBER)


def lake(m):
    """North-west: a lake frozen over, and what was on it that night."""
    blue = rgb(96, 160, 255)
    m.one("Lake_Ice", -284, -172, -0.45, -0.15, -246, -76, rgb(112, 170, 226), "Ice", Transparency=0.12)
    m.one("Lake_Deep", -284, -172, -0.4, -0.38, -246, -76, rgb(28, 66, 120), "SmoothPlastic", **DECOR)
    r = random.Random("lake")
    for k in range(12):
        x, z = r.uniform(-280, -178), r.uniform(-240, -82)
        m.part("Lake_Crack_%d" % k, (x, -0.12, z), (0.4, 0.06, r.uniform(12, 30)), SNOW, "Neon", ori=spin(r.uniform(0, 3)), Transparency=0.4, **DECOR)
    # A ship that never got out: her bow up, her back broken.
    hull = rgb(84, 58, 44)
    for k, (dx, w, h, y, lean) in enumerate(((0, 15, 9, 3.4, 0), (15, 13, 10, 4.6, 0.08), (28, 10, 11, 6.6, 0.18)), 1):
        m.part("Wreck_Hull_%d" % k, (-262 + dx, y - 1, -212), (16, h, w), hull, "WoodPlanks", ori=spin(0, lean))
        m.part("Wreck_Deck_%d" % k, (-262 + dx - lean * h / 2, y - 1 + h / 2 + 0.2, -212), (16, 0.5, w + 1), PLANK, "WoodPlanks", ori=spin(0, lean))
    m.part("Wreck_Mast", (-258, 18, -212), (1.4, 30, 1.4), TIMBER, "Wood", ori=spin(0.3, 0.2))
    m.part("Wreck_Yard", (-261, 25, -212), (0.8, 0.8, 18), TIMBER, "Wood", ori=spin(0.2, 0.2), CanCollide=False)
    m.part("Wreck_Sail", (-261.4, 19, -211), (0.3, 11, 15), rgb(206, 200, 186), "Fabric", ori=spin(0.2, 0.2), CanCollide=False, CanQuery=False)
    m.one("Wreck_Aft", -276, -270, -0.4, 10.5, -219, -205, hull, "WoodPlanks")
    for k, (x, z) in enumerate(((-196, -96), (-214, -232)), 1):
        for name, dx, dz, w, d in (("N", 0, -3, 7, 0.4), ("W", -3.3, 0, 0.4, 6), ("E", 3.3, 0, 0.4, 6)):
            m.one("Hut%d_%s" % (k, name), x + dx - w / 2, x + dx + w / 2, -0.3, 6, z + dz - d / 2, z + dz + d / 2, [RED, DEEP][k - 1], "WoodPlanks")
        m.one("Hut%d_Roof" % k, x - 4.4, x + 4.4, 6, 6.5, z - 4, z + 4, SNOW, "Snow")
        m.part("Hut%d_Lamp" % k, (x, 5.6, z), (1, 0.4, 1), WARM, "Neon", children=[light(1.4, 20, WARM)], **DECOR)
        m.part("Hut%d_Hole" % k, (x, -0.12, z + 8), (0.1, 4, 4), rgb(16, 34, 66), "Glass", ori=spin(0, math.pi / 2), Shape="Cylinder", **DECOR)
    for k, (x, z) in enumerate(((-182, -108), (-186, -140), (-206, -118), (-228, -98), (-252, -92), (-276, -110), (-240, -126), (-214, -150), (-262, -146), (-188, -172), (-226, -178), (-198, -204), (-182, -232), (-240, -236)), 1):
        outcrop(m, "Lake%d" % k, x, z, "blue", 1.0, 7, 6, y=-0.2)
    relic(m, 2, -279, -0.2, -226)
    post(m, "lake", "LAKE OUTPOST", 1500, -168, -92, (1, 0), blue)
    zone(m, "lake", "FROZEN LAKE", -IN, -156, -2, 60, -252, -60, 0.9, blue)


def forest(m):
    """South-west: trees older than the ice, and what bled out of them."""
    m.one("Forest_Floor", -IN, -156, -0.4, -0.3, 60, 252, rgb(196, 206, 206), "Snow", CanCollide=False)
    spots = [(-180, 92), (-196, 124), (-184, 150), (-214, 100), (-232, 128), (-252, 98), (-274, 118), (-212, 160), (-246, 156), (-186, 196), (-222, 204), (-262, 210)]
    for k, (x, z) in enumerate(spots, 1):
        outcrop(m, "Amber%d" % k, x, z, "amber", 1.0, 7, 7)
    r, trees, n = random.Random("forest"), [], 0
    while n < 30:
        x, z, s = r.uniform(-284, -162), r.uniform(66, 246), r.uniform(1.6, 3)
        clear = all(math.hypot(x - a, z - b) > 9 + s for a, b in spots) and all(math.hypot(x - a, z - b) > 4.5 * s for a, b in trees)
        # (Not on the way in, nor on the way to the gate, the hut, the log.)
        if clear and not (abs(z - 120) < 9 and x > -190) and not (abs(z - 170) < 10) and not (x > -178 and 70 < z < 104) and math.hypot(x + 268, z - 236) > 15 and math.hypot(x + 226, z - 232) > 13:
            n += 1
            trees.append((x, z))
            pine(m, "_F%d" % n, x, z, s, -0.4)
    # A trunk that came down long ago, hollow right through.
    bark = rgb(84, 62, 46)
    for name, y0, y1, z0, z1 in (("Top", 6.4, 7.4, 228, 236), ("Low", -0.4, -0.2, 228, 236), ("N", -0.4, 6.4, 227, 228), ("S", -0.4, 6.4, 236, 237)):
        m.one("Log_" + name, -238, -214, y0, y1, z0, z1, bark, "Wood")
    m.one("Log_Snow", -238, -214, 7.4, 7.8, 228, 236, SNOW, "Snow", CanCollide=False)
    relic(m, 3, -226, -0.2, 232)
    # A ring of stones round a fire nobody lit.
    for j in range(8):
        t = j * math.pi / 4 + 0.2
        m.part("Ring_Stone_%d" % j, (-268 + math.cos(t) * 10, 2.4, 236 + math.sin(t) * 10), (2.4, 7 if j % 2 else 5.4, 1.4), rgb(126, 128, 124), "Rock", ori=spin(-t, 0.08))
    m.part("Ring_Fire", (-268, 0.4, 236), (1.6, 1.8, 1.6), rgb(255, 184, 76), "Neon", ori=spin(0.7, 0.3), children=[light(2, 30, rgb(255, 184, 76))], **DECOR)
    post(m, "forest", "FOREST OUTPOST", 9000, -170, 86, (1, 0), rgb(255, 184, 76))
    zone(m, "forest", "OLD FOREST", -IN, -156, -2, 60, 60, 252, 0.85, rgb(255, 184, 76))


def mine(m):
    """North-east: a hill they dug for gold, and dug out."""
    earth = rgb(104, 92, 80)
    m.one("Mine_Floor", 156, IN, -0.4, -0.3, -252, -60, rgb(128, 116, 102), "Ground", CanCollide=False)
    # The hill: a tunnel right through it, a hall in the middle of that, and a way up.
    x0, x1, z0, z1 = 196, 262, -226, -146
    m.one("Hill_N", x0, x1, -1, 20, z0, -192, earth, "Rock")
    m.one("Hill_S", x0, x1, -1, 20, -166, z1, earth, "Rock")
    m.one("Hill_W", x0, 210, -1, 20, -192, -184, earth, "Rock")
    m.one("Hill_W2", x0, 210, -1, 20, -174, -166, earth, "Rock")
    m.one("Hill_E", 248, x1, -1, 20, -192, -184, earth, "Rock")
    m.one("Hill_E2", 248, x1, -1, 20, -174, -166, earth, "Rock")
    m.one("Hill_Roof", x0, x1, 12, 20, -192, -166, earth, "Rock")
    m.one("Hill_Snow", x0, x1, 20, 20.4, z0, z1, SNOW, "Snow")
    m.ramp("Hill_Ramp", 212, 226, -146, -104, -0.4, 20.4, "n", earth, "Rock", twice=False)
    for k, x in enumerate((197, 209, 229, 249, 261), 1):
        for j, z in enumerate((-183, -175) if k != 3 else (-191, -167), 1):
            m.one("Prop_%d%d" % (k, j), x - 0.5, x + 0.5, -0.4, 11, z - 0.5, z + 0.5, TIMBER, "Wood")
        m.one("PropTop_%d" % k, x - 0.6, x + 0.6, 11, 12, (-184 if k != 3 else -192), (-174 if k != 3 else -166), TIMBER, "Wood")
    for k, (x, z) in enumerate(((203, -179), (222, -186), (236, -172), (255, -179)), 1):
        m.part("Mine_Lamp_%d" % k, (x, 10.4, z), (1, 1, 1), WARM, "Neon", children=[light(1.8, 26, WARM)], **DECOR)
    for k, (x, y, z) in enumerate(((213, 4, -191.8), (232, 7, -166.2), (245, 5, -191.8)), 1):
        m.part("Vein_%d" % k, (x, y, z), (9, 1.4, 0.6), GOLD, "Neon", ori=spin(0, 0.4 * (-1) ** k), **DECOR)
    # Rails from the trail to the hill, and carts on them.
    for k, dx in enumerate((-1.4, 1.4), 1):
        m.one("Rail_%d" % k, 160, 292, -0.3, 0, -179 + dx - 0.2, -179 + dx + 0.2, STEEL, "Metal", CanCollide=False)
    for k in range(22):
        m.one("Tie_%d" % k, 161 + k * 6, 162 + k * 6, -0.34, -0.12, -181.4, -176.6, TIMBER, "Wood", CanCollide=False)
    for k, (x, full) in enumerate(((176, True), (276, False)), 1):
        m.one("Cart_%d" % k, x - 2.6, x + 2.6, 0.8, 3.6, -180.8, -177.2, DARK, "Metal")
        for j, (dx, dz) in enumerate(((-1.6, -1.6), (1.6, -1.6), (-1.6, 1.6), (1.6, 1.6)), 1):
            m.part("Wheel_%d%d" % (k, j), (x + dx, 0.6, -179 + dz), (0.4, 1.2, 1.2), STEEL, "Metal", ori=yaw_to(1, 0), Shape="Cylinder", CanCollide=False)
        if full:
            m.part("Load_%d" % k, (x, 3.9, -179), (4, 1.6, 2.8), GOLD, "Foil", ori=spin(0.1, 0.1), CanCollide=False)
    # The wheel over the shaft.
    for k, (dx, lean) in enumerate(((-5, -0.2), (5, 0.2)), 1):
        for j, dz in enumerate((-4, 4), 1):
            m.part("Head_%d%d" % (k, j), (276 + dx * 0.6, 13, -84 + dz), (1.2, 27, 1.2), TIMBER, "Wood", ori=spin(0, lean))
    m.part("Head_Wheel", (276, 26, -84), (1, 8, 8), DARK, "Metal", ori=yaw_to(1, 0), Shape="Cylinder")
    m.one("Head_Shed", 270, 282, -0.4, 5, -90, -78, PLANK, "WoodPlanks")
    for k, (x, z) in enumerate(((176, -92), (196, -84), (226, -84), (250, -100), (182, -146), (178, -206), (200, -240), (236, -240), (274, -232), (276, -130), (222, -188), (238, -170)), 1):
        outcrop(m, "Gold%d" % k, x, z, "gold", 1.05, 7, 8)
    relic(m, 6, 252, 20.4, -218)
    post(m, "mine", "MINE OUTPOST", 80000, 168, -150, (-1, 0), GOLD)
    zone(m, "mine", "GOLD MINE", 156, IN, -2, 60, -252, -60, 1.0, GOLD)


def ridge(m):
    """South-east: up, and up again, to where the lights come down."""
    jade, stone = rgb(84, 255, 176), rgb(92, 108, 126)
    m.one("Ridge_1", 156, IN, -1, 10, 192, 252, stone, "Slate")
    m.one("Ridge_2", 156, 250, 10, 20, 214, 252, stone, "Slate")
    m.one("Ridge_3", 156, 212, 20, 30, 232, 252, stone, "Slate")
    for k, (a, b, y, c, d) in enumerate(((156, IN, 10, 192, 214), (212, 250, 20, 214, 252), (156, 212, 20, 214, 232), (156, 212, 30, 232, 252), (250, IN, 10, 214, 252)), 1):
        m.one("Ridge_Snow_%d" % k, a, b, y, y + 0.3, c, d, SNOW, "Snow")
    m.ramp("Ridge_Ramp_1", 160, 174, 162, 192, -0.4, 10.3, "s", stone, "Slate", twice=False)
    m.ramp("Ridge_Ramp_2", 252, 264, 192, 214, 10.3, 20.3, "s", stone, "Slate", twice=False)
    m.one("Ridge_Step", 250, 264, 10, 20.3, 214, 224, stone, "Slate")
    m.ramp("Ridge_Ramp_3", 212, 236, 236, 248, 20.3, 30.3, "w", stone, "Slate", twice=False)
    # The lights themselves, hanging over it.
    for k, (x, y, z, w, h, a, c) in enumerate(((186, 74, 236, 70, 44, 0.2, jade), (246, 82, 222, 80, 50, -0.3, rgb(110, 180, 255)), (212, 92, 190, 90, 40, 0.1, VIOLET), (270, 70, 160, 50, 36, 0.8, jade)), 1):
        m.part("Aurora_%d" % k, (x, y, z), (w, h, 0.4), c, "Neon", ori=spin(a, 0.06), Transparency=0.82, **DECOR)
        m.part("Aurora_%dB" % k, (x + 3, y - 10, z + 2), (w * 0.8, h * 0.5, 0.4), c, "Neon", ori=spin(a + 0.05, 0.06), Transparency=0.74, **DECOR)
    for k, (x, z, y) in enumerate(((184, 84, -0.4), (222, 74, -0.4), (262, 92, -0.4), (236, 124, -0.4), (276, 140, -0.4), (196, 146, -0.4), (194, 203, 10.3), (232, 202, 10.3), (278, 234, 10.3), (230, 224, 20.3), (184, 223, 20.3), (170, 242, 30.3)), 1):
        outcrop(m, "Aurora%d" % k, x, z, "aurora", 1.05, 7, 8, y=y)
    for k, (x, z) in enumerate(((206, 104), (250, 108), (172, 126), (280, 112), (214, 172)), 1):
        rock(m, "Ridge_Rock_%d" % k, x, z, 7, 12, stone, "Slate")
    relic(m, 7, 200, 30.3, 247)
    post(m, "ridge", "RIDGE OUTPOST", 500000, 168, 86, (-1, 0), jade)
    zone(m, "ridge", "AURORA RIDGE", 156, IN, -2, 120, 60, 252, 0.8, jade)


# ---------------------------------------------------------------- behind the gates

def crash(m):
    """Past the gold mine: something came down here, and it still hums."""
    m.one("Crash_Floor", OUT_, 440, -0.4, -0.3, -252, -100, rgb(56, 50, 66), "Slate", CanCollide=False)
    cx, cz = 372, -178
    m.part("Crash_Disc", (cx, 6, cz), (6, 46, 46), rgb(70, 74, 92), "Metal", ori=[[0.342, -0.94, 0], [0.94, 0.342, 0], [0, 0, 1]], Shape="Cylinder")
    m.part("Crash_Dome", (cx - 4, 15, cz), (20, 16, 20), rgb(150, 110, 230), "Glass", Shape="Ball", Transparency=0.3)
    m.part("Crash_Rim", (cx, 6, cz), (1.4, 47.6, 47.6), VIOLET, "Neon", ori=[[0.342, -0.94, 0], [0.94, 0.342, 0], [0, 0, 1]], Shape="Cylinder", Transparency=0.2, **DECOR)
    r = random.Random("crash")
    for k in range(14):
        a, d = k * 0.449, r.uniform(38, 46)
        x, z = cx + math.cos(a) * d, cz + math.sin(a) * d
        if abs(z + 170) < 12 and x < cx:
            continue
        rock(m, "Crash_Lip_%d" % k, x, z, r.uniform(6, 9), r.uniform(5, 11), rgb(60, 54, 70), "Slate", lean=0.4)
    for k, (x, z, h) in enumerate(((322, -224, 14), (424, -124, 18), (420, -232, 11), (330, -120, 9)), 1):
        m.part("Crash_Shard_%d" % k, (x, h / 2 - 1, z), (3, h, 7), rgb(84, 90, 110), "Metal", ori=spin(k * 1.1, 0.35))
        m.part("Crash_ShardGlow_%d" % k, (x, h / 2, z), (3.2, h * 0.5, 0.6), VIOLET, "Neon", ori=spin(k * 1.1, 0.35), **DECOR)
    m.part("Crash_Beam", (cx - 4, 150, cz), (3, 260, 3), VIOLET, "Neon", Transparency=0.65, **DECOR)
    for k, (x, z) in enumerate(((316, -146), (322, -196), (350, -120), (344, -238), (386, -112), (384, -240), (412, -146), (428, -178), (414, -206), (330, -172)), 1):
        outcrop(m, "Cosmic%d" % k, x, z, "mythic", 1.05, 7, 8, always=True)
    relic(m, 8, 398, -0.3, -178)
    post(m, "crash", "CRASH SITE OUTPOST", 1.5e6, 312, -122, (0, -1), VIOLET)
    zone(m, "crash", "CRASH SITE", OUT_, 440, -2, 60, -252, -100, 1.0, VIOLET, 1)


def abyss(m):
    """Behind the cave: down, into where no light goes."""
    a, b, top, low = -440, -END - 8, -268, -20.4
    dark, slate = rgb(34, 34, 48), rgb(28, 28, 40)
    m.one("Abyss_Lip", top, b, -1, -0.2, -14, 14, slate, "Basalt")
    m.ramp("Abyss_Ramp", -316, top, -14, 14, low, -0.2, "e", slate, "Basalt", twice=False)
    m.one("Abyss_Floor", a, -316, -24, low, -WIDE, WIDE, slate, "Basalt")
    for k, (z0, z1) in enumerate(((-WIDE, -14), (14, WIDE)), 1):
        m.one("Abyss_Side_%d" % k, -316, b, -24, 40, z0, z1, dark, "Basalt")
    m.one("Abyss_Neck", -316, b, 12, 40, -14, 14, dark, "Basalt")
    m.one("Abyss_Roof", a, -316, 8, 40, -WIDE, WIDE, dark, "Basalt")
    m.one("Abyss_Snow", a, b, 40, 41.4, -WIDE, WIDE, SNOW, "Snow")
    r = random.Random("abyss")
    violet = rgb(150, 120, 220)
    spots = [(-330, -36), (-332, 34), (-350, -12), (-352, 18), (-366, -38), (-372, 38), (-386, 0), (-398, -26), (-402, 28), (-420, -40), (-424, 10), (-430, 40)]
    for k, (x, z) in enumerate(spots, 1):
        outcrop(m, "Black%d" % k, x, z, "black", 1.05, 7, 8, y=low)
    n = 0
    while n < 14:                                  # (what grows down there makes its own light)
        x, z, h = r.uniform(-436, -322), r.uniform(-43, 43), r.uniform(4, 13)
        if all(math.hypot(x - p, z - q) > 7 for p, q in spots) and math.hypot(x + 322, z) > 14 and math.hypot(x + 340, z - 38) > 12 and math.hypot(x + 436, z + 20) > 8:
            n += 1
            c = [violet, rgb(90, 200, 230), rgb(220, 110, 210)][n % 3]
            spots.append((x, z))
            m.part("Shroom_%d" % n, (x, low + h / 2, z), (h, 1.1, 1.1), rgb(150, 146, 170), "SmoothPlastic", ori=spin(0, math.pi / 2), Shape="Cylinder")
            m.part("ShroomCap_%d" % n, (x, low + h, z), (1.4, h * 0.6 + 2, h * 0.6 + 2), c, "Neon", ori=spin(0, math.pi / 2), Shape="Cylinder", children=[light(1.5, 26, c)] if n % 2 else None, **DECOR)
    for k, (x, z, w) in enumerate(((-360, 2, 10), (-410, -8, 14), (-342, -44, 8)), 1):
        m.part("Abyss_Pool_%d" % k, (x, low + 0.05, z), (0.12, w, w), violet, "Neon", ori=spin(0, math.pi / 2), Shape="Cylinder", Transparency=0.3, children=[light(1.6, 30, violet)], **DECOR)
    relic(m, 9, -437, low, -22)
    post(m, "abyss", "ABYSS OUTPOST", 2e7, -340, 39, (0, -1), violet, y=low)
    zone(m, "abyss", "THE ABYSS", a, b, -24, 12, -WIDE, WIDE, 0.6, violet, 2)


def harbour(m):
    """Past the far shore of the lake: where the ships went to."""
    teal, rust = rgb(60, 224, 208), rgb(150, 84, 58)
    m.one("Harbour_Quay", -372, -OUT_, -1, -0.2, -252, -100, rgb(120, 128, 132), "Concrete")
    m.one("Harbour_Sea", -440, -372, -0.6, -0.3, -252, -100, rgb(30, 120, 122), "Glass", Transparency=0.15)
    m.one("Harbour_Edge", -373, -371.6, -0.4, 0.5, -252, -100, GOLD, "Concrete")
    for k, z in enumerate((-226, -132), 1):
        m.one("Pier_%d" % k, -424, -372, -0.4, 0.6, z - 5, z + 5, PLANK, "WoodPlanks")
        for j in range(4):
            m.one("Pier_%d_Post_%d" % (k, j), -422 + j * 14, -420.6 + j * 14, -0.4, 3.4, z + 4, z + 5.4, TIMBER, "Wood")
    # A freighter, stern under.
    for k, (dx, y, h) in enumerate(((0, 1, 10), (18, 3.6, 12), (35, 6.4, 13)), 1):
        m.part("Freighter_%d" % k, (-424 + dx, y, -180), (19, h, 20), rust, "CorrodedMetal", ori=spin(0, 0.14))
    m.part("Freighter_Bridge", (-420, 14, -180), (9, 16, 14), SNOW, "Metal", ori=spin(0, 0.14))
    m.part("Freighter_Glass", (-415.2, 18, -180), (0.6, 3, 12), teal, "Neon", ori=spin(0, 0.14), **DECOR)
    # Two cranes over the quay, and what they never loaded.
    for k, z in enumerate((-206, -150), 1):
        for j, (dx, dz) in enumerate(((-5, -5), (5, -5), (-5, 5), (5, 5)), 1):
            m.one("Crane%d_Leg_%d" % (k, j), -360 + dx - 0.8, -360 + dx + 0.8, -0.4, 26, z + dz - 0.8, z + dz + 0.8, GOLD, "Metal")
        m.one("Crane%d_Cab" % k, -367, -353, 26, 31, z - 6, z + 6, DARK, "Metal")
        m.one("Crane%d_Jib" % k, -414, -340, 31, 33.4, z - 1.4, z + 1.4, GOLD, "Metal")
        m.one("Crane%d_Line" % k, -398.2, -397.8, 14, 31, z - 0.2, z + 0.2, DARK, "Metal", **DECOR)
        m.one("Crane%d_Box" % k, -402, -394, 9, 14, z - 4, z + 4, [RED, DEEP][k - 1], "CorrodedMetal")
    for k, (x, z, y, c) in enumerate(((-322, -240, 0, RED), (-322, -240, 1, DEEP), (-338, -240, 0, GOLD), (-318, -112, 0, DEEP), (-334, -112, 0, rust), (-326, -112, 1, RED)), 1):
        m.one("Container_%d" % k, x - 7, x + 7, y * 7 - 0.2, y * 7 + 6.8, z - 4, z + 4, c, "CorrodedMetal")
    m.part("Light_Tower", (-432, 14, -112), (28, 9, 9), SNOW, "Concrete", ori=spin(0, math.pi / 2), Shape="Cylinder")
    m.part("Light_Lamp", (-432, 30, -112), (4, 6, 6), WARM, "Neon", ori=spin(0, math.pi / 2), Shape="Cylinder", children=[light(4, 60, WARM)], **DECOR)
    m.part("Light_Hat", (-432, 32.8, -112), (1.6, 10, 10), RED, "Metal", ori=spin(0, math.pi / 2), Shape="Cylinder")
    for k, (x, z) in enumerate(((-316, -140), (-318, -206), (-340, -128), (-340, -178), (-344, -222), (-384, -112), (-390, -152), (-386, -206), (-396, -244), (-428, -150), (-430, -214), (-410, -112)), 1):
        outcrop(m, "Tide%d" % k, x, z, "tide", 1.1, 7, 8, y=-0.3)
    relic(m, 10, -421, 0.6, -226)
    post(m, "harbour", "HARBOUR OUTPOST", 2.5e8, -306, -192, (-1, 0), teal, y=-0.2)
    zone(m, "harbour", "SUNKEN HARBOUR", -440, -OUT_, -2, 60, -252, -100, 0.9, teal, 3)


def temple(m):
    """Beyond the forest: older than the glacier, and it was never built by us."""
    sand, sun = rgb(186, 170, 132), rgb(255, 220, 150)
    m.one("Temple_Court", -440, -OUT_, -0.4, -0.3, 100, 252, rgb(164, 152, 126), "Cobblestone", CanCollide=False)
    cx, cz = -386, 176
    for k, half in enumerate((32, 23, 14), 1):
        m.one("Temple_Tier_%d" % k, cx - half, cx + half, (k - 1) * 7 - 0.4, k * 7 - 0.4, cz - half, cz + half, sand, "Sandstone")
        m.one("Temple_Frieze_%d" % k, cx - half - 0.2, cx + half + 0.2, k * 7 - 1.6, k * 7 - 1, cz - half - 0.2, cz + half + 0.2, sun, "Neon", Transparency=0.35, **DECOR)
    m.ramp("Temple_Ramp_1", cx + 32, cx + 50, cz - 7, cz + 7, -0.4, 6.6, "w", sand, "Sandstone", twice=False)
    m.ramp("Temple_Ramp_2", cx - 7, cx + 7, cz + 23, cz + 32, 6.6, 13.6, "n", sand, "Sandstone", twice=False)
    m.ramp("Temple_Ramp_3", cx - 23, cx - 14, cz - 5, cz + 5, 13.6, 20.6, "e", sand, "Sandstone", twice=False)
    for k, (dx, dz) in enumerate(((-10, -10), (10, -10), (-10, 10), (10, 10)), 1):
        m.part("Temple_Column_%d" % k, (cx + dx, 26.6, cz + dz), (12, 2.4, 2.4), sand, "Sandstone", ori=spin(0, math.pi / 2), Shape="Cylinder")
    m.one("Temple_Roof", cx - 13, cx + 13, 32.6, 35, cz - 13, cz + 13, sand, "Sandstone")
    m.part("Temple_Eye", (cx, 40, cz), (6, 6, 6), sun, "Neon", Shape="Ball", children=[light(4, 60, sun)], **DECOR)
    for k in range(5):
        for j, z in enumerate((158, 182), 1):
            x = -306 - k * 7
            m.part("Way_Column_%d%d" % (k, j), (x, 6 if (k + j) % 4 else 3, z), (13 if (k + j) % 4 else 7, 2.6, 2.6), sand, "Sandstone", ori=spin(0, math.pi / 2), Shape="Cylinder")
    for k, (x, z) in enumerate(((-346, 164), (-346, 188), (-318, 116), (-318, 236)), 1):
        m.part("Brazier_%d" % k, (x, 1.6, z), (4, 2.6, 2.6), DARK, "Metal", ori=spin(0, math.pi / 2), Shape="Cylinder")
        m.part("Brazier_Fire_%d" % k, (x, 4.4, z), (1.6, 2, 1.6), sun, "Neon", ori=spin(k * 0.8, 0.3), children=[light(2, 28, sun)], **DECOR)
    for k, (x, z, y) in enumerate(((-312, 138, -0.4), (-312, 206, -0.4), (-342, 120, -0.4), (-344, 232, -0.4), (-386, 116, -0.4), (-384, 238, -0.4), (-432, 128, -0.4), (-432, 224, -0.4),
                                   (-412, 150, 6.6), (-360, 202, 6.6), (-368, 158, 13.6), (-386, 170, 20.6)), 1):
        outcrop(m, "Ancient%d" % k, x, z, "ancient", 1.05 if y < 13 else 0.9, 7, 8, y=y)
    relic(m, 11, -378, 20.6, 184)
    post(m, "temple", "TEMPLE OUTPOST", 2.5e9, -306, 216, (-1, 0), sun)
    zone(m, "temple", "BURIED TEMPLE", -440, -OUT_, -2, 60, 100, 252, 0.8, sun, 4)


def storm(m):
    """Over the ridge: the peak the thunder comes from."""
    sun, slate = rgb(255, 246, 130), rgb(62, 66, 82)
    for k, (x0, z0, z1, y) in enumerate(((336, 100, 252, 10), (366, 118, 252, 20), (398, 140, 226, 30)), 1):
        m.one("Peak_Tier_%d" % k, x0, 440, y - 11 if k == 1 else y - 10, y, z0, z1, slate, "Slate")
        m.one("Peak_Snow_%d" % k, x0 + 0.4, 440, y, y + 0.3, z0 + 0.4, z1 - 0.4, rgb(170, 180, 198), "Snow")
    m.ramp("Peak_Ramp_1", 310, 336, 196, 210, -0.4, 10.3, "e", slate, "Slate", twice=False)
    m.ramp("Peak_Ramp_2", 344, 366, 126, 138, 10.3, 20.3, "e", slate, "Slate", twice=False)
    m.ramp("Peak_Ramp_3", 376, 398, 204, 216, 20.3, 30.3, "e", slate, "Slate", twice=False)
    for k, (x, z, y, h) in enumerate(((330, 120, -0.4, 34), (350, 236, 10.3, 38), (384, 128, 20.3, 36), (430, 150, 30.3, 44), (428, 216, 30.3, 40)), 1):
        m.part("Rod_%d" % k, (x, y + h / 2, z), (1.4, h, 1.4), DARK, "Metal")
        for j in range(3):
            m.part("Rod_%d_Ring_%d" % (k, j), (x, y + h * (0.5 + j * 0.18), z), (0.5, 5 - j, 5 - j), GOLD, "Metal", ori=spin(0, math.pi / 2), Shape="Cylinder", CanCollide=False)
        m.part("Rod_%d_Tip" % k, (x, y + h + 1, z), (2.4, 2.4, 2.4), sun, "Neon", Shape="Ball", children=[light(3, 44, sun)], **DECOR)
    for k, (x, y, z, h, a) in enumerate(((410, 78, 182, 60, 0.3), (380, 74, 150, 50, -0.4), (424, 84, 206, 56, 0.6)), 1):
        for j in range(3):
            m.part("Bolt_%d_%d" % (k, j), (x + (j % 2) * 5, y - h / 3 * (j - 1), z), (0.9, h / 3 + 3, 0.9), sun, "Neon", ori=spin(a, 0.34 * (-1) ** j), Transparency=0.25, **DECOR)
    for k, (x, z, y) in enumerate(((312, 130, -0.4), (318, 234, -0.4), (322, 154, -0.4), (346, 112, 10.3), (350, 170, 10.3), (346, 216, 10.3), (378, 150, 20.3), (382, 238, 20.3), (422, 128, 20.3), (412, 158, 30.3), (412, 186, 30.3), (430, 184, 30.3)), 1):
        outcrop(m, "Storm%d" % k, x, z, "storm", 1.05, 7, 8, y=y)
    relic(m, 12, 436, 30.3, 222)
    post(m, "storm", "PEAK OUTPOST", 2.5e10, 310, 184, (0, -1), sun)
    zone(m, "storm", "STORM PEAK", OUT_, 440, -2, 120, 100, 252, 1.3, sun, 5)


def zero(m):
    """Out of the back of the hottest place there is, the coldest."""
    white, pale = rgb(244, 250, 255), rgb(206, 226, 244)
    m.one("Zero_Floor", END + 8, 440, -0.4, -0.2, -WIDE, WIDE, white, "Ice")
    r = random.Random("zero")
    spots = [(280, 28), (286, -36), (304, 6), (322, -24), (326, 34), (346, -40), (352, 8), (376, -26), (380, 32), (404, -4)]
    for k, (x, z) in enumerate(spots, 1):
        outcrop(m, "Zero%d" % k, x, z, "zero", 1.15, 7, 8, y=-0.2)
    n = 0
    while n < 16:
        x, z, h = r.uniform(270, 420), r.uniform(-43, 43), r.uniform(8, 26)
        if all(math.hypot(x - a, z - b) > 8 for a, b in spots) and math.hypot(x - 264, z + 24) > 18 and math.hypot(x - 272, z + 40) > 13:
            n += 1
            spots.append((x, z))
            m.part("Zero_Slab_%d" % n, (x, h / 2 - 1, z), (2.6, h, 4.4), pale if n % 3 else white, "Glass" if n % 3 else "Neon", ori=spin(r.uniform(0, 3), r.uniform(-0.1, 0.1)), Transparency=0.15 if n % 3 else 0.3)
    # What it all goes round.
    m.part("Zero_Core", (428, 14, 0), (14, 14, 14), white, "Neon", Shape="Ball", children=[light(5, 60, white)], CanCollide=False, CastShadow=False)
    for k, (w, a, b) in enumerate(((26, 0.3, 0.5), (32, 1.2, 1.1), (38, 2.1, 0.8)), 1):
        m.part("Zero_Ring_%d" % k, (428, 14, 0), (0.6, w, w), pale, "ForceField", ori=spin(a, b), Shape="Cylinder", **DECOR)
    post(m, "zero", "THE LAST OUTPOST", 1e12, 268, -40, (1, 0), white, y=-0.2)
    zone(m, "zero", "ABSOLUTE ZERO", END + 8, 440, -2, 60, -WIDE, WIDE, 0.5, white, 7)


def star(m, k, x, z):
    """Where cosmic ice comes down: a ring of stones, and nothing in it but in a blizzard."""
    m.part("Star_Bed_%d" % k, (x, -0.3, z), (0.3, 13, 13), rgb(38, 30, 60), "Slate", ori=spin(0, math.pi / 2), Shape="Cylinder", CanCollide=False)
    m.part("Star_Ring_%d" % k, (x, -0.26, z), (0.3, 9, 9), VIOLET, "Neon", ori=spin(0, math.pi / 2), Shape="Cylinder", Transparency=0.5, children=[light(1.2, 16, VIOLET)], **DECOR)
    for j in range(6):
        t = j * math.pi / 3 + 0.3
        m.part("Star_Stone_%d%d" % (k, j), (x + math.cos(t) * 7.4, 0.9, z + math.sin(t) * 7.4), (1.2, 3.4 if j % 2 else 2.4, 0.9), rgb(74, 66, 104), "Slate", ori=spin(-t, 0.1))
    outcrop(m, "Star%d" % k, x, z, "mythic", 1.0, 5, 12)


def country(m):
    """The ground, and the mountains between one place and the next."""
    m.one("Snowfield", -END - 8, X, -3, -0.4, -Z, Z, SNOW, "Snow")
    m.one("Snowfield_NW", -X, -END - 8, -3, -0.4, -Z, -WIDE, SNOW, "Snow")
    m.one("Snowfield_SW", -X, -END - 8, -3, -0.4, WIDE, Z, SNOW, "Snow")
    m.one("Trail", -FIELD, FIELD, -0.4, -0.3, -6, 6, GROUND, "Cobblestone")
    for k, sx in enumerate((-1, 1)):
        a, b = sorted((sx * 122, sx * 132))
        m.one("Trail_%s" % "WE"[k], a, b, -0.4, -0.3, -125, 125, GROUND, "Cobblestone", CanCollide=False)
        for j, z in enumerate((-120, 120)):
            c, d = sorted((sx * 132, sx * 160))
            m.one("Trail_%s%s" % ("WE"[k], "NS"[j]), c, d, -0.4, -0.29, z - 5, z + 5, GROUND, "Cobblestone", CanCollide=False)
    wide = END + 8
    # Beside the cave and the crater, on either side.
    mount(m, "W_N", -wide - 44, -FIELD, -60, -WIDE, "glacier")
    mount(m, "W_S", -wide - 44, -FIELD, WIDE, 60, "glacier")
    mount(m, "E_N", FIELD, wide + 44, -60, -WIDE, "basalt")
    mount(m, "E_S", FIELD, wide + 44, WIDE, 60, "basalt")
    # Beside the abyss (down to its floor) and absolute zero.
    mount(m, "FarW_N", -X, -OUT_, -100, -WIDE, "glacier", y0=-24)
    mount(m, "FarW_S", -X, -OUT_, WIDE, 100, "sand", y0=-24)
    mount(m, "FarE_N", OUT_, X, -100, -WIDE, "storm")
    mount(m, "FarE_S", OUT_, X, WIDE, 100, "storm")
    mount(m, "EndW", -X, -440, -WIDE, WIDE, "glacier", y0=-24, peaks=2)
    mount(m, "EndE", 440, X, -WIDE, WIDE, "glacier", peaks=2)
    # In from the field's corners, and on from there through the gates.
    for name, axis_x, sz, kind in (("Lake", -153, -1, "glacier"), ("Forest", -153, 1, "earth"), ("Mine", 153, -1, "earth"), ("Ridge", 153, 1, "storm")):
        a0, a1 = sorted((sz * 60, sz * 252))
        rim(m, name, "z", axis_x, a0, a1, (sz * 120, 34, 22), kind, thick=6)
    for name, axis_x, sz, kind in (("Harbour", -295, -1, "glacier"), ("Temple", -295, 1, "sand"), ("Crash", 295, -1, "earth"), ("Storm", 295, 1, "storm")):
        a0, a1 = sorted((sz * 60, sz * 252))
        rim(m, name, "z", axis_x, a0, a1, (sz * 170, 16, 14), kind)
    # Round the outside.
    for k, (x0, x1) in enumerate(((-X, -OUT_), (-OUT_, -FIELD), (FIELD, OUT_), (OUT_, X)), 1):
        for j, sz in enumerate((-1, 1), 1):
            a, b = sorted((sz * 252, sz * Z))
            mount(m, "Edge_%d%d" % (k, j), x0, x1, a, b, ("glacier", "glacier", "earth", "storm")[k - 1] if j == 1 else ("sand", "earth", "storm", "storm")[k - 1])
    for k, sx in enumerate((-1, 1)):
        for j, sz in enumerate((-1, 1), 1):
            a, b = sorted((sx * 440, sx * X))
            c, d = sorted((sz * 100, sz * 252))
            mount(m, "Side_%s%d" % ("WE"[k], j), a, b, c, d, "glacier" if k == 0 else "storm", peaks=3)


def look(m, name, label, box, priority, **attrs):
    """A place with a light of its own (GlacierRegion)."""
    x0, x1, y0, y1, z0, z1 = box
    a = {"DisplayName": label, "Priority": priority, "Min": {"Vector3": [x0, y0, z0]}, "Max": {"Vector3": [x1, y1, z1]}}
    for k, v in attrs.items():
        a[k] = {"Color3": v} if isinstance(v, list) else v
    m.parts.append({"name": "Place_" + name, "className": "Configuration", "properties": {"Tags": {"Tags": ["GlacierRegion"]}}, "attributes": a})


def places(m):
    def lit(ambient, out, fog, start, end, bright, **more):
        return dict(Lighting_Ambient=rgb(*ambient), Lighting_OutdoorAmbient=rgb(*out), Lighting_FogColor=rgb(*fog), Lighting_FogStart=start, Lighting_FogEnd=end, Lighting_Brightness=bright, **more)
    look(m, "Field", "Glacier Field", (-FIELD, FIELD, -4, 60, -54, 54), 1)
    look(m, "Cave", "Deep Frost Cave", (-END, -FIELD, -4, 26, -WIDE, WIDE), 2, **lit((70, 96, 130), (90, 120, 160), (60, 100, 150), 60, 420, 1.4))
    look(m, "Crater", "Volcanic Permafrost", (FIELD, END, -4, 60, -WIDE, WIDE), 2, **lit((140, 110, 100), (160, 130, 116), (150, 96, 76), 90, 620, 2.2, World_Temperature=16))
    look(m, "Lake", "Frozen Lake", (-IN, -156, -4, 60, -252, -60), 2)
    look(m, "Forest", "Old Forest", (-IN, -156, -4, 60, 60, 252), 2, **lit((104, 110, 110), (128, 136, 134), (170, 182, 182), 60, 460, 1.9))
    look(m, "Mine", "Gold Mine", (156, IN, -4, 60, -252, -60), 2)
    look(m, "Ridge", "Aurora Ridge", (156, IN, -4, 120, 60, 252), 2, **lit((92, 124, 132), (110, 150, 158), (120, 176, 180), 80, 640, 1.8))
    look(m, "Crash", "Crash Site", (OUT_, 440, -4, 60, -252, -100), 2, **lit((104, 90, 134), (124, 108, 160), (120, 96, 160), 50, 480, 1.7))
    look(m, "Abyss", "The Abyss", (-440, -END - 8, -24, 12, -WIDE, WIDE), 2, **lit((34, 32, 52), (30, 28, 46), (14, 12, 24), 20, 210, 0.5))
    look(m, "Harbour", "Sunken Harbour", (-440, -OUT_, -4, 60, -252, -100), 2, **lit((96, 122, 124), (112, 144, 146), (140, 176, 178), 40, 420, 1.8))
    look(m, "Temple", "Buried Temple", (-440, -OUT_, -4, 60, 100, 252), 2, **lit((140, 126, 104), (166, 150, 124), (214, 196, 160), 70, 560, 2.3))
    look(m, "Storm", "Storm Peak", (OUT_, 440, -4, 120, 100, 252), 2, **lit((84, 88, 108), (96, 102, 126), (84, 92, 116), 40, 420, 1.2, World_Wind=14))
    look(m, "Zero", "Absolute Zero", (END + 8, 440, -4, 60, -WIDE, WIDE), 2, **lit((190, 204, 220), (210, 222, 236), (236, 244, 252), 20, 300, 2.8))


def iceworks():
    m = Works("TY_IceWorks")
    country(m)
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
    for build in (cave, crater, lake, forest, mine, ridge, crash, abyss, harbour, temple, storm, zero):
        build(m)
    for area, label, times, axis, at, mid, wide, high, color in (
            ("crash", "CRASH SITE", 1, "z", 295, -170, 16, 14, VIOLET), ("abyss", "THE ABYSS", 2, "z", -END - 4, 0, 14, 12, rgb(150, 120, 220)),
            ("harbour", "SUNKEN HARBOUR", 3, "z", -295, -170, 16, 14, rgb(60, 224, 208)), ("temple", "BURIED TEMPLE", 4, "z", -295, 170, 16, 14, rgb(255, 220, 150)),
            ("storm", "STORM PEAK", 5, "z", 295, 170, 16, 14, rgb(255, 246, 130)), ("zero", "ABSOLUTE ZERO", 7, "z", END + 4, -24, 14, 12, rgb(244, 250, 255))):
        gate(m, area, label, times, axis, at, mid, wide, high, color)
    for k, (x, z) in enumerate(STARS, 1):
        star(m, k, x, z)
    for k, (x, z, s) in enumerate(((-36, 32, 1.1), (36, -32, 1.1), (-36, -34, 1), (36, 34, 1), (-112, 34, 1.1), (-111, -34, 1.05), (112, 34, 1), (111, -33, 1.1),
                                   (-140, 44, 1.2), (-140, -42, 1.1), (140, 44, 1), (140, -44, 1.2)), 1):
        pine(m, k, x, z, s, -0.4)
    r = random.Random("strips")
    for k in range(20):                            # (up both sides of the plots, beside the trail)
        sx, sz = (-1, 1)[k % 2], (-1, 1)[k // 2 % 2]
        z = 66 + (k // 4) * 40 + r.uniform(-8, 8)
        if 104 < z < 136:
            z += 34
        pine(m, "_S%d" % k, sx * (112 if k % 8 < 4 else 142) + r.uniform(-3, 3), sz * min(z, 246), r.uniform(1, 1.7), -0.4)
    relic(m, 1, -127, -0.4, -244)
    # A snowman, for whoever goes and looks behind the other corners.
    for k, (sx, sz) in enumerate(((-1, 1), (1, -1), (1, 1)), 1):
        for j, (y, w) in enumerate(((1.6, 4.4), (4.6, 3.2), (6.8, 2.2)), 1):
            m.part("Snowman_%d_%d" % (k, j), (sx * 127, y - 0.4, sz * 244), (w, w, w), SNOW, "Snow", Shape="Ball")
        m.part("Snowman_%d_Hat" % k, (sx * 127, 8.2, sz * 244), (1.6, 1.8, 1.8), DARK, "Fabric", ori=spin(0, math.pi / 2), Shape="Cylinder")
        m.part("Snowman_%d_Nose" % k, (sx * 127, 6.4, sz * 242.6), (0.4, 0.4, 1.4), EMBER, "SmoothPlastic", CanCollide=False)
    signpost(m, "Sign_Cave", -140, 13, (1, 0), "DEEP FROST CAVE", CYAN)
    signpost(m, "Sign_Crater", 140, -13, (1, 0), "VOLCANIC PERMAFROST", rgb(255, 150, 80))
    for name, x, z, text, color in (("Lake", -117, -60, "FROZEN LAKE", rgb(130, 180, 255)), ("Forest", -117, 60, "OLD FOREST", rgb(255, 184, 76)),
                                    ("Mine", 117, -60, "GOLD MINE", GOLD), ("Ridge", 117, 60, "AURORA RIDGE", rgb(110, 255, 190))):
        signpost(m, "Sign_" + name, x, z, (0, 1), text, color)
    for k, (x, z, dx) in enumerate(((-30, 2, 1), (30, -2, -1), (-90, -2, 1), (90, 2, -1)), 1):
        m.part("SpawnAny_%d" % k, (x, 0, z), (4, 0.4, 4), CYAN, "SmoothPlastic", tags=["spawn_any"], ori=yaw_to(-dx, 0), **INVISIBLE)
    m.bounds(X, Z, 30, rgb(150, 196, 226), "Glacier")
    m.region("IceWorks", "Ice Works", {
        "World_Temperature": 6, "World_Wind": 4, "World_WindDirection": 40, "Lighting_ClockTime": 10.4, "Lighting_Brightness": 2.4,
        "Lighting_Ambient": {"Color3": rgb(112, 124, 140)}, "Lighting_OutdoorAmbient": {"Color3": rgb(150, 162, 178)},
        "Lighting_ExposureCompensation": 0, "Lighting_FogColor": {"Color3": rgb(206, 224, 240)}, "Lighting_FogStart": 160, "Lighting_FogEnd": 1100,
    })
    places(m)
    m.write({"DisplayName": "Ice Works"})


if __name__ == "__main__":
    iceworks()
