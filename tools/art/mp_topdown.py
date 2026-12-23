#!/usr/bin/env python3
"""A Multiplayer map from straight above, drawn from its own parts, with its
spawns, hardpoints, flags and bomb sites marked -- as an SVG for
tools/art/render.js. Run it again after tools/build_mp_maps.py.

    python3 tools/art/mp_topdown.py MP_Icebreaker > out.svg
    node tools/art/render.js out.svg art/maps/MP_Icebreaker_TopDown.png 1600 1100
"""
import json
import math
import os
import sys

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..")
W, H = 1600, 1100
NAME = sys.argv[1]
FONT = "font-family='Oswald, Bebas Neue, Arial Narrow, Liberation Sans Narrow, DejaVu Sans Condensed, sans-serif'"
INK, GOLD, ICE, RED = "#ece7d8", "#ffe268", "#96d0ff", "#e84e3a"
data = json.load(open(os.path.join(ROOT, "src/ServerStorage/Packs/Multiplayer/Maps", NAME + ".model.json")))
out = []
add = out.append


def tags(n):
    return set(n["properties"].get("Tags", {}).get("Tags", []))


parts = [n for n in data["children"] if n["className"] in ("Part", "WedgePart")]
bound = {n["name"]: n["properties"]["CFrame"]["CFrame"]["position"] for n in parts if n["name"].startswith("Bound_")}
bx, bz = bound["Bound_East"][0], bound["Bound_South"][2]
S = min((W - 120) / (2 * bx), (H - 250) / (2 * bz))
CX, CY = W / 2, 150 + bz * S


def at(x, z):
    return CX + x * S, CY + z * S


def hexed(c, k=1.0):
    return "#%02x%02x%02x" % tuple(int(max(0, min(1, v * k)) * 255) for v in c)


def poly(n, fill, stroke="none", sw=1.0, op=1.0):
    p = n["properties"]
    x, _, z = p["CFrame"]["CFrame"]["position"]
    o, (sx, _, sz) = p["CFrame"]["CFrame"]["orientation"], p["Size"]
    pts = []
    for a, b in ((-1, -1), (1, -1), (1, 1), (-1, 1)):
        lx, lz = a * sx / 2, b * sz / 2
        pts.append("%.1f,%.1f" % at(x + o[0][0] * lx + o[0][2] * lz, z + o[2][0] * lx + o[2][2] * lz))
    add(f"<polygon points='{' '.join(pts)}' fill='{fill}' stroke='{stroke}' stroke-width='{sw}' opacity='{op}'/>")


def text(x, y, s, size, colour=INK, weight=600, anchor="middle", spacing=0):
    add(f"<text x='{x:.0f}' y='{y:.0f}' {FONT} font-size='{size}' font-weight='{weight}' text-anchor='{anchor}' fill='{colour}' "
        f"stroke='#0b0e13' stroke-width='{max(size / 6, 3):.1f}' paint-order='stroke' stroke-linejoin='round' letter-spacing='{spacing}'>{s}</text>")


add(f"<svg xmlns='http://www.w3.org/2000/svg' width='{W}' height='{H}' viewBox='0 0 {W} {H}'>")
add("<defs><radialGradient id='v'><stop offset='.6' stop-color='#000' stop-opacity='0'/><stop offset='1' stop-color='#000' stop-opacity='.55'/></radialGradient></defs>")
add(f"<rect width='{W}' height='{H}' fill='#0e1319'/>")
x0, y0 = at(-bx, -bz)
add(f"<clipPath id='m'><rect x='{x0:.1f}' y='{y0:.1f}' width='{2 * bx * S:.1f}' height='{2 * bz * S:.1f}'/></clipPath><g clip-path='url(#m)'>")
solid = []
for n in parts:
    p = n["properties"]
    if p.get("Transparency", 0) >= 0.95 or tags(n) & {"PlayerOnlyClip"} or n["name"].startswith(("Berg", "Stack")) or "_Fill" in n["name"]:
        continue
    y, h = p["CFrame"]["CFrame"]["position"][1], p["Size"][1]
    solid.append((y + h / 2, y - h / 2, n))
