-- LocalScript: WeaponEditor  -- THE WEAPON LAB
-- Parent: PlayerGui  (it builds its own ScreenGui; the parent needs no children)
--
-- `wedit` opens it (and closes it again) for the weapon in your hands. Three
-- pages:
--
--   MODS        ready-made changes, one click each: Rocket Launcher, Laser
--               Beam, Minigun, Moon Bullets, Chaos... Click again to turn one
--               off (the fields it changed go back). Several can be on at
--               once; one that changes the same fields as another replaces it.
--   TUNE        the numbers that matter, as sliders and switches, grouped:
--               damage, firing, accuracy, flight, beam, projectile, movement.
--               Drag, or type into the number. ↺ puts one field back.
--   ALL FIELDS  every number, switch and word on the weapon, searchable.
--
-- The strip under the name is the weapon's damage a second, time to kill,
-- magazine and what it fires, worked out live as you change it.
--
-- WHY EVERY CHANGE GOES TO THE SERVER: a weapon module's table is cached per
-- VM. Writing to it here would change this client's copy only, so the server
-- would still judge hits by the shipped numbers and everyone else would see
-- the old weapon. Every change is sent, made there, and sent back to every
-- player -- this panel deliberately changes NOTHING itself, so what it shows
-- is always what the server agreed to. It is for everyone on the server, NPCs
-- holding the same gun included, and gone when the server stops: Copy as Lua
-- prints the changes, ready to paste into the module.
--
-- Cheats: sv_cheats 1 and an admin (WeaponTuneServer). Console: wedit_set,
-- wedit_reset, wedit_mod, wedit_mods, wedit_export.
--
-- Its ScreenGui is NOT named "Console" or "menu": Input treats those as modal,
-- and this panel wants the cursor without freezing the game. It manages that
-- itself through Input.SetModal while it is open.

local Players           = game:GetService("Players")
local UserInputService  = game:GetService("UserInputService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService        = game:GetService("RunService")

local Glacier        = require(ReplicatedStorage:WaitForChild("Glacier"))
local Config         = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("Config"))
local WeaponTuning   = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("WeaponTuning"))
local WeaponRegistry = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("WeaponRegistry"))

local plr = Players.LocalPlayer

-- The client controller's module folder, found the one way the whole engine
-- finds it. A second copy of Input would have different BindableEvents, and
-- every key wired through it would silently do nothing.
local ClientModules = Glacier.ClientFolder()
if not ClientModules then
	error("[WeaponEditor] could not find the Player module folder.", 0)
end

local Input = require(ClientModules:WaitForChild("Input"))
local State = require(ClientModules:WaitForChild("State"))

local WeaponTune = (ReplicatedStorage:FindFirstChild("GlacierRemotes") or ReplicatedStorage):WaitForChild("WeaponTune", 20)
if not WeaponTune then
	warn("[WeaponEditor] no WeaponTune remote -- is WeaponTuneServer in ServerScriptService.Glacier1?")
end

-- The main menu's widgets and palette, so the lab reads as part of Glacier
-- rather than a debug window: the same sliders, switches, buttons and motion
-- as Settings.
local function findKit()
	local playerGui = plr:WaitForChild("PlayerGui")
	local menu = playerGui:WaitForChild("menu", 15)
	local found = menu and menu:FindFirstChild("MenuKit", true)
	if found and found:IsA("ModuleScript") then return require(found) end
	found = ReplicatedStorage:FindFirstChild("MenuKit")
	if found and found:IsA("ModuleScript") then return require(found) end
	return nil
end

local Kit = findKit()
if not Kit then
	error("[WeaponEditor] MenuKit not found -- expected under the menu ScreenGui or in ReplicatedStorage", 0)
end
local C = Kit.C

local NONE = WeaponTuning.NONE
local PANEL_W, PANEL_H = 560, 660
local SEND_DELAY = 0.12      -- a dragged slider is sent this long after it stops
local HOLD_REMOTE = 0.5      -- a row being dragged ignores echoes of itself this long

--=====================================================================
-- STATE
--=====================================================================

local st = {
	open = false,
	class = nil,             -- the weapon being edited
	tab = "Mods",
	built = nil,             -- the shape the pages were built for (signature)
	dirty = false,           -- values changed: refresh in place next frame
	rebuild = false,         -- fields came or went: build the pages again
	pending = {},            -- [path] = value waiting to be sent
	sendAt = {},             -- [path] = when
	touched = {},            -- [path] = when this screen last changed it
	search = "",
	hoverText = nil,
}

local ui = {
	cards = {},              -- { mod, frame, stroke, pill, pillText, strip, desc }
	tuneRows = {},           -- [path] = { set, name, reset, schema, min, max }
	fieldRows = {},          -- [path] = { box, was, reset, name }
	tiles = {},              -- [key] = value label
}

--=====================================================================
-- HELPERS
--=====================================================================

local function reply(text, isError)
	if type(Input.Reply) == "function" then
		Input.Reply(text)
	elseif isError then warn(text) else print(text) end
end

local function send(action, class, path, value)
	if not WeaponTune then
		reply("[wedit] the WeaponTune remote is missing", true)
		return
	end
	WeaponTune:FireServer(action, class, path, value)
end

local function heldClass()
	local stats = State.currentWeaponStats
	return stats and WeaponRegistry.Class(stats.name) or nil
end

local function formatFor(step)
	if not step or step >= 1 then
		return function(v) return string.format("%d", math.floor(v + 0.5)) end
	elseif step >= 0.1 then
		return function(v) return string.format("%.1f", v) end
	elseif step >= 0.01 then
		return function(v) return string.format("%.2f", v) end
	end
	return function(v) return string.format("%.4f", v) end
