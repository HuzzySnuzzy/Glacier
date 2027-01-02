-- LocalScript: menusettings
-- ui = menu / Frame / Settings / menusettings
--
-- THE SETTINGS PANEL, the way a military shooter's front end has it, filling
-- the whole screen (laid out for 1280 x 760, scaled to the real one):
--
--   TITLE    SETTINGS, big, at the top; whether your settings are kept and
--            how many you changed, and the search line, top left.
--   TABS     every page along a strip under it, with arrows either side
--            (Q / E, LB / RB): the one open in orange, each with how many
--            you have changed on it, in four groups (Play, View, Sound,
--            System) with a divider between.
--   PAGE     one row per setting: the name down the left in bold condensed
--            capitals, the value beside it -- ON / OFF and choices as
--            words, sliders as a row of blocks with the number (MenuKit's
--            "bars" theme). The row you are on is lit, its name orange. An
--            orange dot before a name means it is off its default; clicking
--            the dot puts that one back.
--   UNDER    what the row you are on does, what it depends on or why it is
--            locked; its console name, value and default; a live readout
--            where a number means more than it says (sensitivity as a turn
--            per mouse step, field of view side to side on this screen);
--            and Reset.
--   KEYS     along the bottom: Back (Backspace or Esc; B on a pad), Page,
--            Search, Reset to default, Reset page -- each a button too,
--            named for a controller when one is in use.
--
-- WHY IT CHANGED. The old panel had ten tabs along the top, its help hidden
-- in hover tooltips that a controller could never open, a Debug tab that
-- disappeared with the console, settings only the console could reach, and
-- two toggles for server cvars that silently did nothing. Here every client
-- setting is reachable -- the curated pages, then "Every setting" for the
-- rest -- the help is always on screen, server values are shown as what they
-- are (read-only), and a search box finds any of it by name, description,
-- console name or bound key.
--
-- WHAT IT EDITS. Nothing here holds a value of its own: each control reads a
-- cvar through Config and writes it back through Config.Set, and each bind
-- row reads and writes the real bind table through Input. The console and
-- this panel can never disagree, and nothing needs an Apply button. Settings
-- and binds are kept between sessions by Player/SettingsSave; the footer says
-- whether that is happening.

local UserInputService  = game:GetService("UserInputService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local GuiService        = game:GetService("GuiService")
local TextService       = game:GetService("TextService")
local Players           = game:GetService("Players")
local Glacier = require(ReplicatedStorage:WaitForChild("Glacier"))
local Config = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("Config"))
local UiSound = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("UiSound"))
local Typing = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("Typing"))
local Press = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("Press"))
local ButtonIcons = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("ButtonIcons"))

local button = script.Parent
local gui = button:FindFirstAncestorWhichIsA("ScreenGui")
if not gui then
	error("[menusettings] not under a ScreenGui -- expected menu / Frame / Settings / menusettings", 0)
end

local function locateKit()
	local found = gui:FindFirstChild("MenuKit", true)
	if found and found:IsA("ModuleScript") then return require(found) end
	found = ReplicatedStorage:FindFirstChild("MenuKit")
	if found and found:IsA("ModuleScript") then return require(found) end
	return nil
end

local Kit = locateKit()
if not Kit then
	error("[menusettings] MenuKit not found -- put it under the menu ScreenGui or in ReplicatedStorage", 0)
end

-- The client controller's module folder, found the one way the whole engine
-- finds it. A second copy of Input would have different BindableEvents, and
-- every key wired through it would silently do nothing.
local ClientModules = Glacier.ClientFolder()
local Input = ClientModules and require(ClientModules:WaitForChild("Input"))

-- Beside Input, so normally there by now; a few seconds' grace in case this
-- script ran before the rest of the folder arrived.
local function optional(name)
	local m = ClientModules and ClientModules:WaitForChild(name, 5)
	if not (m and m:IsA("ModuleScript")) then return nil end
	local ok, result = pcall(require, m)
	return ok and result or nil
end
local SettingsSave = optional("SettingsSave")
local CrosshairMod = optional("Crosshair")

-- The colours: MenuKit's, warmed to the "bars" theme -- near-black,
-- off-white words, orange for what you are on.
local C = table.clone(Kit.C)
do
	local T = Kit.THEMES.bars
	C.bg = Color3.fromRGB(4, 4, 5)
	C.raised = Color3.fromRGB(34, 33, 32)
	C.lit = Color3.fromRGB(110, 40, 12)      -- the row you are on
	C.line = Color3.fromRGB(128, 124, 118)
	C.lineSoft = Color3.fromRGB(60, 58, 56)
	C.text, C.dim, C.faint = T.text, T.dim, T.faint
	C.accent = T.hot
	C.accentDim = Color3.fromRGB(150, 56, 20)
	C.warn = Color3.fromRGB(255, 180, 60)
end
local F = Config.FCVAR

--=====================================================================
-- VALUES, AS A PERSON READS THEM
--=====================================================================

local function same(a, b)
	if typeof(a) == "Color3" and typeof(b) == "Color3" then
		local x, y = Kit.ColourBytes(a), Kit.ColourBytes(b)
		return x[1] == y[1] and x[2] == y[2] and x[3] == y[3]
	end
	if type(a) == "number" and type(b) == "number" then return math.abs(a - b) < 1e-6 end
	return a == b
end

local function trimNumber(v)
	if v == math.floor(v) and math.abs(v) < 1e9 then return tostring(math.floor(v)) end
	local text = string.format("%.3f", v)
	text = text:gsub("0+$", "")
	text = text:gsub("%.$", "")
	return text
end

-- "on", "0.35", "0 255 0".
local function show(v)
	if typeof(v) == "Color3" then
		local c = Kit.ColourBytes(v)
		return ("%d %d %d"):format(c[1], c[2], c[3])
	end
	if type(v) == "boolean" then return v and "on" or "off" end
	if type(v) == "number" then return trimNumber(v) end
	if v == nil then return "--" end
	return tostring(v)
end

-- As the console writes it: booleans as 1 and 0.
local function consoleValue(v)
	if type(v) == "boolean" then return v and "1" or "0" end
	return show(v)
end

-- Whether a setting another one depends on is switched on: a true boolean,
-- or a number other than 0 (a recentre time of 0 is "off").
local function active(v)
	return v ~= nil and v ~= false and v ~= 0
end

-- For text going into a RichText label.
local function rich(text)
	return (tostring(text):gsub("&", "&amp;"):gsub("<", "&lt;"):gsub(">", "&gt;"))
end

local function commas(n)
	local text = tostring(math.floor(n + 0.5))
	local out = text:reverse():gsub("(%d%d%d)", "%1,"):reverse()
	return (out:gsub("^,", ""))
end

local function settable(cvar)
	local flag = Config.Flags[cvar] or F.CLIENT
	return bit32.band(flag, F.REPLICATED) == 0 and bit32.band(flag, F.CHEAT) == 0
end

local function textWidth(text, size, font)
	local ok, v = pcall(TextService.GetTextSize, TextService, text, size, font, Vector2.new(2000, 100))
	return ok and v.X or #text * size * 0.6
end

-- Readout formats.
local function two(v) return string.format("%.2f", v) end
local function int(v) return string.format("%d", v) end
local function pct(v) return string.format("%d%%", math.floor(v * 100 + 0.5)) end
local function secs(v) return string.format("%.1f s", v) end
local function degs(v) return string.format("%d°", v) end
local function times(v) return string.format("%.2fx", v) end

-- Typed into a percent readout: "50" and "50%" are half; so is "0.5".
local function parsePct(text)
	local n = tonumber((text:gsub("[%%%s]", "")))
	if not n then return nil end
	if n > 1 then n = n / 100 end
	return n
end

--=====================================================================
-- SHELL
--=====================================================================

-- FULL SCREEN, edge to edge: laid out for a 1280 x 760 screen and scaled to
-- yours (MenuKit.Overlay's `full`), so it reads the same on a laptop and a
-- big monitor. Everything below is placed from the edges.
local W, H = 1280, 760
local MARGIN = 120                         -- the page's inset from either side
local HEAD_H, DESC_H, FOOT_H = 156, 100, 56 -- title and tabs; what you are on; the keys
local ROW_H = 36
local SLOT_W = 300

-- THE LOOK (MenuKit's "bars" theme, set on the panel below): a military
-- shooter's front end -- a big title, the pages as tabs along the top with
-- arrows either side, names in bold condensed capitals down the left and
-- values as words or rows of blocks beside them, orange for whatever you
-- are on, what it does in a line underneath, and the keys along the bottom.
local BARS = Kit.THEMES.bars
local CONDENSED = Kit.Condensed
local KEY_HEX = "#FFB43C"     -- a key's name in the hints

local function make(class, props)
	local inst = Instance.new(class)
	local parent = props.Parent
	for k, v in pairs(props) do
		if k ~= "Parent" then inst[k] = v end
	end
	if parent then inst.Parent = parent end
	return inst
end

local function hairline(parent, position, size)
	return make("Frame", {
		BackgroundColor3 = C.lineSoft, BorderSizePixel = 0,
		Position = position, Size = size, Parent = parent,
	})
end

-- The frame's top or bottom edge: a line across with its ends turned out at
-- 45 degrees (up for the top, down for the bottom) and on to the sides.
-- (`y` pixels down from the top; `fromBottom`: up from the bottom instead.)
local function rail(parent, y, up, fromBottom)
	local inset, rise = 56, 16
	local dy = up and -rise or rise
	local sy = fromBottom and 1 or 0
	if fromBottom then y = -y end
	make("Frame", {
		BackgroundColor3 = C.line, BorderSizePixel = 0, BackgroundTransparency = 0.2,
		Position = UDim2.new(0, inset, sy, y), Size = UDim2.new(1, -inset * 2, 0, 2), Parent = parent,
	})
	for _, side in ipairs({ -1, 1 }) do
		local x = inset - rise / 2
		make("Frame", {
			BackgroundColor3 = C.line, BorderSizePixel = 0, BackgroundTransparency = 0.2,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = side < 0 and UDim2.new(0, x, sy, y + 1 + dy / 2) or UDim2.new(1, -x, sy, y + 1 + dy / 2),
			Size = UDim2.fromOffset(math.sqrt(2) * rise + 2, 2),
			Rotation = ((side < 0) == up) and 45 or -45,
			Parent = parent,
		})
		make("Frame", {
			BackgroundColor3 = C.line, BorderSizePixel = 0, BackgroundTransparency = 0.2,
			AnchorPoint = Vector2.new(side < 0 and 0 or 1, 0),
			Position = side < 0 and UDim2.new(0, 0, sy, y + dy) or UDim2.new(1, 0, sy, y + dy),
			Size = UDim2.fromOffset(inset - rise, 2), Parent = parent,
		})
	end
end

-- Not closed by a click on the scrim: every slider drag that runs past the
-- end of its bar ends outside the panel, and losing a page of settings to a
-- stray click is the most irritating thing a settings menu can do. The scrim
-- still swallows the click, so it does not reach the menu behind.
local panel, openPanel, closePanel = Kit.Overlay(gui, W, H, { full = true })
-- Dark, square, darker at the sides; the game (blurred by the menu) shows
-- through the middle. Every control in it is drawn the "bars" way.
panel:SetAttribute("KitTheme", "bars")
for _, d in ipairs(panel:GetChildren()) do
	if d:IsA("UICorner") or d:IsA("UIStroke") then d:Destroy() end
end
panel.BackgroundColor3 = C.bg
panel.BackgroundTransparency = 0.1
do
	local shade = Instance.new("UIGradient")
	shade.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.5, 0.4), NumberSequenceKeypoint.new(1, 0),
	})
	shade.Parent = panel
end

local UI = {}
local S = {
	current = nil, inspected = nil, open = false,
	capturing = nil, captureQuietUntil = 0,
	searching = false, clearing = false, moved = {}, headers = {},
	dirty = false, notice = nil, noticeColour = nil, noticeUntil = 0,
	armed = false, everyArmed = false, advancedCount = -1, stripSlash = false,
}

-- Every page, every row, and the curated row for each cvar (the first one
-- built that edits it).
local Pages, PageList, Rows, CvarRow = {}, {}, {}, {}
local build = { page = nil, section = nil, group = nil }

-- Defined further down; rows built before then reach them through these.
local inspect, resetRow, refreshSoon, selectPage, notify, paintInspector, padEnter

-- HEADER: the title, whether your settings are kept, the search line, the
-- tabs.
do
	local header = make("Frame", {
		BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, HEAD_H), Parent = panel,
	})
	make("TextLabel", {
		BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 12), Size = UDim2.fromOffset(520, 62),
		FontFace = CONDENSED, TextSize = 58, TextColor3 = C.text, Text = "SETTINGS",
		Parent = header,
	})
	-- The build, small, top right: the place's version.
	make("TextLabel", {
		BackgroundTransparency = 1, AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -30, 0, 24), Size = UDim2.fromOffset(220, 14),
		Font = Enum.Font.Code, TextSize = 11, TextColor3 = C.faint,
		TextXAlignment = Enum.TextXAlignment.Right,
		Text = ("GLACIER  %d"):format(game.PlaceVersion), Parent = header,
	})

	-- Whether your settings are kept, and how many you have changed.
	UI.statusDot = make("Frame", {
		BackgroundColor3 = C.faint, BorderSizePixel = 0,
		Position = UDim2.fromOffset(30, 25), Size = UDim2.fromOffset(7, 7), Parent = header,
	})
	UI.status = Kit.Label(header, "", C.dim, 12)
	UI.status.Position = UDim2.fromOffset(44, 20)
	UI.status.Size = UDim2.fromOffset(330, 16)
	UI.status.TextTruncate = Enum.TextTruncate.AtEnd

	-- SEARCH: a line to type on, under the status.
	local box = make("Frame", {
		BackgroundTransparency = 1, Position = UDim2.fromOffset(30, 44),
		Size = UDim2.fromOffset(300, 26), Parent = header,
	})
	local underline = make("Frame", {
		BackgroundColor3 = C.line, BackgroundTransparency = 0.4, BorderSizePixel = 0,
		AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 0, 1, 0),
		Size = UDim2.new(1, 0, 0, 1), Parent = box,
	})
	local search = make("TextBox", {
		BackgroundTransparency = 1, Size = UDim2.new(1, -70, 1, 0),
		Font = Enum.Font.Gotham, TextSize = 13, TextColor3 = C.text,
		TextXAlignment = Enum.TextXAlignment.Left,
		PlaceholderText = "Search settings, keys and console names",
		PlaceholderColor3 = C.faint, ClearTextOnFocus = false, Text = "",
		-- Off a controller's path: A on it would raise the on-screen keyboard.
		Selectable = false, Parent = box,
	})
	UI.search = search
	local hint = Kit.Label(box, "/", C.faint, 12, true)
	hint.AnchorPoint = Vector2.new(1, 0.5)
	hint.Position = UDim2.new(1, 0, 0.5, 0)
	hint.Size = UDim2.fromOffset(18, 18)
	hint.TextXAlignment = Enum.TextXAlignment.Center
	UI.searchHint = hint
	local clear = make("TextButton", {
		AutoButtonColor = false, BackgroundTransparency = 1, Selectable = false,
		AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, 0, 0.5, 0),
		Size = UDim2.fromOffset(52, 22), FontFace = CONDENSED, TextSize = 15,
		TextColor3 = C.dim, Text = "CLEAR", Visible = false, Parent = box,
	})
	UI.searchClear = clear
	search.Focused:Connect(function()
		Kit.Tween(underline, Kit.SNAP, { BackgroundColor3 = C.accent, BackgroundTransparency = 0 })
	end)
	search.FocusLost:Connect(function()
		Kit.Tween(underline, Kit.HOVER, { BackgroundColor3 = C.line, BackgroundTransparency = 0.4 })
	end)

	-- (Closed from the footer's Back; this stays for the code that wires it.)
	UI.close = make("TextButton", { Visible = false, Text = "", Parent = header })

	-- THE TABS: every page along a strip, the one you are on in orange, the
	-- strip turned to keep it in the middle; arrows (and Q / E, LB / RB)
	-- either side for the page before and after.
	local strip = make("ScrollingFrame", {
		BackgroundTransparency = 1, BorderSizePixel = 0, ClipsDescendants = true,
		AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 90),
		Size = UDim2.new(1, -300, 0, 40),
		CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.X,
		ScrollBarThickness = 0, ScrollingDirection = Enum.ScrollingDirection.X,
		Parent = header,
	})
	local tabs = Kit.List(strip, 30, Enum.FillDirection.Horizontal)
	tabs.VerticalAlignment = Enum.VerticalAlignment.Center
	Kit.Pad(strip, 0, 24, 24, 0)
	UI.side = strip
	local function arrow(text, x, anchor)
		local a = make("TextButton", {
			AutoButtonColor = false, BackgroundTransparency = 1, Selectable = false,
			AnchorPoint = Vector2.new(anchor, 0.5), Position = UDim2.new(x, anchor == 1 and -132 or 132, 0, 110),
			Size = UDim2.fromOffset(30, 30), Font = Enum.Font.GothamBlack, TextSize = 18,
			TextColor3 = C.text, Text = text, Parent = header,
		})
		a.MouseEnter:Connect(function() a.TextColor3 = C.accent end)
		a.MouseLeave:Connect(function() a.TextColor3 = C.text end)
		return a
	end
	UI.prevTab = arrow("◀", 0, 1)
	UI.nextTab = arrow("▶", 1, 0)

	rail(panel, HEAD_H - 8, true)
end

-- BODY: the pages, and the search results that stand in for them.
local function scroller(parent)
	local f = make("ScrollingFrame", {
		BackgroundTransparency = 1, BorderSizePixel = 0,
		Size = UDim2.fromScale(1, 1), Visible = false,
		CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y,
		ScrollBarThickness = 3, ScrollBarImageColor3 = C.line,
		ScrollingDirection = Enum.ScrollingDirection.Y,
		Parent = parent,
	})
	Kit.Pad(f, 10, 0, 16, 20)
	Kit.List(f, 0)
	return f
end

do
	UI.body = make("Frame", {
		BackgroundTransparency = 1, ClipsDescendants = true,
		Position = UDim2.fromOffset(MARGIN, HEAD_H),
		Size = UDim2.new(1, -MARGIN * 2, 1, -(HEAD_H + DESC_H + FOOT_H)),
		Parent = panel,
	})
	UI.results = scroller(UI.body)
end

