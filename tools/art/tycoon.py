"""tools/art/tycoon.py: the ice works' own pictures (the Tycoon pack): its instrument
for the corner, and what the menu is made of.

    FONT=Oswald-SemiBold.ttf python3 tools/art/tycoon.py [--draft] [--only dial|menu] [folder]

writes assets/tycoon/dial.png and menu.png (drafts into <folder>) and where each piece is
into Packs/Tycoon/Systems/Tycoon/Look.luau. Wants what steel.py wants: Blender as a
package (bpy), numpy, scipy, Pillow, and Oswald. A minute or two; a draft, seconds.

Upload both (Studio: View > Asset Manager > Bulk Import) and put their ids in Look.luau:
dial.png's in DIAL.sheet, menu.png's in MENU.sheet.

    dial   laid out as steel.png is (tools/art/steel.py, whose shape it is), of timber and
           brass with snow on it; besides: a chunk of ice for the slot, and three icons
    menu   a plank for a line and one with the light on it, the frame round the card, the
           name in ice, and the icons"""
import math
import os
import random
import sys

import numpy as np
from PIL import Image, ImageDraw

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path[:0] = [HERE, os.path.join(HERE, "key")]
import steel as S                              # noqa: E402
import holo as H                               # noqa: E402

ROOT = S.ROOT
LUA = os.path.join(ROOT, "src/ServerStorage/Packs/Tycoon/Systems/Tycoon/Look.luau")
line, disc, pts, AK, box = H.line, H.disc, H.pts, H.AK, H.box


# ---------------------------------------------------------------- what it is made of
def timber(K, name, dark, light, plank=0.0, long=False):
    """Planed boards: the grain along x, a gap between two every `plank`."""
    m = K.mat(name, light, 0.62, 0.0, bump=0.0)
    n, l = m.node_tree.nodes, m.node_tree.links
    p = n["Principled BSDF"]
    tc = n.new("ShaderNodeNewGeometry")
    sep = n.new("ShaderNodeSeparateXYZ")
    l.new(tc.outputs["Position"], sep.inputs[0])

    def sum_(op, a, b=0.0, c=None):
        q = n.new("ShaderNodeMath")
        q.operation = op
        for i, v in enumerate((a, b, c)):
            if v is None:
                continue
            if isinstance(v, (int, float)):
                q.inputs[i].default_value = v
            else:
                l.new(v, q.inputs[i])
        return q.outputs[0]
    row = sum_("DIVIDE", sep.outputs[2], plank or 100.0)
    which = sum_("FLOOR", row)
    at = n.new("ShaderNodeCombineXYZ")
    # (Each board from another place in the tree.)
    l.new(sum_("MULTIPLY_ADD", which, 7.3, sum_("MULTIPLY", sep.outputs[0], 0.35)), at.inputs[0])
    l.new(sep.outputs[1], at.inputs[1])
    l.new(sum_("MULTIPLY", sep.outputs[2], 5.0), at.inputs[2])
    grain = n.new("ShaderNodeTexNoise")
    grain.inputs["Scale"].default_value, grain.inputs["Detail"].default_value, grain.inputs["Distortion"].default_value = 1.7, 9, 1.6
    l.new(at.outputs[0], grain.inputs["Vector"])
    fine = n.new("ShaderNodeTexNoise")
    fine.inputs["Scale"].default_value, fine.inputs["Detail"].default_value = 9, 6
    l.new(at.outputs[0], fine.inputs["Vector"])
    tone = sum_("ADD", sum_("MULTIPLY", grain.outputs[0], 0.75), sum_("MULTIPLY", fine.outputs[0], 0.35))
    each = n.new("ShaderNodeTexWhiteNoise")
    each.noise_dimensions = "1D"
    l.new(which, each.inputs["W"])
    tone = sum_("ADD", tone, sum_("MULTIPLY", each.outputs[0], 0.16 if plank else 0.0))
    ramp = n.new("ShaderNodeValToRGB")
    e = ramp.color_ramp.elements
    e[0].position, e[0].color = 0.40, K.lin(dark) + (1,)
    e[1].position, e[1].color = 0.78, K.lin(light) + (1,)
    l.new(tone, ramp.inputs[0])
    out = ramp.outputs[0]
    if plank:
        part = sum_("FRACT", row)
        gap = sum_("MINIMUM", part, sum_("SUBTRACT", 1.0, part))
        shut = n.new("ShaderNodeMapRange")
        shut.inputs[1].default_value, shut.inputs[2].default_value = 0.018, 0.055
        l.new(gap, shut.inputs[0])
        mix = n.new("ShaderNodeMix")
        mix.data_type, mix.blend_type = "RGBA", "MULTIPLY"
        mix.inputs[0].default_value = 1.0
        l.new(out, mix.inputs[6])
        grey = n.new("ShaderNodeCombineColor")
        for i in range(3):
            l.new(sum_("MULTIPLY_ADD", shut.outputs[0], 0.88, 0.12), grey.inputs[i])
        l.new(grey.outputs[0], mix.inputs[7])
        out = mix.outputs[2]
    l.new(out, p.inputs["Base Color"])
    b = n.new("ShaderNodeBump")
    b.inputs["Strength"].default_value, b.inputs["Distance"].default_value = 0.35, 0.02
    l.new(tone, b.inputs["Height"])
    l.new(b.outputs[0], p.inputs["Normal"])
    return m


