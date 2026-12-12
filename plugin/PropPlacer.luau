-- ModuleScript: PropPlacer
-- PROPS FROM PACKS (the Props tab): every pack's Assets/Props, browsed like
-- shelves -- its folders (Props/Warehouse, Props/Warehouse/Shelving...) are
-- buttons to go into, its Models and parts are the things on them, and
-- whatever the mouse is over is shown big in the preview. Pick one and
-- click the world to put copies of it down:
--
--   * standing on whatever the mouse is over, its lowest point on it
--   * on a grid (0.5, 1, 2, 4 studs, or none) across the floor
--   * R turns it by the turn step (90, 45 or 15 degrees), T back
--   * as many as you click; Stop placing (or another tool) ends it
--
-- COLLISION: the game's movement walks on boxes, not meshes. So by default
-- each mesh (a MeshPart, a union) in what is put down gets an invisible box
-- of its outline to be walked on -- a part named PlayerClip with the
-- attribute PlayerClip, which rounds go straight through (BulletPath) -- and
-- the mesh itself stops colliding (rounds and +use still hit it). A prop
-- with its own boxes (parts named PlayerClip, Collision or Hull, or with the
-- attribute) keeps those instead. A lone mesh is put in a Model with its
-- box, so they move together. "Add boxes to selected" does the same to
-- what is already in the map.
--
-- Each one put down is one Ctrl+Z. It goes into the folder selected in the
-- workspace, else the map being edited (its Props folder, if it has one),
-- else the workspace -- with the attribute PropAsset saying where it came
-- from (Pack/Props/Warehouse/Crate).

local Selection = game:GetService("Selection")
local RunService = game:GetService("RunService")

local UI = require(script.Parent.UI)
local History = require(script.Parent.History)
local Packs = require(script.Parent.Packs)
local Maps = require(script.Parent.Maps)
local PropEditor = require(script.Parent.PropEditor)

local PropPlacer = {}

local plugin
local GRIDS = { 0, 0.5, 1, 2, 4 }
local STEPS = { 90, 45, 15 }

local state = {
	pack = nil,      -- one pack's props only; nil: every pack's
	path = {},       -- folder names below Props
	picked = nil,    -- the thing to put down
	grid = 1,
	step = 90,
	anchor = true,
	stamp = false,       -- false: one put down, then selected; true: keep putting them down
	collision = "box",   -- "box": boxes for meshes; "mesh": as it is; "none"
}
local placing = nil  -- { folder, ghost, conns, yaw, template }

function PropPlacer.Init(p)
	plugin = p
end

--=====================================================================
-- THE SHELVES
--=====================================================================

-- Each pack's Assets/Props: { pack, folder }.
local function shelves()
	local out = {}
	for _, pack in ipairs(Packs.List()) do
		local assets = pack:FindFirstChild("Assets")
		local props = assets and assets:FindFirstChild("Props")
		if props and (state.pack == nil or state.pack == pack.Name) then
			table.insert(out, { pack = pack.Name, folder = props })
		end
	end
	return out
end

local function isThing(inst)
	return inst:IsA("Model") or inst:IsA("BasePart")
end

local function countIn(folder)
	local n = 0
	for _, c in ipairs(folder:GetChildren()) do
		if c:IsA("Folder") then
			n = n + countIn(c)
		elseif isThing(c) then
			n = n + 1
		end
	end
	return n
end

-- What is at the current path, every shelf merged: its folders (by name,
-- with how many things each holds) and its things ({ inst, pack }).
local function contents()
	local subs, counts, things = {}, {}, {}
	for _, shelf in ipairs(shelves()) do
		local at = shelf.folder
		for _, name in ipairs(state.path) do
			local nextAt = at and at:FindFirstChild(name)
			at = (nextAt and nextAt:IsA("Folder")) and nextAt or nil
		end
		if at then
			for _, c in ipairs(at:GetChildren()) do
				if c:IsA("Folder") then
					if counts[c.Name] == nil then
						counts[c.Name] = 0
						table.insert(subs, c.Name)
					end
					counts[c.Name] = counts[c.Name] + countIn(c)
				elseif isThing(c) then
					table.insert(things, { inst = c, pack = shelf.pack })
				end
			end
		end
	end
	table.sort(subs)
	table.sort(things, function(a, b)
		if a.inst.Name ~= b.inst.Name then return a.inst.Name < b.inst.Name end
		return a.pack < b.pack
	end)
	return subs, counts, things
