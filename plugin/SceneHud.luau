-- ModuleScript: SceneHud
--
-- A SMALL PANEL ON THE 3D VIEW (bottom left), there whenever the plugin is,
-- open or not: the Debug view and the Labels switched on and off where you
-- are looking, and each kind of debug drawing on its own -- its colour is
-- the legend. Folds to one line ("GLACIER"); whether it is folded is
-- remembered. Not drawn while the game is running (Play).
--
-- It changes the Overlay's state and tells the plugin (onChange), which
-- starts or stops the drawing and redraws its own panel to match.
--
-- CENTRE MARK: a cross and a dot at the exact middle of the view, and faint
-- lines right across it -- the line of fire, for lining up a weapon's
-- sights in an aim animation (with the camera at the game's eye: the
-- Weapons tab's Animate, Eyes). Remembered.

local CoreGui = game:GetService("CoreGui")
local RunService = game:GetService("RunService")

local Overlay = require(script.Parent.Overlay)
local DebugView = require(script.Parent.DebugView)

local SceneHud = {}

local OPEN_SETTING = "GlacierDevTools_hudOpen"
local CENTRE_SETTING = "GlacierDevTools_centreMark"
local BG = Color3.fromRGB(28, 28, 32)
local TEXT = Color3.fromRGB(230, 230, 235)
local DIM = Color3.fromRGB(150, 150, 160)
local ON = Color3.fromRGB(90, 200, 120)

local plugin, onChange
local gui, body
local open = true
local rows = {}   -- { button, isOn = fn, colour }
local centreOn, centreGui = false, nil

local function corner(parent, r)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, r or 6)
	c.Parent = parent
end

local function paint(row)
	local on = row.isOn()
	row.box.Text = on and "x" or ""
	row.box.BackgroundColor3 = on and (row.colour or ON) or Color3.fromRGB(55, 55, 62)
	row.label.TextColor3 = on and TEXT or DIM
end

local function addRow(text, isOn, set, colour, indent)
	local button = Instance.new("TextButton")
	button.Name = text
	button.AutoButtonColor = false
	button.BackgroundTransparency = 1
	button.Size = UDim2.new(0, 170, 0, 20)
	button.Text = ""
	button.LayoutOrder = #rows + 10
	button.Parent = body

	local box = Instance.new("TextLabel")
	box.Size = UDim2.new(0, 14, 0, 14)
	box.Position = UDim2.new(0, indent and 14 or 0, 0.5, -7)
	box.Font = Enum.Font.GothamBold
	box.TextSize = 10
	box.TextColor3 = Color3.new(0, 0, 0)
	box.BorderSizePixel = 0
	box.Parent = button
	corner(box, 3)

	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Position = UDim2.new(0, (indent and 14 or 0) + 20, 0, 0)
	label.Size = UDim2.new(1, -40, 1, 0)
	label.Font = Enum.Font.Gotham
	label.TextSize = 13
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.Text = text
	label.Parent = button

	local row = { button = button, box = box, label = label, isOn = isOn, colour = colour, indent = indent }
	table.insert(rows, row)
	button.MouseButton1Click:Connect(function()
		set(not isOn())
		SceneHud.Refresh()
		if onChange then onChange() end
	end)
	paint(row)
	return row
end

-- The mark itself: its own screen over the whole view (no inset), so its
-- middle is the camera's.
local function drawCentre()
	if centreOn and not centreGui then
		centreGui = Instance.new("ScreenGui")
		centreGui.Name = "GlacierCentreMark"
		centreGui.ResetOnSpawn = false
		centreGui.IgnoreGuiInset = true
		centreGui.DisplayOrder = 19
		local function bar(horizontal, length, thickness, colour, transparency, scaleLength)
			local f = Instance.new("Frame")
			f.AnchorPoint = Vector2.new(0.5, 0.5)
			f.Position = UDim2.fromScale(0.5, 0.5)
			f.BorderSizePixel = 0
			f.BackgroundColor3 = colour
			f.BackgroundTransparency = transparency
			if horizontal then
				f.Size = scaleLength and UDim2.new(1, 0, 0, thickness) or UDim2.fromOffset(length, thickness)
			else
				f.Size = scaleLength and UDim2.new(0, thickness, 1, 0) or UDim2.fromOffset(thickness, length)
			end
			f.Parent = centreGui
			return f
		end
		local white, black = Color3.new(1, 1, 1), Color3.new(0, 0, 0)
		-- Faint lines right across, to sight along.
		bar(true, 0, 1, white, 0.7, true)
		bar(false, 0, 1, white, 0.7, true)
		-- A cross that reads on anything: white over a dark edge.
		bar(true, 41, 3, black, 0.2)
		bar(false, 41, 3, black, 0.2)
		bar(true, 39, 1, white, 0)
		bar(false, 39, 1, white, 0)
		-- The dead centre.
		local dot = bar(true, 5, 5, black, 0)
		local inner = bar(true, 3, 3, Color3.fromRGB(255, 70, 70), 0)
		inner.ZIndex, dot.ZIndex = 3, 2
		centreGui.Parent = CoreGui
	elseif not centreOn and centreGui then
		centreGui:Destroy()
		centreGui = nil
	end
