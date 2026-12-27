-- ModuleScript: MenuKit
-- Parent: the `menu` ScreenGui  (a direct child of it -- see Locate below)
--
-- The look, the widgets and the motion shared by every screen hanging off the
-- main menu: the pause screen, the quit prompt, the settings panel.
--
-- WHY A MODULE AND NOT THREE COPIES. The settings panel alone needs a slider,
-- a toggle, a dropdown, a tab strip and a key-capture row; the quit prompt
-- needs the same buttons and the same open/close motion. Written twice they
-- would drift, and the one thing a menu cannot afford is two dialogs that
-- animate differently.
--
-- HOUSE STYLE. The palette is DevConsole's, shifted a little warmer and a lot
-- larger: a settings menu is read across the room, a console is read leaning
-- in. Everything else -- Code font, hairline strokes, no gradients on things
-- you press -- is deliberately the same, because this is one program.

local TweenService = game:GetService("TweenService")

local MenuKit = {}

--=====================================================================
-- PALETTE
--=====================================================================

MenuKit.C = {
	bg        = Color3.fromRGB(13, 14, 17),
	panel     = Color3.fromRGB(20, 22, 27),
	raised    = Color3.fromRGB(30, 33, 40),
	line      = Color3.fromRGB(52, 57, 66),
	lineSoft  = Color3.fromRGB(38, 42, 50),

	text      = Color3.fromRGB(226, 230, 238),
	dim       = Color3.fromRGB(132, 139, 152),
	faint     = Color3.fromRGB(88, 94, 105),

	accent    = Color3.fromRGB(90, 160, 255),
	accentDim = Color3.fromRGB(52, 96, 158),
	good      = Color3.fromRGB(130, 225, 150),
	warn      = Color3.fromRGB(255, 200, 90),
	danger    = Color3.fromRGB(255, 105, 105),
}

--=====================================================================
-- MOTION
--=====================================================================
-- One easing curve for everything that opens, one for everything that
-- responds to a pointer. Two curves is a house style; five is a mess.
--
-- Quint/Out for arrivals: it covers most of its distance immediately and
-- settles, which reads as fast even at a duration long enough to see. Quad/Out
-- for hovers, because a hover that takes as long as a panel opening feels
-- broken.

MenuKit.OPEN  = TweenInfo.new(0.28, Enum.EasingStyle.Quint, Enum.EasingDirection.Out)
MenuKit.CLOSE = TweenInfo.new(0.16, Enum.EasingStyle.Quint, Enum.EasingDirection.In)
MenuKit.HOVER = TweenInfo.new(0.12, Enum.EasingStyle.Quad,  Enum.EasingDirection.Out)
MenuKit.SNAP  = TweenInfo.new(0.07, Enum.EasingStyle.Quad,  Enum.EasingDirection.Out)

function MenuKit.Tween(inst, info, props)
	local t = TweenService:Create(inst, info, props)
	t:Play()
	return t
end

--=====================================================================
-- PRIMITIVES
--=====================================================================

function MenuKit.Corner(inst, radius)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, radius or 6)
	c.Parent = inst
	return c
end

function MenuKit.Stroke(inst, colour, thickness, transparency)
	local s = Instance.new("UIStroke")
	s.Color = colour or MenuKit.C.line
	s.Thickness = thickness or 1
	s.Transparency = transparency or 0
	s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	s.Parent = inst
	return s
end

function MenuKit.Pad(inst, all, left, right, bottom)
	local p = Instance.new("UIPadding")
	p.PaddingTop = UDim.new(0, all or 0)
	p.PaddingLeft = UDim.new(0, left or all or 0)
	p.PaddingRight = UDim.new(0, right or left or all or 0)
	p.PaddingBottom = UDim.new(0, bottom or all or 0)
	p.Parent = inst
	return p
end

-- Next in line under `parent`.
--
-- UIListLayout sorted by LayoutOrder falls back to NAME when the orders are
-- equal, and every row this kit builds is a Frame called "Frame" -- so leaving
-- them all at 0 scrambles a settings page into alphabetical order, which for
-- identically-named children is no order at all. Counting the existing
-- children gives a monotonic sequence for free; the layout objects among them
-- inflate the count and change nothing that matters.
function MenuKit.Order(parent, inst)
	inst.LayoutOrder = #parent:GetChildren()
	return inst
end

function MenuKit.List(parent, padding, direction)
	local l = Instance.new("UIListLayout")
	l.Padding = UDim.new(0, padding or 6)
	l.FillDirection = direction or Enum.FillDirection.Vertical
	l.SortOrder = Enum.SortOrder.LayoutOrder
	l.Parent = parent
	return l
end

function MenuKit.Label(parent, text, colour, size, bold)
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.Font = bold and Enum.Font.GothamBold or Enum.Font.Gotham
	l.TextSize = size or 14
	l.TextColor3 = colour or MenuKit.C.text
	l.TextXAlignment = Enum.TextXAlignment.Left
	l.TextYAlignment = Enum.TextYAlignment.Center
	l.RichText = true
	l.Text = text or ""
	l.Parent = parent
	return l
end

--=====================================================================
-- BUTTON
--=====================================================================

-- kind: "normal" | "primary" | "danger". The colour says what pressing it
-- does; nothing else about the button changes, so a row of them still reads
-- as a row.
function MenuKit.Button(parent, text, kind, onClick)
	-- In a themed panel ("bars"): words, no box (MenuKit.BarsButton).
	local T = parent and MenuKit.ThemeOf(parent)
	if T then return MenuKit.BarsButton(parent, text, kind, onClick, T) end
	local C = MenuKit.C
	local accent = C.accent
	if kind == "danger" then accent = C.danger end

	local b = Instance.new("TextButton")
	b.AutoButtonColor = false
	b.BackgroundColor3 = (kind == "primary") and accent or C.raised
	b.BackgroundTransparency = (kind == "primary") and 0.15 or 0.35
	b.BorderSizePixel = 0
	b.Font = Enum.Font.GothamMedium
	b.TextSize = 14
	b.TextColor3 = (kind == "primary") and Color3.fromRGB(8, 12, 20) or C.text
	b.Text = text
	b.Size = UDim2.new(1, 0, 0, 34)
	b.Parent = parent

	MenuKit.Corner(b, 6)
	local stroke = MenuKit.Stroke(b, C.line, 1, 0.4)

	-- Hover and press are on the STROKE and the fill, never on the size.
	-- A button that grows under the pointer moves the thing you are aiming at,
	-- which is the one place motion actively costs you.
	b.MouseEnter:Connect(function()
		MenuKit.Tween(b, MenuKit.HOVER, {
			BackgroundTransparency = (kind == "primary") and 0 or 0.12,
		})
		MenuKit.Tween(stroke, MenuKit.HOVER, { Transparency = 0, Color = accent })
	end)
	b.MouseLeave:Connect(function()
		MenuKit.Tween(b, MenuKit.HOVER, {
			BackgroundTransparency = (kind == "primary") and 0.15 or 0.35,
		})
		MenuKit.Tween(stroke, MenuKit.HOVER, { Transparency = 0.4, Color = C.line })
	end)
	b.MouseButton1Down:Connect(function()
		MenuKit.Tween(b, MenuKit.SNAP, { BackgroundTransparency = 0.45 })
	end)
	b.MouseButton1Up:Connect(function()
		MenuKit.Tween(b, MenuKit.SNAP, {
			BackgroundTransparency = (kind == "primary") and 0 or 0.12,
		})
	end)

	if onClick then b.Activated:Connect(onClick) end
	return b
