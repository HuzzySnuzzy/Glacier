"""tools/art/steel.py: the engine's own dial (GlacierModules/HudSteel), a field
instrument out of a workshop: a steel box with counter wheels for the ammo, a slot the
rounds stand in, a strip of label tape for the gun's name, and a compass with four keys
round it for the d-pad.

    FONT=Oswald-SemiBold.ttf python3 tools/art/steel.py [--draft] [folder]     (a minute; a draft, seconds)

writes assets/hud/steel.png (a draft into <folder>) and where each piece is into
ReplicatedStorage/GlacierModules/SteelImages.luau. Wants Blender as a package (bpy),
numpy, scipy and Pillow, and the font the game's menus use, Oswald
(fonts.google.com/specimen/Oswald), for the wheels, the card and the tape.

Upload it (Studio: View > Asset Manager > Bulk Import) and put its id in
SteelImages.SHEET.

The sheet, 1024 x 1024: the box and the ring as they are with everything that moves
taken out, in their own colours; under it what moves, what lights up and the letters."""
import math
import os
import sys

import numpy as np
from PIL import Image, ImageDraw, ImageFont
from scipy import ndimage

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
sys.path[:0] = [HERE, os.path.join(HERE, "key")]
import holo as H                               # noqa: E402  (its icons)

LUA = os.path.join(ROOT, "src/ReplicatedStorage/GlacierModules/SteelImages.luau")
FONT = os.environ.get("FONT", "/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf")
BODY = (1024, 560)
C = (772, 286)                                 # the ring's middle, on the body
R_CARD, R0, R1, R_OUT = 104, 124, 202, 240     # the compass; a key, from and to; the bezel
BOX = (14, 138, 640, 432)                      # the housing (the ring stands over its end)
AT = {                                         # what is cut out of its face: x, y, w, h
    "mag": (40, 218, 180, 114), "reserve": (242, 258, 132, 74),
    "lethal": (394, 258, 60, 74), "tactical": (464, 258, 60, 74),
    "slot": (40, 350, 486, 62), "tape": (40, 154, 420, 46), "lamp": (484, 157, 40, 40),
}
IVORY, RED, AMBER = (236, 229, 208), (222, 66, 40), (255, 186, 92)
# What another dial of this shape changes (tools/art/tycoon.py): the colours of what is
# drawn, and in DRESS what it is made of, what else is on it, and its light.
INK = {"figure": IVORY, "wheel": (30, 32, 34), "card": (17, 19, 21), "north": RED, "cap": ((10, 11, 12), (150, 112, 58), (196, 152, 84), (60, 42, 20)),
       "mark": (255, 176, 60), "tape": (104, 22, 20), "letter": (240, 234, 222)}
DRESS = {}
LETTERS = "ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-./&'+() "


