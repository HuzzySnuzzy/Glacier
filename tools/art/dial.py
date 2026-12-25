"""tools/art/dial.py: the device in the corner of the HUD (GlacierModules/HudDevice;
Zombies has it up), a frozen instrument: four plates round a glass core, one for each way of
the d-pad, a block of ice clamped to its side for the ammo to glow in. Modelled
with what the game's thumbnails are built of (key/kit.py).

    python3 tools/art/dial.py [--draft] [folder]        (a minute; a draft, a quarter of one)

writes assets/hud/dial.png and, in <folder>, view.png to look at; and prints
where on it things are, for ReplicatedStorage/GlacierModules/DialImages.luau
(AT). Wants Blender as a package (bpy), numpy and Pillow, as key_art.py.

Upload it (Studio: View > Asset Manager > Bulk Import) and put its id in
DialImages.SHEET.

The sheet, 1024 x 1024: the device as it is with nothing lit, and under it, in
white and greys for the game to colour, each plate alight, its icon, and the glass
over the core. (What is in the core, and the pouch on top, are core.py's.)"""
import math
import os
import random
import re
import sys

import numpy as np
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
sys.path[:0] = [HERE, os.path.join(HERE, "key")]
import kit as K  # noqa: E402
import bpy  # noqa: E402,I001
import bmesh  # noqa: E402
from mathutils import Vector, noise  # noqa: E402

LUA = open(os.path.join(ROOT, "src/ReplicatedStorage/GlacierModules/DialImages.luau")).read()


def table(name):
    """One of the module's tables of { x, y, w, h }. (PIECES and AT have the same names in them.)"""
    text = re.search(r"^DialImages\.%s = \{\n(.*?)^\}" % name, LUA, re.M | re.S).group(1)
    return {m[0]: tuple(int(v) for v in m[1:]) for m in
            re.findall(r"^\t(\w+)\s*= \{ (\d+), (\d+), (\d+), (\d+) \}", text, re.M)}


PIECES = table("PIECES")
W, H = PIECES["body"][2:]
WAYS = {"up": 90, "left": 180, "down": 270, "right": 0}
FLAT = (90, 0, 0)                       # what is drawn in x, y stands up, facing the viewer


def tube(points, r, m, parent, closed=False):
    c = bpy.data.curves.new("tube", "CURVE")
    c.dimensions, c.bevel_depth, c.bevel_resolution, c.resolution_u = "3D", r, 6, 16
    s = c.splines.new("NURBS")
    s.points.add(len(points) - 1)
    for p, q in zip(s.points, points):
        p.co = tuple(q) + (1,)
    s.use_endpoint_u, s.order_u, s.use_cyclic_u = True, 3, closed
    c.materials.append(m)
    o = bpy.data.objects.new("tube", c)
    bpy.context.scene.collection.objects.link(o)
    o.parent = parent
    return o


def flat(loops, deep, m, parent, at, bevel=0.0, turn=0):
    """A shape cut out of plate: the first loop, less the others."""
    c = bpy.data.curves.new("flat", "CURVE")
    c.dimensions, c.fill_mode, c.extrude, c.bevel_depth, c.bevel_resolution = "2D", "BOTH", deep / 2, bevel, 3
    for loop in loops:
        s = c.splines.new("POLY")
        s.points.add(len(loop) - 1)
        for p, (x, y) in zip(s.points, loop):
            p.co = (x, y, 0, 1)
        s.use_cyclic_u = True
    c.materials.append(m)
    o = bpy.data.objects.new("flat", c)
    bpy.context.scene.collection.objects.link(o)
    o.parent = parent
    o.location, o.rotation_euler = at, K.rad(90, -turn, 0)
    return o


def rounded(w, h, r, x=0, y=0, n=6):
    out = []
    for cx, cy, a in ((w / 2 - r, h / 2 - r, 0), (-w / 2 + r, h / 2 - r, 90), (-w / 2 + r, -h / 2 + r, 180), (w / 2 - r, -h / 2 + r, 270)):
        for i in range(n + 1):
            t = math.radians(a + 90 * i / n)
            out.append((x + cx + r * math.cos(t), y + cy + r * math.sin(t)))
    return out


def around(r, x=0, y=0, n=40):
    return [(x + r * math.cos(2 * math.pi * i / n), y + r * math.sin(2 * math.pi * i / n)) for i in range(n)]


def sector(r0, r1, a, half, gap):
    """A piece of a ring, `half` degrees either side of `a`, its sides parallel
    to the cut between it and the next (`gap` wide)."""
    out = []
    for r, way in ((r1, 1), (r0, -1)):
        cut = half - math.degrees(math.asin(gap / 2 / r))
        for i in range(25):
            t = math.radians(a + way * (-cut + 2 * cut * i / 24))
            out.append((r * math.cos(t), r * math.sin(t)))
    return out


