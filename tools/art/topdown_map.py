#!/usr/bin/env python3
"""The Depot from straight above, drawn from its own parts: the ground, what
is under it and what only a jump pad reaches, each its own plan, with its
doors, ramps, perks, guns and jump pads named -- as an SVG for
tools/art/render.js. Run it again after tools/build_depot.py.

    python3 tools/art/topdown_map.py > out.svg
    node tools/art/render.js out.svg art/maps/Zombies_Depot_TopDown.png 2560 1350
"""
import math
import os
import sys

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
import check_depot as depot  # noqa: E402

W, H = 2560, 1350
FONT = "font-family='Oswald, Bebas Neue, Arial Narrow, Liberation Sans Narrow, DejaVu Sans Condensed, sans-serif'"
INK, PAPER, PANEL = "#e9e4d6", "#11151b", "#181e27"
BLUE, GOLD, RED, GREEN = "#51c0ff", "#ffcf5a", "#e2574c", "#8fe08a"
parts = depot.load()
by = {p.name: p for p in parts}
out = []
add = out.append

TIP = ("Tipple_", "Gable_Tipple", "Pocket_Tipple", "Window_Tipple", "Cover_Tipple")
VIA = ("Viaduct_", "Window_Viaduct", "Pocket_Viaduct", "Cover_Viaduct")
ROOF = ("Roof", "RoofEdge", "Ramp_Roof", "Gable_Roof", "Pocket_Roof", "Window_Roof", "Cover_Roof", "Gate_Roof", "Platform_Roof", "Hall_Roof")
SKIP = {"NPCClip", "PlayerOnlyClip", "ZombieSpawn", "Trigger", "DeathBarrier", "CraftPart", "spawn_any", "ZombieTeleportCamera", "ZombieLight"}
NEVER = ("RampFill_", "Path_", "Post_", "Egg", "SongEgg", "Ground_", "Bonus_", "TeleportDest")


def level_of(p):
    """Which plan a part is on: "under", "up" or "ground"; None: neither."""
    if p.name.startswith(NEVER) or (p.tags & SKIP and "ZombieDoor" not in p.tags) or "Lamp" in p.name or "Flood" in p.name:
        return None
    if p.pos[0] > 300:
        return None
    if p.name.startswith(TIP + VIA + ROOF):
        return None if p.name in ("Tipple_Roof",) or p.name.startswith("Tipple_Leg") else "up"
    if p.name in ("WallBuy_M14", "WallBuy_RPG7", "WallBuy_Trench", "Perk_thirdhand", "Crate_Rooftops", "Crate_Viaduct", "Crate_Tipple"):
        return "up"
    if "JumpPad" in p.tags:
        return "under" if p.pos[1] < -5 else ("up" if p.pos[1] > 10 and "Hill" not in p.name else "ground")
    top = p.pos[1] + p.half[1]
    return "under" if top < 0.5 and p.pos[1] < -1.2 and "Lake" not in p.name else "ground"


FLOOR_AT = [(-14, "#27303d"), (-3, "#1f4a5e"), (0.5, "#3c434e"), (9, "#4d5b46"), (15, "#5b606b"), (19, "#66724f"), (40, "#6f5f55")]


def shade(y):
    for top, colour in FLOOR_AT:
        if y <= top:
            return colour
    return FLOOR_AT[-1][1]