end

-- "Pack/Props/Warehouse/Crate": where a thing came from.
local function assetPath(inst)
	local names = {}
	local at = inst
	while at and at.Parent do
		table.insert(names, 1, at.Name)
		if at.Name == "Props" and at.Parent and at.Parent.Name == "Assets" then
			local pack = at.Parent.Parent
			if pack then table.insert(names, 1, pack.Name) end
			break
		end
		at = at.Parent
	end
	return table.concat(names, "/")
end

--=====================================================================
-- THE PREVIEW
--=====================================================================

local preview = nil   -- { gui, frame, world, cam, title, shown }

local function clean(copy)
	local all = copy:GetDescendants()
	for _, d in ipairs(all) do
		if d:IsA("Script") or d:IsA("LocalScript") or d:IsA("ModuleScript") or d:IsA("Sound") then
			d:Destroy()
		end
	end
end

-- THE PREVIEW sits in the bottom right of the 3D view, over the scene --
-- where it stays in sight however far down the list is scrolled -- while
-- the Props tab is open.
local function ensurePreview()
	if preview and preview.gui.Parent then return end
	local gui = Instance.new("ScreenGui")
	gui.Name = "GlacierPropPreview"
	gui.Archivable = false
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.DisplayOrder = 50
	local holder = Instance.new("Frame")
	holder.AnchorPoint = Vector2.new(1, 1)
	holder.Position = UDim2.new(1, -14, 1, -14)
	holder.Size = UDim2.fromOffset(300, 270)
	holder.BackgroundColor3 = Color3.fromRGB(28, 31, 38)
	holder.BackgroundTransparency = 0.05
	holder.BorderSizePixel = 0
	holder.Parent = gui
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 6)
	corner.Parent = holder
	local stroke = Instance.new("UIStroke")
	stroke.Color = Color3.fromRGB(70, 76, 90)
	stroke.Parent = holder
	local title = Instance.new("TextLabel")
	title.BackgroundTransparency = 1
	title.Position = UDim2.fromOffset(10, 4)
	title.Size = UDim2.new(1, -20, 0, 22)
	title.Font = Enum.Font.GothamBold
	title.TextSize = 13
	title.TextXAlignment = Enum.TextXAlignment.Left
	title.TextTruncate = Enum.TextTruncate.AtEnd
	title.TextColor3 = Color3.fromRGB(235, 238, 245)
	title.Text = ""
	title.Parent = holder
	local frame = Instance.new("ViewportFrame")
	frame.Position = UDim2.fromOffset(6, 28)
	frame.Size = UDim2.new(1, -12, 1, -34)
	frame.BackgroundColor3 = Color3.fromRGB(40, 44, 54)
	frame.BorderSizePixel = 0
	frame.Ambient = Color3.fromRGB(150, 150, 160)
	frame.LightColor = Color3.fromRGB(255, 250, 240)
	frame.LightDirection = Vector3.new(-0.4, -1, -0.5)
	frame.Parent = holder
	local inner = Instance.new("UICorner")
	inner.CornerRadius = UDim.new(0, 4)
	inner.Parent = frame
	local world = Instance.new("WorldModel")
	world.Parent = frame
	local cam = Instance.new("Camera")
	cam.FieldOfView = 40
	cam.Parent = frame
	frame.CurrentCamera = cam
	gui.Parent = game:GetService("CoreGui")
	preview = { gui = gui, frame = frame, world = world, cam = cam, title = title, shown = false }
end

function PropPlacer.HidePreview()
	if preview and preview.gui then preview.gui:Destroy() end
	preview = nil
end

