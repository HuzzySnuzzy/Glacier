"""tools/art/hudfont.py: the HUD's own lettering: narrow, squared-off capitals and
figures cut out of clear crystal, for the Zombies HUD's device and the
cards' names (GlacierModules/HudFont writes with it). Roblox takes no font of
one's own, so it is a picture, each letter a piece of it.

    python3 tools/art/hudfont.py [folder]          (a few seconds)

writes assets/hud/hudfont.png and, in <folder>, words.png to look at; and puts
where each letter is, and how wide, into GlacierModules/HudFont.luau (between its
two marks). Wants numpy, scipy and Pillow.

Upload it (Studio: View > Asset Manager > Bulk Import) and put its id in
HudFont.SHEET.

Three times over, in greys for the game to colour: LARGE, thin, seen through, the
planes it would split along inside it, the figures alone; GLOW, the light behind
those; and SMALL, heavier and clearer, everything, for names at the size of a line
of text."""
import math
import os
import sys
from concurrent.futures import ProcessPoolExecutor

import numpy as np
from PIL import Image, ImageDraw
from scipy import ndimage

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
LUA = os.path.join(ROOT, "src/ReplicatedStorage/GlacierModules/HudFont.luau")
OUT = os.path.join(ROOT, "assets/hud/hudfont.png")
SHEET = 1024
X, Y = 0.27, 0.095                       # how far a corner is cut back, across and up
NARROW = 0.84                           # of the widths below
THICK = {"LARGE": (0.128, 0.112), "SMALL": (0.158, 0.138)}      # uprights, and what lies across
FIGURES = "0123456789-+/%"              # what there is LARGE


def ring(*p):
    return ("ring", list(p))