class Plan:
    def __init__(self, x, y, scale, x0, z0, x1, z1):
        self.x, self.y, self.s, self.x0, self.z0 = x, y, scale, x0, z0
        self.w, self.h = (x1 - x0) * scale, (z1 - z0) * scale

    def at(self, x, z):
        return self.x + (x - self.x0) * self.s, self.y + (z - self.z0) * self.s

    def frame(self, title, note):
        add(f"<rect x='{self.x}' y='{self.y}' width='{self.w:.0f}' height='{self.h:.0f}' fill='{PANEL}' stroke='#2b3442' stroke-width='2'/>")
        add(f"<text x='{self.x + 18}' y='{self.y + 40}' {FONT} font-size='32' font-weight='700' letter-spacing='2' fill='{INK}'>{title}</text>")
        add(f"<text x='{self.x + 18}' y='{self.y + 68}' {FONT} font-size='21' fill='#9aa5b5'>{note}</text>")

    def shape(self, p, fill, stroke="none", sw=1.0, op=1.0, dash=""):
        c, s = p.ori[0][0], p.ori[0][2]
        cx, cz = self.at(p.pos[0], p.pos[2])
        pts = []
        for a, b in ((-1, -1), (1, -1), (1, 1), (-1, 1)):
            lx, lz = a * p.size[0] / 2, b * p.size[2] / 2
            pts.append("%.1f,%.1f" % (cx + (p.ori[0][0] * lx + p.ori[0][2] * lz) * self.s,
                                      cz + (p.ori[2][0] * lx + p.ori[2][2] * lz) * self.s))
        add(f"<polygon points='{' '.join(pts)}' fill='{fill}' stroke='{stroke}' stroke-width='{sw}' opacity='{op}'"
            + (f" stroke-dasharray='{dash}'" if dash else "") + "/>")

    def rect(self, x0, x1, z0, z1, **kw):
        a, b = self.at(x0, z0)
        attrs = " ".join("%s='%s'" % (k.replace("_", "-"), v) for k, v in kw.items())
        add(f"<rect x='{a:.1f}' y='{b:.1f}' width='{(x1 - x0) * self.s:.1f}' height='{(z1 - z0) * self.s:.1f}' {attrs}/>")

    def ramp(self, p):
        """A slope: lighter as it climbs, chevrons pointing up."""
        gid = "g%d" % len(out)
        ux, uz = p.ori[0][2], p.ori[2][2]
        lo, hi = shade(p.pos[1] - p.half[1]), shade(p.pos[1] + p.half[1])
        add(f"<defs><linearGradient id='{gid}' x1='{(1 - ux) / 2}' y1='{(1 - uz) / 2}' x2='{(1 + ux) / 2}' y2='{(1 + uz) / 2}'>"
            f"<stop offset='0' stop-color='{lo}'/><stop offset='1' stop-color='{hi}'/></linearGradient></defs>")
        self.rect(p.pos[0] - p.half[0], p.pos[0] + p.half[0], p.pos[2] - p.half[2], p.pos[2] + p.half[2],
                  fill="url(#%s)" % gid, stroke="#aeb7a0", stroke_width=1.2)
        long, wide = p.size[2], p.size[0]
        n = max(int(long / 7), 1)
        arm = min(wide * 0.28, 4)
        for k in range(n):
            t = ((k + 0.5) / n - 0.5) * long
            tip = (p.pos[0] + ux * (t + 1.4), p.pos[2] + uz * (t + 1.4))
            a = (p.pos[0] + ux * (t - 1.2) + uz * arm, p.pos[2] + uz * (t - 1.2) - ux * arm)
            b = (p.pos[0] + ux * (t - 1.2) - uz * arm, p.pos[2] + uz * (t - 1.2) + ux * arm)
            pts = " ".join("%.1f,%.1f" % self.at(*q) for q in (a, tip, b))
            add(f"<polyline points='{pts}' fill='none' stroke='#f3f0e2' stroke-width='{max(self.s * 0.7, 1.4):.1f}' opacity='.85'/>")

    def text(self, x, z, s, size, colour=INK, weight=600, anchor="middle", dy=0, dx=0, spacing=0, op=1):
        a, b = self.at(x, z)
        add(f"<text x='{a + dx:.0f}' y='{b + dy:.0f}' {FONT} font-size='{size}' font-weight='{weight}' text-anchor='{anchor}' "
            f"fill='{colour}' stroke='#0c0f14' stroke-width='{max(size / 6, 3):.1f}' paint-order='stroke' stroke-linejoin='round' "
            f"letter-spacing='{spacing}' opacity='{op}'>{s}</text>")

    def draw(self, level, dim=1.0):
        mine = [p for p in parts if level_of(p) == level]
        mine.sort(key=lambda p: p.pos[1] + p.half[1])
        cid = "c%d" % len(out)
        add(f"<clipPath id='{cid}'><rect x='{self.x}' y='{self.y}' width='{self.w:.0f}' height='{self.h:.0f}'/></clipPath>")
        add(f"<g opacity='{dim}' clip-path='url(#{cid})'>")
        if level == "ground":     # floors that are just the ground
            for x0, x1, z0, z1 in ((-70, 70, -172, -90), (95, 135, -90, -62), (95, 135, -44, 40), (95, 104, -62, -44),
                                   (128, 135, -62, -44)):
                self.rect(x0, x1, z0, z1, fill="#343b41")
        for p in mine:
            top, low = p.pos[1] + p.half[1], p.pos[1] - p.half[1]
            tall = p.size[1]
            if p.cls == "WedgePart":
                self.ramp(p)
            elif "Water" in p.tags:
                self.shape(p, "#256b86")
            elif p.name.startswith("Lake_") and top < 0:
                continue
            elif p.tags & {"ZombieDoor", "ZombieWindow"}:
                continue
            elif "JumpPad" in p.tags:
                self.shape(p, BLUE, "#fff", 2)
            elif p.tags & {"ZombiePerk", "ZombieWallBuy", "ZombieCrate", "ZombiePower", "ZombieTrap"}:
                continue
            elif p.name.startswith("Cover_"):
                self.shape(p, "#4a4640", op=0.8)
            elif min(p.size[0], p.size[2]) <= 1.3 and max(p.size[0], p.size[2]) > 3 and tall > 1.5:
                rail = tall < 3.2
                self.shape(p, "#8d97a6" if rail else "#cfd5de", op=0.9)
            elif (max(p.size[0], p.size[2]) > 24 and "Boxcar" not in p.name) or "Pocket" in p.name or "Roof" in p.name and tall <= 1.2:
                self.shape(p, "#23272e" if "Pocket" in p.name else shade(top), "#1a1e25", 1)
            elif tall > 1.0:
                if p.name.startswith("Coal_Heap"):
                    self.shape(p, "#15171b", "#737b87", 1.5)
                else:
                    self.shape(p, "#7a6a56" if "Crate" in p.name or "Pallet" in p.name else "#2a2f37", "#98a1ae", 1.4)
        for p in mine:            # over the walls they are in
            if p.tags & {"ZombieDoor", "ZombieWindow"}:
                door = "ZombieDoor" in p.tags
                grow = 1.1 if door else 0.8
                w, d = max(p.half[0], grow), max(p.half[2], grow)
                self.rect(p.pos[0] - w, p.pos[0] + w, p.pos[2] - d, p.pos[2] + d,
                          fill=GOLD if door else RED, stroke="#0c0f14", stroke_width=1.5 if self.s > 3 else 0.8)
        add("</g>")

    def mark(self, x, z, colour, letter, size=13):
        a, b = self.at(x, z)
        add(f"<circle cx='{a:.0f}' cy='{b:.0f}' r='{size}' fill='{colour}' stroke='#0c0f14' stroke-width='3'/>")
        add(f"<text x='{a:.0f}' y='{b + size * .42:.0f}' {FONT} font-size='{size * 1.25:.0f}' font-weight='800' text-anchor='middle' fill='#0c0f14'>{letter}</text>")

    def flight(self, p, colour=BLUE, stop=None, bend=0.16):
        """A jump pad's flight, bowed to one side so two don't lie on each other."""
        land = p.world("Landing")
        a, b = self.at(p.pos[0], p.pos[2]), self.at(land[0], land[2])
        dx, dy = b[0] - a[0], b[1] - a[1]
        m = ((a[0] + b[0]) / 2 - dy * bend, (a[1] + b[1]) / 2 + dx * bend)
        add(f"<path d='M{a[0]:.0f},{a[1]:.0f} Q{m[0]:.0f},{m[1]:.0f} {b[0]:.0f},{b[1]:.0f}' fill='none' stroke='#0c0f14' stroke-width='7' opacity='.55'/>")
        add(f"<path d='M{a[0]:.0f},{a[1]:.0f} Q{m[0]:.0f},{m[1]:.0f} {b[0]:.0f},{b[1]:.0f}' fill='none' stroke='{colour}' stroke-width='3.5' "
            f"stroke-dasharray='11 7' marker-end='url(#arrow)'/>")