local function show(inst, note)
	if not (preview and preview.gui.Parent) then return end
	if preview.shown == inst then return end
	preview.shown = inst
	preview.world:ClearAllChildren()
	if not inst then
		preview.title.Text = note or "Props: hover over one to see it here"
		return
	end
	preview.title.Text = inst.Name .. (note and ("  --  " .. note) or "")
	local copy = inst:Clone()
	if not copy then return end
	clean(copy)
	copy:PivotTo(CFrame.new() * copy:GetPivot().Rotation)
	copy.Parent = preview.world
	-- Seen from the front, to its right and above, filling the view.
	local cf, size
	if copy:IsA("Model") then
		cf, size = copy:GetBoundingBox()
	else
		cf, size = copy.CFrame, copy.Size
	end
	local radius = math.max(size.Magnitude / 2, 0.25)
	local dist = radius / math.tan(math.rad(preview.cam.FieldOfView / 2)) * 1.1
	local dir = Vector3.new(0.9, 0.6, -1).Unit
	preview.cam.CFrame = CFrame.lookAt(cf.Position + dir * dist, cf.Position)
end

--=====================================================================
-- PUTTING THEM DOWN
--=====================================================================

--=====================================================================
-- COLLISION
--=====================================================================

local COLLISIONS = { "box", "mesh", "none" }
local COLLISION_LABEL = { box = "boxes for meshes", mesh = "the meshes' own", none = "none" }
local CLIP_NAMES = { PlayerClip = true, Collision = true, Hull = true }

local function partsIn(inst)
	local out = inst:IsA("BasePart") and { inst } or {}
	for _, d in ipairs(inst:GetDescendants()) do
		if d:IsA("BasePart") then table.insert(out, d) end
	end
	return out
end

local function isMesh(part)
	return part:IsA("MeshPart") or part:IsA("PartOperation")
end

local function clipify(part)
	part:SetAttribute("PlayerClip", true)
	game:GetService("CollectionService"):AddTag(part, "PlayerClip")   -- for the debug view
	part.Transparency = 1
	part.CanCollide = true
	part.CanTouch = false
	part.CastShadow = false
	part.Anchored = true
end

-- `inst` given collision bodies can walk on (see the top). Returns what is
-- now the prop (a Model, for a lone mesh) and how many boxes it has.
function PropPlacer.Collide(inst, mode)
	if mode == "mesh" then return inst, 0 end
	local parts = partsIn(inst)
	local own = {}
	for _, part in ipairs(parts) do
		if part:GetAttribute("PlayerClip") == true or CLIP_NAMES[part.Name] then own[part] = true end
	end
	if next(own) then
		local n = 0
		for _, part in ipairs(parts) do
			if own[part] then
				clipify(part)
				if mode == "none" then part.CanCollide = false end
				n = n + 1
			else
				part.CanCollide = false
			end
		end
		return inst, mode == "none" and 0 or n
	end
	if mode == "none" then
		for _, part in ipairs(parts) do part.CanCollide = false end
		return inst, 0
	end
	-- A box for each mesh that collided; block parts already are boxes.
	local meshes = {}
	for _, part in ipairs(parts) do
		if isMesh(part) and part.CanCollide then table.insert(meshes, part) end
	end
	if #meshes == 0 then return inst, 0 end
	local holder = inst
	if inst:IsA("BasePart") then
		holder = Instance.new("Model")
		holder.Name = inst.Name
		for name, value in pairs(inst:GetAttributes()) do holder:SetAttribute(name, value) end
		holder.Parent = inst.Parent
		inst.Parent = holder
		holder.PrimaryPart = inst
	end
	for _, mesh in ipairs(meshes) do
		local box = Instance.new("Part")
		box.Name = "PlayerClip"
		box.Size = mesh.Size
		box.CFrame = mesh.CFrame
		clipify(box)
		box.Parent = mesh.Parent == holder and holder or (mesh.Parent or holder)
		mesh.CanCollide = false
	end
	return holder, #meshes
end

