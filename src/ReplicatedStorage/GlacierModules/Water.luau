-- ModuleScript: ReplicatedStorage.GlacierModules.Water
--
-- WHERE THE WATER IS, for whatever asks: movement (Player/Physics swims in
-- it), the camera and sound (under the surface), guns (they will not fire
-- under it), a pack's breath meter. Client and server alike.
--
-- Two kinds, both swimmable:
--
--   A PART tagged `Water` (or every part of a Model tagged `Water`): a volume
--   -- a pool, a tank, a flooded room. Counted by its box, so a Ball or a
--   Cylinder swims as the box around it. The server makes these
--   non-colliding and invisible to casts (WaterServer): you swim IN it,
--   nothing stands on its surface, and bullets go through it. How it looks
--   is the map's: a transparent blue part, Glass or SmoothPlastic, reads as
--   water.
--
--   ROBLOX TERRAIN WATER, read from the voxels (off with sv_terrainwater 0).
--   A water voxel is four studs; its surface sits at how full it is.
--
-- HOW DEEP, as Source counts it (Water.Level):
--   0 DRY    1 FEET in    2 WAIST in (swimming)    3 EYES under

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("Config"))

local Water = {}

Water.TAG = "Water"
Water.DRY, Water.FEET, Water.WAIST, Water.EYES = 0, 1, 2, 3

--=====================================================================
-- TAGGED VOLUMES
--=====================================================================

local parts = {}        -- [BasePart] = true
local modelConns = {}   -- [Model] = connection (its parts added later)

local function addPart(p)
	if p:IsA("BasePart") then parts[p] = true end
end

local function onTagged(inst)
	if inst:IsA("BasePart") then
		parts[inst] = true
	else
		for _, d in ipairs(inst:GetDescendants()) do addPart(d) end
		if not modelConns[inst] then
			modelConns[inst] = inst.DescendantAdded:Connect(addPart)
		end
	end
end

local function onUntagged(inst)
	parts[inst] = nil
	if modelConns[inst] then
		modelConns[inst]:Disconnect()
		modelConns[inst] = nil
		for _, d in ipairs(inst:GetDescendants()) do parts[d] = nil end
	end
end

for _, inst in ipairs(CollectionService:GetTagged(Water.TAG)) do onTagged(inst) end
CollectionService:GetInstanceAddedSignal(Water.TAG):Connect(onTagged)
CollectionService:GetInstanceRemovedSignal(Water.TAG):Connect(onUntagged)

-- Inside the box of a part (any rotation).
local function inBox(part, point)
	local lp = part.CFrame:PointToObjectSpace(point)
	local h = part.Size * 0.5
	return math.abs(lp.X) <= h.X and math.abs(lp.Y) <= h.Y and math.abs(lp.Z) <= h.Z
end

-- The tagged part `point` is in, or nil. Only parts in the world: a map's
-- template under ReplicatedStorage carries the tag too.
function Water.PartAt(point)
	for p in pairs(parts) do
		if p.Parent == nil then
			parts[p] = nil
		elseif inBox(p, point) and p:IsDescendantOf(workspace) then
			return p
		end
	end
	return nil
end

--=====================================================================
-- TERRAIN
--=====================================================================

-- One voxel read per four-stud cell, kept for a moment: a body asks for
-- three points every physics tick, and terrain hardly ever changes.
local CELL = 4
local CACHE_FOR = 0.25
local cache, cacheSize = {}, 0
local terrain = nil

local function cellOf(point)
	local min = Vector3.new(
		math.floor(point.X / CELL) * CELL,
		math.floor(point.Y / CELL) * CELL,
		math.floor(point.Z / CELL) * CELL)
	local key = min.X .. "," .. min.Y .. "," .. min.Z
	local now = os.clock()
	local hit = cache[key]
	if hit and now - hit.t < CACHE_FOR then return min, hit.water, hit.fill end

	terrain = terrain or workspace:FindFirstChildOfClass("Terrain")
	local water, fill = false, 0
	if terrain then
		local ok, materials, occupancies = pcall(terrain.ReadVoxels, terrain,
			Region3.new(min, min + Vector3.new(CELL, CELL, CELL)), CELL)
		local m = ok and materials[1] and materials[1][1] and materials[1][1][1]
		if m == Enum.Material.Water then
			water, fill = true, occupancies[1][1][1] or 1
		end
	end
	if cacheSize > 512 then table.clear(cache) cacheSize = 0 end
	if not hit then cacheSize = cacheSize + 1 end
	cache[key] = { t = now, water = water, fill = fill }
	return min, water, fill
end

-- In Terrain water: a water voxel, below how full it is.
function Water.InTerrain(point)
	if Config.Values.sv_terrainwater == false then return false end
	local min, water, fill = cellOf(point)
	return water and (point.Y - min.Y) / CELL <= fill
end

--=====================================================================
-- ASKING
--=====================================================================

-- Is `point` under water, of either kind?
function Water.Contains(point)
	if typeof(point) ~= "Vector3" then return false end
	return Water.PartAt(point) ~= nil or Water.InTerrain(point)
end

-- How high the water over `point` comes: its surface's height, through as many
-- volumes as lie on one another. nil where `point` is dry.
function Water.Surface(point)
	local top = nil
	for _ = 1, 8 do
		local y
		local part = Water.PartAt(point)
		if part then
			local cf, h = part.CFrame, part.Size * 0.5
			y = cf.Position.Y + math.abs(cf.RightVector.Y) * h.X + math.abs(cf.UpVector.Y) * h.Y + math.abs(cf.LookVector.Y) * h.Z
		elseif Water.InTerrain(point) then
			local min, _, fill = cellOf(point)
			y = min.Y + fill * CELL
		else
			break
		end
		top = y
		point = Vector3.new(point.X, y + 0.05, point.Z)
	end
	return top
end

-- Whether there may be any water at all: a cheap no for a map without.
local terrainAt, terrainAny = -math.huge, false
function Water.Any()
	if next(parts) ~= nil then return true end
	if Config.Values.sv_terrainwater == false then return false end
	if os.clock() - terrainAt > 5 then
		terrainAt = os.clock()
		terrain = terrain or workspace:FindFirstChildOfClass("Terrain")
		local ok, cells = pcall(function() return terrain and terrain:CountCells() or 0 end)
		terrainAny = not ok or cells > 0
	end
	return terrainAny
end

-- How deep a body is: its feet (bottom), its middle, and its eyes.
function Water.Level(feet, centre, eye)
	if not Water.Contains(feet) then return Water.DRY end
	if not Water.Contains(centre) then return Water.FEET end
	if not (eye and Water.Contains(eye)) then return Water.WAIST end
	return Water.EYES
end

-- A GUN will not fire under water (sv_water_noguns); a blade swings anyway,
-- and a grenade is thrown. A gun is what fires rounds out of a finite
-- magazine: a knife's magazine is endless.
function Water.IsGun(stats)
	if type(stats) ~= "table" or type(stats.fireRate) ~= "number" then return false end
	local mag = stats.magSize
	return type(mag) == "number" and mag > 0 and mag < math.huge
end

function Water.GunsBlocked()
	return Config.Values.sv_water_noguns ~= false
end

return Water
