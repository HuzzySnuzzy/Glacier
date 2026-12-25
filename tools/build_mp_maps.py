#!/usr/bin/env python3
"""Builds the Multiplayer pack's maps from this one script:

    python3 tools/build_mp_maps.py && python3 tools/check_mp_maps.py

writes src/ServerStorage/Packs/Multiplayer/Maps/MP_*.model.json. Change the
layouts here and run it again rather than editing the JSON by hand.

Both are the same all the way round: whatever is at (x, z) is at (-x, -z) as
well, turned to match (`both`), so neither side has the better half. CT comes
in from the west (-X), T from the east; three lanes run between them, north
up (-Z). Everything the modes need is on them: sides' spawns, free-for-all
spawns, five hardpoints, three flags, two bomb sites (on CT's half: they
defend).

MP_ICEBREAKER   a frozen dock with a ship aground across the middle of it.
                Through her hold, or up a gangway and over her deck; round
                her by a shed and a stack of containers, one of each on
                either lane. Far below freezing, and snowing.
MP_FOUNDRY      a steelworks. A furnace hall in the middle with a catwalk
                along each side, offices over two floors on one flank and a
                rail yard with a loading dock on the other. The hall is hot.

Every piece is a plain box or a ramp's wedge, to swap for your own models. Each
has a sheet to bounce off on either half (`lean`): keep its angle if you do.
"""
import json
import math
import os

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
OUT = os.path.join(ROOT, "src", "ServerStorage", "Packs", "Multiplayer", "Maps")
IDENT = [[1, 0, 0], [0, 1, 0], [0, 0, 1]]


def rgb(r, g, b):
    return [round(r / 255, 4), round(g / 255, 4), round(b / 255, 4)]


def num(v):
    v = round(float(v), 3)
    return int(v) if v == int(v) else v


def yaw_to(dx, dz):
    """Orientation whose local Z runs along (dx, dz) on the ground."""
    n = math.hypot(dx, dz)
    dx, dz = dx / n, dz / n
    return [[round(dz, 6), 0, round(dx, 6)], [0, 1, 0], [round(-dx, 6), 0, round(dz, 6)]]


def light(brightness, rng, color, cls="PointLight", **props):
    p = {"Brightness": brightness, "Range": rng, "Color": color, "Shadows": cls == "SpotLight"}
    p.update(props)
    return {"name": "Light", "className": cls, "properties": p}


INVISIBLE = {"Transparency": 1, "CastShadow": False, "CanCollide": False, "CanTouch": False}
DECOR = {"CanCollide": False, "CanQuery": False, "CanTouch": False, "CastShadow": False}


