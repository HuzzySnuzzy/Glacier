"""tools/art/ink/figures.py: who is in the comic (depot_splash.py) -- a body
put in a pose by where its hands and feet are, dressed as a zombie or as one
of the pack's four (Cast: Einar, Maude, Horst, Gerrit), as the rounded shapes
trace.c blends together. Facing -Z, 6 studs tall, right hand at +X."""
import math
import random

import numpy as np

SKIN, COAT, CLOTH, LEATHER, GUN, HAT, LIGHT, GLOW, BONE, HAIR = range(1, 11)


def V(*a):
    return np.array(a, float)


def unit(a):
    n = np.linalg.norm(a)
    return a / n if n > 1e-9 else a


def turn(yaw, pitch=0.0, roll=0.0):
    """Columns: right, up, back -- after a turn about Y, then X, then Z (degrees)."""
    y, p, r = (math.radians(q) for q in (yaw, pitch, roll))
    ry = np.array([[math.cos(y), 0, math.sin(y)], [0, 1, 0], [-math.sin(y), 0, math.cos(y)]])
    rx = np.array([[1, 0, 0], [0, math.cos(p), -math.sin(p)], [0, math.sin(p), math.cos(p)]])
    rz = np.array([[math.cos(r), -math.sin(r), 0], [math.sin(r), math.cos(r), 0], [0, 0, 1]])
    return ry @ rx @ rz


class Fig:
    def __init__(self, fid, at=(0, 0, 0), yaw=0.0, size=1.0, tilt=0.0):
        self.id, self.at, self.R, self.s = fid, V(*at), turn(yaw, tilt), size
        self.lines = ["fig %d" % fid]

    def _p(self, p):
        return " ".join("%.4f" % q for q in self.at + self.s * (self.R @ np.asarray(p, float)))

    def _r(self, r):
        return " ".join("%.5f" % q for q in (self.R @ r).reshape(-1))

    def cone(self, a, b, ra, rb, mat, k=0.1, crease=0.0):
        s = self.s
        self.lines.append("cone %d %.4f %.4f %s %s %.4f %.4f" % (mat, k * s, crease * s, self._p(a), self._p(b), ra * s, rb * s))

    def tail(self, a, b, ra, rb, mat, k=0.1, rag=0.0):
        s = self.s
        self.lines.append("tail %d %.4f %.4f %s %s %.4f %.4f" % (mat, k * s, rag * s, self._p(a), self._p(b), ra * s, rb * s))

    def ball(self, c, r, mat, k=0.1, crease=0.0, rot=np.eye(3), kind="ball"):
        s = self.s
        r = (r, r, r) if np.isscalar(r) else r
        self.lines.append("%s %d %.4f %s%s %s %s" % (kind, mat, k * s, "" if kind == "cut" else "%.4f " % (crease * s), self._p(c),
                                                     " ".join("%.4f" % (q * s) for q in r), self._r(rot)))

    def cut(self, c, r, mat, k=0.03, rot=np.eye(3)):
        self.ball(c, r, mat, k, 0, rot, "cut")

    def slab(self, c, h, mat, k=0.01, rnd=0.02, rot=np.eye(3)):
        self.ball(c, h, mat, k, rnd, rot, "slab")


def bend(a, b, l1, l2, pole):
    """The elbow or knee between a and b, out toward `pole`; and b, no
    further off than the limb is long."""
    d = b - a
    n = np.linalg.norm(d)
    if n > (l1 + l2) * 0.995:
        d = d / n * (l1 + l2) * 0.995
        b, n = a + d, (l1 + l2) * 0.995
    u = unit(d)
    x = (l1 * l1 - l2 * l2 + n * n) / (2 * n)
    h = math.sqrt(max(l1 * l1 - x * x, 0))
    side = pole - u * np.dot(pole, u)
    return a + u * x + unit(side) * h, b


def frame(fwd, up=(0, 1, 0)):
    """Columns right, up, back: looking along fwd."""
    b = -unit(np.asarray(fwd, float))
    r = unit(np.cross(np.asarray(up, float), b))
    return np.column_stack([r, np.cross(b, r), b])


