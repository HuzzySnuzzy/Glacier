-- ModuleScript: MuzzleTools
-- WHERE A GUN'S SHOTS AND CASES LEAVE IT: the two Attachments the engine
-- looks for on a weapon's model --
--
--   MuzzleAttachment  rounds, tracers and the muzzle flash leave from it.
--                     Put here facing down the barrel (its LookVector), its
--                     top up -- the way the flash's smoke drifts.
--   ShellEject        spent cases fly out along its yellow arrow (Axis),
--                     a little up (Player/Shells).
--
-- GUESS puts them by the model's shape, held as the hands hold it (its
-- GripAttachment; ShotTest.Held): the muzzle on the front face of whatever
-- reaches furthest forward, the port on the right side a little ahead of
-- the grip, at the barrel's height, its arrow pointing out to the right.
--
-- PLACE BY HAND puts a copy of the gun in the workspace (never saved with
-- the place), side on, its right towards the camera, with both points
-- shown; Studio's Move and Rotate tools move them, and Save copies where
-- they are back onto the weapon's own model -- the same parts when it can
-- tell, else its handle. Every change is one Ctrl+Z.

local Selection = game:GetService("Selection")
local CoreGui = game:GetService("CoreGui")

local UI = require(script.Parent.UI)
local History = require(script.Parent.History)
local ShotTest = require(script.Parent.ShotTest)
local Backdrop = require(script.Parent.Backdrop)

local MuzzleTools = {}

local MUZZLE, EJECT = "MuzzleAttachment", "ShellEject"
local LABEL = { [MUZZLE] = "Muzzle", [EJECT] = "Shell eject" }
local COLOR = { [MUZZLE] = Color3.fromRGB(255, 130, 50), [EJECT] = Color3.fromRGB(255, 220, 60) }
local SPOT = Vector3.new(0, 2100, 400)   -- where the hand-placing copy is put: far above the map

local edit = nil   -- placing by hand: { source, copy, folder, gui, conns, cam }

local function handleOf(model)
	return model and (model.PrimaryPart or model:FindFirstChildWhichIsA("BasePart", true)) or nil
end

local function pointOf(model, name)
	local a = model and model:FindFirstChild(name, true)
	if a and a:IsA("Attachment") then return a end
	return nil
end

--=====================================================================
-- THE GUESS
--=====================================================================

-- The gun's forward, up and right, in the world, as it stands now.
local function axesNow(model)
	local held, byGrip = ShotTest.Held(model)
	local toNow = model:GetPivot() * held:Inverse()
	local f = toNow:VectorToWorldSpace(Vector3.xAxis).Unit
	local u = toNow:VectorToWorldSpace(Vector3.yAxis).Unit
	return f, u, f:Cross(u), byGrip
end

local function partsOf(model)
	local seen, all = {}, {}
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("BasePart") then
			table.insert(all, d)
			if d.Transparency < 1 then table.insert(seen, d) end
		end
	end
	return #seen > 0 and seen or all
end

-- How far each part reaches along f, u and r.
local function spansOf(list, f, u, r)
	local out = {}
	for _, p in ipairs(list) do
		local s = { part = p, f0 = math.huge, f1 = -math.huge, u0 = math.huge, u1 = -math.huge, r0 = math.huge, r1 = -math.huge }
		local h = p.Size / 2
		for _, x in ipairs({ -1, 1 }) do
			for _, y in ipairs({ -1, 1 }) do
				for _, z in ipairs({ -1, 1 }) do
					local c = p.CFrame:PointToWorldSpace(Vector3.new(h.X * x, h.Y * y, h.Z * z))
					local a, b, d = c:Dot(f), c:Dot(u), c:Dot(r)
					s.f0, s.f1 = math.min(s.f0, a), math.max(s.f1, a)
					s.u0, s.u1 = math.min(s.u0, b), math.max(s.u1, b)
					s.r0, s.r1 = math.min(s.r0, d), math.max(s.r1, d)
				end
			end
		end
		table.insert(out, s)
	end
	return out
end

