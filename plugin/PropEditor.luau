-- ModuleScript: PropEditor
-- A PROP'S COLLISION, DRAWN BY HAND (the Props tab's Edit collision): the
-- game's movement walks on simple shapes, so a prop is given BRUSHES --
-- plain boxes and slopes, the way the engine likes them -- instead of its
-- mesh's own collision.
--
-- Edit collision puts a copy of the library prop far above the map, with
-- the camera on it and its brushes showing (green, see-through). Then:
--
--   Add box / Add slope      a brush in the middle, selected: move, scale
--                            and turn it with Studio's own tools
--   Box selected meshes      one brush around each mesh part selected
--   A box per mesh           one around every mesh (a start to trim)
--   Hide mesh                see the brushes alone
--   Save                     the brushes into the library prop, and into
--                            every copy of it already put down in a map
--                            (by their PropAsset), one Ctrl+Z
--   Cancel                   nothing changes
--
-- A brush is a part named PlayerClip with the attribute PlayerClip:
-- collision for bodies only, invisible in play; rounds go straight through
-- it to the mesh (BulletPath). A slope is a WedgePart tagged slope, which
-- the engine lays a flush brush on (ClipBrush). A lone mesh in the library
-- is put in a Model with its brushes when saved.

local Selection = game:GetService("Selection")
local CollectionService = game:GetService("CollectionService")

local UI = require(script.Parent.UI)
local History = require(script.Parent.History)
local Backdrop = require(script.Parent.Backdrop)

local PropEditor = {}

local SPOT = Vector3.new(0, 2200, -400)
local EDIT_COLOR = Color3.fromRGB(80, 255, 170)
local CLIP_NAMES = { PlayerClip = true, Collision = true, Hull = true }

local edit = nil   -- { source, copy, folder, cam, hidden }

local function partsIn(inst)
	local out = inst:IsA("BasePart") and { inst } or {}
	for _, d in ipairs(inst:GetDescendants()) do
		if d:IsA("BasePart") then table.insert(out, d) end
	end
	return out
end

function PropEditor.IsBrush(part)
	return part:IsA("BasePart") and (part:GetAttribute("PlayerClip") == true or CLIP_NAMES[part.Name] == true)
end

local function brushesIn(inst)
	local out = {}
	for _, p in ipairs(partsIn(inst)) do
		if PropEditor.IsBrush(p) then table.insert(out, p) end
	end
	return out
end

local function isMesh(part)
	return part:IsA("MeshPart") or part:IsA("PartOperation")
end

-- As it is seen while editing: green and see-through.
local function editLook(part)
	part.Transparency = 0.45
	part.Color = EDIT_COLOR
	part.Material = Enum.Material.SmoothPlastic
	part.CastShadow = false
	part.Anchored = true
	part.CanCollide = true
end

-- As it is kept: a brush, invisible in play, tagged for the debug view.
local function keepLook(part)
	part.Name = "PlayerClip"
	part:SetAttribute("PlayerClip", true)
	part.Transparency = 1
	part.CastShadow = false
	part.CanCollide = true
	part.CanTouch = false
	part.Anchored = true
	CollectionService:AddTag(part, "PlayerClip")
end

local function newBrush(className, cf, size)
	local part = Instance.new(className)
	part.Size = size
	part.CFrame = cf
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	keepLook(part)
	if className == "WedgePart" then CollectionService:AddTag(part, "slope") end
	editLook(part)
	return part
end

--=====================================================================
-- THE SESSION
--=====================================================================

function PropEditor.Editing()
	return edit and edit.source or nil
end

function PropEditor.Stop()
	local e = edit
	if not e then return end
	edit = nil
	local keep = {}
	for _, inst in ipairs(Selection:Get()) do
		if not inst:IsDescendantOf(e.folder) then table.insert(keep, inst) end
	end
	Selection:Set(keep)
	if e.folder then e.folder:Destroy() end
	local cam = workspace.CurrentCamera
	if cam and e.cam then
		cam.CFrame = e.cam.cframe
		cam.Focus = e.cam.focus
	end
end