end

local function literal(v)
	if v == NONE or v == nil then return "none" end
	if type(v) == "number" then
		if v == math.floor(v) then return string.format("%d", v) end
		return (string.format("%.4f", v):gsub("0+$", ""))
	end
	return tostring(v)
end

local function label(parent, text, colour, size, bold, font)
	local l = Kit.Label(parent, text, colour, size, bold)
	if font then l.Font = font end
	return l
end

local function frame(parent, props)
	local f = Instance.new("Frame")
	f.BorderSizePixel = 0
	f.BackgroundTransparency = 1
	for k, v in pairs(props or {}) do f[k] = v end
	f.Parent = parent
	return f
end

local function smallButton(parent, text, onClick)
	local b = Instance.new("TextButton")
	b.AutoButtonColor = false
	b.BackgroundColor3 = C.raised
	b.BackgroundTransparency = 0.3
	b.BorderSizePixel = 0
	b.Font = Enum.Font.GothamBold
	b.TextSize = 13
	b.TextColor3 = C.dim
	b.Text = text
	b.Size = UDim2.fromOffset(24, 22)
	b.Parent = parent
	Kit.Corner(b, 5)
	local stroke = Kit.Stroke(b, C.line, 1, 0.5)
	b.MouseEnter:Connect(function()
		Kit.Tween(stroke, Kit.HOVER, { Transparency = 0, Color = C.warn })
		Kit.Tween(b, Kit.HOVER, { TextColor3 = C.warn })
	end)
	b.MouseLeave:Connect(function()
		Kit.Tween(stroke, Kit.HOVER, { Transparency = 0.5, Color = C.line })
		Kit.Tween(b, Kit.HOVER, { TextColor3 = C.dim })
	end)
	if onClick then b.Activated:Connect(onClick) end
	return b
end

-- What a field says, at the foot of the panel while the pointer is on it.
local function helpOn(target, text)
	target.MouseEnter:Connect(function()
		st.hoverText = text
		if ui.hint then ui.hint.Text = text end
	end)
	target.MouseLeave:Connect(function()
		if st.hoverText == text then
			st.hoverText = nil
			if ui.hint then ui.hint.Text = ui.hintDefault end
		end
	end)
end

--=====================================================================
-- THE PANEL
--=====================================================================

local gui = plr:WaitForChild("PlayerGui"):FindFirstChild("WeaponEditor")
if gui then
	gui:ClearAllChildren()
else
	gui = Instance.new("ScreenGui")
	gui.Name = "WeaponEditor"
	gui.Parent = plr.PlayerGui
end
gui.ResetOnSpawn = false
gui.DisplayOrder = 98
gui.IgnoreGuiInset = true
gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
gui.Enabled = false

local panel = frame(gui, {
	Name = "Lab",
	AnchorPoint = Vector2.new(0, 0.5),
	Position = UDim2.new(0, 28, 0.5, 0),
	Size = UDim2.fromOffset(PANEL_W, PANEL_H),
	BackgroundColor3 = C.bg,
	BackgroundTransparency = 0.03,
})
Kit.Corner(panel, 10)
Kit.Stroke(panel, C.line, 1, 0.15)
local panelScale = Instance.new("UIScale")
panelScale.Parent = panel

-- Kept on the screen: a laptop is shorter than the panel.
local function fit()
	local cam = workspace.CurrentCamera
	local view = cam and cam.ViewportSize or Vector2.new(1280, 720)
	local h = math.min(PANEL_H, view.Y - 48)
	local w = math.min(PANEL_W, view.X - 24)
	panel.Size = UDim2.fromOffset(w, h)
end
fit()
if workspace.CurrentCamera then
	workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(fit)
end

-- A line of the accent along the top, as the menu's panels have.
local topLine = frame(panel, {
	Size = UDim2.new(1, -20, 0, 2), Position = UDim2.fromOffset(10, 0),
	BackgroundColor3 = C.accent, BackgroundTransparency = 0,
})
local topGradient = Instance.new("UIGradient")
topGradient.Transparency = NumberSequence.new({
	NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.2, 0),
	NumberSequenceKeypoint.new(0.8, 0), NumberSequenceKeypoint.new(1, 1),
})
topGradient.Parent = topLine

--------------------------------------------------------------
-- header
--------------------------------------------------------------

local header = frame(panel, { Name = "Header", Size = UDim2.new(1, 0, 0, 66) })

local kicker = label(header, "WEAPON LAB", C.accent, 11, true)
kicker.Position = UDim2.fromOffset(20, 12)
kicker.Size = UDim2.new(1, -160, 0, 14)

ui.title = label(header, "", C.text, 22, true)
ui.title.Position = UDim2.fromOffset(20, 28)
ui.title.Size = UDim2.new(1, -170, 0, 28)
ui.title.TextTruncate = Enum.TextTruncate.AtEnd

ui.pill = frame(header, {
	AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -58, 0.5, 0),
	Size = UDim2.fromOffset(92, 24), BackgroundColor3 = C.warn, BackgroundTransparency = 0.82,
	Visible = false,
})
Kit.Corner(ui.pill, 12)
ui.pillText = label(ui.pill, "", C.warn, 12, true)
ui.pillText.Size = UDim2.new(1, 0, 1, 0)
ui.pillText.TextXAlignment = Enum.TextXAlignment.Center

