#!/usr/bin/env python3
"""Build each pack into its own .rbxm, ready to upload to Roblox.

    python3 tools/build_packs.py                 every pack
    python3 tools/build_packs.py Zombies         one (or several) by name
    python3 ../Glacier/tools/build_packs.py .    the packs of a folder of their own (tools/packs.py)

Packs are found in src/ServerStorage/Packs/ (built into the place) and in
packs/ (kept out of the place: published packs you still edit here). Each
is written to build/packs/<Name>.rbxm, in the folder the pack is from. Then, per pack:

  1. Studio: File > Insert from File... and pick build/packs/<Name>.rbxm
     (or drag it into the Explorer). It arrives as a Folder named <Name>.
  2. Right-click it > Save to Roblox. First time: a new Model, owned by the
     game's owner (the account or group) -- copy its asset ID. After that:
     choose the same asset to OVERWRITE it, and every new server loads the
     new version (no place publish needed).
  3. First time only: add the ID to src/ServerScriptService/Glacier1/
     PackList.luau, and move the pack's folder from src/ServerStorage/Packs/
     to packs/ so the place no longer carries its own copy.

docs/PACKS.md (Publishing a pack) has the whole story.
"""
import json
import os
import subprocess
import sys
import tempfile

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SOURCES = [os.path.join(ROOT, "src", "ServerStorage", "Packs"), os.path.join(ROOT, "packs")]
OUT = os.path.join(ROOT, "build", "packs")


def packs():
    found = {}
    for base in SOURCES:
        if not os.path.isdir(base):
            continue
        for name in sorted(os.listdir(base)):
            path = os.path.join(base, name)
            if os.path.isdir(path) and not name.startswith("."):
                if name in found:
                    print(f"warning: {name} is in both {found[name]} and {path}; building the first")
                    continue
                found[name] = path
    return found


def build(name, path, rojo, into=OUT):
    os.makedirs(into, exist_ok=True)
    out = os.path.join(into, name + ".rbxm")
    with tempfile.NamedTemporaryFile("w", suffix=".project.json", delete=False, dir=ROOT) as f:
        json.dump({"name": name, "tree": {"$path": os.path.relpath(path, ROOT).replace(os.sep, "/")}}, f)
        project = f.name
    try:
        result = subprocess.run([rojo, "build", project, "-o", out], cwd=ROOT,
                                capture_output=True, text=True)
    finally:
        os.unlink(project)
    if result.returncode != 0:
        print(f"FAIL {name}: {result.stderr.strip() or result.stdout.strip()}")
        return False
    print(f"ok   {name:<20} {os.path.relpath(out)}  ({os.path.getsize(out) // 1024} KB)")
    return True


def main():
    rojo = os.environ.get("ROJO", "rojo")
    found = packs()
    wanted = sys.argv[1:] or list(found)
    ok = True
    for name in wanted:
        theirs = os.path.join(name, "src", "ServerStorage", "Packs")
        if os.path.isdir(theirs):
            for pack in sorted(os.listdir(theirs)):
                if os.path.isdir(os.path.join(theirs, pack)):
                    ok = build(pack, os.path.join(theirs, pack), rojo, os.path.join(os.path.abspath(name), "build", "packs")) and ok
            continue
        if name not in found:
            print(f"FAIL {name}: no such pack (have: {', '.join(found)})")
            ok = False
            continue
        ok = build(name, found[name], rojo) and ok
    if ok:
        print("\nNext: Studio > Insert from File, right-click the folder > Save to Roblox "
              "(overwrite the same asset to update it). docs/PACKS.md, Publishing a pack.")
    sys.exit(0 if ok else 1)


if __name__ == "__main__":
    main()