# ---------------------------------------------------------------- the box, modelled
def build():
    import bpy
    import kit as K
    from dial import around, flat, rounded, sector
    K.clear()

    def px(x, y, d=0.0):
        return ((x - BODY[0] / 2) / 100, d, (BODY[1] / 2 - y) / 100)

    def paint(name, color, bare="#9aa0a4", rough=0.55, much=1.0):
        """Paint on steel: worn off its edges."""
        m = K.mat(name, color, rough, 0.25, wear=0.30, bump=0.10, bump_scale=60)
        n, l = m.node_tree.nodes, m.node_tree.links
        p = n["Principled BSDF"]
        ao, ns, mul, ramp = (n.new(t) for t in ("ShaderNodeAmbientOcclusion", "ShaderNodeTexNoise", "ShaderNodeMath", "ShaderNodeValToRGB"))
        ao.inside, ao.samples = True, 8
        ao.inputs["Distance"].default_value = 0.07
        ns.inputs["Scale"].default_value, ns.inputs["Detail"].default_value = 7, 8
        l.new(n["Texture Coordinate"].outputs["Object"], ns.inputs["Vector"])
        mul.operation = "ADD"
        l.new(ao.outputs["AO"], mul.inputs[0])
        l.new(ns.outputs[0], mul.inputs[1])
        ramp.color_ramp.elements[0].position, ramp.color_ramp.elements[1].position = 0.98, 1.14
        ramp.color_ramp.elements[0].color, ramp.color_ramp.elements[1].color = (much,) * 3 + (1,), (0, 0, 0, 1)
        half = n.new("ShaderNodeMath")
        half.operation, half.inputs[1].default_value = "MULTIPLY", 1.0
        l.new(mul.outputs[0], half.inputs[0])
        l.new(half.outputs[0], ramp.inputs[0])
        old = p.inputs["Base Color"].links[0].from_socket
        mix = n.new("ShaderNodeMix")
        mix.data_type = "RGBA"
        l.new(ramp.outputs[0], mix.inputs[0])
        l.new(old, mix.inputs[6])
        mix.inputs[7].default_value = K.lin(bare) + (1,)
        l.new(mix.outputs[2], p.inputs["Base Color"])
        metal = n.new("ShaderNodeMath")
        metal.operation, metal.inputs[1].default_value, metal.inputs[2].default_value = "MULTIPLY_ADD", 0.7, 0.25
        l.new(ramp.outputs[0], metal.inputs[0])
        l.new(metal.outputs[0], p.inputs["Metallic"])
        return m

    drab = paint("steel drab", "#3b4138")
    keyed = paint("steel key", "#23272a", "#8d9498", 0.5, 0.8)
    steel = K.mat("steel bare", "#85868a", 0.30, 1.0, wear=0.5, bump=0.08, bump_scale=40)
    dark = K.mat("steel dark", "#15181b", 0.5, 0.7, wear=0.3)
    brass = K.mat("steel brass", "#b98a45", 0.28, 1.0, wear=0.4)
    well = K.mat("steel well", "#07080a", 0.8)
    glass = K.mat("steel jewel", "#1a0a05", 0.10, 0.0, coat=1.0)
    if "of" in DRESS:
        own = DRESS["of"](K, paint)
        drab, keyed, steel, dark, brass, well, glass = (own.get(n, m) for n, m in (
            ("case", drab), ("key", keyed), ("steel", steel), ("dark", dark), ("brass", brass), ("well", well), ("glass", glass)))
    FLAT = (90, 0, 0)

    def loop(x, y, w, h, r):
        cx, _, cz = px(x + w / 2, y + h / 2)
        return rounded(w / 100, h / 100, r / 100, cx, cz)

    def screw(x, y, d, turn, r=0.085):
        K.cyl(r, 0.10, steel, None, px(x, y, d), FLAT, bevel=0.025, n=28)
        K.box((r * 1.7, 0.03, 0.026), well, None, px(x, y, d - 0.045), (0, turn, 0), bevel=0)

    # ---- the housing: a back, a face with the windows cut in it, a rim ----
    x0, y0, x1, y1 = BOX
    a, z1 = px(x0, y0)[0], px(x0, y0)[2]
    b, z0 = px(x1, y1)[0], px(x1, y1)[2]
    cut = 0.26
    shape = [(b, z1), (a + cut, z1), (a, z1 - cut), (a, z0 + cut), (a + cut, z0), (b, z0)]
    holes = [loop(*AT[k], 7) for k in ("mag", "reserve", "lethal", "tactical", "slot")]
    flat([shape] + holes, 0.26, drab, None, (0, 0.10, 0), bevel=0.035)
    flat([shape], 0.60, drab, None, (0, 0.72, 0), bevel=0.05)
    x, y, w, h = AT["mag"][0] - 4, 206, 500, 214
    K.box((w / 100, 0.04, h / 100), well, None, px(x + w / 2, y + h / 2, 0.33), bevel=0.0)
    # A steel lip round each window.
    for k in ("mag", "reserve", "lethal", "tactical", "slot"):
        x, y, w, h = AT[k]
        flat([loop(x - 6, y - 6, w + 12, h + 12, 11), loop(x, y, w, h, 7)], 0.05, steel if k in ("mag", "slot") else dark, None, (0, -0.075, 0), bevel=0.018)
    # What the tape is stuck on: a shallow tray.
    x, y, w, h = AT["tape"]
    flat([loop(x - 7, y - 5, w + 14, h + 10, 6), loop(x - 2, y - 1, w + 4, h + 2, 4)], 0.03, dark, None, (0, -0.055, 0), bevel=0.012)
    # The lamp's bezel, and its glass.
    x, y, w, h = AT["lamp"]
    K.ring(0.155, 0.045, steel, None, px(x + w / 2, y + h / 2, -0.07), FLAT)
    K.ball((0.14, 0.08, 0.14), glass, None, px(x + w / 2, y + h / 2, -0.05))
    # Louvres over the reserve; a rail along the top and the foot.
    for i in range(3):
        K.box((1.24, 0.05, 0.035), well, None, px(308, 222 + i * 10, -0.062), bevel=0.0)
    for i in range(3):
        K.box((1.24, 0.05, 0.035), well, None, px(459, 222 + i * 10, -0.062), bevel=0.0)
    for x, y, t in ((27, 209, 20), (27, 341, -35), (232, 209, 70), (232, 341, 10), (383, 341, 48)):
        screw(x, y, -0.06, t, 0.062)
    # Straps that hold it to the ring, top and foot; brass pins through them.
    for y, s in ((150, 1), (420, -1)):
        K.box((0.62, 0.30, 0.17), steel, None, px(566, y, -0.02), bevel=0.04)
        for dx in (-17, 17):
            K.cyl(0.05, 0.10, brass, None, px(566 + dx, y, -0.18), FLAT, bevel=0.015, n=20)
    # Feet at the far end: two lugs with a hole in them.
    for y in (196, 374):
        e = px(8, y, 0.4)
        K.cyl(0.13, 0.30, steel, None, e, FLAT, bevel=0.03, n=28)
        K.cyl(0.055, 0.34, well, None, e, FLAT, bevel=0.0, n=20)

    # ---- the ring: a drum, a knurled bezel, four keys ----
    cx, _, cz = px(*C)
    K.cyl(R_OUT / 100 - 0.10, 1.3, drab, None, (cx, 0.62, cz), FLAT, bevel=0.06, n=96)
    K.cyl(R_OUT / 100 - 0.06, 0.34, steel, None, (cx, -0.04, cz), FLAT, bevel=0.07, n=120)
    n = 84
    for i in range(n):
        t = 2 * math.pi * i / n
        r = R_OUT / 100 - 0.065
        K.box((0.10, 0.27, 0.095), steel, None, (cx + math.cos(t) * r, -0.03, cz + math.sin(t) * r), (0, -math.degrees(t), 0), bevel=0.022, seg=2)
    K.cyl(R1 / 100 + 0.075, 0.10, dark, None, (cx, -0.20, cz), FLAT, bevel=0.03, n=96)
    K.ring(R1 / 100 + 0.075, 0.035, brass, None, (cx, -0.235, cz), FLAT)
    for i in range(4):
        d = 90 * i
        flat([sector(R0 / 100, R1 / 100, d, 45, 0.085)], 0.11, keyed, None, (cx, -0.31, cz), bevel=0.035)
        # its lamp: a slot near the edge, glass in it
        flat([sector(1.855, 1.935, d, 15, 0.0)], 0.03, glass, None, (cx, -0.385, cz), bevel=0.006)
        t = math.radians(d + 45)
        for r in (1.62,):
            K.cyl(0.045, 0.10, brass, None, (cx + math.cos(t) * r, -0.29, cz + math.sin(t) * r), FLAT, bevel=0.012, n=16)
    for d in (45, 135, 225, 315):
        t = math.radians(d)
        r = (R1 + 19) / 100
        K.cyl(0.075, 0.08, steel, None, (cx + math.cos(t) * r, -0.23, cz + math.sin(t) * r), FLAT, bevel=0.02, n=6)
    # The compass's well, and its lip.
    K.cyl(R_CARD / 100 + 0.10, 0.10, well, None, (cx, -0.27, cz), FLAT, bevel=0.0, n=96)
    K.ring(R_CARD / 100 + 0.095, 0.055, steel, None, (cx, -0.36, cz), FLAT)
    K.ring(R_CARD / 100 + 0.030, 0.022, brass, None, (cx, -0.37, cz), FLAT)
    # What it was carried by: a lug on top with a shackle.
    K.box((0.52, 0.42, 0.20), steel, None, (cx, 0.10, cz + R_OUT / 100 + 0.03), bevel=0.05)
    from dial import tube
    top = cz + R_OUT / 100
    tube([(cx - 0.19, 0.1, top + 0.02), (cx - 0.21, 0.1, top + 0.20), (cx, 0.1, top + 0.30), (cx + 0.21, 0.1, top + 0.20), (cx + 0.19, 0.1, top + 0.02)], 0.045, brass, None)

    if "more" in DRESS:
        DRESS["more"](K, px)

    # ---- light: a window up on the left, a cool sky, something warm low on the right ----
    K.world("#74797f", 0.55)
    K.area((-6, -8, 8), (-1, 0, 0), 5, 1500, "#fff4e2")
    K.area((3, -10, 2), (0, 0, 0), 7, 260, "#dfe8f2")
    K.area((9, -2, 5), (2, 0, 0), 4, 620, "#d4e0ee")
    K.area((6, -5, -7), (1, 0, 0), 3, 420, "#ffb070")
    cam = K.camera((0, -20, 0), (0, 0, 0))
    cam.data.type, cam.data.ortho_scale = "ORTHO", BODY[0] / 100
    bpy.context.scene.render.film_transparent = True
    return K