end

local function layout()
	if not gui then return end
	body.Visible = open
	gui.Panel.Header.Text = open and "GLACIER  debug   -" or "GLACIER  debug   +"
end

function SceneHud.Init(p, changed)
	plugin, onChange = p, changed
	if RunService:IsRunning() then return end
	local ok, saved = pcall(function() return plugin:GetSetting(OPEN_SETTING) end)
	if ok and saved == false then open = false end
	local okC, savedC = pcall(function() return plugin:GetSetting(CENTRE_SETTING) end)
	centreOn = okC and savedC == true

	gui = Instance.new("ScreenGui")
	gui.Name = "GlacierSceneHud"
	gui.ResetOnSpawn = false
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.DisplayOrder = 20

	local panel = Instance.new("Frame")
	panel.Name = "Panel"
	panel.AnchorPoint = Vector2.new(0, 1)
	panel.Position = UDim2.new(0, 12, 1, -12)
	panel.AutomaticSize = Enum.AutomaticSize.XY
	panel.Size = UDim2.new(0, 0, 0, 0)
	panel.BackgroundColor3 = BG
	panel.BackgroundTransparency = 0.12
	panel.BorderSizePixel = 0
	panel.Parent = gui
	corner(panel, 8)
	local pad = Instance.new("UIPadding")
	pad.PaddingTop, pad.PaddingBottom = UDim.new(0, 6), UDim.new(0, 8)
	pad.PaddingLeft, pad.PaddingRight = UDim.new(0, 10), UDim.new(0, 10)
	pad.Parent = panel
	local list = Instance.new("UIListLayout")
	list.SortOrder = Enum.SortOrder.LayoutOrder
	list.Padding = UDim.new(0, 2)
	list.Parent = panel

	local header = Instance.new("TextButton")
	header.Name = "Header"
	header.AutoButtonColor = false
	header.BackgroundTransparency = 1
	header.Size = UDim2.new(0, 170, 0, 20)
	header.Font = Enum.Font.GothamBold
	header.TextSize = 13
	header.TextColor3 = Color3.fromRGB(255, 200, 90)
	header.TextXAlignment = Enum.TextXAlignment.Left
	header.LayoutOrder = 0
	header.Parent = panel
	header.MouseButton1Click:Connect(function()
		open = not open
		pcall(function() plugin:SetSetting(OPEN_SETTING, open) end)
		layout()
	end)

	body = Instance.new("Frame")
	body.Name = "Body"
	body.BackgroundTransparency = 1
	body.AutomaticSize = Enum.AutomaticSize.XY
	body.Size = UDim2.new(0, 0, 0, 0)
	body.LayoutOrder = 1
	body.Parent = panel
	local bodyList = Instance.new("UIListLayout")
	bodyList.SortOrder = Enum.SortOrder.LayoutOrder
	bodyList.Padding = UDim.new(0, 1)
	bodyList.Parent = body

	addRow("Debug view", Overlay.DebugOn, Overlay.SetDebug)
	addRow("Tag labels", Overlay.LabelsOn, Overlay.SetLabels)
	addRow("Centre mark", function() return centreOn end, function(on)
		centreOn = on == true
		pcall(function() plugin:SetSetting(CENTRE_SETTING, centreOn) end)
		drawCentre()
	end, Color3.fromRGB(255, 70, 70))
	drawCentre()
	for _, c in ipairs(DebugView.CATEGORIES) do
		addRow(c.label, function() return Overlay.CategoryOn(c.key) end,
			function(on) Overlay.SetCategory(c.key, on) end, c.colour, true)
	end

	layout()
	SceneHud.Refresh()
	gui.Parent = CoreGui
end

