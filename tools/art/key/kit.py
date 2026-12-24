"""tools/art/key/kit.py: what the game's icon and thumbnails (../key_art.py) are
built of, in Blender (the `bpy` package): Roblox bodies and what they wear, a
rifle in one of the game's camos, the dead with the game's own faces, ice,
snow, light. A stud is a unit; a body faces -Y, its right hand at -X."""
import math
import os
import random

import bpy  # noqa: I001 (before bmesh, which it brings)
import bmesh
import numpy as np
from mathutils import Euler, Matrix, Vector, noise

ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", ".."))
CAMOS = os.path.join(ROOT, "assets", "camos")
FACES = os.path.join(ROOT, "assets", "faces")


def rad(*a):
    return tuple(math.radians(q) for q in a)


def lin(h):
    """#rrggbb to linear light."""
    out = []
    for i in (1, 3, 5):
        v = int(h[i:i + 2], 16) / 255
        out.append(v / 12.92 if v <= 0.04045 else ((v + 0.055) / 1.055) ** 2.4)
    return tuple(out)


# ---------------------------------------------------------------- materials
_mats, _imgs = {}, {}
SNOW = [0.0]        # how much of what faces up is white with it (set before a scene's first material)


def image(path, data=False):
    if path not in _imgs:
        _imgs[path] = bpy.data.images.load(path)
        if data:
            _imgs[path].colorspace_settings.name = "Non-Color"
    return _imgs[path]


def mat(name, color="#808080", rough=0.6, metal=0.0, emit=None, strength=0.0, camo=None, tile=1.0, bump=0.0, bump_scale=30.0,
        coat=0.0, wear=0.0, glow=None, flat=0.0, through=0.0, sheen=0.0):
    """camo: a picture boxed round it, a tile that many studs; glow: (colour,
    strength), what is bright in the camo lights up in it; wear: paler edges
    and patches."""
    if name in _mats:
        return _mats[name]
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    n, l = m.node_tree.nodes, m.node_tree.links
    p = n["Principled BSDF"]
    col = lin(color) + (1,)
    p.inputs["Base Color"].default_value = col
    p.inputs["Roughness"].default_value = rough
    p.inputs["Metallic"].default_value = metal
    p.inputs["Coat Weight"].default_value = coat
    p.inputs["Sheen Weight"].default_value = sheen
    p.inputs["Transmission Weight"].default_value = through
    if emit:
        p.inputs["Emission Color"].default_value = lin(emit) + (1,)
        p.inputs["Emission Strength"].default_value = strength
    tc = n.new("ShaderNodeTexCoord")
    out = None
    if camo:
        mp = n.new("ShaderNodeMapping")
        mp.inputs["Scale"].default_value = (1 / tile,) * 3
        mp.inputs["Location"].default_value = (0.31, 0.17, 0.43)
        im = n.new("ShaderNodeTexImage")
        im.image, im.projection, im.projection_blend = image(os.path.join(CAMOS, camo + ".png")), "BOX", 0.05
        l.new(tc.outputs["Object"], mp.inputs[0])
        l.new(mp.outputs[0], im.inputs[0])
        mx = n.new("ShaderNodeMix")
        mx.data_type, mx.blend_type = "RGBA", "MULTIPLY"
        mx.inputs[0].default_value = 1.0
        mx.inputs[7].default_value = col
        l.new(im.outputs[0], mx.inputs[6])
        out = mx.outputs[2]
        if glow:
            over = n.new("ShaderNodeMix")
            over.data_type = "RGBA"
            over.inputs[6].default_value, over.inputs[7].default_value = lin("#15171c") + (1,), lin(glow[0]) + (1,)
            l.new(im.outputs[1], over.inputs[0])
            bright = n.new("ShaderNodeMath")
            bright.operation = "MULTIPLY"
            bw = n.new("ShaderNodeRGBToBW")
            l.new(im.outputs[0], bw.inputs[0])
            l.new(bw.outputs[0], bright.inputs[0])
            l.new(im.outputs[1], bright.inputs[1])
            pw = n.new("ShaderNodeMath")
            pw.operation = "POWER"
            pw.inputs[1].default_value = 2.2
            l.new(bright.outputs[0], pw.inputs[0])
            st = n.new("ShaderNodeMath")
            st.operation = "MULTIPLY"
            st.inputs[1].default_value = glow[1]
            l.new(pw.outputs[0], st.inputs[0])
            l.new(st.outputs[0], p.inputs["Emission Strength"])
            p.inputs["Emission Color"].default_value = lin(glow[0]) + (1,)
            dark = n.new("ShaderNodeMix")
            dark.data_type = "RGBA"
            dark.inputs[6].default_value, dark.inputs[7].default_value = lin("#14161b") + (1,), lin(glow[0]) + (1,)
            l.new(pw.outputs[0], dark.inputs[0])
            out = dark.outputs[2]
    if wear > 0:
        ns = n.new("ShaderNodeTexNoise")
        ns.inputs["Scale"].default_value, ns.inputs["Detail"].default_value = 3.5, 9
        l.new(tc.outputs["Object"], ns.inputs["Vector"])
        rp = n.new("ShaderNodeValToRGB")
        rp.color_ramp.elements[0].position, rp.color_ramp.elements[1].position = 0.35, 0.75
        rp.color_ramp.elements[0].color, rp.color_ramp.elements[1].color = (1 - wear,) * 3 + (1,), (1 + wear * 0.35,) * 3 + (1,)
        l.new(ns.outputs[0], rp.inputs[0])
        mw = n.new("ShaderNodeMix")
        mw.data_type, mw.blend_type = "RGBA", "MULTIPLY"
        mw.inputs[0].default_value = 1.0
        if out:
            l.new(out, mw.inputs[6])
        else:
            mw.inputs[6].default_value = col
        l.new(rp.outputs[0], mw.inputs[7])
        out = mw.outputs[2]
    if SNOW[0] > 0 and not emit and not through:
        geo, sep, ns = n.new("ShaderNodeNewGeometry"), n.new("ShaderNodeSeparateXYZ"), n.new("ShaderNodeTexNoise")
        ns.inputs["Scale"].default_value, ns.inputs["Detail"].default_value = 4.0, 8
        l.new(geo.outputs["Position"], ns.inputs["Vector"])
        l.new(geo.outputs["Normal"], sep.inputs[0])
        s1 = n.new("ShaderNodeMath")
        s1.operation = "MULTIPLY_ADD"
        s1.inputs[1].default_value = 1.5
        l.new(ns.outputs[0], s1.inputs[0])
        l.new(sep.outputs[2], s1.inputs[2])
        rp2 = n.new("ShaderNodeValToRGB")
        rp2.color_ramp.elements[0].position, rp2.color_ramp.elements[1].position = 0.0, 1.0
        rng = n.new("ShaderNodeMapRange")
        rng.inputs[1].default_value, rng.inputs[2].default_value = 1.95 - 0.75 * SNOW[0], 2.12 - 0.75 * SNOW[0]
        l.new(s1.outputs[0], rng.inputs[0])
        ms = n.new("ShaderNodeMix")
        ms.data_type = "RGBA"
        l.new(rng.outputs[0], ms.inputs[0])
        if out:
            l.new(out, ms.inputs[6])
        else:
            ms.inputs[6].default_value = col
        ms.inputs[7].default_value = lin("#eef5fc") + (1,)
        n.remove(rp2)
        out = ms.outputs[2]
    if out:
        l.new(out, p.inputs["Base Color"])
    if bump > 0:
        b = n.new("ShaderNodeTexNoise")
        b.inputs["Scale"].default_value, b.inputs["Detail"].default_value = bump_scale, 6
        l.new(tc.outputs["Object"], b.inputs["Vector"])
        bp = n.new("ShaderNodeBump")
        bp.inputs["Strength"].default_value, bp.inputs["Distance"].default_value = bump, 0.05
        l.new(b.outputs[0], bp.inputs["Height"])
        l.new(bp.outputs[0], p.inputs["Normal"])
    _mats[name] = m
    return m


