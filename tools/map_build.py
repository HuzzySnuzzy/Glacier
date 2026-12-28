"""A map built from a script, for a pack's own tools/build_<map>.py:

    from map_build import *
    m = Map("MP_Harbour", folder)          # parts by name; `both`: across the map too
    m.part("Floor", (0, -1, 0), (100, 2, 100), rgb(90, 90, 90), "Concrete")
    m.write({"DisplayName": "Harbour"})    # folder/MP_Harbour.model.json

Change the layout there and run it again rather than editing the JSON by hand;
tools/map_walk.py walks what came out.
"""
import json
import math
import os

__all__ = ["DECOR", "IDENT", "INVISIBLE", "Map", "light", "num", "rgb", "yaw_to"]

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
    def __init__(self, name, out):
        self.name, self.out, self.parts = name, out, []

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
        path = os.path.join(self.out, self.name + ".model.json")
        os.makedirs(self.out, exist_ok=True)
        with open(path, "w") as f:
            f.write(json.dumps({"className": "Folder", "attributes": attrs, "children": self.parts}, indent=1))
            f.write("\n")
        print("wrote %s: %d parts" % (os.path.relpath(path), len(self.parts)))
