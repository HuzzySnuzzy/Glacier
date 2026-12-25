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
-- SO ASK THE ENGINE. Blockcast honours a part's real collision geometry --
-- a MeshPart's CollisionFidelity included -- and the hull is already swept
-- with it everywhere else. This is that same query pointed at one part.
--
-- The box stays as the BROAD phase. Real geometry is always inside its own
-- bounding box, so a box that does not overlap settles it and costs nothing;
-- only a part the box says we are inside is worth six casts, and in ordinary
-- play that is none of them.

-- Whether the box IS the part. Anything else -- a wedge, a mesh, a union, a
-- sphere, terrain -- is only bounded by it.
local function IsBoxShaped(part)
	if not part:IsA("Part") then return false end
	local ok, shape = pcall(function() return part.Shape end)
	return ok and shape == Enum.PartType.Block
end

-- The six faces of the hull. Not a full MTV search: the minimum over these is
-- what the OBB path returns anyway -- its candidate axes for an axis-aligned
-- hull against an axis-aligned part are exactly these -- and a diagonal exit
-- from a ramp is not a thing anybody wants.
local PROBE_DIRS = {
	Vector3.yAxis, -Vector3.yAxis,
	Vector3.xAxis, -Vector3.xAxis,
	Vector3.zAxis, -Vector3.zAxis,
}

-- Reused. A RaycastParams per probe per part per tick is an allocation in the
-- hottest path in the file.
local probeParams = RaycastParams.new()
probeParams.FilterType = Enum.RaycastFilterType.Include

-- How far the hull has to come to leave this part, against its REAL shape.
-- Returns an axis and a depth, or nil when the box was lying and we are
-- actually clear of it.
--
-- Each probe starts outside the part and sweeps the hull back to where it
-- actually is. A sweep that reaches the end untouched means the hull is not
-- in the part's way from that side; one that stops short stopped at the
-- surface, and the distance left over is exactly how far in we are.
local function ExactPush(pos, hullSize, part)
	probeParams.FilterDescendantsInstances = { part }

	local cf = part.CFrame
	local bx, by, bz = cf.RightVector, cf.UpVector, cf.LookVector
	local halfB = part.Size * 0.5
	local halfA = hullSize * 0.5
	local delta = part.Position - pos

	local bestAxis, bestDepth = nil, math.huge
	for _, dir in ipairs(PROBE_DIRS) do
		-- JUST FAR ENOUGH OUT to start clear, computed per direction rather
		-- than from the part's diagonal. A surf ramp is a two-hundred-stud
		-- wedge, and a sweep is paid for by its length: measuring the
		-- bounding box along THIS axis rather than corner to corner roughly
		-- halves it, and on a long thin part it is far better than that.
		local rB = math.abs(bx:Dot(dir)) * halfB.X
			+ math.abs(by:Dot(dir)) * halfB.Y
			+ math.abs(bz:Dot(dir)) * halfB.Z
		local rA = math.abs(dir.X) * halfA.X
			+ math.abs(dir.Y) * halfA.Y
			+ math.abs(dir.Z) * halfA.Z

		local reach = rA + rB + delta:Dot(dir) + SKIN

		if reach > SKIN then
			local origin = pos + dir * reach
			local hit = workspace:Blockcast(CFrame.new(origin), hullSize,
				-dir * reach, probeParams)
			if hit then
				local depth = reach - hit.Distance
				if depth > DEPEN_EPS and depth < bestDepth then
					bestAxis, bestDepth = dir, depth
				end
			end
		end
	end

	if not bestAxis then return nil end
	return bestAxis, bestDepth
end

-- The overlap, by whichever measure this part deserves. One place, because
-- the depenetration pass and the duck check both ask and answering them
-- differently is two collision systems again.
local function Overlap(pos, hullSize, part)
	local axis, depth = IntersectOBB(pos, hullSize * 0.5, part)
	if not (axis and depth > DEPEN_EPS) then return nil end

	-- The box says we are inside it. For anything that is not a box that is a
	-- bound rather than an answer.
	if Config.mv_collisionFidelity == false or IsBoxShaped(part) then
		return axis, depth
	end

	return ExactPush(pos, hullSize, part)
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
			local _, depth = Overlap(pos, size, part)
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
	for _ = 1, 4 do
		local moved = false
		for _, part in ipairs(candidates) do
			if part.CanCollide then
				local axis, depth = Overlap(pos, size, part)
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

HullCollision.IntersectOBB = IntersectOBB
HullCollision.IsBoxShaped = IsBoxShaped
HullCollision.ExactPush = ExactPush
HullCollision.Overlap = Overlap
HullCollision.GatherCandidates = GatherCandidates
HullCollision.IsOccupied = IsOccupied
HullCollision.Depenetrate = Depenetrate

return HullCollision
