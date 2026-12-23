#!/usr/bin/env python3
"""A picture of a map as you would stand in it: its own parts (.model.json)
ray traced -- sun and shadow, its lamps, the fog and the weather over it --
for the menus (the map's MapImage: 1024 x 576, what Roblox keeps).

    python3 tools/art/map_render.py MP_Icebreaker out.png [--large]
    python3 tools/art/map_render.py map.model.json out.png x y z  x y z  (from, at)

SHOTS has each map's own view and light. --quick: a rough one, to find a view.
"""
import concurrent.futures
import json
import math
import os
import sys

import numpy as np
from PIL import Image, ImageFilter

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..")
MAPS = os.path.join(ROOT, "src", "ServerStorage", "Packs", "Multiplayer", "Maps")

#        from, at, field of view; sun: towards it, its colour; sky low, sky
#        high; fog: its colour and how far; snow falling
SHOTS = {
    "MP_Icebreaker": dict(eye=(-61, 13.5, 32), at=(4, 7.5, -10), fov=74, sun=(-0.62, 0.42, 0.55), light=(1.5, 1.12, 0.82), low=(0.66, 0.68, 0.74), high=(0.24, 0.33, 0.46),
                          ambient=(0.38, 0.46, 0.60), fog=(0.62, 0.66, 0.73), far=330, snow=1500),
    "MP_Foundry": dict(eye=(-31.5, 16.4, 23), at=(3, 6, -6), fov=80, sun=(-0.66, 0.36, 0.50), light=(1.9, 1.12, 0.62), low=(0.93, 0.62, 0.38), high=(0.34, 0.32, 0.42),
                       ambient=(0.42, 0.36, 0.36), fog=(0.80, 0.55, 0.38), far=430, snow=0),
}
F = np.float32


def matrix(o):
    return np.array(o, dtype=F)


class Solid:
    def __init__(self, n):
        p = n["properties"]
        c = p["CFrame"]["CFrame"]
        self.name, self.wedge = n["name"], n["className"] == "WedgePart"
        self.pos, self.R = np.array(c["position"], F), matrix(c["orientation"])
        self.half = np.array(p["Size"], F) / 2
        self.color, self.material = np.array(p.get("Color", [.6, .6, .6]), F), p.get("Material", "Plastic")
        self.radius = float(np.linalg.norm(self.half))

    def hit(self, o, d):
        """Rays o + t d (o: 3 or N x 3): t (inf: missed) and which side."""
        lo, ld = (o - self.pos) @ self.R, d @ self.R
        with np.errstate(divide="ignore", invalid="ignore"):
            inv = 1.0 / np.where(np.abs(ld) < 1e-7, 1e-7, ld)
            a, b = (-self.half - lo) * inv, (self.half - lo) * inv
            near, far = np.minimum(a, b), np.maximum(a, b)
            side = np.argmax(near, axis=-1)
            t0, t1 = np.max(near, axis=-1), np.min(far, axis=-1)
            if self.wedge:
                # Under the slope: y / hy <= z / hz.
                h = self.half
                f = lo[..., 1] / h[1] - lo[..., 2] / h[2]
                g = ld[..., 1] / h[1] - ld[..., 2] / h[2]
                g = np.where(np.abs(g) < 1e-7, 1e-7, g)
                t = -f / g
                enter, leave = g < 0, g > 0
                on = enter & (t > t0)
                t0, side = np.where(on, t, t0), np.where(on, 3, side)
                t1 = np.where(leave & (t < t1), t, t1)
            ok = (t1 > t0) & (t1 > 1e-3)
            t = np.where(ok & (t0 > 1e-3), t0, np.inf)
        return t.astype(F), side

    def normal(self, side, d):
        ld = d @ self.R
        n = np.zeros_like(ld)
        for k in range(3):
            m = side == k
            n[m, k] = -np.sign(ld[m, k])
        m = side == 3
        if m.any():
            s = np.array([0, 1 / self.half[1], -1 / self.half[2]], F)
            n[m] = s / np.linalg.norm(s)
        return n @ self.R.T


