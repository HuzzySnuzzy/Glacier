"""A map walked, as nobody can playtest a script: for a pack's own check of its maps
(tools/check_<map>.py; tools/check_place.py runs every one there is). Pure Python.

    import map_walk as walker
    world = walker.World(walker.load(path), "player")

THE MODEL. The map is cut into columns 1 stud square; each has the gaps
between solid things a body fits in (floor to ceiling). A WALKER goes from
gap to gap next to it: up a step of 2.2, down any drop, not where a body is
too wide for. A JUMPER -- a player trying to get where they shouldn't --
goes up 5.75 as well (a jump, and the step on top of it), and leaps gaps of
16 studs, round nothing too narrow. So "can't be reached" is judged by the
jumper and "can be reached" by the walker: each errs the safe way.

A check of a map is tools/check_<something>.py with a function `place_errors()`: what is
wrong, a line each, starting with the map's name in brackets.
"""
import collections
import json
import math

BODY, STEP, JUMP, LEAP = 5.0, 2.2, 5.75, 16


class Part:
    def __init__(self, node):
        p = node["properties"]
        self.name, self.cls = node["name"], node["className"]
        self.size = p["Size"]
        cf = p["CFrame"]["CFrame"]
        self.pos, self.ori = cf["position"], cf["orientation"]
        self.tags = set(p.get("Tags", {}).get("Tags", []))
        self.attrs = node.get("attributes", {})
        self.solid = p.get("CanCollide", True)
        self.kids = {c["name"]: c for c in node.get("children", [])}
        self.half = [sum(abs(self.ori[i][k]) * self.size[k] / 2 for k in range(3)) for i in range(3)]

    def world(self, name):
        a = self.kids[name]["properties"]["CFrame"]["CFrame"]["position"]
        return [self.pos[i] + sum(self.ori[i][k] * a[k] for k in range(3)) for i in range(3)]

    def columns(self):
        """(column x, z, bottom, top) under this part, a column by its middle."""
        x0, x1 = self.pos[0] - self.half[0], self.pos[0] + self.half[0]
        z0, z1 = self.pos[2] - self.half[2], self.pos[2] + self.half[2]
        flat = self.cls == "Part" and all(abs(v) < 1e-6 or abs(abs(v) - 1) < 1e-6 for r in self.ori for v in r)
        lo, hi = self.pos[1] - self.half[1], self.pos[1] + self.half[1]
        # (Up to, not on, the far side: two that meet share no column and
        # leave none out. One too thin to cover a middle is in the column it
        # is in.)
        def under(a, b):
            first, last = math.ceil(a - 0.5), math.ceil(b - 0.5)
            return range(first, last) if last > first else range(math.floor((a + b) / 2), math.floor((a + b) / 2) + 1)

        xs, zs = under(x0, x1), under(z0, z1)
        for cx in xs:
            for cz in zs:
                if flat:
                    yield cx, cz, lo, hi
                    continue
                dx, dz = cx + 0.5 - self.pos[0], cz + 0.5 - self.pos[2]
                u = self.ori[0][0] * dx + self.ori[2][0] * dz
                w = self.ori[0][2] * dx + self.ori[2][2] * dz
                if abs(u) > self.size[0] / 2 + 0.01 or abs(w) > self.size[2] / 2 + 0.01:
                    continue
                if self.cls == "WedgePart":
                    yield cx, cz, lo, lo + self.size[1] * (w / self.size[2] + 0.5)
                else:
                    yield cx, cz, lo, hi


