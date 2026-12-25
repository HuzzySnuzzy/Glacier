"""Walks the Depot (tools/build_depot.py's model) and says what is wrong with
it, as nobody can playtest a script: run after a change to the map, and by
tools/check_place.py. Pure Python, a few seconds.

    python3 tools/check_depot.py            FAIL lines, or a summary
    python3 tools/check_depot.py --where x z    what is at a spot

THE MODEL. The map is cut into columns 1 stud square; each has the gaps
between solid things a body fits in (floor to ceiling). A WALKER goes from
gap to gap next to it: up a step of 2.2, down any drop, not where a body is
too wide for. A JUMPER -- a player trying to get where they shouldn't --
goes up 5.75 as well (a jump, and the step on top of it), and leaps gaps of
16 studs, round nothing too narrow. So "can't be reached" is judged by the
jumper and "can be reached" by the walker: each errs the safe way.

WHAT IT CHECKS
  - doors shut, only the start is open; each door opens the way to its zones
  - every zone on the ground is reached on foot once the doors are open
  - the Rooftops, the Viaduct, the Tipple and the teleporter's room are NOT,
    by any jump or drop
  - every jump pad is reached, lands on open floor, in the zone it names; with
    them, every zone is reached from every other (nobody is stuck up there)
  - every window: its zombies get from their spawn to it, land in the open
    inside it, and no player gets outside; every dig spawn is in the open
  - everything to buy or use can be stood at
  - the Upgrader is in the teleporter's room, and nowhere else
  - no player gets out of the map
"""
import collections
import json
import math
import os
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
MAP = os.path.join(ROOT, "src", "ServerStorage", "Packs", "Zombies", "Maps", "Zombies_Depot.model.json")

BODY, STEP, JUMP, LEAP = 5.0, 2.2, 5.75, 16
USE = 7.0       # studs you use a thing from

# Where each zone is: x0, x1, z0, z1, and the heights of its floors.
ZONES = {
    "Start": (-30, 30, -20, 20, -1, 5), "Platform": (-90, -30, -70, 10, -1, 5), "Yard": (30, 95, -70, 10, -1, 5),
    "Roundhouse": (-30, 30, -90, -20, -1, 5), "Lake": (-70, 70, -205, -90, -8, 15),
    "Coalyard": (-190, -90, -80, 30, -13, 7), "Undercroft": (-112, 104, -78, -28, -13, -8),
    "Hill": (95, 205, -90, 40, -13, 30), "Rooftops": (-90, 30, -90, 20, 12, 25),
    "Viaduct": (-80, 80, -168, -150, 25, 40), "Tipple": (-178, -122, -45, -5, 13, 22),
    "Room": (440, 480, -60, -20, -1, 10),
}
ABOVE = ("Rooftops", "Viaduct", "Tipple")
# The heart of each, a spot everyone goes: what "the zone is reached" means.
HEART = {
    "Start": (0, 0, 2), "Platform": (-55, 0, -40), "Yard": (45, 0, -45), "Roundhouse": (0, 0, -30), "Lake": (-40, 0, -110),
    "Coalyard": (-120, -12, -20), "Undercroft": (0, -12, -46), "Hill": (180, 18, -30), "Rooftops": (-20, 13, -10),
    "Viaduct": (10, 26, -156), "Tipple": (-140, 14, -30), "Room": (460, 0, -35),
}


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


def load(path=MAP):
    with open(path, encoding="utf-8") as f:
        model = json.load(f)
    return [Part(c) for c in model["children"] if c["className"] in ("Part", "WedgePart")]


def in_zone(zone, x, y, z):
    x0, x1, z0, z1, y0, y1 = ZONES[zone]
    return x0 <= x <= x1 and z0 <= z <= z1 and y0 <= y <= y1


