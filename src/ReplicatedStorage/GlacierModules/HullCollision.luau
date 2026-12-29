-- ModuleScript: ReplicatedStorage.GlacierModules.HullCollision
--
-- A HULL AGAINST THE WORLD: whether a world-axis box at a place is inside
-- anything solid, by how much, and which way out -- SAT against each part's
-- box, the engine's own geometry for anything that is not a box (wedges,
-- meshes, unions), and the depenetration pass built on both.
--
-- Shared, because two things move hulls and must agree on what solid means:
-- a player's own movement (Player/Physics, on their client) and an NPC's
-- (NPCServer). It was Physics's alone until NPCs walked through walls that
-- stopped players.
--
-- `op` everywhere is the caller's OverlapParams: what it ignores (its own
-- body, props) and whether it respects CanCollide.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("Config"))

local HullCollision = {}

local SKIN = 0.02            -- gap kept between hull and geometry
local DEPEN_EPS = 0.001      -- overlap below this is float noise
HullCollision.SKIN = SKIN
HullCollision.DEPEN_EPS = DEPEN_EPS

--=====================================================================
-- OBB INTERSECTION  (Separating Axis Theorem)
--=====================================================================

-- Tests our hull (world-axis-aligned, since Blockcast uses identity rotation)
-- against a part's oriented box. Returns the minimum translation vector: a
-- unit axis pointing AWAY from the part, plus the penetration depth.
--
-- 15 candidate axes: 3 ours, 3 theirs, 9 cross products. The cross products
-- catch edge-on-edge contact, which is exactly what a tilted ramp produces --
-- skipping them makes depenetration push along the slope instead of out of it.
local function IntersectOBB(centreA, halfA, part)
	local cf = part.CFrame
	local bx, by, bz = cf.RightVector, cf.UpVector, cf.LookVector
	local halfB = part.Size * 0.5
	local delta = part.Position - centreA

	local bestAxis, bestDepth = nil, math.huge

	local function test(L)
		local lenSq = L:Dot(L)
		if lenSq < 1e-12 then return true end -- degenerate (parallel axes)
		local axis = L / math.sqrt(lenSq)

		local rA = math.abs(axis.X) * halfA.X
			+ math.abs(axis.Y) * halfA.Y
			+ math.abs(axis.Z) * halfA.Z
		local rB = math.abs(bx:Dot(axis)) * halfB.X
			+ math.abs(by:Dot(axis)) * halfB.Y
			+ math.abs(bz:Dot(axis)) * halfB.Z

		local dist = delta:Dot(axis)
		local overlap = rA + rB - math.abs(dist)
		if overlap <= 0 then return false end -- separating axis found

		if overlap < bestDepth then
			bestDepth = overlap
			bestAxis = (dist > 0) and -axis or axis
		end
		return true
	end

	if not test(Vector3.xAxis) then return nil end
	if not test(Vector3.yAxis) then return nil end
	if not test(Vector3.zAxis) then return nil end
	if not test(bx) then return nil end
	if not test(by) then return nil end
	if not test(bz) then return nil end

	for _, a in ipairs({Vector3.xAxis, Vector3.yAxis, Vector3.zAxis}) do
		for _, b in ipairs({bx, by, bz}) do
			if not test(a:Cross(b)) then return nil end
		end
	end

	return bestAxis, bestDepth
end

--=====================================================================
-- COLLISION FIDELITY
--=====================================================================
-- IntersectOBB above treats every part as the box it is not.
--
-- That is exact for a Block and a LIE for everything else, and it is not a
-- rounding error. A WedgePart's box is twice the solid: the sloped half a
-- player surfs on is empty space the box claims as filled. So every tick the
-- depenetration pass found the player inside that box and ejected them out of
-- one of its faces -- which is why nobody has been able to surf. A MeshPart is
-- worse again: the box is the mesh's bounding box, so an arch, a pipe or a
-- rock is a crate as far as this file is concerned, and you collide with the
-- air around it and walk through the parts of it that matter.
--
-- SO ASK THE ENGINE. A cast honours a part's real collision geometry -- a
-- MeshPart's CollisionFidelity included -- and the hull is already swept with
-- it everywhere else. This is the same, pointed at one part.
--
-- The box stays as the BROAD phase. Real geometry is always inside its own
-- bounding box, so a box that does not overlap settles it and costs nothing.

