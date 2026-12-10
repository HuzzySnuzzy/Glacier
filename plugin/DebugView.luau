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
--
-- Worked out here from the attributes, as the engine works them out
-- (ReplicatedStorage.Movers) -- not by requiring the engine, whose clock
-- would start writing to the place while you edit it.

local CollectionService = game:GetService("CollectionService")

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
}

local COLOURS = {
	path = Color3.fromRGB(255, 210, 60),
	unlock = Color3.fromRGB(90, 230, 110),
	locked = Color3.fromRGB(255, 80, 70),
	call = Color3.fromRGB(80, 210, 255),
	trigger = Color3.fromRGB(255, 150, 40),
	ladder = Color3.fromRGB(190, 130, 70),
	water = Color3.fromRGB(70, 140, 255),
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

local function label(inst, text, colour)
	local adornee = inst:IsA("BasePart") and inst
		or (inst:IsA("Model") and (inst.PrimaryPart or inst:FindFirstChildWhichIsA("BasePart", true)))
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
	gui.StudsOffsetWorldSpace = Vector3.new(0, adornee.Size.Y / 2 + 1.6, 0)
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

local function drawButton(button, wanted)
	local link = button:FindFirstChild("Mover")
	local named = button:GetAttribute("CallMover")
	if not (link and link:IsA("ObjectValue")) and not (type(named) == "string" and named ~= "") then return end
	local mover = calledBy(button)
	local pivot = pivotAndSize(button)
	if not pivot then return end
	if mover then
		local mp, _, rel = pivotAndSize(mover)
		if mp then wire("call"):AddLine(pivot.Position, (mp * rel).Position) end
		local goTo = button:GetAttribute("MoverGoTo")
		local text = ("%s -> %s%s"):format(button:GetAttribute("MoverUnlock") == true and "CONSOLE (unlocks)" or "CALL",
			mover.Name, type(goTo) == "number" and (" (to " .. tostring(goTo) .. ")") or " (other end)")
		label(button, text, COLOURS.call)
	else
		label(button, ("CALL -> %s: no mover of that name"):format(tostring(named or "?")), COLOURS.locked)
	end
	wanted.labels[button] = true
end

local function drawTrigger(part, wanted)
	if not part:IsA("BasePart") then return end
	boxLines(wire("trigger"), part.CFrame, part.Size)
	local bits = { "TRIGGER " .. tostring(part:GetAttribute("TriggerFor") or "players") }
	local hurt = tonumber(part:GetAttribute("HurtPerSecond"))
	if hurt and hurt > 0 then
		table.insert(bits, ("hurt %g/s (%s)"):format(hurt, tostring(part:GetAttribute("HurtCause") or "hazard")))
	end
	if part:GetAttribute("TriggerOnce") == true then table.insert(bits, "once") end
	if part:GetAttribute("TriggerEnabled") == false then table.insert(bits, "OFF") end
	if part:FindFirstChild("Behavior") then table.insert(bits, "+script") end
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
				if cats.calls then drawButton(button, wanted) end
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
				if inWorld(part) then drawTrigger(part, wanted) end
			end
		end
		if cats.ladders then
			for _, part in ipairs(CollectionService:GetTagged("Ladder")) do
				if inWorld(part) then drawLadder(part) end
			end
		end
		if cats.water then
			for _, part in ipairs(CollectionService:GetTagged("Water")) do
				if inWorld(part) and part:IsA("BasePart") then boxLines(wire("water"), part.CFrame, part.Size) end
			end
		end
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
