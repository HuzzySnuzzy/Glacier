#!/usr/bin/env python3
"""Builds the Zombies pack's test map, Zombies_Depot, from this one script:

    python3 tools/build_depot.py

writes src/ServerStorage/Packs/Zombies/Maps/Zombies_Depot.model.json. Change
the layout here and run it again rather than editing the JSON by hand.

THE DEPOT, a rail freight depot at night, north up (-Z). On the ground:

                          +---- THE LAKE ----+
                          | terrace: MAINFRAME|      (a raised far shore)
                          |   pond, dock      |
    +--COALYARD--+        +------[door]-------+
    | apron      |        |                   |         +---- THE HILL ----+
    |  ramps     | PLATFORM   ROUNDHOUSE      |  YARD   | apron, terrace,  |
    |  down to  [door] W   [door] TELEPORTER [door]  E [door] ramps up to  |
    |  the pit   | wing   |                   |  wing   | the top (POWER)  |
    +------------+       [door]  GATEHOUSE  [door]      +------------------+
          |[door]              (the start)                    [door]|
          +========== THE UNDERCROFT, under it all: tunnels ========+

and up above, WHERE ONLY A JUMP PAD GOES (each pad's Opens names the zone):

    THE COAL TIPPLE   a loading house on legs over the coal pit
    THE ROOFTOPS      over the Platform, the Roundhouse and the Gatehouse
    THE VIADUCT       a broken railway bridge across the lake

    Yard -> Rooftops <-> Tipple <-> Coalyard      Hill -> Viaduct <- Lake
            Rooftops -> Yard, Viaduct -> Rooftops, Viaduct -> Lake

THE UPGRADER is in the teleporter's room, off the map: linking the pad to
the mainframe and going is the only way to it.

LEVELS: everything is laid out from the floor it stands on (`with
level(-12):`), and tools/check_depot.py walks the result -- every door,
ramp, pad, barricade and buyable reached, nothing above reached on foot.
Run it after a change:

    python3 tools/build_depot.py && python3 tools/check_depot.py

Every window has its zombie spawn out of sight behind a cover wall, with a
dirt path round it. Every piece is a plain box (or a ramp's wedge) to swap
for your own models.
"""
import contextlib
import json
import math
import os

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
OUT = os.path.join(ROOT, "src", "ServerStorage", "Packs", "Zombies", "Maps", "Zombies_Depot.model.json")

IDENT = [[1, 0, 0], [0, 1, 0], [0, 0, 1]]
parts = []
FLOOR = [0.0]   # the height everything is laid out from now (level)


@contextlib.contextmanager
def level(y):
    """Everything built inside is `y` studs up (down, below 0): a floor's top
    is 0 to what stands on it, whichever floor it is."""
    FLOOR.append(FLOOR[-1] + y)
    try:
        yield
    finally:
        FLOOR.pop()


def rgb(r, g, b):
    return [round(r / 255, 4), round(g / 255, 4), round(b / 255, 4)]


def num(v):
    v = round(float(v), 3)
    return int(v) if v == int(v) else v


def part(name, pos, size, color, material, tags=None, attrs=None, children=None, ori=None, cls="Part", **props):
    pos = (pos[0], pos[1] + FLOOR[-1], pos[2])
    p = {
        "Anchored": True,
        "Size": [num(v) for v in size],
        "CFrame": {"CFrame": {"position": [num(v) for v in pos], "orientation": ori or IDENT}},
        "Color": color,
        "Material": material,
        "TopSurface": "Smooth",
        "BottomSurface": "Smooth",
    }
    p.update(props)
    if tags:
        p["Tags"] = {"Tags": list(tags)}
    node = {"name": name, "className": cls, "properties": p}
    if attrs:
        node["attributes"] = attrs
    if children:
        node["children"] = children
    parts.append(node)
    return node


def sign(face, text, pps, color=(1, 1, 1), name="Sign"):
    return {
        "name": name, "className": "SurfaceGui",
        "properties": {"Face": face, "SizingMode": "PixelsPerStud", "PixelsPerStud": pps, "LightInfluence": 0},
        "children": [{
            "name": "Text", "className": "TextLabel",
            "properties": {
                "Size": {"UDim2": [[1, 0], [1, 0]]}, "BackgroundTransparency": 1, "Text": text,
                "TextScaled": True, "Font": "GothamBold", "TextColor3": list(color), "TextStrokeTransparency": 0.4,
            },
        }],
    }


def attachment(name, pos, ori=None):
    """An Attachment at `pos` in its part; its yellow arrow (X) along ori's X."""
    return {"name": name, "className": "Attachment",
            "properties": {"CFrame": {"CFrame": {"position": [num(v) for v in pos], "orientation": ori or IDENT}}}}


def point_light(brightness, rng, color, enabled=True):
    p = {"Brightness": brightness, "Range": rng, "Color": color, "Shadows": True}
    if not enabled:
        p["Enabled"] = False
    return {"name": "Light", "className": "PointLight", "properties": p}


def spot_light(enabled=True):
    p = {"Brightness": 3, "Range": 60, "Angle": 80, "Face": "Bottom", "Color": [0.902, 0.9412, 1.0], "Shadows": True}
    if not enabled:
        p["Enabled"] = False
    return {"name": "Light", "className": "SpotLight", "properties": p}


def yaw_to(dx, dz):
    """Orientation whose local Z runs along (dx, dz) on the ground."""
    n = math.hypot(dx, dz)
    dx, dz = dx / n, dz / n
    return [[round(dz, 6), 0, round(dx, 6)], [0, 1, 0], [round(-dx, 6), 0, round(dz, 6)]]


# --------------------------------------------------------------------------
# Colours and materials
# --------------------------------------------------------------------------
CONCRETE = rgb(118, 112, 104)
BRICK = rgb(112, 74, 62)
FENCE = rgb(92, 84, 70)
DOOR = [0.2745, 0.2902, 0.3137]
WINDOW = [0.3529, 0.2745, 0.1961]
SPAWN = [0.4706, 0.0784, 0.0784]
COVER = [0.35, 0.33, 0.3]
PATH = [0.36, 0.27, 0.18]
GROUND = [0.2039, 0.2196, 0.1725]
MUD = [0.2706, 0.2353, 0.1765]
WOOD = [0.3922, 0.2902, 0.1961]
CRATE = [0.4706, 0.3373, 0.2039]
METAL = [0.3529, 0.3725, 0.3922]
POLE = [0.2353, 0.2353, 0.2353]
LAMP_WARM = [1.0, 0.902, 0.7059]
LIGHT_WARM = [1.0, 0.8392, 0.6275]
LAMP_YARD = [1.0, 0.8627, 0.5882]
LIGHT_YARD = [1.0, 0.7843, 0.549]
TELE_BLUE = [0.4706, 0.7843, 1.0]
PAD_BLUE = [0.3176, 0.7529, 1.0]
COAL = [0.09, 0.09, 0.1]
EARTH = [0.2235, 0.1961, 0.1569]
GRASS = [0.1725, 0.2157, 0.1451]
BRIDGE = [0.3333, 0.2745, 0.2431]
NPC_CLIP = [0.92, 0.92, 0.92]
PLAYER_CLIP = [0.5098, 0.5882, 1.0]

INVISIBLE = {"Transparency": 1, "CastShadow": False}
DECOR = {"CanCollide": False, "CanQuery": False, "CanTouch": False, "CastShadow": False}


def npc_clip(name, pos, size):
    part("NPCClip_" + name, pos, size, NPC_CLIP, "SmoothPlastic", tags=["NPCClip"], **INVISIBLE)


def player_clip(name, pos, size):
    part("PlayerOnlyClip_" + name, pos, size, PLAYER_CLIP, "SmoothPlastic", tags=["PlayerOnlyClip"], **INVISIBLE)


# --------------------------------------------------------------------------
# Walls with gaps: windows (0..7 high), doors (0..9 high)
# --------------------------------------------------------------------------
def wall(name, axis, fixed, a0, a1, height, gaps, color=CONCRETE, material="Concrete", thick=1.0):
    """A wall along X (axis "x", at z = fixed) or along Z (axis "z", at x =
    fixed) from a0 to a1, `height` tall, with gaps (centre, width, top[,
    bottom]): the wall stops either side of each gap, goes on above it from
    `top`, and below it up to `bottom` (a window's sill)."""
    n = [0]

    def seg(lo, hi, y0, y1):
        n[0] += 1
        mid, length = (lo + hi) / 2, hi - lo
        if axis == "x":
            pos, size = (mid, (y0 + y1) / 2, fixed), (length, y1 - y0, thick)
        else:
            pos, size = (fixed, (y0 + y1) / 2, mid), (thick, y1 - y0, length)
        part("%s_%d" % (name, n[0]), pos, size, color, material)

    cur = a0
    for gap in sorted(gaps):
        centre, width, top = gap[0], gap[1], gap[2]
        bottom = gap[3] if len(gap) > 3 else 0
        lo, hi = centre - width / 2, centre + width / 2
        if lo > cur + 0.01:
            seg(cur, lo, 0, height)
        if bottom > 0:
            seg(lo, hi, 0, bottom)
        if top < height:
            seg(lo, hi, top, height)
        cur = hi
    if a1 > cur + 0.01:
        seg(cur, a1, 0, height)


# A window: a waist-high sill (the zombies climb over it), 5 studs of gap.
WIN_W, WIN_SILL, WIN_TOP = 6, 2.5, 7.5
DOOR_W, DOOR_TOP = 8, 9


def window(name, axis, fixed, at, zone, out):
    """A ZombieWindow in a wall (see wall()), and its zombie spawn `out`
    (+1/-1 along the wall's normal) 16 studs away, hidden behind a cover
    wall, with a dirt path round the cover to the window."""
    mid, tall = (WIN_SILL + WIN_TOP) / 2, WIN_TOP - WIN_SILL
    if axis == "x":
        pos, size, normal, along = (at, mid, fixed), (WIN_W, tall, 1.2), (0, out), (1, 0)
    else:
        pos, size, normal, along = (fixed, mid, at), (1.2, tall, WIN_W), (out, 0), (0, 1)
    wname = "Window_" + name
    part(wname, pos, size, WINDOW, "WoodPlanks", tags=["ZombieWindow", "PlayerClip"], attrs={"Boards": 6, "Zone": zone, "PlayerClip": True},
         Transparency=0.6)
    wx, wz = pos[0], pos[2]
    sx, sz = wx + normal[0] * 16, wz + normal[1] * 16
    part("ZSpawn_" + name, (sx, 0.5, sz), (4, 1, 4), SPAWN, "Neon", tags=["ZombieSpawn"],
         attrs={"Zone": zone, "Window": wname}, CanCollide=False, Transparency=0.5)
    # The cover: 4.5 studs in front of the spawn, across the way to the window.
    cx, cz = sx - normal[0] * 4.5, sz - normal[1] * 4.5
    csize = (10, 9, 1.2) if axis == "x" else (1.2, 9, 10)
    part("Cover_" + name, (cx, 4.5, cz), csize, COVER, "Concrete")
    # The path: spawn -> round the cover's end -> just outside the window.
    bx, bz = cx + along[0] * 6.5, cz + along[1] * 6.5
    ox, oz = wx + normal[0] * 3.1, wz + normal[1] * 3.1
    for i, (a, b) in enumerate((((sx, sz), (bx, bz)), ((bx, bz), (ox, oz))), start=1):
        dx, dz = b[0] - a[0], b[1] - a[1]
        length = math.hypot(dx, dz)
        part("Path_%s_%d" % (name, i), ((a[0] + b[0]) / 2, 0.04, (a[1] + b[1]) / 2), (3.5, 0.06, length),
             PATH, "Ground", ori=yaw_to(dx, dz), **DECOR)
    return (fixed, at) if axis == "z" else (at, fixed)


