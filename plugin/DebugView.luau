-- ModuleScript: DebugView
--
-- THE DEBUG VIEW (Tag tab, "Debug: on"; remembered): what the engine will do
-- with the map, drawn over it while the panel is open --
--
--   MOVERS        a ghost where it ends up and the path there (yellow); a
--                 spin's circle; a toggle's state and verbs. A door locked
--                 on one side: green toward the side it unlocks from, red
--                 toward the side it stays locked on.
--   CALL BUTTONS  a line to the mover each one calls (cyan) -- or, red, a
--                 note that it calls nothing.
--   TRIGGERS      their box (orange) and what they do.
--   LADDERS       the faces you climb (brown arrows).
--   WATER         its volume (blue).
--   SAVED THINGS  what they are saved as; two under one id, in red.
--   POWER         each region's grid code on its box (purple, the code in a
--                 colour of its own, so two regions on one grid match);
--                 breakers, generators and emergency lights, and the grid
--                 each is on; "needs power" on doors, buttons and triggers.
--   LINKS         an attribute that names other tagged things (a MapTags
--                 `link`, like a zombie spawn's Window): a line from each to
--                 what it names (pink), or dimmer to the nearest when it
--                 names none; each named thing labelled with its name; a
--                 name that matches nothing, in red.
--   CONVEYORS     which way each one runs, in arrows along its top, how fast,
--                 and whether it is a slide (red: one that faces into its
--                 own floor, and carries nobody).
--   CLIPS         prop brushes (PlayerClip, teal), player-only clips
--                 (PlayerOnlyClip, blue), NPC clips (NPCClip, white).
--   WALKED-ON MESHES  every mesh players meet by its own shape (WalkMesh).
--
-- Worked out here from the attributes, as the engine works them out
-- (ReplicatedStorage.GlacierModules.Movers) -- not by requiring the engine, whose clock
-- would start writing to the place while you edit it.

local CollectionService = game:GetService("CollectionService")

local Registry = require(script.Parent.Registry)
local Attributes = require(script.Parent.Attributes)

local DebugView = {}

-- What can be shown, each switched on or off on the scene's panel
-- (SceneHud), in this order, with the colour it is drawn in.
DebugView.CATEGORIES = {
	{ key = "movers", label = "Movers", colour = Color3.fromRGB(255, 210, 60) },
	{ key = "locks", label = "Door locks", colour = Color3.fromRGB(90, 230, 110) },
	{ key = "calls", label = "Call buttons", colour = Color3.fromRGB(80, 210, 255) },
	{ key = "triggers", label = "Triggers", colour = Color3.fromRGB(255, 150, 40) },
	{ key = "ladders", label = "Ladders", colour = Color3.fromRGB(190, 130, 70) },
	{ key = "water", label = "Water", colour = Color3.fromRGB(70, 140, 255) },
	{ key = "saved", label = "Saved state", colour = Color3.fromRGB(255, 235, 170) },
	{ key = "power", label = "Power grids", colour = Color3.fromRGB(190, 120, 255) },
	{ key = "links", label = "Links", colour = Color3.fromRGB(255, 120, 220) },
	{ key = "clips", label = "Prop brushes", colour = Color3.fromRGB(120, 255, 210) },
	{ key = "pclips", label = "Player-only clips", colour = Color3.fromRGB(130, 150, 255) },
	{ key = "nclips", label = "NPC clips", colour = Color3.fromRGB(235, 235, 235) },
	{ key = "barriers", label = "Death barriers", colour = Color3.fromRGB(255, 50, 50) },
	{ key = "jumppads", label = "Jump pads", colour = Color3.fromRGB(80, 255, 140) },
	{ key = "conveyors", label = "Conveyors", colour = Color3.fromRGB(255, 140, 90) },
	{ key = "meshes", label = "Walked-on meshes", colour = Color3.fromRGB(190, 255, 110) },
}

local COLOURS = {
	path = Color3.fromRGB(255, 210, 60),
	unlock = Color3.fromRGB(90, 230, 110),
	locked = Color3.fromRGB(255, 80, 70),
	call = Color3.fromRGB(80, 210, 255),
	trigger = Color3.fromRGB(255, 150, 40),
	ladder = Color3.fromRGB(190, 130, 70),
	water = Color3.fromRGB(70, 140, 255),
	power = Color3.fromRGB(190, 120, 255),
	clips = Color3.fromRGB(120, 255, 210),
	link = Color3.fromRGB(255, 120, 220),
	linkNear = Color3.fromRGB(150, 90, 135),
	pclips = Color3.fromRGB(130, 150, 255),
	nclips = Color3.fromRGB(235, 235, 235),
	meshes = Color3.fromRGB(190, 255, 110),
	barriers = Color3.fromRGB(255, 50, 50),
	jumppads = Color3.fromRGB(80, 255, 140),
	jumpHandles = Color3.fromRGB(40, 140, 80),
	conveyors = Color3.fromRGB(255, 140, 90),
}

local wires = {}     -- [colour name] = WireframeHandleAdornment
local ghosts = {}    -- [mover] = BoxHandleAdornment
local labels = {}    -- [inst] = BillboardGui
local folder = nil

local function inWorld(inst)
	return inst:IsDescendantOf(workspace) and not inst:IsDescendantOf(workspace.CurrentCamera)
end

local function wire(name)
	local w = wires[name]
	if not w or not w.Parent then
		w = Instance.new("WireframeHandleAdornment")
		w.Adornee = workspace.Terrain
		w.Thickness = 3
		w.AlwaysOnTop = true
		w.ZIndex = 2
		w.Color3 = COLOURS[name]
		w.Parent = folder
		wires[name] = w
	end
	return w
end

local function pivotAndSize(inst)
	if inst:IsA("BasePart") then return inst.CFrame, inst.Size, CFrame.identity end
	if inst:IsA("Model") then
		local pivot = inst:GetPivot()
		local box, size = inst:GetBoundingBox()
		return pivot, size, pivot:Inverse() * box
	end
	return nil
end

local function boxLines(w, cf, size)
	local h = size / 2
	local c = {}
	for i, s in ipairs({ { -1, -1, -1 }, { 1, -1, -1 }, { 1, -1, 1 }, { -1, -1, 1 },
		{ -1, 1, -1 }, { 1, 1, -1 }, { 1, 1, 1 }, { -1, 1, 1 } }) do
		c[i] = (cf * CFrame.new(h.X * s[1], h.Y * s[2], h.Z * s[3])).Position
	end
	for _, e in ipairs({ { 1, 2 }, { 2, 3 }, { 3, 4 }, { 4, 1 }, { 5, 6 }, { 6, 7 }, { 7, 8 }, { 8, 5 },
		{ 1, 5 }, { 2, 6 }, { 3, 7 }, { 4, 8 } }) do
		w:AddLine(c[e[1]], c[e[2]])
	end
end

local function arrow(w, from, dir, length)
	local to = from + dir * length
	w:AddLine(from, to)
	-- a small head
	local side = dir:Cross(Vector3.yAxis)
	if side.Magnitude < 1e-3 then side = dir:Cross(Vector3.xAxis) end
	side = side.Unit * 0.5
	w:AddLine(to, to - dir * 0.8 + side)
	w:AddLine(to, to - dir * 0.8 - side)
end

-- `at`: for a thing with no part of its own (a region), where to put it.
local function label(inst, text, colour, at)
	local adornee = inst:IsA("BasePart") and inst
		or (inst:IsA("Model") and (inst.PrimaryPart or inst:FindFirstChildWhichIsA("BasePart", true)))
		or (inst:IsA("Light") and inst.Parent and inst.Parent:IsA("BasePart") and inst.Parent)
		or nil
	if not adornee and at then adornee = workspace.Terrain end
	if not adornee then return end
	local gui = labels[inst]
	if not gui or not gui.Parent then
		gui = Instance.new("BillboardGui")
		gui.AlwaysOnTop = true
		gui.Size = UDim2.new(0, 280, 0, 40)
		gui.MaxDistance = 220
		gui.LightInfluence = 0
		local t = Instance.new("TextLabel")
		t.BackgroundTransparency = 1
		t.Size = UDim2.new(1, 0, 1, 0)
		t.Font = Enum.Font.SourceSansBold
		t.TextSize = 14
		t.TextStrokeTransparency = 0.3
		t.TextYAlignment = Enum.TextYAlignment.Bottom
		t.Parent = gui
		gui.Parent = folder
		labels[inst] = gui
	end
	gui.Adornee = adornee
	if adornee == workspace.Terrain then
		gui.StudsOffsetWorldSpace = at
	else
		gui.StudsOffsetWorldSpace = Vector3.new(0, adornee.Size.Y / 2 + 1.6, 0)
	end
	local t = gui:FindFirstChildWhichIsA("TextLabel")
	if t then
		if t.Text ~= text then t.Text = text end
		t.TextColor3 = colour or Color3.fromRGB(255, 235, 170)
	end
	return gui
end

--=====================================================================

local function v3(inst, name, default)
	local v = inst:GetAttribute(name)
	return typeof(v) == "Vector3" and v or default
end

local function num(inst, name, default)
	local v = tonumber(inst:GetAttribute(name))
	return v or default
end

local function saveIdOf(inst)
	local id = inst:GetAttribute("SaveId")
	if type(id) == "string" and id ~= "" then return id end
	return inst:GetFullName()
end

-- The mover a call button names (as MoverServer finds it).
local function calledBy(inst)
	local link = inst:FindFirstChild("Mover")
	if link and link:IsA("ObjectValue") and link.Value then return link.Value end
	local name = inst:GetAttribute("CallMover")
	if type(name) ~= "string" or name == "" then return nil end
	local scope = inst.Parent
	while scope and scope ~= game do
		for _, mover in ipairs(CollectionService:GetTagged("Mover")) do
			if mover.Name == name and mover:IsDescendantOf(scope) then return mover end
		end
		scope = scope.Parent
	end
	return nil
end

--=====================================================================
-- POWER (the engine's rule, from the attributes: ReplicatedStorage.GlacierModules.Power)
--=====================================================================

local function regionBox(region)
	local a, b = region:GetAttribute("Min"), region:GetAttribute("Max")
	if typeof(a) ~= "Vector3" or typeof(b) ~= "Vector3" then return nil end
	local lo = Vector3.new(math.min(a.X, b.X), math.min(a.Y, b.Y), math.min(a.Z, b.Z))
	local hi = Vector3.new(math.max(a.X, b.X), math.max(a.Y, b.Y), math.max(a.Z, b.Z))
	return lo, hi
end

local function code(v)
	if type(v) ~= "string" then return nil end
	v = v:match("^%s*(.-)%s*$")
	return v ~= "" and v or nil
end

-- The grid where `point` is: the top region of its stack that sets one.
local function gridAt(point)
	if typeof(point) ~= "Vector3" then return nil end
	local hits, defaults = {}, {}
	for _, region in ipairs(CollectionService:GetTagged("GlacierRegion")) do
		if region:GetAttribute("IsDefault") == true then
			if region:IsDescendantOf(workspace) then table.insert(defaults, 1, region) else table.insert(defaults, region) end
		elseif region:IsDescendantOf(workspace) then
			local lo, hi = regionBox(region)
			if lo and point.X >= lo.X and point.X <= hi.X and point.Y >= lo.Y and point.Y <= hi.Y
				and point.Z >= lo.Z and point.Z <= hi.Z then
				local d = hi - lo
				table.insert(hits, { region = region, p = tonumber(region:GetAttribute("Priority")) or 0, v = d.X * d.Y * d.Z })
			end
		end
	end
	table.sort(hits, function(x, y) if x.p ~= y.p then return x.p > y.p end return x.v < y.v end)
	for _, h in ipairs(hits) do
		local g = code(h.region:GetAttribute("Power_Grid"))
		if g then return g end
	end
	for _, region in ipairs(defaults) do
		local g = code(region:GetAttribute("Power_Grid"))
		if g then return g end
	end
	return nil
end

local function inheritedAttr(inst, attr)
	local x = inst
	while x and x ~= workspace and x ~= game do
		local v = x:GetAttribute(attr)
		if v ~= nil and not (type(v) == "string" and v:match("^%s*$")) then return v end
		x = x.Parent
	end
	return nil
end

local function gridOf(inst)
	local set = code(inheritedAttr(inst, "PowerGrid"))
	if set then return set end
	local x = inst
	while x and x ~= game do
		if x:IsA("Model") then return gridAt((x:GetBoundingBox()).Position) end
		if x:IsA("BasePart") then return gridAt(x.Position) end
		if x:IsA("Attachment") then return gridAt(x.WorldPosition) end
		x = x.Parent
	end
	return nil
end

-- One colour per grid code, the same every time.
local function gridColour(g)
	local h = 0
	for i = 1, #g do h = (h * 31 + string.byte(g, i)) % 360 end
	return Color3.fromHSV(h / 360, 0.55, 1)
end

-- "needs power (grid B)", for a thing's label; nil when it does not.
local function powerNote(inst)
	if inheritedAttr(inst, "NeedsPower") ~= true then return nil end
	local g = gridOf(inst)
	return g and ("NEEDS POWER  (grid %s)"):format(g) or "NEEDS POWER  -- but it is on no grid"
end

local function drawPower(wanted)
	for _, region in ipairs(CollectionService:GetTagged("GlacierRegion")) do
		local g = code(region:GetAttribute("Power_Grid"))
		if g and region:IsDescendantOf(workspace) and region:GetAttribute("IsDefault") ~= true then
			local lo, hi = regionBox(region)
			if lo then
				local mid = (lo + hi) / 2
				boxLines(wire("power"), CFrame.new(mid), hi - lo)
				local dark = tonumber(region:GetAttribute("Power_Dark"))
				label(region, ("GRID %s%s"):format(g, dark and ("  (dark %g)"):format(dark) or ""),
					gridColour(g), Vector3.new(mid.X, hi.Y + 1, mid.Z))
				wanted.labels[region] = true
			end
		end
	end
	for _, tag in ipairs({ "PowerBreaker", "PowerSource" }) do
		for _, switch in ipairs(CollectionService:GetTagged(tag)) do
			if inWorld(switch) then
				local g = gridOf(switch)
				local state = switch:GetAttribute("PowerBroken") == true and "BROKEN" or
					(switch:GetAttribute("PowerOn") == false and "off" or "on")
				local repair = switch:GetAttribute("PowerRepair")
				local text = ("%s  grid %s  %s%s"):format(tag == "PowerBreaker" and "BREAKER" or "GENERATOR",
					g or "?? (none)", state,
					(state == "BROKEN" and type(repair) == "string" and repair ~= "") and ("  (mend: " .. repair .. ")") or "")
				label(switch, text, g and gridColour(g) or COLOURS.locked)
				wanted.labels[switch] = true
			end
		end
	end
	for _, inst in ipairs(CollectionService:GetTagged("EmergencyLight")) do
		if inWorld(inst) and not wanted.labels[inst] then
			local g = gridOf(inst)
			label(inst, ("EMERGENCY  grid %s"):format(g or "?? (none)"), g and gridColour(g) or COLOURS.locked)
			wanted.labels[inst] = true
		end
	end
end

local function drawMover(mover, wanted, saveIds, cats)
	local pivot, size, boxRel = pivotAndSize(mover)
	if not pivot then return end
	local home = mover:GetAttribute("MoverHome")
	if typeof(home) ~= "CFrame" then home = pivot end
	local mode = mover:GetAttribute("MoverMode") or "loop"
	local lines = {}

	if not cats.movers then
		-- only the lock and the save, below
	elseif mode == "spin" then
		local rate = num(mover, "MoverSpin", 30)
		local r = math.max(size.X, size.Z) / 2 + 1
		local w = wire("path")
		local prev
		for i = 0, 24 do
			local a = i / 24 * math.pi * 2
			local p = (home * CFrame.new(math.cos(a) * r, size.Y / 2 + 0.3, math.sin(a) * r)).Position
			if prev then w:AddLine(prev, p) end
			prev = p
		end
		table.insert(lines, ("MOVER spin  %g deg/s"):format(rate))
	else
		local offset = v3(mover, "MoverOffset", Vector3.new(0, 10, 0))
		local turn = v3(mover, "MoverTurn", Vector3.zero)
		local far = home * CFrame.new(offset)
			* CFrame.Angles(math.rad(turn.X), math.rad(turn.Y), math.rad(turn.Z))
		wire("path"):AddLine(home.Position, far.Position)
		-- The ghost: where it ends up.
		local ghost = ghosts[mover]
		if not ghost or not ghost.Parent then
			ghost = Instance.new("BoxHandleAdornment")
			ghost.Adornee = workspace.Terrain
			ghost.AlwaysOnTop = false
			ghost.ZIndex = 1
			ghost.Transparency = 0.7
			ghost.Color3 = COLOURS.path
			ghost.Parent = folder
			ghosts[mover] = ghost
		end
		ghost.CFrame = far * boxRel
		ghost.Size = size
		wanted.ghosts[mover] = true

		local time = num(mover, "MoverTime", 3)
		if mode == "toggle" then
			local verbs = mover:GetAttribute("MoverVerbs")
			table.insert(lines, ("%s toggle  %gs  %s%s"):format(
				mover:GetAttribute("MoverUse") == false and "MOVER" or "DOOR", time,
				(type(verbs) == "string" and verbs ~= "") and verbs or "Open,Close",
				mover:GetAttribute("MoverUse") == false and "  (buttons only)" or ""))
		else
			table.insert(lines, ("MOVER loop  %gs, wait %gs"):format(time, num(mover, "MoverWait", 1)))
		end

	end

	-- A lock: which side opens it.
	if cats.locks and mover:GetAttribute("MoverLocked") == true then
		local side = mover:GetAttribute("MoverUnlockSide")
		local axis = mover:GetAttribute("MoverAxis")
		local s = size
		if axis ~= "X" and axis ~= "Z" then axis = s.X < s.Z and "X" or "Z" end
		local facing = axis == "X" and home.RightVector or home.LookVector
		local centre = (home * boxRel).Position
		if side == "front" or side == "back" then
			local toward = side == "front" and facing or -facing
			arrow(wire("unlock"), centre, toward, 3)
			arrow(wire("locked"), centre, -toward, 1.5)
			table.insert(lines, ("LOCKED -- unlocks from the %s (green)"):format(side))
		else
			arrow(wire("locked"), centre, facing, 1.5)
			arrow(wire("locked"), centre, -facing, 1.5)
			table.insert(lines, "LOCKED both sides -- a console (MoverUnlock) or a script")
		end
	end

	if cats.power then
		local note = powerNote(mover)
		if note then table.insert(lines, note) end
	end

	local colour = nil
	if cats.saved and mover:GetAttribute("SaveState") == true then
		local id = saveIdOf(mover)
		local dup = (saveIds[id] or 0) > 1
		table.insert(lines, (dup and "SAVED as %s -- SHARED WITH ANOTHER" or "SAVED as %s"):format(
			mover:GetAttribute("SaveId") and id or "its path"))
		if dup then colour = COLOURS.locked end
	end
	if #lines > 0 then
		label(mover, table.concat(lines, "\n"), colour)
		wanted.labels[mover] = true
	end
end

local function drawButton(button, wanted, cats)
	local link = button:FindFirstChild("Mover")
	local named = button:GetAttribute("CallMover")
	if not cats.calls or not (link and link:IsA("ObjectValue")) and not (type(named) == "string" and named ~= "") then
		local note = cats.power and powerNote(button)
		if note then
			label(button, note, COLOURS.power)
			wanted.labels[button] = true
		end
		return
	end
	local mover = calledBy(button)
	local pivot = pivotAndSize(button)
	if not pivot then return end
	if mover then
		local mp, _, rel = pivotAndSize(mover)
		if mp then wire("call"):AddLine(pivot.Position, (mp * rel).Position) end
		local goTo = button:GetAttribute("MoverGoTo")
		local text = ("%s -> %s%s"):format(button:GetAttribute("MoverUnlock") == true and "CONSOLE (unlocks)" or "CALL",
			mover.Name, type(goTo) == "number" and (" (to " .. tostring(goTo) .. ")") or " (other end)")
		local note = cats.power and powerNote(button)
		if note then text = text .. "\n" .. note end
		label(button, text, COLOURS.call)
	else
		label(button, ("CALL -> %s: no mover of that name"):format(tostring(named or "?")), COLOURS.locked)
	end
	wanted.labels[button] = true
end

local function drawTrigger(part, wanted, cats)
	if not part:IsA("BasePart") then return end
	boxLines(wire("trigger"), part.CFrame, part.Size)
	local bits = { "TRIGGER " .. tostring(part:GetAttribute("TriggerFor") or "players") }
	local hurt = tonumber(part:GetAttribute("HurtPerSecond"))
	if hurt and hurt > 0 then
		table.insert(bits, ("hurt %g/s (%s)"):format(hurt, tostring(part:GetAttribute("HurtCause") or "hazard")))
	end
	local over = part:GetAttribute("TriggerUpsideDown")
	if over ~= nil and over ~= "" then
		table.insert(bits, "upside down: " .. (over == true and "on" or over == false and "off" or tostring(over)))
	end
	if part:GetAttribute("TriggerOnce") == true then table.insert(bits, "once") end
	if part:GetAttribute("TriggerEnabled") == false then table.insert(bits, "OFF") end
	if part:FindFirstChild("Behavior") then table.insert(bits, "+script") end
	if cats and cats.power and part:GetAttribute("NeedsPower") == true then
		table.insert(bits, "needs power (" .. tostring(gridOf(part) or "no grid") .. ")")
	end
	local message = part:GetAttribute("TriggerMessage")
	local text = table.concat(bits, "  ")
	if type(message) == "string" and message ~= "" then text = text .. "\n\"" .. message .. "\"" end
	label(part, text, COLOURS.trigger)
	wanted.labels[part] = true
end

local function drawLadder(part)
	if not part:IsA("BasePart") then return end
	local s = part.Size
	-- The broad faces (as Physics picks them): across the thinner horizontal axis.
	local axis = s.X < s.Z and part.CFrame.RightVector or part.CFrame.LookVector
	local half = (s.X < s.Z) and s.X / 2 or s.Z / 2
	local w = wire("ladder")
	local c = part.Position
	arrow(w, c + axis * half, axis, 1.5)
	arrow(w, c - axis * half, -axis, 1.5)
end

local function posOf(inst)
	if inst:IsA("BasePart") then return inst.Position end
	if inst:IsA("Model") then return inst:GetPivot().Position end
	if inst:IsA("Attachment") then return inst.WorldPosition end
	local part = inst:FindFirstChildWhichIsA("BasePart", true)
	return part and part.Position or nil
end

-- Every tag's link attributes (MapTags `link`): a line from each tagged thing
-- to what it names, or (dimmer) to the nearest when it names none and the
-- tag uses the nearest.
local function drawLinks(wanted)
	local ok, defs = pcall(Registry.Definitions)
	if not ok then return end
	for _, def in ipairs(defs) do
		for _, attr in ipairs(def.attributes) do
			if attr.link and not string.find(def.name, "*", 1, true) then
				local byName = Attributes.LinkTargets(attr)
				local all = {}
				for name, list in pairs(byName) do
					for _, t in ipairs(list) do
						if posOf(t) then
							table.insert(all, t)
							if not wanted.labels[t] then
								label(t, name, COLOURS.link)
								wanted.labels[t] = true
							end
						end
					end
				end
				for _, inst in ipairs(CollectionService:GetTagged(def.name)) do
					local from = inWorld(inst) and posOf(inst)
					if from then
						local named, missing = {}, {}
						for _, name in ipairs(Attributes.LinkNames(attr, inst:GetAttribute(attr.name))) do
							if byName[name] then
								table.insert(named, name)
								for _, t in ipairs(byName[name]) do
									local to = posOf(t)
									if to and (to - from).Magnitude > 0.1 then
										arrow(wire("link"), from, (to - from).Unit, (to - from).Magnitude)
									end
								end
							else
								table.insert(missing, name)
							end
						end
						local text
						if #named > 0 then
							text = ("%s: %s"):format(attr.name, table.concat(named, ", "))
						elseif attr.nearest and #all > 0 then
							local best, bestD = nil, math.huge
							for _, t in ipairs(all) do
								local d = (posOf(t) - from).Magnitude
								if d < bestD then best, bestD = t, d end
							end
							if bestD > 0.1 then
								local to = posOf(best)
								arrow(wire("linkNear"), from, (to - from).Unit, bestD)
							end
							text = ("%s: nearest (%s)"):format(attr.name, best.Name)
						else
							text = ("%s: nothing"):format(attr.name)
						end
						if #missing > 0 then
							text = text .. (" -- NO %s CALLED %s"):format(attr.link, table.concat(missing, ", "))
						end
						if not wanted.labels[inst] then
							label(inst, text, #missing > 0 and COLOURS.locked or COLOURS.link)
							wanted.labels[inst] = true
						end
					end
				end
			end
		end
	end
end

-- A JUMP PAD's flight (GlacierModules/JumpPads, the same curve): from its
-- top, bent by Curve1 and Curve2, to Landing -- the handles dimmer.
local function padCurve(pad)
	local land = pad:FindFirstChild("Landing")
	if not (land and land:IsA("Attachment")) then return nil end
	local p0 = (pad.CFrame * CFrame.new(0, pad.Size.Y / 2, 0)).Position
	local p3 = land.WorldPosition
	local a, b = pad:FindFirstChild("Curve1"), pad:FindFirstChild("Curve2")
	a = (a and a:IsA("Attachment")) and a or nil
	b = (b and b:IsA("Attachment")) and b or nil
	if a and b then return p0, a.WorldPosition, b.WorldPosition, p3 end
	local span = Vector3.new(p3.X - p0.X, 0, p3.Z - p0.Z).Magnitude
	local h = tonumber(pad:GetAttribute("Height")) or math.max(span / 3, 8)
	local top = math.max(p0.Y, p3.Y) + h
	local c1 = a and a.WorldPosition or Vector3.new(p0.X, top, p0.Z):Lerp(p3, 0.15)
	local c2 = b and b.WorldPosition or Vector3.new(p3.X, top, p3.Z):Lerp(p0, 0.15)
	return p0, Vector3.new(c1.X, math.max(c1.Y, top), c1.Z), Vector3.new(c2.X, math.max(c2.Y, top), c2.Z), p3
end

local function drawJumpPad(pad, wanted)
	if not pad:IsA("BasePart") then return end
	local w = wire("jumppads")
	boxLines(w, pad.CFrame, pad.Size)
	local p0, p1, p2, p3 = padCurve(pad)
	if not p0 then
		label(pad, "JUMP PAD: no Landing attachment -- it throws nobody", COLOURS.locked)
		wanted.labels[pad] = true
		return
	end
	local last = p0
	for i = 1, 32 do
		local t = i / 32
		local u = 1 - t
		local p = p0 * (u * u * u) + p1 * (3 * u * u * t) + p2 * (3 * u * t * t) + p3 * (t * t * t)
		w:AddLine(last, p)
		last = p
	end
	-- Where it lands, and the curve's handles.
	w:AddLine(p3 + Vector3.new(-1.5, 0, 0), p3 + Vector3.new(1.5, 0, 0))
	w:AddLine(p3 + Vector3.new(0, 0, -1.5), p3 + Vector3.new(0, 0, 1.5))
	local hw = wire("jumpHandles")
	hw:AddLine(p0, p1)
	hw:AddLine(p3, p2)
	local who = tostring(pad:GetAttribute("Who") or "Both")
	local charge = tonumber(pad:GetAttribute("Charge")) or 0
	local text = ("JUMP PAD %s, %.1f s flight%s%s%s"):format(who, tonumber(pad:GetAttribute("Time")) or 1.2,
		charge > 0 and (", stand %.1f s"):format(charge) or ", at once",
		(tonumber(pad:GetAttribute("ActiveFor")) or 0) > 0 and (", live %.1f s"):format(pad:GetAttribute("ActiveFor")) or "",
		(tonumber(pad:GetAttribute("Cooldown")) or 0) > 0 and (", rests %.1f s"):format(pad:GetAttribute("Cooldown")) or "")
	label(pad, text, COLOURS.jumppads)
	wanted.labels[pad] = true
end

-- A CONVEYOR (GlacierModules/Conveyors): its top face, and arrows down the
-- middle of it the way it runs -- the part's front, or its back with a Speed
-- under 0. The top is whichever face looks up.
local function drawConveyor(part, wanted)
	if not part:IsA("BasePart") then return end
	local speed = tonumber(part:GetAttribute("Speed")) or 8
	local slide = part:GetAttribute("Slide") == true
	local stopped = part:GetAttribute("Enabled") == false or speed == 0
	local cf, s = part.CFrame, part.Size
	local best, up, high = -2, cf.UpVector, s.Y / 2
	for _, f in ipairs({ { cf.UpVector, s.Y / 2 }, { -cf.UpVector, s.Y / 2 }, { cf.RightVector, s.X / 2 }, { -cf.RightVector, s.X / 2 },
		{ cf.LookVector, s.Z / 2 }, { -cf.LookVector, s.Z / 2 } }) do
		if f[1].Y > best then best, up, high = f[1].Y, f[1], f[2] end
	end
	local way = cf.LookVector * (speed < 0 and -1 or 1)
	way = way - up * way:Dot(up)
	local dead = way.Magnitude < 0.05
	local w = wire(dead and "locked" or "conveyors")
	boxLines(w, cf, s)
	if not dead then
		way = way.Unit
		local side = way:Cross(up).Unit
		local wide = math.abs(side:Dot(cf.RightVector)) > 0.7 and s.X or s.Y
		local head = math.min(wide * 0.35, 2)
		local n = math.clamp(math.floor(s.Z / 6 + 0.5), 1, 24)
		local top = cf.Position + up * (high + 0.1)
		for i = 1, n do
			local tip = top + way * ((i - 0.5) / n - 0.5) * s.Z + way * head * 0.5
			w:AddLine(tip, tip - way * head + side * head)
			w:AddLine(tip, tip - way * head - side * head)
		end
		w:AddLine(top - way * s.Z * 0.5, top + way * s.Z * 0.5)
	end
	local text = dead and "CONVEYOR: its front faces into the floor -- it carries nobody"
		or ("%s %g studs/s%s"):format(slide and "SLIDE" or "CONVEYOR", math.abs(speed), stopped and " (stopped)" or "")
	label(part, text, dead and COLOURS.locked or COLOURS.conveyors)
	wanted.labels[part] = true
end

-- (`only`: of the parts in it, those this says yes to.)
local function drawClipTag(tag, colourName, only)
	local w = wire(colourName)
	for _, inst in ipairs(CollectionService:GetTagged(tag)) do
		if inWorld(inst) then
			if inst:IsA("BasePart") then
				boxLines(w, inst.CFrame, inst.Size)
			else
				for _, d in ipairs(inst:GetDescendants()) do
					if d:IsA("BasePart") and (not only or only(d)) then boxLines(w, d.CFrame, d.Size) end
				end
			end
		end
	end
end

-- `cats`: [key] = false for what is switched off (CATEGORIES); all on when nil.
function DebugView.Sync(parent, on, catsOff)
	folder = parent
	local cats = {}
	for _, c in ipairs(DebugView.CATEGORIES) do cats[c.key] = not (catsOff and catsOff[c.key] == false) end
	for _, w in pairs(wires) do
		if w.Parent then w:Clear() end
	end
	local wanted = { ghosts = {}, labels = {} }
	if on and folder then
		-- Who shares a save id, first.
		local saveIds = {}
		for _, tag in ipairs({ "Mover", "GlacierUse" }) do
			for _, inst in ipairs(CollectionService:GetTagged(tag)) do
				if inWorld(inst) and inst:GetAttribute("SaveState") == true then
					local id = saveIdOf(inst)
					saveIds[id] = (saveIds[id] or 0) + 1
				end
			end
		end
		for _, mover in ipairs(CollectionService:GetTagged("Mover")) do
			if inWorld(mover) then drawMover(mover, wanted, saveIds, cats) end
		end
		for _, button in ipairs(CollectionService:GetTagged("GlacierUse")) do
			if inWorld(button) and not wanted.labels[button] then
				if cats.calls or cats.power then drawButton(button, wanted, cats) end
				if cats.saved and not wanted.labels[button] and button:GetAttribute("SaveState") == true then
					local id = saveIdOf(button)
					local dup = (saveIds[id] or 0) > 1
					label(button, ("SAVED %s as %s%s"):format(tostring(button:GetAttribute("SaveAttributes") or "?"),
						button:GetAttribute("SaveId") and id or "its path", dup and " -- SHARED WITH ANOTHER" or ""),
						dup and COLOURS.locked or nil)
					wanted.labels[button] = true
				end
			end
		end
		if cats.triggers then
			for _, part in ipairs(CollectionService:GetTagged("Trigger")) do
				if inWorld(part) then drawTrigger(part, wanted, cats) end
			end
		end
		if cats.ladders then
			for _, part in ipairs(CollectionService:GetTagged("Ladder")) do
				if inWorld(part) then drawLadder(part) end
			end
		end
		if cats.power then drawPower(wanted) end
		if cats.water then
			for _, part in ipairs(CollectionService:GetTagged("Water")) do
				if inWorld(part) and part:IsA("BasePart") then boxLines(wire("water"), part.CFrame, part.Size) end
			end
		end
		-- The invisible boxes props are walked on (Props tab).
		if cats.clips then
			for _, part in ipairs(CollectionService:GetTagged("PlayerClip")) do
				if inWorld(part) and part:IsA("BasePart") then boxLines(wire("clips"), part.CFrame, part.Size) end
			end
		end
		if cats.pclips then drawClipTag("PlayerOnlyClip", "pclips") end
		if cats.nclips then drawClipTag("NPCClip", "nclips") end
		if cats.barriers then drawClipTag("DeathBarrier", "barriers") end
		if cats.meshes then
			drawClipTag("WalkMesh", "meshes", function(d)
				return (d:IsA("MeshPart") or d:IsA("PartOperation")) and d.CanCollide
			end)
		end
		if cats.jumppads then
			for _, pad in ipairs(CollectionService:GetTagged("JumpPad")) do
				if inWorld(pad) then drawJumpPad(pad, wanted) end
			end
		end
		if cats.conveyors then
			for _, part in ipairs(CollectionService:GetTagged("Conveyor")) do
				if inWorld(part) then drawConveyor(part, wanted) end
			end
		end
		if cats.links then drawLinks(wanted) end
	end
	for mover, ghost in pairs(ghosts) do
		if not wanted.ghosts[mover] then
			ghost:Destroy()
			ghosts[mover] = nil
		end
	end
	for inst, gui in pairs(labels) do
		if not wanted.labels[inst] then
			gui:Destroy()
			labels[inst] = nil
		end
	end
end

function DebugView.Clear()
	for _, w in pairs(wires) do w:Destroy() end
	wires = {}
	for _, g in pairs(ghosts) do g:Destroy() end
	ghosts = {}
	for _, l in pairs(labels) do l:Destroy() end
	labels = {}
end

return DebugView