def flake(r, wide):
    """A six-armed star, thin: a snowflake at the size it is seen."""
    out = []
    for i in range(6):
        t = math.radians(60 * i + 30)
        u, v = np.array((math.cos(t), math.sin(t))), np.array((-math.sin(t), math.cos(t)))
        for along, side in ((0.28, -0.5), (0.62, -0.5), (0.80, -1.7), (0.93, -1.25), (0.84, -0.5), (1.0, -0.5),
                            (1.0, 0.5), (0.84, 0.5), (0.93, 1.25), (0.80, 1.7), (0.62, 0.5), (0.28, 0.5)):
            out.append(tuple(u * along * r + v * side * wide))
    return out


ICONS = {
    "up": lambda: [[(rounded(0.50, 0.70, 0.07), flake(0.205, 0.05))]],
    "right": lambda: [
        [([(-0.42, 0.10), (-0.30, 0.18), (0, 0.22), (0.30, 0.18), (0.42, 0.10), (0.42, -0.14), (0.30, -0.20), (0, -0.17), (-0.30, -0.20), (-0.42, -0.14)],
          rounded(0.52, 0.055, 0.02, 0, 0.075), rounded(0.52, 0.055, 0.02, 0, -0.06))],
        [([(-0.25, -0.22), (-0.16, -0.21), (-0.18, -0.40), (-0.22, -0.40)],)], [([(0.16, -0.21), (0.25, -0.22), (0.22, -0.40), (0.18, -0.40)],)],
        [(rounded(0.16, 0.14, 0.02, 0.20, 0.31),)], [([(-0.18, 0.23), (-0.10, 0.24), (-0.12, 0.36), (-0.16, 0.36)],)]],
    "down": lambda: [[([(-0.30, 0.30), (0, 0.39), (0.30, 0.30), (0.32, 0.02), (0.22, -0.22), (0, -0.40), (-0.22, -0.22), (-0.32, 0.02)],
                       rounded(0.34, 0.09, 0.03, 0, 0.15), rounded(0.44, 0.045, 0.01, 0, -0.03))]],
    "left": lambda: [
        [([(-0.36, 0.17), (-0.15, 0.17), (-0.15, 0.30), (-0.10, 0.35), (0.10, 0.35), (0.15, 0.30), (0.15, 0.17), (0.36, 0.17), (0.40, 0.13), (0.40, 0.0),
           (0.08, 0.0), (0.08, 0.06), (-0.08, 0.06), (-0.08, 0.0), (-0.40, 0.0), (-0.40, 0.13)], rounded(0.18, 0.09, 0.02, 0, 0.225))],
        [([(-0.40, -0.045), (-0.08, -0.045), (-0.08, -0.12), (0.08, -0.12), (0.08, -0.045), (0.40, -0.045), (0.40, -0.29), (0.35, -0.34), (-0.35, -0.34), (-0.40, -0.29)],)]],
}


def hewn(size, m, parent, at, seed, rough=0.10):
    """A block of ice as it was split off."""
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1)
    bmesh.ops.subdivide_edges(bm, edges=bm.edges[:], cuts=14, use_grid_fill=True)
    for v in bm.verts:
        p = Vector((v.co.x * size[0], v.co.y * size[1], v.co.z * size[2]))
        edge = max(abs(v.co.x), abs(v.co.z)) * 2
        n = noise.noise_vector(p * 0.9 + Vector((seed, 0, 0))) * rough + noise.noise_vector(p * 2.6 + Vector((0, seed, 0))) * rough * 0.4
        if v.co.y < -0.49:              # its front all but flat: there are figures to read on it
            n = n * (0.10 + 0.9 * max(edge - 0.86, 0) / 0.14)
        # its corners knocked off
        c = max(abs(v.co.x) * 2 * size[0] - (size[0] - 0.5), 0) + max(abs(v.co.z) * 2 * size[2] - (size[2] - 0.5), 0)
        if c > 0.6:
            p *= 1 - 0.10 * (c - 0.6) / 0.4 * (0.5 + 0.5 * noise.noise(p + Vector((seed, seed, 0))))
        v.co = p + n
    return K.add(bm, m, parent, at, smooth=True, bevel=0.0)


