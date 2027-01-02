#!/usr/bin/env python3
"""Build the place with Rojo and check that the code agrees with the tree.

    python tools/check_place.py               # builds to a temp file
    python tools/check_place.py Glacier.rbxlx # checks a place you built

What it checks, in the BUILT place rather than in the source folders, because
the built place is what Roblox runs and the folder layout is only Rojo's
input:

  * every `require(script...)` names a ModuleScript that exists there
  * every `script.Parent:WaitForChild("X")` / `script.Parent.X` and
    `script:WaitForChild("X")` / `script.X` names an instance that exists
  * every `require(ReplicatedStorage:WaitForChild("X"))` names a shared module
  * nothing is a LocalScript where a Script is wanted, or the reverse:
    LocalScripts only run inside a client container, and one sitting directly
    in ServerScriptService does nothing at all

Things the engine needs that only exist in a Studio place (maps, vehicles,
rigs) are reported as WARNINGS, with where to drop the export -- see
ASSETS below. A missing script or module is an ERROR and fails the run.
"""
import base64
import glob
import importlib
import json
import os
import re
import subprocess
import sys
import tempfile
import xml.etree.ElementTree as ET
from concurrent.futures import ProcessPoolExecutor, ThreadPoolExecutor

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))

# Instances the code expects that are content, not code: authored in Studio
# and brought in by saving them as .rbxm / .rbxmx into the named folder.
# Missing ones are warnings -- the place builds and runs, those features idle.
ASSETS = {
    ("ReplicatedStorage", "R6Rig"): "src/ReplicatedStorage/GlacierAssets/R6Rig.rbxm  (until then a plain default rig is built at runtime)",
    ("ReplicatedStorage", "viewmodel"): "src/ReplicatedStorage/GlacierAssets/viewmodel.rbxm  (until then default arms are cut from the R6 rig at runtime)",
}

SCRIPT_CLASSES = {"Script", "LocalScript", "ModuleScript"}

# Looked up in ReplicatedStorage but legitimately found elsewhere first.
OPTIONAL = {
    "MenuKit": "lives under the menu ScreenGui; ReplicatedStorage is the fallback",
}

# Place settings the engine depends on, as (service, property, value, why).
SETTINGS = [
    ("Players", "CharacterAutoLoads", "false",
     "Glacier builds its own bodies; a Roblox character respawning resets "
     "PlayerGui and deletes the client controller"),
    ("Workspace", "StreamingEnabled", "false",
     "movement is simulated on the client against map geometry that streaming "
     "would leave out"),
]


class Node:
    def __init__(self, cls, name, parent, source=None, props=None):
        self.cls, self.name, self.parent, self.source = cls, name, parent, source
        self.props = props or {}
        self.children = []

    def child(self, name):
        for c in self.children:
            if c.name == name:
                return c
        return None

    def path(self):
        parts, at = [], self
        while at is not None and at.cls != "DataModel":
            parts.append(at.name)
            at = at.parent
        return ".".join(reversed(parts))

    def walk(self):
        yield self
        for c in self.children:
            yield from c.walk()

    def ancestor_of_class(self, *classes):
        at = self.parent
        while at is not None:
            if at.cls in classes:
                return at
            at = at.parent
        return None


def load(path):
    root = Node("DataModel", "game", None)

    def visit(item, parent):
        props = item.find("Properties")
        name, source, values = None, None, {}
        for p in props if props is not None else []:
            if p.get("name") == "Name":
                name = p.text or ""
            elif p.get("name") == "Source":
                source = p.text or ""
            elif p.tag == "bool":
                values[p.get("name")] = (p.text or "").strip()
            elif p.tag == "Ref" and p.get("name") == "PrimaryPart":
                values["PrimaryPart"] = (p.text or "").strip() not in ("", "null")
            elif p.get("name") == "Tags" and p.text:
                raw = base64.b64decode(p.text.strip()).decode("utf-8", "replace")
                values["Tags"] = [t for t in raw.split("\0") if t]
        node = Node(item.get("class"), name, parent, source, values)
        parent.children.append(node)
        for c in item.findall("Item"):
            visit(c, node)

    for item in ET.parse(path).getroot().findall("Item"):
        visit(item, root)
    return root


def code_lines(source):
    """Source lines with comments removed, so a reference in prose is not
    mistaken for one in code."""
    out = []
    in_block = False
    for line in source.split("\n"):
        if in_block:
            if "]]" in line:
                in_block = False
                line = line.split("]]", 1)[1]
            else:
                out.append("")
                continue
        if "--[[" in line:
            head, tail = line.split("--[[", 1)
            if "]]" not in tail:
                in_block = True
            line = head
        out.append(line.split("--", 1)[0] if "--" in line else line)
    return out