# ---------------------------------------------------------------- shapes
def add(bm, m, parent=None, at=(0, 0, 0), rot=(0, 0, 0), bevel=0.0, smooth=False, seg=3, name="x", basis=None):
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    o = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(o)
    if m:
        me.materials.append(m)
    o.parent = parent
    o.matrix_basis = basis if basis is not None else Matrix.Translation(at) @ Euler(rad(*rot)).to_matrix().to_4x4()
    if smooth or bevel > 0:
        for f in me.polygons:
            f.use_smooth = True
    if bevel > 0:
        b = o.modifiers.new("b", "BEVEL")
        b.width, b.segments, b.limit_method, b.angle_limit = bevel, seg, "ANGLE", math.radians(40)
        b.harden_normals = True
    return o


def bvh(me):
    from mathutils.bvhtree import BVHTree
    return BVHTree.FromPolygons([v.co for v in me.vertices], [tuple(q.vertices) for q in me.polygons])


def empty(parent=None, at=(0, 0, 0), rot=(0, 0, 0), basis=None):
    o = bpy.data.objects.new("e", None)
    bpy.context.scene.collection.objects.link(o)
    o.parent = parent
    o.matrix_basis = basis if basis is not None else Matrix.Translation(at) @ Euler(rad(*rot)).to_matrix().to_4x4()
    return o


def box(size, m, parent=None, at=(0, 0, 0), rot=(0, 0, 0), bevel=0.04, taper=None, **k):
    """taper: (x, y) its top's share of its bottom."""
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1)
    for v in bm.verts:
        t = taper if taper and v.co.z > 0 else (1, 1)
        v.co = Vector((v.co.x * size[0] * t[0], v.co.y * size[1] * t[1], v.co.z * size[2]))
    return add(bm, m, parent, at, rot, bevel, **k)


def cyl(r, h, m, parent=None, at=(0, 0, 0), rot=(0, 0, 0), bevel=0.02, r2=None, n=40, **k):
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, segments=n, radius1=r, radius2=r if r2 is None else r2, depth=h)
    return add(bm, m, parent, at, rot, bevel, **k)


def ball(r, m, parent=None, at=(0, 0, 0), rot=(0, 0, 0), cut=None, n=48, **k):
    """r: three radii; cut: nothing of it is lower than this (flat there)."""
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=n, v_segments=n // 2, radius=1)
    for v in bm.verts:
        v.co = Vector((v.co.x * r[0], v.co.y * r[1], v.co.z * r[2]))
        if cut is not None and v.co.z < cut:
            v.co.z = cut
    return add(bm, m, parent, at, rot, 0, smooth=True, **k)