def frozen(long):
    """What the block is of: deep blue to look into, cracks gone white in it, the
    light of the drum coming in from its right."""
    m = K.mat("dial frozen", "#0a2f62", 0.10, 0.0, coat=1.0)
    n, l = m.node_tree.nodes, m.node_tree.links
    p = n["Principled BSDF"]

    def math_(op, a, b=None, c=None):
        q = n.new("ShaderNodeMath")
        q.operation, q.use_clamp = op, op == "MULTIPLY_ADD"
        for i, v in enumerate((a, b, c)):
            if v is None:
                continue
            if isinstance(v, (int, float)):
                q.inputs[i].default_value = v
            else:
                l.new(v, q.inputs[i])
        return q.outputs[0]

    def ramp(v, *stops):
        q = n.new("ShaderNodeValToRGB")
        e = q.color_ramp.elements
        e[0].position, e[0].color = stops[0][0], K.lin(stops[0][1]) + (1,)
        e[1].position, e[1].color = stops[-1][0], K.lin(stops[-1][1]) + (1,)
        for at, c in stops[1:-1]:
            e.new(at).color = K.lin(c) + (1,)
        l.new(v, q.inputs[0])
        return q.outputs[0]
    tc = n.new("ShaderNodeTexCoord")
    sep = n.new("ShaderNodeSeparateXYZ")
    l.new(tc.outputs["Object"], sep.inputs[0])
    cloud = n.new("ShaderNodeTexNoise")
    cloud.inputs["Scale"].default_value, cloud.inputs["Detail"].default_value, cloud.inputs["Distortion"].default_value = 0.9, 7, 0.8
    l.new(tc.outputs["Object"], cloud.inputs["Vector"])
    bent = n.new("ShaderNodeVectorMath")
    bent.operation = "MULTIPLY_ADD"
    bent.inputs[1].default_value = (0.7, 0.7, 0.7)
    l.new(cloud.outputs[1], bent.inputs[0])
    l.new(tc.outputs["Object"], bent.inputs[2])
    white = 0.0
    for size, thin, much in ((0.75, 0.016, 0.9), (1.9, 0.010, 0.35)):
        v = n.new("ShaderNodeTexVoronoi")
        v.feature = "DISTANCE_TO_EDGE"
        v.inputs["Scale"].default_value = size
        l.new(bent.outputs[0], v.inputs["Vector"])
        line = math_("MULTIPLY_ADD", v.outputs[0], -1 / thin, 1.0)
        white = math_("ADD", math_("MULTIPLY", line, much), white)
    white = math_("MULTIPLY", white, ramp(cloud.outputs[0], (0.42, "#000000"), (0.62, "#ffffff")))
    lit = math_("POWER", math_("MULTIPLY_ADD", sep.outputs[0], 1 / long, 0.5), 2.6)
    side = n.new("ShaderNodeLayerWeight")
    side.inputs[0].default_value = 0.35
    tone = math_("ADD", math_("MULTIPLY", cloud.outputs[0], 0.55), math_("ADD", math_("MULTIPLY", side.outputs[1], 0.75), math_("MULTIPLY", white, 0.5)))
    col = ramp(tone, (0.12, "#041a3a"), (0.42, "#0b4c92"), (0.75, "#4aa2f6"), (1.0, "#dceeff"))
    l.new(col, p.inputs["Base Color"])
    glow = n.new("ShaderNodeMix")
    glow.data_type = "RGBA"
    l.new(lit, glow.inputs[0])
    l.new(col, glow.inputs[6])
    glow.inputs[7].default_value = K.lin("#3f9cff") + (1,)
    l.new(glow.outputs[2], p.inputs["Emission Color"])
    l.new(math_("ADD", 0.22, math_("MULTIPLY", lit, 1.5)), p.inputs["Emission Strength"])
    return m


def drift(m, parent, points, size, seed=1):
    """Snow lying along a line."""
    q = random.Random(seed)
    for (x, y, z), (x2, y2, z2) in zip(points, points[1:]):
        far = math.dist((x, y, z), (x2, y2, z2))
        for i in range(max(int(far / 0.09), 1)):
            t = (i + q.random()) / max(int(far / 0.09), 1)
            s = size * q.uniform(0.45, 1.0) * (1 + 0.7 * noise.noise(Vector((x + (x2 - x) * t, seed, 0)) * 2.2))
            K.ball((s * 1.5, s * 1.25, s * 0.72), m, parent, (x + (x2 - x) * t, y + (y2 - y) * t + q.uniform(-0.10, 0.10), z + (z2 - z) * t), n=14)


def icicles(m, parent, spots, seed=3):
    q = random.Random(seed)
    for x, y, z, tall in spots:
        for i in range(3):
            t = tall * (1 if i == 0 else q.uniform(0.3, 0.65))
            K.cyl(0.0, t, m, parent, (x + (i and q.uniform(-0.18, 0.18)), y + q.uniform(-0.05, 0.05), z - t / 2), r2=0.05 + 0.055 * t, n=10, bevel=0, smooth=True)


