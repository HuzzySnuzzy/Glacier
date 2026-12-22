#!/usr/bin/env python3
"""Builds the Zombies pack's test map, Zombies_Depot, from this one script:

    python3 tools/build_depot.py

writes src/ServerStorage/Packs/Zombies/Maps/Zombies_Depot.model.json. Change
the layout here and run it again rather than editing the JSON by hand.

THE DEPOT, a rail freight depot at night, north up (-Z):

                       +-------- THE LAKE --------+    fenced, open air
                       |  pond, dock, MAINFRAME   |    (far end: the link)
                       +-----------[door]---------+
    +-- PLATFORM --+   |                          |   +---- YARD ----+
    | boxcar, lane |   |       ROUNDHOUSE         |   | truck, trap, |
    | perks, the   [door]  turntable + TELEPORTER [door] signal box |
    | Upgrader     |   |  pillars to circle round |   | (POWER)      |
    |              |   +--------------------------+   |              |
    |              [door]       GATEHOUSE        [door]              |
    +--------------+   |   the start: 4 windows   |   +--------------+
                       +--------------------------+

The start opens both ways (Platform, Yard); each wing opens into the
Roundhouse, the hub, so the map ends up a loop you can run round; the
Roundhouse opens north onto the lake, where the teleporter's mainframe is.
Every window has its zombie spawn out of sight behind a cover wall, with a
dirt path round it. Every piece is a plain box to swap for your own models.
"""
import json
import math
import os

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
OUT = os.path.join(ROOT, "src", "ServerStorage", "Packs", "Zombies", "Maps", "Zombies_Depot.model.json")

IDENT = [[1, 0, 0], [0, 1, 0], [0, 0, 1]]
parts = []


def rgb(r, g, b):
    return [round(r / 255, 4), round(g / 255, 4), round(b / 255, 4)]


def num(v):
    v = round(float(v), 3)
    return int(v) if v == int(v) else v


def part(name, pos, size, color, material, tags=None, attrs=None, children=None, ori=None, **props):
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
    node = {"name": name, "className": "Part", "properties": p}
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


def wall_buy(name, weapon, cost, pos, face):
    """A gun on a wall; `face` is the side that looks into the room."""
    size = (0.2, 2.2, 5) if face in ("Left", "Right") else (5, 2.2, 0.2)
    part("WallBuy_" + name, pos, size, [0.1569, 0.1569, 0.1725], "SmoothPlastic", tags=["ZombieWallBuy"],
         attrs={"Weapon": weapon, "Cost": cost},
         children=[sign(face, "%s\n%d" % (weapon, cost), 40, (1, 0.85, 0.35))])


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


# ==========================================================================
# THE GROUND (round the pond's hole)
# ==========================================================================
GX0, GX1, GZ0, GZ1 = -130, 135, -175, 60
PX0, PX1, PZ0, PZ1 = -18, 18, -134.5, -101.5     # the pond's banks, outside
part("Ground_North", ((GX0 + GX1) / 2, -0.5, (GZ0 + PZ0) / 2), (GX1 - GX0, 1, PZ0 - GZ0), GROUND, "Ground")
part("Ground_South", ((GX0 + GX1) / 2, -0.5, (PZ1 + GZ1) / 2), (GX1 - GX0, 1, GZ1 - PZ1), GROUND, "Ground")
part("Ground_West", ((GX0 + PX0) / 2, -0.5, (PZ0 + PZ1) / 2), (PX0 - GX0, 1, PZ1 - PZ0), GROUND, "Ground")
part("Ground_East", ((PX1 + GX1) / 2, -0.5, (PZ0 + PZ1) / 2), (GX1 - PX1, 1, PZ1 - PZ0), GROUND, "Ground")

# ==========================================================================
# THE WALL LINES shared between rooms
#   x = -30 : Roundhouse | Platform | Gatehouse (west)    z -90 .. 20
#   x =  30 : Roundhouse | Yard     | Gatehouse (east)    z -90 .. 20
#   z = -20 : Gatehouse | Roundhouse                       x -30 .. 30
# ==========================================================================
wall("Wall_West", "z", -30, -90, 20, 16, [(-80, WIN_W, WIN_TOP, WIN_SILL), (-45, DOOR_W, DOOR_TOP),
                                          (-4, DOOR_W, DOOR_TOP), (15, WIN_W, WIN_TOP, WIN_SILL)])
