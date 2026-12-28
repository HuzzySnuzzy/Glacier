#!/usr/bin/env python3
"""tools/build_picks.py: the Tycoon pack's eight picks (Packs/Tycoon/Weapons/*.model.json) and
the two things to use beside them (Packs/Tycoon/Items/*.model.json).

Each is a handle along Z, the hand at its -Z end (Grip) and the head at +Z: a point that
curves down to -X, an adze at +X. What the point does in your hands follows from that:
-X is AWAY from you, at what you swing at (IcePick.luau's holdLike and bodyGrip count on
it). Run it again after a change here:  python3 tools/build_picks.py
"""
import json
import math
import os

PACK = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "src/ServerStorage/Packs/Tycoon")
GRIP = (0.1, 0.1, 0.11)


def part(name, size, at, colour, material="Metal", turn=0.0, wedge=False, **extra):
    """`turn`: degrees about Y. A wedge's thin edge is at its far end along -X, its straight
    side out (+Z) and the slope towards the hand."""
    c, s = math.cos(math.radians(turn)), math.sin(math.radians(turn))
    # Rows of a turn about Y: (c 0 s / 0 1 0 / -s 0 c).
    rot = [[c, 0, s], [0, 1, 0], [-s, 0, c]]
    if wedge:
        # Its own -Z out along -X, its own +Y towards the hand (-Z).
        own = [[0, 0, 1], [-1, 0, 0], [0, -1, 0]]
        rot = [[sum(rot[i][k] * own[k][j] for k in range(3)) for j in range(3)] for i in range(3)]
        size = (size[1], size[2], size[0])
    props = {
        "Size": [round(v, 4) for v in size], "Color": list(colour), "Material": material, "Anchored": True,
        "TopSurface": "Smooth", "BottomSurface": "Smooth",
        "CFrame": {"CFrame": {"position": [round(v, 4) for v in at], "orientation": [[round(v, 6) + 0.0 for v in r] for r in rot]}},
    }
    props.update(extra)
    return {"name": name, "className": "WedgePart" if wedge else "Part", "properties": props}


def pick(wood, metal, glow=None):
    out = [
        part("Handle", (0.2, 0.16, 2.6), (0, 0, 0), wood, "Wood"),
        part("Grip", (0.24, 0.2, 0.7), (0, 0, -0.85), GRIP, "Fabric"),
        part("Pommel", (0.26, 0.22, 0.1), (0, 0, -1.25), metal),
        part("Collar", (0.34, 0.26, 0.4), (0, 0, 1.08), metal),
        # The point: three lengths, each thinner and bent further down.
        part("Head", (0.5, 0.2, 0.26), (-0.34, 0, 1.13), metal, turn=-6),
        part("Neck", (0.44, 0.16, 0.21), (-0.74, 0, 1.06), metal, turn=-15),
        part("Point", (0.52, 0.11, 0.17), (-1.16, 0, 0.92), metal, turn=-25, wedge=True),
        # The adze: short, wide and flat.
        part("Heel", (0.34, 0.18, 0.2), (0.3, 0, 1.12), metal, turn=8),
        part("Adze", (0.3, 0.4, 0.08), (0.56, 0, 1.06), metal, turn=18),
    ]
    if glow:
        out += [
            part("Glow", (0.3, 0.28, 0.07), (0, 0, 1.2), glow, "Neon", CastShadow=False),
            part("Vein", (0.42, 0.17, 0.05), (-0.74, 0, 1.08), glow, "Neon", turn=-15, CastShadow=False),
        ]
    return {"className": "Model", "children": out}


PICKS = {
    "IcePick": pick((0.44, 0.31, 0.2), (0.45, 0.47, 0.5)),
    "SteelPick": pick((0.32, 0.24, 0.18), (0.62, 0.66, 0.72)),
    "ReinforcedPick": pick((0.16, 0.16, 0.18), (0.2, 0.21, 0.24), (1.0, 0.42, 0.12)),
    "CrystalPick": pick((0.14, 0.18, 0.26), (0.55, 0.86, 1.0), (0.45, 0.92, 1.0)),
    "AuroraPick": pick((0.12, 0.2, 0.2), (0.36, 0.9, 0.7), (0.4, 1.0, 0.72)),
    "ObsidianPick": pick((0.2, 0.12, 0.3), (0.1, 0.08, 0.14), (0.66, 0.42, 1.0)),
    "Tidebreaker": pick((0.42, 0.36, 0.26), (0.1, 0.56, 0.54), (0.24, 0.9, 0.84)),
    "Thunderhead": pick((0.1, 0.1, 0.14), (0.86, 0.8, 0.3), (1.0, 0.96, 0.4)),
}

# Held the same way: along Z, the hand round the middle, the top at +Z.
def model(*parts):
    return {"className": "Model", "children": list(parts)}


ITEMS = {
    "Thermos": model(
        part("Flask", (0.42, 0.42, 1.0), (0, 0, 0), (0.12, 0.34, 0.6)),
        part("Band", (0.46, 0.46, 0.12), (0, 0, 0.22), (0.86, 0.88, 0.92)),
        part("Foot", (0.44, 0.44, 0.1), (0, 0, -0.5), (0.86, 0.88, 0.92)),
        part("Neck", (0.32, 0.32, 0.12), (0, 0, 0.56), (0.86, 0.88, 0.92)),
        part("Cap", (0.38, 0.38, 0.26), (0, 0, 0.74), (0.93, 0.95, 0.98), "SmoothPlastic"),
        part("Flake", (0.44, 0.16, 0.16), (0, 0, -0.14), (0.7, 0.94, 1.0), "Neon", turn=0, CastShadow=False),
    ),
    "Dynamite": model(
        part("Stick", (0.24, 0.24, 1.1), (0, 0, 0), (0.72, 0.14, 0.12), "SmoothPlastic"),
        part("Stick2", (0.24, 0.24, 1.1), (0.24, 0, -0.02), (0.66, 0.12, 0.1), "SmoothPlastic"),
        part("Stick3", (0.24, 0.24, 1.1), (0.12, 0.22, -0.01), (0.78, 0.17, 0.14), "SmoothPlastic"),
        part("Tape", (0.52, 0.5, 0.14), (0.12, 0.1, 0.22), (0.12, 0.12, 0.13), "Fabric"),
        part("Tape2", (0.52, 0.5, 0.14), (0.12, 0.1, -0.3), (0.12, 0.12, 0.13), "Fabric"),
        part("Fuse", (0.06, 0.06, 0.34), (0.12, 0.1, 0.7), (0.8, 0.74, 0.6), "Fabric"),
        part("Spark", (0.12, 0.12, 0.1), (0.12, 0.1, 0.9), (1.0, 0.76, 0.3), "Neon", CastShadow=False),
    ),
}

if __name__ == "__main__":
    for folder, models in (("Weapons", PICKS), ("Items", ITEMS)):
        for name, one in models.items():
            with open(os.path.join(PACK, folder, name + ".model.json"), "w") as f:
                json.dump(one, f, indent=1)
                f.write("\n")
            print(name, len(one["children"]), "parts")
