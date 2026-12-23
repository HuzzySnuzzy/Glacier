-- ModuleScript: Multiplayer/DevTools/Layout
--
-- WHERE THINGS GO ON A MAP, worked out from its floor: Dev Tools' "Fill in
-- what is missing" (Hooks > Multiplayer) measures the open map into spots
-- (a grid of places somebody can stand) and this says which of them are the
-- two ends, the middle, the flags, the hardpoints, the bomb sites and the
-- spawns. Distances are walked, never as the crow flies, so two rooms with a
-- wall between them are as far apart as they play.
--
-- Pure (tools/test_multiplayer_layout.lua) and plain Lua 5.1, as the plugin
-- is. A spot: { x, y, z, i, j, clear, level, ways } -- i and j its place on
-- the grid, clear the studs of open floor round it (12 at most), level false
-- on a slope, ways how far it is open each way round ({ x, z, d }).

local Layout = {}

Layout.CLIMB = 3.2     -- studs between two neighbouring spots, at most
Layout.TEAM = 6        -- spawns a side
Layout.FFA = 10
Layout.ANY = 6
Layout.HARDPOINTS = 5

local function dist(a, b)
	local x, y, z = a.x - b.x, a.y - b.y, a.z - b.z
	return math.sqrt(x * x + y * y + z * z)
end
Layout.Dist = dist

-- Who is next to whom: { [spot] = { spots } }. joined(a, b): can somebody
-- walk from one to the other (nothing between them)?
function Layout.Link(spots, joined)
	local at = {}
	for _, s in ipairs(spots) do
		local key = s.i .. "," .. s.j
		at[key] = at[key] or {}
		table.insert(at[key], s)
	end
	local links = {}
	for _, s in ipairs(spots) do links[s] = links[s] or {} end
	for _, s in ipairs(spots) do
		for _, d in ipairs({ { 1, 0 }, { 0, 1 } }) do
			for _, o in ipairs(at[(s.i + d[1]) .. "," .. (s.j + d[2])] or {}) do
				if math.abs(o.y - s.y) <= Layout.CLIMB and (joined == nil or joined(s, o)) then
					table.insert(links[s], o)
					table.insert(links[o], s)
				end
			end
		end
	end
	return links
end