def snow(K):
    return K.mat("ty snow", "#eef6fd", 0.75, bump=0.6, bump_scale=9)


# ---------------------------------------------------------------- the instrument
def of(K, paint):
    return {
        "case": timber(K, "ty case", "#33200f", "#8a5a30", 0.58),
        "key": paint("ty key", "#123d5e", "#b9d6e6", 0.35, 0.9),
        "steel": K.mat("ty steel", "#7f8b95", 0.32, 1.0, wear=0.5, bump=0.08, bump_scale=40),
        "dark": K.mat("ty dark", "#1a222a", 0.5, 0.7, wear=0.3),
        "brass": K.mat("ty brass", "#c08a42", 0.26, 1.0, wear=0.4),
        "well": K.mat("ty well", "#050a10", 0.8),
        "glass": K.mat("ty jewel", "#06141f", 0.10, 0.0, coat=1.0),
    }


def more(K, px):
    """Snow on what faces up, icicles under what does not, and ropes."""
    from dial import drift, icicles, tube
    white, pale = snow(K), K.ice("ty icicle", "#3f9be0", "#eefaff", 0.12)
    x0, y0, x1, y1 = S.BOX
    top = lambda x, y=y0: px(x, y, 0.42)                       # noqa: E731
    drift(white, None, [top(x0 + 34), top(160, y0 - 3), top(300, y0)], 0.115, 3)
    drift(white, None, [top(356, y0), top(470, y0 - 3), top(536, y0)], 0.10, 8)
    cx, _, cz = px(*S.C)
    r = S.R_OUT / 100 - 0.03
    arc = lambda a, b, n: [(cx + math.cos(math.radians(a + (b - a) * i / n)) * r, 0.20, cz + math.sin(math.radians(a + (b - a) * i / n)) * r) for i in range(n + 1)]   # noqa: E731
    drift(white, None, arc(138, 103, 8), 0.115, 5)
    drift(white, None, arc(78, 40, 8), 0.10, 6)
    # (Off the box's foot, and the ring's.)
    at = lambda x, y: px(x, y, 0.30)                           # noqa: E731
    icicles(pale, None, [at(74, y1 - 2) + (0.62,), at(150, y1 - 2) + (0.36,), at(262, y1 - 2) + (0.80,), at(330, y1 - 2) + (0.42,), at(442, y1 - 2) + (0.56,), at(505, y1 - 2) + (0.34,)], 4)
    icicles(pale, None, [(cx + math.cos(math.radians(a)) * (r - 0.05), 0.25, cz + math.sin(math.radians(a)) * (r - 0.05)) + (t,) for a, t in ((236, 0.34), (256, 0.40), (288, 0.30), (309, 0.42))], 9)
    # The straps are lashed on.
    hemp = K.mat("ty rope", "#b89a6a", 0.85, bump=0.5, bump_scale=70)
    for y in (150, 420):
        for i in range(4):
            x = 541 + i * 5
            tube([px(x, y - 13, 0.1), px(x, y - 12, -0.24), px(x + 1, y + 12, -0.24), px(x + 1, y + 13, 0.1)], 0.026, hemp, None)


