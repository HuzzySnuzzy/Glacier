"""What the camos the game paints look like on a gun: a rifle of blocks and
tubes, traced here with the camo laid on as the game tiles it. A drawing, not a
picture of the game. Used by tools/make_camo_textures.py --examples DIR."""
import math
import multiprocessing
import os
import subprocess

import numpy as np
from PIL import Image, ImageDraw, ImageFont

from make_camo_textures import camos, paint

STILL = ("Gold", "Arctic", "Woodland", "Tiger", "Digital", "Carbon", "Damascus")
MOVING = ("HexGrid", "Prism", "Magma", "Galaxy", "Tide", "Code")


def rot(deg):
    a = math.radians(deg)
    return np.array([[math.cos(a), -math.sin(a), 0], [math.sin(a), math.cos(a), 0], [0, 0, 1.0]])


# kind, middle, size (x along the gun, y up, z across), turned, wears the camo
GUN = [
    ("box", (0.00, 0.03, 0), (1.04, 0.17, 0.15), 0, 1), ("box", (-0.04, -0.12, 0), (0.86, 0.15, 0.13), 0, 1),
    ("box", (0.93, 0.03, 0), (0.86, 0.19, 0.18), 0, 1), ("tube", (1.62, 0.03, 0), (0.56, 0.062, 0.062), 0, 1),
    ("tube", (1.96, 0.03, 0), (0.2, 0.1, 0.1), 0, 1), ("box", (1.39, 0.1, 0), (0.1, 0.2, 0.07), 0, 1),
    ("box", (0.42, 0.135, 0), (1.86, 0.04, 0.09), 0, 1), ("box", (0.33, -0.4, 0), (0.25, 0.52, 0.11), 13, 1),
    ("box", (-0.36, -0.34, 0), (0.17, 0.36, 0.11), -20, 1), ("tube", (-0.74, 0.02, 0), (0.5, 0.1, 0.1), 0, 1),
    ("box", (-1.05, -0.03, 0), (0.46, 0.23, 0.12), 0, 1), ("box", (-1.29, -0.07, 0), (0.07, 0.36, 0.13), 0, 1),
    ("box", (-1.0, -0.17, 0), (0.42, 0.09, 0.1), 12, 1), ("box", (-0.05, -0.29, 0), (0.34, 0.025, 0.05), 0, 1),
    ("box", (0.02, -0.22, 0), (0.03, 0.12, 0.03), 12, 1), ("box", (0.05, 0.19, 0), (0.3, 0.08, 0.13), 0, 1),
    ("tube", (0.05, 0.3, 0), (0.42, 0.19, 0.19), 0, 1), ("tube", (0.262, 0.3, 0), (0.012, 0.15, 0.15), 0, 0),
    ("box", (0.86, -0.17, 0), (0.09, 0.22, 0.1), 8, 1), ("box", (-0.02, 0.05, 0.085), (0.32, 0.075, 0.03), 0, 0),
] + [("box", (-0.44 + i * 0.075, 0.165, 0), (0.035, 0.025, 0.09), 0, 1) for i in range(24) if not 4 <= i <= 9]


