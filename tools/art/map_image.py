#!/usr/bin/env python3
"""A map's picture, drawn from its own parts: every part of a Rojo map
(.model.json) as a box seen from above at an angle, at night -- lamps
glowing, Neon lit, windows and the Mystery Crate's places picked out -- as
an SVG for tools/art/render.js to turn into a PNG (1024x576: what Roblox
keeps of an upload). Upload it and set the map model's MapImage attribute
to its id.

    python3 tools/art/map_image.py <map.model.json> [azimuth] [elevation] > out.svg

azimuth: degrees the view turns round (default 35); elevation: degrees it
looks down (default 38). Invisible parts, roofs, clips, spawns and zones
are left out, so you see inside the buildings.
"""
import json
import math
import sys

W, H = 1024, 576
path = sys.argv[1]
AZ = math.radians(float(sys.argv[2]) if len(sys.argv) > 2 else 35)
EL = math.radians(float(sys.argv[3]) if len(sys.argv) > 3 else 38)

SKIP_TAGS = {"PlayerOnlyClip", "NPCClip", "PlayerClip", "ZombieSpawn", "spawn_any", "DeathBarrier", "GlacierRegion"}
SKIP_NAMES = ("Roof", "Lid", "Cover_", "Path_", "PlayerClip", "Clip_", "EggSouls")

data = json.load(open(path))

boxes = []   # dicts: corners (8 world points), colour, kind


def rot_of(cf):
    o = cf.get("orientation") or [[1, 0, 0], [0, 1, 0], [0, 0, 1]]
    return o


def walk(node):
    props = node.get("properties", {})
    cls = node.get("className")
    tags = set((props.get("Tags") or {}).get("Tags", [])) if isinstance(props.get("Tags"), dict) else set()
    name = node.get("name", "")
    if cls in ("Part", "WedgePart", "MeshPart", "TrussPart") and "Size" in props and "CFrame" in props:
        transp = float(props.get("Transparency", 0) or 0)
        skip = transp >= 0.95 or (tags & SKIP_TAGS) or any(s in name for s in SKIP_NAMES)
        if not skip:
            cf = props["CFrame"]["CFrame"]
            pos = cf["position"]
            R = rot_of(cf)
            sx, sy, sz = props["Size"]
            corners = []
            for dx in (-0.5, 0.5):
                for dy in (-0.5, 0.5):
                    for dz in (-0.5, 0.5):
                        lx, ly, lz = dx * sx, dy * sy, dz * sz
                        corners.append((
                            pos[0] + R[0][0] * lx + R[0][1] * ly + R[0][2] * lz,
                            pos[1] + R[1][0] * lx + R[1][1] * ly + R[1][2] * lz,
                            pos[2] + R[2][0] * lx + R[2][1] * ly + R[2][2] * lz,
                        ))
            col = props.get("Color") or [0.6, 0.6, 0.6]
            mat = props.get("Material", "Plastic")
            kind = "solid"
            if "Water" in tags:
                kind = "water"
            elif mat == "Neon":
                kind = "neon"
            elif mat == "Glass" or transp > 0.3:
                kind = "glass"
            if "ZombieWindow" in tags:
                kind = "window"
            if "ZombieCrate" in tags:
                kind = "crate"
            boxes.append({
                "name": name, "corners": corners, "colour": col, "kind": kind, "tags": tags,
                "pos": pos, "size": (sx, sy, sz), "light": "LightGlare" in tags or "ZombieLight" in tags,
                "attrs": node.get("attributes") or {},
            })
    for child in node.get("children", []):
        walk(child)


walk(data)

ca, sa, ce, se = math.cos(AZ), math.sin(AZ), math.cos(EL), math.sin(EL)


def project(p):
    x, y, z = p
    xr = x * ca - z * sa
    zr = x * sa + z * ca
    return xr, -y * ce + zr * se, zr * ce + y * se   # screen x, screen y, depth (bigger: nearer)


# Faces of a box by corner index (dx, dy, dz bits: x*4 + y*2 + z).
FACES = [
    ((0, 1, 3, 2), (-1, 0, 0)), ((4, 6, 7, 5), (1, 0, 0)),
    ((0, 4, 5, 1), (0, -1, 0)), ((2, 3, 7, 6), (0, 1, 0)),
    ((0, 2, 6, 4), (0, 0, -1)), ((1, 5, 7, 3), (0, 0, 1)),
]
VIEW = (0, se, ce)   # toward the viewer, in the turned space