-- WHAT YOU ARE ON, under the page: where it is, a line on what it does (and
-- what it needs, or why it is locked); beside that its console name, its
-- value and default, a live readout where a number means more than it says,
-- and Reset.
do
	local desc = make("Frame", {
		BackgroundTransparency = 1, Position = UDim2.new(0, MARGIN, 1, -(DESC_H + FOOT_H)),
		Size = UDim2.new(1, -MARGIN * 2, 0, DESC_H), Parent = panel,
	})
	hairline(desc, UDim2.new(), UDim2.new(1, 0, 0, 1))

	local left = make("Frame", {
		BackgroundTransparency = 1, Position = UDim2.fromOffset(0, 10),
		Size = UDim2.new(0.6, -16, 1, -12), ClipsDescendants = true, Parent = desc,
	})
	Kit.List(left, 3)
	local n = 0
	local function text(parent, size, colour, bold)
		n += 1
		local l = Kit.Label(parent, "", colour, size, bold)
		l.Size = UDim2.new(1, 0, 0, 0)
		l.AutomaticSize = Enum.AutomaticSize.Y
		l.TextWrapped = true
		l.TextYAlignment = Enum.TextYAlignment.Top
		l.LayoutOrder = n
		return l
	end
	UI.crumb = text(left, 10, C.faint, true)
	UI.desc = text(left, 14, C.text)
	UI.desc.LineHeight = 1.1
	UI.warn = text(left, 12, C.warn)
	UI.needs = text(left, 12, C.faint)
	-- (The setting's own name is the lit row above; not said twice.)
	UI.title = Kit.Label(nil, "", C.text, 14)

	local right = make("Frame", {
		BackgroundTransparency = 1, Position = UDim2.new(0.6, 0, 0, 10),
		Size = UDim2.new(0.4, 0, 1, -12), Parent = desc,
	})
	Kit.List(right, 5)

	-- Facts on one line: CONSOLE sensitivity   NOW 0.50   DEFAULT 0.50.
	local facts = make("Frame", {
		BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = 1, Parent = right,
	})
	local factsLayout = Kit.List(facts, 14, Enum.FillDirection.Horizontal)
	factsLayout.Wraps = true
	UI.factsFrame = facts
	UI.facts = {}
	for i = 1, 5 do
		local line = make("Frame", {
			BackgroundTransparency = 1, Size = UDim2.fromOffset(0, 16),
			AutomaticSize = Enum.AutomaticSize.X, LayoutOrder = i, Parent = facts,
		})
		Kit.List(line, 5, Enum.FillDirection.Horizontal)
		local key = Kit.Label(line, "", C.faint, 10, true)
		key.Size = UDim2.fromOffset(0, 16)
		key.AutomaticSize = Enum.AutomaticSize.X
		key.LayoutOrder = 1
		local value = make("TextBox", {
			BackgroundTransparency = 1, Size = UDim2.fromOffset(0, 16),
			AutomaticSize = Enum.AutomaticSize.X,
			Font = Enum.Font.Code, TextSize = 12, TextColor3 = C.text,
			TextXAlignment = Enum.TextXAlignment.Left, ClearTextOnFocus = false, TextEditable = false,
			Selectable = false, Text = "", LayoutOrder = 2, Parent = line,
		})
		UI.facts[i] = { frame = line, key = key, value = value }
	end
	UI.rule = make("Frame", { BackgroundTransparency = 1, Size = UDim2.new(), LayoutOrder = 2, Parent = right })

	-- A text box that cannot be edited, so a readout -- a crosshair code, a
	-- sensitivity -- can be selected and copied.
	UI.extra = make("TextBox", {
		BackgroundColor3 = C.raised, BackgroundTransparency = 0.4, BorderSizePixel = 0,
		Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y,
		Font = Enum.Font.Code, TextSize = 12, TextColor3 = C.text,
		TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Top,
		TextWrapped = true, MultiLine = true, ClearTextOnFocus = false, TextEditable = false,
		Selectable = false, Text = "", LayoutOrder = 3, Parent = right,
	})
	Kit.Pad(UI.extra, 4, 8, 8, 4)

	local actions = make("Frame", {
		BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 26), LayoutOrder = 4, Parent = right,
	})
	Kit.List(actions, 18, Enum.FillDirection.Horizontal)
	UI.actions, UI.actionFns = {}, {}
	for i = 1, 3 do
		local b = Kit.Button(actions, "", "normal", function()
			local fn = UI.actionFns[i]
			if fn then fn() end
		end)
		b.Size = UDim2.fromOffset(0, 26)
		b.AutomaticSize = Enum.AutomaticSize.X
		b.TextSize = 16
		b.LayoutOrder = i
		b.Visible = false
		UI.actions[i] = b
	end
end

-- FOOTER: the keys -- Back on the left; Search, Reset to default and Reset
-- page on the right -- each a button too, and named for a controller when
-- one is in use (paintTips).
do
	local footer = make("Frame", {
		BackgroundTransparency = 1, AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, 0, 1, 0), Size = UDim2.new(1, 0, 0, FOOT_H),
		Parent = panel,
	})
	rail(panel, FOOT_H, false, true)

	local function hint(parent, order)
		local b = make("TextButton", {
			AutoButtonColor = false, BackgroundTransparency = 1, Selectable = false,
			Size = UDim2.fromOffset(0, FOOT_H - 8), AutomaticSize = Enum.AutomaticSize.X,
			FontFace = CONDENSED, TextSize = 20, TextColor3 = C.text, RichText = true,
			Text = "", LayoutOrder = order, Parent = parent,
		})
		b.MouseEnter:Connect(function() b.TextTransparency = 0.25 end)
		b.MouseLeave:Connect(function() b.TextTransparency = 0 end)
		return b
	end
	local left = make("Frame", {
		BackgroundTransparency = 1, Position = UDim2.fromOffset(MARGIN, 4),
		Size = UDim2.new(0.5, -MARGIN, 1, -4), Parent = footer,
	})
	Kit.List(left, 26, Enum.FillDirection.Horizontal).VerticalAlignment = Enum.VerticalAlignment.Center
	UI.done = hint(left, 1)
	UI.tabKey = hint(left, 2)
	UI.advancedKey = hint(left, 3)

	local right = make("Frame", {
		BackgroundTransparency = 1, AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -MARGIN, 0, 4), Size = UDim2.new(0.5, -MARGIN, 1, -4), Parent = footer,
	})
	local rl = Kit.List(right, 26, Enum.FillDirection.Horizontal)
	rl.HorizontalAlignment = Enum.HorizontalAlignment.Right
	rl.VerticalAlignment = Enum.VerticalAlignment.Center
	UI.searchKey = hint(right, 1)
	UI.resetKey = hint(right, 2)
	UI.resetPage = hint(right, 3)
	UI.resetPage.RichText = false

	-- (Tips are the hints now; kept for the code that writes them.)
	UI.tips = Kit.Label(nil, "", C.faint, 11)

	UI.searchKey.Activated:Connect(function()
		task.defer(function() UI.search:CaptureFocus() end)
	end)
	-- What you are on, back to its default: this hint, R, or X on a pad.
	function UI.resetInspected()
		local r = S.inspected
		if r and r.reset and not (r.isDefault and r.isDefault()) and not r.lock then
			resetRow(r)
		elseif r and r.label then
			notify(("%s is already at its default."):format(r.label))
		else
			notify("Point at a setting first.")
		end
	end
	UI.resetKey.Activated:Connect(function() UI.resetInspected() end)
end

--=====================================================================
-- PAGES AND ROWS
--=====================================================================

-- EVERYDAY AND ADVANCED. With ADVANCED off (the footer's switch, L3 on a
-- controller; cl_settings_advanced, kept with your settings) each page
-- shows only the settings most players change -- these -- and its key
-- binds, buttons and previews; the rest of it, and the pages that are all
-- specialist (ADVANCED_PAGES, and Every setting), only with it on. A
-- search finds everything either way, and each page says how many more it
-- has.
local BASIC = {}
for _, cvar in ipairs({
	-- Mouse, keys, controller, touch
	"sensitivity", "m_invert",
	"cl_shiftsprint", "mv_sprintKeyToggle", "mv_crouchStance", "mv_crouchHold",
	"joy_enable", "joy_lookspeed", "joy_invert", "joy_aimassist", "joy_vibration", "joy_glyphs",
	"cl_touch", "cl_touch_sens", "cl_touch_scale", "cl_touch_lefty", "cl_touch_aimassist",
	-- Gameplay, driving
	"wp_autoReloadOnEmpty", "cl_scope_hold", "cl_ads_hold",
	"cl_vehicle_sensitivity", "cl_vehicle_camdist",
	-- Camera, crosshair, HUD
	"fov", "cl_showViewmodelMode", "avi_firstperson", "avi_nearview", "avi_fadeoutdist", "avi_fadeoutdist_third", "cl_bobEnabled",
	"cl_crosshair", "cl_dynamiccrosshair", "cl_crosshairsize", "cl_crosshairgap", "cl_crosshairthickness",
	"cl_crosshairdot", "cl_crosshaircolor", "cl_crosshairHitMarker",
	"cl_hud", "cl_hud_motion", "cl_hud_dial", "cl_hud_device_size", "cl_hotbar", "cl_tutorial", "cl_medals", "cl_scoreboard", "cl_minimap", "cl_names", "cl_names_friends", "cl_lowhealth", "cl_chat", "cl_chat_size",
	-- Effects
	"cl_tracers", "cl_camo_motion", "cl_shells", "cl_impactFX", "cl_blood", "cl_impactBlood", "cl_muzzleflash", "cl_weaponfx", "cl_muzzledust",
	"cl_bulletHoles", "cl_explosion_shake", "cl_gore", "avi_ragdolls", "r_glare", "r_flare",
	"r_sun_flare", "r_lensdirt",
	-- Audio, saving
	"cl_soundsEnabled", "volume", "cl_weaponVolume", "snd_music", "snd_voices", "snd_voice_ducking", "cl_footstepVolume", "cl_ambience_volume",
	"snd_hitsound", "snd_hud_volume", "snd_ui_volume", "cl_save_settings",
}) do BASIC[cvar] = true end
local ADVANCED_PAGES = { spectating = true, network = true, developer = true }
local applyAdvanced   -- below: shows and hides by the switch
local function showingAdvanced() return Config.Values.cl_settings_advanced == true end

-- A group of pages: a short divider in the tab strip before it.
local function group(name)
	if build.group ~= nil then
		local sep = make("Frame", {
			BackgroundColor3 = C.lineSoft, BorderSizePixel = 0, Size = UDim2.fromOffset(2, 18),
		})
		Kit.Order(UI.side, sep)
		sep.Parent = UI.side
	end
	build.group = name
end

local function newPage(id, title, blurb, opts)
	opts = opts or {}
	local frame = scroller(UI.body)

	-- Its tab: the name in capitals, how many you changed on it beside it
	-- (or how many a search found there), orange while it is the one open.
	local b = make("TextButton", {
		AutoButtonColor = false, BackgroundTransparency = 1, BorderSizePixel = 0, Text = "",
		Size = UDim2.fromOffset(0, 36), AutomaticSize = Enum.AutomaticSize.X,
	})
	Kit.Order(UI.side, b)
	b.Parent = UI.side
	local inner = make("Frame", {
		BackgroundTransparency = 1, Size = UDim2.fromOffset(0, 36),
		AutomaticSize = Enum.AutomaticSize.X, Parent = b,
	})
	Kit.List(inner, 4, Enum.FillDirection.Horizontal).VerticalAlignment = Enum.VerticalAlignment.Center
	local label = make("TextLabel", {
		BackgroundTransparency = 1, Size = UDim2.fromOffset(0, 36), AutomaticSize = Enum.AutomaticSize.X,
		FontFace = CONDENSED, TextSize = 22, TextColor3 = C.dim, Text = string.upper(title),
		LayoutOrder = 1, Parent = inner,
	})
	local badge = make("TextLabel", {
		BackgroundTransparency = 1, Size = UDim2.fromOffset(0, 26), AutomaticSize = Enum.AutomaticSize.X,
		FontFace = CONDENSED, TextSize = 14, TextColor3 = C.accent, TextYAlignment = Enum.TextYAlignment.Top,
		Text = "", Visible = false, LayoutOrder = 2, Parent = inner,
	})
	local bar = make("Frame", {
		BackgroundColor3 = C.accent, BorderSizePixel = 0,
		AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 0, 1, 0),
		Size = UDim2.new(1, 0, 0, 2), Visible = false, Parent = b,
	})

	local pg = {
		id = id, title = title, blurb = blurb, group = build.group,
		frame = frame, button = b, label = label, badge = badge, bar = bar,
		rows = {}, changed = 0, matches = 0,
		advanced = opts.advanced, onShow = opts.onShow, uncounted = opts.uncounted,
	}
	Pages[id] = pg
	table.insert(PageList, pg)

	b.MouseEnter:Connect(function()
		if S.current ~= pg then label.TextColor3 = C.text end
	end)
	b.MouseLeave:Connect(function()
		if S.current ~= pg then label.TextColor3 = C.dim end
	end)
	b.Activated:Connect(function()
		selectPage(pg)
		-- A on a page's name, on a controller: into the page.
		if GuiService.SelectedObject == b and padEnter then task.delay(0.05, padEnter) end
	end)
	-- On a controller, moving onto a page's name opens it, the way a tab
	-- strip behaves; you never have to press A to see what is there.
	b.SelectionGained:Connect(function()
		if S.current ~= pg then selectPage(pg) end
	end)

	build.page, build.section = pg, nil
	return pg
end

local function section(name)
	local pg = build.page
	local holder = make("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 38) })
	Kit.Order(pg.frame, holder)
	holder.Parent = pg.frame
	local l = Kit.Label(holder, string.upper(name), C.faint, 15)
	l.FontFace = CONDENSED
	l.Position = UDim2.new(0, 26, 0, 14)
	l.Size = UDim2.new(1, -26, 0, 22)
	build.section = name
	if pg.built then table.insert(pg.built, holder) end
	pg.sections = pg.sections or {}
	table.insert(pg.sections, { name = name, holder = holder })
	return holder
end

-- A line of small print under a section, for what belongs to no one row.
local function note(text)
	local pg = build.page
	local l = Kit.Label(nil, text, C.faint, 12)
	l.Size = UDim2.new(1, 0, 0, 0)
	l.AutomaticSize = Enum.AutomaticSize.Y
	l.TextWrapped = true
	l.TextYAlignment = Enum.TextYAlignment.Top
	Kit.Pad(l, 6, 28, 8, 8)
	Kit.Order(pg.frame, l)
	l.Parent = pg.frame
	pg.notes = pg.notes or {}
	table.insert(pg.notes, { inst = l, section = build.section })
	return l
end

-- Re-points a controller's selection at the details pane, the way the mouse
-- does by hovering: every selectable control under `root`.
local function hook(r, root)
	root = root or r.slot
	local function wire(d)
		if d:IsA("GuiButton") or d:IsA("TextBox") then
			d.SelectionGained:Connect(function() inspect(r) end)
			if d:IsA("TextBox") then d.Focused:Connect(function() inspect(r) end) end
		end
	end
	wire(root)
	for _, d in ipairs(root:GetDescendants()) do wire(d) end
end

-- One row. spec: label, desc, slotW, cvar, needs, indent, mono, keywords,
-- kind; and any of extra / warn / facts / actions / isDefault / reset.
local function newRow(spec)
	local pg = build.page
	local r = spec
	r.page, r.section = pg, build.section
	-- Everyday (BASIC) or not; a page's own buttons and binds are everyday.
	-- The Changes page lists what you changed, wherever it lives.
	if pg.id == "changes" then
		r.advanced = false
	else
		r.advanced = spec.advanced == true or ADVANCED_PAGES[pg.id] == true
			or (r.cvar ~= nil and not BASIC[r.cvar])
	end

	local frame = make("Frame", {
		BackgroundColor3 = C.lit, BackgroundTransparency = 1, BorderSizePixel = 0,
		Size = UDim2.new(1, 0, 0, ROW_H),
	})
	-- The lit row: warm on the left, gone by the right.
	local warm = Instance.new("UIGradient")
	warm.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.7, 0.75), NumberSequenceKeypoint.new(1, 1),
	})
	warm.Parent = frame
	Kit.Order(pg.frame, frame)
	frame.Parent = pg.frame
	r.frame, r.home, r.order = frame, pg.frame, frame.LayoutOrder

	-- THE CHANGED DOT. A button: clicking it is the reset.
	local dot = make("TextButton", {
		AutoButtonColor = false, BackgroundTransparency = 1, Selectable = false,
		Text = "", Position = UDim2.fromOffset(4, 0), Size = UDim2.new(0, 18, 1, 0),
		Visible = false, Parent = frame,
	})
	local pip = make("Frame", {
		BackgroundColor3 = C.accent, BorderSizePixel = 0,
		AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(7, 7), Parent = dot,
	})
	Kit.Corner(pip, 4)
	dot.MouseEnter:Connect(function() Kit.Tween(pip, Kit.HOVER, { Size = UDim2.fromOffset(10, 10) }) end)
	dot.MouseLeave:Connect(function() Kit.Tween(pip, Kit.HOVER, { Size = UDim2.fromOffset(7, 7) }) end)
	dot.Activated:Connect(function() resetRow(r) end)
	r.dot = dot

	-- A setting that only matters while another is on sits indented under
	-- it, on a guide line, and greys out while that one is off.
	local indent = (r.needs or r.indent) and 16 or 0
	if indent > 0 then
		make("Frame", {
			BackgroundColor3 = C.line, BorderSizePixel = 0,
			AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 28, 0.5, 0),
			Size = UDim2.fromOffset(1, ROW_H - 8), Parent = frame,
		})
	end

	-- The name down the left in condensed capitals (a console name stays as
	-- it is typed); the value from the middle of the page.
	local slotW = r.slotW or SLOT_W
	local title = Kit.Label(frame, r.mono and r.label or string.upper(r.label), C.text, r.mono and 13 or 20)
	if r.mono then title.Font = Enum.Font.Code else title.FontFace = CONDENSED end
	title.Position = UDim2.fromOffset(26 + indent, 0)
	title.Size = UDim2.new(0.5, -(26 + indent + 12), 1, 0)
	title.TextTruncate = Enum.TextTruncate.AtEnd
	r.title = title

	local slot = make("Frame", {
		BackgroundTransparency = 1, Position = UDim2.new(0.5, 0, 0, 0),
		Size = UDim2.new(0, slotW, 1, 0), Parent = frame,
	})
	r.slot = slot

	frame.MouseEnter:Connect(function() inspect(r) end)

	table.insert(Rows, r)
	table.insert(pg.rows, r)
	if r.cvar and not pg.advanced and not CvarRow[r.cvar] then CvarRow[r.cvar] = r end
	return r, slot
end

local function cleanupLater(r, disconnect)
	r.cleanup = r.cleanup or {}
	table.insert(r.cleanup, disconnect)
end

-- A row over one cvar: knows its default, how to reset, and whether the
-- client may set it at all.
local function cvarRow(cvar, label, desc, slotW, opts)
	if Config.Values[cvar] == nil then
		warn(("[menusettings] no cvar %q -- row skipped"):format(cvar))
		return nil
	end
	opts = opts or {}
	local r, slot = newRow({
		label = label, desc = desc, cvar = cvar, slotW = slotW,
		needs = opts.needs, indent = opts.indent, keywords = opts.keywords,
		extra = opts.extra, warn = opts.warn, live = opts.live, range = opts.range,
		mono = opts.mono, noCount = opts.noCount, advanced = opts.advanced,
	})
	r.isDefault = function() return same(Config.Values[cvar], Config.GetDefault(cvar)) end
	r.reset = function() Config.Set(cvar, Config.GetDefault(cvar)) end
	if not settable(cvar) then
		r.lock = (bit32.band(Config.Flags[cvar] or 0, F.REPLICATED) ~= 0)
			and "Set by the server, not by you." or "Locked until the server turns on sv_cheats."
	end
	return r, slot
end

-- Config.Set, and on refusal the widget put back where the game really is.
local function write(r, value)
	local ok, why = Config.Set(r.cvar, value)
	if not ok then
		notify(tostring(why), C.warn)
		if r.sync then task.defer(r.sync, Config.Values[r.cvar]) end
	end
end

local function follow(r)
	cleanupLater(r, Config.OnChange(r.cvar, function(v) if r.sync then r.sync(v) end end))
	hook(r)
end

local function toggle(cvar, label, desc, opts)
	local r, slot = cvarRow(cvar, label, desc, nil, opts)
	if not r then return nil end
	r.sync = Kit.Toggle(slot, Config.Values[cvar], function(v) write(r, v) end)
	follow(r)
	return r
end

local function slider(cvar, label, desc, min, max, step, fmt, opts)
	opts = opts or {}
	opts.range = { min, max, fmt }
	local r, slot = cvarRow(cvar, label, desc, nil, opts)
	if not r then return nil end
	r.sync = Kit.Slider(slot, min, max, Config.Values[cvar], step, fmt,
		function(v) write(r, v) end, opts.parse)
	follow(r)
	return r
end

-- Options side by side when they fit, a cycler when they do not.
local function choice(cvar, label, desc, options, opts)
	local r, slot = cvarRow(cvar, label, desc, nil, opts)
	if not r then return nil end
	local index = 1
	for i, opt in ipairs(options) do
		if opt.value == Config.Values[cvar] then index = i break end
	end
	-- Segments are equal widths, so the longest label decides.
	local widest = 0
	for _, opt in ipairs(options) do
		widest = math.max(widest, textWidth(opt.label, 12, Enum.Font.GothamMedium))
	end
	local fits = #options <= 4 and (widest + 14) * #options + 6 <= SLOT_W
	local widget = fits and Kit.Segmented or Kit.Cycle
	r.sync = widget(slot, options, index, function(v) write(r, v) end)
	r.options = options
	follow(r)
	return r
end

