-- ModuleScript: Create
--
-- One-press makers for the Tag tab's CREATE section: a trigger in front of
-- the camera (with its script open), and the selection made into a door, a
-- lift, or given a call button. Each is one undo step, and leaves what it
-- made selected so it can be moved and sized straight away. The tags and
-- attributes are the ordinary ones (MapTags): the Tag tab edits them after.

local CollectionService = game:GetService("CollectionService")
local Selection = game:GetService("Selection")

local History = require(script.Parent.History)
local Behaviors = require(script.Parent.Behaviors)

local Create = {}

local function sizeOf(inst)
	if inst:IsA("BasePart") then return inst.Size end
	if inst:IsA("Model") then
		local _, size = inst:GetBoundingBox()
		return size
	end
	return nil
end

local function pivotOf(inst)
	if inst:IsA("BasePart") then return inst.CFrame end
	if inst:IsA("Model") then return inst:GetPivot() end
	return nil
end

local function movable(list)
	local out = {}
	for _, inst in ipairs(list) do
		if inst:IsA("BasePart") or inst:IsA("Model") then table.insert(out, inst) end
	end
	return out
end

-- Where new things go: beside the first thing selected, else the workspace.
local function parentFor()
	local first = Selection:Get()[1]
	if first and first:IsDescendantOf(workspace) then
		if first:IsA("Model") or first:IsA("Folder") then return first end
		if first.Parent and first.Parent ~= game then return first.Parent end
	end
	return workspace
end

-- A trigger box 20 studs in front of the camera, with a Behavior to fill in.
function Create.Trigger()
	local cam = workspace.CurrentCamera
	local at = cam and (cam.CFrame * CFrame.new(0, 0, -20)).Position or Vector3.new(0, 4, 0)
	local made
	local ok, err = History.Record("New trigger", function()
		local part = Instance.new("Part")
		part.Name = "Trigger"
		part.Size = Vector3.new(8, 8, 8)
		part.CFrame = CFrame.new(at)
		part.Anchored = true
		part.CanCollide = false
		part.CanQuery = false
		part.CanTouch = false
		part.CastShadow = false
		part.Material = Enum.Material.SmoothPlastic
		part.Color = Color3.fromRGB(255, 150, 40)
		part.Transparency = 0.6
		part.Parent = parentFor()
		CollectionService:AddTag(part, "Trigger")
		part:SetAttribute("TriggerFor", "players")
		made = part
	end)
	if not ok then return false, err end
	Selection:Set({ made })
	local okB, errB = Behaviors.AddOrOpen({ made })
	if not okB then return false, errB end
	return true, nil, "Made a trigger in front of the camera -- its script is open. Size it to the area it covers."
end

