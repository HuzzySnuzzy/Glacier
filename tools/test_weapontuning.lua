-- tools/test_weapontuning.lua: ReplicatedStorage.GlacierModules.WeaponTuning -- the weapon
-- lab's live edits -- outside Roblox: fields added and taken away again,
-- refused values leaving nothing behind, and mods worked out from what the
-- weapon shipped with. Run by tools/check_place.py; prints FAIL: lines.
--
--   lua5.1 tools/test_weapontuning.lua <repo root>

local root = arg[1] or "."

-- Luau's compound assignment, for Lua 5.1.
local function luau(src)
	src = src:gsub("([%a_][%w_%.]*)%s*([%+%-%*/])=%s*([^\n]*)", function(lhs, op, rest)
		local body, tail = rest:match("^(.-)(%s+end%s*)$")
		if not body then body, tail = rest, "" end
		return lhs .. " = " .. lhs .. " " .. op .. " (" .. body .. ")" .. tail
	end)
	return src
end

local weapons
local function freshWeapons()
	weapons = {
		ak47 = { name = "ak47", damage = 36, fireRate = 600, magSize = 30, ricochet = false,
			accuracy = { base = 0.0025, moving = 0.05, air = 0.2 }, recoil = { scale = 1 } },
		knife = { name = "knife", damage = 40, range = 6 },
	}
end
freshWeapons()
local Registry = {
	Stats = function(c) return weapons[c] end,
	Resolve = function(c) return weapons[c] and c, weapons[c] end,
	Class = function(c) return weapons[c] and c or nil end,
}
Color3 = { fromRGB = function() return {} end }
Random = { new = function()
	return { NextNumber = function() return 0.5 end, NextInteger = function(_, a) return a end }
end }
typeof = type
-- (The engine's modules sit in ReplicatedStorage.GlacierModules.)
local rsStub
rsStub = { WaitForChild = function(_, name) if name == "GlacierModules" then return rsStub end return "WeaponRegistry" end }
game = { GetService = function() return rsStub end }
require = function() return Registry end

local f = assert(io.open(root .. "/src/ReplicatedStorage/GlacierModules/WeaponTuning.luau"))
local WT = assert(loadstring(luau(f:read("*a")), "WeaponTuning"))()
f:close()

local fails = 0
local function check(name, cond)
	if not cond then fails = fails + 1; print("FAIL: " .. name) end
end
-- add a nested field, then take it away
local ok, v = WT.Set("ak47", "projectile.explode.grade", "large")
check("create nested", ok and weapons.ak47.projectile and weapons.ak47.projectile.explode.grade == "large")
ok = WT.Set("ak47", "projectile.speed", "140")
check("create number from text", ok and weapons.ak47.projectile.speed == 140)
WT.Reset("ak47", "projectile.speed")
check("table kept while a field remains", weapons.ak47.projectile ~= nil and weapons.ak47.projectile.speed == nil)
WT.Reset("ak47", "projectile.explode.grade")
check("tables removed", weapons.ak47.projectile == nil)

-- bad value leaves nothing behind
ok = WT.Set("ak47", "projectile.speed", "fast")
check("refused", not ok and weapons.ak47.projectile == nil)
ok = WT.Set("ak47", "projectile.explode.grade", "huge")
check("choice refused", not ok and weapons.ak47.projectile == nil)

-- false replaced, then restored
ok = WT.Set("ak47", "ricochet.chance", 1)
check("false replaced", ok and type(weapons.ak47.ricochet) == "table")
WT.Reset("ak47", "ricochet.chance")
check("false restored", weapons.ak47.ricochet == false)

-- parentOnly
ok = WT.Set("knife", "accuracy.base", 0)
check("parentOnly refused", not ok and weapons.knife.accuracy == nil)
ok = WT.Set("ak47", "accuracy.base", 0)
check("parentOnly allowed", ok and weapons.ak47.accuracy.base == 0)
WT.Reset("ak47", "accuracy.base")
check("restored base", weapons.ak47.accuracy.base == 0.0025)

-- mods
local rocket = WT.FindMod("rocket")
check("find mod", rocket and rocket.id == "rocket")
check("off at first", not WT.ModOn("ak47", rocket))
for path, value in pairs(WT.ModEdits("ak47", rocket)) do assert(WT.Set("ak47", path, value, true)) end
check("on after", WT.ModOn("ak47", rocket))
check("rate set", weapons.ak47.fireRate == 60)
local minigun = WT.FindMod("Minigun")
local e = WT.ModEdits("ak47", minigun)
check("minigun from shipped rate", e.fireRate == 1800)
for _, path in ipairs(WT.ChangedPaths("ak47")) do WT.Reset("ak47", path) end
check("all back", weapons.ak47.projectile == nil and weapons.ak47.fireRate == 600 and next(WT.ChangedPaths("ak47")) == nil)
local laser = WT.FindMod("laser")
local le = WT.ModEdits("knife", laser)
check("laser skips knife accuracy", le["accuracy.base"] == nil and le.ballistic == false)

-- Stuck Trigger: on, faster and bottomless; off, as it was.
weapons.trench = { name = "trench", damage = 15, pellets = 8, fireRate = 70, magSize = 7 }
local jam = WT.FindMod("stuck")
check("stuck trigger is a mod", jam and jam.name == "Stuck Trigger")
for path, value in pairs(WT.ModEdits("trench", jam)) do assert(WT.Set("trench", path, value, true)) end
check("stuck trigger on", weapons.trench.stuckTrigger == true and weapons.trench.bottomless == true
	and weapons.trench.fireRate == 280 and weapons.trench.damage == 15)
WT.ResetAll("trench")
check("stuck trigger off", weapons.trench.stuckTrigger == nil and weapons.trench.fireRate == 70)

-- export says added
WT.Set("ak47", "pellets", 9)
local text = WT.Export("ak47")
check("export added", text and text:find("added") ~= nil)
WT.ResetAll("ak47")
check("pellets removed", weapons.ak47.pellets == nil)

local st = WT.Stats("ak47")
check("stats", st and math.abs(st.dps - 360) < 1e-6 and st.shotsToKill == 3)
print(("weapon tuning: %d failures"):format(fails))