def chunk():
    """A block of it, near white: the slot gives it its colour."""
    n = 64
    im, d = S.canvas(n, n)
    u = S.UP
    p = {k: (x * u, y * u) for k, (x, y) in {
        "a": (8, 20), "b": (26, 7), "c": (50, 9), "d": (58, 24), "e": (55, 48), "f": (38, 59), "g": (13, 54), "h": (6, 38), "m": (34, 25), "n": (30, 44)}.items()}
    for shape, v in (("abcm", 255), ("cdm", 226), ("dem", 190), ("efnm", 158), ("fgn", 140), ("ghn", 172), ("ahnm", 208)):
        d.polygon([p[c] for c in shape], fill=(v, v, v, 235))
    for a, b in ("ab", "bc", "cd", "am", "cm", "dm", "mn", "hn", "fn"):
        d.line([p[a], p[b]], fill=(255, 255, 255, 255), width=int(1.5 * u))
    d.line([p[c] for c in "defgha"], fill=(20, 34, 48, 150), width=int(1.6 * u), joint="curve")
    d.polygon([(16 * u, 21 * u), (28 * u, 12 * u), (33 * u, 13 * u), (20 * u, 24 * u)], fill=(255, 255, 255, 255))
    return S.small(im, n, n)


# ---------------------------------------------------------------- icons
def home(d):
    d.polygon(pts([(128, 26), (232, 122), (214, 142), (128, 62), (42, 142), (24, 122)]), fill=255)
    d.polygon(pts([(128, 84), (196, 146), (196, 226), (60, 226), (60, 146)]), fill=255)
    box(d, 108, 160, 148, 226, 0)
    box(d, 168, 40, 192, 84)


def tip(d):
    """Put down: a block, and the way it goes."""
    d.polygon(pts([(88, 24), (168, 24), (168, 88), (88, 88)]), fill=255)
    d.polygon(pts([(100, 36), (128, 36), (100, 60)]), fill=0)
    line(d, [(128, 104), (128, 162)], 17)
    line(d, [(92, 134), (128, 170), (164, 134)], 17)
    line(d, [(30, 214), (226, 214)], 17)
    for x in (30, 226):
        line(d, [(x, 214), (x, 186)], 17)


def store(d):
    """A shop's awning, and its door."""
    d.polygon(pts([(48, 36), (208, 36), (234, 104), (22, 104)]), fill=255)
    for x in (84, 128, 172):
        k = (x - 128) / 44
        d.polygon(pts([(x - 3 - 0 * k, 36), (x + 3, 36), (x + 3 + 9 * k, 104), (x - 3 + 9 * k, 104)]), fill=0)
    for i in range(4):
        d.pieslice(((22 + i * 53) * AK, 78 * AK, (75 + i * 53) * AK, 130 * AK), 0, 180, fill=255)
    box(d, 44, 140, 60, 224)
    box(d, 196, 140, 212, 224)
    box(d, 44, 208, 212, 224)
    box(d, 76, 146, 128, 192)
    box(d, 144, 146, 180, 208)


def play(d):
    d.polygon(pts([(66, 34), (218, 128), (66, 222)]), fill=255)


def friends(d):
    for x, y, r, w, f in ((178, 88, 30, 46, 255), (100, 78, 50, 74, 0), (100, 78, 38, 62, 255)):
        disc(d, x, y, r)if f else d.ellipse(((x - r) * AK, (y - r) * AK, (x + r) * AK, (y + r) * AK), fill=0)
        d.rounded_rectangle(((x - w) * AK, (y + r + 10 if f else y + 38) * AK, (x + w) * AK, 260 * AK), 34 * AK, fill=f)
    box(d, 0, 214, 256, 256, 0)