local closeButton = Instance.new("TextButton")
closeButton.AutoButtonColor = false
closeButton.AnchorPoint = Vector2.new(1, 0.5)
closeButton.Position = UDim2.new(1, -16, 0.5, 0)
closeButton.Size = UDim2.fromOffset(32, 32)
closeButton.BackgroundColor3 = C.raised
closeButton.BackgroundTransparency = 0.35
closeButton.BorderSizePixel = 0
closeButton.Font = Enum.Font.GothamBold
closeButton.TextSize = 15
closeButton.TextColor3 = C.dim
closeButton.Text = "✕"
closeButton.Parent = header
Kit.Corner(closeButton, 8)
local closeStroke = Kit.Stroke(closeButton, C.line, 1, 0.4)
closeButton.MouseEnter:Connect(function()
	Kit.Tween(closeStroke, Kit.HOVER, { Transparency = 0, Color = C.danger })
	Kit.Tween(closeButton, Kit.HOVER, { TextColor3 = C.danger })
end)
closeButton.MouseLeave:Connect(function()
	Kit.Tween(closeStroke, Kit.HOVER, { Transparency = 0.4, Color = C.line })
	Kit.Tween(closeButton, Kit.HOVER, { TextColor3 = C.dim })
end)

-- Dragged by the header.
do
	local dragging, dragStart, panelStart = false, nil, nil
	header.InputBegan:Connect(function(input)
		if input.UserInputType ~= Enum.UserInputType.MouseButton1 then return end
		dragging = true
		dragStart = input.Position
		panelStart = panel.Position
	end)
	UserInputService.InputChanged:Connect(function(input)
		if not dragging or input.UserInputType ~= Enum.UserInputType.MouseMovement then return end
		local delta = input.Position - dragStart
		panel.Position = UDim2.new(panelStart.X.Scale, panelStart.X.Offset + delta.X,
			panelStart.Y.Scale, panelStart.Y.Offset + delta.Y)
	end)
	UserInputService.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 then dragging = false end
	end)
end

--------------------------------------------------------------
-- the "nothing will happen" banner
--------------------------------------------------------------

ui.banner = frame(panel, {
	Position = UDim2.fromOffset(16, 66), Size = UDim2.new(1, -32, 0, 28),
	BackgroundColor3 = C.danger, BackgroundTransparency = 0.85, Visible = false,
})
Kit.Corner(ui.banner, 6)
ui.bannerText = label(ui.banner, "", C.danger, 12, true)
ui.bannerText.Position = UDim2.fromOffset(10, 0)
ui.bannerText.Size = UDim2.new(1, -20, 1, 0)

--------------------------------------------------------------
-- the numbers strip
--------------------------------------------------------------

local strip = frame(panel, { Name = "Numbers", Position = UDim2.fromOffset(16, 70), Size = UDim2.new(1, -32, 0, 62) })
Kit.List(strip, 8, Enum.FillDirection.Horizontal)

local TILES = {
	{ key = "dps", caption = "DAMAGE A SECOND" },
	{ key = "ttk", caption = "TO KILL 100 HP" },
	{ key = "mag", caption = "MAGAZINE" },
	{ key = "round", caption = "FIRES" },
}
for i, tile in ipairs(TILES) do
	local t = frame(strip, {
		LayoutOrder = i, Size = UDim2.new(0.25, -6, 1, 0),
		BackgroundColor3 = C.panel, BackgroundTransparency = 0,
	})
	Kit.Corner(t, 8)
	Kit.Stroke(t, C.lineSoft, 1, 0)
	local value = label(t, "--", C.text, 18, true)
	value.Position = UDim2.fromOffset(12, 9)
	value.Size = UDim2.new(1, -18, 0, 24)
	value.TextTruncate = Enum.TextTruncate.AtEnd
	local caption = label(t, tile.caption, C.faint, 10, true)
	caption.Position = UDim2.fromOffset(12, 37)
	caption.Size = UDim2.new(1, -18, 0, 14)
	ui.tiles[tile.key] = value
end

--------------------------------------------------------------
-- tabs
--------------------------------------------------------------

local tabBar = frame(panel, { Name = "Tabs", Position = UDim2.fromOffset(16, 142), Size = UDim2.new(1, -32, 0, 34) })
frame(tabBar, {
	AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 0, 1, 0), Size = UDim2.new(1, 0, 0, 1),
	BackgroundColor3 = C.lineSoft, BackgroundTransparency = 0,
})
local tabUnderline = frame(tabBar, {
	AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 0, 1, 0), Size = UDim2.fromOffset(60, 2),
	BackgroundColor3 = C.accent, BackgroundTransparency = 0, ZIndex = 2,
})

