-- ModuleScript: GlacierModules/AirRoute -- a way through the air, from one place to
-- another, round whatever stands between them: for anything that flies (the Tycoon's
-- drones; a helicopter, a streak, a ghost of your own).
--
--   local clear = AirRoute.Clear(workspace, 3, { map })          -- 3 studs all round it
--   to = AirRoute.Spot(to, clear)                                -- (to hang over: not against a wall)
--   local way = AirRoute.Find(from, to, clear)                   -- { {x,y,z}, ... } or nil
--   way = AirRoute.Way(AirRoute.Round(way, 3))                   -- its corners flown round
--   local x, y, z, dx, dy, dz = AirRoute.At(way, studs)          -- there, and which way it heads
--
-- It climbs out of where it is first and comes down on where it is going, goes straight
-- between the two if it can, over the top if that is open, and else looks for the way
-- (A*, through the air, a cell at a time): in under a roof by its door, say. Nothing
-- found: nil, and why ("closed in", "too far").
--
-- Plain Lua 5.1 but for Clear, the one thing that asks Roblox (tools/test_airroute.lua).
-- Points are { x =, y =, z = }.

local AirRoute = {}

local floor, max, min, abs, sqrt, huge = math.floor, math.max, math.min, math.abs, math.sqrt, math.huge

local function point(x, y, z) return { x = x, y = y, z = z } end
local function far(a, b)
	local x, y, z = b.x - a.x, b.y - a.y, b.z - a.z
	return sqrt(x * x + y * y + z * z)
end
AirRoute.Far = far

--=====================================================================
-- LOOKING FOR IT
--=====================================================================

-- A heap: the least `f` first.
local function push(heap, one)
	local i = #heap + 1
	heap[i] = one
	while i > 1 do
		local up = floor(i / 2)
		if heap[up].f <= one.f then break end
		heap[i], heap[up] = heap[up], one
		i = up
	end
end
local function pop(heap)
	local top, last = heap[1], table.remove(heap)
	local n = #heap
	if n == 0 then return top end
	local i = 1
	heap[1] = last
	while true do
		local kid = i * 2
		if kid > n then break end
		if kid < n and heap[kid + 1].f < heap[kid].f then kid = kid + 1 end
		if heap[kid].f >= last.f then break end
		heap[i], heap[kid] = heap[kid], last
		i = kid
	end
	return top
end

-- Cell by cell from `a` to `b`, no higher than `high`, and lower than `low` (by a cell and
-- a half at most) only where there is nothing for it: under a lintel. An edge is only
-- looked along as it is about to be used, so what is asked of the world is about once for
-- each cell it gets to.
local function search(a, b, clear, low, high, cell, most)
	local WIDE = 4096
	local heap, shut = {}, {}
	push(heap, { f = 0, g = 0, i = 0, j = 0, k = 0, at = a })
	local done = 0
	while #heap > 0 do
		local n = pop(heap)
		local key = (n.i + WIDE / 2) + (n.j + WIDE / 2) * WIDE + (n.k + WIDE / 2) * WIDE * WIDE
		if not shut[key] and (n.from == nil or clear(n.from.at, n.at)) then
			shut[key] = true
			done = done + 1
			if done > most then return nil, "too far" end
			local off = far(n.at, b)
			if off <= cell * 2.2 and clear(n.at, b) then
				local out = { b }
				local m = n
				while m do
					table.insert(out, 1, m.at)
					m = m.from
				end
				return out
			end
			for di = -1, 1 do
				for dj = -1, 1 do
					for dk = -1, 1 do
						local i, j, k = n.i + di, n.j + dj, n.k + dk
						local at = point(a.x + i * cell, a.y + j * cell, a.z + k * cell)
						if (di ~= 0 or dj ~= 0 or dk ~= 0) and at.y >= low - cell * 1.5 and at.y <= high
							and not shut[(i + WIDE / 2) + (j + WIDE / 2) * WIDE + (k + WIDE / 2) * WIDE * WIDE] then
							local g = n.g + cell * sqrt(di * di + dj * dj + dk * dk) * (at.y < low and 3 or 1)
							-- (Leaning on how far it still is: a good way soon, not the best one late.)
							push(heap, { f = g + far(at, b) * 1.5, g = g, i = i, j = j, k = k, at = at, from = n })
						end
					end
				end
			end
		end
	end
	return nil, "closed in"