def options(d):
    """A cog."""
    c = 128
    for i in range(8):
        t = math.radians(45 * i + 22.5)
        u, v = (math.cos(t), math.sin(t)), (-math.sin(t), math.cos(t))
        d.polygon(pts([(c + u[0] * a + v[0] * b, c + u[1] * a + v[1] * b) for a, b in ((60, -24), (108, -16), (108, 16), (60, 24))]), fill=255)
    disc(d, c, c, 76)
    d.ellipse(((c - 34) * AK, (c - 34) * AK, (c + 34) * AK, (c + 34) * AK), fill=0)


def packs(d):
    d.polygon(pts([(128, 26), (222, 74), (128, 122), (34, 74)]), fill=255)
    d.polygon(pts([(28, 90), (120, 136), (120, 232), (28, 186)]), fill=255)
    d.polygon(pts([(228, 90), (136, 136), (136, 232), (228, 186)]), fill=255)
    d.polygon(pts([(82, 50), (98, 42), (192, 89), (192, 122), (176, 130), (176, 98)]), fill=0)


def door(d):
    """The way out."""
    for a, b in (((40, 40), (142, 40)), ((40, 40), (40, 216)), ((40, 216), (142, 216)), ((142, 40), (142, 80)), ((142, 176), (142, 216))):
        line(d, [a, b], 17)
    line(d, [(88, 128), (216, 128)], 18)
    line(d, [(176, 88), (216, 128), (176, 168)], 18)


def coin(d):
    for x, y in ((104, 160), (150, 104)):
        d.ellipse(((x - 78) * AK, (y - 78) * AK, (x + 78) * AK, (y + 78) * AK), fill=0)
        disc(d, x, y, 70)
        d.ellipse(((x - 54) * AK, (y - 54) * AK, (x + 54) * AK, (y + 54) * AK), outline=0, width=7 * AK)
    s = Image.new("L", (256, 256), 0)
    S_, up = ImageDraw.Draw(s), S.UP
    f = S.ImageFont.truetype(S.FONT, 84)
    b = f.getbbox("$")
    S_.text((150 - (b[0] + b[2]) / 2, 104 - (b[1] + b[3]) / 2), "$", font=f, fill=255)
    d._image.paste(0, None, s.resize((256 * AK, 256 * AK), Image.BICUBIC))


def flake(d):
    for i in range(6):
        t = math.radians(60 * i + 30)
        u, v = (math.cos(t), math.sin(t)), (-math.sin(t), math.cos(t))
        at = lambda a, b: (128 + u[0] * a + v[0] * b, 128 + u[1] * a + v[1] * b)     # noqa: E731,B023
        line(d, [(128, 128), at(104, 0)], 13)
        for s in (-1, 1):
            line(d, [at(44, 0), at(66, 26 * s)], 10)
            line(d, [at(72, 0), at(92, 24 * s)], 10)


def pick(d):
    line(d, [(58, 214), (166, 92)], 22)
    d.polygon(pts([(74, 46), (112, 30), (160, 42), (196, 74), (216, 118), (212, 160), (198, 124), (172, 96), (146, 78), (112, 58)]), fill=255)


def crate(d):
    """Crossed boards in a frame."""
    box(d, 34, 34, 222, 222)
    box(d, 62, 62, 194, 194, 0)
    for a, b in (((70, 186), (186, 70)), ((70, 70), (186, 186))):
        line(d, [a, b], 42, 0)
        line(d, [a, b], 24)
    for x0, y0, x1, y1 in ((34, 34, 222, 62), (34, 194, 222, 222), (34, 34, 62, 222), (194, 34, 222, 222)):
        box(d, x0, y0, x1, y1)
    for a, b in (((62, 34), (62, 62)), ((194, 34), (194, 62)), ((62, 194), (62, 222)), ((194, 194), (194, 222))):
        line(d, [a, b], 6, 0)


def storm(d):
    """Snow, driven."""
    for y, x0, x1, r in ((82, 24, 160, 28), (124, 40, 204, 30), (166, 24, 132, 24)):
        up = -1 if y < 150 else 1
        line(d, [(x0, y), (x1, y)], 16)
        cy = y + up * r
        d.arc(((x1 - r) * AK, (cy - r) * AK, (x1 + r) * AK, (cy + r) * AK), *((180, 450) if up < 0 else (270, 540)), fill=255, width=16 * AK)
    for x, y in ((206, 176), (176, 206), (222, 218)):
        disc(d, x, y, 10)