PERK = {"ironhide": ("Iron Hide", "#e5534b"), "rapidround": ("Rapid Round", "#f0a23a"), "quickhands": ("Quickhands", "#4fd07a"),
        "fleetfoot": ("Fleet Foot", "#55a8ff"), "thirdhand": ("Third Hand", "#b07cf0"), "secondwind": ("Second Wind", "#e8e8e8")}


def things(plan, level, size):
    """Perks, guns, crates, the power and doors' prices, with their names."""
    for p in parts:
        if level_of(p) != level and not ("ZombieTrap" in p.tags and level == "ground"):
            continue
        x, z = p.pos[0], p.pos[2]
        nx, nz, anchor, dx, dy = LABEL.get(p.name, (0, 0, "middle", 0, -size))
        if "ZombiePerk" in p.tags:
            name, colour = PERK[p.attrs["Perk"]]
            plan.mark(x, z, colour, "P", size * 0.62)
            plan.text(x + nx, z + nz, name, size, colour, anchor=anchor, dx=dx, dy=dy)
        elif "ZombieWallBuy" in p.tags:
            plan.mark(x, z, GOLD, "$", size * 0.62)
            gun = {"M1897_Trench_Gun": "Trench Gun", "glock": "Glock", "flintlock": "Flintlock", "ak47": "AK-47", "negev": "Negev", "hellock": "Hellock", "M-14": "M14"}
            plan.text(x + nx, z + nz, "%s %s" % (gun.get(p.attrs["Weapon"], p.attrs["Weapon"]), p.attrs["Cost"]), size, GOLD, anchor=anchor, dx=dx, dy=dy)
        elif "ZombieCrate" in p.tags:
            plan.mark(x, z, "#c99b63", "?", size * 0.62)
        elif "ZombieDoor" in p.tags:
            plan.text(x + nx, z + nz, str(p.attrs["Cost"]), size, "#fff", 800, anchor=anchor, dx=dx, dy=dy)


