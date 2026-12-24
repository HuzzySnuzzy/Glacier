-- tools/test_classmenu.lua: what Create a Class is made with, as plain Lua:
-- the abilities, a gun's numbers as bars, and moving from box to box.
--
--   lua5.1 tools/test_classmenu.lua .

local M = (arg and arg[1] or ".") .. "/src/ReplicatedStorage/GlacierModules/"
local Abilities = assert(loadfile(M .. "Abilities.luau"))()
local Bars = assert(loadfile(M .. "WeaponBars.luau"))()
local Nav = assert(loadfile(M .. "BoxNav.luau"))()
local n, bad = 0, 0
local function check(ok, what)
	n = n + 1
	if not ok then
		bad = bad + 1
		print("FAIL: " .. what)
	end
end

-- ---- abilities ----
local seen, icons = {}, {}
for _, a in ipairs(Abilities.LIST) do
	check(not seen[a.key] and not icons[a.icon], a.key .. " is there once, with a picture of its own")
	seen[a.key], icons[a.icon] = true, true
	check(type(a.name) == "string" and type(a.desc) == "string" and a.xp >= 0 and next(a.sets) ~= nil, a.key .. " says what it is")
	check(a.modifiers or a.grenades or a.points or a.health or a.scavenger, a.key .. " does something")
	check(not (a.points or a.health) or not a.sets.mp, a.key .. ": points and health are Zombies'")
