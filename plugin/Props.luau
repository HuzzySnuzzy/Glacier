-- ModuleScript: Props
--
-- Placing props from ServerStorage.Props. Pick one and a see-through copy
-- follows the mouse: it sits ON whatever surface is under the cursor -- floor,
-- wall or ceiling -- snapped to the grid along that surface, and keeps the
-- prop's own rotation with your yaw on top. Click places a real copy.
--
-- The preview lives under the camera with Archivable off, so it is never
-- saved, never copied into a play session, and never selectable.

local ServerStorage = game:GetService("ServerStorage")
local UserInputService = game:GetService("UserInputService")
local CollectionService = game:GetService("CollectionService")

local History = require(script.Parent.History)
local Maps = require(script.Parent.Maps)

local Props = {}

Props.GRIDS = { 0, 1, 2, 4, 8 }   -- studs; 0 is off
Props.STEPS = { 15, 45, 90 }      -- degrees per R
Props.grid = 2
Props.step = 45

-- Fires when placement starts or stops, so the panel can show which prop is live.
Props.Changed = Instance.new("BindableEvent")

local plugin, mouse
local active, ghost = nil, nil
local baseRotation = CFrame.new()
local yaw = 0
local lastPivot = nil
local conns = {}

local params = RaycastParams.new()
params.FilterType = Enum.RaycastFilterType.Exclude

function Props.Init(p)
	plugin = p
	mouse = p:GetMouse()
end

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

function Props.Active()
	return active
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

local function snap(v, grid, keep)
	if grid <= 0 then return v end
	local function s(x) return math.floor(x / grid + 0.5) * grid end
	return Vector3.new(
		keep == "X" and v.X or s(v.X),
		keep == "Y" and v.Y or s(v.Y),
		keep == "Z" and v.Z or s(v.Z))
end

local function update()
	if not ghost then return end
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

	-- Snap along the surface, never off it.
	local ax, ay, az = math.abs(n.X), math.abs(n.Y), math.abs(n.Z)
	local keep = (ay >= ax and ay >= az) and "Y" or ((ax >= az) and "X" or "Z")
	local center = snap(hit.Position + n * half, Props.grid, keep)

	local pivot = CFrame.new(center - bbCF.Position) * rotation
	ghost:PivotTo(pivot)
	lastPivot = pivot
end

local function place()
	if not (active and lastPivot) then return end
	local template, pivot = active, lastPivot
	History.Record("Place " .. template.Name, function()
		local copy = template:Clone()
		copy:PivotTo(pivot)
		copy.Parent = Maps.PropParent()
	end)
end

function Props.Stop()
	-- Disconnected first: Deactivate below fires Deactivation, which would
	-- otherwise call straight back into here.
	for _, conn in ipairs(conns) do conn:Disconnect() end
	table.clear(conns)

	if ghost then
		ghost:Destroy()
		ghost = nil
	end

	local was = active
	active, lastPivot = nil, nil
	if was then
		if plugin:IsActivated() then plugin:Deactivate() end
		Props.Changed:Fire()
	end
end

function Props.Start(template)
	Props.Stop()

	local preview = template:Clone()
	if not preview then
		warn("[Glacier Map Tools] " .. template.Name .. " has Archivable off and cannot be copied")
		return
	end

	active = template
	yaw = 0
	baseRotation = template:GetPivot().Rotation

	ghost = preview
	ghost.Name = "__GlacierPropPreview"
	ghost.Archivable = false
	ghostify(ghost)
	ghost.Parent = workspace.CurrentCamera
	params.FilterDescendantsInstances = { ghost }

	plugin:Activate(true)
	table.insert(conns, mouse.Move:Connect(update))
	table.insert(conns, mouse.Button1Down:Connect(place))
	table.insert(conns, plugin.Deactivation:Connect(Props.Stop))
	table.insert(conns, UserInputService.InputBegan:Connect(function(input, processed)
		if processed then return end
		if input.KeyCode == Enum.KeyCode.R then
			local back = UserInputService:IsKeyDown(Enum.KeyCode.LeftShift)
				or UserInputService:IsKeyDown(Enum.KeyCode.RightShift)
			yaw = (yaw + (back and -Props.step or Props.step)) % 360
			update()
		elseif input.KeyCode == Enum.KeyCode.Escape then
			Props.Stop()
		end
	end))

	update()
	Props.Changed:Fire()
end

local function cycle(list, current)
	for i, value in ipairs(list) do
		if value == current then return list[i % #list + 1] end
	end
	return list[1]
end

function Props.CycleGrid()
	Props.grid = cycle(Props.GRIDS, Props.grid)
	update()
end

function Props.CycleStep()
	Props.step = cycle(Props.STEPS, Props.step)
end

return Props
