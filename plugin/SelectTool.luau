-- ModuleScript: SelectTool
--
-- Click to select, Shift (or Ctrl) to add or remove, Alt to take the whole
-- group a part is in. Handles on the selection, three modes:
--
--   Move    drag an arrow; moves in whole grid steps
--   Resize  drag a face; that face lands on the grid, the opposite one stays
--   Rotate  drag a ring; turns in Grid.angle steps
--
-- One part gets handles along its own axes and can be resized. Several, or a
-- model, get world-axis handles on the box around them -- moved and rotated
-- together, not resized. Alt+arrows and Alt+PageUp/PageDown nudge.

local CoreGui = game:GetService("CoreGui")
local Selection = game:GetService("Selection")
local UserInputService = game:GetService("UserInputService")

local Grid = require(script.Parent.Grid)
local History = require(script.Parent.History)
local Tools = require(script.Parent.Tools)
local Maps = require(script.Parent.Maps)
local Brushes = require(script.Parent.Brushes)
local Selected = require(script.Parent.Selected)

local Select = { Name = "Select" }

Select.MODES = { "Move", "Resize", "Rotate" }
Select.mode = "Move"
Select.Changed = Instance.new("BindableEvent")

local COLOR = Color3.fromRGB(255, 170, 60)

local mouse = nil
local conns = {}
local handleConns = {}
local handles, proxy = nil, nil
local hovering = false
local drag = nil
local generation = 0

local function keyDown(a, b)
	return UserInputService:IsKeyDown(a) or UserInputService:IsKeyDown(b)
end

-- A stand-in part for a group: Handles need a part to sit on, and a group has
-- none of its own. Lives under the camera, never saved.
local function proxyFor(items)
	if not proxy then
		proxy = Instance.new("Part")
		proxy.Name = "__GlacierSelection"
		proxy.Anchored = true
		proxy.CanCollide = false
		proxy.CanQuery = false
		proxy.CanTouch = false
		proxy.Transparency = 1
		proxy.Locked = true
		proxy.Archivable = false
		proxy.Parent = workspace.CurrentCamera
	end
	local cf, size = Selected.Bounds(items)
	proxy.Size = Vector3.new(math.max(size.X, 0.05), math.max(size.Y, 0.05), math.max(size.Z, 0.05))
	proxy.CFrame = cf
	return proxy
end

local function clearHandles()
	for _, c in ipairs(handleConns) do c:Disconnect() end
	handleConns = {}
	if handles then
		handles:Destroy()
		handles = nil
	end
	hovering = false
end

local buildHandles

local function beginDrag(kind, items, adornee)
	local entries = {}
	for _, inst in ipairs(items) do
		local entry = { inst = inst, pivot = inst:GetPivot() }
		if inst:IsA("BasePart") then
			entry.cf = inst.CFrame
			entry.size = inst.Size
		end
		table.insert(entries, entry)
	end
	local label = #items == 1 and items[1].Name or (#items .. " objects")
	drag = {
		kind = kind,
		items = entries,
		frame = adornee.CFrame,
		group = adornee == proxy,
		recording = History.Begin(kind .. " " .. label),
	}
end

local function moveBy(face, distance)
	if not drag then return end
	local d = Grid.Round(distance)
	local offset = drag.frame:VectorToWorldSpace(Vector3.FromNormalId(face)) * d
	for _, e in ipairs(drag.items) do
		e.inst:PivotTo(e.pivot + offset)
	end
	if drag.group and proxy then proxy.CFrame = drag.frame + offset end
	Tools.Say(("Move %s"):format(Grid.Label(d)))
end

-- The dragged face lands on the grid: the new length along that axis is
-- rounded, and the part shifts by half the change so the far face stays put.
local function resizeBy(face, distance)
	if not drag then return end
	local e = drag.items[1]
	local part = e.inst
	local n = Vector3.FromNormalId(face)
	local axis = Vector3.new(math.abs(n.X), math.abs(n.Y), math.abs(n.Z))
	local step = Grid.Step()
	local along = e.size:Dot(axis)
	local length = math.max(step > 0 and step or 0.05, Grid.Round(along + distance))
	local grow = length - along
	part.Size = e.size + axis * grow
	part.CFrame = e.cf * CFrame.new(n * (grow / 2))
	Tools.Say(("%s x %s x %s"):format(Grid.Label(part.Size.X), Grid.Label(part.Size.Y), Grid.Label(part.Size.Z)))
end

local function rotateBy(axis, angle)
	if not drag then return end
	local a = angle
	if Grid.snap then
		local step = math.rad(Grid.angle)
		a = math.floor(angle / step + 0.5) * step
	end
	local worldAxis = drag.frame:VectorToWorldSpace(Vector3.FromAxis(axis))
	local c = drag.frame.Position
	local about = CFrame.new(c) * CFrame.fromAxisAngle(worldAxis, a) * CFrame.new(-c)
	for _, e in ipairs(drag.items) do
		e.inst:PivotTo(about * e.pivot)
	end
	if drag.group and proxy then proxy.CFrame = about * drag.frame end
	Tools.Say(("Rotate %d deg"):format(math.floor(math.deg(a) + 0.5)))