def ring(r, thick, m, parent=None, at=(0, 0, 0), rot=(0, 0, 0), squash=(1, 1, 1), lumps=0.0, seed=0, **k):
    bm = bmesh.new()
    U, W = 64, 18
    vs = []
    for i in range(U):
        a = i / U * math.tau
        row = []
        for j in range(W):
            b = j / W * math.tau
            t = thick * (1 + lumps * noise.noise(Vector((math.cos(a) * 2.2 + seed, math.sin(a) * 2.2, b * 0.8))))
            c = Vector(((r + t * math.cos(b)) * math.cos(a), (r + t * math.cos(b)) * math.sin(a), t * math.sin(b)))
            row.append(bm.verts.new((c.x * squash[0], c.y * squash[1], c.z * squash[2])))
        vs.append(row)
    for i in range(U):
        for j in range(W):
            bm.faces.new((vs[i][j], vs[(i + 1) % U][j], vs[(i + 1) % U][(j + 1) % W], vs[i][(j + 1) % W]))
    return add(bm, m, parent, at, rot, 0, smooth=True, **k)


def band(r, z0, z1, a, thick, m, parent=None, at=(0, 0, 0), bevel=0.02, n=40, sag=0.0, uv=False, **k):
    """A strip round the front of a head (-Y), `a` degrees to either side."""
    bm = bmesh.new()
    layer = bm.loops.layers.uv.new() if uv else None
    grid = []
    for i in range(n + 1):
        t = -1 + 2 * i / n
        b = math.radians(-90 + a * t)
        low = z0 + sag * (1 - min(1, abs(t) * 3.2)) ** 1.5
        grid.append([bm.verts.new((math.cos(b) * q, math.sin(b) * q, z)) for q, z in ((r, low), (r, z1), (r + thick, z1), (r + thick, low))])
    for i in range(n):
        g, h = grid[i], grid[i + 1]
        for j in range(4):
            f = bm.faces.new((g[j], h[j], h[(j + 1) % 4], g[(j + 1) % 4]))
            if uv:
                for lp in f.loops:
                    at_i = i if lp.vert in g else i + 1
                    lp[layer].uv = (at_i / n, 1 if lp.vert.co.z > (z0 + z1) / 2 else 0)
    bm.faces.new(grid[0])
    bm.faces.new(list(reversed(grid[-1])))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return add(bm, m, parent, at, (0, 0, 0), bevel, **k)


# ---------------------------------------------------------------- the rifle
def rifle(parent, basis, camo="hexgrid", glow=("#5ad8ff", 7.0), size=1.0, optic=True):
    """Its pistol grip at the origin, its muzzle to +Y, its top to +Z."""
    g = empty(parent, basis=basis @ Matrix.Scale(size, 4))
    black = mat("gunblack", "#1a1c20", 0.42, 0.75, wear=0.3)
    steel = mat("gunsteel", "#5c6168", 0.32, 0.95, wear=0.35)
    rubber = mat("gunrubber", "#121316", 0.75)
    skin = mat("gun_" + camo, "#ffffff", 0.3, 0.2, camo=camo, tile=0.62, glow=glow, coat=0.5) if camo else black
    b = lambda s, at, m=black, rot=(0, 0, 0), bev=0.022, **k: box(s, m, g, at, rot, bev, seg=2, **k)
    b((0.24, 1.12, 0.36), (0, 0.38, 0.17), skin)                    # lower
    b((0.22, 1.34, 0.2), (0, 0.46, 0.43), skin)                     # upper
    b((0.25, 0.5, 0.13), (0, 0.62, 0.43), steel, bev=0.015)         # port
    b((0.3, 1.36, 0.3), (0, 1.76, 0.42), skin, bev=0.05)            # handguard
    for i in range(6):
        for x in (-0.152, 0.152):
            b((0.02, 0.13, 0.09), (x, 1.24 + i * 0.21, 0.42), rubber, bev=0.006)
    for i in range(20):                                             # top rail
        b((0.13, 0.06, 0.05), (0, -0.12 + i * 0.13, 0.575), black, bev=0.006)
    cyl(0.055, 0.95, steel, g, (0, 2.82, 0.42), (90, 0, 0), 0.008, n=20)
    cyl(0.1, 0.36, black, g, (0, 3.3, 0.42), (90, 0, 0), 0.02, n=20)
    for i in range(3):
        cyl(0.106, 0.03, steel, g, (0, 3.2 + i * 0.1, 0.42), (90, 0, 0), 0.004, n=20)
    b((0.09, 0.14, 0.3), (0, 2.38, 0.66), black, bev=0.015)         # front sight
    b((0.17, 0.4, 0.5), (0, 0.76, -0.2), skin, (-8, 0, 0))          # magazine
    b((0.165, 0.39, 0.42), (0, 0.86, -0.6), skin, (-20, 0, 0))
    b((0.19, 0.42, 0.07), (0, 0.93, -0.81), rubber, (-20, 0, 0))
    b((0.19, 0.27, 0.62), (0, -0.1, -0.24), rubber, (20, 0, 0), 0.05)
    b((0.05, 0.36, 0.04), (0, 0.24, -0.12), black, bev=0.01)        # guard
    b((0.04, 0.05, 0.16), (0, 0.18, -0.02), steel, (-12, 0, 0), 0.01)
    cyl(0.085, 0.75, black, g, (0, -0.5, 0.36), (90, 0, 0), 0.01, n=20)
    b((0.22, 0.7, 0.3), (0, -0.74, 0.33), skin, bev=0.04)           # stock
    b((0.2, 0.3, 0.42), (0, -0.92, 0.06), skin, (24, 0, 0), 0.04)
    b((0.24, 0.08, 0.72), (0, -1.12, 0.16), rubber, bev=0.03)
    b((0.12, 0.13, 0.5), (0, 1.62, 0.08), rubber, (10, 0, 0), 0.04)  # foregrip
    if optic:
        b((0.2, 0.55, 0.1), (0, 0.42, 0.65), black)
        b((0.32, 0.5, 0.36), (0, 0.42, 0.86), black, bev=0.05)
        b((0.22, 0.02, 0.24), (0, 0.68, 0.87), mat("lens", "#0a1a22", 0.08, 0.0, emit="#48d6ff", strength=2.6), bev=0.01)
        b((0.22, 0.02, 0.24), (0, 0.16, 0.87), mat("lens"), bev=0.01)
        cyl(0.07, 0.08, steel, g, (0.18, 0.42, 0.88), (0, 90, 0), 0.01, n=16)
    b((0.1, 0.34, 0.12), (-0.2, 2.05, 0.42), black, bev=0.02)       # light
    return g