local TAB_NAMES = { "Mods", "Tune", "All fields" }
local tabButtons = {}
local tabX = 0
for _, name in ipairs(TAB_NAMES) do
	local b = Instance.new("TextButton")
	b.AutoButtonColor = false
	b.BackgroundTransparency = 1
	b.Font = Enum.Font.GothamBold
	b.TextSize = 14
	b.TextColor3 = C.dim
	b.Text = name
	b.Size = UDim2.fromOffset(#name * 8 + 28, 32)
	b.Position = UDim2.fromOffset(tabX, 0)
	b.Parent = tabBar
	tabX += b.Size.X.Offset
	tabButtons[name] = b
end

ui.search = Instance.new("TextBox")
ui.search.AnchorPoint = Vector2.new(1, 0)
ui.search.Position = UDim2.new(1, 0, 0, 2)
ui.search.Size = UDim2.fromOffset(170, 26)
ui.search.BackgroundColor3 = C.panel
ui.search.BorderSizePixel = 0
ui.search.ClearTextOnFocus = false
ui.search.Font = Enum.Font.Gotham
ui.search.TextSize = 13
ui.search.TextColor3 = C.text
ui.search.PlaceholderText = "Search fields"
ui.search.PlaceholderColor3 = C.faint
ui.search.TextXAlignment = Enum.TextXAlignment.Left
ui.search.Text = ""
ui.search.Visible = false
ui.search.Parent = tabBar
Kit.Corner(ui.search, 6)
Kit.Stroke(ui.search, C.line, 1, 0.3)
Kit.Pad(ui.search, 0, 10, 10, 0)

--------------------------------------------------------------
-- pages
--------------------------------------------------------------

local FOOT_H = 58
local PAGE_TOP = 184

local function page(name)
	local s = Instance.new("ScrollingFrame")
	s.Name = name
	s.Position = UDim2.fromOffset(16, PAGE_TOP)
	s.Size = UDim2.new(1, -24, 1, -(PAGE_TOP + FOOT_H))
	s.BackgroundTransparency = 1
	s.BorderSizePixel = 0
	s.ScrollBarThickness = 4
	s.ScrollBarImageColor3 = C.line
	s.AutomaticCanvasSize = Enum.AutomaticSize.Y
	s.CanvasSize = UDim2.new(0, 0, 0, 0)
	s.ScrollingDirection = Enum.ScrollingDirection.Y
	s.Visible = false
	s.Parent = panel
	Kit.Pad(s, 2, 0, 10, 12)
	return s
end

local pages = { ["Mods"] = page("Mods"), ["Tune"] = page("Tune"), ["All fields"] = page("Fields") }

--------------------------------------------------------------
-- footer
--------------------------------------------------------------

local footer = frame(panel, {
	Name = "Footer", AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 0, 1, 0),
	Size = UDim2.new(1, 0, 0, FOOT_H),
})
frame(footer, { Size = UDim2.new(1, -32, 0, 1), Position = UDim2.fromOffset(16, 0),
	BackgroundColor3 = C.lineSoft, BackgroundTransparency = 0 })

ui.hintDefault = "Live for everyone on the server, NPCs too. Gone when it stops -- Copy as Lua keeps it."
ui.hint = label(footer, ui.hintDefault, C.faint, 12)
ui.hint.Position = UDim2.fromOffset(20, 0)
ui.hint.Size = UDim2.new(1, -270, 1, 0)
ui.hint.TextWrapped = true

local copyButton = Kit.Button(footer, "Copy as Lua", "normal")
copyButton.AnchorPoint = Vector2.new(1, 0.5)
copyButton.Position = UDim2.new(1, -124, 0.5, 0)
copyButton.Size = UDim2.fromOffset(112, 32)
copyButton.TextSize = 13

local resetButton = Kit.Button(footer, "Reset all", "danger")
resetButton.AnchorPoint = Vector2.new(1, 0.5)
resetButton.Position = UDim2.new(1, -16, 0.5, 0)
resetButton.Size = UDim2.fromOffset(100, 32)
resetButton.TextSize = 13
resetButton.TextColor3 = C.danger

--------------------------------------------------------------
-- the copy sheet
--------------------------------------------------------------

local sheet = frame(panel, {
	Name = "Copy", Size = UDim2.new(1, 0, 1, 0), BackgroundColor3 = C.bg,
	BackgroundTransparency = 0.05, Visible = false, ZIndex = 20,
})
Kit.Corner(sheet, 10)
local sheetTitle = label(sheet, "Paste these into the weapon's module", C.text, 15, true)
sheetTitle.Position = UDim2.fromOffset(20, 16)
sheetTitle.Size = UDim2.new(1, -40, 0, 22)
sheetTitle.ZIndex = 21
local sheetNote = label(sheet, "Click the text, Ctrl+A, Ctrl+C. It is in the console too.", C.dim, 12)
sheetNote.Position = UDim2.fromOffset(20, 40)
sheetNote.Size = UDim2.new(1, -40, 0, 16)
sheetNote.ZIndex = 21
local sheetBox = Instance.new("TextBox")
sheetBox.Position = UDim2.fromOffset(20, 66)
sheetBox.Size = UDim2.new(1, -40, 1, -128)
sheetBox.BackgroundColor3 = C.panel
sheetBox.BorderSizePixel = 0
sheetBox.ClearTextOnFocus = false
sheetBox.MultiLine = true
sheetBox.TextEditable = false
sheetBox.Font = Enum.Font.Code
sheetBox.TextSize = 13
sheetBox.TextColor3 = C.text
sheetBox.TextXAlignment = Enum.TextXAlignment.Left
sheetBox.TextYAlignment = Enum.TextYAlignment.Top
sheetBox.TextWrapped = false
sheetBox.ClipsDescendants = true
sheetBox.ZIndex = 21
sheetBox.Parent = sheet
Kit.Corner(sheetBox, 6)
Kit.Pad(sheetBox, 10, 12, 12, 10)
local sheetClose = Kit.Button(sheet, "Done", "primary", function() sheet.Visible = false end)
sheetClose.AnchorPoint = Vector2.new(1, 1)
sheetClose.Position = UDim2.new(1, -20, 1, -16)
sheetClose.Size = UDim2.fromOffset(100, 32)
sheetClose.ZIndex = 21
sheetBox.Focused:Connect(function()
	sheetBox.SelectionStart = 1
	sheetBox.CursorPosition = #sheetBox.Text + 1
end)

--=====================================================================
-- MODS PAGE
--=====================================================================

