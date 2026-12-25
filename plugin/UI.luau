-- ModuleScript: UI
--
-- Just enough widget kit for the panel, coloured from the Studio theme so it
-- matches light and dark mode. Every constructor appends to `parent` in call
-- order; sections are rebuilt wholesale rather than patched.

local UI = {}

local FONT = Enum.Font.SourceSans
local BOLD = Enum.Font.SourceSansBold
local ROW = 24

-- Call order, per parent, so a UIListLayout lays things out as written.
local orders = setmetatable({}, { __mode = "k" })
local function nextOrder(parent)
	local n = (orders[parent] or 0) + 1
	orders[parent] = n
	return n
end

function UI.Color(name, modifier)
	local ok, color = pcall(function()
		return settings().Studio.Theme:GetColor(
			Enum.StudioStyleGuideColor[name],
			Enum.StudioStyleGuideModifier[modifier or "Default"])
	end)
	return ok and color or Color3.fromRGB(128, 128, 128)
end

function UI.List(parent, padding, horizontal)
	local layout = Instance.new("UIListLayout")
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Padding = UDim.new(0, padding or 4)
	if horizontal then
		layout.FillDirection = Enum.FillDirection.Horizontal
		layout.VerticalAlignment = Enum.VerticalAlignment.Center
	end
	layout.Parent = parent
	return layout
end

-- Empties a body for a rebuild, keeping nothing but a fresh layout.
function UI.Clear(body)
	for _, child in ipairs(body:GetChildren()) do child:Destroy() end
	orders[body] = 0
	UI.List(body, 4)
end

local function vertical(parent)
	local frame = Instance.new("Frame")
	frame.BackgroundTransparency = 1
	frame.Size = UDim2.new(1, 0, 0, 0)
	frame.AutomaticSize = Enum.AutomaticSize.Y
	frame.LayoutOrder = nextOrder(parent)
	frame.Parent = parent
	return frame
end

