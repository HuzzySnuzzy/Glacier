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
BotRules.FILL = { teams = 8, alone = 6 }
BotRules.MOST = { teams = 12, alone = 8 }

-- How many bots there should be:
--   o.teams    two sides, or everyone for themselves
--   o.humans   { CT = 2, T = 1 }, or { FFA = 3 }: the players in the match
--   o.fill     how many to make it up to (nil or below 0: the mode's own)
--   o.most     more players than this, and there are none (4)
-- -> { CT = n, T = n } or { FFA = n }. Nobody playing: none. On sides, both
-- end up with as many: a player who joins one takes a bot's place on it.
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
	if ct + t == 0 or ct + t > most or fill <= 0 then return { CT = 0, T = 0 } end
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

-- HOW GOOD: easy, and no two quite alike. `q` runs from the worst of them
-- (0) to the best (1). NPCServer's own fields (docs/NPC.md).
function BotRules.Skill(random)
	local q = random()
	local function from(worst, best) return worst + (best - worst) * q end
	return {
		reaction = from(1.05, 0.62) + between(random, -0.06, 0.06),
		noticeTime = from(1.15, 0.8),
		spread = from(5.4, 3.5),
		switchSpread = 0.9,
		swingRate = from(210, 320),
		trackLag = from(0.27, 0.18),
		headshotChance = from(0.02, 0.07),
		damageScale = 0.8,
		npcDamageScale = 1,
		burst = { 2, from(4, 6) },
		burstPause = { 0.4, from(1.1, 0.8) },
		pistolPace = { from(0.38, 0.3), from(0.75, 0.6) },
		crouchChance = between(random, 0.1, 0.35),
		strafe = { every = { from(1.4, 0.7), from(3.2, 2) }, far = { 3, 8 } },
		knifeDamage = 50,
	}
end

-- WHAT IT IS LIKE: how it plays, besides how well. All shares of 0 to 1.
function BotRules.Temper(random)
	return {
		chase = between(random, 0.35, 0.8),    -- runs after one it lost sight of
		flee = between(random, 0.15, 0.6),     -- breaks off when badly hurt
		camp = between(random, 0.05, 0.4),     -- stops and holds where it gets to
		sprint = between(random, 0.55, 0.95),  -- in a hurry
		hop = between(random, 0, 0.35),        -- jumps about on the way
		look = between(random, 0.3, 0.75),     -- looks aside on the way
	}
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