def check(parts):
    bad = []
    tagged = lambda tag: [p for p in parts if tag in p.tags]
    doors, windows, pads = tagged("ZombieDoor"), tagged("ZombieWindow"), tagged("JumpPad")
    spawns = tagged("ZombieSpawn")
    shut = {d.name for d in doors}
    zones_of = lambda p: [z.strip() for z in str(p.attrs.get("Opens", "")).split(",") if z.strip()]

    player, npc = World(parts, "player"), World(parts, "npc")
    start = player.gap(*HEART["Start"])
    reached = lambda seen, world, zone: world.gap(*HEART[zone]) in seen
    for zone, at in HEART.items():
        if player.gap(*at) is None or npc.gap(*at) is None:
            bad.append("%s: no floor at its heart %s" % (zone, at))
    if bad:
        return bad, None

    # Shut in at the start; then door by door, as they are bought.
    still = World(parts, "player", shut, player)
    first = still.roam([start])
    closed = {"Start": first}
    for zone in ZONES:
        if zone != "Start" and reached(first, still, zone):
            bad.append("%s is reached with every door shut" % zone)
    for d in doors:
        here = World(parts, "player", shut - {d.name}, player)
        sides = zones_of(d)
        to = here.gap(*HEART[sides[0]])
        if to not in here.walk([here.gap(*HEART[sides[-1]])], until=to):
            bad.append("%s doesn't let you from %s into %s" % (d.name, sides[-1], sides[0]))
        # (And only it: the wall it is in has no other way round.)
        if sides[-1] not in closed:
            closed[sides[-1]] = still.roam([still.gap(*HEART[sides[-1]])])
        if reached(closed[sides[-1]], still, sides[0]):
            bad.append("%s: there is a way round it, shut" % d.name)

    # On foot, everything open: the ground, and not what only a pad reaches.
    foot, jump = player.walk([start]), player.roam([start])
    walked = npc.walk([npc.gap(*HEART["Start"])], drops=False)
    for zone in ZONES:
        if zone in ABOVE or zone == "Room":
            if reached(jump, player, zone):
                bad.append("%s is reached without a jump pad" % zone)
            strays = [n for n in jump if in_zone(zone, n[0][0] + 0.5, player.floor(n), n[0][1] + 0.5)]
            if strays:
                bad.append("%s: %d spots of it reached without a jump pad, e.g. %s at %.1f"
                           % (zone, len(strays), strays[0][0], player.floor(strays[0])))
        else:
            if not reached(foot, player, zone):
                bad.append("%s is not reached on foot" % zone)
            if not reached(walked, npc, zone):
                bad.append("%s: NPCs don't walk there" % zone)

    # The pads.
    links, nlinks = [], []
    for p in pads:
        land = p.world("Landing")
        to = zones_of(p)
        if len(to) != 1 or to[0] not in ZONES:
            bad.append("%s: Opens %r is no zone" % (p.name, p.attrs.get("Opens")))
            continue
        if not in_zone(to[0], *land):
            bad.append("%s lands at %s, not in %s" % (p.name, [round(v, 1) for v in land], to[0]))
        for world, out in ((player, links), (npc, nlinks)):
            a, b = world.gap(p.pos[0], p.pos[1] + 0.25, p.pos[2], 0.6), world.gap(*land, within=1)
            if not a or not world.fits(a):
                bad.append("%s can't be stood on" % p.name)
            elif not b or not world.fits(b):
                bad.append("%s lands on nothing, or in something, at %s" % (p.name, [round(v, 1) for v in land]))
            else:
                out.append((a, b))
        for q in pads:
            if math.hypot(q.pos[0] - land[0], q.pos[2] - land[2]) < 6 and abs(q.pos[1] - land[1]) < 5:
                bad.append("%s lands on %s" % (p.name, q.name))
    played = player.walk([start], links=links)
    npc_all = npc.walk([npc.gap(*HEART["Start"])], drops=False, links=nlinks)
    # (Without drops, there and back are the same: what a zone's heart
    # reaches is what reaches it.)
    around = {zone: walked if npc.gap(*at) in walked else npc.walk([npc.gap(*at)], drops=False) for zone, at in HEART.items()}
    for zone in ZONES:
        if zone == "Room":
            continue
        # (There and back is every zone from every other.)
        for world, l, who, there in ((player, links, "players", played), (npc, nlinks, "NPCs", npc_all)):
            home = world.gap(*HEART["Start"])
            if not reached(there, world, zone):
                bad.append("%s: %s can't get there with the jump pads" % (zone, who))
            if home not in world.walk([world.gap(*HEART[zone])], drops=who == "players", links=l, until=home):
                bad.append("%s: %s can't get back from there" % (zone, who))
    fly = player.roam([start], links=links)

    # Out of the map: over or under no zone (a stud's grace for the walls).
    out = [n for n in fly if not any(
        x0 - 1 <= n[0][0] + 0.5 <= x1 + 1 and z0 - 1 <= n[0][1] + 0.5 <= z1 + 1
        for x0, x1, z0, z1, _, _ in ZONES.values())]
    if out:
        out.sort(key=lambda n: player.floor(n))
        bad.append("players get out of the map: %d spots, e.g. %s at %.1f" % (len(out), out[0][0], player.floor(out[0])))

    # The windows.
    by_window = {s.attrs.get("Window"): s for s in spawns if s.attrs.get("Window")}
    for w in windows:
        s = by_window.get(w.name)
        if not s:
            bad.append("%s has no spawn" % w.name)
            continue
        thin_x = w.size[0] < w.size[2]
        nx, nz = (1, 0) if thin_x else (0, 1)
        if (s.pos[0] - w.pos[0]) * nx + (s.pos[2] - w.pos[2]) * nz < 0:
            nx, nz = -nx, -nz
        foot_y = w.pos[1] - w.size[1] / 2 - 2.5
        outside = npc.gap(w.pos[0] + nx * 3.1, foot_y, w.pos[2] + nz * 3.1, 1)
        inside = npc.gap(w.pos[0] - nx * 3.1, foot_y, w.pos[2] - nz * 3.1, 1)
        from_ = npc.gap(s.pos[0], foot_y, s.pos[2], 1)
        if not from_ or not npc.fits(from_) or not outside or outside not in npc.walk([from_], drops=False, until=outside, near=(w.pos[0], w.pos[2], 26)):
            bad.append("%s: its zombies can't get from their spawn to it" % w.name)
        zone = w.attrs.get("Zone")
        if zone not in ZONES or s.attrs.get("Zone") != zone:
            bad.append("%s: Zone %r" % (w.name, zone))
        elif not in_zone(zone, w.pos[0] - nx * 3.1, foot_y, w.pos[2] - nz * 3.1):
            bad.append("%s: not %s on the inside" % (w.name, zone))
        elif not inside or not npc.fits(inside) or inside not in around[zone]:
            bad.append("%s: its zombies climb in and go nowhere" % w.name)
        o = player.gap(w.pos[0] + nx * 8, foot_y, w.pos[2] + nz * 8, 1.5)
        if o and o in fly:
            bad.append("%s: players get outside it" % w.name)
        # Out of sight: something tall between the spawn and the window.
        mid = [(w.pos[i] + s.pos[i]) / 2 for i in range(3)]
        cover = [p for p in parts if p.name == "Cover_" + s.name.split("_", 1)[1]]
        if not cover:
            bad.append("%s: no cover (%s)" % (w.name, mid))
    for s in spawns:
        if s.attrs.get("Dig"):
            n = npc.gap(s.pos[0], s.pos[1] - 0.5, s.pos[2], 1)
            zone = s.attrs.get("Zone")
            if zone not in ZONES or not in_zone(zone, s.pos[0], s.pos[1], s.pos[2]):
                bad.append("%s is not in %s" % (s.name, zone))
            elif not n or not npc.fits(n) or n not in around[zone]:
                bad.append("%s: not in the open" % s.name)
        elif s.attrs.get("Window") not in {w.name for w in windows}:
            bad.append("%s: no window %r" % (s.name, s.attrs.get("Window")))
    per = collections.Counter(s.attrs.get("Zone") for s in spawns)
    for zone in ZONES:
        if zone != "Room" and per[zone] < 2:
            bad.append("%s has %d zombie spawns" % (zone, per[zone]))

    # Things to use, stood at on their own floor -- by players and soldiers.
    room = player.walk([player.gap(*HEART["Room"])])
    npc_room = npc.walk([npc.gap(*HEART["Room"])], drops=False)
    shot = {"shoot", "souls"}
    for tag in ("ZombieWallBuy", "ZombiePerk", "ZombieCrate", "ZombieCardMachine", "ZombieUpgrader", "ZombiePower", "ZombieTeleporter",
                "ZombieMainframe", "ZombieTrap", "CraftBench", "CraftPart", "ZombieEgg", "ZombieEggReward", "ZombieSongEgg"):
        for p in tagged(tag):
            if tag == "ZombieEgg" and p.attrs.get("Action") in shot:
                continue
            x0, x1 = p.pos[0] - p.half[0], p.pos[0] + p.half[0]
            z0, z1 = p.pos[2] - p.half[2], p.pos[2] + p.half[2]
            low = p.pos[1] - p.half[1]

            def stood(world, seen):
                for cx in range(math.floor(x0 - USE), math.ceil(x1 + USE)):
                    for cz in range(math.floor(z0 - USE), math.ceil(z1 + USE)):
                        dx = max(x0 - cx - 0.5, cx + 0.5 - x1, 0)
                        dz = max(z0 - cz - 0.5, cz + 0.5 - z1, 0)
                        if math.hypot(dx, dz) > 4.5:
                            continue
                        for i, (lo, _) in enumerate(world.gaps.get((cx, cz), ())):
                            if -1.5 <= low - lo <= 6.5 and ((cx, cz), i) in seen:
                                return True
                return False

            if tag == "ZombieUpgrader":
                if not in_zone("Room", *p.pos):
                    bad.append("%s is not in the teleporter's room" % p.name)
                if not stood(player, room) or not stood(npc, npc_room):
                    bad.append("%s can't be stood at" % p.name)
            elif not stood(player, played):
                bad.append("%s can't be stood at" % p.name)
            elif tag in ("ZombieWallBuy", "ZombiePerk", "ZombieCrate", "ZombiePower", "ZombieTeleporter", "ZombieMainframe") \
                    and not stood(npc, npc_all):
                bad.append("%s: a soldier can't stand at it" % p.name)
    # The card machines: against something, and nothing in front of them.
    cards = tagged("ZombieCardMachine")
    if not any(in_zone("Start", *p.pos) for p in cards):
        bad.append("no card machine where the game starts")
    for p in cards:
        out = {"Left": (0, -1), "Right": (0, 1), "Front": (2, -1), "Back": (2, 1)}[p.attrs["Face"]]
        other = 2 - out[0]
        for q in parts:
            if q is p or not q.solid or q.tags & {"NPCClip", "PlayerOnlyClip"}:
                continue
            gap = (q.pos[out[0]] - p.pos[out[0]]) * out[1] - p.half[out[0]] - q.half[out[0]]
            if -0.01 < gap + 2 * q.half[out[0]] and gap < 4 and abs(q.pos[other] - p.pos[other]) < q.half[other] + p.half[other] - 0.05 \
                    and abs(q.pos[1] - p.pos[1] - 0.5) < q.half[1] + p.half[1] - 0.6:
                bad.append("%s has %s in front of it" % (p.name, q.name))
            if all(abs(p.pos[i] - q.pos[i]) < p.half[i] + q.half[i] - 0.05 for i in range(3)):
                bad.append("%s is inside %s" % (p.name, q.name))
    if len(tagged("ZombieUpgrader")) != 1:
        bad.append("%d Upgraders" % len(tagged("ZombieUpgrader")))
    dests = tagged("ZombieTeleportDest")
    if not dests or not all(in_zone("Room", *d.pos) and player.gap(d.pos[0], 0, d.pos[2]) in room for d in dests):
        bad.append("the teleporter doesn't lead to its room")

    # Two things in one place: windows' covers and spawns against the rest.
    for p in parts:
        if not p.name.startswith("ZSpawn_"):
            continue
        for q in parts:
            if q.solid and not q.tags & {"NPCClip", "PlayerOnlyClip", "slope"} and all(
                    abs(p.pos[i] - q.pos[i]) < q.half[i] + (1.4, 2.4, 1.4)[i] - 0.01 for i in (0, 2)) \
                    and q.pos[1] - q.half[1] < p.pos[1] + 4 and q.pos[1] + q.half[1] > p.pos[1] + 0.3:
                bad.append("%s is inside %s" % (p.name, q.name))
    area = collections.Counter()
    for n in played:
        for zone in ZONES:
            if in_zone(zone, n[0][0] + 0.5, player.floor(n), n[0][1] + 0.5):
                area[zone] += 1
                break
    return bad, area


def main():
    parts = load()
    if len(sys.argv) > 3 and sys.argv[1] == "--where":
        x, z = float(sys.argv[2]), float(sys.argv[3])
        for p in parts:
            if abs(p.pos[0] - x) <= p.half[0] and abs(p.pos[2] - z) <= p.half[2]:
                print("%-28s y %.1f .. %.1f %s" % (p.name, p.pos[1] - p.half[1], p.pos[1] + p.half[1], sorted(p.tags)))
        return 0
    bad, area = check(parts)
    for b in bad:
        print("FAIL: " + b)
    if not bad:
        print("depot: ok (%d parts; studs of floor: %s)" % (
            len(parts), ", ".join("%s %d" % kv for kv in area.most_common())))
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main())