-- Where its pivot is from the middle of its base (as it is stored): what
-- is put on the spot under the mouse is that middle, not the pivot -- an
-- imported mesh's pivot is often far off, where its file's origin was, and
-- by it the prop landed somewhere else entirely.
local function baseOffset(inst)
	local lo = Vector3.new(math.huge, math.huge, math.huge)
	local hi = -lo
	local parts = inst:IsA("BasePart") and { inst } or {}
	for _, d in ipairs(inst:GetDescendants()) do
		if d:IsA("BasePart") then table.insert(parts, d) end
	end
	for _, p in ipairs(parts) do
		local h = p.Size / 2
		for _, x in ipairs({ -1, 1 }) do
			for _, y in ipairs({ -1, 1 }) do
				for _, z in ipairs({ -1, 1 }) do
					local c = p.CFrame:PointToWorldSpace(Vector3.new(h.X * x, h.Y * y, h.Z * z))
					lo = Vector3.new(math.min(lo.X, c.X), math.min(lo.Y, c.Y), math.min(lo.Z, c.Z))
					hi = Vector3.new(math.max(hi.X, c.X), math.max(hi.Y, c.Y), math.max(hi.Z, c.Z))
				end
			end
		end
	end
	if lo.X == math.huge then return Vector3.zero end
	local base = Vector3.new((lo.X + hi.X) / 2, lo.Y, (lo.Z + hi.Z) / 2)
	return inst:GetPivot().Position - base
end

-- Where a new one goes: a folder selected in the workspace, the map being
-- edited (its Props folder if it has one), the workspace.
local function parentFor()
	local first = Selection:Get()[1]
	if first and first:IsA("Folder") and first:IsDescendantOf(workspace) and first.Name ~= "GlacierPropGhost" then
		return first
	end
	local map = Maps.Current()
	if map then
		local props = map:FindFirstChild("Props")
		if props and props:IsA("Folder") then return props end
		return map
	end
	return workspace
end

function PropPlacer.Placing()
	return placing ~= nil
end

-- `switching`: another prop is about to be placed. The tool is not let go
-- then: letting it go fires Deactivation a moment LATER (signals are
-- deferred), where it met the new placing's handler and stopped it at once
-- -- which is why a second prop took two clicks to pick.
function PropPlacer.Stop(switching)
	local p = placing
	if not p then return end
	placing = nil
	for _, c in ipairs(p.conns) do c:Disconnect() end
	if p.folder then p.folder:Destroy() end
	if not switching then
		pcall(function() plugin:Deactivate() end)
		if p.onStop then pcall(p.onStop) end
	end
end

