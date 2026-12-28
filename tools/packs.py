#!/usr/bin/env python3
"""Packs that live in folders (repositories) of their own, beside this one:

    Glacier/                  the engine
    Glacier-Zombies/          src/ServerStorage/Packs/Zombies, and its docs, tools, art
    Glacier-Tycoon/           ...

    python3 tools/packs.py check ../Glacier-Tycoon
        everything there is to check, with the pack in: its project builds, and
        tools/check_place.py on Glacier and the pack put together (Glacier's tests and
        the pack's). What the pack's GitHub check runs. Several folders: all at once.
    python3 tools/packs.py join OUT ../Glacier-Tycoon ...
        Glacier and the packs in one folder, as if they had never been apart: for a tool
        that wants both. OUT is made; it must not be there, or be empty.
    python3 tools/packs.py project FILE ../Glacier-Zombies ../Glacier-Multiplayer ...
        a Rojo project that is Glacier with those packs in. What was in FILE of its own
        stays (name, ports, a pack's $attributes).
    python3 tools/packs.py refresh FILE ...
        the same with the packs FILE has already: after Glacier's default.project.json
        has changed.
    python3 tools/packs.py setup ../My-Pack
        what a pack's folder needs round the pack: default.project.json, the GitHub
        check, rokit.toml, .gitignore. Files that are there are left alone.

Pure Python; Rojo (the ROJO variable, else `rojo`) for `check`.
"""
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
PACKS = os.path.join("src", "ServerStorage", "Packs")
SKIP = {".git", ".github", "build", "__pycache__", "node_modules"}
MINE = ("src", "tools", "docs", "assets", "art", "plugin")      # what is taken along of a pack's folder

WORKFLOW = """name: check

on:
  push:
  pull_request:
  workflow_dispatch:

jobs:
  place:
    runs-on: ubuntu-latest
    defaults:
      run:
        working-directory: pack
    steps:
      - uses: actions/checkout@v4
        with:
          path: pack

      - name: Glacier, as it is now
        uses: actions/checkout@v4
        with:
          repository: HuzzySnuzzy/Glacier
          path: Glacier

      - name: Install Rojo
        run: |
          curl -sSL -o "$RUNNER_TEMP/rojo.zip" https://github.com/rojo-rbx/rojo/releases/download/v7.4.4/rojo-7.4.4-linux-x86_64.zip
          unzip -q "$RUNNER_TEMP/rojo.zip" -d "$HOME/bin"
          echo "$HOME/bin" >> "$GITHUB_PATH"

      - name: Install Lua 5.1 (runs the tests)
        run: sudo apt-get install -y -q lua5.1

      - name: Build and check the game
        run: python3 ../Glacier/tools/packs.py check .
"""


def packs_of(folder):
    """{ name: path } of the packs in a folder; it has to have one."""
    at = os.path.join(folder, PACKS)
    found = {n: os.path.join(at, n) for n in sorted(os.listdir(at)) if os.path.isdir(os.path.join(at, n))} if os.path.isdir(at) else {}
    if not found:
        sys.exit(f"{folder}: no pack in it ({PACKS.replace(os.sep, '/')}/<Name>)")
    return found


def slashes(path):
    return path.replace(os.sep, "/")


def read(path):
    with open(path, encoding="utf-8") as f:
        return json.load(f)


# ---- projects ----------------------------------------------------------------

def project(file, packs):
    """The project FILE should hold: Glacier's own, seen from there, with `packs`
    ({ name: path }) in ServerStorage.Packs."""
    home = os.path.dirname(os.path.abspath(file))
    was = read(file) if os.path.exists(file) else {}
    out = read(os.path.join(ROOT, "default.project.json"))

    def move(node):
        for key, value in node.items():
            if key == "$path":
                node[key] = slashes(os.path.relpath(os.path.join(ROOT, value), home))
            elif isinstance(value, dict) and not key.startswith("$"):
                move(value)
    move(out["tree"])
    old = was.get("tree", {}).get("ServerStorage", {}).get("Packs", {})
    folder = {"$className": "Folder"}
    for name in sorted(packs):
        folder[name] = {"$path": slashes(os.path.relpath(packs[name], home))}
        if "$attributes" in old.get(name, {}):
            folder[name]["$attributes"] = old[name]["$attributes"]
    out["tree"]["ServerStorage"]["Packs"] = folder
    out["name"] = was.get("name") or os.path.basename(file).replace(".project.json", "").replace("default", os.path.basename(home))
    return {**out, **{k: v for k, v in was.items() if k not in ("name", "tree")}}