local function paintCard(card)
	local class = st.class
	local fits = class ~= nil and next(WeaponTuning.ModEdits(class, card.mod)) ~= nil
	local on = class ~= nil and WeaponTuning.ModOn(class, card.mod)
	card.on, card.fits = on, fits

	local info = Kit.HOVER
	Kit.Tween(card.frame, info, {
		BackgroundColor3 = on and card.mod.colour or C.panel,
		BackgroundTransparency = on and 0.84 or 0,
	})
	Kit.Tween(card.stroke, info, {
		Color = on and card.mod.colour or C.lineSoft,
		Transparency = on and 0 or 0,
	})
	card.name.TextColor3 = fits and C.text or C.faint
	card.desc.TextColor3 = fits and C.dim or C.faint
	card.desc.Text = fits and card.mod.text or "Does not fit this weapon."
	card.strip.BackgroundTransparency = fits and 0 or 0.7

	if card.mod.roll then
		card.pill.Visible = fits
		card.pillText.Text = "ROLL"
		card.pill.BackgroundColor3 = C.raised
		card.pillText.TextColor3 = C.text
	else
		card.pill.Visible = on
		card.pillText.Text = "ON"
		card.pill.BackgroundColor3 = card.mod.colour
		card.pillText.TextColor3 = Color3.fromRGB(12, 14, 18)
	end
end

local function buildMods()
	local holder = pages["Mods"]
	for _, child in ipairs(holder:GetChildren()) do
		if child:IsA("GuiObject") then child:Destroy() end
	end
	table.clear(ui.cards)

	if not holder:FindFirstChildOfClass("UIGridLayout") then
		local grid = Instance.new("UIGridLayout")
		grid.CellSize = UDim2.new(0.5, -6, 0, 86)
		grid.CellPadding = UDim2.fromOffset(10, 10)
		grid.SortOrder = Enum.SortOrder.LayoutOrder
		grid.Parent = holder
	end

	for i, mod in ipairs(WeaponTuning.MODS) do
		local b = Instance.new("TextButton")
		b.AutoButtonColor = false
		b.Text = ""
		b.LayoutOrder = i
		b.BackgroundColor3 = C.panel
		b.BorderSizePixel = 0
		b.ClipsDescendants = true
		b.Parent = holder
		Kit.Corner(b, 8)
		local stroke = Kit.Stroke(b, C.lineSoft, 1, 0)

		local stripe = frame(b, { Size = UDim2.new(0, 4, 1, 0), BackgroundColor3 = mod.colour, BackgroundTransparency = 0 })
		local name = label(b, mod.name, C.text, 15, true)
		name.Position = UDim2.fromOffset(16, 10)
		name.Size = UDim2.new(1, -70, 0, 20)
		name.TextTruncate = Enum.TextTruncate.AtEnd
		local desc = label(b, mod.text, C.dim, 12)
		desc.Position = UDim2.fromOffset(16, 34)
		desc.Size = UDim2.new(1, -26, 0, 44)
		desc.TextWrapped = true
		desc.TextYAlignment = Enum.TextYAlignment.Top

		local pill = frame(b, {
			AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -10, 0, 10),
			Size = UDim2.fromOffset(44, 20), BackgroundColor3 = mod.colour, BackgroundTransparency = 0, Visible = false,
		})
		Kit.Corner(pill, 10)
		local pillText = label(pill, "ON", Color3.fromRGB(12, 14, 18), 11, true)
		pillText.Size = UDim2.new(1, 0, 1, 0)
		pillText.TextXAlignment = Enum.TextXAlignment.Center

		local card = { mod = mod, frame = b, stroke = stroke, strip = stripe, name = name, desc = desc,
			pill = pill, pillText = pillText }
		table.insert(ui.cards, card)

		b.MouseEnter:Connect(function()
			if card.fits then Kit.Tween(stroke, Kit.HOVER, { Color = mod.colour }) end
		end)
		b.MouseLeave:Connect(function()
			Kit.Tween(stroke, Kit.HOVER, { Color = card.on and mod.colour or C.lineSoft })
		end)
		b.Activated:Connect(function()
			if not st.class or not card.fits then return end
			send("mod", st.class, mod.id, nil)
		end)
		paintCard(card)
	end
end

--=====================================================================
-- TUNE PAGE
--=====================================================================

local function shown(class, schema)
	if schema.group == "Scope" then return false end
	return WeaponTuning.CanSet(class, schema.path)
end

local function sectionHeader(parent, title, colour)
	local holder = frame(parent, { Size = UDim2.new(1, 0, 0, 34) })
	Kit.Order(parent, holder)
	local dot = frame(holder, {
		AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 0, 0, 22),
		Size = UDim2.fromOffset(8, 8), BackgroundColor3 = colour or C.accent, BackgroundTransparency = 0,
	})
	Kit.Corner(dot, 4)
	local l = label(holder, string.upper(title), colour or C.accent, 12, true)
	l.Position = UDim2.fromOffset(16, 14)
	l.Size = UDim2.new(1, -16, 0, 16)
	frame(holder, {
		AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 0, 1, 0), Size = UDim2.new(1, 0, 0, 1),
		BackgroundColor3 = C.lineSoft, BackgroundTransparency = 0,
	})
	return holder
end

local function note(parent, text)
	local l = label(parent, text, C.faint, 12)
	l.Size = UDim2.new(1, 0, 0, 30)
	l.TextWrapped = true
	Kit.Order(parent, l)
	return l
end

local GROUP_COLOURS = {
	["Damage"] = Color3.fromRGB(255, 110, 110),
	["Firing"] = Color3.fromRGB(255, 190, 90),
	["Accuracy & recoil"] = Color3.fromRGB(120, 200, 255),
	["Bullet flight"] = Color3.fromRGB(150, 220, 140),
	["Hitscan beam"] = Color3.fromRGB(255, 120, 170),
	["Projectile"] = Color3.fromRGB(255, 150, 70),
	["Movement"] = Color3.fromRGB(110, 230, 200),
}

local function valueOf(class, schema)
	local v = WeaponTuning.Get(class, schema.path)
	if v == nil then return schema.default, false end
	return v, true
end