function PropPlacer.Start(template, onStop, onPlaced, onError)
	PropPlacer.Stop(true)
	if not (template and template.Parent) then return false, "pick a prop first" end
	plugin:Activate(true)
	local mouse = plugin:GetMouse()

	local folder = Instance.new("Folder")
	folder.Name = "GlacierPropGhost"
	folder.Archivable = false
	local ghost = template:Clone()
	clean(ghost)
	local parts = ghost:IsA("BasePart") and { ghost } or {}
	for _, d in ipairs(ghost:GetDescendants()) do
		if d:IsA("BasePart") then table.insert(parts, d) end
	end
	for _, d in ipairs(parts) do
		d.Anchored = true
		d.CanCollide = false
		d.CanQuery = false
		d.CanTouch = false
		d.Transparency = 1 - (1 - d.Transparency) * 0.5
	end
	ghost.Parent = folder
	folder.Parent = workspace
	mouse.TargetFilter = folder

	local turn = template:GetPivot().Rotation
	local offset = baseOffset(template)
	local p = { folder = folder, ghost = ghost, conns = {}, yaw = 0, template = template, onStop = onStop }
	placing = p

	local function where()
		local hit = mouse.Hit
		if not hit then return nil end
		local pos = hit.Position
		local g = state.grid
		if g > 0 then
			pos = Vector3.new(math.floor(pos.X / g + 0.5) * g, pos.Y, math.floor(pos.Z / g + 0.5) * g)
		end
		local yaw = CFrame.Angles(0, math.rad(p.yaw), 0)
		return CFrame.new(pos + yaw:VectorToWorldSpace(offset)) * yaw * turn
	end

	table.insert(p.conns, RunService.Heartbeat:Connect(function()
		if placing ~= p then return end
		local cf = where()
		if cf then ghost:PivotTo(cf) end
	end))
	table.insert(p.conns, mouse.Button1Down:Connect(function()
		local cf = where()
		if not cf then return end
		local made
		local ok, err = History.Record("Place " .. template.Name, function()
			made = template:Clone()
			if not made then error(template.Name .. " can't be copied (its Archivable is off)", 0) end
			made:SetAttribute("PropAsset", assetPath(template))
			made:PivotTo(cf)
			-- Map props stay put: anchored, unless switched off.
			if state.anchor then
				if made:IsA("BasePart") then made.Anchored = true end
				for _, d in ipairs(made:GetDescendants()) do
					if d:IsA("BasePart") then d.Anchored = true end
				end
			end
			-- Boxes to walk on, for its meshes.
			made = PropPlacer.Collide(made, state.collision)
			made.Parent = parentFor()
		end)
		if not ok then
			if onError then pcall(onError, err) end
			return
		end
		if made and onPlaced then pcall(onPlaced, made) end
		-- One at a time: placing ends and the new one is selected, for
		-- Studio's own tools; "Keep placing" puts down another each click.
		if made and not state.stamp then
			Selection:Set({ made })
			task.defer(function()
				if placing == p then PropPlacer.Stop() end
			end)
		end
	end))
	table.insert(p.conns, mouse.KeyDown:Connect(function(key)
		if key == "r" then
			p.yaw = (p.yaw + state.step) % 360
		elseif key == "t" then
			p.yaw = (p.yaw - state.step) % 360
		end
	end))
	-- Another tool chosen: placing ends. (Not a Deactivation from just
	-- before this started, which arrives late: see Stop.)
	local began = os.clock()
	table.insert(p.conns, plugin.Deactivation:Connect(function()
		if placing == p and os.clock() - began > 0.2 then PropPlacer.Stop() end
	end))
	return true
end

--=====================================================================
-- THE TAB
--=====================================================================

