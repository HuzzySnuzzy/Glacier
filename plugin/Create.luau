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

-- A DEATH BARRIER: a slab 40 studs across, 20 in front of the camera, to put at
-- the bottom of a fall -- or, with parts selected, those.
function Create.DeathBarrier()
	local list = {}
	for _, inst in ipairs(Selection:Get()) do
		if inst:IsA("BasePart") then table.insert(list, inst) end
	end
	local cam = workspace.CurrentCamera
	local at = cam and (cam.CFrame * CFrame.new(0, 0, -20)).Position or Vector3.new(0, 4, 0)
	local n = #list
	local ok, err = History.Record("Death barrier", function()
		if n == 0 then
			local part = Instance.new("Part")
			part.Name = "DeathBarrier"
			part.Size = Vector3.new(40, 6, 40)
			part.CFrame = CFrame.new(at)
			part.Anchored = true
			part.CanCollide = false
			part.CanQuery = false
			part.CanTouch = false
			part.CastShadow = false
			part.Material = Enum.Material.SmoothPlastic
			part.Color = Color3.fromRGB(255, 50, 50)
			part.Transparency = 0.6
			part.Parent = parentFor()
			list = { part }
		end
		for _, part in ipairs(list) do
			CollectionService:AddTag(part, "DeathBarrier")
			part:SetAttribute("BarrierFor", "all")
		end
	end)
	if not ok then return false, err end
	Selection:Set(list)
	if n > 0 then
		return true, nil, ("Made %d part(s) death barriers: they kill whoever touches them. BarrierVisible (below) keeps their look in play."):format(n)
	end
	return true, nil, "Made a death barrier in front of the camera. Size it to the area under the fall."
end

