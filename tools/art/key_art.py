"""tools/art/key_art.py: the game's icon and thumbnails, for its page on Roblox.

    python3 tools/art/key_art.py <picture> <out folder> [--draft] [--title NAME]

  <picture>  icon: <out>/icon_512.png and icon_1024.png (no words on it);
             main, zombies, multiplayer: <out>/clean/<picture>.jpg, a
             thumbnail without words, some minutes each; loading: the loading
             screen's, <out>/clean/loading.jpg (nobody in it, and no guns); letter: the name set
             over those, <out>/thumbnail_<picture>.jpg, under a minute (so
             another name needs only this one), and <out>/logo.png, the name
             with nothing behind it
  --draft    half the size, quickly

Wants Blender as a package, numpy, scipy and Pillow (pip install bpy==5.2.6
...), and FONT= a bold condensed .ttf (Oswald, which the game's menus use).

What Roblox asks of them (create.roblox.com/docs, "Experience icons",
"Thumbnails", the metadata guidelines): 512 x 512 and 1920 x 1080 under 3 MB;
no gun at the viewer or at anybody, no crosshair, no blood, nothing gory."""
import math
import os
import random
import sys

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "key"))
import kit as K  # noqa: E402
import numpy as np  # noqa: E402
from PIL import Image, ImageDraw, ImageFilter, ImageFont  # noqa: E402
from scipy.ndimage import gaussian_filter, map_coordinates  # noqa: E402

FONT = os.environ.get("FONT", "/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf")
ART = os.path.join(K.ROOT, "art")


# ---------------------------------------------------------------- the finish
def tolin(a):
    a = np.asarray(a, np.float32) / 255
    return np.where(a <= 0.04045, a / 12.92, ((a + 0.055) / 1.055) ** 2.4)


def blur(a, s):
    return np.stack([gaussian_filter(a[..., i], s, mode="nearest") for i in range(a.shape[-1])], -1)


def cloud(w, h, cell, seed, octaves=5):
    """Soft noise, 0 to 1, about `cell` pixels to a lump."""
    q, out, amp, tot = np.random.default_rng(seed), np.zeros((h, w), np.float32), 1.0, 0
    for _ in range(octaves):
        gh, gw = int(h / cell) + 4, int(w / cell) + 4
        y, x = np.mgrid[0:h, 0:w].astype(np.float32) / cell + 1
        out += amp * map_coordinates(q.random((gh, gw)).astype(np.float32), [y, x], order=3, mode="nearest")
        tot, amp, cell = tot + amp, amp * 0.5, max(cell / 2, 1.5)
    return np.clip(out / tot, 0, 1)


def flakes(w, h, seed, count, size, wind, soft, bright):
    """Snow (or, long and thin, rain) as one layer of light."""
    q, up = random.Random(seed), 2
    im = Image.new("L", (w * up, h * up), 0)
    d = ImageDraw.Draw(im)
    for _ in range(count):
        x, y, r = q.uniform(-0.05, 1.05) * w * up, q.uniform(-0.05, 1.05) * h * up, size * q.uniform(0.45, 1.3) * up * h / 1080
        dx, dy = wind[0] * r, wind[1] * r
        lit = int(255 * q.uniform(0.35, 1))
        d.line((x, y, x + dx, y + dy), fill=lit, width=max(1, round(r * 2)))
        if r > 1.2 and abs(dx) + abs(dy) < 12 * r:
            for i in range(9):
                a, b = x + dx * i / 8, y + dy * i / 8
                d.ellipse((a - r, b - r, a + r, b + r), fill=lit)
    im = im.resize((w, h), Image.LANCZOS)
    return gaussian_filter(np.asarray(im, np.float32) / 255, soft * h / 1080) * bright


def tone(x, exposure=1.0):
    x = np.maximum(x * exposure, 0)
    y = np.clip((x * (2.51 * x + 0.03)) / (x * (2.43 * x + 0.59) + 0.14), 0, 1)
    return y ** (1 / 2.2)


def finish(col, far, sky, fog, fogs, seed=1, bloom=0.5, snow=(), exposure=1.0, sat=1.1, vig=0.45, tint=None, behind=None):
    """col, far: kit.render's; fog: its colour (or a picture of it); fogs: (from
    how far off, how fast it thickens, at most); snow: flakes(...) layers;
    behind: light added between the sky and the scene."""
    h, w = far.shape
    a = np.clip(col[..., 3:], 0, 1)
    f = np.minimum(1 - np.exp(-np.maximum(far - fogs[0], 0) / fogs[1]), fogs[2])[..., None]
    fog = np.broadcast_to(np.asarray(fog, np.float32), (h, w, 3)) if np.ndim(fog) < 3 else fog
    drift = (0.6 + 0.8 * cloud(w, h, h / 3.2, seed + 7))[..., None]
    x = col[..., :3] * (1 - f) + fog * f * a * drift
    x = x + (sky + (0 if behind is None else behind)) * (1 - a)
    hot = np.minimum(np.maximum(x - 0.85, 0), 12)
    k = h / 1080
    x = x + bloom * (0.5 * blur(hot, 5 * k) + 0.32 * blur(hot, 18 * k) + 0.22 * blur(hot, 60 * k))
    for s, c in snow:
        x = x + s[..., None] * np.asarray(c, np.float32)
    y = tone(x, exposure)
    g = y.mean(-1, keepdims=True)
    y = g + (y - g) * sat
    y = y + 0.10 * (y - 0.5) * (1 - np.abs(2 * y - 1))        # a little more contrast
    if tint is not None:
        y = y * np.asarray(tint, np.float32)
    v, u = np.mgrid[-1:1:h * 1j, -1:1:w * 1j]
    y = y * (1 - vig * np.clip((u * u + v * v - 0.55) / 1.45, 0, 1) ** 1.2)[..., None]
    im = Image.fromarray((np.clip(y, 0, 1) * 255 + 0.5).astype(np.uint8))
    return im.filter(ImageFilter.UnsharpMask(1.4 * k + 0.3, 60, 1))


def backdrop(w, h, zoom, at, dim=1.0):
    """The main menu's sky (its planet, its aurora), its middle `at` (0 to 1)."""
    im = Image.open(os.path.join(ART, "menu_backdrop", "sky.png")).convert("RGB")
    W, H = im.size
    cw = min(W, H * w / h) / zoom
    ch = cw * h / w
    x, y = min(max(at[0] * W - cw / 2, 0), W - cw), min(max(at[1] * H - ch / 2, 0), H - ch)
    return tolin(im.resize((w, h), Image.LANCZOS, (x, y, x + cw, y + ch))) * dim


def grade(w, h, *stops):
    """A sky of colours from the top down: (how far down, '#rrggbb', how bright)."""
    y = np.linspace(0, 1, h)
    c = np.array([np.array(K.lin(q[1])) * q[2] for q in stops])
    out = np.stack([np.interp(y, [q[0] for q in stops], c[:, i]) for i in range(3)], -1).astype(np.float32)
    return np.repeat(out[:, None], w, 1)


def glow(w, h, at, r, color, power):
    v, u = np.mgrid[0:h, 0:w].astype(np.float32)
    d = ((u / w - at[0]) * w / h) ** 2 + (v / h - at[1]) ** 2
    return (power * np.exp(-d / (r * r)))[..., None] * np.array(K.lin(color), np.float32)


