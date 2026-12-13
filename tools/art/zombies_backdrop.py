#!/usr/bin/env python3
"""The Zombies lobby's backdrop: orange ice, shattered, in front of a
corrupted Earth. Writes an SVG; tools/art/render.js renders it to PNG.

    python3 tools/art/zombies_backdrop.py [seed] > out.svg

Everything is drawn from shapes and SVG filters, so another seed gives
another arrangement. 1920x1080; the left third is kept quieter, because the
lobby's menu sits there.
"""
import math
import random
import sys

W, H = 1920, 1080
SEED = int(sys.argv[1]) if len(sys.argv) > 1 else 7
rng = random.Random(SEED)

out = []
def w(s):
    out.append(s)

def hexc(r, g, b):
    return "#%02x%02x%02x" % (max(0, min(255, int(r))), max(0, min(255, int(g))), max(0, min(255, int(b))))

def mix(a, b, t):
    return tuple(a[i] + (b[i] - a[i]) * t for i in range(3))

# The ice: deep amber in the shadow, hot orange, pale gold where lit.
ICE_DARK = (70, 18, 4)
ICE_MID = (235, 96, 18)
ICE_HOT = (255, 150, 40)
ICE_PALE = (255, 226, 170)

def ice(t):
    """0: shadow .. 1: lit."""
    if t < 0.45:
        return mix(ICE_DARK, ICE_MID, t / 0.45)
    if t < 0.8:
        return mix(ICE_MID, ICE_HOT, (t - 0.45) / 0.35)
    return mix(ICE_HOT, ICE_PALE, (t - 0.8) / 0.2)

EX, EY, ER = 1230, 480, 345   # the Earth

w(f'<svg xmlns="http://www.w3.org/2000/svg" xmlns:xlink="http://www.w3.org/1999/xlink" '
  f'viewBox="0 0 {W} {H}" width="{W}" height="{H}">')