solid.sort(key=lambda t: t[0])
for top, low, n in solid:
    p, name = n["properties"], n["name"]
    c = p["Color"]
    # Roofs and decks seen through, so what is under them shows.
    if low > 7.5 and p["Size"][0] * p["Size"][2] > 60:
        poly(n, hexed(c, 0.9), "#0b0e13", 1.2, 0.30)
    elif n["className"] == "WedgePart":
        poly(n, hexed(c, 1.15), "#f0ead6", 1.4, 0.95)
        o, (sx, _, sz) = p["CFrame"]["CFrame"]["orientation"], p["Size"]
        x, _, z = p["CFrame"]["CFrame"]["position"]
        ux, uz, arm = o[0][2], o[2][2], min(sx * 0.28, 3)
        for k in range(max(int(sz / 6), 1)):
            t = ((k + 0.5) / max(int(sz / 6), 1) - 0.5) * sz
            q = [(x + ux * (t - 1) + uz * arm, z + uz * (t - 1) - ux * arm), (x + ux * (t + 1), z + uz * (t + 1)), (x + ux * (t - 1) - uz * arm, z + uz * (t - 1) + ux * arm)]
            add("<polyline points='%s' fill='none' stroke='#f3f0e2' stroke-width='2.4' opacity='.8'/>" % " ".join("%.1f,%.1f" % at(*v) for v in q))
    elif top <= 0.5:
        poly(n, hexed(c, 0.52))
    else:
        k = 0.62 + min(top, 20) / 40
        poly(n, hexed(c, k), "#0b0e13", 1.6)
add("</g>")
add(f"<rect x='{x0:.1f}' y='{y0:.1f}' width='{2 * bx * S:.1f}' height='{2 * bz * S:.1f}' fill='none' stroke='#2b3442' stroke-width='5'/>")

for n in parts:
    p, t = n["properties"], tags(n)
    x, y, z = p["CFrame"]["CFrame"]["position"]
    a, b = at(x, z)
    o = p["CFrame"]["CFrame"]["orientation"]
    if t & {"spawn_CT", "spawn_T"} or ("--all" in sys.argv and t & {"spawn_FFA", "spawn_any"}):
        colour = ICE if "spawn_CT" in t else RED if "spawn_T" in t else GOLD
        fx, fz = -o[0][2], -o[2][2]
        tri = [(x + fx * 2.2, z + fz * 2.2), (x - fx * 1.4 + fz * 1.6, z - fz * 1.4 - fx * 1.6), (x - fx * 1.4 - fz * 1.6, z - fz * 1.4 + fx * 1.6)]
        add("<polygon points='%s' fill='%s' stroke='#0b0e13' stroke-width='1.5'/>" % (" ".join("%.1f,%.1f" % at(*v) for v in tri), colour))
        if "--all" in sys.argv:
            text(a, b - 8, n["name"].replace("Spawn_", ""), 12)
    elif "mp_hardpoint" in t:
        w, d = p["Size"][0] * S, p["Size"][2] * S
        add(f"<rect x='{a - w / 2:.1f}' y='{b - d / 2:.1f}' width='{w:.1f}' height='{d:.1f}' fill='{GOLD}' fill-opacity='.10' stroke='{GOLD}' stroke-width='2.5' stroke-dasharray='10 7'/>")
        text(a + w / 2 - 14, b + d / 2 - 10, str(n["attributes"]["Order"]), 26, GOLD, 700)
    elif "mp_flag" in t:
        add(f"<rect x='{a - 19:.1f}' y='{b - 19:.1f}' width='38' height='38' transform='rotate(45 {a:.1f} {b:.1f})' fill='#0b0e13' fill-opacity='.75' stroke='{INK}' stroke-width='3'/>")
        text(a, b + 11, n["attributes"]["Letter"], 30, INK, 700)
    elif "mp_bombsite" in t:
        add(f"<rect x='{a - 20:.1f}' y='{b - 20:.1f}' width='40' height='40' fill='#0b0e13' fill-opacity='.8' stroke='{RED}' stroke-width='3.5'/>")
        text(a, b + 11, n["attributes"]["Site"], 30, RED, 700)
add(f"<rect width='{W}' height='{H}' fill='url(#v)'/>")
text(60, 92, data["attributes"]["DisplayName"].upper(), 76, INK, 700, "start", 3)
text(W - 60, 66, data["attributes"]["TeamCT"].upper(), 32, ICE, 600, "end", 1)
text(W - 60, 104, data["attributes"]["TeamT"].upper(), 32, RED, 600, "end", 1)
y = H - 40
for x, mark, label in ((60, "tri", "START"), (260, "hp", "HARDPOINT, IN ORDER"), (640, "flag", "DOMINATION"), (940, "site", "BOMB SITE")):
    if mark == "tri":
        add(f"<polygon points='{x},{y - 20} {x + 24},{y - 9} {x},{y + 2}' fill='{ICE}'/>")
    elif mark == "hp":
        add(f"<rect x='{x}' y='{y - 21}' width='30' height='24' fill='none' stroke='{GOLD}' stroke-width='2.5' stroke-dasharray='7 5'/>")
    elif mark == "flag":
        add(f"<rect x='{x + 4}' y='{y - 19}' width='19' height='19' transform='rotate(45 {x + 13.5} {y - 9.5})' fill='none' stroke='{INK}' stroke-width='3'/>")
    else:
        add(f"<rect x='{x + 3}' y='{y - 21}' width='23' height='23' fill='none' stroke='{RED}' stroke-width='3'/>")
    text(x + 44, y, label, 25, INK, 500, "start", 1)
add("</svg>")
print("\n".join(out))