def pocket(name, axis, fixed, at, out, height, thick=1.0, lo=7.0, hi=10.0, color=CONCRETE, material="Concrete",
           floor=True):
    """The space outside a window that is not at ground level, for its zombies
    to come from: a floor (`thick` deep), and walls round the spawn, its
    cover and the way past it -- an alcove off a tunnel, a deck off a roof."""
    deep = 21.0
    mid = (hi - lo) / 2

    def box(what, along, depth, y, size_along, size_depth, size_y):
        a, d = at + along, fixed + out * depth
        if axis == "x":
            pos, size = (a, y, d), (size_along, size_y, size_depth)
        else:
            pos, size = (d, y, a), (size_depth, size_y, size_along)
        part("Pocket_%s_%s" % (name, what), pos, size, color, material)

    if floor:
        box("Floor", mid, deep / 2 + 0.25, -thick / 2, lo + hi + 1, deep + 0.5, thick)
    box("Back", mid, deep, height / 2, lo + hi + 1, 1, height)
    box("Side1", -lo, deep / 2, height / 2, 1, deep - 1, height)
    box("Side2", hi, deep / 2, height / 2, 1, deep - 1, height)


def ramp(name, x0, x1, z0, z1, rise, up, color=CONCRETE, material="Concrete"):
    """A walkable slope over the rectangle, from this level up `rise` studs,
    uphill to `up` ("+x", "-x", "+z", "-z"): a wedge tagged `slope`, which
    the engine's ClipBrush gives a flush brush to walk on (movement ignores
    wedges). Boxes hidden inside it keep its sides solid."""
    dx, dz = {"+x": (1, 0), "-x": (-1, 0), "+z": (0, 1), "-z": (0, -1)}[up]
    cx, cz = (x0 + x1) / 2, (z0 + z1) / 2
    along, across = (x1 - x0, z1 - z0) if dx else (z1 - z0, x1 - x0)
    part("Ramp_" + name, (cx, rise / 2, cz), (across, rise, along), color, material, tags=["slope"],
         ori=yaw_to(dx, dz), cls="WedgePart")
    steps = max(int(math.ceil(rise / 1.5)), 2)
    for k in range(1, steps):
        h = rise * k / steps - 0.1
        off = along * ((k + 0.5) / steps - 0.5)
        size = (along / steps, h, across - 0.2) if dx else (across - 0.2, h, along / steps)
        part("RampFill_%s_%d" % (name, k), (cx + dx * off, h / 2, cz + dz * off), size, color, material, CastShadow=False)


def lean(name, foot, width, length, deg, color, material, thick=0.6):
    """A sheet stood on its edge at `foot` and leant back to the south, `deg`
    up: a plain box, tilted, so it is solid as it looks."""
    a = math.radians(deg)
    c, s = math.cos(a), math.sin(a)
    x, y, z = foot
    part(name, (x, y + s * length / 2 - c * thick / 2, z + c * length / 2 + s * thick / 2), (width, thick, length), color, material,
         ori=[[1, 0, 0], [0, round(c, 6), round(s, 6)], [0, round(-s, 6), round(c, 6)]])


def jump_pad(name, at, land, opens, says, rise=12.0, time=2.0):
    """A jump pad on the floor at `at`, to the floor at `land` (both x, y, z:
    heights off the ground, not this level): an arc `rise` studs over the
    higher end. `opens`: the zone it lands in. `says`: written on it."""
    y0, y1 = at[1] + 0.5, land[1] + 0.35
    peak = max(y0, y1) + rise
    bend = (peak - (y0 + y1) / 8) * 4 / 3    # a cubic's top, with both handles level
    cy = at[1] + 0.25
    below = FLOOR[-1]                        # (part() adds it: these are off the ground)

    def local(k, y):
        return ((land[0] - at[0]) * k, y - cy, (land[2] - at[2]) * k)

    part("JumpPad_" + name, (at[0], cy - below, at[2]), (6, 0.5, 6), PAD_BLUE, "Neon", tags=["JumpPad"],
         attrs={"Who": "Both", "Time": time, "Charge": 0, "ActiveFor": 0, "Cooldown": 0.5, "Opens": opens},
         children=[attachment("Curve1", local(0.12, bend)), attachment("Curve2", local(0.88, bend)),
                   attachment("Landing", local(1, y1)), sign("Top", says, 24, (0.03, 0.08, 0.14)),
                   point_light(1.2, 16, PAD_BLUE)])


def dig_spawn(name, x, z, zone):
    """A spawn whose zombies dig up out of the ground here, in view, and come
    straight for you (no window): open ground players can stand on."""
    part("ZDig_" + name, (x, 0.5, z), (4, 1, 4), SPAWN, "Neon", tags=["ZombieSpawn"],
         attrs={"Zone": zone, "Dig": True}, CanCollide=False, Transparency=1)


def door(name, axis, fixed, at, cost, opens):
    if axis == "x":
        pos, size, faces = (at, 4.5, fixed), (DOOR_W, DOOR_TOP, 1), ("Front", "Back")
    else:
        pos, size, faces = (fixed, 4.5, at), (1, DOOR_TOP, DOOR_W), ("Left", "Right")
    part("Door_" + name, pos, size, DOOR, "DiamondPlate", tags=["ZombieDoor"],
         attrs={"Cost": cost, "Opens": opens},
         children=[sign(faces[0], str(cost), 20), sign(faces[1], str(cost), 20, name="Sign2")])


def wall_buy(name, weapon, cost, pos, face, label=None):
    """A gun on a wall; `face` is the side that looks into the room."""
    size = (0.2, 2.2, 5) if face in ("Left", "Right") else (5, 2.2, 0.2)
    part("WallBuy_" + name, pos, size, [0.1569, 0.1569, 0.1725], "SmoothPlastic", tags=["ZombieWallBuy"],
         attrs={"Weapon": weapon, "Cost": cost},
         children=[sign(face, "%s\n%d" % (label or weapon, cost), 40, (1, 0.85, 0.35))])


CARD_ICE = [0.4706, 0.8235, 1.0]
PERKS = {
    "ironhide": ("IRON HIDE", [0.7451, 0.1176, 0.1176]),
    "rapidround": ("RAPID ROUND", [0.9216, 0.6275, 0.1176]),
    "quickhands": ("QUICKHANDS", [0.1961, 0.7059, 0.3137]),
    "fleetfoot": ("FLEET FOOT", [0.2353, 0.5882, 0.9412]),
    "thirdhand": ("THIRD HAND", [0.549, 0.3137, 0.8235]),
    "secondwind": ("SECOND WIND", [0.8627, 0.8627, 0.8627]),
}


def perk(perk_id, pos, face):
    label, color = PERKS[perk_id]
    size = (3, 7, 4) if face in ("Left", "Right") else (4, 7, 3)
    part("Perk_" + perk_id, pos, size, color, "SmoothPlastic", tags=["ZombiePerk"], attrs={"Perk": perk_id},
         children=[sign(face, label, 30)])


def card_machine(name, pos, face):
    """A card machine; its screen and the card are drawn on `face` in the game."""
    size = (3, 7, 4) if face in ("Left", "Right") else (4, 7, 3)
    part("CardMachine_" + name, pos, size, [0.0667, 0.1098, 0.1686], "Metal", tags=["ZombieCardMachine"], attrs={"Face": face},
         children=[sign(face, "CARDS", 30, CARD_ICE), point_light(0.8, 13, CARD_ICE)])
    part("CardMachine_%sTrim" % name, (pos[0], pos[1] + 3.6, pos[2]), (size[0] + 0.2, 0.2, size[2] + 0.2), CARD_ICE, "Neon", **DECOR)


def crate(name, pos, along_x, start=False):
    size = (4.5, 2.5, 2) if along_x else (2, 2.5, 4.5)
    part("Crate_" + name, pos, size, CRATE, "WoodPlanks", tags=["ZombieCrate"],
         attrs={"Start": True} if start else None)


def ceiling_lamp(name, pos, size, on_with_power, brightness=1.4, rng=30):
    tags = ["ZombieLight", "LightGlare"] if on_with_power else ["LightGlare"]
    part(name, pos, size, LAMP_WARM, "Neon", tags=tags, attrs={"FlareStyle": "soft"},
         children=[point_light(brightness, rng, LIGHT_WARM, enabled=not on_with_power)],
         CanCollide=False, CastShadow=False)


def lamp_post(name, x, z):
    part(name + "Pole", (x, 5.5, z), (1, 11, 1), POLE, "Metal", CastShadow=False)
    part(name, (x, 11.2, z), (3, 0.5, 3), LAMP_YARD, "Neon", tags=["LightGlare"],
         children=[point_light(0.9, 42, LIGHT_YARD)], CanCollide=False, CastShadow=False)


def floodlight(name, pos):
    part(name, pos, (2, 1, 2), [0.7843, 0.7843, 0.7843], "SmoothPlastic",
         tags=["ZombieLight", "LightGlare", "LensFlare"], children=[spot_light(enabled=False)],
         CanCollide=False, CastShadow=False)


def clip_wall(name, axis, fixed, a0, a1, y0, y1):
    """A player-only wall: nobody jumps off there."""
    mid, length = (a0 + a1) / 2, a1 - a0
    if axis == "x":
        player_clip(name, (mid, (y0 + y1) / 2, fixed), (length, y1 - y0, 1))
    else:
        player_clip(name, (fixed, (y0 + y1) / 2, mid), (1, y1 - y0, length))


def look_at(pos, at):
    """Orientation of a part at `pos` whose front (-Z) looks at `at`."""
    back = [pos[i] - at[i] for i in range(3)]
    n = math.sqrt(sum(v * v for v in back))
    b = [v / n for v in back]
    n = math.hypot(b[0], b[2])
    rt = [b[2] / n, 0.0, -b[0] / n]
    up = [b[1] * rt[2] - b[2] * rt[1], b[2] * rt[0] - b[0] * rt[2], b[0] * rt[1] - b[1] * rt[0]]
    return [[round(rt[i], 6), round(up[i], 6), round(b[i], 6)] for i in range(3)]


