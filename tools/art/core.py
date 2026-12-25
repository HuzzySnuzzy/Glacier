"""tools/art/core.py: what lives in the HUD's device (GlacierModules/HudDevice;
the device itself is dial.py's): the ball of energy in its core, as a loop of
frames, and the pouch on top of it that the card in your hand stands in.

    python3 tools/art/core.py [--draft] [folder] [ball] [pouch] [tick]      (half a minute)

writes assets/hud/core.png and, in <folder>, view.png and ball.gif to look at;
and prints where the pouch's name plate is, for GlacierModules/DialImages.luau
(CORE_AT). Naming only some of them draws those and keeps the rest. Wants
Blender as a package (bpy), numpy and Pillow, as key_art.py.

Upload it (Studio: View > Asset Manager > Bulk Import) and put its id in
DialImages.CORE.

The sheet, 1024 x 1024: BALL.frames pictures of the ball, greys for the game to
colour; as many of the fire in it, white, that go over those; and under them the
pouch's front, its back, the light the ball throws round it, and one of the lights
that count down round it."""
import math
import os
import sys
from concurrent.futures import ProcessPoolExecutor

import numpy as np
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
SIZE, ACROSS, FRAMES, FIRE = 112, 9, 27, 336        # DialImages.BALL
POUCH, BACK, HALO, TICK = (0, 680, 320, 168), (0, 852, 320, 168), (336, 688, 256, 256), (608, 688, 56, 48)
OUT = os.path.join(ROOT, "assets/hud/core.png")


# ---- THE BALL: a plasma globe, looked right through ----

def noise4(p, t, period, seed):
    """Gradient noise in space and time, round again after `period` in time."""
    g = np.random.default_rng(seed)
    perm = g.permutation(256)
    dirs = g.normal(size=(256, 4)).astype(np.float32)
    dirs /= np.linalg.norm(dirs, axis=1, keepdims=True)
    cell = np.floor(p).astype(np.int32)
    f = (p - cell).astype(np.float32)
    ti = int(math.floor(t))
    tf = t - ti
    u = f * f * f * (f * (f * 6 - 15) + 10)
    ut = tf * tf * tf * (tf * (tf * 6 - 15) + 10)
    total = np.zeros(p.shape[:-1], np.float32)
    for c in range(16):
        o = [(c >> i) & 1 for i in range(4)]
        h = perm[((ti + o[3]) % period) & 255]
        for i in range(3):
            h = perm[(h + cell[..., i] + o[i]) & 255]
        d = dirs[h]
        dot = d[..., 3] * (tf - o[3])
        weight = ut if o[3] else 1 - ut
        for i in range(3):
            dot = dot + d[..., i] * (f[..., i] - o[i])
            weight = weight * (u[..., i] if o[i] else 1 - u[..., i])
        total += dot * weight
    return total * 1.6


