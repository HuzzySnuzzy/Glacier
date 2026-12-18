"""Draws the textures light glare and lens flares use (Player/Flares) into
assets/flares/: white shapes on transparency, so the game tints each one the
light's colour (ImageColor3); the rainbow halo is the one in colour.

    python3 tools/make_flare_textures.py

Upload the PNGs (Studio: View > Asset Manager > Bulk Import) and paste each
id into src/ReplicatedStorage/GlacierModules/FlareImages.luau. Pure Python (no Pillow):
tune the shapes below and run it again.
"""
import colorsys
import math
import os
import struct
import zlib

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "assets", "flares")


def smoothstep(a, b, x):
    if a == b:
        return 0.0 if x < a else 1.0
    t = max(0.0, min(1.0, (x - a) / (b - a)))
    return t * t * (3 - 2 * t)


def write_png(path, w, h, rows):
    """rows: h byte strings of w RGBA pixels each."""
    def chunk(kind, data):
        body = kind + data
        return struct.pack(">I", len(data)) + body + struct.pack(">I", zlib.crc32(body) & 0xFFFFFFFF)
    raw = b"".join(b"\x00" + row for row in rows)   # filter 0 on every row
    with open(path, "wb") as f:
        f.write(b"\x89PNG\r\n\x1a\n")
        f.write(chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 6, 0, 0, 0)))
        f.write(chunk(b"IDAT", zlib.compress(raw, 9)))
        f.write(chunk(b"IEND", b""))


def byte(v):
    return int(max(0.0, min(1.0, v)) * 255 + 0.5)


def save(name, w, h, fn, colour=False):
    """fn(x, y) -> alpha (0..1), or (r, g, b, a) when colour; x, y in -1..1."""
    rows = []
    for j in range(h):
        y = (j + 0.5) / h * 2 - 1
        row = bytearray()
        for i in range(w):
            x = (i + 0.5) / w * 2 - 1
            v = fn(x, y)
            if colour:
                r, g, b, a = v
                row += bytes((byte(r), byte(g), byte(b), byte(a)))
            else:
                row += bytes((255, 255, 255, byte(v)))
        rows.append(bytes(row))
    write_png(os.path.join(OUT, name + ".png"), w, h, rows)
    print("wrote", name + ".png", w, "x", h)


# GLOW: a soft round glow, a bright middle with a long tail, nothing at the edge.
def glow(x, y):
    r = math.hypot(x, y)
    # Summing to 1 at the middle, so the peak is round rather than clipped flat.
    a = 0.55 * math.exp(-(r / 0.12) ** 2) + 0.33 * math.exp(-(r / 0.32) ** 2) + 0.12 * math.exp(-(r / 0.66) ** 2)
    return a * (1 - smoothstep(0.82, 1.0, r))


# STAR: diffraction spikes -- four lines through the middle, the upright pair
# longer, thinning toward their tips, with a small glow at the heart.
STAR_LINES = [(0.0, 1.0), (90.0, 1.0), (45.0, 0.62), (135.0, 0.62)]


def star(x, y):
    r = math.hypot(x, y)
    a = 0.0
    for deg, length in STAR_LINES:
        p = math.radians(deg)
        along = abs(x * math.cos(p) + y * math.sin(p))
        across = abs(-x * math.sin(p) + y * math.cos(p))
        if along >= length:
            continue
        width = 0.012 + 0.018 * (1 - along / length)
        a += math.exp(-(across / width) ** 2) * (1 - along / length) ** 1.6
    a += 0.8 * math.exp(-(r / 0.07) ** 2)
    return min(a, 1.0) * (1 - smoothstep(0.92, 1.0, r))


# STREAK: the long horizontal line of an anamorphic lens: thin, brightest
# in the middle, fading out along its length.
def streak(x, y):
    along = abs(x)
    core = math.exp(-(y / 0.10) ** 2) * (1 - along) ** 1.4
    soft = 0.35 * math.exp(-(y / 0.35) ** 2) * (1 - along) ** 3
    return core + soft


# RING: a ghost seen as a thin bright circle with a faint inside.
def ring(x, y):
    r = math.hypot(x, y)
    return 0.85 * math.exp(-((r - 0.82) / 0.045) ** 2) + 0.07 * (1 - smoothstep(0.7, 0.84, r))


# HEX: the lens's iris -- a six-sided ghost, faint inside, brighter at its rim.
def hexagon_distance(x, y):
    x, y = abs(x), abs(y)
    return max(x * math.cos(math.radians(30)) + y * math.sin(math.radians(30)), y)


def hexagon(x, y):
    d = hexagon_distance(x, y) / 0.86
    inside = 1 - smoothstep(0.96, 1.0, d)
    rim = math.exp(-((d - 0.97) / 0.035) ** 2)
    return inside * 0.32 + rim * 0.45


# DISC: a soft round ghost, even inside, softening at its edge.
def disc(x, y):
    r = math.hypot(x, y)
    return 0.5 * (1 - smoothstep(0.7, 0.98, r)) + 0.2 * (1 - smoothstep(0.0, 0.9, r))


# HALO: the rainbow ring a bright light throws round the middle of the
# screen -- blue on its inside, red on its outside.
def halo(x, y):
    r = math.hypot(x, y)
    inner, outer = 0.66, 0.9
    # A band with soft edges, even across, so every colour in it shows.
    a = 0.55 * smoothstep(inner - 0.04, inner + 0.03, r) * (1 - smoothstep(outer - 0.03, outer + 0.04, r))
    t = max(0.0, min(1.0, (r - inner) / (outer - inner)))
    hue = 0.75 - 0.75 * t   # violet in, red out
    cr, cg, cb = colorsys.hsv_to_rgb(hue, 0.75, 1.0)
    return cr, cg, cb, a


if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    save("glow", 256, 256, glow)
    save("star", 512, 512, star)
    save("streak", 1024, 64, streak)
    save("ring", 256, 256, ring)
    save("hex", 256, 256, hexagon)
    save("disc", 128, 128, disc)
    save("halo", 512, 512, halo, colour=True)