def bolt(w, h, a, b, seed, wide=2.2, power=6.0, color="#b9d8ff"):
    """A stroke of lightning from a to b (0 to 1 of the picture)."""
    q = random.Random(seed)
    im = Image.new("L", (w, h), 0)
    d = ImageDraw.Draw(im)

    def run(p, e, width, deep):
        pts = [p, e]
        for k in range(6):
            nxt = []
            for m, n in zip(pts, pts[1:]):
                L = math.dist(m, n)
                nxt += [m, ((m[0] + n[0]) / 2 + q.uniform(-1, 1) * L * 0.16, (m[1] + n[1]) / 2 + q.uniform(-1, 1) * L * 0.08)]
            pts = nxt + [pts[-1]]
        d.line(pts, fill=int(255 * min(1, 0.35 + width / 3)), width=max(1, round(width * h / 1080)), joint="curve")
        if deep:
            for _ in range(4):
                i = q.randrange(len(pts) // 5, len(pts) - 4)
                run(pts[i], (pts[i][0] + q.uniform(-0.16, 0.16) * w, pts[i][1] + q.uniform(0.08, 0.25) * h), width * 0.45, False)
    run((a[0] * w, a[1] * h), (b[0] * w, b[1] * h), wide * 1.6, True)
    s = np.asarray(im, np.float32) / 255
    k = h / 1080
    s = s + 2.0 * gaussian_filter(s, 6 * k) + 3.0 * gaussian_filter(s, 30 * k)
    return s[..., None] * np.array(K.lin(color), np.float32) * power


# ---------------------------------------------------------------- the pictures
def icon(w, h, spp):
    """One face for the warm and one for the cold: a soldier, and what the ice
    let go of behind the shoulder."""
    K.clear()
    K.SNOW[0] = 0.55
    K.world("#24507c", 0.5)
    a = K.soldier((0.5, 0, 0), -16, glass="#ff7a1c", scarf="#f0601a")
    a.look(3, -4, 3)
    z = K.dead((-0.88, 2.1, 0.62), 12, 4, ice=True, eyes=34, lean=8, size=1.16, reach=(1.9, 0.2))
    z.look(6, 6, -9)
    for i in range(26):
        t = (i + 0.5) / 26 * 200 - 10
        q = random.Random(i)
        K.shard((0.1, 9, 3.0), q.uniform(8, 13), q.uniform(0.55, 0.95), (90 - t, q.uniform(-14, 4)), i)
    K.area((-5, -7, 8.5), (0.2, 0, 4.4), 3.5, 520, "#fff0dc")
    K.area((7, 4.5, 6.5), (0.4, 0, 4.4), 3, 1500, "#ff8a3a")
    K.area((-7, 4, 5.5), (-1, 0, 4.4), 3, 1500, "#4fc0ff")
    K.area((-4.5, -3, 5.5), (-1.4, 2, 5), 1.5, 160, "#9fdcff")
    K.area((0, 5.5, 1.5), (0, 9, 6), 5, 900, "#58b8ff")
    K.camera((-0.5, -8.6, 4.85), (0.04, 0, 4.86), 98)
    col, far = K.render(w, h, spp, OUT + "/icon")
    sky = grade(w, h, (0, "#04101f", 1), (0.6, "#0d3a66", 1), (1, "#0a2440", 1)) + glow(w, h, (0.5, 0.42), 0.42, "#6fd0ff", 1.6)
    snow = [(flakes(w, h, 1, 60, 3.4, (1.2, 1.6), 0.8, 0.8), (0.9, 0.96, 1)), (flakes(w, h, 2, 9, 11, (0.8, 1.0), 5, 0.5), (0.85, 0.93, 1))]
    return finish(col, far, sky, K.lin("#1c6fb4"), (10.8, 9, 0.55), 1, 0.55, snow, 1.05, 1.18, 0.55)


def main(w, h, spp):
    """A soldier on the ice under the menu's planet, and the dead coming up out
    of the snow. The name goes to the left."""
    K.clear()
    K.SNOW[0] = 0.6
    K.world("#1f4a78", 0.45)
    a = K.soldier((3.1, 0, 0.1), -14, lean=-2)
    a.hold((-0.85, -1.2, -0.55), (0.35, -1.12, 0.3), glow=("#58d6ff", 2.6))
    a.look(2, 16, 0)
    a.swing(-1, 10, 7)
    a.swing(1, -10, 7)
    # x, y, how deep in the snow, turned, frozen, its arms (0 down, 2 up), its lean
    for i, (x, y, deep, yaw, ic, arms, lean) in enumerate((
            (-2.3, 4.6, 1.9, 10, True, (1.9, 0.9), 4), (-6.6, 5.6, 0.3, 20, False, (0.7, 1.7), 16), (-4.3, 8.6, 0.2, 10, False, (1.5, 0.3), 12), (-0.3, 9.6, 0.4, 2, True, (0.4, 1.4), 18),
            (-9.6, 9.0, 0.5, 24, True, (1.8, 1.0), 10), (-7.4, 13.0, 0, 14, True, (0.2, 1.2), 15), (-2.6, 14.0, 0.2, 6, False, (1.7, 1.6), 8), (-12.6, 14.5, 0.3, 24, False, (0.9, 1.8), 14),
            (7.9, 8.6, 0.6, -16, False, (1.8, 0.5), 10), (11.6, 12.5, 0.2, -20, True, (0.4, 1.5), 14), (1.6, 17.5, 0, -2, False, (1.4, 0.4), 10), (-5.8, 19, 0, 8, False, (0.5, 1.8), 12),
            (-15.5, 20, 0, 20, True, (1.8, 0.4), 12), (5.6, 19.5, 0, -8, True, (0.6, 1.7), 12), (-10.6, 22, 0, 12, False, (1.6, 1.1), 10), (14.5, 21, 0, -16, False, (0.5, 1.6), 10))):
        K.dead((x, y, -0.1 - deep), yaw, 11 + i, ice=ic, eyes=34, reach=arms, lean=lean)
    heap = K.mat("heap", "#e6f1fb", 0.7, bump=0.8, bump_scale=4)
    K.ring(1.35, 0.62, heap, None, (-2.3, 4.55, 0.02), (0, 0, 20), (1.12, 0.85, 0.62), 0.75, 3)
    K.ring(1.9, 0.5, heap, None, (-2.35, 4.5, -0.12), (0, 0, 70), (1.0, 0.95, 0.6), 0.9, 8)
    K.ground(140, 260, 0.55, 3, lambda x, y: max(0, y - 14) * 0.05)
    K.shards((9.4, 3.8, -0.3), 13, 2.2, 8.5, 2, lean=26)
    K.shards((-12.5, 5.5, -0.3), 10, 2.4, 5.5, 8, lean=30)
    K.shards((14, 14, -0.3), 12, 4, 16, 4, lean=20)
    K.shards((-15, 24, 0), 12, 5, 17, 6, lean=18)
    K.shards((0, 34, 0), 16, 16, 13, 7, lean=16)
    K.shards((6.4, -3.4, -0.2), 6, 0.9, 1.5, 9, lean=36)
    K.area((-5, -11, 10), (3, 0, 3.2), 5, 1500, "#ffeeda")
    K.area((9, 5.5, 8), (3, 0, 3.6), 3, 2000, "#ff8c3e")
    K.area((-4, 7, 7), (3, 0, 3.4), 3, 1500, "#48bcff")
    K.area((0, 26, 14), (0, 8, 1), 14, 9000, "#5cc0ff")
    K.area((-13, -5, 9), (-5, 7, 2.5), 5, 1500, "#a9dcff")
    K.camera((0.0, -13.5, 2.5), (0.0, 0, 3.55), 40, blur=3.2, focus=13.5)
    col, far = K.render(w, h, spp, OUT + "/main")
    sky = backdrop(w, h, 1.12, (0.455, 0.555), 1.0) + glow(w, h, (0.71, 0.4), 0.5, "#3a9cf0", 0.08)
    snow = [(flakes(w, h, 3, 420, 1.3, (1.4, 1.0), 0.4, 0.55), (0.8, 0.92, 1)), (flakes(w, h, 4, 90, 3.0, (1.6, 1.1), 1.2, 0.6), (0.85, 0.94, 1)),
            (flakes(w, h, 5, 14, 12, (1.0, 0.8), 7, 0.4), (0.8, 0.9, 1))]
    return finish(col, far, sky, K.lin("#2f86c8"), (17, 24, 0.72), 3, 0.5, snow, 1.05, 1.14, 0.5)


def lamp(at, tall=8.5, yaw=0.0, power=900):
    pole = K.mat("pole", "#23262a", 0.5, 0.7, wear=0.3)
    K.cyl(0.11, tall, pole, None, (at[0], at[1], tall / 2))
    s = math.copysign(1, yaw) if yaw else 1
    K.box((1.5, 0.12, 0.12), pole, None, (at[0] + 0.7 * s, at[1], tall))
    K.box((0.8, 0.4, 0.2), pole, None, (at[0] + 1.3 * s, at[1], tall - 0.05))
    K.box((0.62, 0.3, 0.06), K.mat("lamp", "#000000", emit="#ffa544", strength=60), None, (at[0] + 1.3 * s, at[1], tall - 0.17))
    K.spot((at[0] + 1.3 * s, at[1], tall - 0.3), (at[0] + 1.3 * s, at[1], 0), 110, power, "#ff9a3c", 0.3)


def crate(at, s, yaw, name="crate", color="#6a4a2c"):
    m, edge = K.mat(name, color, 0.85, bump=0.5, bump_scale=8, wear=0.5), K.mat(name + "edge", "#3d2b1b", 0.85, wear=0.4)
    e = K.empty(None, at, (0, 0, yaw))
    K.box((s, s, s), m, e, (0, 0, s / 2), bevel=0.04)
    for x in (-1, 1):
        for y in (-1, 1):
            K.box((s * 0.12, s * 0.12, s * 1.03), edge, e, (x * s * 0.47, y * s * 0.47, s / 2), bevel=0.02)
        for z in (0.06, 0.94):
            K.box((s * 1.03, s * 0.12, s * 0.12), edge, e, (0, x * s * 0.47, z * s), bevel=0.02)
            K.box((s * 0.12, s * 1.03, s * 0.12), edge, e, (x * s * 0.47, 0, z * s), bevel=0.02)


def container(at, yaw, color, size=(18, 6, 7)):
    m, e = K.mat("box" + color, color, 0.55, 0.2, wear=0.4, bump=0.1), K.empty(None, at, (0, 0, yaw))
    L, W, H = size
    K.box((L, W - 0.2, H), m, e, (0, 0, H / 2), bevel=0.05)
    for i in range(int(L / 0.7)):
        x = -L / 2 + 0.5 + i * 0.7
        for y in (-1, 1):
            K.box((0.32, 0.2, H - 0.7), m, e, (x, y * (W / 2 - 0.1), H / 2), bevel=0.05)
    for y in (-1, 1):
        for z in (0.17, H - 0.17):
            K.box((L + 0.1, 0.34, 0.34), m, e, (0, y * (W / 2 - 0.05), z), bevel=0.03)
        for x in (-1, 1):
            K.box((0.36, 0.36, H + 0.05), m, e, (x * L / 2, y * (W / 2 - 0.05), H / 2), bevel=0.03)


def zombies(w, h, spp):
    """The Depot in its downpour: two who are still standing, one of them with
    an upgraded gun, and what is behind them."""
    K.clear()
    K.SNOW[0] = 0.0
    K.world("#2c4440", 0.35)
    a = K.soldier((2.35, 0, 0), -10, coat="woodland", tint="#8f8a70", vest="#3a3a2e", scarf="#a8351f", helmet="#7a7a62", glass="#ffb347", head="gasmask", lean=-1, gloves="#4a3b2b")
    a.hold((-0.85, -1.2, -0.5), (0.35, -1.12, 0.36), camo="obsidian", glow=("#b45cff", 14))
    a.look(0, 8, 2)
    a.swing(-1, 8, 6)
    a.swing(1, -8, 6)
    b = K.soldier((5.9, 1.9, 0), -22, coat="woodland", tint="#7f7a6c", vest="#4a3f33", scarf="#d8a23a", helmet="#5d6157", glass="#ffa63a", lean=0, gloves="#3b2f25", seed=4)
    b.hold((-0.85, -1.2, -0.4), (0.35, -1.12, 0.2), camo=None)
    b.look(-3, 22, -3)
    b.swing(-1, -8, 6)
    b.swing(1, 10, 6)
    q = random.Random(3)
    for i, (x, y) in enumerate(((-3.0, 3.8), (-6.4, 5.4), (-0.4, 6.6), (9.6, 5.6), (-3.9, 8.4), (-8.9, 8.8), (2.6, 9.4), (6.6, 9.8), (-1.0, 11.6), (-6.4, 12.4), (-12.2, 12.8), (11.6, 11.6), (4.6, 13.8), (1.6, 15.4),
                                (-3.6, 16.2), (-9.4, 17.4), (8.6, 16.6), (-14.8, 18.6), (15.2, 17.4), (-0.6, 20.0), (-6.2, 21.5), (4.8, 21), (11.8, 22), (-12.4, 24), (18.5, 23), (1.9, 25), (-3.4, 26), (7.8, 27), (-8.4, 28))):
        K.dead((x + q.uniform(-0.4, 0.4), y, q.choice((0, 0, -0.25, 0.1))), -x * 1.8 + q.uniform(-10, 10), 31 + i, eyes=30, reach=(q.choice((0.2, 0.8, 1.5, 1.9)), q.choice((0.4, 1.1, 1.8))), lean=q.uniform(4, 20))
    wet = K.mat("wet", "#26282a", 0.2, bump=0.12, bump_scale=2.2, wear=0.5)
    K.box((160, 160, 1), wet, None, (0, 40, -0.5), bevel=0)
    # The Depot behind: brick, a roller door with the light on, windows.
    brick, trim = K.mat("brick", "#7a4632", 0.9, wear=0.5, bump=0.5, bump_scale=6), K.mat("trim", "#2b2e30", 0.6, 0.4, wear=0.3)
    Y = 38
    K.box((60, 3, 12), brick, None, (2, Y + 1.6, 6), bevel=0.05)
    K.box((62, 4, 0.8), trim, None, (2, Y + 1.6, 12.2), bevel=0.05)
    K.box((18, 8, 5), brick, None, (17, Y + 4, 14.5), bevel=0.05)
    K.box((19, 9, 0.7), trim, None, (17, Y + 4, 17.2), bevel=0.05)
    K.cyl(1.1, 9, trim, None, (-20, Y + 3, 16))
    K.box((13, 0.4, 8.6), K.mat("door", "#000000", emit="#ff9a42", strength=3.2), None, (-4, Y, 4.3), bevel=0)
    for i in range(5):
        K.box((13, 0.3, 0.9), trim, None, (-4, Y - 0.2, 8.6 - i * 0.5), bevel=0.03)
    for x in (-11, 3):
        K.box((0.8, 0.8, 9.6), trim, None, (x, Y - 0.2, 4.8), bevel=0.04)
    for x, z in ((-25, 7), (-17.5, 7), (9, 7), (15.5, 7), (22, 7), (12, 14.8), (17, 14.8), (22, 14.8)):
        y = Y + (0 if z < 10 else 0.0) - (0 if z < 10 else 0.05)
        K.box((3.6, 0.3, 3.4 if z < 10 else 2.4), K.mat("pane", "#000000", emit="#ffae58", strength=1.6), None, (x, y, z), bevel=0)
        K.box((3.9, 0.3, 0.22), trim, None, (x, y - 0.2, z), bevel=0.02)
        for k in (-1.8, 0, 1.8):
            K.box((0.22, 0.3, 3.5 if z < 10 else 2.5), trim, None, (x + k, y - 0.2, z), bevel=0.02)
    lamp((-10.8, 14), 9.5, 1, 2600)
    lamp((13.6, 15), 9.5, -1, 2600)
    crate((9.4, -0.6, 0), 2.6, 24)
    crate((-9.6, 1.6, 0), 2.4, -18)
    K.area((-5, -11, 9), (3, 0, 3.2), 4, 3000, "#ffe7c8")
    K.area((-9, -5, 9), (-3, 6, 3), 4, 1100, "#cfe6d0")
    K.area((8.5, 6, 8), (3.4, 0, 3.6), 3, 2300, "#ff9440")
    K.area((-3.5, 6.5, 8), (2.6, 0, 3.6), 3, 1100, "#7fd8c8")
    K.area((0, 24, 16), (0, 10, 2), 14, 6500, "#8fc6b8")
    K.camera((0.6, -12.5, 2.3), (0.6, 0, 3.75), 37, blur=3.6, focus=12.4)
    col, far = K.render(w, h, spp, OUT + "/zombies")
    sky = grade(w, h, (0, "#0b1716", 1.2), (0.45, "#23433f", 1.3), (1, "#3b5a50", 1)) * (0.5 + 1.0 * cloud(w, h, h / 2.6, 4))[..., None]
    sky = sky + bolt(w, h, (0.60, -0.05), (0.70, 0.46), 12) + glow(w, h, (0.62, 0.1), 0.35, "#8fc6d8", 0.3)
    rain = [(flakes(w, h, 6, 900, 0.75, (-14, 62), 0.5, 0.20), (0.75, 0.9, 0.95)), (flakes(w, h, 7, 120, 1.3, (-14, 70), 1.4, 0.22), (0.8, 0.92, 1))]
    return finish(col, far, sky, np.array(K.lin("#5e8f80")) * 0.6, (17, 48, 0.6), 5, 0.42, rain, 1.32, 1.14, 0.45)


def multiplayer(w, h, spp):
    """Icebreaker by day: one side against the other for the ship."""
    K.clear()
    K.SNOW[0] = 0.55
    K.world("#8fb4d8", 0.55)

    def team(side, at, yaw, stride, hold, look=0, lean=14, size=1.0, camo=None, glow=None, seed=1):
        c = ("#f0601a", "#ff7a1c") if side else ("#1f86e8", "#38b6ff")
        s = K.soldier(at, yaw, coat="arctic" if side else "digital", tint="#f0ead8" if side else "#b9cfe6", vest="#4b4438" if side else "#33455c", scarf=c[0], glass=c[1],
                      helmet="#d9cdb4" if side else "#b9c9dc", lean=lean, size=size, seed=seed, gloves="#4c4034" if side else "#39434f")
        s.hold(*hold, camo=camo, glow=glow)
        s.look(-lean * 0.7, look)
        s.swing(-1, stride, 3)
        s.swing(1, -stride, 3)
        return s
    up, low = ((-0.8, -1.2, -0.45), (0.28, -1.14, 0.62)), ((-0.85, -1.15, 0.0), (0.45, -1.15, -0.55))
    team(True, (4.0, 0, 0.12), -32, 40, up, 14, camo="magma", glow=("#ff8a30", 5))
    team(True, (8.7, 4.2, 0.1), -38, -36, low, 10, seed=2)
    team(True, (11.5, 10.5, 0.1), -30, 34, up, 6, seed=3)
    team(False, (-4.0, 0.2, 0.12), 32, -40, up, -14, camo="hexgrid", glow=("#48c8ff", 5), seed=4)
    team(False, (-8.6, 4.4, 0.1), 40, 36, low, -8, seed=5)
    team(False, (-11.6, 10.8, 0.1), 28, -34, up, -4, seed=6)
    # The flag between them.
    pole, fy = K.mat("pole", "#5a6068", 0.4, 0.8), 13
    K.cyl(0.09, 8, pole, None, (-0.6, fy, 4))
    K.cyl(2.0, 0.35, K.mat("base", "#2e3338", 0.6, 0.5, wear=0.3), None, (-0.6, fy, 0.3), bevel=0.06)
    K.ring(2.05, 0.09, K.mat("mark", "#000000", emit="#ffe9a8", strength=9), None, (-0.6, fy, 0.55))
    bm = K.bmesh.new()
    vs = [[bm.verts.new((x * 0.2, 0.42 * math.sin(x * 0.55) * (x / 20), 7.9 - z * 0.25 - 0.02 * x + 0.1 * math.sin(x * 0.5))) for z in range(11)] for x in range(21)]
    for x in range(20):
        for z in range(10):
            bm.faces.new((vs[x][z], vs[x + 1][z], vs[x + 1][z + 1], vs[x][z + 1]))
    # Its cloth: a white snowflake on navy.
    im = Image.new("RGB", (800, 512), "#12305c")
    d = ImageDraw.Draw(im)
    for i in range(6):
        t = i / 6 * math.tau + math.pi / 6
        at = lambda u, v: (400 + math.cos(t) * u - math.sin(t) * v, 256 + math.sin(t) * u + math.cos(t) * v)
        d.line((at(0, 0), at(200, 0)), fill="#ffffff", width=26)
        for u in (90, 145):
            for v in (-1, 1):
                d.line((at(u, 0), at(u + 42, 52 * v)), fill="#ffffff", width=20)
    d.rectangle((0, 0, 799, 26), fill="#ffffff")
    d.rectangle((0, 485, 799, 511), fill="#ffffff")
    cloth = os.path.join(OUT, "flag.png")
    im.save(cloth)
    uv = bm.loops.layers.uv.new()
    bm.verts.index_update()
    for f in bm.faces:
        for lp in f.loops:
            i = lp.vert.index
            lp[uv].uv = ((i // 11) / 20, 1 - (i % 11) / 10)
    m = K.mat("flag", "#ffffff", 0.8, sheen=0.3)
    tx = m.node_tree.nodes.new("ShaderNodeTexImage")
    tx.image = K.image(cloth)
    m.node_tree.links.new(tx.outputs[0], m.node_tree.nodes["Principled BSDF"].inputs["Base Color"])
    K.add(bm, m, None, (-0.52, fy, 0), smooth=True)
    # The ship, and what is stacked by it.
    hull = K.mat("hull", "#a02a24", 0.5, 0.15, wear=0.35, bump=0.06)
    dark, white = K.mat("shipdark", "#2a2d31", 0.6, 0.3, wear=0.3), K.mat("shipwhite", "#d9dde0", 0.6, wear=0.25)
    K.box((64, 12, 11), hull, None, (0, 36, 5.5), (8, 0, 0), 0.1)
    K.box((65, 12.6, 1.0), white, None, (0, 36, 11.4), bevel=0.06)
    for i in range(16):
        K.box((0.16, 0.5, 11), K.mat("hullseam", "#7d1f1b", 0.6), None, (-30 + i * 4, 29.7, 5.5), (8, 0, 0), 0.02)
    K.box((22, 9, 7), white, None, (7, 37, 15.2), bevel=0.12)
    K.box((22.4, 0.4, 2.0), K.mat("bridge", "#10202c", 0.1, 0.2), None, (7, 32.4, 16.6), bevel=0.05)
    K.box((13, 7, 4), white, None, (9, 38, 20.4), bevel=0.12)
    K.box((7, 6, 9), dark, None, (-9, 38, 16), bevel=0.15)
    K.box((7.2, 6.2, 2.4), K.mat("band", "#e09a1c", 0.55, wear=0.3), None, (-9, 38, 17), bevel=0.05)
    container((-19, 17, 0), 14, "#2f6b4a")
    container((-21, 18, 7), 6, "#35506e", (16, 6, 6.5))
    container((20, 18, 0), -16, "#c25a22")
    container((21.5, 19, 7), -8, "#8d8f8c", (15, 6, 6.5))
    K.ground(170, 260, 0.35, 6)
    K.shards((-16.5, 6, -0.2), 8, 1.8, 5, 5, lean=30)
    K.shards((17, 7, -0.2), 8, 1.8, 5.5, 6, lean=30)
    K.shards((-30, 60, 0), 14, 14, 34, 12, lean=14)
    K.shards((36, 62, 0), 14, 14, 36, 13, lean=14)
    K.shards((-1.4, -4.6, -0.25), 6, 1.2, 1.1, 21, lean=40)
    K.sun((48, 0, 38), 3.4, "#ffe2bd", 3)
    K.area((-6, -12, 7), (0, 0, 3), 7, 900, "#dcebff")
    K.area((-9, 6, 7), (-4, 0, 3.4), 3, 900, "#5cc4ff")
    K.area((9, 6, 7), (4, 0, 3.4), 3, 900, "#ff9a4c")
    K.camera((0, -13.8, 1.9), (0, 0, 4.0), 35, blur=4.0, focus=13.6)
    col, far = K.render(w, h, spp, OUT + "/multiplayer")
    os.remove(cloth)
    sky = grade(w, h, (0, "#2f6cb0", 0.9), (0.5, "#8fbce2", 0.9), (1, "#dcecf6", 1.0)) * (0.75 + 0.5 * cloud(w, h, h / 2.2, 9))[..., None] + glow(w, h, (0.85, 0.1), 0.5, "#ffd8a0", 0.5)
    snow = [(flakes(w, h, 8, 380, 1.4, (2.2, 1.4), 0.5, 0.6), (1, 1, 1)), (flakes(w, h, 9, 60, 3.4, (2.4, 1.5), 1.6, 0.55), (1, 1, 1)), (flakes(w, h, 10, 12, 12, (1.4, 1.0), 7, 0.4), (1, 1, 1))]
    return finish(col, far, sky, np.array(K.lin("#9cc4e4")) * 0.75, (26, 120, 0.45), 8, 0.3, snow, 0.95, 1.24, 0.42)


def ship(at, yaw, list_=5.0, size=1.0):
    """An icebreaker, held fast: its bow to -X, a list on it, lights still on."""
    e = K.empty(None, at, (list_, -2.5, yaw))
    e.scale = (size,) * 3
    red, white = K.mat("icehull", "#b83000", 0.9, wear=0.1), K.mat("iceshipwhite", "#cfd6da", 0.75, wear=0.08)
    dark, rail = K.mat("shipdark", "#2a2d31", 0.6, 0.3, wear=0.3), K.mat("rail", "#9aa3aa", 0.5, 0.4)
    warm = K.mat("shiplit", "#000000", emit="#ffb055", strength=9)
    # The hull: ribs from the bow back, each as wide and as high as it is there.
    def rib(t):
        full = min(1, (t / 0.3) ** 0.62) if t < 0.3 else (1 if t < 0.9 else 1 - (t - 0.9) * 1.4)
        return -30 + 62 * t, 6.2 * full, 11.2 + 3.4 * max(0, 1 - t / 0.34) ** 1.6

    def loft(rows, m, top):
        bm, out = K.bmesh.new(), []
        for r in rows:
            out.append([bm.verts.new(v) for v in r])
        for p, q in zip(out, out[1:]):
            for i in range(len(p) - 1):
                bm.faces.new((p[i], q[i], q[i + 1], p[i + 1]))
        if top:
            for p, q in zip(out, out[1:]):
                bm.faces.new((p[0], p[-1], q[-1], q[0]))
        K.bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=0.001)
        K.bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        return K.add(bm, m, e, smooth=False)
    ts = [0.004 + 0.996 * (i / 44) ** 1.35 for i in range(45)]
    rows, stripe = [], []
    for t in ts:
        x, w, h = rib(t)
        rake = 7 * max(0, 1 - t / 0.3) ** 1.3          # the bow leans out over the ice
        r = []
        for z, k in ((h, 1.0), (h * 0.8, 0.97), (h * 0.5, 0.9), (h * 0.2, 0.74), (-3, 0.4)):
            r.append((x + rake * (1 - max(z, 0) / h), w * k, z))
        rows.append([(a, -b, c) for a, b, c in r][::1] + [(a, b, c) for a, b, c in reversed(r)])
        stripe.append((x, w, h, rake))
    loft([list(r) for r in rows], red, False)
    loft([[(x, -w * 0.98, h - 0.05), (x, w * 0.98, h - 0.05)] for x, w, h, _ in stripe], dark, False)
    for side in (-1, 1):
        loft([[(x + rk * 0.02, side * (w * 1.0 + 0.09), h + 0.25), (x + rk * 0.12, side * (w * 0.985 + 0.1), h - 1.0)] for x, w, h, rk in stripe], white, False)
        for i in range(5, 44, 2):
            x, w, h, _ = stripe[i]
            K.cyl(0.05, 1.3, rail, e, (x, side * w * 0.95, h + 0.8), bevel=0, n=8)
    seam = K.mat("iceseam", "#6d1c04", 0.9)
    for i in range(9, 44, 3):                          # its plates
        q = rows[i]
        for half in (q[:5], q[5:]):
            for a, b in zip(half, half[1:]):
                a, b = K.Vector(a), K.Vector(b)
                o = K.box((0.1, 0.16, (b - a).length), seam, e, bevel=0)
                o.matrix_basis = K.Matrix.Translation((a + b) / 2) @ (b - a).to_track_quat("Z", "Y").to_matrix().to_4x4()
    # What stands on it.
    K.box((17, 9.4, 5.4), white, e, (13, 0, 13.8), bevel=0.15)
    K.box((14, 8.6, 4.6), white, e, (13.4, 0, 18.7), bevel=0.15)
    K.box((9, 10.6, 3.6), white, e, (10.2, 0, 22.7), bevel=0.15)
    K.box((10, 11.4, 0.4), dark, e, (10.2, 0, 24.7), bevel=0.08)
    K.box((0.3, 9.8, 1.7), warm, e, (5.62, 0, 23.0), bevel=0)
    for y in (-1, 1):
        K.box((7.6, 0.3, 1.7), warm, e, (10.0, 5.22 * y, 23.0), bevel=0)
        for i in range(5):
            K.box((0.22, 0.4, 1.9), dark, e, (6.6 + i * 1.7, 5.3 * y, 23.0), bevel=0.02)
        for i in range(6):
            K.box((1.1, 0.3, 1.1), warm if i not in (1, 4) else dark, e, (7.0 + i * 2.3, 4.62 * y, 14.6), bevel=0.05)
        for i in range(5):
            K.box((1.1, 0.3, 1.1), warm if i not in (3,) else dark, e, (8.2 + i * 2.3, 4.22 * y, 19.2), bevel=0.05)
    for i in range(5):
        K.box((0.4, 0.22, 1.9), dark, e, (5.55, -4.0 + i * 2.0, 23.0), bevel=0.02)
    K.cyl(2.0, 7, dark, e, (21.5, 0, 21), (0, 6, 0), 0.1)
    K.cyl(2.05, 1.8, K.mat("band", "#e09a1c", 0.55, wear=0.3), e, (21.7, 0, 22.4), (0, 6, 0), 0.05)
    K.cyl(0.22, 14, rail, e, (11.4, 0, 31), bevel=0.02, n=12)
    for z, L in ((29, 5.5), (33, 3.6)):
        K.box((0.16, L, 0.16), rail, e, (11.4, 0, z), bevel=0.02)
    K.box((3.2, 0.3, 0.5), white, e, (11.4, 0, 35.4), (0, 0, 24), 0.05)
    K.ball((0.42, 0.42, 0.42), K.mat("beacon", "#000000", emit="#ff3a24", strength=60), e, (11.4, 0, 38.3), n=16)
    # The crane over its forward deck.
    K.cyl(0.8, 6, dark, e, (-8, 0, 14), bevel=0.05)
    K.box((15, 0.7, 0.7), K.mat("crane", "#d99a22", 0.5, wear=0.35), e, (-13.8, 0, 19.2), (0, 18, 0), 0.05)
    K.box((2.2, 1.8, 2.0), K.mat("crane"), e, (-8, 0, 17.4), bevel=0.08)
    return e


def cabin(at, yaw):
    """A hut with somebody's lamp left on in it: its door and window to -Y."""
    e = K.empty(None, at, (0, 0, yaw))
    wood, beam = K.mat("wood", "#5b3d28", 0.85, wear=0.5, bump=0.4, bump_scale=7), K.mat("beam", "#3a271a", 0.85, wear=0.4)
    snow = K.mat("roofsnow", "#eaf3fc", 0.65, bump=0.5, bump_scale=3)
    lit = K.mat("hutlit", "#000000", emit="#ffa64a", strength=7)
    for i in range(9):
        K.box((11, 7.4, 0.66), wood, e, (0, 0, 0.35 + i * 0.68), bevel=0.09)
    for x in (-5.5, 5.5):
        for y in (-3.7, 3.7):
            K.box((0.6, 0.6, 6.5), beam, e, (x, y, 3.2), bevel=0.05)
    for k in (-1, 1):
        K.box((12.8, 5.6, 0.4), beam, e, (0, 2.35 * k, 7.55), (-34 * k, 0, 0), 0.05)
        K.box((13.2, 5.9, 0.9), snow, e, (0, 2.4 * k, 8.1), (-34 * k, 0, 0), 0.42)
    for x in (-5.3, 5.3):
        bm = K.bmesh.new()
        vs = [bm.verts.new(v) for v in ((x, -3.7, 6.2), (x, 3.7, 6.2), (x, 0, 8.8))]
        bm.faces.new(vs)
        K.add(bm, wood, e)
    K.box((3.0, 0.2, 2.4), lit, e, (1.6, -3.72, 3.8), bevel=0)
    for x in (0.02, 1.6, 3.18):
        K.box((0.22, 0.34, 2.9), beam, e, (x, -3.82, 3.8), bevel=0.03)
    for z in (2.5, 3.8, 5.1):
        K.box((3.5, 0.34, 0.22), beam, e, (1.6, -3.82, z), bevel=0.03)
    K.box((3.7, 0.8, 0.3), snow, e, (1.6, -4.0, 2.42), bevel=0.14)
    K.box((2.3, 0.3, 4.7), beam, e, (-2.9, -3.8, 2.6), bevel=0.05)
    K.box((0.9, 0.34, 0.9), lit, e, (-2.9, -3.86, 3.9), bevel=0.02)
    K.box((0.4, 0.4, 0.6), K.mat("hang", "#000000", emit="#ffb868", strength=40), e, (-4.7, -4.2, 5.0), bevel=0.05)
    K.cyl(0.55, 3.4, K.mat("flue", "#33373b", 0.6, 0.5, wear=0.3), e, (3.4, 1.4, 9.6), bevel=0.04)
    K.cyl(0.07, 15, K.mat("mast", "#59626b", 0.5, 0.6), e, (6.6, 2.0, 7.5), bevel=0, n=10)
    for z in (11.4, 12.6, 13.8):
        K.box((3.0 - (z - 11.4) * 0.6, 0.08, 0.08), K.mat("mast"), e, (6.6, 2.0, z), bevel=0)
    K.spot(e.matrix_basis @ K.Vector((1.6, -4.6, 4.4)), e.matrix_basis @ K.Vector((1.6, -11, -0.5)), 120, 1500, "#ffa04a", 1.0)
    return e


def loading(w, h, spp):
    """The loading screen's: nobody in it, and no guns. A ship held fast in the
    ice under the menu's planet, and a hut with its lamp on. The name goes at
    the top left, the bar along the foot."""
    K.clear()
    K.SNOW[0] = 0.6
    K.world("#1f4a78", 0.5)
    way = lambda y: 1.0 + 3.0 * math.sin(y * 0.05 + 0.4)          # the path to the ship
    rise = lambda x, y: 0.10 * max(0, abs(x - way(y)) - 11) ** 1.12 * (1 if y < 70 else 0.4) + max(0, y - 90) * 0.03
    K.ground(420, 420, 0.7, 5, rise)
    # Close by, finer: a sledge's two ruts and somebody's steps, going out to it.
    steps = [(way(-13 + i * 1.5) - 2.2 + (0.42 if i % 2 else -0.42), -13 + i * 1.5) for i in range(40)]

    def trodden(x, y):
        z = rise(x, y) + 0.03
        d = min(abs(x - way(y) - 1.5), abs(x - way(y) - 3.3))
        z -= 0.26 * math.exp(-(d / 0.2) ** 2) - 0.09 * math.exp(-((d - 0.42) / 0.16) ** 2)
        if abs(x - way(y) + 2.2) < 1.4:
            for a, b in steps:
                if abs(y - b) < 1:
                    k = ((x - a) / 0.26) ** 2 + ((y - b) / 0.42) ** 2
                    z -= 0.34 * math.exp(-k * k) - 0.06 * math.exp(-(k - 2.2) ** 2)
        return z
    near = K.bvh(K.ground(84, 560, 0.7, 5, trodden).data)
    on = lambda x, y, up=0.0: (x, y, near.ray_cast(K.Vector((x, y, 60)), K.Vector((0, 0, -1)))[0].z + up)
    ship((19, 62, -2.2), 24, 5, 0.92)
    cabin(on(-14.6, 25, -0.35), 24)
    for x, y, s in ((-4.6, 12, 1), (7.6, 21, -1), (-2.6, 31, 1), (8.4, 41, -1)):
        lamp(on(x, y, -0.1), 6.4, s, 2100)
    crate(on(-7.4, 19.0, -0.08), 1.7, 20)
    crate(on(-9.2, 17.9, -0.08), 1.35, -14)
    crate(on(-7.5, 19.0, 1.55), 1.2, 41)
    # Ice: thrown up by the ship, at both sides, and mountains of it far off.
    K.shards((-3.5, 49, -1), 14, 4.5, 8, 21, lean=34)
    K.shards((18, 47, -1), 14, 9, 6, 22, lean=32)
    K.shards((16.5, 5.5, 0), 15, 2.6, 9.5, 2, lean=28)
    K.shards((22, 20, 1), 12, 4, 14, 3, lean=22)
    K.shards((-14.6, 6, 0), 13, 2.4, 6.6, 8, lean=30)
    K.shards((-29, 24, 1), 12, 3.4, 15, 14, lean=22)
    K.shards((-34, 40, 2), 14, 6, 24, 5, lean=20)
    K.shards((-22, 95, 0), 18, 18, 38, 6, lean=16)
    K.shards((62, 88, 0), 16, 16, 44, 7, lean=16)
    K.shards((-64, 110, 0), 14, 18, 34, 9, lean=14)
    K.shards((8, 150, 0), 14, 34, 40, 10, lean=12)
    K.shards((9.2, -4.4, -0.3), 7, 1.0, 1.7, 9, lean=36)
    K.shards((-9.8, -3.8, -0.3), 7, 1.1, 2.0, 12, lean=36)
    K.area((-20, -16, 26), (0, 22, 0), 14, 1900, "#8cc4ff")
    K.area((60, 90, 60), (18, 60, 8), 26, 60000, "#7cc8ff")
    K.area((-2, 36, 24), (20, 62, 9), 9, 11000, "#ffd9b4")
    K.area((-26, 6, 5), (2, 8, 0), 3, 900, "#7ab8ff")
    K.area((0, 118, 26), (0, 90, 2), 40, 42000, "#58b8ff")
    K.camera((0.0, -14.5, 5.2), (0.6, 20, 7.4), 30, blur=5.0, focus=34)
    col, far = K.render(w, h, spp, OUT + "/loading")
    sky = backdrop(w, h, 1.06, (0.47, 0.60), 1.0) + glow(w, h, (0.7, 0.42), 0.5, "#3a9cf0", 0.08)
    snow = [(flakes(w, h, 3, 300, 1.2, (1.4, 1.0), 0.4, 0.4), (0.8, 0.92, 1))]
    return finish(col, far, sky, K.lin("#2f86c8"), (40, 120, 0.7), 3, 0.55, snow, 1.0, 1.12, 0.55)


# ---------------------------------------------------------------- the name
def name_layer(text, w, spp):
    """`text` as blocks of ice with snow on them: a picture w across with its
    cover, cut to what is there."""
    K.clear()
    K.SNOW[0] = 0.0
    K.world("#5f9fd8", 0.7)
    bpy, V = K.bpy, K.Vector
    c = bpy.data.curves.new("name", "FONT")
    c.body, c.font, c.size = text, bpy.data.fonts.load(FONT), 2.0
    c.extrude, c.bevel_depth, c.bevel_resolution, c.space_character = 0.24, 0.028, 2, 1.03
    t = bpy.data.objects.new("name", c)
    bpy.context.scene.collection.objects.link(t)
    bpy.context.view_layer.update()
    me = bpy.data.meshes.new_from_object(t.evaluated_get(bpy.context.evaluated_depsgraph_get()))
    bpy.data.objects.remove(t)
    xs, ys = [v.co.x for v in me.vertices], [v.co.y for v in me.vertices]
    mx, wide, low, high = (min(xs) + max(xs)) / 2, max(xs) - min(xs), min(ys), max(ys)
    me.transform(K.Matrix.Rotation(math.radians(90), 4, "X") @ K.Matrix.Translation((-mx, 0, 0)))
    me.materials.clear()
    o = bpy.data.objects.new("ice", me)
    bpy.context.scene.collection.objects.link(o)
    # Ice: pale at the top, deep at the foot, cracks in it, faces that catch light.
    m = K.mat("name", "#ffffff", 0.16, 0.0, coat=1.0)
    n, l = m.node_tree.nodes, m.node_tree.links
    p, tc, sep, rp = n["Principled BSDF"], n.new("ShaderNodeTexCoord"), n.new("ShaderNodeSeparateXYZ"), n.new("ShaderNodeValToRGB")
    l.new(tc.outputs["Object"], sep.inputs[0])
    rng = n.new("ShaderNodeMapRange")
    rng.inputs[1].default_value, rng.inputs[2].default_value = low, high
    vor, vor2 = n.new("ShaderNodeTexVoronoi"), n.new("ShaderNodeTexVoronoi")
    for v in (vor, vor2):
        v.inputs["Scale"].default_value = 1.7
        l.new(tc.outputs["Object"], v.inputs["Vector"])
    vor2.feature = "DISTANCE_TO_EDGE"
    bw = n.new("ShaderNodeRGBToBW")
    l.new(vor.outputs["Color"], bw.inputs[0])
    l.new(sep.outputs[2], rng.inputs[0])
    ad = n.new("ShaderNodeMath")
    ad.operation, ad.inputs[1].default_value = "MULTIPLY_ADD", 0.42
    l.new(bw.outputs[0], ad.inputs[0])
    sb = n.new("ShaderNodeMath")
    sb.operation, sb.inputs[1].default_value = "SUBTRACT", 0.2
    l.new(rng.outputs[0], sb.inputs[0])
    l.new(sb.outputs[0], ad.inputs[2])
    e = rp.color_ramp.elements
    e[0].position, e[0].color = 0.0, K.lin("#2f8fe0") + (1,)
    e[1].position, e[1].color = 0.8, K.lin("#ffffff") + (1,)
    e.new(0.4).color = K.lin("#a6dcff") + (1,)
    l.new(ad.outputs[0], rp.inputs[0])
    crack = n.new("ShaderNodeMapRange")
    crack.inputs[1].default_value, crack.inputs[2].default_value, crack.inputs[3].default_value, crack.inputs[4].default_value = 0.0, 0.035, 1.0, 0.0
    l.new(vor2.outputs["Distance"], crack.inputs[0])
    mixc = n.new("ShaderNodeMix")
    mixc.data_type = "RGBA"
    l.new(crack.outputs[0], mixc.inputs[0])
    l.new(rp.outputs[0], mixc.inputs[6])
    mixc.inputs[7].default_value = K.lin("#f4fbff") + (1,)
    geo, ns, side = n.new("ShaderNodeNewGeometry"), n.new("ShaderNodeSeparateXYZ"), n.new("ShaderNodeMix")
    l.new(geo.outputs["True Normal"], ns.inputs[0])
    front = n.new("ShaderNodeMapRange")
    front.inputs[1].default_value, front.inputs[2].default_value, front.inputs[3].default_value, front.inputs[4].default_value = -0.95, -0.6, 1.0, 0.0
    l.new(ns.outputs[1], front.inputs[0])
    side.data_type = "RGBA"
    l.new(front.outputs[0], side.inputs[0])
    side.inputs[6].default_value = K.lin("#0c58b0") + (1,)
    l.new(mixc.outputs[2], side.inputs[7])
    l.new(side.outputs[2], p.inputs["Base Color"])
    l.new(side.outputs[2], p.inputs["Emission Color"])
    p.inputs["Emission Strength"].default_value = 0.32
    me.materials.append(m)
    # Snow wherever something faces up; icicles off what faces down.
    bvh = K.bvh(me)
    q, mb = random.Random(7), bpy.data.metaballs.new("snow")
    mb.resolution = mb.render_resolution = 0.05
    snow = bpy.data.objects.new("snow", mb)
    bpy.context.scene.collection.objects.link(snow)
    mb.materials.append(K.mat("capsnow", "#ffffff", 0.7, bump=0.3, bump_scale=9, emit="#cfe8ff", strength=0.16))
    x = -wide / 2
    while x < wide / 2:
        z, hits = high + 1, 0
        thick = 0.5 + 0.5 * K.noise.noise(V((x * 1.7, 3, 0)))
        while hits < 6:
            at, nor, _, _ = bvh.ray_cast(V((x, 0, z)), V((0, 0, -1)))
            if at is None:
                break
            if nor.z > 0.75 and (hits == 0 or z - at.z > 0.2):
                k = (0.085 + 0.075 * thick) * (1 if hits == 0 else 0.62)
                for y in (-0.2, -0.05, 0.12):
                    el = mb.elements.new()
                    el.co, el.radius = (x, y + q.uniform(-0.02, 0.02) - (0.05 if y < -0.1 else 0), at.z + k * 0.25), k * 1.75
            elif nor.z < -0.9 and q.random() < 0.085:
                L = q.uniform(0.1, 0.34) * (1 if at.z < low + 0.1 else 0.55)
                K.cyl(0.003, L, K.mat("icicle", "#d8f1ff", 0.08, coat=1.0, emit="#9ad8ff", strength=0.35), None, (x, q.uniform(-0.2, -0.05), at.z - L / 2 + 0.01), r2=q.uniform(0.022, 0.042), n=10, bevel=0, smooth=True)
            z, hits = at.z - 0.004, hits + 1
        x += 0.045
    K.area((-5, -7, 7), (0, 0, 0.7), 4, 620, "#ffffff")
    K.area((6, -4, 4), (0, 0, 0.7), 3, 260, "#ffc48a")
    K.area((0, -5, -4), (0, 0, 0.7), 4, 130, "#3aa4ff")
    mid = (low + high) / 2
    K.camera((0, -13, mid - 1.6), (0, 0, mid), 36 * 13 / (wide * 1.12))
    h = round(w * (high - low) * 1.45 / (wide * 1.12))
    col, _ = K.render(w, h, spp, OUT + "/name")
    a = np.clip(col[..., 3:], 0, 1)
    rgb = tone(col[..., :3] / np.maximum(a, 1e-4), 1.0)
    im = Image.fromarray((np.concatenate([np.clip(rgb, 0, 1), a], -1) * 255 + 0.5).astype(np.uint8), "RGBA")
    return im.crop(im.getbbox())


def set_name(base, name, box, tag=None, colour="#ffffff"):
    """The name on a picture: box (left, top, width; 0 to 1), its dark edge and
    its glow; tag: a smaller line under it."""
    w, h = base.size
    nw = round(box[2] * w)
    art = name.resize((nw, round(name.height * nw / name.width)), Image.LANCZOS)
    layer = Image.new("RGBA", base.size, (0, 0, 0, 0))
    x, y = round(box[0] * w), round(box[1] * h)
    layer.alpha_composite(art, (x, y))
    if tag:
        f = ImageFont.truetype(FONT, round(h * (0.074 if len(tag) < 9 else 0.06)))
        if hasattr(f, "set_variation_by_axes"):
            try:
                f.set_variation_by_axes([600])
            except OSError:
                pass
        gap = f.size * 0.28
        tw = sum(f.getlength(c) + gap for c in tag) - gap
        tx, ty = x + (nw - tw) / 2, y + art.height + h * 0.012
        d = ImageDraw.Draw(layer)
        for c in tag:
            d.text((tx, ty), c, font=f, fill=colour)
            tx += f.getlength(c) + gap
        ly = ty + f.size * 0.78
        for a, b in ((x + nw * 0.03, x + (nw - tw) / 2 - gap * 1.6), (x + (nw + tw) / 2 + gap * 1.6, x + nw * 0.97)):
            if b - a > nw * 0.16 and len(tag) < 9:
                d.rectangle((a, ly - h * 0.0025, b, ly + h * 0.0025), fill=colour)
    a = np.asarray(layer.getchannel("A"), np.float32) / 255
    k = h / 1080
    out = tolin(np.asarray(base.convert("RGB")))
    out = out * (1 - 0.62 * np.clip(gaussian_filter(a, 42 * k) * 1.25, 0, 1))[..., None]
    edge = np.clip(gaussian_filter(a, 3.4 * k) * 5, 0, 1)[..., None]
    out = out * (1 - edge * 0.92) + np.array(K.lin("#04162c"), np.float32) * edge * 0.92
    rgb = tolin(np.asarray(layer.convert("RGB")))
    out = out * (1 - a[..., None]) + rgb * a[..., None]
    out = np.where(out <= 0.0031308, out * 12.92, 1.055 * np.maximum(out, 1e-6) ** (1 / 2.4) - 0.055)
    return Image.fromarray((np.clip(out, 0, 1) * 255 + 0.5).astype(np.uint8))


def logo(name, w=1024, pad=30):
    """The name on its own, for the loading screen: its dark edge and a soft
    shadow, and nothing behind it."""
    nw = w - 2 * pad
    art = name.resize((nw, round(name.height * nw / name.width)), Image.LANCZOS)
    layer = Image.new("RGBA", (w, art.height + 2 * pad), (0, 0, 0, 0))
    layer.alpha_composite(art, (pad, pad))
    x = np.asarray(layer, np.float32) / 255
    a = x[..., 3]
    under = np.maximum(np.clip(gaussian_filter(a, 2.4) * 5, 0, 1) * 0.92, 0.6 * np.clip(gaussian_filter(a, 11) * 1.3, 0, 1))
    # (Nothing at the picture's own edge, or it would show as a line.)
    v, u = np.mgrid[0:a.shape[0], 0:w]
    under = under * np.clip(np.minimum(np.minimum(u, w - 1 - u), np.minimum(v, a.shape[0] - 1 - v)) / 14, 0, 1)
    cover = a + under * (1 - a)
    rgb = (x[..., :3] * a[..., None] + np.array([4, 22, 44]) / 255 * (under * (1 - a))[..., None]) / np.maximum(cover, 1e-4)[..., None]
    return Image.fromarray((np.clip(np.dstack([rgb, cover]), 0, 1) * 255 + 0.5).astype(np.uint8), "RGBA")


#        where the name goes, and the line under it
PLACES = {"main": ((0.03, 0.055, 0.56), None, "#ffffff"), "zombies": ((0.03, 0.05, 0.5), "ZOMBIES", "#ffb347"), "multiplayer": ((0.24, 0.03, 0.52), "MULTIPLAYER", "#ffd23f")}


def letter(text, spp):
    art = name_layer(text, 1500, spp)
    art.save(os.path.join(OUT, "name.png"), optimize=True)
    logo(art).save(os.path.join(OUT, "logo.png"), optimize=True)
    for k, (box, tag, colour) in PLACES.items():
        p = os.path.join(OUT, "clean", k + ".jpg")
        if os.path.exists(p):
            set_name(Image.open(p), art, box, tag, colour).save(os.path.join(OUT, "thumbnail_" + k + ".jpg"), quality=94, subsampling=0)


SIZES = {"icon": (1024, 1024), "main": (1920, 1080), "zombies": (1920, 1080), "multiplayer": (1920, 1080), "loading": (1920, 1080)}

if __name__ == "__main__":
    args = sys.argv[1:]
    draft = "--draft" in args
    title = args[args.index("--title") + 1] if "--title" in args else "ENFROSTED"
    args = [a for a in args if a not in ("--draft", "--title", title)]
    name, OUT = args[0], os.path.abspath(args[1])
    os.makedirs(OUT, exist_ok=True)
    if name == "letter":
        letter(title, 16 if draft else 48)
        sys.exit()
    w, h = SIZES[name]
    if draft:
        w, h = w // 2, h // 2
    im = globals()[name](w, h, 14 if draft else 48)
    if name == "icon":
        im.save(os.path.join(OUT, "icon_1024.png"), optimize=True)
        im.resize((512, 512), Image.LANCZOS).save(os.path.join(OUT, "icon_512.png"), optimize=True)
    else:
        os.makedirs(os.path.join(OUT, "clean"), exist_ok=True)
        im.save(os.path.join(OUT, "clean", name + ".jpg"), quality=95, subsampling=0)