LABEL = {
    # Things on a wall's west or east side: the name into the room.
    "Perk_quickhands": (0, 0, "end", -18, 8), "Perk_secondwind": (0, 0, "end", -18, 8), "Perk_ironhide": (0, 0, "end", -18, 8),
    "Perk_rapidround": (0, 0, "end", -18, 8), "Perk_fleetfoot": (0, 0, "start", -4, -19), "Perk_thirdhand": (0, 0, "middle", 0, 34),
    "WallBuy_USP": (0, 0, "middle", 0, 33), "WallBuy_M4A1": (0, 0, "middle", 0, -18), "WallBuy_Glock": (0, 0, "middle", 0, -18),
    "WallBuy_Flintlock": (0, 0, "end", 8, -20), "WallBuy_AK47": (0, 0, "start", 18, 8), "WallBuy_Negev": (0, 0, "middle", 0, 34),
    "WallBuy_Hellock": (0, 0, "end", -18, 8), "WallBuy_M1911": (0, 0, "end", -18, 8), "WallBuy_M4A1_Under": (0, 0, "middle", 0, 34),
    "WallBuy_M14": (0, 0, "end", -14, 7), "WallBuy_RPG7": (0, 0, "middle", -30, 34), "WallBuy_Trench": (0, 0, "middle", -6, -14),
    "Door_Platform": (0, 0, "end", -14, 8), "Door_Yard": (0, 0, "start", 14, 8), "Door_PlatformHall": (0, 0, "end", -14, 8),
    "Door_YardHall": (0, 0, "start", 14, 8), "Door_Lake": (0, 0, "middle", 0, -14), "Door_Coalyard": (0, 0, "end", -14, 8),
    "Door_Hill": (0, 0, "start", 14, 8), "Door_UndercroftWest": (0, 0, "end", -10, 7), "Door_UndercroftEast": (0, 0, "end", -10, 7),
}

