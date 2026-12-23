-- The Multiplayer pack's bots, their sums: how many, how good, what they
-- carry and where they go.
--   lua5.1 tools/test_mpbots.lua [repo root]

local ROOT = arg and arg[1] or "."
local R = dofile(ROOT .. "/src/ServerStorage/Packs/Multiplayer/Gamemodes/TeamDeathmatch/Core/BotRules.luau")

local failed, count = 0, 0
local function check(ok, what)
	count = count + 1
	if not ok then
		failed = failed + 1
		print("FAIL: " .. what)
	end
end

-- HOW MANY
local function teams(ct, t, fill, most)
	local w = R.Want({ teams = true, humans = { CT = ct, T = t }, fill = fill, most = most })
	return w.CT .. "+" .. w.T
end
check(teams(0, 0) == "0+0", "nobody playing: no bots")
check(teams(1, 0) == "3+4", "one player: four a side, was " .. teams(1, 0))
check(teams(1, 1) == "3+3" and teams(2, 1) == "2+3" and teams(2, 2) == "2+2", "a player takes a bot's place")
check(teams(3, 2) == "0+0" and teams(5, 0) == "0+0" and teams(6, 6) == "0+0", "more than four players: none")
check(teams(4, 0) == "0+4", "four on one side: four against them")
check(teams(1, 0, 0) == "0+0" and teams(1, 0, -1) == "3+4", "0 is none, -1 the mode's own")
check(teams(1, 0, 4) == "1+2" and teams(3, 0, 4) == "0+3", "sides come out even: " .. teams(3, 0, 4))
check(teams(1, 1, 40) == "5+5", "never more than the mode holds")
check(teams(3, 3, 12, 8) == "3+3", "mp_bots_most says when")
local function alone(n, fill, most) return R.Want({ teams = false, humans = { FFA = n }, fill = fill, most = most }).FFA end
check(alone(0) == 0 and alone(1) == 5 and alone(4) == 2 and alone(5) == 0, "free for all: six in all")
check(alone(1, 8) == 7 and alone(3, 4) == 1 and alone(4, 4) == 0 and alone(1, 0) == 0, "or as many as asked")
for ct = 0, 6 do
	for t = 0, 6 do
		for _, fill in ipairs({ -1, 0, 4, 6, 8, 10, 12 }) do
			local w = R.Want({ teams = true, humans = { CT = ct, T = t }, fill = fill })
			if w.CT + w.T > 0 then
				check(ct + t <= 4 and w.CT + ct == w.T + t and w.CT + ct <= 6, ("even with %d and %d, made up to %d"):format(ct, t, fill))
			end
		end
	end
end

-- HOW GOOD: easy, whatever the dice.
local seed = 7
local function random()
	seed = (seed * 16807) % 2147483647
	return (seed - 1) / 2147483646
end
for _ = 1, 300 do
	local s = R.Skill(random)
	check(s.reaction >= 0.5 and s.reaction <= 1.2, "slow to react: " .. s.reaction)
	check(s.spread >= 3.4 and s.spread <= 5.5 and s.headshotChance <= 0.08 and s.damageScale < 1, "a poor shot")
	check(s.burst[1] < s.burst[2] and s.burstPause[1] < s.burstPause[2] and s.strafe.every[1] < s.strafe.every[2] and s.pistolPace[1] < s.pistolPace[2], "ranges the right way round")
	for key, v in pairs(R.Temper(random)) do check(v >= 0 and v <= 1, key .. " is a share") end
end

-- WHAT THEY CARRY
local GUNS = {
	ak47 = { ammoType = "ar", fireRate = 600, damage = 36, magSize = 30 },
	negev = { ammoType = "lmg", fireRate = 800, damage = 35, magSize = 150 },
	Railgun = { ammoType = "tungstenrod", fireRate = 45, damage = 550, magSize = 1, fireMode = "charge" },
	["RPG-7"] = { ammoType = "pg7", fireRate = 60, damage = 30, magSize = 1, projectile = {} },
	flintlock = { ammoType = "pistol", fireRate = 60, damage = 200, magSize = 1 },
	glock = { ammoType = "pistol", fireRate = 400, damage = 30, magSize = 20 },
	Non = { fireRate = 100, damage = 5 },
}
local function statsOf(c) return GUNS[c] end
local seen, second = {}, {}
for _ = 1, 600 do
	local c = R.Class({ primary = { "ak47", "negev", "Railgun", "RPG-7", "Non" }, secondary = { "flintlock", "glock" }, melee = { "Knife" }, grenade = { "nade" } }, statsOf, random)
	seen[c.primary] = (seen[c.primary] or 0) + 1
	second[c.secondary] = (second[c.secondary] or 0) + 1
	check(c.melee == "Knife" and c.grenade == "nade", "a blade and a grenade")