def sled(d):
    line(d, [(30, 206), (196, 206), (222, 192), (230, 160)], 15)
    for x in (70, 168):
        box(d, x, 164, x + 14, 206)
    box(d, 34, 148, 210, 166)
    d.polygon(pts([(58, 84), (122, 84), (122, 140), (58, 140)]), fill=255)
    d.polygon(pts([(132, 60), (192, 60), (192, 140), (132, 140)]), fill=255)
    d.polygon(pts([(68, 94), (88, 94), (68, 112)]), fill=0)
    d.polygon(pts([(142, 70), (164, 70), (142, 92)]), fill=0)


def drone(d):
    box(d, 92, 104, 164, 150)
    for x in (56, 200):
        line(d, [(128, 116), (x, 84)], 13)
        box(d, x - 40, 66, x + 40, 78)
    d.polygon(pts([(108, 170), (148, 170), (160, 222), (96, 222)]), fill=255)
    box(d, 122, 150, 134, 172)


ICONS = [("play", play), ("home", home), ("store", store), ("friends", friends), ("options", options), ("packs", packs), ("door", door),
         ("coin", coin), ("flake", flake), ("pick", pick), ("crate", crate), ("storm", storm), ("sled", sled), ("drone", drone), ("tip", tip)]


def frosted(sign, size=96):
    """The menu's: white above, ice below."""
    a = np.asarray(H.icon(sign, size), np.float32) / 255
    y = np.linspace(0, 1, size, dtype=np.float32)[:, None, None]
    c = np.array((1, 1, 1), np.float32) * (1 - y) + np.array((0.50, 0.82, 1.0), np.float32) * y
    return Image.fromarray((np.dstack([np.repeat(c, size, 1), a[..., 3]]) * 255 + 0.5).astype(np.uint8), "RGBA")


# ---------------------------------------------------------------- what the menu is made of
def shot(w, h, draft, tmp, make, lift=1.0, light=1.0):
    """A thing in front of a flat camera, a hundred px to one of its lengths; `make(K, px)`."""
    import bpy
    import kit as K
    from dial import blur, srgb
    K.clear()

    def px(x, y, d=0.0):
        return ((x - w / 2) / 100, d, (h / 2 - y) / 100)
    make(K, px)
    k = max(w, h) / 1024
    K.world("#7d8b98", 0.55 * light)
    K.area((-6 * k, -8, 8 * k + 2), (0, 0, 0), 5, 1300 * light, "#fff2df")
    K.area((3 * k, -10, 2), (0, 0, 0), 7, 300 * light, "#dfe8f2")
    K.area((8 * k, -4, -5), (1, 0, 0), 3, 300 * light, "#8fd0ff")
    cam = K.camera((0, -20, 0), (0, 0, 0))
    cam.data.type, cam.data.ortho_scale = "ORTHO", max(w, h) / 100
    bpy.context.scene.render.film_transparent = True
    col, _ = K.render(w, h, 24 if draft else 200, tmp + "/_")
    a = np.clip(col[..., 3], 0, 1)
    rgb = srgb(col[..., :3] / np.maximum(a, 1e-4)[..., None] * lift)
    rgb = np.clip((rgb - 0.5) * 1.08 + 0.5, 0, 1)
    shade = np.clip(blur(a, 4) * 0.7, 0, 1)
    whole = a + shade * (1 - a)
    rgb = np.where(whole[..., None] > 1e-4, rgb * (a / np.maximum(whole, 1e-4))[..., None], 0)
    return Image.fromarray((np.clip(np.dstack([rgb, whole]), 0, 1) * 255 + 0.5).astype(np.uint8), "RGBA")


