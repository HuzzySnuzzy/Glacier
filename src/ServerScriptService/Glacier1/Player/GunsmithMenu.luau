-- ModuleScript: Player/GunsmithMenu
-- THE GUNSMITH: the gun in your hands, its attachments and its camo
-- (ReplicatedStorage.Gunsmith; docs/ATTACHMENTS.md). N (`gunsmith`) opens and
-- closes it; so do Escape, Backspace and B on a controller.
--
--   left     the gun's slots (only those it has a place for) and Camo, each
--            with what is on it now
--   middle   the gun as it would be, turning slowly (drag it to turn it)
--   right    what goes in the chosen slot: None, then each that fits
--   bottom   what that does to its numbers, against the bare gun
--
-- Picking one puts it on at once: the server makes the gun with it and
-- swaps it into your hands, rounds kept (GunsmithServer). While the game
-- mode does not allow it (sv_attachments, sv_camos 0) the menu says so.

local Players           = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService        = game:GetService("RunService")
local UserInputService  = game:GetService("UserInputService")
local GuiService        = game:GetService("GuiService")

local Config       = require(ReplicatedStorage:WaitForChild("Config"))
local ItemRegistry = require(ReplicatedStorage:WaitForChild("ItemRegistry"))
local Inventory    = require(ReplicatedStorage:WaitForChild("Inventory"))
local Gunsmith     = require(ReplicatedStorage:WaitForChild("Gunsmith"))
local OnlyFor      = require(ReplicatedStorage:WaitForChild("OnlyFor"))
local State        = require(script.Parent:WaitForChild("State"))
local Input        = require(script.Parent:WaitForChild("Input"))
local GunLevels    = require(script.Parent:WaitForChild("GunLevels"))

local GunsmithMenu = {}

local plr = Players.LocalPlayer
local OWNER = "gunsmith"

local ACCENT = Color3.fromRGB(143, 216, 255)
local PANEL_BG = Color3.fromRGB(16, 18, 22)
local ROW_BG = Color3.fromRGB(28, 31, 37)
local CHOSEN_BG = Color3.fromRGB(34, 52, 66)
local TEXT = Color3.fromRGB(232, 236, 242)
local DIM = Color3.fromRGB(150, 156, 166)
local GOOD = Color3.fromRGB(120, 210, 120)
local BAD = Color3.fromRGB(230, 110, 100)

-- The numbers shown, and which way is better.
local STAT_ROWS = {
	{ "magSize", "Magazine", 1, "" },
	{ "reloadTime", "Reload", -1, "s" },
	{ "recoil.scale", "Recoil", -1, "x" },
	{ "accuracy.base", "Spread", -1, "" },
	{ "accuracy.moving", "Spread moving", -1, "" },
	{ "accuracy.air", "Spread jumping", -1, "" },
	{ "ads.zoom", "Aimed view", 0, "" },
	{ "ads.time", "Aim time", -1, "s" },
	{ "equipTime", "Draw time", -1, "s" },
	{ "maxPlayerSpeed", "Move speed", 1, "" },
	{ "damage", "Damage", 1, "" },
	{ "range", "Range", 1, "" },
}

local function valueAt(t, path)
	for part in string.gmatch(path, "[^%.]+") do
		if type(t) ~= "table" then return nil end
		t = t[part]
	end
	return t
end

local function fmt(v, unit)
	if type(v) ~= "number" then return "-" end
	if v == math.huge then return "inf" end
	if math.abs(v - math.floor(v)) < 1e-6 then return tostring(math.floor(v)) .. unit end
	return string.format(math.abs(v) < 0.1 and "%.3f" or "%.2f", v) .. unit
end

