#!/usr/bin/env python3
"""Walks the Tycoon pack's map (tools/build_tycoon_map.py's model) and says what is
wrong with it. Run after a change, and by tools/check_place.py; the walker is
Glacier's (tools/map_walk.py). (What the buttons cost and what the lines earn: tools/test_tycoon.lua.)

    python3 tools/check_tycoon_map.py          FAIL lines, or a summary

WHAT IT CHECKS, on a plot, bought a button at a time, cheapest first (and on one of
the other side, as you find it and with everything)
  - you come in in the open, looking into your plot
  - every button that is up, the hopper and the collect pad (if it has one) can be walked to
  - nothing that is bought comes up on top of whoever is standing on its button
and with everything on every plot bought
  - every plot, and everybody without one, gets to all the ice, every outpost and every
    relic there is
  - a gate that is shut keeps everybody out of what is behind it, jumping too; one that
    is open lets them in
  - no player gets out: what is round the map is higher than anything near it to jump from
"""
import copy
import json
import math
import multiprocessing
import os
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.append(os.path.join(ROOT, "..", "Glacier", "tools"))    # (Glacier beside this folder)
import map_walk as walker  # noqa: E402
from map_walk import ramps  # noqa: E402

SHARES = 3           # what a plot is looked over in, at once
MAP = os.path.join(ROOT, "src", "ServerStorage", "Packs", "Tycoon", "Maps", "TY_IceWorks.model.json")


def tags_of(node):
    t = node.get("properties", {}).get("Tags", {})
    return t.get("Tags", []) if isinstance(t, dict) else t


def parts_in(node):
    """Every part in it, itself too."""
    out = []
    if node["className"] in ("Part", "WedgePart"):
        out.append(walker.Part(node))
    for c in node.get("children", []):
        out += parts_in(c)
    return out


def names(text):
    return [n.strip() for n in (text or "").split(",") if n.strip()]


class Plot:
    def __init__(self, node):
        self.name = node["name"]
        self.buttons = [walker.Part(c) for c in node["children"] if "tycoon_button" in tags_of(c)]
        bought = {n for b in self.buttons for n in names(b.attrs["Buys"])}
        self.things = {c["name"]: parts_in(c) for c in node["children"] if c["name"] in bought}
        self.base = [p for c in node["children"] if c["name"] not in bought and "tycoon_button" not in tags_of(c) for p in parts_in(c)]
        self.spawn = next(p for p in self.base if "tycoon_spawn" in p.tags)
        self.pad = next((p for p in self.base if "tycoon_pad" in p.tags), None)
        self.hoppers = [p for p in self.base if "tycoon_hopper" in p.tags]

    def order(self):
        """The buttons as they would be bought: the cheapest that is up."""
        have, left = set(), list(self.buttons)
        while left:
            up = [b for b in left if set(names(b.attrs.get("After"))) <= have]
            if not up:
                return
            b = min(up, key=lambda b: b.attrs["Price"])
            yield b, up, set(have)
            have |= set(names(b.attrs["Buys"]))
            left.remove(b)

    def everything(self):
        return self.base + [p for ps in self.things.values() for p in ps]


def on(world, p, seen):
    """Walked to: somewhere on it a body has room."""
    y = p.pos[1] - p.size[1] / 2
    for x in range(math.floor(p.pos[0] - p.size[0] / 2 + 0.5), math.ceil(p.pos[0] + p.size[0] / 2 - 0.5)):
        for z in range(math.floor(p.pos[2] - p.size[2] / 2 + 0.5), math.ceil(p.pos[2] + p.size[2] / 2 - 0.5)):
            if world.gap(x, y, z, 1) in seen:
                return True
    return False


def overlap(b, p):
    """Is this part where somebody on that button stands? (2 wide, 5 high.)"""
    y0 = b.pos[1] - b.size[1] / 2
    for cx, cz, lo, hi in p.columns():
        if abs(cx + 0.5 - b.pos[0]) < b.size[0] / 2 + 1 and abs(cz + 0.5 - b.pos[2]) < b.size[2] / 2 + 1 and lo < y0 + 5 and hi > y0 + 0.3:
            return True
    return False