# ------------------------------------------------------------------ defs
w('<defs>')
w('''
<radialGradient id="space" cx="68%" cy="42%" r="85%">
  <stop offset="0" stop-color="#1b0f2e"/>
  <stop offset="0.45" stop-color="#0b0716"/>
  <stop offset="1" stop-color="#020104"/>
</radialGradient>
<filter id="nebula" x="0" y="0" width="100%" height="100%">
  <feTurbulence type="fractalNoise" baseFrequency="0.0016 0.0022" numOctaves="5" seed="11"/>
  <feColorMatrix type="matrix" values="
     0.9 0.2 0   0 -0.25
     0.1 0.15 0.2 0 -0.18
     0.4 0.1 0.9 0 -0.22
     0   0   0   0.9 -0.25"/>
  <feGaussianBlur stdDeviation="6"/>
</filter>
<radialGradient id="ocean" cx="40%" cy="38%" r="70%">
  <stop offset="0" stop-color="#2f6fb0"/>
  <stop offset="0.55" stop-color="#123a6b"/>
  <stop offset="1" stop-color="#050f24"/>
</radialGradient>
<filter id="land" x="0" y="0" width="100%" height="100%">
  <feTurbulence type="fractalNoise" baseFrequency="0.0052" numOctaves="6" seed="4" result="n"/>
  <feColorMatrix in="n" type="matrix" values="
     0 0 0 0 0.14
     0 0 0 0 0.33
     0 0 0 0 0.12
     14 0 0 0 -7.1" result="green"/>
  <feTurbulence type="fractalNoise" baseFrequency="0.011" numOctaves="4" seed="9" result="n2"/>
  <feColorMatrix in="n2" type="matrix" values="
     0 0 0 0 0.46
     0 0 0 0 0.34
     0 0 0 0 0.18
     9 0 0 0 -4.7" result="desert"/>
  <feComposite in="desert" in2="green" operator="in" result="d2"/>
  <feMerge><feMergeNode in="green"/><feMergeNode in="d2"/></feMerge>
</filter>
<filter id="clouds" x="0" y="0" width="100%" height="100%">
  <feTurbulence type="fractalNoise" baseFrequency="0.007 0.019" numOctaves="5" seed="23"/>
  <feColorMatrix type="matrix" values="
     0 0 0 0 1
     0 0 0 0 1
     0 0 0 0 1
     4.2 0 0 0 -2.2"/>
</filter>
<radialGradient id="shine" cx="34%" cy="30%" r="34%">
  <stop offset="0" stop-color="#ffffff" stop-opacity="0.32"/>
  <stop offset="1" stop-color="#ffffff" stop-opacity="0"/>
</radialGradient>
<filter id="rot" x="0" y="0" width="100%" height="100%">
  <feTurbulence type="turbulence" baseFrequency="0.014" numOctaves="5" seed="31"/>
  <feColorMatrix type="matrix" values="
     0 0 0 0 0.42
     0 0 0 0 0.03
     0 0 0 0 0.22
     5.5 0 0 0 -1.25"/>
</filter>
<radialGradient id="rotMaskG" cx="80%" cy="72%" r="62%">
  <stop offset="0" stop-color="#fff" stop-opacity="1"/>
  <stop offset="0.55" stop-color="#fff" stop-opacity="0.55"/>
  <stop offset="1" stop-color="#fff" stop-opacity="0"/>
</radialGradient>
<mask id="rotMask" maskContentUnits="userSpaceOnUse">
  <circle cx="%EX%" cy="%EY%" r="%ER%" fill="url(#rotMaskG)"/>
</mask>
<radialGradient id="night" cx="22%" cy="28%" r="95%">
  <stop offset="0" stop-color="#000" stop-opacity="0"/>
  <stop offset="0.55" stop-color="#000" stop-opacity="0.15"/>
  <stop offset="0.85" stop-color="#000" stop-opacity="0.72"/>
  <stop offset="1" stop-color="#000" stop-opacity="0.92"/>
</radialGradient>
<radialGradient id="atmo" cx="50%" cy="50%" r="50%">
  <stop offset="0.86" stop-color="#7dff9a" stop-opacity="0"/>
  <stop offset="0.95" stop-color="#5ef0a0" stop-opacity="0.38"/>
  <stop offset="1" stop-color="#b6ff5a" stop-opacity="0"/>
</radialGradient>
<filter id="redOnly"><feColorMatrix type="matrix" values="1 0 0 0 0  0 0 0 0 0  0 0 0 0 0  0 0 0 1 0"/></filter>
<filter id="cyanOnly"><feColorMatrix type="matrix" values="0 0 0 0 0  0 1 0 0 0  0 0 1 0 0  0 0 0 1 0"/></filter>
<filter id="sick"><feColorMatrix type="matrix" values="
   0.3 0.9 0.1 0 0
   0.7 0.2 0.1 0 0.05
   0.9 0.1 0.4 0 0.05
   0 0 0 1 0"/></filter>
<filter id="glow" x="-50%" y="-50%" width="200%" height="200%">
  <feGaussianBlur stdDeviation="6" result="b"/>
  <feMerge><feMergeNode in="b"/><feMergeNode in="SourceGraphic"/></feMerge>
</filter>
<filter id="bigglow" x="-50%" y="-50%" width="200%" height="200%">
  <feGaussianBlur stdDeviation="22"/>
</filter>
<filter id="frost" x="0" y="0" width="100%" height="100%">
  <feTurbulence type="fractalNoise" baseFrequency="0.9" numOctaves="2" seed="5"/>
  <feColorMatrix type="matrix" values="
     0 0 0 0 1
     0 0 0 0 0.85
     0 0 0 0 0.6
     0.9 0 0 0 -0.55"/>
</filter>
<pattern id="scan" width="4" height="4" patternUnits="userSpaceOnUse">
  <rect width="4" height="2" fill="#000" opacity="0.35"/>
</pattern>
<radialGradient id="vignette" cx="58%" cy="48%" r="75%">
  <stop offset="0.55" stop-color="#000" stop-opacity="0"/>
  <stop offset="1" stop-color="#000" stop-opacity="0.85"/>
</radialGradient>
<radialGradient id="ember" cx="50%" cy="100%" r="70%">
  <stop offset="0" stop-color="#ff6a00" stop-opacity="0.55"/>
  <stop offset="0.5" stop-color="#c02800" stop-opacity="0.18"/>
  <stop offset="1" stop-color="#000" stop-opacity="0"/>
</radialGradient>
<clipPath id="globe"><circle cx="%EX%" cy="%EY%" r="%ER%"/></clipPath>
'''.replace("%EX%", str(EX)).replace("%EY%", str(EY)).replace("%ER%", str(ER)))
w('</defs>')

