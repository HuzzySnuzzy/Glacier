#!/usr/bin/env python3
"""Walks the Multiplayer pack's maps (tools/build_mp_maps.py's models) and
says what is wrong with them. Run after a change, and by
tools/check_place.py; the walker is check_depot's.

    python3 tools/check_mp_maps.py          FAIL lines, or a summary each

WHAT IT CHECKS
  - the spawns, hardpoints, flags and bomb sites every mode needs are there
  - every spawn is in the open, with room to step off it the way it faces
  - from each side's end, everything is reached on foot: the other end, every
    zone, every bomb site (somewhere to stand and plant), the high ground
  - neither side is sent further than the other to the middle; the bomb
    sites are nearer those who defend them
  - nobody sees the other side from where they start
  - no player gets out, by any jump
  - there is something to bounce off (mv_bounce), the same on both halves
"""
import collections
import glob
import math
import os
import sys

import check_depot as walker

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
MAPS = os.path.join(ROOT, "src", "ServerStorage", "Packs", "Multiplayer", "Maps", "*.model.json")
NEED = {"spawn_CT": 6, "spawn_T": 6, "spawn_FFA": 8, "mp_hardpoint": 4, "mp_flag": 3, "mp_bombsite": 2}
# Up high, that should be got to: (x, y, z).
HIGH = {"MP_Icebreaker": [(6, 14, 0)], "MP_Foundry": [(0, 11, -23), (0, 11, 23), (-44, 11, -58), (44, 11, 58), (-60, 4, 70)]}
USE = 7.0


def load(path):
    import json
    with open(path) as f:
        data = json.load(f)
    parts = []

    def go(node):
        if node["className"] in ("Part", "WedgePart"):
            parts.append(walker.Part(node))
        for c in node.get("children", []):
            go(c)
    for c in data["children"]:
        go(c)
    return parts


def ramps(path):
    """Solid wedges without the engine's `slope` tag: it takes those for
    boxes, and nobody walks up them (tools/check_place.py says so too)."""
    import json
    bad = []

    def go(node):
        p = node.get("properties", {})
        tags = p.get("Tags", {})
        tags = tags.get("Tags", []) if isinstance(tags, dict) else tags
        if node["className"] == "WedgePart" and p.get("CanCollide") is not False and "slope" not in tags:
            bad.append("%s is a solid wedge without the slope tag" % node.get("name", "?"))
        for c in node.get("children", []):
            go(c)
    with open(path) as f:
        go(json.load(f))
    return bad


def steps(world, starts):
    """How many studs' steps to everywhere from `starts`, on foot."""
    seen, todo = {}, collections.deque()
    for s in starts:
        if s and s not in seen:
            seen[s] = 0
            todo.append(s)
    while todo:
        node = todo.popleft()
        for n, up in world.around(node):
            if up <= walker.STEP and n not in seen and world.fits(n):
                seen[n] = seen[node] + 1
                todo.append(n)
    return seen


def sees(world, a, b):
    """Is there a clear line between two points?"""
    n = int(math.dist(a, b) / 0.5)
    for i in range(1, n):
        t = i / n
        x, y, z = (a[k] + (b[k] - a[k]) * t for k in range(3))
        for lo, hi in world.body.get((math.floor(x), math.floor(z)), ()):
            if lo < y < hi:
                return False
    return True


