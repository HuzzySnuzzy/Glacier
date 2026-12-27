-- ModuleScript: GunsmithPoints
-- WHERE A GUN TAKES ATTACHMENTS (ReplicatedStorage.GlacierModules.Gunsmith;
-- docs/ATTACHMENTS.md): the Attachments on the weapon's model named Optic,
-- Mag, Grip, Stock, Rail and Charm, each turned as the gun is -- its
-- LookVector down the barrel, its top up. An attachment starts there when it
-- is put on the gun; a keychain hangs from Charm.
--
-- GUESS puts them by the gun's shape, held as the hands hold it
-- (GripAttachment; ShotTest.Held): the optic on top just ahead of the grip,
-- the grip and rail under the front, the stock at the back, the keychain on
-- the right side by the grip -- and the mag on the gun's own magazine (with
-- one, the engine finds it by itself and no point is needed).
--
-- PLACE BY HAND puts a copy of the gun out in the workspace (never saved
-- with the place), side on, every point shown in its colour; Studio's Move
-- and Rotate tools move them, and Save copies them back onto the weapon's
-- own model. Every change is one Ctrl+Z.
--
-- WHICH ATTACHMENTS GO ON IT: those with a point of their own there, named
-- after the slot and it (Optic_RedDot; GunsmithPlace, the Gunsmith tab):
-- listed under their slot, to take off. The weapon module's `attachments` can
-- still say no: any of them (left out), none (false), or only some by name.
--
-- Plain Lua 5.1 (the plugin's rule).

local Selection = game:GetService("Selection")
local CoreGui = game:GetService("CoreGui")

local UI = require(script.Parent.UI)
local History = require(script.Parent.History)
local ShotTest = require(script.Parent.ShotTest)
local Backdrop = require(script.Parent.Backdrop)

local GunsmithPoints = {}

-- { point name, slot, label }
local POINTS = {
	{ "Optic", "optic", "Optic" },
	{ "Mag", "mag", "Magazine" },
	{ "Grip", "grip", "Grip" },
	{ "Stock", "stock", "Stock" },
	{ "Rail", "rail", "Laser / light" },
	{ "Charm", "charm", "Keychain" },
}
local COLOR = {
	Optic = Color3.fromRGB(90, 200, 255), Mag = Color3.fromRGB(255, 200, 80), Grip = Color3.fromRGB(120, 230, 120),
	Stock = Color3.fromRGB(220, 140, 255), Rail = Color3.fromRGB(255, 80, 80), Charm = Color3.fromRGB(255, 160, 220),
	-- An attachment's own points (the Gunsmith tab's placing).
	AimPoint = Color3.fromRGB(80, 255, 230), Emitter = Color3.fromRGB(255, 120, 60),
}
local SPOT = Vector3.new(0, 2100, -400)   -- where the hand-placing copy goes: far above the map
local MAG_WORDS = { "mag", "clip", "drum" }
local NOT_MAG = { "magnum", "magnet", "magnif" }

local edit = nil

local function handleOf(model)
	return model and (model.PrimaryPart or model:FindFirstChildWhichIsA("BasePart", true)) or nil
end

local function pointOf(model, name)
	if not model then return nil end
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("Attachment") and d.Name == name then
			-- Not one inside an attachment's own model.
			local inside = false
			local node = d.Parent
			while node and node ~= model do
				if string.sub(node.Name, 1, 9) == "Gunsmith_" then inside = true end
				node = node.Parent
			end
			if not inside then return d end
		end
	end
	return nil
end

local function isMagName(name)
	name = string.lower(name)
	for _, w in ipairs(NOT_MAG) do
		if string.find(name, w, 1, true) then return false end
	end
	for _, w in ipairs(MAG_WORDS) do
		if string.find(name, w, 1, true) then return true end
	end
	return false
end

-- The gun's own magazine, as the engine finds it (Gunsmith.PointOf).
function GunsmithPoints.MagPart(model)
	if not model then return nil end
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("Motor6D") and isMagName(d.Name) and d.Part1 and d.Part1:IsDescendantOf(model) then return d.Part1 end
	end
	local best, bestV = nil, -1
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("BasePart") and isMagName(d.Name) then
			local v = d.Size.X * d.Size.Y * d.Size.Z
			if v > bestV then best, bestV = d, v end
		end
	end
	return best
end

--=====================================================================
-- THE GUESS
--=====================================================================

local function axesNow(model)
	local held, byGrip = ShotTest.Held(model)
	local toNow = model:GetPivot() * held:Inverse()
	local f = toNow:VectorToWorldSpace(Vector3.xAxis).Unit
	local u = toNow:VectorToWorldSpace(Vector3.yAxis).Unit
	return f, u, f:Cross(u), byGrip