-- What an attachment does, in a few words: "Recoil -15%, Magazine +10".
local NAMES = {}
for _, row in ipairs(STAT_ROWS) do NAMES[row[1]] = row[2] end
local function summary(def)
	local parts = {}
	local s = type(def.stats) == "table" and def.stats or {}
	for path, f in pairs(type(s.scale) == "table" and s.scale or {}) do
		if type(f) == "number" and f ~= 1 then
			table.insert(parts, ("%s %s%d%%"):format(NAMES[path] or path, f > 1 and "+" or "", math.floor((f - 1) * 100 + 0.5)))
		end
	end
	for path, n in pairs(type(s.add) == "table" and s.add or {}) do
		if type(n) == "number" and n ~= 0 then
			table.insert(parts, ("%s %s%s"):format(NAMES[path] or path, n > 0 and "+" or "", fmt(n, "")))
		end
	end
	for path, v in pairs(type(s.set) == "table" and s.set or {}) do
		if type(v) == "number" then table.insert(parts, ("%s %s"):format(NAMES[path] or path, fmt(v, ""))) end
	end
	if def.slot == "optic" and tonumber(def.zoom) then table.insert(parts, ("Aimed view %d"):format(def.zoom)) end
	if type(def.laser) == "table" then table.insert(parts, "Laser") end
	if type(def.flashlight) == "table" then table.insert(parts, "Light (flashlight key)") end
	if def.slot == "charm" then table.insert(parts, "Looks only") end
	if type(def.desc) == "string" and def.desc ~= "" then table.insert(parts, 1, def.desc) end
	table.sort(parts)
	return table.concat(parts, ", ")
end

--=====================================================================
-- THE SCREEN
--=====================================================================

local gui, panel, title, subtitle, slotList, optionList, statsLabel, notice, viewport, vcam = nil
local isOpen = false
local chosenSlot = "optic"
local preview, previewKey = nil, nil
local turn, dragging, lastX = 0, false, 0
local remote = nil
local noticeToken = 0

local function make(class, parent, props)
	local inst = Instance.new(class)
	for k, v in pairs(props or {}) do inst[k] = v end
	inst.Parent = parent
	return inst
end

local function label(parent, props)
	local l = make("TextLabel", parent, {
		BackgroundTransparency = 1, TextColor3 = TEXT, Font = Enum.Font.GothamMedium, TextSize = 15,
		TextXAlignment = Enum.TextXAlignment.Left, TextWrapped = true,
	})
	for k, v in pairs(props or {}) do l[k] = v end
	return l
end

local function say(text, bad)
	noticeToken += 1
	local token = noticeToken
	notice.Text = tostring(text or "")
	notice.TextColor3 = bad and BAD or GOOD
	task.delay(3, function()
		if token == noticeToken then notice.Text = "" end
	end)
end

local function build()
	gui = make("ScreenGui", plr:WaitForChild("PlayerGui"), {
		Name = "GlacierGunsmith", ResetOnSpawn = false, IgnoreGuiInset = true, DisplayOrder = 45, Enabled = false,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
	})
	make("Frame", gui, { Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.new(0, 0, 0), BackgroundTransparency = 0.45, BorderSizePixel = 0 })
	panel = make("Frame", gui, {
		AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(0.86, 0.82),
		BackgroundColor3 = PANEL_BG, BackgroundTransparency = 0.05, BorderSizePixel = 0,
	})
	make("UISizeConstraint", panel, { MaxSize = Vector2.new(1180, 680) })
	make("UICorner", panel, { CornerRadius = UDim.new(0, 6) })
	make("UIStroke", panel, { Color = ACCENT, Transparency = 0.6, Thickness = 1 })
	make("UIPadding", panel, {
		PaddingTop = UDim.new(0, 14), PaddingBottom = UDim.new(0, 14), PaddingLeft = UDim.new(0, 16), PaddingRight = UDim.new(0, 16),
	})
	title = label(panel, { Size = UDim2.new(1, 0, 0, 28), Font = Enum.Font.GothamBold, TextSize = 24, Text = "GUNSMITH" })
	subtitle = label(panel, { Position = UDim2.fromOffset(0, 30), Size = UDim2.new(1, 0, 0, 18), TextColor3 = DIM, TextSize = 13,
		Text = "N, Escape or B to close" })

	slotList = make("ScrollingFrame", panel, {
		Position = UDim2.fromOffset(0, 60), Size = UDim2.new(0, 250, 1, -150), BackgroundTransparency = 1,
		BorderSizePixel = 0, ScrollBarThickness = 4, AutomaticCanvasSize = Enum.AutomaticSize.Y, CanvasSize = UDim2.new(),
	})
	make("UIListLayout", slotList, { Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder })

	viewport = make("ViewportFrame", panel, {
		Position = UDim2.new(0, 266, 0, 60), Size = UDim2.new(1, -266 - 316, 1, -150),
		BackgroundColor3 = Color3.fromRGB(10, 12, 15), BorderSizePixel = 0, Ambient = Color3.fromRGB(150, 150, 160),
		LightColor = Color3.fromRGB(255, 250, 240), LightDirection = Vector3.new(-1, -1, -1),
	})
	make("UICorner", viewport, { CornerRadius = UDim.new(0, 4) })
	vcam = make("Camera", viewport, { FieldOfView = 30 })
	viewport.CurrentCamera = vcam
	viewport.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			dragging, lastX = true, input.Position.X
		end
	end)
	UserInputService.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			dragging = false
		end
	end)
	UserInputService.InputChanged:Connect(function(input)
		if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
			turn += (input.Position.X - lastX) * 0.01
			lastX = input.Position.X
		end
	end)

	optionList = make("ScrollingFrame", panel, {
		AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, 0, 0, 60), Size = UDim2.new(0, 300, 1, -150),
		BackgroundTransparency = 1, BorderSizePixel = 0, ScrollBarThickness = 4,
		AutomaticCanvasSize = Enum.AutomaticSize.Y, CanvasSize = UDim2.new(),
	})
	make("UIListLayout", optionList, { Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder })

	statsLabel = label(panel, {
		AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 0, 1, -22), Size = UDim2.new(1, 0, 0, 58),
		TextSize = 14, TextColor3 = DIM, TextYAlignment = Enum.TextYAlignment.Top, RichText = true, Text = "",
	})
	notice = label(panel, {
		AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 0, 1, 0), Size = UDim2.new(1, 0, 0, 20),
		TextSize = 14, Text = "",
	})