def bounds(name, x0, x1, z0, z1):
    """Player-only clip walls over a fenced area's fence lines, 10..60
    studs, and a lid: nobody jumps or climbs out."""
    w, d = x1 - x0, z1 - z0
    cx, cz = (x0 + x1) / 2, (z0 + z1) / 2
    player_clip(name + "Bounds_North", (cx, 35, z0), (w + 1, 50, 1))
    player_clip(name + "Bounds_South", (cx, 35, z1), (w + 1, 50, 1))
    player_clip(name + "Bounds_West", (x0, 35, cz), (1, 50, d + 1))
    player_clip(name + "Bounds_East", (x1, 35, cz), (1, 50, d + 1))
    player_clip(name + "Bounds_Lid", (cx, 60.5, cz), (w + 1, 1, d + 1))


def fence(name, axis, fixed, a0, a1, windows=(), doors=(), height=10):
    """An open area's edge: a wall of old sheet metal."""
    wall(name, axis, fixed, a0, a1, height,
         [(w, WIN_W, WIN_TOP, WIN_SILL) for w in windows] + [(d, DOOR_W, DOOR_TOP) for d in doors],
         FENCE, "CorrodedMetal")


def rail(name, axis, fixed, a0, a1):
    """A low rail along a drop: something to stop at, not to be shut in by."""
    mid, length = (a0 + a1) / 2, a1 - a0
    size = (length, 2.6, 0.5) if axis == "x" else (0.5, 2.6, length)
    pos = (mid, 1.3, fixed) if axis == "x" else (fixed, 1.3, mid)
    part("Rail_" + name, pos, size, METAL, "CorrodedMetal")


def box(name, x0, x1, z0, z1, y0, y1, color, material, **props):
    """A box by its sides."""
    part(name, ((x0 + x1) / 2, (y0 + y1) / 2, (z0 + z1) / 2), (x1 - x0, y1 - y0, z1 - z0), color, material, **props)


def slab(name, x0, x1, z0, z1, holes, color, material):
    """The ground, its top at 0, 1 thick, with rectangular holes (x0, x1,
    z0, z1) in it: strips along Z, each cut along X."""
    cuts = sorted({z0, z1} | {z for h in holes for z in h[2:] if z0 < z < z1})
    n = 0
    for za, zb in zip(cuts, cuts[1:]):
        x = x0
        across = sorted(h for h in holes if h[2] < zb and h[3] > za)
        for h in across + [(x1, x1, 0, 0)]:
            if h[0] > x:
                n += 1
                box("%s_%d" % (name, n), x, h[0], za, zb, -1, 0, color, material)
            x = max(x, h[1])


def high_window(name, axis, fixed, at, zone, out, thick=1.0, posts=None):
    """A window up on a roof or a deck: a piece of wall for it to be in,
    and its zombies' own deck behind (pocket), on `posts` this tall."""
    wall("Gable_" + name, axis, fixed, at - 7.5, at + 10.5, 9, [(at, WIN_W, WIN_TOP, WIN_SILL)], FENCE, "CorrodedMetal")
    window(name, axis, fixed, at, zone, out)
    pocket(name, axis, fixed, at, out, 9.5, thick=thick, color=FENCE, material="CorrodedMetal")
    if posts:
        for i, along in enumerate((at - 6, at + 9), start=1):
            d = fixed + out * 19.5
            pos = (along, -thick - posts / 2, d) if axis == "x" else (d, -thick - posts / 2, along)
            part("Post_%s_%d" % (name, i), pos, (1, posts, 1), POLE, "Metal")


# ==========================================================================
# THE GROUND, with the pond's hole, the coal pit's and the tunnel ramp's. It
# is the roof of everything under it, too (the Undercroft, the pit's alcoves).
# ==========================================================================
PIT = -12                                        # the coal pit's floor, and the Undercroft's
PX0, PX1, PZ0, PZ1 = -18, 18, -134.5, -101.5     # the pond's banks, outside
slab("Ground", -222, 234, -234, 66,
     [(PX0, PX1, PZ0, PZ1), (-190, -112, -80, 30), (104, 128, -62, -44)], GROUND, "Ground")

# ==========================================================================
# THE WALL LINES shared between rooms
#   x = -30 : Roundhouse | Platform | Gatehouse (west)    z -90 .. 20
#   x =  30 : Roundhouse | Yard     | Gatehouse (east)    z -90 .. 20
#   z = -20 : Gatehouse | Roundhouse                       x -30 .. 30
# The Roundhouse's are 16 high; the Gatehouse's 12, so its roof runs on
# into the Platform's (the Rooftops).
# ==========================================================================
for side, x in (("West", -30), ("East", 30)):
    wall("Wall_" + side, "z", x, -90, -20, 16, [(-80, WIN_W, WIN_TOP, WIN_SILL), (-45, DOOR_W, DOOR_TOP)])
    wall("Wall_Gate" + side, "z", x, -20, 20, 12, [(-4, DOOR_W, DOOR_TOP), (15, WIN_W, WIN_TOP, WIN_SILL)])
wall("Wall_GateHall", "x", -20, -30, 30, 16, [])

# ==========================================================================
# THE GATEHOUSE: the start. Big, four windows, a door each way.
# ==========================================================================
part("Gate_Floor", (0, -0.45, 0), (60, 1, 40), [0.3765, 0.3608, 0.3373], "Concrete")
part("Gate_Roof", (0, 12.5, 0), (61, 1, 41), [0.3137, 0.3059, 0.2902], "Concrete")
wall("Gate_South", "x", 20, -30, 30, 12, [(-14, WIN_W, WIN_TOP, WIN_SILL), (14, WIN_W, WIN_TOP, WIN_SILL)])
window("GateSouth_1", "x", 20, -14, "Start", 1)
window("GateSouth_2", "x", 20, 14, "Start", 1)
window("GateWest", "z", -30, 15, "Start", -1)
window("GateEast", "z", 30, 15, "Start", 1)
door("Platform", "z", -30, -4, 750, "Platform, Start")
door("Yard", "z", 30, -4, 750, "Yard, Start")
for i, (x, z) in enumerate(((-8, -4), (8, -4), (-8, 6), (8, 6)), start=1):
    part("PlayerSpawn%d" % i, (x, 0.5, z), (4, 1, 4), [0.8627, 0.4706, 0.1569], "Concrete", tags=["spawn_any"])
wall_buy("USP", "USP", 500, (-12, 4.5, -19.35), "Back")
wall_buy("M4A1", "M4A1", 1200, (0, 4.5, 19.35), "Front")
crate("Start", (14, 1.25, -18.5), True, start=True)
card_machine("Start", (28, 3.5, -14), "Left")
part("Gate_Desk1", (-16, 1.5, 9), (6, 3, 3), [0.4314, 0.3137, 0.2157], "Wood")
part("Gate_Desk2", (16, 1.5, 9), (6, 3, 3), [0.4314, 0.3137, 0.2157], "Wood")
part("Gate_Counter", (0, 1.75, -8), (10, 3.5, 2), [0.3529, 0.3333, 0.3137], "Wood")
part("Gate_Cabinet", (-28.5, 3, -15), (2, 6, 4), METAL, "Metal")
for i, (x, z) in enumerate(((-12, -8), (12, -8), (-12, 9), (12, 9)), start=1):
    ceiling_lamp("Gate_Lamp%d" % i, (x, 11.7, z), (6, 0.3, 1.2), False)

# ==========================================================================
# THE PLATFORM: the west wing. A boxcar on the loading lane with room to
# run round it; two perks, two guns. West, the door out to the Coalyard.
# ==========================================================================
part("Platform_Floor", (-60, -0.45, -30), (60, 1, 80), [0.3294, 0.3176, 0.302], "Concrete")
part("Platform_Roof", (-60.5, 12.5, -30), (60, 1, 81), [0.3137, 0.3059, 0.2902], "Concrete")
wall("Platform_North", "x", -70, -90, -30, 12, [(-84, WIN_W, WIN_TOP, WIN_SILL), (-60, WIN_W, WIN_TOP, WIN_SILL)])
wall("Platform_West", "z", -90, -70, 10, 12, [(-30, DOOR_W, DOOR_TOP)])
wall("Platform_South", "x", 10, -90, -30, 12, [(-84, WIN_W, WIN_TOP, WIN_SILL), (-60, WIN_W, WIN_TOP, WIN_SILL)])
window("PlatformNorth_1", "x", -70, -60, "Platform", -1)
window("PlatformNorth_2", "x", -70, -84, "Platform", -1)
window("PlatformSouth_1", "x", 10, -60, "Platform", 1)
window("PlatformSouth_2", "x", 10, -84, "Platform", 1)
door("Coalyard", "z", -90, -30, 1000, "Coalyard, Platform")
part("Platform_Boxcar", (-71, 4.5, -35), (10, 9, 30), [0.4196, 0.2, 0.149], "Metal")
npc_clip("Boxcar", (-71, 4.5, -35), (12, 9, 32))
part("Platform_EdgeLine", (-65.6, 0.08, -35), (0.4, 0.06, 40), [0.9, 0.75, 0.15], "SmoothPlastic", **DECOR)
part("Platform_Pallets", (-48, 0.75, -60), (6, 1.5, 6), [0.5098, 0.3922, 0.2353], "WoodPlanks")
npc_clip("PlatformPallets", (-48, 2, -60), (8, 4, 8))
perk("quickhands", (-32, 3.5, -60), "Left")
perk("secondwind", (-32, 3.5, -28), "Left")
wall_buy("Glock", "glock", 400, (-45, 4.5, 9.35), "Front")
wall_buy("Flintlock", "flintlock", 800, (-45, 4.5, -69.35), "Back")
wall_buy("TripMines", "TripMines", 1000, (-89.35, 4.5, -52), "Right", label="Trip Mines")
crate("Platform", (-36, 1.25, 8.5), True)
ceiling_lamp("Platform_Lamp1", (-48, 11.7, -50), (6, 0.3, 1.2), False)
ceiling_lamp("Platform_Lamp2", (-48, 11.7, -15), (6, 0.3, 1.2), False)
ceiling_lamp("Platform_Lamp3", (-82, 11.7, -55), (1.2, 0.3, 6), True)
ceiling_lamp("Platform_Lamp4", (-82, 11.7, -15), (1.2, 0.3, 6), True)

