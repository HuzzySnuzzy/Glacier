-- Script: MoveShapesServer
-- Parent: Glacier1
--
-- Keeps meshes, unions and wedges in the map out of the movement's way
-- (ReplicatedStorage.MoveShapes): puts each one in GlacierNoMove, which the
-- movement's queries don't meet, as maps load and as parts arrive -- and
-- back in Default when mv_ignoreMeshes / mv_ignoreWedges are switched off.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local PhysicsService = game:GetService("PhysicsService")
local CollectionService = game:GetService("CollectionService")

local Config = require(ReplicatedStorage:WaitForChild("Config"))
local MoveShapes = require(ReplicatedStorage:WaitForChild("MoveShapes"))

local SKIP, MOVE, MARK = MoveShapes.SKIP_GROUP, MoveShapes.MOVE_GROUP, MoveShapes.MARK

pcall(PhysicsService.RegisterCollisionGroup, PhysicsService, SKIP)
pcall(PhysicsService.RegisterCollisionGroup, PhysicsService, MOVE)
pcall(PhysicsService.CollisionGroupSetCollidable, PhysicsService, SKIP, MOVE, false)

local MOVER_TAG = "Mover"

local function kindOf(part)
	if part:IsA("MeshPart") or part:IsA("PartOperation") then return "mesh" end
	if part:IsA("WedgePart") or part:IsA("CornerWedgePart") then return "wedge" end
	return nil
end

local function wanted(kind)
	if kind == "mesh" then return Config.Values.mv_ignoreMeshes ~= false end
	if kind == "wedge" then return Config.Values.mv_ignoreWedges ~= false end
	return false
end

-- Whether the part is the map's to leave out: anchored, in the default
-- group, not a brush, not a Mover's, a body's, a vehicle's, or kept.
local function eligible(part)
	if not part.Anchored or part.CollisionGroup ~= "Default" then return false end
	if part:GetAttribute("PlayerClip") == true or part:GetAttribute("KeepCollision") == true then return false end
	local vehicles = workspace:FindFirstChild("Vehicles")
	if vehicles and part:IsDescendantOf(vehicles) then return false end
	local node = part.Parent
	while node and node ~= workspace do
		if node:GetAttribute("KeepCollision") == true or CollectionService:HasTag(node, MOVER_TAG) then return false end
		if node:IsA("Model") and node:FindFirstChildOfClass("Humanoid") then return false end
		node = node.Parent
	end
	return not CollectionService:HasTag(part, MOVER_TAG)
end

local function consider(part)
	if not part:IsA("BasePart") then return end
	local kind = kindOf(part)
	if not kind then return end
	if part:GetAttribute(MARK) == true then
		-- Ours: put back if its kind is no longer left out.
		if not wanted(kind) then
			part.CollisionGroup = "Default"
			part:SetAttribute(MARK, nil)
		end
		return
	end
	if wanted(kind) and eligible(part) then
		part.CollisionGroup = SKIP
		part:SetAttribute(MARK, true)
	end
end

local function sweep()
	for _, d in ipairs(workspace:GetDescendants()) do consider(d) end
end

sweep()
-- As parts arrive (a map loading, a prop): looked at once they are set up.
workspace.DescendantAdded:Connect(function(d)
	if d:IsA("BasePart") and kindOf(d) then
		task.defer(function()
			if d.Parent then consider(d) end
		end)
	end
end)
Config.OnChange("mv_ignoreMeshes", sweep)
Config.OnChange("mv_ignoreWedges", sweep)