def plank(w, h, on):
    """One line of the menu: a dark board in two iron shoes. `on`: the light on it."""
    def make(K, px):
        from dial import flat, rounded, drift
        wood = timber(K, "ty plank" + str(on), "#170f09" if not on else "#0f2433", "#4a2f1a" if not on else "#2a6284", 0.0)
        iron = K.mat("ty shoe", "#59636c", 0.36, 1.0, wear=0.5, bump=0.08, bump_scale=40)
        brass = K.mat("ty nail", "#c08a42", 0.26, 1.0, wear=0.4)
        cx, _, cz = px(w / 2, h / 2 + 2)
        flat([rounded((w - 20) / 100, (h - 20) / 100, 0.05, cx, cz)], 0.18, wood, None, (0, 0, 0), bevel=0.03)
        for x in (24, w - 24):
            K.box((0.26, 0.30, (h - 12) / 100), iron, None, px(x, h / 2 + 2, -0.02), bevel=0.035)
            for y in (h / 2 - 16, h / 2 + 20):
                K.cyl(0.045, 0.10, brass, None, px(x, y, -0.18), (90, 0, 0), bevel=0.015, n=20)
        if on:
            # Frozen over: a strip of ice along its foot, snow on its shoes.
            glow = K.mat("ty light", "#8fdcff", 0.4, emit="#6fd2ff", strength=3.2)
            K.box(((w - 78) / 100, 0.04, 0.035), glow, None, px(w / 2, h - 13, -0.15), bevel=0.0)
            drift(snow(K), None, [px(14, 9, -0.05), px(36, 8, -0.05)], 0.05, 2)
            drift(snow(K), None, [px(w - 36, 8, -0.05), px(w - 14, 9, -0.05)], 0.05, 4)
    return make


CARD = (400, 360)


def frame(K, px):
    """Round the card: posts and a beam with snow along it, a dark board behind."""
    from dial import drift, flat, icicles, rounded, tube
    w, h = CARD
    wood = timber(K, "ty post", "#2a190c", "#7c5029", 0.0)
    back = timber(K, "ty back", "#0c0f13", "#1a2129", 0.42)
    iron = K.mat("ty corner", "#6b7681", 0.34, 1.0, wear=0.5, bump=0.08, bump_scale=40)
    brass = K.mat("ty nail", "#c08a42", 0.26, 1.0, wear=0.4)
    top, low, side = 40, h - 28, 22
    K.box(((w - 30) / 100, 0.06, (low - top) / 100), back, None, px(w / 2, (top + low) / 2, 0.35), bevel=0.0)
    for x in (side, w - side):
        K.box((0.24, 0.42, (low - top + 30) / 100), wood, None, px(x, (top + low) / 2, 0.05), bevel=0.05)
    for y in (top, low):
        K.box(((w - 8) / 100, 0.50, 0.26), wood, None, px(w / 2, y, 0.0), bevel=0.05)
    for x in (side, w - side):
        for y in (top, low):
            K.box((0.36, 0.10, 0.36), iron, None, px(x, y, -0.26), bevel=0.03)
            K.cyl(0.055, 0.10, brass, None, px(x, y, -0.33), (90, 0, 0), bevel=0.015, n=20)
    white = snow(K)
    drift(white, None, [px(8, top - 15, 0.0), px(130, top - 18, 0.0), px(w / 2 + 20, top - 15, 0.0)], 0.085, 3)
    drift(white, None, [px(w / 2 + 40, top - 15, 0.0), px(w - 8, top - 17, 0.0)], 0.10, 6)
    pale = K.ice("ty icicle", "#3f9be0", "#eefaff", 0.12)
    icicles(pale, None, [px(44, top + 12, -0.1) + (0.30,), px(w - 50, top + 12, -0.1) + (0.34,)], 4)


NAME = (880, 216)