# ---------------------------------------------------------------- a body
class Body:
    """Six blocks, as Roblox's are. arm and leg: aimed with `reach`, `swing`."""

    def __init__(self, at=(0, 0, 0), yaw=0.0, lean=0.0, size=1.0, sit=0.0, roll=0.0):
        self.root = empty(None, at, (0, 0, yaw))
        self.root.scale = (size,) * 3
        self.torso = empty(self.root, (0, 0, 3 - sit), (lean, roll, 0))
        self.neck = empty(self.torso, (0, 0, 1))
        self.arms = {-1: empty(self.torso, (-1.5, 0, 0.5)), 1: empty(self.torso, (1.5, 0, 0.5))}
        self.legs = {-1: empty(self.torso, (-0.5, 0, -1)), 1: empty(self.torso, (0.5, 0, -1))}
        self.legs_free = lean

    def look(self, pitch=0.0, yaw=0.0, roll=0.0):
        self.neck.matrix_basis = Matrix.Translation((0, 0, 1)) @ Euler(rad(pitch, roll, yaw)).to_matrix().to_4x4()

    def reach(self, side, target, shift=(0, 0, 0)):
        """The hand toward a point of the torso's space."""
        s = Vector((1.5 * side, 0, 0.5)) + Vector(shift)
        d = (Vector(target) - s).normalized()
        q = d.to_track_quat("-Z", "Y")
        self.arms[side].matrix_basis = Matrix.Translation(s) @ q.to_matrix().to_4x4()

    def swing(self, side, fwd=0.0, out=0.0):
        self.legs[side].matrix_basis = Matrix.Translation((0.5 * side, 0, -1)) @ Euler(rad(-self.legs_free - fwd, -out * side, 0)).to_matrix().to_4x4()

    def hold(self, right, left, up=(0, 0, 1), **k):
        """A rifle from the right hand to the left, both reaching for it."""
        r, l = Vector(right), Vector(left)
        f = (l - r).normalized()
        x = f.cross(Vector(up)).normalized()
        z = x.cross(f)
        m = Matrix((x, f, z)).transposed().to_4x4()
        self.reach(-1, r)
        self.reach(1, l)
        return rifle(self.torso, Matrix.Translation(r - z * -0.12) @ m, **k)


