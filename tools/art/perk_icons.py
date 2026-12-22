#!/usr/bin/env python3
"""The Zombies pack's perk icons: each perk's sign in front of a cluster of
orange ice, the lobby backdrop's (tools/art/zombies_backdrop.py) -- the
same palette, faceted shards, flung fragments, embers and frost. Writes one
SVG per perk; tools/art/render.js renders them.

    python3 tools/art/perk_icons.py <out dir> [seed]

writes <out dir>/<perk>.svg for ironhide, quickhands, rapidround,
fleetfoot, thirdhand and secondwind. 512 x 512, cut to a gem: a pointy-top
hexagon with a bevelled edge of lit ice, see-through outside it (render
with --transparent). Each sign is pale, edged
dark, lit from above and glowing in its perk's colour (the HUD's), so it
reads at the HUD's 34 pixels; the ice behind is kept low and dim in the
middle for the same reason.
"""
import math
import os
import random
import sys

S = 512
OUT = sys.argv[1] if len(sys.argv) > 1 else "."
SEED = int(sys.argv[2]) if len(sys.argv) > 2 else 3

# The perks' colours, as the HUD has them (Systems/Zombies/Client PERK_COLOURS).
PERKS = {
    "ironhide": (200, 40, 40),
    "quickhands": (60, 200, 90),
    "rapidround": (240, 170, 40),
    "fleetfoot": (70, 170, 255),
    "thirdhand": (150, 90, 220),
    "secondwind": (240, 240, 240),
}

# The lobby's ice.
ICE_DARK = (70, 18, 4)
ICE_MID = (235, 96, 18)
ICE_HOT = (255, 150, 40)
ICE_PALE = (255, 226, 170)


def hexc(r, g, b):
    return "#%02x%02x%02x" % (max(0, min(255, int(r))), max(0, min(255, int(g))), max(0, min(255, int(b))))


def mix(a, b, t):
    return tuple(a[i] + (b[i] - a[i]) * t for i in range(3))


def ice(t):
    if t < 0.45:
        return mix(ICE_DARK, ICE_MID, t / 0.45)
    if t < 0.8:
        return mix(ICE_MID, ICE_HOT, (t - 0.45) / 0.35)
    return mix(ICE_HOT, ICE_PALE, (t - 0.8) / 0.2)


# ---------------------------------------------------------------- the signs
# Each in a 100 x 100 box, drawn about its middle. `body` is the shape the
# light falls on (filled, edged, glowing); `marks` are the dark lines and
# cut-outs on it; `extra` sits beside it in the perk's colour.

def bullet(x, y, w, h):
    """A round, point up, its foot at y + h / 2."""
    top, foot = y - h / 2, y + h / 2
    shoulder = top + h * 0.38
    return (f"M{x - w / 2:.1f},{foot:.1f} L{x - w / 2:.1f},{shoulder:.1f} "
            f"Q{x - w / 2:.1f},{top + h * 0.1:.1f} {x:.1f},{top:.1f} "
            f"Q{x + w / 2:.1f},{top + h * 0.1:.1f} {x + w / 2:.1f},{shoulder:.1f} "
            f"L{x + w / 2:.1f},{foot:.1f} Z")