end

-- Of all those points only the ones it has to turn at.
local function pull(points, clear)
	local out, i = { points[1] }, 1
	while i < #points do
		local to = i + 1
		for j = #points, i + 2, -1 do
			if clear(points[i], points[j]) then
				to = j
				break
			end
		end
		table.insert(out, points[to])
		i = to
	end
	return out
end

-- Straight up out of `p`, as far as it can of `lift`.
local function rise(p, lift, clear)
	for _, k in ipairs({ 1, 0.6, 0.3 }) do
		local up = point(p.x, p.y + lift * k, p.z)
		if lift > 0 and clear(p, up) then return up end
	end
	return p
end

-- Where to hang over a thing: straight above it, or where it stands against something a
-- little to one side, or higher. `to`: that place; `aside`: how far off it may be.
function AirRoute.Spot(to, clear, lift, aside)
	lift, aside = lift or 8, aside or 3
	-- (From above, down: what it comes to from outside is met. From well above, for what is
	-- tall; from nearer, under a roof.)
	for _, more in ipairs({ 0, 1, 2 }) do
		for _, up in ipairs({ lift * 2.5, lift }) do
			for _, k in ipairs({ { 0, 0 }, { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 }, { 0.7, 0.7 }, { -0.7, 0.7 }, { 0.7, -0.7 }, { -0.7, -0.7 } }) do
				local p = point(to.x + k[1] * aside, to.y + more * aside, to.z + k[2] * aside)
				if clear(point(p.x, p.y + up, p.z), p) then return p end
			end
		end
	end
	return to
end