-- Whether the box IS the part. Anything else -- a wedge, a mesh, a union, a
-- sphere, terrain -- is only bounded by it.
local function IsBoxShaped(part)
	if not part:IsA("Part") then return false end
	local ok, shape = pcall(function() return part.Shape end)
	return ok and shape == Enum.PartType.Block
end

-- Reused. A RaycastParams per probe per part per tick is an allocation in the
-- hottest path in the file.
local probeParams = RaycastParams.new()
probeParams.FilterType = Enum.RaycastFilterType.Include

local THIN = 0.02            -- a probe with no thickness to speak of
local NEAR_FLOOR = 0.1       -- in a floor (or a ceiling) by less than this: it is no wall

-- The nearest of the part to a point, by its real shape: the point itself, if
-- that is inside it. (Nil: Roblox would not say. The casts do without.)
local function nearestOf(part, point)
	local ok, at = pcall(part.GetClosestPointOnSurface, part, point)
	return ok and at or nil
end

-- IS ANY OF THE PART IN THE HULL? Its real shape, however hollow. A shape has
-- an inside to stand in -- a room, a cave, an arch, the well of a stair, all
-- one mesh -- and there every way out of its bounding box runs into something,
-- so how far that is says nothing about where you are. (It was asked so, and
-- walking under an arch threw you nine studs out of it.)
--
-- So it is looked for from the middle outwards, without ever leaving the hull:
-- a line through the middle; if that is clear, swept to both sides into a flat
-- sheet; and that, if it is clear, up and down to fill the hull. Each starts
-- where the last one found nothing -- a cast tells you nothing of a part it
-- starts in -- and the furthest any of them goes is half your height, in a
-- pebble or in a mesh the size of the map.
--
-- Returns whether it is, and whether the hull's very middle is.
--
-- (In by less than DEPEN_EPS is not in: a riser you brush by a hair less would
-- be in the way of everything asked after it.)
local HAIR = Vector3.new(DEPEN_EPS, DEPEN_EPS, DEPEN_EPS) * 2
local function Inside(pos, hullSize, part)
	probeParams.FilterDescendantsInstances = { part }
	hullSize = hullSize - HAIR
	local hx, hy, hz = hullSize.X * 0.5, hullSize.Y * 0.5, hullSize.Z * 0.5

	-- Nothing of it is nearer than this. Out on a floor that is most of the
	-- work: no wall within the sheet, and only up and down are left to ask.
	local clear = 0
	local at = nearestOf(part, pos)
	if at then
		local off = at - pos
		clear = off.Magnitude
		if clear < 1e-4 then return true, true end
		if clear >= math.sqrt(hx * hx + hy * hy + hz * hz) then return false, false end
		if math.abs(off.X) < hx and math.abs(off.Y) < hy and math.abs(off.Z) < hz then return true, false end
	end

	if clear < hz then
		if workspace:Raycast(pos, Vector3.new(0, 0, hz), probeParams)
			or workspace:Raycast(pos, Vector3.new(0, 0, -hz), probeParams) then return true, false end
	end
	local here = CFrame.new(pos)
	if clear < math.sqrt(hx * hx + hz * hz) then
		local line, by = Vector3.new(THIN, THIN, hullSize.Z), Vector3.new(hx - THIN / 2, 0, 0)
		if workspace:Blockcast(here, line, by, probeParams)
			or workspace:Blockcast(here, line, -by, probeParams) then return true, false end
	end
	local sheet, by = Vector3.new(hullSize.X, THIN, hullSize.Z), Vector3.new(0, hy - THIN / 2, 0)
	if workspace:Blockcast(here, sheet, by, probeParams)
		or workspace:Blockcast(here, sheet, -by, probeParams) then return true, false end
	return false, false
end

-- How far in the hull is on one side: a sheet across its middle, swept out to
-- that side. What stops it short is in the hull by what was left to go.
local function depthTo(at, sheet, dir, half)
	local hit = workspace:Blockcast(CFrame.new(at), sheet, dir * (half - THIN / 2), probeParams)
	return hit and half - THIN / 2 - hit.Distance or 0
end