SIGNS = {
    # Iron Hide: a shield, banded and riveted.
    "ironhide": {
        "body": ["M50,6 L88,18 L86,50 Q83,76 50,95 Q17,76 14,50 L12,18 Z"],
        "marks": [
            '<path d="M50,16 L79,25 L77,50 Q75,70 50,85 Q25,70 23,50 L21,25 Z" fill="none" stroke-width="3" opacity="0.55"/>',
            '<path d="M50,24 V80 M28,46 H72" fill="none" stroke-width="6" stroke-linecap="round" opacity="0.6"/>',
            '<circle cx="30" cy="31" r="3.4"/><circle cx="70" cy="31" r="3.4"/>',
            '<circle cx="34" cy="64" r="3"/><circle cx="66" cy="64" r="3"/>',
        ],
    },
    # Quickhands: a curved magazine flying in, a round at its lips, speed
    # lines behind it.
    "quickhands": {
        "body": [
            '<g transform="rotate(-8 58 52)">'
            'M42,22 L68,22 Q71,52 86,84 L60,94 Q48,60 42,22 Z</g>',
            '<g transform="rotate(-8 58 52)">' + bullet(55, 13, 13, 20) + '</g>',
        ],
        "marks": [
            '<g transform="rotate(-8 58 52)"><path d="M45,38 L68,38 M48,54 L72,52 M53,70 L78,66" fill="none" stroke-width="3.5" opacity="0.55"/></g>',
        ],
        "extra": [
            '<path d="M6,40 H30 M10,54 H32 M4,68 H28" fill="none" stroke-width="6" stroke-linecap="round"/>',
        ],
    },
    # Rapid Round: two rounds fired up and away, streaks behind.
    "rapidround": {
        "body": [
            '<g transform="rotate(28 50 50)">' + bullet(36, 52, 18, 62) + '</g>',
            '<g transform="rotate(28 50 50)">' + bullet(64, 44, 18, 62) + '</g>',
        ],
        "marks": [
            '<g transform="rotate(28 50 50)"><path d="M27,66 H45 M55,58 H73" fill="none" stroke-width="3.5" opacity="0.6"/></g>',
        ],
        "extra": [
            '<g transform="rotate(28 50 50)"><path d="M36,88 V98 M64,80 V96 M50,86 V94" fill="none" stroke-width="5" stroke-linecap="round"/></g>',
        ],
    },
    # Fleet Foot: a winged boot.
    "fleetfoot": {
        "body": [
            "M36,18 L58,18 L58,56 L80,64 Q92,69 90,80 L90,84 L30,84 L30,62 Q34,40 36,18 Z",
            "M36,30 Q18,22 6,10 Q20,14 36,20 Z",
            "M36,40 Q14,36 2,26 Q18,28 36,32 Z",
            "M34,50 Q16,50 6,42 Q20,44 35,44 Z",
        ],
        "marks": [
            '<path d="M30,74 H90" fill="none" stroke-width="4" opacity="0.6"/>',
            '<path d="M40,30 H55 M40,40 H56" fill="none" stroke-width="3" opacity="0.5"/>',
        ],
    },
    # Third Hand: an open hand, and a 3.
    "thirdhand": {
        "body": [
            "M28,52 L28,22 Q28,16 33,16 Q38,16 38,22 L38,46 "
            "L38,12 Q38,6 43,6 Q48,6 48,12 L48,46 "
            "L48,10 Q48,4 53,4 Q58,4 58,10 L58,46 "
            "L58,16 Q58,10 63,10 Q68,10 68,16 L68,58 "
            "L74,46 Q78,40 83,43 Q87,46 84,52 L72,78 Q66,90 52,90 L42,90 Q28,90 28,74 Z",
        ],
        "marks": [
            '<path d="M38,46 V30 M48,46 V26 M58,46 V30" fill="none" stroke-width="2.5" opacity="0.45"/>',
        ],
        "extra": [
            '<circle cx="76" cy="76" r="17"/>',
        ],
        "badge": "3",
    },
    # Second Wind: a heart, an arrow up through it.
    "secondwind": {
        "body": ["M50,90 C20,68 8,52 8,34 C8,20 19,10 32,10 C41,10 47,15 50,22 "
                 "C53,15 59,10 68,10 C81,10 92,20 92,34 C92,52 80,68 50,90 Z"],
        "marks": [
            '<path d="M50,26 L68,48 H57 V72 H43 V48 H32 Z" stroke="none" opacity="0.85"/>',
        ],
    },
}


# The cut: a pointy-top hexagon filling the square, and the same a bevel in.
def hexagon(r, cx=S / 2, cy=S / 2):
    return [(cx + r * math.cos(math.radians(a)), cy + r * math.sin(math.radians(a)))
            for a in (-90, -30, 30, 90, 150, 210)]


GEM = hexagon(S / 2 - 6)
BEVEL = hexagon(S / 2 - 30)


def polypts(poly):
    return " ".join(f"{x:.1f},{y:.1f}" for x, y in poly)