-- Every switch as the Overlay has it now (after the panel changed one).
function SceneHud.Refresh()
	for _, row in ipairs(rows) do paint(row) end
	-- The kinds only matter while the debug view is on: hidden otherwise.
	local dbg = Overlay.DebugOn()
	for _, row in ipairs(rows) do
		if row.indent then row.button.Visible = dbg end
	end
end

--=====================================================================
-- MESSAGES on the 3D view: what an action did ("Playing ... (1.2 s)",
-- "Wrote sounds.Fire") pops up at the top of the view and fades, instead
-- of a line in the panel. A new one replaces the one showing. Errors are
-- red and stay longer; `hint` ones (help as you point at something) are
-- dimmer and brief. Empty text hides it.
--=====================================================================
local TweenService = game:GetService("TweenService")
local toastGui, toastFrame, toastLabel, toastStroke
local toastSerial = 0

local function makeToast()
	toastGui = Instance.new("ScreenGui")
	toastGui.Name = "GlacierToast"
	toastGui.ResetOnSpawn = false
	toastGui.DisplayOrder = 40
	toastGui.Enabled = false

	toastFrame = Instance.new("Frame")
	toastFrame.AnchorPoint = Vector2.new(0.5, 0)
	toastFrame.Position = UDim2.new(0.5, 0, 0, 56)
	toastFrame.AutomaticSize = Enum.AutomaticSize.XY
	toastFrame.Size = UDim2.new(0, 0, 0, 0)
	toastFrame.BackgroundColor3 = BG
	toastFrame.BorderSizePixel = 0
	toastFrame.Parent = toastGui
	corner(toastFrame, 8)
	toastStroke = Instance.new("UIStroke")
	toastStroke.Thickness = 1
	toastStroke.Parent = toastFrame
	local pad = Instance.new("UIPadding")
	pad.PaddingTop, pad.PaddingBottom = UDim.new(0, 7), UDim.new(0, 7)
	pad.PaddingLeft, pad.PaddingRight = UDim.new(0, 12), UDim.new(0, 12)
	pad.Parent = toastFrame

	toastLabel = Instance.new("TextLabel")
	toastLabel.BackgroundTransparency = 1
	toastLabel.AutomaticSize = Enum.AutomaticSize.XY
	toastLabel.Size = UDim2.new(0, 0, 0, 0)
	toastLabel.Font = Enum.Font.Gotham
	toastLabel.TextSize = 14
	toastLabel.TextWrapped = true
	toastLabel.TextXAlignment = Enum.TextXAlignment.Left
	toastLabel.Parent = toastFrame
	local limit = Instance.new("UISizeConstraint")
	limit.MaxSize = Vector2.new(560, 400)
	limit.Parent = toastLabel

	toastGui.Parent = CoreGui
end

function SceneHud.Toast(text, isError, hint)
	text = tostring(text or "")
	if text == "" then
		toastSerial = toastSerial + 1
		if toastGui then toastGui.Enabled = false end
		return
	end
	if not (toastGui and toastGui.Parent) then makeToast() end
	toastSerial = toastSerial + 1
	local mine = toastSerial
	local colour = isError and Color3.fromRGB(255, 120, 110) or (hint and DIM or TEXT)
	toastLabel.Text = "GLACIER   " .. text
	toastLabel.TextColor3 = colour
	toastLabel.TextTransparency = 0
	toastFrame.BackgroundTransparency = 0.08
	toastStroke.Color = isError and Color3.fromRGB(200, 70, 60) or Color3.fromRGB(70, 70, 80)
	toastStroke.Transparency = 0
	toastGui.Enabled = true
	local life = hint and 2 or ((isError and 6 or 2.5) + math.min(#text / 45, 4))
	task.delay(life, function()
		if mine ~= toastSerial or not toastGui then return end
		local info = TweenInfo.new(0.35)
		TweenService:Create(toastFrame, info, { BackgroundTransparency = 1 }):Play()
		TweenService:Create(toastLabel, info, { TextTransparency = 1 }):Play()
		TweenService:Create(toastStroke, info, { Transparency = 1 }):Play()
		task.delay(0.4, function()
			if mine == toastSerial and toastGui then toastGui.Enabled = false end
		end)
	end)
end

function SceneHud.Destroy()
	if gui then gui:Destroy() end
	if centreGui then centreGui:Destroy() end
	centreGui = nil
	gui, body, rows = nil, nil, {}
	if toastGui then toastGui:Destroy() end
	toastGui, toastFrame, toastLabel, toastStroke = nil, nil, nil, nil
end

return SceneHud