-- THE LONG WAY OUT: in so deep that none of it can be measured from inside.
-- Further and further off, up first, for somewhere clear -- and from there
-- back, to where the surface is. The nearest way out is the way you came in;
-- out of the whole mesh may be out of the map.
local WAYS_OUT = {
	Vector3.yAxis,
	Vector3.xAxis, -Vector3.xAxis,
	Vector3.zAxis, -Vector3.zAxis,
	-Vector3.yAxis,
}
local OFF = { 0.5, 1, 1.5, 2, 3, 4, 6, 8, 12, 16, 24 }
--
-- NEVER THROUGH IT: with the hull's middle still out of the part (not
-- `buried`), only to where that middle can go without crossing its face. A
-- room's wall is thin, and the nearest place with nothing in it is behind it.
local NOT_FAR = 4            -- studs, for a hull that is only going back and forth
local function crosses(pos, by)
	return workspace:Raycast(pos, by, probeParams) ~= nil
end
local function LongWayOut(pos, hullSize, part, buried, most)
	for _, off in ipairs(OFF) do
		if most and off > most then return nil end
		for _, dir in ipairs(WAYS_OUT) do
			local there = pos + dir * off
			if (buried or not crosses(pos, dir * off)) and not Inside(there, hullSize, part) then
				local hit = workspace:Blockcast(CFrame.new(there), hullSize - HAIR, -dir * off, probeParams)
				-- (Back all the way with nothing met: it was clear after all.)
				if not hit then return nil end
				return dir, off - hit.Distance + DEPEN_EPS
			end
		end
	end

	-- Deeper than that: out of all of it, the shortest way.
	if not buried then return nil end
	local cf, halfB, halfA, delta = part.CFrame, part.Size * 0.5, hullSize * 0.5, part.Position - pos
	local bx, by, bz = cf.RightVector, cf.UpVector, cf.LookVector
	local bestAxis, bestDepth = nil, math.huge
	for _, dir in ipairs(WAYS_OUT) do
		local reach = delta:Dot(dir) + SKIN
			+ math.abs(bx:Dot(dir)) * halfB.X + math.abs(by:Dot(dir)) * halfB.Y + math.abs(bz:Dot(dir)) * halfB.Z
			+ math.abs(dir.X) * halfA.X + math.abs(dir.Y) * halfA.Y + math.abs(dir.Z) * halfA.Z
		if reach > SKIN then
			local hit = workspace:Blockcast(CFrame.new(pos + dir * reach), hullSize, -dir * reach, probeParams)
			if not hit then return nil end
			if reach - hit.Distance < bestDepth then bestAxis, bestDepth = dir, reach - hit.Distance end
		end
	end
	return bestAxis, bestDepth
end

-- How far the hull has to go to leave this part, against its REAL shape: an
-- axis and a depth, or nil when the box was lying and it is clear of it.
-- `asking`: only whether, and how deep -- not a way out of the depths.
-- `last`: the pushes so far have led nowhere (each into what the other got you
-- out of): somewhere clear, if there is any near.
local function ExactPush(pos, hullSize, part, asking, last)
	local inside, buried = Inside(pos, hullSize, part)
	if not inside then return nil end
	if last then
		local axis, depth = LongWayOut(pos, hullSize, part, buried, NOT_FAR)
		if axis then return axis, depth end
	end

	local ways = {}
	local function side(at, sheet, dir, half)
		local depth = depthTo(at, sheet, dir, half)
		if depth > DEPEN_EPS and (asking or not crosses(at, -dir * depth)) then
			table.insert(ways, { axis = -dir, depth = depth })
		end
		return depth
	end
	-- `wide`: how much of the hull's breadth and height the sheets have. In a
	-- corner each wall is across the end of the sheet that would find the
	-- other, and a cast sees nothing of a part it starts in: less of it, then.
	local function measure(wide)
		local hx, hy, hz = hullSize.X * 0.5, hullSize.Y * 0.5, hullSize.Z * 0.5
		local x, y, z = (hullSize.X - HAIR.X) * wide, hullSize.Y - HAIR.Y, (hullSize.Z - HAIR.Z) * wide
		local flat = Vector3.new(x, THIN, z)
		local foot = side(pos, flat, -Vector3.yAxis, hy)
		local head = side(pos, flat, Vector3.yAxis, hy)
		-- To the sides a hair off the floor, and over one you are a little in
		-- (a ceiling the same): the next triangle of that floor is no wall,
		-- and a sheet that starts in the floor would see no wall at all.
		local up = SKIN + ((foot > 0 and foot < NEAR_FLOOR) and foot or 0)
		local down = SKIN + ((head > 0 and head < NEAR_FLOOR) and head or 0)
		local at = pos + Vector3.new(0, (up - down) / 2, 0)
		local tall = (y - up - down) * wide
		local across, along = Vector3.new(THIN, tall, z), Vector3.new(x, tall, THIN)
		side(at, across, Vector3.xAxis, hx)
		side(at, across, -Vector3.xAxis, hx)
		side(at, along, Vector3.zAxis, hz)
		side(at, along, -Vector3.zAxis, hz)
	end
	if not buried then
		-- (And on a stair: a hair into the tread hides the riser you are also a
		-- hair into, and all that is left to see is the top of the next step.)
		measure(1)
		local shortest = math.huge
		for _, way in ipairs(ways) do shortest = math.min(shortest, way.depth) end
		if shortest > 0.3 then measure(0.5) end
	end
	if #ways > 0 then
		table.sort(ways, function(a, b) return a.depth < b.depth end)
		if asking or #ways == 1 then return ways[1].axis, ways[1].depth end
		-- The shortest that gets you out of it. In a corner of it none does by
		-- itself: the shortest of all then, and the next pass takes the next --
		-- not one much longer that would do for both (up on top of the wall).
		for _, way in ipairs(ways) do
			if way.depth > ways[1].depth + 0.5 then break end
			if not Inside(pos + way.axis * (way.depth + DEPEN_EPS), hullSize, part) then
				return way.axis, way.depth
			end
		end
		return ways[1].axis, ways[1].depth
	end

	if asking then return Vector3.yAxis, math.huge end
	return LongWayOut(pos, hullSize, part, buried)