def logo(K, px):
    """ICEWORKS, cut out of it, with snow on every letter."""
    import bpy
    from dial import drift
    w, h = NAME
    ice = K.ice("ty letters", "#2487d0", "#e6f7ff", 0.30)
    # (Frosted from the top down.)
    n, l = ice.node_tree.nodes, ice.node_tree.links
    p = n["Principled BSDF"]
    was = p.inputs["Base Color"].links[0].from_socket
    geo, sep, far, mix = (n.new(t) for t in ("ShaderNodeNewGeometry", "ShaderNodeSeparateXYZ", "ShaderNodeMapRange", "ShaderNodeMix"))
    mix.data_type = "RGBA"
    l.new(geo.outputs["Position"], sep.inputs[0])
    l.new(sep.outputs[2], far.inputs[0])
    far.inputs[1].default_value, far.inputs[2].default_value, far.inputs[3].default_value, far.inputs[4].default_value = -0.75, 0.75, 0.06, 0.80
    l.new(far.outputs[0], mix.inputs[0])
    l.new(was, mix.inputs[6])
    mix.inputs[7].default_value = K.lin("#d9f3ff") + (1,)
    for name in ("Base Color", "Emission Color"):
        l.new(mix.outputs[2], p.inputs[name])
    edge = K.mat("ty under", "#0a2239", 0.5, 0.2)
    font = bpy.data.fonts.load(S.FONT)

    def words(m, deep, bevel, at, grow=0.0):
        c = bpy.data.curves.new("name", "FONT")
        c.body, c.font, c.size, c.align_x, c.align_y = "ICEWORKS", font, 2.62, "CENTER", "CENTER"
        c.extrude, c.bevel_depth, c.bevel_resolution, c.offset, c.space_character = deep, bevel, 2, grow, 1.08
        c.materials.append(m)
        o = bpy.data.objects.new("name", c)
        bpy.context.scene.collection.objects.link(o)
        o.location, o.rotation_euler = at, K.rad(90, 0, 0)
        return o
    x, _, z = px(w / 2, h / 2 + 6)
    front = words(ice, 0.16, 0.045, (x, 0, z))
    words(edge, 0.05, 0.03, (x, 0.42, z - 0.05), 0.055)
    # Where each letter has a top: looked for from above.
    bpy.context.view_layer.update()
    dg = bpy.context.evaluated_depsgraph_get()
    from mathutils import Vector
    white, q, tops = snow(K), random.Random(4), []
    for i in range(int(w)):
        at = (i - w / 2) / 100
        hit, p, _, _, o, _ = bpy.context.scene.ray_cast(dg, Vector((at, -0.05, 5)), Vector((0, 0, -1)))
        tops.append(p.z if hit and p.z > z + 0.5 else None)
    lay = [i for i, t in enumerate(tops) if t is not None and i % 7 == 0]
    for i in lay:
        r = 0.055 * q.uniform(0.7, 1.35)
        if q.random() < 0.86:
            K.ball((r * 1.7, r * 1.9, r * 0.85), white, None, ((i - w / 2) / 100, q.uniform(-0.09, 0.05), tops[i] + 0.012), n=14)
    low = []
    for i in range(int(w)):
        hit, p, _, _, o, _ = bpy.context.scene.ray_cast(dg, Vector(((i - w / 2) / 100, 0.0, -5)), Vector((0, 0, 1)))
        low.append(p.z if hit and p.z < z - 0.5 else None)
    pale = K.ice("ty icicle", "#3f9be0", "#eefaff", 0.14)
    for i, t in enumerate(low):                 # (only where there is a letter above it)
        if t is not None and i % 9 == 4 and q.random() < 0.55 and all(low[max(i + o, 0)] is not None for o in (-5, 5)):
            tall = q.uniform(0.09, 0.30)
            K.cyl(0.0, tall, pale, None, ((i - w / 2) / 100, 0.0, t + 0.03 - tall / 2), r2=0.035 + 0.06 * tall, n=10, bevel=0, smooth=True)
    return front


# ---------------------------------------------------------------- the two sheets
def write(table, at, extra=""):
    """The pieces' places, into Look.luau."""
    s = open(LUA).read()
    a = s.index("Look.%s = {" % table)
    b = s.index("\n}\n", a)
    part = s[a:b]
    p0, p1 = part.index("\tpieces = {\n") + len("\tpieces = {\n"), part.index("\n\t}", part.index("\tpieces = {"))
    lines = "\n".join("\t\t%s = { %d, %d, %d, %d }," % ((n,) + tuple(q)) for n, q in at.items())
    part = part[:p0] + lines + part[p1:]
    if extra:
        q0 = part.index("\tslices = {\n") + len("\tslices = {\n")
        q1 = part.index("\n\t}", q0 - 1)
        part = part[:q0] + extra + part[q1:]
    open(LUA, "w").write(s[:a] + part + s[b:])


