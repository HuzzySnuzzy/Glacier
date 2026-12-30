-- ModuleScript: ReplicatedStorage.GlacierModules.TerrainHull
--
-- A PLAYER'S HULL AGAINST ROBLOX TERRAIN. HullCollision asks which parts a box
-- touches, and Roblox never answers "the terrain" to that; and a box swept from
-- inside anything does not meet it. So a hull a hair into the ground -- it grew
-- there out of a crouch in the air, a rock pushed it there, a sweep missed --
-- had nothing to put it back, and nothing under it any more: it fell through
-- the map. What this knows, it knows from sweeps and rays that start OUTSIDE.
--
--   TerrainHull.In(pos, size, tolerance)      is this hull in the ground?
--   TerrainHull.Out(pos, size)                where it is out of it, and how many pushes that took
--   TerrainHull.Floor(pos, size, reach)       the ground under it, by rays (a RaycastResult), or nil
--   TerrainHull.Crossed(from, to)             the face its middle went through, or nil
--   TerrainHull.Unbury(pos, size)             put down INSIDE the ground: on top of it instead, or nil
--   TerrainHull.At(point)                     is there ground at that point here (it comes late to a client)?
--
-- The middle of the hull is the one point taken to be outside: Player/Physics
-- keeps it so (Crossed). A place with no terrain pays for none of it.
-- (Plain Lua 5.1: tools/test_movement.lua runs it.)

-- (workspace, but for a player who is upside down: theirs, turned over -- a ceiling
-- of terrain is their ground, met and got out of the same.)
local World = require(game:GetService("ReplicatedStorage"):WaitForChild("GlacierModules"):WaitForChild("UpsideDown")).World

local TerrainHull = {}

local SKIN = 0.02      -- the gap the movement keeps
local EPS = 0.008      -- in by less than this is touching (a sweep on terrain is not exact)
local LOOK = 1.5       -- studs it is looked for from, over the hull and beside it
local TOLERANT = 0.05  -- In: nearer than this is standing on it, not in it
local COLUMN = 32      -- cells (4 studs) up Unbury looks for the open

local params, ground, askedAt = nil, nil, -math.huge

-- The terrain, once there is any of it (asked now and then until there is).
local function here(now)
	if ground then return ground end
	local t = os.clock()
	if not now and t - askedAt < 1 then return nil end
	askedAt = t
	local ok, terrain, cells = pcall(function() return workspace.Terrain, workspace.Terrain:CountCells() end)
	if not ok or not terrain or cells <= 0 then return nil end
	params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { terrain }
	params.IgnoreWater = true
	ground = terrain
	return ground
end

local function ray(from, by) return World.Raycast(from, by, params) end
local function box(from, size, by) return World.Boxcast(from, size, by, params) end

-- How far up out of the ground: the hull lifted (as far as there is room), and let
-- down to where it is. Nil: it came all the way down, or it is in too deep to tell.
-- And how far a ceiling is into its top.
local function lifted(pos, size)
	local half = size.Y / 2
	local over = ray(pos, Vector3.new(0, half + LOOK, 0))
	local lift = over and math.max(over.Distance - half - SKIN, 0) or LOOK
	local up
	if lift > SKIN then
		local met = box(pos + Vector3.new(0, lift, 0), size, Vector3.new(0, -lift, 0))
		if met then up = lift - met.Distance end
	end
	return up, over and half - over.Distance or 0
end

function TerrainHull.In(pos, size, tolerance)
	if not here() then return false end
	tolerance = math.max(tolerance or 0, TOLERANT)
	local up, ceiling = lifted(pos, size)
	if (up and up > tolerance) or ceiling > tolerance then return true end
	if up then return false end
	-- (Too deep for the lift to have been clear of it.)
	local down = ray(pos, Vector3.new(0, -size.Y / 2, 0))
	return down ~= nil and size.Y / 2 - down.Distance > tolerance
end

