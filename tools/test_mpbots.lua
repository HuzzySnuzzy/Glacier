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
check(teams(1, 0) == "5+6", "one player: six a side, was " .. teams(1, 0))
check(teams(1, 1) == "5+5" and teams(2, 1) == "4+5" and teams(2, 2) == "4+4", "a player takes a bot's place")
check(teams(3, 2) == "0+0" and teams(6, 6) == "0+0", "more than four players: none")
check(teams(4, 0) == "2+6", "four on one side: two with them, six against")
check(teams(4, 0, 8) == "0+4", "made up to eight: four against them")
check(teams(1, 0, 0) == "0+0" and teams(1, 0, -1) == "5+6", "0 is none, -1 the mode's own")
check(teams(1, 0, 4) == "1+2" and teams(3, 0, 4) == "0+3", "sides come out even: " .. teams(3, 0, 4))
check(teams(1, 1, 40) == "5+5", "never more than the mode holds")
check(teams(3, 3, 12, 8) == "3+3", "mp_bots_most says when")
-- (A party on one side leaves the other short: only that is made up.)
check(teams(5, 0) == "0+5" and teams(2, 5) == "3+0" and teams(3, 4) == "0+0" and teams(6, 1, 0) == "0+0", "more than four, and one side short: as many as the other has")
local function alone(n, fill, most) return R.Want({ teams = false, humans = { FFA = n }, fill = fill, most = most }).FFA end
check(alone(0) == 0 and alone(1) == 7 and alone(4) == 4 and alone(5) == 0, "free for all: eight in all")
check(alone(1, 6) == 5 and alone(3, 4) == 1 and alone(4, 4) == 0 and alone(1, 0) == 0, "or as many as asked")
for ct = 0, 6 do
	for t = 0, 6 do
		for _, fill in ipairs({ -1, 0, 4, 6, 8, 10, 12 }) do
			local w = R.Want({ teams = true, humans = { CT = ct, T = t }, fill = fill })
			if w.CT + w.T > 0 then
				check((ct + t <= 4 or math.abs(ct - t) > 1) and w.CT + ct == w.T + t and w.CT + ct <= 6, ("even with %d and %d, made up to %d"):format(ct, t, fill))
			end
		end
	end
end

-- HOW GOOD
local seed = 7
local function random()
	seed = (seed * 16807) % 2147483647
	return (seed - 1) / 2147483646
end
-- Each level a step up from the one before, whatever the dice: the best of one
-- no better than the worst of the next.
local LESS = { "reaction", "noticeTime", "spread", "trackLag", "switchSpread" }
local MORE = { "swingRate", "headshotChance", "damageScale", "hearing", "gunHearing", "knifeDamage" }
local lo, hi, worn = {}, {}, {}
for _, level in ipairs(R.LEVELS) do
	lo[level], hi[level] = {}, {}
	for _ = 1, 300 do
		local s = R.Skill(level, random)
		check(s.burst[1] < s.burst[2] and s.burstPause[1] < s.burstPause[2] and s.strafe.every[1] < s.strafe.every[2] and s.pistolPace[1] < s.pistolPace[2]
			and s.turn[1] < s.turn[2] and s.burst[1] >= 1 and s.nades <= 1, level .. ": ranges the right way round")
		for key, v in pairs(R.Temper(level, random)) do check(v >= 0 and v <= 1, level .. "'s " .. key .. " is a share: " .. v) end
		for _, list in ipairs({ LESS, MORE }) do
			for _, key in ipairs(list) do
				lo[level][key], hi[level][key] = math.min(lo[level][key] or 1e9, s[key]), math.max(hi[level][key] or 0, s[key])
			end
		end
		local rank, prestige = R.Career(level, random)
		check(rank >= 1 and rank <= 11 and rank % 1 == 0 and prestige >= 0 and prestige <= 10 and prestige % 1 == 0, "a rank there is")
		local least, most = unpack(({ easy = { 0, 1 }, normal = { 2, 5 }, hard = { 5, 9 }, pro = { 10, 10 } })[level])
		check(prestige >= least and prestige <= most, level .. "'s prestige: " .. prestige)
		worn[level] = worn[level] or {}
		worn[level][prestige] = true
		if level == "easy" then check(rank <= 6, "an easy one is new here") end
		if level == "pro" then check(rank == 11, "a pro has the Red Star") end
	end
end
check(worn.easy[0] and worn.easy[1] and worn.normal[2] and worn.normal[5] and worn.hard[5] and worn.hard[9], "every prestige of a level is seen")
check(hi.easy.spread <= 5.5 and lo.easy.reaction > 0.5 and hi.easy.headshotChance <= 0.08 and hi.easy.damageScale < 1, "easy is easy")
check(lo.pro.reaction > 0.15 and lo.pro.spread > 0.9 and hi.pro.headshotChance <= 0.2 and hi.pro.damageScale == 1, "a pro is a person, not a machine")
for i = 2, 4 do
	local a, b = R.LEVELS[i - 1], R.LEVELS[i]
	for _, key in ipairs(LESS) do check(hi[b][key] <= lo[a][key] * 1.13 and lo[b][key] < lo[a][key], b .. " over " .. a .. ": " .. key) end
	for _, key in ipairs(MORE) do check(lo[b][key] >= hi[a][key] * 0.7 and hi[b][key] >= hi[a][key], b .. " over " .. a .. ": " .. key) end
end

-- WHO IS WHAT: one pro on a side, the rest as the dice have it.
local function count_(list, level) local n = 0 for _, l in ipairs(list) do if l == level then n = n + 1 end end return n end
local tally = {}
for n = 1, 8 do
	for _ = 1, 120 do
		local new = {}
		for i = 1, n do new[i] = false end
		local got = R.Grade(new, "mixed", random)
		check(#got == n and count_(got, "pro") == 1, "one pro in " .. n)
		for _, l in ipairs(got) do tally[l] = (tally[l] or 0) + 1 end
	end
end
check(math.abs(tally.easy - tally.normal) < tally.easy * 0.2 and math.abs(tally.easy - tally.hard) < tally.easy * 0.2, "easy, normal and hard as often: " .. tally.easy .. " " .. tally.normal .. " " .. tally.hard)
check(#R.Grade({}, "mixed", random) == 0, "nobody: nothing")
for _ = 1, 50 do
	check(table.concat(R.Grade({ "easy", "pro", "hard" }, "mixed", random), " ") == "easy pro hard", "as they are, if it is right")
	local g = R.Grade({ "easy", "pro", "pro", "normal" }, "mixed", random)
	check(g[1] == "easy" and g[2] == "pro" and g[3] ~= "pro" and g[4] == "normal", "two of them: the second is one no more")
	g = R.Grade({ "easy", "normal", false }, "mixed", random)
	check(g[1] == "easy" and g[2] == "normal" and g[3] == "pro", "none: somebody new before anybody playing")
	check(count_(R.Grade({ "easy", "easy" }, "mixed", random), "pro") == 1, "or one who is")
	check(count_(R.Grade({ "easy", "easy" }, "rubbish", random), "pro") == 1, "a word it does not know: mixed")
end
for _, level in ipairs(R.LEVELS) do check(count_(R.Grade({ "easy", false, "pro", "hard" }, level, random), level) == 4, "all " .. level) end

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
