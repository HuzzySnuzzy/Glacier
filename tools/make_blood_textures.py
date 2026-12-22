"""Draws the blood textures Player/Gore uses into assets/blood/: grey on
transparency, so the game tints each one the blood's colour (Decal.Color3;
a kind of NPC can bleed green). Splashes spray toward +X -- the way the
shot was going.

    python3 tools/make_blood_textures.py

Upload the PNGs (Studio: View > Asset Manager > Bulk Import) and paste each
id into src/ReplicatedStorage/GlacierModules/BloodImages.luau. Pure Python, no Pillow.
"""
import math
import os
import random

from make_flare_textures import smoothstep, write_png, byte

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "assets", "blood")


def save(name, size, field):
    """field(x, y) -> (shade 0..1, alpha 0..1); x, y in -1..1."""
    rows = []
    for j in range(size):
        y = (j + 0.5) / size * 2 - 1
        row = bytearray()
        for i in range(size):
            x = (i + 0.5) / size * 2 - 1
            shade, a = field(x, y)
            v = byte(shade)
            row += bytes((v, v, v, byte(a)))
        rows.append(bytes(row))
    write_png(os.path.join(OUT, name + ".png"), size, size, rows)
    print("wrote", name + ".png")


def wobble(seed, lobes):
    rng = random.Random(seed)
    terms = [(rng.uniform(0.04, 0.12) / (k ** 0.6), k, rng.uniform(0, math.tau)) for k in range(2, lobes)]
    def radius(theta):
        return 1 + sum(a * math.sin(k * theta + p) for a, k, p in terms)
    return radius


def splash(seed):
    """A main splash with droplets and streaks flung toward +X."""
    rng = random.Random(seed)
    main_r = rng.uniform(0.3, 0.38)
    main_x = rng.uniform(-0.25, -0.12)
    edge = wobble(seed, 9)
    drops = []
    for _ in range(rng.randint(14, 22)):
        ang = rng.gauss(0, 0.55)
        dist = rng.uniform(main_r * 0.9, 0.92)
        r = rng.uniform(0.015, 0.06) * (1.2 - dist * 0.6)
        drops.append((main_x + math.cos(ang) * dist, math.sin(ang) * dist * 0.9, r))
    streaks = []
    for _ in range(rng.randint(4, 7)):
        ang = rng.gauss(0, 0.35)
        start = rng.uniform(main_r * 0.7, main_r * 1.1)
        length = rng.uniform(0.2, 0.45)
        width = rng.uniform(0.012, 0.03)
        streaks.append((ang, start, length, width))

    def field(x, y):
        dx, dy = x - main_x, y
        r = math.hypot(dx, dy)
        theta = math.atan2(dy, dx)
        body = 1 - smoothstep(0.92, 1.0, r / (main_r * edge(theta)))
        a = body
        for px, py, pr in drops:
            d = math.hypot(x - px, y - py) / pr
            if d < 1.2:
                a = max(a, 1 - smoothstep(0.85, 1.0, d))
        for ang, start, length, width in streaks:
            ux, uy = math.cos(ang), math.sin(ang)
            along = dx * ux + dy * uy - start
            across = abs(-dx * uy + dy * ux)
            if 0 <= along <= length:
                w = width * (1 - along / length * 0.7)
                a = max(a, 1 - smoothstep(0.8, 1.0, across / w))
            elif along > length:   # a drop at the end of the streak
                d = math.hypot(along - length, across) / (width * 1.3)
                if d < 1.2:
                    a = max(a, 1 - smoothstep(0.8, 1.0, d))
        # Thicker in the middle of the splash: darker there.
        shade = 0.75 + 0.25 * smoothstep(0.0, 1.0, min(r / main_r, 1))
        return shade, a * (1 - smoothstep(0.95, 1.0, max(abs(x), abs(y))))
    return field


def pool(x, y):
    """A pool: one irregular round shape, darker and glossier-looking inside."""
    r = math.hypot(x, y)
    theta = math.atan2(y, x)
    edge = POOL_EDGE(theta) * 0.78
    a = 1 - smoothstep(0.94, 1.0, r / edge)
    shade = 0.62 + 0.38 * smoothstep(0.3, 1.0, r / edge)   # a dark middle, its rim lighter
    return shade, a * 0.97


POOL_EDGE = wobble(7, 7)

if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    save("splash1", 256, splash(11))
    save("splash2", 256, splash(23))
    save("splash3", 256, splash(37))
    save("pool", 256, pool)
