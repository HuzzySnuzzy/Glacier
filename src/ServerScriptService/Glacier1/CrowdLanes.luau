-- ModuleScript: CrowdLanes
-- child of Glacier1
--
-- A HORDE FILLS THE WAY, IT DOES NOT QUEUE DOWN IT. A crowd after the same
-- thing shares one route (NPCServer: borrowRoute), which is a line; walked as
-- it is, so are they. Here:
--
--   Room      how much floor there is either side of a point on a route, wall
--             to wall (or to the edge): the width there is to use.
--   Spot      one NPC's own place across that width: it takes the corner wide,
--             another takes it tight, and a corridor is full from side to
--             side. Each on a line of its own, no one is stuck behind the one
--             in front: the faster ones come through the horde.
--   Past      whether it is level with a point of the route yet, on that line.
--
-- For a kind that asks for it (ai:Tune: fill). Plain sums on what it is
-- handed, bar Room's few casts, which a crowd on one route shares.

local CrowdLanes = {}

local MOST = 12         -- studs to one side of the route it spreads at most
local WIDEST = 14       -- and from side to side: a horde, not a line abreast
local EDGE = 0.8        -- floor there has to be past its middle
local OFF_WALL = 0.3    -- kept off a wall
local SLANT = 1         -- studs across for each stud on, making for its lane

local function flat(v) return Vector3.new(v.X, 0, v.Z) end

-- The way a route runs at its k-th point: half way between how it comes and
-- how it goes on, so at a corner "across" is from the inside of it to the
-- outside. nil: walked as it is -- a point on its own, or one it doubles back
-- at (the foot of a stair met from behind).
function CrowdLanes.Along(wps, k)
	local here = wps[k].Position
	local before, after = wps[k - 1], wps[k + 1]
	local a = before and flat(here - before.Position) or Vector3.zero
	local b = after and flat(after.Position - here) or Vector3.zero
	a = a.Magnitude > 0.1 and a.Unit or Vector3.zero
	b = b.Magnitude > 0.1 and b.Unit or Vector3.zero
	if a:Dot(b) < -0.2 or (a + b).Magnitude < 0.2 then return nil end
	return (a + b).Unit
end

-- Studs there are for the middle of a body of `size` to either side of `at`
-- (feet), across `along`: left, right. params: what is solid to it; step: the
-- highest it walks up; safe(spot): whether it may stand there.
function CrowdLanes.Room(at, along, size, params, step, safe)
	local across = Vector3.new(-along.Z, 0, along.X)
	local half = math.max(size.X, size.Z) / 2
	local tall = math.max(size.Y - step - 0.2, 0.5)
	local up = Vector3.new(0, step + 0.1 + tall / 2, 0)
	local hull = Vector3.new(size.X, tall, size.Z)
	local out = {}
	for i, dir in ipairs({ -across, across }) do
		local room = MOST
		local hit = workspace:Blockcast(CFrame.new(at + up), hull, dir * MOST, params)
		if hit then room = math.min(room, hit.Distance - OFF_WALL) end
		-- (A body that starts in the wall doesn't meet it; its middle does.)
		local ray = workspace:Raycast(at + up, dir * (MOST + half), params)
		if ray then room = math.min(room, ray.Distance - half - OFF_WALL) end
		-- Floor all the way out, a stud up or down at a time at most: not off
		-- the side of a stair.
		local y, d = at.Y, 0
		while d < room do
			local on = math.min(d + 2, room)
			local p = at + dir * (on + EDGE)
			local floor = workspace:Raycast(Vector3.new(p.X, y + 1.1, p.Z), Vector3.new(0, -2.2, 0), params)
			local spot = at + dir * on
			if not floor or (safe and not safe(Vector3.new(spot.X, floor.Position.Y, spot.Z))) then
				room = d
				break
			end
			y, d = floor.Position.Y, on
			if on >= room then break end
		end
		out[i] = math.max(room, 0)
	end
	-- (A route hugs the inside of its corners: all the width is on one side.)
	local left, right = out[1], out[2]
	return math.min(left, math.max(WIDEST - right, WIDEST / 2)), math.min(right, math.max(WIDEST - left, WIDEST / 2))
end

-- Its place across that room, coming from `feet`: `lane` 0 (all the way left)
-- to 1 (right), over `fill` of the width there is. It works its way over as it
-- goes (SLANT), never straight across: the next point can be a stride ahead.
function CrowdLanes.Spot(feet, at, along, left, right, lane, fill)
	local across = Vector3.new(-along.Z, 0, along.X)
	local want = (lane * (left + right) - left) * fill
	local from = flat(feet - at)
	local is, reach = from:Dot(across), math.abs(from:Dot(along)) * SLANT
	want = math.clamp(want, is - reach, is + reach)
	return at + across * math.clamp(want, -left, right)
end

-- Its lane a little further on: it wanders, back in from the sides.
function CrowdLanes.Drift(lane, by)
	lane += by
	if lane < 0 then lane = -lane elseif lane > 1 then lane = 2 - lane end
	return math.clamp(lane, 0, 1)
end

-- Past the k-th point: level with it or beyond, on its own line across (not
-- "touching the point", which draws every one of them through the same spot).
function CrowdLanes.Past(feet, at, along, left, right)
	local d = flat(feet - at)
	if d:Dot(along) < -0.4 then return false end
	local off = d:Dot(Vector3.new(-along.Z, 0, along.X))
	return off > -left - 1.5 and off < right + 1.5 and d:Dot(along) < 6
end

return CrowdLanes