class Map:
    def __init__(self, name):
        self.name, self.parts = name, []

    def part(self, name, pos, size, color, material, tags=None, attrs=None, children=None, ori=None, cls="Part", **props):
        p = {
            "Anchored": True, "Size": [num(v) for v in size],
            "CFrame": {"CFrame": {"position": [num(v) for v in pos], "orientation": ori or IDENT}},
            "Color": color, "Material": material, "TopSurface": "Smooth", "BottomSurface": "Smooth",
        }
        p.update(props)
        if tags:
            p["Tags"] = {"Tags": list(tags)}
        node = {"name": name, "className": cls, "properties": p}
        if attrs:
            node["attributes"] = attrs
        if children:
            node["children"] = children
        self.parts.append(node)
        return node

    def both(self, name, pos, size, color, material, ori=None, **kw):
        """A piece and its double on the other half, turned half round."""
        self.part(name + "_W", pos, size, color, material, ori=ori, **kw)
        o = ori or IDENT
        turned = [[-v + 0.0 for v in o[0]], o[1], [-v + 0.0 for v in o[2]]] if ori else None
        self.part(name + "_E", (-pos[0], pos[1], -pos[2]), size, color, material, ori=turned, **kw)

    def box(self, name, x0, x1, y0, y1, z0, z1, color, material, twice=True, **kw):
        put = self.both if twice else self.part
        put(name, ((x0 + x1) / 2, (y0 + y1) / 2, (z0 + z1) / 2), (x1 - x0, y1 - y0, z1 - z0), color, material, **kw)

    def ramp(self, name, x0, x1, z0, z1, y0, y1, up, color, material, twice=True):
        """A slope over that floor from y0 up to y1, climbing towards `up`:
        "n", "s", "e" or "w". A wedge tagged `slope`: the engine lays a flush
        brush on its face (ClipBrush) and the wedge itself stops nobody, so
        boxes hidden inside keep its sides solid."""
        dx, dz = {"n": (0, -1), "s": (0, 1), "e": (1, 0), "w": (-1, 0)}[up]
        wide, long = (x1 - x0, z1 - z0) if dx == 0 else (z1 - z0, x1 - x0)
        put = self.both if twice else self.part
        put(name, ((x0 + x1) / 2, (y0 + y1) / 2, (z0 + z1) / 2), (wide, y1 - y0, long), color, material, ori=yaw_to(dx, dz), cls="WedgePart", tags=["slope"])
        rise = y1 - y0
        steps = max(int(math.ceil(rise / 1.5)), 2)
        for k in range(1, steps):
            h, off = rise * k / steps - 0.1, long * ((k + 0.5) / steps - 0.5)
            put("%s_Fill%d" % (name, k), ((x0 + x1) / 2 + dx * off, y0 + h / 2, (z0 + z1) / 2 + dz * off),
                (long / steps, h, wide - 0.2) if dx else (wide - 0.2, h, long / steps), color, material, CastShadow=False)

    def lean(self, name, x, z, climbs, wide, long, deg, color, material, thick=0.6, posts=None):
        """SOMETHING TO BOUNCE OFF (mv_bounce; README, Movement tricks): a
        sheet stood on its edge at (x, z) and leant back `deg` up, climbing
        towards `climbs` (x, z). Come down on it fast at a strafe angle and it
        throws you on that way. Too steep to walk up; bots go round it.
        `posts`: the colour of the two props behind it."""
        assert 45 <= deg <= 65, "a bounce wants 41 to 70 degrees"
        n = math.hypot(*climbs)
        dx, dz = climbs[0] / n, climbs[1] / n
        c, s = math.cos(math.radians(deg)), math.sin(math.radians(deg))
        up, back = (-dx * s, c, -dz * s), (-dx * c, -s, -dz * c)
        right = (up[1] * back[2] - up[2] * back[1], up[2] * back[0] - up[0] * back[2], up[0] * back[1] - up[1] * back[0])
        ori = [[round(v, 6) + 0.0 for v in row] for row in zip(right, up, back)]
        at = [(x, 0, z)[i] - back[i] * long / 2 - up[i] * thick / 2 for i in range(3)]
        self.both(name, at, (wide, thick, long), color, material, ori=ori)
        flat = yaw_to(-dx, -dz)
        far = c * long + s * thick
        if posts:
            for k, side in enumerate((-1, 1), 1):
                h, off = s * long * 0.62, c * long * 0.62 + s * thick + 0.3
                self.both("%s_Post%d" % (name, k), (x + dx * off + side * dz * (wide / 2 - 0.8), h / 2, z + dz * off - side * dx * (wide / 2 - 0.8)),
                          (0.5, h, 0.5), posts, "Metal", ori=flat)
        self.both("NPCClip_" + name, (x + dx * far / 2, 3, z + dz * far / 2), (wide + 1, 6, far + 1.4), rgb(255, 120, 60), "SmoothPlastic",
                  tags=["NPCClip"], ori=flat, **INVISIBLE)

    def wall(self, name, axis, at, a0, a1, y0, y1, gaps, color, material, thick=1.0, twice=True):
        """A wall along x (at z = at) or along z (at x = at), from a0 to a1,
        with gaps (centre, width, bottom, top) in it."""
        n = [0]

        def seg(lo, hi, b, t):
            if hi - lo < 0.01 or t - b < 0.01:
                return
            n[0] += 1
            kw = dict(color=color, material=material, twice=twice)
            if axis == "x":
                self.box("%s_%d" % (name, n[0]), lo, hi, b, t, at - thick / 2, at + thick / 2, **kw)
            else:
                self.box("%s_%d" % (name, n[0]), at - thick / 2, at + thick / 2, b, t, lo, hi, **kw)

        edge = a0
        for c, w, b, t in sorted(gaps):
            seg(edge, c - w / 2, y0, y1)
            seg(c - w / 2, c + w / 2, y0, b)
            seg(c - w / 2, c + w / 2, t, y1)
            edge = c + w / 2
        seg(edge, a1, y0, y1)

    # ---- what the modes read ------------------------------------------------

    def spawns(self, west, free, anyone):
        """west: (x, z) of CT's; T's are across the map. free: FFA's, both
        halves; anyone: spawn_any, both halves. (x, z, dx, dz: the way out.)"""
        def spot(name, tag, x, z, dx, dz):
            self.part(name, (x, 0.15, z), (3, 0.3, 3), rgb(120, 200, 255), "SmoothPlastic", tags=[tag], ori=yaw_to(-dx, -dz), **INVISIBLE)
        for i, (x, z) in enumerate(west, 1):
            spot("Spawn_CT%d" % i, "spawn_CT", x, z, 1, 0)
            spot("Spawn_T%d" % i, "spawn_T", -x, -z, -1, 0)
        for tag, name, list_ in (("spawn_FFA", "Spawn_FFA", free), ("spawn_any", "Spawn_Any", anyone)):
            for i, (x, z, dx, dz) in enumerate(list_, 1):
                spot("%s%d_W" % (name, i), tag, x, z, dx, dz)
                spot("%s%d_E" % (name, i), tag, -x, -z, -dx, -dz)

    def zone(self, name, tag, x, z, wide, long, attrs, y=0):
        self.part(name, (x, y + 4, z), (wide, 8, long), rgb(255, 220, 90), "ForceField", tags=[tag], attrs=attrs, CanQuery=False, **INVISIBLE)

    def site(self, letter, x, z, y=0):
        """What there is to blow up: a generator, its letter painted on it."""
        sign = {
            "name": "Letter", "className": "SurfaceGui", "properties": {"Face": "Top", "SizingMode": "PixelsPerStud", "PixelsPerStud": 40, "LightInfluence": 1},
            "children": [{"name": "Text", "className": "TextLabel", "properties": {
                "Size": {"UDim2": [[1, 0], [1, 0]]}, "BackgroundTransparency": 1, "Text": letter, "TextScaled": True, "Font": "GothamBold", "TextColor3": [1, 1, 1]}}],
        }
        self.part("BombSite_" + letter, (x, y + 2, z), (5, 4, 4), rgb(196, 142, 40), "Metal", tags=["mp_bombsite"], attrs={"Site": letter}, children=[sign])
        self.part("BombSite_%s_Tank" % letter, (x + 1.2, y + 4.5, z), (1.8, 1, 3), rgb(60, 62, 66), "Metal")

    def lamp(self, name, x, y, z, color, brightness=1.4, rng=40, twice=True):
        put = self.both if twice else self.part
        put(name, (x, y, z), (3, 0.4, 1.2), color, "Neon", children=[light(brightness, rng, color)], **DECOR)

    def bounds(self, x, z, high, color, material):
        """Walls round it, and a clip on up from them: nobody gets over."""
        for name, pos, size in (("North", (0, high / 2, -z - 1), (2 * x + 4, high, 2)), ("South", (0, high / 2, z + 1), (2 * x + 4, high, 2)),
                                ("West", (-x - 1, high / 2, 0), (2, high, 2 * z)), ("East", (x + 1, high / 2, 0), (2, high, 2 * z))):
            self.part("Bound_" + name, pos, size, color, material)
            self.part("Clip_" + name, (pos[0], high + 30, pos[2]), (size[0], 60, size[2]), rgb(130, 150, 255), "SmoothPlastic",
                      tags=["PlayerOnlyClip"], Transparency=1, CastShadow=False)
        self.part("DeathBarrier_Under", (0, -40, 0), (1024, 8, 1024), [1, 0.2, 0.2], "SmoothPlastic", tags=["DeathBarrier"],
                  attrs={"BarrierFor": "all", "BarrierCause": "fell out of the world"}, CanQuery=False, **INVISIBLE)

    def region(self, name, label, look, node=None):
        attrs = {"DisplayName": label, "Priority": 0, "IsDefault": True, "Ambience_Loop": "", "Ambience_OneShots": ""}
        attrs.update(look)
        self.parts.append({"name": name, "className": "Configuration", "properties": {"Tags": {"Tags": ["GlacierRegion"]}}, "attributes": attrs})

    def areas(self, list_):
        """Where you are, by name (under the minimap): regions with a name and
        nothing else. (name, x0, x1, y0, y1, z0, z1, priority); a name starting
        West is across the map too, as East, turned as everything is."""
        for i, (label, x0, x1, y0, y1, z0, z1, priority) in enumerate(list_, 1):
            sides = [(label, x0, x1, z0, z1)]
            if label.startswith("West "):
                sides.append(("East " + label[5:], -x1, -x0, -z1, -z0))
            for k, (called, a0, a1, b0, b1) in enumerate(sides):
                self.parts.append({
                    "name": "Area%d%s" % (i, "_2" if k else ""), "className": "Configuration", "properties": {"Tags": {"Tags": ["GlacierRegion"]}},
                    "attributes": {"DisplayName": called, "Priority": priority, "Min": {"Vector3": [a0, y0, b0]}, "Max": {"Vector3": [a1, y1, b1]}},
                })

    def write(self, attrs):
        names = [p["name"] for p in self.parts]
        twice = sorted({n for n in names if names.count(n) > 1})
        assert not twice, "duplicate part names: %s" % twice
        path = os.path.join(OUT, self.name + ".model.json")
        os.makedirs(OUT, exist_ok=True)
        with open(path, "w") as f:
            f.write(json.dumps({"className": "Folder", "attributes": attrs, "children": self.parts}, indent=1))
            f.write("\n")
        print("wrote %s: %d parts" % (os.path.relpath(path, ROOT), len(self.parts)))


