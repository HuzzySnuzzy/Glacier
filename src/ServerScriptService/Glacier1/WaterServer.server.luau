-- Script: WaterServer
-- Parent: Glacier1
--
-- A part tagged `Water` is a VOLUME, not a floor (ReplicatedStorage.GlacierModules.Water).
-- Here every one -- and every part of a Model tagged `Water` -- is made so:
-- no collision (you swim in it, nothing stands on its surface), no casts
-- (bullets and footsteps go through it, movement sweeps ignore it), no touch
-- events -- and labelled "Water" for pathfinding, like Terrain water. Set on
-- the server, so every client has it the same. Swimming itself is
-- Player/Physics; this only gets the parts out of its way.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Water = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("Water"))

local function prep(part)
	if not part:IsA("BasePart") then return end
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	-- Labelled for pathfinding as Terrain water is ("Water"), so an NPC's
	-- routes cost it the same: a land NPC's refuse it (NPCServer).
	if not part:FindFirstChildOfClass("PathfindingModifier") then
		local mod = Instance.new("PathfindingModifier")
		mod.Label = "Water"
		mod.Parent = part
	end
end

local conns = {}

local function onTagged(inst)
	if inst:IsA("BasePart") then
		prep(inst)
		return
	end
	for _, d in ipairs(inst:GetDescendants()) do prep(d) end
	if not conns[inst] then
		conns[inst] = inst.DescendantAdded:Connect(prep)
	end
end

local function onUntagged(inst)
	if conns[inst] then
		conns[inst]:Disconnect()
		conns[inst] = nil
	end
end

for _, inst in ipairs(CollectionService:GetTagged(Water.TAG)) do onTagged(inst) end
CollectionService:GetInstanceAddedSignal(Water.TAG):Connect(onTagged)
CollectionService:GetInstanceRemovedSignal(Water.TAG):Connect(onUntagged)