add(f"<svg xmlns='http://www.w3.org/2000/svg' width=\"{W}\" height=\"{H}\" viewBox='0 0 {W} {H}'>")
add(f"<defs><marker id='arrow' viewBox='0 0 10 10' refX='8' refY='5' markerWidth='5' markerHeight='5' orient='auto'><path d='M0,0 L10,5 L0,10 z' fill='{BLUE}'/></marker></defs>")
add(f"<rect width='{W}' height='{H}' fill='{PAPER}'/>")
add(f"<text x='40' y='74' {FONT} font-size='60' font-weight='800' letter-spacing='4' fill='{INK}'>THE DEPOT</text>")
add(f"<text x='440' y='72' {FONT} font-size='28' fill='#9aa5b5'>from above. North is up. Numbers in brackets are heights off the ground, in studs.</text>")

# ---- the ground ----
g = Plan(40, 104, 3.68, -214, -229, 229, 64)
g.frame("GROUND LEVEL", "and the Hill's and the Lake's terraces")
g.draw("under", 0.55)
g.draw("ground")
for name in ("Tipple_Deck", "Viaduct_Deck"):
    p = by[name]
    g.rect(p.pos[0] - p.half[0], p.pos[0] + p.half[0], p.pos[2] - p.half[2], p.pos[2] + p.half[2],
           fill="#51c0ff", fill_opacity="0.07", stroke=BLUE, stroke_width=2.5, stroke_dasharray="4 7")
things(g, "ground", 21)
for zone, x, z, note in (("GATEHOUSE", 0, 0, "you start here"), ("PLATFORM", -60, -9, ""), ("YARD", 72, -58, ""), ("ROUNDHOUSE", 0, -67, ""),
                         ("COALYARD", -153, -57, "[-12]"), ("HILL", 150, -42, ""), ("LAKE", -46, -104, "")):
    g.text(x, z, zone, 31, INK, 800, spacing=1.5)
    if note:
        g.text(x, z, note, 21, "#c4ccd8", 500, dy=26)
g.text(150, -74, "[8]", 26, "#d6e0c4", 700)
g.text(180, -12, "[18]", 26, "#d6e0c4", 700)
g.text(-20, -180, "[7]", 26, "#d6e0c4", 700)
g.text(-150, -38, "Tipple overhead", 20, BLUE, 600)
g.text(0, -156, "Viaduct overhead", 20, BLUE, 600)
t = by["TeleportPad_Depot"].pos
g.mark(t[0], t[2], BLUE, "T", 20)
g.text(t[0], t[2], "TELEPORTER", 22, BLUE, 700, dy=44)
mf = by["Mainframe_Depot"].pos
g.mark(mf[0], mf[2], BLUE, "M", 16)
g.text(mf[0], mf[2], "Mainframe", 21, BLUE, 700, dy=36)
pw = by["PowerSwitch"].pos
g.mark(pw[0], pw[2], "#fff16b", "!", 16)
g.text(pw[0], pw[2], "POWER", 22, "#fff16b", 700, dx=-24, dy=8, anchor="end")
g.text(39, -38, "trap", 19, "#9fd0ff", 600, dy=6)
for name, bend in (("JumpPad_Yard_Rooftops", 0.16), ("JumpPad_Hill_Viaduct", -0.08), ("JumpPad_Lake_Viaduct", 0.16)):
    g.flight(by[name], bend=bend)

# ---- up ----
u = Plan(1716, 104, 1.96, -202, -190, 208, 44)
u.frame("UP TOP", "jump pads only")
u.draw("ground", 0.16)
u.draw("up")
for zone, x, z, note in (("ROOFTOPS", 82, -34, "[13, 17]"), ("VIADUCT", 6, -174, "[26]"), ("TIPPLE", -152, 28, "[14]")):
    u.text(x, z, "%s %s" % (zone, note), 24, INK, 800, spacing=1)
things(u, "up", 17)
for p in parts:
    if "JumpPad" in p.tags and level_of(p) == "up":
        u.flight(p, bend=-0.14)

# ---- under ----
b = Plan(1716, 104 + 234 * 1.96 + 20, 1.96, -214, -134, 196, 54)
b.frame("BELOW", "the coal pit and the Undercroft [-12]")
b.draw("ground", 0.12)
b.draw("under")
things(b, "under", 17)
b.text(0, -84, "UNDERCROFT", 24, INK, 800, spacing=1, anchor="start", dx=30)
b.text(-152, -56, "COAL PIT", 24, INK, 800, spacing=1)
b.flight(by["JumpPad_Coalyard_Tipple"], bend=0.12)
b.text(-184, 24, "up to the Tipple", 17, BLUE, 600, anchor="start", dx=16, dy=-14)