end

--=====================================================================
-- ROW
--=====================================================================
-- A labelled setting: name on the left, control on the right. A description,
-- when there is one, is a TOOLTIP rather than a second line.
--
-- Inline descriptions were the obvious version and they were wrong. A page of
-- them is a wall of small grey text you stop reading by the fourth row, and
-- they push every row to fifty pixels whether it needs the height or not --
-- so the page you scroll is half again as long and the controls, which are
-- the thing you came for, are further apart than they need to be. Half-Life
-- put nothing under its rows at all; this keeps the help and moves it to
-- where you ask for it.
--
-- Rows with help wear a dim marker after the name, because a tooltip nobody
-- knows is there is the same as no tooltip.

local ROW_HEIGHT = 34

function MenuKit.Row(parent, name, description, slotWidth)
	local C = MenuKit.C
	local hasHelp = description ~= nil and description ~= ""

	local row = Instance.new("Frame")
	row.BackgroundTransparency = 1
	row.Size = UDim2.new(1, 0, 0, ROW_HEIGHT)
	MenuKit.Order(parent, row)
	row.Parent = parent

	local text = name
	if hasHelp then
		text = ('%s <font color="#5A6069">?</font>'):format(name)
	end

	local title = MenuKit.Label(row, text, C.text, 14)
	title.Size = UDim2.new(0.5, -8, 1, 0)
	title.Position = UDim2.new(0, 0, 0, 0)

	if hasHelp then
		MenuKit.Tip(row, description)
	end

	-- Where the control goes. Right-aligned and fixed width, because controls
	-- that size themselves to their content make a settings list look ragged.
	local slot = Instance.new("Frame")
	slot.BackgroundTransparency = 1
	slot.AnchorPoint = Vector2.new(1, 0)
	slot.Position = UDim2.new(1, 0, 0, 0)
	slot.Size = UDim2.new(0, slotWidth or 210, 0, ROW_HEIGHT)
	slot.Parent = row

	return row, slot
end

--=====================================================================
-- TOOLTIP
--=====================================================================

-- One tooltip instance for the whole panel, moved and refilled, rather than
-- one per row. Twenty hidden labels that exist only to be shown one at a time
-- is twenty instances and twenty layout passes for no reason.

local tipLayer, tipFrame, tipLabel

-- Where tooltips are drawn. Call it with the panel before building any rows;
-- rows built with no layer set simply have no tooltip, which is a degraded
-- page rather than an error.
function MenuKit.SetTipLayer(host)
	local C = MenuKit.C
	tipLayer = host

	tipFrame = Instance.new("Frame")
	tipFrame.Name = "Tooltip"
	tipFrame.BackgroundColor3 = C.bg
	tipFrame.BorderSizePixel = 0
	tipFrame.Visible = false
	tipFrame.ZIndex = 50
	tipFrame.AutomaticSize = Enum.AutomaticSize.Y
	tipFrame.Size = UDim2.new(0, 260, 0, 0)
	tipFrame.Parent = host
	MenuKit.Corner(tipFrame, 5)
	MenuKit.Stroke(tipFrame, C.line, 1, 0.2)
	MenuKit.Pad(tipFrame, 8, 10, 10, 8)

	tipLabel = MenuKit.Label(tipFrame, "", C.dim, 12)
	tipLabel.ZIndex = 51
	tipLabel.Size = UDim2.new(1, 0, 0, 0)
	tipLabel.AutomaticSize = Enum.AutomaticSize.Y
	tipLabel.TextWrapped = true
	tipLabel.TextYAlignment = Enum.TextYAlignment.Top

	return tipFrame
end

-- Shows `text` while the pointer is over `target`.
function MenuKit.Tip(target, text)
	if not tipFrame then return end

	target.MouseEnter:Connect(function()
		if not tipFrame then return end
		tipLabel.Text = text

		-- Placed under the row and to the left, in the layer's own space. The
		-- row's absolute position minus the layer's is the only conversion
		-- needed, and it stays correct if the panel is moved or the window
		-- resized -- which the panel's open animation does every time.
		local x = target.AbsolutePosition.X - tipLayer.AbsolutePosition.X
		local y = target.AbsolutePosition.Y - tipLayer.AbsolutePosition.Y
			+ target.AbsoluteSize.Y - 2

		tipFrame.Position = UDim2.fromOffset(x, y)
		tipFrame.Visible = true

		-- From nothing rather than from wherever the last one finished: a
		-- tooltip that slides across the panel between two rows is a
		-- distraction pretending to be polish.
		tipFrame.BackgroundTransparency = 1
		tipLabel.TextTransparency = 1
		MenuKit.Tween(tipFrame, MenuKit.HOVER, { BackgroundTransparency = 0.05 })
		MenuKit.Tween(tipLabel, MenuKit.HOVER, { TextTransparency = 0 })
	end)

	target.MouseLeave:Connect(function()
		if tipFrame then tipFrame.Visible = false end
	end)
end

--=====================================================================
-- TOGGLE
--=====================================================================

-- A CONTROLLER ON A VALUE: while `gui` is selected, left and right on the
-- d-pad or the left stick call onStep(-1 or 1), and keep calling it while
-- held. Left and right stay on it -- they change it rather than leave it;
-- up and down still go to the next row, and B (the settings panel) back.
function MenuKit.PadSteps(gui, onStep, onGained, onLost)
	local UserInputService = game:GetService("UserInputService")
	local UiSound = require(game:GetService("ReplicatedStorage"):WaitForChild("GlacierModules"):WaitForChild("UiSound"))
	local function change(dir)
		UiSound.Menu("move")
		onStep(dir)
	end
	gui.NextSelectionLeft = gui
	gui.NextSelectionRight = gui
	local conns = {}
	local stickDir, stickToken = 0, 0
	local function drop()
		for _, c in ipairs(conns) do c:Disconnect() end
		table.clear(conns)
		stickDir = 0
		stickToken += 1
	end
	gui.SelectionGained:Connect(function()
		drop()
		if onGained then onGained() end
		local since = os.clock()
		table.insert(conns, UserInputService.InputBegan:Connect(function(input)
			local kc = input.KeyCode
			local dir = (kc == Enum.KeyCode.DPadLeft and -1) or (kc == Enum.KeyCode.DPadRight and 1) or nil
			-- (Not the press that brought the selection here.)
			if not dir or os.clock() - since < 0.03 then return end
			change(dir)
			task.spawn(function()
				task.wait(0.35)
				while #conns > 0 and UserInputService:IsGamepadButtonDown(input.UserInputType, kc) do
					change(dir)
					task.wait(0.06)
				end
			end)
		end))
		table.insert(conns, UserInputService.InputChanged:Connect(function(input)
			if input.KeyCode ~= Enum.KeyCode.Thumbstick1 then return end
			local x = input.Position.X
			local dir = (x < -0.6 and -1) or (x > 0.6 and 1) or 0
			if dir == stickDir then return end
			stickDir = dir
			stickToken += 1
			if dir == 0 then return end
			local mine = stickToken
			change(dir)
			task.spawn(function()
				task.wait(0.4)
				while stickToken == mine and #conns > 0 do
					change(dir)
					task.wait(0.08)
				end
			end)
		end))
	end)
	gui.SelectionLost:Connect(function()
		drop()
		if onLost then onLost() end
	end)
