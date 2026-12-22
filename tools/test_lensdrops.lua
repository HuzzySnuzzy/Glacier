-- tools/test_lensdrops.lua: water on the lens
-- (ReplicatedStorage.GlacierModules.LensDrops), outside Roblox. Run by
-- tools/check_place.py; prints FAIL: lines.
--
--   lua5.1 tools/test_lensdrops.lua <repo root>

local root = arg[1] or "."
local fails = 0
local function check(cond, what) if not cond then fails = fails + 1 print("FAIL: " .. what) end end
local L = assert(loadfile(root .. "/src/ReplicatedStorage/GlacierModules/LensDrops.luau"))()

local seed = 11
local function rand() seed = (seed * 16807) % 2147483647 return seed / 2147483647 end

-- Two that touch are one.
local a = L.new(rand)
a:Land(0.5, 0.5, 0.01)
a:Land(0.505, 0.5, 0.01)
check(#a.list == 1 and a.list[1].r > 0.0125 and a.list[1].r < 0.0127, "two that touch join, their water added")

-- A small one stays put and dries; a heavy one runs, eats what is below it
-- and leaves beads above.
local b = L.new(rand)
local small, big = b:Put(0.2, 0.4, 0.006), b:Put(0.8, 0.2, 0.024)
local prey = b:Put(0.8, 0.26, 0.008)
for _ = 1, 60 * 2 do b:Step(1 / 60, 0, 1.78, 1) end
check(small.y == 0.4 and small.r < 0.006 and not small.gone, "a small one clings and dries")
check(big.y > 0.24, "a heavy one runs")
check(prey.gone, "and swallows what is in its way")
local left = 0
for _, d in ipairs(b.list) do if d ~= big and d ~= small and d.y < big.y then left = left + 1 end end
check(left >= 1, "and leaves beads behind it")

-- A minute of downpour at a poor frame rate: never too many, all on screen,
-- mostly specks, a few running; and dry soon after it stops.
local c = L.new(rand)
local most, running, worst = 0, 0, 0
for f = 1, 20 * 60 do
	c:Step(1 / 20, 14, 1.78, 1)   -- LENS_RATE at a downpour, looking level
	most = math.max(most, #c.list)
	local n = 0
	for _, d in ipairs(c.list) do
		if d.v > 0.03 then n = n + 1 end
		check(d.r == d.r and d.r <= 0.0341 and d.y <= 1.06, "a drop out of bounds")
	end
	running, worst = running + n, math.max(worst, n)
end
running = running / 1200
check(most <= L.MOST, "at most " .. L.MOST .. " drops, not " .. most)
check(running > 0.3 and running < 8, "about " .. running .. " running at once")
local specks = 0
for _, d in ipairs(c.list) do if d.r < 0.008 then specks = specks + 1 end end
check(specks > #c.list * 0.5, "mostly specks")
local shapes = 0
for _, d in ipairs(c.list) do
	local _, _, w, h = L.Shape(d)
	shapes = shapes + 1
	check(w > 0 and h > 0, "a shape with no size")
end
if arg[2] == "stats" then
	print(("drops %d (most %d), specks %d, running %.1f (most %d), shapes %d"):format(#c.list, most, specks, running, worst, shapes))
	local f = io.open(arg[3], "w")
	for _, d in ipairs(c.list) do f:write(table.concat({ L.Shape(d) }, " "), "\n") end
	f:close()
end
for _ = 1, 60 * 12 do c:Step(1 / 60, 0, 1.78, 3) end
check(#c.list == 0, #c.list .. " drops still there 12 seconds after you go in")

print(fails == 0 and "lens drops: ok" or (fails .. " failed"))
os.exit(fails == 0 and 0 or 1)