# ==========================================================================
# THE YARD: the east wing, open air in a fence. The truck, a container,
# the trap on the lane to the Roundhouse, a jump pad up to the Rooftops.
# East, the door out to the Hill (and the power).
# ==========================================================================
part("Yard_Gravel", (62.5, -0.45, -30), (65, 1, 80), [0.3451, 0.3294, 0.298], "Pebble")
fence("Yard_FenceNorth", "x", -70, 30, 95, windows=(62, 84))
fence("Yard_FenceEast", "z", 95, -90, 40, doors=(-30,))      # the Hill's west side too
fence("Yard_FenceSouth", "x", 10, 30, 95, windows=(62, 84))
window("YardNorth_1", "x", -70, 62, "Yard", -1)
window("YardNorth_2", "x", -70, 84, "Yard", -1)
window("YardSouth_1", "x", 10, 62, "Yard", 1)
window("YardSouth_2", "x", 10, 84, "Yard", 1)
door("Hill", "z", 95, -30, 1000, "Hill, Yard")
part("Yard_Truck", (54, 3.5, -22), (8, 7, 16), [0.2353, 0.2745, 0.2431], "Metal")
npc_clip("Truck", (54, 3.5, -22), (10, 7, 18))
player_clip("TruckRoof", (54, 11, -22), (8, 8, 16))
part("Yard_Container", (76, 4.5, -38), (8, 9, 20), [0.1843, 0.3098, 0.4], "CorrodedMetal")
npc_clip("Container", (76, 4.5, -38), (10, 9, 22))
part("Yard_Pallets", (68, 0.75, -6), (6, 1.5, 6), [0.5098, 0.3922, 0.2353], "WoodPlanks")
npc_clip("YardPallets", (68, 2, -6), (8, 4, 8))
part("Yard_Drums", (42, 1.5, 4), (3, 3, 3), [0.5882, 0.1569, 0.1176], "Metal")
npc_clip("Drums", (42, 2, 4), (5, 4, 5))
perk("ironhide", (93, 3.5, -48), "Left")
wall_buy("AK47", "ak47", 1400, (30.65, 4.5, -20), "Right")
crate("Yard", (73, 1.25, 8.3), True)
# The trap: across the lane from the start's door to the Roundhouse's.
part("TrapHandle_Yard", (30.8, 3.5, -30), (0.6, 3, 1.5), [0.75, 0.2, 0.15], "Metal", tags=["ZombieTrap"],
     attrs={"Trap": "YardTrap", "Cost": 1000, "Duration": 25, "Cooldown": 60, "Power": True,
            "HurtPerSecond": 40, "Kind": "electric"})
part("TrapZone_Yard", (39, 4, -38), (16, 8, 8), [0.3529, 0.6667, 1.0], "ForceField", tags=["Trigger"],
     attrs={"Trap": "YardTrap", "TriggerFor": "all", "TriggerEnabled": False},
     CanCollide=False, CanQuery=False, CanTouch=False, Transparency=1, CastShadow=False)
part("Yard_TrapGrate", (39, 0.08, -38), (16, 0.1, 8), [0.2745, 0.2902, 0.3216], "DiamondPlate",
     CanCollide=False, CastShadow=False)
lamp_post("Yard_Lamp", 62, -10)
dig_spawn("Yard", 60, -52, "Yard")
floodlight("Yard_Flood1", (34, 9.5, -66))
floodlight("Yard_Flood2", (91, 9.5, 6))
jump_pad("Yard_Rooftops", (44, 0, -64), (16, 17, -66), "Rooftops", "ROOFTOPS")

# ==========================================================================
# THE ROUNDHOUSE: the hub. Tall, open, a turntable in the middle with the
# teleporter on it, four pillars to run circles round. Doors in from both
# wings; the lake door north.
# ==========================================================================
part("Hall_Floor", (0, -0.45, -55), (60, 1, 70), [0.2902, 0.2784, 0.2667], "Concrete")
part("Hall_Roof", (0, 16.5, -55), (61, 1, 71), [0.2627, 0.2549, 0.2431], "Concrete")
wall("Hall_North", "x", -90, -30, 30, 16, [(0, DOOR_W, DOOR_TOP)], BRICK, "Brick")
window("HallWest", "z", -30, -80, "Roundhouse", -1)
window("HallEast", "z", 30, -80, "Roundhouse", 1)
# Each between two zones names both, so the one you walk into comes alive
# whichever side you buy it from.
door("PlatformHall", "z", -30, -45, 1000, "Roundhouse, Platform")
door("YardHall", "z", 30, -45, 1000, "Roundhouse, Yard")
door("Lake", "x", -90, 0, 1250, "Lake, Roundhouse")
part("Hall_Turntable", (0, 0.06, -55), (22, 0.1, 22), [0.2353, 0.2353, 0.2471], "DiamondPlate", **DECOR)
part("Hall_Rail1", (-2.5, 0.12, -55), (0.5, 0.06, 22), [0.45, 0.42, 0.38], "Metal", **DECOR)
part("Hall_Rail2", (2.5, 0.12, -55), (0.5, 0.06, 22), [0.45, 0.42, 0.38], "Metal", **DECOR)
for i, (x, z) in enumerate(((-16, -38), (16, -38), (-16, -72), (16, -72)), start=1):
    part("Hall_Pillar%d" % i, (x, 8, z), (3, 16, 3), [0.4, 0.3804, 0.3529], "Concrete")
part("TeleportPad_Depot", (0, 0.25, -55), (8, 0.4, 8), [0.3098, 0.349, 0.4314], "DiamondPlate",
     tags=["ZombieTeleporter"],
     attrs={"Teleporter": "Depot", "Cost": 0, "Power": True, "LinkTime": 40, "Warmup": 3, "Radius": 6,
            "SceneTime": 2.5, "Duration": 35, "Cooldown": 60, "ShelterTime": 3, "Reward": "powerup"})
part("TeleportPad_DepotRing", (0, 0.47, -55), (6.5, 0.05, 6.5), TELE_BLUE, "Neon",
     CanCollide=False, CanQuery=False, CastShadow=False, Transparency=0.4)
perk("fleetfoot", (-20, 3.5, -22), "Front")
wall_buy("Negev", "negev", 3000, (-16, 4.5, -89.35), "Back")
part("Hall_Bench", (20, 1.5, -86), (8, 3, 3), [0.3529, 0.3333, 0.3137], "Metal")
ceiling_lamp("Hall_Lamp1", (-14, 15.7, -55), (8, 0.3, 1.5), True, 1.8, 40)
ceiling_lamp("Hall_Lamp2", (14, 15.7, -55), (8, 0.3, 1.5), True, 1.8, 40)
ceiling_lamp("Hall_Lamp3", (0, 15.7, -30), (6, 0.3, 1.2), False, 0.8, 26)
ceiling_lamp("Hall_Lamp4", (0, 15.7, -82), (6, 0.3, 1.2), False, 0.8, 26)

# ==========================================================================
# THE LAKE: the far end, open air in a fence. The pond (a shelf you wade,
# a pool you swim), the dock, and the far shore a terrace 7 up, a ramp at
# each end of it: the teleporter's mainframe (link the pad in the
# Roundhouse, then run here) and a jump pad up to the Viaduct overhead.
# ==========================================================================
SHORE = 7                                        # the terrace, z -205 .. -172
fence("Lake_FenceWest", "z", -70, -172, -90, windows=(-125,))
fence("Lake_FenceEast", "z", 70, -172, -90, windows=(-125,))
fence("Lake_FenceSouthW", "x", -90, -70, -30)
fence("Lake_FenceSouthE", "x", -90, 30, 70)
window("LakeWest", "z", -70, -125, "Lake", -1)
window("LakeEast", "z", 70, -125, "Lake", 1)
box("Lake_Terrace", -70, 70, -205, -172, 0, SHORE, EARTH, "Ground")
box("Lake_TerraceGrass", -69.5, 69.5, -204.5, -172, SHORE - 0.3, SHORE + 0.05, GRASS, "Grass")
ramp("LakeWest", -60, -46, -172, -150, SHORE, "-z", EARTH, "Ground")
ramp("LakeEast", 46, 60, -172, -150, SHORE, "-z", EARTH, "Ground")
with level(SHORE):
    fence("Lake_ShoreWest", "z", -70, -205, -172)
    fence("Lake_ShoreEast", "z", 70, -205, -172)
    fence("Lake_ShoreNorth", "x", -205, -70, 70, windows=(-30, 45))
    window("LakeNorth_1", "x", -205, -30, "Lake", -1)
    pocket("LakeNorth_1", "x", -205, -30, -1, 10, thick=SHORE, color=EARTH, material="Ground")
    window("LakeNorth_2", "x", -205, 45, "Lake", -1)
    pocket("LakeNorth_2", "x", -205, 45, -1, 10, thick=SHORE, color=EARTH, material="Ground")
    rail("Shore_1", "x", -172, -70, -60)
    rail("Shore_2", "x", -172, -46, 46)
    rail("Shore_3", "x", -172, 60, 70)
    part("Mainframe_Depot", (20, 3, -203.5), (4, 6, 2), [0.1961, 0.2196, 0.2745], "Metal", tags=["ZombieMainframe"],
         attrs={"Teleporter": "Depot"})
    part("Mainframe_DepotScreen", (20, 4, -202.45), (3, 2, 0.1), TELE_BLUE, "Neon",
         CanCollide=False, CanQuery=False, CastShadow=False)
    part("Lake_ShoreHut", (-6, 3.5, -200), (10, 7, 7), [0.2902, 0.2627, 0.2235], "WoodPlanks")
    npc_clip("ShoreHut", (-6, 3.5, -200), (12, 8, 9))
    lamp_post("Lake_Lamp3", 28, -200)
    lamp_post("Lake_Lamp4", -48, -200)
    jump_pad("Lake_Viaduct", (-64, SHORE, -192), (-66, 26, -159), "Viaduct", "VIADUCT", time=1.6)
CX, CZ = 0, -118     # the pond's middle
for name, dx, dy, dz, size in (
    ("ShelfNorth", 0, -2, -13, (36, 1, 8)), ("ShelfSouth", 0, -2, 13, (36, 1, 8)),
    ("ShelfWest", -14, -2, 0, (8, 1, 18)), ("ShelfEast", 14, -2, 0, (8, 1, 18)),
    ("Bed", 0, -6.5, 0, (20, 1, 18)),
    ("BankNorth", 0, -0.75, -16.5, (36, 1.5, 1)), ("BankSouth", 0, -0.75, 16.5, (36, 1.5, 1)),
    ("BankWest", -17.5, -0.75, 0, (1, 1.5, 32)), ("BankEast", 17.5, -0.75, 0, (1, 1.5, 32)),
    ("PoolNorth", 0, -3.75, -8.5, (20, 4.5, 1)), ("PoolSouth", 0, -3.75, 8.5, (20, 4.5, 1)),
    ("PoolWest", -9.5, -3.75, 0, (1, 4.5, 16)), ("PoolEast", 9.5, -3.75, 0, (1, 4.5, 16)),
):
    part("Lake_" + name, (CX + dx, dy, CZ + dz), size, MUD, "Mud")
part("Lake_Water", (CX, -3.3, CZ), (34, 5.4, 32), [0.1647, 0.2941, 0.3216], "Glass", tags=["Water"],
     Transparency=0.45, CanCollide=False, CastShadow=False)
