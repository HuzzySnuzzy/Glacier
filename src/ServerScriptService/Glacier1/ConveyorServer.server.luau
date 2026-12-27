-- Script: ConveyorServer -- loose things on conveyors
--
-- A part tagged Conveyor (GlacierModules/Conveyors) carries players from
-- their own screens and NPCs from the NPC server. What Roblox's physics
-- moves -- a dropped gun, a prop knocked loose -- it takes along by the
-- part's own velocity, which is set here, and again as its attributes change.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Conveyors = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("Conveyors"))

local watched = {}   -- [part] = its connections

local function run(part)
	if not part.Anchored then return end   -- (loose, it would drive itself away)
	local speed = Conveyors.Read(part) or 0
	part.AssemblyLinearVelocity = part.CFrame.LookVector * speed
end

local function drop(part)
	for _, c in ipairs(watched[part] or {}) do c:Disconnect() end
	watched[part] = nil
end

local function add(part)
	if not part:IsA("BasePart") or watched[part] then return end
	watched[part] = {
		part.AttributeChanged:Connect(function() run(part) end),
		part:GetPropertyChangedSignal("Anchored"):Connect(function() run(part) end),
		part.Destroying:Connect(function() drop(part) end),
	}
	run(part)
end

CollectionService:GetInstanceAddedSignal(Conveyors.TAG):Connect(add)
CollectionService:GetInstanceRemovedSignal(Conveyors.TAG):Connect(function(part)
	if watched[part] and part.Anchored then part.AssemblyLinearVelocity = Vector3.zero end
	drop(part)
end)
for _, part in ipairs(CollectionService:GetTagged(Conveyors.TAG)) do add(part) end
