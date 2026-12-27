-- ModuleScript: BotRules (Multiplayer/Gamemodes/TeamDeathmatch/Core)
--
-- THE SUMS BEHIND THE BOTS, and nothing else: how many a match has and on
-- which side, how good each one is, what it carries, where it goes next.
-- Bots does the rest, BotBrain plays them.
--
-- Pure: plain Lua, no services (tools/test_mpbots.lua). `random` is always a
-- function giving a number from 0 up to 1; a place is { x, y, z }.

local BotRules = {}

--=====================================================================
-- HOW MANY
--=====================================================================

-- How many are playing, bots and all, where mp_bots leaves it to the mode;
-- and the most a mode ever holds.
BotRules.FILL = { teams = 12, alone = 8 }
BotRules.MOST = { teams = 12, alone = 8 }

-- How many bots there should be:
--   o.teams    two sides, or everyone for themselves
--   o.humans   { CT = 2, T = 1 }, or { FFA = 3 }: the players in the match
--   o.fill     how many to make it up to (nil or below 0: the mode's own)
--   o.most     more players than this, and there are none (4)
-- -> { CT = n, T = n } or { FFA = n }. Nobody playing: none. On sides, both
-- end up with as many: a player who joins one takes a bot's place on it. (More
-- than `most` and still uneven, as a party on one side leaves them: only as many
-- as the other side is short of.)
function BotRules.Want(o)
	local kind = o.teams and "teams" or "alone"
	local fill = tonumber(o.fill)
	if fill == nil or fill < 0 then fill = BotRules.FILL[kind] end
	fill = math.min(math.floor(fill), BotRules.MOST[kind])
	local most = tonumber(o.most) or 4
	local h = o.humans or {}
	if not o.teams then
		local n = h.FFA or 0
		if n == 0 or n > most then return { FFA = 0 } end
		return { FFA = math.max(fill - n, 0) }
	end
	local ct, t = h.CT or 0, h.T or 0
	if ct + t == 0 or fill <= 0 then return { CT = 0, T = 0 } end
	if ct + t > most then
		if most <= 0 or math.abs(ct - t) < 2 then return { CT = 0, T = 0 } end
		return { CT = math.max(t - ct, 0), T = math.max(ct - t, 0) }
	end
	local each = math.min(math.max(math.floor(fill / 2), ct, t), math.floor(BotRules.MOST.teams / 2))
	return { CT = math.max(each - ct, 0), T = math.max(each - t, 0) }
end

--=====================================================================
-- WHO THEY ARE
--=====================================================================

local function between(random, lo, hi) return lo + (hi - lo) * random() end
BotRules.Between = between