O_ = ring((X, 0), (0, Y), (0, 1 - Y), (X, 1), (1 - X, 1), (1, 1 - Y), (1, Y), (1 - X, 0))
P_ = [(0, 0), (0, 1), (1 - X, 1), (1, 1 - Y), (1, .45 + Y), (1 - X, .45), (0, .45)]
# Each letter: how wide (its height is 1), and the lines down the middle of its strokes,
# 0 to 1 across and up. A width of 0: as wide as a stroke is thick.
LETTERS = {
    "A": (.58, [(0, 0), (0, 1 - Y), (X, 1), (1 - X, 1), (1, 1 - Y), (1, 0)], [(0, .40), (1, .40)]),
    "B": (.57, ring((0, 0), (0, 1), (.70, 1), (.95, .91), (.95, .62), (.72, .53), (1, .44), (1, Y), (1 - X, 0)), [(0, .53), (.72, .53)]),
    "C": (.55, [(1, .68), (1, 1 - Y), (1 - X, 1), (X, 1), (0, 1 - Y), (0, Y), (X, 0), (1 - X, 0), (1, Y), (1, .32)]),
    "D": (.57, ring((0, 0), (0, 1), (.62, 1), (1, .87), (1, .13), (.62, 0))),
    "E": (.50, [(1, 1), (0, 1), (0, 0), (1, 0)], [(0, .52), (.80, .52)]),
    "F": (.50, [(1, 1), (0, 1), (0, 0)], [(0, .50), (.80, .50)]),
    "G": (.57, [(1, .70), (1, 1 - Y), (1 - X, 1), (X, 1), (0, 1 - Y), (0, Y), (X, 0), (1 - X, 0), (1, Y), (1, .44), (.52, .44)]),
    "H": (.58, [(0, 0), (0, 1)], [(1, 0), (1, 1)], [(0, .52), (1, .52)]),
    "I": (0, [(.5, 0), (.5, 1)]),
    "J": (.50, [(1, 1), (1, Y), (1 - X, 0), (X, 0), (0, Y), (0, .30)]),
    "K": (.58, [(0, 0), (0, 1)], [(1, 1), (1, .84), (.26, .52), (1, .22), (1, 0)]),
    "L": (.48, [(0, 1), (0, 0), (1, 0)]),
    "M": (.78, [(0, 0), (0, 1)], [(0, .93), (.5, .44), (1, .93)], [(1, 0), (1, 1)]),
    "N": (.61, [(0, 0), (0, 1)], [(0, .90), (1, .10)], [(1, 0), (1, 1)]),
    "O": (.58, O_),
    "P": (.56, P_),
    "Q": (.58, O_, [(.52, .26), (1.08, -.04)]),
    "R": (.57, P_, [(.50, .45), (1, .29), (1, 0)]),
    "S": (.55, [(1, .72), (1, 1 - Y), (1 - X, 1), (X, 1), (0, 1 - Y), (0, .66), (.24, .555), (.76, .455), (1, .35), (1, Y), (1 - X, 0), (X, 0), (0, Y), (0, .28)]),
    "T": (.56, [(0, 1), (1, 1)], [(.5, 1), (.5, 0)]),
    "U": (.58, [(0, 1), (0, Y), (X, 0), (1 - X, 0), (1, Y), (1, 1)]),
    "V": (.60, [(0, 1), (0, .40), (.5, .02), (1, .40), (1, 1)]),
    "W": (.80, [(0, 1), (0, 0)], [(0, .07), (.5, .56), (1, .07)], [(1, 1), (1, 0)]),
    "X": (.60, [(0, 1), (0, .82), (1, .20), (1, 0)], [(1, 1), (1, .82), (0, .20), (0, 0)]),
    "Y": (.60, [(0, 1), (0, .66), (.5, .44), (1, .66), (1, 1)], [(.5, .46), (.5, 0)]),
    "Z": (.54, [(0, 1), (1, 1), (1, .82), (0, .18), (0, 0), (1, 0)]),
    "0": (.57, O_),
    "1": (.36, [(1, 0), (1, 1), (0, .84)]),
    "2": (.55, [(0, .70), (0, 1 - Y), (X, 1), (1 - X, 1), (1, 1 - Y), (1, .62), (0, .16), (0, 0), (1, 0)]),
    "3": (.55, [(0, .74), (0, 1 - Y), (X, 1), (1 - X, 1), (.96, 1 - Y), (.96, .62), (.72, .53), (.34, .53)], [(.72, .53), (1, .44), (1, Y), (1 - X, 0), (X, 0), (0, Y), (0, .26)]),
    "4": (.58, [(.52, 1), (0, .40), (0, .24), (1.02, .24)], [(.74, .58), (.74, 0)]),
    "5": (.55, [(.96, 1), (0, 1), (0, .58), (1 - X, .58), (1, .58 - Y), (1, Y), (1 - X, 0), (X, 0), (0, Y), (0, .25)]),
    "6": (.57, [(1, .74), (1, 1 - Y), (1 - X, 1), (X, 1), (0, 1 - Y), (0, Y), (X, 0), (1 - X, 0), (1, Y), (1, .56 - Y), (1 - X, .56), (0, .56)]),
    "7": (.54, [(0, 1), (1, 1), (1, .78), (.38, .40), (.38, 0)]),
    "8": (.57, ring((X, 0), (0, Y), (0, .44), (.26, .53), (.04, .62), (.04, 1 - Y), (X, 1), (1 - X, 1), (.96, 1 - Y), (.96, .62), (.74, .53), (1, .44), (1, Y), (1 - X, 0)),
          [(.22, .53), (.78, .53)]),
    "9": (.57, [(0, .26), (0, Y), (X, 0), (1 - X, 0), (1, Y), (1, 1 - Y), (1 - X, 1), (X, 1), (0, 1 - Y), (0, .44 + Y), (X, .44), (1, .44)]),
    "-": (.36, [(0, .50), (1, .50)]),
    "+": (.52, [(0, .46), (1, .46)], [(.5, .22), (.5, .70)]),
    "/": (.46, [(0, 0), (0, .10), (1, .90), (1, 1)]),
    ".": (0, ("solid", [(0, 0), (1, 0), (1, .15), (0, .15)])),
    ",": (0, ("solid", [(0, 0), (.30, -.13), (.75, -.13), (1, .02), (1, .15), (0, .15)])),
    ":": (0, ("solid", [(0, .15), (1, .15), (1, .30), (0, .30)]), ("solid", [(0, .60), (1, .60), (1, .75), (0, .75)])),
    "'": (0, ("solid", [(.1, 1), (.9, 1), (.8, .72), (.2, .72)])),
    "!": (0, ("solid", [(0, 1), (1, 1), (.90, .28), (.10, .28)]), ("solid", [(0, 0), (1, 0), (1, .15), (0, .15)])),
    "?": (.53, [(0, .74), (0, 1 - Y), (X, 1), (1 - X, 1), (1, 1 - Y), (1, .62), (.5, .46), (.5, .28)], ("solid", [(.35, 0), (.65, 0), (.65, .15), (.35, .15)])),
    "&": (.64, [(1, .46), (1, .30), (.62, 0), (.30, 0), (0, .14), (0, .32), (.70, .66), (.70, .86), (.50, 1), (.34, 1), (.14, .86), (.14, .70), (1, 0)]),
    "(": (.32, [(1, 1), (0, .82), (0, .18), (1, 0)]),
    ")": (.32, [(0, 1), (1, .82), (1, .18), (0, 0)]),
    "%": (.80, ring((.14, .60), (0, .68), (0, .90), (.14, .98), (.24, .98), (.38, .90), (.38, .68), (.24, .60)), ring((.76, .02), (.62, .10), (.62, .32), (.76, .40), (.86, .40), (1, .32), (1, .10), (.86, .02)), [(.16, 0), (.84, 1)]),
    "inf": (.92, ring((.18, .22), (0, .36), (0, .64), (.18, .78), (.34, .78), (.66, .22), (.82, .22), (1, .36), (1, .64), (.82, .78), (.66, .78), (.34, .22))),
}
ICONS = ("lethal", "tactical")
THIN = {"&": .80, "%": .62, "8": .92, "B": .94, "+": .86, "-": .95}