wall("Wall_East", "z", 30, -90, 20, 16, [(-80, WIN_W, WIN_TOP, WIN_SILL), (-45, DOOR_W, DOOR_TOP),
                                        (-4, DOOR_W, DOOR_TOP), (15, WIN_W, WIN_TOP, WIN_SILL)])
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
part("Gate_Desk1", (-16, 1.5, 9), (6, 3, 3), [0.4314, 0.3137, 0.2157], "Wood")
part("Gate_Desk2", (16, 1.5, 9), (6, 3, 3), [0.4314, 0.3137, 0.2157], "Wood")
part("Gate_Counter", (0, 1.75, -8), (10, 3.5, 2), [0.3529, 0.3333, 0.3137], "Wood")
part("Gate_Cabinet", (-28.5, 3, -15), (2, 6, 4), METAL, "Metal")
for i, (x, z) in enumerate(((-12, -8), (12, -8), (-12, 9), (12, 9)), start=1):
    ceiling_lamp("Gate_Lamp%d" % i, (x, 11.7, z), (6, 0.3, 1.2), False)

# ==========================================================================
# THE PLATFORM: the west wing. A boxcar on the loading lane with room to
# run round it; two perks, two guns, the Upgrader in the far corner.
# ==========================================================================
part("Platform_Floor", (-60, -0.45, -30), (60, 1, 80), [0.3294, 0.3176, 0.302], "Concrete")
part("Platform_Roof", (-60, 12.5, -30), (61, 1, 81), [0.3137, 0.3059, 0.2902], "Concrete")
wall("Platform_North", "x", -70, -90, -30, 12, [(-60, WIN_W, WIN_TOP, WIN_SILL)])
wall("Platform_West", "z", -90, -70, 10, 12, [(-50, WIN_W, WIN_TOP, WIN_SILL), (-15, WIN_W, WIN_TOP, WIN_SILL)])
wall("Platform_South", "x", 10, -90, -30, 12, [(-60, WIN_W, WIN_TOP, WIN_SILL)])
window("PlatformNorth", "x", -70, -60, "Platform", -1)
window("PlatformWest_1", "z", -90, -50, "Platform", -1)
window("PlatformWest_2", "z", -90, -15, "Platform", -1)
window("PlatformSouth", "x", 10, -60, "Platform", 1)
part("Platform_Boxcar", (-71, 4.5, -35), (10, 9, 30), [0.4196, 0.2, 0.149], "Metal")
npc_clip("Boxcar", (-71, 4.5, -35), (12, 9, 32))
part("Platform_EdgeLine", (-65.6, 0.08, -35), (0.4, 0.06, 40), [0.9, 0.75, 0.15], "SmoothPlastic", **DECOR)
part("Platform_Pallets", (-48, 0.75, -60), (6, 1.5, 6), [0.5098, 0.3922, 0.2353], "WoodPlanks")
npc_clip("PlatformPallets", (-48, 2, -60), (8, 4, 8))
perk("quickhands", (-32, 3.5, -60), "Left")
perk("secondwind", (-32, 3.5, -28), "Left")
wall_buy("Glock", "glock", 400, (-45, 4.5, 9.35), "Front")
wall_buy("Flintlock", "flintlock", 800, (-45, 4.5, -69.35), "Back")
crate("Platform", (-36, 1.25, 8.5), True)
# The gun slides in from the room (east) and back out, lying across the
# way it moves (GunIn -> GunInside, GunInside -> GunOut).
part("Upgrader", (-86, 2.5, -66), (3, 5, 3), [0.2353, 0.251, 0.3137], "DiamondPlate", tags=["ZombieUpgrader"],
     attrs={"Cost": 5000, "Power": True},
     children=[attachment("GunIn", (2.4, 0.4, 0), yaw_to(1, 0)),
               attachment("GunInside", (0, 0.4, 0), yaw_to(1, 0)),
               attachment("GunOut", (2.1, 0.4, 0), yaw_to(1, 0))])