def soldier(at, yaw=0.0, coat="arctic", vest="#36414f", scarf="#e8641c", glass="#ff8a2a", helmet="#cfd8e2", lean=0.0, size=1.0, pack=True, tint="#dfe8f2",
            goggles="on", roll=0.0, seed=1, gloves="#3b424c", head="helmet"):
    B = Body(at, yaw, lean, size, roll=roll)
    cloth = mat("coat_%s_%s" % (coat, tint), tint, 0.85, camo=coat, tile=2.3, bump=0.25, bump_scale=14, sheen=0.3)
    plate = mat("vest" + vest, vest, 0.8, bump=0.35, bump_scale=60, wear=0.25)
    dark = mat("dark", "#1b1e23", 0.7, bump=0.2, bump_scale=50, wear=0.2)
    glove = mat("glove" + gloves, gloves, 0.65, bump=0.3, bump_scale=40, wear=0.25)
    boot = mat("boot", "#1f1d1c", 0.5, bump=0.15, wear=0.3)
    knit = mat("knit", "#23272e", 0.95, bump=0.6, bump_scale=70, sheen=0.4)
    shell = mat("helmet" + helmet, helmet, 0.55, camo=coat, tile=1.7, bump=0.08, wear=0.2)
    # Torso, its vest and pouches.
    box((2, 1, 2), cloth, B.torso, bevel=0.09)
    box((2.1, 1.16, 1.42), plate, B.torso, (0, 0, 0.14), bevel=0.09)
    box((1.5, 0.14, 0.62), plate, B.torso, (0, -0.62, 0.48), bevel=0.05)
    for z in (0.32, 0.5, 0.68):
        box((1.42, 0.03, 0.06), dark, B.torso, (0, -0.705, z), bevel=0.008)
    for i, x in enumerate((-0.62, 0, 0.62)):
        box((0.5, 0.3, 0.62), plate, B.torso, (x, -0.7, -0.24), bevel=0.05)
        box((0.52, 0.32, 0.2), dark, B.torso, (x, -0.71, 0.0), bevel=0.04)
        box((0.1, 0.03, 0.16), mat("tab" + scarf, scarf, 0.7), B.torso, (x, -0.88, -0.05), bevel=0.008)
    for x in (-0.68, 0.68):
        box((0.42, 1.24, 0.12), dark, B.torso, (x, 0, 0.98), bevel=0.04)
    box((0.3, 0.2, 0.52), dark, B.torso, (0.82, -0.68, 0.62), bevel=0.04)       # radio
    cyl(0.025, 1.0, dark, B.torso, (0.9, -0.62, 1.2), (4, 6, 0), 0.004, n=10)
    box((2.08, 1.08, 0.2), dark, B.torso, (0, 0, -0.82), bevel=0.04)            # belt
    box((0.34, 0.1, 0.24), mat("buckle", "#8a9099", 0.35, 0.9), B.torso, (0, -0.55, -0.82), bevel=0.03)
    if pack:
        box((1.6, 0.8, 1.7), plate, B.torso, (0, 0.95, 0.2), bevel=0.14)
        cyl(0.3, 1.9, cloth, B.torso, (0, 0.95, 1.25), (0, 90, 0), 0.08)
    # Arms and legs.
    for s in (-1, 1):
        a, g = B.arms[s], B.legs[s]
        box((1, 1, 2), cloth, a, (0, 0, -0.5), bevel=0.09)
        box((1.07, 1.07, 0.62), glove, a, (0, 0, -1.2), bevel=0.1)
        box((1.09, 1.09, 0.12), dark, a, (0, 0, -0.86), bevel=0.03)
        box((1.08, 1.08, 0.34), plate, a, (0, 0, 0.3), bevel=0.1)
        if s == 1:
            box((0.04, 0.5, 0.36), mat("tab" + scarf, scarf, 0.7), a, (0.52, 0, -0.12), bevel=0.01)
        box((1, 1, 2), cloth, g, (0, 0, -1), bevel=0.09)
        box((1.08, 1.12, 0.62), boot, g, (0, -0.03, -1.7), bevel=0.09)
        box((1.12, 1.18, 0.14), dark, g, (0, -0.04, -1.95), bevel=0.03)
        box((0.82, 0.22, 0.6), dark, g, (0, -0.5, -0.82), bevel=0.08)
        box((1.06, 1.06, 0.1), dark, g, (0, 0, -0.35), bevel=0.02)
        if s == -1:
            box((0.24, 0.5, 0.72), dark, g, (-0.58, 0, -0.55), bevel=0.05)
    # Head: a knitted mask, goggles, helmet, ear cups.
    h = empty(B.neck, (0, 0, 0.6))
    cyl(0.6, 1.2, knit, h, bevel=0.2, seg=5)
    ring(0.6, 0.24, mat("scarf" + scarf, scarf, 0.95, bump=0.7, bump_scale=26, sheen=0.5, wear=0.2), B.neck, (0, 0.02, 0.1), (6, 0, 0), (1.18, 0.98, 0.85), 0.45, seed)
    box((0.42, 0.14, 0.6), mat("scarf" + scarf), B.torso, (0.34, -0.72, 0.86), (8, 14, 0), 0.05)
    ball((0.78, 0.82, 0.78), shell, h, (0, 0.02, 0.16), cut=0.08)
    ring(0.785, 0.05, dark, h, (0, 0.02, 0.24), (0, 0, 0), (1, 1.045, 1))
    if head == "gasmask":
        hide = mat("mask", "#3c3a30", 0.55, bump=0.25, wear=0.35)
        ball((0.6, 0.56, 0.6), hide, h, (0, -0.2, -0.12))
        for s in (-1, 1):
            cyl(0.235, 0.12, mat("maskrim", "#8b8478", 0.3, 0.9), h, (0.265 * s, -0.7, 0.07), (90, 0, 16 * s), 0.03)
            cyl(0.18, 0.135, mat("lens" + glass, "#0c0d10", 0.05, 0.1, emit=glass, strength=5.0), h, (0.265 * s, -0.705, 0.07), (90, 0, 16 * s), 0.02)
        cyl(0.2, 0.3, hide, h, (0, -0.8, -0.3), (70, 0, 0), 0.04)
        cyl(0.24, 0.3, mat("can", "#59604e", 0.45, 0.6, wear=0.4), h, (0, -0.98, -0.4), (70, 0, 0), 0.04)
        for i in range(3):
            cyl(0.245, 0.03, dark, h, (0, -0.93 - i * 0.05, -0.38 - i * 0.02), (70, 0, 0), 0.008)
        B.head = h
        return B
    for s in (-1, 1):
        cyl(0.33, 0.24, dark, h, (0.7 * s, 0.04, -0.06), (0, 90, 0), 0.06)
        cyl(0.2, 0.28, plate, h, (0.7 * s, 0.04, -0.06), (0, 90, 0), 0.04)
        box((0.07, 0.72, 0.14), dark, h, (0.77 * s, 0.05, 0.42), bevel=0.02)
    cyl(0.03, 0.55, dark, h, (0.62, -0.42, -0.24), (62, 0, 40), 0.005, n=10)
    box((0.3, 0.1, 0.26), dark, h, (0, -0.76, 0.52), (-16, 0, 0), 0.03)
    box((0.2, 0.16, 0.12), mat("buckle"), h, (0, -0.82, 0.56), (-16, 0, 0), 0.02)
    z0, z1 = (-0.16, 0.26) if goggles == "on" else (0.4, 0.8)
    r = 0.61 if goggles == "on" else 0.74
    band(r, z0, z1, 66, 0.15, dark, h, bevel=0.05, sag=0.12)
    band(r + 0.1, z0 + 0.07, z1 - 0.07, 57, 0.08, visor(glass), h, bevel=0.03, sag=0.12, uv=True)
    B.head = h
    return B