# ------------------------------------------------------------------ space
w(f'<rect width="{W}" height="{H}" fill="url(#space)"/>')
w(f'<rect width="{W}" height="{H}" filter="url(#nebula)" opacity="0.55"/>')
for _ in range(520):
    x, y = rng.uniform(0, W), rng.uniform(0, H)
    r = rng.choice([0.5, 0.6, 0.8, 1.0, 1.2, 1.6])
    o = rng.uniform(0.25, 0.95)
    col = rng.choice(["#ffffff", "#ffe9d0", "#cfe0ff", "#ffd2a0"])
    w(f'<circle cx="{x:.1f}" cy="{y:.1f}" r="{r}" fill="{col}" opacity="{o:.2f}"/>')

# ------------------------------------------------------------------ Earth
# Drawn once, then shown again in glitched slices and split colours.
w('<g id="earth" clip-path="url(#globe)">')
w(f'<circle cx="{EX}" cy="{EY}" r="{ER}" fill="url(#ocean)"/>')
w(f'<rect x="{EX-ER}" y="{EY-ER}" width="{2*ER}" height="{2*ER}" filter="url(#land)"/>')
w(f'<rect x="{EX-ER}" y="{EY-ER}" width="{2*ER}" height="{2*ER}" filter="url(#clouds)" opacity="0.55"/>')
# The rot, spreading from the lower right.
w(f'<g mask="url(#rotMask)"><rect x="{EX-ER}" y="{EY-ER}" width="{2*ER}" height="{2*ER}" filter="url(#rot)"/></g>')
w(f'<circle cx="{EX}" cy="{EY}" r="{ER}" fill="url(#night)"/>')
w(f'<circle cx="{EX}" cy="{EY}" r="{ER}" fill="url(#shine)"/>')
w('</g>')

# Orange veins of ice creeping over it, from where the shards are.
def vein(x, y, ang, length, width, depth):
    pts = [(x, y)]
    for _ in range(int(length / 14)):
        ang += rng.uniform(-0.45, 0.45)
        x += math.cos(ang) * 14
        y += math.sin(ang) * 14
        pts.append((x, y))
    d = " ".join(f"{px:.1f},{py:.1f}" for px, py in pts)
    w(f'<polyline points="{d}" fill="none" stroke="#ff8a2a" stroke-width="{width:.1f}" '
      f'stroke-linecap="round" stroke-linejoin="round" opacity="0.85"/>')
    if depth > 0:
        for _ in range(rng.randint(1, 3)):
            i = rng.randint(1, len(pts) - 1)
            vein(pts[i][0], pts[i][1], ang + rng.choice([-1, 1]) * rng.uniform(0.5, 1.2),
                 length * rng.uniform(0.3, 0.55), width * 0.6, depth - 1)

w('<g clip-path="url(#globe)" filter="url(#glow)">')
for _ in range(7):
    a = rng.uniform(math.pi * 0.55, math.pi * 1.15)   # coming in from the lower left
    sx = EX + math.cos(a) * ER * 1.02
    sy = EY - math.sin(a - math.pi) * ER * 0.3 + rng.uniform(0, ER * 0.9)
    vein(sx, sy, rng.uniform(-0.6, 0.2), rng.uniform(160, 340), rng.uniform(2.0, 3.6), 2)
w('</g>')

# The corrupted atmosphere: a sick green rim, broken in places.
w(f'<circle cx="{EX}" cy="{EY}" r="{ER*1.06:.0f}" fill="url(#atmo)"/>')

# Chromatic split: a red copy one way, a cyan copy the other.
w(f'<use xlink:href="#earth" href="#earth" filter="url(#redOnly)" transform="translate(-9 0)" '
  f'opacity="0.45" style="mix-blend-mode:screen"/>')
w(f'<use xlink:href="#earth" href="#earth" filter="url(#cyanOnly)" transform="translate(9 2)" '
  f'opacity="0.35" style="mix-blend-mode:screen"/>')

# Glitch: bands of the Earth slid sideways, some in the wrong colours.
for i in range(10):
    by = rng.uniform(EY - ER * 0.2, EY + ER * 0.95)
    bh = rng.choice([3, 4, 6, 10, 16, 24])
    dx = rng.choice([-1, 1]) * rng.uniform(12, 70)
    cid = f"band{i}"
    w(f'<clipPath id="{cid}"><rect x="{EX-ER-200}" y="{by:.1f}" width="{2*ER+400}" height="{bh}"/></clipPath>')
    filt = ' filter="url(#sick)"' if rng.random() < 0.4 else ''
    w(f'<g clip-path="url(#{cid})"><use xlink:href="#earth" href="#earth" transform="translate({dx:.1f} 0)"{filt}/></g>')