-- Both points' places, in the world: { [MUZZLE] = CFrame, [EJECT] = CFrame },
-- and whether the gun's grip decided which way it points.
function MuzzleTools.Guess(model)
	local list = partsOf(model)
	if #list == 0 then return nil, "it has no parts" end
	local f, u, r, byGrip = axesNow(model)
	local spans = spansOf(list, f, u, r)

	-- The muzzle: the front face of what reaches furthest forward (of
	-- near-ties, the slimmest -- the barrel, not a sight or a stock).
	local front, back = -math.huge, math.huge
	for _, s in ipairs(spans) do
		front, back = math.max(front, s.f1), math.min(back, s.f0)
	end
	local best, bestArea = nil, math.huge
	for _, s in ipairs(spans) do
		if s.f1 >= front - 0.05 then
			local area = (s.u1 - s.u0) * (s.r1 - s.r0)
			if area < bestArea then best, bestArea = s, area end
		end
	end
	local boreU, boreR = (best.u0 + best.u1) / 2, (best.r0 + best.r1) / 2
	local muzzle = f * front + u * boreU + r * boreR

	-- The port: a little ahead of the grip (or mid-way, without one), at
	-- the barrel's height, on the right face of what is there.
	local grip = model:FindFirstChild("GripAttachment", true)
	local portF
	if grip and grip:IsA("Attachment") then
		local gf = grip.WorldPosition:Dot(f)
		portF = gf + (front - gf) * 0.25
	else
		portF = back + (front - back) * 0.5
	end
	local side = -math.huge
	for _, s in ipairs(spans) do
		if s.f0 <= portF and portF <= s.f1 and s.u0 <= boreU and boreU <= s.u1 then side = math.max(side, s.r1) end
	end
	if side == -math.huge then
		for _, s in ipairs(spans) do
			if s.f0 <= portF and portF <= s.f1 then side = math.max(side, s.r1) end
		end
	end
	if side == -math.huge then side = boreR end
	local port = f * portF + u * boreU + r * side

	-- X (yellow arrow) to the right, Y up: the muzzle then looks down the
	-- barrel, and the port's arrow points out of the right side.
	return {
		[MUZZLE] = CFrame.fromMatrix(muzzle, r, u),
		[EJECT] = CFrame.fromMatrix(port, r, u),
	}, byGrip
end

-- A point put at `world` on `model`: where it is, or new on its handle.
local function put(model, name, world, onPart)
	local att = pointOf(model, name)
	local parent = onPart or (att and att.Parent and att.Parent:IsA("BasePart") and att.Parent) or handleOf(model)
	if not parent then error("the model has no parts", 0) end
	if not att then
		att = Instance.new("Attachment")
		att.Name = name
	end
	att.Parent = parent
	att.CFrame = parent.CFrame:ToObjectSpace(world)
	return att
end

function MuzzleTools.Place(model, names)
	local places, byGrip = MuzzleTools.Guess(model)
	if not places then return false, byGrip end
	local ok, err = History.Record("Glacier: place the muzzle and shell eject of " .. model.Name, function()
		for _, name in ipairs(names) do put(model, name, places[name]) end
	end)
	if not ok then return false, err end
	return true, byGrip
end

function MuzzleTools.Remove(model, name)
	local att = pointOf(model, name)
	if not att then return false, "it has none" end
	return History.Record("Glacier: remove the " .. name .. " of " .. model.Name, function() att:Destroy() end)
end

--=====================================================================
-- PLACING BY HAND
--=====================================================================