def hand(f, at, d, up, mat=SKIN, spread=0.0, curl=0.5, thumb=1, size=1.0, claw=False):
    """A hand at the wrist `at`, along d, its back toward `up`: the fingers
    apart (spread) and closed (curl, 0 to 1). thumb: +1 or -1, its side."""
    R = frame(d, up)
    z = size
    palm = at + R @ V(0, 0, -0.17 * z)
    f.ball(palm, (0.13 * z, 0.065 * z, 0.17 * z), mat, 0.06, 0, R)
    for i, x in enumerate((-0.095, -0.032, 0.032, 0.095)):
        base = at + R @ V(x * z, 0, -0.29 * z)
        a1 = math.radians(-20 - 75 * curl + (12 if claw else 0))
        sd = x * 10 * spread * 0.45
        l1, l2 = (0.17 if i in (1, 2) else 0.145) * z, (0.17 if claw else 0.13) * z
        d1 = unit(V(sd, math.sin(a1), -math.cos(a1)))
        mid = base + R @ d1 * l1
        a2 = a1 - math.radians(35 + 55 * curl)
        tip = mid + R @ unit(V(sd * 0.7, math.sin(a2), -math.cos(a2))) * l2
        f.cone(base, mid, 0.042 * z, 0.036 * z, mat, 0.03)
        f.cone(mid, tip, 0.036 * z, (0.012 if claw else 0.028) * z, mat, 0.015)
    t0 = at + R @ V(0.09 * z * thumb, 0, -0.1 * z)
    t1 = t0 + R @ V((0.1 + 0.08 * spread) * z * thumb, -0.05 * z, -0.12 * z)
    f.cone(t0, t1, 0.05 * z, 0.038 * z, mat, 0.04)
    f.cone(t1, t1 + R @ V(-0.02 * z * thumb, -0.07 * z * curl, -0.11 * z), 0.036 * z, 0.018 * z if claw else 0.028 * z, mat, 0.015)