-- `clear(a, b)`: may it go straight from one to the other? opts: lift (studs it climbs
-- before it sets off, and comes down at the end: 8), over (how much higher than that it
-- may go to get across: 60), cell (studs: 5), most (cells it will look at: 8000).
function AirRoute.Find(from, to, clear, opts)
	opts = opts or {}
	local lift, cell = opts.lift or 8, opts.cell or 5
	local a, b = rise(from, lift, clear), rise(to, lift, clear)
	local mid
	if clear(a, b) then
		mid = { a, b }
	else
		local top, over = max(a.y, b.y), opts.over or 60
		for _, k in ipairs({ 0.1, 0.25, 0.5, 1 }) do
			local y = top + over * k
			local c, d = point(a.x, y, a.z), point(b.x, y, b.z)
			if clear(b, d) and clear(a, c) and clear(c, d) then
				-- (Points on the way too, for it to leave the ground nearer to where it goes.)
				local list = { a }
				local n = max(floor(far(c, d) / 10), 1)
				for i = 0, n do table.insert(list, point(c.x + (d.x - c.x) * i / n, y, c.z + (d.z - c.z) * i / n)) end
				table.insert(list, b)
				mid = pull(list, clear)
				break
			end
		end
		if not mid then
			-- A little from here first: shut in where it starts, that is soon known. Then from
			-- where it is going, back: what is hard to get into is easy to get out of.
			local low, high, most = min(from.y, to.y), top + over, opts.most or 8000
			local list, why = search(a, b, clear, low, high, cell, min(most, 400))
			if not list then
				if why == "closed in" then return nil, why end
				local found
				found, why = search(b, a, clear, low, high, cell, most)
				if not found then return nil, why end
				list = {}
				for i = #found, 1, -1 do table.insert(list, found[i]) end
			end
			mid = pull(list, clear)
		end
	end
	local out = { from }
	for _, p in ipairs(mid) do
		if far(out[#out], p) > 0.05 then table.insert(out, p) end
	end
	if far(out[#out], to) > 0.05 then table.insert(out, to) end
	return out
end

--=====================================================================
-- FLYING IT
--=====================================================================

-- Its corners taken in a curve that starts `by` studs before them. It stays within a
-- third of that of the way as it was (half, where it turns right back).
function AirRoute.Round(points, by)
	by = by or 3
	local out = { points[1] }
	for i = 2, #points - 1 do
		local p, was, will = points[i], points[i - 1], points[i + 1]
		local d1, d2 = far(was, p), far(p, will)
		local c = min(by, d1 * 0.45, d2 * 0.45)
		if c > 0.05 then
			local k1, k2 = c / d1, c / d2
			local a = point(p.x + (was.x - p.x) * k1, p.y + (was.y - p.y) * k1, p.z + (was.z - p.z) * k1)
			local b = point(p.x + (will.x - p.x) * k2, p.y + (will.y - p.y) * k2, p.z + (will.z - p.z) * k2)
			for s = 0, 5 do
				local t = s / 5
				local u = 1 - t
				table.insert(out, point(a.x * u * u + p.x * 2 * u * t + b.x * t * t, a.y * u * u + p.y * 2 * u * t + b.y * t * t, a.z * u * u + p.z * 2 * u * t + b.z * t * t))
			end
		else
			table.insert(out, p)
		end
	end
	if #points > 1 then table.insert(out, points[#points]) end
	return out
end

-- The points, with how far along each one is: for At.
function AirRoute.Way(points)
	local way = { points = points, at = { 0 }, long = 0 }
	for i = 2, #points do
		way.long = way.long + far(points[i - 1], points[i])
		way.at[i] = way.long
	end
	return way
end

-- Where `s` studs along it is, and the direction it goes there.
function AirRoute.At(way, s)
	local points, at = way.points, way.at
	local n = #points
	if n < 2 then
		local p = points[1]
		return p.x, p.y, p.z, 0, 0, 0
	end
	s = max(min(s, way.long), 0)
	local lo, hi = 1, n
	while hi - lo > 1 do
		local m = floor((lo + hi) / 2)
		if at[m] <= s then lo = m else hi = m end
	end
	local a, b, long = points[lo], points[hi], at[hi] - at[lo]
	local k = long > 0 and (s - at[lo]) / long or 0
	local dx, dy, dz = b.x - a.x, b.y - a.y, b.z - a.z
	local d = long > 0 and long or 1
	return a.x + dx * k, a.y + dy * k, a.z + dz * k, dx / d, dy / d, dz / d
end

-- As an attribute can hold it, and back (nil for what is no way at all).
function AirRoute.Pack(points)
	local out = {}
	for _, p in ipairs(points) do table.insert(out, string.format("%.1f,%.1f,%.1f", p.x, p.y, p.z)) end
	return table.concat(out, ";")
end
function AirRoute.Unpack(text)
	local out = {}
	for x, y, z in string.gmatch(type(text) == "string" and text or "", "(%-?[%d%.]+),(%-?[%d%.]+),(%-?[%d%.]+)") do
		x, y, z = tonumber(x), tonumber(y), tonumber(z)
		if not (x and y and z) then return nil end
		table.insert(out, point(x, y, z))
	end
	return #out > 0 and out or nil
end

--=====================================================================
-- ASKING THE WORLD
--=====================================================================

-- `clear` for Find: nothing solid within `size` studs of the line. `inside`: what counts
-- (the map; Roblox terrain always does). `spent`: called for each line looked along, for
-- whoever wants to stop for a frame now and then.
function AirRoute.Clear(world, size, inside, spent)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	local list = { world.Terrain }
	for _, inst in ipairs(inside) do table.insert(list, inst) end
	params.FilterDescendantsInstances = list
	params.RespectCanCollide = true
	return function(a, b)
		if spent then spent() end
		local from = Vector3.new(a.x, a.y, a.z)
		local go = Vector3.new(b.x, b.y, b.z) - from
		if go.Magnitude < 0.01 then return true end
		-- (A thin one as well: a ball does not meet what it is touching as it sets off.)
		return world:Raycast(from, go, params) == nil and world:Spherecast(from, size, go, params) == nil
	end
end

return AirRoute