-- A JUMP PAD 20 studs in front of the camera (GlacierModules/JumpPads):
-- the pad, where it lands 40 studs on, and the two handles that bend the
-- flight -- attachments to drag about; the debug view draws the arc.
function Create.JumpPad()
	local cam = workspace.CurrentCamera
	local look = cam and cam.CFrame.LookVector or Vector3.new(0, 0, -1)
	local flat = Vector3.new(look.X, 0, look.Z)
	if flat.Magnitude < 1e-3 then flat = Vector3.new(0, 0, -1) end
	local at = cam and (cam.CFrame * CFrame.new(0, 0, -20)).Position or Vector3.new(0, 4, 0)
	local made
	local ok, err = History.Record("New jump pad", function()
		local part = Instance.new("Part")
		part.Name = "JumpPad"
		part.Size = Vector3.new(6, 1, 6)
		part.CFrame = CFrame.lookAt(at, at + flat.Unit)
		part.Anchored = true
		part.Material = Enum.Material.Neon
		part.Color = Color3.fromRGB(60, 220, 255)
		part.TopSurface = Enum.SurfaceType.Smooth
		part.Parent = parentFor()
		CollectionService:AddTag(part, "JumpPad")
		part:SetAttribute("Who", "Both")
		part:SetAttribute("Time", 1.2)
		part:SetAttribute("Charge", 0)
		part:SetAttribute("ActiveFor", 0)
		part:SetAttribute("Cooldown", 0)
		local function point(name, offset)
			local a = Instance.new("Attachment")
			a.Name = name
			a.Position = offset
			a.Visible = true
			a.Parent = part
		end
		-- (The pad's front is -Z: it throws you the way you were looking.)
		point("Curve1", Vector3.new(0, 30, -8))
		point("Curve2", Vector3.new(0, 30, -32))
		point("Landing", Vector3.new(0, 0.5, -40))
		local fx = Instance.new("ParticleEmitter")
		fx.Name = "JumpPadFX"
		fx.Enabled = false
		fx.Rate = 40
		fx.Speed = NumberRange.new(18, 26)
		fx.Lifetime = NumberRange.new(0.5, 0.8)
		fx.SpreadAngle = Vector2.new(8, 8)
		fx.Size = NumberSequence.new(0.6, 0)
		fx.EmissionDirection = Enum.NormalId.Top
		fx.LightEmission = 1
		fx.Parent = part
		made = part
	end)
	if not ok then return false, err end
	Selection:Set({ made })
	return true, nil, "Made a jump pad in front of the camera. Drag its Landing, Curve1 and Curve2 attachments "
		.. "to shape the flight (Debug view: Jump pads draws it); Who, Time, Charge, ActiveFor and Cooldown are in the Tag tab."
end

-- A CONVEYOR (GlacierModules/Conveyors), or a slide: the selected parts, or
-- a new one in front of the camera, running the way you look.
function Create.Conveyor(slide)
	local list = {}
	for _, inst in ipairs(Selection:Get()) do
		if inst:IsA("BasePart") then table.insert(list, inst) end
	end
	local n = #list
	local ok, err = History.Record(slide and "Slide" or "Conveyor", function()
		if n == 0 then
			local cam = workspace.CurrentCamera
			local look = cam and cam.CFrame.LookVector or Vector3.new(0, 0, -1)
			local flat = Vector3.new(look.X, 0, look.Z)
			if flat.Magnitude < 1e-3 then flat = Vector3.new(0, 0, -1) end
			local at = cam and (cam.CFrame * CFrame.new(0, 0, -24)).Position or Vector3.new(0, 4, 0)
			local part = Instance.new("Part")
			part.Name = slide and "Slide" or "Conveyor"
			part.Size = Vector3.new(6, 1, 24)
			part.CFrame = CFrame.lookAt(at, at + flat.Unit)
			-- (A slide goes down, a quarter of the way to straight.)
			if slide then part.CFrame = part.CFrame * CFrame.Angles(math.rad(-22), 0, 0) end
			part.Material = slide and Enum.Material.Ice or Enum.Material.DiamondPlate
			part.Color = slide and Color3.fromRGB(150, 210, 235) or Color3.fromRGB(60, 62, 68)
			part.TopSurface = Enum.SurfaceType.Smooth
			part.Parent = parentFor()
			list = { part }
		end
		for _, part in ipairs(list) do
			part.Anchored = true
			CollectionService:AddTag(part, "Conveyor")
			if part:GetAttribute("Speed") == nil then part:SetAttribute("Speed", slide and 30 or 8) end
			part:SetAttribute("Slide", slide == true)
		end
	end)
	if not ok then return false, err end
	Selection:Set(list)
	local how = slide and "Whoever steps on goes prone and slips the way the arrow points, at Speed."
		or "It carries whoever stands on it the way the arrow points, at Speed."
	return true, nil, (n > 0 and ("Made %d part(s) %s. "):format(n, slide and "slides" or "conveyors") or ("Made a %s in front of the camera. "):format(slide and "slide" or "conveyor"))
		.. how .. " Turn the part to turn it, or a Speed under 0 for backwards."
end

-- WALKED ON AS IT IS: a mesh, or every one in a model or folder, that
-- players and NPCs meet by its own shape (the WalkMesh tag, MoveShapes) --
-- and that shape true to the look, doorways open: CollisionFidelity is
-- PreciseConvexDecomposition, unless it is finer already (Tunable). One picked
-- by itself is made solid; in a model, what does not collide is left so
-- (leaves, a sign) -- but a mesh boxed before (PropPlacer) is walked on
-- instead of its box, which goes.
-- Returns how many shapes there are, and how many of them do not collide.
local ROUGH = { Default = true, Hull = true, Box = true }
local function isShape(part)
	return part:IsA("MeshPart") or part:IsA("PartOperation")
		or part:IsA("WedgePart") or part:IsA("CornerWedgePart")
end
local function rough(part)
	if not (part:IsA("MeshPart") or part:IsA("PartOperation")) then return false end
	local ok, name = pcall(function() return part.CollisionFidelity.Name end)
	return ok and ROUGH[name] == true
end
-- The box PropPlacer put round this mesh: beside it, its size, its place.
local function boxOf(mesh)
	for _, p in ipairs(mesh.Parent and mesh.Parent:GetChildren() or {}) do
		if p.Name == "PlayerClip" and p.ClassName == "Part" and p:GetAttribute("PlayerClip") == true
			and (p.Size - mesh.Size).Magnitude < 0.01 and (p.Position - mesh.Position).Magnitude < 0.01 then return p end
	end
	return nil
end
function Create.KeepMesh(inst)
	local shapes, through = 0, 0
	local parts = inst:GetDescendants()
	table.insert(parts, 1, inst)
	for _, part in ipairs(parts) do
		if part:IsA("BasePart") and isShape(part) then
			shapes = shapes + 1
			local box = not part.CanCollide and boxOf(part) or nil
			if box then box.Parent = nil end
			if part == inst or box then part.CanCollide = true end
			if not part.CanCollide then through = through + 1 end
			if rough(part) then
				pcall(function() part.CollisionFidelity = Enum.CollisionFidelity.PreciseConvexDecomposition end)
			end
		end
	end
	if shapes > 0 then CollectionService:AddTag(inst, "WalkMesh") end
	return shapes, through
end

-- The selected meshes, models and folders walked on; or, if they all are, and
-- by their true shape, no longer.
function Create.WalkMesh()
	local list = {}
	for _, inst in ipairs(Selection:Get()) do
		if inst:IsA("BasePart") or inst:IsA("Model") or inst:IsA("Folder") then table.insert(list, inst) end
	end
	if #list == 0 then return false, "select the meshes to walk on, or a model or folder of them" end
	local off = true
	for _, inst in ipairs(list) do
		if not CollectionService:HasTag(inst, "WalkMesh") then off = false end
		local parts = inst:GetDescendants()
		table.insert(parts, inst)
		for _, part in ipairs(parts) do
			if part:IsA("BasePart") and part.CanCollide and rough(part) then off = false end
		end
	end
	local shapes, through = 0, 0
	local ok, err = History.Record(off and "Not walked on" or "Walk on mesh", function()
		for _, inst in ipairs(list) do
			if off then
				CollectionService:RemoveTag(inst, "WalkMesh")
			else
				local n, t = Create.KeepMesh(inst)
				shapes, through = shapes + n, through + t
			end
		end
	end)
	if not ok then return false, err end
	if off then return true, nil, ("%d thing(s): players go through the meshes again. Ctrl+Z, or press again, to walk on them."):format(#list) end
	if shapes == 0 then return false, "nothing selected is a mesh, a union or a wedge: plain parts are walked on already" end
	local said = ("Players and NPCs walk on %d mesh(es), by their own shape. Press again to undo."):format(shapes)
	if through > 0 then
		said = said .. (" %d of them do not collide (CanCollide is off) and were left so."):format(through)
	end
	return true, nil, said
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