def outline(points, tv, th, closed):
    """The two sides of a stroke down `points`, corners mitred."""
    n = len(points)
    P = [np.array(p, float) for p in points]

    def half(d):                                    # thinner lying down than standing
        d = d / np.linalg.norm(d)
        return (tv * d[1] ** 2 + th * d[0] ** 2) / 2
    segs = [(P[i], P[(i + 1) % n]) for i in range(n if closed else n - 1)]
    sides = ([], [])
    for i in range(n):
        before = segs[i - 1] if (closed or i > 0) else None
        after = segs[i % len(segs)] if (closed or i < n - 1) else None
        for s, side in ((1, sides[0]), (-1, sides[1])):
            lines = []
            for seg in (before, after):
                if seg is None:
                    continue
                d = seg[1] - seg[0]
                u = d / np.linalg.norm(d)
                lines.append((seg[0] + s * half(d) * np.array((-u[1], u[0])), u))
            if len(lines) == 1:
                at, u = lines[0]
                side.append(P[i] + (at - (before or after)[0]))
                continue
            (a, u), (b, v) = lines
            cross = u[0] * v[1] - u[1] * v[0]
            if abs(cross) < 1e-6:
                side.append(P[i] + (a - before[0]))
                continue
            t = ((b - a)[0] * v[1] - (b - a)[1] * v[0]) / cross
            side.append(a + u * t)
    return sides


def soften(points, closed):
    """Corners cut twice at a slant made round: the letters are squares with their
    corners turned, as on an instrument. Square corners stay so."""
    n, out = len(points), []
    P = [np.array(p, float) for p in points]
    for i, p in enumerate(P):
        if not closed and i in (0, n - 1):
            out.append(p)
            continue
        a, b = P[i - 1] - p, P[(i + 1) % n] - p
        la, lb = np.linalg.norm(a), np.linalg.norm(b)
        turn = 180 - math.degrees(math.acos(np.clip(np.dot(a, b) / (la * lb), -1, 1)))
        if turn < 6 or turn > 72:
            out.append(p)
            continue
        r = min(la, lb) / 2
        a, b = p + a / la * r, p + b / lb * r
        out += [a * (1 - t) ** 2 + p * 2 * t * (1 - t) + b * t * t for t in np.linspace(0, 1, 9)]
    # (Where one curve ends and the next begins is one point, not two.)
    kept = [p for i, p in enumerate(out) if (i == 0 and not closed) or np.linalg.norm(p - out[i - 1]) > 1e-5]
    return kept