-- Steps from `from` to everywhere that is reached: { [spot] = steps }, the
-- last one reached, and the way back ({ [spot] = the one before it }).
function Layout.Walk(links, from)
	local steps, before, todo, n = { [from] = 0 }, {}, { from }, 1
	while n <= #todo do
		local s = todo[n]
		n = n + 1
		for _, o in ipairs(links[s]) do
			if steps[o] == nil then
				steps[o], before[o] = steps[s] + 1, s
				table.insert(todo, o)
			end
		end
	end
	return steps, todo[#todo], before, todo
end

-- The part of the map that is played in: what is joined to the spot nearest
-- `near`, or the biggest there is. (A roof is a floor nobody gets to.)
function Layout.Ground(spots, links, near)
	if near then
		local best, d = nil, 12
		for _, s in ipairs(spots) do
			local e = dist(s, near)
			if e < d then best, d = s, e end
		end
		if best then
			local _, _, _, all = Layout.Walk(links, best)
			return all
		end
	end
	local seen, best = {}, {}
	for _, s in ipairs(spots) do
		if not seen[s] then
			local _, _, _, all = Layout.Walk(links, s)
			for _, o in ipairs(all) do seen[o] = true end
			if #all > #best then best = all end
		end
	end
	return best
end

-- Up to n of `from`, best first by score(spot), none nearer than `apart` to
-- another or to any in `clear`.
local function pick(from, n, apart, score, clear)
	local list, scores = {}, {}
	for _, s in ipairs(from) do
		local v = score(s)
		if v then
			scores[s] = v
			table.insert(list, s)
		end
	end
	table.sort(list, function(a, b)
		if scores[a] ~= scores[b] then return scores[a] > scores[b] end
		if a.i ~= b.i then return a.i < b.i end
		if a.j ~= b.j then return a.j < b.j end
		return a.y < b.y
	end)
	local out = {}
	for _, s in ipairs(list) do
		if #out >= n then break end
		local ok = true
		for _, o in ipairs(out) do ok = ok and dist(s, o) >= apart end
		for _, o in ipairs(clear or {}) do ok = ok and dist(s, o) >= apart end
		if ok then table.insert(out, s) end
	end
	return out
end

-- n of `from`, each as far as can be from the ones before it (and from
-- `taken`), score(spot) added to that distance.
local function spread(from, n, score, taken)
	local out = {}
	local near = {}
	for _, s in ipairs(from) do
		near[s] = 1e4
		for _, t in ipairs(taken or {}) do near[s] = math.min(near[s], dist(s, t)) end
	end
	while #out < n do
		local best, top = nil, -math.huge
		for _, s in ipairs(from) do
			local v = score(s)
			if v and near[s] > 0 then
				v = v + math.min(near[s], 400)
				if v > top then best, top = s, v end
			end
		end
		if not best then break end
		table.insert(out, best)
		for _, s in ipairs(from) do near[s] = math.min(near[s], dist(s, best)) end
	end
	return out
end

-- Everything a map needs, or nil and why it cannot be worked out.
--   { ct, t, ffa, any = { { spot, look = { x, z } } }, hardpoints, flags,
--     sites = { spots }, long = steps from end to end }
function Layout.Plan(ground, links)
	if #ground < 60 then return nil, "there is not enough open floor" end
	-- THE ENDS: as far apart as the map walks, in the open. From anywhere to
	-- the furthest, and from there to the furthest again.
	local steps = Layout.Walk(links, ground[1])
	local function furthest(from)
		local best, d = nil, -1
		for _, s in ipairs(ground) do
			if from[s] and s.clear >= 3 and from[s] > d then best, d = s, from[s] end
		end
		return best, d
	end
	local a = furthest(steps)
	if not a then return nil, "nowhere is open enough to stand" end
	local b, long = furthest((Layout.Walk(links, a)))
	if not b or long < 8 then return nil, "the map is too small for two sides" end
	-- (The same way round every time: the first side at the smaller x, then z.)
	if a.x > b.x or (a.x == b.x and a.z > b.z) then a, b = b, a end
	local fromA, _, backA = Layout.Walk(links, a)
	local fromB, _, backB = Layout.Walk(links, b)

	-- ROOM: the share of the floor within 9 studs that can be stood on. A
	-- zone wants plenty of it; a spawn, open floor on every side.
	local at = {}
	for _, s in ipairs(ground) do
		local key = s.i .. "," .. s.j
		at[key] = at[key] or {}
		table.insert(at[key], s)
	end
	local cell = 4
	for _, s in ipairs(ground) do
		for _, o in ipairs(links[s]) do cell = math.max(math.abs(o.x - s.x), math.abs(o.z - s.z)) end
		if #links[s] > 0 then break end
	end
	local r = math.max(math.floor(9 / cell), 1)
	local room = {}
	for _, s in ipairs(ground) do
		local n = 0
		for i = s.i - r, s.i + r do
			for j = s.j - r, s.j + r do
				for _, o in ipairs(at[i .. "," .. j] or {}) do
					if math.abs(o.y - s.y) < 3 then
						n = n + 1
						break
					end
				end
			end
		end
		room[s] = n / (2 * r + 1) ^ 2
	end
	local function open4(s) return s.clear >= 3 and s.level ~= false and #links[s] >= 4 end

	-- How far along the way from one end to the other: 0 to 1; and how far
	-- off the short way.
	local function along(s) return fromA[s] / math.max(fromA[s] + fromB[s], 1) end
	local function detour(s) return fromA[s] + fromB[s] - long end

	-- The way somebody setting out from here for there would face: a few
	-- steps on.
	local function look(s, back)
		local at = s
		for _ = 1, 4 do at = back[at] or at end
		local x, z = at.x - s.x, at.z - s.z
		local n = math.sqrt(x * x + z * z)
		if n < 0.01 then x, z, n = 0, -1, 1 end
		x, z = x / n, z / n
		-- (The open way nearest to that, not a wall it goes round.)
		local best, top = nil, -math.huge
		for _, w in ipairs(s.ways or {}) do
			local v = w.x * x + w.z * z + (w.d >= 10 and 0 or -3)
			if v > top then best, top = w, v end
		end
		return best and { x = best.x, z = best.z } or { x = x, z = z }
	end
	local function facing(list, back)
		local out = {}
		for _, s in ipairs(list) do table.insert(out, { spot = s, look = look(s, type(back) == "function" and back(s) or back) }) end
		return out
	end
	-- (To the middle, from wherever: towards the end that is further off.)
	local function inwards(s) return fromA[s] < fromB[s] and backB or backA end

	local plan = { long = long }
	local ct = pick(ground, Layout.TEAM, 6, function(s) return open4(s) and -fromA[s] or nil end)
	local t = pick(ground, Layout.TEAM, 6, function(s) return open4(s) and -fromB[s] or nil end)
	plan.ct, plan.t = facing(ct, backB), facing(t, backA)

	-- FLAGS: a quarter, half and three quarters of the way, near the short
	-- way, where it is open.
	plan.flags = {}
	for _, share in ipairs({ 0.24, 0.5, 0.76 }) do
		local got = pick(ground, 1, 20, function(s)
			if s.clear < 3 or room[s] < 0.6 then return nil end
			return room[s] * 12 - math.abs(along(s) - share) * long * 2 - detour(s) * 0.25
		end, plan.flags)
		if got[1] then table.insert(plan.flags, got[1]) end
	end

	-- HARDPOINTS: the middle first, then all over it, neither end's.
	local mid = pick(ground, 1, 0, function(s)
		return room[s] >= 0.6 and room[s] * 12 - math.abs(along(s) - 0.5) * long * 2 - detour(s) * 0.3 or nil
	end)
	local fair = {}
	for _, s in ipairs(ground) do
		if s.clear >= 2 and room[s] >= 0.7 and along(s) > 0.3 and along(s) < 0.7 then table.insert(fair, s) end
	end
	plan.hardpoints = mid
	for _, s in ipairs(spread(fair, Layout.HARDPOINTS - #mid, function(s) return room[s] * 20 - math.abs(along(s) - 0.5) * 60 end, mid)) do
		table.insert(plan.hardpoints, s)
	end

	-- BOMB SITES: two, well apart, nearer those who defend them (the first
	-- side's) but not at their door.
	local held = {}
	for _, s in ipairs(ground) do
		if s.clear >= 3.5 and s.level ~= false and along(s) > 0.2 and along(s) < 0.42 then table.insert(held, s) end
	end
	local first = pick(held, 1, 0, function(s) return detour(s) - math.abs(along(s) - 0.33) * long end)
	plan.sites = first
	for _, s in ipairs(spread(held, 2 - #first, function(s) return -math.abs(along(s) - 0.33) * long end, first)) do
		table.insert(plan.sites, s)
	end

	-- EVERYONE FOR THEMSELVES: all over. And a few for anyone, between them.
	local open = {}
	for _, s in ipairs(ground) do
		if open4(s) then table.insert(open, s) end
	end
	local ffa = spread(open, Layout.FFA, function() return 0 end)
	plan.ffa = facing(ffa, inwards)
	local between = {}
	for _, s in ipairs(open) do
		if along(s) > 0.12 and along(s) < 0.88 then table.insert(between, s) end
	end
	plan.any = facing(spread(between, Layout.ANY, function() return 0 end, ffa), inwards)
	return plan
end

return Layout