def head(f, at, R, who, gape=0.0):
    """A head at `at` (its middle), turned R, for `who`."""
    p = lambda x, y, z: at + R @ V(x, y, -z)       # z: out of the face
    dead = who.startswith("z")
    big = 1.12 if who == "horst" else 1.0
    q = lambda *r: tuple(v * big for v in r)
    f.ball(p(0, 0.08, -0.03), q(0.29, 0.33, 0.35), SKIN, 0.08, 0.012 if dead else 0, R)
    f.ball(p(0, -0.17 - gape * 0.08, 0.1), q(0.2 if not dead else 0.17, 0.2, 0.2), SKIN, 0.1, 0, R)
    f.cone(p(-0.13, 0.075, 0.26), p(0.13, 0.075, 0.26), 0.05, 0.05, SKIN, 0.06)          # the brow
    f.cone(p(-0.17, -0.07, 0.2), p(-0.1, -0.13, 0.22), 0.05, 0.04, SKIN, 0.06)           # cheekbones
    f.cone(p(0.17, -0.07, 0.2), p(0.1, -0.13, 0.22), 0.05, 0.04, SKIN, 0.06)
    if not dead:
        f.cone(p(0, 0.03, 0.31), p(0, -0.09, 0.38), 0.035, 0.055, SKIN, 0.04)
    for s in (-1, 1):
        f.cut(p(0.115 * s, 0.0, 0.33), (0.085, 0.062, 0.09) if dead else (0.07, 0.04, 0.05), BONE + 20, 0.03, R)
        f.ball(p(0.3 * s, -0.02, -0.02), (0.035, 0.09, 0.06), SKIN, 0.03, 0, R)
        if dead:
            f.ball(p(0.115 * s, 0.0, 0.27), 0.032, GLOW, 0.001)
    if dead:
        f.cut(p(0, -0.05, 0.36), (0.035, 0.05, 0.06), BONE + 20, 0.02, R)                # no nose
        f.cut(p(0, -0.19 - gape * 0.05, 0.3), (0.095, 0.03 + 0.09 * gape, 0.13), BONE + 20, 0.02, R)
        for i in range(-2, 3):
            f.cone(p(i * 0.036, -0.155, 0.275), p(i * 0.036, -0.185, 0.28), 0.015, 0.011, BONE, 0.004)
            f.cone(p(i * 0.034, -0.235 - gape * 0.1, 0.265), p(i * 0.034, -0.205 - gape * 0.1, 0.27), 0.014, 0.01, BONE, 0.004)
        if who == "zhelmet":
            f.ball(p(0, 0.17, -0.03), (0.4, 0.3, 0.43), HAT, 0.02, 0, R)
            f.ball(p(0, 0.07, -0.03), (0.47, 0.06, 0.51), HAT, 0.03, 0, R)
        elif who == "zcap":
            f.ball(p(0, 0.27, -0.03), (0.34, 0.15, 0.37), HAT, 0.03, 0.01, R)
            f.ball(p(0, 0.19, 0.28), (0.24, 0.025, 0.17), LEATHER, 0.02, 0, R)
        elif who == "zhair":
            for i in range(9):
                a = i * 0.75
                f.cone(p(0.25 * math.cos(a), 0.3, -0.05 + 0.22 * math.sin(a)), p(0.33 * math.cos(a + 0.3), 0.02, -0.14 + 0.25 * math.sin(a)), 0.05, 0.012, HAIR, 0.03)
        return
    if who == "einar":           # a trapper's hat, its flaps down; a beard
        f.ball(p(0, 0.23, -0.02), (0.37, 0.27, 0.41), HAT, 0.04, 0.015, R)
        f.slab(p(0, 0.23, 0.33), (0.27, 0.12, 0.05), HAIR, 0.05, 0.05, R)
        for s in (-1, 1):
            f.slab(p(0.34 * s, -0.06, -0.02), (0.05, 0.22, 0.15), HAIR, 0.06, 0.05, R)
        f.ball(p(0, -0.24, 0.13), (0.22, 0.2, 0.2), HAIR, 0.06, 0.02, R)
        f.cone(p(-0.1, -0.12, 0.31), p(0.1, -0.12, 0.31), 0.045, 0.045, HAIR, 0.05)
    elif who == "maude":         # a flying helmet, the goggles up on it, a grin
        f.ball(p(0, 0.13, -0.06), (0.34, 0.33, 0.37), LEATHER, 0.03, 0, R)
        for s in (-1, 1):
            f.ball(p(0.31 * s, -0.05, -0.01), (0.07, 0.15, 0.12), LEATHER, 0.05, 0, R)
            f.cone(p(0.12 * s, 0.27, 0.22), p(0.13 * s, 0.29, 0.31), 0.1, 0.1, GUN, 0.01)
            f.ball(p(0.13 * s, 0.295, 0.36), (0.085, 0.085, 0.06), LIGHT, 0.004, 0, R)
        f.cone(p(-0.3, 0.2, 0.05), p(0.3, 0.2, 0.05), 0.05, 0.05, LEATHER, 0.04)
        f.cut(p(0, -0.17, 0.31), (0.075, 0.018, 0.05), BONE + 20, 0.01, R)
        for i in range(4):
            f.cone(p(0.1 - 0.07 * i, -0.1, -0.3), p(0.3 - 0.05 * i, -0.45 - 0.06 * i, -0.5), 0.07, 0.02, HAIR, 0.05)
    elif who == "horst":         # bare-headed, a strongman's moustache
        f.ball(p(0, 0.12, -0.05), (0.345, 0.33, 0.4), SKIN, 0.05, 0, R)
        for s in (-1, 1):
            f.cone(p(0.02 * s, -0.12, 0.42), p(0.2 * s, -0.17, 0.36), 0.06, 0.05, HAIR, 0.03)
            f.cone(p(0.2 * s, -0.17, 0.36), p(0.33 * s, -0.06, 0.27), 0.05, 0.015, HAIR, 0.03)
            f.cone(p(0.3 * s, 0.02, 0.05), p(0.28 * s, -0.16, 0.12), 0.05, 0.05, HAIR, 0.03)
    elif who == "gerrit":        # a flat cap and round glasses
        f.ball(p(0, 0.29, -0.04), (0.39, 0.13, 0.42), HAT, 0.05, 0.012, R)
        f.ball(p(0, 0.23, 0.32), (0.25, 0.03, 0.17), HAT, 0.03, 0, R)
        for s in (-1, 1):
            f.cone(p(0.125 * s, 0.0, 0.33), p(0.125 * s, 0.0, 0.355), 0.095, 0.095, GUN, 0.004)
            f.ball(p(0.125 * s, 0.0, 0.40), (0.078, 0.078, 0.06), LIGHT, 0.002, 0, R)
            f.cone(p(0.21 * s, 0.01, 0.33), p(0.3 * s, 0.02, 0.05), 0.02, 0.02, GUN, 0.004)
        f.cone(p(-0.05, 0.02, 0.38), p(0.05, 0.02, 0.38), 0.018, 0.018, GUN, 0.004)
        f.ball(p(0, -0.3, 0.17), (0.09, 0.1, 0.09), HAIR, 0.05, 0, R)