end

local function spansOf(model, f, u, r)
	local list = {}
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("BasePart") and d.Transparency < 1 then table.insert(list, d) end
	end
	if #list == 0 then
		for _, d in ipairs(model:GetDescendants()) do
			if d:IsA("BasePart") then table.insert(list, d) end
		end
	end
	local out = {}
	for _, p in ipairs(list) do
		local s = { f0 = math.huge, f1 = -math.huge, u0 = math.huge, u1 = -math.huge, r0 = math.huge, r1 = -math.huge }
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

-- Every point's place in the world: { Optic = CFrame, ... }, and whether
-- the gun's grip said which way is forward.
function GunsmithPoints.Guess(model)
	local f, u, r, byGrip = axesNow(model)
	local spans = spansOf(model, f, u, r)
	if #spans == 0 then return nil, "it has no parts" end
	local front, back, top, bottom = -math.huge, math.huge, -math.huge, math.huge
	for _, s in ipairs(spans) do
		front, back = math.max(front, s.f1), math.min(back, s.f0)
		top, bottom = math.max(top, s.u1), math.min(bottom, s.u0)
	end
	-- The bore: the middle of the slimmest thing at the very front.
	local best, bestArea = nil, math.huge
	for _, s in ipairs(spans) do
		if s.f1 >= front - 0.05 then
			local area = (s.u1 - s.u0) * (s.r1 - s.r0)
			if area < bestArea then best, bestArea = s, area end
		end
	end
	local boreU, boreR = (best.u0 + best.u1) / 2, (best.r0 + best.r1) / 2
	local grip = model:FindFirstChild("GripAttachment", true)
	local gf = (grip and grip:IsA("Attachment")) and grip.WorldPosition:Dot(f) or (back + (front - back) * 0.35)

	local function topAt(at)
		local v = -math.huge
		for _, s in ipairs(spans) do
			if s.f0 <= at and at <= s.f1 and s.r0 <= boreR and boreR <= s.r1 then v = math.max(v, s.u1) end
		end
		return v > -math.huge and v or top
	end
	local function bottomAt(at)
		local v = math.huge
		for _, s in ipairs(spans) do
			if s.f0 <= at and at <= s.f1 and s.r0 <= boreR and boreR <= s.r1 then v = math.min(v, s.u0) end
		end
		return v < math.huge and v or bottom
	end
	local function rightAt(at)
		local v = -math.huge
		for _, s in ipairs(spans) do
			if s.f0 <= at and at <= s.f1 then v = math.max(v, s.r1) end
		end
		return v > -math.huge and v or boreR
	end
	local function at(af, au, ar) return CFrame.fromMatrix(f * af + u * au + r * ar, r, u) end

	local opticF = gf + (front - gf) * 0.18
	local gripF = gf + (front - gf) * 0.42
	local railF = gf + (front - gf) * 0.62
	local charmF = gf + (front - gf) * 0.05
	local places = {
		Optic = at(opticF, topAt(opticF), boreR),
		Grip = at(gripF, bottomAt(gripF), boreR),
		Rail = at(railF, bottomAt(railF), boreR),
		Stock = at(back, boreU, boreR),
		Charm = at(charmF, boreU - (boreU - bottom) * 0.35, rightAt(charmF)),
	}
	local mag = GunsmithPoints.MagPart(model)
	if mag then
		places.Mag = CFrame.fromMatrix(mag.Position, r, u)
	else
		local magF = gf + (front - gf) * 0.22
		places.Mag = at(magF, bottomAt(magF), boreR)
	end
	return places, byGrip
end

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

function GunsmithPoints.Place(model, names)
	local places, byGrip = GunsmithPoints.Guess(model)
	if not places then return false, byGrip end
	local ok, err = History.Record("Glacier: attachment points of " .. model.Name, function()
		for _, name in ipairs(names) do
			-- The magazine's point: on the magazine itself, so it moves with it.
			local onPart = nil
			if name == "Mag" then onPart = GunsmithPoints.MagPart(model) end
			put(model, name, places[name], onPart)
		end
	end)
	if not ok then return false, err end
	return true, byGrip
end

function GunsmithPoints.Remove(model, name)
	local att = pointOf(model, name)
	if not att then return false, "it has none" end
	return History.Record("Glacier: remove the " .. name .. " point of " .. model.Name, function() att:Destroy() end)
end

--=====================================================================
-- PLACING BY HAND
--=====================================================================

