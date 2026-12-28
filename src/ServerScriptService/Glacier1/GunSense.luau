-- ModuleScript: GunSense
-- Parent: Glacier1
--
-- SWAP OR RELOAD: what an NPC carrying two guns does when a magazine runs
-- out, or nearly (NPCTactics asks). Drawing the other gun is only worth it
-- when a reload would not be done before something is on it, and when that
-- gun can do some harm in the time it saves: a starting pistol against a
-- late round's zombies can't, so it reloads and backs away instead.
--
-- Times are in seconds. `reach`: how long until the nearest thing after it
-- is at arm's length (math.huge: nothing is; 0: someone is shooting at it).
--
-- Plain Lua (no Luau-only syntax), so Zombies' tools/test_soldier_sense.lua can run it.

local GunSense = {}

GunSense.MARGIN = 0.3    -- a reload has to be done this long before they arrive
GunSense.HITS = 0.75     -- of the rounds it gets off, how many it counts on
GunSense.WORTH = 0.5     -- of the nearest one's health: less harm than this is no use
GunSense.STEADY = 1.5    -- it keeps a gun it drew at least this long
GunSense.LOW = 0.25      -- of a magazine: under this, reload early when there is time

-- ITS MAGAZINE IS EMPTY, the other gun is loaded: "swap" or "reload".
-- f: reload (this gun's), swap (putting one away and drawing the other),
-- reach; and of the other gun: rounds, damage (a shot's), interval (between
-- shots); hp: the nearest one's health.
function GunSense.Empty(f)
	local reload, swap = f.reload, f.swap
	if (f.rounds or 0) <= 0 then return "reload" end
	if reload <= swap + 0.25 then return "reload" end
	if f.reach >= reload + GunSense.MARGIN then return "reload" end
	local shots = math.floor((reload - swap) / math.max(f.interval or 0.4, 0.02)) + 1
	shots = math.min(shots, f.rounds)
	if shots * (f.damage or 0) * GunSense.HITS < GunSense.WORTH * (f.hp or 100) then return "reload" end
	return "swap"
end

-- HOLDING THE OTHER GUN in a fight: whether to go back to its own now.
-- f: since (since it drew this one), reach, swap; rounds, reload (this
-- gun's); ownRounds, ownReload (its own gun's).
function GunSense.Back(f)
	local need = f.swap
	if (f.ownRounds or 0) <= 0 then need = need + f.ownReload end
	-- This one is empty as well: something has to be reloaded, and its own is
	-- the better gun, if there is time or it takes no longer.
	if (f.rounds or 0) <= 0 then
		return (f.ownRounds or 0) > 0 or need <= f.reload or f.reach >= need + GunSense.MARGIN
	end
	if f.since < GunSense.STEADY then return false end
	return f.reach >= need + GunSense.MARGIN * 2
end

-- NOT EMPTY YET, but nearly: whether to reload now, with them still far off.
-- f: rounds, mag, reload, reach.
function GunSense.Early(f)
	if (f.mag or 0) <= 0 or f.rounds >= f.mag then return false end
	return f.rounds <= f.mag * GunSense.LOW and f.reach >= f.reload + 1
end

return GunSense