def build():
    K.clear()
    K.SNOW[0] = 0.40
    steel = K.mat("dial steel", "#4a545f", 0.36, 0.95, wear=0.55, bump=0.12, bump_scale=22)
    plate = K.mat("dial plate", "#76808a", 0.42, 0.9, wear=0.6, bump=0.10, bump_scale=30)
    dark = K.mat("dial dark", "#12161b", 0.5, 0.6, wear=0.3)
    brass = K.mat("dial brass", "#b07a35", 0.30, 1.0, wear=0.45)
    copper = K.mat("dial copper", "#a35a34", 0.34, 1.0, wear=0.45)
    rubber = K.mat("dial rubber", "#1d2127", 0.7, 0.0, wear=0.3)
    K.SNOW[0] = 0.0
    cut = K.mat("dial cut", "#0b0e12", 0.65, 0.4)
    glass = K.mat("dial glass", "#071019", 0.06, 0.0, coat=1.0)
    ice = K.ice("dial ice", "#0a4a9a", "#bfe8ff", 0.22)
    dim = K.mat("dial window", "#04080c", 0.34, 0.0)
    core = K.mat("dial core", "#0d3a66", 0.4, emit="#3fb4ff", strength=9.0)
    snow = K.mat("dial snow", "#e9f3fc", 0.75, bump=0.6, bump_scale=9)
    P = K.empty(rot=(0, 0, -19))
    of = {"plates": {}, "icons": {}}

    # ---- the drum ----
    K.cyl(2.32, 1.5, steel, P, (0, 0.95, 0), FLAT, bevel=0.10, n=72)
    for y in (0.62, 1.02, 1.42):
        K.ring(2.36, 0.075, dark if y != 1.02 else brass, P, (0, y, 0), FLAT)
    K.cyl(2.50, 0.26, steel, P, (0, 0.18, 0), FLAT, bevel=0.07, n=72)
    K.ring(2.30, 0.085, brass, P, (0, 0.03, 0), FLAT)
    K.cyl(2.20, 0.10, dark, P, (0, 0.06, 0), FLAT, bevel=0.02, n=72)
    for name, a in WAYS.items():
        t = math.radians(a)
        of["plates"][name] = flat([sector(1.13, 2.12, a, 45, 0.13)], 0.13, plate, P, (0, -0.02, 0), bevel=0.035)
        mid = Vector((math.cos(t) * 1.64, 0, math.sin(t) * 1.64))
        of["icons"][name] = [flat(list(one[0]), 0.02, cut, P, mid + Vector((0, -0.125, 0)), bevel=0.004) for one in ICONS[name]()]
        for s in (-1, 1):
            for r in (1.27, 1.98):
                b = math.radians(a + s * (34 if r > 1.5 else 28))
                K.ball((0.052, 0.03, 0.052), brass, P, (math.cos(b) * r, -0.12, math.sin(b) * r))
    # Clamps over the cuts.
    for a in (45, 135, 225, 315):
        t = math.radians(a)
        e = K.empty(P, (math.cos(t) * 2.40, 0.12, math.sin(t) * 2.40), (0, -a, 0))
        K.box((0.46, 0.62, 0.50), steel, e, (0.0, 0.05, 0), bevel=0.06)
        K.box((0.30, 0.12, 0.30), brass, e, (-0.02, -0.29, 0), bevel=0.03)
        K.cyl(0.075, 0.08, dark, e, (-0.02, -0.36, 0), FLAT, n=6, bevel=0.01)

    # ---- the core: a dark channel for the ring of light, a brass lip, the glass ----
    of["channel"] = K.cyl(1.05, 0.10, cut, P, (0, -0.05, 0), FLAT, bevel=0.0, n=72)
    K.ring(1.075, 0.055, brass, P, (0, -0.10, 0), FLAT)
    K.ring(0.80, 0.050, steel, P, (0, -0.10, 0), FLAT)
    of["lens"] = K.ball((0.78, 0.16, 0.78), glass, P, (0, -0.06, 0))
    for i in range(24):
        t = math.radians(15 * i)
        K.box((0.03, 0.02, 0.10 if i % 6 else 0.17), steel, P, (math.cos(t) * 0.955, -0.105, math.sin(t) * 0.955), (0, 90 - 15 * i, 0), bevel=0.0)

    # ---- the little windows its counts stand in: right, and below ----
    of["windows"] = {}
    for name, a in (("right", 0), ("down", 270), ("up", 90)):
        t = math.radians(a)
        wide = (0.52, 0.74) if a == 0 else (0.86, 0.50)
        c = Vector((math.cos(t) * (2.50 + wide[0 if a == 0 else 1] / 2), 0.02, math.sin(t) * (2.50 + wide[0 if a == 0 else 1] / 2)))
        K.box((wide[0] + 0.16, 0.40, wide[1] + 0.16), steel, P, c + Vector((0, 0.14, 0)), bevel=0.06)
        of["windows"][name] = K.box((wide[0], 0.06, wide[1]), dim, P, c + Vector((0, -0.08, 0)), bevel=0.03)
        for s in (-1, 1):
            K.ball((0.04, 0.03, 0.04), brass, P, c + (Vector((0, -0.07, s * (wide[1] / 2 + 0.04))) if a == 0 else Vector((s * (wide[0] / 2 + 0.04), -0.07, 0))))

    # ---- the ice, and what holds it ----
    long, tall, x1 = 4.55, 2.50, -2.42
    of["slab"] = hewn((long, 0.62, tall), frozen(long), P, (x1 - long / 2 - 0.12, 0.30, 0), 4.0)
    K.box((0.42, 1.10, 2.78), steel, P, (x1 - 0.05, 0.34, 0), bevel=0.08)
    for z in (-1.12, 1.12):
        K.box((0.20, 0.14, 0.34), brass, P, (x1 - 0.06, -0.26, z), bevel=0.03)
        K.cyl(0.055, 0.06, dark, P, (x1 - 0.06, -0.35, z), FLAT, n=6, bevel=0.008)
    for z in (-0.66, -0.22, 0.22, 0.66):         # slots its light shows through
        K.box((0.24, 0.10, 0.32), dark, P, (x1 - 0.06, -0.22, z), bevel=0.03)
        K.box((0.10, 0.06, 0.20), core, P, (x1 - 0.06, -0.26, z), bevel=0.02)
    far = x1 - long - 0.10
    for z, s in ((tall / 2 + 0.10, 1), (-tall / 2 - 0.10, -1)):
        tube([(x1, -0.05, z), (x1 - 1.4, -0.10, z + s * 0.03), (far + 0.9, -0.10, z + s * 0.02), (far + 0.25, -0.10, z - s * 0.05), (far, -0.08, z - s * 0.42)], 0.055, brass, P)
        for x in (x1 - 1.3, x1 - 2.9):
            K.box((0.20, 0.72, 0.13), steel, P, (x, 0.24, z - s * 0.02), bevel=0.03)
        K.box((0.24, 0.30, 0.50), steel, P, (far + 0.02, -0.02, z - s * 0.52), bevel=0.05)
    # The plate the gun's name is on, bolted to the ice's top rail.
    long2, mid2, name_z = 3.92, -5.00, tall / 2 + 0.52
    K.box((long2, 0.34, 0.66), steel, P, (mid2, 0.12, name_z), bevel=0.07)
    of["windows"]["name"] = K.box((long2 - 0.30, 0.05, 0.46), dim, P, (mid2, -0.07, name_z), bevel=0.03)
    for s in (-1, 1):
        K.box((0.13, 0.40, 0.50), brass, P, (mid2 + s * (long2 / 2 - 0.02), 0.10, name_z), bevel=0.03)
        K.box((0.26, 0.30, 0.34), steel, P, (mid2 + s * 1.25, 0.16, name_z - 0.42), bevel=0.04)
        K.cyl(0.05, 0.05, brass, P, (mid2 + s * 1.25, -0.01, name_z - 0.42), FLAT, n=6, bevel=0.006)
    # a light behind it, out of the drum
    K.box((0.10, 0.36, 2.1), core, P, (x1 - 0.30, 0.42, 0), bevel=0.02)

    # ---- pipes round the back ----
    tube([(1.2, 1.3, 2.0), (2.3, 1.2, 2.55), (3.15, 0.95, 1.95), (3.34, 0.55, 1.25), (2.80, 0.22, 1.05), (2.76, 0.20, 0.30)], 0.15, copper, P)
    K.ring(0.165, 0.055, brass, P, (2.76, 0.20, 0.52), (0, 0, 0))                 # into the top of the right window
    K.cyl(0.21, 0.09, steel, P, (2.76, 0.20, 0.475), (0, 0, 0), n=6, bevel=0.015)
    bow = [(math.cos(math.radians(a)) * 2.98, 0.92, math.sin(math.radians(a)) * 2.98) for a in range(-16, -78, -4)]
    tube([(2.2, 1.0, -0.55)] + bow + [(0.55, 1.0, -2.2)], 0.17, rubber, P)
    for i in range(15):
        a = -19 - 52 * i / 14
        K.ring(0.175, 0.038, steel if i % 7 else brass, P, (math.cos(math.radians(a)) * 2.98, 0.92, math.sin(math.radians(a)) * 2.98), (0, -a, 0))
    for x, z in ((3.15, 1.62), (1.62, 2.30)):
        K.ball((0.23, 0.23, 0.23), brass, P, (x, 1.05, z))
    tube([(-1.5, 1.0, 1.9), (-1.95, 0.9, 2.55), (-2.55, 0.5, 2.35), (-2.70, 0.16, name_z), (-3.2, 0.14, name_z)], 0.085, copper, P)
    K.ring(0.095, 0.035, brass, P, (-2.98, 0.14, name_z), (0, 90, 0))
    tube([(-1.8, 1.0, -1.8), (-2.5, 1.0, -2.2), (-3.4, 0.8, -1.95), (-3.6, 0.55, -1.35)], 0.11, rubber, P)

    # ---- the cold on it ----
    pale = K.ice("dial icicle", "#3f9be0", "#eefaff", 0.10)
    icicles(pale, P, [(-1.55, 0.35, -2.02, 0.75), (-0.75, 0.4, -2.42, 0.42), (0.85, 0.4, -2.38, 0.62), (1.62, 0.35, -1.98, 0.40),
                      (-3.5, 0.2, -1.32, 0.55), (-4.35, 0.2, -1.32, 0.34), (-5.3, 0.2, -1.30, 0.70), (-6.2, 0.2, -1.28, 0.38), (2.55, 0.1, -0.42, 0.45)])
    q = random.Random(5)
    for x, z, tilt, s in ((-6.95, -0.95, 62, 0.75), (-6.9, -0.55, 80, 0.55), (-6.75, -1.25, 35, 0.6), (-6.95, 0.9, 108, 0.5), (-1.95, -2.05, 150, 0.0)):
        if s > 0:
            K.cyl(0.17 * s + 0.05, s, ice, P, (x - math.sin(math.radians(tilt)) * s * 0.3, 0.2 + q.uniform(-0.1, 0.1), z - math.cos(math.radians(tilt)) * s * 0.3 * (1 if tilt < 90 else 1)),
                  (0, 180 + tilt if tilt < 90 else 180 + tilt, 0), r2=0.015, n=6, bevel=0.0)

    drift(snow, P, [(mid2 + long2 / 2 - 0.1, 0.16, name_z + 0.37), (mid2 + 0.5, 0.14, name_z + 0.38)], 0.080, 9)
    drift(snow, P, [(mid2 - 0.1, 0.16, name_z + 0.37), (mid2 - long2 / 2 + 0.05, 0.14, name_z + 0.36)], 0.095, 11)
    top = [(math.cos(math.radians(a)) * 2.47, 0.34, math.sin(math.radians(a)) * 2.47) for a in range(134, 104, -5)]
    drift(snow, P, top, 0.105, 2)
    drift(snow, P, [(math.cos(math.radians(a)) * 2.45, 0.5, math.sin(math.radians(a)) * 2.45) for a in range(72, 46, -5)], 0.095, 3)
    drift(snow, P, [(-0.40, 0.12, 3.07), (0.36, 0.14, 3.07)], 0.075, 4)
    drift(snow, P, [(2.62, 0.15, 0.46), (2.98, 0.15, 0.46)], 0.06, 7)

    # ---- light: cold from up on the left, blue behind, something warm low on the right ----
    K.world("#31465e", 0.55)
    K.area((-5, -9, 8), (0, 0, 0), 5, 1300, "#e8f3ff")
    K.area((2, -10, 1), (0, 0, 0), 7, 330, "#cfe0f2")
    K.area((8, 3, 5), (0, 0, 0), 4, 1500, "#58b4ff")
    K.area((7, -4, -6), (0, 0, 0), 3, 620, "#ff9a4a")
    K.area((-9, 4, -2), (-5, 0, 0), 4, 900, "#48aaff")
    K.camera((-1.2, -26, 3.4), (-1.62, 0, 0.02), lens=88)
    return of