# script.Parent.Foo / script.Parent:WaitForChild("Foo") / script.Foo / ...
# Group 4 is whatever follows the name inside WaitForChild( ... ), so a call
# with a timeout -- which returns nil rather than hanging -- can be told apart
# from one without. FindFirstChild is optional by definition and not checked.
REF = re.compile(
    r'\bscript((?:\.Parent)*)'
    r'(?:\.([A-Za-z_][A-Za-z0-9_]*)|:WaitForChild\("([^"]+)"([^)]*)\))')
REQUIRE_SCRIPT = re.compile(r'require\(\s*script((?:\.Parent)*)(?:\.([A-Za-z_][A-Za-z0-9_]*)|:WaitForChild\("([^"]+)"[^)]*\))')
# require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("X")), the
# engine's modules; or a plain ReplicatedStorage:WaitForChild("X") (Glacier,
# and a pack's own at the root).
REQUIRE_SHARED = re.compile(r'require\(\s*\(?(?:ReplicatedStorage|game:GetService\("ReplicatedStorage"\))'
                            r'(:WaitForChild\("GlacierModules"\)|\.GlacierModules|:FindFirstChild\("GlacierModules"\) or [^)]*\))?'
                            r':WaitForChild\("([^"]+)"')

# Members of a Script instance, which `script.X` can mean without X being a
# child at all.
SCRIPT_MEMBERS = {"Parent", "Name", "Disabled", "Enabled", "Source", "ClassName",
                  "Destroy", "Clone", "GetChildren", "GetDescendants", "IsA",
                  "FindFirstChild", "WaitForChild", "GetAttribute", "SetAttribute",
                  "FindFirstAncestor", "FindFirstAncestorWhichIsA",
                  "FindFirstAncestorOfClass", "GetFullName", "AncestryChanged",
                  "RunContext"}