def trace(w, h, scale, yaw=24, pitch=13, mid=(0.33, -0.09)):
    """Each pixel: how far, its normal, its place on that side (studs) and
    where on the tile that part starts, whether it wears the camo."""
    a, b = math.radians(yaw), math.radians(pitch)
    into = np.array([-math.sin(a) * math.cos(b), -math.sin(b), -math.cos(a) * math.cos(b)])
    right = np.array([math.cos(a), 0, -math.sin(a)])
    up = np.cross(right, into)
    up = up if up[1] > 0 else -up
    px, py = np.meshgrid((np.arange(w) - w / 2 + 0.5) / scale, (h / 2 - np.arange(h) - 0.5) / scale)
    eye = (np.array([mid[0], mid[1], 0]) + px[..., None] * right + py[..., None] * up) - into * 6
    far = np.full((h, w), 1e9)
    normal, uv, wears = np.zeros((h, w, 3)), np.zeros((h, w, 4)), np.zeros((h, w), int) - 1
    for i, (kind, at, size, turn, wear) in enumerate(GUN, 1):
        r = rot(turn)
        o, d = (eye - np.array(at)) @ r, into @ r
        d = np.where(np.abs(d) < 1e-9, 1e-9, d)
        half = np.array(size) / 2
        if kind == "box":
            t0, t1 = (-half - o) / d, (half - o) / d
            near, away = np.minimum(t0, t1), np.maximum(t0, t1)
            t = near.max(-1)
            ok = (t < away.min(-1)) & (t < far)
            axis = near.argmax(-1)
            p = o + t[..., None] * d
            n = np.zeros_like(p)
            np.put_along_axis(n, axis[..., None], -np.sign(d)[axis][..., None], -1)
            # Edges a little round, so they catch the light.
            soft = 0.014
            for k in range(3):
                over = np.clip((np.abs(p[..., k]) - (half[k] - soft)) / soft, 0, 1) * (axis != k)
                n[..., k] += np.sign(p[..., k]) * over * 0.8
        else:
            rad = half[1]
            qa = d[1] ** 2 + d[2] ** 2
            qb = o[..., 1] * d[1] + o[..., 2] * d[2]
            disc = qb ** 2 - qa * (o[..., 1] ** 2 + o[..., 2] ** 2 - rad ** 2)
            t = (-qb - np.sqrt(np.maximum(disc, 0))) / qa
            p = o + t[..., None] * d
            side = (disc > 0) & (np.abs(p[..., 0]) <= half[0])
            tc = (-np.sign(d[0]) * half[0] - o[..., 0]) / d[0]
            pc = o + tc[..., None] * d
            cap = pc[..., 1] ** 2 + pc[..., 2] ** 2 <= rad ** 2
            use_cap = cap & (~side | (tc < t))
            t = np.where(use_cap, tc, t)
            p = np.where(use_cap[..., None], pc, p)
            ok = (side | cap) & (t < far)
            n = np.stack([np.zeros_like(t), p[..., 1] / rad, p[..., 2] / rad], -1)
            n[use_cap] = (-np.sign(d[0]), 0, 0)
            axis = np.where(use_cap, 0, np.where(np.abs(n[..., 1]) > np.abs(n[..., 2]), 1, 2))
        n = n / np.maximum(np.linalg.norm(n, axis=-1, keepdims=True), 1e-9)
        # A tiled Texture: from a corner of the side, studs over the tile.
        u = np.where(axis == 0, p[..., 2] + half[2], p[..., 0] + half[0])
        v = np.where(axis == 1, p[..., 2] + half[2], half[1] - p[..., 1])
        far = np.where(ok, t, far)
        normal[ok] = (n @ r.T)[ok]
        uv[ok] = np.stack([u, v, np.full_like(u, i * 0.618 % 1), np.full_like(u, i * 0.382 % 1)], -1)[ok]   # (as Gunsmith.ApplyCamo)
        wears[ok] = wear
    return far, normal, uv, wears, into


def sample(img, uv):
    n = img.shape[0]
    x, y = uv[..., 0] * n - 0.5, uv[..., 1] * n - 0.5
    x0, y0 = np.floor(x).astype(int), np.floor(y).astype(int)
    fx, fy = x - x0, y - y0
    if img.ndim == 3:
        fx, fy = fx[..., None], fy[..., None]
    def g(a, b):
        return img[b % n, a % n]
    return (g(x0, y0) * (1 - fx) + g(x0 + 1, y0) * fx) * (1 - fy) + (g(x0, y0 + 1) * (1 - fx) + g(x0 + 1, y0 + 1) * fx) * fy


def sky(d):
    """What the glass mirrors: a dim room with two long lights in it."""
    up, across = d[..., 1], d[..., 0]
    room = 0.05 + 0.11 * np.clip(up + 0.3, 0, 1)
    a = np.exp(-((up - 0.62) / 0.1) ** 2) * (0.6 + 0.4 * np.sin(across * 9)) * 1.5
    b = np.exp(-((up + 0.02 - 0.12 * across) / 0.05) ** 2) * 0.35
    return room + a + b


class Scene:
    def __init__(self, w, h, scale, over=2):
        self.w, self.h, self.over = w, h, over
        self.far, n, self.uv, self.wears, into = trace(w * over, h * over, scale * over)
        self.hit = self.far < 1e8
        bounce = into - 2 * (n @ into)[..., None] * n
        self.facing = np.clip(-(n @ into), 0, 1)
        self.mirror = sky(bounce)
        self.light = 0.35 + 0.65 * np.clip(n @ (np.array([0.35, 0.8, 0.48])), 0, 1)

    def draw(self, pic, camo):
        """The gun in `pic` (size x size x rgba), worn as `camo` says."""
        on = (self.wears == 1)[..., None]
        p = sample(pic.astype(float) / 255, self.uv[..., :2] / camo["tile"] + self.uv[..., 2:])
        colour, solid = p[..., :3] * camo["color"], p[..., 3:] * (1 - camo["transparency"]) * on
        metal = camo["reflectance"]
        fresnel = 0.05 + metal + 0.45 * (1 - self.facing) ** 4
        base = np.where(on, camo["partColor"], np.array([0.05, 0.06, 0.08]))
        lit = self.light[..., None] * 1.15
        gloss = self.mirror[..., None] * fresnel[..., None] * (np.array([0.86, 0.9, 1.0]) * (1 - metal) + camo["partColor"] * 2 * metal)
        img = base * lit + gloss
        img = img * (1 - solid) + (colour * lit + gloss * 0.45) * solid
        # What lights up by itself: the bright of the picture.
        bright = p[..., :3].max(-1, keepdims=True) * solid
        shine = colour * bright ** 2 * min(1.0, camo["glow"] * 0.45) * self.hit[..., None]
        yy, xx = np.mgrid[0:self.h * self.over, 0:self.w * self.over]
        back = 0.075 + 0.07 * np.exp(-(((xx / self.over - self.w / 2) / (self.w * 0.42)) ** 2 + ((yy / self.over - self.h * 0.45) / (self.h * 0.42)) ** 2))
        img = np.where(self.hit[..., None], img, back[..., None] * np.array([0.9, 0.95, 1.12]))
        k = self.over

        def small(a):
            return a.reshape(self.h, k, self.w, k, 3).mean((1, 3))
        img, shine = small(img), small(shine)
        unit = self.w / 800
        if camo["glow"] > 0:
            img = img + shine * 0.6 + 0.4 * blur(shine, 2.5 * unit) + 0.3 * blur(shine, 10 * unit) + 0.25 * blur(shine, 34 * unit)
        img = np.where(img < 0.7, img, 0.7 + 0.3 * (1 - np.exp(-(img - 0.7) / 0.3)))
        return np.clip(img, 0, 1) ** (1 / 1.15)