def meshes(it):
    return [it] if not isinstance(it, (list, tuple)) else list(it)


def masks(of, w, h, tmp):
    """How much of each pixel each of these has, what is in front of it taken off."""
    s = bpy.context.scene
    black, white = bpy.data.materials.new("black"), bpy.data.materials.new("white")
    for m, v in ((black, 0.0), (white, 1.0)):
        m.use_nodes = True
        n = m.node_tree.nodes
        e = n.new("ShaderNodeEmission")
        e.inputs["Color"].default_value, e.inputs["Strength"].default_value = (1, 1, 1, 1), v
        m.node_tree.links.new(e.outputs[0], n["Material Output"].inputs[0])
    things = [o for o in s.objects if o.type in ("MESH", "CURVE")]
    kept = {o.name: o.data.materials[0] for o in things if o.data.materials}
    s.cycles.samples, s.cycles.use_denoising, s.cycles.max_bounces, s.cycles.use_adaptive_sampling = 24, False, 0, False

    def of_(targets):
        names = {o.name for o in targets}
        for o in things:
            if o.name in kept:
                o.data.materials[0] = white if o.name in names else black
        s.render.filepath = os.path.join(tmp, "_m.exr")
        bpy.ops.render.render(write_still=True)
        im = bpy.data.images.load(s.render.filepath)
        a = np.empty(w * h * 4, np.float32)
        im.pixels.foreach_get(a)
        bpy.data.images.remove(im)
        os.remove(s.render.filepath)
        return a.reshape(h, w, 4)[::-1][..., 0].copy()
    out = {"plate_" + k: of_([v]) for k, v in of["plates"].items()}
    out.update({"icon_" + k: of_(meshes(v)) for k, v in of["icons"].items()})
    out.update({"window_" + k: of_([v]) for k, v in of["windows"].items()})
    for k in ("channel", "lens", "slab"):
        out[k] = of_([of[k]])
    for name, m in kept.items():
        s.objects[name].data.materials[0] = m
    return out