def visor(glass):
    """A goggle's glass: dark, with the horizon burning in it."""
    k = "visor" + glass
    if k in _mats:
        return _mats[k]
    m = mat(k, "#0b0d12", 0.06, 0.2, coat=1.0)
    n, l = m.node_tree.nodes, m.node_tree.links
    p = n["Principled BSDF"]
    uv = n.new("ShaderNodeUVMap")
    s = n.new("ShaderNodeSeparateXYZ")
    l.new(uv.outputs[0], s.inputs[0])
    rp = n.new("ShaderNodeValToRGB")
    e = rp.color_ramp.elements
    c = lin(glass)
    e[0].position, e[0].color = 0.0, (c[0] * 0.10, c[1] * 0.06, c[2] * 0.05, 1)
    e[1].position, e[1].color = 1.0, (c[0] * 0.06, c[1] * 0.07, c[2] * 0.12, 1)
    for pos, k2 in ((0.36, 0.55), (0.5, 1.5), (0.56, 0.35)):
        q = e.new(pos)
        q.color = (c[0] * k2, c[1] * k2, c[2] * k2, 1)
    l.new(s.outputs[1], rp.inputs[0])
    l.new(rp.outputs[0], p.inputs["Emission Color"])
    p.inputs["Emission Strength"].default_value = 3.2
    return m


# ---------------------------------------------------------------- the dead
def face(name, eyes, strength):
    k = "face_" + name
    if k in _mats:
        return _mats[k]
    m = bpy.data.materials.new(k)
    m.use_nodes = True
    n, l = m.node_tree.nodes, m.node_tree.links
    p, out = n["Principled BSDF"], n["Material Output"]
    im = n.new("ShaderNodeTexImage")
    im.image, im.extension = image(os.path.join(FACES, name + ".png")), "CLIP"
    l.new(im.outputs[0], p.inputs["Base Color"])
    p.inputs["Roughness"].default_value = 0.8
    # What burns in it: bright, and of the eyes' colour (not its teeth).
    hsv = n.new("ShaderNodeSeparateColor")
    hsv.mode = "HSV"
    l.new(im.outputs[0], hsv.inputs[0])
    uv = n.new("ShaderNodeUVMap")
    l.new(uv.outputs[0], im.inputs[0])
    xyz = n.new("ShaderNodeSeparateXYZ")
    l.new(uv.outputs[0], xyz.inputs[0])

    def math_(op, a, b):
        x = n.new("ShaderNodeMath")
        x.operation = op
        for i, v in enumerate((a, b)):
            if hasattr(v, "links"):
                l.new(v, x.inputs[i])
            else:
                x.inputs[i].default_value = v
        return x.outputs[0]
    high = math_("GREATER_THAN", xyz.outputs[1], 0.52)
    lit = math_("POWER", math_("MULTIPLY", hsv.outputs[2], im.outputs[1]), 3.0)
    l.new(math_("MULTIPLY", math_("MULTIPLY", lit, high), strength), p.inputs["Emission Strength"])
    p.inputs["Emission Color"].default_value = lin(eyes) + (1,)
    tr, mx = n.new("ShaderNodeBsdfTransparent"), n.new("ShaderNodeMixShader")
    l.new(im.outputs[1], mx.inputs[0])
    l.new(tr.outputs[0], mx.inputs[1])
    l.new(p.outputs[0], mx.inputs[2])
    l.new(mx.outputs[0], out.inputs[0])
    _mats[k] = m
    return m


def dead(at, yaw=0.0, seed=1, ice=False, reach=None, size=1.0, eyes=26.0, lean=None):
    q = random.Random(seed)
    B = Body(at, yaw, lean if lean is not None else q.uniform(6, 20), size, roll=q.uniform(-8, 8))
    flesh = mat("flesh_ice", "#86a4b4", 0.6, wear=0.45, bump=0.3) if ice else mat("flesh%d" % (seed % 3), ("#7f8a68", "#8b8f74", "#6f7f6a")[seed % 3], 0.75, wear=0.45, bump=0.35)
    c = ("#4a4a40", "#54422f", "#39444c", "#5a3f34", "#3f4a3a")[seed % 5]
    coat = mat("rag" + c, c, 0.95, wear=0.55, bump=0.7, bump_scale=12)
    legs = mat("ragleg", "#2f3034", 0.95, wear=0.5, bump=0.6, bump_scale=12)
    box((2, 1, 2), coat, B.torso, bevel=0.08)
    box((0.5, 0.06, 1.5), flesh, B.torso, (0, -0.5, 0.2), (0, q.uniform(-6, 6), 0), 0.02)
    for i in range(6):
        x = -0.85 + i * 0.34
        box((0.32, 1.04, q.uniform(0.25, 0.75)), coat, B.torso, (x, 0, -1.1), (0, q.uniform(-7, 7), 0), 0.03)
    for s in (-1, 1):
        a, g = B.arms[s], B.legs[s]
        cut = q.uniform(0.9, 1.5)
        box((1, 1, 2), flesh, a, (0, 0, -0.5), bevel=0.08)
        box((1.07, 1.07, cut), coat, a, (0, 0, 0.53 - cut / 2), bevel=0.07)
        for i in range(3):
            box((0.3, 1.08, 0.35), coat, a, (-0.34 + i * 0.34, 0, 0.45 - cut), (0, q.uniform(-14, 14), 0), 0.03)
        box((1, 1, 2), legs, g, (0, 0, -1), bevel=0.08)
        box((1.05, 1.08, 0.5), mat("boot", "#1f1d1c", 0.5, bump=0.15, wear=0.3), g, (0, -0.02, -1.74), bevel=0.08)
        B.swing(s, q.uniform(-24, 24), q.uniform(0, 5))
    r = reach or (q.uniform(0.2, 1.0), q.uniform(0.2, 1.0))
    for s, up in ((-1, r[0]), (1, r[1])):
        B.reach(s, (1.5 * s + q.uniform(-0.3, 0.3), -1.4, 0.5 + (up - 0.7) * 2.2))
    B.look(q.uniform(-14, 4), q.uniform(-16, 16), q.uniform(-16, 16))
    h = empty(B.neck, (0, 0, 0.6))
    cyl(0.6, 1.2, flesh, h, bevel=0.2, seg=5)
    band(0.602, -0.6, 0.6, 62, 0.004, face("zombieface2_ice" if ice else "zombieface2", "#4db4ff" if ice else "#ffa21f", eyes), h, bevel=0, uv=True)
    B.head = h
    return B