part("Lake_Dock", (CX, 0.15, CZ - 8), (4, 0.5, 18), WOOD, "WoodPlanks")
for i, (dx, dz) in enumerate(((-1.6, -15), (1.6, -15), (-1.6, -1.5), (1.6, -1.5)), start=1):
    part("Lake_DockPost%d" % i, (CX + dx, -2.1, CZ + dz), (0.6, 4, 0.6), WOOD, "Wood")
part("Lake_Board", (69.2, 3, -102), (0.6, 6, 6), WOOD, "WoodPlanks")
wall_buy("Hellock", "hellock", 2000, (68.8, 4, -102), "Left")
crate("Lake", (-67.5, 1.25, -104), False)
card_machine("Lake", (20, 3.5, -92.1), "Front")
part("Lake_Boat", (48, 1, -118), (6, 2, 14), WOOD, "WoodPlanks", ori=yaw_to(0.5, 1))
npc_clip("LakeBoat", (48, 2, -118), (12, 4, 15))
part("Lake_Bench", (-28, 0.75, -140), (6, 1.5, 2), WOOD, "Wood")
part("Lake_Rock1", (-30, 1.5, -128), (5, 3, 4), [0.3529, 0.3529, 0.3333], "Slate")
npc_clip("LakeRock", (-30, 2, -128), (7, 4, 6))
part("Lake_Rock2", (28, 1, -136), (4, 2, 3), [0.3529, 0.3529, 0.3333], "Slate")
part("Lake_Rock3", (26, 1.25, -110), (3, 2.5, 3), [0.3529, 0.3529, 0.3333], "Slate")
lamp_post("Lake_Lamp1", -24, -96)
lamp_post("Lake_Lamp2", 24, -142)
lamp_post("Lake_Lamp5", 58, -96)
# A steel sheet propped up below the far shore: jump the rail at a sprint,
# come down on it, and the bounce (mv_bounce) throws you into the pond. Low
# enough that whoever stands on top of it can still be got at.
lean("Lake_Sheet", (-9, 0, -153.5), 14, 4.4, 55, METAL, "DiamondPlate")
for i, dx in enumerate((-6, 6), start=1):
    part("Lake_SheetPost%d" % i, (-9 + dx, 1, -151.2), (0.5, 2, 0.5), POLE, "Metal")
dig_spawn("Lake_1", -44, -137, "Lake")
dig_spawn("Lake_2", 44, -98, "Lake")
dig_spawn("Lake_3", 36, -144, "Lake")

# ==========================================================================
# THE COALYARD, west of the Platform: an apron at ground level, and two ramps
# off it down into the coal pit, 12 below. Heaps of coal to run up and over,
# the Tipple's legs, a jump pad up to it, and the way into the Undercroft.
# ==========================================================================
box("Coal_Apron", -112, -90, -80, 30, -0.9, 0.05, [0.302, 0.29, 0.2706], "Concrete")
fence("Coal_RimNorth", "x", -80, -190, -90)
fence("Coal_RimSouth", "x", 30, -190, -90)
fence("Coal_RimWest", "z", -190, -80, 30)
fence("Coal_FenceNE", "z", -90, -80, -70)
fence("Coal_FenceSE", "z", -90, 10, 30)
rail("Apron", "z", -112, -66, 16)
part("Coal_Shed", (-94, 4, 24), (7, 8, 11), [0.2902, 0.2627, 0.2235], "WoodPlanks")
npc_clip("CoalShed", (-94, 4, 24), (9, 8, 13))
lamp_post("Coal_Lamp1", -93, -76)
lamp_post("Coal_Lamp2", -93, 4)
wall_buy("M1911", "M1911", 600, (-90.65, 4.5, -56), "Left")
with level(PIT):
    box("Coal_PitFloor", -190, -112, -80, 30, -1, 0, [0.1529, 0.149, 0.1451], "Slate")
    wall("Coal_PitWest", "z", -190, -80, 30, 12, [(-55, WIN_W, WIN_TOP, WIN_SILL), (5, WIN_W, WIN_TOP, WIN_SILL)])
    wall("Coal_PitNorth", "x", -80, -190, -112, 12, [(-160, WIN_W, WIN_TOP, WIN_SILL)])
    wall("Coal_PitSouth", "x", 30, -190, -112, 12, [(-160, WIN_W, WIN_TOP, WIN_SILL)])
    wall("Coal_PitEast", "z", -112, -80, 30, 11, [(-53, DOOR_W, DOOR_TOP)])
    for wname, axis, fixed, at, out in (("CoalWest_1", "z", -190, -55, -1), ("CoalWest_2", "z", -190, 5, -1),
                                        ("CoalNorth", "x", -80, -160, -1), ("CoalSouth", "x", 30, -160, 1)):
        window(wname, axis, fixed, at, "Coalyard", out)
        pocket(wname, axis, fixed, at, out, 11)
    ramp("CoalNorth", -140, -112, -79.5, -66, 12, "+x")
    ramp("CoalSouth", -140, -112, 16, 29.5, 12, "+x")
    door("UndercroftWest", "z", -112, -53, 1250, "Undercroft, Coalyard")
    # The heaps: up one side, along the top and down the other.
    box("Coal_HeapWest", -188, -174, -33, -27, 0, 6, COAL, "Slate")
    ramp("HeapWest_1", -188, -174, -45, -33, 6, "+z", COAL, "Slate")
    ramp("HeapWest_2", -188, -174, -27, -15, 6, "-z", COAL, "Slate")
    box("Coal_HeapEast", -150, -144, -4, 8, 0, 5, COAL, "Slate")
    ramp("HeapEast_1", -161, -150, -4, 8, 5, "+x", COAL, "Slate")
    ramp("HeapEast_2", -144, -133, -4, 8, 5, "-x", COAL, "Slate")
    for i, (x, z) in enumerate(((-166, -40), (-166, -10), (-130, -40), (-130, -10)), start=1):
        part("Tipple_Leg%d" % i, (x, 12.5, z), (3, 25, 3), BRIDGE, "CorrodedMetal")
    part("Coal_Wagon", (-148, 3, -30), (16, 6, 7), [0.3, 0.2, 0.16], "CorrodedMetal")
    npc_clip("CoalWagon", (-148, 4, -30), (18, 8, 9))
    for i, z in enumerate((-31.8, -28.2), start=1):
        part("Coal_Track%d" % i, (-151, 0.08, z), (70, 0.12, 0.4), [0.45, 0.42, 0.38], "Metal", **DECOR)
    crate("Coalyard", (-115, 1.25, -20), False)
    dig_spawn("Coal_1", -124, -12, "Coalyard")
    dig_spawn("Coal_2", -178, -68, "Coalyard")
    lamp_post("Coal_Lamp3", -168, 18)
    lamp_post("Coal_Lamp4", -124, -61)
    jump_pad("Coalyard_Tipple", (-184, PIT, 24), (-127, 14, -32), "Tipple", "TIPPLE")

# ==========================================================================
# THE UNDERCROFT, under it all, 12 down: a vaulted chamber below the
# Roundhouse, a tunnel west to the coal pit and one east to the Hill. The
# ground is its roof.
# ==========================================================================
BLOCK = [0.2471, 0.2392, 0.2275]
with level(PIT):
    box("Under_FloorWest", -112, -30, -62, -44, -1, 0, BLOCK, "Cobblestone")
    box("Under_FloorHall", -30, 30, -78, -28, -1, 0, BLOCK, "Cobblestone")
    box("Under_FloorEast", 30, 128, -62, -44, -1, 0, BLOCK, "Cobblestone")
    wall("Under_WestN", "x", -62, -111.5, -30, 11, [(-64, WIN_W, WIN_TOP, WIN_SILL)], BRICK, "Brick")
    wall("Under_WestS", "x", -44, -111.5, -30, 11, [], BRICK, "Brick")
    wall("Under_EastN", "x", -62, 30, 104, 11, [], BRICK, "Brick")
    wall("Under_EastS", "x", -44, 30, 104, 11, [(66, WIN_W, WIN_TOP, WIN_SILL)], BRICK, "Brick")
    wall("Under_HallN", "x", -78, -30, 30, 11, [(0, WIN_W, WIN_TOP, WIN_SILL)], BRICK, "Brick")
    wall("Under_HallS", "x", -28, -30, 30, 11, [(0, WIN_W, WIN_TOP, WIN_SILL)], BRICK, "Brick")
    wall("Under_HallW", "z", -30, -78, -28, 11, [(-53, 17, 9)], BRICK, "Brick")
    wall("Under_HallE", "z", 30, -78, -28, 11, [(-53, 17, 9)], BRICK, "Brick")
    wall("Under_EastEnd", "z", 104, -62, -44, 11, [(-53, DOOR_W, DOOR_TOP)])
    for wname, axis, fixed, at, out in (("UnderWest", "x", -62, -64, -1), ("UnderEast", "x", -44, 66, 1),
                                        ("UnderNorth", "x", -78, 0, -1), ("UnderSouth", "x", -28, 0, 1)):
        window(wname, axis, fixed, at, "Undercroft", out)
        pocket(wname, axis, fixed, at, out, 11, color=BLOCK, material="Cobblestone")
    door("UndercroftEast", "z", 104, -53, 1250, "Undercroft, Hill")
    # The way up to the Hill, in a cutting.
    wall("Cut_North", "x", -62, 104, 128, 11, [])
    wall("Cut_South", "x", -44, 104, 128, 11, [])
    ramp("Cutting", 106, 128, -61.5, -44.5, 12, "+x")
    for i, (x, z) in enumerate(((-14, -66), (14, -66), (-14, -40), (14, -40)), start=1):
        part("Under_Pillar%d" % i, (x, 5.5, z), (3.5, 11, 3.5), BLOCK, "Cobblestone")
    part("Under_Generator", (0, 3, -53), (12, 6, 7), [0.2353, 0.2745, 0.2431], "DiamondPlate")
    npc_clip("Generator", (0, 4, -53), (14, 8, 9))
    part("Under_GeneratorGlow", (0, 3.5, -49.4), (8, 0.5, 0.2), [0.45, 1.0, 0.55], "Neon", tags=["ZombieLight"],
         children=[point_light(1.4, 24, [0.45, 1.0, 0.55], enabled=False)], **DECOR)
    for i, x in enumerate((-100, -80, -48, 46, 84), start=1):
        ceiling_lamp("Under_Lamp%d" % i, (x, 10.8, -53), (4, 0.3, 1), i % 2 == 0, 1.0, 26)
    ceiling_lamp("Under_Lamp6", (-20, 10.8, -53), (1, 0.3, 5), False, 1.1, 30)
    ceiling_lamp("Under_Lamp7", (20, 10.8, -53), (1, 0.3, 5), True, 1.1, 30)
    part("Under_Pipe1", (-71, 9.6, -45), (80, 1, 1), [0.3, 0.2, 0.16], "CorrodedMetal", **DECOR)
    part("Under_Pipe2", (67, 9.6, -61), (73, 1, 1), [0.3, 0.2, 0.16], "CorrodedMetal", **DECOR)
    wall_buy("M4A1_Under", "M4A1", 1200, (-20, 4.5, -28.65), "Front")
    crate("Undercroft", (24, 1.25, -76.3), True)
    card_machine("Undercroft", (-24, 3.5, -76), "Back")