function PropEditor.Start(source)
	PropEditor.Stop()
	if not (source and source.Parent) then return false, "pick a prop first" end
	local folder = Instance.new("Folder")
	folder.Name = "GlacierPropEditor"
	folder.Archivable = false

	local clone = source:Clone()
	if not clone then return false, source.Name .. " can't be copied (its Archivable is off)" end
	for _, d in ipairs(clone:GetDescendants()) do
		if d:IsA("Script") or d:IsA("LocalScript") or d:IsA("Sound") then d.Parent = nil end
	end
	-- A lone part is held in a Model here, as it will be once it has brushes.
	local copy = clone
	if clone:IsA("BasePart") then
		copy = Instance.new("Model")
		copy.Name = source.Name
		clone.Parent = copy
		copy.PrimaryPart = clone
	end
	for _, p in ipairs(partsIn(copy)) do p.Anchored = true end
	copy:PivotTo(CFrame.new(SPOT) * source:GetPivot().Rotation)
	for _, b in ipairs(brushesIn(copy)) do editLook(b) end
	copy.Parent = folder
	folder.Parent = workspace

	local cam = workspace.CurrentCamera
	edit = { source = source, copy = copy, folder = folder,
		cam = cam and { cframe = cam.CFrame, focus = cam.Focus } or nil, hidden = nil }
	do
		-- Black all round it, as the shot test's range is.
		local boxCF, size = copy:GetBoundingBox()
		Backdrop.Around(folder, boxCF.Position, math.max(size.X, size.Y, size.Z, 1) * 4 + 10)
	end
	if cam then
		local boxCF, size = copy:GetBoundingBox()
		local d = math.max(size.X, size.Y, size.Z, 1) * 1.6 + 2
		cam.CFrame = CFrame.lookAt(boxCF.Position + Vector3.new(d * 0.7, d * 0.45, d * 0.7), boxCF.Position)
		cam.Focus = CFrame.new(boxCF.Position)
	end
	Selection:Set({})
	return true
end

-- The copy's own (not brush) parts selected.
local function selectedMeshes()
	local out = {}
	if not edit then return out end
	for _, inst in ipairs(Selection:Get()) do
		if inst:IsDescendantOf(edit.copy) or inst == edit.copy then
			for _, p in ipairs(partsIn(inst)) do
				if not PropEditor.IsBrush(p) then table.insert(out, p) end
			end
		end
	end
	return out
end

function PropEditor.AddBrush(className)
	if not edit then return false, "not editing" end
	local boxCF, size = edit.copy:GetBoundingBox()
	local s = Vector3.new(math.max(size.X * 0.5, 1), math.max(size.Y * 0.5, 1), math.max(size.Z * 0.5, 1))
	local part = newBrush(className, boxCF, s)
	part.Parent = edit.copy
	Selection:Set({ part })
	return true
end

-- One around each mesh selected (or, with every = true, every mesh).
function PropEditor.BoxMeshes(every)
	if not edit then return 0 end
	local list = {}
	if every then
		for _, p in ipairs(partsIn(edit.copy)) do
			if not PropEditor.IsBrush(p) and (isMesh(p) or p.CanCollide) then table.insert(list, p) end
		end
	else
		list = selectedMeshes()
	end
	local made = {}
	for _, p in ipairs(list) do
		local b = newBrush("Part", p.CFrame, p.Size)
		b.Parent = edit.copy
		table.insert(made, b)
	end
	if #made > 0 then Selection:Set(made) end
	return #made
end

function PropEditor.SelectBrushes()
	if not edit then return 0 end
	local list = brushesIn(edit.copy)
	Selection:Set(list)
	return #list
end

-- The mesh faded right down, or back, to see the brushes alone.
function PropEditor.ToggleMesh()
	if not edit then return end
	if edit.hidden then
		for part, t in pairs(edit.hidden) do
			if part.Parent then part.Transparency = t end
		end
		edit.hidden = nil
	else
		edit.hidden = {}
		for _, p in ipairs(partsIn(edit.copy)) do
			if not PropEditor.IsBrush(p) then
				edit.hidden[p] = p.Transparency
				p.Transparency = 0.9
			end
		end
	end
end

function PropEditor.MeshHidden()
	return edit ~= nil and edit.hidden ~= nil
end

function PropEditor.BrushCount()
	return edit and #brushesIn(edit.copy) or 0
end

--=====================================================================
-- SAVING
--=====================================================================

-- `inst`, a lone part, put in a Model of its name where it is; returns it.
local function wrap(inst)
	if not inst:IsA("BasePart") then return inst end
	local model = Instance.new("Model")
	model.Name = inst.Name
	for name, value in pairs(inst:GetAttributes()) do model:SetAttribute(name, value) end
	model.Parent = inst.Parent
	inst.Parent = model
	model.PrimaryPart = inst
	return model
end

-- `target`'s brushes replaced by `brushes` (laid out about `fromPivot`),
-- laid out the same about its own pivot. Its other parts stop colliding:
-- the brushes are what bodies meet now.
local function putBrushes(target, brushes, fromPivot, offCollide)
	for _, old in ipairs(brushesIn(target)) do old:Destroy() end
	local pivot = target:GetPivot()
	for _, b in ipairs(brushes) do
		local c = b:Clone()
		keepLook(c)
		c.CFrame = pivot * fromPivot:ToObjectSpace(b.CFrame)
		c.Parent = target
	end
	if offCollide then
		for _, p in ipairs(partsIn(target)) do
			if not PropEditor.IsBrush(p) then p.CanCollide = false end
		end
	end
end