def check(place, place_rules=True):
    root = load(place)
    errors, warnings = [], []

    def resolve(node, ups, name):
        at = node
        for _ in range(ups):
            at = at.parent if at else None
        return (at, at.child(name) if at else None)

    shared = root.child("ReplicatedStorage")
    modules = shared.child("GlacierModules") if shared else None

    for node in root.walk():
        if node.cls not in SCRIPT_CLASSES or node.source is None:
            continue
        where = node.path()

        # Where it can run. A LocalScript directly in a server container never
        # runs; under Glacier1 it is a template that gets cloned to a client,
        # which is fine -- what is not fine is a LocalScript that is neither.
        if node.cls == "LocalScript":
            if not node.ancestor_of_class("Script", "ScreenGui", "LocalScript",
                                          "StarterPlayerScripts", "StarterGui",
                                          "StarterCharacterScripts", "PlayerGui",
                                          "ReplicatedFirst"):
                errors.append(f"{where}: a LocalScript here never runs")

        lines = code_lines(node.source)
        code = "\n".join(lines)

        # Which VM it was written for, against which VM it will run in. A
        # client controller saved as a Script runs on the SERVER at boot, where
        # LocalPlayer is nil and nothing about it can work.
        if node.cls == "Script" and re.search(r"\bLocalPlayer\b", code):
            errors.append(f"{where}: a server Script that reads LocalPlayer -- should it be a LocalScript?")
        if node.cls == "Script" and node.ancestor_of_class("ScreenGui"):
            errors.append(f"{where}: a server Script inside a ScreenGui")

        for n, line in enumerate(lines, 1):
            for m in REQUIRE_SCRIPT.finditer(line):
                ups = m.group(1).count(".Parent")
                name = m.group(2) or m.group(3)
                at, target = resolve(node, ups, name)
                if target is None:
                    errors.append(f"{where}:{n}: requires {name}, which is not in {at.path() if at else '?'}")
                elif target.cls != "ModuleScript":
                    errors.append(f"{where}:{n}: requires {name}, which is a {target.cls}")

            for m in REF.finditer(line):
                ups = m.group(1).count(".Parent")
                name = m.group(2) or m.group(3)
                if name in SCRIPT_MEMBERS or name is None:
                    continue
                at, target = resolve(node, ups, name)
                if target is None and at is not None:
                    has_timeout = m.group(3) is not None and m.group(4).strip().startswith(",")
                    if has_timeout:
                        warnings.append(f"{where}:{n}: waits (with a timeout) for {at.path()}.{name}")
                    else:
                        errors.append(f"{where}:{n}: expects {at.path()}.{name}")

            for m in REQUIRE_SHARED.finditer(line):
                name = m.group(2)
                home = modules if m.group(1) else shared
                label = "ReplicatedStorage.GlacierModules" if m.group(1) else "ReplicatedStorage"
                target = home.child(name) if home else None
                if target is None:
                    errors.append(f"{where}:{n}: requires {label}.{name}, which does not exist")
                elif target.cls != "ModuleScript":
                    errors.append(f"{where}:{n}: requires {label}.{name}, a {target.cls}")

    if not place_rules:
        return root, errors, warnings

    # Every tag the dev tools offer must be one something reads, or the Tag
    # tab is handing out a checkbox that does nothing. A family ("spawn_*")
    # is checked by its prefix. The engine's list against the engine's code,
    # a pack's MapTags against that pack's. A tag entry is a `name` followed
    # by a `label` -- an attribute's `name` is not one.
    def check_tag_list(module, sources, owner):
        for name in re.findall(r'name\s*=\s*"([^"]+)",\s*label\s*=', module.source or ""):
            needle = name[:-1] if name.endswith("*") else name
            if f'"{needle}' not in sources:
                errors.append(f"{module.path()} lists '{name}', but no {owner} script mentions \"{needle}\"")

    tags_module = shared.child("MapTags") if shared else None
    if tags_module is not None:
        others = "\n".join(n.source for n in root.walk()
                           if n.source and n is not tags_module)
        check_tag_list(tags_module, others, "engine")
    for pack in local_packs(root):
        pack_tags = pack.child("MapTags")
        if pack_tags is not None:
            sources = "\n".join(n.source for n in pack.walk() if n.source and n is not pack_tags)
            check_tag_list(pack_tags, sources, f"{pack.name} pack")

    for service, prop, want, why in SETTINGS:
        svc = root.child(service)
        got = svc.props.get(prop) if svc else None
        if got != want:
            errors.append(f"{service}.{prop} must be {want} (is {got or 'unset'}): {why}")

    # The map the server loads at boot must be in the build, and players must
    # be able to spawn on it. A default naming a map that only ever existed in
    # one Studio place is how a fresh build boots into an empty void.
    config = shared.child("Config") if shared else None
    m = re.search(r'Define\("mp_startmap",\s*"([^"]*)"', config.source or "") if config else None
    start = m.group(1) if m else None
    packs = local_packs(root)

    # WEDGES ARE CLIP BRUSHES. A WedgePart is collided with as its bounding
    # box -- twice the solid -- unless it is tagged "slope", which ClipBrush
    # turns into a flush brush on the sloped face. A solid wedge without the
    # tag in a map or a prop is a ramp you cannot walk up or surf on.
    storage = root.child("ServerStorage")
    places = [shared.child("Maps") if shared else None, storage.child("Props") if storage else None]
    places += [p.child("Maps") for p in packs]
    for place in places:
        for node in (place.walk() if place else []):
            if node.cls == "WedgePart" and "slope" not in node.props.get("Tags", []) \
                    and node.props.get("CanCollide") != "false":
                errors.append(f"{node.path()} is a solid WedgePart without the 'slope' tag; "
                              f"it collides as its bounding box (tag it, or set CanCollide off)")

    if start:
        maps = shared.child("Maps")
        found = maps.child(start) if maps else None
        for pack in packs:
            pack_maps = pack.child("Maps")
            if found is None and pack_maps is not None:
                found = pack_maps.child(start)
        if found is None:
            errors.append(f"mp_startmap is '{start}', which is not in ReplicatedStorage.Maps "
                          f"or any pack's Maps in ServerStorage.Packs")
        else:
            spawns = [n for n in found.walk()
                      if any(t.startswith("spawn_") for t in n.props.get("Tags", []))]
            if not spawns:
                errors.append(f"start map '{start}' has no parts tagged spawn_<Team> or spawn_any")

    # EVERYTHING THE CODE FETCHES FROM ReplicatedStorage, minus what the build
    # has and what some script creates at runtime. The hand-kept ASSETS list
    # above missed Body, and a fresh build could spawn nobody; this cannot
    # miss one. Reported with where it is asked for.
    fetch = re.compile(
        r'(?:ReplicatedStorage|game:GetService\("ReplicatedStorage"\))'
        r'(?::(?:WaitForChild|FindFirstChild)\(\s*"([A-Za-z_][\w]*)"|\.([A-Z][\w]*)\b)'
        r'|\b(?:G|Glacier)\.(?:Remote|TryRemote)\(\s*"([A-Za-z_][\w]*)"')
    made = re.compile(r'\.Name\s*=\s*["\']([A-Za-z_][\w]*)["\']'
                      r'|[Ee]nsure(?:Remote|Folder)\([^"\n]*"([A-Za-z_][\w]*)"')
    service_members = {"WaitForChild", "FindFirstChild", "GetChildren", "GetDescendants",
                       "ChildAdded", "ChildRemoved", "DescendantAdded", "DescendantRemoving",
                       "Name", "Parent"}
    created, asked = set(), {}
    for node in root.walk():
        if not node.source or node.cls not in SCRIPT_CLASSES:
            continue
        for n, line in enumerate(code_lines(node.source), 1):
            for m in made.finditer(line):
                created.add(m.group(1) or m.group(2))
            for m in fetch.finditer(line):
                name = m.group(1) or m.group(2) or m.group(3)
                if name and name not in service_members:
                    asked.setdefault(name, f"{node.path()}:{n}")
    built = {c.name for c in shared.children} if shared else set()
    # The engine's modules, in their folder (asked for through it).
    built |= {c.name for c in modules.children} if modules else set()
    # Content and models found by name (GlacierModules/Content): in their
    # folders first, the root second.
    for holder in ("GlacierContent", "GlacierAssets"):
        h = shared.child(holder) if shared else None
        built |= {c.name for c in h.children} if h else set()
    # A local pack's Assets land at the ReplicatedStorage root at boot.
    for pack in packs:
        assets = pack.child("Assets")
        built |= {c.name for c in (assets.children if assets else [])}
    listed = {name for (_, name) in ASSETS}
    for name in sorted(asked):
        if name in built or name in created or name in listed or name in OPTIONAL:
            continue
        warnings.append(f"ReplicatedStorage.{name} is asked for at {asked[name]}, "
                        f"but nothing builds or creates it")

    for (service, name), hint in ASSETS.items():
        svc = root.child(service)
        if (svc is None or svc.child(name) is None) and name not in built:
            warnings.append(f"{service}.{name} is not in the build -- export it from Studio to {hint}"
                            f", or ship it in a pack's Assets")

    check_packs(packs, shared, errors, warnings)

    return root, errors, warnings