ceiling_lamp("Platform_Lamp1", (-48, 11.7, -50), (6, 0.3, 1.2), False)
ceiling_lamp("Platform_Lamp2", (-48, 11.7, -15), (6, 0.3, 1.2), False)
ceiling_lamp("Platform_Lamp3", (-82, 11.7, -55), (1.2, 0.3, 6), True)
ceiling_lamp("Platform_Lamp4", (-82, 11.7, -15), (1.2, 0.3, 6), True)

# ==========================================================================
# THE YARD: the east wing, open air in a fence. The truck, a container,
# the trap on the lane to the Roundhouse, the power in the signal box.
# ==========================================================================
part("Yard_Gravel", (62.5, -0.45, -30), (65, 1, 80), [0.3451, 0.3294, 0.298], "Pebble")
wall("Yard_FenceNorth", "x", -70, 30, 95, 10, [(62, WIN_W, WIN_TOP, WIN_SILL)], FENCE, "CorrodedMetal")
wall("Yard_FenceEast", "z", 95, -70, 10, 10, [(-50, WIN_W, WIN_TOP, WIN_SILL), (-15, WIN_W, WIN_TOP, WIN_SILL)], FENCE, "CorrodedMetal")
wall("Yard_FenceSouth", "x", 10, 30, 95, 10, [(62, WIN_W, WIN_TOP, WIN_SILL)], FENCE, "CorrodedMetal")
window("YardNorth", "x", -70, 62, "Yard", -1)
window("YardEast_1", "z", 95, -50, "Yard", 1)
window("YardEast_2", "z", 95, -15, "Yard", 1)
window("YardSouth", "x", 10, 62, "Yard", 1)
part("Yard_Truck", (54, 3.5, -22), (8, 7, 16), [0.2353, 0.2745, 0.2431], "Metal")
npc_clip("Truck", (54, 3.5, -22), (10, 7, 18))
player_clip("TruckRoof", (54, 11, -22), (8, 8, 16))
part("Yard_Container", (76, 4.5, -38), (8, 9, 20), [0.1843, 0.3098, 0.4], "CorrodedMetal")
npc_clip("Container", (76, 4.5, -38), (10, 9, 22))
part("Yard_Pallets", (68, 0.75, -6), (6, 1.5, 6), [0.5098, 0.3922, 0.2353], "WoodPlanks")
npc_clip("YardPallets", (68, 2, -6), (8, 4, 8))
part("Yard_Drums", (42, 1.5, 4), (3, 3, 3), [0.5882, 0.1569, 0.1176], "Metal")
npc_clip("Drums", (42, 2, 4), (5, 4, 5))
# The signal box: the power switch on its west face.
part("Yard_SignalBox", (88, 4.5, -62), (10, 9, 8), [0.2902, 0.2627, 0.2235], "WoodPlanks")
part("Yard_SignalBoxRoof", (88, 9.25, -62), (11, 0.5, 9), [0.1765, 0.1608, 0.1412], "Metal")
# Clear of the power switch on its west face (x 82.4-83).
npc_clip("SignalBox", (88.5, 4.5, -62), (11, 9, 10))
part("PowerSwitch", (82.7, 4, -62), (0.6, 3, 2), [0.902, 0.7451, 0.1569], "SmoothPlastic", tags=["ZombiePower"],
     children=[sign("Left", "POWER", 30, (0.1, 0.1, 0.1))])
perk("ironhide", (93, 3.5, -32), "Left")
perk("rapidround", (93, 3.5, 0), "Left")
wall_buy("AK47", "ak47", 1400, (30.65, 4.5, -20), "Right")
crate("Yard", (84, 1.25, 6), True)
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
dig_spawn("Yard", 52, -55, "Yard")
floodlight("Yard_Flood1", (34, 9.5, -66))
floodlight("Yard_Flood2", (91, 9.5, 6))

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
door("Lake", "x", -90, 0, 1250, "Lake, Platform")
part("Hall_Turntable", (0, 0.06, -55), (22, 0.1, 22), [0.2353, 0.2353, 0.2471], "DiamondPlate", **DECOR)
part("Hall_Rail1", (-2.5, 0.12, -55), (0.5, 0.06, 22), [0.45, 0.42, 0.38], "Metal", **DECOR)
part("Hall_Rail2", (2.5, 0.12, -55), (0.5, 0.06, 22), [0.45, 0.42, 0.38], "Metal", **DECOR)
for i, (x, z) in enumerate(((-16, -38), (16, -38), (-16, -72), (16, -72)), start=1):
    part("Hall_Pillar%d" % i, (x, 8, z), (3, 16, 3), [0.4, 0.3804, 0.3529], "Concrete")