rail("Cut_North", "x", -62.3, 104, 128)
rail("Cut_South", "x", -43.7, 104, 128)
rail("Cut_West", "z", 103.7, -62, -44)

# ==========================================================================
# THE HILL, east of the Yard: an apron at ground level, a terrace 8 up and a
# top 18 up, two ramps to each (so there is always another way down). The
# power is in the signal box on the top; a jump pad beside it, to the Viaduct.
# ==========================================================================
T1, T2 = 8, 18
fence("Hill_FenceNorth", "x", -90, 95, 135, windows=(103,))
fence("Hill_FenceSouth", "x", 40, 95, 135, windows=(103,))
window("HillNorth_1", "x", -90, 103, "Hill", -1)
window("HillSouth_1", "x", 40, 103, "Hill", 1)
box("Hill_Terrace", 135, 205, -90, 40, 0, T1, EARTH, "Ground")
box("Hill_TerraceGrass", 135, 204.5, -89.5, 39.5, T1 - 0.3, T1 + 0.05, GRASS, "Grass")
box("Hill_Top", 165, 205, -60, 10, T1, T2, EARTH, "Ground")
box("Hill_TopGrass", 165, 204.5, -60, 10, T2 - 0.3, T2 + 0.05, GRASS, "Grass")
ramp("HillNorth", 111, 135, -86, -72, T1, "+x", EARTH, "Ground")
ramp("HillSouth", 111, 135, 4, 18, T1, "+x", EARTH, "Ground")
part("Hill_Tree1", (121, 6, -8), (1.6, 12, 1.6), [0.1961, 0.1569, 0.1294], "Wood")
part("Hill_Tree1Limb", (123.5, 10, -8), (5, 0.8, 0.8), [0.1961, 0.1569, 0.1294], "Wood", **DECOR)
part("Hill_Sleepers", (121, 1.5, -30), (6, 3, 10), WOOD, "Wood")
npc_clip("Sleepers", (121, 2, -30), (8, 4, 12))
lamp_post("Hill_Lamp1", 100, -12)
dig_spawn("Hill_1", 112, 28, "Hill")
crate("Hill", (97.3, 1.25, 8), False)
with level(T1):
    fence("Hill_T1North", "x", -90, 135, 205, windows=(150,))
    fence("Hill_T1South", "x", 40, 135, 205, windows=(150,))
    fence("Hill_T1EastN", "z", 205, -90, -60, windows=(-76,))
    fence("Hill_T1EastS", "z", 205, 10, 40)
    for wname, axis, fixed, at, out in (("HillNorth_2", "x", -90, 150, -1), ("HillSouth_2", "x", 40, 150, 1),
                                        ("HillEast_1", "z", 205, -76, 1)):
        window(wname, axis, fixed, at, "Hill", out)
        pocket(wname, axis, fixed, at, out, 10, thick=T1, color=EARTH, material="Ground")
    rail("T1_1", "z", 135, -90, -86)
    rail("T1_2", "z", 135, -72, 4)
    rail("T1_3", "z", 135, 18, 40)
    ramp("HillTopNorth", 172, 186, -86, -60, T2 - T1, "+z", EARTH, "Ground")
    ramp("HillTopSouth", 172, 186, 10, 36, T2 - T1, "-z", EARTH, "Ground")
    perk("rapidround", (163, 3.5, -25), "Left")
    card_machine("Hill", (163.4, 3.5, -8), "Left")
    part("Hill_Tree2", (143, 7, -58), (1.8, 14, 1.8), [0.1961, 0.1569, 0.1294], "Wood")
    part("Hill_Tree2Limb", (143, 11, -55), (0.8, 0.8, 6), [0.1961, 0.1569, 0.1294], "Wood", **DECOR)
    part("Hill_Rock", (150, 2, 0), (8, 4, 6), [0.3529, 0.3529, 0.3333], "Slate")
    npc_clip("HillRock", (150, 3, 0), (10, 6, 8))
    lamp_post("Hill_Lamp2", 145, -32)
    dig_spawn("Hill_2", 146, 24, "Hill")
with level(T2):
    fence("Hill_T2East", "z", 205, -60, 10, windows=(-5,))
    window("HillEast_2", "z", 205, -5, "Hill", 1)
    pocket("HillEast_2", "z", 205, -5, 1, 10, thick=T2, color=EARTH, material="Ground")
    rail("T2_West", "z", 165, -60, 10)
    rail("T2_N1", "x", -60, 165, 172)
    rail("T2_N2", "x", -60, 186, 204.5)
    rail("T2_S1", "x", 10, 165, 172)
    rail("T2_S2", "x", 10, 186, 204.5)
    # The signal box: the power switch on its west face.
    part("Hill_SignalBox", (196, 4.5, -40), (10, 9, 8), [0.2902, 0.2627, 0.2235], "WoodPlanks")
    part("Hill_SignalBoxRoof", (196, 9.25, -40), (11, 0.5, 9), [0.1765, 0.1608, 0.1412], "Metal")
    # Clear of the power switch on its west face (x 190.4-191).
    npc_clip("SignalBox", (196.5, 4.5, -40), (11, 9, 10))
    part("PowerSwitch", (190.7, 4, -40), (0.6, 3, 2), [0.902, 0.7451, 0.1569], "SmoothPlastic", tags=["ZombiePower"],
         children=[sign("Left", "POWER", 30, (0.1, 0.1, 0.1))])
    part("Hill_Mast", (199, 19, -52), (1.2, 38, 1.2), POLE, "Metal")
    part("Hill_MastLight", (199, 38.5, -52), (1.2, 1.2, 1.2), [1, 0.15, 0.1], "Neon", tags=["LightGlare"],
         children=[point_light(2, 40, [1, 0.2, 0.15])], CanCollide=False, CastShadow=False)
    lamp_post("Hill_Lamp3", 170, -50)
    jump_pad("Hill_Viaduct", (171, T2, 4), (66, 26, -159), "Viaduct", "VIADUCT", rise=16, time=2.6)

# ==========================================================================
# ==== WHERE ONLY A JUMP PAD GOES ==========================================
# ==========================================================================
# THE ROOFTOPS: the Platform's and the Gatehouse's (13 up, one into the
# other), the Roundhouse's (17 up, a ramp from each). Low walls round the
# edge, and nobody jumps off them.
# ==========================================================================
ROOF, HALL = 13, 17
EDGE = [0.2902, 0.2824, 0.2667]
with level(ROOF):
    high_window("RoofWest", "z", -90, -45, "Rooftops", -1, posts=12)
    high_window("RoofNorth", "x", -70, -60, "Rooftops", -1, posts=12)
    high_window("RoofSouth", "x", 20, 0, "Rooftops", 1, posts=12)
    for name, axis, fixed, a0, a1 in (
        ("PlatW1", "z", -90, -70, -52.5), ("PlatW2", "z", -90, -34.5, 10), ("PlatN1", "x", -70, -90, -67.5),
        ("PlatN2", "x", -70, -49.5, -30.5), ("PlatS", "x", 10, -90, -30), ("GateW", "z", -30, 10, 20),
        ("GateS1", "x", 20, -30, -7.5), ("GateS2", "x", 20, 10.5, 30), ("GateE", "z", 30, -19.5, 20),
    ):
        wall("RoofEdge_" + name, axis, fixed, a0, a1, 3, [], EDGE, "Concrete")
    ramp("RoofPlatform", -42.5, -30.5, -62, -50, HALL - ROOF, "+x", METAL, "DiamondPlate")
    ramp("RoofGate", -6, 6, -19.5, -7.5, HALL - ROOF, "-z", METAL, "DiamondPlate")
    part("Roof_Vent1", (-62, 1.75, -28), (8, 3.5, 6), METAL, "Metal")
    npc_clip("RoofVent1", (-62, 2, -28), (10, 5, 8))
    part("Roof_Vent2", (-16, 1.75, 4), (6, 3.5, 6), METAL, "Metal")
    npc_clip("RoofVent2", (-16, 2, 4), (8, 5, 8))
    part("Roof_Hut", (-38, 4.5, -8), (9, 9, 10), BRICK, "Brick")
    npc_clip("RoofHut", (-38, 4.5, -8), (11, 9, 12))
    wall_buy("M14", "M-14", 1200, (-42.65, 4.5, -8), "Left", label="M14")
    crate("Rooftops", (-88.3, 1.25, -62), False)
    card_machine("Rooftops", (-38, 3.5, -14.6), "Front")
    lamp_post("Roof_Lamp1", -46, -66)
    lamp_post("Roof_Lamp2", 26, -14)
    jump_pad("Rooftops_Tipple", (-84, ROOF, 4), (-127, 14, -14), "Tipple", "TIPPLE", time=1.6)
    jump_pad("Rooftops_Yard", (25, ROOF, 15), (45, 0, -9), "Yard", "YARD", time=1.6)
with level(HALL):
    for name, axis, fixed, a0, a1 in (("HallN", "x", -90, -30, 30), ("HallE", "z", 30, -90, -20),
                                      ("HallW", "z", -30, -90, -70)):
        wall("RoofEdge_" + name, axis, fixed, a0, a1, 3, [], EDGE, "Concrete")
    part("Roof_Tank", (0, 5, -46), (12, 10, 12), WOOD, "WoodPlanks")
    npc_clip("RoofTank", (0, 5, -46), (14, 10, 14))
    part("Roof_Skylight1", (-16, 0.3, -60), (8, 0.6, 14), [0.6, 0.75, 0.85], "Glass", Transparency=0.35)
    part("Roof_Skylight2", (16, 0.3, -44), (8, 0.6, 14), [0.6, 0.75, 0.85], "Glass", Transparency=0.35)
    lamp_post("Roof_Lamp3", 26, -86)

# ==========================================================================
# THE VIADUCT: a railway bridge over the lake, 26 up, both ends fallen in.
# A boxcar left on it to run round; the dead come at you from both ends.
# ==========================================================================
DECK = 26
box("Viaduct_Deck", -110, 110, -168, -150, DECK - 2, DECK, BRIDGE, "Concrete")
for i, x in enumerate((-105, -85, -30, 30, 85, 105), start=1):
    box("Viaduct_Pier%d" % i, x - 2.5, x + 2.5, -165, -153, 0, DECK - 2, BRICK, "Brick")
for i, (x0, x1, z) in enumerate(((-27.5, 27.5, -165), (-27.5, 27.5, -153), (-82.5, -32.5, -165), (32.5, 82.5, -153)), start=1):
    box("Viaduct_Girder%d" % i, x0, x1, z - 0.5, z + 0.5, DECK - 4, DECK - 2, METAL, "CorrodedMetal")