def local_packs(root):
    """Every pack there, a pack of games followed by its games (GlacierModules/PackTree)."""
    storage = root.child("ServerStorage")
    folder = storage.child("Packs") if storage else None
    packs = [p for p in (folder.children if folder else []) if p.cls in ("Folder", "Model")]
    return [q for p in packs for q in [p] + games_of(p)]


def games_of(pack):
    games = pack.child("Games")
    return [g for g in (games.children if games else []) if g.cls in ("Folder", "Model")]


def pack_children():
    """What a pack may have at its top: PackTree.HOLDS."""
    with open(os.path.join(ROOT, "src", "ReplicatedStorage", "GlacierModules", "PackTree.luau"), encoding="utf-8") as f:
        return set(re.findall(r"(\w+) = true", re.search(r"PackTree\.HOLDS = \{(.*?)\n\}", f.read(), re.S).group(1)))


PACK_CHILDREN = pack_children()


def check_packs(packs, shared, errors, warnings):
    """What PackServer would do with each pack in ServerStorage.Packs, done
    ahead of time: anything it would skip, strip or warn about at boot."""
    names = {}
    for pack in packs:
        games = games_of(pack)
        if pack.child("Games") and not games:
            errors.append(f"{pack.path()}.Games has no game in it: each is a folder laid out as a pack")
        for game in games:
            if games_of(game):
                errors.append(f"{game.path()}.Games: a game cannot have games of its own")
        info = pack.child("PackInfo")
        m = re.search(r'^\s*Name\s*=\s*"([^"]+)"', info.source or "", re.M) if info else None
        name = m.group(1) if m else pack.name
        if name.lower() in names:
            errors.append(f"{pack.path()} is called {name}, as {names[name.lower()]} is: only one of them would be installed")
        names[name.lower()] = pack.path()
    engine = {c.name: c.cls for c in (shared.children if shared else [])}
    world = {c.name for c in (shared.children if shared else []) if c.cls == "Model"}
    for pack in packs:
        assets = pack.child("Assets")
        world |= {c.name for c in (assets.children if assets else []) if c.cls == "Model"}

    missing = []
    for pack in packs:
        where = pack.path()
        for node in pack.walk():
            if games_of(pack) and ".Games." in node.path()[len(where):]:
                continue   # said with the game
            if node.cls in ("Script", "LocalScript"):
                warnings.append(f"{node.path()} is a {node.cls}; packs carry no scripts that "
                                f"run on their own, so it is removed at install")
        info = pack.child("PackInfo")
        if info is not None and info.cls != "ModuleScript":
            errors.append(f"{where}.PackInfo is a {info.cls}, not a ModuleScript")
        for child in pack.children:
            if child.name not in PACK_CHILDREN:
                warnings.append(f"{where}.{child.name} is ignored -- a pack holds "
                                + ", ".join(sorted(PACK_CHILDREN)))

        # (module, its world model or None), as PackServer pairs them: a
        # Model inside the module, or a Model beside it with the same name.
        def items(folder):
            modules = {c.name for c in folder.children if c.cls == "ModuleScript"}
            for c in folder.children:
                if c.cls == "ModuleScript":
                    inside = next((k for k in c.children if k.cls == "Model"), None)
                    beside = next((k for k in folder.children
                                   if k.cls == "Model" and k.name == c.name), None)
                    yield c, inside or beside
                elif c.cls == "Folder":
                    yield from items(c)
                elif c.cls == "Model" and c.name in modules:
                    pass   # a module's world model
                elif c.cls == "Model":
                    warnings.append(f"{c.path()} is a Model with no module named {c.name}; "
                                    f"it is ignored")
                elif c.cls not in ("Script", "LocalScript"):   # reported above
                    warnings.append(f"{c.path()} is a {c.cls}; only modules, their models "
                                    f"and folders go in Weapons and Items")

        for kind in ("Weapons", "Items"):
            folder = pack.child(kind)
            for mod, model in (items(folder) if folder else []):
                cls = engine.get(mod.name)
                if cls and cls not in ("Model", "Part", "MeshPart"):
                    errors.append(f"{mod.path()}: ReplicatedStorage.{mod.name} is the engine's "
                                  f"{cls}; a class needs a name of its own")
                if model is None and mod.name not in world:
                    missing.append(mod.name)
        # Systems: ModuleScripts the engine starts (Server/Client halves).
        systems = pack.child("Systems")
        for c in (systems.children if systems else []):
            if c.cls != "ModuleScript":
                warnings.append(f"{c.path()} is a {c.cls}; a system is a ModuleScript, so it is ignored")
            elif not re.search(r"\b(Server|Client)\s*=", c.source or ""):
                warnings.append(f"{c.path()} sets neither Server nor Client, so nothing ever starts it")

        # Vehicles: Models with a Chassis (or a PrimaryPart); their attributes
        # are their tuning, and those are checked by PackServer at install.
        vehicles = pack.child("Vehicles")
        for c in (vehicles.children if vehicles else []):
            if c.cls != "Model":
                warnings.append(f"{c.path()} is a {c.cls}; a vehicle is a Model, so it is ignored")
            elif not (c.props.get("PrimaryPart") or c.child("Chassis")):
                warnings.append(f"{c.path()} has no PrimaryPart or part named Chassis, so "
                                f"vehicle_spawn cannot use it")
        for kind in ("Maps", "Assets"):
            folder = pack.child(kind)
            for c in (folder.children if folder else []):
                cls = engine.get(c.name)
                if kind == "Assets" and cls and cls not in ("Model", "Part", "MeshPart"):
                    errors.append(f"{c.path()}: ReplicatedStorage.{c.name} is the engine's "
                                  f"{cls}; the pack would be refused it")

    # World models: ItemRegistry.Model looks for a Model named after each
    # weapon and item. Optional -- a missing one means the thing is invisible
    # in hand and on the floor, not an error.
    if missing:
        warnings.append("no world model for: " + ", ".join(sorted(missing))
                        + " -- put a Model of the same name beside each module in the pack "
                          "(docs/PACKS.md)")


