"""tools/art/ink/depot.py: the Depot's own parts, for trace.c -- the places in
the comic are the map's (Zombies_Depot.model.json), as it is played."""
import json
import os

HERE = os.path.dirname(os.path.abspath(__file__))
MAP = os.path.join(HERE, "..", "..", "..", "src/ServerStorage/Packs/Zombies/Maps/Zombies_Depot.model.json")
SKIP = {"NPCClip", "PlayerOnlyClip", "PlayerClip", "ZombieSpawn", "Trigger", "DeathBarrier", "CraftPart", "spawn_any", "ZombieTeleportCamera", "GlacierRegion"}
STUFF = {"WoodPlanks": 41, "Wood": 41, "Brick": 42, "Grass": 43, "LeafyGrass": 43, "Ground": 43, "Mud": 43, "Neon": 44, "Glass": 45,
         "Metal": 46, "DiamondPlate": 46, "CorrodedMetal": 46, "Slate": 47, "Basalt": 47, "Rock": 47}


def parts(near=None, reach=1e9, skip=()):
    """[(name, tags, colour, material, centre, size, rotation rows, wedge)] of
    what can be seen, within `reach` of `near`."""
    out = []

    def walk(n):
        p = n.get("properties", {})
        tags = set((p.get("Tags") or {}).get("Tags", [])) if isinstance(p.get("Tags"), dict) else set()
        if n.get("className") in ("Part", "WedgePart") and "Size" in p and "CFrame" in p:
            t = float(p.get("Transparency", 0) or 0)
            name = n.get("name", "")
            c, s = p["CFrame"]["CFrame"], p["Size"]
            pos, rot = c["position"], c.get("orientation") or [[1, 0, 0], [0, 1, 0], [0, 0, 1]]
            if t < 0.9 and not tags & SKIP and not any(name.startswith(k) for k in skip):
                if near is None or sum(max(abs(a - b) - q / 2, 0) ** 2 for a, b, q in zip(pos, near, s)) < reach * reach:
                    out.append((name, tags, p.get("Color") or [0.6] * 3, p.get("Material", "Plastic"), pos, s, rot, n["className"] == "WedgePart"))
        for k in n.get("children", []) or []:
            walk(k)
    with open(MAP) as f:
        walk(json.load(f))
    return out


def lines(ps, first=0):
    out = []
    for i, (name, tags, col, mat, pos, s, rot, wedge) in enumerate(ps):
        m = 48 if "Water" in tags else STUFF.get(mat, 40)
        out.append("box %d %d %s %s %s %d" % (first + i, m, " ".join("%.4f" % q for q in pos), " ".join("%.4f" % (q / 2) for q in s),
                                             " ".join("%.6f" % q for r in rot for q in r), wedge))
    return out