end

--=====================================================================
-- THEMES
--=====================================================================
-- A panel can have its controls drawn another way: KitTheme on it (or on
-- any ancestor of the slot) names one. "bars", the settings menu's: a
-- military shooter's front end -- values as words (ON / OFF, the option's
-- name), sliders as a row of blocks with the number beside them, bold
-- condensed capitals, and orange for whatever you are on. The controls work
-- exactly as the plain ones do (the same callbacks, the same setter back,
-- the same pad steps); only how they look differs.

MenuKit.Condensed = Font.new("rbxasset://fonts/families/Oswald.json", Enum.FontWeight.Bold)

MenuKit.THEMES = {
	bars = {
		text  = Color3.fromRGB(236, 234, 228),
		dim   = Color3.fromRGB(160, 158, 152),
		faint = Color3.fromRGB(96, 94, 90),
		hot   = Color3.fromRGB(255, 96, 32),
		fill  = Color3.fromRGB(255, 228, 224),
		empty = Color3.fromRGB(64, 60, 58),
		danger = Color3.fromRGB(255, 92, 80),
	},
}

function MenuKit.ThemeOf(inst)
	local node = inst
	while node do
		local name = node:GetAttribute("KitTheme")
		if type(name) == "string" then return MenuKit.THEMES[name] end
		node = node.Parent
	end
	return nil
end

-- The text every "bars" control is drawn in.
local function barsText(inst, T, size)
	inst.FontFace = MenuKit.Condensed
	inst.TextSize = size or 20
	inst.TextColor3 = T.text
	inst.TextXAlignment = Enum.TextXAlignment.Left
	inst.TextYAlignment = Enum.TextYAlignment.Center
end

-- Lit while pointed at or selected, as a row is.
local function hotWhile(target, apply)
	local hovering, selected = false, false
	local function paint() apply(hovering or selected) end
	target.MouseEnter:Connect(function() hovering = true paint() end)
	target.MouseLeave:Connect(function() hovering = false paint() end)
	return function(on) selected = on paint() end
end

-- A button as words: condensed capitals, no box, orange under the pointer
-- or a controller's selection; a danger one red.
function MenuKit.BarsButton(parent, text, kind, onClick, T)
	local b = Instance.new("TextButton")
	b.AutoButtonColor = false
	b.BackgroundTransparency = 1
	b.BorderSizePixel = 0
	b.Text = text
	b.Size = UDim2.new(1, 0, 0, 30)
	barsText(b, T, 17)
	b.TextXAlignment = Enum.TextXAlignment.Center
	local rest = (kind == "danger") and T.danger or ((kind == "primary") and T.text or T.dim)
	b.TextColor3 = rest
	b.Parent = parent
	local select = hotWhile(b, function(on) b.TextColor3 = on and T.hot or rest end)
	b.SelectionGained:Connect(function() select(true) end)
	b.SelectionLost:Connect(function() select(false) end)
	if onClick then b.Activated:Connect(onClick) end
	return b
end

local function barsToggle(slot, initial, onChange, T)
	local state = initial and true or false
	local b = Instance.new("TextButton")
	b.AutoButtonColor = false
	b.BackgroundTransparency = 1
	b.AnchorPoint = Vector2.new(0, 0.5)
	b.Position = UDim2.new(0, 0, 0.5, 0)
	b.Size = UDim2.new(0, 120, 1, 0)
	barsText(b, T)
	b.Parent = slot
	local hot = false
	local function paint()
		b.Text = state and "ON" or "OFF"
		b.TextColor3 = hot and T.hot or T.text
	end
	local select = hotWhile(b, function(on) hot = on paint() end)
	b.Activated:Connect(function()
		state = not state
		paint()
		if onChange then onChange(state) end
	end)
	MenuKit.PadSteps(b, function(dir)
		local want = dir > 0
		if want == state then return end
		state = want
		paint()
		if onChange then onChange(state) end
	end, function() select(true) end, function() select(false) end)
	paint()
	return function(value)
		state = value and true or false
		paint()
	end
end

local BLOCKS = 20

local function barsSlider(slot, min, max, initial, step, format, onChange, parse, T)
	local UserInputService = game:GetService("UserInputService")
	local value = math.clamp(initial or min, min, max)
	format = format or function(v) return string.format("%.2f", v) end

	-- The blocks: clicked or dragged anywhere along them.
	local track = Instance.new("TextButton")
	track.AutoButtonColor = false
	track.Text = ""
	track.BackgroundTransparency = 1
	track.AnchorPoint = Vector2.new(0, 0.5)
	track.Position = UDim2.new(0, 0, 0.5, 0)
	track.Size = UDim2.new(0, BLOCKS * 8, 0, 16)
	track.Parent = slot
	local layout = MenuKit.List(track, 2, Enum.FillDirection.Horizontal)
	layout.VerticalAlignment = Enum.VerticalAlignment.Center
	local blocks = {}
	for i = 1, BLOCKS do
		local blk = Instance.new("Frame")
		blk.BorderSizePixel = 0
		blk.Size = UDim2.new(0, 6, 0, 13)
		blk.LayoutOrder = i
		blk.Parent = track
		blocks[i] = blk
	end

	-- The number: typed into, as the plain slider's is.
	local readout = Instance.new("TextBox")
	readout.BackgroundTransparency = 1
	readout.AnchorPoint = Vector2.new(0, 0.5)
	readout.Position = UDim2.new(0, BLOCKS * 8 + 12, 0.5, 0)
	readout.Size = UDim2.new(0, 72, 0, 24)
	barsText(readout, T, 17)
	readout.ClearTextOnFocus = true
	readout.Selectable = false
	readout.Parent = slot

	local hot, dragging = false, false
	local function paint()
		local alpha = (max > min) and (value - min) / (max - min) or 0
		local lit = math.floor(alpha * BLOCKS + 0.5)
		if alpha > 0 and lit == 0 then lit = 1 end
		for i, blk in ipairs(blocks) do
			local on = i <= lit
			blk.BackgroundColor3 = on and (hot and T.hot or T.fill) or T.empty
			blk.BackgroundTransparency = on and 0 or 0.25
		end
		readout.TextColor3 = hot and T.hot or T.text
	end

	local function apply(v, notify)
		if step and step > 0 then
			v = min + math.floor((v - min) / step + 0.5) * step
		end
		value = math.clamp(v, min, max)
		paint()
		readout.Text = format(value)
		if notify and onChange then onChange(value) end
	end

	readout.FocusLost:Connect(function()
		local typed
		if parse then typed = parse(readout.Text) else typed = tonumber((readout.Text:gsub("%s", ""))) end
		if typed then apply(typed, true) end
		readout.Text = format(value)
	end)

	local moveConn, endConn
	local function sample(x)
		local left = track.AbsolutePosition.X
		local width = math.max(track.AbsoluteSize.X, 1)
		apply(min + (max - min) * math.clamp((x - left) / width, 0, 1), true)
	end
	local function stopDrag()
		if not dragging then return end
		dragging = false
		if moveConn then moveConn:Disconnect() moveConn = nil end
		if endConn then endConn:Disconnect() endConn = nil end
	end
	track.MouseButton1Down:Connect(function(x)
		if dragging then return end
		dragging = true
		sample(x)
		moveConn = UserInputService.InputChanged:Connect(function(input)
			if input.UserInputType ~= Enum.UserInputType.MouseMovement
				and input.UserInputType ~= Enum.UserInputType.Touch then return end
			sample(input.Position.X)
		end)
		endConn = UserInputService.InputEnded:Connect(function(input)
			if input.UserInputType ~= Enum.UserInputType.MouseButton1
				and input.UserInputType ~= Enum.UserInputType.Touch then return end
			stopDrag()
		end)
	end)
	local select = hotWhile(track, function(on) hot = on paint() end)
	local notch = math.max(step or 0, (max - min) / BLOCKS)
	MenuKit.PadSteps(track, function(direction)
		apply(value + direction * notch, true)
	end, function() select(true) end, function() select(false) end)
	track.AncestryChanged:Connect(function()
		if not track:IsDescendantOf(game) then stopDrag() end
	end)
	slot:GetPropertyChangedSignal("Visible"):Connect(function()
		if not slot.Visible then stopDrag() end
	end)

	apply(value, false)
	return function(v) apply(v, false) end
