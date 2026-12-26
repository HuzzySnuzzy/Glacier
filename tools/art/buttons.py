"""tools/art/buttons.py: the controllers' buttons, for prompts (GlacierModules/ButtonIcons):
a PlayStation 5 pad's in the first row and a half, an Xbox one's after, all drawn here.

    python3 tools/art/buttons.py [folder]     (a few seconds)

writes assets/hud/buttons.png, and into [folder] a look at them on dark and light. Wants
Pillow and a bold font (FONT, or Oswald if it finds it).

Upload it (Studio: View > Asset Manager > Bulk Import) and put its id in
ReplicatedStorage/GlacierModules/ButtonIcons.SHEET.

128 px each, eight across, in ORDER: the PlayStation ones, then the Xbox ones."""
import math
import os
import sys

from PIL import Image, ImageDraw, ImageFilter, ImageFont

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
FONT = os.environ.get("FONT", "oswald.ttf")
CELL, ACROSS, UP = 128, 8, 6
N = CELL * UP                       # what one is drawn at
ORDER = ["buttona", "buttonb", "buttonx", "buttony", "buttonl1", "buttonr1", "buttonl2", "buttonr2",
         "buttonl3", "buttonr3", "buttonstart", "buttonselect", "dpadup", "dpaddown", "dpadleft", "dpadright",
         "dpad", "leftstick", "rightstick", "touchpad"]

BODY, BODY2 = (38, 42, 50), (20, 22, 28)       # a button: its top, its foot
RIM, INK = (214, 224, 232), (244, 248, 250)
OFF = (140, 150, 162)                           # an arm of the pad that is not meant
ARM, ARM2 = (92, 101, 114), (66, 74, 86)        # and its face
PS = {"buttona": (122, 178, 255), "buttonb": (255, 106, 104), "buttonx": (255, 138, 208), "buttony": (72, 224, 178)}
XB = {"buttona": (126, 214, 74), "buttonb": (255, 92, 82), "buttonx": (74, 168, 255), "buttony": (255, 202, 52)}


def p(v):
    return v * N


def font(size):
    return ImageFont.truetype(FONT, int(size * N))


class Icon:
    """One, drawn large: shapes are masks, filled down from one colour to another."""

    def __init__(self):
        self.im = Image.new("RGBA", (N, N), (0, 0, 0, 0))

    def mask(self, draw):
        m = Image.new("L", (N, N), 0)
        draw(ImageDraw.Draw(m))
        return m

    def fill(self, m, top, foot=None, alpha=1.0):
        foot = foot or top
        ramp = Image.new("RGBA", (1, N))
        for y in range(N):
            t = y / (N - 1)
            ramp.putpixel((0, y), tuple(int(a + (b - a) * t) for a, b in zip(top, foot)) + (255,))
        layer = ramp.resize((N, N))
        layer.putalpha(m.point(lambda v: int(v * alpha)))
        self.im = Image.alpha_composite(self.im, layer)

    def body(self, shape, rim=RIM, width=0.034, face=(BODY, BODY2)):
        """A button: a dark edge to stand off anything, a light rim, and its face."""
        edge = self.mask(shape)
        grown = edge.filter(ImageFilter.GaussianBlur(p(0.016))).point(lambda v: min(255, v * 5))
        self.fill(grown, (6, 7, 10), alpha=0.85)
        self.fill(edge, rim, tuple(int(c * 0.66) for c in rim))
        inner = erode(edge, width)
        self.fill(inner, *face)
        # (light along the top of the face)
        shine = Image.new("L", (N, N), 0)
        ImageDraw.Draw(shine).ellipse([p(-0.1), p(-0.62), p(1.1), p(0.46)], fill=34)
        self.fill(Image.composite(shine, Image.new("L", (N, N), 0), inner), (255, 255, 255))

    def ink(self, draw, colour=INK):
        m = self.mask(draw)
        glow = m.filter(ImageFilter.GaussianBlur(p(0.03)))
        self.fill(glow, colour, alpha=0.35)
        self.fill(m, tuple(min(255, int(c * 1.06) + 6) for c in colour), colour)

    def text(self, words, size, colour=INK, at=(0.5, 0.5), wide=0.0):
        f = font(size)
        box = f.getbbox(words)
        w, h = box[2] - box[0], box[3] - box[1]
        x, y = p(at[0]) - w / 2 - box[0], p(at[1]) - h / 2 - box[1]
        self.ink(lambda d: d.text((x, y), words, font=f, fill=255, stroke_width=int(p(wide)), stroke_fill=255), colour)

    def done(self):
        return self.im.resize((CELL, CELL), Image.LANCZOS)