end

--=====================================================================
-- WHAT IS IN YOUR HANDS
--=====================================================================

local function heldItem()
	local slot = State.activeSlot
	local item = nil
	pcall(function() item = Inventory.Get(State, slot) end)
	return item, slot
end

local function button(parent, text, sub, chosen, order, onClick)
	local b = make("TextButton", parent, {
		Size = UDim2.new(1, -6, 0, sub and 50 or 34), BackgroundColor3 = chosen and CHOSEN_BG or ROW_BG,
		BorderSizePixel = 0, AutoButtonColor = true, Text = "", LayoutOrder = order, Selectable = true,
	})
	make("UICorner", b, { CornerRadius = UDim.new(0, 4) })
	if chosen then make("UIStroke", b, { Color = ACCENT, Transparency = 0.2, Thickness = 1 }) end
	label(b, { Position = UDim2.fromOffset(10, 4), Size = UDim2.new(1, -20, 0, 22), Text = text,
		Font = Enum.Font.GothamBold, TextSize = 15, TextTruncate = Enum.TextTruncate.AtEnd, TextWrapped = false })
	if sub then
		label(b, { Position = UDim2.fromOffset(10, 25), Size = UDim2.new(1, -20, 0, 20), Text = sub,
			TextColor3 = DIM, TextSize = 12, TextTruncate = Enum.TextTruncate.AtEnd, TextWrapped = false })
	end
	b.Activated:Connect(onClick)
	return b
end

local function clear(frame)
	for _, c in ipairs(frame:GetChildren()) do
		if c:IsA("GuiObject") then c:Destroy() end
	end
end

local function setPreview(state, attached, camo)
	local key = Gunsmith.ClassFor(state.base, attached, camo)
	if key == previewKey and preview and preview.Parent then return end
	previewKey = key
	if preview then preview:Destroy() preview = nil end
	local ok, model = pcall(Gunsmith.Build, state.base, attached, camo, "Preview")
	if not (ok and model) then return end
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("BasePart") then d.Anchored = true end
	end
	model.Parent = viewport
	preview = model
end

local function frameCamera()
	if not (preview and preview.Parent) then return end
	local cf, size = preview:GetBoundingBox()
	local axes = { { size.X, cf.RightVector }, { size.Y, cf.UpVector }, { size.Z, cf.LookVector } }
	table.sort(axes, function(a, b) return a[1] < b[1] end)
	local side, up, long = axes[1][2], axes[2][2], axes[3][1]
	local dist = (long / 2) / math.tan(math.rad(vcam.FieldOfView / 2)) * 1.35 + axes[1][1]
	local sway = math.sin(os.clock() * 0.6) * 0.35 + turn
	local around = CFrame.fromAxisAngle(up, sway)
	local eye = cf.Position + around:VectorToWorldSpace(side) * dist
	vcam.CFrame = CFrame.lookAt(eye, cf.Position, up)
