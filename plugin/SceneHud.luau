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

local CoreGui = game:GetService("CoreGui")
local RunService = game:GetService("RunService")

local Overlay = require(script.Parent.Overlay)
local DebugView = require(script.Parent.DebugView)

local SceneHud = {}

local OPEN_SETTING = "GlacierDevTools_hudOpen"
local BG = Color3.fromRGB(28, 28, 32)
local TEXT = Color3.fromRGB(230, 230, 235)
local DIM = Color3.fromRGB(150, 150, 160)
local ON = Color3.fromRGB(90, 200, 120)

local plugin, onChange
local gui, body
local open = true
local rows = {}   -- { button, isOn = fn, colour }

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

	local row = { button = button, box = box, label = label, isOn = isOn, colour = colour }
	table.insert(rows, row)
	button.MouseButton1Click:Connect(function()
		set(not isOn())
		SceneHud.Refresh()
		if onChange then onChange() end
	end)
	paint(row)
	return row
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
	for i, row in ipairs(rows) do
		if i > 2 then row.button.Visible = dbg end
	end
end

function SceneHud.Destroy()
	if gui then gui:Destroy() end
	gui, body, rows = nil, nil, {}
end

return SceneHud