def body(draft, tmp):
    from dial import blur, srgb
    K = build()
    w, h = (BODY[0] // 2, BODY[1] // 2) if draft else BODY
    k = w / BODY[0]
    col, _ = K.render(w, h, 24 if draft else 160, tmp + "/_")
    a = np.clip(col[..., 3], 0, 1)
    rgb = srgb(col[..., :3] / np.maximum(a, 1e-4)[..., None] * 1.15)
    rgb = np.clip((rgb - 0.5) * 1.10 + 0.5, 0, 1)
    shade = np.clip(blur(a, 7 * k) * 0.8, 0, 1)        # (so it stands off a white wall)
    whole = a + shade * (1 - a)
    rgb = np.where(whole[..., None] > 1e-4, rgb * (a / np.maximum(whole, 1e-4))[..., None], 0)
    im = Image.fromarray((np.clip(np.dstack([rgb, whole]), 0, 1) * 255 + 0.5).astype(np.uint8), "RGBA")
    return im if im.size == BODY else im.resize(BODY, Image.LANCZOS)


# ---------------------------------------------------------------- what moves, drawn
UP = 4                                         # drawn this many times larger


def canvas(w, h, fill=(0, 0, 0, 0)):
    im = Image.new("RGBA", (w * UP, h * UP), fill)
    return im, ImageDraw.Draw(im)


def small(im, w, h):
    """Made smaller with its colour weighed by how much is there."""
    a = np.asarray(im, np.float32) / 255
    p = np.dstack([a[..., :3] * a[..., 3:], a[..., 3]]).reshape(h, UP, w, UP, 4).mean((1, 3))
    c = np.where(p[..., 3:] > 1e-4, p[..., :3] / np.maximum(p[..., 3:], 1e-4), 1)
    return Image.fromarray((np.clip(np.dstack([c, p[..., 3]]), 0, 1) * 255 + 0.5).astype(np.uint8), "RGBA")


def lettered(d, text, x, y, high, fill, wide=None, font=None):
    """`text` in the middle of x, y, its capitals `high` px (as it will be seen)."""
    f = ImageFont.truetype(font or FONT, 200)
    b = f.getbbox("H")
    f = ImageFont.truetype(font or FONT, int(200 * high * UP / (b[3] - b[1])))
    b, h = f.getbbox(text), f.getbbox("H")
    d.text((x * UP - (b[0] + b[2]) / 2, y * UP - (h[1] + h[3]) / 2), text, font=f, fill=fill)


CELL = (32, 40)                                # one figure of a wheel, and how far to the next
FIRST, LONG = 31, 462                          # the middle of its 0, down the strip; the strip


def wheel():
    """A wheel's figures unrolled: 0 to 9, 0 again to roll into, and what shows of the next."""
    w, h = CELL[0], LONG
    im, d = canvas(w, h, INK["wheel"] + (255,))
    for i in range(-1, 12):
        lettered(d, str(i % 10), w / 2, FIRST + CELL[1] * i, 27, INK["figure"] + (255,))
    return small(im, w, h)


def blank():
    im, d = canvas(32, 54, INK["wheel"] + (255,))
    return small(im, 32, 54)


def endless():
    """No end to what is left: over all three of its wheels."""
    w, h = CELL[0] * 3, 54
    im, d = canvas(w, h, INK["wheel"] + (255,))
    pts = []
    for i in range(121):
        t = 2 * math.pi * i / 120
        s = 1 + math.sin(t) ** 2
        pts.append(((w / 2 + 25 * math.cos(t) / s) * UP, (h / 2 + 25 * math.sin(t) * math.cos(t) / s * 1.15) * UP))
    d.line(pts, fill=INK["figure"] + (255,), width=int(4.6 * UP), joint="curve")
    return small(im, w, h)


def curve():
    """What makes a flat strip a wheel: dark above and below, a light along it."""
    w, h = 40, 64
    y, x = np.mgrid[0:h, 0:w].astype(np.float32)
    t = (y + 0.5) / h * 2 - 1
    dark = np.clip(np.abs(t) ** 2.4 * 0.95 + 0.04, 0, 1)
    side = np.clip(1 - np.minimum(x, w - 1 - x) / 2.2, 0, 1) * 0.8
    dark = np.maximum(dark, side)
    light = np.exp(-((t + 0.42) / 0.16) ** 2) * 0.16 * (side < 0.01)
    a = light + dark * (1 - light)
    c = light / np.maximum(a, 1e-4)
    return Image.fromarray((np.dstack([c, c, c, a]) * 255).astype(np.uint8), "RGBA")


def card():
    """The compass's card: it turns, north the red arrow."""
    n = R_CARD * 2 + 4
    im, d = canvas(n, n)
    c = n / 2

    def at(r, deg):
        a = math.radians(deg)
        return (c + r * math.sin(a)) * UP, (c - r * math.cos(a)) * UP
    d.ellipse([(c - R_CARD) * UP] * 2 + [(c + R_CARD) * UP] * 2, fill=INK["card"] + (255,))
    d.ellipse([(c - 62) * UP] * 2 + [(c + 62) * UP] * 2, outline=INK["figure"] + (70,), width=UP)
    for i in range(72):
        deg = i * 5
        big, mid = deg % 90 == 0, deg % 15 == 0
        d.line([at(R_CARD - 7, deg), at(R_CARD - (24 if big else 19 if mid else 13), deg)], fill=INK["figure"] + ((255,) if mid else (150,)), width=int((4.4 if big else 3 if mid else 1.8) * UP))
    for deg, text in ((90, "E"), (180, "S"), (270, "W")):
        # (Each stands with its foot to the middle.)
        t = Image.new("RGBA", (60 * UP, 60 * UP))
        lettered(ImageDraw.Draw(t), text, 30, 30, 27, INK["figure"] + (255,))
        t = t.rotate(-deg, Image.BICUBIC)
        x, y = at(60, deg)
        im.alpha_composite(t, (int(x - 30 * UP), int(y - 30 * UP)))
    d.polygon([at(R_CARD - 26, 0), at(42, 27), at(48, 0), at(42, -27)], fill=INK["north"] + (255,))
    # What it turns on: a brass cap.
    for r, fill in zip((13, 11, 8, 3.2), INK["cap"]):
        d.ellipse([(c - r) * UP] * 2 + [(c + r) * UP] * 2, fill=fill + (255,))
    return small(im, n, n)


def over_card():
    """The glass, and the mark on it that says which way is ahead."""
    n = R_CARD * 2 + 20
    yy, xx = (np.mgrid[0:n, 0:n] + 0.5) / n * 2 - 1
    r = np.hypot(xx, yy)
    disc = np.clip((0.985 - r) * n / 2, 0, 1)
    dark = np.clip((r - 0.62) / 0.38, 0, 1) ** 2.4 * 0.75
    shine = np.clip(1 - np.hypot(xx * 0.95 + 0.12, (yy + 0.60) * 1.9) / 0.70, 0, 1) ** 0.9 * 0.34 * np.clip((0.88 - r) * 12, 0, 1)
    rim = np.clip(1 - np.abs(r - 0.90) / 0.05, 0, 1) * np.clip((yy - 0.2) * 1.2, 0, 1) * 0.35
    light = np.clip(shine + rim, 0, 1)
    a = light + dark * (1 - light)
    c = np.where(a > 1e-4, light / np.maximum(a, 1e-4), 0)
    im = Image.fromarray((np.clip(np.dstack([c, c, c * 0.97, a * disc]), 0, 1) * 255).astype(np.uint8), "RGBA")
    m, d = canvas(n, n)
    d.polygon([((n / 2 + x) * UP, y * UP) for x, y in ((-11, 6), (11, 6), (0, 32))], fill=INK["mark"] + (255,), outline=(20, 14, 8, 255))
    im.alpha_composite(small(m, n, n))
    return im


def key_lit():
    """The top key with its lamp on, white: turned for the others, in any colour."""
    w, h, pad = 304, 156, 22
    c = (w / 2, pad + R1)
    p = H.Pane(w, h)
    shape = H.sector(c, R0 + 4, R1 - 4, 0, 45, 8, 0)
    m = p.mask(lambda d: d.polygon(H.k(shape), fill=255))
    yy, xx = np.mgrid[0:p.h * H.K, 0:p.w * H.K].astype(np.float32) / H.K
    near = np.exp(-(((xx - c[0]) / 74) ** 2 + ((yy - pad - 12) / 40) ** 2))
    p.lit(m * near, 0.55)
    H.band(p, c, 189.5, -14.5, 14.5, 7.5, 1)
    p.glow(7, 0.9)
    return p.picture()


def lamp_lit():
    n = 72
    y, x = (np.mgrid[0:n, 0:n] + 0.5) / n * 2 - 1
    r = np.hypot(x, y)
    core = np.clip((0.44 - r) * 20, 0, 1)
    hot = np.exp(-(np.hypot(x + 0.08, y + 0.10) / 0.24) ** 2)
    a = np.clip(core * 0.95 + np.exp(-(r / 0.46) ** 2) * 0.55 * np.clip((1 - r) * 4, 0, 1), 0, 1)
    v = np.clip(0.78 + 0.3 * hot, 0, 1)
    return Image.fromarray((np.dstack([v, v, v, a]) * 255).astype(np.uint8), "RGBA")


def tick():
    im, d = canvas(40, 32)
    d.rounded_rectangle((11 * UP, 9 * UP, 29 * UP, 23 * UP), 4 * UP, fill=(255, 255, 255, 255))
    return small(im, 40, 32)


TAPE = (26, 40)                                # a letter's piece of it


def tape(letter):
    """Embossed: the letter pushed up white out of dark red."""
    w, h = TAPE
    im = Image.new("L", (w * UP, h * UP), 0)
    lettered(ImageDraw.Draw(im), letter, w / 2, h / 2 + 0.3, 23, 255)
    m = np.asarray(im, np.float32) / 255
    y = (np.arange(h * UP, dtype=np.float32) + 0.5)[:, None] / (h * UP)
    base = np.array(INK["tape"], np.float32)[None, None] / 255 * (1.10 - 0.35 * np.abs(y - 0.35))[..., None]
    base = np.repeat(base, w * UP, 1)
    edge = np.clip((np.abs(y - 0.5) - 0.455) / 0.03, 0, 1)[..., None]
    base = base * (1 - 0.45 * edge)
    soft = ndimage.gaussian_filter(m, 1.5 * UP)
    lift = ndimage.shift(soft, (-1.0 * UP, -0.8 * UP), order=1) - ndimage.shift(soft, (1.0 * UP, 0.8 * UP), order=1)
    base = np.clip(base + lift[..., None] * 0.30, 0, 1)
    worn = np.array(INK["letter"], np.float32) / 255
    rgb = base * (1 - m[..., None]) + worn * (0.90 + 0.10 * lift[..., None]) * m[..., None]
    out = np.clip(rgb, 0, 1).reshape(h, UP, w, UP, 3).mean((1, 3))
    return Image.fromarray((out * 255 + 0.5).astype(np.uint8), "RGB").convert("RGBA")


def tape_end():
    """Where it was cut off: both ends (the right one is it mirrored)."""
    im = tape(" ").crop((0, 0, 12, TAPE[1]))
    a = np.asarray(im).copy()
    for y in range(TAPE[1]):
        n = 2 + int(abs((y % 8) - 4) * 0.7)
        a[y, :n, 3] = 0
    return Image.fromarray(a, "RGBA")


# ---- icons, over holo.py's: in paint, so with nothing round them ----
line, disc, pts, AK, box = H.line, H.disc, H.pts, H.AK, H.box


def torch(d):
    """A torch, and its light."""
    d.polygon(pts([(24, 112), (104, 112), (104, 150), (24, 150)]), fill=255)
    d.polygon(pts([(104, 112), (140, 90), (140, 172), (104, 150)]), fill=255)
    box(d, 52, 104, 74, 113)
    for a, b in (((160, 100), (220, 62)), ((164, 131), (232, 131)), ((160, 162), (220, 200))):
        line(d, [a, b], 13)


def inspect(d):
    """Looked at closely."""
    disc(d, 108, 108, 72)
    d.ellipse([58 * AK, 58 * AK, 158 * AK, 158 * AK], fill=0)
    line(d, [(160, 160), (214, 214)], 26)


def spare(d):
    """Something a pack or a player put there."""
    for x in (68, 128, 188):
        disc(d, x, 128, 20)


def frag(d):
    disc(d, 124, 154, 62)
    for x in (92, 124, 156):
        box(d, x - 3, 92, x + 3, 216, 0)
    for y in (134, 170):
        box(d, 60, y - 3, 190, y + 3, 0)
    box(d, 102, 62, 146, 96)
    d.polygon(pts([(102, 48), (178, 48), (200, 116), (184, 122), (164, 70), (102, 70)]), fill=255)
    d.ellipse([54 * AK, 44 * AK, 100 * AK, 90 * AK], outline=255, width=9 * AK)


def smoke(d):
    d.rounded_rectangle((78 * AK, 86 * AK, 164 * AK, 222 * AK), 10 * AK, fill=255)
    for y in (112, 196):
        box(d, 78, y - 4, 164, y + 4, 0)
    box(d, 100, 56, 142, 88)
    d.polygon(pts([(100, 40), (172, 40), (192, 116), (176, 120), (158, 62), (100, 62)]), fill=255)
    d.ellipse([52 * AK, 38 * AK, 98 * AK, 84 * AK], outline=255, width=9 * AK)


def bag(d):
    """A rucksack."""
    d.rounded_rectangle((62 * AK, 66 * AK, 194 * AK, 226 * AK), 30 * AK, fill=255)
    d.rounded_rectangle((92 * AK, 26 * AK, 164 * AK, 90 * AK), 24 * AK, outline=255, width=13 * AK)
    box(d, 62, 118, 194, 126, 0)
    d.rounded_rectangle((84 * AK, 146 * AK, 172 * AK, 204 * AK), 10 * AK, fill=0)
    d.rounded_rectangle((93 * AK, 155 * AK, 163 * AK, 195 * AK), 6 * AK, fill=255)
    for x in (88, 158):
        box(d, x, 104, x + 10, 138)
    for x in (34, 202):
        d.rounded_rectangle((x * AK, 140 * AK, (x + 20) * AK, 214 * AK), 9 * AK, fill=255)


ICONS = [("scores", H.scores), ("person", H.person), ("drop", H.drop), ("torch", torch), ("inspect", inspect),
         ("classes", H.classes), ("bomb", H.bomb), ("spare", spare), ("bag", bag)]
GRENADES = [("frag", frag), ("smoke", smoke)]


def drawn(put):
    """All that is drawn alone, where it is on the sheet (put(name, picture, x, y))."""
    put("wheel", wheel(), 0, 562)
    put("card", card(), 36, 562)
    put("glass", over_card(), 252, 562)
    put("key", key_lit(), 484, 562)
    put("curve", curve(), 792, 562)
    put("blank", blank(), 836, 562)
    put("endless", endless(), 872, 562)
    put("lamp", lamp_lit(), 792, 630)
    put("tick", tick(), 868, 630)
    put("tape_end", tape_end(), 912, 630)
    for i, (name, sign) in enumerate(ICONS):
        put("icon_" + name, H.icon(sign), 36 + i * 100, 794)
    for i, (name, sign) in enumerate(GRENADES):
        put(name, H.icon(sign, 64, 3), 484 + i * 68, 722)
    for i, c in enumerate(LETTERS):
        put("letter%d" % (i + 1), tape(c), 36 + i % 35 * 28, 894 + i // 35 * 42)


def main():
    args = [a for a in sys.argv[1:] if a != "--draft"]
    draft = "--draft" in sys.argv
    tmp = args[0] if args else os.path.join(ROOT, "out")
    os.makedirs(tmp, exist_ok=True)
    sheet = Image.new("RGBA", (1024, 1024), (0, 0, 0, 0))
    at = {}

    def put(name, image, x, y):
        assert x + image.width <= 1024 and y + image.height <= 1024, name
        for other, (a, b, w, h) in at.items():
            assert x + image.width <= a or a + w <= x or y + image.height <= b or b + h <= y, (name, other)
        sheet.paste(image, (x, y))
        at[name] = (x, y, image.width, image.height)

    kept = os.path.join(tmp, "steel_body.png")
    if "--pieces" in args:                      # (what is drawn alone; the box as it was)
        args.remove("--pieces")
        tmp = args[0] if args else os.path.join(ROOT, "out")
        kept = os.path.join(tmp, "steel_body.png")
        box_ = Image.open(kept)
    else:
        box_ = body(draft, tmp)
        box_.save(kept)
    put("body", box_, 0, 0)
    drawn(put)
    out = os.path.join(ROOT, "assets/hud/steel.png") if not draft else os.path.join(tmp, "steel.png")
    sheet.save(out, optimize=True)

    lines = ["SteelImages.PIECES = {"]
    lines += ["\t%s = { %d, %d, %d, %d }," % ((n,) + q) for n, q in at.items() if not n.startswith("letter")]
    x, y = at["letter1"][:2]
    lines += ["}",
              "-- The tape's letters: the first one, how far apart, how many in a row; and which.",
              "SteelImages.TAPE = { x = %d, y = %d, w = %d, h = %d, stepX = 28, stepY = 42, row = 35 }" % (x, y, *TAPE),
              "SteelImages.LETTERS = \"%s\"" % LETTERS,
              "-- A wheel's figures: the middle of its 0, down the strip, and how far to the next.",
              "SteelImages.WHEEL = { first = %d, step = %d }" % (FIRST, CELL[1]),
              "-- On the body, in its px: the ring's middle, the lit key's and the icons' way out from it,",
              "-- the compass, its glass, the countdown's lights; and the windows.",
              "SteelImages.RING = { x = %d, y = %d, key = %.1f, icon = %d, card = %d, glass = %d, ticks = %d }" % (C[0], C[1], R1 + 22 - 156 / 2, (R0 + R1) // 2 - 6, at["card"][2], at["glass"][2], 84),
              "SteelImages.AT = {"]
    lines += ["\t%s = { %d, %d, %d, %d }," % ((n,) + q) for n, q in AT.items()]
    lines.append("}")
    if os.path.exists(LUA):
        s = open(LUA).read()
        a, b = s.index("-- (steel.py writes from here"), s.index("-- (to here)")
        s = s[:s.index("\n", a) + 1] + "\n".join(lines) + "\n" + s[b:]
        open(LUA, "w").write(s)
    print(out, os.path.getsize(out) // 1024, "KB")
    view = Image.new("RGBA", (1024, 1024), (86, 94, 98, 255))
    view.alpha_composite(sheet)
    view.convert("RGB").save(os.path.join(tmp, "steel_view.png"))


if __name__ == "__main__":
    main()