def svg_for(perk, seed):
    rng = random.Random(seed)
    colour = PERKS[perk]
    c_hex = hexc(*colour)
    pale_tint = hexc(*mix((255, 248, 232), colour, 0.18))
    deep_tint = hexc(*mix(colour, (40, 20, 10), 0.35))
    out = []
    w = out.append

    w(f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 {S} {S}" width="{S}" height="{S}">')
    w('<defs>')
    w(f'''
<radialGradient id="space" cx="50%" cy="34%" r="80%">
  <stop offset="0" stop-color="#22122f"/>
  <stop offset="0.5" stop-color="#0c0717"/>
  <stop offset="1" stop-color="#030105"/>
</radialGradient>
<filter id="nebula" x="0" y="0" width="100%" height="100%">
  <feTurbulence type="fractalNoise" baseFrequency="0.006" numOctaves="4" seed="{seed}"/>
  <feColorMatrix type="matrix" values="
     0.9 0.2 0 0 -0.25
     0.1 0.15 0.2 0 -0.2
     0.5 0.1 0.6 0 -0.2
     0 0 0 0 0.5"/>
</filter>
<radialGradient id="ember" cx="50%" cy="100%" r="75%">
  <stop offset="0" stop-color="#ff6a00" stop-opacity="0.65"/>
  <stop offset="0.5" stop-color="#c02800" stop-opacity="0.2"/>
  <stop offset="1" stop-color="#000" stop-opacity="0"/>
</radialGradient>
<filter id="glow" x="-50%" y="-50%" width="200%" height="200%">
  <feGaussianBlur stdDeviation="4" result="b"/>
  <feMerge><feMergeNode in="b"/><feMergeNode in="SourceGraphic"/></feMerge>
</filter>
<filter id="bigglow" x="-50%" y="-50%" width="200%" height="200%">
  <feGaussianBlur stdDeviation="16"/>
</filter>
<filter id="signglow" x="-50%" y="-50%" width="200%" height="200%">
  <feGaussianBlur stdDeviation="9"/>
</filter>
<filter id="frost" x="0" y="0" width="100%" height="100%">
  <feTurbulence type="fractalNoise" baseFrequency="0.9" numOctaves="2" seed="{seed + 2}"/>
  <feColorMatrix type="matrix" values="
     0 0 0 0 1
     0 0 0 0 0.85
     0 0 0 0 0.6
     0.9 0 0 0 -0.55"/>
</filter>
<radialGradient id="hush" cx="50%" cy="48%" r="42%">
  <stop offset="0" stop-color="#05020a" stop-opacity="0.82"/>
  <stop offset="0.7" stop-color="#05020a" stop-opacity="0.45"/>
  <stop offset="1" stop-color="#05020a" stop-opacity="0"/>
</radialGradient>
<radialGradient id="halo" cx="50%" cy="50%" r="50%">
  <stop offset="0.35" stop-color="{c_hex}" stop-opacity="0.55"/>
  <stop offset="1" stop-color="{c_hex}" stop-opacity="0"/>
</radialGradient>
<linearGradient id="face" x1="0" y1="0" x2="0" y2="1">
  <stop offset="0" stop-color="#ffffff"/>
  <stop offset="0.45" stop-color="{pale_tint}"/>
  <stop offset="1" stop-color="{hexc(*mix((255, 248, 232), colour, 0.55))}"/>
</linearGradient>
<linearGradient id="sheen" x1="0" y1="0" x2="1" y2="1">
  <stop offset="0" stop-color="#ffffff" stop-opacity="0.75"/>
  <stop offset="0.4" stop-color="#ffffff" stop-opacity="0"/>
</linearGradient>
<clipPath id="gem"><polygon points="{polypts(GEM)}"/></clipPath>
<linearGradient id="bevelLight" x1="0" y1="0" x2="1" y2="1">
  <stop offset="0" stop-color="#fff1d6" stop-opacity="0.55"/>
  <stop offset="0.5" stop-color="#ff9a40" stop-opacity="0.12"/>
  <stop offset="1" stop-color="#3a0e02" stop-opacity="0.6"/>
</linearGradient>
<radialGradient id="vignette" cx="50%" cy="50%" r="72%">
  <stop offset="0.6" stop-color="#000" stop-opacity="0"/>
  <stop offset="1" stop-color="#000" stop-opacity="0.85"/>
</radialGradient>
''')
    w('</defs>')

    # Space and the glow the ice stands in.
    # Everything inside the gem.
    w('<g clip-path="url(#gem)">')
    w(f'<rect width="{S}" height="{S}" fill="url(#space)"/>')
    w(f'<rect width="{S}" height="{S}" filter="url(#nebula)" opacity="0.5"/>')
    w(f'<ellipse cx="{S / 2}" cy="{S + 30}" rx="{S * 0.75}" ry="{S * 0.42}" fill="url(#ember)"/>')

    # ---- the ice
    def shard(bx, by, length, width, ang, light=0.6, glow=True):
        ca, sa = math.cos(ang), math.sin(ang)
        px, py = -sa, ca
        tip = (bx + ca * length, by + sa * length)
        n = rng.randint(3, 4)
        left, right = [], []
        for i in range(n + 1):
            t = i / n
            wd = width * (1 - t) ** 0.85 * rng.uniform(0.8, 1.12)
            cx, cy = bx + ca * length * t, by + sa * length * t
            jl, jr = rng.uniform(-0.18, 0.18) * width, rng.uniform(-0.18, 0.18) * width
            left.append((cx + px * (wd / 2 + jl), cy + py * (wd / 2 + jl)))
            right.append((cx - px * (wd / 2 + jr), cy - py * (wd / 2 + jr)))
        left[-1] = right[-1] = tip
        ridge = []
        for i in range(n + 1):
            t = i / n
            off = rng.uniform(-0.16, 0.16) * width * (1 - t)
            ridge.append((bx + ca * length * t + px * off, by + sa * length * t + py * off))
        ridge[-1] = tip
        if glow:
            outline = left + right[::-1]
            d = " ".join(f"{x:.1f},{y:.1f}" for x, y in outline)
            w(f'<polygon points="{d}" fill="#ff7a1a" filter="url(#bigglow)" opacity="0.5"/>')
        for i in range(n):
            for edge, base in ((left, 0.25), (right, 0.7)):
                a, b, c, d = ridge[i], edge[i], edge[i + 1], ridge[i + 1]
                for tri in ((a, b, c), (a, c, d)):
                    t = max(0.0, min(1.0, base + light * 0.25 + rng.uniform(-0.22, 0.28)))
                    pts = " ".join(f"{x:.1f},{y:.1f}" for x, y in tri)
                    w(f'<polygon points="{pts}" fill="{hexc(*ice(t))}" stroke="{hexc(*ice(min(1, t + 0.25)))}" '
                      f'stroke-width="0.6" stroke-opacity="0.6"/>')
        w(f'<polyline points="{" ".join(f"{x:.1f},{y:.1f}" for x, y in right)}" fill="none" '
          f'stroke="#ffe2aa" stroke-width="1.6" opacity="0.85"/>')
        w(f'<polyline points="{" ".join(f"{x:.1f},{y:.1f}" for x, y in ridge)}" fill="none" '
          f'stroke="#fff1d6" stroke-width="1.1" opacity="0.7"/>')
        for _ in range(rng.randint(1, 2)):
            t0 = rng.uniform(0.05, 0.55)
            x0 = bx + ca * length * t0 + px * rng.uniform(-0.25, 0.25) * width
            y0 = by + sa * length * t0 + py * rng.uniform(-0.25, 0.25) * width
            pts = [(x0, y0)]
            a2 = ang + rng.uniform(-1.2, 1.2)
            for _ in range(rng.randint(2, 3)):
                step = rng.uniform(6, 16)
                a2 += rng.uniform(-0.7, 0.7)
                pts.append((pts[-1][0] + math.cos(a2) * step, pts[-1][1] + math.sin(a2) * step))
            w(f'<polyline points="{" ".join(f"{x:.1f},{y:.1f}" for x, y in pts)}" fill="none" '
              f'stroke="#fff6e6" stroke-width="0.9" opacity="0.5"/>')

    up = -math.pi / 2
    # Back: tall ones fanning out behind the sign, dim.
    for i in range(7):
        f = (i / 6) * 2 - 1
        shard(S / 2 + f * S * 0.36 + rng.uniform(-14, 14), S + 20, rng.uniform(300, 430), rng.uniform(52, 86),
              up + f * 0.55 + rng.uniform(-0.12, 0.12), light=0.2)
    # Front: lower and brighter, at the corners, leaving the middle to the sign.
    for side in (-1, 1):
        for _ in range(3):
            bx = S / 2 + side * rng.uniform(S * 0.22, S * 0.55)
            shard(bx, S + 30, rng.uniform(150, 270), rng.uniform(58, 96),
                  up + side * rng.uniform(0.15, 0.6), light=0.75)
    # A couple jutting in from the top corners.
    for side in (-1, 1):
        shard(S / 2 + side * (S / 2 + 20), rng.uniform(-10, 60), rng.uniform(120, 200), rng.uniform(40, 64),
              (math.pi if side > 0 else 0) + side * rng.uniform(-0.6, -0.25), light=0.5)
    w(f'<rect x="0" y="{S * 0.45:.0f}" width="{S}" height="{S * 0.55:.0f}" filter="url(#frost)" opacity="0.22"/>')

    # Fragments in the air, streaks behind them.
    w('<g filter="url(#glow)">')
    for _ in range(46):
        x, y = rng.uniform(10, S - 10), rng.uniform(10, S * 0.8)
        if (x - S / 2) ** 2 + (y - S * 0.48) ** 2 < (S * 0.3) ** 2 and rng.random() < 0.85:
            continue
        size = rng.choice([2.5, 3, 4, 5, 6, 8, 11])
        ang = rng.uniform(-math.pi * 0.95, -math.pi * 0.05)
        k = rng.randint(3, 5)
        pts = []
        for i in range(k):
            a = ang + i * (2 * math.pi / k) + rng.uniform(-0.4, 0.4)
            r = size * rng.uniform(0.45, 1.0)
            pts.append((x + math.cos(a) * r, y + math.sin(a) * r))
        sl = size * rng.uniform(2, 5)
        w(f'<line x1="{x:.1f}" y1="{y:.1f}" x2="{x - math.cos(ang) * sl:.1f}" y2="{y - math.sin(ang) * sl:.1f}" '
          f'stroke="#ff9a40" stroke-width="{max(0.5, size * 0.1):.1f}" opacity="0.18" stroke-linecap="round"/>')
        w(f'<polygon points="{" ".join(f"{a:.1f},{b:.1f}" for a, b in pts)}" fill="{hexc(*ice(rng.uniform(0.3, 1)))}" '
          f'stroke="#ffe7c0" stroke-width="0.7" opacity="0.95"/>')
    w('</g>')
    for _ in range(40):
        w(f'<circle cx="{rng.uniform(0, S):.1f}" cy="{rng.uniform(S * 0.3, S):.1f}" r="{rng.uniform(0.8, 2.2):.1f}" '
          f'fill="#ffb060" opacity="{rng.uniform(0.3, 0.9):.2f}"/>')

    # ---- the sign
    sign = SIGNS[perk]
    scale = S * 0.62 / 100
    ox, oy = S / 2 - 50 * scale, S * 0.49 - 50 * scale
    w(f'<rect width="{S}" height="{S}" fill="url(#hush)"/>')
    w(f'<circle cx="{S / 2}" cy="{S * 0.49}" r="{S * 0.36}" fill="url(#halo)"/>')

    def paths(list_):
        parts = []
        for d in list_:
            if d.startswith("<g"):
                # "<g transform=...>PATH</g>"
                head, rest = d.split(">", 1)
                body = rest[:-4]
                parts.append((head + ">", body, "</g>"))
            else:
                parts.append(("", d, ""))
        return parts

    body = paths(sign["body"])
    w(f'<g transform="translate({ox:.1f},{oy:.1f}) scale({scale:.4f})">')
    # Its glow in the perk's colour, then a dark edge, then the lit face.
    w(f'<g filter="url(#signglow)" opacity="0.95">')
    for head, d, tail in body:
        w(f'{head}<path d="{d}" fill="{c_hex}" stroke="{c_hex}" stroke-width="9" stroke-linejoin="round"/>{tail}')
    for e in sign.get("extra", []):
        w(f'<g fill="{c_hex}" stroke="{c_hex}" stroke-width="5">{e}</g>')
    w('</g>')
    for head, d, tail in body:
        w(f'{head}<path d="{d}" fill="#140804" stroke="#140804" stroke-width="7" stroke-linejoin="round"/>{tail}')
    for e in sign.get("extra", []):
        w(f'<g fill="#140804" stroke="#140804" stroke-width="9" stroke-linecap="round" stroke-linejoin="round">{e}</g>')
    for e in sign.get("extra", []):
        w(f'<g fill="{c_hex}" stroke="{hexc(*mix(colour, (255, 255, 255), 0.35))}" stroke-width="4.5" '
          f'stroke-linecap="round" stroke-linejoin="round">{e}</g>')
    for head, d, tail in body:
        w(f'{head}<path d="{d}" fill="url(#face)" stroke="{hexc(*mix(colour, (255, 255, 255), 0.5))}" '
          f'stroke-width="1.6" stroke-linejoin="round"/>{tail}')
    # Its marks, cut in dark in its own colour.
    w(f'<g fill="{deep_tint}" stroke="{deep_tint}">')
    for m in sign.get("marks", []):
        w(m)
    w('</g>')
    # The light across its upper left.
    for head, d, tail in body:
        w(f'{head}<path d="{d}" fill="url(#sheen)" opacity="0.55"/>{tail}')
    if sign.get("badge"):
        w(f'<text x="76" y="84" text-anchor="middle" font-family="Arial Black, Arial, sans-serif" '
          f'font-weight="900" font-size="25" fill="#ffffff" stroke="#140804" stroke-width="2.2" '
          f'paint-order="stroke">{sign["badge"]}</text>')
    w('</g>')

    # The finish: a vignette, then the gem's bevel -- six facets of lit ice
    # round the edge, light from the upper left, a dark edge outside them.
    w(f'<rect width="{S}" height="{S}" fill="url(#vignette)"/>')
    for i in range(6):
        a, b = GEM[i], GEM[(i + 1) % 6]
        c, d = BEVEL[(i + 1) % 6], BEVEL[i]
        # The facets facing up and left catch the light; the rest are in shade.
        lit = (0.55, 0.35, 0.1, 0.05, 0.25, 0.6)[i]
        tone = ice(0.35 + lit * 0.65)
        w(f'<polygon points="{polypts((a, b, c, d))}" fill="{hexc(*tone)}" opacity="0.88"/>')
    w(f'<polygon points="{polypts(GEM)}" fill="url(#bevelLight)" opacity="0.35" '
      f'style="mix-blend-mode:screen"/>')
    for i in range(6):
        w(f'<line x1="{GEM[i][0]:.1f}" y1="{GEM[i][1]:.1f}" x2="{BEVEL[i][0]:.1f}" y2="{BEVEL[i][1]:.1f}" '
          f'stroke="#fff1d6" stroke-width="1.4" opacity="0.6"/>')
    w(f'<polygon points="{polypts(BEVEL)}" fill="none" stroke="#ffe2aa" stroke-width="2" opacity="0.8"/>')
    w('</g>')
    w(f'<polygon points="{polypts(GEM)}" fill="none" stroke="#2a0a02" stroke-width="5" stroke-linejoin="round"/>')
    w(f'<polygon points="{polypts(hexagon(S / 2 - 9))}" fill="none" stroke="#ffb060" stroke-width="1.5" '
      f'stroke-linejoin="round" opacity="0.7"/>')
    w('</svg>')
    return "\n".join(out)


os.makedirs(OUT, exist_ok=True)
for i, perk in enumerate(PERKS):
    with open(os.path.join(OUT, perk + ".svg"), "w") as f:
        f.write(svg_for(perk, SEED * 100 + i))
    print(os.path.join(OUT, perk + ".svg"))