local function pick(list, random)
	return list[math.min(math.floor(random() * #list) + 1, #list)]
end
BotRules.Pick = pick

-- One of `list` by weight: weigh(item, i) gives each its own; 0 is never
-- picked. nil when nothing weighs anything.
local function weighted(list, weigh, random)
	local total, weights = 0, {}
	for i, item in ipairs(list) do
		weights[i] = math.max(weigh(item, i) or 0, 0)
		total = total + weights[i]
	end
	if total <= 0 then return nil end
	local at = random() * total
	for i, item in ipairs(list) do
		at = at - weights[i]
		if weights[i] > 0 and at < 0 then return item, i end
	end
	for i = #list, 1, -1 do
		if weights[i] > 0 then return list[i], i end
	end
end
BotRules.Weighted = weighted

-- HOW GOOD. Four levels, and in a mixed match (mp_bots_level) a side's bots are
-- easy, normal and hard as the dice have it, with ONE PRO among them.
BotRules.LEVELS = { "easy", "normal", "hard", "pro" }

-- Each level from its worst to its best: no two bots are quite alike. The
-- first of these are NPCServer's own fields (docs/NPC.md); a pair in a pair is
-- a range at the worst and one at the best. From coming into view to dead, a
-- rifle on somebody running across, 25 and 55 studs off: easy about 5 and 12
-- seconds, normal 2.6 and 4.7, hard 1.5 and 2.4, pro 0.9 and 1.2.
local HOW = {
	easy = {
		reaction = { 1.05, 0.62 }, noticeTime = { 1.15, 0.8 }, spread = { 5.4, 3.5 }, trackLag = { 0.27, 0.18 },
		swingRate = { 210, 320 }, switchSpread = { 0.9, 0.9 }, headshotChance = { 0.02, 0.07 }, damageScale = { 0.8, 0.8 },
		burst = { { 2, 4 }, { 2, 6 } }, burstPause = { { 0.4, 1.1 }, { 0.4, 0.8 } }, pistolPace = { { 0.38, 0.75 }, { 0.3, 0.6 } },
		strafe = { { 1.4, 3.2 }, { 0.7, 2 } }, hearing = { 18, 18 }, gunHearing = { 90, 90 }, knifeDamage = { 50, 50 },
		turn = { 0.3, 0.8 }, nades = 0.6, rank = { 1, 6 }, prestige = { 0, 1 },
	},
	normal = {
		reaction = { 0.62, 0.45 }, noticeTime = { 0.8, 0.6 }, spread = { 3.5, 2.6 }, trackLag = { 0.18, 0.13 },
		swingRate = { 320, 440 }, switchSpread = { 0.75, 0.75 }, headshotChance = { 0.05, 0.09 }, damageScale = { 0.9, 0.9 },
		burst = { { 3, 5 }, { 3, 7 } }, burstPause = { { 0.35, 0.85 }, { 0.3, 0.65 } }, pistolPace = { { 0.32, 0.6 }, { 0.26, 0.48 } },
		strafe = { { 1, 2.6 }, { 0.6, 1.8 } }, hearing = { 20, 22 }, gunHearing = { 100, 100 }, knifeDamage = { 55, 55 },
		turn = { 0.25, 0.6 }, nades = 0.7, rank = { 1, 11 }, prestige = { 2, 5 },
	},
	hard = {
		reaction = { 0.42, 0.32 }, noticeTime = { 0.55, 0.42 }, spread = { 2.5, 1.8 }, trackLag = { 0.12, 0.09 },
		swingRate = { 450, 600 }, switchSpread = { 0.6, 0.6 }, headshotChance = { 0.08, 0.13 }, damageScale = { 1, 1 },
		burst = { { 3, 7 }, { 4, 9 } }, burstPause = { { 0.28, 0.6 }, { 0.22, 0.45 } }, pistolPace = { { 0.26, 0.46 }, { 0.21, 0.36 } },
		strafe = { { 0.8, 2 }, { 0.5, 1.4 } }, hearing = { 24, 26 }, gunHearing = { 120, 120 }, knifeDamage = { 65, 65 },
		turn = { 0.18, 0.4 }, nades = 0.8, rank = { 1, 11 }, prestige = { 5, 9 },
	},
	pro = {
		reaction = { 0.27, 0.2 }, noticeTime = { 0.36, 0.26 }, spread = { 1.6, 1.1 }, trackLag = { 0.07, 0.05 },
		swingRate = { 700, 900 }, switchSpread = { 0.4, 0.4 }, headshotChance = { 0.14, 0.2 }, damageScale = { 1, 1 },
		burst = { { 5, 10 }, { 6, 13 } }, burstPause = { { 0.18, 0.38 }, { 0.14, 0.28 } }, pistolPace = { { 0.2, 0.32 }, { 0.17, 0.26 } },
		strafe = { { 0.5, 1.3 }, { 0.35, 0.9 } }, hearing = { 28, 32 }, gunHearing = { 140, 140 }, knifeDamage = { 75, 75 },
		turn = { 0.1, 0.25 }, nades = 0.9, rank = { 11, 11 }, prestige = { 10, 10 },
	},
}

-- What each of a side's bots is to be.
--   levels   { "easy", false, "pro", ... }: what each is now (false: new)
--   setting  mp_bots_level: one of LEVELS, and they are all that; anything else
--            is mixed: exactly one pro (one there is stays it, a new one before
--            somebody already playing), the rest as they are, or by the dice
function BotRules.Grade(levels, setting, random)
	local out = {}
	if HOW[setting] then
		for i in ipairs(levels) do out[i] = setting end
		return out
	end
	local pro, new = nil, {}
	for i, level in ipairs(levels) do
		if level == "pro" then pro = pro or i elseif not HOW[level] then table.insert(new, i) end
	end
	if not pro and #levels > 0 then
		pro = #new > 0 and new[math.min(math.floor(random() * #new) + 1, #new)] or math.min(math.floor(random() * #levels) + 1, #levels)
	end
	for i, level in ipairs(levels) do
		if i == pro then
			out[i] = "pro"
		elseif level ~= "pro" and HOW[level] then
			out[i] = level
		else
			out[i] = BotRules.LEVELS[math.min(math.floor(random() * 3) + 1, 3)]
		end
	end
	return out
end

-- How one of that level shoots, sees and hears; `turn` is how long it takes to
-- turn on somebody shooting it in the back, `nades` how likely it is to bring
-- a grenade.
function BotRules.Skill(level, random)
	local how = HOW[level] or HOW.easy
	local q = random()          -- from the worst of them (0) to the best (1)
	local function from(pair) return pair[1] + (pair[2] - pair[1]) * q end
	local function range(pair) return { from({ pair[1][1], pair[2][1] }), from({ pair[1][2], pair[2][2] }) } end
	return {
		reaction = from(how.reaction) * between(random, 0.94, 1.06),
		noticeTime = from(how.noticeTime),
		spread = from(how.spread),
		switchSpread = from(how.switchSpread),
		swingRate = from(how.swingRate),
		trackLag = from(how.trackLag),
		headshotChance = from(how.headshotChance),
		damageScale = from(how.damageScale),
		npcDamageScale = 1,
		burst = range(how.burst),
		burstPause = range(how.burstPause),
		pistolPace = range(how.pistolPace),
		crouchChance = between(random, 0.1, 0.35),
		strafe = { every = range(how.strafe), far = { 3, 8 } },
		hearing = from(how.hearing), gunHearing = from(how.gunHearing),
		knifeDamage = from(how.knifeDamage),
		turn = { how.turn[1], how.turn[2] }, nades = how.nades,
	}
end

-- WHAT IT IS LIKE: how it plays, besides how well. All shares of 0 to 1. The
-- better ones stand about less, go after what they have hit, and know when
-- to get out.
function BotRules.Temper(level, random)
	local up = ({ normal = 0.08, hard = 0.14, pro = 0.2 })[level] or 0
	return {
		chase = between(random, 0.35, 0.8) + up,       -- runs after one it lost sight of
		flee = between(random, 0.15, 0.6) + up,        -- breaks off when badly hurt
		camp = between(random, 0.05, 0.4) * (1 - up * 2), -- stops and holds where it gets to
		sprint = math.min(between(random, 0.55, 0.95) + up, 1), -- in a hurry
		hop = between(random, 0, 0.35),                -- jumps about on the way
		look = math.min(between(random, 0.3, 0.75) + up, 1), -- looks aside on the way
	}
end

-- How far along it is, by its level, so that its emblem says how good it is: a
-- rank and a prestige. An easy one is new here; a pro has the Red Star, the last
-- rank of the last prestige.
function BotRules.Career(level, random)
	local how = HOW[level] or HOW.easy
	local function whole(pair) return math.min(math.floor(between(random, pair[1], pair[2] + 1)), pair[2]) end
	return whole(how.rank), whole(how.prestige)
end

--=====================================================================
-- WHAT THEY CARRY
--=====================================================================

-- How likely a primary of each sort is, and how far off each stops to shoot
-- from (studs).
BotRules.SORTS = {
	ar = { weight = 10, range = 95 },
	smg = { weight = 7, range = 55 },
	shotgun = { weight = 3.5, range = 22 },
	sniper = { weight = 2.5, range = 140 },
	lmg = { weight = 2, range = 90 },
	pistol = { weight = 1, range = 45 },
	other = { weight = 1.5, range = 70 },
}

-- A gun's sort, by its numbers (its weapon module).
function BotRules.SortOf(stats)
	local ammo = string.lower(tostring(type(stats) == "table" and stats.ammoType or ""))
	return BotRules.SORTS[ammo] and ammo or "other"
end

-- Can a bot use it? A gun that has to be charged, or that lobs something
-- slow, is not for them; and one shot to a magazine makes a poor fight.
function BotRules.Usable(stats)
	if type(stats) ~= "table" or type(stats.fireRate) ~= "number" then return 0 end
	if stats.fireMode == "charge" or type(stats.projectile) == "table" then return 0 end
	if (tonumber(stats.damage) or 0) <= 0 then return 0 end
	local mag = tonumber(stats.magSize) or 0
	if mag < 1 then return 0 end
	return (mag <= 3 and 0.12) or (mag <= 6 and 0.6) or 1
end

-- A class out of what there is: { primary, secondary, melee, grenade }.
--   there   { primary = { class, ... }, secondary, melee, grenade }
--   statsOf(class) -> its numbers
function BotRules.Class(there, statsOf, random)
	local out = {}
	out.primary = weighted(there.primary or {}, function(class)
		local stats = statsOf(class)
		return BotRules.Usable(stats) * BotRules.SORTS[BotRules.SortOf(stats)].weight
	end, random)
	out.secondary = weighted(there.secondary or {}, function(class) return BotRules.Usable(statsOf(class)) end, random)
	if there.melee and #there.melee > 0 then out.melee = pick(there.melee, random) end
	if there.grenade and #there.grenade > 0 then out.grenade = pick(there.grenade, random) end
	return out
end

-- How a gun is done up: { [slot] = attachment name }, and a camo or nil.
--   options  { [slot] = { name, ... } }: what fits it
function BotRules.Kit(options, camos, random)
	local on = {}
	local slots = {}
	for slot in pairs(options or {}) do table.insert(slots, slot) end
	table.sort(slots)
	for _, slot in ipairs(slots) do
		local chance = slot == "optic" and 0.6 or (slot == "charm" and 0.2) or 0.35
		if #options[slot] > 0 and random() < chance then on[slot] = pick(options[slot], random) end
	end
	local camo = nil
	if camos and #camos > 0 and random() < 0.55 then camo = pick(camos, random) end
	return on, camo
end

--=====================================================================
-- WHERE TO
--=====================================================================

local function apart(a, b)
	local x, z = a.x - b.x, a.z - b.z
	return math.sqrt(x * x + z * z)
end
BotRules.Apart = apart

-- LOOKING FOR A FIGHT: which of `points` to go to from `from`. One a fair
-- way off rather than next door or right across the map, not where it has
-- just been, nor where one of its own is already going.
--   points   { { x, y, z, theirs = true }, ... } (theirs: the other side's
--            own spawns, seldom gone to)
--   been     { [i] = when it was last there }
--   taken    { [i] = how many of its side are on their way there }
function BotRules.Hunt(points, from, been, taken, now, random)
	local _, i = weighted(points, function(p, i)
		local d = apart(p, from)
		local w = 1
		if d < 25 then w = 0.05 elseif d < 45 then w = 0.6 elseif d > 220 then w = 0.15 elseif d > 140 then w = 0.4 end
		if p.theirs then w = w * 0.3 end
		local last = been and been[i]
		if last and now - last < 40 then w = w * 0.1 end
		local n = taken and taken[i] or 0
		return w * 0.35 ^ n
	end, random)
	return i
end

-- DOMINATION: which flag. Those not ours first, one being taken off us next,
-- the near before the far, and not all of them to the same one.
--   flags  { { x, y, z, owner, p, taking }, ... } as the mode keeps them
function BotRules.Flag(flags, side, from, taken, random)
	local best, bestScore = nil, -1
	for i, f in ipairs(flags) do
		local need = 3
		if f.owner == side then need = ((f.p or 0) > 0 or f.contested) and 2.6 or 0.35 end
		local score = need / (1 + apart(f, from) / 90) * 0.42 ^ (taken and taken[i] or 0) * between(random, 0.7, 1.3)
		if score > bestScore then best, bestScore = i, score end
	end
	return best
end

-- SEARCH AND DESTROY: can one `away` studs off still defuse in `left`
-- seconds, with `need` of them spent on it?
function BotRules.TimeToDefuse(left, need, away)
	return left > need + away / 17 + 0.8
end

-- Which site each defender keeps: spread over all of them, whoever they are.
-- list of who -> { [who] = site }
function BotRules.Posts(who, sites, random)
	local out = {}
	if sites < 1 then return out end
	local at = math.floor(random() * sites)
	for i, x in ipairs(who) do out[x] = (at + i - 1) % sites + 1 end
	return out
end

return BotRules