def erode(m, by):
    """In from its edge by `by` (of a cell), corners kept round."""
    n = 256
    small = m.resize((n, n), Image.LANCZOS)
    r = by * n
    out = small.point(lambda v: 255 if v > 127 else 0)
    from PIL import ImageChops
    keep = out
    for k in range(24):
        a = k * math.pi / 12
        keep = ImageChops.darker(keep, ImageChops.offset(out, round(math.cos(a) * r), round(math.sin(a) * r)))
    keep = keep.resize((N, N), Image.BICUBIC).filter(ImageFilter.GaussianBlur(p(0.006)))
    return keep.point(lambda v: max(0, min(255, (v - 96) * 4)))


def line(d, pts, w):
    d.line([(p(x), p(y)) for x, y in pts], fill=255, width=int(p(w)), joint="curve")
    for x, y in pts:
        r = w / 2
        d.ellipse([p(x - r), p(y - r), p(x + r), p(y + r)], fill=255)


def disc(d, r=0.45, at=(0.5, 0.5)):
    d.ellipse([p(at[0] - r), p(at[1] - r), p(at[0] + r), p(at[1] + r)], fill=255)


def face(ps, name):
    i, w = Icon(), 0.075
    c = (PS if ps else XB)[name]
    i.body(disc)
    if not ps:
        i.text({"buttona": "A", "buttonb": "B", "buttonx": "X", "buttony": "Y"}[name], 0.52, c, wide=0.012)
    elif name == "buttona":
        i.ink(lambda d: (line(d, [(0.33, 0.33), (0.67, 0.67)], w), line(d, [(0.67, 0.33), (0.33, 0.67)], w)), c)
    elif name == "buttonb":
        i.ink(lambda d: d.ellipse([p(0.29), p(0.29), p(0.71), p(0.71)], outline=255, width=int(p(w))), c)
    elif name == "buttonx":
        i.ink(lambda d: line(d, [(0.34, 0.34), (0.66, 0.34), (0.66, 0.66), (0.34, 0.66), (0.34, 0.34)], w), c)
    else:
        i.ink(lambda d: line(d, [(0.5, 0.27), (0.715, 0.635), (0.285, 0.635), (0.5, 0.27)], w), c)
    return i


def poly(pts, r):
    """A shape with its corners rounded: its middle, and a pen round it."""
    def draw(d):
        d.polygon([(p(x), p(y)) for x, y in pts], fill=255)
        line(d, pts + pts[:1], r)
    return draw


def shoulder(ps, name):
    i, left = Icon(), name.startswith("buttonl")
    top = name.endswith("1")          # the bumper; else the trigger under it
    if top:
        pts = [(0.11, 0.40), (0.25, 0.26), (0.89, 0.26), (0.89, 0.74), (0.11, 0.74)]
        if ps:
            pts = [(0.12, 0.34), (0.20, 0.26), (0.80, 0.26), (0.88, 0.34), (0.88, 0.74), (0.12, 0.74)]
        r, y, size = 0.10, 0.50, 0.42
    else:
        pts = [(0.17, 0.44), (0.27, 0.20), (0.44, 0.11), (0.83, 0.11), (0.83, 0.84), (0.17, 0.84)]
        if ps:
            pts = [(0.17, 0.34), (0.29, 0.13), (0.71, 0.13), (0.83, 0.34), (0.79, 0.84), (0.21, 0.84)]
        r, y, size = 0.10, 0.52, 0.43
    if not left:
        pts = [(1 - x, y_) for x, y_ in pts][::-1]
    i.body(poly(pts, r))
    words = {"1": "L1" if left else "R1", "2": "L2" if left else "R2"}[name[-1]] if ps else (
        ("L" if left else "R") + ("B" if top else "T"))
    i.text(words, size, at=(0.5, y), wide=0.006)
    return i