-- A titled block that folds: click its bar. Sections START FOLDED -- a tab
-- shows its headings, and you open what you are working on -- unless
-- `startFolded` is false (the tab's main list or picker). Remembered by
-- title across rebuilds, so one you opened stays open. `forceOpen` shows it
-- open this time whatever was remembered (a search that matched in it).
-- `onToggle(open)`: called when it is opened or folded by hand. Returns the
-- body to fill. UI.IsOpen(title): whether it stands open.
--
-- EACH SECTION HAS ITS OWN COLOUR, always the same for the same title (from
-- its name): its bar, the stripe down its contents and its sub-headings
-- (a bold label in capitals) -- so a section is known at a glance, by
-- colour and place, as well as by its name.
local folded = {}

local PALETTE = {
	Color3.fromRGB(66, 133, 244),   -- blue
	Color3.fromRGB(52, 168, 83),    -- green
	Color3.fromRGB(232, 145, 45),   -- orange
	Color3.fromRGB(156, 98, 230),   -- purple
	Color3.fromRGB(0, 166, 166),    -- teal
	Color3.fromRGB(222, 72, 96),    -- rose
	Color3.fromRGB(205, 172, 32),   -- gold
	Color3.fromRGB(96, 125, 160),   -- slate
}

function UI.SectionColor(title)
	local h = 0
	title = tostring(title or "")
	for i = 1, #title do h = (h * 31 + string.byte(title, i)) % 1000003 end
	return PALETTE[h % #PALETTE + 1]
end

function UI.IsOpen(title)
	return folded[title] == false
end

function UI.Section(parent, title, startFolded, forceOpen, onToggle)
	if folded[title] == nil then folded[title] = startFolded ~= false end
	local colour = UI.SectionColor(title)
	local frame = vertical(parent)
	UI.List(frame, 4)

	local header = Instance.new("TextButton")
	header.AutoButtonColor = true
	header.BackgroundColor3 = colour
	header.BackgroundTransparency = 0.72
	header.BorderSizePixel = 0
	header.Font = BOLD
	header.TextSize = 17
	header.TextColor3 = UI.Color("BrightText")
	header.TextXAlignment = Enum.TextXAlignment.Left
	header.TextTruncate = Enum.TextTruncate.AtEnd
	header.ClipsDescendants = true
	header.Size = UDim2.new(1, 0, 0, 30)
	header.LayoutOrder = nextOrder(frame)
	local hpad = Instance.new("UIPadding")
	hpad.PaddingLeft = UDim.new(0, 12)
	hpad.PaddingRight = UDim.new(0, 6)
	hpad.Parent = header
	local accent = Instance.new("Frame")
	accent.Name = "Accent"
	accent.BackgroundColor3 = colour
	accent.BorderSizePixel = 0
	accent.Position = UDim2.fromOffset(-12, 0)
	accent.Size = UDim2.new(0, 5, 1, 0)
	accent.Parent = header
	header.Parent = frame

	-- The contents, with the section's stripe down their left.
	local holder = vertical(frame)
	holder:SetAttribute("GlacierSectionColor", colour)
	local stripe = Instance.new("Frame")
	stripe.Name = "Stripe"
	stripe.BackgroundColor3 = colour
	stripe.BackgroundTransparency = 0.45
	stripe.BorderSizePixel = 0
	stripe.Size = UDim2.new(0, 3, 1, 0)
	stripe.Parent = holder
	local body = Instance.new("Frame")
	body.Name = "Body"
	body.BackgroundTransparency = 1
	body.Position = UDim2.fromOffset(10, 0)
	body.Size = UDim2.new(1, -10, 0, 0)
	body.AutomaticSize = Enum.AutomaticSize.Y
	body.Parent = holder
	UI.List(body, 4)
	local bpad = Instance.new("UIPadding")
	bpad.PaddingTop = UDim.new(0, 2)
	bpad.PaddingBottom = UDim.new(0, 8)
	bpad.Parent = body

	local override = forceOpen == true
	local function paint()
		local shut = folded[title] and not override
		header.Text = (shut and "+   " or "-   ") .. title
		holder.Visible = not shut
	end
	header.Activated:Connect(function()
		local shut = folded[title] and not override
		override = false
		folded[title] = not shut
		paint()
		if onToggle then onToggle(not folded[title]) end
	end)
	paint()
	return body
end

-- The colour of the section `inst` is in, or nil.
local function sectionColourOf(inst)
	local node = inst
	while node do
		local c = node:GetAttribute("GlacierSectionColor")
		if typeof(c) == "Color3" then return c end
		node = node.Parent
	end
	return nil
end

-- A wrapping grid of equal cells, for many small buttons.
function UI.Grid(parent, cellWidth, cellHeight)
	local frame = vertical(parent)
	local layout = Instance.new("UIGridLayout")
	layout.CellSize = UDim2.new(0, cellWidth, 0, cellHeight)
	layout.CellPadding = UDim2.new(0, 4, 0, 4)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = frame
	return frame
end

-- A colour chip. A selected one gets a thick border in the theme's text colour.
function UI.Swatch(parent, color, onClick, selected)
	local chip = Instance.new("TextButton")
	chip.Text = ""
	chip.AutoButtonColor = true
	chip.BackgroundColor3 = color
	chip.BorderColor3 = selected and UI.Color("BrightText") or UI.Color("Border")
	chip.BorderSizePixel = selected and 3 or 1
	chip.Size = UDim2.new(0, 22, 0, 22)
	chip.LayoutOrder = nextOrder(parent)
	chip.Parent = parent
	chip.Activated:Connect(onClick)
	return chip
end

-- A horizontal strip. Children given a `width` share it.
function UI.Row(parent, height)
	local frame = Instance.new("Frame")
	frame.BackgroundTransparency = 1
	frame.Size = UDim2.new(1, 0, 0, height or ROW)
	frame.LayoutOrder = nextOrder(parent)
	frame.Parent = parent
	UI.List(frame, 6, true)
	return frame
end

-- opts: width (UDim -- in a row), bold, dim, color, small
function UI.Label(parent, text, opts)
	opts = opts or {}
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Font = opts.bold and BOLD or FONT
	label.TextSize = opts.small and 13 or 15
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.TextColor3 = UI.Color(opts.color or (opts.dim and "DimmedText" or "MainText"))
	label.Text = text or ""
	label.LayoutOrder = nextOrder(parent)
	-- A SUB-HEADING (bold, in capitals: "BULLET", "SHELLS"): bigger, in the
	-- colour of its section, with room above it.
	local str = tostring(text or "")
	if opts.bold and not opts.width and #str >= 3 and not string.find(str, "%l") then
		label.TextSize = 15
		label.TextColor3 = sectionColourOf(parent) or UI.Color("BrightText")
		local pad = Instance.new("UIPadding")
		pad.PaddingTop = UDim.new(0, 8)
		pad.Parent = label
	end
	if opts.width then
		label.Size = UDim2.new(opts.width.Scale, opts.width.Offset, 1, 0)
		label.TextTruncate = Enum.TextTruncate.AtEnd
		label.ClipsDescendants = true
	else
		label.Size = UDim2.new(1, 0, 0, 0)
		label.AutomaticSize = Enum.AutomaticSize.Y
		label.TextWrapped = true
	end
	label.Parent = parent
	return label
end

-- opts: width (number of pixels -- in a row), active, left
-- WHAT A BUTTON DOES, by its colour: red ends or takes away (close,
-- cancel, remove, delete, clear, stop...), green makes or keeps (save, add,
-- create, use, apply, yes...). opts.kind -- "danger", "go" or "plain" --
-- says it outright; otherwise its first word does. Neither: blue when
-- opts.active (picked, or the main thing to press), else plain.
local DANGER_WORDS = { close = true, cancel = true, remove = true, delete = true, clear = true, stop = true,
	discard = true, revert = true, unload = true, uninstall = true, forget = true, reset = true, no = true, x = true }
local GO_WORDS = { save = true, add = true, create = true, make = true, apply = true, yes = true, ok = true,
	confirm = true, install = true, load = true, insert = true, build = true, publish = true, export = true,
	write = true, use = true, lock = true, keep = true, new = true }
local KIND_COLORS = {
	danger = Color3.fromRGB(196, 58, 58),
	go = Color3.fromRGB(46, 150, 72),
}

function UI.ButtonKind(text, kind)
	if kind then return kind end
	local first = string.lower(string.match(tostring(text or ""), "^%s*([%a]+)") or "")
	if DANGER_WORDS[first] then return "danger" end
	if GO_WORDS[first] then return "go" end
	return "plain"
end

function UI.Button(parent, text, onClick, opts)
	opts = opts or {}
	local button = Instance.new("TextButton")
	button.Font = FONT
	button.TextSize = 15
	button.Text = text
	button.AutoButtonColor = true
	button.BorderSizePixel = 1
	button.BorderColor3 = UI.Color("ButtonBorder")
	local kind = UI.ButtonKind(text, opts.kind)
	if KIND_COLORS[kind] then
		button.BackgroundColor3 = KIND_COLORS[kind]
		button.TextColor3 = Color3.new(1, 1, 1)
	elseif opts.active then
		button.BackgroundColor3 = UI.Color("MainButton")
		button.TextColor3 = Color3.new(1, 1, 1)
	else
		button.BackgroundColor3 = UI.Color("Button")
		button.TextColor3 = UI.Color("ButtonText")
	end
	button.Size = opts.width and UDim2.new(0, opts.width, 1, 0) or UDim2.new(1, 0, 0, ROW)
	button.LayoutOrder = nextOrder(parent)
	-- Never wider than itself: a long label ends in "..." inside it.
	button.TextTruncate = Enum.TextTruncate.AtEnd
	button.ClipsDescendants = true
	local pad = Instance.new("UIPadding")
	pad.PaddingLeft = UDim.new(0, opts.left and 6 or 3)
	pad.PaddingRight = UDim.new(0, 3)
	pad.Parent = button
	if opts.left then
		button.TextXAlignment = Enum.TextXAlignment.Left
	end
	button.Parent = parent
	button.Activated:Connect(onClick)
	return button
end

-- A line of text that wraps, and can be clicked when given onClick: for
-- lists of findings, each taking you to its thing.
-- opts: color (a StudioStyleGuideColor name), small
function UI.Item(parent, text, opts, onClick)
	opts = opts or {}
	local item = Instance.new("TextButton")
	item.AutoButtonColor = onClick ~= nil
	item.BackgroundColor3 = UI.Color("Button")
	item.BackgroundTransparency = 1
	if onClick then item.BackgroundTransparency = 0 end
	item.BorderSizePixel = 0
	item.Font = FONT
	item.TextSize = opts.small and 13 or 15
	item.TextWrapped = true
	item.TextXAlignment = Enum.TextXAlignment.Left
	item.TextYAlignment = Enum.TextYAlignment.Top
	item.TextColor3 = UI.Color(opts.color or "MainText")
	item.Text = text or ""
	item.Size = UDim2.new(1, 0, 0, 0)
	item.AutomaticSize = Enum.AutomaticSize.Y
	item.LayoutOrder = nextOrder(parent)
	local pad = Instance.new("UIPadding")
	pad.PaddingLeft = UDim.new(0, 4)
	pad.PaddingRight = UDim.new(0, 4)
	pad.PaddingTop = UDim.new(0, 3)
	pad.PaddingBottom = UDim.new(0, 3)
	pad.Parent = item
	item.Parent = parent
	if onClick then item.Activated:Connect(onClick) end
	return item
end

-- "#rrggbb" for a colour.
function UI.Hex(c)
	return string.format("#%02x%02x%02x", math.floor(c.R * 255 + 0.5), math.floor(c.G * 255 + 0.5), math.floor(c.B * 255 + 0.5))
end

-- A colour from "#rrggbb" (or "rrggbb"), or nil.
function UI.FromHex(text)
	local hex = string.match(text or "", "^%s*#?(%x%x%x%x%x%x)%s*$")
	if not hex then return nil end
	return Color3.fromRGB(tonumber(string.sub(hex, 1, 2), 16), tonumber(string.sub(hex, 3, 4), 16), tonumber(string.sub(hex, 5, 6), 16))
end

-- A COLOUR PICKER: a square to drag on for how strong and how bright, a bar
-- for the hue, the colour itself, and its #rrggbb to read or type. Studio
-- has no picker a plugin can open, so this is drawn with gradients.
-- onChange(color) as it moves (keep it, to rebuild the picker where it
-- was); onAdd(color) when the button (addText, "Add") is pressed.
function UI.ColorPicker(parent, color, onChange, onAdd, addText)
	local h, s, v = color:ToHSV()
	local frame = vertical(parent)
	UI.List(frame, 4)

	local square = Instance.new("TextButton")
	square.Text = ""
	square.AutoButtonColor = false
	square.BorderSizePixel = 1
	square.BorderColor3 = UI.Color("Border")
	square.ClipsDescendants = true
	square.Size = UDim2.new(1, 0, 0, 110)
	square.LayoutOrder = nextOrder(frame)
	square.Parent = frame
	-- White fading out to the right (strength), black fading in downwards
	-- (brightness), over the pure hue.
	local white = Instance.new("Frame")
	white.Size = UDim2.fromScale(1, 1)
	white.BorderSizePixel = 0
	white.BackgroundColor3 = Color3.new(1, 1, 1)
	white.ZIndex = 1
	white.Parent = square
	local whiteFade = Instance.new("UIGradient")
	whiteFade.Transparency = NumberSequence.new(0, 1)
	whiteFade.Parent = white
	local black = Instance.new("Frame")
	black.Size = UDim2.fromScale(1, 1)
	black.BorderSizePixel = 0
	black.BackgroundColor3 = Color3.new(0, 0, 0)
	black.ZIndex = 2
	black.Parent = square
	local blackFade = Instance.new("UIGradient")
	blackFade.Transparency = NumberSequence.new(1, 0)
	blackFade.Rotation = 90
	blackFade.Parent = black
	local dot = Instance.new("Frame")
	dot.Size = UDim2.fromOffset(10, 10)
	dot.AnchorPoint = Vector2.new(0.5, 0.5)
	dot.BackgroundTransparency = 1
	dot.BorderSizePixel = 0
	dot.ZIndex = 3
	dot.Parent = square
	local ring = Instance.new("UIStroke")
	ring.Thickness = 2
	ring.Parent = dot
	local round = Instance.new("UICorner")
	round.CornerRadius = UDim.new(1, 0)
	round.Parent = dot

	local hue = Instance.new("TextButton")
	hue.Text = ""
	hue.AutoButtonColor = false
	hue.BorderSizePixel = 1
	hue.BorderColor3 = UI.Color("Border")
	hue.BackgroundColor3 = Color3.new(1, 1, 1)
	hue.Size = UDim2.new(1, 0, 0, 14)
	hue.LayoutOrder = nextOrder(frame)
	hue.Parent = frame
	local rainbow = {}
	for i = 0, 6 do
		table.insert(rainbow, ColorSequenceKeypoint.new(i / 6, Color3.fromHSV((i % 6) / 6, 1, 1)))
	end
	local hueFade = Instance.new("UIGradient")
	hueFade.Color = ColorSequence.new(rainbow)
	hueFade.Parent = hue
	local hueMark = Instance.new("Frame")
	hueMark.Size = UDim2.new(0, 4, 1, 4)
	hueMark.AnchorPoint = Vector2.new(0.5, 0.5)
	hueMark.BackgroundColor3 = Color3.new(1, 1, 1)
	hueMark.BorderColor3 = Color3.new(0, 0, 0)
	hueMark.BorderSizePixel = 1
	hueMark.Parent = hue

	local row = UI.Row(frame)
	local chip = Instance.new("Frame")
	chip.Size = UDim2.new(0, 24, 1, 0)
	chip.BorderSizePixel = 1
	chip.BorderColor3 = UI.Color("Border")
	chip.LayoutOrder = nextOrder(row)
	chip.Parent = row
	local hexBox = UI.TextBox(row, "#rrggbb", UDim.new(1, -106))
	UI.Button(row, addText or "Add", function()
		if onAdd then onAdd(Color3.fromHSV(h, s, v)) end
	end, { width = 70 })

	local function paint(keepBox)
		local c = Color3.fromHSV(h, s, v)
		square.BackgroundColor3 = Color3.fromHSV(h, 1, 1)
		dot.Position = UDim2.fromScale(s, 1 - v)
		if v > 0.6 and s < 0.4 then ring.Color = Color3.new(0, 0, 0) else ring.Color = Color3.new(1, 1, 1) end
		hueMark.Position = UDim2.fromScale(h, 0.5)
		chip.BackgroundColor3 = c
		if not keepBox then hexBox.Text = UI.Hex(c) end
		if onChange then onChange(c) end
	end

	hexBox.FocusLost:Connect(function()
		local c = UI.FromHex(hexBox.Text)
		if c then
			h, s, v = c:ToHSV()
			paint(false)
		else
			hexBox.Text = UI.Hex(Color3.fromHSV(h, s, v))
		end
	end)

	-- Dragging: from a press on it until the button comes up or the mouse
	-- leaves it.
	local dragging = nil
	local function fraction(gui, input)
		local x = (input.Position.X - gui.AbsolutePosition.X) / math.max(gui.AbsoluteSize.X, 1)
		local y = (input.Position.Y - gui.AbsolutePosition.Y) / math.max(gui.AbsoluteSize.Y, 1)
		return math.clamp(x, 0, 1), math.clamp(y, 0, 1)
	end
	local function onSquare(input)
		local x, y = fraction(square, input)
		s = x
		v = 1 - y
		paint(false)
	end
	local function onHue(input)
		local x = fraction(hue, input)
		h = math.min(x, 0.999)
		paint(false)
	end
	local function wire(gui, apply, name)
		gui.InputBegan:Connect(function(input)
			if input.UserInputType == Enum.UserInputType.MouseButton1 then
				dragging = name
				apply(input)
			end
		end)
		gui.InputChanged:Connect(function(input)
			if dragging == name and input.UserInputType == Enum.UserInputType.MouseMovement then apply(input) end
		end)
		gui.InputEnded:Connect(function(input)
			if dragging == name and input.UserInputType == Enum.UserInputType.MouseButton1 then dragging = nil end
		end)
		gui.MouseLeave:Connect(function()
			if dragging == name then dragging = nil end
		end)
	end
	wire(square, onSquare, "square")
	wire(hue, onHue, "hue")

	paint(false)
	return frame
end

-- A plain vertical block to fill and re-fill (UI.Clear) on its own.
function UI.Block(parent)
	local frame = vertical(parent)
	UI.List(frame, 4)
	return frame
end

-- width: UDim (in a row)
function UI.TextBox(parent, placeholder, width)
	local box = Instance.new("TextBox")
	box.Font = FONT
	box.TextSize = 15
	box.Text = ""
	box.PlaceholderText = placeholder or ""
	box.ClearTextOnFocus = false
	box.TextXAlignment = Enum.TextXAlignment.Left
	box.BackgroundColor3 = UI.Color("InputFieldBackground")
	box.BorderColor3 = UI.Color("InputFieldBorder")
	box.BorderSizePixel = 1
	box.TextColor3 = UI.Color("MainText")
	box.PlaceholderColor3 = UI.Color("DimmedText")
	box.Size = UDim2.new(width.Scale, width.Offset, 1, 0)
	box.LayoutOrder = nextOrder(parent)
	-- What does not fit stays inside the box (it scrolls as you type).
	box.ClipsDescendants = true
	local pad = Instance.new("UIPadding")
	pad.PaddingLeft = UDim.new(0, 4)
	pad.PaddingRight = UDim.new(0, 4)
	pad.Parent = box
	box.Parent = parent
	return box
end

return UI
