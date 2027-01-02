#!/usr/bin/env python3
"""What packs use of the engine, held against what is open to them.

    python tools/pack_api.py                 # the packs in src/ServerStorage/Packs
    python tools/pack_api.py ../My-Pack/pack # a pack somewhere else

Open to a pack is what ReplicatedStorage/Glacier.luau has: its functions, and its
MODULES table (docs/PACKS.md, "What a pack may use"). The rest of the engine can
change any day, and a pack that reached into it would break then. So this is an
error in a pack:

  * a module of GlacierModules that is not in MODULES
  * Glacier.<name> that is not there
  * going into ServerScriptService.Glacier1, the engine's own scripts
  * a PackInfo that does not say which Glacier it needs, or needs another one
"""
import os
import re
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))


def read(path):
    with open(path, encoding="utf-8") as f:
        return f.read()


def code(source):
    """The source without its comments, every line where it was."""
    source = re.sub(r"--\[(=*)\[.*?\]\1\]", lambda m: "\n" * m.group(0).count("\n"), source, flags=re.S)
    out = []
    for line in source.split("\n"):
        at, quote = 0, None
        while at < len(line):
            c = line[at]
            if quote:
                if c == "\\":
                    at += 1
                elif c == quote:
                    quote = None
            elif c in "\"'`":
                quote = c
            elif line.startswith("--", at):
                line = line[:at]
                break
            at += 1
        out.append(line)
    return "\n".join(out)


def version(text):
    m = re.fullmatch(r"v?(\d+)\.?(\d*)\.?(\d*)", str(text).strip())
    return tuple(int(x or 0) for x in m.groups()) if m else None


def engine(root=ROOT):
    """(names on Glacier, shared modules open to packs, the version)"""
    base = os.path.join(root, "src", "ReplicatedStorage")
    text = code(read(os.path.join(base, "Glacier.luau")))
    names = set(re.findall(r"function Glacier[.:](\w+)", text))
    names |= set(re.findall(r"^\s*Glacier\.(\w+)\s*=", text, re.M))
    names |= set(re.findall(r"^\t(\w+)\s*= \{ vm =", text, re.M))
    shared = set(re.findall(r'sharedModule\("(\w+)"\)', text))
    number = re.search(r'NUMBER = "([^"]+)"', read(os.path.join(base, "GlacierModules", "Version.luau"))).group(1)
    return names, shared, number


def games_in(pack):
    """The games of a pack (GlacierModules/PackTree): { name: path }."""
    at = os.path.join(pack, "Games")
    return {n: os.path.join(at, n) for n in sorted(os.listdir(at)) if os.path.isdir(os.path.join(at, n))} if os.path.isdir(at) else {}


def check_pack(pack, root=ROOT, open_=None, within=False):
    names, shared, number = open_ or engine(root)
    errors = []
    title = os.path.basename(os.path.normpath(pack))
    for path in games_in(pack).values():
        errors += check_pack(path, root, open_, within=True)
    for at, dirs, files in os.walk(pack):
        if os.path.normpath(at) == os.path.normpath(pack) and "Games" in dirs:
            dirs.remove("Games")
        dirs.sort()
        for file in sorted(files):
            if not file.endswith((".luau", ".lua")):
                continue
            path = os.path.join(at, file)
            text = code(read(path))
            where = f"{title}/{os.path.relpath(path, pack)}"

            def say(m, what):
                errors.append(f"{where}:{text.count(chr(10), 0, m.start()) + 1}: {what}")

            # GlacierModules, asked for by name, straight or through a local.
            holders = set(re.findall(r'(?:local\s+)?(\w+)\s*=\s*[^\n]*"GlacierModules"\)\s*$', text, re.M))
            reach = [r'"GlacierModules"\)', r"\bGlacierModules"] + [r"(?<![\w.:])%s" % re.escape(h) for h in holders]
            for r in reach:
                for m in re.finditer(r + r'(?::(?:WaitForChild|FindFirstChild)\("(\w+)"|\.([A-Z]\w+))', text):
                    module = m.group(1) or m.group(2)
                    if module not in shared:
                        say(m, f"uses GlacierModules.{module}, which is not open to packs (MODULES in ReplicatedStorage/Glacier)")
            # The front door, by whatever name it has here.
            doors = set(re.findall(r'(\w+)\s*=\s*require\([^\n]*"Glacier"\)\s*\)(?![.:])', text))
            # (What is only said, in quotes, is no use of it.)
            bare = re.sub(r'"(?!Glacier")[^"\n]*"', lambda m: '"' + " " * (len(m.group(0)) - 2) + '"', text)
            for r in [r"(?<![\w.:])%s" % re.escape(d) for d in doors] + [r'require\([^\n()]*(?:\([^\n()]*\)[^\n()]*)*"Glacier"\)\)']:
                for m in re.finditer(r + r"[.:](\w+)", bare):
                    if m.group(1) not in names:
                        say(m, f"uses Glacier.{m.group(1)}, which there is not")
            for m in re.finditer(r'(?:WaitForChild|FindFirstChild)\("Glacier1"|\bServerScriptService\.Glacier1\b', text):
                say(m, "goes into ServerScriptService.Glacier1: the engine's own scripts are not open to packs (Glacier.ModeModule for a mode's module)")
    info = os.path.join(pack, "PackInfo.luau")
    if not os.path.exists(info):
        errors.append(f"{title}: has no PackInfo")
    else:
        m = re.search(r'^\s*Glacier\s*=\s*["\']?([^"\',\s]+)', code(read(info)), re.M)
        need, have = m and version(m.group(1)), version(number)
        if not m and within:
            pass    # the pack it is in says
        elif not m:
            errors.append(f"{title}/PackInfo: does not say which Glacier it needs (Glacier = \"{number}\")")
        elif not need:
            errors.append(f"{title}/PackInfo: Glacier = {m.group(1)} is not a version")
        elif need[0] != have[0] or need > have:
            errors.append(f"{title}/PackInfo: needs Glacier {m.group(1)}, and this is {number}")
    return errors


def check(root=ROOT, folder=None):
    folder = folder or os.path.join(root, "src", "ServerStorage", "Packs")
    open_, errors = engine(root), []
    for name in sorted(os.listdir(folder)) if os.path.isdir(folder) else []:
        pack = os.path.join(folder, name)
        if os.path.isdir(pack):
            errors += check_pack(pack, root, open_)
    return errors


if __name__ == "__main__":
    found = []
    if len(sys.argv) > 1:
        for p in sys.argv[1:]:
            found += check_pack(p)
    else:
        found = check()
    for e in found:
        print("ERROR:", e)
    print(f"packs' use of the engine: {len(found)} errors")
    sys.exit(1 if found else 0)