class World:
    """The gaps a body fits in, for `who`: "player" (clips and windows stop
    them) or "npc" (NPC clips do; a window is a way in)."""

    def __init__(self, parts, who, shut=(), base=None):
        """`base`: this same world with nothing shut, to start from."""
        self.gaps, self.body, self.fit = {}, {}, {}
        solid = collections.defaultdict(list)
        if base:
            self.gaps, self.body = dict(base.gaps), dict(base.body)
            parts = [p for p in parts if p.name in shut]
        for p in parts:
            block = p.solid and not p.tags & {"NPCClip", "PlayerOnlyClip"}
            if "ZombieDoor" in p.tags:
                block = p.name in shut
            elif "ZombieWindow" in p.tags:
                block = who == "player"
            elif "NPCClip" in p.tags:
                block = who == "npc"
            elif "PlayerOnlyClip" in p.tags:
                block = who == "player"
            if block:
                for cx, cz, lo, hi in p.columns():
                    solid[cx, cz].append((lo, hi))
        for c, spans in solid.items():
            if base:
                spans = spans + base.body.get(c, [])
            spans.sort()
            out, top = [], None
            for lo, hi in spans:
                if top is not None and lo - top >= BODY - 0.01:
                    out.append((top, lo))
                top = hi if top is None else max(top, hi)
            out.append((top, 1e9))
            self.gaps[c] = out
            self.body[c] = spans

    def gap(self, x, y, z, within=2.5):
        """The gap whose floor is nearest y at (x, z), or None."""
        c = (math.floor(x), math.floor(z))
        best = None
        for i, (lo, _) in enumerate(self.gaps.get(c, ())):
            if abs(lo - y) <= within and (best is None or abs(lo - y) < abs(self.gaps[c][best][0] - y)):
                best = i
        return None if best is None else (c, best)

    def fits(self, node):
        """Room for a body's width here: nothing at its middle a stud round."""
        known = self.fit.get(node)
        if known is None:
            (cx, cz), i = node
            lo = self.gaps[cx, cz][i][0]
            known = self.fit[node] = not any(
                a < lo + BODY - 0.2 and b > lo + STEP + 0.6
                for dx in (-1, 0, 1) for dz in (-1, 0, 1) for a, b in self.body.get((cx + dx, cz + dz), ()))
        return known

    def around(self, node):
        (cx, cz), i = node
        lo, hi = self.gaps[cx, cz][i]
        for n in ((cx + 1, cz), (cx - 1, cz), (cx, cz + 1), (cx, cz - 1)):
            for j, (a, b) in enumerate(self.gaps.get(n, ())):
                if min(hi, b) - max(lo, a) >= BODY - 0.01:
                    yield (n, j), a - lo

    def walk(self, starts, drops=True, links=(), until=None, near=None):
        """Everywhere walked to from `starts`. links: (node, node) one way
        (jump pads); until: enough once there; near: (x, z, studs), no
        further out than that."""
        seen, todo = {}, collections.deque()
        for s in starts:
            if s and s not in seen:
                seen[s] = True
                todo.append(s)
        over = collections.defaultdict(list)
        for a, b in links:
            over[a].append(b)
        while todo:
            node = todo.popleft()
            if node == until:
                break
            if near and max(abs(node[0][0] - near[0]), abs(node[0][1] - near[1])) > near[2]:
                continue
            nexts = [n for n, up in self.around(node) if up <= STEP and (drops or up >= -STEP) and n not in seen and self.fits(n)]
            for n in nexts + [b for b in over[node] if b not in seen]:
                seen[n] = True
                todo.append(n)
        return seen

    def roam(self, starts, links=()):
        """Everywhere a player could get to by any walk, drop, jump or leap."""
        seen = set(s for s in starts if s)
        over = collections.defaultdict(list)
        for a, b in links:
            over[a].append(b)
        fresh = collections.defaultdict(set)      # by the height left from

        def add(n):
            if n not in seen:
                seen.add(n)
                fresh[round(self.floor(n) * 2) / 2].add(n)
                for b in over[n]:
                    add(b)

        for s in list(seen):
            seen.discard(s)
            add(s)
        while fresh:
            h = max(fresh)
            batch = fresh.pop(h)
            apex = h + JUMP
            dist = {n: 0 for n in batch}
            todo = collections.deque(batch)
            while todo:
                node = todo.popleft()
                d = dist[node]
                if d >= LEAP:
                    continue
                (cx, cz), i = node
                lo, hi = self.gaps[cx, cz][i]
                for n in ((cx + 1, cz), (cx - 1, cz), (cx, cz + 1), (cx, cz - 1)):
                    for j, (a, b) in enumerate(self.gaps.get(n, ())):
                        m = (n, j)
                        # In the air, feet no higher than the jump's top.
                        if a <= apex and m not in dist and min(hi, b) - max(lo, a) >= BODY - 0.01 \
                                and max(lo, a) <= apex:
                            dist[m] = d + 1
                            todo.append(m)
            for n in dist:
                add(n)
        return seen

    def floor(self, node):
        return self.gaps[node[0]][node[1]][0]


def load(path):
    """Every part and wedge of a map (.model.json), however deep."""
    with open(path, encoding="utf-8") as f:
        data = json.load(f)
    parts = []

    def go(node):
        if node["className"] in ("Part", "WedgePart"):
            parts.append(Part(node))
        for c in node.get("children", []):
            go(c)
    for c in data["children"]:
        go(c)
    return parts


def ramps(path):
    """Solid wedges without the engine's `slope` tag: it takes those for
    boxes, and nobody walks up them (tools/check_place.py says so too)."""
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
