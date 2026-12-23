"""A barrel heating to a glow and cooling, as Player/BarrelGlow draws it, on a
stand-in rifle, by day and in the dark. A drawing, not a picture of the game.

    python3 tools/art/barrel_examples.py DIR
"""
import multiprocessing
import os
import re
import sys

import numpy as np
from PIL import Image, ImageDraw

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path[:0] = [HERE, os.path.dirname(HERE)]
import camo_examples as rifle  # noqa: E402

SRC = open(os.path.join(HERE, "../../src/ServerScriptService/Glacier1/Player/BarrelGlow.luau")).read()
RAMP = np.array([[float(v) for v in m.split(",")] for m in re.findall(r"\{ ([\d., ]+) \}", SRC[SRC.index("local RAMP"):SRC.index("function Glow.Colour")])])
MUZZLE, LENGTH, HOT = 2.06, 1.5, (4, 5, 6)     # studs; the pieces of rifle.GUN that glow (its tube, its brake, the sight's post)
W = {}


def colour(k):
    return np.stack([np.interp(k, RAMP[:, 0], RAMP[:, i]) for i in (1, 2, 3)], -1) / 255, np.interp(k, RAMP[:, 0], RAMP[:, 4])


def heat(q, t):
    return t * np.clip(1 - np.maximum(q, 0) / (0.4 + 0.6 * t), 0, 1) ** 1.15


def setup(w, h, scale):
    s = rifle.Scene(w, h, scale)
    ow, oh = w * s.over, h * s.over
    a, b = np.radians(24), np.radians(13)
    into = np.array([-np.sin(a) * np.cos(b), -np.sin(b), -np.cos(a) * np.cos(b)])
    right = np.array([np.cos(a), 0, -np.sin(a)])
    up = np.cross(right, into)
    up = up if up[1] > 0 else -up
    px, py = np.meshgrid((np.arange(ow) - ow / 2 + 0.5) / (scale * s.over), (oh / 2 - np.arange(oh) - 0.5) / (scale * s.over))
    eye = (np.array([0.33, -0.09, 0]) + px[..., None] * right + py[..., None] * up) - into * 6
    at = eye + s.far[..., None] * into
    on = s.hit & (at[..., 0] > 1.361) & (at[..., 1] < 0.21) & (at[..., 1] > -0.05)

    def screen(x):
        p = np.array([x, 0.03, 0]) - np.array([0.33, -0.09, 0])
        return w / 2 + p @ right * scale, h / 2 - p @ up * scale
    back = MUZZLE - at[..., 0]
    # Its brake, and its tube.
    W.update(scene=s, piece=np.where(back < 0.16, 0.08, 0.43) / LENGTH, on=on, size=(w, h), scale=scale, back=screen(1.36), tip=screen(MUZZLE + 0.3 * 0.7), muzzle=screen(MUZZLE), at=at)


def frame(job):
    t, day, text = job
    s, (w, h) = W["scene"], W["size"]
    k = s.over
    small = lambda a: a.reshape(h, k, w, k, -1).mean((1, 3))  # noqa: E731
    lit = (s.light * 1.15)[..., None]
    base = np.where((s.wears == 1)[..., None], np.array([0.15, 0.155, 0.165]), np.array([0.05, 0.06, 0.08]))
    rgb, solid = colour(heat(W["piece"], t))
    # Neon, whatever the light, each piece as hot as the middle of it.
    solid = (np.round(solid * 6) / 6 * W["on"])[..., None]
    # The small light over the barrel, on what is near it.
    near = np.linalg.norm(W["at"] - np.array([MUZZLE - 0.3 * 0.7, 0.4, 0]), axis=-1)
    glow = (2 * t * t * np.clip(1 - near / 5, 0, 1) ** 2 * 0.5)[..., None] * colour(np.array(0.35 + 0.4 * t))[0]
    level = 1.5 if day else 0.16
    light = lit * level + glow
    img = (base * light + (s.mirror * (0.1 + 0.4 * (1 - s.facing) ** 4))[..., None] * level * 0.8)
    img = img * (1 - solid) + rgb * solid
    sky = np.array([0.42, 0.5, 0.58]) if day else np.array([0.018, 0.02, 0.028])
    img = small(np.where(s.hit[..., None], img, sky))
    # The strip of light along it.
    yy, xx = np.mgrid[0:h, 0:w]
    a, b = np.array(W["back"]), np.array(W["tip"])
    d = b - a
    along = ((xx - a[0]) * d[0] + (yy - a[1]) * d[1]) / (d @ d)
    off = np.abs((xx - a[0]) * d[1] - (yy - a[1]) * d[0]) / np.linalg.norm(d)
    wide = 0.062 * (3 + 2 * t) * W["scale"] / 2
    disc = np.clip(1 - np.sqrt((2 * along - 1) ** 2 + (off / wide) ** 2), 0, 1) ** 1.6
    mid, tip, m = heat(0.35, t), heat(0.0, t), 1 / 1.3
    show = 2 * np.interp(along, [0, 0.5, m, 1], [0, 0.75 * mid, 0.9 * tip, 0]) * disc * (t > 0)
    img = img + colour(np.interp(along, [0, 0.5, m, 1], [0.2, max(mid, 0.2), max(tip * 0.9, 0.2), max(tip * 0.6, 0.2)]))[0] * show[..., None]
    img = np.clip(img, 0, 1) ** (1 / 1.15)
    out = rifle.picture(img)
    ImageDraw.Draw(out).text((w / 2, h * 0.92), text, font=rifle.font(round(h / 17)), anchor="mm", fill=(240, 242, 246), stroke_width=2, stroke_fill=(16, 18, 22))
    return out


def main(folder):
    os.makedirs(folder, exist_ok=True)
    up = [i / 13 for i in range(14)]
    ts = up + [1] * 5 + [1 - i / 13 for i in range(1, 14)] + [0] * 2
    names = ["Firing"] * 19 + ["Cooling"] * 15
    jobs = [(t, day, n) for t, n in zip(ts, names) for day in (True, False)]
    w, h = 560, 270
    with multiprocessing.Pool(4, setup, (w, h, 148)) as pool:
        done = pool.map(frame, jobs, chunksize=4)
    shots = []
    for i in range(0, len(done), 2):
        both = Image.new("RGB", (w, h * 2 + 6), (0, 0, 0))
        both.paste(done[i], (0, 0))
        both.paste(done[i + 1], (0, h + 6))
        shots.append(both.quantize(220, dither=Image.Dither.NONE))
    shots[0].save(os.path.join(folder, "hot_barrel.gif"), save_all=True, append_images=shots[1:], duration=110, loop=0)
    print("examples in", folder)


if __name__ == "__main__":
    main(sys.argv[1])