# ---- the teleporter's room ----
rx, ry = 1716, 104 + (234 + 188) * 1.96 + 40
add(f"<rect x='{rx}' y='{ry:.0f}' width='804' height='{1322 - ry:.0f}' fill='{PANEL}' stroke='#2b3442' stroke-width='2'/>")
add(f"<text x='{rx + 18}' y='{ry + 40:.0f}' {FONT} font-size='32' font-weight='700' letter-spacing='2' fill='{INK}'>TELEPORTER ROOM</text>")
for i, line in enumerate(("The only place to upgrade a gun.", "1. Turn the power on.", "2. Use the pad in the Roundhouse.",
                          "3. Reach the mainframe in 40 seconds.", "4. Go back and ride from the pad.", "You get 35 seconds there.")):
    add(f"<text x='{rx + 18}' y='{ry + 84 + i * 34:.0f}' {FONT} font-size='22' fill='#b9c2cf'>{line}</text>")
room = Plan(rx + 500, ry + 18, 6.2, 438, -62, 482, -18)
room.s = (1322 - ry - 36) / 44
room.x = rx + 788 - 44 * room.s
room.rect(440, 480, -60, -20, fill="#2a3242", stroke="#cfd5de", stroke_width=5)
room.rect(450, 470, -59.5, -51, fill="#3c4658", stroke="#6f7b8d", stroke_width=1.5)
for n in ("Bonus_Coil1", "Bonus_Coil2"):
    room.shape(by[n], BLUE)
room.shape(by["Upgrader"], "#c9a2ff", "#fff", 2)
room.text(460, -44, "UPGRADER 5000", 24, "#d9bfff", 700)
for n in ("TeleportDest_Depot1", "TeleportDest_Depot2"):
    room.shape(by[n], BLUE, "#fff", 2, 0.8)
room.text(460, -24, "you arrive here", 20, BLUE, 600)

# ---- the key ----
ky = 104 + 293 * 3.68 + 38
x = 40
key = [("door", GOLD, "Door, with its price"), ("bar", RED, "Barricaded window"), ("ramp", "", "Ramp, pointing up"), ("pad", BLUE, "Jump pad and where it lands"),
       ("P", "#4fd07a", "Perk"), ("$", GOLD, "Gun on a wall"), ("?", "#c99b63", "Mystery crate spot")]
for kind, colour, words in key:
    if kind == "ramp":
        add(f"<polyline points='{x + 4},{ky + 7} {x + 16},{ky - 7} {x + 28},{ky + 7}' fill='none' stroke='{INK}' stroke-width='4'/>")
    elif kind in ("door", "bar", "pad"):
        w = 26 if kind == "pad" else 30
        hh = 26 if kind == "pad" else 9
        add(f"<rect x='{x}' y='{ky - hh / 2}' width='{w}' height='{hh}' fill='{colour}'/>")
    else:
        add(f"<circle cx='{x + 14}' cy='{ky}' r='14' fill='{colour}'/><text x='{x + 14}' y='{ky + 7}' {FONT} font-size='19' font-weight='800' text-anchor='middle' fill='#0c0f14'>{kind}</text>")
    add(f"<text x='{x + 40}' y='{ky + 8}' {FONT} font-size='23' fill='{INK}'>{words}</text>")
    x += 40 + len(words) * 10.4 + 26
steps = [("Coalyard pit, Undercroft", -12), ("Ground", 0), ("Lake shore, Hill terrace", 8), ("Low roofs, Tipple", 14), ("Hill top, Roundhouse roof", 18), ("Viaduct", 26)]
x = 40
for words, y in steps:
    add(f"<rect x='{x}' y='{ky + 40}' width='34' height='24' fill='{shade(y)}' stroke='#8a94a3'/>")
    add(f"<text x='{x + 44}' y='{ky + 59}' {FONT} font-size='22' fill='#b9c2cf'>{words}  [{y}]</text>")
    x += 44 + (len(words) + 6) * 9.2 + 18
add("</svg>")
print("\n".join(out))