local function swatches(cvar, label, desc, presets, opts)
	local r, slot = cvarRow(cvar, label, desc, nil, opts)
	if not r then return nil end
	local _, mark = Kit.Swatches(slot, presets, function(colour) write(r, colour) end)
	mark(Config.Values[cvar])
	r.sync = mark
	follow(r)
	return r
end

-- R, G and B as three sliders over ONE Color3 cvar, each rebuilt from the
-- CURRENT colour when it moves, so a console set between two drags is not
-- quietly undone by the next.
local function channels(cvar, opts)
	if Config.Values[cvar] == nil then return end
	local writing = false
	local setters = {}
	for i, name in ipairs({ "Red", "Green", "Blue" }) do
		local r, slot = cvarRow(cvar, name, ("The %s part of the colour, 0 to 255. The swatches above set all three at once."):format(name:lower()),
			nil, { indent = true, noCount = true, needs = opts and opts.needs, advanced = true })
		r.isDefault = function()
			return Kit.ColourBytes(Config.Values[cvar])[i] == Kit.ColourBytes(Config.GetDefault(cvar))[i]
		end
		r.reset = function()
			Config.Set(cvar, Kit.WithChannel(Config.Values[cvar], i, Kit.ColourBytes(Config.GetDefault(cvar))[i]))
		end
		local function byteNow() return Kit.ColourBytes(Config.Values[cvar])[i] end
		local function byteDefault() return Kit.ColourBytes(Config.GetDefault(cvar))[i] end
		r.facts = function()
			return {
				{ "Console", cvar .. " (" .. name:lower() .. ")" },
				{ "Now", tostring(byteNow()) },
				{ "Default", tostring(byteDefault()) },
				{ "Range", "0 to 255" },
			}
		end
		r.actions = function()
			if byteNow() == byteDefault() then return {} end
			return { { "Reset to " .. byteDefault(), resetRow } }
		end
		r.valueText = function() return tostring(byteNow()) end
		setters[i] = Kit.Slider(slot, 0, 255, Kit.ColourBytes(Config.Values[cvar])[i], 1, int, function(v)
			-- Latched across the write: Config.Set fires OnChange at once, and
			-- the handler below would push this slider back mid-drag.
			writing = true
			local ok, why = Config.Set(cvar, Kit.WithChannel(Config.Values[cvar], i, v))
			writing = false
			if not ok then notify(tostring(why), C.warn) end
		end)
		hook(r)
	end
	Config.OnChange(cvar, function(value)
		if writing then return end
		local bytes = Kit.ColourBytes(value)
		for i = 1, 3 do setters[i](bytes[i]) end
	end)
end

-- A typed value that is not one cvar: a converter, a code to paste.
local function field(label, desc, placeholder, onCommit, opts)
	opts = opts or {}
	local r, slot = newRow({ label = label, desc = desc, keywords = opts.keywords, extra = opts.extra })
	local box = Kit.Field(slot, "", onCommit, {
		width = SLOT_W, placeholder = placeholder, mono = opts.mono, align = Enum.TextXAlignment.Left,
	})
	r.box = box
	hook(r)
	return r
end

-- A server cvar, shown as what it is: a value you can read and not change.
local function readonly(cvar, label, desc)
	if Config.Values[cvar] == nil then return nil end
	local r, slot = newRow({ label = label, desc = desc, cvar = cvar, slotW = 150 })
	r.lock = "Set by the server. Shown so you can see it; only the server can change it."
	local pill = Kit.Label(slot, "", C.dim, 18)
	pill.FontFace = CONDENSED
	pill.AnchorPoint = Vector2.new(0, 0.5)
	pill.Position = UDim2.new(0, 0, 0.5, 0)
	pill.Size = UDim2.fromOffset(0, 22)
	pill.AutomaticSize = Enum.AutomaticSize.X
	r.sync = function(v) pill.Text = "server: " .. show(v) end
	r.sync(Config.Values[cvar])
	cleanupLater(r, Config.OnChange(cvar, r.sync))
	return r
end

--=====================================================================
-- KEY BIND ROWS
--=====================================================================
-- Each key is a chip: click one to take that key off (and only that one --
-- the old row could only clear every key at once), click + to add another.
-- Binding a key that another action had moves it, as `bind` always has; the
-- footer says so, and says when that leaves the other action with no key.

local KEYCAP = {
	mouse1 = "Mouse 1", mouse2 = "Mouse 2", mouse3 = "Mouse 3", mouse4 = "Mouse 4", mouse5 = "Mouse 5",
	mwheelup = "Wheel up", mwheeldown = "Wheel down",
	space = "Space", shift = "Shift", ctrl = "Ctrl", alt = "Alt", tab = "Tab", enter = "Enter",
	backspace = "Backspace", escape = "Esc", capslock = "Caps",
}

local function keycap(k)
	if Input and Input.IsPadKey and Input.IsPadKey(k) then return Input.DisplayKey(k), true end
	local named = KEYCAP[k]
	if named then return named, false end
	if #k <= 3 then return string.upper(k), false end
	return k:sub(1, 1):upper() .. k:sub(2), false
end

-- Keyboard and mouse first, then the controller's.
local function sortedKeys(keys)
	local board, pad = {}, {}
	for _, key in ipairs(keys) do
		local _, isPad = keycap(key)
		table.insert(isPad and pad or board, key)
	end
	for _, key in ipairs(pad) do table.insert(board, key) end
	return board
end

local function keyList(keys)
	if #keys == 0 then return "none" end
	local out = {}
	for _, key in ipairs(sortedKeys(keys)) do table.insert(out, (keycap(key))) end
	return table.concat(out, ", ")
end

local bindLabels = {}   -- [command] = its row's name, for "moved from Jump"
local bindRows = {}

local function sameKeys(a, b)
	if #a ~= #b then return false end
	local have = {}
	for _, key in ipairs(a) do have[key] = true end
	for _, key in ipairs(b) do if not have[key] then return false end end
	return true
end

local BIND_SLOT_W = 268

