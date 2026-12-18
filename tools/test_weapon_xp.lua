-- tools/test_weapon_xp.lua: the weapon level rules (ReplicatedStorage.GlacierModules.WeaponXP)
-- outside Roblox, on the game's own settings (WeaponLevels) and on made-up
-- ones. Run by tools/check_place.py; prints FAIL: lines.
--
--   lua5.1 tools/test_weapon_xp.lua <repo root>

local root = arg[1] or "."
local WeaponXP = dofile(root .. "/src/ReplicatedStorage/GlacierModules/WeaponXP.luau")
local game_settings = dofile(root .. "/src/ReplicatedStorage/GlacierModules/WeaponLevels.luau")

local fails = 0
local function check(cond, what)
	if not cond then
		fails = fails + 1
		print("FAIL: " .. what)
	end
end

-- The game's own settings load, and every unlock in them is a list of names.
check(type(game_settings) == "table", "WeaponLevels returns a table")
check(type(game_settings.unlocks) == "table", "WeaponLevels has unlocks")
for gun, list in pairs(game_settings.unlocks or {}) do
	for level, names in pairs(list) do
		check(type(tonumber(level)) == "number", ("unlocks[%s] has a level that is not a number"):format(tostring(gun)))
		check(type(names) == "table", ("unlocks[%s][%s] is not a list"):format(tostring(gun), tostring(level)))
		for _, n in ipairs(type(names) == "table" and names or {}) do
			check(type(n) == "string" and n ~= "", ("unlocks[%s][%s] has a name that is not text"):format(tostring(gun), tostring(level)))
		end
	end
end
-- Each built-in attachment and camo it names is there.
local function exists(path)
	local f = io.open(path, "r")
	if f then f:close() return true end
	return false
end
for _, names in pairs((game_settings.unlocks or {})["*"] or {}) do
	for _, n in ipairs(names) do
		if string.sub(n, 1, 5) == "camo:" then
			check(exists(root .. "/src/ReplicatedStorage/GlacierContent/Camos/" .. string.sub(n, 6) .. ".luau"), "no built-in camo " .. n)
		else
			check(exists(root .. "/src/ReplicatedStorage/GlacierContent/Attachments/" .. n .. "/init.luau"), "no built-in attachment " .. n)
		end
	end
end

-- The curve.
WeaponXP.Use({ maxLevel = 5, first = 100, step = 50, kill = 10, headshot = 5 })
check(WeaponXP.Need(1) == 100, "level 1 needs first")
check(WeaponXP.Need(2) == 150, "level 2 needs first + step")
check(WeaponXP.Need(5) == math.huge, "the top level needs nothing more")
check(WeaponXP.TotalFor(1) == 0, "level 1 is from nothing")
check(WeaponXP.TotalFor(3) == 250, "level 3 is 100 + 150")
check(WeaponXP.TotalFor(5) == 100 + 150 + 200 + 250, "level 5 is the sum")
local l, into, need = WeaponXP.Level(0)
check(l == 1 and into == 0 and need == 100, "no XP is level 1")
l, into, need = WeaponXP.Level(99)
check(l == 1 and into == 99, "99 is still level 1")
l, into, need = WeaponXP.Level(100)
check(l == 2 and into == 0 and need == 150, "100 is level 2")
l, into, need = WeaponXP.Level(260)
check(l == 3 and into == 10 and need == 200, "260 is 10 into level 3")
l, into, need = WeaponXP.Level(1e9)
check(l == 5 and need == math.huge, "a lot is the top level")
for lv = 1, 5 do
	local got = WeaponXP.Level(WeaponXP.TotalFor(lv))
	check(got == lv, "TotalFor(" .. lv .. ") is level " .. lv)
end
check(WeaponXP.KillXP(false) == 10 and WeaponXP.KillXP(true) == 15, "kill and headshot XP")

-- Unlocks: every gun, a gun's own over it, unlisted open or locked.
WeaponXP.Use({
	maxLevel = 10,
	unlisted = "open",
	unlocks = {
		["*"] = { [2] = { "RedDot", "camo:Gold" }, [4] = { "Scope4x" } },
		AK47 = { [6] = { "RedDot" }, [3] = { "Drum" } },
	},
})
check(WeaponXP.UnlockLevel("M4A1", "attachment", "RedDot") == 2, "every gun: red dot at 2")
check(WeaponXP.UnlockLevel("AK47", "attachment", "RedDot") == 6, "a gun's own goes over every gun's")
check(WeaponXP.UnlockLevel("ak47", "attachment", "RedDot") == 6, "a gun's own, in any case")
check(WeaponXP.UnlockLevel("AK47", "attachment", "Scope4x") == 4, "a gun keeps the every-gun ones it does not name")
check(WeaponXP.UnlockLevel("AK47", "camo", "Gold") == 2, "camos by camo:")
check(WeaponXP.UnlockLevel("AK47", "attachment", "Gold") == 1, "an attachment is not a camo of its name")
check(WeaponXP.UnlockLevel("AK47", "attachment", "Laser") == 1, "unlisted is open")
local ok, needLv = WeaponXP.IsUnlocked("AK47", "attachment", "RedDot", 5)
check(not ok and needLv == 6, "level 5 has not got it")
ok = WeaponXP.IsUnlocked("AK47", "attachment", "RedDot", 6)
check(ok, "level 6 has")
local at2 = WeaponXP.UnlocksAt("AK47", 2)
local names2 = {}
for _, u in ipairs(at2) do names2[u.kind .. ":" .. u.name] = true end
check(names2["camo:Gold"] and not names2["attachment:RedDot"], "the AK's level 2: Gold, not the red dot it gets at 6")
local at6 = WeaponXP.UnlocksAt("AK47", 6)
check(#at6 == 1 and at6[1].name == "RedDot", "the AK's level 6: its red dot")
local nextLv, nextGot = WeaponXP.NextUnlock("AK47", 2)
check(nextLv == 3 and nextGot[1].name == "Drum", "after 2 comes the drum at 3")
check(WeaponXP.NextUnlock("AK47", 6) == nil, "nothing after 6")

WeaponXP.Use({ unlisted = "locked", unlocks = { ["*"] = { [3] = { "Laser" } } } })
check(WeaponXP.UnlockLevel("USP", "attachment", "RedDot") == nil, "unlisted locked is never")
check(WeaponXP.UnlockLevel("USP", "attachment", "Laser") == 3, "a listed one still unlocks")

-- Bad settings fall back.
WeaponXP.Use({ maxLevel = "lots", first = -5, unlocks = "none" })
check(WeaponXP.Settings().maxLevel == 20 and WeaponXP.Settings().first == 1, "bad numbers fall back or are kept sane")
check(WeaponXP.UnlockLevel("AK47", "attachment", "RedDot") == 1, "no unlock lists: open")

print(("weapon xp: %d failures"):format(fails))
