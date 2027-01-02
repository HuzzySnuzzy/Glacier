"""Paints assets/camos: the pictures to upload of the camos the game paints
itself, from the same seeds and code it paints them with (GlacierModules/CamoArt
and CamoStreaks). A still camo wears its uploaded one from then on, sharper; a
moving one where the game may not paint its own, and as its glow map.

    python3 tools/make_camo_textures.py [Name ...]     (needs lua5.1, Pillow, numpy)

With --examples DIR also draws what they look like on a gun, there.
"""
import multiprocessing
import os
import subprocess
import sys

import numpy as np
from PIL import Image

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
# (Zombies' own: its folder beside this one.)
FOLDERS = ("src/ReplicatedStorage/GlacierContent/Camos", "src/ServerStorage/Packs/Enfrosted/Games/Zombies/Camos",
           "../Glacier-Enfrosted/src/ServerStorage/Packs/Enfrosted/Games/Zombies/Camos")
MODULES = os.path.join(ROOT, "src/ReplicatedStorage/GlacierModules")
OUT = os.path.join(ROOT, "assets/camos")
SIZE = 1024

# A camo's picture, by the game's own code: size x size, still and at each of `times`.
LUA = """
buffer = {
	create = function(n) return {} end,
	writeu32 = function(b, at, v) b[at] = v end,
	copy = function(to, at, from, start, n) for i = 0, n - 4, 4 do to[at + i] = from[start + i] end end,
}
local modules, camo, size, detail = arg[1], dofile(arg[2]), tonumber(arg[3]), tonumber(arg[4])
local floor, char = math.floor, string.char
local function write(out)
	local row = {}
	for y = 0, size - 1 do
		for x = 0, size - 1 do
			local v = out[(y * size + x) * 4]
			row[x + 1] = char(v % 256, floor(v / 256) % 256, floor(v / 65536) % 256, floor(v / 16777216))
		end
		io.write(table.concat(row))
	end
end
local Painter = dofile(modules .. (camo.streaks and "/CamoStreaks.luau" or "/CamoArt.luau"))
local s = camo.streaks and Painter.New(camo.streaks.seed, size) or Painter.New(camo.drawn, size, nil, detail > 1 and detail or nil)
if #arg == 4 then
	Painter.Light(s, nil)
	write(s.out)
end
for i = 5, #arg do
	Painter.Light(s, tonumber(arg[i]))
	write(s.out)
end
"""


def paint(path, size, detail=1, times=()):
    """The camo at `path`: [size x size x rgba], one still or one for each time."""
    raw = subprocess.run(["lua5.1", "-", MODULES, path, str(size), str(detail), *[str(t) for t in times]],
                         input=LUA.encode(), capture_output=True, check=True).stdout
    return list(np.frombuffer(raw, np.uint8).reshape(-1, size, size, 4))


def camos():
    """{ name: path } of every camo the game paints."""
    out = {}
    for folder in FOLDERS:
        if not os.path.isdir(os.path.join(ROOT, folder)):
            continue
        for f in sorted(os.listdir(os.path.join(ROOT, folder))):
            path = os.path.join(ROOT, folder, f)
            src = open(path).read()
            if "\n\tdrawn = {" in src or "\n\tstreaks = {" in src:
                out[f[:-5]] = path
    return out


def save(job):
    name, path = job
    a = paint(path, SIZE, 4)[0]
    img = Image.fromarray(a, "RGBA")
    if (a[..., 3] == 255).all():
        img = img.convert("RGB")
    out = os.path.join(OUT, name.lower() + ".png")
    img.save(out, optimize=True)
    return "%s  %d KB" % (os.path.relpath(out, ROOT), os.path.getsize(out) // 1024)


def main():
    args = sys.argv[1:]
    examples = None
    if "--examples" in args:
        i = args.index("--examples")
        examples = args[i + 1]
        del args[i:i + 2]
    todo = [(n, p) for n, p in camos().items() if not args or n in args]
    os.makedirs(OUT, exist_ok=True)
    with multiprocessing.Pool(min(4, os.cpu_count() or 1)) as pool:
        for line in pool.imap(save, todo, chunksize=1):
            print("wrote", line, flush=True)
    if examples:
        sys.path.insert(0, os.path.join(ROOT, "tools", "art"))
        import camo_examples
        camo_examples.draw(examples)


if __name__ == "__main__":
    main()