def stick(ps, name, press):
    """The stick from above: pressed (arrows in at it), or pushed about (arrows out)."""
    i, left = Icon(), name in ("buttonl3", "leftstick")
    i.body(disc, width=0.03)
    i.fill(i.mask(lambda d: d.ellipse([p(0.2), p(0.2), p(0.8), p(0.8)], outline=255, width=int(p(0.022)))), OFF)
    if press:
        i.text(("L3" if left else "R3") if ps else ("LS" if left else "RS"), 0.31, at=(0.5, 0.47), wide=0.006)
        i.ink(lambda d: d.polygon([(p(0.42), p(0.685)), (p(0.58), p(0.685)), (p(0.5), p(0.765))], fill=255), (255, 196, 92))
        return i
    i.text("L" if left else "R", 0.34, wide=0.006)
    for a in range(4):
        t = a * math.pi / 2

        def at(x, y, t=t):
            return (p(0.5 + x * math.cos(t) - y * math.sin(t)), p(0.5 + x * math.sin(t) + y * math.cos(t)))
        i.ink(lambda d, at=at: d.polygon([at(0.405, 0), (at(0.335, -0.065)), at(0.335, 0.065)], fill=255), (255, 196, 92))
    return i


def dpad(ps, way):
    i = Icon()
    turn = {"dpadright": 0, "dpaddown": 1, "dpadleft": 2, "dpadup": 3}
    lit = turn.get(way)

    def at(x, y, t):
        a = t * math.pi / 2
        c, s = round(math.cos(a)), round(math.sin(a))
        return (0.5 + x * c - y * s, 0.5 + x * s + y * c)
    if ps:                            # four keys, each to a point at the middle
        arm = [(0.085, 0), (0.205, -0.125), (0.425, -0.125), (0.425, 0.125), (0.205, 0.125)]
        for t in range(4):
            if lit == t:
                continue
            i.body(poly([at(x, y, t) for x, y in arm], 0.06), rim=RIM if lit is None else OFF, width=0.026,
                   face=(BODY, BODY2) if lit is None else (ARM, ARM2))
        if lit is not None:
            i.body(poly([at(x, y, lit) for x, y in arm], 0.085), rim=(255, 255, 255), width=0.02, face=((255, 255, 255), (222, 234, 242)))
    else:                             # a cross on its dish
        i.body(disc, rim=OFF, width=0.026)
        a, b = 0.13, 0.36
        cross = [(-a, -b), (a, -b), (a, -a), (b, -a), (b, a), (a, a), (a, b), (-a, b), (-a, a), (-b, a), (-b, -a), (-a, -a)]
        i.body(poly([(0.5 + x, 0.5 + y) for x, y in cross], 0.035), rim=RIM if lit is None else OFF, width=0.026, face=(ARM, ARM2))
        if lit is not None:
            i.ink(poly([at(x, y, lit) for x, y in [(0.12, -0.1), (0.35, -0.1), (0.35, 0.1), (0.12, 0.1)]], 0.05))
    if lit is None:                   # any way of the four
        for t in range(4):
            x = 0.31 if ps else 0.27
            i.ink(lambda d, t=t: d.polygon([(p(u), p(v)) for u, v in (at(x + 0.075, 0, t), at(x - 0.04, -0.085, t), at(x - 0.04, 0.085, t))], fill=255))
    return i