def sheet(w, h):
    im, at = Image.new("RGBA", (w, h), (0, 0, 0, 0)), {}

    def put(name, picture, x, y):
        assert x + picture.width <= w and y + picture.height <= h, name
        for other, (a, b, c, d) in at.items():
            assert x + picture.width <= a or a + c <= x or y + picture.height <= b or b + d <= y, (name, other)
        im.paste(picture, (x, y))
        at[name] = (x, y, picture.width, picture.height)
    return im, at, put


def seen(im, path):
    view = Image.new("RGBA", im.size, (86, 94, 98, 255))
    view.alpha_composite(im)
    view.convert("RGB").save(path)


def dial(draft, tmp, out):
    S.INK.update(figure=(236, 246, 252), wheel=(16, 40, 60), card=(12, 34, 54), north=(255, 150, 60),
                 cap=((6, 14, 22), (166, 118, 58), (210, 160, 88), (64, 42, 20)), mark=(255, 190, 96), tape=(20, 74, 112), letter=(240, 248, 253))
    S.DRESS.update({"of": of, "more": more})
    S.ICONS[:] = [("classes" == n and ("home", home) or "bomb" == n and ("tip", tip) or (n, s)) for n, s in S.ICONS]
    im, at, put = sheet(1024, 1024)
    put("body", S.body(draft, tmp), 0, 0)
    S.drawn(put)
    put("chunk", chunk(), 624, 722)
    put("icon_store", H.icon(store, 88), 936, 794)
    im.save(os.path.join(out, "dial.png"), optimize=True)
    seen(im, os.path.join(tmp, "dial_view.png"))
    # (The rest lies where steel.png has it.)
    write("DIAL", {n: at[n] for n in ("chunk", "icon_home", "icon_tip", "icon_store")})


def menu(draft, tmp, out):
    im, at, put = sheet(1024, 1024)
    name = shot(*NAME, draft, tmp, logo, 1.12)
    put("logo", name.crop(name.getbbox()), 0, 0)         # (it stands where the title would)
    put("row", shot(480, 80, draft, tmp, plank(480, 80, False)), 0, 220)
    put("row_on", shot(480, 80, draft, tmp, plank(480, 80, True), 1.15), 0, 304)
    put("card", shot(*CARD, draft, tmp, frame), 484, 220)
    for i, (name, sign) in enumerate(ICONS):
        put("icon_" + name, frosted(sign), i % 10 * 100, 584 + i // 10 * 100)
    im.save(os.path.join(out, "menu.png"), optimize=True)
    seen(im, os.path.join(tmp, "menu_view.png"))
    write("MENU", at, "\t\trow = { 46, 0, 46, 0, 0.6 },\n\t\trow_on = { 46, 0, 46, 0, 0.6 },\n\t\tcard = { 66, 78, 66, 60, 0.58 },")


def main():
    args = sys.argv[1:]
    draft = "--draft" in args
    only = args[args.index("--only") + 1] if "--only" in args else None
    rest = [a for i, a in enumerate(args) if a not in ("--draft", "--only") and (i == 0 or args[i - 1] != "--only")]
    tmp = rest[0] if rest else os.path.join(ROOT, "out")
    out = tmp if draft else os.path.join(ROOT, "assets", "tycoon")
    os.makedirs(tmp, exist_ok=True)
    os.makedirs(out, exist_ok=True)
    for name, make in (("dial", dial), ("menu", menu)):
        if only in (None, name):
            own = os.path.join(tmp, name)       # (both can be drawn at the same time)
            os.makedirs(own, exist_ok=True)
            make(draft, own, out)
            print(os.path.join(out, name + ".png"), os.path.getsize(os.path.join(out, name + ".png")) // 1024, "KB")


if __name__ == "__main__":
    main()