def grow(world, parts):
    """These come up in it too (what is there stays): the same as making it again with
    them, for as long as it takes to look at where they are."""
    news = {}
    for p in parts:
        if p.solid and "NPCClip" not in p.tags:
            for cx, cz, lo, hi in p.columns():
                news.setdefault((cx, cz), []).append((lo, hi))
    for c, spans in news.items():
        spans = sorted(world.body.get(c, []) + spans)
        out, top = [], None
        for lo, hi in spans:
            if top is not None and lo - top >= walker.BODY - 0.01:
                out.append((top, lo))
            top = hi if top is None else max(top, hi)
        out.append((top, 1e9))
        world.gaps[c], world.body[c] = out, spans
    if news:
        world.fit.clear()


def reach(world, starts, step=walker.STEP):
    """Everywhere walked to (or, with `step` a jump high, jumped to)."""
    seen, todo, known = set(starts), list(starts), {}

    def fits(node):
        # (Right beside something is no place to stand, but it is one to jump on it from.)
        if step <= walker.STEP:
            return world.fits(node)
        ok = known.get(node)
        if ok is None:
            (cx, cz), i = node
            lo = world.gaps[cx, cz][i][0]
            ok = known[node] = not any(a < lo + walker.BODY - 0.2 and b > lo + step + 0.6
                                       for dx in (-1, 0, 1) for dz in (-1, 0, 1) for a, b in world.body.get((cx + dx, cz + dz), ()))
        return ok
    while todo:
        node = todo.pop()
        for n, up in world.around(node):
            if up <= step and n not in seen and fits(n):
                seen.add(n)
                todo.append(n)
    return seen


def look(plot, world, up, have, buys):
    """The plot as it is: what is wrong with it."""
    bad, what = [], "%d things" % len(have) if have else "nothing"
    at = world.gap(plot.spawn.pos[0], 0, plot.spawn.pos[2], 1)
    if at is None or not world.fits(at):
        return ["%s: you come in inside something, with %s" % (plot.name, what)]
    fx, fz = -plot.spawn.ori[0][2], -plot.spawn.ori[2][2]
    for d in (2, 4, 6, 8, 10):
        n = world.gap(plot.spawn.pos[0] + fx * d, 0, plot.spawn.pos[2] + fz * d, 1)
        if n is None or not world.fits(n):
            bad.append("%s: you come in facing something %d studs off" % (plot.name, d))
    seen = reach(world, [at])
    for other in up:
        if not on(world, other, seen):
            bad.append("%s: %s cannot be walked to, with %s" % (plot.name, other.name, what))
    for h in plot.hoppers:
        if not any(math.dist((n[0][0] + 0.5, n[0][1] + 0.5), (h.pos[0], h.pos[2])) < h.attrs.get("Reach", 7) and world.floor(n) < 3 for n in seen):
            bad.append("%s: nobody can get to the hopper, with %s" % (plot.name, what))
    if plot.pad and not on(world, plot.pad, seen):
        bad.append("%s: the collect pad cannot be walked to, with %s" % (plot.name, what))
    return bad