local function tuneRow(parent, class, schema)
	local value, present = valueOf(class, schema)
	local row = frame(parent, { Size = UDim2.new(1, 0, 0, 38) })
	Kit.Order(parent, row)
	helpOn(row, ("%s -- %s%s"):format(schema.path, schema.text or "",
		present and "" or "  (not on this weapon: the engine's default shown)"))

	local name = label(row, schema.label, C.text, 14)
	name.Size = UDim2.new(0.4, -30, 1, 0)
	name.TextTruncate = Enum.TextTruncate.AtEnd

	local entry = { schema = schema, name = name }
	local path = schema.path

	entry.reset = smallButton(row, "↺", function()
		if st.class then send("reset", st.class, path) end
	end)
	entry.reset.AnchorPoint = Vector2.new(0, 0.5)
	entry.reset.Position = UDim2.new(0.4, -28, 0.5, 0)
	entry.reset.Visible = false

	local slot = frame(row, { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, 0, 0, 0),
		Size = UDim2.new(0.6, 0, 1, 0) })

	if schema.kind == "bool" then
		entry.set = Kit.Toggle(slot, value == true, function(on)
			st.touched[path] = os.clock()
			if st.class then send("set", st.class, path, on) end
		end)
	elseif schema.kind == "choice" then
		local options, index = {}, 1
		for i, option in ipairs(schema.options) do
			table.insert(options, { label = option, value = option })
			if option == value then index = i end
		end
		entry.set = Kit.Segmented(slot, options, index, function(v)
			st.touched[path] = os.clock()
			if st.class then send("set", st.class, path, v) end
		end)
	else
		-- Wider than the schema's range when the weapon already is: a mod's
		-- 999 damage would otherwise show as the slider's 500.
		local lo, hi = schema.min or 0, schema.max or 100
		if type(value) == "number" then
			if value > hi then hi = value * 1.25 end
			if value < lo then lo = value end
		end
		entry.min, entry.max = lo, hi
		entry.set = Kit.Slider(slot, lo, hi, type(value) == "number" and value or lo, schema.step,
			formatFor(schema.step), function(v)
				st.touched[path] = os.clock()
				st.pending[path] = v
				st.sendAt[path] = os.clock() + SEND_DELAY
			end)
	end

	ui.tuneRows[path] = entry
	return entry
end

local function buildTune()
	local holder = pages["Tune"]
	for _, child in ipairs(holder:GetChildren()) do
		if child:IsA("GuiObject") then child:Destroy() end
	end
	table.clear(ui.tuneRows)
	if not holder:FindFirstChildOfClass("UIListLayout") then Kit.List(holder, 2) end

	local class = st.class
	if not class then return end
	local stats = WeaponRegistry.Stats(class) or {}
	local isProjectile = type(stats.projectile) == "table"
	local explodes = isProjectile and type(stats.projectile.explode) == "table"
	local hasBeam = type(stats.beam) == "table"

	for _, group in ipairs(WeaponTuning.GROUPS) do
		local fields = {}
		for _, schema in ipairs(WeaponTuning.SCHEMA) do
			if schema.group == group and shown(class, schema) then table.insert(fields, schema) end
		end
		sectionHeader(holder, group, GROUP_COLOURS[group])

		if group == "Hitscan beam" and not hasBeam then
			note(holder, "No beam on this weapon. The Laser Beam or Railgun mod gives it one.")
		elseif group == "Projectile" and not isProjectile then
			note(holder, "Not a launcher. The Rocket Launcher, Grenade Launcher or Explosive Rounds mod makes it one.")
		elseif #fields == 0 then
			note(holder, "Nothing here fits this weapon.")
		else
			if group == "Bullet flight" and isProjectile then
				note(holder, "It fires a projectile, so these wait until it fires bullets again.")
			end
			for _, schema in ipairs(fields) do
				local isBlast = schema.path:find("^projectile%.explode%.") ~= nil
				if not isBlast or explodes then tuneRow(holder, class, schema) end
			end
			if group == "Projectile" and not explodes then
				note(holder, "It does not explode. Turn on Rocket or Grenade Launcher for a blast to tune.")
			end
		end
	end
end

--=====================================================================
-- ALL FIELDS PAGE
--=====================================================================

local function fieldRow(parent, class, path)
	local row = frame(parent, { Size = UDim2.new(1, 0, 0, 30) })
	Kit.Order(parent, row)
	local schema = WeaponTuning.SCHEMA_BY_PATH[path]
	if schema then helpOn(row, ("%s -- %s"):format(path, schema.text or "")) end

	local name = label(row, path, C.dim, 13, false, Enum.Font.Code)
	name.Size = UDim2.new(0.5, -10, 1, 0)
	name.TextTruncate = Enum.TextTruncate.AtEnd

	local box = Instance.new("TextBox")
	box.Position = UDim2.new(0.5, 0, 0, 3)
	box.Size = UDim2.fromOffset(110, 24)
	box.BackgroundColor3 = C.panel
	box.BorderSizePixel = 0
	box.ClearTextOnFocus = false
	box.Font = Enum.Font.Code
	box.TextSize = 13
	box.TextColor3 = C.warn
	box.TextXAlignment = Enum.TextXAlignment.Left
	box.Text = literal(WeaponTuning.Get(class, path))
	box.Parent = row
	Kit.Corner(box, 5)
	Kit.Pad(box, 0, 8, 8, 0)
	local boxStroke = Kit.Stroke(box, C.line, 1, 0.6)
	box.Focused:Connect(function() Kit.Tween(boxStroke, Kit.HOVER, { Transparency = 0, Color = C.accent }) end)

	local was = label(row, "", C.faint, 11)
	was.Position = UDim2.new(0.5, 146, 0, 0)
	was.Size = UDim2.new(0.5, -150, 1, 0)
	was.TextTruncate = Enum.TextTruncate.AtEnd

	local reset = smallButton(row, "↺", function()
		if st.class then send("reset", st.class, path) end
	end)
	reset.AnchorPoint = Vector2.new(0, 0.5)
	reset.Position = UDim2.new(0.5, 116, 0.5, 0)
	reset.Visible = false

	box.FocusLost:Connect(function(enterPressed)
		Kit.Tween(boxStroke, Kit.HOVER, { Transparency = 0.6, Color = C.line })
		if not enterPressed then
			-- Abandoned: the live value back, rather than a half-typed number
			-- sitting there looking authoritative.
			box.Text = literal(WeaponTuning.Get(st.class, path))
			return
		end
		if st.class then send("set", st.class, path, box.Text) end
	end)

	ui.fieldRows[path] = { box = box, was = was, reset = reset, name = name, row = row }