def shape(name, size, k, pad):
    """The letter as a mask, its foot `pad` up from the bottom; k px high."""
    wide, *strokes = LETTERS[name]
    thin = THIN.get(name, 1)
    tv, th = (t * thin for t in THICK[size])
    wide = wide * NARROW if wide else tv
    w, h = int(wide * k + 2 * pad), int(k + 2 * pad)
    im = Image.new("1", (w, h))
    d = ImageDraw.Draw(im)

    def fill(loop):
        d.polygon([(pad + x * k, h - pad - y * k) for x, y in loop], fill=1)

    def place(p):
        return (tv / 2 + p[0] * (wide - tv), th / 2 + p[1] * (1 - th))
    for one in strokes:
        if isinstance(one, tuple) and one[0] == "solid":
            fill([(x * wide, y) for x, y in one[1]])
            continue
        closed = isinstance(one, tuple)
        pts = [np.array(place(p)) for p in (one[1] if closed else one)]
        if not closed:                              # out to the edge at its ends
            for end, next_ in ((0, 1), (-1, -2)):
                u = pts[end] - pts[next_]
                u = u / np.linalg.norm(u)
                pts[end] = pts[end] + u * (th / 2 * abs(u[1]) + (tv / 2 if abs(u[0]) > 0.98 else 0) * abs(u[0]))
        pts = soften(pts, closed)
        a, b = outline(pts, tv, th, closed)
        n = len(a)
        for i in range(n if closed else n - 1):     # (each on its own: a stroke may run over itself)
            fill([a[i], a[(i + 1) % n], b[(i + 1) % n], b[i]])
    # All cut off along the same two lines: where two strokes meet in a point (a 1, an M)
    # it would stand out over the others.
    out = np.array(im)
    out[:int(round(h - pad - k))] = False
    if name != ",":
        out[int(round(h - pad)):] = False
    out[:, :int(round(pad))] = False
    out[:, int(round(pad + wide * k)):] = False
    return out


def icon(name, k, pad):
    """What you throw: as high as a letter."""
    wide = .74 if name == "lethal" else .56
    w, h = int(wide * k + 2 * pad), int(k + 2 * pad)
    im = Image.new("L", (w, h))
    d = ImageDraw.Draw(im)

    def poly(points, on=1):
        d.polygon([(pad + x * wide * k, h - pad - y * k) for x, y in points], fill=255 * on)

    def bar(x0, y0, x1, y1, on=1):
        poly([(x0, y0), (x1, y0), (x1, y1), (x0, y1)], on)
    if name == "lethal":                            # a pineapple: its ribs, the neck, the lever down its side, the ring
        poly([(.24, 0), (.58, 0), (.76, .13), (.82, .32), (.76, .54), (.60, .66), (.22, .66), (.06, .54), (0, .32), (.06, .13)])
        for y in (.19, .40):
            bar(-.1, y, 1, y + .045, 0)
        for x in (.245, .515):
            bar(x, 0, x + .055, .66, 0)
        bar(.24, .70, .58, .80)
        bar(.20, .84, .70, .95)
        poly([(.66, .95), (.80, .95), (1.0, .66), (1.0, .34), (.90, .34), (.90, .62), (.70, .84)])
        d.ellipse([pad - .02 * k, h - pad - 1.0 * k, pad + .20 * k, h - pad - .78 * k], outline=255, width=max(int(.05 * k), 1))
    else:                                           # a canister: holes in bands, a cap, its lever
        poly([(.06, 0), (.72, 0), (.78, .05), (.78, .66), (.70, .72), (.08, .72), (0, .66), (0, .05)])
        for y in (.17, .47):
            bar(-.1, y, 1, y + .04, 0)
        for y in (.27, .57):
            for x in (.13, .35, .57):
                bar(x, y, x + .11, y + .09, 0)
        bar(.20, .76, .60, .85)
        bar(.14, .88, .72, .98)
        poly([(.66, .98), (.82, .98), (1.0, .70), (1.0, .30), (.88, .30), (.88, .64), (.70, .86)])
    return np.asarray(im) > 127


