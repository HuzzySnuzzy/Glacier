-- tools/test_zombies_online.lua: the Zombies mode's Online -- what an official
-- match changes, what the server browser is told, and what of a player's
-- class they go in with -- outside Roblox. Run by tools/check_place.py;
-- prints FAIL: lines.
--
--   lua5.1 tools/test_zombies_online.lua <repo root>

local root = arg[1] or "."
local Online = dofile(root .. "/src/ServerStorage/Packs/Zombies/Gamemodes/Zombies/Online.luau")

local fails = 0
local function check(cond, what)
	if not cond then
		fails = fails + 1
		print("FAIL: " .. what)
	end
end

local OFFICIAL, CUSTOM = { kind = "official" }, { kind = "custom" }

check(Online.CanRun(nil, true, true) and Online.CanRun(CUSTOM, true, true), "the host runs their game")
check(not Online.CanRun(nil, false, true), "someone else does not")
check(Online.CanRun(nil, false, false), "with no host here, anyone can")
check(not Online.CanRun(OFFICIAL, true, true) and not Online.CanRun(OFFICIAL, false, false), "nobody runs an official match")

check(Online.Share(nil, 0.75) == 0.75 and Online.Share(CUSTOM, 1) == 1, "the share asked for")
check(Online.Share(OFFICIAL, 0.75) == 0.5 and Online.Share(OFFICIAL, 0.25) == 0.25, "half, in an official match")

check(Online.Status("lobby", 0, 5).text == "IN THE LOBBY", "in the lobby")
check(Online.Status("round", 5, 5).late == nil and Online.Status("round", 5, 5).text == "ROUND 5", "round five still takes people")
check(Online.Status("break", 6, 5).late == true, "round six does not")
check(Online.Status("round", 40, 0).late == nil, "0: always open")
check(Online.Status("break", 0, 5).text == "ROUND 1", "before the first round")
check(Online.Status("over", 30, 5).late == nil, "over: open again")

local pistol = { name = "Hunter", secondary = "flintlock", own = { secondary = true } }
local class = { name = "Raider", primary = "ak47", secondary = "USP", melee = "Bayonet", grenade = "smoke", own = { secondary = true, grenade = true } }
local k = Online.Kit("sidearm", pistol, class)
check(k.gun == "flintlock" and k.grenade == nil and k.knife == nil and k.primary == nil, "the starting pistol of their Zombies class, and no more")
k = Online.Kit("all", pistol, class)
check(k.gun == "flintlock" and k.primary == "ak47" and k.grenade == "smoke" and k.knife == nil, "the multiplayer class with it; its blade not picked, so the map's")
check(next(Online.Kit("pistol", pistol, class)) == nil, "nothing of it")
check(next(Online.Kit("sidearm", nil)) == nil and next(Online.Kit("all", nil, { primary = "ak47" })) == nil, "no class to be had")
check(next(Online.Kit("sidearm", { secondary = "M1911", own = {} })) == nil, "a class never touched is the map's")
check(Online.Kit("sidearm", { own = { secondary = true } }).gun == nil, "a part left empty is the map's")
check(Online.OwnClass("sidearm") and Online.OwnClass("all") and not Online.OwnClass("pistol") and not Online.OwnClass(nil), "whether their ability counts")

if fails == 0 then print("ok: zombies online") else os.exit(1) end
