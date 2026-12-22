-- ModuleScript: Zombies/DevTools/MachineTools
--
-- YOUR OWN MODELS FOR THE MACHINES (Dev Tools, Hooks: Zombies, On the map):
--
--   Swap for my model   select a machine on the map (anything with a Zombie
--                       tag: a crate place, the upgrader, a perk, the power
--                       switch, a wall buy, a door...) and your own model.
--                       Yours takes its place -- its name, tags, attributes
--                       and points -- anchored, with a PrimaryPart, and the
--                       old one goes. One Ctrl+Z puts it back. Already
--                       standing by it: yours stays where it is; else it is
--                       put where the old one stood, on the same floor,
--                       turned the same way.
--
--   Place points        on the selected crate place or upgrader: a marker
--                       for each of its points -- the crate's WeaponSpot
--                       (where guns float) and LidHinge (when it has a
--                       Lid), the upgrader's GunIn, GunInside and GunOut --
--                       where it has them, else where the game would put
--                       them. Move and turn them with Studio's tools: the
--                       cone is the yellow arrow, the way a gun lies.
--                       Play shows the machine at work with them (the lid,
--                       guns floating, the slide), Save writes them as
--                       Attachments in it, Cancel leaves it as it was.
--
-- Plain Lua 5.1, as the plugin is.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")
local CollectionService = game:GetService("CollectionService")
local Selection = game:GetService("Selection")
local RunService = game:GetService("RunService")

local MachineTools = {}

local POINTS = {
	crate = { "WeaponSpot", "LidHinge" },
	upgrader = { "GunIn", "GunInside", "GunOut" },
}
local POINT_COLOUR = {
	WeaponSpot = Color3.fromRGB(255, 200, 60),
	LidHinge = Color3.fromRGB(120, 220, 255),
	GunIn = Color3.fromRGB(120, 255, 140),
	GunInside = Color3.fromRGB(255, 120, 220),
	GunOut = Color3.fromRGB(255, 150, 70),
}
local POINT_HELP = {
	WeaponSpot = "where guns float",
	LidHinge = "the lid's hinge",
	GunIn = "where the gun starts",
	GunInside = "inside it",
	GunOut = "where it waits",
}
-- Every point name, for a swap to carry over.
local ALL_POINTS = { "WeaponSpot", "LidHinge", "GunIn", "GunInside", "GunOut" }
-- Attributes the game sets while it runs: not carried over.
local RUNTIME = { "Use", "Crate", "Upgrade" }

local LID_ANGLE = math.rad(105)
local RISE = 1.6

local edit = nil   -- { machine, kind, folder, markers = { [name] = part }, playing }

--=====================================================================
-- WHAT A MACHINE IS
--=====================================================================

local function tagsOf(inst)
	local out = {}
	for _, t in ipairs(CollectionService:GetTags(inst)) do table.insert(out, t) end
	return out
end

local function isMachine(inst)
	for _, t in ipairs(CollectionService:GetTags(inst)) do
		if string.sub(t, 1, 6) == "Zombie" then return true end
	end
	return false
end

-- The selected thing's machine: itself, or the model it is part of.
local function machineOf(inst)
	local node = inst
	while node and node ~= workspace and node ~= game do
		if CollectionService:HasTag(node, "ZombieCrate") then return node, "crate" end
		if CollectionService:HasTag(node, "ZombieUpgrader") then return node, "upgrader" end
		node = node.Parent
	end
	return nil
end

local function partsOf(inst)
	local out = {}
	if inst:IsA("BasePart") then table.insert(out, inst) end
	for _, d in ipairs(inst:GetDescendants()) do
		if d:IsA("BasePart") then table.insert(out, d) end
	end
	return out
end

local function boxOf(inst)
	if inst:IsA("BasePart") then return inst.CFrame, inst.Size end
	return inst:GetBoundingBox()
end

local function biggest(inst)
	local best, size = nil, -1
	for _, p in ipairs(partsOf(inst)) do
		local v = p.Size.X * p.Size.Y * p.Size.Z
		if v > size then best, size = p, v end
	end
	return best