def light(mask, k, size, seed):
    """Value and alpha of a letter cut out of clear crystal, at the same size."""
    h, w = mask.shape
    y, x = np.mgrid[0:h, 0:w]
    solid = mask.astype(float)
    m = np.clip(ndimage.gaussian_filter(solid, k * 0.006), 0, 1)
    if size == "GLOW":
        a = 0.50 * ndimage.gaussian_filter(solid, k * 0.035) + 0.70 * ndimage.gaussian_filter(solid, k * 0.095)
        return np.ones_like(m), np.clip(a, 0, 1)
    large = size == "LARGE"
    d = ndimage.distance_transform_edt(mask)
    gy, gx = np.gradient(ndimage.gaussian_filter(d, k * 0.007))
    n = np.hypot(gx, gy) + 1e-6
    lit = (gx * 0.55 + gy * 0.84) / n                       # 1 where its side faces up and to the left, -1 away
    line = np.exp(-(d / (k * (0.014 if large else 0.026))) ** 2)
    side = np.clip(1 - d / (k * (0.040 if large else 0.055)), 0, 1) > 0      # the cut edge, sloping in; flat inside it
    side = ndimage.gaussian_filter(side.astype(float), k * 0.003)
    # Its flat: planes of cleavage inside, long and on the slant, each letting through its own share.
    g = np.random.default_rng(seed)
    u, v = (x * 0.80 + y * 0.60) / k, (-x * 0.60 + y * 0.80) / k
    pts = np.stack([g.uniform(-0.2, 1.7, 90), g.uniform(-1.1, 1.1, 90)], -1)
    share = g.random(90)
    far = np.stack([np.hypot((u - a) * 1.9, (v - b) * 0.75) for a, b in pts])
    two = np.argsort(far, axis=0)[:2]
    near = np.take_along_axis(far, two, 0)
    plane = share[two[0]]
    seam = np.exp(-((near[1] - near[0]) / 0.012) ** 2)
    down = np.clip(y / h, 0, 1)
    if large:
        flat = 0.06 + 0.56 * plane ** 2 + 0.42 * seam + 0.10 * (1 - down)
        slope = np.where(lit > 0, 0.45 + 0.55 * lit, 0.10 + 0.66 * np.clip(-lit, 0, 1) ** 3)      # lit; and where it comes out again
        a = flat * (1 - side) + slope * side
        a = np.clip(a + 1.0 * line, 0, 1)
        value = np.clip(0.94 + 0.06 * line + 0.06 * seam + 0.06 * lit * side, 0, 1)
    else:
        flat = 0.58 + 0.26 * plane + 0.14 * (1 - down)
        a = np.clip(flat * (1 - side) + (0.84 + 0.16 * lit) * side + 1.0 * line, 0, 1)
        value = np.ones_like(a)
    a = a * m
    # A soft dark edge, to read on anything.
    reach, much = (0.055, 0.50) if large else (0.11, 0.62)
    dark = np.clip(1 - ndimage.distance_transform_edt(~mask) / (k * reach), 0, 1) ** 1.3 * much * (1 - m)
    whole = a + dark * (1 - a)
    return np.where(whole > 1e-4, value * a / np.maximum(whole, 1e-4), 0), whole


def draw(job):
    size, name, cap, pad, fine = job
    line = cap + 2 * pad
    big = icon(name, cap * fine, pad * fine) if name in ICONS else shape(name, "SMALL" if size == "SMALL" else "LARGE", cap * fine, pad * fine)
    v, a = light(big, cap * fine, size, sum(map(ord, name)) * 7 + 3)
    w = big.shape[1] // fine
    v, a = v[:line * fine, :w * fine], a[:line * fine, :w * fine]
    alpha = a.reshape(line, fine, w, fine).mean((1, 3))
    return name, w, np.where(alpha > 1e-4, (v * a).reshape(line, fine, w, fine).mean((1, 3)) / np.maximum(alpha, 1e-4), 0), alpha


