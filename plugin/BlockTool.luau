-- ModuleScript: BlockTool
--
-- Hammer's block tool. Press on any surface -- or empty space, which is the
-- ground plane at y = 0 -- and drag out a footprint on the grid; release and
-- the brush is made, rising `Block.height` off that surface in the current
-- material and colour. On a wall it sticks out of the wall; on a ceiling it
-- hangs down. A grid is drawn on whatever surface the cursor is over.
--
-- Draw a slab for a foundation, a tall thin one for a wall, a big one and
-- Make Hollow for a room. Esc drops a block mid-drag.

local CollectionService = game:GetService("CollectionService")
local Selection = game:GetService("Selection")

local Grid = require(script.Parent.Grid)
local History = require(script.Parent.History)
local Tools = require(script.Parent.Tools)
local Palette = require(script.Parent.Palette)
local Maps = require(script.Parent.Maps)
local Overlay = require(script.Parent.Overlay)
local Selected = require(script.Parent.Selected)

local Block = { Name = "Block" }

Block.SHAPES = { "Block", "Wedge", "Cylinder" }
Block.shape = "Block"
Block.height = 8
Block.Changed = Instance.new("BindableEvent")

local mouse = nil
local conns = {}
local preview, previewShape = nil, nil
local draw = nil

local params = RaycastParams.new()
params.FilterType = Enum.RaycastFilterType.Exclude

local X, Y, Z = Vector3.new(1, 0, 0), Vector3.new(0, 1, 0), Vector3.new(0, 0, 1)

local function absolute(v)
	return Vector3.new(math.abs(v.X), math.abs(v.Y), math.abs(v.Z))
end

-- The two world axes lying in a surface that faces along `n`.
local function tangents(n)
	if math.abs(n.Y) > 0.5 then return X, Z end
	if math.abs(n.X) > 0.5 then return Z, Y end
	return X, Y
end

local function rayPlane(ray, point, normal)
	local denom = ray.Direction:Dot(normal)
	if math.abs(denom) < 1e-6 then return nil end
	local t = (point - ray.Origin):Dot(normal) / denom
	if t < 0 then return nil end
	return ray.Origin + ray.Direction * t
end

-- Under the cursor: a point and which world axis the surface faces along.
local function surface()
	local ray = mouse.UnitRay
	params.FilterDescendantsInstances = { workspace.CurrentCamera }
	local hit = workspace:Raycast(ray.Origin, ray.Direction * 4096, params)
	if hit then return hit.Position, Selected.Dominant(hit.Normal) end
	local p = rayPlane(ray, Vector3.zero, Y)
	if p then return p, Y end
	return nil, nil
end

local function onGrid(p, n, u, v)
	return u * Grid.Round(p:Dot(u)) + v * Grid.Round(p:Dot(v)) + n * p:Dot(n)
end

-- The box from the press corner to (bu, bv), rising off the surface.
local function boxFor(d, bu, bv)
	local step = Grid.Step()
	local least = step > 0 and step or 0.5
	local u0, u1 = math.min(d.au, bu), math.max(d.au, bu)
	local v0, v1 = math.min(d.av, bv), math.max(d.av, bv)
	if u1 - u0 < least then u1 = u0 + least end
	if v1 - v0 < least then v1 = v0 + least end
	local h = math.max(Block.height, 0.05)
	-- n * (level + h/2): n is a signed axis and level is the surface's
	-- coordinate along it, so this is the right world coordinate whichever
	-- way the surface faces.
	local center = d.u * ((u0 + u1) / 2) + d.v * ((v0 + v1) / 2) + d.n * (d.level + h / 2)
	local size = absolute(d.u) * (u1 - u0) + absolute(d.v) * (v1 - v0) + absolute(d.n) * h
	return center, size
end

local function makePart(shape)
	local part
	if shape == "Wedge" then
		part = Instance.new("WedgePart")
		-- A wedge is collided with as a box twice its solid unless it is a
		-- clip brush (ClipBrush, MapTags "slope"), so every wedge drawn here
		-- is one. Untag it in the Tags section for a wedge that should not be.
		CollectionService:AddTag(part, "slope")
	else
		part = Instance.new("Part")
		if shape == "Cylinder" then part.Shape = Enum.PartType.Cylinder end
	end
	part.Anchored = true
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	return part
end

