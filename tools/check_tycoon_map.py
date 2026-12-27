#!/usr/bin/env python3
"""Walks the Tycoon pack's map (tools/build_tycoon_map.py's model) and says what is
wrong with it. Run after a change, and by tools/check_place.py; the walker is
check_depot's. (What the buttons cost and what the lines earn: tools/test_tycoon.lua.)

    python3 tools/check_tycoon_map.py          FAIL lines, or a summary

WHAT IT CHECKS, on a plot of each side, bought a button at a time, cheapest first
  - you come in in the open, looking into your plot
  - every button that is up, the hopper and the collect pad (if it has one) can be walked to
  - nothing that is bought comes up on top of whoever is standing on its button
and with everything on every plot bought
  - every plot, and everybody without one, gets to the field and to all the ice there is
  - no player gets out, by any jump
"""
import json
import math
import multiprocessing
import os
import sys

import check_depot as walker
from check_mp_maps import ramps, steps

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SHARES = 5           # what a plot is looked over in, at once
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


def beside(world, p, seen, reach=5.0):
    """Walked to near enough to use it."""
    return any(math.dist((n[0][0] + 0.5, n[0][1] + 0.5), (p.pos[0], p.pos[2])) < reach + min(p.size[0], p.size[2]) / 2
               and abs(world.floor(n) - (p.pos[1] - p.size[1] / 2)) < 3 for n in seen)


def overlap(b, p):
    """Is this part where somebody on that button stands? (2 wide, 5 high.)"""
    y0 = b.pos[1] - b.size[1] / 2
    for cx, cz, lo, hi in p.columns():
        if abs(cx + 0.5 - b.pos[0]) < b.size[0] / 2 + 1 and abs(cz + 0.5 - b.pos[2]) < b.size[2] / 2 + 1 and lo < y0 + 5 and hi > y0 + 0.3:
            return True
    return False


def check_plot(plot, around, k=0, of=1):
    """(Every `of`-th step of its being bought, from the k-th on.)"""
    bad = []
    for b, up, have in list(plot.order())[k::of]:
        parts = around + plot.base + [p for n in have for p in plot.things.get(n, [])]
        world = walker.World(parts, "player")
        at = world.gap(plot.spawn.pos[0], 0, plot.spawn.pos[2], 1)
        if at is None or not world.fits(at):
            return ["%s: you come in inside something, with %s" % (plot.name, sorted(have))]
        fx, fz = -plot.spawn.ori[0][2], -plot.spawn.ori[2][2]
        for d in (2, 4, 6, 8, 10):
            n = world.gap(plot.spawn.pos[0] + fx * d, 0, plot.spawn.pos[2] + fz * d, 1)
            if n is None or not world.fits(n):
                bad.append("%s: you come in facing something %d studs off" % (plot.name, d))
        seen = steps(world, [at])
        for other in up:
            if not on(world, other, seen):
                bad.append("%s: %s cannot be walked to, with %s" % (plot.name, other.name, sorted(have) or "nothing"))
        for h in plot.hoppers:
            if not any(math.dist((n[0][0] + 0.5, n[0][1] + 0.5), (h.pos[0], h.pos[2])) < h.attrs.get("Reach", 7) and world.floor(n) < 3 for n in seen):
                bad.append("%s: nobody can get to the hopper, with %s" % (plot.name, sorted(have) or "nothing"))
        if plot.pad and not on(world, plot.pad, seen):
            bad.append("%s: the collect pad cannot be walked to, with %s" % (plot.name, sorted(have) or "nothing"))
        for n in names(b.attrs["Buys"]):
            for p in plot.things.get(n, []):
                if p.solid and overlap(b, p):
                    bad.append("%s: %s comes up on top of whoever is on %s (%s)" % (plot.name, n, b.name, p.name))
    return bad


def check(path=MAP):
    with open(path) as f:
        model = json.load(f)
    bad = ramps(path)
    plots = [Plot(c) for c in model["children"] if "tycoon_plot" in tags_of(c)]
    others = [c for c in model["children"] if "tycoon_plot" not in tags_of(c)]
    street = [p for c in others for p in parts_in(c)]
    if not plots:
        return ["no plots"], 0, 0
    # (The plots are one plot, put down six times: one of each side will do.)
    jobs = []
    for plot in (plots[0], plots[-1]):
        mid = plot.base[0].pos
        near = [p for p in street if abs(p.pos[0] - mid[0]) - p.half[0] < 34 and abs(p.pos[2] - mid[2]) - p.half[2] < 34]
        jobs += [(check_plot, (plot, near, k, SHARES)) for k in range(SHARES)]
    jobs.append((check_whole, (plots, others, street)))
    with multiprocessing.Pool(max(min(len(jobs), os.cpu_count() or 1), 1)) as pool:
        *each, (whole, walked, count) = [r.get() for r in [pool.apply_async(fn, args) for fn, args in jobs]]
    return bad + sorted({line for list_ in each for line in list_}) + whole, walked, count


def check_whole(plots, others, street):
    """Everything on every plot bought: the field, the ice, the way out."""
    bad = []
    parts = street + [p for plot in plots for p in plot.everything()]
    world = walker.World(parts, "player")
    starts = {p.name: world.gap(p.pos[0], p.pos[1], p.pos[2], 1.5) for p in street if "spawn_any" in p.tags}
    starts.update({plot.name: world.gap(plot.spawn.pos[0], 0, plot.spawn.pos[2], 1) for plot in plots})
    for name, node in starts.items():
        if node is None or not world.fits(node):
            bad.append("%s is not in the open" % name)
    good = [n for n in starts.values() if n]
    seen = steps(world, good[:1])
    for name, node in starts.items():
        if node and node not in seen:
            bad.append("%s cannot be walked to from the field" % name)
    ice = [c for c in others if "tycoon_ice" in tags_of(c)]
    for c in ice:
        if not beside(world, parts_in(c)[0], seen, 6):
            bad.append("%s cannot be got to" % c["name"])
    if not ice:
        bad.append("there is no ice to mine (tycoon_ice)")
    walls = [p for p in street if p.name.startswith("Bound_")]
    x1, z1 = max(p.pos[0] for p in walls), max(p.pos[2] for p in walls)
    out = [n for n in world.roam(good) if abs(n[0][0] + .5) > x1 or abs(n[0][1] + .5) > z1]
    if out:
        bad.append("a player gets out, by %s" % (out[0][0],))
    return bad, len(seen), len(parts)


if __name__ == "__main__":
    problems, walked, count = check()
    for line in problems:
        print("FAIL: [TY_IceWorks] " + line)
    if not problems:
        print("TY_IceWorks: ok (%d parts, %d studs square walked)" % (count, walked))
    sys.exit(1 if problems else 0)