# Globals Luau code in this repo may read: Roblox's and the standard
# library's. Anything else a script reads as a global is almost always a
# mistyped local -- which compiles, and fails only when that line runs.
KNOWN_GLOBALS = {
    "game", "workspace", "script", "plugin", "settings", "require", "Enum",
    "Instance", "Vector3", "Vector2", "CFrame", "Color3", "UDim", "UDim2",
    "BrickColor", "Ray", "RaycastParams", "OverlapParams", "TweenInfo",
    "DockWidgetPluginGuiInfo", "NumberRange", "NumberSequence", "ColorSequence",
    "NumberSequenceKeypoint", "ColorSequenceKeypoint",
    "PhysicalProperties", "Faces", "Axes", "Region3", "Rect", "Random",
    "task", "math", "string", "table", "bit32", "os", "utf8", "coroutine", "debug",
    "print", "warn", "error", "assert", "pcall", "xpcall", "type", "typeof",
    "tostring", "tonumber", "pairs", "ipairs", "next", "select", "unpack",
    "setmetatable", "getmetatable", "rawget", "rawset", "rawequal", "tick", "time", "Content",
}


def check_plugin_source(plugin_dir):
    """Syntax and stray globals in the plugin, with a stock Lua 5.1 compiler.
    The plugin is written in the Lua 5.1 subset of Luau for exactly this; the
    engine uses Luau-only syntax and cannot be checked this way. Skipped, with
    a note, where no compiler is installed."""
    import shutil
    luac = shutil.which("luac5.1") or shutil.which("luac")
    if not luac:
        return [], ["no luac on PATH -- the plugin's Lua syntax was not checked"]
    errors = []
    for name in sorted(os.listdir(plugin_dir)):
        if not name.endswith(".luau"):
            continue
        path = os.path.join(plugin_dir, name)
        result = subprocess.run([luac, "-l", "-p", path], capture_output=True, text=True)
        if result.returncode != 0:
            errors.append(f"[plugin] {name}: {result.stderr.strip()}")
            continue
        for m in re.finditer(r"([GS])ETGLOBAL\s.*;\s*([A-Za-z_][\w]*)", result.stdout):
            kind, var = m.group(1), m.group(2)
            if kind == "S":
                errors.append(f"[plugin] {name}: assigns the global '{var}' -- a missing `local`?")
            elif var not in KNOWN_GLOBALS:
                errors.append(f"[plugin] {name}: reads the global '{var}' -- a mistyped local?")
    return sorted(set(errors)), []