end

-- The overlap, by whichever measure this part deserves. One place, because
-- the depenetration pass and the duck check both ask and answering them
-- differently is two collision systems again.
local function Overlap(pos, hullSize, part, asking, last)
	local axis, depth = IntersectOBB(pos, hullSize * 0.5, part)
	if not (axis and depth > DEPEN_EPS) then return nil end

	-- The box says we are inside it. For anything that is not a box that is a
	-- bound rather than an answer.
	if Config.mv_collisionFidelity == false or IsBoxShaped(part) then
		return axis, depth
	end

	return ExactPush(pos, hullSize, part, asking, last)
end

-- Broad phase: a bounds query gathers candidates (generous, since a rotated
-- part's AABB is much larger than the part). Narrow phase: SAT decides.
local function GatherCandidates(pos, size, op)
	return workspace:GetPartBoundsInBox(CFrame.new(pos), size * 1.5, op)
end

local function IsOccupied(pos, size, op, tolerance)
	tolerance = tolerance or 0.01
	for _, part in ipairs(GatherCandidates(pos, size, op)) do
		if part.CanCollide then
			-- The same measure the depenetration pass uses. Answering these
			-- two differently is how a player ends up unable to stand up
			-- inside a space nothing is actually in -- the box over a wedge
			-- says occupied, the geometry says empty, and only one of them
			-- gets to be right.
			local _, depth = Overlap(pos, size, part, true)
			if depth and depth > tolerance then return true end
		end
	end
	return false
end

--=====================================================================
-- DEPENETRATION
--=====================================================================

-- Nothing pushes us out of geometry any more, so we do it ourselves. Pushing
-- along the minimum translation vector means a ramp ejects us perpendicular to
-- its face rather than sliding us down it.
local function Depenetrate(pos, size, op)
	local candidates = GatherCandidates(pos, size, op)
	if #candidates == 0 then return pos end

	local pushes = 0
	for pass = 1, 4 do
		local moved = false
		for _, part in ipairs(candidates) do
			if part.CanCollide then
				local axis, depth = Overlap(pos, size, part, false, pass == 4)
				if axis and depth > DEPEN_EPS then
					pos = pos + axis * (depth + DEPEN_EPS)
					moved = true
					pushes += 1
				end
			end
		end
		if not moved then break end
	end

	return pos, pushes
end

--=====================================================================
-- ROUND A CORNER  (mv_cornerSlide)
--=====================================================================

-- A box catches on every edge a round body slips past: a door frame met a
-- hand's width off, a pillar, a trim, a wall panel standing proud of the
-- next. A hull at `pos`, going along `going`, was stopped by an upright face
-- (`wall`, its normal). Would going no more than `reach` studs to one side
-- clear it? That side, a flat unit vector, or nil: a wall you are square to
-- is a wall. The way it leans is tried first.
function HullCollision.WayRound(pos, size, wall, going, reach, params)
	local ahead = Vector3.new(-wall.X, 0, -wall.Z)
	if reach <= 0 or ahead.Magnitude < 1e-3 then return nil end
	ahead = ahead.Unit
	local side = Vector3.new(-ahead.Z, 0, ahead.X)
	if going:Dot(side) < 0 then side = -side end
	for i = 1, 2 do
		local over = side * (i == 1 and reach or -reach)
		if not workspace:Blockcast(CFrame.new(pos), size, over, params)
			and not workspace:Blockcast(CFrame.new(pos + over), size, ahead * 0.5, params) then
			return i == 1 and side or -side
		end
	end
	return nil
end

-- OUT FROM UNDER A LIP: a body at `pos` that can rise only `had` of `rise`, something over
-- a little of it. Which way to go aside, and how far (no more than `reach`), to rise
-- further: off the wall it goes along (`wall`, a normal, if there is one), or to either
-- side of its way. nil: it is really under it.
function HullCollision.FromUnder(pos, size, rise, had, wall, going, reach, params)
	local ways = {}
	local flat = Vector3.new(going.X, 0, going.Z)
	if wall then
		local off = Vector3.new(wall.X, 0, wall.Z)
		if off.Magnitude > 0.5 then table.insert(ways, off.Unit) end
	end
	if flat.Magnitude > 1e-3 then
		local side = Vector3.new(-flat.Z, 0, flat.X).Unit
		table.insert(ways, side)
		table.insert(ways, -side)
	end
	local best, least = nil, math.huge
	for _, way in ipairs(ways) do
		local met = workspace:Blockcast(CFrame.new(pos), size, way * reach, params)
		local far = met and met.Distance - SKIN or reach
		if far > 1e-3 then
			local at = pos + way * far
			local over = workspace:Blockcast(CFrame.new(at), size, Vector3.new(0, rise, 0), params)
			local up = over and over.Distance - SKIN or rise
			if up > had + 0.05 then
				-- Back towards it from up there: how much of that was needed.
				local back = workspace:Blockcast(CFrame.new(at + Vector3.new(0, up, 0)), size, way * -far, params)
				local need = back and math.min(far - back.Distance + SKIN, far) or math.min(SKIN, far)
				if need < least - 1e-3 then best, least = way, need end
			end
		end
	end
	return best, least
end

-- A SEAM IS NOT A WALL. Pressed to a face and going along it, the edge of the
-- next one -- the next triangle of a mesh's wall, the next panel -- can stand
-- out of it by less than the gap kept to it, and be met head on: from a sprint
-- to nothing, against nothing you could see. So a face met while sliding along
-- another (`slidOn`: its normal) is asked after again from SKIN off that one.
-- Where it is a face, it is still there, no further off than a face leaning
-- as it does would be; an edge, you are past.
--   hit                what a hull of `size` at `pos`, moved by `displacement`, met
-- Returns what stops it then, if anything does, and where it is.
function HullCollision.PastSeam(hit, pos, size, displacement, slidOn, params)
	local dir = displacement.Unit
	local into = -hit.Normal:Dot(dir)
	local lean = slidOn:Dot(hit.Normal)
	if into < 0.05 or lean > 0.999 then return hit, pos end
	local off = slidOn * SKIN
	if workspace:Blockcast(CFrame.new(pos), size, off, params) then return hit, pos end
	-- (Looked for as far as it could be, if that is past the end of the move:
	-- else an edge met near the end of it was never told from a wall.)
	local far, expected = displacement.Magnitude, hit.Distance + SKIN * math.max(lean, 0) / into + 0.05
	local again = workspace:Blockcast(CFrame.new(pos + off), size, dir * math.max(far, expected + 0.01), params)
	if again and again.Distance <= expected then return hit, pos end
	if again and again.Distance > far then again = nil end
	return again, pos + off
end

HullCollision.IntersectOBB = IntersectOBB
HullCollision.IsBoxShaped = IsBoxShaped
HullCollision.ExactPush = ExactPush
HullCollision.Overlap = Overlap
HullCollision.GatherCandidates = GatherCandidates
HullCollision.IsOccupied = IsOccupied
HullCollision.Depenetrate = Depenetrate

return HullCollision