end

local refresh -- forward

local function send(attached, camo)
	local _, slot = heldItem()
	remote = remote or ReplicatedStorage:FindFirstChild("GunsmithRequest")
	if not remote then return say("The gunsmith isn't ready", true) end
	remote:FireServer("set", slot, attached, camo)
end

refresh = function()
	if not gui then return end
	clear(slotList)
	clear(optionList)
	local item = heldItem()
	local state = item and Gunsmith.StateOf(item.class)
	if not state then
		title.Text = "GUNSMITH"
		statsLabel.Text = "Hold a gun to change it."
		if preview then preview:Destroy() preview, previewKey = nil, nil end
		return
	end
	local stats = ItemRegistry.Stats(state.base) or {}
	title.Text = "GUNSMITH  /  " .. string.upper(tostring(stats.name or state.base))
	if GunLevels.On() then
		local _, level, into, need = GunLevels.Get(state.base)
		title.Text = title.Text .. (need == math.huge and "   LV MAX" or ("   LV %d  (%d / %d XP)"):format(level, into, need))
	end
	-- Not unlocked yet: dimmed, the level it takes said, and refused.
	local function locked(kind, name)
		local ok, need = GunLevels.Unlocked(state.base, kind, name)
		if ok then return nil end
		return need and ("Unlocks at level " .. need) or "Locked"
	end
	local slots = Gunsmith.SlotsFor(item.class)
	local options = Gunsmith.OptionsFor(item.class)
	local camos = Gunsmith.Camos()
	-- Only what is for you (OnlyFor: the engine's examples are its owner's),
	-- and whatever the gun already has on.
	local me = game:GetService("Players").LocalPlayer
	for slot, list in pairs(options) do
		local kept = {}
		for _, a in ipairs(list) do
			if state.attached[slot] == a.name or OnlyFor.Allows(me, a.def) then table.insert(kept, a) end
		end
		options[slot] = kept
	end
	do
		local kept = {}
		for _, c in ipairs(camos) do
			if state.camo == c.name or OnlyFor.Allows(me, c.def) then table.insert(kept, c) end
		end
		camos = kept
	end
	local attachOk = Config.sv_attachments ~= false
	local camoOk = Config.sv_camos ~= false

	-- The slots this gun has (and Camo).
	local order, any = 0, false
	for _, slot in ipairs(Gunsmith.SLOTS) do
		if slots[slot] then
			any = true
			order += 1
			local on = state.attached[slot]
			local a = on and Gunsmith.Attachment(on)
			button(slotList, Gunsmith.SLOT_LABEL[slot], a and a.label or "None", chosenSlot == slot, order, function()
				chosenSlot = slot
				refresh()
			end)
		end
	end
	if #camos > 0 then
		any = true
		local c = state.camo and Gunsmith.Camo(state.camo)
		button(slotList, "Camo", c and c.label or "None", chosenSlot == "camo", 99, function()
			chosenSlot = "camo"
			refresh()
		end)
	end
	if not any then
		statsLabel.Text = "This gun takes no attachments, and there are no camos."
	end
	if chosenSlot ~= "camo" and not slots[chosenSlot] then
		for _, slot in ipairs(Gunsmith.SLOTS) do
			if slots[slot] then chosenSlot = slot break end
		end
		if not slots[chosenSlot] and #camos > 0 then chosenSlot = "camo" end
	end

	-- What goes in the chosen one.
	if chosenSlot == "camo" then
		button(optionList, "None", "The gun as it comes", state.camo == nil, 0, function()
			if not camoOk then return say("Camos can't be changed here", true) end
			send({}, false)
		end)
		for i, c in ipairs(camos) do
			local moves = Gunsmith.Moves(c.def)
			local why = state.camo ~= c.name and locked("camo", c.name) or nil
			local b = button(optionList, c.label, why or (moves and "Moving" or nil), state.camo == c.name, i, function()
				if not camoOk then return say("Camos can't be changed here", true) end
				if why then return say(c.label .. ": " .. string.lower(why), true) end
				send({}, c.name)
			end)
			if why then b.BackgroundTransparency = 0.55 end
		end
	elseif slots[chosenSlot] then
		local slot = chosenSlot
		button(optionList, "None", nil, state.attached[slot] == nil, 0, function()
			if not attachOk then return say("Attachments can't be changed here", true) end
			send({ [slot] = false }, nil)
		end)
		for i, a in ipairs(options[slot] or {}) do
			local why = state.attached[slot] ~= a.name and locked("attachment", a.name) or nil
			local b = button(optionList, a.label, why or summary(a.def), state.attached[slot] == a.name, i, function()
				if not attachOk then return say("Attachments can't be changed here", true) end
				if why then return say(a.label .. ": " .. string.lower(why), true) end
				send({ [slot] = a.name }, nil)
			end)
			if why then b.BackgroundTransparency = 0.55 end
		end
		if #(options[slot] or {}) == 0 then
			label(optionList, { Size = UDim2.new(1, -6, 0, 40), TextColor3 = DIM, TextSize = 13, LayoutOrder = 99,
				Text = "Nothing installed fits here." })
		end
	end

	-- Its numbers now, against the bare gun.
	local now = ItemRegistry.Stats(item.class) or stats
	local lines = {}
	for _, row in ipairs(STAT_ROWS) do
		local before, after = valueAt(stats, row[1]), valueAt(now, row[1])
		if type(before) == "number" and type(after) == "number" and math.abs(before - after) > 1e-6 then
			local better = (after - before) * row[3]
			local colour = better > 0 and "#78d278" or (better < 0 and "#e66e64" or "#e8ecf2")
			table.insert(lines, ('%s <font color="%s">%s → %s</font>'):format(row[2], colour, fmt(before, row[4]), fmt(after, row[4])))
		end
	end
	if any then
		statsLabel.Text = #lines > 0 and table.concat(lines, "      ") or "As it comes."
	end
	if not attachOk and not camoOk then
		subtitle.Text = "Changing guns is off here.  N, Escape or B to close"
	else
		subtitle.Text = "N, Escape or B to close"
	end
	setPreview(state, state.attached, state.camo)
