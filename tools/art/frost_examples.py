"""Frost growing over a rifle and in from the edges of the view, as a drawing
(python3 tools/make_frost_textures.py --examples DIR): the real pictures,
grown as Player/LivePictures.Growing and Player/FrostEdge do it, on a stand-in
gun. frost.gif is all of it, frost_steps.png four moments, larger."""
import multiprocessing
import os
import sys

import numpy as np
from PIL import Image, ImageDraw

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import camo_examples as rifle  # noqa: E402

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
SIZE, TILE, OPAQUE, LAG = 256, 0.55, 0.9, 0.12   # as Player/Wetness, Player/LivePictures
GUN = np.array([0.105, 0.11, 0.12])
W = {}


def load(path, size=None):
    img = Image.open(os.path.join(ROOT, "assets", path)).convert("RGBA")
    return np.asarray(img.resize(size, Image.LANCZOS) if size else img).astype(float)


def setup(w, h, scale):
    from make_frost_textures import SEEDS
    frost = load("frost/frost.png", (SIZE, SIZE))
    at = (np.arange(SIZE) + 0.5) / SIZE
    near = np.full((SIZE, SIZE), 9.0)
    for sx, sy in SEEDS:
        dx, dy = np.abs(at - sx), np.abs(at - sy)
        near = np.minimum(near, np.hypot(np.minimum(dx, 1 - dx)[None], np.minimum(dy, 1 - dy)[:, None]))
    i = np.arange(SIZE * SIZE).reshape(SIZE, SIZE)
    when = near + LAG * (1 - frost[..., 3] / 255) + 0.02 * (i * 7919 % 101) / 101
    W.update(scene=rifle.Scene(w, h, scale), frost=frost, when=when / when.max(), beads=load("rain/beads.png", (SIZE, SIZE)),
             edge=Image.open(os.path.join(ROOT, "assets/frost/frostedge.png")).convert("RGBA"), size=(w, h))


def frame(job):
    """A moment: how wet, how frozen; `edge`: how far in the view's frost is."""
    wet, ice, edge, text = job
    w, h = W["size"]
    pic = W["beads"].copy()
    pic[..., 3] *= 0.6 / OPAQUE * wet
    there = (W["when"] <= ice) & (ice > 0)
    pic[there] = W["frost"][there]
    camo = {"tile": TILE, "color": np.ones(3), "transparency": 1 - OPAQUE, "partColor": GUN * (1 - 0.12 * wet * (1 - ice)),
            "reflectance": 0.05 + 0.12 * wet * (1 - ice) + 0.05 * ice, "glow": 0}
    img = rifle.picture(W["scene"].draw(pic, camo)).convert("RGBA")
    if edge > 0:
        k = 1.55 - 0.41 * edge
        big = W["edge"].resize((round(w * k), round(h * k)), Image.LANCZOS)
        x, y = (big.width - w) // 2, (big.height - h) // 2
        big = big.crop((x, y, x + w, y + h))
        big.putalpha(big.getchannel("A").point(lambda a: round(a * 0.7 * min(edge * 1.6, 1))))
        img.alpha_composite(big)
    img = img.convert("RGB")
    f = rifle.font(round(h / 24))
    ImageDraw.Draw(img).text((w / 2, h * 0.93), text, font=f, anchor="mm", fill=(240, 244, 250),
                             stroke_width=max(h // 220, 1), stroke_fill=(20, 26, 34))
    return img


def main(folder):
    os.makedirs(folder, exist_ok=True)
    n = 26
    jobs = [(1, 0, 0, "Wet from the rain")] * 5
    jobs += [(1, i / n, i / n, "Freezing") for i in range(1, n + 1)]
    jobs += [(0, 1, 1, "Frozen")] * 7
    jobs += [(0, 1 - 0.75 * i / 6, 1, "Firing warms the gun") for i in range(1, 7)]
    jobs += [(0.6 * i / 8, 0.25 * (1 - i / 8), 1 - i / 8, "Out of the cold: it melts") for i in range(1, 9)]
    with multiprocessing.Pool(4, setup, (640, 360, 168)) as pool:
        shots = pool.map(frame, jobs, chunksize=2)
    shots = [s.quantize(200, dither=Image.Dither.NONE) for s in shots]
    shots[0].save(os.path.join(folder, "frost.gif"), save_all=True, append_images=shots[1:], duration=110, loop=0)
    stills = [(1, 0, 0, "Wet"), (1, 0.4, 0.4, "Freezing"), (0, 1, 1, "Frozen"), (0, 0.3, 1, "After firing")]
    with multiprocessing.Pool(4, setup, (1000, 562, 262)) as pool:
        big = pool.map(frame, stills, chunksize=1)
    sheet = Image.new("RGB", (2012, 1136), (19, 20, 23))
    for i, one in enumerate(big):
        sheet.paste(one, (i % 2 * 1012, i // 2 * 574))
    sheet.save(os.path.join(folder, "frost_steps.png"))
    print("examples in", folder)