# Dead pixels: blocks where the picture has broken up.
for _ in range(70):
    bx = EX + rng.uniform(-ER * 0.2, ER * 1.25)
    by = EY + rng.uniform(-ER * 0.3, ER * 1.05)
    if (bx - EX) ** 2 + (by - EY) ** 2 > (ER * 1.2) ** 2:
        continue
    s = rng.choice([4, 6, 8, 10, 14, 18])
    col = rng.choice(["#ff2a6d", "#05d9e8", "#ff8a2a", "#000000", "#b6ff5a", "#2a0a3a"])
    w(f'<rect x="{bx:.0f}" y="{by:.0f}" width="{s * rng.choice([1, 1, 2, 4])}" height="{s}" fill="{col}" '
      f'opacity="{rng.uniform(0.35, 0.9):.2f}"/>')

# Scanlines over it.
w(f'<circle cx="{EX}" cy="{EY}" r="{ER*1.04:.0f}" fill="url(#scan)" opacity="0.6"/>')

# ------------------------------------------------------------------ ice
# A shard: a long crystal, faceted -- a ridge from its foot to its point,
# every facet shaded on its own, so the light breaks up across it.
def shard(bx, by, length, width, ang, light=0.6, glow=True):
    ca, sa = math.cos(ang), math.sin(ang)
    px, py = -sa, ca   # across it
    tip = (bx + ca * length, by + sa * length)
    n = rng.randint(3, 5)
    left, right = [], []
    for i in range(n + 1):
        t = i / n
        wd = width * (1 - t) ** 0.85 * rng.uniform(0.75, 1.15)
        cx, cy = bx + ca * length * t, by + sa * length * t
        jl, jr = rng.uniform(-0.2, 0.2) * width, rng.uniform(-0.2, 0.2) * width
        left.append((cx + px * (wd / 2 + jl), cy + py * (wd / 2 + jl)))
        right.append((cx - px * (wd / 2 + jr), cy - py * (wd / 2 + jr)))
    left[-1] = right[-1] = tip
    ridge = []
    for i in range(n + 1):
        t = i / n
        off = rng.uniform(-0.18, 0.18) * width * (1 - t)
        ridge.append((bx + ca * length * t + px * off, by + sa * length * t + py * off))
    ridge[-1] = tip
    polys = []
    for i in range(n):
        for side, edge, base in ((0, left, 0.25), (1, right, 0.7)):
            a, b, c, d = ridge[i], edge[i], edge[i + 1], ridge[i + 1]
            # Split each quad into two triangles with their own light.
            for tri in ((a, b, c), (a, c, d)):
                t = base + light * 0.25 + rng.uniform(-0.22, 0.28)
                polys.append((tri, max(0.0, min(1.0, t))))
    if glow:
        outline = left + right[::-1]
        d = " ".join(f"{x:.1f},{y:.1f}" for x, y in outline)
        w(f'<polygon points="{d}" fill="#ff7a1a" filter="url(#bigglow)" opacity="0.55"/>')
    for tri, t in polys:
        r, g, b = ice(t)
        d = " ".join(f"{x:.1f},{y:.1f}" for x, y in tri)
        w(f'<polygon points="{d}" fill="{hexc(r, g, b)}" stroke="{hexc(*ice(min(1, t + 0.25)))}" '
          f'stroke-width="0.6" stroke-opacity="0.6"/>')
    # Lit edges and the ridge.
    edge_pts = " ".join(f"{x:.1f},{y:.1f}" for x, y in right)
    w(f'<polyline points="{edge_pts}" fill="none" stroke="#ffe2aa" stroke-width="1.6" opacity="0.85"/>')
    ridge_pts = " ".join(f"{x:.1f},{y:.1f}" for x, y in ridge)
    w(f'<polyline points="{ridge_pts}" fill="none" stroke="#fff1d6" stroke-width="1.1" opacity="0.7"/>')
    # Cracks inside it.
    for _ in range(rng.randint(1, 3)):
        t0 = rng.uniform(0.05, 0.6)
        x0 = bx + ca * length * t0 + px * rng.uniform(-0.3, 0.3) * width
        y0 = by + sa * length * t0 + py * rng.uniform(-0.3, 0.3) * width
        pts = [(x0, y0)]
        a2 = ang + rng.uniform(-1.2, 1.2)
        for _ in range(rng.randint(2, 4)):
            step = rng.uniform(8, 26)
            a2 += rng.uniform(-0.7, 0.7)
            pts.append((pts[-1][0] + math.cos(a2) * step, pts[-1][1] + math.sin(a2) * step))
        dd = " ".join(f"{x:.1f},{y:.1f}" for x, y in pts)
        w(f'<polyline points="{dd}" fill="none" stroke="#fff6e6" stroke-width="0.9" opacity="0.55"/>')