# ---------------------------------------------------------------- ice, snow
def ice(name="ice", deep="#0f5fc0", pale="#cfefff", glow=0.25):
    if name in _mats:
        return _mats[name]
    m = mat(name, pale, 0.12, 0.0, coat=0.8)
    n, l = m.node_tree.nodes, m.node_tree.links
    p = n["Principled BSDF"]
    # Pale on the edges and up high, deep blue where one looks into it.
    lw = n.new("ShaderNodeLayerWeight")
    lw.inputs[0].default_value = 0.42
    geo = n.new("ShaderNodeNewGeometry")
    rnd = n.new("ShaderNodeTexWhiteNoise")
    l.new(geo.outputs["True Normal"], rnd.inputs[0])
    ad = n.new("ShaderNodeMath")
    ad.operation = "MULTIPLY_ADD"
    ad.inputs[1].default_value = 0.6
    l.new(rnd.outputs[0], ad.inputs[0])
    l.new(lw.outputs[1], ad.inputs[2])
    rp = n.new("ShaderNodeValToRGB")
    e = rp.color_ramp.elements
    d, c = lin(deep), lin(pale)
    e[0].position, e[0].color = 0.1, tuple(v * 0.35 for v in d) + (1,)
    e[1].position, e[1].color = 1.0, c + (1,)
    q = e.new(0.5)
    q.color = d + (1,)
    q = e.new(0.78)
    q.color = lin("#4fb4f4") + (1,)
    l.new(ad.outputs[0], rp.inputs[0])
    l.new(rp.outputs[0], p.inputs["Base Color"])
    l.new(rp.outputs[0], p.inputs["Emission Color"])
    p.inputs["Emission Strength"].default_value = glow
    return m


def shard(at, length, width, tilt=(0, 0), seed=0, m=None, n=6):
    """A crystal out of the ground at `at`: tilt (along x, along y), degrees."""
    q = random.Random(seed)
    bm = bmesh.new()
    rows = []
    for z, r in ((-0.12, 0.75), (q.uniform(0.18, 0.3), 1.0), (q.uniform(0.55, 0.7), q.uniform(0.5, 0.66))):
        row = []
        for i in range(n):
            a = (i + q.uniform(-0.28, 0.28)) / n * math.tau
            rr = r * q.uniform(0.75, 1.15) * width
            row.append(bm.verts.new((math.cos(a) * rr, math.sin(a) * rr, (z + q.uniform(-0.05, 0.05)) * length)))
        rows.append(row)
    tip = bm.verts.new((q.uniform(-0.3, 0.3) * width, q.uniform(-0.3, 0.3) * width, length))
    for a, b in zip(rows, rows[1:]):
        for i in range(n):
            j = (i + 1) % n
            if q.random() < 0.5:
                bm.faces.new((a[i], a[j], b[j]))
                bm.faces.new((a[i], b[j], b[i]))
            else:
                bm.faces.new((a[i], a[j], b[i]))
                bm.faces.new((a[j], b[j], b[i]))
    for i in range(n):
        bm.faces.new((rows[-1][i], rows[-1][(i + 1) % n], tip))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return add(bm, m or ice(), None, at, (-tilt[1], tilt[0], q.uniform(0, 360)), 0)


def shards(at, count, spread, tall, seed=0, m=None, lean=22, away=None):
    """A burst of them, leaning out from its middle (or `away` from a point)."""
    q = random.Random(seed)
    for i in range(count):
        a, d = q.uniform(0, math.tau), spread * math.sqrt(q.random())
        x, y = math.cos(a) * d, math.sin(a) * d
        k = d / max(spread, 0.01)
        h = tall * q.uniform(0.5, 1.0) * (1.15 - 0.6 * k)
        shard((at[0] + x, at[1] + y, at[2]), h, h * q.uniform(0.09, 0.16), (math.cos(a) * lean * k + q.uniform(-7, 7), math.sin(a) * lean * k + q.uniform(-7, 7)), q.randrange(1 << 30), m)