def ball(job):
    i, draft = job
    fine, steps = (1, 14) if draft else (2, 40)
    n = SIZE * fine
    y, x = (np.mgrid[0:n, 0:n].astype(np.float32) + 0.5) / n * 2 - 1
    x, y = x / 0.955, y / 0.955                      # (a little air round it: frames lie side by side)
    r = np.hypot(x, y)
    inside = r < 1
    half = np.sqrt(np.clip(1 - r * r, 0, 1))
    t = i / FRAMES * 3                               # three beats of the noise to a loop
    px, py, ph = x[inside], y[inside], half[inside]
    thin, wide, mist = (np.zeros(px.shape, np.float32) for _ in range(3))
    start = np.random.default_rng(5).random(px.shape).astype(np.float32)        # (each looks in from its own depth: no bands)
    for s in range(steps):
        z = ph * ((s + start) / steps * 2 - 1)
        ds = 2 * ph / steps
        p = np.stack([px, py, z], -1)
        far = np.linalg.norm(p, axis=-1) + 1e-4
        way = p / far[..., None]
        # Where two noises are both nothing is a line; taken by which way it is from
        # the middle, a line from there to the glass, that writhes as it goes.
        q = way * 1.25 + far[..., None] * np.array([0.55, -0.35, 0.45], np.float32)
        a, b = noise4(q, t, 3, 11), noise4(q + 7.3, t, 3, 12)
        off = (a * a + b * b) * (far + 0.10) ** 2
        near = 0.55 + 0.45 * (z + 1) / 2             # (those at the back dimmer)
        out = np.clip((1.02 - far) * 14, 0, 1)
        thin += ds * near * out * np.exp(-off / 0.0034)
        wide += ds * near * out * np.exp(-off / 0.026)
        cloud = noise4(p * 1.9 + 3.1, t, 3, 13) + 0.5 * noise4(p * 4.0, t, 3, 14)
        mist += ds * np.clip(cloud + 0.15, 0, 1) * near
    rr = r[inside]
    beat = 1 + 0.10 * math.sin(2 * math.pi * i / FRAMES) + 0.05 * math.sin(6 * math.pi * i / FRAMES + 1)
    heart = np.exp(-(rr / 0.23) ** 2) * beat
    glow = np.exp(-(rr / 0.55) ** 2) * beat
    rim = np.clip((rr - 0.70) / 0.30, 0, 1) ** 2.4
    where = np.clip(thin * 4.2, 0, 1)
    v = 0.07 + 0.30 * np.clip(mist * 1.1, 0, 1) + 0.62 * np.clip(wide * 1.5, 0, 1) + 0.55 * glow + 0.50 * rim
    fire = 1 - (1 - where * 0.95) * (1 - np.clip(heart * 1.05, 0, 1)) * (1 - 0.35 * np.clip(wide - 0.35, 0, 1))
    disc = np.clip((1 - r) * n / 2 * 0.955, 0, 1)
    pics = []
    for what in (v, fire):
        full = np.zeros((n, n), np.float32)
        full[inside] = np.clip(what, 0, 1)
        pics.append(full)
    small = [np.asarray(Image.fromarray(m).resize((SIZE, SIZE), Image.BOX)) for m in (pics[0] * disc, disc, pics[1] * disc)]
    return i, small


def draw_ball(sheet, draft):
    with ProcessPoolExecutor(4) as pool:
        for i, (v, disc, fire) in pool.map(ball, [(i, draft) for i in range(FRAMES)]):
            x, y = i % ACROSS * SIZE, i // ACROSS * SIZE
            v = np.where(disc > 1e-3, v / np.maximum(disc, 1e-3), 0)
            sheet[y:y + SIZE, x:x + SIZE] = np.dstack([v, v, v, disc])
            sheet[FIRE + y:FIRE + y + SIZE, x:x + SIZE] = np.dstack([np.ones_like(fire)] * 3 + [fire])
    x, y, n, _ = HALO
    yy, xx = (np.mgrid[0:n, 0:n] + 0.5) / n * 2 - 1
    r = np.hypot(xx, yy)
    a = np.clip(1 - r, 0, 1) ** 2.0 * 0.95
    sheet[y:y + n, x:x + n] = np.dstack([np.ones((n, n))] * 3 + [a])


def draw_tick(sheet):
    """One of the lights round the ball that go out as its time does."""
    x, y, w, h = TICK
    yy, xx = np.mgrid[0:h, 0:w] + 0.5
    qx, qy = np.abs(xx - w / 2) - (13 - 5), np.abs(yy - h / 2) - (9 - 5)         # 26 along, 18 across, its corners round
    far = np.hypot(np.clip(qx, 0, None), np.clip(qy, 0, None)) + np.minimum(np.maximum(qx, qy), 0) - 5
    a = np.clip(0.5 - far, 0, 1)
    a = a + 0.55 * np.clip(1 - far / 13, 0, 1) ** 2.2 * (1 - a)
    sheet[y:y + h, x:x + w] = np.dstack([np.ones((h, w))] * 3 + [a])


# ---- THE POUCH ----