def turn_normal(R, n):
    wx = R[0][0] * n[0] + R[0][1] * n[1] + R[0][2] * n[2]
    wy = R[1][0] * n[0] + R[1][1] * n[1] + R[1][2] * n[2]
    wz = R[2][0] * n[0] + R[2][1] * n[1] + R[2][2] * n[2]
    return (wx * ca - wz * sa, wy, wx * sa + wz * ca), (wx, wy, wz)


# Fit the picture to the map itself: not the great flat plates under it
# (a ground that runs off to the horizon would leave the map a speck).
def is_plate(b):
    sx, sy, sz = b["size"]
    return sy < 3 and sx * sz > 3500

pts = [project(c) for b in boxes if not is_plate(b) for c in b["corners"]]
if not pts:
    pts = [project(c) for b in boxes for c in b["corners"]]
minx, maxx = min(p[0] for p in pts), max(p[0] for p in pts)
miny, maxy = min(p[1] for p in pts), max(p[1] for p in pts)
scale = min((W * 0.96) / (maxx - minx), (H * 0.94) / (maxy - miny))
offx = W / 2 - (minx + maxx) / 2 * scale
offy = H / 2 - (miny + maxy) / 2 * scale + 10


def to_screen(p):
    sx, sy, d = project(p)
    return sx * scale + offx, sy * scale + offy, d


def shade(col, k, kind):
    r, g, b = col
    # Night: darker and bluer, warm where it is lit.
    night = (r * 0.55 + 0.02, g * 0.58 + 0.03, b * 0.7 + 0.07)
    r, g, b = (night[0] * k, night[1] * k, night[2] * k)
    return "#%02x%02x%02x" % tuple(max(0, min(255, int(v * 255))) for v in (r, g, b))


faces = []
for bi, b in enumerate(boxes):
    sc = [to_screen(c) for c in b["corners"]]
    flat = b["size"][1] < 1.6 and max(c[1] for c in b["corners"]) <= 0.6
    for idx, n in FACES:
        R = [[1, 0, 0], [0, 1, 0], [0, 0, 1]]
        # The box's own turn: from its corners (x axis is corner 4 - corner 0, etc.).
        c0, cx_, cy_, cz_ = b["corners"][0], b["corners"][4], b["corners"][2], b["corners"][1]
        ax = [cx_[i] - c0[i] for i in range(3)]
        ay = [cy_[i] - c0[i] for i in range(3)]
        az = [cz_[i] - c0[i] for i in range(3)]

        def norm(v):
            l = math.sqrt(sum(x * x for x in v)) or 1
            return [x / l for x in v]
        ax, ay, az = norm(ax), norm(ay), norm(az)
        wn = [ax[i] * n[0] + ay[i] * n[1] + az[i] * n[2] for i in range(3)]
        tn = (wn[0] * ca - wn[2] * sa, wn[1], wn[0] * sa + wn[2] * ca)
        facing = tn[0] * VIEW[0] + tn[1] * VIEW[1] + tn[2] * VIEW[2]
        if facing <= 0.001:
            continue
        poly = [sc[i] for i in idx]
        depth = sum(p[2] for p in poly) / 4
        # Moonlight from the upper left; tops brightest.
        light = 0.55 + 0.45 * max(0, wn[1]) + 0.18 * max(0, -wn[0]) - 0.12 * max(0, wn[2])
        faces.append((0 if flat else 1, min(c[1] for c in b["corners"]) if flat else 0, depth, poly, b, light))

faces.sort(key=lambda f: (f[0], f[1], f[2]))