# The glow they stand in.
w(f'<ellipse cx="1150" cy="{H+40}" rx="1100" ry="420" fill="url(#ember)"/>')

# Back row: tall, dim, behind the front.
for i in range(9):
    bx = rng.uniform(560, 1900)
    shard(bx, H + 30, rng.uniform(380, 720), rng.uniform(70, 140),
          -math.pi / 2 + rng.uniform(-0.45, 0.45), light=0.2)
# The lower left: a few low ones, quiet under the menu.
for i in range(4):
    shard(rng.uniform(-40, 420), H + 40, rng.uniform(110, 230), rng.uniform(55, 100),
          -math.pi / 2 + rng.uniform(0.05, 0.6), light=0.1, glow=False)
# Front row: big, bright, breaking through the bottom right.
for i in range(7):
    bx = rng.uniform(760, 1960)
    shard(bx, H + 60, rng.uniform(300, 560), rng.uniform(110, 200),
          -math.pi / 2 + rng.uniform(-0.6, 0.35), light=0.75)
# A cluster jutting in from the right edge, across the Earth's lower limb.
for i in range(4):
    shard(W + 40, rng.uniform(560, 900), rng.uniform(260, 460), rng.uniform(70, 130),
          math.pi + rng.uniform(-0.35, 0.25), light=0.6)

# Frost glitter over the ice.
w(f'<rect x="560" y="{H-560}" width="{W-560}" height="560" filter="url(#frost)" opacity="0.25"/>')

# ------------------------------------------------------------------ fragments
# Shattered bits in the air, flung out and up, more of them near the Earth.
def fragment(x, y, size, ang):
    pts = []
    k = rng.randint(3, 5)
    for i in range(k):
        a = ang + i * (2 * math.pi / k) + rng.uniform(-0.4, 0.4)
        r = size * rng.uniform(0.45, 1.0)
        pts.append((x + math.cos(a) * r, y + math.sin(a) * r))
    t = rng.uniform(0.2, 1.0)
    d = " ".join(f"{px:.1f},{py:.1f}" for px, py in pts)
    # A streak behind it: where it came from.
    sl = size * rng.uniform(2, 6)
    w(f'<line x1="{x:.1f}" y1="{y:.1f}" x2="{x - math.cos(ang) * sl:.1f}" y2="{y - math.sin(ang) * sl:.1f}" '
      f'stroke="#ff9a40" stroke-width="{max(0.5, size * 0.08):.1f}" opacity="0.16" stroke-linecap="round"/>')
    w(f'<polygon points="{d}" fill="{hexc(*ice(t))}" stroke="#ffe7c0" stroke-width="0.7" opacity="0.95"/>')

w('<g filter="url(#glow)">')
for _ in range(150):
    if rng.random() < 0.6:
        a = rng.uniform(0, 2 * math.pi)
        r = rng.uniform(ER * 0.9, ER * 1.7)
        x, y = EX + math.cos(a) * r, EY + math.sin(a) * r * 0.8
    else:
        x, y = rng.uniform(600, W), rng.uniform(80, H - 80)
    if x < 520 and rng.random() < 0.8:
        continue
    size = rng.choice([3, 4, 5, 6, 8, 10, 14, 20, 28])
    fragment(x, y, size, rng.uniform(-math.pi * 0.95, -math.pi * 0.05))
w('</g>')

# ------------------------------------------------------------------ finish
# Embers drifting up.
for _ in range(90):
    x, y = rng.uniform(500, W), rng.uniform(H * 0.35, H)
    w(f'<circle cx="{x:.1f}" cy="{y:.1f}" r="{rng.uniform(0.8, 2.4):.1f}" fill="#ffb060" '
      f'opacity="{rng.uniform(0.3, 0.9):.2f}"/>')
w(f'<rect width="{W}" height="{H}" fill="url(#vignette)"/>')
w('</svg>')
print("\n".join(out))