end

--=====================================================================
-- OPEN AND SHUT
--=====================================================================

function GunsmithMenu.SetOpen(open)
	if open == isOpen then return end
	if open and (State.dead or not State.playerBody) then return end
	if not gui then build() end
	isOpen = open
	gui.Enabled = open
	pcall(Input.SetModal, OWNER, open)
	if open then
		turn = 0
		refresh()
		local pad = false
		pcall(function() pad = Input.UsingPad() end)
		if pad then
			local first = slotList:FindFirstChildWhichIsA("TextButton")
			if first then GuiService.SelectedObject = first end
		end
	else
		local sel = GuiService.SelectedObject
		if sel and sel:IsDescendantOf(gui) then GuiService.SelectedObject = nil end
		if preview then preview:Destroy() preview, previewKey = nil, nil end
	end
end

function GunsmithMenu.IsOpen() return isOpen end

function GunsmithMenu.Init()
	Config.Command("gunsmith", {
		args = {},
		help = "open or close the gunsmith: the attachments and camo on the gun in your hands",
		run = function()
			GunsmithMenu.SetOpen(not isOpen)
			return true
		end,
	})
	pcall(Input.DefineCommand, "gunsmith", { label = "Gunsmith", order = 41, modalPassthrough = true }, "n")
	UserInputService.InputBegan:Connect(function(input)
		if not isOpen then return end
		local kc = input.KeyCode
		if kc == Enum.KeyCode.Escape or kc == Enum.KeyCode.Backspace or kc == Enum.KeyCode.ButtonB then
			GunsmithMenu.SetOpen(false)
		end
	end)
	task.spawn(function()
		remote = ReplicatedStorage:WaitForChild("GunsmithRequest", 60)
		if not remote then return end
		remote.OnClientEvent:Connect(function(what, a)
			if not gui then return end
			if what == "refused" then
				say(a, true)
			elseif what == "done" then
				say("Done", false)
			end
		end)
	end)
	local lastRev, lastSlot = nil, nil
	RunService.RenderStepped:Connect(function()
		if not isOpen then return end
		if State.dead then
			GunsmithMenu.SetOpen(false)
			return
		end
		-- The gun changed (the server's answer, another slot): drawn again.
		local rev = State.inventoryRev
		if rev ~= lastRev or State.activeSlot ~= lastSlot then
			lastRev, lastSlot = rev, State.activeSlot
			refresh()
		end
		frameCamera()
	end)
end

return GunsmithMenu
