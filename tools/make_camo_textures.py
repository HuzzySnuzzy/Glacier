"""Paints assets/camos/obsidian.png, the still picture of the Obsidian camo
(Zombies' upgraded guns), from the same seed and code the game draws its moving
one with (GlacierModules/CamoStreaks). White where it glows, dark grey where the
glass only shines, clear elsewhere: tinted by the camo, and its own glow map.

    python3 tools/make_camo_textures.py            (needs lua5.1, Pillow, numpy)

With --examples DIR also draws what the colours look like on a gun, there.
"""
import os
import re
import subprocess
import sys

import numpy as np
from PIL import Image

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
CAMO = os.path.join(ROOT, "src/ServerStorage/Packs/Zombies/Camos/Obsidian.luau")
STREAKS = os.path.join(ROOT, "src/ReplicatedStorage/GlacierModules/CamoStreaks.luau")
OUT = os.path.join(ROOT, "assets/camos/obsidian.png")

LUA = """
local Streaks = assert(loadfile(arg[1]))()
local seed, size = tonumber(arg[2]), tonumber(arg[3])
local f = Streaks.Field(seed, size)
local function row(get)
	for y = 0, size - 1 do
		local t = {}
		for x = 0, size - 1 do t[x + 1] = string.char(math.floor(get(y * size + x) * 255 + 0.5)) end
		io.write(table.concat(t))
	end
end
row(function(i) return f.sheen[i] end)
row(function(i) return f.glow[i] or 0 end)
row(function(i) return (f.lane[i] or 0) / 255 end)
"""


def field(seed, size):
    """sheen, glow (0-1) and lane, size x size, from the game's own code."""
    raw = subprocess.run(["lua5.1", "-", STREAKS, str(seed), str(size)], input=LUA.encode(),
                         capture_output=True, check=True).stdout
    a = np.frombuffer(raw, np.uint8).reshape(3, size, size).astype(float)
    return a[0] / 255, a[1] / 255, a[2].astype(int)


def over(sheen, lit, grey=96):
    solid = sheen + (1 - sheen) * lit
    return grey + (255 - grey) * lit / np.maximum(solid, 1e-6), solid


def camo():
    """seed, and { name: (r, g, b) } of the camo's colours."""
    src = open(CAMO).read()
    colours = {m[0]: tuple(int(v) for v in m[1:]) for m in re.findall(
        r'name = "(\w+)", color = \{ (\d+), (\d+), (\d+) \}', src)}
    return int(re.search(r"seed = (\d+)", src)[1]), colours


def main():
    seed, _ = camo()
    sheen, glow, _ = field(seed, 1024)
    grey, solid = over(sheen, glow * 0.8)
    os.makedirs(os.path.dirname(OUT), exist_ok=True)
    g = np.where(solid > 0, grey, 96)
    Image.fromarray(np.dstack([g, g, g, solid * 255]).astype(np.uint8), "RGBA").save(OUT, optimize=True)
    print("wrote", os.path.relpath(OUT, ROOT))
    if "--examples" in sys.argv:
        sys.path.insert(0, os.path.join(ROOT, "tools", "art"))
        import camo_examples
        camo_examples.draw(sys.argv[sys.argv.index("--examples") + 1])


if __name__ == "__main__":
    main()
