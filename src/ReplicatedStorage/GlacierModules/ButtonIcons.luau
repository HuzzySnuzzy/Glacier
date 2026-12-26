-- ModuleScript: ButtonIcons -- a controller's buttons as pictures, in any line of words
--
--   local ButtonIcons = require(GlacierModules.ButtonIcons)
--   ButtonIcons.Write(label, "Hold " .. ButtonIcons.Mark("buttonx") .. " to open")
--
-- A MARK is one button in a string: join it into words as you would its name.
-- Write puts the words in the label with a picture where each mark is -- the
-- button on the pad in their hands, a PlayStation one's or an Xbox one's
-- (joy_glyphs, Settings > Controller). With no picture to be had, its name
-- (Plain does that for anything that is not a label: a sound's subtitle, chat).
--
-- For a command rather than a button: Input.KeyMark("+use") -- a mark on a
-- controller, "E" on a keyboard, for Write either way.
--
-- THE PICTURES are assets/hud/buttons.png, drawn by tools/art/buttons.py. Upload
-- it (Studio: View > Asset Manager > Bulk Import) and put its id in SHEET. At 0
-- the buttons are written by name.
--
-- The label can be any TextLabel or TextButton with one line in it: its font,
-- colour, size and alignment are taken for the words, and followed as they change
-- (a fade). Rich text works; a colour round nothing but marks is dropped.
-- (Plain Lua: tools/test_buttonicons.lua.)

local ButtonIcons = {}

ButtonIcons.SHEET = 111683666280965   -- buttons.png   1024 x 640

local CELL, ACROSS = 128, 8
-- As they are on the sheet: a PlayStation pad's, then an Xbox one's.
local ORDER = {
	"buttona", "buttonb", "buttonx", "buttony", "buttonl1", "buttonr1", "buttonl2", "buttonr2",
	"buttonl3", "buttonr3", "buttonstart", "buttonselect", "dpadup", "dpaddown", "dpadleft", "dpadright",
	"dpad", "leftstick", "rightstick", "touchpad",
}
ButtonIcons.ORDER = ORDER
local INDEX = {}
for i, name in ipairs(ORDER) do INDEX[name] = i end

ButtonIcons.NAMES = {
	xbox = {
		buttona = "A", buttonb = "B", buttonx = "X", buttony = "Y",
		buttonl1 = "LB", buttonr1 = "RB", buttonl2 = "LT", buttonr2 = "RT",
		buttonl3 = "LS", buttonr3 = "RS", buttonstart = "Menu", buttonselect = "View",
		dpadup = "D-pad Up", dpaddown = "D-pad Down", dpadleft = "D-pad Left", dpadright = "D-pad Right",
		dpad = "D-pad", leftstick = "Left stick", rightstick = "Right stick", touchpad = "Share",
	},
	playstation = {
		buttona = "Cross", buttonb = "Circle", buttonx = "Square", buttony = "Triangle",
		buttonl1 = "L1", buttonr1 = "R1", buttonl2 = "L2", buttonr2 = "R2",
		buttonl3 = "L3", buttonr3 = "R3", buttonstart = "Options", buttonselect = "Create",
		dpadup = "D-pad Up", dpaddown = "D-pad Down", dpadleft = "D-pad Left", dpadright = "D-pad Right",
		dpad = "D-pad", leftstick = "Left stick", rightstick = "Right stick", touchpad = "Touchpad",
	},
}

-- Whose pad it is: "xbox" or "playstation". (Player/Gamepad puts its own here,
-- which joy_glyphs can force; this one is for before the game is in.)
function ButtonIcons.Family()
	local ok, key = pcall(function()
		return game:GetService("UserInputService"):GetStringForKeyCode(Enum.KeyCode.ButtonA)
	end)
	return ok and key == "ButtonCross" and "playstation" or "xbox"
end

function ButtonIcons.Name(button)
	local names = ButtonIcons.NAMES[ButtonIcons.Family()] or ButtonIcons.NAMES.xbox
	return names[button] or tostring(button)
end

-- One private character each (U+E000 on), which no keyboard types.
function ButtonIcons.Mark(button)
	local i = INDEX[button]
	return i and "\238\128" .. string.char(128 + i) or tostring(button)
end
local MARK = "\238\128([\129-\191])"
local function buttonAt(byte) return ORDER[string.byte(byte) - 128] end

function ButtonIcons.Has(text) return string.find(tostring(text), MARK) ~= nil end

-- The words with each button by its name.
function ButtonIcons.Plain(text)
	return (string.gsub(tostring(text), MARK, function(b)
		local button = buttonAt(b)
		return button and ButtonIcons.Name(button) or ""
	end))
end

-- A button's picture: image, x and y on it, and its size there. nil: none.
function ButtonIcons.Picture(button)
	local i, id = INDEX[button], tonumber(ButtonIcons.SHEET) or 0
	if not i or id <= 0 then return nil end
	local n = i - 1 + (ButtonIcons.Family() == "playstation" and 0 or #ORDER)
	return "rbxassetid://" .. string.format("%d", id), n % ACROSS * CELL, math.floor(n / ACROSS) * CELL, CELL
end

-- "Hold <mark> to open" in pieces: { text = , before = , after = } (spaces either
-- side of the words, counted) and { button = }; nil when some button has no picture.
function ButtonIcons.Pieces(text)
	-- (A tag round nothing but marks would be cut in half.)
	text = string.gsub(text, "<font[^>]*>([%s\238\128-\191]*)</font>", "%1")
	local out, from = {}, 1
	local function words(s)
		if s == "" then return end
		local before, body, after = string.match(s, "^( *)(.-)( *)$")
		table.insert(out, { text = body, before = #before, after = #after })
	end
	while true do
		local a, b, byte = string.find(text, MARK, from)
		if not a then break end
		local button = buttonAt(byte)
		if not button or not ButtonIcons.Picture(button) then return nil end
		words(string.sub(text, from, a - 1))
		table.insert(out, { button = button })
		from = b + 1
	end
	words(string.sub(text, from))
	return out
end

ButtonIcons.TALL = 1.4       -- a picture, to the size of the words
ButtonIcons.LEAST = 20       -- and never smaller than this
ButtonIcons.SPACE = 0.26     -- a space, to the same

local lines = setmetatable({}, { __mode = "k" })   -- [label] = its pictures and words

local FOLLOW = { "TextColor3", "TextTransparency", "TextStrokeTransparency", "TextStrokeColor3", "TextSize" }

local function dress(line)
	local label = line.label
	local size = label.TextSize
	local tall = math.max(math.floor(size * ButtonIcons.TALL + 0.5), ButtonIcons.LEAST)
	for _, t in ipairs(line.words) do
		if t.Visible then
			for _, k in ipairs(FOLLOW) do t[k] = label[k] end
			t.Size = UDim2.new(0, 0, 0, tall)
		end
	end
	for _, p in ipairs(line.pictures) do
		if p.Visible then
			p.Size, p.ImageTransparency = UDim2.fromOffset(tall, tall), label.TextTransparency
		end
	end
	for _, g in ipairs(line.gaps) do
		if g.Visible then g.Size = UDim2.fromOffset(math.floor(g:GetAttribute("Spaces") * size * ButtonIcons.SPACE + 0.5), 1) end
	end
end

-- A label as wide as its words is made as wide as these: how wide they came to,
-- without whatever UIScale they are under (a picture's own size tells).
local function widen(line)
	local p = line.pictures[1]
	if not (line.auto and line.row.Visible and p) then return end
	local by = p.AbsoluteSize.X / math.max(p.Size.X.Offset, 1)
	if by <= 0 then return end
	local pad = line.label:FindFirstChildOfClass("UIPadding")
	local sides = pad and pad.PaddingLeft.Offset + pad.PaddingRight.Offset or 0
	local was = line.auto
	line.label.Size = UDim2.new(was.X.Scale, math.max(was.X.Offset, math.ceil(line.row.AbsoluteSize.X / by) + sides), was.Y.Scale, was.Y.Offset)
end

local function lineOf(label)
	local line = lines[label]
	if line then return line end
	local row = Instance.new("Frame")
	row.Name, row.BackgroundTransparency, row.BorderSizePixel = "Buttons", 1, 0
	row.ZIndex, row.Visible = label.ZIndex, false
	local auto = label.AutomaticSize == Enum.AutomaticSize.X or label.AutomaticSize == Enum.AutomaticSize.XY
	if auto then
		row.AutomaticSize, row.Size = Enum.AutomaticSize.X, UDim2.new(0, 0, 1, 0)
	else
		row.Size = UDim2.fromScale(1, 1)
	end
	local list = Instance.new("UIListLayout")
	list.FillDirection, list.SortOrder = Enum.FillDirection.Horizontal, Enum.SortOrder.LayoutOrder
	list.Parent = row
	row.Parent = label
	line = { label = label, row = row, list = list, words = {}, pictures = {}, gaps = {}, auto = auto and label.Size or nil }
	lines[label] = line
	if auto then row:GetPropertyChangedSignal("AbsoluteSize"):Connect(function() widen(line) end) end
	for _, k in ipairs(FOLLOW) do
		label:GetPropertyChangedSignal(k):Connect(function()
			if line.row.Visible then dress(line) end
		end)
	end
	return line
end

local SIDE = { Left = "Left", Center = "Center", Right = "Right" }
local UP = { Top = "Top", Center = "Center", Bottom = "Bottom" }

local function take(pool, i, make)
	local inst = pool[i]
	if not inst then
		inst = make()
		pool[i] = inst
	end
	inst.Visible = true
	return inst
end

function ButtonIcons.Write(label, text)
	text = tostring(text)
	local pieces = ButtonIcons.Has(text) and ButtonIcons.Pieces(text) or nil
	local line = lines[label]
	if not pieces then
		if line and line.row.Visible then
			line.row.Visible, line.shown = false, nil
			if line.auto then label.Size = line.auto end
		end
		local plain = ButtonIcons.Plain(text)
		if label.Text ~= plain then label.Text = plain end
		return
	end
	line = lineOf(label)
	local shown = ButtonIcons.Family() .. ButtonIcons.SHEET .. "|" .. text
	if line.shown == shown and line.row.Visible then return end
	line.shown = shown
	label.Text = ""
	local row = line.row
	line.list.HorizontalAlignment = Enum.HorizontalAlignment[SIDE[label.TextXAlignment.Name] or "Center"]
	line.list.VerticalAlignment = Enum.VerticalAlignment[UP[label.TextYAlignment.Name] or "Center"]
	local n, words, pictures, gaps = 0, 0, 0, 0
	local function put(inst)
		n = n + 1
		inst.LayoutOrder = n
	end
	local function gap(spaces)
		if spaces == 0 then return end
		gaps = gaps + 1
		local g = take(line.gaps, gaps, function()
			local f = Instance.new("Frame")
			f.Name, f.BackgroundTransparency, f.BorderSizePixel = "Gap", 1, 0
			f.Parent = row
			return f
		end)
		g:SetAttribute("Spaces", spaces)
		put(g)
	end
	for _, piece in ipairs(pieces) do
		if piece.button then
			pictures = pictures + 1
			local p = take(line.pictures, pictures, function()
				local i = Instance.new("ImageLabel")
				i.Name, i.BackgroundTransparency, i.BorderSizePixel, i.ZIndex = "Button", 1, 0, label.ZIndex
				i.ScaleType = Enum.ScaleType.Fit
				i.Parent = row
				return i
			end)
			local image, x, y, cell = ButtonIcons.Picture(piece.button)
			p.Image = image
			p.ImageRectOffset, p.ImageRectSize = Vector2.new(x, y), Vector2.new(cell, cell)
			put(p)
		else
			gap(piece.before)
			if piece.text ~= "" then
				words = words + 1
				local t = take(line.words, words, function()
					local w = Instance.new("TextLabel")
					w.Name, w.BackgroundTransparency, w.BorderSizePixel, w.ZIndex = "Words", 1, 0, label.ZIndex
					w.AutomaticSize = Enum.AutomaticSize.X
					w.TextXAlignment, w.TextYAlignment = Enum.TextXAlignment.Left, Enum.TextYAlignment.Center
					w.Parent = row
					return w
				end)
				t.FontFace, t.RichText, t.Text = label.FontFace, label.RichText, piece.text
				put(t)
			end
			gap(piece.after)
		end
	end
	for i = words + 1, #line.words do line.words[i].Visible = false end
	for i = pictures + 1, #line.pictures do line.pictures[i].Visible = false end
	for i = gaps + 1, #line.gaps do line.gaps[i].Visible = false end
	row.Visible = true
	dress(line)
	widen(line)
end

return ButtonIcons