out = []
w = out.append
w(f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 {W} {H}" width="{W}" height="{H}">')
w('''<defs>
<radialGradient id="sky" cx="50%" cy="35%" r="80%">
  <stop offset="0" stop-color="#1a2233"/><stop offset="1" stop-color="#05070c"/>
</radialGradient>
<filter id="glow" x="-100%" y="-100%" width="300%" height="300%"><feGaussianBlur stdDeviation="9"/></filter>
<filter id="soft" x="-50%" y="-50%" width="200%" height="200%"><feGaussianBlur stdDeviation="2.5"/></filter>
<radialGradient id="lamp"><stop offset="0" stop-color="#ffd08a" stop-opacity="0.5"/><stop offset="1" stop-color="#ff9a3a" stop-opacity="0"/></radialGradient>
<radialGradient id="ember"><stop offset="0" stop-color="#ff5a14" stop-opacity="0.55"/><stop offset="1" stop-color="#ff3a00" stop-opacity="0"/></radialGradient>
<radialGradient id="vig" cx="50%" cy="50%" r="72%">
  <stop offset="0.6" stop-color="#000" stop-opacity="0"/><stop offset="1" stop-color="#000" stop-opacity="0.8"/>
</radialGradient>
<linearGradient id="fog" x1="0" y1="0" x2="0" y2="1">
  <stop offset="0" stop-color="#0d1420" stop-opacity="0.65"/><stop offset="0.45" stop-color="#0d1420" stop-opacity="0"/>
</linearGradient>
<linearGradient id="beam" x1="0" y1="0" x2="0" y2="1">
  <stop offset="0" stop-color="#78c8ff" stop-opacity="0"/><stop offset="0.7" stop-color="#78c8ff" stop-opacity="0.55"/>
  <stop offset="1" stop-color="#bfe6ff" stop-opacity="0.9"/>
</linearGradient>
</defs>''')
w(f'<rect width="{W}" height="{H}" fill="url(#sky)"/>')

glows = []
for layer, _, depth, poly, b, light in faces:
    d = " ".join(f"{x:.1f},{y:.1f}" for x, y, _ in poly)
    kind = b["kind"]
    if kind == "water":
        w(f'<polygon points="{d}" fill="#163a5c" fill-opacity="0.85" stroke="#4f8fc0" stroke-opacity="0.25" stroke-width="0.6"/>')
    elif kind == "neon":
        r, g, bl = b["colour"]
        col = "#%02x%02x%02x" % (int(r * 255), int(g * 255), int(bl * 255))
        w(f'<polygon points="{d}" fill="{col}"/>')
    elif kind == "window":
        w(f'<polygon points="{d}" fill="#ff7a2a" fill-opacity="0.85"/>')
    elif kind == "glass":
        w(f'<polygon points="{d}" fill="{shade(b["colour"], light * 1.1, kind)}" fill-opacity="0.55"/>')
    else:
        fill = shade(b["colour"], light, kind)
        edge = shade(b["colour"], light * 1.35, kind)
        w(f'<polygon points="{d}" fill="{fill}" stroke="{edge}" stroke-width="0.5" stroke-opacity="0.6"/>')

# Lights: a warm pool round every lamp, orange at every window.
for b in boxes:
    cx, cy, _ = to_screen(b["pos"])
    if b["light"] or b["kind"] == "neon":
        rad = (34 if b["light"] else 14) * scale / 4
        glows.append(f'<circle cx="{cx:.1f}" cy="{cy:.1f}" r="{rad}" fill="url(#lamp)"/>')
    if b["kind"] == "window":
        glows.append(f'<circle cx="{cx:.1f}" cy="{cy:.1f}" r="{24 * scale / 4:.1f}" fill="url(#ember)"/>')
w('<g style="mix-blend-mode:screen">' + "".join(glows) + '</g>')

# The Mystery Crate's beam, from its starting place (Start; else the first).
crates = [b for b in boxes if b["kind"] == "crate"]
starts = [b for b in crates if b["attrs"].get("Start") is True] or crates[:1]
for b in starts:
        cx, cy, _ = to_screen(b["pos"])
        bw = max(6, scale * 1.6)
        w(f'<rect x="{cx-bw/2:.1f}" y="0" width="{bw:.1f}" height="{cy:.1f}" fill="url(#beam)" filter="url(#soft)"/>')
        w(f'<circle cx="{cx:.1f}" cy="{cy:.1f}" r="{bw*2.5:.1f}" fill="#9ad8ff" opacity="0.4" filter="url(#glow)"/>')

w(f'<rect width="{W}" height="{H}" fill="url(#fog)"/>')
w(f'<rect width="{W}" height="{H}" fill="url(#vig)"/>')
w('</svg>')
print("\n".join(out))