def draw_pouch(sheet, tmp, draft):
    sys.path[:0] = [HERE, os.path.join(HERE, "key")]
    import dial as D
    import kit as K
    import bpy
    K.clear()
    K.SNOW[0] = 0.25
    hide = K.mat("pouch hide", "#6b4426", 0.55, 0.0, wear=0.5, bump=0.35, bump_scale=26)
    lining = K.mat("pouch lining", "#0c1016", 0.9, 0.0, wear=0.2, bump=0.2, bump_scale=30)
    steel = K.mat("pouch steel", "#4a545f", 0.36, 0.95, wear=0.55, bump=0.12, bump_scale=22)
    brass = K.mat("pouch brass", "#b07a35", 0.30, 1.0, wear=0.45)
    K.SNOW[0] = 0.0
    dark = K.mat("pouch dark", "#04080c", 0.40, 0.0)
    thread = K.mat("pouch thread", "#8a7a5e", 0.8)
    pale = K.ice("pouch icicle", "#3f9be0", "#eefaff", 0.10)
    snow = K.mat("pouch snow", "#e9f3fc", 0.75, bump=0.6, bump_scale=9)
    P = K.empty()
    wide, tall = 2.86, 1.22                                   # the front, in the device's units: 96 px each
    front = []

    def keep(o):
        front.append(o)
        return o

    def ordered(w, h, r, x=0, y=0, n=8):                      # square at the top, round below
        out = [(x + w / 2, y + h / 2), (x - w / 2, y + h / 2)]
        for cx, a in ((-w / 2 + r, 180), (w / 2 - r, 270)):
            for i in range(n + 1):
                t = math.radians(a + 90 * i / n)
                out.append((x + cx + r * math.cos(t), y - h / 2 + r + r * math.sin(t)))
        return out
    keep(D.flat([ordered(wide, tall, 0.30)], 0.30, hide, P, (0, -0.10, 0), bevel=0.07))
    # its lip, and the band the plate sits on
    top = tall / 2
    keep(D.tube([(-wide / 2 - 0.02, -0.20, top - 0.01), (-1.2, -0.30, top + 0.02), (1.2, -0.30, top + 0.02), (wide / 2 + 0.02, -0.20, top - 0.01)], 0.066, brass, P))
    keep(D.flat([D.rounded(2.62, 0.60, 0.10)], 0.06, steel, P, (0, -0.34, -0.06), bevel=0.03))
    plate = keep(D.flat([D.rounded(2.36, 0.42, 0.05)], 0.03, dark, P, (0, -0.395, -0.06), bevel=0.008))
    for x in (-1.24, 1.24):
        keep(K.ball((0.042, 0.03, 0.042), brass, P, (x, -0.40, -0.06)))
    # stitches along the sides and the bottom
    for i in range(9):
        x = -1.08 + 2.16 * i / 8
        keep(K.box((0.13, 0.025, 0.030), thread, P, (x, -0.335, -tall / 2 + 0.075), bevel=0.008))
    # corners in brass, and a ring at each to hang it by
    for s in (-1, 1):
        keep(K.box((0.20, 0.36, 0.26), brass, P, (s * (wide / 2 - 0.02), -0.13, top - 0.10), bevel=0.04))
        keep(K.cyl(0.05, 0.05, steel, P, (s * (wide / 2 - 0.02), -0.33, top - 0.10), D.FLAT, n=6, bevel=0.006))
    before = set(bpy.context.scene.objects)
    D.drift(snow, P, [(-wide / 2 - 0.02, -0.16, top + 0.07), (-0.62, -0.32, top + 0.085)], 0.070, 3)
    D.drift(snow, P, [(0.85, -0.30, top + 0.085), (wide / 2, -0.16, top + 0.07)], 0.060, 5)
    D.icicles(pale, P, [(-1.22, -0.2, -tall / 2 + 0.05, 0.34), (1.18, -0.2, -tall / 2 + 0.05, 0.24)])
    front.extend(o for o in bpy.context.scene.objects if o not in before)
    # behind the card: the other side of the pouch, a bit higher
    back = [D.flat([D.rounded(wide - 0.16, tall + 0.44, 0.20, 0, 0.16)], 0.10, lining, P, (0, 0.42, 0), bevel=0.04),
            D.tube([(-wide / 2 + 0.16, 0.36, top + 0.30), (-0.6, 0.34, top + 0.37), (0.6, 0.34, top + 0.37), (wide / 2 - 0.16, 0.36, top + 0.30)], 0.045, hide, P)]
    K.world("#31465e", 0.55)
    K.area((-5, -9, 8), (0, 0, 0), 5, 1300, "#e8f3ff")
    K.area((2, -10, 1), (0, 0, 0), 7, 330, "#cfe0f2")
    K.area((8, 3, 5), (0, 0, 0), 4, 1500, "#58b4ff")
    K.area((7, -4, -6), (0, 0, 0), 3, 620, "#ff9a4a")
    pw, ph = POUCH[2:]
    K.camera((0, -26, 1.6), (0, 0, 0.14), lens=88 * 1024 / pw)                  # as large as the device is drawn
    k = 0.5 if draft else 1
    w, h = int(pw * k), int(ph * k)

    def show(what):
        for o in front:
            o.hide_render = what != "front"
        for o in back:
            o.hide_render = what != "back"
    for what, (x, y, _, _) in (("front", POUCH), ("back", BACK)):
        show(what)
        col, _ = K.render(w, h, 50 if draft else 220, tmp + "/_")
        a = col[..., 3]
        rgb = D.srgb(col[..., :3] / np.maximum(a, 1e-4)[..., None] * 1.15)
        shade = np.clip(D.blur(a, 6 * k) * 0.8, 0, 1)                           # it stands off what is behind it
        whole = a + shade * (1 - a)
        rgb = np.where(whole[..., None] > 1e-4, rgb * (a / np.maximum(whole, 1e-4))[..., None], 0)
        pic = np.dstack([rgb, whole])
        if k != 1:
            pic = np.asarray(Image.fromarray((np.clip(pic, 0, 1) * 255).astype(np.uint8), "RGBA").resize((pw, ph), Image.LANCZOS), float) / 255
        sheet[y:y + ph, x:x + pw] = pic
    show("front")
    m = D.masks({"plates": {}, "icons": {}, "windows": {}, "channel": plate, "lens": front[0], "slab": front[0]}, w, h, tmp)
    print("In the pouch's own px:")
    for name, q in (("name", m["channel"]), ("hide", m["lens"])):
        print("\t%s = { %s }," % (name, ", ".join("%d" % round(v / k) for v in D.bounds(q))))


