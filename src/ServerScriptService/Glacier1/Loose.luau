-- ModuleScript: Loose
-- Parent: Glacier1
--
-- LOOSE THINGS, PUSHED BY SHOTS: a gun on the floor, an item, a dropped
-- bag -- any model with the attribute GlacierLoose, or anything in a folder
-- with it (workspace.WeaponDrops; a pack's drops folder). Rounds pass
-- through them as through the dead (BulletPath.LooseOf) and give them a
-- push where they met them: knocked along the shot, a little up, spun by
-- where it struck.
--
-- One lying ANCHORED -- an item set down as a prop -- is made a thing that
-- falls the first time it is shot: an invisible box of its outline does the
-- physics (colliding with the world, not with bodies or other drops: the
-- GlacierDrops group), its parts welded to it and weightless. It keeps its
-- name, attributes and tags, so whatever owns it (a pickup, a pack's +use)
-- still finds it.
--
-- The server owns each one it pushes, so the push is its to give and every
-- screen sees the same fall. sv_loose_push scales it (0: shots leave them
-- be).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("Config"))
local GameClock = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("GameClock"))

local Loose = {}

local GROUP = "GlacierDrops"
local HULL = "LooseHull"
local PHYSICS = PhysicalProperties.new(1.2, 0.8, 0.08, 1, 1)
local MIN_SIDE = 0.3
local PER_SECOND = 40          -- pushes a thing takes a second at most (a shotgun's pellets add up)

local recent = setmetatable({}, { __mode = "k" })   -- [model] = { t0, n }

local function partsOf(model)
	local parts = {}
	if model:IsA("BasePart") then table.insert(parts, model) end
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("BasePart") then table.insert(parts, d) end
	end
	return parts
end

-- The part that moves it: its assembly's root, once it is loose; made, the
-- first time, for one lying anchored. nil for nothing to push.
function Loose.Body(model)
	if not (model and model.Parent and model:IsDescendantOf(workspace)) then return nil end
	local parts = partsOf(model)
	if #parts == 0 then return nil end
	for _, p in ipairs(parts) do
		if not p.Anchored then return p.AssemblyRootPart or p end
	end
	if model:IsA("BasePart") then
		-- A lone part: it is its own body.
		model.Anchored = false
		model.CanCollide = true
		model.CollisionGroup = GROUP
		return model
	end
	local cf, size = model:GetBoundingBox()
	local hull = Instance.new("Part")
	hull.Name = HULL
	hull.Size = Vector3.new(math.max(size.X, MIN_SIDE), math.max(size.Y, MIN_SIDE), math.max(size.Z, MIN_SIDE))
	hull.CFrame = cf
	hull.Transparency = 1
	hull.CanCollide = true
	hull.CanQuery = false     -- ignored while it collides; a +use still finds the model's own parts
	hull.CanTouch = false
	hull.CastShadow = false
	hull.CollisionGroup = GROUP
	hull.CustomPhysicalProperties = PHYSICS
	hull.Anchored = true
	hull.Parent = model
	for _, p in ipairs(parts) do
		p.Anchored = false
		p.CanCollide = false
		p.Massless = true
		p.CollisionGroup = GROUP
		local weld = Instance.new("WeldConstraint")
		weld.Part0, weld.Part1 = hull, p
		weld.Parent = hull
	end
	hull.Anchored = false
	return hull
end

-- Shot: `at` where the round met it, going `dir`, from a weapon of `stats`.
function Loose.Shot(model, at, dir, stats)
	local scale = tonumber(Config.Values.sv_loose_push) or 1
	if scale <= 0 or typeof(dir) ~= "Vector3" or dir.Magnitude < 1e-3 then return end
	local now = GameClock.Now()
	local r = recent[model]
	if not r or now - r.t0 > 1 then
		r = { t0 = now, n = 0 }
		recent[model] = r
	end
	r.n += 1
	if r.n > PER_SECOND then return end

	local body = Loose.Body(model)
	if not body then return end
	pcall(function() body:SetNetworkOwner(nil) end)
	local damage = tonumber(type(stats) == "table" and stats.damage) or 30
	-- A rifle round knocks a gun along at ~7 studs/s; a shotgun pellet less,
	-- a heavy round more -- whatever the thing weighs.
	local dv = math.clamp(damage * 0.2, 3, 18) * scale
	local push = (dir.Unit + Vector3.new(0, 0.35, 0)) * dv * body.AssemblyMass
	local point = typeof(at) == "Vector3" and at or body.Position
	body:ApplyImpulseAtPosition(push, point)
end

return Loose