def crates(m, name, list_, color, material="WoodPlanks"):
    for i, (x, z, w, h, d) in enumerate(list_, 1):
        m.both("%s%d" % (name, i), (x, h / 2, z), (w, h, d), color, material)


# ==========================================================================
# MP_ICEBREAKER
# ==========================================================================
def icebreaker():
    m = Map("MP_Icebreaker")
    ICE, SNOW, CONC = rgb(176, 204, 220), rgb(226, 234, 240), rgb(120, 126, 132)
    HULL, DECK, RUST = rgb(116, 34, 30), rgb(92, 78, 62), rgb(132, 74, 50)
    SHED, ROOF, WOOD = rgb(74, 92, 104), rgb(58, 66, 74), rgb(124, 92, 58)
    BLUE, ORANGE, GREEN = rgb(38, 82, 120), rgb(176, 88, 34), rgb(56, 92, 72)
    LAMP = rgb(255, 214, 150)
    X, Z = 110, 74

    m.part("Ground", (0, -2, 0), (2 * X, 4, 2 * Z), ICE, "Snow")
    m.box("Quay", -X, -76, 0, 0.4, -Z, Z, CONC, "Concrete")
    m.bounds(X, Z, 20, rgb(148, 178, 198), "Glacier")
    # The ice beyond, over the walls: crags, their backs sloping away.
    far = {"CanCollide": False, "CanTouch": False, "CanQuery": False}
    for i, (x, z, w, h, d, turn) in enumerate([(-86, -104, 46, 34, 30, 0.2), (-46, -110, 54, 58, 44, -0.15), (6, -106, 48, 40, 34, 0.1), (46, -118, 60, 76, 50, -0.25),
                                               (92, -106, 50, 46, 34, 0.3), (-152, -40, 40, 52, 60, 1.4), (-158, 22, 44, 70, 66, 1.75)], 1):
        # (None of it inside the walls.)
        c, sn = abs(math.cos(turn)), abs(math.sin(turn))
        assert abs(x) - (w * c + d * sn) / 2 > 113 or abs(z) - (w * sn + d * c) / 2 > 77, i
        away = yaw_to(math.sin(turn) if abs(turn) < 1 else 1, (1 if abs(turn) < 1 else turn - 1.57))
        m.both("Berg%d" % i, (x, h / 2 - 6, z), (w, h, d), rgb(168, 200, 220), "Glacier", ori=away, **far)
        m.both("Crag%d" % i, (x, h - 6 + h * 0.2, z), (w, h * 0.4, d), rgb(204, 222, 234), "Glacier", ori=away, cls="WedgePart", **far)

    # ---- the ends: where a side comes in, behind a wall with three ways out
    m.wall("BaseWall", "z", -76, -Z, Z, 0, 12, [(-54, 12, 0, 12), (0, 16, 0, 12), (50, 12, 0, 12)], SHED, "CorrodedMetal", 1.5)
    crates(m, "BaseCrate", [(-84, -20, 5, 4.5, 5), (-84, 26, 6, 4.5, 5), (-104, -62, 8, 6, 8), (-104, 62, 8, 6, 8)], WOOD)
    m.both("Baffle", (-64, 4.25, 0), (8, 8.5, 24), BLUE, "CorrodedMetal")

    # ---- the ship, aground across the middle
    m.wall("HullSide", "z", -14, -32, 32, 0, 13, [(-19, 10, 0, 9)], HULL, "Metal", 1.6)
    m.wall("HullEnd", "x", -32, -14, 14, 0, 13, [(6, 9, 0, 9)], HULL, "Metal", 1.6)
    m.part("Deck", (0, 13.5, 0), (29.6, 1, 65.6), DECK, "WoodPlanks")
    # The gangway up to her deck, along her side; the rail opens at the top.
    m.ramp("Gangway", -22, -15, 0, 34, 0, 14, "n", RUST, "DiamondPlate")
    m.box("Landing", -22, -14.8, 13, 14, -7, 0, RUST, "DiamondPlate")
    m.box("LandingRail", -22, -21.4, 14, 17, -7, 0, HULL, "Metal")
    m.box("LandingEnd", -22, -14.8, 14, 17, -7.6, -7, HULL, "Metal")
    m.wall("Rail", "z", -14.4, -32.8, 32.8, 14, 17, [(-3.5, 7, 14, 17)], HULL, "Metal", 0.8)
    m.box("RailEnd", -14, 14, 14, 17, -32.8, -32, HULL, "Metal")
    m.part("Funnel", (0, 21, 0), (8, 14, 10), rgb(28, 30, 34), "Metal")
    m.part("FunnelBand", (0, 24, 0), (8.3, 3, 10.3), rgb(214, 160, 40), "Metal")
    crates(m, "HoldCrate", [(-7, 12, 5, 5, 5), (-8, -7, 4, 3.5, 7), (9, 26, 6, 6, 5)], WOOD)
    m.both("DeckCrate", (-6, 16, 20), (6, 4, 5), GREEN, "Metal")
    m.both("DeckHatch", (7, 15, 14), (8, 2, 8), RUST, "Metal")
    m.lamp("HoldLamp", 0, 12.6, -18, LAMP, 1.6, 36)

    # ---- the yard either side of her
    m.both("Truck", (-46, 4.5, -20), (16, 9, 8), GREEN, "Metal")
    m.both("TruckCab", (-35.5, 3.5, -20), (5, 7, 7.6), GREEN, "Metal")
    crates(m, "YardBlock", [(-44, 22, 9, 3.6, 1.8), (-33, 9, 1.8, 3.6, 9), (-30, -6, 8, 3.6, 1.8), (-52, 8, 5, 5, 5), (-68, 24, 6, 5, 6), (-68, -24, 6, 5, 6)], CONC, "Concrete")

    # ---- one lane's shed (the other's is across the map)
    x0, x1, z0, z1 = -62, -18, -66, -34
    m.wall("ShedWest", "z", x0, z0, z1, 0, 12, [(-56, 8, 0, 9)], SHED, "CorrodedMetal")
    m.wall("ShedEast", "z", x1, z0, z1, 0, 12, [(-46, 9, 0, 9)], SHED, "CorrodedMetal")
    m.wall("ShedNorth", "x", z0, x0, x1, 0, 12, [(-40, 6, 3.5, 8)], SHED, "CorrodedMetal")
    m.wall("ShedSouth", "x", z1, x0, x1, 0, 12, [(-52, 8, 0, 9), (-28, 8, 3.2, 8)], SHED, "CorrodedMetal")
    m.box("ShedRoof", x0 - 1, x1 + 1, 12, 13, z0 - 1, z1 + 1, ROOF, "Metal")
    crates(m, "ShedCrate", [(-55, -44, 5, 5, 6), (-30, -61, 8, 5, 5), (-24, -38, 5, 4, 4), (-46, -62, 4, 7, 4)], WOOD)
    m.both("ShedShelf", (-42, 3.5, -50), (2, 7, 9), ROOF, "Metal")
    m.lamp("ShedLamp", -40, 11.6, -50, LAMP, 1.5, 38)

    # ---- and its containers
    for i, (x, z, w, d, y, c) in enumerate([(-58, 42, 20, 8, 0, ORANGE), (-34, 62, 20, 8, 0, BLUE), (-34, 62, 20, 8, 8.5, GREEN), (-62, 64, 8, 16, 0, GREEN), (-22, 44, 8, 14, 0, RUST)], 1):
        m.both("Container%d" % i, (x, y + 4.25, z), (w, 8.5, d), c, "CorrodedMetal")
    # One you go through.
    m.box("OpenBoxNear", -48, -30, 0, 8.5, 47, 47.5, ORANGE, "CorrodedMetal")
    m.box("OpenBoxFar", -48, -30, 0, 8.5, 54, 54.5, ORANGE, "CorrodedMetal")
    m.box("OpenBoxTop", -48, -30, 8, 8.5, 47.5, 54, ORANGE, "CorrodedMetal")

    # ---- off her bow and her stern
    crates(m, "BowCrate", [(-8, -62, 7, 5, 5), (10, -46, 5, 4, 5), (4, -70, 9, 4, 4), (-9, -42, 5, 3.6, 5)], WOOD)
    # A slab of ice off the bow: run off the shed's roof onto it, and it throws
    # you over the lane to the tops of the containers.
    m.lean("IceSlab", -2, -50, (1, 0), 9, 6, 53, ICE, "Glacier", thick=1.4)
    m.lamp("BowLamp", 0, 19, -73, LAMP, 1.6, 50)
    m.lamp("BaseLamp", -109, 16, 0, LAMP, 1.6, 50)

    m.spawns(
        west=[(-101, -44), (-95, -34), (-101, -22), (-95, -10), (-101, 0), (-95, 12), (-101, 24), (-95, 36), (-101, 46)],
        free=[(-101, -10, 1, 0), (-70, -66, 0, 1), (-71, 34, 0, 1), (-56, -39, 1, 0), (-22, -58, 0, 1), (-14, 55, 1, 0), (-10, -19, 1, 0), (-52, 68, 1, 0)],
        anyone=[(-70, -56, 0, 1), (-70, 60, 0, -1), (-54, 30, 1, 0), (-58, -57, 1, 0)])
    m.zone("Hardpoint1", "mp_hardpoint", 0, 0, 24, 26, {"Order": 1})
    m.zone("Hardpoint2", "mp_hardpoint", -36, -50, 28, 24, {"Order": 2})
    m.zone("Hardpoint3", "mp_hardpoint", 36, 50, 28, 24, {"Order": 3})
    m.zone("Hardpoint4", "mp_hardpoint", 0, -54, 26, 26, {"Order": 4})
    m.zone("Hardpoint5", "mp_hardpoint", 0, 54, 26, 26, {"Order": 5})
    m.zone("Flag_A", "mp_flag", -44, 6, 16, 16, {"Letter": "A"})
    m.zone("Flag_B", "mp_flag", 0, 0, 18, 18, {"Letter": "B"})
    m.zone("Flag_C", "mp_flag", 44, -6, 16, 16, {"Letter": "C"})
    m.site("A", -32, -46)
    m.site("B", -55, 54)

    m.region("Icebreaker", "Icebreaker", {
        "World_Temperature": -18, "World_Wind": 9, "World_WindDirection": 70, "Lighting_ClockTime": 16.6, "Lighting_Brightness": 1.6,
        "Lighting_Ambient": {"Color3": rgb(96, 108, 124)}, "Lighting_OutdoorAmbient": {"Color3": rgb(128, 142, 160)},
        "Lighting_ExposureCompensation": 0, "Lighting_FogColor": {"Color3": rgb(176, 192, 208)}, "Lighting_FogStart": 60, "Lighting_FogEnd": 520,
    })
    m.areas([
        ("West Quay", -X, -76, -2, 60, -Z, Z, 1), ("West Yard", -76, -14, -2, 60, -34, 34, 1), ("West Shed", -62, -18, -2, 12.5, -66, -34, 2),
        ("West Containers", -76, -16, -2, 60, 34, Z, 1), ("The Bow", -16, 16, -2, 60, -Z, -32, 2), ("The Stern", -16, 16, -2, 60, 32, Z, 2),
        ("The Hold", -14, 14, -2, 13.5, -32, 32, 3), ("The Deck", -14.8, 14.8, 13.5, 60, -33, 33, 3),
    ])
    m.write({"DisplayName": "Icebreaker", "MapImage": "75851726846142", "MapTopDown": "116985984042395", "Weather": "rain", "TeamCT": "Northwatch", "TeamT": "Redline"})