part("TeleportPad_Depot", (0, 0.25, -55), (8, 0.4, 8), [0.3098, 0.349, 0.4314], "DiamondPlate",
     tags=["ZombieTeleporter"],
     attrs={"Teleporter": "Depot", "Cost": 0, "Power": True, "LinkTime": 30, "Warmup": 3, "Radius": 6,
            "SceneTime": 2.5, "Duration": 25, "Cooldown": 60, "ShelterTime": 3, "Reward": "powerup"})
part("TeleportPad_DepotRing", (0, 0.47, -55), (6.5, 0.05, 6.5), TELE_BLUE, "Neon",
     CanCollide=False, CanQuery=False, CastShadow=False, Transparency=0.4)
perk("fleetfoot", (-20, 3.5, -22), "Front")
perk("thirdhand", (20, 3.5, -22), "Front")
wall_buy("Negev", "negev", 3000, (-16, 4.5, -89.35), "Back")
part("Hall_Bench", (20, 1.5, -86), (8, 3, 3), [0.3529, 0.3333, 0.3137], "Metal")
ceiling_lamp("Hall_Lamp1", (-14, 15.7, -55), (8, 0.3, 1.5), True, 1.8, 40)
ceiling_lamp("Hall_Lamp2", (14, 15.7, -55), (8, 0.3, 1.5), True, 1.8, 40)
ceiling_lamp("Hall_Lamp3", (0, 15.7, -30), (6, 0.3, 1.2), False, 0.8, 26)
ceiling_lamp("Hall_Lamp4", (0, 15.7, -82), (6, 0.3, 1.2), False, 0.8, 26)

# ==========================================================================
# THE LAKE: the far end, open air in a fence. The pond (a shelf you wade,
# a pool you swim), the dock, and the teleporter's mainframe on the far
# fence: link the pad in the Roundhouse, then run here.
# ==========================================================================
wall("Lake_FenceWest", "z", -40, -150, -90, 10, [(-120, WIN_W, WIN_TOP, WIN_SILL)], FENCE, "CorrodedMetal")
wall("Lake_FenceEast", "z", 40, -150, -90, 10, [(-120, WIN_W, WIN_TOP, WIN_SILL)], FENCE, "CorrodedMetal")
wall("Lake_FenceNorth", "x", -150, -40, 40, 10, [(-22, WIN_W, WIN_TOP, WIN_SILL)], FENCE, "CorrodedMetal")
wall("Lake_FenceSouthW", "x", -90, -40, -30, 10, [], FENCE, "CorrodedMetal")
wall("Lake_FenceSouthE", "x", -90, 30, 40, 10, [], FENCE, "CorrodedMetal")
window("LakeWest", "z", -40, -120, "Lake", -1)
window("LakeEast", "z", 40, -120, "Lake", 1)
window("LakeNorth", "x", -150, -22, "Lake", -1)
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
part("Mainframe_Depot", (20, 3, -148.5), (4, 6, 2), [0.1961, 0.2196, 0.2745], "Metal", tags=["ZombieMainframe"],
     attrs={"Teleporter": "Depot"})
part("Mainframe_DepotScreen", (20, 4, -147.45), (3, 2, 0.1), TELE_BLUE, "Neon",
     CanCollide=False, CanQuery=False, CastShadow=False)
part("Lake_Board", (39.2, 3, -102), (0.6, 6, 6), WOOD, "WoodPlanks")
wall_buy("Hellock", "hellock", 2000, (38.8, 4, -102), "Left")
crate("Lake", (-37.5, 1.25, -104), False)
part("Lake_Bench", (-28, 0.75, -140), (6, 1.5, 2), WOOD, "Wood")
part("Lake_Rock1", (-30, 1.5, -128), (5, 3, 4), [0.3529, 0.3529, 0.3333], "Slate")
npc_clip("LakeRock", (-30, 2, -128), (7, 4, 6))
part("Lake_Rock2", (28, 1, -136), (4, 2, 3), [0.3529, 0.3529, 0.3333], "Slate")
part("Lake_Rock3", (26, 1.25, -110), (3, 2.5, 3), [0.3529, 0.3529, 0.3333], "Slate")
lamp_post("Lake_Lamp1", -24, -96)
lamp_post("Lake_Lamp2", 24, -142)
dig_spawn("Lake_1", -35, -137, "Lake")
dig_spawn("Lake_2", 22, -96, "Lake")