def noise(x, y, seed=0):
    """Smooth noise, 0 to 1."""
    xi, yi = np.floor(x).astype(np.int64), np.floor(y).astype(np.int64)
    fx, fy = x - xi, y - yi
    fx, fy = fx * fx * (3 - 2 * fx), fy * fy * (3 - 2 * fy)

    def h(a, b):
        v = (a * 374761393 + b * 668265263 + seed * 69069) & 0xFFFFFFFF
        v = ((v ^ (v >> 13)) * 1274126177) & 0xFFFFFFFF
        return ((v ^ (v >> 16)) & 0xFFFF) / 65535.0
    return (h(xi, yi) * (1 - fx) + h(xi + 1, yi) * fx) * (1 - fy) + (h(xi, yi + 1) * (1 - fx) + h(xi + 1, yi + 1) * fx) * fy


def surface(s, local, side, color):
    """The material's grain on it."""
    u = np.where(side == 0, local[:, 2], local[:, 0])
    v = np.where((side == 1) | (side == 3), local[:, 2], local[:, 1])
    seed = hash(s.name) & 0xFFFF if False else sum(map(ord, s.name)) & 0xFFFF
    broad, fine = noise(u * 0.35 + seed, v * 0.35, seed), noise(u * 2.6, v * 2.6, seed + 7)
    k = 0.86 + broad * 0.2 + fine * 0.10
    m = s.material
    if m == "CorrodedMetal":
        k = k * (0.86 + 0.18 * (np.sin(u * 5.2) > -0.2)) * (1 - 0.35 * np.clip(noise(u * 0.8, v * 0.25, seed + 3) - 0.62, 0, 1) * 2.4)
    elif m in ("Metal", "DiamondPlate"):
        k = k * (1 - 0.32 * ((np.mod(u + 40, 6.0) < 0.12) | (np.mod(v + 40, 5.0) < 0.12)))
    elif m == "WoodPlanks":
        k = k * (1 - 0.38 * (np.mod(v + 40, 1.1) < 0.10)) * (0.9 + 0.2 * noise(u * 0.4, np.floor((v + 40) / 1.1), seed))
    elif m == "Brick":
        row = np.floor((v + 40) / 0.9)
        k = k * (1 - 0.26 * ((np.mod(v + 40, 0.9) < 0.10) | (np.mod(u + 40 + 0.9 * np.mod(row, 2), 1.8) < 0.10)))
    elif m == "Concrete":
        k = k * (1 - 0.22 * (np.mod(u + 40, 8.0) < 0.10))
    elif m in ("Snow", "Glacier"):
        k = 0.93 + broad * 0.10 + 0.04 * fine
    elif m == "Ground":
        k = 0.72 + broad * 0.36 + fine * 0.2
    return color * k[:, None].astype(F)


def blocked(solids, points, towards, dist=None, skip=()):
    """Is something between each point and the light?  towards: 3 (parallel)
    or N x 3 (unit), dist: N."""
    out = np.zeros(len(points), bool)
    c = points.mean(0)
    r = float(np.max(np.linalg.norm(points - c, axis=1))) if len(points) else 0
    for s in solids:
        if s.name in skip:
            continue
        if towards.ndim == 1:
            # Only what lies within its shadow's tube.
            rel = points - s.pos
            along = rel @ towards
            off = np.linalg.norm(rel - along[:, None] * towards, axis=1)
            near = (~out) & (off < s.radius) & (along < s.radius)
        else:
            if np.linalg.norm(s.pos - c) > r + s.radius:
                continue
            near = ~out
        i = np.nonzero(near)[0]
        if not len(i):
            continue
        t, _ = s.hit(points[i], towards if towards.ndim == 1 else towards[i])
        out[i] |= t < (np.inf if dist is None else dist[i] - 0.3)
    return out


