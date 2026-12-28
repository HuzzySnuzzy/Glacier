-- ModuleScript: Tycoon/Ice -- the ice itself, and nothing of Roblox's: what kinds there
-- are, what it takes to get a piece off, how it melts on the way home, what your pick
-- and sled do about it, when a blizzard blows. The server (Gamemodes/Tycoon) plays by
-- it, every client draws by it, and tools/test_ice.lua tests it.
--
-- MELTING IS A SUM, not a loop: a piece is { tier, left } as of a moment, and what is left
-- of it now follows from the clock. So nothing is sent while it melts, and everybody sees
-- the same piece the same size.
--
-- Plain Lua 5.1 (Dev Tools runs it too).

local Ice = {}

local floor, max, min, sqrt, ceil = math.floor, math.max, math.min, math.sqrt, math.ceil

--=====================================================================
-- KINDS OF ICE
--=====================================================================
-- value   what a whole piece is worth raw, before any machine
-- melt    seconds a piece lasts, out in the open
-- pick    the pick it takes (a perk's Pick); hard: blows of power 1 to a piece
-- colour, material, glow: how it looks (Material's name); mark: its colour on a screen

Ice.TIERS = {
	common = { label = "GLACIER ICE", value = 6, melt = 45, pick = 1, hard = 2,
		colour = { 176, 220, 245 }, mark = { 196, 230, 250 }, material = "Ice" },
	blue = { label = "LAKE ICE", value = 14, melt = 50, pick = 1, hard = 3,
		colour = { 52, 120, 214 }, mark = { 96, 160, 255 }, material = "Glass" },
	uncommon = { label = "DEEP FROST", value = 30, melt = 70, pick = 2, hard = 4,
		colour = { 60, 225, 255 }, mark = { 48, 200, 255 }, material = "Neon", glow = true },
	amber = { label = "AMBER ICE", value = 80, melt = 65, pick = 2, hard = 7,
		colour = { 236, 150, 40 }, mark = { 255, 184, 76 }, material = "Glass", glow = true },
	rare = { label = "VOLCANIC PERMAFROST", value = 240, melt = 60, pick = 3, hard = 10,
		colour = { 74, 40, 52 }, mark = { 255, 132, 60 }, material = "Glass", glow = true, fire = true },
	gold = { label = "GOLD-VEINED ICE", value = 700, melt = 75, pick = 3, hard = 16,
		colour = { 255, 206, 84 }, mark = { 255, 214, 96 }, material = "Foil", glow = true },
	mythic = { label = "COSMIC ICE", value = 2400, melt = 60, pick = 3, hard = 22,
		colour = { 178, 120, 255 }, mark = { 196, 130, 255 }, material = "ForceField", glow = true, sparkle = true },
	aurora = { label = "AURORA CRYSTAL", value = 6500, melt = 80, pick = 4, hard = 34,
		colour = { 84, 255, 176 }, mark = { 110, 255, 190 }, material = "Neon", glow = true, sparkle = true },
	black = { label = "BLACK ICE", value = 4e4, melt = 60, pick = 5, hard = 70,
		colour = { 22, 20, 34 }, mark = { 150, 120, 220 }, material = "Glass", glow = true },
	tide = { label = "TIDE GLASS", value = 2.5e5, melt = 80, pick = 6, hard = 150,
		colour = { 30, 170, 160 }, mark = { 60, 224, 208 }, material = "Glass", glow = true },
	ancient = { label = "ANCIENT ICE", value = 1.8e6, melt = 90, pick = 6, hard = 260,
		colour = { 206, 186, 140 }, mark = { 240, 220, 170 }, material = "Marble", glow = true, sparkle = true },
	storm = { label = "THUNDER ICE", value = 1.6e7, melt = 55, pick = 7, hard = 600,
		colour = { 250, 240, 120 }, mark = { 255, 246, 130 }, material = "Neon", glow = true, sparkle = true },
	zero = { label = "ABSOLUTE ZERO", value = 2e8, melt = 120, pick = 8, hard = 1500,
		colour = { 236, 250, 255 }, mark = { 255, 255, 255 }, material = "ForceField", glow = true, sparkle = true },
}
Ice.SIZE = 1.7               -- studs: a whole piece
Ice.ORDER = { "common", "blue", "uncommon", "amber", "rare", "gold", "mythic", "aurora", "black", "tide", "ancient", "storm", "zero" }
for i, name in ipairs(Ice.ORDER) do Ice.TIERS[name].order = i end

-- What each pick is called, by the ice it is needed for.
Ice.PICKS = { "ICE PICK", "STEEL PICK", "REINFORCED PICK", "CRYSTAL PICK", "AURORA PICK", "OBSIDIAN PICK", "TIDEBREAKER", "THUNDERHEAD" }
Ice.PICK_CLASS = { "IcePick", "SteelPick", "ReinforcedPick", "CrystalPick", "AuroraPick", "ObsidianPick", "Tidebreaker", "Thunderhead" }     -- (the pack's Weapons)

-- "A STEEL PICK", "AN ICE PICK": the least that breaks a kind of ice.
function Ice.PickFor(tier)
	local name = Ice.PICKS[Ice.Of(tier).pick] or Ice.PICKS[1]
	return (string.find(name, "^[AEIOU]") and "AN " or "A ") .. name
end

function Ice.IsPick(class)
	for i, name in ipairs(Ice.PICK_CLASS) do if name == class then return i end end
	return nil
end

-- The kind an attribute names, "common" for anything else.
function Ice.Tier(name)
	name = type(name) == "string" and string.lower(name) or ""
	if Ice.TIERS[name] then return name end
	return "common"
end

function Ice.Of(name) return Ice.TIERS[Ice.Tier(name)] end

--=====================================================================
-- WHAT YOU HAVE BOUGHT: PERKS
--=====================================================================
-- A bought thing tagged tycoon_perk says what its owner gets by having it. The best of
-- each counts, never the sum: a new sled takes the old one's place. (But for Sells, what
-- everything sold is worth more by: those are multiplied together.)

Ice.BARE = { pick = 1, power = 1, carry = 3, melt = 1, speed = 1, feed = 0.6, sells = 1 }

-- list: { { Pick, Power, Carry, Melt, Speed, Feed, Sled, Sells, Item } }, as the attributes
-- are. items: the names of what they are given to hold (Item), in order.
function Ice.Perks(list)
	local p = {}
	for k, v in pairs(Ice.BARE) do p[k] = v end
	for _, a in ipairs(list or {}) do
		p.pick = max(p.pick, tonumber(a.Pick) or 1)
		p.power = max(p.power, tonumber(a.Power) or 1)
		local carry = tonumber(a.Carry)
		if carry and carry > p.carry then
			p.carry = floor(carry)
			if type(a.Sled) == "string" and a.Sled ~= "" then p.sled = a.Sled end
		end
		p.melt = min(p.melt, max(tonumber(a.Melt) or 1, 0))
		p.speed = max(p.speed, tonumber(a.Speed) or 1)
		p.feed = min(p.feed, max(tonumber(a.Feed) or p.feed, 0.02))
		p.sells = p.sells * max(tonumber(a.Sells) or 1, 0)
		if type(a.Item) == "string" and a.Item ~= "" then
			p.items = p.items or {}
			table.insert(p.items, a.Item)
		end
	end
	if p.items then table.sort(p.items) end
	p.pick = min(floor(p.pick), #Ice.PICKS)
	return p
end

-- Blows to get a piece of this ice off with that much behind them; nil: it does not
-- even scratch it.
function Ice.Blows(tier, perks)
	local t = Ice.Of(tier)
	if (perks and perks.pick or 1) < t.pick then return nil end
	return max(ceil(t.hard / max(perks and perks.power or 1, 0.1) - 1e-6), 1)
end

-- ...and how many come off at one blow: a pick with far more behind it than the ice takes
-- brings down several.
Ice.OFF = 6
function Ice.Off(tier, perks)
	return max(min(floor((perks and perks.power or 1) / Ice.Of(tier).hard + 1e-6), Ice.OFF), 1)
end

-- In numbers, for whoever swings: what a blow does, and what a piece takes. (As many of the
-- one as Blows says go into the other.)
Ice.BLOW = 20
function Ice.Damage(perks) return floor(Ice.BLOW * max(perks and perks.power or 1, 0.1) + 0.5) end
function Ice.Health(tier) return Ice.BLOW * Ice.Of(tier).hard end

--=====================================================================
-- MELTING
--=====================================================================
-- A LOAD: { at = when, rate = how fast it melts now, items = { { tier, left } } }, `left` 1
-- whole to 0 gone, as of `at`. Rate 1 is the open air; 0 does not melt at all.

function Ice.Left(tier, left, at, rate, now)
	return max(left - max(now - at, 0) * (rate or 1) / Ice.Of(tier).melt, 0)
end

function Ice.Load(now, rate) return { at = now or 0, rate = rate or 1, items = {} } end

-- As of now, and melting at `rate` from here on; what has gone is out of it. How many went.
function Ice.Settle(load, now, rate)
	local kept, gone = {}, 0
	for _, it in ipairs(load.items) do
		local left = Ice.Left(it.tier, it.left, load.at, load.rate, now)
		if left > 0.001 then
			table.insert(kept, { tier = it.tier, left = left })
		else
			gone = gone + 1
		end
	end
	load.items, load.at, load.rate = kept, now, rate or load.rate
	return gone
end

-- One more on top (settled first).
function Ice.Put(load, tier, left, now)
	Ice.Settle(load, now)
	table.insert(load.items, { tier = Ice.Tier(tier), left = max(min(left, 1), 0) })
end

-- What a piece is worth raw: less of it, less money. Never nothing while there is any.
function Ice.Worth(tier, left)
	if left <= 0 then return 0 end
	return max(Ice.Of(tier).value * min(left, 1), 0.5)
end

function Ice.LoadWorth(load, now)
	local n = 0
	for _, it in ipairs(load.items) do n = n + Ice.Worth(it.tier, Ice.Left(it.tier, it.left, load.at, load.rate, now)) end
	return n
end

-- How big, to a whole piece's 1: it shrinks all over, and is still something to see at
-- the end.
function Ice.Side(left) return 0.38 + 0.62 * max(min(left, 1), 0) end

-- When the first of it is gone; nil: none of it melts.
function Ice.Soonest(load)
	if (load.rate or 0) <= 0 then return nil end
	local t
	for _, it in ipairs(load.items) do
		local at = load.at + it.left * Ice.Of(it.tier).melt / load.rate
		if not t or at < t then t = at end
	end
	return t
end

-- As an attribute can hold it, and back: "at|rate|1:0.83,2:0.5".
function Ice.Pack(load)
	local out = {}
	for _, it in ipairs(load.items) do table.insert(out, string.format("%d:%.3f", Ice.Of(it.tier).order, it.left)) end
	if #out == 0 then return "" end
	return string.format("%.2f|%.3f|%s", load.at, load.rate, table.concat(out, ","))
end

function Ice.Unpack(text)
	local at, rate, list = string.match(type(text) == "string" and text or "", "^(%-?[%d%.]+)|([%d%.]+)|(.+)$")
	local load = Ice.Load(tonumber(at) or 0, tonumber(rate) or 1)
	for order, left in string.gmatch(list or "", "(%d+):([%d%.]+)") do
		local tier = Ice.ORDER[tonumber(order)]
		if tier then table.insert(load.items, { tier = tier, left = tonumber(left) or 0 }) end
	end
	return load
end

--=====================================================================
-- A PLACE TO MINE
--=====================================================================
-- A node: { tier, chunks, left, hurt, regrow, next }. `chunks` pieces to it, coming back one
-- at a time, `regrow` seconds each.

function Ice.Node(tier, chunks, regrow)
	chunks = max(floor(tonumber(chunks) or 6), 1)
	return { tier = Ice.Tier(tier), chunks = chunks, left = chunks, hurt = 0, regrow = max(tonumber(regrow) or 10, 0.5), next = nil }
end

-- A blow. Returns "piece" (and how many came off), "hit", "hard" (that pick is not
-- enough), "none" (nothing of it is left).
function Ice.Strike(node, perks, now)
	if node.left <= 0 then return "none" end
	local need = Ice.Blows(node.tier, perks)
	if not need then return "hard" end
	-- (A share of a piece, so a better pick half way through one still counts right.)
	node.hurt = node.hurt + 1 / need
	if node.hurt < 1 - 1e-6 then return "hit" end
	node.hurt = 0
	local n = min(Ice.Off(node.tier, perks), node.left)
	node.left = node.left - n
	node.next = node.next or now + node.regrow
	return "piece", n
end

-- All that is left of it at once (dynamite), however hard it is: how many pieces.
function Ice.Blast(node, now)
	local n = node.left
	node.left, node.hurt = 0, 0
	if n > 0 then node.next = node.next or now + node.regrow end
	return n
end

-- A piece off it without a blow (a drone): whether there was one. It has its own time to
-- grow back, so it is not a wait for whoever mines there by hand.
function Ice.Take(node, now)
	if node.left <= 0 then return false end
	node.left = node.left - 1
	node.due = node.due or {}
	table.insert(node.due, now + min(node.regrow, Ice.DRONE.back))
	return true
end

-- Growing back. Whether any did.
function Ice.Grow(node, now)
	local grew, due = false, node.due or {}
	while due[1] and now >= due[1] do
		table.remove(due, 1)
		node.left = node.left + 1
		grew = true
	end
	while node.next and now >= node.next do
		node.left = node.left + 1
		grew = true
		node.next = node.left + #due < node.chunks and node.next + node.regrow or nil
	end
	return grew
end

-- WHICH ONE A SWING IS AT. nodes: { { x, y, z, r } } (its middle, how far out it goes);
-- `eye` and `look`: { x, y, z }. The nearest in front of you within reach of your arm: a
-- pick is swung at things beside you, not lined up on them. One with `bare` set (nothing left
-- of it) only if there is no other. `reach`: further than an arm.
Ice.REACH = 7
function Ice.Aimed(nodes, eye, look, reach)
	reach = reach or Ice.REACH
	local best, bestAt
	local flat = sqrt(look.x * look.x + look.z * look.z)
	for i, n in ipairs(nodes) do
		local dx, dy, dz = n.x - eye.x, n.y - eye.y, n.z - eye.z
		local far = sqrt(dx * dx + dz * dz)
		if far - n.r <= reach and math.abs(dy) <= n.r + 9 then
			-- How far off to the side of straight ahead; right up against it, any way will do.
			local off = 0
			if far > 0.5 and flat > 0.05 then
				local ahead = (dx * look.x + dz * look.z) / (far * flat)
				off = ahead > 0 and sqrt(max(1 - ahead * ahead, 0)) * far or far + 1
			end
			if off <= n.r + 1.5 then
				local at = max(far - n.r, 0) + off * 0.2 + (n.bare and 1000 or 0)
				if not best or at < bestAt then best, bestAt = i, at end
			end
		end
	end
	return best
end

--=====================================================================
-- ON THE LINE
--=====================================================================

-- What a piece worth `value` is worth at the end of a way (Rules.Way's `met`: the machines
-- it goes through, in order), and what it is by then ("Water", "Cubes"...; nil: still ice).
function Ice.Made(value, met)
	local makes
	for _, m in ipairs(met or {}) do
		value = value * (tonumber(m.times) or 1) + (tonumber(m.adds) or 0)
		if type(m.makes) == "string" and m.makes ~= "" then makes = m.makes end
	end
	return value, makes
end

Ice.PRODUCTS = {
	Water = "BOTTLED GLACIER WATER", Cubes = "ICE CUBES", Sculpture = "CRYSTAL SCULPTURE",
	Block = "SAWN BLOCKS", Crate = "PACKED CRATES", Ingot = "FROST INGOTS", Coin = "MINTED COINS",
	Gem = "CUT GEMS", Vial = "PURE ESSENCE", Cell = "FROST CELLS", Core = "GLACIER CORES",
}

-- A LOAD TIPPED IN: when each piece drops onto the belt, `feed` seconds between two, after
-- whatever the hopper still has in it. `free`: when it is next free. The times, and `free` then.
function Ice.Tip(n, now, free, feed)
	local out, t = {}, max(now + 0.25, free or 0)
	for i = 1, n do
		out[i] = t
		t = t + feed
	end
	return out, t
end

--=====================================================================
-- BLIZZARDS
--=====================================================================
-- For the whole server, on the clock from when the game began.

Ice.BLIZZARD = { every = 360, first = 240, lasts = 75, melt = 0.5 }

-- Is it blowing, until when; or when the next one starts.
function Ice.Blizzard(t, spec)
	spec = spec or Ice.BLIZZARD
	local since = t - spec.first
	if since < 0 then return false, spec.first end
	local n = floor(since / spec.every)
	local from = spec.first + n * spec.every
	if t < from + spec.lasts then return true, from + spec.lasts end
	return false, from + spec.every
end

--=====================================================================
-- DRONES
--=====================================================================
-- A dock's drones take turns, so that a piece is let go of over it every `every` seconds
-- however far they have to go. speed: studs a second they like to fly; digs: seconds at
-- the ice; most: drones to a dock (further than they can do, they fly faster); keep: how
-- many pieces of a place they leave alone; back: seconds at most for a piece they took to
-- grow again (six full tycoons fly to the same twelve lumps of storm ice).

Ice.DRONE = { speed = 34, digs = 1.3, most = 9, keep = 2, back = 5 }

-- How many, for a way `long` studs.
function Ice.Drones(long, every)
	local d = Ice.DRONE
	return max(min(ceil((2 * long / d.speed + d.digs) / every - 0.02), d.most), 1)
end

-- The share of a trip that goes on digging.
function Ice.Digs(n, every) return min(Ice.DRONE.digs / (n * every), 0.4) end

-- The trip the `i`-th of `n` (from 0) is on: which piece it is for (the k-th is let go of
-- at from + k * every; under 0: it has not set off yet), and how far through it is, 0 to 1.
function Ice.TripOf(i, n, now, from, every)
	local s = (now - from) / every
	local k = i + n * (floor((s - i) / n) + 1)
	return k, 1 - (k - s) / n
end

-- Off gently, steady, and gently in.
local function glide(k)
	local r = 0.22
	local v = 1 / (1 - r)
	if k < r then return v * k * k / (2 * r) end
	if k > 1 - r then return 1 - v * (1 - k) * (1 - k) / (2 * r) end
	return v * (k - r / 2)
end

-- `f` of the way through a trip: how far along its way it is (0 to 1), and what it is
-- doing ("out", "digs", "back").
function Ice.Trip(f, digs)
	local out = (1 - digs) / 2
	if f < out then return glide(max(f, 0) / out), "out" end
	if f < out + digs then return 1, "digs" end
	return 1 - glide(min((f - out - digs) / out, 1)), "back"
end

--=====================================================================
-- HOW FAST SOMEBODY EARNS BY HAND (Dev Tools, the map's checks)
--=====================================================================

-- Dollars a second, mining `tier` that is `far` studs from the hopper: `rate` how fast it
-- melts there, `met` the machines on the line, `run` studs a second, `swing` blows a second.
function Ice.Earns(tier, perks, far, met, run, swing, rate)
	local blows = Ice.Blows(tier, perks)
	if not blows then return 0 end
	local t = Ice.Of(tier)
	local digging = perks.carry / Ice.Off(tier, perks) * blows / (swing or 1.25) + perks.carry * 0.18
	local home = far / ((run or 20) * (perks.speed or 1))
	local melts = (rate or 1) * perks.melt / t.melt
	local n = 0
	for i = 1, perks.carry do
		local waits = digging * (1 - i / perks.carry) + home
		n = n + (Ice.Made(Ice.Worth(tier, max(1 - waits * melts, 0)), met))
	end
	return n / (digging + home * 2 + 1.5)
end

return Ice