local function marker(att, size)
	local folder = Instance.new("Folder")
	folder.Name = att.Name
	local color = COLOR[att.Name] or Color3.new(1, 1, 1)
	local dot = Instance.new("SphereHandleAdornment")
	dot.Radius = size * 0.035
	local fwd = Instance.new("CylinderHandleAdornment")
	fwd.Radius = size * 0.01
	fwd.Height = size * 0.22
	local up = Instance.new("CylinderHandleAdornment")
	up.Radius = size * 0.008
	up.Height = size * 0.12
	for _, a in ipairs({ dot, fwd, up }) do
		a.Color3 = color
		a.AlwaysOnTop = true
		a.ZIndex = 5
		a.Transparency = 0.1
		a.Parent = folder
	end
	up.Transparency = 0.45
	local tag = Instance.new("BillboardGui")
	tag.Size = UDim2.fromOffset(110, 20)
	tag.StudsOffset = Vector3.new(0, size * 0.06 + 0.25, 0)
	tag.AlwaysOnTop = true
	tag.Adornee = att
	tag.Parent = folder
	local text = Instance.new("TextLabel")
	text.BackgroundTransparency = 1
	text.Size = UDim2.fromScale(1, 1)
	text.Text = att.Name
	text.TextColor3 = color
	text.TextStrokeTransparency = 0.3
	text.Font = Enum.Font.GothamBold
	text.TextSize = 14
	text.Parent = tag
	local function update()
		local part = att.Parent
		if not (part and part:IsA("BasePart")) then return end
		local cf = att.CFrame
		for _, a in ipairs({ dot, fwd, up }) do a.Adornee = part end
		dot.CFrame = CFrame.new(cf.Position)
		local m1 = cf.Position + cf.LookVector * (fwd.Height / 2)
		fwd.CFrame = CFrame.lookAt(m1, m1 + cf.LookVector)
		local m2 = cf.Position + cf.UpVector * (up.Height / 2)
		up.CFrame = CFrame.lookAt(m2, m2 + cf.UpVector)
	end
	update()
	local conns = {
		att:GetPropertyChangedSignal("CFrame"):Connect(update),
		att:GetPropertyChangedSignal("Parent"):Connect(update),
	}
	return folder, conns
end

function GunsmithPoints.Editing()
	return edit and edit.source or nil
end

function GunsmithPoints.StopEdit()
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

function GunsmithPoints.SelectPoint(name)
	local a = edit and pointOf(edit.copy, name)
	if a then Selection:Set({ a }) end
	return a ~= nil
end

function GunsmithPoints.StartEdit(model)
	GunsmithPoints.StopEdit()
	local folder = Instance.new("Folder")
	folder.Name = "GlacierPlaceAttachPoints"
	folder.Archivable = false
	local copy = model:Clone()
	for _, d in ipairs(copy:GetDescendants()) do
		if d:IsA("BasePart") then
			d.Anchored = true
		elseif d:IsA("Script") or d:IsA("LocalScript") or d:IsA("Sound") then
			d.Parent = nil
		end
	end
	copy:PivotTo(CFrame.new(SPOT) * (ShotTest.Held(copy)))
	copy.Parent = folder
	folder.Parent = workspace
	local made = {}
	local places = GunsmithPoints.Guess(copy)
	for _, p in ipairs(POINTS) do
		if not pointOf(copy, p[1]) and places then
			local onPart = nil
			if p[1] == "Mag" then onPart = GunsmithPoints.MagPart(copy) end
			put(copy, p[1], places[p[1]], onPart)
			table.insert(made, p[3])
		end
	end
	local boxCF, size = copy:GetBoundingBox()
	local long = math.max(size.X, size.Y, size.Z, 0.5)
	Backdrop.Around(folder, boxCF.Position, long * 3 + 8)
	local gui = Instance.new("Folder")
	gui.Name = "GlacierAttachPointMarkers"
	gui.Archivable = false
	gui.Parent = CoreGui
	local conns = {}
	for _, p in ipairs(POINTS) do
		local att = pointOf(copy, p[1])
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
	GunsmithPoints.SelectPoint("Optic")
	return true, made
end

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

function GunsmithPoints.SaveEdit()
	local e = edit
	if not e then return false, "nothing is being placed" end
	local source = e.source
	if not (source and source.Parent) then
		GunsmithPoints.StopEdit()
		return false, "the weapon's model is gone"
	end
	local saved = {}
	local ok, err = History.Record("Glacier: attachment points of " .. source.Name, function()
		local copyPivot, sourcePivot = e.copy:GetPivot(), source:GetPivot()
		for _, p in ipairs(POINTS) do
			local a = pointOf(e.copy, p[1])
			if a and a.Parent and a.Parent:IsA("BasePart") then
				local world = sourcePivot * copyPivot:ToObjectSpace(a.WorldCFrame)
				put(source, p[1], world, counterpart(e.copy, source, a.Parent))
				table.insert(saved, p[3])
			end
		end
	end)
	GunsmithPoints.StopEdit()
	if not ok then return false, err end
	return true, saved