local function bindRow(entry)
	local driving = entry.set == "vehicle"
	local r, slot = newRow({
		label = entry.label, slotW = BIND_SLOT_W, command = entry.command, kind = "bind",
		desc = "Click a key to take it off, or + to add another: then press any key, mouse button or controller button. Esc cancels."
			.. (driving and " Only while you drive, so these can share keys with walking." or ""),
	})
	bindLabels[entry.command] = entry.label

	local holder = make("Frame", { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Parent = slot })
	local layout = Kit.List(holder, 4, Enum.FillDirection.Horizontal)
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Left
	layout.VerticalAlignment = Enum.VerticalAlignment.Center

	-- (Your own binds: a game mode's d-pad over them is not yours to change.)
	local function keysNow() return Input.GetKeysFor(entry.command, true) end

	r.isDefault = function() return sameKeys(keysNow(), Input.DefaultKeysFor(entry.command)) end
	r.reset = function() Input.ResetBind(entry.command) end
	r.valueText = function() return keyList(keysNow()) end
	r.defaultText = function() return keyList(Input.DefaultKeysFor(entry.command)) end
	r.search = function() return keyList(keysNow()):lower() end
	r.facts = function()
		return {
			{ "Command", entry.command },
			{ "Keys", keyList(keysNow()) },
			{ "Default", keyList(Input.DefaultKeysFor(entry.command)) },
		}
	end
	r.actions = function()
		local list = {}
		if not r.isDefault() then
			table.insert(list, { "Reset to " .. keyList(Input.DefaultKeysFor(entry.command)), resetRow })
		end
		if #keysNow() > 0 then
			table.insert(list, { "Take every key off", function() Input.ClearBind(entry.command) end })
		end
		return list
	end

	local function chip(text, isPad)
		local b = make("TextButton", {
			AutoButtonColor = false, BorderSizePixel = 0,
			BackgroundColor3 = C.raised, BackgroundTransparency = isPad and 0.6 or 0.15,
			Size = UDim2.fromOffset(0, 26), AutomaticSize = Enum.AutomaticSize.X,
			Font = isPad and Enum.Font.GothamMedium or Enum.Font.Code, TextSize = 12,
			TextColor3 = isPad and C.dim or C.text, Text = text, Parent = holder,
		})
		Kit.Corner(b, isPad and 13 or 2)
		Kit.Pad(b, 0, 9, 9, 0)
		local stroke = Kit.Stroke(b, C.line, 1, 0.3)
		return b, stroke
	end

	local function capture(plus)
		if S.capturing then return end
		if os.clock() < S.captureQuietUntil then return end
		S.capturing = entry.command
		plus.Text = "press a key..."
		plus.TextColor3 = C.warn
		local padSelected = GuiService.SelectedObject == plus

		task.spawn(function()
			-- CaptureNextInput goes modal on its own and returns nil on Escape
			-- or timeout -- the cancel path. Ten seconds, so a player who
			-- wandered off does not leave the game input-dead.
			local key = Input.CaptureNextInput(10)
			S.capturing = nil
			S.captureQuietUntil = os.clock() + 0.3

			if key then
				local before = Input.GetBind(key, entry.set)
				local ok, why = Input.BindByHand(key, entry.command)
				if not ok then
					notify(tostring(why), C.warn)
				elseif before == entry.command then
					notify(("%s was already on %s."):format((keycap(key)), entry.label))
				elseif before then
					local other = bindLabels[before] or before
					local left = #Input.GetKeysFor(before, true) == 0
					notify(("%s moved from %s to %s.%s"):format((keycap(key)), other, entry.label,
						left and (" " .. other .. " has no key now.") or ""), left and C.warn or nil)
				end
			end
			r.paint()
			refreshSoon()
			if padSelected and S.open and r.plus then GuiService.SelectedObject = r.plus end
		end)
	end

	function r.paint()
		-- Left alone mid-capture, or the prompt is overwritten by a refresh
		-- that some other row's rebind set off.
		if S.capturing == entry.command then return end
		for _, child in ipairs(holder:GetChildren()) do
			if child:IsA("GuiObject") then child:Destroy() end
		end

		local keys = sortedKeys(keysNow())
		if #keys == 0 then
			local none = Kit.Label(holder, "NO KEY", C.faint, 18)
			none.FontFace = CONDENSED
			none.Size = UDim2.fromOffset(60, 26)
			none.LayoutOrder = 0
		end
		for i, key in ipairs(keys) do
			local text, isPad = keycap(key)
			local b, stroke = chip(text, isPad)
			b.LayoutOrder = i
			if isPad and ButtonIcons.Picture(key) then ButtonIcons.Write(b, ButtonIcons.Mark(key)) end
			b.MouseEnter:Connect(function()
				Kit.Tween(stroke, Kit.HOVER, { Color = C.danger, Transparency = 0 })
				Kit.Tween(b, Kit.HOVER, { TextColor3 = C.danger })
			end)
			b.MouseLeave:Connect(function()
				Kit.Tween(stroke, Kit.HOVER, { Color = C.line, Transparency = 0.3 })
				Kit.Tween(b, Kit.HOVER, { TextColor3 = isPad and C.dim or C.text })
			end)
			b.Activated:Connect(function()
				if S.capturing then return end
				local padSelected = GuiService.SelectedObject == b
				Input.Unbind(key, entry.set)
				notify(("%s is off %s."):format(text, entry.label))
				r.paint()
				refreshSoon()
				if padSelected and r.plus then GuiService.SelectedObject = r.plus end
			end)
			b.SelectionGained:Connect(function() inspect(r) end)
		end

		local plus = chip("+", false)
		plus.LayoutOrder = 100
		plus.TextColor3 = C.accent
		plus.Font = Enum.Font.GothamBold
		plus.Activated:Connect(function() capture(plus) end)
		plus.SelectionGained:Connect(function() inspect(r) end)
		r.plus = plus
	end

	r.paint()
	table.insert(bindRows, r)
	return r
end

--=====================================================================
-- LIVE READOUTS
--=====================================================================

-- Sensitivity as what it does: the engine turns your view `sensitivity x
-- m_yaw` degrees per mouse step, which is the number to carry between games.
local function turnReadout()
	local deg = (Config.Values.sensitivity or 0.2) * (Config.Values.m_yaw or 1)
	if deg <= 0 then return "This turns not at all." end
	local steps = 360 / deg
	return ("%.3f° per mouse step\n%s steps for a full turn\nabout %.1f cm a turn at 800 DPI\nsame as CS / Source sensitivity %.2f")
		:format(deg, commas(steps), steps / 800 * 2.54, deg / 0.022)
end

-- Roblox measures field of view top to bottom; most shooters quote it side
-- to side, at 4:3. Both, on the screen you have.
local function fovReadout()
	local cam = workspace.CurrentCamera
	local size = cam and cam.ViewportSize or Vector2.new(16, 9)
	local aspect = size.X / math.max(size.Y, 1)
	local v = math.rad(Config.Values.fov or 80)
	local h = math.deg(2 * math.atan(math.tan(v / 2) * aspect))
	return ("%d° top to bottom\n%d° side to side here (%.2f:1)\nCS's 90 (at 4:3) is 74 here")
		:format(Config.Values.fov or 80, math.floor(h + 0.5), aspect)
end

local function netReadout()
	local ms = math.floor((Config.Values.cl_interp or 0) * 1000 + 0.5)
	local lines = { ("Other players are drawn %d ms in the past."):format(ms) }
	local ok, ping = pcall(function() return Players.LocalPlayer:GetNetworkPing() end)
	if ok and type(ping) == "number" then
		table.insert(lines, ("Delay to the server now: %d ms."):format(math.floor(ping * 1000 + 0.5)))
	end
	return table.concat(lines, "\n")
end

local CROSS_KEYS = {
	"cl_crosshairsize", "cl_crosshairgap", "cl_crosshairthickness", "cl_crosshairdot",
	"cl_crosshair_drawoutline", "cl_dynamiccrosshair", "cl_crosshaircolor", "cl_crosshairalpha",
}
local CROSS_ALLOWED = {}
for _, key in ipairs(CROSS_KEYS) do CROSS_ALLOWED[key] = true end

local function crosshairCode()
	local parts = {}
	for _, key in ipairs(CROSS_KEYS) do
		if Config.Values[key] ~= nil then
			table.insert(parts, key .. " " .. consoleValue(Config.Values[key]))
		end
	end
	return table.concat(parts, "; ")
end

-- A pasted code: console lines, but only the crosshair's own cvars. Anything
-- else in it is reported, not run -- a code from a stranger must not be able
-- to rebind your keys.
local function applyCrosshairCode(text)
	local applied, skipped = 0, {}
	for part in string.gmatch(text, "[^;\n]+") do
		local key, rest = part:match("^%s*([%w_]+)%s+(.-)%s*$")
		if key and CROSS_ALLOWED[key] then
			if Config.Set(key, rest) then applied += 1 else table.insert(skipped, key) end
		elseif key then
			table.insert(skipped, key)
		end
	end
	return applied, skipped
end

--=====================================================================
-- THE PAGES
--=====================================================================

----------------------------------------------------------------- PLAY
group("Play")

newPage("mouse", "Mouse", "How the mouse turns your view. The numbers on the right show what your sensitivity means in turns, and in another game's terms.")
section("Aim")
slider("sensitivity", "Sensitivity",
	"How far the view turns for each step of the mouse. The engine reads raw, unaccelerated movement: there is no Windows acceleration to turn off.",
	0.02, 1.5, 0.005, function(v) return string.format("%.3f", v) end,
	{ extra = turnReadout, keywords = "sens dpi cm 360 aim speed" })
field("Match a CS / Source sensitivity",
	"Type the sensitivity you use in Counter-Strike, Half-Life 2 or any Source game and press Enter: this one is set to turn exactly as far per mouse step. Apex Legends uses the same scale.",
	"your CS value, then Enter",
	function(text)
		local n = tonumber((text:gsub("%s", "")))
		if not n or n <= 0 then
			if text ~= "" then notify("That is not a sensitivity: type a number like 1.8.", C.warn) end
			return ""
		end
		local value = n * 0.022 / math.max(Config.Values.m_yaw or 1, 1e-3)
		Config.Set("sensitivity", value)
		notify(("Sensitivity %s: the same turn as CS %s."):format(trimNumber(value), trimNumber(n)), C.good)
		return ""
	end,
	{ keywords = "cs csgo cs2 source convert import apex", extra = turnReadout })
slider("m_yaw", "Horizontal multiplier", "Scales left and right only. Leave it at 1 unless you want the two axes to differ.",
	0.25, 3, 0.05, times)
slider("m_pitch", "Vertical multiplier", "Scales up and down only.", 0.25, 3, 0.05, times)
section("Behaviour")
toggle("m_invert", "Reverse mouse", "Pushing the mouse forward looks down.", { keywords = "invert y" })
toggle("m_filter", "Mouse filter", "Averages each movement with the one before. Smoother, and half a frame later.", { keywords = "smoothing" })

newPage("keys", "Keys", "What each key does. Every action can have several keys, keyboard and controller alike.")
section("How keys behave")
toggle("cl_shiftsprint", "Shift sprints",
	"On: Shift sprints and Alt walks slowly. Off: Shift walks and Alt sprints, as in CS. Moves the keys below.",
	{ keywords = "walk run sneak alt" })
toggle("mv_sprintKeyToggle", "Press to sprint", "Press once to sprint; stopping ends it. Off: hold the key.", { keywords = "toggle hold" })
toggle("mv_walkKeyToggle", "Press to slow walk", "Press once to walk slowly, again to stop. Off: hold the key.", { keywords = "toggle sneak hold" })
toggle("mv_crouchStance", "Crouch key changes stance", "On: tap it to crouch or stand, hold it to go prone, as on a controller. Off: it only crouches, and prone needs a key of its own.", { keywords = "duck prone stance circle hold tap" })
toggle("mv_crouchHold", "Hold to crouch", "With the one above off. On: crouched while the key is held. Off: press to crouch and press again to stand.", { keywords = "duck toggle" })
if Input then
	local current = nil
	local function bindSection(order)
		if order >= 22 then return "Driving -- only while you drive" end
		if order >= 16 then return "Interface" end
		if order >= 13 then return "Weapons" end
		if order >= 10 then return "Combat" end
		return "Movement"
	end
	for _, entry in ipairs(Input.GetBindingList()) do
		local name = bindSection(entry.order)
		if name ~= current then
			section(name)
			current = name
		end
		bindRow(entry)
	end
	-- Batched: Reset everything fires this once per key, and repainting
	-- every row each time is thousands of chips for nothing.
	local queued = false
	local function repaint()
		if queued then return end
		queued = true
		task.defer(function()
			queued = false
			for _, r in ipairs(bindRows) do r.paint() end
			refreshSoon()
		end)
	end
	Input.BindingChanged.Event:Connect(repaint)
	-- (Another pad's buttons, or joy_glyphs.)
	Config.OnChange("joy_glyphs", repaint)
else
	note("The Input module was not found, so key binds cannot be shown.")
end

newPage("controller", "Controller", "The sticks, aim assist and rumble. A controller's buttons are binds, on the Keys page beside the keyboard's.")
section("Look")
toggle("joy_enable", "Use a controller", "Off: the sticks do nothing, so a controller left plugged in cannot drift your view.", { keywords = "gamepad pad joystick" })
local JOY = "joy_enable"
slider("joy_lookspeed", "Look speed", "Degrees a second with the stick pushed all the way over.", 60, 600, 5, int, { needs = JOY })
slider("joy_pitchscale", "Vertical speed", "Up and down, as a share of left and right.", 0.3, 1.5, 0.05, times, { needs = JOY })
slider("joy_response_look", "Response curve", "1 is linear. Higher keeps more of the stick's travel for small corrections.", 1, 4, 0.1, two, { needs = JOY })
slider("joy_lookaccel", "Turn boost", "Held at the edge a moment, turning speeds up by this much more.", 0, 3, 0.1, two, { needs = JOY })
toggle("joy_invert", "Invert vertical look", "Pushing up looks down.", { needs = JOY })
section("Sticks")
slider("joy_deadzone_move", "Move deadzone", "How far the left stick must go before you move. Raise it if you drift when not touching it.", 0, 0.5, 0.01, pct, { needs = JOY, parse = parsePct })
slider("joy_deadzone_look", "Look deadzone", "The same for the right stick.", 0, 0.5, 0.01, pct, { needs = JOY, parse = parsePct })
toggle("joy_sprintToggle", "Click to sprint", "A click of the left stick sprints until you stop. Off: hold it in.", { needs = JOY })
section("Aim assist")
local function serverAssist()
	if Config.Values.sv_aimassist == false then return "This server has aim assist turned off, whatever these say." end
	return nil
end
toggle("joy_aimassist", "Aim assist", "Controller only. Slows your look over a target and follows it while you steer.", { warn = serverAssist })
slider("joy_aimassist_strength", "Tracking", "How much of a target's movement your view follows while you move or look.", 0, 1, 0.05, pct, { needs = "joy_aimassist", warn = serverAssist, parse = parsePct })
slider("joy_aimassist_slowdown", "Slowdown", "How much your look slows with the crosshair on a target.", 0, 0.9, 0.05, pct, { needs = "joy_aimassist", warn = serverAssist, parse = parsePct })
toggle("joy_aimassist_snap", "Snap when aiming", "Aiming down sights with a target near the crosshair turns onto it.", { needs = "joy_aimassist", warn = serverAssist })
section("Feel")
slider("joy_vibration", "Vibration", "Rumble when you fire and when you are hit. 0 turns it off.", 0, 1, 0.05, pct, { parse = parsePct, keywords = "rumble haptics" })
choice("joy_glyphs", "Button names", "Whose buttons prompts show. They follow whatever you touched last, keyboard or controller.", {
	{ label = "Automatic", value = 0 },
	{ label = "Xbox", value = 1 },
	{ label = "PlayStation", value = 2 },
}, { keywords = "glyphs icons prompts" })
do
	-- The layout it comes with, a few buttons a line.
	local lines = {
		{ "buttonr2", "fire", "buttonl2", "aim", "buttonr1", "grenade", "buttonl1", "hotbar wheel" },
		{ "buttona", "jump", "buttonb", "crouch; held: prone", "buttonx", "reload, inspect; held: use", "buttony", "switch weapon" },
		{ "buttonl3", "sprint", "buttonr3", "melee", "buttonselect", "this menu" },
		{ "dpadup", "scores", "dpaddown", "drop", "dpadright", "third person", "dpadleft", "free" },
	}
	note("The layout it comes with:")
	for _, line in ipairs(lines) do
		local l = note("")
		l.AutomaticSize, l.TextWrapped, l.TextYAlignment = Enum.AutomaticSize.None, false, Enum.TextYAlignment.Center
		l.Size = UDim2.new(1, 0, 0, 40)
		local words = {}
		for i = 1, #line, 2 do table.insert(words, ButtonIcons.Mark(line[i]) .. "  " .. line[i + 1]) end
		local function paint() ButtonIcons.Write(l, table.concat(words, "        ")) end
		paint()
		if Input and Input.DeviceChanged then Input.DeviceChanged:Connect(paint) end
	end
end

newPage("touch", "Touch", "The on-screen controls on a phone or tablet: a stick for your left thumb, drag to look, buttons for the rest.")
section("Controls")
choice("cl_touch", "Touch controls", "Automatic: shown on a touch screen while you play by touch (a keyboard, mouse or controller hides them). Always: on any screen, to try them out.", {
	{ label = "Off", value = 0 },
	{ label = "Automatic", value = 1 },
	{ label = "Always", value = 2 },
}, { keywords = "mobile phone tablet ipad iphone android touchscreen" })
section("Look")
slider("cl_touch_sens", "Look speed", "How far the view turns for each bit you drag. Through a scope a drag turns as far on screen as it would without.", 0.05, 1.5, 0.01, two, { keywords = "sensitivity mobile" })
toggle("cl_touch_aimassist", "Aim assist", "Slows your look over a target and follows it while you steer, as on a controller.", { warn = serverAssist })
section("Layout")
slider("cl_touch_scale", "Button size", "Bigger for big thumbs, smaller to see more.", 0.6, 1.5, 0.05, times)
slider("cl_touch_opacity", "Button opacity", "How solid the buttons are drawn.", 0.1, 1, 0.05, pct, { parse = parsePct })
toggle("cl_touch_lefty", "Left-handed", "The stick on the right and the buttons on the left.")
toggle("cl_touch_leftfire", "Second fire button", "A fire button on the left too, above the stick, so you can shoot with one thumb and look with the other.")
section("Moving")
toggle("cl_touch_autosprint", "Push to sprint", "Push the stick on past its ring, forwards, and you sprint until you stop.")
note("Fire is the big button; drag from it to look while you fire. Aim is a tap in and a tap out. Crouch: tap, or hold to go prone. Use comes up when there is something to use: hold it. Tap a hotbar slot to take it up.")

newPage("gameplay", "Gameplay", "How the game responds to you: weapons, using things, and how movement feels.")
section("Weapons")
toggle("wp_autoReloadOnEmpty", "Reload when empty", "Reloads on its own when the magazine runs out. Off, as in CS: an empty gun clicks until you press reload.", { keywords = "auto reload" })
slider("wp_trigger_buffer", "Early click grace", "Click a semi-automatic just before it's ready to fire again and the click isn't lost: it fires the moment it can. How early still counts; 0 ms turns it off.", 0, 0.3, 0.01,
	function(v) return string.format("%d ms", math.floor(v * 1000 + 0.5)) end,
	{ keywords = "semi auto spam click buffer coyote fire rate trigger",
	  parse = function(text) local n = tonumber((text:gsub("[ms%s]", ""))) return n and (n > 1 and n / 1000 or n) end })
choice("cl_scope_hold", "Scope", "Hold: zoomed in only while you hold alt fire. Toggle: each press zooms in a step, and past the last, out.", {
	{ label = "Hold", value = true },
	{ label = "Toggle", value = false },
}, { keywords = "zoom aim ads sniper scope hold toggle alt fire" })
choice("cl_ads_hold", "Aim down sights", "Hold: aimed down the sights while you hold alt fire. Toggle: each press goes in, or back out. For guns that aim (a game mode like Zombies makes every gun aim).", {
	{ label = "Hold", value = true },
	{ label = "Toggle", value = false },
}, { keywords = "ads aim iron sights hold toggle alt fire" })
section("Using things")
toggle("cl_useLos", "Must see it to use it", "You can only use what you can see, rather than reaching through the wall it is behind.", { keywords = "line of sight use" })
slider("cl_use_hold", "Hold to use", "Seconds the use key is held to pick something up, buy it or open it, a bar filling under the prompt. 0 uses it on the press. Some things set their own (a wall buy), and a controller's reload button always needs a short hold.", 0, 1.5, 0.05, two, { keywords = "use hold pickup interact press" })
slider("cl_useSlack", "Aim forgiveness", "Studs of slack around a thing's own size. Higher is easier to point at, and quicker to grab the wrong one of two side by side.", 0, 5, 0.1, two, { keywords = "use reach" })
section("Movement")
toggle("cl_smoothstairs", "Smooth stairs", "Your view eases up steps instead of jumping a step at a time.", { keywords = "steps camera" })

newPage("driving", "Driving", "The camera and mouse while you drive. Driving keys are on the Keys page.")
section("Mouse")
slider("cl_vehicle_sensitivity", "Mouse sensitivity", "Times your usual sensitivity, while driving: a chase camera sweeps a wider arc for the same hand movement than aiming does.", 0.1, 2, 0.05, times)
toggle("cl_vehicle_freelook", "Free look", "The mouse swings the camera around the car. Off: it stays behind.")
slider("cl_vehicle_camautocenter", "Recentre after", "Seconds without touching the mouse before the camera swings back behind the car. Off leaves it where you put it.", 0, 6, 0.2,
	function(v) return v <= 0 and "off" or string.format("%.1f s", v) end)
slider("cl_vehicle_camautorate", "Recentre speed", "How quickly it swings back once it starts.", 0.5, 10, 0.1, two, { needs = "cl_vehicle_camautocenter" })
section("Camera")
slider("cl_vehicle_camdist", "Distance", "Studs behind the car.", 8, 32, 0.5, two)
slider("cl_vehicle_camheight", "Height", "Studs above it.", 1, 12, 0.2, two)
slider("cl_vehicle_campitch", "Pitch", "Degrees. Negative looks down at the car.", -35, 10, 1, degs)
slider("cl_vehicle_camlag", "Stiffness", "Higher follows the car more tightly; lower lets it swing.", 1, 20, 0.5, two)
slider("cl_vehicle_camfovgain", "Speed widens the view", "Degrees of extra field of view at the car's top speed.", 0, 40, 1, degs)
toggle("cl_vehicle_crosshair", "Crosshair while driving", "Off by default: there is nothing to aim at the wheel.")

----------------------------------------------------------------- VIEW
group("View")

newPage("camera", "Camera", "Field of view, what you see of yourself, view bob, the third-person camera, and the game behind this menu.")
section("Field of view")
slider("fov", "Field of view", "How much of the world fits on screen. Wider shows more and makes everything smaller.", 60, 120, 1, degs,
	{ extra = fovReadout, keywords = "fov zoom wide" })
slider("cl_sprintFov", "Sprint widens the view", "Degrees added to the field of view at full sprint. 0 keeps it fixed.", 0, 15, 1, degs)
slider("cl_rollangle", "Lean when strafing", "Degrees the view tilts at full strafe speed. 0 keeps it level.", 0, 3, 0.25, two, { keywords = "roll tilt" })
section("First person")
choice("cl_showViewmodelMode", "Your weapon", "Its first-person model, nothing at all, or the one in your body's hands.", {
	{ label = "Shown", value = 0 },
	{ label = "Hidden", value = 1 },
	{ label = "World", value = 2 },
}, { keywords = "viewmodel gun hands" })
choice("avi_firstperson", "Your body", "How much of yourself you see looking down. Arms show while your hands are empty; a weapon on screen brings its own.", {
	{ label = "Legs", value = 1 },
	{ label = "Legs and arms", value = 2 },
	{ label = "Arms", value = 3 },
	{ label = "Nothing", value = 0 },
}, { keywords = "legs arms body" })
toggle("vp_lockPitch", "Keep arms level", "Your weapon stays level on screen instead of tilting as you look up and down.", { keywords = "viewmodel pitch" })
slider("viewmodel_offset_x", "Weapon left / right", "Moves your first-person weapon sideways on screen. Negative is left.", -1.5, 1.5, 0.05, two, { keywords = "viewmodel offset position" })
slider("viewmodel_offset_y", "Weapon up / down", "Moves it up and down. More negative sits it lower.", -3, 0, 0.05, two, { keywords = "viewmodel offset position" })
slider("viewmodel_offset_z", "Weapon near / far", "Moves it toward or away from you.", -1.5, 1.5, 0.05, two, { keywords = "viewmodel offset position" })
section("View bob")
toggle("cl_bobEnabled", "Bob as you move", "The weapon, and the view, move with your steps.")
choice("cl_bobStyle", "Style", "Modern: like a real head and hands, in step with your feet. Source: the HL2 and CS:GO weapon bob.", {
	{ label = "Modern", value = 1 },
	{ label = "Source", value = 0 },
}, { needs = "cl_bobEnabled", keywords = "bob modern source" })
slider("cl_bob_amount", "Weapon bob", "How much the weapon moves with your steps (modern).", 0, 2, 0.05, times, { needs = "cl_bobEnabled", keywords = "bob weapon viewmodel" })
toggle("cl_bobCamera", "Bob the camera too", "The view goes with each foot you put down and drops on landings (modern), or bobs as in GoldSrc (Source).", { needs = "cl_bobEnabled", keywords = "bob camera head" })
slider("cl_bob_camera_amount", "Camera bob", "How much (modern). Lower it if the motion bothers you.", 0, 2, 0.05, times, { needs = "cl_bobCamera", keywords = "bob camera head motion sickness" })
slider("cl_bob_movepose", "Lower while moving", "How much lower and closer in you carry the gun as you move, up again as you stop (modern).", 0, 2, 0.05, times, { needs = "cl_bobEnabled", keywords = "weapon move lower carry run pose viewmodel" })
slider("cl_bob_sprintpose", "Sprint pose", "How far the gun tucks aside while you sprint (modern).", 0, 1.5, 0.05, times, { needs = "cl_bobEnabled", keywords = "sprint pose weapon" })
slider("cl_bob_tilt", "Lean into strafes", "How far the weapon tilts as you move sideways (modern).", 0, 2, 0.05, times, { needs = "cl_bobEnabled", keywords = "tilt strafe weapon" })
slider("cl_bob_idle", "Breathing", "How much you see yourself breathe, standing still; more after a sprint (modern).", 0, 2, 0.05, times, { needs = "cl_bobEnabled", keywords = "idle breathing sway" })
toggle("cl_bob_sync", "In step with your legs", "Each dip as your body's own foot comes down (modern). Off: a fixed pace by speed.", { needs = "cl_bobEnabled", keywords = "bob sync stride pace animation" })
slider("cl_bob_rate", "Stride pace", "Quicker or slower steps than the legs (modern).", 0.5, 1.5, 0.05, times, { needs = "cl_bobEnabled", keywords = "bob rate pace stride speed" })
slider("cl_bobamt_vert", "Up and down (Source)", "How far it bobs vertically, Source style.", 0, 8, 0.1, two, { needs = "cl_bobEnabled" })
slider("cl_bobamt_lat", "Side to side (Source)", "How far it bobs sideways, Source style.", 0, 8, 0.1, two, { needs = "cl_bobEnabled" })
slider("avi_fadeoutdist", "Fade out arms nearer than", "First person, with empty hands: your own arms, and what is on them or in your hand, start to fade this near the camera (studs), and are gone at two fifths of it. Walking and running they are 1.1 or more away. 0: never by how near they are.", 0, 3, 0.05, two, { keywords = "fade distance arm close camera avatar transparent" })
toggle("avi_nearview", "See through what is too close", "Your own body goes see-through right at the camera in third person, and the arms on your weapon in first. Off: they stay solid.", { keywords = "transparent arm camera clip sleeve near" })
slider("avi_fadeoutdist_third", "Fade out body nearer than", "Third person: whatever of you is nearer the camera than this (studs) starts to fade.", 0, 10, 0.25, two, { needs = "avi_nearview", keywords = "fade distance body close camera avatar transparent third person" })
section("Third person")
toggle("cl_camera_zoom_wheel", "Scroll to zoom", "In modes that allow it, the mouse wheel takes the camera out of your eyes and back in. Off: the wheel changes weapon there too.", { keywords = "zoom wheel scroll camera third person" })
toggle("cl_camera_free", "Free camera zoomed out", "In modes that allow it, the zoomed out camera goes round you as Roblox's does: hold the right mouse button to turn it, Ctrl to lock it behind you and let it go. Off: always behind you.", { keywords = "camera free lock shift lock orbit pan third person ctrl" })
toggle("cl_camera_turn", "Turn to the mouse", "With the free camera, your character turns to the mouse as you shoot or swing. Off: you stay facing the way you walk, and what you do still goes to the mouse.", { needs = "cl_camera_free", keywords = "look at mouse cursor face turn rotate third person" })
toggle("avi_facevelocity", "Face the way you move", "With the free camera, your body is turned the way you are really going: gliding over ice, hopping round a corner, down a slide. Off: the way you press. How you move is the same either way.", { needs = "cl_camera_free", keywords = "body turn rotate velocity direction orientation face avatar third person" })
toggle("cl_camera_zoom_stick", "Right stick press zooms", "In modes that allow it, pressing the right stick in (R3) goes round the camera's zoom levels, as Roblox's own does. Off: it is the quick melee there too.", { keywords = "zoom r3 controller gamepad stick camera melee knife" })
slider("cl_camera_zoom_speed", "Zoom speed", "How far each notch of the wheel goes.", 0.25, 3, 0.05, times, { needs = "cl_camera_zoom_wheel", keywords = "zoom wheel scroll camera" })
toggle("cl_camera_zoom_rush", "Zoom rush", "The view opens as the camera flies out and closes as it dives in. Turn it off if the motion bothers you.", { keywords = "zoom fov motion sickness" })
toggle("cl_thirdperson_collide", "Camera stops at walls", "The camera pulls in rather than going through what is behind you.")
toggle("avi_seethrough", "See through yourself", "Your body goes see-through while it is in the way: the camera pulled in close, or you standing between the camera and what you aim at.", { keywords = "transparent fade" })
slider("avi_seethrough_amount", "How see-through", "0 is solid, 100% is gone.", 0, 1, 0.05, pct, { needs = "avi_seethrough", parse = parsePct })
slider("avi_seethrough_inside", "With the camera inside you", "How see-through you are while a wall behind you has pushed the camera inside your body. This one works with the setting above off too.", 0, 1, 0.05, pct, { parse = parsePct })
slider("avi_seethrough_dist", "Fade when closer than", "Studs between the camera and you at which you start to fade.", 0, 15, 0.5, function(v) return trimNumber(v) .. " studs" end, { needs = "avi_seethrough" })
section("Behind this menu")
toggle("cl_menu_cinematic", "Circle the camera", "While this menu is open the camera leaves your eyes and goes slowly round you -- or round where you fell, once you are dead. Off, it stays where you were looking.", { keywords = "menu cinematic orbit background pause" })
slider("cl_menu_cinematic_speed", "How fast", "Degrees a second it travels round.", 1, 30, 1, function(v) return trimNumber(v) .. "°/s" end, { needs = "cl_menu_cinematic", keywords = "menu cinematic orbit" })
slider("cl_menu_cinematic_dist", "At most this far out", "It goes as far out as the room round you allows -- close in a small room, wide in the open -- but never farther than this.", 4, 35, 1, function(v) return trimNumber(v) .. " studs" end, { needs = "cl_menu_cinematic", keywords = "menu cinematic orbit distance room" })
slider("cl_menu_blur", "Blur the game", "How blurred the world is behind this menu. 0 leaves it sharp (and, with the camera not circling either, darkens the left of the screen instead).", 0, 40, 1, function(v) return v <= 0 and "off" or trimNumber(v) end, { keywords = "menu blur background" })

newPage("crosshair", "Crosshair", "Shape, colour and hit marker, with a preview drawn by the same code as the real one. Share yours with the crosshair code at the bottom.")
-- THE PREVIEW: the crosshair drawn from the same geometry function the real
-- one uses (Crosshair.Layout), against dark and light, so the numbers stop
-- being guesswork. The resting shape: spread is the weapon's, not a setting.
do
	local pg = build.page
	local row = make("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 140) })
	Kit.Order(pg.frame, row)
	row.Parent = pg.frame
	local canvas = make("Frame", {
		AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 8),
		Size = UDim2.new(1, -16, 0, 124), BackgroundColor3 = Color3.fromRGB(46, 52, 44),
		BorderSizePixel = 0, ClipsDescendants = true, Parent = row,
	})
	Kit.Corner(canvas, 8)
	Kit.Stroke(canvas, C.line, 1, 0.35)
	make("Frame", {
		BackgroundColor3 = Color3.fromRGB(150, 146, 132), BorderSizePixel = 0,
		Position = UDim2.fromScale(0.5, 0), Size = UDim2.fromScale(0.5, 1), Parent = canvas,
	})

	local bars = {}
	for _, name in ipairs({ "top", "bottom", "left", "right", "dot" }) do
		local bar = make("Frame", {
			Name = name, AnchorPoint = Vector2.zero, BorderSizePixel = 0,
			ZIndex = 3, Visible = false, Parent = canvas,
		})
		local outline = make("UIStroke", {
			Color = Color3.new(0, 0, 0), ApplyStrokeMode = Enum.ApplyStrokeMode.Border, Parent = bar,
		})
		bars[name] = { frame = bar, outline = outline }
	end

	-- Drawn twice over: once on the dark half, once on the light.
	local twins = {}
	for name, bar in pairs(bars) do
		local copy = bar.frame:Clone()
		copy.Parent = canvas
		twins[name] = { frame = copy, outline = copy:FindFirstChildOfClass("UIStroke") }
	end

	local function redraw()
		for _, set in ipairs({ bars, twins }) do
			for _, bar in pairs(set) do bar.frame.Visible = false end
		end
		if Config.Values.cl_crosshair == false or not CrosshairMod then return end
		local v = Config.Values
		local colour = v.cl_crosshaircolor or Color3.new(1, 1, 1)
		local alpha = 1 - (v.cl_crosshairalpha or 1)
		local outline = v.cl_crosshair_drawoutline and 1 or 0
		local layout = CrosshairMod.Layout(v.cl_crosshairgap or 4, v.cl_crosshairsize or 7,
			v.cl_crosshairthickness or 2, v.cl_crosshairdot)
		for i, set in ipairs({ bars, twins }) do
			local cx = (i == 1) and 0.25 or 0.75
			for _, spec in ipairs(layout) do
				local bar = set[spec.name]
				if bar then
					bar.frame.Position = UDim2.new(cx, spec.dx, 0.5, spec.dy)
					bar.frame.Size = UDim2.fromOffset(spec.w, spec.h)
					bar.frame.BackgroundColor3 = colour
					bar.frame.BackgroundTransparency = alpha
					bar.outline.Thickness = outline
					bar.frame.Visible = true
				end
			end
		end
	end

	if not CrosshairMod then
		local warning = Kit.Label(canvas, "Crosshair module not found -- no preview.", C.faint, 12)
		warning.Size = UDim2.fromScale(1, 1)
		warning.TextXAlignment = Enum.TextXAlignment.Center
	end
	for _, cvar in ipairs({
		"cl_crosshair", "cl_crosshairsize", "cl_crosshairgap", "cl_crosshairthickness",
		"cl_crosshairalpha", "cl_crosshairdot", "cl_crosshair_drawoutline", "cl_crosshaircolor",
	}) do
		if Config.Values[cvar] ~= nil then Config.OnChange(cvar, redraw) end
	end
	redraw()
end
section("Shape")
toggle("cl_crosshair", "Crosshair", "Shows with a gun or a grenade in your hands. Not with a blade, an item or nothing at all, and not while you sprint.")
toggle("cl_dynamiccrosshair", "Opens while moving", "The gap widens with your weapon's spread as you move and fire.", { needs = "cl_crosshair" })
slider("cl_crosshairsize", "Length", "Pixels each line reaches out from the gap.", 0, 20, 1, int, { needs = "cl_crosshair", keywords = "size" })
slider("cl_crosshairgap", "Gap", "Pixels from the centre to where each line starts, at rest.", 0, 20, 1, int, { needs = "cl_crosshair" })
slider("cl_crosshairthickness", "Thickness", "Pixels wide.", 1, 8, 1, int, { needs = "cl_crosshair" })
toggle("cl_crosshairdot", "Centre dot", "A dot in the middle.", { needs = "cl_crosshair" })
choice("cl_ads_crosshair", "Aiming down sights", "What shows in the middle while aimed down the sights. Dot: a small dot, with tiny ticks round it when moving spreads your shots. Cross: the dot and ticks always. Off: nothing.", {
	{ label = "Dot", value = "dot" },
	{ label = "Cross", value = "cross" },
	{ label = "Off", value = "off" },
}, { keywords = "ads aim iron sights reticle crosshair dot", needs = "cl_crosshair" })
toggle("cl_crosshair_drawoutline", "Outline", "A black edge, so it reads on bright walls.", { needs = "cl_crosshair" })
section("Colour")
local CROSS_COLOURS = {
	{ colour = Color3.fromRGB(255, 255, 255) },
	{ colour = Color3.fromRGB(0, 255, 0) },
	{ colour = Color3.fromRGB(255, 255, 0) },
	{ colour = Color3.fromRGB(0, 255, 255) },
	{ colour = Color3.fromRGB(255, 0, 255) },
	{ colour = Color3.fromRGB(255, 60, 60) },
}
swatches("cl_crosshaircolor", "Colour", "Click a colour, or set exact values below. White by default; green, yellow and cyan show on the most surfaces.", CROSS_COLOURS, { keywords = "color" })
channels("cl_crosshaircolor")
slider("cl_crosshairalpha", "Opacity", "100% is solid, 0 invisible.", 0, 1, 0.01, pct, { parse = parsePct, keywords = "alpha transparency" })
section("Hit marker")
toggle("cl_crosshairHitMarker", "Hit marker", "An X snaps in round the crosshair when your shot hurts someone: bigger the harder the hit and for hits in a run, and it shows aimed or scoped too.", { keywords = "hitmarker" })
local HIT_COLOURS = {
	{ colour = Color3.fromRGB(255, 255, 255) },
	{ colour = Color3.fromRGB(255, 190, 60) },
	{ colour = Color3.fromRGB(255, 60, 60) },
	{ colour = Color3.fromRGB(0, 255, 255) },
	{ colour = Color3.fromRGB(255, 0, 255) },
}
swatches("cl_crosshairHitColor", "Hit colour", "A hit. Exact values: cl_crosshairHitColor r g b in the console.", HIT_COLOURS, { needs = "cl_crosshairHitMarker" })
swatches("cl_crosshairHeadColor", "Headshot colour", "A hit to the head.", HIT_COLOURS, { needs = "cl_crosshairHitMarker" })
swatches("cl_crosshairKillColor", "Kill colour", "The hit that kills (bigger, and it lasts longer).", HIT_COLOURS, { needs = "cl_crosshairHitMarker" })
slider("cl_crosshairHitSize", "Size", "How big it is before a hit makes it bigger.", 0.5, 2, 0.05, times, { needs = "cl_crosshairHitMarker" })
slider("cl_crosshairHitTime", "Length", "How long each one shows.", 0.05, 1, 0.05, secs, { needs = "cl_crosshairHitMarker" })
section("Third person")
toggle("cl_crosshair_thirdperson", "In third person", "Drawn where the shot will land, which is not the middle of the screen once the camera is over your shoulder.")
slider("cl_crosshair_thirdperson_dist", "Size by distance", "Shrinks as what you aim at gets further away, as if painted on it: normal size this many studs from the camera. Off keeps one size.", 0, 100, 5,
	function(v) return v <= 0 and "off" or string.format("%d studs", v) end, { needs = "cl_crosshair_thirdperson" })
slider("cl_crosshair_thirdperson_min", "Smallest", "Never smaller than this, far away.", 0.1, 1, 0.05, times, { needs = "cl_crosshair_thirdperson_dist" })
slider("cl_crosshair_thirdperson_max", "Largest", "Never bigger than this, up close.", 1, 3, 0.05, times, { needs = "cl_crosshair_thirdperson_dist" })
section("Share")
field("Crosshair code", "Your crosshair as console commands. Copy it from the box above to share it; paste someone else's into the field and press Enter. Only crosshair settings in a code are used.",
	"paste a code, then Enter",
	function(text, enter)
		if text == "" then return "" end
		local applied, skipped = applyCrosshairCode(text)
		if applied == 0 then
			notify("Nothing in that code was a crosshair setting.", C.warn)
		else
			notify(("Crosshair code: %d settings applied%s."):format(applied,
				#skipped > 0 and (", skipped " .. table.concat(skipped, ", ")) or ""), C.good)
		end
		return ""
	end, { extra = crosshairCode, keywords = "share code import export", mono = true })

newPage("hud", "HUD", "What is drawn over the game.")
section("On screen")
toggle("cl_hud", "Health and ammo", "Health and armour bottom left; what you hold and its ammo bottom right.")
slider("cl_hud_motion", "HUD movement", "It hangs in front of you: swings after you a little as you look round, leans as you strafe, jumps with each shot. 0 keeps it still, 2 is twice as much.", 0, 2, 0.1, times, { keywords = "sway 3d overlay motion shake" })
toggle("cl_hud_dial", "Instrument", "Ammo, grenades and the d-pad on a steel instrument in the corner, with a compass. Off: the plain ammo. Zombies and Multiplayer have their own.", { keywords = "dial dpad d-pad compass steel ammo hud" })
slider("cl_hud_device_size", "Ammo device size", "How big the device in the corner is: the instrument, or the one Zombies or Multiplayer has.", 0.6, 1.6, 0.05, times, { keywords = "dial dpad d-pad hud scale" })
toggle("cl_hotbar", "Hotbar", "Every slot along the bottom: its key, what is in it, its ammo.")
toggle("cl_hotbar_fade", "Hotbar only when you switch", "It comes up as you change weapon and goes again. Off keeps it on screen.", { keywords = "slots hide" })
toggle("cl_tutorial", "Introduction", "The cards that show a new player round: the menu, the dial, what you carry. Each comes once. Turn it off and on again to see them all once more.", { keywords = "tutorial help first steps how to controls guide" })
toggle("cl_medals", "Medals", "Medals cross the top of the screen as you win them: several kills at once, a streak, an objective.", { keywords = "medal multikill streak" })
toggle("cl_scoreboard", "Leaderboard in the corner", "Hold Tab for the full scoreboard. On also keeps a small one top right.", { keywords = "scores" })
toggle("cl_minimap", "Minimap", "The map from above, top left, without the roofs and floors over your head. Your side is on it; an enemy shows for a moment where they fire. A game mode may have none.", { keywords = "radar map" })
toggle("cl_minimap_rotate", "Minimap turns with you", "Up on it is the way you look. Off keeps north up.", { keywords = "radar map rotate north" })
slider("cl_minimap_smooth", "Minimap turns smoothly", "How softly it follows as you look round, in seconds. 0: exactly with you.", 0, 0.5, 0.05, function(v) return v <= 0 and "off" or string.format("%.2f s", v) end, { needs = "cl_minimap_rotate", keywords = "radar map rotate smooth glide" })
slider("cl_minimap_size", "Minimap size", "How big it is on screen.", 100, 400, 10, int, { keywords = "radar map" })
slider("cl_minimap_range", "Minimap zoom", "How many studs across it shows: fewer is closer.", 60, 400, 10, int, { keywords = "radar map range" })
toggle("cl_minimap_zone", "Where you are", "The name of the place you are in, under the minimap.", { keywords = "radar map zone area region name" })
for _, c in ipairs({
	{ "me", "You on the minimap", "Your own arrow's colour." }, { "team", "Teammates on the minimap", "Your own side's colour." },
	{ "down", "Downed teammates on it", "One who is down and wants reviving." }, { "enemy", "Enemies on the minimap", "Where an enemy fired." },
	{ "guns", "Wall guns on the minimap", "Guns for sale on a wall (Zombies)." },
}) do
	local cvar = "cl_minimap_color_" .. c[1]
	swatches(cvar, c[2], c[3] .. " Exact values: " .. cvar .. " r g b in the console.", {
		{ colour = Config.GetDefault(cvar) }, { colour = Color3.fromRGB(255, 255, 255) }, { colour = Color3.fromRGB(80, 255, 120) },
		{ colour = Color3.fromRGB(0, 230, 255) }, { colour = Color3.fromRGB(255, 90, 220) }, { colour = Color3.fromRGB(255, 140, 30) },
	}, { needs = "cl_minimap", keywords = "radar map color colour icon" })
end
toggle("cl_hurtinfo", "What hurt you", "How much damage you took and from what, briefly under your health.", { keywords = "damage" })
slider("cl_lowhealth", "Hurt on screen", "The edges flash red when you are hit; low on health they pulse with your heartbeat, the colour drains and sounds go muffled. 0 is off.", 0, 2, 0.1, times, { keywords = "damage blood vignette heartbeat health" })
slider("cl_lowhealth_at", "Low health below", "The share of your health the heartbeat starts below.", 0.1, 0.8, 0.05, pct, { keywords = "damage vignette heartbeat" })
toggle("cl_lowhealth_sound", "Heartbeat and muffling", "Near death you hear your heart, and the world goes muffled.", { keywords = "damage heartbeat audio" })
toggle("cl_outline_use", "Outline what you can use", "A soft outline round what your use key would use, turning gold as you hold it.", { keywords = "highlight interact pick up" })
toggle("cl_outline_team", "Outline teammates", "Teammates outlined through walls, in co-op or on your team.", { keywords = "highlight team friends coop" })
toggle("cl_names", "Names over heads", "Your own side's whenever they are in view; an enemy's when you can see them and they are close or under your crosshair.", { keywords = "nametag name player team enemy" })
toggle("cl_names_friends", "Friends stand out", "People on your Roblox friends list have FRIEND beside their name, and it in green, over their heads, on the scoreboard and in the lobby.", { keywords = "nametag name friend friends list tag colour color" })
toggle("cl_usePrompts", "Use prompts", "A label on what you look at, saying what the use key would do to it. Off hides the label; the key still works.", { keywords = "interact" })

section("Chat")
toggle("cl_chat", "Glacier chat", "T to talk to everyone, Y to your team. Off gives you Roblox's own chat window instead.", { keywords = "messages talk" })
slider("cl_chat_time", "Lines stay for", "Seconds a message stays on screen before it fades.", 3, 30, 1, secs, { keywords = "chat fade" })
slider("cl_chat_lines", "Lines shown", "How many messages show at once while you're not typing.", 2, 12, 1, int, { keywords = "chat" })
slider("cl_chat_size", "Text size", "How big chat is.", 12, 26, 1, int, { keywords = "chat font" })
toggle("cl_chat_effects", "Moving text", "^R rainbow, ^W wave, ^S shake and the rest move. Off keeps them still.", { keywords = "chat animation codes" })
toggle("cl_chat_joins", "Joins and leaves", "A line when someone joins or leaves.", { keywords = "chat" })
toggle("cl_chat_sound", "Message sound", "A quiet tick when someone else says something.", { keywords = "chat" })

newPage("effects", "Effects", "Shots, impacts, lights and the look of places. Turning these down helps a slow computer most.")
section("Shooting")
toggle("cl_tracers", "Bullet tracers", "A streak along each shot.")
swatches("cl_tracerColor", "Tracer colour", "The colour of the streak. Exact values: cl_tracerColor r g b in the console.", {
	{ colour = Color3.fromRGB(255, 230, 150) },
	{ colour = Color3.fromRGB(255, 255, 255) },
	{ colour = Color3.fromRGB(255, 200, 60) },
	{ colour = Color3.fromRGB(255, 90, 60) },
	{ colour = Color3.fromRGB(120, 220, 255) },
}, { needs = "cl_tracers", keywords = "color" })
choice("cl_camo_motion", "Moving camos", "Camos that scroll, pulse or change colour, on every gun or only on yours. Still keeps them all as they start.", {
	{ label = "Still", value = 0 },
	{ label = "Your gun only", value = 1 },
	{ label = "Everyone's", value = 2 },
}, { keywords = "camo camouflage animated performance fps" })
slider("cl_camo_rate", "Camo motion rate", "How many times a second a moving camo moves on. Lower costs less.", 5, 60, 1, function(v) return ("%d a second"):format(v) end, { keywords = "camo performance fps" })
toggle("cl_shells", "Spent shells", "Guns throw their spent shells, which bounce, settle and fade after a while.", { keywords = "casings brass eject" })
slider("cl_shells_max", "Most shells at once", "Past this many lying around, the oldest goes first. Settled shells cost almost nothing.", 10, 500, 10, int, { needs = "cl_shells", keywords = "casings brass" })
toggle("cl_magdrop", "Dropped magazines", "Guns that drop their magazine on reload drop a copy of it, which falls and lies with the shells.", { keywords = "mag magazine reload drop" })
toggle("cl_bullet_trails", "Bullet trails", "A faint streak behind every round in flight (tracer rounds always glow).", { keywords = "ballistic projectile" })
slider("cl_bullet_size", "Round size", "Rounds in flight drawn this many times their size.", 0.5, 3, 0.1, function(v) return ("%.1fx"):format(v) end, { keywords = "bullet" })
toggle("cl_impactFX", "Impact effects", "What each surface throws up where a shot lands: dust and chips off stone, sparks off metal, splinters off wood, shards off glass, a splash off water.")
slider("cl_impactParticles", "Particles per impact", "8 is as many as each surface is made with; 16 twice, 0 none.", 0, 24, 1, int, { needs = "cl_impactFX" })
toggle("cl_blood", "Blood", "Off: no blood anywhere, no matter the game -- on hits, on walls, under bodies -- and nobody loses a limb. (Some games have it off for everyone.)", { keywords = "gore violence family friendly kids limbs" })
toggle("cl_impactBlood", "Blood on hits", "Hits on bodies show blood; off, a plain puff.", { needs = "cl_blood", keywords = "gore" })
toggle("cl_bullet_impact_sounds", "Impact sounds", "A sound where rounds land: concrete, glass, metal, wood, sand, dirt or flesh, by what they hit.", { keywords = "bullet hit ricochet audio" })
toggle("cl_bullet_whiz", "Bullet whizzes", "Rounds slower than sound that go by close to your head whiz past, now and then.", { keywords = "near miss whiz audio" })
toggle("cl_bullet_crack", "Supersonic cracks", "Rounds faster than sound crack as they go by, from further off than a whiz -- heard before the shot that fired them. Off: they whiz.", { keywords = "near miss crack snap sonic audio sniper" })
toggle("cl_muzzleflash", "Muzzle flash", "Guns flash at the barrel as they fire.", { keywords = "flash fire" })
toggle("cl_muzzleflash_light", "Flash lights the room", "The flash lights up what is around the gun for a moment.", { needs = "cl_muzzleflash", keywords = "muzzle light" })
toggle("cl_weaponfx", "Extra weapon effects", "Flame and sparks out of the barrel, smoke from the ejection port, dust that hangs, metal left glowing, shock rings, electricity. Off keeps the plain flash and impacts, which is easier on a slow computer.", { keywords = "particles flipbook sparks smoke performance fps" })
slider("cl_muzzledust", "Dust from big guns", "How much dust a powerful gun kicks up around whoever fires it. Lower is easier to see through. 0 is none.", 0, 2, 0.1, times, { keywords = "particles haze blast sniper performance" })
toggle("cl_bulletHoles", "Bullet holes", "A mark where each shot hit, went in, came out or glanced off.", { keywords = "decals" })
slider("cl_bulletHoleLife", "Holes last", "Seconds before a hole fades.", 1, 60, 1, function(v) return string.format("%d s", v) end, { needs = "cl_bulletHoles" })
slider("cl_explosion_shake", "Explosion shake", "How hard a blast near you shakes your view. 0 is off.", 0, 2, 0.1, times, { keywords = "explosion grenade blast shake camera" })
toggle("cl_explosion_deafen", "Deafened by blasts", "A blast close by muffles everything you hear for a few seconds, as it rings and comes back.", { keywords = "explosion grenade blast deaf ringing muffle audio" })
toggle("cl_explosion_scorch", "Blast marks", "Scorch marks where explosions went off, fading after half a minute.", { keywords = "explosion grenade decal scorch" })
slider("cl_slowmo", "Slow motion look", "What goes with the big moments in slow motion -- the last kill, the bomb, game over: the drained picture, the black bars, the low hit. 0 is none of it.", 0, 2, 0.1, times, { keywords = "slow motion final kill bars cinematic" })
slider("cl_suppression", "Under fire", "How much rounds passing close shake your view and drain the colour from the screen. 0 is off.", 0, 2, 0.1, times, { keywords = "suppression shake blur near miss" })
toggle("cl_gore", "Blood on surfaces", "Hits spray blood on the wall or floor behind, and bodies leave a pool where they fall.", { needs = "cl_blood", keywords = "gore blood splatter pool decals" })
slider("cl_blood_time", "Blood stays", "Seconds before blood fades.", 10, 300, 10, int, { needs = "cl_gore", keywords = "gore" })
slider("cl_blood_max", "Most blood at once", "Past this many splashes and pools, the oldest goes first.", 10, 200, 10, int, { needs = "cl_gore", keywords = "gore" })
toggle("cl_barrel_smoke", "Barrel smoke", "Smoke trails from a gun's muzzle after a long burst.", { keywords = "heat smoke gun" })
toggle("cl_barrel_smoke_trail", "Smoke as a trail", "On: a ribbon of smoke curls up off the barrel and is left hanging where the gun moved. Off: puffs curl up from it instead.", { keywords = "heat smoke gun trail particles" })
toggle("cl_barrel_glow", "Hot barrels glow", "A gun fired long enough glows at the barrel, red to orange, and fades back as it cools.", { keywords = "heat glow gun overheat" })
section("Flashlight")
toggle("cl_flashlight_shadows", "Flashlight shadows", "Your flashlight's beam casts shadows. Off is cheaper on slow machines.", { keywords = "torch light shadow" })
toggle("cl_flashlight_others", "Others' flashlights", "Other players' flashlights light the world.", { keywords = "torch light" })
section("Bodies")
toggle("avi_gear_jiggle", "Gear swings", "Guns slung on backs and holstered on hips, and what's worn (a shield), swing a little as bodies move.", { keywords = "holster jiggle gear shield back", advanced = true })
slider("avi_gear_jiggle_scale", "How much gear swings", "Every slung gun and worn piece at once: 2 swings twice as much, 0.5 half.", 0, 3, 0.1, times, { needs = "avi_gear_jiggle", keywords = "holster jiggle gear swing intensity", advanced = true })
slider("avi_tail_sway", "Tails sway", "How much the tails people wear on their hip or back swing as they run, turn and stand. 0: still.", 0, 2, 0.1, times, { keywords = "tail accessory sway swing wag avatar" })
slider("avi_ear_move", "Ears move", "How much the cat, fox and bunny ears people wear flick, lie back as they run and bounce as they land. 0: still.", 0, 2, 0.1, times, { keywords = "ears accessory cat fox bunny furry twitch flick avatar" })
toggle("avi_holster_anims", "Holster and draw", "When someone swaps guns, their hand puts the old one away on their body and draws the new one from where it is carried.", { keywords = "holster draw swap stow animation arms", advanced = true })
toggle("avi_ragdolls", "Ragdolls", "The dead fall as bodies do, from where they stood, carried on by how they were moving and pushed by what killed them. Off: a death animation.", { keywords = "ragdoll death corpse physics" })
slider("avi_ragdoll_time", "Bodies lie for", "Seconds before a body fades away.", 3, 120, 1, function(v) return string.format("%d s", v) end, { needs = "avi_ragdolls", keywords = "ragdoll corpse" })
slider("avi_ragdoll_max", "At most", "Bodies on the ground at once; the oldest fades first.", 1, 40, 1, int, { needs = "avi_ragdolls", keywords = "ragdoll corpse" })
slider("avi_ragdoll_force", "Thrown by the killing blow", "How hard a shot or a blast pushes the body. 1 is as the engine means it.", 0, 3, 0.1, times, { needs = "avi_ragdolls", keywords = "ragdoll force push" })
slider("avi_ragdoll_friction", "Stiffness in the joints", "0: limbs swing freely; higher: they settle sooner.", 0, 3, 0.1, times, { needs = "avi_ragdolls", keywords = "ragdoll joints" })
toggle("cl_deathcam", "Watch yourself fall", "Dead, the camera pulls back to watch your body before spectating starts.", { needs = "avi_ragdolls", keywords = "death camera ragdoll" })
section("World")
toggle("cl_weather_ground", "Ground fog", "Fog drifting along the floor when the weather brings it in (an ice round). The distance fog stays either way.", { keywords = "fog weather ground mist ice", advanced = true })
slider("cl_weather_rain", "Rain and snow", "How thick rain and snow fall on your screen. 0 hides them (you still hear rain); lower is lighter on a slow machine.", 0, 2, 0.1, times, { keywords = "weather rain downpour performance" })
slider("cl_weather_lens", "Rain on the lens", "Drops that land on your view and run down it while you are out in the rain. 0 for none.", 0, 2, 0.1, times, { keywords = "weather rain drops screen water" })
slider("cl_weather_wet", "Wet arms and gun", "How wet your arms and your gun look in the rain and after being in water. 0 keeps them dry.", 0, 2, 0.1, times, { keywords = "weather rain wet shiny drip performance" })
slider("cl_weather_frost", "Frost", "How far your arms, your gun and the edges of your view freeze over in the cold (an ice round, a cold room). 0 for none.", 0, 2, 0.1, times, { keywords = "weather ice freeze frozen cold snow screen performance" })
toggle("avi_weather", "Everyone wet and frozen", "Rain, water and frost show on every player, bot, zombie and body near you, not only on your own arms and gun. Costs frames with many of them about.", { keywords = "weather rain wet ice freeze snow bodies players zombies performance" })
slider("avi_breath", "Breath in the cold", "The cloud people breathe out where it is cold, yours too: slow standing still, fast after a run. 0 for none.", 0, 2, 0.1, times, { keywords = "weather cold breath puff vapour vapor mouth snow blizzard" })
slider("cl_weather_heat", "Heat", "How warm the light looks, and how much air rises off the floor, somewhere hot. 0 for none.", 0, 2, 0.1, times, { keywords = "weather hot warm temperature desert furnace screen" })
slider("cl_weather_wind", "Wind", "How hard the wind blows on your screen: it moves the clouds and the grass, slants rain and snow, and carries smoke and dust. 0 for still air.", 0, 2, 0.1, times, { keywords = "weather wind breeze gust storm smoke clouds" })
choice("cl_prop_debris", "Debris", "How many pieces a breaking thing throws.", {
	{ label = "None", value = 0 },
	{ label = "Normal", value = 1 },
	{ label = "Double", value = 2 },
}, { keywords = "shards break" })
toggle("cl_underwater_fx", "Underwater effects", "A tint, blur and muffle while your view is under water.", { keywords = "water" })
toggle("cl_menu_fx", "Moving menu backgrounds", "Menu backgrounds in layers that drift, sparkle and move to the music. Off keeps them still.", { keywords = "lobby background particles motion" })
toggle("cl_regions", "Place looks and sounds", "Each named place's own lighting, fog and ambience. Off keeps the map's own look everywhere.", { keywords = "regions ambience fog lighting" })
slider("cl_region_fade", "Change between places over", "Seconds to fade from one place's look to the next.", 0, 6, 0.25, secs, { needs = "cl_regions" })
section("Lights")
toggle("r_glare", "Light glare", "A halo and streak around bright lights you can see, and a wash over the view when you look straight into one.")
slider("r_glare_scale", "Glare strength", "Times each light's own brightness.", 0, 3, 0.05, times, { needs = "r_glare" })
toggle("r_flare", "Lens flare", "Reflections strung across the screen when you look toward a bright light.")
slider("r_flare_scale", "Flare strength", "Times each light's own brightness.", 0, 3, 0.05, times, { needs = "r_flare" })
toggle("r_sun_flare", "Sun and moon glare", "The sun glares and flares, and the moon glows, when you look toward them and nothing is in the way.")
slider("r_sun_scale", "Sun glare", "How bright the sun's glare and flare are.", 0, 3, 0.05, times, { needs = "r_sun_flare" })
toggle("r_lensdirt", "Lens dirt", "Dust and smudges on the lens that light up near bright lights and the sun.")
slider("r_lensdirt_scale", "Lens dirt strength", "How much the dirt lights up.", 0, 3, 0.05, times, { needs = "r_lensdirt" })

newPage("spectating", "Spectating", "How you watch once you are dead.")
section("View")
choice("spec_mode", "Start in", "Where the camera starts, when the server lets you choose. Space cycles while you watch.", {
	{ label = "First person", value = 0 },
	{ label = "Third person", value = 1 },
	{ label = "Free camera", value = 2 },
}, { keywords = "spectate mode" })
toggle("avi_spectate_body", "Whole body in first person", "Off shows only the watched player's arms and what they hold, as their own screen does.")
toggle("spec_hud", "Spectate bar", "Who you are watching, and the keys.")
toggle("spec_cycleOnTargetLost", "Follow the next player", "When the one you watch dies, move on to someone else.")
slider("spec_fov", "Field of view", "0 uses your own.", 0, 120, 1, function(v) return v <= 0 and "yours" or string.format("%d°", v) end)
slider("spec_mouseSensitivity", "Sensitivity", "0 uses your own.", 0, 1.5, 0.005, function(v) return v <= 0 and "yours" or string.format("%.3f", v) end)
slider("spec_lerp", "Follow smoothing", "How quickly the camera catches up with who you watch. 0 snaps to them.", 0, 40, 1, function(v) return v <= 0 and "snap" or int(v) end)
section("Third person")
slider("spec_thirdPersonDist", "Distance", "Studs behind them.", 2, 20, 0.5, two)
slider("spec_thirdPersonHeight", "Height", "Studs above their eyes.", 0, 4, 0.1, two)
slider("spec_thirdPersonSide", "Shoulder", "Studs to the right; negative is the left shoulder, 0 directly behind.", -3, 3, 0.1, two)
toggle("spec_thirdPersonFreeLook", "Free look", "You turn the camera. Off: it rides their aim.")
toggle("spec_thirdPersonCollide", "Stops at walls", "The camera pulls in rather than going through walls.")
section("Free camera")
slider("spec_freecamSpeed", "Speed", "Studs a second. Shift is faster, Alt slower, the wheel changes it.", 1, 300, 1, int)
slider("spec_freecamAccel", "Smoothing", "How gently it speeds up and stops. 0 is instant.", 0, 40, 1, int)

----------------------------------------------------------------- SOUND
group("Sound")

newPage("audio", "Audio", "Levels, feedback and how sound moves through the world.")
section("Levels")
toggle("cl_soundsEnabled", "Game sounds", "Every sound the engine plays. Off is silence, whatever the levels below say.", { keywords = "mute" })
local SND = "cl_soundsEnabled"
slider("volume", "Master", "Everything, together.", 0, 1, 0.05, pct, { parse = parsePct, needs = SND, keywords = "volume" })
slider("cl_weaponVolume", "Weapons", "Gunfire, reloads and swings.", 0, 1, 0.05, pct, { parse = parsePct, needs = SND })
slider("snd_music", "Music", "Title songs, and any song a game plays.", 0, 1, 0.05, pct, { parse = parsePct, needs = SND, keywords = "song" })
slider("snd_voices", "Voices", "Characters talking: a game's spoken lines, like the Zombies four's.", 0, 1, 0.05, pct, { parse = parsePct, needs = SND, keywords = "voice dialogue speech lines" })
toggle("snd_voice_ducking", "Quieter under voices", "While someone talks to you, the rest of the game dips so you can hear them, and comes back after.", { needs = SND, keywords = "duck ducking voice dialogue dip" })
slider("snd_voice_duck", "How quiet", "How loud the rest of the game stays while someone talks to you: lower lets their line through more.", 0, 1, 0.05, pct, { parse = parsePct, needs = "snd_voice_ducking", keywords = "duck ducking voice dialogue" })
slider("cl_footstepVolume", "Footsteps", "Yours, other players' and NPCs'.", 0, 1, 0.05, pct, { parse = parsePct, needs = SND })
slider("cl_jumpVolume", "Jumping", "The sound of leaving the ground.", 0, 1, 0.05, pct, { parse = parsePct, needs = SND })
slider("cl_landVolume", "Landing", "The sound of hitting it again.", 0, 1, 0.05, pct, { parse = parsePct, needs = SND })
slider("snd_impact_volume", "Impacts", "Shots landing on things.", 0, 1, 0.05, pct, { parse = parsePct, needs = SND })
slider("cl_ambience_volume", "Ambience", "The sound of where you are: each place's loop and one-shots.", 0, 1, 0.05, pct, { parse = parsePct, needs = SND })
slider("cl_falldamageVolume", "Fall damage", "Played when a landing hurts.", 0, 1, 0.05, pct, { parse = parsePct, needs = SND })
section("Feedback")
toggle("snd_hitsound", "Hit sound", "A tone when you damage someone.")
slider("snd_hitsound_volume", "Hit sound volume", "How loud that tone is.", 0, 2, 0.05, pct, { parse = parsePct, needs = "snd_hitsound" })
slider("snd_hud_volume", "Medals and rank ups", "Medals, XP, rank ups, a match won, and the clock running out.", 0, 2, 0.05, pct, { parse = parsePct, needs = SND, keywords = "medal xp rank level victory stinger countdown clock" })
slider("snd_ui_volume", "Menu sounds", "Moving through a menu, picking something, going back.", 0, 2, 0.05, pct, { parse = parsePct, needs = SND, keywords = "ui click hover back menu" })
section("World")
toggle("avi_gear_sounds", "Gear rattle", "Slung and holstered guns rattle quietly on each step while someone runs.", { keywords = "holster rattle gear steps", advanced = true })
toggle("cl_npcFootsteps", "NPC footsteps", "Hear NPCs walk, on each floor's own sound, as you hear players.")
toggle("snd_raytrace", "Sound through walls", "Sounds behind walls come through quieter and duller, and less so when they can get round a corner or through a door to you.", { keywords = "occlusion muffle raytrace ray" })
toggle("snd_reverb", "Room echo", "Everything you hear echoes like the space you are in: long in a hall, short in a corridor, near dry in the open.", { keywords = "reverb room echo" })
toggle("snd_delay", "Sound takes time", "Far sounds arrive late, as at the speed of sound: a shot 600 studs away is heard half a second after it.", { keywords = "delay speed of sound" })
toggle("snd_distant", "Distant gunfire", "Gunshots past their normal range are still heard, dull and thin, with an echo outdoors.", { keywords = "distant gunfire echo far" })
toggle("snd_acousticSim", "Roblox acoustic simulation", "Roblox's own muffling and echo. For sounds in the world it is off while Sound through walls is on, so the two do not double up.", { keywords = "reverb occlusion echo" })

----------------------------------------------------------------- SYSTEM
group("System")

newPage("network", "Network", "How other players are drawn between the updates the server sends.")
section("Smoothing")
slider("cl_interp", "Interpolation", "Seconds other players are drawn behind, so their movement is smooth. Higher is smoother and later; too low and they stutter.", 0, 0.3, 0.005,
	function(v) return string.format("%d ms", math.floor(v * 1000 + 0.5)) end,
	{ extra = netReadout, live = true, keywords = "interp lag ping",
	  parse = function(text) local n = tonumber((text:gsub("[ms%s]", ""))) return n and (n > 1 and n / 1000 or n) end })
toggle("cl_extrapolate", "Guess ahead", "When an update is late, carry players on along their path instead of freezing them.", { keywords = "extrapolate" })
slider("cl_extrapolateMax", "Guess for at most", "Seconds to keep guessing before they stop and wait.", 0, 1, 0.05, secs, { needs = "cl_extrapolate" })

-- CHANGES: whether your settings are being kept, and a list of everything
-- you have moved off its default, wherever it is.
local changesPage = newPage("changes", "Changes", "Everything you have moved off its default, on every page, and whether it is kept for next time.",
	{ uncounted = true })
section("Saving")
do
	local pg = build.page
	local card = make("Frame", {
		BackgroundColor3 = C.raised, BackgroundTransparency = 0.5, BorderSizePixel = 0,
		Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y,
	})
	Kit.Order(pg.frame, card)
	card.Parent = pg.frame
	Kit.Corner(card, 8)
	Kit.Pad(card, 10, 14, 14, 10)
	local l = Kit.Label(card, "", C.dim, 13)
	l.Size = UDim2.new(1, 0, 0, 0)
	l.AutomaticSize = Enum.AutomaticSize.Y
	l.TextWrapped = true
	l.TextYAlignment = Enum.TextYAlignment.Top
	UI.saveCard = l
end
toggle("cl_save_settings", "Keep my settings", "Saves your settings and key binds to your account a couple of seconds after each change, and puts them back when you join any server of this game. Off: nothing more is sent; what was saved stays saved.",
	{ keywords = "save datastore persist" })
section("Changed from the defaults")
do
	local pg = build.page
	UI.diff = make("Frame", {
		BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y,
	})
	Kit.Order(pg.frame, UI.diff)
	UI.diff.Parent = pg.frame
	Kit.List(UI.diff, 2)
end
section("Start over")
do
	local r, slot = newRow({
		label = "Reset every setting", slotW = 180, keywords = "defaults factory",
		desc = "Every setting on every page, and every key, back to how the game ships. Asks twice. Keep my settings stays as it is.",
	})
	local b = Kit.Button(slot, "RESET EVERYTHING", "danger", nil)
	b.AnchorPoint = Vector2.new(0, 0.5)
	b.Position = UDim2.new(0, 0, 0.5, 0)
	b.Size = UDim2.fromOffset(170, 28)
	b.TextXAlignment = Enum.TextXAlignment.Left
	UI.resetEvery = b
	hook(r)
end

newPage("developer", "Developer", "The console, and overlays that show what the engine is doing. Nothing here changes how the game plays.")
section("Console")
toggle("cl_developer", "Console key works", "Lets the console key open the console. What it can change is still up to the server and sv_cheats; this only decides whether the key opens it.", { keywords = "console tilde" })
local DEV = "cl_developer"
toggle("con_timestamp", "Timestamps", "The time before each console line.", { needs = DEV })
toggle("con_pin", "Keep output on screen", "The console's output stays up after you close its prompt.", { needs = DEV })
toggle("con_syntax", "Colour the command line", "Commands, cvars and values in their own colours as you type.", { needs = DEV })
toggle("con_hint", "Value hints", "The current value and usage of what you are typing, beside the prompt.", { needs = DEV })
slider("con_opacity", "Background see-through", "How much of the game shows through the console. 0 is solid.", 0, 1, 0.02, pct, { needs = DEV, parse = parsePct })
section("Overlays")
toggle("cl_debugHud", "Movement panel", "Position, speed, stance, floor, water, region and the rest, top left.", { needs = DEV, keywords = "debug hud" })
toggle("cl_debugGraph", "Speed graph", "A graph of your speed over the last few seconds.", { needs = DEV })
slider("cl_debugGraphScale", "Graph ceiling", "Studs a second at the top of the graph. 0 scales to whatever is happening.", 0, 400, 5,
	function(v) return v <= 0 and "auto" or int(v) end, { needs = "cl_debugGraph" })
toggle("cl_debugWeapon", "Weapon panel", "Spread, recoil, penetration and the last shot of the gun in your hands.", { needs = DEV })
toggle("cl_serverDebug", "Server panel", "What the server thinks is happening, beside what you think is. F10.", { needs = DEV })
toggle("cl_serverDebugPlayers", "Per-player rows", "Needs sv_cheats on the server; without it the server sends nothing.", { needs = "cl_serverDebug" })
slider("cl_serverDebugScale", "Server panel size", "Times its normal size.", 0.5, 2, 0.05, times, { needs = "cl_serverDebug" })
section("In the world")
toggle("cl_showbody", "Movement boxes", "The invisible boxes everyone actually moves as: yours drawn solid, other players' and NPCs' in green. Not the bodies in them.", { needs = DEV, keywords = "hull" })
toggle("cl_debugHull", "Collision hull", "The outline the movement code collides with.", { needs = DEV })
toggle("cl_debugVectors", "Movement vectors", "Velocity, wish direction and the ground's normal.", { needs = DEV })
toggle("cl_vehicle_debug", "Vehicle rays", "Suspension casts and tyre forces on the car you drive.", { needs = DEV })
section("Checks")
toggle("mv_debugStops", "Warn on lost speed", "Prints to the console when a collision eats most of your speed.", { needs = DEV })
toggle("snd_checkAssets", "Check sound IDs", "Tests each sound once; one that will not load plays its fallback, with one warning. Off plays every ID as written.", { keywords = "audio assets fallback" })
section("Mod menu")
choice("cl_modmenu_combo", "Opens with", "Hold the first and press the second: aim and the knife (quick melee), as those menus opened. Inspect needs a key of its own for its two (Controls). The mod menu needs sv_cheats 1 and sv_modmenu 1 on the server.", {
	{ label = "Aim + Melee", value = "aim+melee" },
	{ label = "Aim + Inspect", value = "aim+inspect" },
	{ label = "Crouch + Inspect", value = "crouch+inspect" },
	{ label = "Aim + Use", value = "aim+use" },
}, { keywords = "mod menu combo cheats" })
choice("cl_modmenu_theme", "Colour", "The mod menu's colour; rainbow cycles.", {
	{ label = "Cyan", value = "cyan" }, { label = "Red", value = "red" }, { label = "Green", value = "green" },
	{ label = "Purple", value = "purple" }, { label = "Orange", value = "orange" }, { label = "Gold", value = "gold" },
	{ label = "Rainbow", value = "rainbow" },
}, { keywords = "mod menu theme" })
choice("cl_modmenu_side", "Position", "Where it sits: down the right or left side, or a box in the middle.", {
	{ label = "Right", value = "right" }, { label = "Left", value = "left" }, { label = "Center", value = "center" },
}, { keywords = "mod menu" })
toggle("cl_modmenu_anim", "Animations", "It slides in and out.", { keywords = "mod menu" })
toggle("cl_modmenu_hints", "Instructions", "The controls under it, and the how-to-open line when you spawn.", { keywords = "mod menu" })
toggle("cl_modmenu_sounds", "Sounds", "A tick as you scroll and a click as you pick.", { keywords = "mod menu" })
readonly("sv_modmenu", "Allowed on this server", "Set on the server with sv_cheats 1: sv_modmenu 1.")
section("Server rules")
readonly("sv_cheats", "Cheats", "Whether this server allows cheat-protected settings and commands.")
readonly("mv_collisionFidelity", "Collide with real shapes", "On: wedges, cylinders and meshes are collided with as their real shape. Off: as the box around them, which ruins surf ramps.")
readonly("mv_respectCanCollide", "Honour CanCollide", "Off: a part that is not meant to collide is still a wall to the movement code.")

-- EVERY SETTING: each client cvar there is, built when the panel first opens
-- (packs define theirs late) and rebuilt if more appear. So nothing the
-- client may set is reachable only through the console.
local advancedPage = newPage("advanced", "Every setting",
	"Every setting the game lets you change, by its console name: the ones on the other pages and the rest. Server and cheat settings are left to the console.",
	{ advanced = true })
advancedPage.built = {}

local PREFIXES = {
	{ "cl_", "Client" }, { "con_", "Console" }, { "joy_", "Controller" }, { "m_", "Mouse" },
	{ "mv_", "Movement" }, { "r_", "Rendering" }, { "snd_", "Sound" }, { "spec_", "Spectating" },
	{ "viewmodel_", "Viewmodel" }, { "vm_", "Viewmodel" }, { "vp_", "Viewmodel" }, { "wp_", "Weapons" },
}

local function clientCvars()
	local out = {}
	for key in pairs(Config.Values) do
		if settable(key) then table.insert(out, key) end
	end
	table.sort(out)
	return out
end

local function groupOf(key)
	for _, entry in ipairs(PREFIXES) do
		if key:sub(1, #entry[1]) == entry[1] then return entry[2] end
	end
	return "Other"
end

local function advancedRow(key)
	local value = Config.Values[key]
	local twin = CvarRow[key]
	local desc
	if twin then
		desc = ("Also on %s, as \"%s\". %s"):format(twin.page.title, twin.label, twin.desc or "")
	else
		desc = "On no other page: here and in the console."
	end
	local r, slot = cvarRow(key, key, desc, 190, { mono = true })
	r.twin = twin
	if type(value) == "boolean" then
		r.sync = Kit.Toggle(slot, value, function(v) write(r, v) end)
	else
		local _, set = Kit.Field(slot, consoleValue(value), function(text)
			local ok, why = Config.Set(key, text)
			if not ok then notify(tostring(why), C.warn) end
			return consoleValue(Config.Values[key])
		end, { width = 170 })
		r.sync = function(v) set(consoleValue(v)) end
	end
	follow(r)
	if twin then
		r.actions = function()
			local list = { { "Open on " .. twin.page.title, function() selectPage(twin.page) task.defer(inspect, twin) end } }
			if not r.isDefault() then table.insert(list, { "Reset to " .. consoleValue(Config.GetDefault(key)), resetRow }) end
			return list
		end
	end
	return r
end

local function ensureAdvanced()
	local keys = clientCvars()
	if #keys == S.advancedCount then return end
	S.advancedCount = #keys

	-- Out with the old rows, and whatever they were listening to.
	local keep = {}
	for _, r in ipairs(Rows) do
		if r.page == advancedPage then
			for _, fn in ipairs(r.cleanup or {}) do pcall(fn) end
			r.frame:Destroy()
		else
			table.insert(keep, r)
		end
	end
	table.clear(Rows)
	for _, r in ipairs(keep) do table.insert(Rows, r) end
	table.clear(advancedPage.rows)
	for _, inst in ipairs(advancedPage.built) do inst:Destroy() end
	table.clear(advancedPage.built)

	local grouped, order = {}, {}
	for _, key in ipairs(keys) do
		local name = groupOf(key)
		if not grouped[name] then grouped[name] = {} table.insert(order, name) end
		table.insert(grouped[name], key)
	end
	table.sort(order)

	local saved = { build.page, build.section }
	build.page = advancedPage
	for _, name in ipairs(order) do
		section(("%s  (%d)"):format(name, #grouped[name]))
		for _, key in ipairs(grouped[name]) do advancedRow(key) end
	end
	build.page, build.section = saved[1], saved[2]
end

--=====================================================================
-- DETAILS PANE
--=====================================================================

local function labelFor(cvar)
	local r = CvarRow[cvar]
	return r and r.label or cvar
end

local function setText(label, text)
	if label == UI.desc and text ~= nil and text ~= "" then text = "▸  " .. text end
	label.Text = text or ""
	label.Visible = text ~= nil and text ~= ""
end

local function setFacts(list)
	list = list or {}
	for i, line in ipairs(UI.facts) do
		local f = list[i]
		line.frame.Visible = f ~= nil
		if f then
			line.key.Text = f[1]
			line.value.Text = f[2]
		end
	end
	UI.factsFrame.Visible = #list > 0
	UI.rule.Visible = #list > 0
end

local function setActions(list)
	list = list or {}
	for i, b in ipairs(UI.actions) do
		local a = list[i]
		b.Visible = a ~= nil
		UI.actionFns[i] = nil
		if a then
			b.Text = a[1]
			local fn = a[2]
			UI.actionFns[i] = function()
				if fn == resetRow then resetRow(S.inspected) else fn() end
				refreshSoon()
			end
		end
	end
end

local function cvarFacts(r)
	local list = { { "Console", r.cvar } }
	local value, default = Config.Values[r.cvar], Config.GetDefault(r.cvar)
	if r.options then
		local function name(v)
			for _, opt in ipairs(r.options) do if opt.value == v then return opt.label end end
			return show(v)
		end
		table.insert(list, { "Now", name(value) })
		table.insert(list, { "Default", name(default) })
	elseif r.range and r.range[3] then
		table.insert(list, { "Now", r.range[3](value) })
		table.insert(list, { "Default", r.range[3](default) })
		table.insert(list, { "Range", r.range[3](r.range[1]) .. " to " .. r.range[3](r.range[2]) })
	else
		table.insert(list, { "Now", show(value) })
		table.insert(list, { "Default", show(default) })
	end
	return list
end

paintInspector = function()
	local r = S.inspected
	if r and not r.frame.Parent then r = nil end

	if not r then
		setText(UI.warn, nil)
		setText(UI.needs, nil)
		setFacts(nil)
		setActions(nil)
		if S.searching then
			local count = #S.moved
			UI.crumb.Text = "SEARCH  ·  " .. (count == 1 and "1 SETTING" or ("%d SETTINGS"):format(count))
			setText(UI.title, count == 1 and "1 setting" or ("%d settings"):format(count))
			setText(UI.desc, ("match \"%s\". Point at one to read about it; click a heading to open its page."):format(UI.search.Text))
			setText(UI.extra, nil)
			return
		end
		local pg = S.current
		if not pg then return end
		UI.crumb.Text = string.upper(pg.group or "")
		setText(UI.title, pg.title)
		setText(UI.desc, pg.blurb)
		local countable = 0
		for _, row in ipairs(pg.rows) do
			if row.isDefault and not row.noCount then countable += 1 end
		end
		if countable > 0 and not pg.uncounted then
			setText(UI.extra, pg.changed == 0 and "Everything here is at its default."
				or ("%d of %d changed here."):format(pg.changed, countable))
		else
			setText(UI.extra, nil)
		end
		return
	end

	UI.crumb.Text = string.upper(r.page.title .. (r.section and ("  ›  " .. r.section) or ""))
	setText(UI.title, r.label)
	setText(UI.desc, r.desc)
	setText(UI.extra, r.extra and r.extra() or nil)
	setText(UI.warn, r.lock or (r.warn and r.warn()) or nil)
	setText(UI.needs, (r.needs and not active(Config.Values[r.needs]))
		and ("Only matters while \"%s\" is on."):format(labelFor(r.needs)) or nil)

	if r.facts then
		setFacts(r.facts())
	elseif r.cvar then
		setFacts(cvarFacts(r))
	else
		setFacts(nil)
	end

	if r.actions then
		setActions(r.actions())
	elseif r.isDefault and r.cvar and not r.isDefault() and not r.lock then
		local text = r.range and r.range[3] and r.range[3](Config.GetDefault(r.cvar))
			or show(Config.GetDefault(r.cvar))
		if r.options then
			for _, opt in ipairs(r.options) do
				if opt.value == Config.GetDefault(r.cvar) then text = opt.label end
			end
		end
		setActions({ { "Reset to " .. text, resetRow } })
	else
		setActions(nil)
	end
end

-- A row's name at rest: greyed while what it needs is off.
local function titleColour(r)
	if r.needs and not active(Config.Values[r.needs]) then return C.faint end
	return C.text
end

-- The row you are on: lit warm, its name in orange.
local function unlight(r)
	if not (r and r.frame) then return end
	Kit.Tween(r.frame, Kit.HOVER, { BackgroundTransparency = 1 })
	if r.title then r.title.TextColor3 = titleColour(r) end
end

inspect = function(r)
	if S.inspected ~= r then
		unlight(S.inspected)
		S.inspected = r
		if r then
			Kit.Tween(r.frame, Kit.HOVER, { BackgroundTransparency = 0.45 })
			if r.title then r.title.TextColor3 = C.accent end
		end
	end
	paintInspector()
end

resetRow = function(r)
	if not r or not r.reset then return end
	r.reset()
	if r.paint then r.paint() end
	notify(("%s is back to its default."):format(r.label))
	refreshSoon()
end

--=====================================================================
-- STATUS, COUNTS, NOTICES
--=====================================================================

local function saveState()
	if not SettingsSave or not SettingsSave.Status then
		return "Settings last until you leave.", C.faint, "There is no save module here, so settings last until you leave."
	end
	local st = SettingsSave.Status()
	if st.state == "unavailable" then
		return "Not saving: the save service did not answer.", C.warn,
			"The server never answered, so nothing is being kept. Changes last until you leave."
	end
	if st.state == "loading" then
		return "Loading your saved settings...", C.warn, "Your saved settings are on their way from the server."
	end
	if Config.Values.cl_save_settings == false then
		return "Not saving: turned off under Changes.", C.faint,
			"Saving is off. What was saved before stays saved and comes back next time; changes from now on are not kept."
	end
	if st.store == "off" then
		return "This server does not save settings.", C.faint, "This server has saving turned off (sv_save 0). Changes last until you leave."
	end
	if st.store == "memory" then
		return "Kept for this session only.", C.warn,
			"This server cannot reach saved data -- a Studio test without API access, most likely -- so changes last until you leave."
	end
	if st.state == "pending" then
		return "Saving...", C.warn, "Your latest change is about to be saved."
	end
	return "Saved to your account.", C.good,
		"Your settings and key binds are saved to your account a couple of seconds after each change, and come back when you join any server of this game."
end

local function paintStatus()
	local text, colour, long = saveState()
	if UI.saveCard then UI.saveCard.Text = long end
	if S.notice and os.clock() < S.noticeUntil then
		UI.status.Text = S.notice
		UI.status.TextColor3 = S.noticeColour or C.text
		UI.statusDot.BackgroundColor3 = S.noticeColour or C.accent
		return
	end
	local total = S.total or 0
	UI.status.Text = text .. "   ·   " .. (total == 0 and "everything at its defaults"
		or (total == 1 and "1 setting changed" or ("%d settings changed"):format(total)))
	UI.status.TextColor3 = C.dim
	UI.statusDot.BackgroundColor3 = colour
end

notify = function(text, colour)
	S.notice, S.noticeColour, S.noticeUntil = text, colour, os.clock() + 4
	paintStatus()
end

local function paintBadge(pg)
	if S.searching then
		pg.badge.Visible = pg.matches > 0
		pg.badge.Text = tostring(pg.matches)
		pg.badge.TextColor3 = C.text
		pg.label.TextColor3 = (pg.matches > 0) and C.dim or C.faint
	else
		pg.badge.Visible = pg.changed > 0
		pg.badge.Text = tostring(pg.changed)
		pg.badge.TextColor3 = C.accent
		pg.label.TextColor3 = (S.current == pg) and C.accent or C.dim
	end
end

local function paintResetPage()
	local n = S.current and S.current.changed or 0
	if S.searching or not S.current or S.current.uncounted then n = 0 end
	if S.armed and n > 0 then
		UI.resetPage.Text = ("RESET %d? CLICK AGAIN"):format(n)
		UI.resetPage.TextColor3 = C.danger
	else
		S.armed = false
		UI.resetPage.Text = n > 0 and ("RESET PAGE (%d)"):format(n) or "RESET PAGE"
		UI.resetPage.TextColor3 = n > 0 and C.text or C.faint
	end
end

-- Every changed setting, wherever it lives, as a list with its value and
-- default. Rebuilt while the Changes page is showing.
local function rebuildChanges()
	if not UI.diff then return end
	for _, child in ipairs(UI.diff:GetChildren()) do
		if child:IsA("GuiObject") then child:Destroy() end
	end
	local n = 0
	for _, pg in ipairs(PageList) do
		for _, r in ipairs(pg.rows) do
			local counts = r.isDefault and not r.noCount and not (pg.advanced and r.twin) and not r.lock
			if counts and not r.isDefault() then
				n += 1
				local line = make("Frame", {
					BackgroundColor3 = C.raised, BackgroundTransparency = 0.7, BorderSizePixel = 0,
					Size = UDim2.new(1, 0, 0, 34), LayoutOrder = n, Parent = UI.diff,
				})
				Kit.Corner(line, 6)
				local go = make("TextButton", {
					AutoButtonColor = false, BackgroundTransparency = 1,
					Position = UDim2.fromOffset(10, 0), Size = UDim2.new(0.5, -10, 1, 0),
					Font = Enum.Font.Gotham, TextSize = 13, TextColor3 = C.text,
					TextXAlignment = Enum.TextXAlignment.Left, TextTruncate = Enum.TextTruncate.AtEnd,
					RichText = true,
					Text = ('<font color="#848B98">%s  ›</font>  %s'):format(rich(pg.title), rich(r.label)),
					Parent = line,
				})
				local now = r.valueText and r.valueText() or (r.cvar and (r.range and r.range[3]
					and r.range[3](Config.Values[r.cvar]) or show(Config.Values[r.cvar]))) or ""
				local was = r.defaultText and r.defaultText() or (r.cvar and (r.range and r.range[3]
					and r.range[3](Config.GetDefault(r.cvar)) or show(Config.GetDefault(r.cvar)))) or ""
				local value = Kit.Label(line, ("%s  <font color=\"#58606A\">was %s</font>"):format(rich(now), rich(was)), C.warn, 12)
				value.Font = Enum.Font.Code
				value.Position = UDim2.new(0.5, 4, 0, 0)
				value.Size = UDim2.new(0.5, -86, 1, 0)
				value.TextTruncate = Enum.TextTruncate.AtEnd
				local undo = Kit.Button(line, "Reset", "normal", function() resetRow(r) end)
				undo.AnchorPoint = Vector2.new(1, 0.5)
				undo.Position = UDim2.new(1, -6, 0.5, 0)
				undo.Size = UDim2.fromOffset(64, 24)
				undo.TextSize = 12
				go.MouseEnter:Connect(function() Kit.Tween(go, Kit.HOVER, { TextColor3 = C.accent }) end)
				go.MouseLeave:Connect(function() Kit.Tween(go, Kit.HOVER, { TextColor3 = C.text }) end)
				local target = r
				go.Activated:Connect(function()
					selectPage(target.page)
					task.defer(function()
						local fr = target.page.frame
						local scale = (panel:FindFirstChildOfClass("UIScale") or { Scale = 1 }).Scale
						local y = (target.frame.AbsolutePosition.Y - fr.AbsolutePosition.Y) / scale + fr.CanvasPosition.Y
						fr.CanvasPosition = Vector2.new(0, math.max(0, y - fr.AbsoluteSize.Y / scale * 0.35))
						inspect(target)
					end)
				end)
			end
		end
	end
	if n == 0 then
		local none = Kit.Label(UI.diff, "Nothing. Every setting and key is as the game ships it.", C.faint, 13)
		none.Size = UDim2.new(1, 0, 0, 30)
		Kit.Pad(none, 0, 10, 10, 0)
		none.LayoutOrder = 1
	end
end

local function refreshAll()
	S.dirty = false
	local total = 0
	for _, pg in ipairs(PageList) do
		local n = 0
		for _, r in ipairs(pg.rows) do
			local changed = r.isDefault ~= nil and not r.isDefault()
			r.dot.Visible = changed and not r.lock
			if changed and not r.noCount and not r.lock then
				n += 1
				if not (pg.advanced and r.twin) then total += 1 end
			end
			if r.needs then
				r.title.TextColor3 = (r == S.inspected) and C.accent or titleColour(r)
			end
		end
		-- Every setting duplicates the curated pages; its count is only the
		-- settings that live nowhere else.
		if pg.advanced then
			n = 0
			for _, r in ipairs(pg.rows) do
				if not r.twin and r.isDefault and not r.isDefault() then n += 1 end
			end
		end
		pg.changed = n
		paintBadge(pg)
	end
	S.total = total
	-- The Changes page's count is everything, wherever it is.
	changesPage.changed = total
	paintBadge(changesPage)
	paintStatus()
	paintResetPage()
	if S.current == changesPage then rebuildChanges() end
	if S.open then paintInspector() end
end

refreshSoon = function()
	if S.dirty or not S.open then return end
	S.dirty = true
	task.defer(refreshAll)
end

Config.OnAnyChange(function() refreshSoon() end)

--=====================================================================
-- NAVIGATION AND SEARCH
--=====================================================================

local function restoreRows()
	for _, r in ipairs(S.moved) do
		r.frame.Parent = r.home
		r.frame.LayoutOrder = r.order
		-- Back on its page: hidden again if it is advanced and that is off.
		r.frame.Visible = not r.advanced or showingAdvanced()
	end
	table.clear(S.moved)
	for _, h in ipairs(S.headers) do h:Destroy() end
	table.clear(S.headers)
end

local function clearSearch()
	if S.clearing then return end
	S.clearing = true
	restoreRows()
	S.searching = false
	UI.results.Visible = false
	UI.searchClear.Visible = false
	UI.searchHint.Visible = true
	if UI.search.Text ~= "" then UI.search.Text = "" end
	S.clearing = false
	if S.current then S.current.frame.Visible = true end
	for _, pg in ipairs(PageList) do paintBadge(pg) end
	paintResetPage()
	paintInspector()
end

selectPage = function(pg)
	if not pg then return end
	if S.searching then clearSearch() end
	S.current = pg
	S.armed = false
	for _, p in ipairs(PageList) do
		local on = p == pg
		p.frame.Visible = on
		p.bar.Visible = on
		paintBadge(p)
	end
	-- Its tab turned to the middle of the strip.
	task.defer(function()
		local strip = UI.side
		if S.current ~= pg or not pg.button.Parent then return end
		local scale = (panel:FindFirstChildOfClass("UIScale") or { Scale = 1 }).Scale
		local x = (pg.button.AbsolutePosition.X - strip.AbsolutePosition.X) / scale + strip.CanvasPosition.X
		local w = pg.button.AbsoluteSize.X / scale
		local view = strip.AbsoluteSize.X / scale
		Kit.Tween(strip, Kit.OPEN, { CanvasPosition = Vector2.new(math.max(0, x + w / 2 - view / 2), 0) })
	end)
	if pg == advancedPage then ensureAdvanced() refreshAll() end
	if pg == changesPage then rebuildChanges() end
	if S.inspected then
		unlight(S.inspected)
		S.inspected = nil
	end
	paintInspector()
	paintResetPage()
end

local function headerFor(pg, sectionName, order)
	local h = make("TextButton", {
		AutoButtonColor = false, BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 34), LayoutOrder = order, Selectable = false,
		Font = Enum.Font.GothamBold, TextSize = 11, TextColor3 = C.faint,
		TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Bottom,
		Text = string.upper(pg.title .. (sectionName and ("  ›  " .. sectionName) or "")),
		Parent = UI.results,
	})
	Kit.Pad(h, 0, 8, 8, 6)
	h.MouseEnter:Connect(function() Kit.Tween(h, Kit.HOVER, { TextColor3 = C.accent }) end)
	h.MouseLeave:Connect(function() Kit.Tween(h, Kit.HOVER, { TextColor3 = C.faint }) end)
	h.Activated:Connect(function() selectPage(pg) end)
	table.insert(S.headers, h)
end

local function haystack(r)
	if not r.hay then
		r.hay = string.lower(table.concat({
			r.label or "", r.desc or "", r.cvar or "", r.command or "",
			r.page.title, r.section or "", r.keywords or "",
		}, " "))
	end
	if r.search then return r.hay .. " " .. r.search() end
	return r.hay
end

local function runSearch(query)
	restoreRows()
	local q = string.lower(query:match("^%s*(.-)%s*$") or "")
	if q == "" then clearSearch() return end

	S.searching = true
	UI.searchClear.Visible = true
	UI.searchHint.Visible = false
	local words = {}
	for word in q:gmatch("%S+") do table.insert(words, word) end

	local order = 0
	for _, pg in ipairs(PageList) do
		pg.matches = 0
		local lastSection = false
		for _, r in ipairs(pg.rows) do
			-- A setting on a curated page is found there, not twice.
			if not (pg.advanced and r.twin) then
				local hay = haystack(r)
				local hit = true
				for _, word in ipairs(words) do
					if not hay:find(word, 1, true) then hit = false break end
				end
				if hit then
					if r.section ~= lastSection then
						order += 1
						headerFor(pg, r.section, order)
						lastSection = r.section
					end
					order += 1
					r.frame.LayoutOrder = order
					r.frame.Parent = UI.results
					r.frame.Visible = true   -- found, advanced or not
					table.insert(S.moved, r)
					pg.matches += 1
				end
			end
		end
	end

	if #S.moved == 0 then
		local none = Kit.Label(UI.results, ("Nothing matches \"%s\". Try fewer words, or a console name such as sensitivity. In the console, find %s searches commands too.")
			:format(query, words[1] or ""), C.faint, 13)
		none.Size = UDim2.new(1, 0, 0, 0)
		none.AutomaticSize = Enum.AutomaticSize.Y
		none.TextWrapped = true
		none.LayoutOrder = 1
		Kit.Pad(none, 16, 8, 8, 0)
		table.insert(S.headers, none)
	end

	for _, pg in ipairs(PageList) do pg.frame.Visible = false paintBadge(pg) end
	UI.results.Visible = true
	UI.results.CanvasPosition = Vector2.zero
	if S.inspected then
		unlight(S.inspected)
		S.inspected = nil
	end
	paintResetPage()
	paintInspector()
end

UI.search:GetPropertyChangedSignal("Text"):Connect(function()
	if S.clearing then return end
	if S.stripSlash then
		S.stripSlash = false
		if UI.search.Text == "/" then UI.search.Text = "" return end
	end
	if not S.advancedBuilt then
		S.advancedBuilt = true
		ensureAdvanced()
	end
	runSearch(UI.search.Text)
end)
UI.searchClear.Activated:Connect(function() clearSearch() end)

-- The next or previous page, for the arrows, Q / E and the shoulder buttons.
local function stepPage(direction)
	if #PageList == 0 then return end
	local at = table.find(PageList, S.current) or 1
	-- Past the pages hidden while ADVANCED is off.
	for _ = 1, #PageList do
		at = (at - 1 + direction) % #PageList + 1
		if PageList[at].button.Visible then break end
	end
	selectPage(PageList[at])
	if GuiService.SelectedObject then GuiService.SelectedObject = PageList[at].button end
end
UI.prevTab.Activated:Connect(function() stepPage(-1) end)
UI.nextTab.Activated:Connect(function() stepPage(1) end)

--=====================================================================
-- RESET BUTTONS
--=====================================================================

UI.resetPage.Activated:Connect(function()
	local pg = S.current
	if not pg or S.searching or pg.uncounted then return end
	if (pg.changed or 0) == 0 then
		notify("Nothing to reset on this page.")
		return
	end
	-- Asked twice: a page of keybinds is a lot to lose to one stray click.
	if not S.armed then
		S.armed = true
		paintResetPage()
		task.delay(3, function()
			if S.armed then S.armed = false paintResetPage() end
		end)
		return
	end
	S.armed = false
	local n = 0
	for _, r in ipairs(pg.rows) do
		if r.isDefault and r.reset and not r.lock and not (pg.advanced and r.twin) and not r.isDefault() then
			r.reset()
			n += 1
		end
	end
	for _, r in ipairs(bindRows) do r.paint() end
	notify(("%s: %d back to the defaults."):format(pg.title, n))
	refreshSoon()
end)

UI.resetEvery.Activated:Connect(function()
	if not S.everyArmed then
		S.everyArmed = true
		UI.resetEvery.Text = "SURE? CLICK AGAIN"
		task.delay(3, function()
			if S.everyArmed then
				S.everyArmed = false
				UI.resetEvery.Text = "RESET EVERYTHING"
			end
		end)
		return
	end
	S.everyArmed = false
	UI.resetEvery.Text = "RESET EVERYTHING"
	local n = 0
	for _, key in ipairs(clientCvars()) do
		if key ~= "cl_save_settings" and not same(Config.Values[key], Config.GetDefault(key)) then
			Config.Set(key, Config.GetDefault(key))
			n += 1
		end
	end
	if Input then
		Input.UnbindAll()
		Input.BindDefaults()
	end
	notify(("Every setting back to the defaults (%d changed), and every key."):format(n), C.good)
	refreshSoon()
end)

--=====================================================================
-- A CONTROLLER, ROW BY ROW
--=====================================================================
-- Left to Roblox, a pad's up and down went to whatever control was nearest
-- -- and every row's control sits somewhere else (a switch far right, a
-- slider in the middle, a set of choices wide), so down skipped rows or
-- jumped sideways. So the page (or the search results) is worked out as
-- lines, top to bottom -- each row, or each line of a block's buttons --
-- every time the selection moves: up and down go straight to the line
-- above or below, up off the first line to the page's tab. A
-- value's own control keeps left and right to change it (MenuKit.PadSteps).
--
--   up / down      the row above / below          LT / RT  six rows up / down
--   left / right   change it                      A        press it
--   X              back to its default            Y        search
--   LB / RB        the page before / after        B        up to the tabs,
--                                                          then close

local function bodyNow()
	if S.searching then return UI.results end
	return S.current and S.current.frame or nil
end

local function shownIn(d, container)
	local node = d
	while node and node ~= container do
		if node:IsA("GuiObject") and not node.Visible then return false end
		node = node.Parent
	end
	return node == container
end

local padLines = {}
local function workOutLines()
	local container = bodyNow()
	local lines = {}
	if not (container and container.Visible) then return lines end
	for _, child in ipairs(container:GetChildren()) do
		if child:IsA("GuiObject") and child.Visible then
			local targets = {}
			for _, d in ipairs(child:GetDescendants()) do
				if (d:IsA("GuiButton") or d:IsA("TextBox")) and d.Selectable and shownIn(d, container) then
					table.insert(targets, d)
				end
			end
			if (child:IsA("GuiButton") or child:IsA("TextBox")) and child.Selectable then table.insert(targets, child) end
			table.sort(targets, function(a, b)
				if math.abs(a.AbsolutePosition.Y - b.AbsolutePosition.Y) > 6 then
					return a.AbsolutePosition.Y < b.AbsolutePosition.Y
				end
				return a.AbsolutePosition.X < b.AbsolutePosition.X
			end)
			-- One line per height (a block can hold several).
			local line = nil
			for _, t in ipairs(targets) do
				if not line or math.abs(t.AbsolutePosition.Y - line.y) > 6 then
					line = { y = t.AbsolutePosition.Y, order = child.LayoutOrder, targets = {} }
					table.insert(lines, line)
				end
				table.insert(line.targets, t)
			end
		end
	end
	table.sort(lines, function(a, b)
		if a.order ~= b.order then return a.order < b.order end
		return a.y < b.y
	end)
	return lines
end

local function linkLines()
	local lines = workOutLines()
	padLines = lines
	local side = (not S.searching and S.current) and S.current.button or nil
	for i, line in ipairs(lines) do
		local up = lines[i - 1] and lines[i - 1].targets[1] or nil
		local down = lines[i + 1] and lines[i + 1].targets[1] or nil
		for _, t in ipairs(line.targets) do
			t.NextSelectionUp = up
			t.NextSelectionDown = down
		end
		local first = line.targets[1]
		if first.NextSelectionLeft ~= first then first.NextSelectionLeft = side end
	end
	-- The tabs are above the page: up from its first row to its tab, down
	-- from the tab into the page.
	if lines[1] and side then
		for _, t in ipairs(lines[1].targets) do t.NextSelectionUp = side end
	end
	if S.current then
		S.current.button.NextSelectionDown = lines[1] and lines[1].targets[1] or nil
	end
end

local linkQueued = false
local function linkSoon()
	if linkQueued then return end
	linkQueued = true
	task.delay(0.03, function()
		linkQueued = false
		if S.open then linkLines() end
	end)
end

local function lineOf(sel)
	for i, line in ipairs(padLines) do
		for _, t in ipairs(line.targets) do
			if t == sel then return i end
		end
	end
	return nil
end

-- Into the page from its name (A, or right): its first line.
padEnter = function()
	linkLines()
	local first = padLines[1] and padLines[1].targets[1]
	if first then GuiService.SelectedObject = first end
end

-- LT / RT: six lines up or down.
local function padJump(direction)
	linkLines()
	local at = lineOf(GuiService.SelectedObject)
	if not at then
		if padLines[1] then GuiService.SelectedObject = padLines[1].targets[1] end
		return
	end
	local to = math.clamp(at + direction * 6, 1, #padLines)
	if padLines[to] then GuiService.SelectedObject = padLines[to].targets[1] end
end

GuiService:GetPropertyChangedSignal("SelectedObject"):Connect(function()
	if S.open then linkSoon() end
end)

-- What is selected, plainly: a ring in the accent colour round it, rather
-- than Roblox's thin default.
do
	local ring = Instance.new("Frame")
	ring.Name = "PadRing"
	ring.BackgroundTransparency = 1
	ring.Size = UDim2.fromScale(1, 1)
	local stroke = Instance.new("UIStroke")
	stroke.Color = C.accent
	stroke.Thickness = 1
	stroke.Parent = ring
	local function ringOn(d)
		if d:IsA("GuiObject") then d.SelectionImageObject = ring end
	end
	for _, d in ipairs(panel:GetDescendants()) do ringOn(d) end
	panel.DescendantAdded:Connect(ringOn)
end

--=====================================================================
-- OPEN / CLOSE
--=====================================================================

local escapeListener

local function hide()
	if not S.open then return end
	S.open = false
	if gui.Enabled then UiSound.Menu("back") end
	gui:SetAttribute("SettingsOpen", nil)
	if escapeListener then escapeListener:Disconnect() escapeListener = nil end
	if S.searching then clearSearch() end
	if SettingsSave and SettingsSave.Flush then pcall(SettingsSave.Flush) end
	closePanel()
	-- A pad's selection goes back to the button that opened the panel,
	-- rather than staying on a row that is no longer on screen.
	-- (Opened over a pack's screen that covers the menu: back to nothing,
	-- and that screen picks its own.)
	local sel = GuiService.SelectedObject
	if sel and sel:IsDescendantOf(panel) then
		local covered = gui:GetAttribute("Covered") == true
		GuiService.SelectedObject = (button:IsA("GuiButton") and not covered) and button or nil
	end
end

UI.done.Activated:Connect(hide)
UI.close.Activated:Connect(hide)

-- The keys along the bottom, for whichever you are using: a key's name in
-- amber, what it does in white.
local function key(name) return ('<font color="%s">%s</font>'):format(KEY_HEX, name) end
local function paintTips()
	local pad = Input and Input.UsingPad and Input.UsingPad()
	local write, mark = ButtonIcons.Write, ButtonIcons.Mark
	write(UI.done, (pad and key(mark("buttonb")) or key("BACKSPACE")) .. " BACK")
	write(UI.tabKey, (pad and key(mark("buttonl1") .. " " .. mark("buttonr1")) or key("Q E")) .. " PAGE")
	write(UI.searchKey, (pad and key(mark("buttony")) or key("/")) .. " SEARCH")
	write(UI.resetKey, (pad and key(mark("buttonx")) or key("R")) .. " RESET TO DEFAULT")
	write(UI.advancedKey, (pad and (key(mark("buttonl3")) .. " ") or "") .. "ADVANCED: " .. (showingAdvanced() and "ON" or "OFF"))
	UI.tips.Text = ""
end
if Input and Input.DeviceChanged then
	Input.DeviceChanged:Connect(function()
		if S.open then paintTips() end
	end)
end

-- ADVANCED off: each page's everyday settings (BASIC) and its own
-- buttons, binds and previews; its sections and notes with nothing left
-- in them hidden too, and a line at the bottom saying how many more there
-- are. Pages with nothing everyday on them (ADVANCED_PAGES, Every setting)
-- leave the tab strip. On: everything, as it always was.
applyAdvanced = function()
	local all = showingAdvanced()
	for _, pg in ipairs(PageList) do
		if pg.advanced then
			pg.button.Visible = all
		else
			local live, has, hidden, total = {}, {}, 0, 0
			for _, r in ipairs(pg.rows) do
				local show = all or not r.advanced
				if r.frame.Parent == r.home then r.frame.Visible = show end
				total += 1
				has[r.section or false] = true
				if show then live[r.section or false] = true else hidden += 1 end
			end
			for _, sec in ipairs(pg.sections or {}) do
				sec.holder.Visible = all or live[sec.name] == true or not has[sec.name]
			end
			for _, n in ipairs(pg.notes or {}) do
				n.inst.Visible = all or n.section == nil or live[n.section] == true or not has[n.section]
			end
			pg.button.Visible = all or (not ADVANCED_PAGES[pg.id] and (total == 0 or hidden < total))
			if pg.id ~= "changes" then
				if not pg.more then
					local b = make("TextButton", {
						AutoButtonColor = false, BackgroundTransparency = 1, Selectable = true,
						Size = UDim2.new(1, 0, 0, 40), FontFace = CONDENSED, TextSize = 17,
						TextColor3 = C.faint, TextXAlignment = Enum.TextXAlignment.Left, Text = "",
					})
					Kit.Pad(b, 0, 26, 8, 0)
					Kit.Order(pg.frame, b)
					b.Parent = pg.frame
					b.MouseEnter:Connect(function() b.TextColor3 = C.accent end)
					b.MouseLeave:Connect(function() b.TextColor3 = C.faint end)
					b.Activated:Connect(function() Config.Set("cl_settings_advanced", true) end)
					pg.more = b
				end
				pg.more.Visible = not all and hidden > 0
				pg.more.Text = ("+ %d MORE ON THIS PAGE -- SHOW ADVANCED SETTINGS"):format(hidden)
			end
		end
	end
	if S.current and not S.current.button.Visible then
		for _, pg in ipairs(PageList) do
			if pg.button.Visible then selectPage(pg) break end
		end
	end
	if UI.advancedKey then paintTips() end
end

UI.advancedKey.Activated:Connect(function()
	Config.Set("cl_settings_advanced", not showingAdvanced())
end)
Config.OnChange("cl_settings_advanced", function()
	applyAdvanced()
	if S.open then
		notify(showingAdvanced() and "Advanced settings shown: every setting on every page."
			or "Advanced settings hidden: just the everyday ones. Search still finds everything.")
	end
end)

local function showSettings()
	if S.open then return end
	S.open = true
	gui:SetAttribute("SettingsOpen", true)
	openPanel()
	paintTips()

	-- Every time: a pack that started since may have defined settings.
	S.advancedBuilt = true
	ensureAdvanced()
	applyAdvanced()
	selectPage((S.current and S.current.button.Visible) and S.current or PageList[1])
	refreshAll()

	escapeListener = UserInputService.InputBegan:Connect(function(input, processed)
		-- A rebind is waiting for exactly these keys: Escape cancels it there,
		-- and must not also close the panel.
		if S.capturing then return end
		local kc = input.KeyCode
		-- A controller's press is this panel's while it is up, and nobody's after it: the B
		-- that closes it went back in the menu under it too.
		if string.find(input.UserInputType.Name, "^Gamepad") and not Press.Take(input) then return end

		if kc == Enum.KeyCode.ButtonB then
			if S.searching then clearSearch() return end
			-- In a page: back to its name in the list first; from there, out.
			local sel = GuiService.SelectedObject
			local body = bodyNow()
			if sel and body and sel:IsDescendantOf(body) and S.current then
				GuiService.SelectedObject = S.current.button
				return
			end
			hide()
			return
		elseif kc == Enum.KeyCode.ButtonL1 or kc == Enum.KeyCode.ButtonR1 then
			stepPage(kc == Enum.KeyCode.ButtonR1 and 1 or -1)
			return
		elseif kc == Enum.KeyCode.ButtonL2 or kc == Enum.KeyCode.ButtonR2 then
			padJump(kc == Enum.KeyCode.ButtonR2 and 1 or -1)
			return
		elseif kc == Enum.KeyCode.ButtonX then
			-- The selected setting back to its default.
			local r = S.inspected
			if r and r.reset and not (r.isDefault and r.isDefault()) and not r.lock then
				resetRow(r)
			elseif r and r.label then
				notify(("%s is already at its default."):format(r.label))
			end
			return
		elseif kc == Enum.KeyCode.ButtonY then
			task.defer(function() UI.search:CaptureFocus() end)
			return
		elseif kc == Enum.KeyCode.ButtonL3 then
			Config.Set("cl_settings_advanced", not showingAdvanced())
			return
		end

		if kc == Enum.KeyCode.Escape then
			-- Out of the search first, then out of the panel.
			if S.searching or UI.search:IsFocused() then
				UI.search:ReleaseFocus()
				clearSearch()
				return
			end
			local focused = UserInputService:GetFocusedTextBox()
			if focused and focused ~= UI.search then return end
			Press.Take(input)
			hide()
			return
		end

		-- BACKSPACE is Back, like B on a pad: out of a search, then out of
		-- the panel. Not while typing, where it deletes a letter as usual.
		if kc == Enum.KeyCode.Backspace then
			if Typing.Now() or not Press.Take(input) then return end
			if S.searching then clearSearch() return end
			hide()
			return
		end

		if processed or Typing.Now() then return end
		local ctrl = UserInputService:IsKeyDown(Enum.KeyCode.LeftControl)
			or UserInputService:IsKeyDown(Enum.KeyCode.RightControl)
		if kc == Enum.KeyCode.Slash or (ctrl and kc == Enum.KeyCode.F) then
			S.stripSlash = kc == Enum.KeyCode.Slash
			task.defer(function() UI.search:CaptureFocus() end)
		elseif kc == Enum.KeyCode.Q or kc == Enum.KeyCode.E then
			stepPage(kc == Enum.KeyCode.E and 1 or -1)
		elseif kc == Enum.KeyCode.R and not ctrl then
			-- What you are on, back to its default (the hint's button).
			UI.resetInspected()
		end
	end)

	-- Picked from the pad, the selection moves into the panel with it.
	if GuiService.SelectedObject then
		task.defer(function()
			-- (Once A is up: it presses what is selected then.)
			Press.WhenUp(function()
				if S.open and S.current then GuiService.SelectedObject = S.current.button end
			end)
		end)
	end

	-- The footer's save state and any live readout, while open.
	task.spawn(function()
		while S.open do
			paintStatus()
			if S.inspected and S.inspected.live then paintInspector() end
			task.wait(0.5)
		end
	end)
end

button.Activated:Connect(showSettings)

-- FROM ANYWHERE (Glacier.OpenSettings): a pack's own screen -- the Zombies
-- lobby -- opens Options too. The menu is put up for it if it is down.
do
	local opener = gui:FindFirstChild("OpenSettings")
	if not (opener and opener:IsA("BindableEvent")) then
		opener = Instance.new("BindableEvent")
		opener.Name = "OpenSettings"
		opener.Parent = gui
	end
	opener.Event:Connect(function()
		if not gui.Enabled then gui.Enabled = true end
		showSettings()
	end)
end

-- The panel is a child of the menu, so it goes when the menu goes. Without
-- this it would survive a spawn and sit over the running game.
gui:GetPropertyChangedSignal("Enabled"):Connect(function()
	if not gui.Enabled then hide() end
end)
