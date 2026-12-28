-- Script: MoveShapesServer
-- Parent: Glacier1
--
-- Keeps meshes, unions and wedges in the map out of the movement's way
-- (ReplicatedStorage.GlacierModules.MoveShapes): puts each one in GlacierNoMove, which the
-- movement's queries don't meet, as maps load and as parts arrive -- and
-- back in Default when mv_ignoreMeshes / mv_ignoreWedges are switched off, or
-- it is tagged WalkMesh (at any time: a script may tag one while playing).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local PhysicsService = game:GetService("PhysicsService")
local CollectionService = game:GetService("CollectionService")

local Config = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("Config"))
local MoveShapes = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("MoveShapes"))

local SKIP, MOVE, MARK = MoveShapes.SKIP_GROUP, MoveShapes.MOVE_GROUP, MoveShapes.MARK

pcall(PhysicsService.RegisterCollisionGroup, PhysicsService, SKIP)
pcall(PhysicsService.RegisterCollisionGroup, PhysicsService, MOVE)
pcall(PhysicsService.CollisionGroupSetCollidable, PhysicsService, SKIP, MOVE, false)

--=====================================================================
-- CLIPS (MoveShapes): PlayerOnlyClip and NPCClip, by tag
--=====================================================================
local NPC_MOVE = MoveShapes.NPC_MOVE_GROUP
local PCLIP, NCLIP = MoveShapes.PLAYER_CLIP_GROUP, MoveShapes.NPC_CLIP_GROUP
for _, g in ipairs({ NPC_MOVE, PCLIP, NCLIP }) do
	pcall(PhysicsService.RegisterCollisionGroup, PhysicsService, g)
end
-- An NPC's movement meets what a player's does, less meshes -- and the NPC
-- clips instead of the player clips.
pcall(PhysicsService.CollisionGroupSetCollidable, PhysicsService, SKIP, NPC_MOVE, false)

-- Each clip meets ONE side's movement and nothing else: no ragdoll, drop,
-- shell, car, round, camera or +use. Groups other scripts register later
-- meet everything until told, so this runs again as they arrive.
local KEEP = { [PCLIP] = MOVE, [NCLIP] = NPC_MOVE }
local function isolateClips()
	local ok, groups = pcall(PhysicsService.GetRegisteredCollisionGroups, PhysicsService)
	if not ok then return end
	for clip, only in pairs(KEEP) do
		for _, g in ipairs(groups) do
			local name = g.name
			if name ~= clip then
				pcall(PhysicsService.CollisionGroupSetCollidable, PhysicsService, clip, name, name == only)
			end
		end
	end
end
isolateClips()
for _, after in ipairs({ 1, 4, 12, 30 }) do task.delay(after, isolateClips) end

-- A tagged part -- or every part of a tagged model or folder -- into its
-- clip's group, solid, and marked for routes: NPCs plan through a player
-- clip (PassThrough) and round an NPC clip (Costs.NPCClip, NPCServer).
local function clipPart(part, tag)
	if not part:IsA("BasePart") then return end
	part.CollisionGroup = (tag == MoveShapes.PLAYER_CLIP_TAG) and PCLIP or NCLIP
	part.CanCollide = true
	part.CanQuery = true
	part.CanTouch = false
	local mod = part:FindFirstChild("GlacierClipRoute")
	if not mod then
		mod = Instance.new("PathfindingModifier")
		mod.Name = "GlacierClipRoute"
		mod.Parent = part
	end
	if tag == MoveShapes.PLAYER_CLIP_TAG then
		mod.Label = "PlayerOnlyClip"
		mod.PassThrough = true
	else
		mod.Label = "NPCClip"
		mod.PassThrough = false
	end
end

local function clip(inst, tag)
	if inst:IsA("BasePart") then
		clipPart(inst, tag)
	else
		for _, d in ipairs(inst:GetDescendants()) do clipPart(d, tag) end
		inst.DescendantAdded:Connect(function(d) clipPart(d, tag) end)
	end
end

for _, tag in ipairs({ MoveShapes.PLAYER_CLIP_TAG, MoveShapes.NPC_CLIP_TAG }) do
	for _, inst in ipairs(CollectionService:GetTagged(tag)) do clip(inst, tag) end
	CollectionService:GetInstanceAddedSignal(tag):Connect(function(inst) clip(inst, tag) end)
end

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

-- Kept as it is, by itself or by a model or folder it is in.
local function kept(part)
	local node = part
	while node and node ~= workspace do
		if node:GetAttribute("KeepCollision") == true or CollectionService:HasTag(node, MoveShapes.KEEP_TAG) then return true end
		node = node.Parent
	end
	return false
end

-- Whether the part is the map's to leave out: anchored, in the default
-- group, not a brush, not a Mover's, a body's, a vehicle's, or kept.
local function eligible(part)
	if not part.Anchored or part.CollisionGroup ~= "Default" then return false end
	if CollectionService:HasTag(part, MoveShapes.PLAYER_CLIP_TAG) or CollectionService:HasTag(part, MoveShapes.NPC_CLIP_TAG) then return false end
	if part:GetAttribute("PlayerClip") == true or kept(part) then return false end
	local vehicles = workspace:FindFirstChild("Vehicles")
	if vehicles and part:IsDescendantOf(vehicles) then return false end
	local node = part.Parent
	while node and node ~= workspace do
		if CollectionService:HasTag(node, MOVER_TAG) then return false end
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
		-- Ours: put back if its kind is no longer left out, or it is kept now.
		if not wanted(kind) or kept(part) then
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
-- Tagged, or no longer: it and all that is in it, looked at again.
local function again(inst)
	if not inst:IsDescendantOf(workspace) then return end
	consider(inst)
	for _, d in ipairs(inst:GetDescendants()) do consider(d) end
end
CollectionService:GetInstanceAddedSignal(MoveShapes.KEEP_TAG):Connect(again)
CollectionService:GetInstanceRemovedSignal(MoveShapes.KEEP_TAG):Connect(again)
Config.OnChange("mv_ignoreMeshes", sweep)
Config.OnChange("mv_ignoreWedges", sweep)