end

local function filterFields()
	local q = string.lower(st.search)
	for path, entry in pairs(ui.fieldRows) do
		entry.row.Visible = q == "" or string.find(string.lower(path), q, 1, true) ~= nil
	end
end

local function buildFields()
	local holder = pages["All fields"]
	for _, child in ipairs(holder:GetChildren()) do
		if child:IsA("GuiObject") then child:Destroy() end
	end
	table.clear(ui.fieldRows)
	if not holder:FindFirstChildOfClass("UIListLayout") then Kit.List(holder, 2) end
	local class = st.class
	if not class then return end
	for _, path in ipairs(WeaponTuning.Fields(class)) do fieldRow(holder, class, path) end
	filterFields()
end

--=====================================================================
-- REFRESH
--=====================================================================

-- The shape the pages were built for: which fields exist, and the tables
-- that change what Tune shows. Values changing keeps the shape; a field
-- added or taken away does not.
local function signature(class)
	if not class then return "" end
	local stats = WeaponRegistry.Stats(class) or {}
	local parts = WeaponTuning.Fields(class)
	table.insert(parts, type(stats.projectile) == "table" and "P" or "-")
	table.insert(parts, (type(stats.projectile) == "table" and type(stats.projectile.explode) == "table") and "X" or "-")
	table.insert(parts, type(stats.beam) == "table" and "B" or "-")
	return table.concat(parts, "|")
end

local function short(n, digits)
	if n == nil then return "--" end
	if n >= 1000 then return string.format("%.1fk", n / 1000) end
	return string.format("%." .. (digits or 0) .. "f", n)
end

local function refreshNumbers()
	local class = st.class
	local s = class and WeaponTuning.Stats(class)
	if not s then
		for _, l in pairs(ui.tiles) do l.Text = "--" end
		return
	end
	ui.tiles.dps.Text = short(s.dps)
	if s.shotsToKill then
		ui.tiles.ttk.Text = s.shotsToKill == 1 and "1 shot"
			or ("%d shots · %ss"):format(s.shotsToKill, short(s.timeToKill, 2))
	else
		ui.tiles.ttk.Text = "never"
	end
	ui.tiles.mag.Text = ("%d · %ss"):format(s.mag, short(s.dumpTime, 1))
	if s.speed then
		ui.tiles.round.Text = ("%s %s/s"):format(s.kind, short(s.speed))
	else
		ui.tiles.round.Text = s.kind
	end
end

local function refreshBanner()
	local why = nil
	if not WeaponTune then
		why = "The WeaponTune remote is missing -- nothing can be changed."
	elseif not Config.Get("sv_cheats") or Config.Get("sv_cheats") == 0 then
		why = "sv_cheats is 0, so the server refuses changes. Type  sv_cheats 1  in the console."
	end
	ui.banner.Visible = why ~= nil
	ui.bannerText.Text = why or ""
	strip.Position = UDim2.fromOffset(16, why and 100 or 70)
	tabBar.Position = UDim2.fromOffset(16, why and 172 or 142)
	local top = why and PAGE_TOP + 30 or PAGE_TOP
	for _, p in pairs(pages) do
		p.Position = UDim2.fromOffset(16, top)
		p.Size = UDim2.new(1, -24, 1, -(top + FOOT_H))
	end
end

local function refreshValues()
	local class = st.class
	if not class then return end
	local now = os.clock()

	for _, card in ipairs(ui.cards) do paintCard(card) end

	local needRebuild = false
	for path, entry in pairs(ui.tuneRows) do
		local changed = WeaponTuning.IsChanged(class, path)
		entry.name.TextColor3 = changed and C.warn or C.text
		entry.reset.Visible = changed
		if now - (st.touched[path] or 0) > HOLD_REMOTE and st.pending[path] == nil then
			local value = valueOf(class, entry.schema)
			if type(value) == "number" and entry.max and (value > entry.max or value < entry.min) then
				needRebuild = true
			elseif value ~= nil then
				entry.set(value)
			end
		end
	end

	for path, entry in pairs(ui.fieldRows) do
		local changed = WeaponTuning.IsChanged(class, path)
		if not entry.box:IsFocused() then entry.box.Text = literal(WeaponTuning.Get(class, path)) end
		entry.box.TextColor3 = changed and C.good or C.warn
		entry.name.TextColor3 = changed and C.text or C.dim
		entry.reset.Visible = changed
		entry.was.Text = changed and ("was " .. literal(WeaponTuning.Original(class, path))) or ""
	end

	local n = #WeaponTuning.ChangedPaths(class)
	ui.pill.Visible = n > 0
	ui.pillText.Text = n == 1 and "1 changed" or (n .. " changed")
	refreshNumbers()
	if needRebuild then st.rebuild = true end
end