def gun(f, grip, d, kind, up=(0, 1, 0)):
    """A gun held at `grip`, along d. Returns where the other hand goes, and
    the muzzle."""
    R = frame(d, up)
    p = lambda x, y, z: grip + R @ V(x, y, -z)
    s = lambda c, h, m=GUN: f.slab(p(*c), h, m, 0.004, 0.015, R)
    if kind == "m14":
        s((0, 0.02, -0.55), (0.05, 0.1, 0.32), LEATHER)
        s((0, 0.1, 0.1), (0.055, 0.075, 0.4), LEATHER)
        s((0, 0.1, 0.72), (0.05, 0.055, 0.3), LEATHER)
        f.cone(p(0, 0.13, 0.4), p(0, 0.13, 1.75), 0.03, 0.026, GUN, 0.004)
        s((0, -0.13, 0.3), (0.035, 0.16, 0.09))
        s((0, 0.2, 1.7), (0.014, 0.06, 0.02))
        return p(0, 0.02, 0.75), p(0, 0.13, 1.8)
    if kind == "m4":
        s((0, 0.05, -0.5), (0.045, 0.09, 0.2))
        f.cone(p(0, 0.1, -0.4), p(0, 0.1, 0), 0.035, 0.035, GUN, 0.004)
        s((0, 0.09, 0.15), (0.05, 0.09, 0.27))
        s((0, 0.26, 0.15), (0.02, 0.025, 0.2))
        s((0, 0.2, 0.32), (0.018, 0.05, 0.02))
        s((0, 0.2, -0.02), (0.018, 0.05, 0.02))
        f.cone(p(0, 0.1, 0.42), p(0, 0.1, 0.9), 0.075, 0.065, GUN, 0.004)
        f.cone(p(0, 0.1, 0.9), p(0, 0.1, 1.3), 0.024, 0.024, GUN, 0.004)
        s((0, -0.16, 0.2), (0.03, 0.18, 0.075))
        s((0, 0.2, 0.92), (0.012, 0.07, 0.02))
        return p(0, 0.03, 0.62), p(0, 0.1, 1.35)
    if kind == "negev":
        s((0, 0.06, -0.55), (0.06, 0.12, 0.25))
        s((0, 0.1, 0.2), (0.09, 0.13, 0.5))
        s((0.02, -0.22, 0.28), (0.16, 0.2, 0.2))
        f.cone(p(0, 0.12, 0.65), p(0, 0.12, 1.75), 0.05, 0.045, GUN, 0.004)
        f.cone(p(0, 0.12, 1.6), p(0, 0.12, 1.85), 0.065, 0.065, GUN, 0.004)
        f.cone(p(0.03, 0.05, 1.2), p(0.2, -0.3, 1.0), 0.02, 0.02, GUN, 0.004)
        f.cone(p(-0.03, 0.05, 1.2), p(-0.2, -0.3, 1.0), 0.02, 0.02, GUN, 0.004)
        f.cone(p(0, 0.32, 0.35), p(0, 0.32, 0.7), 0.03, 0.03, GUN, 0.004)
        f.cone(p(0, 0.32, 0.65), p(0, 0.15, 0.7), 0.025, 0.025, GUN, 0.004)
        for i in range(7):
            f.cone(p(0.14, 0.06 - 0.055 * i, 0.22 + 0.02 * i), p(0.27, 0.06 - 0.055 * i, 0.22 + 0.02 * i), 0.02, 0.014, BONE, 0.002)
        return p(0, 0.0, 0.8), p(0, 0.12, 1.9)
    if kind == "trench":
        s((0, 0.0, -0.5), (0.05, 0.1, 0.3), LEATHER)
        s((0, 0.09, 0.08), (0.05, 0.085, 0.25))
        f.cone(p(0, 0.15, 0.3), p(0, 0.15, 1.5), 0.05, 0.05, GUN, 0.004)
        f.cone(p(0, 0.04, 0.3), p(0, 0.04, 1.2), 0.035, 0.035, GUN, 0.004)
        f.cone(p(0, 0.04, 0.65), p(0, 0.04, 1.0), 0.075, 0.075, LEATHER, 0.004)
        return p(0, -0.03, 0.82), p(0, 0.15, 1.55)
    # a pistol
    s((0, 0.08, 0.13), (0.035, 0.055, 0.24))
    s((0, -0.08, -0.02), (0.033, 0.14, 0.06))
    return p(0, -0.06, 0.02), p(0, 0.09, 0.4)