with level(DECK):
    wall("Viaduct_EdgeN", "x", -168, -110, 110, 3, [], BRICK, "Brick")
    wall("Viaduct_EdgeS", "x", -150, -110, 110, 3, [], BRICK, "Brick")
    for side, x, out in (("West", -80, -1), ("East", 80, 1)):
        wall("Viaduct_Block" + side, "z", x, -168, -150, 10, [(-159, WIN_W, WIN_TOP, WIN_SILL)], FENCE, "CorrodedMetal")
        window("Viaduct" + side, "z", x, -159, "Viaduct", out)
        pocket("Viaduct" + side, "z", x, -159, out, 10, lo=8.5, hi=8.5, color=FENCE, material="CorrodedMetal", floor=False)
    for i, z in enumerate((-161.2, -156.8), start=1):
        part("Viaduct_Track%d" % i, (0, 0.08, z), (158, 0.12, 0.4), [0.45, 0.42, 0.38], "Metal", **DECOR)
    part("Viaduct_Boxcar", (-34, 4.5, -159), (26, 9, 5), [0.4196, 0.2, 0.149], "Metal")
    npc_clip("ViaductBoxcar", (-34, 4.5, -159), (28, 9, 6))
    part("Viaduct_Flatcar", (32, 1, -159), (18, 2, 5), [0.3, 0.2, 0.16], "CorrodedMetal")
    npc_clip("ViaductFlatcar", (32, 2, -159), (20, 4, 6))
    perk("thirdhand", (0, 3.5, -165.8), "Back")
    wall_buy("RPG7", "RPG-7", 4000, (-34, 4.5, -156.35), "Back")
    crate("Viaduct", (77.5, 1.25, -166), True)
    lamp_post("Viaduct_Lamp1", -12, -151.6)
    lamp_post("Viaduct_Lamp2", 50, -166.4)
    lamp_post("Viaduct_Lamp3", -60, -166.4)
    jump_pad("Viaduct_Rooftops", (14, DECK, -153.6), (-12, HALL, -80), "Rooftops", "ROOFTOPS", time=1.8)
    jump_pad("Viaduct_Lake", (-76, DECK, -153.6), (-56, 0, -112), "Lake", "LAKE", time=1.6)

# ==========================================================================
# THE COAL TIPPLE: a loading house on legs over the coal pit, 14 up (26 from
# the pit's floor), its hopper in the middle, a balcony east.
# ==========================================================================
LOFT = 14
with level(LOFT):
    box("Tipple_Deck", -178, -122, -45, -5, -1, 0, [0.2902, 0.2235, 0.1686], "WoodPlanks")
    box("Tipple_Roof", -179, -133, -46, -4, 12, 13, [0.2, 0.18, 0.17], "CorrodedMetal")
    wall("Tipple_West", "z", -178, -45, -5, 12, [(-25, WIN_W, WIN_TOP, WIN_SILL)], WOOD, "WoodPlanks")
    wall("Tipple_North", "x", -45, -178, -134, 12, [(-156, WIN_W, WIN_TOP, WIN_SILL)], WOOD, "WoodPlanks")
    wall("Tipple_South", "x", -5, -178, -134, 12, [(-156, WIN_W, WIN_TOP, WIN_SILL)], WOOD, "WoodPlanks")
    wall("Tipple_Front", "z", -134, -45, -5, 12, [(-36, 9, 9), (-14, 9, 9)], WOOD, "WoodPlanks")
    for wname, axis, fixed, at, out, posts in (("TippleWest", "z", -178, -25, -1, 13), ("TippleNorth", "x", -45, -156, -1, 25),
                                               ("TippleSouth", "x", -5, -156, 1, 25)):
        window(wname, axis, fixed, at, "Tipple", out)
        pocket(wname, axis, fixed, at, out, 9.5, color=FENCE, material="CorrodedMetal")
        for i, along in enumerate((at - 6, at + 9), start=1):
            d = fixed + out * 19.5
            pos = (along, -1 - posts / 2, d) if axis == "x" else (d, -1 - posts / 2, along)
            part("Post_%s_%d" % (wname, i), pos, (1, posts, 1), POLE, "Metal")
    wall("Tipple_BalconyN", "x", -45, -134, -122, 3, [], WOOD, "WoodPlanks")
    wall("Tipple_BalconyS", "x", -5, -134, -122, 3, [], WOOD, "WoodPlanks")
    wall("Tipple_BalconyE", "z", -122, -45, -5, 3, [], WOOD, "WoodPlanks")
    part("Tipple_Hopper", (-156, 5, -25), (14, 10, 12), [0.3, 0.2, 0.16], "CorrodedMetal")
    npc_clip("Hopper", (-156, 5, -25), (16, 10, 14))
    part("Tipple_HopperCoal", (-156, 10.2, -25), (12, 0.6, 10), COAL, "Slate")
    wall_buy("Trench", "M1897_Trench_Gun", 1500, (-134.65, 4.5, -25), "Left", label="Trench Gun")
    crate("Tipple", (-175.9, 1.25, -38), False)
    ceiling_lamp("Tipple_Lamp1", (-168, 11.7, -25), (1.2, 0.3, 6), False, 1.2, 28)
    ceiling_lamp("Tipple_Lamp2", (-142, 11.7, -25), (1.2, 0.3, 6), True, 1.4, 30)
    jump_pad("Tipple_Coalyard", (-173, LOFT, -10), (-101, 0, 8), "Coalyard", "COALYARD", time=1.8)
    jump_pad("Tipple_Rooftops", (-139, LOFT, -8.6), (-56, ROOF, -44), "Rooftops", "ROOFTOPS", time=1.8)

# ==========================================================================
# WHERE PLAYERS STOP: over the fences, nobody jumps or climbs out; off the
# roofs, nobody jumps down.
# ==========================================================================
bounds("Yard", 30, 95, -70, 10)
bounds("Coal", -190, -90, -80, 30)
bounds("Hill", 95, 205, -90, 40)
# (Round the Lake, but under the Viaduct, which goes on past it.)
for side, x in (("West", -70), ("East", 70)):
    clip_wall("LakeBounds_%s1" % side, "z", x, -205, -168, 10, 60)
    clip_wall("LakeBounds_%s2" % side, "z", x, -168, -150, 9, DECK - 2)
    clip_wall("LakeBounds_%s3" % side, "z", x, -150, -90, 10, 60)
clip_wall("LakeBounds_North", "x", -205, -70, 70, 10, 60)
clip_wall("LakeBounds_South", "x", -90, -70, 70, 10, 60)
player_clip("LakeBounds_Lid", (0, 60.5, -147.5), (141, 1, 116))
for name, axis, fixed, a0, a1 in (("ViaductN", "x", -168, -80, 80), ("ViaductS", "x", -150, -80, 80),
                                  ("ViaductW", "z", -80, -168, -150), ("ViaductE", "z", 80, -168, -150)):
    clip_wall("Edge_" + name, axis, fixed, a0, a1, DECK + 3, 60)
for name, axis, fixed, a0, a1 in (
    ("PlatN", "x", -70, -90, -30), ("PlatS", "x", 10, -90, -30), ("GateW", "z", -30, 10, 20),
    ("GateS", "x", 20, -30, 30), ("GateE", "z", 30, -20, 20), ("HallE", "z", 30, -90, -20), ("HallW", "z", -30, -90, -70),
):
    clip_wall("Edge_" + name, axis, fixed, a0, a1, ROOF + 3, 60)
for name, axis, fixed, a0, a1 in (("TippleN", "x", -45, -134, -122), ("TippleS", "x", -5, -134, -122),
                                  ("TippleE", "z", -122, -45, -5)):
    clip_wall("Edge_" + name, axis, fixed, a0, a1, LOFT + 3, 60)

# ==========================================================================
# THE EASTER EGG, "The Night Shift" (see docs/ZOMBIES.md)
# ==========================================================================
CAN = {"Step": 1, "Action": "shoot", "Health": 1, "MaxHealth": 1}
for name, pos in (("Gate", (-28.5, 6.5, -15)), ("Yard", (54, 7.5, -29.2)), ("Platform", (-71, 9.5, -22))):
    part("EggCan_" + name, pos, (0.8, 1, 0.8), [1.0, 0.4706, 0.1176], "Metal", tags=["ZombieEgg", "Destructible"],
         attrs=dict(CAN), CanCollide=False, CastShadow=False)
part("EggRadio", (20, 3.6, -86), (1.6, 1.2, 0.8), [0.2745, 0.2353, 0.1961], "Metal", tags=["ZombieEgg"],
     attrs={"Step": 2, "Action": "use", "Power": True, "Hold": 1.5, "Label": "Tune the radio",
            "Intro": "A radio crackles somewhere in the roundhouse.",
            "Hint": "\"...the lake keeps what the night shift lost. Feed it.\""},
     CanCollide=False)
part("EggSouls_Lake", (CX, 1.5, CZ - 1), (2, 2, 2), TELE_BLUE, "SmoothPlastic", tags=["ZombieEgg"],
     attrs={"Step": 3, "Action": "souls", "Souls": 12, "Radius": 20,
            "Hint": "Something surfaces at the end of the dock."},
     Transparency=1, CanCollide=False, CanQuery=False, CanTouch=False, CastShadow=False)
part("EggFuse", (CX, 0.9, CZ - 0.5), (0.6, 1, 0.6), [1.0, 0.8235, 0.2353], "Neon", tags=["ZombieEgg"],
     attrs={"Step": 4, "Action": "use", "Hidden": True, "Gives": "Fuse", "Label": "Take the fuse",
            "Hint": "It would fit the old breaker on the platform."},
     CanCollide=False, CastShadow=False)
part("EggBreaker", (-75, 4.5, -69.2), (1.6, 2.2, 0.6), [0.2157, 0.2275, 0.2431], "DiamondPlate", tags=["ZombieEgg"],
     attrs={"Step": 5, "Action": "use", "Needs": "Fuse", "Label": "Fit the fuse",
            "Hint": "\"Red, blue, green, yellow -- like the old shift lights.\""})
for colour, order, pos, size, color in (
    ("Red", 1, (-75, 5.5, 9.3), (1.2, 1.2, 0.4), [0.7843, 0.1569, 0.1569]),
    ("Blue", 2, (62, 5, -9.3), (1.2, 1.2, 0.4), [0.1569, 0.3529, 0.8627]),
    ("Green", 3, (-29.3, 5, -62), (0.4, 1.2, 1.2), [0.1961, 0.7059, 0.2745]),
    ("Yellow", 4, (-24, 5, -95.3), (1.2, 1.2, 0.4), [0.902, 0.7843, 0.1569]),
):
    part("EggLight_" + colour, pos, size, color, "Glass", tags=["ZombieEgg"],
         attrs={"Step": 6, "Action": "knife", "Order": order}, CanCollide=True, CastShadow=False)