-- Saved into the library prop and every copy of it put down; returns the
-- library prop (a Model now, if it was a lone part) and how many copies.
function PropEditor.Save(assetPathOf)
	local e = edit
	if not e then return false, "not editing" end
	local source = e.source
	if not (source and source.Parent) then
		PropEditor.Stop()
		return false, "the library prop is gone"
	end
	local brushes = brushesIn(e.copy)
	local path = assetPathOf and assetPathOf(source) or nil
	local copies = 0
	local saved
	local ok, err = History.Record("Collision brushes for " .. source.Name, function()
		local fromPivot = e.copy:GetPivot()
		saved = wrap(source)
		putBrushes(saved, brushes, fromPivot, false)
		-- Every copy already put down, by where it came from.
		if path then
			for _, d in ipairs(workspace:GetDescendants()) do
				if d:GetAttribute("PropAsset") == path and (d:IsA("Model") or d:IsA("BasePart"))
					and not d:IsDescendantOf(e.folder) then
					local target = wrap(d)
					putBrushes(target, brushes, fromPivot, #brushes > 0)
					copies = copies + 1
				end
			end
		end
	end)
	PropEditor.Stop()
	if not ok then return false, err end
	return true, saved, copies, #brushes
end

--=====================================================================
-- THE SECTION (in the Props tab)
--=====================================================================

function PropEditor.Section(parent, ctx, picked, opts)
	opts = opts or {}
	local editing = PropEditor.Editing()
	UI.Label(parent, "COLLISION BRUSHES", { small = true, bold = true })
	if not editing then
		if picked and picked.Parent then
			local n = #brushesIn(picked)
			local row = UI.Row(parent)
			UI.Button(row, "Edit collision of " .. picked.Name, function()
				if opts.beforeStart then opts.beforeStart() end
				local ok, why = PropEditor.Start(picked)
				ctx.setStatus(ok and ("Editing " .. picked.Name .. "'s brushes: Add box, then move and scale it")
					or tostring(why), not ok)
				ctx.rebuild()
			end, { width = 260, kind = "plain", active = true })
			UI.Label(parent, n > 0 and ("It has %d brush(es): copies put down use those."):format(n)
				or "It has none: copies put down get a box per mesh (Collision, below).", { dim = true, small = true })
		else
			UI.Label(parent, "Pick a prop to give it brushes: simple boxes and slopes bodies walk on, instead of its mesh.",
				{ dim = true, small = true })
		end
		return
	end

	UI.Label(parent, ("Editing %s, far above the map: %d brush(es). Move, scale (Ctrl+drag: both sides) and turn them with "
		.. "Studio's tools."):format(editing.Name, PropEditor.BrushCount()), { small = true, color = "BrightText" })
	local grid = UI.Grid(parent, 150, 24)
	UI.Button(grid, "Add box", function()
		PropEditor.AddBrush("Part")
		ctx.setStatus("A box brush, selected: move and scale it over the prop")
		ctx.rebuild()
	end)
	UI.Button(grid, "Add slope", function()
		PropEditor.AddBrush("WedgePart")
		ctx.setStatus("A slope brush, selected: its low edge faces -Z; turn it to fit the ramp or stairs")
		ctx.rebuild()
	end)
	UI.Button(grid, "Box selected meshes", function()
		local n = PropEditor.BoxMeshes(false)
		ctx.setStatus(n > 0 and (("%d box(es), around the selected parts"):format(n))
			or "Select the prop's mesh parts first", n == 0)
		ctx.rebuild()
	end, { kind = "plain" })
	UI.Button(grid, "A box per mesh", function()
		local n = PropEditor.BoxMeshes(true)
		ctx.setStatus(("%d box(es), one around each mesh: trim them to fit"):format(n))
		ctx.rebuild()
	end, { kind = "plain" })
	UI.Button(grid, "Select brushes", function()
		local n = PropEditor.SelectBrushes()
		ctx.setStatus(("%d brush(es) selected (Delete removes them)"):format(n))
	end, { kind = "plain" })
	UI.Button(grid, PropEditor.MeshHidden() and "Show mesh" or "Hide mesh", function()
		PropEditor.ToggleMesh()
		ctx.rebuild()
	end, { kind = "plain" })
	local row = UI.Row(parent)
	UI.Button(row, "Save", function()
		local ok, saved, copies, n = PropEditor.Save(opts.assetPath)
		if ok then
			ctx.setStatus(("Saved %d brush(es) into %s%s"):format(n, saved.Name,
				copies > 0 and ((", and into %d copy(ies) in the map"):format(copies)) or ""))
		else
			ctx.setStatus(tostring(saved), true)
		end
		if opts.afterSave and ok then opts.afterSave(saved) end
		ctx.rebuild()
	end, { width = 100 })
	UI.Button(row, "Cancel", function()
		PropEditor.Stop()
		ctx.setStatus("Brushes not saved")
		ctx.rebuild()
	end, { width = 100 })
	UI.Label(parent, "A box fits most things. Stairs and ramps: a slope. Leave gaps where a player should get under or "
		.. "between. Rounds go through brushes to the mesh; the debug view shows them (Player clips).",
		{ dim = true, small = true })
end

return PropEditor