local function marker(att, size)
	local folder = Instance.new("Folder")
	folder.Name = att.Name
	local color = COLOR[att.Name] or Color3.new(1, 1, 1)
	local dot = Instance.new("SphereHandleAdornment")
	dot.Radius = size * 0.04
	local stick = Instance.new("CylinderHandleAdornment")
	stick.Radius = size * 0.012
	stick.Height = size * 0.3
	local tip = Instance.new("SphereHandleAdornment")
	tip.Radius = size * 0.022
	for _, a in ipairs({ dot, stick, tip }) do
		a.Color3 = color
		a.AlwaysOnTop = true
		a.ZIndex = 5
		a.Transparency = 0.1
		a.Parent = folder
	end
	local tag = Instance.new("BillboardGui")
	tag.Size = UDim2.fromOffset(110, 20)
	tag.StudsOffset = Vector3.new(0, size * 0.08 + 0.3, 0)
	tag.AlwaysOnTop = true
	tag.Adornee = att
	tag.Parent = folder
	local text = Instance.new("TextLabel")
	text.BackgroundTransparency = 1
	text.Size = UDim2.fromScale(1, 1)
	text.Text = LABEL[att.Name] or att.Name
	text.TextColor3 = color
	text.TextStrokeTransparency = 0.3
	text.Font = Enum.Font.GothamBold
	text.TextSize = 14
	text.Parent = tag

	local function update()
		local part = att.Parent
		if not (part and part:IsA("BasePart")) then return end
		local cf = att.CFrame
		-- What the engine reads: the muzzle's look, the port's yellow arrow.
		local dir = att.Name == MUZZLE and cf.LookVector or cf.RightVector
		local len = stick.Height
		local mid = cf.Position + dir * (len / 2)
		for _, a in ipairs({ dot, stick, tip }) do a.Adornee = part end
		dot.CFrame = CFrame.new(cf.Position)
		stick.CFrame = CFrame.lookAt(mid, mid + dir)
		tip.CFrame = CFrame.new(cf.Position + dir * len)
	end
	update()
	local conns = {
		att:GetPropertyChangedSignal("CFrame"):Connect(update),
		att:GetPropertyChangedSignal("Parent"):Connect(update),
	}
	return folder, conns
end

function MuzzleTools.Editing()
	return edit and edit.source or nil
end

function MuzzleTools.StopEdit()
	local e = edit
	if not e then return end
	edit = nil
	for _, c in ipairs(e.conns) do c:Disconnect() end
	if e.gui then e.gui:Destroy() end
	local sel = Selection:Get()
	local keep = {}
	for _, inst in ipairs(sel) do
		if not inst:IsDescendantOf(e.folder) then table.insert(keep, inst) end
	end
	if #keep ~= #sel then Selection:Set(keep) end
	if e.folder then e.folder:Destroy() end
	local cam = workspace.CurrentCamera
	if cam and e.cam then
		cam.CFrame = e.cam.cframe
		cam.Focus = e.cam.focus
	end
end

function MuzzleTools.SelectPoint(name)
	local a = edit and pointOf(edit.copy, name)
	if a then Selection:Set({ a }) end
	return a ~= nil
end

function MuzzleTools.StartEdit(model)
	MuzzleTools.StopEdit()
	local folder = Instance.new("Folder")
	folder.Name = "GlacierPlacePoints"
	folder.Archivable = false
	local copy = model:Clone()
	for _, d in ipairs(copy:GetDescendants()) do
		if d:IsA("BasePart") then
			d.Anchored = true
		elseif d:IsA("Script") or d:IsA("LocalScript") or d:IsA("Sound") then
			d.Parent = nil
		end
	end
	-- Side on, barrel to the right, its right side facing the camera (+Z).
	copy:PivotTo(CFrame.new(SPOT) * (ShotTest.Held(copy)))
	copy.Parent = folder
	folder.Parent = workspace

	-- Points it has not got yet, guessed, so there are two to move.
	local made = {}
	local places = MuzzleTools.Guess(copy)
	for _, name in ipairs({ MUZZLE, EJECT }) do
		if not pointOf(copy, name) and places then
			put(copy, name, places[name])
			table.insert(made, LABEL[name])
		end
	end

	local boxCF, size = copy:GetBoundingBox()
	local long = math.max(size.X, size.Y, size.Z, 0.5)
	-- Black all round it, as the shot test's range is.
	Backdrop.Around(folder, boxCF.Position, long * 3 + 8)
	local gui = Instance.new("Folder")
	gui.Name = "GlacierPlacePointMarkers"
	gui.Archivable = false
	gui.Parent = CoreGui
	local conns = {}
	for _, name in ipairs({ MUZZLE, EJECT }) do
		local att = pointOf(copy, name)
		if att then
			local m, cs = marker(att, long)
			m.Parent = gui
			for _, c in ipairs(cs) do table.insert(conns, c) end
		end
	end

	local cam = workspace.CurrentCamera
	edit = { source = model, copy = copy, folder = folder, gui = gui, conns = conns,
		cam = cam and { cframe = cam.CFrame, focus = cam.Focus } or nil }
	if cam then
		local centre = boxCF.Position
		local d = long * 1.15 + 1.5
		cam.CFrame = CFrame.lookAt(centre + Vector3.new(0, d * 0.25, d), centre)
		cam.Focus = CFrame.new(centre)
	end
	MuzzleTools.SelectPoint(MUZZLE)
	return true, made