end

-- One word for a choice, the way a shooter's menu has it: the option's name
-- (arrows either side while you are on it), click or right for the next,
-- right-click or left for the one before.
local function barsCycle(slot, options, initialIndex, onChange, T)
	local n = #options
	local index = math.clamp(initialIndex or 1, 1, n)
	local b = Instance.new("TextButton")
	b.AutoButtonColor = false
	b.BackgroundTransparency = 1
	b.AnchorPoint = Vector2.new(0, 0.5)
	b.Position = UDim2.new(0, 0, 0.5, 0)
	b.Size = UDim2.new(1, 0, 1, 0)
	b.TextTruncate = Enum.TextTruncate.AtEnd
	barsText(b, T)
	b.Parent = slot
	local hot = false
	local function paint()
		local label = string.upper(tostring(options[index].label))
		b.Text = (hot and n > 1) and ("<  " .. label .. "  >") or label
		b.TextColor3 = hot and T.hot or T.text
	end
	local function set(i, notify)
		index = ((i - 1) % n) + 1
		paint()
		if notify and onChange then onChange(options[index].value, index) end
	end
	local select = hotWhile(b, function(on) hot = on paint() end)
	b.Activated:Connect(function() set(index + 1, true) end)
	b.MouseButton2Click:Connect(function() set(index - 1, true) end)
	MenuKit.PadSteps(b, function(dir) set(index + dir, true) end,
		function() select(true) end, function() select(false) end)
	paint()
	return function(value)
		for i, opt in ipairs(options) do
			if opt.value == value then
				if i ~= index then index = i paint() end
				return
			end
		end
	end, b
end

function MenuKit.Toggle(slot, initial, onChange)
	local T = MenuKit.ThemeOf(slot)
	if T then return barsToggle(slot, initial, onChange, T) end
	local C = MenuKit.C
	local state = initial and true or false

	local track = Instance.new("TextButton")
	track.AutoButtonColor = false
	track.Text = ""
	track.AnchorPoint = Vector2.new(1, 0.5)
	track.Position = UDim2.new(1, 0, 0.5, 0)
	track.Size = UDim2.new(0, 46, 0, 24)
	track.BackgroundColor3 = state and C.accent or C.raised
	track.BorderSizePixel = 0
	track.Parent = slot
	MenuKit.Corner(track, 12)
	local stroke = MenuKit.Stroke(track, C.line, 1, 0.4)

	local knob = Instance.new("Frame")
	knob.AnchorPoint = Vector2.new(0, 0.5)
	knob.Size = UDim2.new(0, 18, 0, 18)
	knob.Position = UDim2.new(0, state and 25 or 3, 0.5, 0)
	knob.BackgroundColor3 = state and Color3.fromRGB(10, 14, 22) or C.dim
	knob.BorderSizePixel = 0
	knob.Parent = track
	MenuKit.Corner(knob, 9)

	local function paint(animated)
		local info = animated and MenuKit.HOVER or TweenInfo.new(0)
		MenuKit.Tween(track, info, { BackgroundColor3 = state and C.accent or C.raised })
		MenuKit.Tween(knob, info, {
			Position = UDim2.new(0, state and 25 or 3, 0.5, 0),
			BackgroundColor3 = state and Color3.fromRGB(10, 14, 22) or C.dim,
		})
	end

	track.Activated:Connect(function()
		state = not state
		paint(true)
		if onChange then onChange(state) end
	end)
	-- A controller: A flips it; right turns it on, left off.
	MenuKit.PadSteps(track, function(dir)
		local want = dir > 0
		if want == state then return end
		state = want
		paint(true)
		if onChange then onChange(state) end
	end, function() MenuKit.Tween(stroke, MenuKit.HOVER, { Transparency = 0 }) end,
		function() MenuKit.Tween(stroke, MenuKit.HOVER, { Transparency = 0.4 }) end)

	track.MouseEnter:Connect(function()
		MenuKit.Tween(stroke, MenuKit.HOVER, { Transparency = 0 })
	end)
	track.MouseLeave:Connect(function()
		MenuKit.Tween(stroke, MenuKit.HOVER, { Transparency = 0.4 })
	end)

	-- Returned so an external change (a console `sensitivity 0.3`) can put the
	-- widget back in step without rebuilding the panel.
	return function(value)
		state = value and true or false
		paint(true)
	end
end

--=====================================================================
-- SLIDER
--=====================================================================