# Luau names the engine may read as globals on top of KNOWN_GLOBALS.
ENGINE_GLOBALS = KNOWN_GLOBALS | {
    "_G", "shared", "Random", "DateTime", "Font", "buffer", "SharedTable",
    "Vector3int16", "Vector2int16", "Region3int16", "PathWaypoint",
    "CatalogSearchParams", "FloatCurveKey", "RotationCurveKey", "UserSettings",
    "SecurityCapabilities", "vector", "gcinfo", "newproxy", "elapsedTime",
    "version", "stats", "delay", "spawn", "wait",
}


def check_engine_globals(src_dir):
    """Stray globals in the engine and packs: a local used before the line
    that declares it, or a mistyped name, compiles and fails only when that
    line runs (a ragdoll's `buckle` did exactly that). The engine is Luau, so
    each file is turned into Lua 5.1 first -- only compound assignment
    (`x += 1`) needs it -- and compiled with a stock compiler. A file with
    other Luau-only syntax (type annotations) cannot be checked this way and
    is named in one warning."""
    import shutil
    luac = shutil.which("luac5.1") or shutil.which("luac")
    if not luac:
        return [], ["no luac on PATH -- the engine was not checked for stray globals"]
    compound = re.compile(r"([A-Za-z_][\w.\[\]]*)\s*([-+*/])=\s*")
    errors, unchecked = [], []
    fd, tmp = tempfile.mkstemp(suffix=".lua")
    os.close(fd)
    try:
        for base, _, files in os.walk(src_dir):
            for name in sorted(files):
                if not name.endswith(".luau"):
                    continue
                path = os.path.join(base, name)
                rel = os.path.relpath(path, ROOT)
                with open(path, encoding="utf-8") as f:
                    text = compound.sub(lambda m: f"{m.group(1)} = {m.group(1)} {m.group(2)} ", f.read())
                with open(tmp, "w", encoding="utf-8") as f:
                    f.write(text)
                result = subprocess.run([luac, "-l", "-p", tmp], capture_output=True, text=True)
                if result.returncode != 0:
                    unchecked.append(rel)
                    continue
                for m in re.finditer(r"([GS])ETGLOBAL\s.*;\s*([A-Za-z_][\w]*)", result.stdout):
                    kind, var = m.group(1), m.group(2)
                    if kind == "S":
                        errors.append(f"{rel}: assigns the global '{var}' -- a missing `local`?")
                    elif var not in ENGINE_GLOBALS:
                        errors.append(f"{rel}: reads the global '{var}' -- used before its `local`, or mistyped?")
    finally:
        os.remove(tmp)
    warnings = []
    if unchecked:
        warnings.append("not checked for stray globals (Luau-only syntax): " + ", ".join(sorted(unchecked)))
    return sorted(set(errors)), warnings