end

-- The source part that a copy's part is: the same place among the model's
-- parts, with the same name -- else nil.
local function counterpart(copy, source, part)
	local a, b = {}, {}
	for _, d in ipairs(copy:GetDescendants()) do if d:IsA("BasePart") then table.insert(a, d) end end
	for _, d in ipairs(source:GetDescendants()) do if d:IsA("BasePart") then table.insert(b, d) end end
	if #a ~= #b then return nil end
	for i, p in ipairs(a) do
		if p == part then
			if b[i].Name == p.Name then return b[i] end
			return nil
		end
	end
	return nil
end

function MuzzleTools.SaveEdit()
	local e = edit
	if not e then return false, "nothing is being placed" end
	local source = e.source
	if not (source and source.Parent) then
		MuzzleTools.StopEdit()
		return false, "the weapon's model is gone"
	end
	local saved, left = {}, {}
	local ok, err = History.Record("Glacier: place the muzzle and shell eject of " .. source.Name, function()
		local copyPivot, sourcePivot = e.copy:GetPivot(), source:GetPivot()
		for _, name in ipairs({ MUZZLE, EJECT }) do
			local a = pointOf(e.copy, name)
			if a and a.Parent and a.Parent:IsA("BasePart") then
				local world = sourcePivot * copyPivot:ToObjectSpace(a.WorldCFrame)
				put(source, name, world, counterpart(e.copy, source, a.Parent))
				table.insert(saved, LABEL[name])
			else
				table.insert(left, LABEL[name])
			end
		end
	end)
	MuzzleTools.StopEdit()
	if not ok then return false, err end
	return true, saved, left
end

--=====================================================================
-- THE SECTION (Weapons tab)
--=====================================================================

-- Which way, said of the gun: out of the right side, forward...
local function whichWay(dir, model)
	local f, u, r = axesNow(model)
	local best, word = -math.huge, "?"
	for _, c in ipairs({ { r, "out of the right side" }, { -r, "out of the left side" }, { u, "up" },
		{ -u, "down" }, { f, "forward" }, { -f, "backward" } }) do
		local d = dir:Dot(c[1])
		if d > best then best, word = d, c[2] end
	end
	return word
end