-- A cylinder's axis is its X: laid along the surface normal, as wide as the
-- narrower side of what was drawn.
local function fit(part, shape, center, size, n)
	if shape ~= "Cylinder" then
		part.Size = size
		part.CFrame = CFrame.new(center)
		return
	end
	local a = absolute(n)
	local length = size:Dot(a)
	local sides = {}
	if a.X == 0 then table.insert(sides, size.X) end
	if a.Y == 0 then table.insert(sides, size.Y) end
	if a.Z == 0 then table.insert(sides, size.Z) end
	local width = math.min(sides[1], sides[2])
	part.Size = Vector3.new(length, width, width)
	local turn = CFrame.new()
	if a.Y > 0.5 then
		turn = CFrame.Angles(0, 0, math.pi / 2)
	elseif a.Z > 0.5 then
		turn = CFrame.Angles(0, math.pi / 2, 0)
	end
	part.CFrame = CFrame.new(center) * turn
end

local function clearPreview()
	if preview then
		preview:Destroy()
		preview, previewShape = nil, nil
	end
end

local function showPreview(center, size, n)
	if preview and previewShape ~= Block.shape then clearPreview() end
	if not preview then
		preview = makePart(Block.shape)
		previewShape = Block.shape
		preview.Name = "__GlacierBrushPreview"
		Palette.ApplyTo(preview)
		preview.Transparency = 0.45
		preview.CanCollide = false
		preview.CanQuery = false
		preview.CanTouch = false
		preview.Locked = true
		preview.Archivable = false
		preview.Parent = workspace.CurrentCamera
	end
	fit(preview, Block.shape, center, size, n)
end

local function onMove()
	if not mouse then return end
	if draw then
		local q = rayPlane(mouse.UnitRay, draw.point, draw.n)
		if not q then return end
		local bu, bv = Grid.Round(q:Dot(draw.u)), Grid.Round(q:Dot(draw.v))
		draw.center, draw.size = boxFor(draw, bu, bv)
		showPreview(draw.center, draw.size, draw.n)
		Overlay.ShowGrid(onGrid(q, draw.n, draw.u, draw.v), draw.n, draw.u, draw.v, Grid.size)
		local s = draw.size
		Tools.Say(("%s x %s x %s"):format(Grid.Label(s.X), Grid.Label(s.Y), Grid.Label(s.Z)))
		return
	end
	local p, n = surface()
	if not p then
		Overlay.HideGrid()
		return
	end
	local u, v = tangents(n)
	Overlay.ShowGrid(onGrid(p, n, u, v), n, u, v, Grid.size)
end

local function onDown()
	local p, n = surface()
	if not p then return end
	local u, v = tangents(n)
	draw = {
		n = n, u = u, v = v, point = p, level = p:Dot(n),
		au = Grid.Round(p:Dot(u)), av = Grid.Round(p:Dot(v)),
	}
	onMove()
end

local function onUp()
	local d = draw
	draw = nil
	clearPreview()
	if not (d and d.center) then return end

	local part
	local ok, err = History.Record("Draw " .. Block.shape, function()
		part = makePart(Block.shape)
		part.Name = Block.shape
		Palette.ApplyTo(part)
		fit(part, Block.shape, d.center, d.size, d.n)
		part.Parent = Maps.GeometryParent()
	end)
	if ok and part then
		Selection:Set({ part })
		Tools.Say(("Drew a %s"):format(string.lower(Block.shape)))
	else
		Tools.Say(err, true)
	end
end

function Block.SetShape(shape)
	Block.shape = shape
	Block.Changed:Fire()
end

function Block.SetHeight(h)
	h = tonumber(h)
	if not h or h <= 0 then return false, "height must be a number above 0" end
	Block.height = h
	Block.Changed:Fire()
	return true
end

function Block.Enable(m)
	mouse = m
	table.insert(conns, m.Move:Connect(onMove))
	table.insert(conns, m.Button1Down:Connect(onDown))
	table.insert(conns, m.Button1Up:Connect(onUp))
	table.insert(conns, Grid.Changed.Event:Connect(onMove))
	onMove()
end

function Block.Disable()
	for _, c in ipairs(conns) do c:Disconnect() end
	conns = {}
	mouse = nil
	draw = nil
	clearPreview()
	Overlay.HideGrid()
end

function Block.Cancel()
	if not draw then return false end
	draw = nil
	clearPreview()
	Tools.Say("Cancelled")
	return true
end

return Block