def check_plot(plot, around, k=0, of=1, ends=False):
    """The k-th of `of` stretches of its being bought. ends: only as it is found, half way,
    and with everything."""
    bad, order = [], list(plot.order())
    if len(order) < len(plot.buttons):
        bad.append("%s: %d buttons never come up" % (plot.name, len(plot.buttons) - len(order)))
    first, last = len(order) * k // of, len(order) * (k + 1) // of
    world = walker.World(around + plot.base, "player")
    for i, (b, up, have) in enumerate(order[:last]):
        for n in names(b.attrs["Buys"]):
            for p in plot.things.get(n, []):
                if i >= first and p.solid and overlap(b, p):
                    bad.append("%s: %s comes up on top of whoever is on %s (%s)" % (plot.name, n, b.name, p.name))
        if i >= first and (not ends or i in (0, len(order) // 2)):
            bad += look(plot, world, up, have, b)
        grow(world, [p for n in names(b.attrs["Buys"]) for p in plot.things.get(n, [])])
    if last == len(order):
        bad += look(plot, world, [], {b.name for b in plot.buttons}, None)
    return bad


def odd(node):
    """Parts whose colour, size or place is not three numbers: Rojo will not build them."""
    p = node.get("properties", {})
    out = []
    if "Size" in p and "CFrame" in p:
        for name, v in (("Color", p.get("Color", [0, 0, 0])), ("Size", p["Size"]), ("CFrame", p.get("CFrame", {}).get("CFrame", {}).get("position"))):
            if not (isinstance(v, (list, tuple)) and len(v) == 3 and all(isinstance(n, (int, float)) and math.isfinite(n) for n in v)):
                out.append("%s: %s is %s" % (node.get("name"), name, v))
    for kid in node.get("children", []):
        out += odd(kid)
    return out


def check(path=MAP):
    with open(path) as f:
        model = json.load(f)
    bad = ramps(path) + odd(model)
    plots = [Plot(c) for c in model["children"] if "tycoon_plot" in tags_of(c)]
    others = [c for c in model["children"] if "tycoon_plot" not in tags_of(c)]
    street = [p for c in others for p in parts_in(c)]
    if not plots:
        return ["no plots"], 0, 0
    # (The plots are one plot, put down six times: one of each side will do.)
    jobs = []
    for plot, whole in ((plots[0], True), (plots[-1], False)):
        x0, x1 = min(p.pos[0] - p.half[0] for p in plot.base), max(p.pos[0] + p.half[0] for p in plot.base)
        z0, z1 = min(p.pos[2] - p.half[2] for p in plot.base), max(p.pos[2] + p.half[2] for p in plot.base)
        near = [p for p in street if p.pos[0] + p.half[0] > x0 - 6 and p.pos[0] - p.half[0] < x1 + 6 and p.pos[2] + p.half[2] > z0 - 6 and p.pos[2] - p.half[2] < z1 + 6]
        near = [cut(p, x0 - 12, x1 + 12, z0 - 12, z1 + 12) for p in near]
        jobs += [(check_plot, (plot, near, k, SHARES)) for k in range(SHARES)] if whole else [(check_plot, (plot, near, 0, 1, True))]
    jobs.append((check_whole, (plots, others, street)))
    with multiprocessing.Pool(max(min(len(jobs), os.cpu_count() or 1), 1)) as pool:
        *each, (whole, walked, count) = [r.get() for r in [pool.apply_async(fn, args) for fn, args in jobs]]
    return bad + sorted({line for list_ in each for line in list_}) + whole, walked, count


def cut(p, x0, x1, z0, z1):
    """A big flat piece of the world, only as far as it matters here."""
    if p.cls != "Part" or p.half[0] + p.half[2] < 80 or any(abs(p.ori[i][k]) > 1e-6 for i in range(3) for k in range(3) if i != k):
        return p
    q = copy.copy(p)
    ax, bx = max(p.pos[0] - p.half[0], x0), min(p.pos[0] + p.half[0], x1)
    az, bz = max(p.pos[2] - p.half[2], z0), min(p.pos[2] + p.half[2], z1)
    q.half = [(bx - ax) / 2, p.half[1], (bz - az) / 2]
    q.pos = [(ax + bx) / 2, p.pos[1], (az + bz) / 2]
    return q


def inside(p, x, z, more=0):
    return abs(x - p.pos[0]) <= p.half[0] + more and abs(z - p.pos[2]) <= p.half[2] + more


def check_whole(plots, others, street):
    """Everything on every plot bought: the field, the ice, the way out."""
    bad = []
    parts = street + [p for plot in plots for p in plot.everything()]
    gates = [p for p in street if "tycoon_gate" in p.tags]
    shut = {g.name for g in gates}
    # (The gates as doors, that a World can have shut or not.)
    for g in gates:
        g.tags = g.tags | {"ZombieDoor"}
    world = walker.World(parts, "player")
    starts = {p.name: world.gap(p.pos[0], p.pos[1], p.pos[2], 1.5) for p in street if "spawn_any" in p.tags}
    starts.update({plot.name: world.gap(plot.spawn.pos[0], 0, plot.spawn.pos[2], 1) for plot in plots})
    for name, node in starts.items():
        if node is None or not world.fits(node):
            bad.append("%s is not in the open" % name)
    good = [n for n in starts.values() if n]
    seen = reach(world, good[:1])
    for name, node in starts.items():
        if node and node not in seen:
            bad.append("%s cannot be walked to from the field" % name)
    ice = [c for c in others if "tycoon_ice" in tags_of(c)]
    if not ice:
        bad.append("there is no ice to mine (tycoon_ice)")
    # Everything there is to walk up to: how near, and how far up or down from its feet.
    wants = [(c["name"], parts_in(c)[0], 6.0, 3.0) for c in ice]
    for c in others:
        if "tycoon_post" in tags_of(c):
            pad = next(p for p in parts_in(c) if p.name == "Pad")
            wants.append((c["name"], pad, 2.0, 2.0))
        if "tycoon_relic" in tags_of(c):
            wants.append((c["name"], parts_in(c)[0], 5.0, 6.0))
    boxes = {}
    for n in seen:
        boxes.setdefault((n[0][0] // 8, n[0][1] // 8), []).append(n)
    for name, p, far, high in wants:
        r = far + min(p.size[0], p.size[2]) / 2
        feet = p.pos[1] - p.half[1]
        near = (n for bx in range(int((p.pos[0] - r) // 8), int((p.pos[0] + r) // 8) + 1) for bz in range(int((p.pos[2] - r) // 8), int((p.pos[2] + r) // 8) + 1)
                for n in boxes.get((bx, bz), ()))
        if not any(math.dist((n[0][0] + 0.5, n[0][1] + 0.5), (p.pos[0], p.pos[2])) < r and abs(world.floor(n) - feet) < high for n in near):
            bad.append("%s cannot be got to" % name)
    # SHUT, and jumping: nothing behind any of them.
    held = walker.World(parts, "player", shut, world)
    jumped = reach(held, good[:1], walker.JUMP)
    zones = {p.attrs["Area"]: p for p in street if "tycoon_zone" in p.tags and p.attrs.get("Area")}
    for g in gates:
        z = zones[g.attrs["Area"]]
        # (Its edges are the wall it is in.)
        strays = [n for n in jumped if inside(z, n[0][0] + 0.5, n[0][1] + 0.5, -4)]
        if strays:
            bad.append("%s: %d spots behind it got to with it shut, e.g. %s at %.1f" % (g.name, len(strays), strays[0][0], held.floor(strays[0])))
    # OUT: past the walls round the map, or on top of them.
    walls = [p for p in street if p.name.startswith("Bound_")]
    x1, z1 = max(p.pos[0] for p in walls), max(p.pos[2] for p in walls)
    top = {}
    for p in street:
        if p.name.startswith(("Bound_", "Clip_")):
            top[p.name.split("_")[1]] = max(top.get(p.name.split("_")[1], 0), p.pos[1] + p.half[1])
    leap = reach(world, good[:1], walker.JUMP)
    if any(abs(n[0][0] + .5) > x1 - 1 or abs(n[0][1] + .5) > z1 - 1 for n in leap):
        bad.append("a player gets out past the walls round the map")
    high = max(world.floor(n) for n in leap)
    if len(top) != 4 or min(top.values()) < high + walker.JUMP + 5:
        bad.append("the walls round the map (%.0f high) do not hold somebody who jumps from %.0f" % (min(top.values()), high))
    return bad, len(seen), len(parts)


def place_errors():
    return ["[TY_IceWorks] " + e for e in check()[0]]


if __name__ == "__main__":
    problems, walked, count = check()
    for line in problems:
        print("FAIL: [TY_IceWorks] " + line)
    if not problems:
        print("TY_IceWorks: ok (%d parts, %d studs square walked)" % (count, walked))
    sys.exit(1 if problems else 0)