def main():
    tmp = sys.argv[1] if len(sys.argv) > 1 else os.path.join(ROOT, "out")
    os.makedirs(tmp, exist_ok=True)
    sheet = np.zeros((SHEET, SHEET, 2))
    tables = {}
    top = 0
    for size, cap, pad, fine in (("LARGE", 116, 6, 4), ("GLOW", 58, 18, 4), ("SMALL", 44, 6, 6)):
        line = cap + 2 * pad
        x, table = 0, []
        names = (sorted(LETTERS) if size == "SMALL" else sorted(FIGURES) + ["inf"]) + list(ICONS)
        jobs = [(size, name, cap, pad, fine) for name in names]
        with ProcessPoolExecutor(4) as pool:
            drawn = list(pool.map(draw, jobs))
        for name, w, value, alpha in drawn:
            if x + w > SHEET:
                x, top = 0, top + line
            sheet[top:top + line, x:x + w] = np.dstack([value, alpha])
            table.append((name, x, top, w))
            x += w
        top += line
        tables[size] = (cap, pad, line, table)
    assert top <= SHEET, top
    rgba = np.dstack([sheet[..., 0]] * 3 + [sheet[..., 1]])
    Image.fromarray((np.clip(rgba, 0, 1) * 255 + 0.5).astype(np.uint8), "RGBA").save(OUT, optimize=True)
    text = []
    for size, (cap, pad, line, table) in tables.items():
        text.append("HudFont.%s = { cap = %d, pad = %d, line = %d, at = {" % (size, cap, pad, line))
        row = "\t"
        for name, x, y, w in table:
            key = "\\226\\136\\158" if name == "inf" else name       # (its bytes: plain Lua reads them too)
            one = '["%s"] = { %d, %d, %d }, ' % (key, x, y, w)
            if len(row) + len(one) > 128:
                text.append(row.rstrip())
                row = "\t"
            row += one
        text += [row.rstrip(), "} }"]
    lua = open(LUA).read()
    a, b = "-- (hudfont.py writes from here", "-- (to here)"
    i, j = lua.index("\n", lua.index(a)) + 1, lua.index(b)
    open(LUA, "w").write(lua[:i] + "\n".join(text) + "\n" + lua[j:])
    print("the sheet is used down to", top)

    # ---- some words in it ----
    view = np.zeros((760, 1100, 3)) + np.array((0.045, 0.13, 0.27))

    def write(size, words, x, y, cap, tint, gap=0.09):
        cap0, pad, line, table = tables[size]
        where = {n: (px, py, w) for n, px, py, w in table}
        k = cap / cap0
        for c in words if isinstance(words, list) else words.upper():
            if c == " ":
                x += 0.30 * cap
                continue
            px, py, w = where[c]
            src = Image.fromarray((np.clip(rgba[py:py + line, px:px + w], 0, 1) * 255).astype(np.uint8), "RGBA")
            nw, nh = max(int(round(w * k)), 1), max(int(round(line * k)), 1)
            p = np.asarray(src.resize((nw, nh), Image.LANCZOS), float) / 255
            ox, oy = int(round(x - pad * k)), int(round(y - pad * k))
            part = view[oy:oy + nh, ox:ox + nw]
            q = p[:part.shape[0], :part.shape[1]]
            part[:] = part * (1 - q[..., 3:]) + q[..., :3] * np.array(tint) / 255 * q[..., 3:]
            x += (w - 2 * pad) * k + gap * cap
        return x
    ice, blue, hot, red, violet, gold = (222, 245, 255), (40, 160, 255), (255, 214, 200), (255, 60, 40), (196, 128, 255), (255, 190, 84)

    def figures(words, x, y, cap, core, glow):
        write("GLOW", words, x, y, cap, glow)
        return write("LARGE", words, x, y, cap, core)
    figures("0123456789", 30, 30, 116, ice, blue)
    figures(["5", "inf", "lethal", "tactical"], 740, 30, 90, hot, red)
    figures("24", 40, 190, 50, ice, blue)
    figures("96", 110, 205, 26, ice, blue)
    figures("150", 200, 190, 46, ice, blue)
    figures("5", 330, 190, 50, hot, red)
    for i, (words, t) in enumerate((("AK-47", ice), ("M1897 Trench Gun", ice), ("Dead of Winter", gold), ("Avalanche", violet), ("Gale Cannon: Lance", ice))):
        write("SMALL", words, 30 + 215 * i, 300, 14, t)
        write("SMALL", words, 30 + 215 * i, 335, 20, t)
    write("SMALL", "ABCDEFGHIJKLM", 30, 390, 44, ice)
    write("SMALL", "NOPQRSTUVWXYZ", 30, 460, 44, ice)
    write("SMALL", "-+/.,:'!?&()%", 30, 530, 44, violet)
    write("SMALL", "The quick brown fox jumps over 13 lazy dogs", 30, 600, 30, ice)
    write("SMALL", "24 96 150 300 1 2 80 38 Z B 4 N ALT", 30, 680, 26, ice)
    Image.fromarray((np.clip(view, 0, 1) * 255).astype(np.uint8)).save(os.path.join(tmp, "words.png"))


if __name__ == "__main__":
    main()