def ground(size=120, cells=220, rough=0.5, seed=0, slope=None, color="#dcecfb"):
    bm = bmesh.new()
    bmesh.ops.create_grid(bm, x_segments=cells, y_segments=cells, size=size / 2)
    for v in bm.verts:
        p = v.co
        z = noise.noise(Vector((p.x * 0.07 + seed, p.y * 0.07, 0))) * 1.6 + noise.noise(Vector((p.x * 0.3, p.y * 0.3 + seed, 4))) * 0.35 + noise.noise(Vector((p.x * 1.3, p.y * 1.3, 9))) * 0.07
        v.co.z = z * rough + (slope(p.x, p.y) if slope else 0)
    m = mat("snow" + color, color, 0.62, bump=0.35, bump_scale=5)
    p = m.node_tree.nodes["Principled BSDF"]
    p.inputs["Subsurface Weight"].default_value = 0.25
    p.inputs["Subsurface Radius"].default_value = (0.3, 0.6, 1.0)
    return add(bm, m, None, smooth=True)


# ---------------------------------------------------------------- light, camera
def area(at, to, size, power, color="#ffffff"):
    d = bpy.data.lights.new("a", "AREA")
    d.energy, d.size, d.color = power, size, lin(color)
    o = bpy.data.objects.new("a", d)
    bpy.context.scene.collection.objects.link(o)
    o.location = at
    o.rotation_euler = (Vector(to) - Vector(at)).to_track_quat("-Z", "Y").to_euler()
    return o


def spot(at, to, angle, power, color="#ffffff", soft=0.6):
    d = bpy.data.lights.new("s", "SPOT")
    d.energy, d.spot_size, d.color, d.shadow_soft_size = power, math.radians(angle), lin(color), soft
    o = bpy.data.objects.new("s", d)
    bpy.context.scene.collection.objects.link(o)
    o.location = at
    o.rotation_euler = (Vector(to) - Vector(at)).to_track_quat("-Z", "Y").to_euler()
    return o


def sun(rot, power, color="#ffffff", soft=2.0):
    d = bpy.data.lights.new("sun", "SUN")
    d.energy, d.color, d.angle = power, lin(color), math.radians(soft)
    o = bpy.data.objects.new("sun", d)
    bpy.context.scene.collection.objects.link(o)
    o.rotation_euler = rad(*rot)
    return o


def world(color="#24405f", strength=0.35):
    w = bpy.data.worlds.new("w")
    bpy.context.scene.world = w
    w.use_nodes = True
    b = w.node_tree.nodes["Background"]
    b.inputs[0].default_value, b.inputs[1].default_value = lin(color) + (1,), strength


def camera(at, to, lens=50, blur=None, focus=None, roll=0.0):
    d = bpy.data.cameras.new("c")
    d.lens, d.clip_end = lens, 2000
    o = bpy.data.objects.new("c", d)
    bpy.context.scene.collection.objects.link(o)
    o.location = at
    q = (Vector(to) - Vector(at)).to_track_quat("-Z", "Y")
    o.rotation_euler = (q.to_matrix() @ Matrix.Rotation(math.radians(roll), 3, "Z")).to_euler()
    if blur:
        d.dof.use_dof, d.dof.aperture_fstop = True, blur
        d.dof.focus_distance = focus or (Vector(to) - Vector(at)).length
    bpy.context.scene.camera = o
    return o


def clear():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    _mats.clear()
    _imgs.clear()


def render(w, h, samples, path):
    """(colour, premultiplied, with its cover; how far off each pixel is), both
    in linear light, top row first."""
    s = bpy.context.scene
    s.render.engine, s.cycles.device = "CYCLES", "CPU"
    s.cycles.samples, s.cycles.use_denoising, s.cycles.max_bounces = samples, True, 5
    s.cycles.use_adaptive_sampling, s.cycles.adaptive_threshold = True, 0.03
    s.render.resolution_x, s.render.resolution_y, s.render.resolution_percentage = w, h, 100
    s.render.film_transparent = True
    s.view_settings.view_transform = "Standard"
    f = s.render.image_settings
    f.file_format, f.color_mode, f.color_depth = "OPEN_EXR", "RGBA", "32"

    def shot(name):
        s.render.filepath = path + name + ".exr"
        bpy.ops.render.render(write_still=True)
        im = bpy.data.images.load(s.render.filepath)
        a = np.empty(w * h * 4, np.float32)
        im.pixels.foreach_get(a)
        bpy.data.images.remove(im)
        os.remove(s.render.filepath)
        return a.reshape(h, w, 4)[::-1].copy()
    col = shot("c")
    m = bpy.data.materials.new("depth")
    m.use_nodes = True
    n, l = m.node_tree.nodes, m.node_tree.links
    cam, em, div = n.new("ShaderNodeCameraData"), n.new("ShaderNodeEmission"), n.new("ShaderNodeMath")
    div.operation, div.inputs[1].default_value = "DIVIDE", 100.0
    l.new(cam.outputs["View Z Depth"], div.inputs[0])
    l.new(div.outputs[0], em.inputs["Strength"])
    l.new(em.outputs[0], n["Material Output"].inputs[0])
    bpy.context.view_layer.material_override = m
    s.cycles.samples, s.cycles.use_denoising, s.cycles.max_bounces = 8, False, 0
    dep = shot("d")
    bpy.context.view_layer.material_override = None
    a = np.maximum(dep[..., 3], 1e-4)
    return col, np.where(dep[..., 3] > 0.01, dep[..., 0] / a * 100, 1e4)