def blur(a, r):
    n = max(int(round(r * 0.94)), 1)
    for axis in (0, 1):
        for _ in range(3):
            pad = [(0, 0), (0, 0)]
            pad[axis] = (n + 1, n)
            run = np.cumsum(np.pad(a, pad), axis=axis)
            size = a.shape[axis]
            a = (run.take(range(2 * n + 1, 2 * n + 1 + size), axis) - run.take(range(size), axis)) / (2 * n + 1)
    return a


def srgb(a):
    a = np.clip(a, 0, 1)
    return np.where(a <= 0.0031308, a * 12.92, 1.055 * a ** (1 / 2.4) - 0.055)


def bounds(m, at=0.5):
    y, x = np.where(m > at)
    return [int(x.min()), int(y.min()), int(x.max() - x.min() + 1), int(y.max() - y.min() + 1)]


def main():
    args = [a for a in sys.argv[1:] if a != "--draft"]
    draft = "--draft" in sys.argv
    tmp = args[0] if args else os.path.join(ROOT, "out")
    os.makedirs(tmp, exist_ok=True)
    of = build()
    w, h = (W // 2, H // 2) if draft else (W, H)
    k = w / W
    K.render(w, h, 1, tmp + "/_")                             # (sets Cycles up, which the masks are drawn with)
    M = masks(of, w, h, tmp)
    # The icons are pieces of their own (a mode has its own things on the plates): the
    # device without them.
    for it in of["icons"].values():
        for o in meshes(it):
            o.hide_render = True
    col, _ = K.render(w, h, 40 if draft else 170, tmp + "/_")

    # ---- the device ----
    a = col[..., 3]
    rgb = col[..., :3] / np.maximum(a, 1e-4)[..., None]
    over = np.clip(rgb - 0.85, 0, None)                       # what is bright spills a little
    rgb = rgb + 0.35 * np.dstack([blur(over[..., i] * a, 7 * k) for i in range(3)])
    rgb = srgb(rgb * 1.12)
    grey = rgb.mean(-1, keepdims=True)
    rgb = np.clip(grey + (rgb - grey) * 1.12, 0, 1)
    # The ice is seen into, and darker where the figures stand.
    s = M["slab"]
    inside = blur(s, 16 * k) ** 2 * s
    rgb = rgb * (1 - 0.42 * inside[..., None])
    solid = a * (1 - 0.10 * inside)
    # A shadow round it, so it stands off a white wall.
    shade = np.clip(blur(a, 7 * k) * 0.75, 0, 1)
    whole = solid + shade * (1 - solid)
    rgb = np.where(whole[..., None] > 1e-4, rgb * (solid / np.maximum(whole, 1e-4))[..., None], 0)
    out = np.zeros((1024, 1024, 4))

    def put(name, picture):
        x, y, pw, ph = PIECES[name]
        if picture.shape[:2] != (ph, pw):
            im = Image.fromarray((np.clip(picture, 0, 1) * 255).astype(np.uint8), "RGBA").resize((pw, ph), Image.LANCZOS)
            picture = np.asarray(im, float) / 255
        out[y:y + ph, x:x + pw] = picture
    put("body", np.dstack([rgb, whole]))

    # ---- each plate alight: grey, a glow round it; and its icon, white ----
    at = {}
    lum = srgb(col[..., :3].mean(-1) / np.maximum(a, 1e-4))
    for name in WAYS:
        i = M["icon_" + name]
        p = np.clip(M["plate_" + name] + i, 0, 1)
        both = np.clip(p + i, 0, 1)
        x, y, bw, bh = bounds(both)
        x, y, pw, ph = PIECES[name][0], 0, PIECES[name][2], PIECES[name][3]
        bx, by, bw, bh = bounds(both)
        cx, cy = (bx + bw / 2) / k, (by + bh / 2) / k
        left, top = int(round(cx - pw / 2)), int(round(cy - ph / 2))
        mean = lum[p > 0.9].mean()
        bump = np.clip(lum / mean, 0.4, 1.8)
        inner = 1 - blur(p, 9 * k) * p
        # Hot behind the icon and along its edges, dark metal between.
        ix, iy, iw, ih = bounds(i, 0.3)
        yy, xx = np.mgrid[0:h, 0:w]
        hot = np.exp(-(((xx - ix - iw / 2) ** 2 + (yy - iy - ih / 2) ** 2) / (40 * k) ** 2) ** 0.8)
        v = np.clip(0.10 + 0.13 * bump + 0.46 * np.clip(inner, 0, 1) * p + 0.58 * hot, 0, 0.86)
        halo = np.clip(blur(both, 12 * k) * 0.95, 0, 1)
        alpha = both * 0.94 + halo * (1 - both)
        v = np.where(both > 0.02, v * both + 0.8 * (1 - both), 0.8)
        pic = np.dstack([v, v, v, alpha])
        box = [int(round(q * k)) for q in (left, top, left + pw, top + ph)]
        pad = 40
        pic = np.pad(pic, ((pad, pad), (pad, pad), (0, 0)))[box[1] + pad:box[3] + pad, box[0] + pad:box[2] + pad]
        put(name, pic)
        at[name] = (left, top, pw, ph)
        # (The icon in the middle of its piece, a little light round it.)
        pw, ph = PIECES["icon_" + name][2:]
        mx, my = int(round((ix + iw / 2) / k)), int(round((iy + ih / 2) / k))
        al = i + np.clip(blur(i, 5 * k) * 0.55, 0, 1) * (1 - i)
        box = [int(round(q * k)) for q in (mx - pw / 2, my - ph / 2, mx + pw / 2, my + ph / 2)]
        put("icon_" + name, np.dstack([np.ones_like(al)] * 3 + [al])[box[1]:box[3], box[0]:box[2]])
        at["icon_" + name] = [mx - pw // 2, my - ph // 2, pw, ph]

    # ---- the glass ----
    x, y, n, _ = PIECES["glass"]
    yy, xx = (np.mgrid[0:n, 0:n] + 0.5) / n * 2 - 1
    r = np.hypot(xx, yy)
    disc = np.clip((0.985 - r) * n / 2, 0, 1)
    dark = np.clip((r - 0.52) / 0.48, 0, 1) ** 2.2 * 0.85
    shine = np.clip(1 - np.hypot(xx * 0.92, (yy + 0.62) * 1.75) / 0.72, 0, 1) ** 0.8 * 0.55 * np.clip((0.88 - r) * 12, 0, 1)
    rim = np.clip(1 - np.abs(r - 0.90) / 0.06, 0, 1) * np.clip((yy - 0.15) * 1.2, 0, 1) * 0.75
    light = np.clip(shine + rim, 0, 1)
    al = light + dark * (1 - light)
    c = np.where(al > 1e-4, light / np.maximum(al, 1e-4), 0)
    put("glass", np.dstack([c * 0.93, c * 0.98, c, al * disc]))

    path = os.path.join(ROOT, "assets/hud/dial.png") if not draft else os.path.join(tmp, "dial.png")
    Image.fromarray((np.clip(out, 0, 1) * 255 + 0.5).astype(np.uint8), "RGBA").save(path, optimize=True)
    for name in ("channel", "lens", "slab", "window_up", "window_right", "window_down", "window_name"):
        at[name] = [int(round(q / k)) for q in bounds(M[name])]
    # (Of the channel and the glass, only what shows: whole circles, by their widest.)
    old = table("AT")
    off = max((abs(a - b) for name, q in at.items() for a, b in zip(q, old.get(name, (9999,) * 4))), default=0)
    print("AT in the module is", "right" if off <= 2 else "OUT by up to %d px: put this in" % off)
    print("DialImages.AT = {")
    for name, q in at.items():
        print("\t%s = { %d, %d, %d, %d }," % ((name,) + tuple(q)))
    print("}")
    view = Image.new("RGBA", (1024, 1024), (58, 66, 72, 255))
    view.alpha_composite(Image.open(path).convert("RGBA"))
    view.convert("RGB").save(os.path.join(tmp, "view.png"))


if __name__ == "__main__":
    main()