-- Dragged on the whole track rather than on the knob: a 12-pixel knob is a
-- fiddly target, and every slider anyone actually likes lets you click the
-- bar. `format` turns the value into the number shown beside it.
-- `parse`, optional: turns what was typed into the box into a value, for a
-- readout that is not the raw number (a volume shown as "50%" is 0.5).
function MenuKit.Slider(slot, min, max, initial, step, format, onChange, parse)
	local T = MenuKit.ThemeOf(slot)
	if T then return barsSlider(slot, min, max, initial, step, format, onChange, parse, T) end
	local C = MenuKit.C
	local UserInputService = game:GetService("UserInputService")

	local value = math.clamp(initial or min, min, max)
	format = format or function(v) return string.format("%.2f", v) end

	-- The readout is a TEXTBOX, not a label.
	--
	-- A slider is the wrong instrument for a value you already know: dragging
	-- to exactly 0.31 on a bar a hundred pixels wide is a game of skill, and
	-- someone moving from another shooter has a sensitivity figure they want
	-- to type. The bar stays for exploring, the box for arriving.
	--
	-- ClearTextOnFocus so the whole thing is replaced rather than edited
	-- around: nobody wants to backspace through "0.20" to get to "0.35".
	local readout = Instance.new("TextBox")
	readout.BackgroundColor3 = C.raised
	readout.BackgroundTransparency = 1
	readout.BorderSizePixel = 0
	readout.AnchorPoint = Vector2.new(1, 0.5)
	readout.Position = UDim2.new(1, 0, 0.5, 0)
	readout.Size = UDim2.new(0, 54, 0, 22)
	readout.Font = Enum.Font.Code
	readout.TextSize = 13
	readout.TextColor3 = C.warn
	readout.TextXAlignment = Enum.TextXAlignment.Right
	readout.ClearTextOnFocus = true
	readout.Text = format(value)
	-- Skipped by a controller's navigation: A on a text box raises an
	-- on-screen keyboard, and the bar beside it already takes the d-pad.
	readout.Selectable = false
	readout.Parent = slot
	MenuKit.Corner(readout, 4)

	local readoutStroke = MenuKit.Stroke(readout, C.line, 1, 1)

	readout.MouseEnter:Connect(function()
		MenuKit.Tween(readout, MenuKit.HOVER,
			{ BackgroundTransparency = 0.4 })
		MenuKit.Tween(readoutStroke, MenuKit.HOVER, { Transparency = 0.4 })
	end)
	readout.MouseLeave:Connect(function()
		if readout:IsFocused() then return end
		MenuKit.Tween(readout, MenuKit.HOVER, { BackgroundTransparency = 1 })
		MenuKit.Tween(readoutStroke, MenuKit.HOVER, { Transparency = 1 })
	end)

	local track = Instance.new("TextButton")
	track.AutoButtonColor = false
	track.Text = ""
	track.AnchorPoint = Vector2.new(1, 0.5)
	track.Position = UDim2.new(1, -62, 0.5, 0)
	track.Size = UDim2.new(1, -62, 0, 6)
	track.BackgroundColor3 = C.raised
	track.BorderSizePixel = 0
	track.Parent = slot
	MenuKit.Corner(track, 3)

	local fill = Instance.new("Frame")
	fill.BackgroundColor3 = C.accent
	fill.BorderSizePixel = 0
	fill.Size = UDim2.new((value - min) / (max - min), 0, 1, 0)
	fill.Parent = track
	MenuKit.Corner(fill, 3)

	local knob = Instance.new("Frame")
	knob.AnchorPoint = Vector2.new(0.5, 0.5)
	knob.Position = UDim2.new((value - min) / (max - min), 0, 0.5, 0)
	knob.Size = UDim2.new(0, 14, 0, 14)
	knob.BackgroundColor3 = C.text
	knob.BorderSizePixel = 0
	knob.ZIndex = 2
	knob.Parent = track
	MenuKit.Corner(knob, 7)

	local function apply(v, animated, notify)
		if step and step > 0 then
			v = min + math.floor((v - min) / step + 0.5) * step
		end
		v = math.clamp(v, min, max)
		value = v

		local alpha = (max > min) and (v - min) / (max - min) or 0
		local info = animated and MenuKit.SNAP or TweenInfo.new(0)
		MenuKit.Tween(fill, info, { Size = UDim2.new(alpha, 0, 1, 0) })
		MenuKit.Tween(knob, info, { Position = UDim2.new(alpha, 0, 0.5, 0) })
		readout.Text = format(v)

		if notify and onChange then onChange(v) end
	end

	-- Typing commits on Enter or on clicking away, both of which arrive as
	-- FocusLost. Anything that is not a number puts the old value back rather
	-- than leaving the box holding text the cvar never received -- a readout
	-- showing something the game is not doing is worse than a rejected edit.
	--
	-- The typed number goes through exactly the same clamp and snap as a
	-- drag: `sensitivity 40` typed into the box has to land on the scale, or
	-- the knob leaves the bar and the two halves of the control disagree.
	readout.FocusLost:Connect(function()
		local typed
		if parse then
			typed = parse(readout.Text)
		else
			typed = tonumber((readout.Text:gsub("%s", "")))
		end
		if typed then
			apply(typed, true, true)
		end
		-- Rewritten from `value` either way: on a good edit this reformats
		-- 0.3 as "0.30", and on a bad one it restores what was there.
		readout.Text = format(value)

		MenuKit.Tween(readout, MenuKit.HOVER, { BackgroundTransparency = 1 })
		MenuKit.Tween(readoutStroke, MenuKit.HOVER, { Transparency = 1 })
	end)

	readout.Focused:Connect(function()
		MenuKit.Tween(readout, MenuKit.SNAP, { BackgroundTransparency = 0.2 })
		MenuKit.Tween(readoutStroke, MenuKit.SNAP,
			{ Transparency = 0, Color = C.accent })
	end)

	local dragging = false
	local moveConn, endConn

	local function sample(x)
		local left = track.AbsolutePosition.X
		local width = math.max(track.AbsoluteSize.X, 1)
		apply(min + (max - min) * math.clamp((x - left) / width, 0, 1), true, true)
	end

	local function stopDrag()
		if not dragging then return end
		dragging = false
		if moveConn then moveConn:Disconnect() moveConn = nil end
		if endConn then endConn:Disconnect() endConn = nil end
		MenuKit.Tween(knob, MenuKit.HOVER, { Size = UDim2.new(0, 14, 0, 14) })
	end

	-- The drag is tracked on UserInputService rather than on the track's own
	-- Move events, because a drag that leaves a 6-pixel-tall bar has to keep
	-- working and it always does leave it.
	--
	-- Connected on press and dropped on release, not held for the life of the
	-- slider: a settings page has twenty of these, and forty permanent
	-- listeners waking on every mouse move to immediately return is a cost
	-- paid whenever the game is running, menu open or not.
	track.MouseButton1Down:Connect(function(x)
		if dragging then return end
		dragging = true
		MenuKit.Tween(knob, MenuKit.HOVER, { Size = UDim2.new(0, 18, 0, 18) })
		sample(x)

		moveConn = UserInputService.InputChanged:Connect(function(input)
			if input.UserInputType ~= Enum.UserInputType.MouseMovement
				and input.UserInputType ~= Enum.UserInputType.Touch then return end
			sample(input.Position.X)
		end)

		endConn = UserInputService.InputEnded:Connect(function(input)
			if input.UserInputType ~= Enum.UserInputType.MouseButton1
				and input.UserInputType ~= Enum.UserInputType.Touch then return end
			stopDrag()
		end)
	end)

	track.MouseEnter:Connect(function()
		MenuKit.Tween(knob, MenuKit.HOVER, { BackgroundColor3 = C.accent })
	end)
	track.MouseLeave:Connect(function()
		if not dragging then
			MenuKit.Tween(knob, MenuKit.HOVER, { BackgroundColor3 = C.text })
		end
	end)

	-- A CONTROLLER: with the bar selected, left and right on the d-pad or
	-- the stick move it a notch, and keep moving it while held. Left and
	-- right are kept on the bar rather than hopping to the next control;
	-- up and down still move between rows.
	local notch = math.max(step or 0, (max - min) / 40)
	MenuKit.PadSteps(track, function(direction)
		apply(value + direction * notch, true, true)
	end, function()
		MenuKit.Tween(knob, MenuKit.HOVER, { BackgroundColor3 = C.accent })
	end, function()
		if not dragging then
			MenuKit.Tween(knob, MenuKit.HOVER, { BackgroundColor3 = C.text })
		end
	end)

	-- A slider whose panel is hidden mid-drag never sees the button come back
	-- up, so it would stay latched and jump the next time the mouse moved
	-- anywhere near it.
	track.AncestryChanged:Connect(function()
		if not track:IsDescendantOf(game) then stopDrag() end
	end)
	slot:GetPropertyChangedSignal("Visible"):Connect(function()
		if not slot.Visible then stopDrag() end
	end)

	return function(v) apply(v, true, false) end
end

--=====================================================================
-- COLOUR CHANNELS
--=====================================================================
-- A Color3 stores 0..1; everyone who has ever picked a colour thinks in
-- 0..255. The conversion has to happen on the way in and on the way out of
-- every channel edit, and getting it wrong by a rounding step is the kind of
-- bug where dragging Red to 255 and back lands you on 254.
--
-- Here rather than in the settings script because it is arithmetic, and
-- arithmetic in a GUI script is arithmetic nothing tests.