WEAR = {      # torso, legs, how much of a coat (skirts), how wide, how creased
    "einar": (COAT, CLOTH, 0.45, 1.06, 0.05), "maude": (LEATHER + 10, CLOTH, 0.0, 0.88, 0.035),
    "horst": (LIGHT, CLOTH, 0.0, 1.32, 0.045), "gerrit": (COAT, CLOTH, 1.0, 0.95, 0.05),
    "z": (COAT, CLOTH, 0.35, 0.96, 0.075), "zcap": (COAT, CLOTH, 0.9, 1.0, 0.075), "zhelmet": (COAT, CLOTH, 0.3, 1.05, 0.075),
    "zhair": (CLOTH, COAT, 0.0, 0.92, 0.075),
}


def person(f, who, hips=(0, 3.0, 0), lean=(0, 0, 0), look=(0, 0, 0), hands=((0.9, 2.6, -0.3), (-0.9, 2.6, -0.3)),
           feet=((0.35, 0, 0), (-0.35, 0, 0)), toes=(8, -8), elbows=((0.6, -0.6, 0.6), (-0.6, -0.6, 0.6)), knees=((0.15, 0, -1), (-0.15, 0, -1)),
           weapon=None, aim=(0, 0, -1), grip="right", gape=0.6, spread=0.8, curl=0.25, palms=None, seed=1, skirt=None, aimup=(0, 1, 0)):
    """lean, look: (forward, turned, to the side), degrees. hands: right, left
    (left is the weapon's when there is one). toes: which way each foot points."""
    rng = random.Random(seed)
    top, legs, tails, wide, cr = WEAR[who]
    dead = who.startswith("z")
    if skirt is not None:
        tails = skirt
    hips = V(*hips)
    T = turn(-lean[1], -lean[0], -lean[2])
    chest = hips + T @ V(0, 1.3, 0)
    neck = hips + T @ V(0, 2.0, 0.02)
    H = turn(-look[1], -look[0], -look[2])
    skull = neck + (T @ V(0, 0.16, -0.03)) + H @ V(0, 0.27, -0.06)
    w = wide
    f.ball(hips + T @ V(0, 0.05, 0), (0.5 * w, 0.4, 0.36 * w), legs if tails < 0.2 else top, 0.2, cr, T)
    f.cone(hips + T @ V(0, 0.2, 0), chest + T @ V(0, -0.15, 0), 0.4 * w, 0.46 * w, top, 0.22, cr)
    f.ball(chest, (0.62 * w, 0.62, 0.42 * w), top, 0.22, cr, T)
    f.cone(hips + T @ V(-0.47 * w, 1.68, 0.02), hips + T @ V(0.47 * w, 1.68, 0.02), 0.2 * w, 0.2 * w, top, 0.2, cr * 0.6)
    f.cone(neck + T @ V(0, -0.2, 0.03), skull + H @ V(0, -0.12, 0.05), 0.2 * w, 0.17 * w, SKIN, 0.08)
    # A belt, a collar, a strap or two.
    if who != "zhair":
        for i in range(10):
            a, b = i * math.pi / 5, (i + 1) * math.pi / 5
            e = lambda t: hips + T @ V(0.5 * w * math.sin(t), 0.33, -0.41 * w * math.cos(t))
            f.cone(e(a), e(b), 0.055, 0.055, LEATHER, 0.01)
        f.slab(hips + T @ V(0, 0.33, -0.455 * w), (0.09, 0.07, 0.02), BONE, 0.004, 0.01, T)
    if who in ("zcap", "einar", "gerrit", "z"):
        for s in (-1, 1):
            f.cone(neck + T @ V(0.04 * s, -0.06, 0.2), neck + T @ V(0.26 * s, -0.12, -0.12), 0.09, 0.07, top, 0.06, cr * 0.4)
            f.cone(neck + T @ V(0.26 * s, -0.12, -0.12), chest + T @ V(0.1 * s, 0.1, -0.44 * w), 0.07, 0.04, top, 0.05, cr * 0.4)
    if who == "maude":
        for i in range(8):
            a, b = i * math.pi / 4, (i + 1) * math.pi / 4
            e = lambda t: neck + T @ V(0.29 * math.sin(t), -0.1 - 0.05 * math.cos(t), 0.03 - 0.25 * math.cos(t))
            f.cone(e(a), e(b), 0.11, 0.11, LIGHT, 0.05, 0.03)
    if who == "horst":
        for s in (-1, 1):
            a = [hips + T @ V(0.3 * s, 0.36, -0.5), chest + T @ V(0.3 * s, 0.1, -0.56), chest + T @ V(0.3 * s, 0.6, -0.2), chest + T @ V(0.26 * s, 0.5, 0.36), hips + T @ V(0.15 * s, 0.4, 0.5)]
            for b, c in zip(a, a[1:]):
                f.cone(b, c, 0.055, 0.055, LEATHER, 0.02)
    if who in ("zhelmet", "z"):
        a = [chest + T @ V(0.38, 0.52, -0.22), chest + T @ V(0.05, 0.0, -0.46), hips + T @ V(-0.34, 0.4, -0.38)]
        b = [chest + T @ V(0.38, 0.52, 0.25), chest + T @ V(0.0, 0.0, 0.46), hips + T @ V(-0.34, 0.4, 0.38)]
        for q in (a, b):
            for c, d in zip(q, q[1:]):
                f.cone(c, d, 0.06, 0.06, LEATHER, 0.02)
    # Legs.
    for s, foot, toe, kn in ((1, feet[0], toes[0], knees[0]), (-1, feet[1], toes[1], knees[1])):
        hip = hips + T @ V(0.27 * s * w, -0.12, 0)
        ankle = V(*foot) + V(0, 0.28, 0)
        knee, ankle = bend(hip, ankle, 1.42, 1.42, V(*kn))
        f.cone(hip, knee, 0.3 * w, 0.215 * w, legs, 0.16, cr)
        shin = knee + (ankle - knee) * 0.52
        f.cone(knee, shin, 0.215 * w, 0.19 * w, legs, 0.08, cr)
        f.cone(shin, ankle, 0.19 * w, 0.145 * w, LEATHER, 0.03, 0.02)
        F = turn(-toe)
        pitch = min(max((V(*foot))[1] * 0.0, 0), 1)
        f.cone(ankle + V(0, -0.1, 0) + F @ V(0, 0, 0.1), ankle + V(0, -0.14 - pitch, 0) + F @ V(0, 0, -0.42), 0.15, 0.115, LEATHER, 0.08)
        f.slab(ankle + V(0, -0.235, 0) + F @ V(0, 0, -0.17), (0.12, 0.045, 0.4), LEATHER, 0.03, 0.03, F)
        # The coat's skirts, hanging over the thigh; torn at the hem on the dead.
        if tails > 0:
            drop = 0.55 + 1.35 * tails
            thigh = unit(knee - hip)
            down = unit(thigh * 0.65 + V(0, -0.5, 0))
            wst = hips + T @ V(0.13 * s * w, 0.22, 0)
            f.tail(wst, wst + down * drop + V(0.05 * s, 0, 0.04), 0.37 * w, 0.4 * w + 0.16 * tails, top, 0.07, (0.14 + 0.3 * tails) if dead else 0.03)
    # Arms.
    R_at, L_at = V(*hands[0]), None if hands[1] in (None, "both") else V(*hands[1])
    d = unit(V(*aim))
    if weapon:
        fore, muzzle = gun(f, R_at, d, weapon, aimup)
        L_at = fore if L_at is None else L_at
        f.muzzle = f.at + f.s * (f.R @ muzzle)
    for s, at, pole in ((1, R_at, elbows[0]), (-1, L_at, elbows[1])):
        sh = hips + T @ V(0.58 * s * w, 1.62, 0.02)
        el, at = bend(sh, at, 1.08, 1.02, T @ V(*pole))
        bare = dead and rng.random() < 0.45 or who == "horst"
        f.ball(sh, 0.235 * w, top, 0.14, cr * 0.7)
        f.cone(sh, el, 0.225 * w, 0.17 * w, top, 0.12, cr)
        if bare:
            f.cone(el, at, 0.15 * w, 0.095 * w, SKIN, 0.05, 0.02 if dead else 0)
            for i in range(4):
                a = i * 1.6
                q = el + unit(at - el) * 0.12
                f.cone(q, q + V(0.12 * math.cos(a), -0.2, 0.12 * math.sin(a)), 0.09, 0.015, top, 0.05)
        else:
            f.cone(el, at, 0.175 * w, 0.14 * w, top, 0.05, cr)
        out = unit(at - el)
        if weapon and (s == 1 or L_at is fore):
            hand(f, at - d * 0.12, d if s == -1 else unit(d + V(0, -0.35, 0)), V(0, 1, 0) if s == 1 else V(0, -1, 0), curl=1.0, thumb=-s, size=1.05 * min(w, 1.2),
                 mat=LEATHER if who in ("maude",) else SKIN)
        else:
            pu = V(*(palms[0 if s == 1 else 1])) if palms else V(0, 1, 0.2)
            hand(f, at, out if not palms or len(palms) < 3 else V(*palms[2]), pu, spread=spread, curl=curl, thumb=-s, size=1.2 if dead else 1.0, claw=dead)
    head(f, skull, H, who, gape)
    return f