def spread(solids, points, which, towards):
    """`blocked` for those points, a few thousand at a time on every core."""
    parts = np.array_split(which, max(len(which) // 24000, 1))
    with concurrent.futures.ThreadPoolExecutor(os.cpu_count()) as pool:
        yield from zip(parts, pool.map(lambda part: blocked(solids, points[part], towards), parts))


def render(path, shot, w, h, seed=3):
    data = json.load(open(path))
    solids, lamps = [], []
    for n in data["children"]:
        if n["className"] not in ("Part", "WedgePart"):
            continue
        p = n["properties"]
        if p.get("Transparency", 0) >= 0.95:
            continue
        s = Solid(n)
        solids.append(s)
        for k in n.get("children", []):
            if k["className"] in ("PointLight", "SpotLight"):
                q = k["properties"]
                at = s.pos.copy()
                if s.name.startswith("FurnaceMouth"):
                    at = at + np.array([0, 2, -4 if s.pos[2] < 0 else 4], F)
                elif s.pos[1] > 9:
                    at = at - np.array([0, 1.2, 0], F)
                lamps.append((at, float(q["Range"]) * 1.25, float(q["Brightness"]), np.array(q["Color"], F), s.name))
    eye, at = np.array(shot["eye"], F), np.array(shot["at"], F)
    f = at - eye
    f /= np.linalg.norm(f)
    right = np.cross(f, [0, 1, 0]).astype(F)
    right /= np.linalg.norm(right)
    up = np.cross(right, f)
    k = math.tan(math.radians(shot["fov"]) / 2)
    xs, ys = (np.arange(w) + 0.5) / w * 2 - 1, 1 - (np.arange(h) + 0.5) / h * 2
    d = (f[None, None] + right[None, None] * (xs[None, :, None] * k) + up[None, None] * (ys[:, None, None] * k * h / w)).astype(F)
    d /= np.linalg.norm(d, axis=2, keepdims=True)
    depth, which, sides = np.full((h, w), np.inf, F), np.full((h, w), -1, np.int32), np.zeros((h, w), np.int8)
    for i, s in enumerate(solids):
        corners = np.array([[a, b, c] for a in (-1, 1) for b in (-1, 1) for c in (-1, 1)], F) * s.half @ s.R.T + s.pos - eye
        z = corners @ f
        if z.max() < 0:
            continue
        x0, x1, y0, y1 = 0, w, 0, h
        if z.min() > 0.5:
            sx, sy = (corners @ right / z / k + 1) / 2 * w, (1 - corners @ up / z / (k * h / w)) / 2 * h
            x0, x1, y0, y1 = max(int(sx.min()) - 1, 0), min(int(sx.max()) + 2, w), max(int(sy.min()) - 1, 0), min(int(sy.max()) + 2, h)
            if x0 >= x1 or y0 >= y1:
                continue
        t, side = s.hit(eye, d[y0:y1, x0:x1])
        nearer = t < depth[y0:y1, x0:x1]
        depth[y0:y1, x0:x1][nearer] = t[nearer]
        which[y0:y1, x0:x1][nearer] = i
        sides[y0:y1, x0:x1][nearer] = side[nearer]
    low, high, fog = (np.array(shot[n], F) for n in ("low", "high", "fog"))
    lift = np.clip(d[..., 1:2] * 1.7, 0, 1) ** 0.75
    img = low * (1 - lift) + high * lift
    sun = np.array(shot["sun"], F)
    sun /= np.linalg.norm(sun)
    clouds = noise(d[..., 0] / (d[..., 1] + 0.18) * 2.4, d[..., 2] / (d[..., 1] + 0.18) * 2.4, 5) * 0.6 + noise(d[..., 0] / (d[..., 1] + 0.18) * 6, d[..., 2] / (d[..., 1] + 0.18) * 6, 9) * 0.4
    img = img + (np.clip(clouds - 0.5, 0, 1) * 0.35 * np.clip(d[..., 1] * 5, 0, 1))[..., None] * np.array(shot["light"], F) * 0.6
    hit = which >= 0
    P = eye + d[hit] * depth[hit][:, None]
    ids, sd, D = which[hit], sides[hit], d[hit]
    N, base, glow = np.zeros_like(P), np.zeros_like(P), np.zeros(len(P), bool)
    for i in np.unique(ids):
        m = ids == i
        s = solids[i]
        N[m] = s.normal(sd[m], D[m])
        base[m] = surface(s, (P[m] - s.pos) @ s.R, sd[m], s.color)
        glow[m] = s.material == "Neon"
    base = base ** 1.6          # nearer to how bright a colour is
    Q = P + N * 0.02
    small = [s for s in solids if s.name != "Ground"]
    facing = N @ sun
    lit = facing > 0
    shade = np.zeros(len(P), F)
    if lit.any():
        i = np.nonzero(lit)[0]
        for part, dark in spread(small, Q, i, sun):
            shade[part] = np.where(~dark, facing[part], 0)
    # Under a roof there is little sky.
    roofed = np.zeros(len(P), F)
    for j, way in enumerate(([0, 1, 0], [0.45, 0.8, 0.2], [-0.4, 0.8, -0.35])):
        v = np.array(way, F) / np.linalg.norm(way)
        pick = np.arange(j, len(P), 1)
        for part, dark in spread(small, Q, pick, v):
            roofed[part] += dark / 3.0
    sky = (0.62 + 0.38 * N[:, 1]) * (1 - 0.78 * roofed)
    light = np.array(shot["light"], F) * shade[:, None] + np.array(shot["ambient"], F) * sky[:, None]
    for at_, rng, bright, colour, name in lamps:
        rel = at_ - Q
        dist = np.linalg.norm(rel, axis=1)
        i = np.nonzero(dist < rng)[0]
        if not len(i):
            continue
        way = rel[i] / dist[i][:, None]
        fall = (1 - dist[i] / rng) ** 2 * np.clip(np.sum(way * N[i], axis=1), 0, 1) * bright * 1.5
        on = np.nonzero(fall > 0.004)[0]
        if len(on):
            dark = blocked(small, Q[i][on], way[on], dist[i][on], skip=(name,))
            light[i[on]] += (fall[on] * ~dark)[:, None] * colour
    col = base * light * 1.25
    col[glow] = base[glow] * 0.6 + 1.0 * np.array([1.0, 0.72, 0.38], F) * 1.3
    far = np.exp(-(depth[hit] / shot["far"]) ** 1.25)[:, None]
    hazy = fog + np.array(shot["light"], F) * 0.22 * (np.clip(D @ sun, 0, 1) ** 4)[:, None]
    img[hit] = col * far + hazy ** 1.3 * (1 - far)
    # The glow round what shines.
    img = img / (1 + img * 0.32) * 1.22
    im = Image.fromarray((np.clip(img, 0, 1) ** (1 / 1.55) * 255).astype(np.uint8))
    bright = np.clip(img - 0.92, 0, 1)
    bloom = np.asarray(Image.fromarray((np.clip(bright * 2, 0, 1) * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(w / 90)), F) / 255
    out = np.asarray(im, F) / 255 + bloom * 0.7
    rand = np.random.default_rng(seed)
    if shot.get("snow"):
        flakes = np.zeros((h, w), F)
        n = shot["snow"]
        z = rand.uniform(0.15, 1, n) ** 2
        for x, y, q in zip(rand.integers(0, w, n), rand.integers(0, h, n), z):
            r = max(int(w / 1600 * (1 + 4 * q * q)), 1)
            flakes[max(y - r, 0):y + r, max(x - r, 0):x + r] = np.maximum(flakes[max(y - r, 0):y + r, max(x - r, 0):x + r], 0.35 + 0.35 * q)
        flakes = np.asarray(Image.fromarray((flakes * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(w / 1500)), F) / 255
        out = out * (1 - flakes[..., None]) + flakes[..., None] * np.array([0.95, 0.97, 1.0], F)
    yy, xx = np.mgrid[0:h, 0:w]
    v = 1 - 0.42 * np.clip(((xx / w - .5) ** 2 * 1.6 + (yy / h - .5) ** 2 * 1.9) * 1.5, 0, 1)
    out = out * v[..., None] + rand.normal(0, 0.011, (h, w, 1))
    return Image.fromarray((np.clip(out, 0, 1) * 255).astype(np.uint8))


if __name__ == "__main__":
    args = [a for a in sys.argv[1:] if not a.startswith("--")]
    name = args[0]
    path = name if name.endswith(".json") else os.path.join(MAPS, name + ".model.json")
    shot = dict(SHOTS.get(os.path.basename(path).split(".")[0], SHOTS["MP_Foundry"]))
    if len(args) >= 8:
        shot["eye"], shot["at"] = tuple(map(float, args[2:5])), tuple(map(float, args[5:8]))
    W, H = (1024, 576)
    big = render(path, shot, *((W // 2, H // 2) if "--quick" in sys.argv else (W * 2, H * 2)))
    (big if "--large" in sys.argv else big.resize((W, H), Image.LANCZOS)).save(args[1], optimize=True)
