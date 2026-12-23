"""tools/art/ink/ink.py: turns what trace.c saw into inked comic art --
black shadows feathered at their edge, outlines that swell, halftone dots
for the half-lit, flat tints under it all."""
import os
import subprocess
import sys

import numpy as np
from scipy import ndimage as nd

FIGS = 10000        # things numbered from here on are figures; before it, the map's parts
HERE = os.path.dirname(os.path.abspath(__file__))


def build(where):
    exe = os.path.join(where, "ink_trace")
    src = os.path.join(HERE, "trace.c")
    if not os.path.exists(exe) or os.path.getmtime(exe) < os.path.getmtime(src):
        subprocess.run(["cc", "-O3", "-march=native", "-ffast-math", "-fopenmp", src, "-o", exe, "-lm"], check=True)
    return exe


def trace(exe, lines):
    raw = subprocess.run([exe], input=("\n".join(lines) + "\n").encode(), stdout=subprocess.PIPE, check=True).stdout
    w, h = np.frombuffer(raw[:8], np.int32)
    a = np.frombuffer(raw[8:], np.float32).reshape(h, w, 8)
    return {"t": a[..., 0], "n": a[..., 1:4], "id": a[..., 4].astype(int), "mat": a[..., 5].astype(int), "cos": a[..., 6], "sun": a[..., 7]}


def fuzz(shape, scale, seed=0, octaves=3):
    """Soft noise, 0 to 1, its blobs `scale` pixels across (a number, or (y, x))."""
    rng = np.random.default_rng(seed)
    sy, sx = (scale, scale) if np.isscalar(scale) else scale
    out, amp = np.zeros(shape, np.float32), 1.0
    for _ in range(octaves):
        g = rng.random((int(shape[0] / sy) + 4, int(shape[1] / sx) + 4), np.float32)
        z = nd.zoom(g, (shape[0] / (g.shape[0] - 3) * 1.0, shape[1] / (g.shape[1] - 3) * 1.0), order=1)[:shape[0], :shape[1]]
        if z.shape != tuple(shape):
            z = np.pad(z, ((0, shape[0] - z.shape[0]), (0, shape[1] - z.shape[1])), mode="edge")
        out += z * amp
        amp *= 0.5
        sy, sx = max(sy / 2, 1), max(sx / 2, 1)
    lo, hi = np.percentile(out, (1, 99))
    return np.clip((out - lo) / (hi - lo + 1e-9), 0, 1)


def step(x, a, b):
    t = np.clip((x - a) / (b - a + 1e-9), 0, 1)
    return t * t * (3 - 2 * t)


def dots(shape, tone, size, angle=45.0):
    """Halftone: how much ink (0 to 1) for `tone` (0 none, 1 solid)."""
    y, x = np.mgrid[0:shape[0], 0:shape[1]].astype(np.float32)
    a = np.radians(angle)
    u, v = (x * np.cos(a) + y * np.sin(a)) / size, (-x * np.sin(a) + y * np.cos(a)) / size
    d = np.hypot(u - np.round(u), v - np.round(v))
    r = np.sqrt(np.clip(tone, 0, 1) / np.pi) * 1.12
    return np.clip((r - d) * size / 1.3 + 0.5, 0, 1) * (tone > 0.01)


def lines(shape, tone, size, angle, seed=3):
    """Pen strokes: parallel, their weight by tone, wavering."""
    y, x = np.mgrid[0:shape[0], 0:shape[1]].astype(np.float32)
    a = np.radians(angle)
    v = (-x * np.sin(a) + y * np.cos(a)) / size + (fuzz(shape, size * 14, seed) - 0.5) * 1.4
    d = np.abs(v - np.round(v))
    return np.clip((np.clip(tone, 0, 1) * 0.55 - d) * size / 1.3 + 0.5, 0, 1) * (tone > 0.02)


def edges(g, px, far=60.0, per=None):
    """Outlines: round each thing thick, where a form folds or one part
    passes another thin. px: a line's weight in pixels; per: studs a pixel
    is, so that a small face isn't all line."""
    t, ids, n, mat = g["t"], g["id"], g["n"], g["mat"]
    who = ids >= FIGS
    dt = np.zeros(t.shape, bool)
    fold = np.zeros(t.shape, bool)
    other = np.zeros(t.shape, bool)
    for ax in (0, 1):
        for sh in (1, -1):
            q = np.roll(t, sh, ax)
            near = np.minimum(t, q)
            dt |= (np.abs(t - q) > 0.03 * near + 0.1) & (t <= q)
            other |= (np.roll(ids, sh, ax) != ids) & (t <= q)
            m = (n * np.roll(n, sh, ax)).sum(-1)
            fold |= (m < 0.55) & (ids >= 0) & ~who
            fold |= (np.roll(mat, sh, ax) != mat) & who & (np.roll(ids, sh, ax) == ids)
    for k in (dt, fold, other):
        k[0], k[-1], k[:, 0], k[:, -1] = False, False, False, False
    wob = fuzz(t.shape, 26 * px, 5)
    near = np.clip(1.5 - t / far, 0.35, 1.25)

    def thick(mask, w, most):
        d = nd.distance_transform_edt(~mask)
        idx = nd.distance_transform_edt(~mask, return_distances=False, return_indices=True)
        ww = w * near * (0.55 + 0.9 * wob)
        if per is not None:
            ww = np.minimum(ww, np.maximum(most / np.maximum(per, 1e-5), 0.55))
        ww = ww[idx[0], idx[1]]
        return np.clip(ww - d + 0.5, 0, 1)

    out = np.zeros(t.shape, np.float32)
    if (other & who).any():
        out = np.maximum(out, thick(other & who, 2.2 * px, 0.075))
    if (dt & who).any():
        out = np.maximum(out, thick(dt & who, 1.5 * px, 0.035))
    if (fold & who).any():
        out = np.maximum(out, thick(fold & who, 0.8 * px, 0.014) * 0.9)
    if ((dt | other) & ~who).any():
        out = np.maximum(out, thick((dt | other) & ~who, 1.15 * px, 0.2))
    if (fold & ~who).any():
        out = np.maximum(out, thick(fold & ~who, 0.8 * px, 0.12))
    return out
