-- ModuleScript: WeaponBars
--
-- A WEAPON AS BARS: its numbers as rows of twenty squares, for a menu to
-- show beside its picture (Player/ClassMenu), and what an attachment would
-- add or take away.
--
--   WeaponBars.Compare(before, after)
--     -> { { label = "DAMAGE", have = 9, gain = 0, lose = 2 }, ... }
--
-- They are for telling guns apart, not for sums: each runs from nothing to
-- "as much as any gun has", squeezed at the top so that a railgun does not
-- make every rifle look empty. Accuracy is how tight it is on the move and
-- how little it climbs; handling, how quickly it is up and reloaded.
--
-- Pure (tools/test_classmenu.lua).

local WeaponBars = {}

WeaponBars.SQUARES = 20

local function n(v, default)
	v = tonumber(v)
	if not v or v ~= v then return default end
	return v
end
local function share(v) return math.max(0, math.min(1, v)) end
local function upTo(v, half) return 1 - math.exp(-v / half) end

local ROWS = {
	{ "DAMAGE", function(s) return upTo(n(s.damage, 0) * math.max(1, n(s.pellets, 1)), 60) end },
	{ "FIRE RATE", function(s) return n(s.fireRate, 0) / 1000 end },
	{ "RANGE", function(s)
		local start, stop = n(s.falloffStart, 150), n(s.falloffEnd, 500)
		return upTo(math.min((start + stop) / 2, n(s.range, 1e9)), 300)
	end, true },
	{ "ACCURACY", function(s)
		local a = type(s.accuracy) == "table" and s.accuracy or {}
		local r = type(s.recoil) == "table" and s.recoil or {}
		local off = n(a.base, 0.003) * 8 + n(a.moving, 0.05) + math.max(0, n(a.perShot, 0.002)) * 4 + n(r.scale, 1) * 0.04
		return math.exp(-off / 0.16)
	end, true },
	{ "HANDLING", function(s)
		local ads = type(s.ads) == "table" and s.ads or {}
		return math.exp(-(n(s.reloadTime, 2) / 4 + n(s.equipTime, 0.6) / 2 + n(ads.time, 0.2)) / 1.8)
	end, true },
	{ "MOBILITY", function(s) return (n(s.maxPlayerSpeed, 21.8) - 8) / 18 end },
}

-- Each row from 0 to 1: { { label, value }, ... }. A blade has no spread,
-- reload or fall-off to speak of.
function WeaponBars.Of(stats)
	local out = {}
	if type(stats) ~= "table" or type(stats.fireRate) ~= "number" then return out end
	local blade = type(stats.slot) == "string" and string.lower(stats.slot) == "melee"
	for _, row in ipairs(ROWS) do
		if not (blade and row[3]) then
			table.insert(out, { label = blade and row[1] == "FIRE RATE" and "SPEED" or row[1], value = share(blade and row[1] == "FIRE RATE" and row[2](stats) * 5 or row[2](stats)) })
		end
	end
	return out
end

-- In squares. A change too small for a square of its own still shows as one.
function WeaponBars.Compare(before, after)
	local a, b = WeaponBars.Of(before), WeaponBars.Of(after or before)
	local out = {}
	for i, row in ipairs(a) do
		local other = b[i] or row
		local from = math.max(1, math.floor(row.value * WeaponBars.SQUARES + 0.5))
		local to = math.max(1, math.floor(other.value * WeaponBars.SQUARES + 0.5))
		local d = other.value - row.value
		if from == to and math.abs(d) > 0.002 then to = to + (d > 0 and 1 or -1) end
		to = math.max(0, math.min(WeaponBars.SQUARES, to))
		out[i] = { label = row.label, have = math.min(from, to), gain = math.max(0, to - from), lose = math.max(0, from - to) }
	end
	return out
end

return WeaponBars