def check(parts, name):
    bad = []
    tagged = collections.defaultdict(list)
    for p in parts:
        for t in p.tags:
            tagged[t].append(p)
    for tag, n in NEED.items():
        if len(tagged[tag]) < n:
            bad.append("%d %s, needs %d" % (len(tagged[tag]), tag, n))
    world = walker.World(parts, "player")
    at = {}
    for tag in ("spawn_CT", "spawn_T", "spawn_FFA", "spawn_any"):
        for p in tagged[tag]:
            node = world.gap(p.pos[0], p.pos[1], p.pos[2], 1.5)
            if node is None or not world.fits(node):
                bad.append("%s is not in the open" % p.name)
                continue
            at[p.name] = node
            fx, fz = -p.ori[0][2], -p.ori[2][2]
            for d in (2, 4, 6, 8):
                n = world.gap(p.pos[0] + fx * d, world.floor(node), p.pos[2] + fz * d, walker.STEP)
                if n is None or not world.fits(n):
                    bad.append("%s faces something %d studs off" % (p.name, d))
                    break
    ends = {t: [at[p.name] for p in tagged[t] if p.name in at] for t in ("spawn_CT", "spawn_T")}
    if not all(ends.values()):
        return bad, 0
    far = {t: steps(world, [ends[t][len(ends[t]) // 2]]) for t in ends}
    for t, seen in far.items():
        for n, node in at.items():
            if node not in seen:
                bad.append("%s is not reached from %s" % (n, t))
        for tag in ("mp_hardpoint", "mp_flag"):
            for p in tagged[tag]:
                inside = open_ = 0
                for x in range(math.floor(p.pos[0] - p.size[0] / 2) + 1, math.floor(p.pos[0] + p.size[0] / 2)):
                    for z in range(math.floor(p.pos[2] - p.size[2] / 2) + 1, math.floor(p.pos[2] + p.size[2] / 2)):
                        node = world.gap(x, p.pos[1] - p.size[1] / 2, z, 2)
                        inside += 1
                        open_ += node in seen
                if open_ < inside * 0.45:
                    bad.append("%s: only %d%% of it can be stood in from %s" % (p.name, 100 * open_ / max(inside, 1), t))
        for p in tagged["mp_bombsite"]:
            if not any(math.dist((n[0][0] + .5, world.floor(n) + 2, n[0][1] + .5), p.pos) < USE - 1.5 for n in seen):
                bad.append("%s cannot be stood at from %s" % (p.name, t))
        for x, y, z in HIGH.get(name, ()):
            if world.gap(x, y, z, 1) not in seen:
                bad.append("the high ground at %s is not reached from %s" % ((x, y, z), t))

    def reach(t, p):
        return min((d for n, d in far[t].items() if math.dist((n[0][0], n[0][1]), (p.pos[0], p.pos[2])) < 5 + max(p.size[0], p.size[2]) / 2
                    and abs(world.floor(n) - (p.pos[1] - p.size[1] / 2)) < 3), default=9999)
    for p in tagged["mp_bombsite"]:
        ct, t = reach("spawn_CT", p), reach("spawn_T", p)
        if ct >= t:
            bad.append("%s is nearer the attackers (%d steps to %d)" % (p.name, t, ct))
    for p in tagged["mp_hardpoint"] + tagged["mp_flag"]:
        if abs(p.pos[0]) < 1 and abs(p.pos[2]) < 1 and abs(reach("spawn_CT", p) - reach("spawn_T", p)) > 6:
            bad.append("%s is nearer one side" % p.name)

    def eye(node):
        return (node[0][0] + 0.5, world.floor(node) + 5, node[0][1] + 0.5)
    for a in ends["spawn_CT"]:
        for b in ends["spawn_T"]:
            if sees(world, eye(a), eye(b)):
                bad.append("the sides see each other from %s to %s" % (a[0], b[0]))
    lean = [p for p in parts if p.solid and p.cls == "Part" and 0.34 <= p.ori[1][1] <= 0.75]
    if len(lean) < 2:
        bad.append("nothing to bounce off: a sheet leant 41 to 70 degrees on each half (build_mp_maps: lean)")
    for p in lean:
        if not any(math.dist((-p.pos[0], p.pos[1], -p.pos[2]), q.pos) < 0.1 for q in lean):
            bad.append("%s has no double across the map" % p.name)
    walls = [p for p in parts if p.name.startswith("Bound_")]
    x1 = max(p.pos[0] for p in walls)
    z1 = max(p.pos[2] for p in walls)
    out = [n for n in world.roam(ends["spawn_CT"] + ends["spawn_T"]) if abs(n[0][0] + .5) > x1 or abs(n[0][1] + .5) > z1]
    if out:
        bad.append("a player gets out, by %s" % (out[0][0],))
    return bad, len(far["spawn_CT"])


def all_maps():
    """[(name, problems, columns walked)]"""
    out = []
    for path in sorted(glob.glob(MAPS)):
        name = os.path.basename(path)[: -len(".model.json")]
        parts = load(path)
        bad, walked = check(parts, name)
        bad = ramps(path) + bad
        out.append((name, bad, walked, len(parts)))
    return out


if __name__ == "__main__":
    failed = False
    for name, bad, walked, n in all_maps():
        for b in bad:
            print("FAIL: [%s] %s" % (name, b))
        failed = failed or bool(bad)
        if not bad:
            print("%s: ok (%d parts, %d studs square walked)" % (name, n, walked))
    sys.exit(1 if failed else 0)