end

--=====================================================================
-- WHAT EACH SLOT TAKES (the module's `attachments`)
--=====================================================================

-- { [slot] = "any" | "none" | { names } } from the module's table.
local function rulesOf(stats)
	local out = {}
	local a = stats and stats.attachments
	for _, p in ipairs(POINTS) do
		local slot = p[2]
		if a == false then
			out[slot] = "none"
		elseif type(a) == "table" and a[slot] == false then
			out[slot] = "none"
		elseif type(a) == "table" and type(a[slot]) == "table" then
			out[slot] = a[slot]
		else
			out[slot] = "any"
		end
	end
	return out
end

-- The literal for the module (nil: leave it out -- any for all).
local function rulesLiteral(rules)
	local any, none, parts = true, true, {}
	for _, p in ipairs(POINTS) do
		local r = rules[p[2]]
		if r ~= "any" then any = false end
		if r ~= "none" then none = false end
		if r == "none" then
			table.insert(parts, p[2] .. " = false")
		elseif type(r) == "table" then
			local names = {}
			for _, n in ipairs(r) do table.insert(names, string.format("%q", n)) end
			table.insert(parts, p[2] .. " = { " .. table.concat(names, ", ") .. " }")
		end
	end
	if any then return nil end
	if none then return "false" end
	return "{ " .. table.concat(parts, ", ") .. " }"
end

--=====================================================================
-- THE SECTION (Weapons tab)
--=====================================================================

-- api: { setField(path, literal), removeField(path) }
function GunsmithPoints.Section(body, ctx, model, stats, api)
	local sec = UI.Section(body, "4. Attachment points", true)
	UI.Label(sec, "Which attachments go on this gun, and the points they start from: Attachments on its model named "
		.. "Optic, Mag, Grip, Stock, Rail and Charm, each facing down the barrel (its LookVector) with its top up. An "
		.. "attachment goes on it only once it is put on it, in the Gunsmith tab. Keychains go on any gun with a Charm point.",
		{ dim = true, small = true })
	if not model then
		UI.Label(sec, "It has no model beside it (a Model of the same name) to put them on.", { color = "ErrorText", small = true })
		return
	end

	local editing = GunsmithPoints.Editing()
	if editing then
		if editing == model then
			UI.Label(sec, "Placing by hand: a copy of " .. model.Name .. " is out in the workspace, side on, with every point "
				.. "showing in its colour (the long stick: down the barrel; the short one: up). Select one, move and turn it "
				.. "with Studio's Move and Rotate tools, then Save.", { small = true, color = "BrightText" })
			local grid = UI.Grid(sec, 90, 22)
			for _, p in ipairs(POINTS) do
				UI.Button(grid, p[1], function() GunsmithPoints.SelectPoint(p[1]) end)
			end
		else
			UI.Label(sec, "Placing " .. editing.Name .. "'s points by hand -- Save or Cancel that first.",
				{ small = true, color = "WarningText" })
		end
		local row = UI.Row(sec)
		UI.Button(row, "Save", function()
			local ok, saved = GunsmithPoints.SaveEdit()
			if ok then ctx.setStatus("Saved " .. table.concat(saved, ", ") .. " on " .. editing.Name)
			else ctx.setStatus(tostring(saved), true) end
			ctx.rebuild()
		end, { width = 80, active = true })
		UI.Button(row, "Cancel", function()
			GunsmithPoints.StopEdit()
			ctx.setStatus("Placing cancelled -- nothing changed")
			ctx.rebuild()
		end, { width = 80 })
		return
	end

	local rules = rulesOf(stats)
	local mag = GunsmithPoints.MagPart(model)
	for _, p in ipairs(POINTS) do
		local name, slot, label = p[1], p[2], p[3]
		local att = pointOf(model, name)
		-- The attachments that go on it (GunsmithPlace).
		local head, own = name .. "_", {}
		for _, d in ipairs(model:GetDescendants()) do
			if d:IsA("Attachment") and string.sub(d.Name, 1, #head) == head and pointOf(model, d.Name) == d then
				table.insert(own, d.Name)
			end
		end
		table.sort(own)
		local text
		if att then
			text = ("%s: point on %s"):format(label, att.Parent and att.Parent.Name or "?")
		elseif slot == "mag" and mag then
			text = ("%s: its own magazine (%s)"):format(label, mag.Name)
		else
			text = ("%s: no point"):format(label)
		end
		if slot == "charm" then
			text = text .. (att and ", takes any" or ", takes none")
		else
			text = text .. (#own > 0 and (", takes " .. #own) or ", nothing put on it yet")
		end
		local r = rules[slot]
		if r == "none" then
			text = text .. "  [none allowed]"
		elseif type(r) == "table" then
			text = text .. "  [only " .. table.concat(r, ", ") .. "]"
		end
		UI.Label(sec, text, { small = true, color = (#own > 0 or (slot == "charm" and att)) and "BrightText" or "WarningText" })
		for _, ownName in ipairs(own) do
			local ownRow = UI.Row(sec)
			UI.Label(ownRow, "   " .. string.sub(ownName, #head + 1), { small = true, width = UDim.new(0, 200) })
			UI.Button(ownRow, "Take it off", function()
				GunsmithPoints.Remove(model, ownName)
				ctx.setStatus(model.Name .. " can't have " .. string.sub(ownName, #head + 1) .. " any more (Ctrl+Z brings it back)")
				ctx.rebuild()
			end, { width = 100 })
		end
		local row = UI.Row(sec)
		UI.Button(row, "Guess", function()
			local ok, byGrip = GunsmithPoints.Place(model, { name })
			if not ok then ctx.setStatus(tostring(byGrip), true)
			elseif byGrip then ctx.setStatus(label .. " put by its shape -- check it, or Place by hand")
			else ctx.setStatus(label .. " put by its shape -- it has no grip, so the front is a guess: check it", true) end
			ctx.rebuild()
		end, { width = 52 })
		if att then
			UI.Button(row, "Remove", function()
				GunsmithPoints.Remove(model, name)
				ctx.setStatus(label .. " point removed (Ctrl+Z brings it back)")
				ctx.rebuild()
			end, { width = 60 })
		end
		-- What it takes: any, none, or only these.
		local function setRule(v)
			rules[slot] = v
			local literal = rulesLiteral(rules)
			local ok, why
			if literal then ok, why = api.setField("attachments", literal) else ok, why = api.removeField("attachments") end
			if ok == false then ctx.setStatus(tostring(why), true) else ctx.setStatus(label .. ": saved what it takes") end
			ctx.rebuild()
		end
		UI.Button(row, "Any", function() setRule("any") end, { width = 40, active = r == "any" })
		UI.Button(row, "None", function() setRule("none") end, { width = 44, active = r == "none" })
		local box = UI.TextBox(row, "only these (names, commas)", UDim.new(0, 150))
		box.Text = type(r) == "table" and table.concat(r, ", ") or ""
		box.FocusLost:Connect(function()
			local names = {}
			for n in string.gmatch(box.Text, "[^,%s]+") do table.insert(names, n) end
			if #names > 0 then setRule(names) elseif type(r) == "table" then setRule("any") end
		end)
	end

	local grid = UI.Grid(sec, 120, 22)
	UI.Button(grid, "Guess all", function()
		local names = {}
		for _, p in ipairs(POINTS) do
			if not (p[1] == "Mag" and mag) then table.insert(names, p[1]) end
		end
		local ok, byGrip = GunsmithPoints.Place(model, names)
		if not ok then ctx.setStatus(tostring(byGrip), true)
		else ctx.setStatus("Every point put by its shape -- check them, or Place by hand", not byGrip) end
		ctx.rebuild()
	end, { active = true })
	UI.Button(grid, "Place by hand", function()
		local ok, made = GunsmithPoints.StartEdit(model)
		if ok then
			ctx.setStatus("Move the points on the copy, then Save" .. (#made > 0 and (" (" .. table.concat(made, ", ") .. " guessed to start from)") or ""))
		end
		ctx.rebuild()
	end)
	UI.Label(sec, "Guess replaces where a point is now (one Ctrl+Z undoes it); what is on the gun stays where it was put. "
		.. "Any / None / only: of those put on it, the ones that slot takes (the module's `attachments`). The mag's point is "
		.. "optional while the gun has a magazine of its own.",
		{ dim = true, small = true })
end

GunsmithPoints.POINTS = POINTS
GunsmithPoints.PointOf = pointOf
GunsmithPoints.Put = put          -- (model, name, worldCFrame, onPart?)
GunsmithPoints.Counterpart = counterpart   -- (copy, source, part of the copy) -> the source's
GunsmithPoints.Marker = marker    -- (attachment, size) -> folder, connections
GunsmithPoints.SPOT = SPOT

return GunsmithPoints