end

-- Where attachments go in it: itself, its PrimaryPart, else its biggest part.
local function hostOf(inst)
	if inst:IsA("BasePart") then return inst end
	if inst:IsA("Model") and inst.PrimaryPart then return inst.PrimaryPart end
	return biggest(inst)
end

local function attachmentIn(inst, name)
	local a = inst:FindFirstChild(name, true)
	if a and a:IsA("Attachment") then return a end
	return nil
end

--=====================================================================
-- SWAP
--=====================================================================

function MachineTools.Swap(ctx, History)
	local sel = Selection:Get()
	local old, new = nil, nil
	for _, inst in ipairs(sel) do
		if inst:IsA("BasePart") or inst:IsA("Model") then
			if isMachine(inst) then
				if old then return ctx.setStatus("Select one machine and your model -- two machines are selected", true) end
				old = inst
			else
				if new then return ctx.setStatus("Select one machine and one model of yours", true) end
				new = inst
			end
		end
	end
	if not (old and new) then
		return ctx.setStatus("Select a machine on the map (a crate place, the upgrader, a perk...) and your own model, then Swap", true)
	end
	if new:IsAncestorOf(old) or old:IsAncestorOf(new) then
		return ctx.setStatus("Your model can't be inside the machine, or the machine inside it", true)
	end
	if #partsOf(new) == 0 then return ctx.setStatus("Your model has no parts", true) end

	local oldName = old.Name
	local moved = false
	local ok, why = History.Record("Glacier: swap " .. oldName .. " for " .. new.Name, function()
		local oldCF, oldSize = boxOf(old)
		-- A PrimaryPart, without moving its pivot.
		if new:IsA("Model") and not new.PrimaryPart then
			local pivot = new:GetPivot()
			local p = biggest(new)
			new.PrimaryPart = p
			p.PivotOffset = p.CFrame:ToObjectSpace(pivot)
		end
		-- Already by it: left where it is. Else on the same floor, turned the same way.
		local newCF = boxOf(new)
		local near = (newCF.Position - oldCF.Position).Magnitude <= oldSize.Magnitude / 2 + 4
		if not near then
			moved = true
			new:PivotTo(CFrame.new(oldCF.Position) * oldCF.Rotation)
			local cf, size = boxOf(new)
			local bottom = cf.Position - cf.UpVector * (size.Y / 2)
			local want = oldCF.Position - oldCF.UpVector * (oldSize.Y / 2)
			new:PivotTo(new:GetPivot() + (want - bottom))
		end
		-- Its points, where they were on the old one (by their middles).
		local fromCF = boxOf(old)
		local toCF = boxOf(new)
		local host = hostOf(new)
		for _, name in ipairs(ALL_POINTS) do
			local a = attachmentIn(old, name)
			if a and host and not attachmentIn(new, name) then
				local rel = fromCF:ToObjectSpace(a.WorldCFrame)
				local made = Instance.new("Attachment")
				made.Name = name
				made.Parent = host
				made.WorldCFrame = toCF * rel
			end
		end
		-- Its tags and attributes.
		for _, t in ipairs(tagsOf(old)) do CollectionService:AddTag(new, t) end
		for k, v in pairs(old:GetAttributes()) do
			local runtime = false
			for _, prefix in ipairs(RUNTIME) do
				if string.sub(k, 1, #prefix) == prefix then runtime = true end
			end
			if not runtime then new:SetAttribute(k, v) end
		end
		for _, p in ipairs(partsOf(new)) do p.Anchored = true end
		new.Name = oldName
		new.Parent = old.Parent
		old.Parent = nil
	end)
	if ok then
		Selection:Set({ new })
		ctx.setStatus(("%s is your model now%s -- its tags, attributes and points came with it (Ctrl+Z puts the old one back)")
			:format(oldName, moved and ", put where the old one stood" or ""))
	else
		ctx.setStatus("Could not swap: " .. tostring(why), true)
	end
	ctx.rebuild()
end

--=====================================================================
-- POINTS: markers, a preview, save
--=====================================================================

local function folder()
	if edit and edit.folder and edit.folder.Parent then return edit.folder end
	local f = Instance.new("Folder")
	f.Name = "GlacierMachinePoints"
	f.Archivable = false
	f.Parent = workspace
	return f
end

local function marker(name, cf)
	local p = Instance.new("Part")
	p.Name = name
	p.Archivable = false
	p.Size = Vector3.new(0.3, 0.3, 0.3)
	p.Shape = Enum.PartType.Ball
	p.Material = Enum.Material.Neon
	p.Color = POINT_COLOUR[name] or Color3.new(1, 1, 1)
	p.Anchored, p.CanCollide, p.CanTouch, p.CanQuery = true, false, false, true
	p.CFrame = cf
	-- The yellow arrow: a shaft and a cone along its X.
	local shaft = Instance.new("CylinderHandleAdornment")
	shaft.Adornee = p
	shaft.Radius, shaft.Height = 0.04, 0.9
	shaft.CFrame = CFrame.new(0.45, 0, 0) * CFrame.Angles(0, math.pi / 2, 0)
	shaft.Color3 = p.Color
	shaft.AlwaysOnTop, shaft.ZIndex = true, 1
	shaft.Parent = p
	local cone = Instance.new("ConeHandleAdornment")
	cone.Adornee = p
	cone.Radius, cone.Height = 0.12, 0.3
	cone.CFrame = CFrame.new(0.9, 0, 0) * CFrame.Angles(0, math.pi / 2, 0)
	cone.Color3 = p.Color
	cone.AlwaysOnTop, cone.ZIndex = true, 1
	cone.Parent = p
	local board = Instance.new("BillboardGui")
	board.Size = UDim2.fromOffset(160, 22)
	board.StudsOffset = Vector3.new(0, 0.5, 0)
	board.AlwaysOnTop = true
	board.Parent = p
	local text = Instance.new("TextLabel")
	text.Size = UDim2.fromScale(1, 1)
	text.BackgroundTransparency = 1
	text.Font = Enum.Font.GothamBold
	text.TextSize = 13
	text.TextColor3 = p.Color
	text.TextStrokeTransparency = 0.3
	text.Text = name .. " -- " .. (POINT_HELP[name] or "")
	text.Parent = board
	p.Parent = folder()
	return p
end

-- Where the game puts a point the machine doesn't have (Systems/Zombies/Machines).
local function defaultOf(machine, name)
	local cf, size = boxOf(machine)
	if name == "WeaponSpot" then
		local along = size.X >= size.Z and cf.RightVector or cf.LookVector
		return CFrame.fromMatrix(cf.Position + Vector3.new(0, size.Y / 2 + RISE, 0), along, Vector3.new(0, 1, 0))
	elseif name == "LidHinge" then
		local lid = machine:FindFirstChild("Lid", true)
		if not (lid and (lid:IsA("BasePart") or lid:IsA("Model"))) then return nil end
		local lcf, lsize = boxOf(lid)
		if lsize.X >= lsize.Z then return lcf * CFrame.new(0, 0, lsize.Z / 2) end
		return lcf * CFrame.new(lsize.X / 2, 0, 0) * CFrame.Angles(0, math.pi / 2, 0)
	end
	local across = CFrame.fromMatrix(cf.Position, cf.RightVector, cf.UpVector)
	if name == "GunInside" then return across end
	return across + cf.LookVector * (size.Z / 2 + 0.8)
end

function MachineTools.Editing()
	return edit ~= nil
end

function MachineTools.Leave()
	if not edit then return end
	edit.playing = false
	if edit.folder then pcall(function() edit.folder:Destroy() end) end
	edit = nil
end

function MachineTools.Start(ctx)
	local sel = Selection:Get()[1]
	local machine, kind = nil, nil
	if sel then machine, kind = machineOf(sel) end
	if not machine then
		return ctx.setStatus("Select a crate place (ZombieCrate) or an upgrader (ZombieUpgrader) first", true)
	end
	MachineTools.Leave()
	edit = { machine = machine, kind = kind, markers = {} }
	edit.folder = folder()
	local list = {}
	for _, name in ipairs(POINTS[kind]) do
		local a = attachmentIn(machine, name)
		local cf = a and a.WorldCFrame or defaultOf(machine, name)
		if cf then
			edit.markers[name] = marker(name, cf)
			table.insert(list, edit.markers[name])
		end
	end
	Selection:Set(list)
	-- The camera on it.
	local cam = workspace.CurrentCamera
	if cam then
		local cf, size = boxOf(machine)
		local back = math.max(size.Magnitude * 1.6, 8)
		cam.CFrame = CFrame.lookAt(cf.Position + (cf.LookVector * 0.8 + Vector3.new(0.5, 0.6, 0)).Unit * back, cf.Position)
	end
	ctx.setStatus(("Points on %s: move and turn the markers (the cone is the way a gun lies), then Play to see it, Save to keep them"):format(machine.Name))
	ctx.rebuild()
end

function MachineTools.Save(ctx, History)
	if not edit then return end
	local machine = edit.machine
	if not machine.Parent then
		MachineTools.Leave()
		return ctx.setStatus("The machine is gone", true)
	end
	edit.playing = false
	local host = hostOf(machine)
	if not host then return ctx.setStatus("It has no parts to keep points in", true) end
	local count = 0
	local ok, why = History.Record("Glacier: points on " .. machine.Name, function()
		for name, m in pairs(edit.markers) do
			if m.Parent then
				local a = attachmentIn(machine, name)
				if not a then
					a = Instance.new("Attachment")
					a.Name = name
					a.Parent = host
				end
				a.WorldCFrame = m.CFrame
				count = count + 1
			end
		end
	end)
	local name = machine.Name
	MachineTools.Leave()
	if ok then
		Selection:Set({ machine })
		ctx.setStatus(("Saved %d point%s on %s"):format(count, count == 1 and "" or "s", name))
	else
		ctx.setStatus("Could not save: " .. tostring(why), true)
	end
	ctx.rebuild()
end

-- A gun to show: one of `guns` ({ name }), its model at the ReplicatedStorage
-- root or in a pack; else a plain stand-in.
local function sampleGun(guns, i)
	local g = guns and guns[((i - 1) % math.max(#guns, 1)) + 1]
	local model = nil
	if g then
		local assets = ReplicatedStorage:FindFirstChild("GlacierAssets")
		local m = (assets and assets:FindFirstChild(g.name)) or ReplicatedStorage:FindFirstChild(g.name)
		if not (m and m:IsA("Model")) then
			-- In a pack (its Assets or wherever): the Model of that name.
			m = nil
			local packs = ServerStorage:FindFirstChild("Packs")
			if packs then
				for _, d in ipairs(packs:GetDescendants()) do
					if d:IsA("Model") and d.Name == g.name then
						m = d
						break
					end
				end
			end
		end
		if m and m:IsA("Model") then model = m:Clone() end
	end
	if not model then
		model = Instance.new("Model")
		local p = Instance.new("Part")
		p.Size = Vector3.new(2.6, 0.45, 0.25)
		p.Color = Color3.fromRGB(60, 60, 66)
		p.Parent = model
		model.PrimaryPart = p
	end
	model.Archivable = false
	for _, p in ipairs(partsOf(model)) do
		p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch = true, false, false, false
	end
	-- Laid along a CFrame's X, by its middle.
	local okA, ModelAxis = pcall(function() return require((ReplicatedStorage:FindFirstChild("GlacierModules") or ReplicatedStorage):FindFirstChild("ModelAxis")) end)
	local fix = CFrame.new()
	if okA and type(ModelAxis) == "table" then
		local okF, f = pcall(ModelAxis.Fix, model, Vector3.new(1, 0, 0))
		if okF and f then fix = f end
	end
	local boxCF = model:GetBoundingBox()
	local centre = model:GetPivot():ToObjectSpace(boxCF).Position
	return { model = model, fix = fix, centre = centre }
end

local function put(g, at)
	local turn = at - at.Position
	turn = turn * g.fix
	g.model:PivotTo(CFrame.new(at.Position - turn:VectorToWorldSpace(g.centre)) * turn)
	if g.model.Parent ~= folder() then g.model.Parent = folder() end
end

local function smooth(a)
	if a < 0 then a = 0 elseif a > 1 then a = 1 end
	return a * a * (3 - 2 * a)
end

-- PLAY: the machine at work with the markers as they are now.
function MachineTools.Play(ctx, guns)
	if not edit or edit.playing then return end
	local machine, kind = edit.machine, edit.kind
	edit.playing = true
	local token = {}
	edit.token = token
	local shown = {}
	local function cleanup()
		for _, g in pairs(shown) do pcall(function() g.model:Destroy() end) end
	end
	-- The crate's lid: its own animation, its Lid, or one made for the preview.
	local lid = nil
	local track = nil
	local animator = nil
	if kind == "crate" then
		local controller = machine:FindFirstChildWhichIsA("AnimationController", true) or machine:FindFirstChildWhichIsA("Humanoid", true)
		local anim = machine:FindFirstChild("Open", true)
		if controller and anim and anim:IsA("Animation") then
			animator = controller:FindFirstChildOfClass("Animator")
			if animator then
				local okT, t = pcall(function() return animator:LoadAnimation(anim) end)
				if okT then
					track = t
					pcall(function() track:Play() end)
				end
			end
		end
		if not track then
			local own = machine:FindFirstChild("Lid", true)
			if own and (own:IsA("BasePart") or own:IsA("Model")) then
				lid = { inst = own, closed = own:GetPivot() }
			else
				local cf, size = boxOf(machine)
				local made = Instance.new("Part")
				made.Archivable = false
				made.Size = Vector3.new(size.X + 0.12, 0.22, size.Z + 0.12)
				made.Anchored, made.CanCollide, made.CanQuery = true, false, false
				local look = hostOf(machine)
				made.Color = look and look.Color or Color3.fromRGB(120, 86, 52)
				made.Material = look and look.Material or Enum.Material.WoodPlanks
				made.CFrame = cf * CFrame.new(0, size.Y / 2 + 0.11, 0)
				made.Parent = folder()
				local hinge
				if size.X >= size.Z then
					hinge = made.CFrame * CFrame.new(0, 0, size.Z / 2)
				else
					hinge = made.CFrame * CFrame.new(size.X / 2, 0, 0) * CFrame.Angles(0, math.pi / 2, 0)
				end
				lid = { inst = made, closed = made.CFrame, hinge = hinge, made = true }
			end
		end
	end
	local function hingeOf()
		if lid and lid.hinge then return lid.hinge end
		local m = edit and edit.markers.LidHinge
		if m and m.Parent then return m.CFrame end
		return defaultOf(machine, "LidHinge")
	end
	local function poseLid(open)
		if not lid then return end
		local hinge = hingeOf()
		if not hinge then return end
		local rel = hinge:ToObjectSpace(lid.closed)
		pcall(function() lid.inst:PivotTo(hinge * CFrame.fromAxisAngle(Vector3.new(1, 0, 0), LID_ANGLE * open) * rel) end)
	end
	local function spot(name)
		local m = edit and edit.markers[name]
		if m and m.Parent then return m.CFrame end
		return defaultOf(machine, name)
	end

	local length = kind == "crate" and 6 or 6.5
	local t0 = os.clock()
	local conn
	conn = RunService.Heartbeat:Connect(function(dt)
		local t = os.clock() - t0
		local stop = not edit or edit.token ~= token or not edit.playing or t > length or not machine.Parent
		if animator then pcall(function() animator:StepAnimations(dt) end) end
		if stop then
			conn:Disconnect()
			if lid then
				if lid.made then pcall(function() lid.inst:Destroy() end) else pcall(function() lid.inst:PivotTo(lid.closed) end) end
			end
			if track then pcall(function() track:Stop(0) end) end
			if animator then pcall(function() animator:StepAnimations(0) end) end
			cleanup()
			if edit and edit.token == token then edit.playing = false end
			return
		end
		if kind == "crate" then
			-- Lid up over 0.5s, down over the last 0.5s.
			local open = smooth(t / 0.5) * (1 - smooth((t - (length - 0.6)) / 0.5))
			poseLid(open)
			-- Guns rise and change, slower and slower; the last floats, then sinks.
			local roll = 3
			local index
			if t < roll then
				local p = t / roll
				index = math.floor(p * p * 9) + 1
			else
				index = 10
			end
			if not shown[index] then shown[index] = sampleGun(guns, index) end
			local g = shown[index]
			for k, other in pairs(shown) do
				if k ~= index and other.model.Parent then other.model.Parent = nil end
			end
			local rise
			if t < roll then
				rise = -1.1 + 1.1 * smooth(t / roll * 1.4)
			else
				rise = -1.3 * smooth((t - roll - 0.8) / 1.6) + 0.06 * math.sin(t * 2.4)
			end
			put(g, spot("WeaponSpot") * CFrame.new(0, rise, 0))
		else
			local slide = 1.2
			if not shown[1] then shown[1] = sampleGun(guns, 1) end
			local g = shown[1]
			local gunIn, inside, gunOut = spot("GunIn"), spot("GunInside"), spot("GunOut") or spot("GunIn")
			local at = nil
			if t < slide then
				at = gunIn:Lerp(inside, smooth(t / slide))
			elseif t < slide + 1 then
				at = nil
			elseif t < slide * 2 + 1 then
				at = inside:Lerp(gunOut, smooth((t - slide - 1) / slide))
			else
				at = gunOut * CFrame.new(0, 0.05 * math.sin(t * 2.2), 0)
			end
			if at then put(g, at) elseif g.model.Parent then g.model.Parent = nil end
		end
	end)
	ctx.setStatus("Playing it -- move a marker and Play again to see the difference")
end

--=====================================================================
-- DRAWN IN "ON THE MAP"
--=====================================================================

function MachineTools.Render(sec, ctx, guns, UI, History)
	UI.Label(sec, "YOUR OWN MODELS", { small = true, bold = true })
	UI.Label(sec, "Select a machine on the map and your own model, then Swap: yours takes its place, name, tags, attributes and points (Ctrl+Z undoes it).",
		{ small = true, dim = true })
	local r1 = UI.Row(sec)
	UI.Button(r1, "Swap for my model", function() MachineTools.Swap(ctx, History) end, { width = 150 })
	if not edit then
		UI.Button(r1, "Place points", function() MachineTools.Start(ctx) end, { width = 120 })
		UI.Label(sec, "Place points: on the selected crate place or upgrader, a marker for each point -- where guns float and the lid's hinge, or where the upgrader's gun goes in, sits inside and waits.",
			{ small = true, dim = true })
		return
	end
	if not edit.machine.Parent then
		MachineTools.Leave()
		return
	end
	UI.Label(sec, ("Points on %s: move and turn the markers with Studio's tools (the cone is the way a gun lies)."):format(edit.machine.Name),
		{ small = true })
	local r2 = UI.Row(sec)
	UI.Button(r2, "Play", function() MachineTools.Play(ctx, guns) end, { width = 70, kind = "go" })
	UI.Button(r2, "Save points", function() MachineTools.Save(ctx, History) end, { width = 110, kind = "go" })
	UI.Button(r2, "Select markers", function()
		local list = {}
		for _, m in pairs(edit.markers) do table.insert(list, m) end
		Selection:Set(list)
	end, { width = 120 })
	UI.Button(r2, "Cancel", function()
		MachineTools.Leave()
		ctx.setStatus("Points left as they were")
		ctx.rebuild()
	end, { width = 70 })
end

return MachineTools