-- The way out and how far: an axis and a depth, or nil: it is not in the ground.
local SIDES = { Vector3.new(1, 0, 0), Vector3.new(-1, 0, 0), Vector3.new(0, 0, 1), Vector3.new(0, 0, -1) }
local CORNERS = { { 1, 1 }, { 1, -1 }, { -1, 1 }, { -1, -1 } }
function TerrainHull.Overlap(pos, size)
	if not here() then return nil end
	local up, ceiling = lifted(pos, size)
	if up and up <= EPS then up = nil
		if ceiling <= EPS then return nil end
	end
	if up and up < 0.3 then return Vector3.new(0, 1, 0), up end

	-- Not by the lift. Is any of it in the hull? Rays from the middle to its foot
	-- and its lower corners: a floor or a wall in it is across one of them.
	local x, y, z = size.X / 2, size.Y / 2, size.Z / 2
	local down = ray(pos, Vector3.new(0, -y, 0))
	local met = down
	if not met and not up then
		for _, c in ipairs(CORNERS) do
			met = ray(pos, Vector3.new(c[1] * x, -y, c[2] * z))
			if met then break end
		end
		if not met then
			if ceiling > EPS then return Vector3.new(0, -1, 0), ceiling end
			return nil
		end
	end

	-- The shortest way: up, or back off to a side (a cliff's face).
	local axis, depth = nil, math.huge
	if up then axis, depth = Vector3.new(0, 1, 0), up end
	for _, side in ipairs(SIDES) do
		local back = box(pos + side * LOOK, size, side * -LOOK)
		if back then
			local far = LOOK - back.Distance
			if far > EPS and far < depth and not ray(pos, side * far) then axis, depth = side, far end
		end
	end
	if axis then return axis, depth end
	-- In too deep for any of those: by the ray's own face.
	if down then return Vector3.new(0, 1, 0), y - down.Distance end
	local n = met.Normal
	local far = math.abs(n.X) * x + math.abs(n.Y) * y + math.abs(n.Z) * z - (pos - met.Position):Dot(n)
	if far > EPS then return n, math.min(far, 0.5) end
	return nil
end

function TerrainHull.Out(pos, size)
	local pushes = 0
	for _ = 1, 3 do
		local axis, depth = TerrainHull.Overlap(pos, size)
		if not axis then break end
		pos = pos + axis * (depth + SKIN)
		pushes = pushes + 1
	end
	return pos, pushes
end

function TerrainHull.Floor(pos, size, reach)
	if not here() then return nil end
	local x, z, far = size.X * 0.475, size.Z * 0.475, size.Y / 2 + reach
	local best = ray(pos, Vector3.new(0, -far, 0))
	if best and best.Normal.Y > 0 then return best end
	best = nil
	for _, c in ipairs(CORNERS) do
		local hit = ray(pos + Vector3.new(c[1] * x, 0, c[2] * z), Vector3.new(0, -far, 0))
		if hit and hit.Normal.Y > 0 and (not best or hit.Distance < best.Distance) then best = hit end
	end
	return best
end

function TerrainHull.Crossed(from, to)
	if not here() then return nil end
	local by = to - from
	if by.Magnitude < 1e-4 then return nil end
	return ray(from, by)
end

function TerrainHull.At(point)
	return here(true) ~= nil and ray(point + Vector3.new(0, 4, 0), Vector3.new(0, -8, 0)) ~= nil
end

-- By the voxels, as nothing else can be asked from inside. Solid at the middle:
-- up its column to the open, and down onto what is there.
function TerrainHull.Unbury(pos, size)
	-- (Up is the open only where the sky is up.)
	local terrain = not World.over and here(true)
	if not terrain then return nil end
	local low = Vector3.new(math.floor(pos.X / 4) * 4, math.floor(pos.Y / 4) * 4, math.floor(pos.Z / 4) * 4)
	local ok, materials, fill = pcall(function()
		return terrain:ReadVoxels(Region3.new(low, low + Vector3.new(4, COLUMN * 4, 4)), 4)
	end)
	if not ok or type(materials) ~= "table" and not materials then return nil end
	local function solid(i)
		local what = materials[1][i][1]
		return what ~= Enum.Material.Air and what ~= Enum.Material.Water and fill[1][i][1] >= 0.5
	end
	if not solid(1) then return nil end
	for i = 2, COLUMN - 1 do
		if not solid(i) and not solid(i + 1) then
			local from = Vector3.new(pos.X, low.Y + i * 4, pos.Z)
			local top = ray(from, Vector3.new(0, -8, 0))
			local at = top and top.Position.Y or from.Y - 4
			-- (The ground's top is in the middle's own cell, and under it: not buried.)
			if at <= pos.Y then return nil end
			return Vector3.new(pos.X, at + size.Y / 2 + SKIN * 2, pos.Z)
		end
	end
	return nil
end

return TerrainHull