def blur(a, r):
    """A soft glow: a gaussian, by the spectrum (edges padded)."""
    pad = int(r * 3) + 1
    b = np.pad(a, ((pad, pad), (pad, pad), (0, 0)))
    fy, fx = np.fft.fftfreq(b.shape[0])[:, None], np.fft.rfftfreq(b.shape[1])[None]
    k = np.exp(-2 * (np.pi * r) ** 2 * (fx ** 2 + fy ** 2))[..., None]
    out = np.fft.irfft2(np.fft.rfft2(b, axes=(0, 1)) * k, s=b.shape[:2], axes=(0, 1))
    return np.maximum(out[pad:-pad, pad:-pad], 0)


def font(size):
    for f in ("/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf",):
        if os.path.exists(f):
            return ImageFont.truetype(f, size)
    return ImageFont.load_default(size)


def label(img, text, at, size, fill=(225, 228, 236)):
    ImageDraw.Draw(img).text(at, text, font=font(size), fill=fill)


def picture(a):
    return Image.fromarray((a * 255 + 0.5).astype(np.uint8))


def worn(path):
    """How a camo is worn: its numbers, colours 0-1."""
    src = """local c = dofile(arg[1])
local function three(t) t = t or { 255, 255, 255 } return t[1] .. "," .. t[2] .. "," .. t[3] end
print(table.concat({ c.name, c.tile or 2, c.transparency or 0, c.reflectance or 0, c.glow or 0, three(c.color), three(c.partColor) }, ";"))"""
    f = subprocess.run(["lua5.1", "-", path], input=src, capture_output=True, text=True, check=True).stdout.strip().split(";")
    rgb = [np.array([float(v) for v in t.split(",")]) / 255 for t in f[5:]]
    return {"name": f[0], "tile": float(f[1]), "transparency": float(f[2]), "reflectance": float(f[3]), "glow": float(f[4]),
            "color": rgb[0], "partColor": rgb[1]}


SCENES = {}


def sheet_part(job):
    size, scale, path, detail, times = job
    if size not in SCENES:
        SCENES[size] = Scene(*size, scale)
    camo = worn(path)
    return camo["name"], [picture(SCENES[size].draw(p, camo)) for p in paint(path, 512 if detail > 1 else 256, detail, times)]


def draw(folder):
    os.makedirs(folder, exist_ok=True)
    paths = camos()
    w, h, frames = 800, 384, 15
    names = STILL + MOVING
    jobs = [((w, h), 212, paths[n], 4, ()) for n in names]
    jobs += [((640, 307), 170, paths[n], 1, [3 + f / 12 for f in range(frames)]) for n in MOVING]
    with multiprocessing.Pool(min(4, os.cpu_count() or 1)) as pool:
        done = pool.map(sheet_part, jobs, chunksize=1)
    for file, first, count in (("camos_still", 0, len(STILL)), ("camos_moving", len(STILL), len(MOVING))):
        sheet = Image.new("RGB", (w * 2, h * ((count + 1) // 2)), (19, 20, 23))
        for i in range(count):
            name, (one,) = done[first + i]
            label(one, name, (24, 18), 24)
            sheet.paste(one, (i % 2 * w, i // 2 * h))
        sheet.save(os.path.join(folder, file + ".png"))
    moving = []
    for name, part in done[len(names):]:
        for one in part:
            label(one, name, (20, 14), 20)
            moving.append(one.quantize(200, dither=Image.Dither.NONE))
    moving[0].save(os.path.join(folder, "camos_moving.gif"), save_all=True, append_images=moving[1:], duration=83, loop=0)
    print("examples in", folder)
