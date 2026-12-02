-- ModuleScript: Brushes
--
-- Operations on the selection, each one undo step: nudge, duplicate, rotate,
-- snap to grid, delete, and Hammer's Make Hollow -- which turns a block into
-- a room. Draw a block the size of the building, hollow it, and the walls,
-- floor and ceiling are there to cut doors into.

local Selection = game:GetService("Selection")
local CollectionService = game:GetService("CollectionService")

local Grid = require(script.Parent.Grid)
local History = require(script.Parent.History)
local Selected = require(script.Parent.Selected)

local Brushes = {}

local function nothing(what)
	return false, "select something to " .. what
end

-- One grid step along a world direction. With snapping off, still one grid
-- size: a nudge needs a distance.
function Brushes.Nudge(direction)
	local items = Selected.Items()
	if #items == 0 then return nothing("move") end
	local offset = direction * Grid.size
	return History.Record("Nudge", function()
		for _, inst in ipairs(items) do
			inst:PivotTo(inst:GetPivot() + offset)
		end
	end)
end

-- Arrow-key nudges are relative to the view, like Hammer's 2D views: "forward"
-- is whichever world axis the camera is looking most along.
function Brushes.NudgeView(which)
	local cam = workspace.CurrentCamera.CFrame
	local look = Vector3.new(cam.LookVector.X, 0, cam.LookVector.Z)
	local right = Vector3.new(cam.RightVector.X, 0, cam.RightVector.Z)
	local forward = Selected.Dominant(look)
	local side = Selected.Dominant(right)
	local directions = {
		forward = forward, back = -forward,
		right = side, left = -side,
		up = Vector3.new(0, 1, 0), down = Vector3.new(0, -1, 0),
	}
	return Brushes.Nudge(directions[which])
end

-- In place, and the copies selected, so the next nudge moves them off.
function Brushes.Duplicate()
	local items = Selected.Items()
	if #items == 0 then return nothing("duplicate") end
	local copies = {}
	local ok, err = History.Record("Duplicate", function()
		for _, inst in ipairs(items) do
			local copy = inst:Clone()
			if copy then
				copy.Parent = inst.Parent
				table.insert(copies, copy)
			end
		end
	end)
	if ok then Selection:Set(copies) end
	return ok, err
end

-- Turned about the vertical through the middle of the whole selection.
function Brushes.Rotate(degrees)
	local items = Selected.Items()
	if #items == 0 then return nothing("rotate") end
	local center = Selected.Bounds(items).Position
	local about = CFrame.new(center) * CFrame.Angles(0, math.rad(degrees), 0) * CFrame.new(-center)
	return History.Record("Rotate", function()
		for _, inst in ipairs(items) do
			inst:PivotTo(about * inst:GetPivot())
		end
	end)
end

-- Parented to nil rather than destroyed, which is what Studio's own Delete
-- does and what keeps it undoable.
function Brushes.Delete()
	local items = Selected.Items()
	if #items == 0 then return nothing("delete") end
	local ok, err = History.Record("Delete", function()
		for _, inst in ipairs(items) do inst.Parent = nil end
	end)
	if ok then Selection:Set({}) end
	return ok, err
end

local function axisAligned(cf)
	for _, v in ipairs({ cf.RightVector, cf.UpVector, cf.LookVector }) do
		if math.max(math.abs(v.X), math.abs(v.Y), math.abs(v.Z)) < 0.999 then return false end
	end
	return true
end

local function absolute(v)
	return Vector3.new(math.abs(v.X), math.abs(v.Y), math.abs(v.Z))
end

-- Back onto the grid. A part that is square to the world gets its size made a
-- whole number of steps and its CORNER put on the grid, so its faces land on
-- grid lines -- snapping the centre would leave an odd-sized part with every
-- face half a step off. Anything else has its pivot snapped.
function Brushes.SnapToGrid()
	local items = Selected.Items()
	if #items == 0 then return nothing("snap") end
	local step = Grid.size
	return History.Record("Snap to grid", function()
		for _, inst in ipairs(items) do
			if inst:IsA("BasePart") and axisAligned(inst.CFrame) then
				local s = inst.Size
				local size = Vector3.new(
					math.max(step, Grid.Round(s.X, step)),
					math.max(step, Grid.Round(s.Y, step)),
					math.max(step, Grid.Round(s.Z, step)))
				local rotation = inst.CFrame - inst.CFrame.Position
				local extent = absolute(rotation:VectorToWorldSpace(size))
				local corner = inst.Position - extent / 2
				corner = Vector3.new(Grid.Round(corner.X, step), Grid.Round(corner.Y, step), Grid.Round(corner.Z, step))
				inst.Size = size
				inst.CFrame = CFrame.new(corner + extent / 2) * rotation
			else
				local pivot = inst:GetPivot()
				local p = pivot.Position
				local snapped = Vector3.new(Grid.Round(p.X, step), Grid.Round(p.Y, step), Grid.Round(p.Z, step))
				inst:PivotTo(pivot + (snapped - p))
			end
		end
	end)
end

-- MAKE HOLLOW. Each selected block becomes a Model of six walls `thickness`
-- thick, inside the block's own bounds, keeping its material and colour. The
-- walls are oriented with the block, so a rotated block makes a rotated room.
function Brushes.Hollow(thickness)
	thickness = thickness or Grid.size
	local blocks = {}
	for _, inst in ipairs(Selected.Items()) do
		if inst:IsA("Part") and inst.Shape == Enum.PartType.Block then
			table.insert(blocks, inst)
		end
	end
	if #blocks == 0 then return false, "Make Hollow works on block parts -- select one" end
	for _, block in ipairs(blocks) do
		local s = block.Size
		if math.min(s.X, s.Y, s.Z) <= thickness * 2 then
			return false, ("%s is too thin to hollow with %s-stud walls"):format(block.Name, Grid.Label(thickness))
		end
	end

	local rooms = {}
	local ok, err = History.Record("Make hollow", function()
		for _, block in ipairs(blocks) do
			local s, t = block.Size, thickness
			local room = Instance.new("Model")
			room.Name = block.Name
			local walls = {
				{ "Floor", Vector3.new(s.X, t, s.Z), Vector3.new(0, -(s.Y - t) / 2, 0) },
				{ "Ceiling", Vector3.new(s.X, t, s.Z), Vector3.new(0, (s.Y - t) / 2, 0) },
				{ "WallLeft", Vector3.new(t, s.Y - 2 * t, s.Z), Vector3.new(-(s.X - t) / 2, 0, 0) },
				{ "WallRight", Vector3.new(t, s.Y - 2 * t, s.Z), Vector3.new((s.X - t) / 2, 0, 0) },
				{ "WallFront", Vector3.new(s.X - 2 * t, s.Y - 2 * t, t), Vector3.new(0, 0, -(s.Z - t) / 2) },
				{ "WallBack", Vector3.new(s.X - 2 * t, s.Y - 2 * t, t), Vector3.new(0, 0, (s.Z - t) / 2) },
			}
			for _, w in ipairs(walls) do
				local wall = block:Clone()
				wall:ClearAllChildren()
				-- A hollowed spawn should not become six spawns.
				for _, tag in ipairs(CollectionService:GetTags(wall)) do
					CollectionService:RemoveTag(wall, tag)
				end
				wall.Name = w[1]
				wall.Size = w[2]
				wall.CFrame = block.CFrame * CFrame.new(w[3])
				wall.Parent = room
			end
			room.Parent = block.Parent
			block.Parent = nil
			table.insert(rooms, room)
		end
	end)
	if ok then Selection:Set(rooms) end
	return ok, err
end

return Brushes