-- Each selected part or model: a sliding door, its width to one side,
-- opened and closed with +use, and left as players leave it (SaveState).
function Create.Door()
	local list = movable(Selection:Get())
	if #list == 0 then return false, "select the door: a part, or a model" end
	local ok, err = History.Record("Make door", function()
		for _, inst in ipairs(list) do
			local size = sizeOf(inst) or Vector3.new(4, 7, 0.5)
			CollectionService:AddTag(inst, "Mover")
			inst:SetAttribute("MoverMode", "toggle")
			-- Along its wide side, by its width: a door thin in X slides in Z.
			inst:SetAttribute("MoverOffset", size.X < size.Z and Vector3.new(0, 0, size.Z) or Vector3.new(size.X, 0, 0))
			inst:SetAttribute("MoverTime", 1.2)
			inst:SetAttribute("MoverVerbs", "Open,Close")
			inst:SetAttribute("SaveState", true)
			if inst:IsA("BasePart") then inst.Anchored = true end
		end
	end)
	if not ok then return false, err end
	return true, nil, ("Made %d door(s): slides its own width along its wide side when used. "
		.. "MoverOffset to slide another way; MoverTurn 0, 90, 0 (and the pivot on the hinge) to swing."):format(#list)
end

-- Each selected part or model: a lift that goes up 12 studs and back when
-- used. Add call buttons for the floors.
function Create.Lift()
	local list = movable(Selection:Get())
	if #list == 0 then return false, "select the lift's floor: a part, or a model" end
	local ok, err = History.Record("Make lift", function()
		for _, inst in ipairs(list) do
			CollectionService:AddTag(inst, "Mover")
			inst:SetAttribute("MoverMode", "toggle")
			inst:SetAttribute("MoverOffset", Vector3.new(0, 12, 0))
			inst:SetAttribute("MoverTime", 4)
			inst:SetAttribute("MoverVerbs", "Go up,Go down")
			if inst:IsA("BasePart") then inst.Anchored = true end
		end
	end)
	if not ok then return false, err end
	return true, nil, ("Made %d lift(s): 12 studs up when used. Set MoverOffset to the floor above; add call buttons."):format(#list)
end

-- Each selected door (a toggle mover): locked, and unlockable only from the
-- side the camera is on now -- stand where "inside" is and press. A press
-- from there unlocks it; from the other side it says Locked.
function Create.LockFromCamera()
	local cam = workspace.CurrentCamera
	if not cam then return false, "no camera" end
	local list = {}
	for _, inst in ipairs(movable(Selection:Get())) do
		local x = inst
		while x and x ~= game and not CollectionService:HasTag(x, "Mover") do x = x.Parent end
		if x and x ~= game and not table.find(list, x) then table.insert(list, x) end
	end
	if #list == 0 then return false, "select a door (a Mover) -- Make door first" end
	local sides = {}
	local ok, err = History.Record("Lock door from a side", function()
		for _, door in ipairs(list) do
			local pivot = pivotOf(door)
			local size = sizeOf(door) or Vector3.one
			local axis = size.X < size.Z and "X" or "Z"
			local facing = axis == "X" and pivot.RightVector or pivot.LookVector
			local side = (cam.CFrame.Position - pivot.Position):Dot(facing) >= 0 and "front" or "back"
			door:SetAttribute("MoverMode", "toggle")
			door:SetAttribute("MoverAxis", axis)
			door:SetAttribute("MoverLocked", true)
			door:SetAttribute("MoverUnlockSide", side)
			table.insert(sides, side)
		end
	end)
	if not ok then return false, err end
	return true, nil, ("Locked %d door(s): unlocked from the camera's side (%s), locked from the other. "
		.. "Turn on SaveState to keep it unlocked once it is."):format(#list, table.concat(sides, ", "))
end

-- The mover a thing is, or is part of.
local function moverOf(inst)
	local x = inst
	while x and x ~= game do
		if CollectionService:HasTag(x, "Mover") then return x end
		x = x.Parent
	end
	return nil
end

-- A button beside the selected mover that calls it (to its other end; set
-- MoverGoTo 0 or 1 for a floor's own button).
function Create.CallButton()
	local first = Selection:Get()[1]
	local mover = first and moverOf(first)
	if not mover then return false, "select a mover (a door or lift) first" end
	local pivot = pivotOf(mover) or CFrame.new()
	local size = sizeOf(mover) or Vector3.new(4, 4, 4)
	local made
	local ok, err = History.Record("Add call button", function()
		local button = Instance.new("Part")
		button.Name = "CallButton"
		button.Size = Vector3.new(0.4, 1.2, 1)
		button.CFrame = pivot * CFrame.new(size.X * 0.5 + 2, 1, 0)
		button.Anchored = true
		button.Material = Enum.Material.Neon
		button.Color = Color3.fromRGB(80, 170, 255)
		button.Parent = mover.Parent
		CollectionService:AddTag(button, "GlacierUse")
		button:SetAttribute("UseVerb", "Call")
		button:SetAttribute("UseLabel", mover.Name)
		button:SetAttribute("CallMover", mover.Name)
		local link = Instance.new("ObjectValue")
		link.Name = "Mover"
		link.Value = mover
		link.Parent = button
		made = button
	end)
	if not ok then return false, err end
	Selection:Set({ made })
	return true, nil, "Added a call button beside it -- move it to the wall. MoverGoTo 0 or 1 sends it to one end only."
end

return Create