bounds("Yard", 30, 95, -70, 10)
bounds("Lake", -40, 40, -150, -90)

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
# THE BONUS ROOM, off the map: where the teleporter sends you
# ==========================================================================
BONUS_WALL = [0.1412, 0.1569, 0.2039]
part("Bonus_Floor", (300, -0.45, -40), (28, 1, 28), [0.1569, 0.1725, 0.2196], "DiamondPlate")
part("Bonus_Roof", (300, 12.5, -40), (30, 1, 30), [0.1176, 0.1255, 0.1569], "Concrete", CastShadow=False)
part("Bonus_WallN", (300, 6, -54.5), (30, 12, 1), BONUS_WALL, "Concrete")
part("Bonus_WallS", (300, 6, -25.5), (30, 12, 1), BONUS_WALL, "Concrete")
part("Bonus_WallW", (285.5, 6, -40), (1, 12, 28), BONUS_WALL, "Concrete")
part("Bonus_WallE", (314.5, 6, -40), (1, 12, 28), BONUS_WALL, "Concrete")
part("Bonus_Strip1", (286.1, 6, -40), (0.2, 0.4, 26), TELE_BLUE, "Neon", CanCollide=False, CanQuery=False,
     CastShadow=False)
part("Bonus_Strip2", (313.9, 6, -40), (0.2, 0.4, 26), TELE_BLUE, "Neon", CanCollide=False, CanQuery=False,
     CastShadow=False)
part("Bonus_Lamp", (300, 11.8, -40), (4, 0.3, 4), [0.7843, 0.902, 1.0], "SmoothPlastic",
     children=[point_light(2, 32, [0.7, 0.85, 1.0])], CanCollide=False, CastShadow=False)
part("TeleportDest_Depot", (300, 0.25, -34), (6, 0.4, 6), TELE_BLUE, "Neon", tags=["ZombieTeleportDest"],
     attrs={"Teleporter": "Depot"}, CanCollide=False, CastShadow=False)
part("TeleportCamera_Depot", (289, 8, -51), (1, 1, 2), [1.0, 0.8392, 0.3529], "Neon",
     tags=["ZombieTeleportCamera"], attrs={"Teleporter": "Depot"},
     ori=[[-0.83957, 0.15434, -0.52087], [0.0, 0.95879, 0.28411], [0.54325, 0.23853, -0.80497]],
     CanCollide=False, CanQuery=False, CanTouch=False, Transparency=1, CastShadow=False)

# ==========================================================================
# THE REGION: night lighting for the whole map
# ==========================================================================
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

# ==========================================================================
# A JUMP PAD in the Yard (GlacierModules/JumpPads): from by the start's door
# up over the container to the signal box end, for players and zombies
# alike. Its Landing and Curve attachments shape the flight (Dev Tools'
# debug view, Jump pads, draws it).
# ==========================================================================
part("JumpPad_Yard", (62, 0.25, 2), (6, 0.5, 6), [0.3176, 0.7529, 1.0], "Neon", tags=["JumpPad"],
     attrs={"Who": "Both", "Time": 1.6, "Charge": 0, "ActiveFor": 0, "Cooldown": 0.5},
     children=[attachment("Curve1", (2, 30, -12)), attachment("Curve2", (6, 30, -40)),
               attachment("Landing", (4, 0.35, -58))])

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
        "Lighting_FogStart": 25, "Lighting_FogEnd": 230,
        "Ambience_Loop": "", "Ambience_OneShots": "",
    },
}

names = [p["name"] for p in parts]
dupes = sorted({n for n in names if names.count(n) > 1})
assert not dupes, "duplicate part names: %s" % dupes

model = {"className": "Folder", "children": parts + [region], "attributes": {"MapImage": "117456070331908", "OnlyFor": "examples", "Weather": "downpour"}}
with open(OUT, "w") as f:
    f.write(json.dumps(model, indent=1))
    f.write("\n")
print("wrote %s: %d parts" % (os.path.relpath(OUT, ROOT), len(parts)))