# THE HIDDEN SONG: three small boxes tucked away; hold use on each (no
# prompt shows), the third plays the map's song (Gamemodes/Zombies/Song).
for name, pos in (("Gatehouse", (26.5, 0.35, -21)), ("Yard", (60, 0.35, -40)), ("Roundhouse", (16, 0.35, -88))):
    part("SongEgg_" + name, pos, (0.8, 0.7, 0.6), [0.4706, 0.1569, 0.1569], "Fabric", tags=["ZombieSongEgg"],
         CanCollide=False, CastShadow=False)
part("EggLocker", (24, 3.5, -18.6), (3, 7, 1.6), [0.3529, 0.3922, 0.4314], "Metal", tags=["ZombieEggReward"],
     attrs={"Points": 5000, "Perks": "all", "Weapon": "Railgun, negev", "Label": "Open the foreman's locker",
            "Hint": "The foreman's locker swings open in the gatehouse."})

# ==========================================================================
# THE TELEPORTER'S ROOM, off the map: where the teleporter sends you, and the
# only UPGRADER there is.
# ==========================================================================
BONUS_WALL = [0.1412, 0.1569, 0.2039]
box("Bonus_Floor", 440, 480, -60, -20, -1, 0.05, [0.1569, 0.1725, 0.2196], "DiamondPlate")
box("Bonus_Roof", 439, 481, -61, -19, 14, 15, [0.1176, 0.1255, 0.1569], "Concrete", CastShadow=False)
wall("Bonus_WallN", "x", -60, 440, 480, 14, [], BONUS_WALL, "Concrete")
wall("Bonus_WallS", "x", -20, 440, 480, 14, [], BONUS_WALL, "Concrete")
wall("Bonus_WallW", "z", 440, -60, -20, 14, [], BONUS_WALL, "Concrete")
wall("Bonus_WallE", "z", 480, -60, -20, 14, [], BONUS_WALL, "Concrete")
for i, (x, z, along_x) in enumerate(((440.6, -40, False), (479.4, -40, False), (460, -20.6, True)), start=1):
    for j, y in enumerate((3, 6, 9), start=1):
        part("Bonus_Strip%d_%d" % (i, j), (x, y, z), (38, 0.3, 0.2) if along_x else (0.2, 0.3, 38), TELE_BLUE, "Neon",
             CanCollide=False, CanQuery=False, CastShadow=False)
# The dais the Upgrader stands on, coils either side of it.
box("Bonus_Dais", 450, 470, -59.5, -51, 0, 0.6, [0.2353, 0.251, 0.3137], "DiamondPlate")
for i, x in enumerate((448, 472), start=1):
    part("Bonus_Coil%d" % i, (x, 5, -56), (3, 10, 3), [0.3098, 0.349, 0.4314], "Metal")
    for j, y in enumerate((2, 4.5, 7), start=1):
        part("Bonus_Coil%dRing%d" % (i, j), (x, y, -56), (3.8, 0.5, 3.8), TELE_BLUE, "Neon", CanCollide=False, CanQuery=False, CastShadow=False)
    part("Bonus_Coil%dTip" % i, (x, 11, -56), (2, 2, 2), [0.8, 0.95, 1.0], "Neon", tags=["LightGlare"],
         children=[point_light(1.6, 26, [0.55, 0.8, 1.0])], CanCollide=False, CanQuery=False, CastShadow=False)
# The gun slides in from the room (south) and back out, lying across the
# way it moves (GunIn -> GunInside, GunInside -> GunOut).
part("Upgrader", (460, 3.1, -56), (3, 5, 3), [0.2353, 0.251, 0.3137], "DiamondPlate", tags=["ZombieUpgrader"],
     attrs={"Cost": 5000, "Power": True},
     children=[attachment("GunIn", (0, 0.4, 2.4)), attachment("GunInside", (0, 0.4, 0)), attachment("GunOut", (0, 0.4, 2.1))])
part("Bonus_Sign", (460, 9, -59.3), (14, 2.6, 0.3), [0.0784, 0.0941, 0.1373], "SmoothPlastic",
     children=[sign("Back", "UPGRADER", 40, (0.6, 0.88, 1.0))], CanCollide=False, CastShadow=False)
for i, x in enumerate((451, 469), start=1):
    ceiling_lamp("Bonus_Lamp%d" % i, (x, 13.7, -36), (5, 0.3, 5), False, 1.8, 34)
for i, x in enumerate((453, 467), start=1):
    part("TeleportDest_Depot%d" % i, (x, 0.25, -31), (6, 0.4, 6), TELE_BLUE, "Neon", tags=["ZombieTeleportDest"],
         attrs={"Teleporter": "Depot"}, CanCollide=False, CastShadow=False)
part("TeleportCamera_Depot", (443, 10, -23), (1, 1, 2), [1.0, 0.8392, 0.3529], "Neon",
     tags=["ZombieTeleportCamera"], attrs={"Teleporter": "Depot"}, ori=look_at((443, 10, -23), (461, 3, -52)),
     CanCollide=False, CanQuery=False, CanTouch=False, Transparency=1, CastShadow=False)

# ==========================================================================
# THE SHIELD: three parts round the map (Craftables: shield), built at the
# Gatehouse's workbench. Each part spot is an invisible marker: the game
# puts the part's look on it (the shield model's Body, Top, Bottom). The
# bottom has two spots -- one of them, picked each game, holds it.
# ==========================================================================
def craft_part(name, piece, pos, yaw=None):
    part("CraftPart_" + name, pos, (1, 1, 1), [1.0, 0.8235, 0.2353], "SmoothPlastic", tags=["CraftPart"],
         attrs={"Craftable": "shield", "Part": piece}, ori=yaw, Transparency=1, CanCollide=False, CanTouch=False)


part("Workbench", (-21, 1.5, -15), (6, 3, 3), [0.3843, 0.2863, 0.2], "WoodPlanks", tags=["CraftBench"],
     attrs={"Craftable": ""},
     # The built shield stands on it, its face to the room (east).
     children=[attachment("CraftSpot", (0, 3.1, 0), yaw_to(-1, 0))])
part("Workbench_Vice", (-23.4, 3.35, -15), (0.8, 0.7, 0.8), METAL, "Metal")
part("Workbench_Board", (-21, 5, -16.4), (5, 3, 0.2), [0.2745, 0.2275, 0.1765], "WoodPlanks")
craft_part("Body", "body", (-48, 2.75, -60), yaw_to(1, 0.3))
craft_part("Top", "top", (42, 3.2, 4), yaw_to(0.4, 1))
craft_part("Bottom_Hall", "bottom", (17.4, 3.2, -86))
craft_part("Bottom_Lake", "bottom", (-28, 1.7, -140))

# Under it all: whoever gets out of the map dies there, not falls for ever.
part("DeathBarrier_Under", (130, -60, -84), (2048, 8, 2048), [1, 0.2, 0.2], "SmoothPlastic", tags=["DeathBarrier"],
     attrs={"BarrierFor": "all", "BarrierCause": "fell out of the world"},
     CanCollide=False, CanQuery=False, CanTouch=False, Transparency=1, CastShadow=False)

# ==========================================================================
# THE REGION: night lighting for the whole map
# ==========================================================================
region = {
    "name": "Depot", "className": "Configuration",
    "properties": {"Tags": {"Tags": ["GlacierRegion"]}},
    "attributes": {
        "DisplayName": "The Depot", "Priority": 0, "IsDefault": True,
        "Lighting_ClockTime": 0.4, "Lighting_Brightness": 0.4,
        "Lighting_Ambient": {"Color3": [0.1098, 0.1098, 0.1412]},
        "Lighting_OutdoorAmbient": {"Color3": [0.1804, 0.1882, 0.2353]},
        "Lighting_ExposureCompensation": 0.1,
        "Lighting_FogColor": {"Color3": [0.0549, 0.0627, 0.0784]},
        "Lighting_FogStart": 25, "Lighting_FogEnd": 260,
        "Ambience_Loop": "", "Ambience_OneShots": "",
    },
}

# WHERE YOU ARE, by name (under the minimap): regions with a name and nothing
# else, so the light and the air stay the whole map's. A higher Priority wins
# where two overlap. (x0, y0, z0) .. (x1, y1, z1).
AREAS = [
    ("Gatehouse", "The Gatehouse", (-30, -1.5, -20), (30, 12.5, 20), 1),
    ("Platform", "The Platform", (-90, -1.5, -70), (-30, 12.5, 10), 1),
    ("Yard", "The Yard", (30, -1.5, -70), (95, 60, 10), 1),
    ("Roundhouse", "The Roundhouse", (-30, -1.5, -90), (30, 16.5, -20), 2),
    ("Lake", "The Lake", (-70, -8, -172), (70, 24, -90), 1),
    ("FarShore", "The Far Shore", (-70, -1.5, -205), (70, 24, -172), 1),
    ("Coalyard", "The Coalyard", (-190, -14, -87), (-90, 60, 37), 1),
    ("CoalPit", "The Coal Pit", (-190, -14, -80), (-112, -5, 30), 2),
    ("Undercroft", "The Undercroft", (-112, -14, -78), (128, -1.5, -28), 3),
    ("Hill", "The Hill", (95, -1.5, -91), (205, 60, 40), 1),
    ("HillTop", "The Hilltop", (165, 16, -60), (205, 60, 10), 2),
    ("RoofPlatform", "The Rooftops", (-90, 12.5, -70), (-30, 50, 10), 3),
    ("RoofGatehouse", "The Rooftops", (-30, 12.5, -20), (30, 50, 20), 3),
    ("RoofRoundhouse", "The Rooftops", (-30, 16.5, -90), (30, 50, -20), 3),
    ("Viaduct", "The Viaduct", (-110, 24, -168), (110, 60, -150), 4),
    ("Tipple", "The Tipple", (-179, 13, -46), (-121, 60, -4), 4),
    ("TeleporterRoom", "The Teleporter Room", (439, -2, -61), (481, 16, -19), 1),
]
areas = [{
    "name": "Area_" + name, "className": "Configuration", "properties": {"Tags": {"Tags": ["GlacierRegion"]}},
    "attributes": {"DisplayName": label, "Priority": priority, "Min": {"Vector3": list(lo)}, "Max": {"Vector3": list(hi)}},
} for name, label, lo, hi, priority in AREAS]

names = [p["name"] for p in parts]
dupes = sorted({n for n in names if names.count(n) > 1})
assert not dupes, "duplicate part names: %s" % dupes

model = {"className": "Folder", "children": parts + [region] + areas, "attributes": {"MapImage": "118119011711709", "MapTopDown": "133858391771275", "OnlyFor": "examples", "Weather": "downpour"}}
with open(OUT, "w") as f:
    f.write(json.dumps(model, indent=1))
    f.write("\n")
print("wrote %s: %d parts" % (os.path.relpath(OUT, ROOT), len(parts)))