def shamble(fid, at, yaw, who="z", size=1.0, step=0.5, reach=0.8, seed=1, tilt=0.0, lean=16, sway=0, look=None, gape=0.7):
    """A zombie on its way: `reach` 0 (arms hanging) to 1 (both out), `step`
    how far through a stride."""
    rng = random.Random(seed)
    j = lambda a: rng.uniform(-a, a)
    f = Fig(fid, at, yaw, size, tilt)
    r, l = min(max(reach + j(0.25), 0), 1.1), min(max(reach - 0.15 + j(0.3), 0), 1.1)
    h = lambda k, s: (s * (0.95 - 0.35 * k + j(0.12)), 2.55 + 1.75 * k + j(0.25), -0.15 - 1.75 * k + j(0.15))
    st = step
    return person(f, who, hips=(j(0.05), 2.86, 0.0), lean=(lean + j(5), j(12), sway + j(6)), look=look or (6 + j(10), j(18), 10 + j(18)),
                  hands=(h(r, 1), h(l, -1)), feet=((0.34 + j(0.08), 0.0, -0.75 * st), (-0.36 + j(0.08), 0.06, 0.7 * st)),
                  toes=(14 + j(10), -22 + j(10)), knees=((0.3, 0, -1), (-0.15, 0, -1)), gape=gape, spread=1.0, curl=0.28 + j(0.12), seed=seed)