function MuzzleTools.Section(body, ctx, model)
	local sec = UI.Section(body, "3. Muzzle & shell eject", false)
	UI.Label(sec, "Where rounds, tracers and the muzzle flash leave the gun (its MuzzleAttachment, facing down the barrel) "
		.. "and where its spent cases fly out (its ShellEject, along the yellow arrow).", { dim = true, small = true })
	if not model then
		UI.Label(sec, "It has no model beside it (a Model of the same name) to put them on.", { color = "ErrorText", small = true })
		return
	end

	local editing = MuzzleTools.Editing()
	if editing then
		local row
		if editing == model then
			UI.Label(sec, "Placing by hand: a copy of " .. model.Name .. " is out in the workspace, side on, with both "
				.. "points showing -- orange the muzzle (its stick: the way it faces), yellow the shell eject (its stick: "
				.. "where cases fly). Select one, move and turn it with Studio's Move and Rotate tools, then Save.",
				{ small = true, color = "BrightText" })
			row = UI.Row(sec)
			UI.Button(row, "Select muzzle", function() MuzzleTools.SelectPoint(MUZZLE) end, { width = 110 })
			UI.Button(row, "Select eject", function() MuzzleTools.SelectPoint(EJECT) end, { width = 100 })
		else
			UI.Label(sec, "Placing " .. editing.Name .. "'s points by hand -- Save or Cancel that first.",
				{ small = true, color = "WarningText" })
		end
		row = UI.Row(sec)
		UI.Button(row, "Save", function()
			local ok, saved, left = MuzzleTools.SaveEdit()
			if ok then
				local text = "Saved " .. table.concat(saved, " and ") .. " on " .. editing.Name
				if #left > 0 then text = text .. " (" .. table.concat(left, ", ") .. ": gone from the copy -- left as it was)" end
				ctx.setStatus(text)
			else
				ctx.setStatus(tostring(saved), true)
			end
			ctx.rebuild()
		end, { width = 80, active = true })
		UI.Button(row, "Cancel", function()
			MuzzleTools.StopEdit()
			ctx.setStatus("Placing cancelled -- nothing changed")
			ctx.rebuild()
		end, { width = 80 })
		return
	end

	local handle = handleOf(model)
	for _, name in ipairs({ MUZZLE, EJECT }) do
		local att = pointOf(model, name)
		local text
		if att then
			local where = att.Parent and att.Parent.Name or "?"
			if name == MUZZLE then
				text = ("Muzzle: on %s, facing %s"):format(where, whichWay(att.WorldCFrame.LookVector, model))
				local own = 0
				for _, c in ipairs(att:GetChildren()) do
					if c:IsA("ParticleEmitter") or c:IsA("Light") then own = own + 1 end
				end
				if own > 0 then text = text .. (" -- holds %d emitter(s)/light(s) of its own: they move with it"):format(own) end
			else
				text = ("Shell eject: on %s, cases fly %s"):format(where, whichWay(att.WorldAxis, model))
			end
		else
			if name == MUZZLE then
				text = ("Muzzle: none -- rounds and the flash leave from the middle of %s"):format(handle and handle.Name or "the gun")
			else
				text = ("Shell eject: none -- cases fly out of %s's right side"):format(handle and handle.Name or "the gun")
			end
		end
		UI.Label(sec, text, { small = true, color = att and "BrightText" or "WarningText" })
	end

	local function report(ok, byGrip, what)
		if not ok then
			ctx.setStatus(tostring(byGrip), true)
		elseif byGrip then
			ctx.setStatus(what .. " put by its shape, held as the hand holds it -- check them, or Place by hand")
		else
			ctx.setStatus(what .. " put by its shape -- it has no grip, so which end is the front is a guess: check it", true)
		end
		ctx.rebuild()
	end
	local grid = UI.Grid(sec, 120, 22)
	UI.Button(grid, "Guess both", function()
		local ok, byGrip = MuzzleTools.Place(model, { MUZZLE, EJECT })
		report(ok, byGrip, "Muzzle and shell eject")
	end, { active = true })
	UI.Button(grid, "Place by hand", function()
		local ok, made = MuzzleTools.StartEdit(model)
		if ok then
			ctx.setStatus("Move the points on the copy, then Save" .. (#made > 0 and (" (" .. table.concat(made, " and ") .. " guessed to start from)") or ""))
		end
		ctx.rebuild()
	end)
	UI.Button(grid, "Guess muzzle", function()
		local ok, byGrip = MuzzleTools.Place(model, { MUZZLE })
		report(ok, byGrip, "Muzzle")
	end)
	UI.Button(grid, "Guess eject", function()
		local ok, byGrip = MuzzleTools.Place(model, { EJECT })
		report(ok, byGrip, "Shell eject")
	end)
	if pointOf(model, MUZZLE) then
		UI.Button(grid, "Remove muzzle", function()
			MuzzleTools.Remove(model, MUZZLE)
			ctx.setStatus("Muzzle removed (Ctrl+Z brings it back)")
			ctx.rebuild()
		end)
	end
	if pointOf(model, EJECT) then
		UI.Button(grid, "Remove eject", function()
			MuzzleTools.Remove(model, EJECT)
			ctx.setStatus("Shell eject removed (Ctrl+Z brings it back)")
			ctx.rebuild()
		end)
	end
	local grip = model:FindFirstChild("GripAttachment", true)
	if not (grip and grip:IsA("Attachment")) then
		UI.Label(sec, "It has no GripAttachment yet: the guesses can't tell which end is the front for sure. Lock the grip "
			.. "in step 2 first, or check them with Place by hand.", { small = true, color = "WarningText" })
	end
	UI.Label(sec, "Guess replaces where they are now (one Ctrl+Z undoes it). The Bullets tab's shot test fires from them.",
		{ dim = true, small = true })
end

return MuzzleTools