def check_remote_names(src_dir):
    """A remote made with EnsureRemote("X") must not share its name with a
    module at the ReplicatedStorage root: FindFirstChild would hand back the
    module as the remote, and the first :Connect on it stops the script
    (WeaponCharge did, and every weapon stopped dealing damage)."""
    rs = os.path.join(src_dir, "ReplicatedStorage")
    taken = set()
    if os.path.isdir(rs):
        for name in os.listdir(rs):
            base = name.split(".")[0]
            if base:
                taken.add(base)
    errors = []
    pattern = re.compile(r'[Ee]nsureRemote\(\s*"([A-Za-z_]\w*)"')
    for base, _, files in os.walk(src_dir):
        for name in files:
            if not name.endswith(".luau"):
                continue
            path = os.path.join(base, name)
            with open(path, encoding="utf-8") as f:
                for m in pattern.finditer(f.read()):
                    if m.group(1) in taken:
                        errors.append(f"{os.path.relpath(path, ROOT)}: the remote '{m.group(1)}' has the name of ReplicatedStorage.{m.group(1)}")
    return sorted(set(errors))


def run_plugin_code_test():
    """tools/test_plugin_code.lua: the plugin's code helpers (the index of the
    engine's names, the code check, autocomplete, snippets) against this
    repo's engine and packs. Needs a Lua 5.1 interpreter; skipped, with a
    note, without one."""
    import shutil
    lua = shutil.which("lua5.1") or shutil.which("lua")
    test = os.path.join(ROOT, "tools", "test_plugin_code.lua")
    if not os.path.exists(test):
        return [], []
    if not lua:
        return [], ["no lua5.1 on PATH -- the plugin's code helpers were not tested"]
    # Every tools/test_*.lua there is, as many at once as there are processors.
    tests = sorted(glob.glob(os.path.join(ROOT, "tools", "test_*.lua")))

    def run(path):
        name = os.path.basename(path)
        result = subprocess.run([lua, path, ROOT], capture_output=True, text=True, cwd=ROOT)
        found = [f"[{name}] {line[6:]}" for line in result.stdout.splitlines() if line.startswith("FAIL: ")]
        if result.returncode != 0 and not found:
            found.append(f"[{name}] the test did not run: " + (result.stderr.strip() or result.stdout.strip())[-400:])
        return found

    errors = []
    with ThreadPoolExecutor(os.cpu_count() or 2) as pool:
        for found in pool.map(run, tests):
            errors += found
    return errors, []


def check_map(tool):
    return importlib.import_module(tool).place_errors()


def map_checks():
    """The packs' maps that are here, walked at once: every tools/check_<map>.py
    with a place_errors() (tools/map_walk.py says how to make one)."""
    there = [os.path.basename(p)[:-3] for p in sorted(glob.glob(os.path.join(ROOT, "tools", "check_*.py")))
             if os.path.abspath(p) != os.path.abspath(__file__)
             and "def place_errors(" in open(p, encoding="utf-8").read()]
    if not there:
        return []
    with ProcessPoolExecutor(min(len(there), os.cpu_count() or 2)) as pool:
        return [e for found in pool.map(check_map, there) for e in found]


def check_model_values(src_dir):
    """Values in the .model.json files: a dictionary has to name its type ({"CFrame": {...}},
    {"Vector3": [...]}), or rojo refuses the file. Said here too, for a place without rojo."""
    errors = []

    def walk(inst, rel, at):
        at = f"{at}/{inst.get('name') or inst.get('className') or '?'}"
        for part in ("properties", "attributes"):
            for key, value in (inst.get(part) or {}).items():
                if isinstance(value, dict) and not (len(value) == 1 and next(iter(value))[:1].isupper()):
                    errors.append(f"{rel}: {at}.{key} does not name its type ({', '.join(sorted(value))})")
        for child in inst.get("children") or []:
            walk(child, rel, at)

    for folder, _, files in os.walk(src_dir):
        for name in sorted(files):
            if name.endswith((".model.json", ".meta.json")):
                path = os.path.join(folder, name)
                with open(path, encoding="utf-8") as f:
                    walk(json.load(f), os.path.relpath(path, ROOT), "")
    return errors