end
check(not seen.Railgun and not seen["RPG-7"] and not seen.Non, "nothing a bot cannot use")
check((seen.ak47 or 0) > (seen.negev or 0) and (seen.negev or 0) > 20, "rifles mostly, something heavy now and then")
check(second.glock > (second.flintlock or 0) * 3, "seldom one shot at a time")
local none = R.Class({}, statsOf, random)
check(none.primary == nil and none.secondary == nil and none.melee == nil and none.grenade == nil, "a server with nothing: nothing")
check(R.Class({ primary = { "Railgun" } }, statsOf, random).primary == nil, "and only that: nothing")
check(R.SortOf(GUNS.ak47) == "ar" and R.SortOf(GUNS.Railgun) == "other" and R.SortOf(nil) == "other", "sorts")
local camoed, scoped = 0, 0
for _ = 1, 400 do
	local on, camo = R.Kit({ optic = { "RedDot", "Holo" }, grip = {}, charm = { "Fish" } }, { "Tiger", "Gold" }, random)
	check(on.grip == nil and (on.optic == nil or on.optic == "RedDot" or on.optic == "Holo"), "only what fits")
	if camo then camoed = camoed + 1 end
	if on.optic then scoped = scoped + 1 end
end
check(camoed > 150 and camoed < 300 and scoped > 180 and scoped < 300, "some with, some without")
check(select(2, R.Kit({}, {}, random)) == nil, "no camos: none")

-- WHERE TO
local points = { { x = 0, y = 0, z = 0 }, { x = 80, y = 0, z = 0 }, { x = 0, y = 0, z = 80 }, { x = 300, y = 0, z = 0 }, { x = 0, y = 0, z = -80, theirs = true } }
local went = { 0, 0, 0, 0, 0 }
for _ = 1, 1000 do
	local i = R.Hunt(points, { x = 0, y = 0, z = 0 }, {}, {}, 0, random)
	went[i] = went[i] + 1
end
check(went[2] > 250 and went[3] > 250, "somewhere a fair way off")
check(went[1] < 80 and went[4] < 150 and went[5] < 200, "seldom where it stands, right across the map, or their spawn")
local again = 0
for _ = 1, 1000 do
	if R.Hunt(points, { x = 0, y = 0, z = 0 }, { [2] = 95 }, { [3] = 3 }, 100, random) <= 3 then again = again + 1 end
end
check(again > 200, "with everywhere just been to, it still goes somewhere")
check(R.Hunt({}, points[1], {}, {}, 0, random) == nil, "nowhere at all")

local flags = { { x = -60, y = 0, z = 0, owner = "CT", p = 0 }, { x = 0, y = 0, z = 0, p = 0 }, { x = 60, y = 0, z = 0, owner = "T", p = 0 } }
local near = 0
for _ = 1, 500 do if R.Flag(flags, "CT", { x = -60, y = 0, z = 0 }, {}, random) == 2 then near = near + 1 end end
check(near > 400, "the nearest that is not theirs: " .. near)
near = 0
for _ = 1, 500 do if R.Flag(flags, "CT", { x = -60, y = 0, z = 0 }, { [2] = 2 }, random) == 3 then near = near + 1 end end
check(near > 300, "or the next, with two on it already: " .. near)
flags[1].p, near = 0.4, 0
for _ = 1, 500 do if R.Flag(flags, "CT", { x = -60, y = 0, z = 0 }, {}, random) == 1 then near = near + 1 end end
check(near > 350, "back to one being taken: " .. near)

check(R.TimeToDefuse(20, 7, 40) and not R.TimeToDefuse(8, 7, 40) and not R.TimeToDefuse(7, 7, 0), "time to defuse, or not")
local posts = R.Posts({ "a", "b", "c", "d" }, 2, random)
local n = { 0, 0 }
for _, s in pairs(posts) do n[s] = n[s] + 1 end
check(n[1] == 2 and n[2] == 2, "defenders on both sites")
check(next(R.Posts({ "a" }, 0, random)) == nil, "no sites, no posts")

-- A BOT OR A PLAYER is asked of the match (m:isBot), never `plr.bot`: on a real
-- Player that throws, and once stopped every player from spawning.
local PACK = (arg[1] or ".") .. "/src/ServerStorage/Packs/Multiplayer/Gamemodes/"
for _, name in ipairs({ "TeamDeathmatch/Core/init", "TeamDeathmatch/Core/BotBrain", "Hardpoint", "Domination", "SearchAndDestroy", "FreeForAll" }) do
	local f = io.open(PACK .. name .. ".luau", "r")
	check(f ~= nil, "no " .. name .. ".luau")
	local n = 0
	for line in f and f:lines() or function() end do
		n = n + 1
		local code = line:gsub("%-%-.*$", "")
		for who in code:gmatch("([%w_]+)%.bot%f[^%w_]") do
			check(who == "data" or code:find("local function isBot", 1, true) ~= nil, ("%s:%d asks %s.bot"):format(name, n, who))
		end
	end
	if f then f:close() end
end

if failed > 0 then
	print(("%d of %d checks failed"):format(failed, count))
	os.exit(1)
end
print(("bots: all %d checks passed"):format(count))