def main():
    args = sys.argv[1:]
    draft = "--draft" in args
    only = [a for a in args if a in ("ball", "pouch", "tick")]
    rest = [a for a in args if a not in ("--draft", "ball", "pouch", "tick")]
    tmp = rest[0] if rest else os.path.join(ROOT, "out")
    os.makedirs(tmp, exist_ok=True)
    path = OUT if not draft else os.path.join(tmp, "core.png")
    sheet = np.zeros((1024, 1024, 4))
    if only and os.path.exists(path):
        sheet = np.asarray(Image.open(path).convert("RGBA"), float) / 255
        sheet = sheet.copy()
    if not only or "ball" in only:
        draw_ball(sheet, draft)
    if not only or "pouch" in only:
        draw_pouch(sheet, tmp, draft)
    draw_tick(sheet)
    im = Image.fromarray((np.clip(sheet, 0, 1) * 255 + 0.5).astype(np.uint8), "RGBA")
    im.save(path, optimize=True)
    view = Image.new("RGBA", (1024, 1024), (58, 66, 72, 255))
    view.alpha_composite(im)
    view.convert("RGB").save(os.path.join(tmp, "view.png"))
    # The loop, coloured as the game does.
    a = np.asarray(im, float) / 255
    frames = []
    for i in range(FRAMES):
        x, y = i % ACROSS * SIZE, i // ACROSS * SIZE
        rows = []
        for tint in ((78, 186, 255), (176, 96, 255), (255, 178, 60)):
            c = np.full((SIZE, SIZE, 3), 0.12)
            for oy, t in ((0, np.array(tint) / 255), (FIRE, np.array([1, 1, 1]))):
                p = a[oy + y:oy + y + SIZE, x:x + SIZE]
                c = c * (1 - p[..., 3:]) + p[..., :3] * t * p[..., 3:]
            rows.append(c)
        frames.append(Image.fromarray((np.hstack(rows) * 255).astype(np.uint8)).resize((SIZE * 9, SIZE * 3), Image.LANCZOS))
    frames[0].save(os.path.join(tmp, "ball.gif"), save_all=True, append_images=frames[1:], duration=83, loop=0)
    strip = Image.new("RGB", (SIZE * 9, SIZE * 9))
    for j in range(3):
        strip.paste(frames[j * 5], (0, j * SIZE * 3))
    strip.save(os.path.join(tmp, "ball.png"))


if __name__ == "__main__":
    main()
