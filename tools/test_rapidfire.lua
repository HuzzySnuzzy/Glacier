-- tools/test_rapidfire.lua: the mod menu's fast triggers and the stuck gun
-- they leave (ReplicatedStorage.GlacierModules.RapidFire), outside Roblox.
-- Run by tools/check_place.py; prints FAIL: lines.
--
--   lua5.1 tools/test_rapidfire.lua <repo root>

local root = arg[1] or "."
local RF = dofile(root .. "/src/ReplicatedStorage/GlacierModules/RapidFire.luau")
local fails = 0
local function check(cond, what) if not cond then fails = fails + 1 print("FAIL: " .. what) end end

local function player(on)
	local a = {}
	for _, k in ipairs(on or {}) do a[k] = true end
	return { a = a, GetAttribute = function(_, k) return a[k] end, SetAttribute = function(_, k, v) a[k] = v end }
end
local trench = { fireRate = 70, reloadStyle = "shell", pellets = 8 }
local ak = { fireRate = 600, isAuto = true }
local rpg = { fireRate = 60, projectile = {} }

check(RF.Pump(trench) and not RF.Pump(ak) and not RF.Pump(rpg), "what a pump gun is")
check(not RF.Pump({ pellets = 8, pumpAction = false }) and RF.Pump({ pumpAction = true }), "pumpAction says otherwise")

-- Rates: a slow gun is no longer slow; none is slowed.
check(RF.Rate(player(), trench, "t", 70) == 70, "no option: its own rate")
check(RF.Rate(player({ "RapidFire" }), trench, "t", 70) == 900, "rapid fire on a pump gun")
check(RF.Rate(player({ "RapidFire" }), ak, "a", 600) == 2400, "rapid fire on an automatic: four times")
check(RF.Rate(player({ "SuperFire" }), trench, "t", 70) == 2400, "super rapid fire")
check(RF.Rate(player({ "FullAuto" }), trench, "t", 70) == 70, "full auto keeps the rate")
check(RF.Rate(player({ "RapidFire" }), rpg, "r", 60) == 480 and RF.Rate(player({ "RapidFire" }), rpg, "r", 600) == 600, "launchers")

-- What sticks, and what does not.
local function sticks(on, s, mode)
	local p, st = player(on), RF.New()
	p.a.BulletMode = mode
	RF.Fired(p, st, "gun", s)
	return RF.Stuck(p, "gun")
end
for _, flag in ipairs(RF.FLAGS) do
	check(sticks({ flag, "InfiniteAmmo" }, trench), flag .. " and Infinite Ammo stick it")
	check(not sticks({ flag }, trench), flag .. " alone does not")
	check(not sticks({ flag, "InfiniteAmmo" }, ak), flag .. ": not an automatic")
end
check(not sticks({ "InfiniteAmmo" }, trench) and not sticks({ "RapidFire", "InfiniteReserve" }, trench), "ammo alone does not")
check(sticks({ "RapidFire", "AutoReload" }, trench, "rocket") and not sticks({ "RapidFire" }, trench, "rocket"), "bullets with auto reload")

-- The way out.
local p, st = player({ "RapidFire", "InfiniteAmmo" }), RF.New()
local both = { gut = true, pistol = true }
RF.Fired(p, st, "gut", trench)
RF.Fired(p, st, "gut", trench)
check(not RF.Stuck(p, "gu") and not RF.Stuck(p, "pistol"), "only that gun")
p.a.RapidFire, p.a.InfiniteAmmo = nil, nil
RF.Step(p, st, both)
RF.Fired(p, st, "gut", trench)
RF.Step(p, st, both)
check(RF.Stuck(p, "gut"), "options off: still stuck")
check(RF.Rate(p, trench, "gut", 70) == 900, "and still fast")
p.a.RapidFire = true; RF.Step(p, st, nil)
p.a.RapidFire = nil; RF.Step(p, st, nil)
check(RF.Stuck(p, "gut"), "on and off without a shot: still stuck")
p.a.RapidFire = true; RF.Step(p, st, nil)
RF.Fired(p, st, "gut", trench)
check(RF.Stuck(p, "gut"), "on again: still firing")
p.a.RapidFire = nil; RF.Step(p, st, nil)
check(not RF.Stuck(p, "gut") and p.a.StuckGuns == nil, "on, a shot, off: free")
p.a.RapidFire, p.a.InfiniteAmmo = true, true
RF.Fired(p, st, "gut", trench)
RF.Step(p, st, { pistol = true })
check(not RF.Stuck(p, "gut"), "the gun gone: free")
RF.Fired(p, st, "gut", trench)
RF.Step(p, st, {})
check(not RF.Stuck(p, "gut"), "down or dead: free")

print(("rapid fire: %d failures"):format(fails))