end
for _, set in ipairs({ "mp", "zombies" }) do
	local list = Abilities.For(set)
	check(#list >= 4 and list[1].xp == 0, set .. ": one from the start")
	for i = 2, #list do check(list[i].xp >= list[i - 1].xp, set .. ": the soonest first") end
end
check(Abilities.Allowed("head_start", "mp", 1e9) == nil and Abilities.Allowed("head_start", "zombies", 1e9) ~= nil, "Zombies' own are not multiplayer's")
check(Abilities.Allowed("long_wind", "mp", 2499) == nil and Abilities.Allowed("long_wind", "mp", 2500) ~= nil, "unlocked at its XP")
check(Abilities.Allowed("long_wind", "mp", nil) ~= nil, "or with unlocks off")
check(Abilities.Allowed("nothing", "mp", 1e9) == nil and Abilities.Allowed(nil, "mp") == nil, "nor one there is not")
check(Abilities.Allowed("scavenger", "zombies", 1e9) == nil and Abilities.Allowed("scavenger", "mp", 5000) ~= nil, "nothing to scavenge in Zombies: no gun is dropped there")
for i = 1, Abilities.DRAWN do check(icons[i], "cell " .. i .. " of the uploaded picture is somebody's") end
check(Abilities.Total({ ak47 = 1500, USP = "250", x = "y" }) == 1750 and Abilities.Total(nil) == 0, "all the guns together")

-- ---- bars ----
local function gun(t)
	t.accuracy = t.accuracy or { base = 0.0025, moving = 0.055, perShot = 0.0015 }
	t.recoil = t.recoil or { scale = 1 }
	return t
end
local ak = gun({ damage = 36, fireRate = 600, range = 500, falloffStart = 200, falloffEnd = 550, reloadTime = 2.4, equipTime = 1, maxPlayerSpeed = 19.55 })
local usp = gun({ damage = 34, fireRate = 352, range = 500, falloffStart = 100, falloffEnd = 400, reloadTime = 2, equipTime = 0.6, maxPlayerSpeed = 21.82 })
local rail = gun({ damage = 550, fireRate = 45, range = 100000, falloffStart = 500, falloffEnd = 1000, reloadTime = 2, equipTime = 1.3, maxPlayerSpeed = 16 })
local function row(list, label)
	for _, x in ipairs(list) do if x.label == label then return x end end
end
for name, s in pairs({ ak = ak, usp = usp, rail = rail, bare = { fireRate = 100 } }) do
	local list = Bars.Of(s)
	check(#list == 6, name .. ": six rows")
	for _, x in ipairs(list) do check(x.value >= 0 and x.value <= 1, name .. ": " .. x.label .. " is on the bar") end
end
check(row(Bars.Of(ak), "FIRE RATE").value > row(Bars.Of(usp), "FIRE RATE").value and row(Bars.Of(ak), "MOBILITY").value < row(Bars.Of(usp), "MOBILITY").value, "a rifle fires faster and carries heavier than a pistol")
check(row(Bars.Of(rail), "DAMAGE").value > 0.95 and row(Bars.Of(ak), "DAMAGE").value > 0.35, "a railgun does not empty a rifle's bar")
local steady = gun({ damage = 36, fireRate = 600, range = 500, falloffStart = 200, falloffEnd = 550, reloadTime = 2.9, equipTime = 1, maxPlayerSpeed = 19.55, recoil = { scale = 0.85 }, accuracy = { base = 0.0025, moving = 0.0495, perShot = 0.0015 } })
local c = Bars.Compare(ak, steady)
check(row(c, "ACCURACY").gain >= 1 and row(c, "ACCURACY").lose == 0, "a steadier gun gains accuracy")
check(row(c, "HANDLING").lose >= 1 and row(c, "HANDLING").gain == 0, "and a slower reload loses handling")
check(row(c, "DAMAGE").gain == 0 and row(c, "DAMAGE").lose == 0, "the rest as it was")
for _, x in ipairs(Bars.Compare(ak, ak)) do check(x.gain == 0 and x.lose == 0 and x.have >= 1, "the same gun is the same") end
for _, x in ipairs(Bars.Compare(ak, rail)) do check(x.have + x.gain + x.lose <= Bars.SQUARES and x.have >= 0, "never off the end") end
local blade = Bars.Of({ slot = "melee", damage = 55, fireRate = 90, maxPlayerSpeed = 22.7 })
check(#blade == 3 and blade[2].label == "SPEED", "a blade: damage, speed, mobility")
check(#Bars.Of(nil) == 0 and #Bars.Of({ throwable = {} }) == 0, "a grenade has none")

-- ---- box to box ----
-- 1-5: a column of classes (3 is up). 6, 7: two guns, 8-11 and 12-15 the
-- small boxes under each. 16-18: a row along the bottom.
local b = {}
for i = 1, 5 do b[i] = { x = 0, y = (i - 1) * 50, w = 240, h = 46, group = "classes", current = i == 3 } end
b[6], b[7] = { x = 270, y = 0, w = 430, h = 200 }, { x = 710, y = 0, w = 430, h = 200 }
for i = 0, 7 do b[8 + i] = { x = (i < 4 and 270 or 710) + (i % 4) * 108, y = 206, w = 102, h = 74 } end
for i = 0, 2 do b[16 + i] = { x = 270 + i * 290, y = 300, w = 280, h = 140 } end
check(Nav.Next(b, 3, "right") == 6 and Nav.Next(b, 6, "right") == 7 and Nav.Next(b, 7, "right") == nil, "across the top")
check(Nav.Next(b, 6, "left") == 3 and Nav.Next(b, 16, "left") == 3, "back to the class that is up, from anywhere")
check(Nav.Next(b, 3, "down") == 4 and Nav.Next(b, 3, "up") == 2 and Nav.Next(b, 1, "up") == nil, "up and down the classes")
local under = Nav.Next(b, 6, "down")
check(under >= 8 and under <= 11, "down into the gun's own boxes")
check(Nav.Next(b, 8, "right") == 9 and Nav.Next(b, 11, "right") == 12 and Nav.Next(b, 12, "left") == 11, "along them, and on to the other gun's")
check(Nav.Next(b, 9, "up") == 6 and Nav.Next(b, 14, "up") == 7, "up to the gun they are on")
check(Nav.Next(b, 9, "down") == 16 and Nav.Next(b, 14, "down") == 18, "down to the bottom row")
check(Nav.Next(b, 17, "up") >= 8 and Nav.Next(b, 17, "down") == nil, "and up again")
b[17].skip = true
check(Nav.Next(b, 16, "right") == 18, "past one that is not to be landed on")
check(Nav.Next(b, 99, "up") == nil, "from nowhere, nowhere")
-- Every box can be got to from the first.
local got, line = { [1] = true }, { 1 }
while #line > 0 do
	local at = table.remove(line)
	for _, dir in ipairs({ "up", "down", "left", "right" }) do
		local to = Nav.Next(b, at, dir)
		if to and not got[to] then
			got[to] = true
			line[#line + 1] = to
		end
	end
end
for i in ipairs(b) do check(got[i] or b[i].skip, "box " .. i .. " can be got to") end

print(("class menu: %d checks, %d failed"):format(n, bad))
os.exit(bad == 0 and 0 or 1)