function MenuKit.ColourBytes(colour)
	return {
		math.floor(colour.R * 255 + 0.5),
		math.floor(colour.G * 255 + 0.5),
		math.floor(colour.B * 255 + 0.5),
	}
end

-- The same colour with ONE channel replaced. index is 1, 2 or 3.
--
-- Rebuilt from the colour handed in rather than from a remembered copy, so a
-- change that arrived from somewhere else -- the console, the server --
-- between two slider drags is not silently reverted by the next one.
function MenuKit.WithChannel(colour, index, byte)
	local rgb = MenuKit.ColourBytes(colour)
	rgb[index] = math.clamp(math.floor(byte + 0.5), 0, 255)
	return Color3.fromRGB(rgb[1], rgb[2], rgb[3])
end

--=====================================================================
-- CHOICE
--=====================================================================
-- A cycling button rather than a dropdown. Dropdowns need a layer above
-- everything, click-outside handling and scroll clipping; a settings menu
-- with three-option lists does not earn any of that.
function MenuKit.Choice(slot, options, initialIndex, onChange)
	local C = MenuKit.C
	local index = math.clamp(initialIndex or 1, 1, #options)

	local b = MenuKit.Button(slot, options[index].label, "normal", nil)
	b.AnchorPoint = Vector2.new(1, 0.5)
	b.Position = UDim2.new(1, 0, 0.5, 0)
	b.Size = UDim2.new(0, 150, 0, 28)

	local function set(i, notify)
		index = ((i - 1) % #options) + 1
		b.Text = options[index].label
		if notify and onChange then onChange(options[index].value, index) end
	end

	b.Activated:Connect(function() set(index + 1, true) end)
	b.MouseButton2Click:Connect(function() set(index - 1, true) end)

	return function(value)
		for i, opt in ipairs(options) do
			if opt.value == value then set(i, false) return end
		end
	end
end

--=====================================================================
-- SEGMENTED
--=====================================================================
-- Every option on show at once, the chosen one lit. For two or three short
-- options this beats a cycling button outright: you can see what the other
-- choices ARE without pressing through them. The caller decides when the
-- labels are too long to fit and falls back to Cycle.
function MenuKit.Segmented(slot, options, initialIndex, onChange)
	local T = MenuKit.ThemeOf(slot)
	if T then return barsCycle(slot, options, initialIndex, onChange, T) end
	local C = MenuKit.C
	local index = math.clamp(initialIndex or 1, 1, #options)

	local holder = Instance.new("Frame")
	holder.AnchorPoint = Vector2.new(1, 0.5)
	holder.Position = UDim2.new(1, 0, 0.5, 0)
	holder.Size = UDim2.new(1, 0, 0, 28)
	holder.BackgroundColor3 = C.raised
	holder.BackgroundTransparency = 0.35
	holder.BorderSizePixel = 0
	holder.Parent = slot
	MenuKit.Corner(holder, 6)
	MenuKit.Stroke(holder, C.line, 1, 0.4)
	MenuKit.Pad(holder, 2, 2, 2, 2)
	MenuKit.List(holder, 2, Enum.FillDirection.Horizontal)

	local n = #options
	local buttons = {}

	local function paint(animated)
		local info = animated and MenuKit.HOVER or TweenInfo.new(0)
		for i, b in ipairs(buttons) do
			local on = i == index
			MenuKit.Tween(b, info, {
				BackgroundTransparency = on and 0.1 or 1,
				TextColor3 = on and Color3.fromRGB(8, 12, 20) or C.dim,
			})
		end
	end

	local function set(i, notify)
		index = math.clamp(i, 1, n)
		paint(true)
		if notify and onChange then onChange(options[index].value, index) end
	end

	for i, opt in ipairs(options) do
		local b = Instance.new("TextButton")
		b.AutoButtonColor = false
		b.BorderSizePixel = 0
		b.BackgroundColor3 = C.accent
		b.BackgroundTransparency = 1
		b.Font = Enum.Font.GothamMedium
		b.TextSize = 12
		b.TextColor3 = C.dim
		b.Text = opt.label
		b.TextTruncate = Enum.TextTruncate.AtEnd
		b.Size = UDim2.new(1 / n, -2 * (n - 1) / n, 1, 0)
		b.LayoutOrder = i
		b.Parent = holder
		MenuKit.Corner(b, 4)
		buttons[i] = b

		b.MouseEnter:Connect(function()
			if i ~= index then MenuKit.Tween(b, MenuKit.HOVER, { TextColor3 = C.text }) end
		end)
		b.MouseLeave:Connect(function()
			if i ~= index then MenuKit.Tween(b, MenuKit.HOVER, { TextColor3 = C.dim }) end
		end)
		b.Activated:Connect(function() set(i, true) end)
	end
	paint(false)
	-- A controller: left and right pick the one beside it, and the
	-- selection goes with it.
	local GuiService = game:GetService("GuiService")
	for _, b in ipairs(buttons) do
		MenuKit.PadSteps(b, function(dir)
			local was = index
			set(index + dir, true)
			if index ~= was and buttons[index] then GuiService.SelectedObject = buttons[index] end
		end)
	end

	return function(value)
		for i, opt in ipairs(options) do
			if opt.value == value then
				if i ~= index then index = i paint(true) end
				return
			end
		end
	end, holder
end

--=====================================================================
-- CYCLE
--=====================================================================
-- The replacement for Choice where the options are too many or too long to
-- show side by side: the current one in the middle, arrows either side, and a
-- dot per option underneath so you can see how many there are and where you
-- are among them -- the thing a bare cycling button never told you.
--
-- Click the name for the next one, right-click it for the previous; the
-- arrows do the same. On a controller, left and right on the d-pad step it
-- while it is selected, as they nudge a slider.
function MenuKit.Cycle(slot, options, initialIndex, onChange)
	local T = MenuKit.ThemeOf(slot)
	if T then return barsCycle(slot, options, initialIndex, onChange, T) end
	local C = MenuKit.C
	local UserInputService = game:GetService("UserInputService")
	local n = #options
	local index = math.clamp(initialIndex or 1, 1, n)

	local holder = Instance.new("Frame")
	holder.AnchorPoint = Vector2.new(1, 0.5)
	holder.Position = UDim2.new(1, 0, 0.5, 0)
	holder.Size = UDim2.new(1, 0, 0, 28)
	holder.BackgroundColor3 = C.raised
	holder.BackgroundTransparency = 0.35
	holder.BorderSizePixel = 0
	holder.Parent = slot
	MenuKit.Corner(holder, 6)
	local stroke = MenuKit.Stroke(holder, C.line, 1, 0.4)

	local function arrow(text, x, anchor)
		local a = Instance.new("TextButton")
		a.AutoButtonColor = false
		a.BackgroundTransparency = 1
		a.Selectable = false
		a.AnchorPoint = Vector2.new(anchor, 0)
		a.Position = UDim2.new(x, 0, 0, 0)
		a.Size = UDim2.new(0, 26, 1, 0)
		a.Font = Enum.Font.GothamBold
		a.TextSize = 14
		a.TextColor3 = C.dim
		a.Text = text
		a.ZIndex = 2
		a.Parent = holder
		a.MouseEnter:Connect(function() MenuKit.Tween(a, MenuKit.HOVER, { TextColor3 = C.accent }) end)
		a.MouseLeave:Connect(function() MenuKit.Tween(a, MenuKit.HOVER, { TextColor3 = C.dim }) end)
		return a
	end
	local left = arrow("<", 0, 0)
	local right = arrow(">", 1, 1)

	local name = Instance.new("TextButton")
	name.AutoButtonColor = false
	name.BackgroundTransparency = 1
	name.Position = UDim2.new(0, 26, 0, 0)
	name.Size = UDim2.new(1, -52, 1, -4)
	name.Font = Enum.Font.GothamMedium
	name.TextSize = 13
	name.TextColor3 = C.text
	name.TextTruncate = Enum.TextTruncate.AtEnd
	name.Parent = holder

	local dots = Instance.new("Frame")
	dots.BackgroundTransparency = 1
	dots.AnchorPoint = Vector2.new(0.5, 1)
	dots.Position = UDim2.new(0.5, 0, 1, -3)
	dots.Size = UDim2.new(0, n * 7, 0, 3)
	dots.Parent = holder
	local dotLayout = MenuKit.List(dots, 3, Enum.FillDirection.Horizontal)
	dotLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	local pips = {}
	for i = 1, n do
		local d = Instance.new("Frame")
		d.BorderSizePixel = 0
		d.Size = UDim2.fromOffset(4, 3)
		d.LayoutOrder = i
		d.Parent = dots
		MenuKit.Corner(d, 1)
		pips[i] = d
	end

	local function paint()
		name.Text = options[index].label
		for i, d in ipairs(pips) do
			d.BackgroundColor3 = (i == index) and C.accent or C.line
		end
	end

	local function set(i, notify)
		index = ((i - 1) % n) + 1
		paint()
		if notify and onChange then onChange(options[index].value, index) end
	end

	name.Activated:Connect(function() set(index + 1, true) end)
	name.MouseButton2Click:Connect(function() set(index - 1, true) end)
	left.Activated:Connect(function() set(index - 1, true) end)
	right.Activated:Connect(function() set(index + 1, true) end)

	holder.MouseEnter:Connect(function() MenuKit.Tween(stroke, MenuKit.HOVER, { Transparency = 0 }) end)
	holder.MouseLeave:Connect(function() MenuKit.Tween(stroke, MenuKit.HOVER, { Transparency = 0.4 }) end)

	-- A controller: the d-pad or the stick steps it while it is selected.
	MenuKit.PadSteps(name, function(dir) set(index + dir, true) end, function()
		MenuKit.Tween(stroke, MenuKit.HOVER, { Transparency = 0, Color = C.accent })
	end, function()
		MenuKit.Tween(stroke, MenuKit.HOVER, { Transparency = 0.4, Color = C.line })
	end)

	paint()

	return function(value)
		for i, opt in ipairs(options) do
			if opt.value == value then set(i, false) return end
		end
	end, holder
end

--=====================================================================
-- FIELD
--=====================================================================
-- A one-line text box for a value that is typed, not dragged: a number with
-- no sensible range, a name, a pasted code. Commits on Enter or on clicking
-- away, like the slider's readout. `onCommit(text)` may return the text to
-- show afterwards; otherwise the box keeps what was typed.
function MenuKit.Field(slot, initial, onCommit, opts)
	local C = MenuKit.C
	opts = opts or {}

	local box = Instance.new("TextBox")
	box.BackgroundColor3 = C.raised
	box.BackgroundTransparency = 0.35
	box.BorderSizePixel = 0
	box.AnchorPoint = Vector2.new(1, 0.5)
	box.Position = UDim2.new(1, 0, 0.5, 0)
	box.Size = UDim2.new(0, opts.width or 120, 0, 26)
	box.Font = opts.mono == false and Enum.Font.Gotham or Enum.Font.Code
	box.TextSize = 13
	box.TextColor3 = C.text
	box.PlaceholderText = opts.placeholder or ""
	box.PlaceholderColor3 = C.faint
	box.TextXAlignment = opts.align or Enum.TextXAlignment.Right
	box.ClearTextOnFocus = opts.clear == true
	box.ClipsDescendants = true
	box.Text = initial or ""
	-- Off a controller's path by default: A on a text box raises the
	-- on-screen keyboard, which is rarely what a pad user meant.
	box.Selectable = opts.selectable == true
	box.Parent = slot
	-- A themed panel's: square, dark, from the left like its other values.
	local T = MenuKit.ThemeOf(slot)
	if T then
		box.AnchorPoint = Vector2.new(0, 0.5)
		box.Position = UDim2.new(0, 0, 0.5, 0)
		box.BackgroundColor3 = Color3.new(0, 0, 0)
		box.BackgroundTransparency = 0.5
		box.TextColor3 = T.text
	else
		MenuKit.Corner(box, 5)
	end
	MenuKit.Pad(box, 0, 8, 8, 0)
	local stroke = MenuKit.Stroke(box, T and T.faint or C.line, 1, 0.4)

	box.Focused:Connect(function()
		MenuKit.Tween(stroke, MenuKit.SNAP, { Transparency = 0, Color = C.accent })
	end)
	box.FocusLost:Connect(function(enter)
		MenuKit.Tween(stroke, MenuKit.HOVER, { Transparency = 0.4, Color = C.line })
		if onCommit then
			local shown = onCommit(box.Text, enter)
			if shown ~= nil then box.Text = shown end
		end
	end)

	return box, function(text)
		if not box:IsFocused() then box.Text = text end
	end
end

--=====================================================================
-- SWATCHES
--=====================================================================
-- A row of colours to click. Returns the holder and a function that marks
-- whichever swatch matches a colour (or none).
function MenuKit.Swatches(slot, colours, onPick, size)
	local C = MenuKit.C
	size = size or 20

	local holder = Instance.new("Frame")
	holder.BackgroundTransparency = 1
	holder.AnchorPoint = Vector2.new(1, 0.5)
	holder.Position = UDim2.new(1, 0, 0.5, 0)
	holder.Size = UDim2.new(1, 0, 0, size + 4)
	holder.Parent = slot
	local layout = MenuKit.List(holder, 6, Enum.FillDirection.Horizontal)
	-- A themed panel's values start from the left.
	layout.HorizontalAlignment = MenuKit.ThemeOf(slot) and Enum.HorizontalAlignment.Left
		or Enum.HorizontalAlignment.Right
	layout.VerticalAlignment = Enum.VerticalAlignment.Center

	local strokes = {}
	for i, entry in ipairs(colours) do
		local b = Instance.new("TextButton")
		b.AutoButtonColor = false
		b.Text = ""
		b.BackgroundColor3 = entry.colour
		b.BorderSizePixel = 0
		b.Size = UDim2.fromOffset(size, size)
		b.LayoutOrder = i
		b.Parent = holder
		MenuKit.Corner(b, 5)
		local stroke = MenuKit.Stroke(b, C.text, 1, 0.75)
		strokes[i] = stroke
		b.MouseEnter:Connect(function() MenuKit.Tween(stroke, MenuKit.HOVER, { Transparency = 0.2 }) end)
		b.MouseLeave:Connect(function()
			MenuKit.Tween(stroke, MenuKit.HOVER, { Transparency = stroke.Thickness > 1 and 0 or 0.75 })
		end)
		b.Activated:Connect(function() if onPick then onPick(entry.colour, entry) end end)
	end

	local function near(a, b)
		return math.abs(a.R - b.R) < 0.01 and math.abs(a.G - b.G) < 0.01 and math.abs(a.B - b.B) < 0.01
	end

	return holder, function(current)
		for i, entry in ipairs(colours) do
			local on = typeof(current) == "Color3" and near(current, entry.colour)
			strokes[i].Thickness = on and 2 or 1
			strokes[i].Color = on and C.accent or C.text
			strokes[i].Transparency = on and 0 or 0.75
		end
	end
end

--=====================================================================
-- SECTION
--=====================================================================

function MenuKit.Section(parent, title)
	local C = MenuKit.C

	local holder = Instance.new("Frame")
	holder.BackgroundTransparency = 1
	holder.Size = UDim2.new(1, 0, 0, 26)
	MenuKit.Order(parent, holder)
	holder.Parent = parent

	local l = MenuKit.Label(holder, string.upper(title), C.faint, 11, true)
	l.Size = UDim2.new(1, 0, 1, 0)
	l.Position = UDim2.new(0, 0, 0, 6)

	local rule = Instance.new("Frame")
	rule.BackgroundColor3 = C.lineSoft
	rule.BorderSizePixel = 0
	rule.AnchorPoint = Vector2.new(0, 1)
	rule.Position = UDim2.new(0, 0, 1, 0)
	rule.Size = UDim2.new(1, 0, 0, 1)
	rule.Parent = holder

	return holder
end

--=====================================================================
-- OVERLAY
--=====================================================================

-- A dimmed sheet with a panel on it, opening from slightly below and slightly
-- small. Returns the panel plus Open/Close, which are what the callers want.
--
-- The scrim is a real button so a click anywhere outside the panel is caught
-- rather than falling through to whatever is behind the menu.
-- opts.fit: shrink the panel (never grow it) to fit the screen with a margin,
-- and keep fitting it while it is open and the window changes size. A panel
-- built for a monitor is otherwise cut off on a laptop and unusable on a phone.
-- opts.full: the panel IS the screen, edge to edge. Laid out for a screen of
-- width x height, and scaled to the real one (bigger on a big screen,
-- smaller on a small one, never past half or one and a half): its size is
-- set to the screen over that scale, so once scaled it covers it exactly.
function MenuKit.Overlay(parent, width, height, opts)
	local C = MenuKit.C
	opts = opts or {}

	-- The scrim is a button so that a click outside the panel is CAUGHT
	-- rather than falling through to the game behind the menu. Whether it
	-- also closes the dialog is the caller's decision, not this one's: a
	-- small confirmation should cancel on an outside click, and a settings
	-- panel full of sliders should not -- the pointer leaves the panel
	-- constantly while dragging, and losing the page to a stray click is
	-- the most annoying thing a settings menu can do.
	local scrim = Instance.new("TextButton")
	scrim.Text = ""
	scrim.AutoButtonColor = false
	scrim.BackgroundColor3 = Color3.new(0, 0, 0)
	scrim.BackgroundTransparency = 1
	scrim.BorderSizePixel = 0
	scrim.Size = UDim2.fromScale(1, 1)
	scrim.Visible = false
	scrim.ZIndex = 10
	scrim.Parent = parent

	local panel = Instance.new("Frame")
	-- ACTIVE, or a click on the panel's own background falls through to the
	-- scrim and closes the dialog you were reaching into. A Frame does not
	-- consume input by default; this is the property that makes it.
	panel.Active = true
	panel.AnchorPoint = Vector2.new(0.5, 0.5)
	panel.Position = UDim2.fromScale(0.5, 0.5)
	panel.Size = UDim2.fromOffset(width, height)
	panel.BackgroundColor3 = C.panel
	panel.BorderSizePixel = 0
	panel.ZIndex = 11
	panel.Parent = scrim
	MenuKit.Corner(panel, 10)
	MenuKit.Stroke(panel, C.line, 1, 0.25)

	local closing = false

	-- A PHONE: the layout scaled to fit would be too small to read or tap,
	-- so it is drawn a third bigger and laid out across fewer pixels (it is
	-- placed from the edges, and its lists scroll).
	local function phone()
		local uis = game:GetService("UserInputService")
		return uis.TouchEnabled and not uis.KeyboardEnabled and not uis.MouseEnabled
	end

	local function baseScale()
		if opts.full then
			local size = parent.AbsoluteSize
			if size.X <= 0 or size.Y <= 0 then return 1 end
			local fit = math.min(size.X / width, size.Y / height)
			if phone() and fit < 1 then fit = math.min(fit * 1.35, 1, size.X / (width * 0.6)) end
			return math.clamp(fit, 0.5, 1.5)
		end
		if not opts.fit then return 1 end
		local size = parent.AbsoluteSize
		if size.X <= 0 or size.Y <= 0 then return 1 end
		local margin = opts.margin or 24
		return math.clamp(math.min((size.X - margin) / width, (size.Y - margin) / height), 0.3, 1)
	end

	local function scaleOf()
		local group = panel:FindFirstChildOfClass("UIScale")
		if not group then
			group = Instance.new("UIScale")
			group.Parent = panel
		end
		return group
	end

	-- The panel's own size: the screen over the scale, when it is the screen.
	local function sizeFor(base)
		if opts.full then return UDim2.fromScale(1 / base, 1 / base) end
		return UDim2.fromOffset(width, height)
	end

	if opts.fit or opts.full then
		parent:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
			if scrim.Visible and not closing then
				local base = baseScale()
				scaleOf().Scale = base
				panel.Size = sizeFor(base)
			end
		end)
	end

	local function Open()
		closing = false
		scrim.Visible = true
		scrim.BackgroundTransparency = 1
		panel.Size = sizeFor(baseScale())
		panel.Position = UDim2.new(0.5, 0, 0.5, 18)

		-- Scale rather than transparency, and only a little of it. Fading a
		-- Frame does not fade its children, so a transparency open leaves the
		-- text at full opacity over a ghost panel; scaling moves everything
		-- together for free. 0.96 because the point is to suggest the panel
		-- arriving, not to zoom it in from the middle distance.
		local base = baseScale()
		local group = scaleOf()
		group.Scale = base * 0.96

		MenuKit.Tween(scrim, MenuKit.OPEN, { BackgroundTransparency = 0.45 })
		MenuKit.Tween(panel, MenuKit.OPEN, { Position = UDim2.fromScale(0.5, 0.5) })
		MenuKit.Tween(group, MenuKit.OPEN, { Scale = base })
	end

	local function Close(onDone)
		if closing then return end
		closing = true

		local group = panel:FindFirstChildOfClass("UIScale")
		MenuKit.Tween(scrim, MenuKit.CLOSE, { BackgroundTransparency = 1 })
		MenuKit.Tween(panel, MenuKit.CLOSE, { Position = UDim2.new(0.5, 0, 0.5, 12) })
		if group then MenuKit.Tween(group, MenuKit.CLOSE, { Scale = baseScale() * 0.97 }) end

		task.delay(MenuKit.CLOSE.Time, function()
			-- Guarded: Open may have run again inside the close, and hiding it
			-- then would leave a panel that is open according to every caller
			-- and invisible according to the screen.
			if closing then scrim.Visible = false end
			if onDone then onDone() end
		end)
	end

	return panel, Open, Close, scrim
end

return MenuKit
