-- ModuleScript: Zombies/SoldierSense -- what a companion soldier decides
--
-- The judgement calls behind the soldiers' mind (THE COMPANION, in init),
-- kept apart from what carries them out:
--
--   DOORS      how much of the map should be open by a round, and which shut
--              door to buy next. A soldier that only ever opened a door for
--              something it wanted behind it stayed in the first room until
--              the room was full.
--   REVIVING   who goes to whom (one to each, never everyone), and whether
--              it is a moment to go in or to thin them out first.
--
-- Plain Lua (no Luau-only syntax), so tools/test_soldier_sense.lua can run it.

local Sense = {}

--=====================================================================
-- DOORS
--=====================================================================

-- How many of the map's doors should be open by `round`: the first in round
-- 2, then one more every other round. Behind that, a door comes before
-- perks and upgrades.
function Sense.DoorsBy(round)
	return math.max(math.floor((tonumber(round) or 0) / 2), 0)
end

-- Which door next, of those it can get to. doors: { { cost, new (it opens
-- somewhere still shut), toWant (how far it is from something it wants that
-- there is no way to; nil: nothing), far (how far off it is) } }.
-- Returns the door, and whether `points` pays for it; the ones it can pay
-- for come first. nil: none.
function Sense.PickDoor(doors, points)
	local best, bestScore, bestPays = nil, nil, false
	for _, d in ipairs(doors) do
		local pays = d.cost <= points
		local score = (d.toWant or (d.far + d.cost * 0.05)) + (d.new and 0 or 10000) + (pays and 0 or 100000)
		if bestScore == nil or score < bestScore then best, bestScore, bestPays = d, score, pays end
	end
	return best, bestPays
end

--=====================================================================
-- REVIVING
--=====================================================================

-- WHO GOES TO WHOM. downs: { { who, left (seconds of bleeding left), keep
-- (the helper already going) } }; helpers: a list; distance(down, helper);
-- can(down, helper): whether it would get there in time; most: how many may
-- go at once (the rest keep fighting). Returns { [helper] = who }.
-- The one with least time left is seen to first, by the nearest.
function Sense.PairUp(downs, helpers, distance, can, most)
	local order = {}
	for i, d in ipairs(downs) do order[i] = d end
	table.sort(order, function(a, b) return a.left < b.left end)
	local out, busy, n = {}, {}, 0
	for _, d in ipairs(order) do
		if n >= most then break end
		local pick, pickAt = nil, nil
		for _, h in ipairs(helpers) do
			if not busy[h] and can(d, h) then
				-- (The one already on its way keeps at it, unless another is a
				-- good deal nearer: two of a distance would swap for ever.)
				local at = distance(d, h) - (h == d.keep and 12 or 0)
				if pickAt == nil or at < pickAt then pick, pickAt = h, at end
			end
		end
		if pick then
			out[pick] = d.who
			busy[pick] = true
			n = n + 1
		end
	end
	return out
end

-- How many may go to revive at once, of `standing` soldiers with `others`
-- (players) on their feet too: always someone left fighting, if there is.
function Sense.MostRescuers(standing, others)
	if others > 0 then return standing end
	return math.max(standing - 1, 1)
end

-- GO IN, or thin them out first? f: near (zombies within a few steps of the
-- one down), mine (of itself), health (0 to 1), left (seconds of bleeding
-- left), takes (seconds to get there: the bleeding is held while it gets
-- them up), last (nobody else is on their feet: if it goes down, that's the
-- game), going (already at it).
-- "go", "clear" (fight, from a distance) or "leave" (it can't be in time).
function Sense.Rescue(f)
	if f.takes > f.left then return "leave" end
	local most = 2
	if f.health >= 0.7 then most = most + 1 end
	if f.health < 0.4 then most = most - 1 end
	if f.left - f.takes < 4 then most = most + 1 end   -- now or never
	if f.last then most = math.min(most, 1) end
	if f.going then most = most + 1 end                -- not in and out again
	if math.max(f.near, f.mine) <= most then return "go" end
	return "clear"
end

--=====================================================================
-- THE TELEPORTER, to an upgrade machine only it leads to
--=====================================================================

-- A player's link is theirs to use for this long; after that a soldier may.
Sense.THEIR_LINK = 90

-- What to do about it now. f: power (on, or not needed), pad and mainframe
-- (whether it can get there: true, false, nil while that is being worked
-- out; mainframe nil and `linked` when there is none), busy, warming (the
-- seconds left before it goes, while it warms up), walk (seconds to the
-- pad), resting, linked, linking (someone is on the way to link it), theirs
-- (a player made the link), age (seconds since), pays (the upgrade's price
-- and the trip's).
--   "ride"        it is about to go: get on
--   "go"          to the pad: start the link, or go
--   "save"        all that is missing is the points
--   "later"       in use, resting, someone else's link
--   "wait"        the way there is being worked out
--   "pad", "mainframe"   no way to that: a door is in the way
--   "power"       it needs the power on
function Sense.Trip(f)
	if not f.power then return "power" end
	if f.pad == nil then return "wait" end
	if f.pad == false then return "pad" end
	if f.warming then
		return (f.pays and f.walk <= f.warming) and "ride" or "later"
	end
	if f.busy or f.linking or f.resting then return "later" end
	if f.linked then
		if f.theirs and f.age < Sense.THEIR_LINK then return "later" end
		return f.pays and "go" or "save"
	end
	if f.mainframe == nil then return "wait" end
	if f.mainframe == false then return "mainframe" end
	return f.pays and "go" or "save"
end

return Sense