# ==========================================================================
# MP_FOUNDRY
# ==========================================================================
def foundry():
    m = Map("MP_Foundry")
    CONC, DARK, BRICK = rgb(112, 106, 98), rgb(66, 64, 62), rgb(128, 76, 58)
    STEEL, RUST, WOOD = rgb(92, 98, 106), rgb(128, 78, 52), rgb(118, 88, 56)
    SAND, YELLOW, GREEN = rgb(116, 98, 76), rgb(206, 158, 44), rgb(70, 88, 70)
    HOT, WARM = rgb(255, 122, 30), rgb(255, 206, 140)
    X, Z = 100, 78

    m.part("Ground", (0, -2, 0), (2 * X, 4, 2 * Z), SAND, "Ground")
    m.box("BasePad", -X, -70, 0, 0.4, -Z, Z, CONC, "Concrete")
    m.bounds(X, Z, 22, BRICK, "Brick")
    for i, (x, z, w, h) in enumerate([(-40, -96, 10, 74), (-24, -98, 10, 88), (50, -94, 26, 46)], 1):
        m.both("Stack%d" % i, (x, h / 2, z), (w, h, w), RUST if i < 3 else DARK, "Brick", CanCollide=False, CanTouch=False)

    # ---- the ends
    m.wall("BaseWall", "z", -70, -Z, Z, 0, 12, [(-52, 12, 0, 12), (2, 14, 0, 12), (50, 12, 0, 12)], BRICK, "Brick", 1.5)
    crates(m, "BaseCrate", [(-77, -24, 5, 4.5, 5), (-77, 28, 6, 4.5, 5), (-94, -66, 8, 6, 8), (-94, 66, 8, 6, 8)], WOOD)
    m.both("Baffle", (-60, 4, 2), (4, 8, 22), CONC, "Concrete")

    # ---- the furnace hall
    m.wall("HallWest", "z", -34, -28, 28, 0, 20, [(15, 11, 0, 9), (-14, 10, 13, 18)], STEEL, "CorrodedMetal", 2)
    m.wall("HallNorth", "x", -28, -33, 33, 0, 20, [(-15, 9, 0, 9), (18, 9, 0, 9), (4, 16, 12.6, 18)], STEEL, "CorrodedMetal", 2)
    m.part("HallFloor", (0, 0.1, 0), (66, 0.2, 54), DARK, "Concrete")
    m.box("Beam", -34, 34, 20, 21.5, -10, -8, DARK, "Metal")
    m.part("Furnace", (0, 8, 0), (15, 16, 15), DARK, "CorrodedMetal")
    m.part("FurnaceTop", (0, 18, 0), (10, 4, 10), RUST, "CorrodedMetal")
    m.box("FurnaceMouth", -3, 3, 1.2, 5, -7.7, -7.4, HOT, "Neon", children=[light(2.6, 34, HOT)], CanCollide=False)
    m.both("FurnaceSlot", (-7.6, 9, 0), (0.3, 1.4, 8), HOT, "Neon", **DECOR)
    # The catwalk down each side, and its ramp.
    m.ramp("CatRamp", -33, -26, -20, 9, 0, 11, "n", STEEL, "DiamondPlate")
    m.box("Catwalk", -33, 33, 10, 11, -27, -20, STEEL, "DiamondPlate")
    m.wall("CatRail", "x", -20.2, -26, 33, 11, 14, [(8, 7, 11, 14)], YELLOW, "Metal", 0.4)
    crates(m, "HallCrate", [(-14, 17, 6, 5, 6), (-18, -6, 5, 4, 7), (-6, -15, 6, 3.6, 3), (-26, 22, 5, 5, 5)], RUST, "Metal")

    # ---- the yard between the hall and the end
    crates(m, "YardBlock", [(-48, -18, 9, 3.6, 1.8), (-43, 6, 1.8, 3.6, 9), (-52, 22, 6, 5, 6), (-42, -30, 5, 5, 5), (-62, -30, 6, 5, 5), (-60, 30, 7, 4, 4)], CONC, "Concrete")
    m.both("Coil", (-46, 3, 30), (9, 6, 6), STEEL, "Metal")

    # ---- the offices, over two floors
    x0, x1, z0, z1 = -60, -34, -74, -40
    m.wall("OfficeWest", "z", x0, z0, z1, 0, 20, [(-60, 6, 14, 18)], BRICK, "Brick")
    m.wall("OfficeEast", "z", x1, z0, z1, 0, 20, [(-62, 8, 0, 9), (-52, 12, 14, 18)], BRICK, "Brick")
    m.wall("OfficeNorth", "x", z0, x0, x1, 0, 20, [], BRICK, "Brick")
    m.wall("OfficeSouth", "x", z1, x0, x1, 0, 20, [(-56, 6, 0, 9), (-42, 8, 0, 9)], BRICK, "Brick")
    m.box("OfficeUpper", -53, x1, 10, 11, z0, z1, WOOD, "WoodPlanks")
    m.box("OfficeLanding", x0, -53, 10, 11, z0, -67, WOOD, "WoodPlanks")
    m.ramp("OfficeStair", x0 + 0.5, -53, -67, -43, 0, 11, "n", WOOD, "WoodPlanks")
    m.box("OfficeStairRail", -53, -52.6, 11, 14, -66, z1, WOOD, "WoodPlanks")
    m.box("OfficeRoof", x0 - 1, x1 + 1, 20, 21, z0 - 1, z1 + 1, DARK, "Metal")
    crates(m, "OfficeDesk", [(-46, -47, 7, 3.4, 3.4), (-38, -70, 3.4, 3.4, 6)], WOOD)
    m.both("OfficeDeskUp", (-42, 12.7, -66), (8, 3.4, 3.4), WOOD, "WoodPlanks")
    m.both("OfficeCabinet", (-49, 14, -72), (5, 6, 2), GREEN, "Metal")
    m.lamp("OfficeLamp", -44, 9.6, -58, WARM, 1.4, 32)
    m.lamp("OfficeLampUp", -44, 19.6, -58, WARM, 1.2, 32)

    # ---- the rail yard and its loading dock
    m.box("Dock", -68, -40, 0, 4, 66, 78, CONC, "Concrete")
    m.ramp("DockRamp", -40, -26, 66, 78, 0, 4, "w", CONC, "Concrete")
    m.ramp("DockStep", -69.2, -63, 56, 66, 0, 4, "s", CONC, "Concrete")
    crates(m, "DockCrate", [(-45, 75, 5, 8.5, 5), (-62, 75.4, 6, 8, 4)], WOOD)
    # A wagon you go through.
    m.box("WagonFloor", -56, -30, 0, 1.6, 44, 53, RUST, "WoodPlanks")
    m.wall("WagonNear", "x", 44.3, -56, -30, 1.6, 10, [(-43, 9, 1.6, 9)], RUST, "WoodPlanks", 0.6)
    m.wall("WagonFar", "x", 52.7, -56, -30, 1.6, 10, [(-43, 9, 1.6, 9)], RUST, "WoodPlanks", 0.6)
    m.box("WagonEndW", -56, -55.4, 1.6, 10, 44.6, 52.4, RUST, "WoodPlanks")
    m.box("WagonEndE", -30.6, -30, 1.6, 10, 44.6, 52.4, RUST, "WoodPlanks")
    m.box("WagonRoof", -56.4, -29.6, 10, 10.6, 43.6, 53.4, DARK, "Metal")
    for i, z in enumerate((45.5, 51.5), 1):
        m.box("Track%d" % i, -69, 30, 0, 0.3, z - 0.3, z + 0.3, STEEL, "Metal")

    # ---- the middle of each flank
    m.both("FlatWagon", (0, 1.8, -46), (24, 3.6, 8), RUST, "Metal")
    m.both("Pipes", (-6, 5, -46), (9, 3, 5), STEEL, "Metal")
    crates(m, "FlankCrate", [(-18, -58, 6, 5, 5), (14, -64, 8, 5, 5), (-20, -36, 6, 4, 4), (0, -72, 10, 4, 4)], RUST, "Metal")
    # A steel plate left leaning: out of the hall's upper window onto it, and
    # it throws you up on the wagon's roof.
    m.lean("Plate", 17.5, -37, (34, -11), 8, 6, 55, STEEL, "DiamondPlate", posts=DARK)
    m.lamp("FlankLamp", 0, 20, -77, WARM, 1.6, 54)
    m.lamp("BaseLamp", -99, 17, 0, WARM, 1.6, 50)

    m.spawns(
        west=[(-92, -44), (-86, -34), (-92, -22), (-86, -10), (-92, 0), (-86, 12), (-92, 24), (-86, 36), (-92, 46)],
        free=[(-92, -10, 1, 0), (-65, -70, 0, 1), (-66, 40, 0, -1), (-40, -44, 0, -1), (-24, -66, 1, 0), (-24, 64, 0, -1), (-22, 8, 0, 1), (-50, 58, 1, 0)],
        anyone=[(-65, -66, 0, 1), (-34, 58, 1, 0), (-56, -26, 0, 1), (-28, -54, 0, -1)])
    m.zone("Hardpoint1", "mp_hardpoint", 0, 0, 38, 34, {"Order": 1})
    m.zone("Hardpoint2", "mp_hardpoint", -44, -57, 18, 32, {"Order": 2})
    m.zone("Hardpoint3", "mp_hardpoint", 44, 57, 18, 32, {"Order": 3})
    m.zone("Hardpoint4", "mp_hardpoint", 0, -54, 28, 28, {"Order": 4})
    m.zone("Hardpoint5", "mp_hardpoint", 0, 54, 28, 28, {"Order": 5})
    m.zone("Flag_A", "mp_flag", -50, 12, 14, 14, {"Letter": "A"})
    m.zone("Flag_B", "mp_flag", 0, 0, 32, 32, {"Letter": "B"})
    m.zone("Flag_C", "mp_flag", 50, -12, 14, 14, {"Letter": "C"})
    m.site("A", -46, -62)
    m.site("B", -53, 72, 4)

    m.region("Foundry", "Foundry", {
        "World_Temperature": 24, "World_Wind": 3, "Lighting_ClockTime": 17.4, "Lighting_Brightness": 2.1,
        "Lighting_Ambient": {"Color3": rgb(104, 88, 76)}, "Lighting_OutdoorAmbient": {"Color3": rgb(146, 124, 106)},
        "Lighting_ExposureCompensation": 0, "Lighting_FogColor": {"Color3": rgb(196, 150, 112)}, "Lighting_FogStart": 90, "Lighting_FogEnd": 700,
    })
    m.part("HallRegion", (0, 10, 0), (66, 24, 54), rgb(255, 140, 60), "ForceField", tags=["GlacierRegion"],
           attrs={"DisplayName": "Furnace Hall", "Priority": 5, "World_Temperature": 44}, CanQuery=False, **INVISIBLE)
    m.areas([
        ("West Gate", -X, -70, -2, 60, -Z, Z, 1), ("West Yard", -70, -34, -2, 60, -40, 40, 1), ("West Offices", -60, -34, -2, 20.5, -74, -40, 3),
        ("West Rail Yard", -70, -20, -2, 60, 40, Z, 2), ("North Works", -34, 34, -2, 60, -Z, -28, 1), ("South Works", -34, 34, -2, 60, 28, Z, 1),
        ("The Catwalk", -33, 33, 10.5, 20, -28, 28, 6),
    ])
    m.write({"DisplayName": "Foundry", "MapImage": "105949998476984", "MapTopDown": "105385620342046", "TeamCT": "Northwatch", "TeamT": "Redline"})


if __name__ == "__main__":
    icebreaker()
    foundry()
