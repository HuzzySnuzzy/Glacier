-- ModuleScript: Props
--
-- The Prop tool: placing things from ServerStorage.Props. Choose one and a
-- see-through copy follows the mouse, resting ON whatever surface is under
-- the cursor -- floor, wall or ceiling -- snapped to the grid along that
-- surface, keeping the prop's own rotation with yaw on top. Click places a
-- real copy; R / Shift+R turn it by the grid angle.
--
-- The preview lives under the camera with Archivable off, so it is never
-- saved, never copied into a play session, and never selectable.

local ServerStorage = game:GetService("ServerStorage")
local UserInputService = game:GetService("UserInputService")
local CollectionService = game:GetService("CollectionService")

local Grid = require(script.Parent.Grid)
local History = require(script.Parent.History)
local Tools = require(script.Parent.Tools)
local Maps = require(script.Parent.Maps)

local Props = { Name = "Prop" }

Props.Changed = Instance.new("BindableEvent")   -- the chosen prop changed

local mouse = nil
local conns = {}
local chosen, ghost = nil, nil
local baseRotation = CFrame.new()
local yaw = 0
local lastPivot = nil

local params = RaycastParams.new()
params.FilterType = Enum.RaycastFilterType.Exclude

function Props.Folder()
	return ServerStorage:FindFirstChild("Props")
end

function Props.List()
	local out = {}
	local folder = Props.Folder()
	if folder then
		for _, child in ipairs(folder:GetChildren()) do
			if child:IsA("Model") or child:IsA("BasePart") then table.insert(out, child) end
		end
	end
	table.sort(out, function(a, b) return a.Name < b.Name end)
	return out
end

function Props.Chosen()
	return chosen
end

local function bounds(inst)
	if inst:IsA("Model") then return inst:GetBoundingBox() end
	return inst.CFrame, inst.Size
end

-- Visible, but not solid, not clickable, and carrying no tags -- a preview of
-- a spawn must not get a spawn arrow, or be counted as one.
local function ghostify(root)
	local all = root:GetDescendants()
	table.insert(all, root)
	for _, inst in ipairs(all) do
		for _, tag in ipairs(CollectionService:GetTags(inst)) do
			CollectionService:RemoveTag(inst, tag)
		end
		if inst:IsA("BasePart") then
			inst.Transparency = 0.55 + 0.45 * inst.Transparency
			inst.Anchored = true
			inst.CanCollide = false
			inst.CanQuery = false
			inst.CanTouch = false
			inst.Locked = true
		end
	end
end

local function update()
	if not (ghost and mouse) then return end
	local ray = mouse.UnitRay
	local hit = workspace:Raycast(ray.Origin, ray.Direction * 4096, params)
	if not hit then return end

	local rotation = CFrame.Angles(0, math.rad(yaw), 0) * baseRotation

	-- Turned first, at the origin, so the box is measured in the pose the prop
	-- will be placed in; bbCF.Position is then where the box centre sits
	-- relative to the pivot.
	ghost:PivotTo(rotation)
	local bbCF, size = bounds(ghost)

	-- Half the box's depth along the surface normal: that far out from the
	-- surface is where the centre goes, so the prop rests on it.
	local n = hit.Normal
	local half = 0.5 * (math.abs(n:Dot(bbCF.RightVector)) * size.X
		+ math.abs(n:Dot(bbCF.UpVector)) * size.Y
		+ math.abs(n:Dot(bbCF.LookVector)) * size.Z)

	local ax, ay, az = math.abs(n.X), math.abs(n.Y), math.abs(n.Z)
	local keep = "Z"
	if ay >= ax and ay >= az then keep = "Y" elseif ax >= az then keep = "X" end
	local center = Grid.Snap(hit.Position + n * half, keep)

	local pivot = CFrame.new(center - bbCF.Position) * rotation
	ghost:PivotTo(pivot)
	lastPivot = pivot
end

local function clearGhost()
	if ghost then
		ghost:Destroy()
		ghost = nil
	end
	lastPivot = nil
end

local function makeGhost()
	clearGhost()
	if not chosen then return end
	local copy = chosen:Clone()
	if not copy then
		Tools.Say(chosen.Name .. " has Archivable off and cannot be copied", true)
		return
	end
	yaw = 0
	baseRotation = chosen:GetPivot() - chosen:GetPivot().Position
	ghost = copy
	ghost.Name = "__GlacierPropPreview"
	ghost.Archivable = false
	ghostify(ghost)
	ghost.Parent = workspace.CurrentCamera
	params.FilterDescendantsInstances = { workspace.CurrentCamera }
	update()
end

local function place()
	if not (chosen and lastPivot) then return end
	local template, pivot = chosen, lastPivot
	local ok, err = History.Record("Place " .. template.Name, function()
		local copy = template:Clone()
		copy:PivotTo(pivot)
		copy.Parent = Maps.PropParent()
	end)
	if not ok then Tools.Say(err, true) end
end

-- Choose a prop and switch to placing it; choosing the same one again stops.
function Props.Choose(template)
	if chosen == template and Tools.Current() == "Prop" then
		Tools.Set("Select")
		return
	end
	chosen = template
	Props.Changed:Fire()
	if Tools.Current() == "Prop" then makeGhost() else Tools.Set("Prop") end
end

function Props.Enable(m)
	mouse = m
	table.insert(conns, m.Move:Connect(update))
	table.insert(conns, m.Button1Down:Connect(place))
	table.insert(conns, Grid.Changed.Event:Connect(update))
	makeGhost()
	if not chosen then Tools.Say("Choose a prop from the list") end
end

function Props.Disable()
	for _, c in ipairs(conns) do c:Disconnect() end
	conns = {}
	mouse = nil
	clearGhost()
end

function Props.OnKey(input)
	if input.KeyCode ~= Enum.KeyCode.R then return end
	local back = UserInputService:IsKeyDown(Enum.KeyCode.LeftShift)
		or UserInputService:IsKeyDown(Enum.KeyCode.RightShift)
	yaw = (yaw + (back and -Grid.angle or Grid.angle)) % 360
	update()
end

return Props
