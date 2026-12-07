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

-- A titled block that folds: click the title. Remembered by title across
-- rebuilds, so a section you closed stays closed; `startFolded` for one that
-- starts closed (a list of many, dropped down one at a time). Returns the
-- body to fill.
local folded = {}

function UI.Section(parent, title, startFolded)
	if folded[title] == nil and startFolded then folded[title] = true end
	local frame = vertical(parent)
	UI.List(frame, 6)

	local header = Instance.new("TextButton")
	header.BackgroundTransparency = 1
	header.Font = BOLD
	header.TextSize = 15
	header.TextColor3 = UI.Color("BrightText")
	header.TextXAlignment = Enum.TextXAlignment.Left
	header.Size = UDim2.new(1, 0, 0, 20)
	header.LayoutOrder = nextOrder(frame)
	header.Parent = frame

	local body = vertical(frame)
	UI.List(body, 4)

	local function paint()
		header.Text = (folded[title] and "+  " or "-  ") .. title
		body.Visible = not folded[title]
	end
	header.Activated:Connect(function()
		folded[title] = not folded[title]
		paint()
	end)
	paint()
	return body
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
	if opts.width then
		label.Size = UDim2.new(opts.width.Scale, opts.width.Offset, 1, 0)
		label.TextTruncate = Enum.TextTruncate.AtEnd
	else
		label.Size = UDim2.new(1, 0, 0, 0)
		label.AutomaticSize = Enum.AutomaticSize.Y
		label.TextWrapped = true
	end
	label.Parent = parent
	return label
end

-- opts: width (number of pixels -- in a row), active, left
function UI.Button(parent, text, onClick, opts)
	opts = opts or {}
	local button = Instance.new("TextButton")
	button.Font = FONT
	button.TextSize = 15
	button.Text = text
	button.AutoButtonColor = true
	button.BorderSizePixel = 1
	button.BorderColor3 = UI.Color("ButtonBorder")
	if opts.active then
		button.BackgroundColor3 = UI.Color("MainButton")
		button.TextColor3 = Color3.new(1, 1, 1)
	else
		button.BackgroundColor3 = UI.Color("Button")
		button.TextColor3 = UI.Color("ButtonText")
	end
	button.Size = opts.width and UDim2.new(0, opts.width, 1, 0) or UDim2.new(1, 0, 0, ROW)
	button.LayoutOrder = nextOrder(parent)
	if opts.left then
		button.TextXAlignment = Enum.TextXAlignment.Left
		local pad = Instance.new("UIPadding")
		pad.PaddingLeft = UDim.new(0, 6)
		pad.Parent = button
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
	local pad = Instance.new("UIPadding")
	pad.PaddingLeft = UDim.new(0, 4)
	pad.Parent = box
	box.Parent = parent
	return box
end

return UI
