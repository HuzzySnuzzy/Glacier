"""Draws the minimap's icons into assets/hud/map_icons.png: your own arrow, your
side, one of them down, an enemy's shot, a gun for sale on a wall. Where each
goes is read from src/ReplicatedStorage/GlacierModules/MapIcons.luau (PIECES).

    python3 tools/make_map_icons.py

Upload it (Studio: View > Asset Manager > Bulk Import) and paste the id into
MapIcons.luau (SHEET). Needs numpy and Pillow.

They are seen some 20 px across, so: few shapes, big ones, a dark edge round
each. All in greys: the light parts take the colour the game gives them.
"""
import os
import re

import numpy as np
from PIL import Image, ImageChops, ImageDraw, ImageFilter

HERE = os.path.dirname(os.path.abspath(__file__))
LAYOUT = os.path.join(HERE, "../src/ReplicatedStorage/GlacierModules/MapIcons.luau")
OUT = os.path.join(HERE, "../assets/hud/map_icons.png")
PIECES = {m[0]: tuple(int(v) for v in m[1:]) for m in
          re.findall(r"^\t(\w+)\s*= \{ (\d+), (\d+), (\d+), (\d+),", open(LAYOUT).read(), re.M)}
S = 12          # drawn this many times the size, then brought down
EDGE = (10, 12, 16)


class Cell:
    """One icon, 64 x 64, drawn in those units."""

    def __init__(self):
        self.im = Image.new("RGBA", (64 * S, 64 * S), (0, 0, 0, 0))
        self.d = ImageDraw.Draw(self.im)

    def poly(self, pts, fill):
        self.d.polygon([(x * S, y * S) for x, y in pts], fill=fill)

    def disc(self, x, y, r, fill):
        self.d.ellipse([(x - r) * S, (y - r) * S, (x + r) * S, (y + r) * S], fill=fill)

    def edged(self, wide, soft=1.2, alpha=0.95):
        """What is drawn so far, on a dark edge `wide` round it."""
        a = self.im.getchannel("A")
        grown = a.filter(ImageFilter.GaussianBlur(wide * S * 0.5)).point(lambda v: 255 if v > 22 else 0)
        grown = ImageChops.lighter(grown, a).filter(ImageFilter.GaussianBlur(soft * S * 0.5))
        under = Image.new("RGBA", self.im.size, EDGE + (0,))
        under.putalpha(grown.point(lambda v: int(v * alpha)))
        under.alpha_composite(self.im)
        self.im = under
        self.d = ImageDraw.Draw(self.im)

    def done(self):
        # (Brought down with the colour weighed by how solid it is, so no edge
        # goes grey.)
        a = np.asarray(self.im, float) / 255
        a[..., :3] *= a[..., 3:]
        a = a.reshape(64, S, 64, S, 4).mean((1, 3))
        a[..., :3] = np.where(a[..., 3:] > 1e-4, a[..., :3] / np.maximum(a[..., 3:], 1e-4), np.array(EDGE) / 255)
        return a


def grey(v):
    return (int(255 * v),) * 3 + (255,)


def me():
    """An arrowhead knapped out of ice: a ridge down the middle, the light on
    its left, chips off its barbs."""
    c = Cell()
    tip, notch = (32, 5), (32, 45)
    c.poly([tip, (52, 56), notch, (12, 56)], grey(1))
    c.poly([tip, notch, (12, 56)], grey(1.0))
    c.poly([tip, (52, 56), notch], grey(0.66))
    c.poly([tip, (43, 33), notch], grey(0.80))        # a facet off the ridge
    c.poly([notch, (12, 56), (23.5, 42)], grey(0.84))
    c.poly([notch, (52, 56), (40.5, 42)], grey(0.50))
    c.edged(4.5)
    return c.done()


def friend():
    """An open chevron: the way they look is plain at any size, and it is not
    your own arrow."""
    c = Cell()
    c.poly([(32, 9), (54, 47), (44, 55), (32, 35), (20, 55), (10, 47)], grey(1))
    c.poly([(32, 9), (54, 47), (44, 55), (32, 35)], grey(0.72))
    c.edged(5)
    return c.done()


def down():
    """A cross on a round plate: somebody to get to."""
    c = Cell()
    c.disc(32, 32, 20, grey(1))
    c.edged(5)
    for w, h in ((8, 27), (27, 8)):
        c.d.rounded_rectangle([(32 - w / 2) * S, (32 - h / 2) * S, (32 + w / 2) * S, (32 + h / 2) * S], 1.5 * S, fill=EDGE + (255,))
    return c.done()


def enemy():
    """A blip (red, unless told otherwise): bright in the middle, a hard dark
    edge, a glow round it."""
    y, x = np.mgrid[0:64, 0:64] + 0.5
    r = np.hypot(x - 32, y - 32)
    out = np.zeros((64, 64, 4))

    def over(rgb, a):
        a = np.clip(a, 0, 1)[..., None]
        was = out[..., 3:]
        whole = a + was * (1 - a)
        out[..., :3] = np.where(whole > 1e-4, (np.array(rgb) * a + out[..., :3] * was * (1 - a)) / np.maximum(whole, 1e-4), np.array(rgb))
        out[..., 3:] = whole

    over((1.0, 1.0, 1.0), 0.45 * np.clip(1 - r / 31, 0, 1) ** 1.5)
    over((0.10, 0.10, 0.10), np.clip(18.5 - r, 0, 1))
    over((0.66, 0.66, 0.66), np.clip(15.5 - r, 0, 1))
    over((1.0, 1.0, 1.0), np.clip((13 - r) / 5, 0, 1))
    return out


def wallbuy():
    """The gun chalked on the wall: a rifle's outline, stock to muzzle."""
    c = Cell()
    white = grey(1)
    c.poly([(3, 27), (15, 25), (15, 31), (13, 33), (4, 38)], white)              # stock
    c.poly([(14, 24), (39, 24), (39, 33), (14, 33)], white)                      # receiver
    c.poly([(17, 32), (23, 32), (20.5, 42), (14.5, 42)], white)                  # grip
    c.poly([(27, 32), (34.5, 32), (38.5, 45), (31.5, 47)], white)                # magazine
    c.poly([(38, 25), (51, 25), (51, 31.5), (38, 31.5)], white)                  # handguard
    c.poly([(50, 26.3), (62, 26.3), (62, 29.6), (50, 29.6)], white)              # barrel
    c.poly([(54, 21), (57, 21), (57, 27), (54, 27)], white)                      # front sight
    c.poly([(21, 19.5), (34, 19.5), (34, 24.5), (21, 24.5)], white)              # rail and sight
    c.edged(4.5)
    return c.done()


def main():
    wide = max(x + w for x, y, w, h in PIECES.values())
    tall = max(y + h for x, y, w, h in PIECES.values())
    out = np.zeros((tall, wide, 4))
    for name, (x, y, w, h) in PIECES.items():
        assert (w, h) == (64, 64), name
        out[y:y + h, x:x + w] = globals()[name]()
    os.makedirs(os.path.dirname(OUT), exist_ok=True)
    Image.fromarray((np.clip(out, 0, 1) * 255 + 0.5).astype(np.uint8), "RGBA").save(OUT, optimize=True)
    print("wrote", os.path.relpath(OUT, os.path.join(HERE, "..")), wide, "x", tall)


if __name__ == "__main__":
    main()
