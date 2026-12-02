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

-- A titled block. Returns the body to fill.
function UI.Section(parent, title)
	local frame = vertical(parent)
	UI.List(frame, 6)
	UI.Label(frame, title, { bold = true, color = "BrightText" })
	local body = vertical(frame)
	UI.List(body, 4)
	return body
end

-- A horizontal strip. Children given a `width` share it.
function UI.Row(parent)
	local frame = Instance.new("Frame")
	frame.BackgroundTransparency = 1
	frame.Size = UDim2.new(1, 0, 0, ROW)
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