def packs_in(file):
    home = os.path.dirname(os.path.abspath(file))
    folder = read(file).get("tree", {}).get("ServerStorage", {}).get("Packs")
    return folder and {n: os.path.normpath(os.path.join(home, v["$path"])) for n, v in folder.items() if not n.startswith("$")}


def write(file, data):
    with open(file, "w", encoding="utf-8", newline="\n") as f:
        f.write(json.dumps(data, indent=2) + "\n")
    print("wrote", os.path.relpath(file))


def stale(file):
    """Why a project with packs in is not what `project` would write, or None."""
    packs = packs_in(file)
    if packs is not None and project(file, packs) != read(file):
        return f"{os.path.basename(file)} is not as Glacier's default.project.json has it now: python3 tools/packs.py refresh {os.path.basename(file)}"
    return None


# ---- together ----------------------------------------------------------------

def join(out, folders):
    if os.path.isdir(out) and os.listdir(out):
        sys.exit(f"{out} is there already, and not empty")
    ignore = lambda at, names: [n for n in names if n in SKIP]
    os.makedirs(out, exist_ok=True)
    for name in os.listdir(ROOT):
        path = os.path.join(ROOT, name)
        if name in SKIP or name == "art":
            continue
        if os.path.isdir(path):
            shutil.copytree(path, os.path.join(out, name), ignore=ignore)
        else:
            shutil.copy2(path, out)
    twice = []
    for folder in folders:
        packs_of(folder)
        for top in MINE:
            for at, dirs, files in os.walk(os.path.join(folder, top)):
                dirs[:] = [d for d in dirs if d not in SKIP]
                to = os.path.join(out, os.path.relpath(at, folder))
                os.makedirs(to, exist_ok=True)
                for file in files:
                    if os.path.exists(os.path.join(to, file)):
                        twice.append(slashes(os.path.relpath(os.path.join(at, file), folder)))
                    else:
                        shutil.copy2(os.path.join(at, file), to)
    if twice:
        sys.exit("in two of them, by the same name: " + ", ".join(twice))


def check(folders):
    rojo = os.environ.get("ROJO", "rojo")
    bad = 0
    with tempfile.TemporaryDirectory() as tmp:
        for folder in folders:
            file = os.path.join(folder, "default.project.json")
            if not os.path.exists(file):
                print(f"ERROR: {folder}: no default.project.json (tools/packs.py setup)")
                bad += 1
                continue
            why = stale(file)
            missing = set(packs_of(folder)) - set(packs_in(file) or {})
            if missing:
                why = "default.project.json has no " + ", ".join(sorted(missing))
            if why:
                print("ERROR:", why)
                bad += 1
            place = os.path.join(tmp, "place.rbxlx")
            result = subprocess.run([rojo, "build", file, "-o", place], capture_output=True, text=True)
            if result.returncode != 0:
                print(result.stdout + result.stderr)
                print(f"ERROR: {folder}: does not build")
                bad += 1
            else:
                print(f"{os.path.basename(os.path.abspath(folder))}: builds ({os.path.getsize(place) // 1024} KB)")
        both = os.path.join(tmp, "joined")
        join(both, folders)
        sys.stdout.flush()
        return 1 if subprocess.run([sys.executable, os.path.join(both, "tools", "check_place.py")]).returncode or bad else 0


def setup(folder):
    def put(path, text):
        path = os.path.join(folder, path)
        if os.path.exists(path):
            print("left alone", os.path.relpath(path))
            return
        os.makedirs(os.path.dirname(path), exist_ok=True)
        with open(path, "w", encoding="utf-8", newline="\n") as f:
            f.write(text)
        print("wrote", os.path.relpath(path))
    packs = packs_of(folder)
    file = os.path.join(folder, "default.project.json")
    if os.path.exists(file):
        print("left alone", os.path.relpath(file))
    else:
        write(file, project(file, packs))
    put(os.path.join(".github", "workflows", "check.yml"), WORKFLOW)
    for name in ("rokit.toml", ".gitignore"):
        with open(os.path.join(ROOT, name), encoding="utf-8") as f:
            put(name, f.read())


def main(args):
    if len(args) < 2 or args[0] not in ("check", "join", "project", "refresh", "setup"):
        print(re.sub(r"\n\nPure Python.*", "", __doc__, flags=re.S))
        return 2
    what, rest = args[0], args[1:]
    if what == "check":
        return check(rest)
    if what == "join":
        join(rest[0], rest[1:])
        print("wrote", rest[0])
    elif what == "project":
        write(rest[0], project(rest[0], {n: p for f in rest[1:] for n, p in packs_of(f).items()}))
    elif what == "refresh":
        for file in rest:
            write(file, project(file, packs_in(file) or {}))
    else:
        for folder in rest:
            setup(folder)
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