def small(ps, name):
    i = Icon()
    if not ps:
        i.body(lambda d: disc(d, 0.40))
        if name == "buttonstart":     # three lines
            i.ink(lambda d: [line(d, [(0.34, y), (0.66, y)], 0.052) for y in (0.385, 0.5, 0.615)])
        elif name == "buttonselect":  # one window over another
            i.ink(lambda d: d.rounded_rectangle([p(0.30), p(0.33), p(0.58), p(0.56)], p(0.03), outline=255, width=int(p(0.045))))
            i.fill(i.mask(lambda d: d.rounded_rectangle([p(0.395), p(0.415), p(0.725), p(0.695)], p(0.04), fill=255)), BODY2)
            i.ink(lambda d: d.rounded_rectangle([p(0.42), p(0.44), p(0.70), p(0.67)], p(0.03), outline=255, width=int(p(0.045))))
        else:                         # share
            i.ink(lambda d: (line(d, [(0.5, 0.31), (0.5, 0.55)], 0.05), line(d, [(0.41, 0.39), (0.5, 0.30), (0.59, 0.39)], 0.05),
                             line(d, [(0.34, 0.52), (0.34, 0.67), (0.66, 0.67), (0.66, 0.52)], 0.05)))
        return i
    if name == "touchpad":
        i.body(poly([(0.13, 0.28), (0.87, 0.28), (0.80, 0.72), (0.20, 0.72)], 0.09))
        i.ink(lambda d: (disc(d, 0.055, (0.5, 0.47)), d.ellipse([p(0.385), p(0.355), p(0.615), p(0.585)], outline=255, width=int(p(0.03)))))
        return i
    # (Both are little upright keys; what is printed over them is put on them here.)
    i.body(poly([(0.40, 0.23), (0.60, 0.23), (0.60, 0.77), (0.40, 0.77)], 0.36))
    if name == "buttonstart":
        i.ink(lambda d: [line(d, [(0.37, y), (0.63, y)], 0.055) for y in (0.38, 0.5, 0.62)])
    else:
        i.ink(lambda d: (line(d, [(0.5, 0.36), (0.5, 0.60)], 0.055), line(d, [(0.345, 0.43), (0.40, 0.61)], 0.055),
                         line(d, [(0.655, 0.43), (0.60, 0.61)], 0.055)))
    return i


def make(ps, name):
    if name in PS:
        return face(ps, name)
    if name in ("buttonl1", "buttonr1", "buttonl2", "buttonr2"):
        return shoulder(ps, name)
    if name in ("buttonl3", "buttonr3"):
        return stick(ps, name, True)
    if name in ("leftstick", "rightstick"):
        return stick(ps, name, False)
    if name.startswith("dpad"):
        return dpad(ps, name)
    return small(ps, name)


def main():
    icons = [make(ps, name).done() for ps in (True, False) for name in ORDER]
    sheet = Image.new("RGBA", (CELL * ACROSS, CELL * math.ceil(len(icons) / ACROSS)), (0, 0, 0, 0))
    for n, im in enumerate(icons):
        sheet.paste(im, (n % ACROSS * CELL, n // ACROSS * CELL))
    # (Clear pixels in a grey like the rims', so no edge goes dark when it is drawn small.)
    clear = Image.new("RGBA", sheet.size, (120, 126, 134, 0))
    sheet = Image.composite(sheet, clear, sheet.getchannel("A").point(lambda v: 255 if v else 0))
    out = os.path.join(ROOT, "assets", "hud", "buttons.png")
    sheet.save(out, optimize=True)
    print(out, sheet.size, os.path.getsize(out) // 1024, "KB")
    if len(sys.argv) > 1:
        os.makedirs(sys.argv[1], exist_ok=True)
        look = Image.new("RGB", (sheet.width, sheet.height * 2 + 90), (22, 25, 30))
        look.paste((176, 186, 192), (0, sheet.height, sheet.width, sheet.height * 2))
        for y in (0, sheet.height):
            look.paste(sheet, (0, y), sheet)
        for n, im in enumerate(icons):
            tiny = im.resize((24, 24), Image.LANCZOS)
            look.paste(tiny, (8 + n % 20 * 50, sheet.height * 2 + 12 + n // 20 * 36), tiny)
        look.save(os.path.join(sys.argv[1], "buttons_look.png"))


if __name__ == "__main__":
    main()