end

local function endDrag()
	if not drag then return end
	History.Finish(drag.recording)
	drag = nil
	-- Deferred: this can be running inside the handles' own event.
	task.defer(function() buildHandles() end)
end

local function hookHover(h)
	table.insert(handleConns, h.MouseEnter:Connect(function() hovering = true end))
	table.insert(handleConns, h.MouseLeave:Connect(function() hovering = false end))
end

buildHandles = function()
	clearHandles()
	if not mouse then return end

	local items = Selected.Items()
	if #items == 0 then return end
	local single = nil
	if #items == 1 and items[1]:IsA("BasePart") then single = items[1] end
	local adornee = single or proxyFor(items)

	if Select.mode == "Rotate" then
		handles = Instance.new("ArcHandles")
		handles.Adornee = adornee
		handles.Parent = CoreGui
		hookHover(handles)
		table.insert(handleConns, handles.MouseButton1Down:Connect(function()
			beginDrag("Rotate", items, adornee)
		end))
		table.insert(handleConns, handles.MouseDrag:Connect(rotateBy))
		table.insert(handleConns, handles.MouseButton1Up:Connect(endDrag))
		return
	end

	if Select.mode == "Resize" and not single then
		Tools.Say("Resize works on one part at a time -- Move and Rotate work on groups.")
		return
	end

	handles = Instance.new("Handles")
	if Select.mode == "Resize" then
		handles.Style = Enum.HandlesStyle.Resize
	else
		handles.Style = Enum.HandlesStyle.Movement
	end
	handles.Color3 = COLOR
	handles.Adornee = adornee
	handles.Parent = CoreGui
	hookHover(handles)
	table.insert(handleConns, handles.MouseButton1Down:Connect(function()
		beginDrag(Select.mode, items, adornee)
	end))
	table.insert(handleConns, handles.MouseDrag:Connect(function(face, distance)
		if Select.mode == "Resize" then resizeBy(face, distance) else moveBy(face, distance) end
	end))
	table.insert(handleConns, handles.MouseButton1Up:Connect(endDrag))
end

local function pick()
	-- A press on a handle is a drag, not a click on whatever is behind it.
	if hovering or drag then return end

	local target = mouse.Target
	if target and (target.Locked or target:IsA("Terrain")) then target = nil end
	local adding = keyDown(Enum.KeyCode.LeftShift, Enum.KeyCode.RightShift)
		or keyDown(Enum.KeyCode.LeftControl, Enum.KeyCode.RightControl)

	if not target then
		if not adding then Selection:Set({}) end
		return
	end

	local choice = target
	if keyDown(Enum.KeyCode.LeftAlt, Enum.KeyCode.RightAlt) then
		-- The group it belongs to -- but never the whole map.
		local model = target:FindFirstAncestorOfClass("Model")
		if model and model ~= Maps.Current() then choice = model end
	end

	if adding then
		local current = Selection:Get()
		local found = nil
		for i, inst in ipairs(current) do
			if inst == choice then found = i end
		end
		if found then table.remove(current, found) else table.insert(current, choice) end
		Selection:Set(current)
	else
		Selection:Set({ choice })
	end
end

function Select.SetMode(mode)
	Select.mode = mode
	buildHandles()
	Select.Changed:Fire()
end

function Select.Enable(m)
	mouse = m
	generation = generation + 1
	local mine = generation

	table.insert(conns, m.Button1Down:Connect(pick))
	-- Backup for a release off the handle, which the handle may not report.
	table.insert(conns, m.Button1Up:Connect(endDrag))
	table.insert(conns, Selection.SelectionChanged:Connect(function()
		if not drag then buildHandles() end
	end))
	buildHandles()

	-- The box around a group goes stale if something else moves the group --
	-- Studio's own tools, an undo -- so it is re-fitted while idle.
	task.spawn(function()
		while generation == mine do
			task.wait(0.25)
			if generation == mine and not drag and handles and handles.Adornee == proxy then
				local items = Selected.Items()
				if #items > 0 then proxyFor(items) end
			end
		end
	end)
end

function Select.Disable()
	generation = generation + 1
	for _, c in ipairs(conns) do c:Disconnect() end
	conns = {}
	mouse = nil
	if drag then
		History.Finish(drag.recording)
		drag = nil
	end
	clearHandles()
	if proxy then
		proxy:Destroy()
		proxy = nil
	end
end

function Select.OnKey(input)
	if not keyDown(Enum.KeyCode.LeftAlt, Enum.KeyCode.RightAlt) then return end
	local which = ({
		[Enum.KeyCode.Up] = "forward",
		[Enum.KeyCode.Down] = "back",
		[Enum.KeyCode.Left] = "left",
		[Enum.KeyCode.Right] = "right",
		[Enum.KeyCode.PageUp] = "up",
		[Enum.KeyCode.PageDown] = "down",
	})[input.KeyCode]
	if which then
		local ok, err = Brushes.NudgeView(which)
		if not ok then Tools.Say(err, true) end
	end
end

return Select