local function cycle(list, value)
	for i, v in ipairs(list) do
		if v == value then return list[i % #list + 1] end
	end
	return list[1]
end

function PropPlacer.Render(body, ctx)
	local sec = UI.Section(body, "Props", false)
	UI.Label(sec, "Every pack's Assets/Props: its folders are shelves to go into, its Models and parts the props. "
		.. "Hover to see one (bottom right of the 3D view); click to pick it, then click the world to put it down -- "
		.. "it is then selected, for Studio's tools (or keep placing, below). R turns it (T back).",
		{ dim = true, small = true })

	-- Which packs have props.
	local withProps, without = {}, {}
	for _, pack in ipairs(Packs.List()) do
		local assets = pack:FindFirstChild("Assets")
		if assets and assets:FindFirstChild("Props") then
			table.insert(withProps, pack.Name)
		else
			table.insert(without, pack)
		end
	end
	if #withProps == 0 then
		UI.Label(sec, "No pack has an Assets/Props folder yet. Make one, put Models in it -- and folders of them, "
			.. "for shelves (Props/Warehouse) -- then come back.", { small = true, color = "WarningText" })
	end
	if #without > 0 then
		local grid = UI.Grid(sec, 190, 22)
		for _, pack in ipairs(without) do
			UI.Button(grid, "Make Props in " .. pack.Name, function()
				History.Record("Props folder in " .. pack.Name, function()
					local assets = pack:FindFirstChild("Assets")
					if not assets then
						assets = Instance.new("Folder")
						assets.Name = "Assets"
						assets.Parent = pack
					end
					local props = Instance.new("Folder")
					props.Name = "Props"
					props.Parent = assets
					Selection:Set({ props })
				end)
				ctx.setStatus(pack.Name .. ".Assets.Props made (selected): put Models in it")
				ctx.rebuild()
			end)
		end
	end
	if #withProps == 0 then return end

	-- Which pack's (or all), and where on the shelves.
	if state.pack and not table.find(withProps, state.pack) then state.pack = nil end
	local top = UI.Row(sec)
	UI.Label(top, "From", { width = UDim.new(0, 50), small = true })
	UI.Button(top, state.pack or "every pack", function()
		local options = { false }
		for _, n in ipairs(withProps) do table.insert(options, n) end
		local nextPack = cycle(options, state.pack or false)
		state.pack = nextPack or nil
		state.path = {}
		ctx.rebuild()
	end, { width = 170, kind = "plain" })

	local crumbs = UI.Row(sec)
	UI.Button(crumbs, "Props", function()
		state.path = {}
		ctx.rebuild()
	end, { width = 70, kind = "plain", active = #state.path == 0 })
	for i, name in ipairs(state.path) do
		UI.Label(crumbs, "/", { width = UDim.new(0, 10), small = true })
		UI.Button(crumbs, name, function()
			for j = #state.path, i + 1, -1 do table.remove(state.path, j) end
			ctx.rebuild()
		end, { width = 110, kind = "plain", active = i == #state.path })
	end

	ensurePreview()
	if state.picked and state.picked.Parent then
		show(state.picked, "picked")
	else
		state.picked = nil
		show(nil)
	end

	-- Its collision brushes, drawn by hand (PropEditor).
	PropEditor.Section(sec, ctx, state.picked, {
		assetPath = assetPath,
		beforeStart = function() PropPlacer.Stop() end,
		afterSave = function(saved) state.picked = saved end,
	})

	local subs, counts, things = contents()
	if #state.path > 0 then
		local back = UI.Row(sec)
		UI.Button(back, "< Up", function()
			table.remove(state.path)
			ctx.rebuild()
		end, { width = 70, kind = "plain" })
	end
	if #subs > 0 then
		UI.Label(sec, "SHELVES", { small = true, bold = true })
		local grid = UI.Grid(sec, 150, 24)
		for _, name in ipairs(subs) do
			UI.Button(grid, ("> %s (%d)"):format(name, counts[name] or 0), function()
				table.insert(state.path, name)
				ctx.rebuild()
			end, { kind = "plain" })
		end
	end
	UI.Label(sec, "PROPS", { small = true, bold = true })
	if #things == 0 then
		UI.Label(sec, "Nothing here but shelves.", { dim = true, small = true })
	end
	local many = #withProps > 1 and state.pack == nil
	local grid = UI.Grid(sec, 150, 24)
	for _, t in ipairs(things) do
		local inst = t.inst
		local text = many and (inst.Name .. " (" .. t.pack .. ")") or inst.Name
		local b = UI.Button(grid, text, function()
			state.picked = inst
			if PropEditor.Editing() then
				ctx.setStatus("Picked " .. inst.Name .. " -- Save or Cancel the brushes being edited before placing", true)
				ctx.rebuild()
				return
			end
			local ok, why = PropPlacer.Start(inst, function() ctx.rebuild() end, function(made)
				if state.stamp then
					ctx.setStatus(("Put down %s in %s -- click for another, R to turn"):format(inst.Name, made.Parent and made.Parent.Name or "?"))
				else
					ctx.setStatus(("Put down %s in %s -- selected: move, turn and scale it with Studio's tools"):format(
						inst.Name, made.Parent and made.Parent.Name or "?"))
				end
			end, function(err)
				ctx.setStatus("Couldn't put it down: " .. tostring(err), true)
			end)
			ctx.setStatus(ok and ("Placing " .. inst.Name .. ": click the world, R/T to turn") or tostring(why), not ok)
			ctx.rebuild()
		end, { kind = "plain", active = state.picked == inst })
		-- Long names fit: smaller, cut off at the end; the whole name and
		-- where it is from in the preview's title as it is hovered.
		b.TextSize = 13
		b.TextTruncate = Enum.TextTruncate.AtEnd
		b.MouseEnter:Connect(function() show(inst, t.pack) end)
		b.MouseLeave:Connect(function()
			if state.picked and state.picked.Parent then show(state.picked, "picked") else show(nil) end
		end)
	end

	-- How it goes down.
	UI.Label(sec, "PUTTING DOWN", { small = true, bold = true })
	local r1 = UI.Row(sec)
	UI.Label(r1, "Grid", { width = UDim.new(0, 80), small = true })
	UI.Button(r1, state.grid > 0 and (tostring(state.grid) .. " studs") or "none", function()
		state.grid = cycle(GRIDS, state.grid)
		ctx.rebuild()
	end, { width = 100, kind = "plain" })
	UI.Label(r1, "Turn step", { width = UDim.new(0, 70), small = true })
	UI.Button(r1, tostring(state.step) .. " degrees", function()
		state.step = cycle(STEPS, state.step)
		ctx.rebuild()
	end, { width = 100, kind = "plain" })
	local r4 = UI.Row(sec)
	UI.Label(r4, "Collision", { width = UDim.new(0, 80), small = true })
	UI.Button(r4, COLLISION_LABEL[state.collision], function()
		state.collision = cycle(COLLISIONS, state.collision)
		ctx.rebuild()
	end, { width = 170, kind = "plain", active = state.collision == "box" })
	UI.Label(sec, ({
		box = "Each mesh gets an invisible box to be walked on (rounds go through it, to the mesh); a prop with its own "
			.. "PlayerClip / Collision / Hull parts keeps those.",
		mesh = "Left as it is: the movement walks on boxes, so a mesh's own shape won't hold a player well.",
		none = "Nothing collides: players walk through it (rounds still hit it).",
	})[state.collision], { dim = true, small = true })
	UI.Label(sec, "Players walk through meshes. For meshes ALREADY in the map (put there by hand, or before this): select "
		.. "them and press below -- each gets an invisible box of its size that players stand on and bump into. "
		.. "Bullets still hit the mesh itself.", { dim = true, small = true })
	local r5 = UI.Row(sec)
	UI.Button(r5, "Add collision boxes to selected meshes", function()
		local done, boxes = 0, 0
		local ok, err = History.Record("Boxes for meshes", function()
			for _, inst in ipairs(Selection:Get()) do
				if (inst:IsA("BasePart") or inst:IsA("Model")) and inst:IsDescendantOf(workspace) then
					local _, n = PropPlacer.Collide(inst, "box")
					if n > 0 then
						done = done + 1
						boxes = boxes + n
					end
				end
			end
		end)
		if not ok then
			ctx.setStatus(tostring(err), true)
		elseif done == 0 then
			ctx.setStatus("Nothing selected had a colliding mesh (or a prop's own boxes) to box", true)
		else
			ctx.setStatus(("%d box(es) on %d thing(s): its meshes stop colliding, players walk on the boxes"):format(boxes, done))
		end
		ctx.rebuild()
	end, { width = 280 })
	local r6 = UI.Row(sec)
	UI.Label(r6, "After a click", { width = UDim.new(0, 80), small = true })
	UI.Button(r6, state.stamp and "keep placing" or "select it, stop", function()
		state.stamp = not state.stamp
		ctx.rebuild()
	end, { width = 170, kind = "plain", active = state.stamp })
	local r3 = UI.Row(sec)
	UI.Label(r3, "Anchored", { width = UDim.new(0, 80), small = true })
	UI.Button(r3, state.anchor and "yes: they stay put" or "no: as the prop is", function()
		state.anchor = not state.anchor
		ctx.rebuild()
	end, { width = 170, kind = "plain", active = state.anchor })
	if placing then
		local r2 = UI.Row(sec)
		UI.Button(r2, "Stop placing", function()
			PropPlacer.Stop()
			ctx.setStatus("Stopped placing")
			ctx.rebuild()
		end, { width = 130 })
		UI.Label(r2, ("Placing %s -- into %s"):format(placing.template.Name, parentFor():GetFullName()),
			{ small = true, width = UDim.new(1, -140) })
	end
	UI.Label(sec, "Into: a folder selected in the workspace, else the map being edited (its Props folder if it has one), "
		.. "else the workspace. Each one is one Ctrl+Z.", { dim = true, small = true })
end

return PropPlacer