def check_redefinitions(dirs):
    """A function defined twice in one file (`function Glacier.IsDown` twice:
    the second silently takes the first's place, and every caller of the
    first gets the second). Allowed when the first is kept first
    (`local renderModels = ProjectileTab.Render`), to wrap it."""
    errors = []
    pattern = re.compile(r"^function ([A-Za-z_]\w*(?:[.:][A-Za-z_]\w*)+)\s*\(", re.M)
    for top in dirs:
        for dirpath, _, files in os.walk(top):
            for name in files:
                if not name.endswith(".luau"):
                    continue
                path = os.path.join(dirpath, name)
                with open(path, encoding="utf-8") as f:
                    text = f.read()
                seen = {}
                for m in pattern.finditer(text):
                    fn = m.group(1)
                    line = text.count("\n", 0, m.start()) + 1
                    if fn in seen:
                        between = text[seen[fn][1]:m.start()]
                        kept = re.search(r"=\s*" + re.escape(fn) + r"\s*(\n|$|--)", between)
                        if not kept:
                            rel = os.path.relpath(path, ROOT)
                            errors.append(f"{rel}:{line}: {fn} is defined again (first at line {seen[fn][0]}) "
                                          "-- the second replaces the first for every caller")
                    seen[fn] = (line, m.end())
    return errors


def check_fades(src_dir):
    """A CanvasGroup only fades (GroupTransparency) in a ScreenGui whose
    ZIndexBehavior is Sibling, and one a script makes is Global: the camera's
    sign stayed up for good, and medals went without fading."""
    errors = []
    for base, _, files in os.walk(src_dir):
        for name in files:
            if name.endswith(".luau"):
                path = os.path.join(base, name)
                with open(path, encoding="utf-8") as f:
                    source = f.read()
                if '"CanvasGroup"' in source and "ZIndexBehavior.Sibling" not in source:
                    errors.append(f"{os.path.relpath(path, ROOT)}: a CanvasGroup, and no gui with ZIndexBehavior.Sibling: it will not fade")
    return sorted(errors)


def main():
    if len(sys.argv) > 1:
        place = sys.argv[1]
    else:
        fd, place = tempfile.mkstemp(suffix=".rbxlx")
        os.close(fd)
        rojo = os.environ.get("ROJO", "rojo")
        result = subprocess.run([rojo, "build", "-o", place], cwd=ROOT,
                                capture_output=True, text=True)
        if result.returncode != 0:
            print(result.stdout + result.stderr)
            print("FAIL: rojo build")
            return 1

    root, errors, warnings = check(place)
    scripts = sum(1 for n in root.walk() if n.cls in SCRIPT_CLASSES)
    gerrors, gwarnings = check_engine_globals(os.path.join(ROOT, "src"))
    errors += gerrors
    warnings += gwarnings
    errors += check_remote_names(os.path.join(ROOT, "src"))
    errors += check_fades(os.path.join(ROOT, "src"))
    import pack_api
    errors += pack_api.check(ROOT)
    errors += map_checks()
    import packs
    errors += [w for f in sorted(glob.glob(os.path.join(ROOT, "*.project.json"))) for w in [packs.stale(f)] if w]
    errors += check_model_values(os.path.join(ROOT, "src"))
    errors += check_redefinitions([os.path.join(ROOT, "src"), os.path.join(ROOT, "plugin")])

    # The dev tools plugin builds on its own, as a model; its scripts get the
    # same require checks. XML, so it parses like the place does.
    plugin_project = os.path.join(ROOT, "plugin.project.json")
    if os.path.exists(plugin_project):
        fd, plugin_out = tempfile.mkstemp(suffix=".rbxmx")
        os.close(fd)
        rojo = os.environ.get("ROJO", "rojo")
        result = subprocess.run([rojo, "build", "plugin.project.json", "-o", plugin_out],
                                cwd=ROOT, capture_output=True, text=True)
        if result.returncode != 0:
            print(result.stdout + result.stderr)
            errors.append("the dev tools plugin does not build (plugin.project.json)")
        else:
            proot, perrors, _ = check(plugin_out, place_rules=False)
            errors += [f"[plugin] {e}" for e in perrors]
            scripts += sum(1 for n in proot.walk() if n.cls in SCRIPT_CLASSES)
        serrors, swarnings = check_plugin_source(os.path.join(ROOT, "plugin"))
        errors += serrors
        warnings += swarnings
        terrors, twarnings = run_plugin_code_test()
        errors += terrors
        warnings += twarnings
    for w in warnings:
        print("warning:", w)
    for e in errors:
        print("ERROR:", e)
    print(f"{scripts} scripts checked, {len(errors)} errors, {len(warnings)} warnings")
    return 1 if errors else 0


if __name__ == "__main__":
    sys.exit(main())