local function rebuildAll()
	local class = st.class
	ui.title.Text = class and (WeaponRegistry.Stats(class) and WeaponRegistry.Stats(class).displayName or class)
		or "Hold a weapon"
	local scroll = {}
	for name, p in pairs(pages) do scroll[name] = p.CanvasPosition end
	buildMods()
	buildTune()
	buildFields()
	if not class then
		note(pages["Tune"], "Hold a weapon to tune it. The lab follows whatever is in your hands.")
	end
	for name, p in pairs(pages) do
		task.defer(function() p.CanvasPosition = scroll[name] or Vector2.zero end)
	end
	st.built = signature(class)
	refreshBanner()
	refreshValues()
end

local function showTab(name)
	st.tab = name
	for tabName, b in pairs(tabButtons) do
		Kit.Tween(b, Kit.HOVER, { TextColor3 = tabName == name and C.text or C.dim })
		pages[tabName].Visible = tabName == name
	end
	local b = tabButtons[name]
	Kit.Tween(tabUnderline, Kit.OPEN, {
		Position = UDim2.new(0, b.Position.X.Offset + 12, 1, 0),
		Size = UDim2.fromOffset(b.Size.X.Offset - 24, 2),
	})
	ui.search.Visible = name == "All fields"
end

for name, b in pairs(tabButtons) do
	b.Activated:Connect(function() showTab(name) end)
	b.MouseEnter:Connect(function()
		if st.tab ~= name then Kit.Tween(b, Kit.HOVER, { TextColor3 = C.text }) end
	end)
	b.MouseLeave:Connect(function()
		if st.tab ~= name then Kit.Tween(b, Kit.HOVER, { TextColor3 = C.dim }) end
	end)
end

ui.search:GetPropertyChangedSignal("Text"):Connect(function()
	st.search = ui.search.Text
	filterFields()
end)

--=====================================================================
-- OPEN / CLOSE
--=====================================================================

local function setOpen(open)
	if st.open == open then return end
	st.open = open

	-- The panel needs the cursor but not a frozen game, so it takes modal
	-- ownership by name rather than being listed in Input.MODAL_GUIS.
	Input.SetModal("WeaponEditor", open)

	if open then
		gui.Enabled = true
		st.class = heldClass()
		sheet.Visible = false
		rebuildAll()
		showTab(st.tab)
		panelScale.Scale = 0.96
		Kit.Tween(panelScale, Kit.OPEN, { Scale = 1 })
	else
		local t = Kit.Tween(panelScale, Kit.CLOSE, { Scale = 0.96 })
		t.Completed:Once(function()
			if not st.open then gui.Enabled = false end
		end)
		-- Anything still waiting to be sent goes now.
		for path, value in pairs(st.pending) do
			if st.class then send("set", st.class, path, value) end
		end
		table.clear(st.pending)
	end
end

closeButton.Activated:Connect(function() setOpen(false) end)

resetButton.Activated:Connect(function()
	if st.class then send("resetall", st.class) end
end)

copyButton.Activated:Connect(function()
	local text = st.class and WeaponTuning.Export(st.class)
	if not text then
		ui.hint.Text = "Nothing has been changed on this weapon yet."
		return
	end
	reply(text)
	sheetBox.Text = text
	sheet.Visible = true
end)

-- The server made a change; this is where every screen finds out, this one
-- included. Nothing is changed locally anywhere else.
if WeaponTune then
	WeaponTune.OnClientEvent:Connect(function(action, class, path, value)
		if action == "set" then
			local ok = WeaponTuning.Set(class, path, value, true)
			-- A copy made a moment ago (an upgraded gun) may not have
			-- replicated yet: tried again for a few seconds.
			if not ok then
				task.spawn(function()
					for _ = 1, 20 do
						task.wait(0.5)
						if WeaponTuning.Set(class, path, value, true) then
							if class == st.class and st.open then st.dirty = true end
							return
						end
					end
				end)
			end
		elseif action == "reset" then
			WeaponTuning.Reset(class, path)
		else
			return
		end
		if class == st.class and st.open then st.dirty = true end
	end)
end

-- Every frame while open: send what a slider settled on, follow the weapon
-- in your hands, and refresh what changed.
RunService.Heartbeat:Connect(function()
	if not st.open then return end
	local now = os.clock()

	for path, at in pairs(st.sendAt) do
		if now >= at then
			local value = st.pending[path]
			st.sendAt[path] = nil
			st.pending[path] = nil
			if value ~= nil and st.class then send("set", st.class, path, value) end
		end
	end

	local class = heldClass()
	if class and class ~= st.class then
		st.class = class
		table.clear(st.pending)
		table.clear(st.sendAt)
		st.rebuild = true
	end

	if st.rebuild or (st.dirty and signature(st.class) ~= st.built) then
		st.rebuild, st.dirty = false, false
		rebuildAll()
	elseif st.dirty then
		st.dirty = false
		refreshValues()
	end
end)

-- The cheats switch can flip while the panel is open.
task.spawn(function()
	while true do
		task.wait(1)
		if st.open then refreshBanner() end
	end
end)

--=====================================================================
-- COMMANDS
--=====================================================================

Config.Command("wedit", {
	args = {},
	help = "open or close the weapon lab for the weapon you are holding",
	run = function(ctx)
		local opening = not st.open
		setOpen(opening)
		if opening and ctx and ctx.reply then
			local class = heldClass()
			ctx.reply(class
				and ("[wedit] %s -- changes are live for everyone, and gone on restart unless copied"):format(class)
				or "[wedit] hold a weapon -- the lab follows whatever is in your hands")
		end
		return true
	end,
})

Config.Command("wedit_close", {
	args = {},
	help = "close the weapon lab",
	run = function() setOpen(false) end,
})
