-- LocalScript: ModMenu
-- Parent: PlayerGui  (it builds its own ScreenGui; the parent needs no children)
--
-- A MOD MENU in the style of the console mod menus of the late 2000s: a
-- dark bar down the side of the screen, a big title in the menu's colour,
-- white options with a coloured bar behind the one you are on, ON/OFF
-- beside the toggles, and messages fed in at the bottom left as you use
-- it. Driven by the GAME'S OWN BUTTONS, which still do their own thing:
-- aim scrolls up, fire down, use picks, melee goes back (and closes it from
-- the first page); the arrow keys too (Right / Enter picks, Left /
-- Backspace back). A choice (game speed, the menu's colour) is a submenu of
-- its values.
--
-- OPENED WITH A COMBO, as those menus were: hold AIM and press MELEE (right
-- mouse + V; L2 + R3) -- the quick melee is the knife. cl_modmenu_combo
-- picks another (aim+inspect, crouch+inspect, aim+use); `modmenu` opens it
-- from the console or a bind. The same combo closes it. With aim + melee
-- the knife swings as it opens or closes, as it did in those menus; an
-- inspect that opens it is not also an inspect.
--
-- A CHEAT: it opens only with sv_cheats 1 AND sv_modmenu 1. Everything it
-- does is an ordinary console command or cvar (god, noclip, give,
-- host_timescale, npc_create, wedit_mod...), so the server's own rules
-- still decide; the menu is a faster way to type them.
--
-- While it is open, the d-pad's own binds (scores, drop, inspect, third
-- person) are held off, and on a controller A and B too; you still move and
-- look.
--
-- IN THREE FILES: this one (the look, the feed, levels, and the menu
-- itself: drawing, scrolling, picking, opening), Effects (what it does on
-- this screen: aimbot, ESP, visions, the server's shows) and Pages (every
-- page). Each module is handed what it uses from here as a table (ctx).

local Players           = game:GetService("Players")
local UserInputService  = game:GetService("UserInputService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService        = game:GetService("RunService")
local SoundService      = game:GetService("SoundService")
local Workspace         = game:GetService("Workspace")

local Glacier      = require(ReplicatedStorage:WaitForChild("Glacier"))
local Config       = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("Config"))
local TouchHud     = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("TouchHud"))
local ButtonIcons  = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("ButtonIcons"))
local ItemRegistry = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("ItemRegistry"))
local WeaponRegistry = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("WeaponRegistry"))
local WeaponTuning = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("WeaponTuning"))
local VehicleDefs  = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("VehicleDefs"))
local GrenadeDefs  = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("GrenadeDefs"))

local plr = Players.LocalPlayer

local ClientModules = Glacier.ClientFolder()
if not ClientModules then
	error("[ModMenu] could not find the Player module folder.", 0)
end
local Input = require(ClientModules:WaitForChild("Input"))
local State = require(ClientModules:WaitForChild("State"))

--=====================================================================
-- LOOK
--=====================================================================

local THEMES = {
	cyan = Color3.fromRGB(0, 190, 255),
	red = Color3.fromRGB(255, 45, 45),
	green = Color3.fromRGB(40, 230, 90),
	purple = Color3.fromRGB(175, 80, 255),
	orange = Color3.fromRGB(255, 140, 20),
	gold = Color3.fromRGB(255, 205, 40),
	rainbow = Color3.fromRGB(255, 255, 255),
}
local THEME_ORDER = { "cyan", "red", "green", "purple", "orange", "gold", "rainbow" }

-- Named colours for the scroll bar, background, title and text
-- (Menu Customization); "theme" follows the menu's colour.
local COLOURS = {
	white = Color3.fromRGB(255, 255, 255), black = Color3.fromRGB(0, 0, 0), grey = Color3.fromRGB(70, 72, 78),
	red = Color3.fromRGB(255, 45, 45), orange = Color3.fromRGB(255, 140, 20), gold = Color3.fromRGB(255, 205, 40),
	green = Color3.fromRGB(40, 230, 90), cyan = Color3.fromRGB(0, 190, 255), blue = Color3.fromRGB(40, 90, 255),
	purple = Color3.fromRGB(175, 80, 255), pink = Color3.fromRGB(255, 90, 190), navy = Color3.fromRGB(10, 16, 40),
}
local COLOUR_ORDER = { "white", "black", "grey", "red", "orange", "gold", "green", "cyan", "blue", "purple", "pink", "navy", "rainbow" }

-- [combo] = { hold, press, holdName, pressName }
local COMBOS = {
	["aim+melee"] = { "+attack2", "+melee", "Aim", "Melee" },
	["aim+inspect"] = { "+attack2", "+lookatweapon", "Aim", "Inspect" },
	["crouch+inspect"] = { "+duck", "+lookatweapon", "Crouch", "Inspect" },
	["aim+use"] = { "+attack2", "+use", "Aim", "Use" },
}
local COMBO_ORDER = { "aim+melee", "aim+inspect", "crouch+inspect", "aim+use" }

-- THE CLASSIC LOOK: a box, not a wall -- a banner in the menu's colour with
-- its name on it, the page's name and where you are in it (3/14) under
-- that, the options on a see-through black shader with a solid bar behind
-- the one you are on, a thin coloured outline, and it grows and shrinks to
-- the page. The controls run along the bottom of the screen, and what it
-- did is printed bottom left, as the old console menus printed it.
local PANEL_W = 340
local ROW_H = 27
local BANNER_H = 54
local SUB_H = 26
local HEADER_H = BANNER_H + SUB_H + 6
local FOOTER_H = 24
local MAX_ROWS = 14
local TITLE_FONT = Enum.Font.Michroma
local TEXT_FONT = Enum.Font.ArialBold
local GOOD = "#3CE65A"
local BAD = "#FF4646"

local function truthy(v) return v == true or v == 1 or v == "1" end

local function accent()
	local name = tostring(Config.Get("cl_modmenu_theme") or "cyan")
	if name == "rainbow" then return Color3.fromHSV((os.clock() * 0.12) % 1, 0.8, 1) end
	return THEMES[name] or THEMES.cyan
end

-- A customization colour: a name, "theme", or "rainbow".
local function colourOf(key, fallback)
	local name = tostring(Config.Get(key) or "")
	if name == "theme" then return accent() end
	if name == "rainbow" then return Color3.fromHSV((os.clock() * 0.12 + 0.5) % 1, 0.8, 1) end
	return COLOURS[name] or fallback
end

local function hex(c)
	return string.format("#%02X%02X%02X", math.floor(c.R * 255 + 0.5), math.floor(c.G * 255 + 0.5),
		math.floor(c.B * 255 + 0.5))
end

--=====================================================================
-- THE SCREEN
--=====================================================================

local gui = plr:WaitForChild("PlayerGui"):FindFirstChild("ModMenu")
if gui then gui:ClearAllChildren() else
	gui = Instance.new("ScreenGui")
	gui.Name = "ModMenu"
	gui.Parent = plr.PlayerGui
end
gui.ResetOnSpawn = false
gui.DisplayOrder = 97
gui.IgnoreGuiInset = true
gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling

local function make(class, parent, props)
	local inst = Instance.new(class)
	for k, v in pairs(props or {}) do inst[k] = v end
	inst.Parent = parent
	return inst
end

local function text(parent, props)
	local l = make("TextLabel", parent, {
		BackgroundTransparency = 1, Font = TEXT_FONT, TextSize = 22, TextColor3 = Color3.new(1, 1, 1),
		TextXAlignment = Enum.TextXAlignment.Left, RichText = true, Text = "",
		TextStrokeTransparency = 0.7, TextStrokeColor3 = Color3.new(0, 0, 0),
	})
	for k, v in pairs(props or {}) do l[k] = v end
	return l
end

local ui = {}

ui.panel = make("Frame", gui, {
	Name = "Menu", Size = UDim2.fromOffset(PANEL_W, 400), BackgroundColor3 = Color3.new(0, 0, 0),
	BackgroundTransparency = 0.28, BorderSizePixel = 0, Visible = false, ClipsDescendants = true,
})
ui.stroke = make("UIStroke", ui.panel, { Thickness = 1, ApplyStrokeMode = Enum.ApplyStrokeMode.Border })
-- (A 2-pixel strip on the panel's outer edge, in the menu's colour.)
ui.edge = make("Frame", ui.panel, { Size = UDim2.new(0, 2, 1, 0), BorderSizePixel = 0, ZIndex = 3 })

ui.banner = make("Frame", ui.panel, {
	Size = UDim2.new(1, 0, 0, BANNER_H), BorderSizePixel = 0, BackgroundTransparency = 0.12,
})
make("UIGradient", ui.banner, {
	Rotation = 90,
	Color = ColorSequence.new(Color3.new(1, 1, 1), Color3.fromRGB(150, 150, 150)),
})
ui.title = text(ui.banner, {
	Font = TITLE_FONT, TextSize = 30, Text = "GLACIER", Size = UDim2.new(1, -20, 1, -14),
	Position = UDim2.fromOffset(10, 2), TextXAlignment = Enum.TextXAlignment.Center,
	TextStrokeTransparency = 0.3, ZIndex = 2,
})
ui.kicker = text(ui.banner, {
	TextSize = 11, Text = "M O D   M E N U", AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -3),
	Size = UDim2.new(1, -20, 0, 12), TextXAlignment = Enum.TextXAlignment.Center,
	TextColor3 = Color3.fromRGB(235, 235, 235), TextStrokeTransparency = 0.5, ZIndex = 2,
})

ui.sub = make("Frame", ui.panel, {
	Position = UDim2.fromOffset(0, BANNER_H), Size = UDim2.new(1, 0, 0, SUB_H), BorderSizePixel = 0,
	BackgroundColor3 = Color3.new(0, 0, 0), BackgroundTransparency = 0.25,
})
ui.pageTitle = text(ui.sub, {
	TextSize = 17, Size = UDim2.new(1, -90, 1, 0), Position = UDim2.fromOffset(14, 0),
})
-- Where you are on the page: 3/14.
ui.counter = text(ui.sub, {
	TextSize = 14, AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -12, 0, 0), Size = UDim2.new(0, 80, 1, 0),
	TextXAlignment = Enum.TextXAlignment.Right, TextColor3 = Color3.fromRGB(190, 190, 190),
})
ui.rule = make("Frame", ui.panel, {
	Position = UDim2.fromOffset(0, BANNER_H + SUB_H), Size = UDim2.new(1, 0, 0, 2), BorderSizePixel = 0,
})

ui.list = make("Frame", ui.panel, {
	Position = UDim2.fromOffset(0, HEADER_H), Size = UDim2.new(1, 0, 0, ROW_H * 8),
	BackgroundTransparency = 1, ClipsDescendants = true,
})
-- The scroll bar: solid, with a brighter edge on its left.
ui.bar = make("Frame", ui.list, {
	Position = UDim2.fromOffset(4, 0), Size = UDim2.new(1, -8, 0, ROW_H - 2),
	BorderSizePixel = 0, BackgroundTransparency = 0.4,
})
ui.barEdge = make("Frame", ui.bar, { Size = UDim2.new(0, 3, 1, 0), BorderSizePixel = 0 })

ui.rows = {}
for i = 1, MAX_ROWS do
	local label = text(ui.list, {
		Position = UDim2.fromOffset(18, (i - 1) * ROW_H), Size = UDim2.new(1, -120, 0, ROW_H),
		TextTruncate = Enum.TextTruncate.AtEnd, ZIndex = 2, TextSize = 18,
	})
	local value = text(ui.list, {
		AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -14, 0, (i - 1) * ROW_H),
		Size = UDim2.fromOffset(110, ROW_H), TextXAlignment = Enum.TextXAlignment.Right, ZIndex = 2, TextSize = 16,
	})
	ui.rows[i] = { label = label, value = value }
end

ui.moreUp = text(ui.panel, {
	Text = "▲", TextSize = 10, TextXAlignment = Enum.TextXAlignment.Center,
	AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -4, 0, HEADER_H - 2), Size = UDim2.fromOffset(14, 10), ZIndex = 3,
})
ui.moreDown = text(ui.panel, {
	Text = "▼", TextSize = 10, TextXAlignment = Enum.TextXAlignment.Center,
	AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, -4, 1, -FOOTER_H - 1), Size = UDim2.fromOffset(14, 10), ZIndex = 3,
})

ui.footRule = make("Frame", ui.panel, {
	AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 0, 1, -FOOTER_H), Size = UDim2.new(1, 0, 0, 1),
	BorderSizePixel = 0, BackgroundColor3 = Color3.fromRGB(120, 120, 120), BackgroundTransparency = 0.5,
})
-- Your status (Host, Co-Host, Admin, VIP, Verified) and the engine's name.
ui.status = text(ui.panel, {
	TextSize = 13, AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 12, 1, 0), Size = UDim2.new(0.6, 0, 0, FOOTER_H),
})
ui.brand = text(ui.panel, {
	TextSize = 13, AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, -12, 1, 0), Size = UDim2.new(0.4, 0, 0, FOOTER_H),
	TextXAlignment = Enum.TextXAlignment.Right, Text = "Glacier", TextColor3 = Color3.fromRGB(170, 170, 170),
})

-- THE INSTRUCTIONS, along the bottom of the screen while it is open.
ui.footer = text(gui, {
	TextSize = 17, AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -40),
	Size = UDim2.fromOffset(200, 26), AutomaticSize = Enum.AutomaticSize.X, TextXAlignment = Enum.TextXAlignment.Center,
	BackgroundColor3 = Color3.new(0, 0, 0), BackgroundTransparency = 0.45, Visible = false,
	TextStrokeTransparency = 0.5,
})
make("UIPadding", ui.footer, { PaddingLeft = UDim.new(0, 18), PaddingRight = UDim.new(0, 18) })
ui.footStroke = make("UIStroke", ui.footer, { Thickness = 1, ApplyStrokeMode = Enum.ApplyStrokeMode.Border, Transparency = 0.4 })

-- The feed: what the menu did, bottom left, fading.
ui.feed = make("Frame", gui, {
	AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 24, 1, -170), Size = UDim2.fromOffset(520, 220),
	BackgroundTransparency = 1,
})
make("UIListLayout", ui.feed, {
	VerticalAlignment = Enum.VerticalAlignment.Bottom, SortOrder = Enum.SortOrder.LayoutOrder,
	Padding = UDim.new(0, 2),
})

-- The how-to-open line, bottom middle, for a few seconds.
ui.hint = text(gui, {
	AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -150), Size = UDim2.fromOffset(700, 30),
	TextXAlignment = Enum.TextXAlignment.Center, TextSize = 20, Visible = false, TextStrokeTransparency = 0.35,
})

-- Typing something of your own (menu.ask): Enter sends it, Escape or clicking
-- away drops it.
ui.input = make("TextBox", gui, {
	AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.45), Size = UDim2.fromOffset(560, 44),
	BackgroundColor3 = Color3.new(0, 0, 0), BackgroundTransparency = 0.2, BorderSizePixel = 0,
	Font = TEXT_FONT, TextSize = 22, TextColor3 = Color3.new(1, 1, 1), PlaceholderText = "",
	ClearTextOnFocus = true, Visible = false, Text = "", ZIndex = 20,
})
make("UIStroke", ui.input, { Thickness = 2, Color = Color3.fromRGB(0, 190, 255) })

-- The panel in the customization's colours.
local function paintPanel()
	ui.panel.BackgroundColor3 = colourOf("cl_modmenu_bg", Color3.new(0, 0, 0))
	ui.panel.BackgroundTransparency = math.clamp(tonumber(Config.Get("cl_modmenu_alpha")) or 0.28, 0, 0.9)
end
paintPanel()

--=====================================================================
-- SOUND AND THE FEED
--=====================================================================

local function cue(id, volume)
	if Config.Get("cl_modmenu_sounds") == false then return end
	local s = Instance.new("Sound")
	s.SoundId = id
	s.Volume = volume or 0.4
	pcall(function() SoundService:PlayLocalSound(s) end)
	task.delay(2, function() s:Destroy() end)
end
local function scrollCue() cue("rbxasset://sounds/clickfast.wav", 0.35) end
local function click() cue("rbxasset://sounds/electronicpingshort.wav", 0.3) end

local feedOrder = 0
local function feed(message)
	feedOrder += 1
	local line = text(ui.feed, {
		Text = message, TextSize = 18, Size = UDim2.new(1, 0, 0, 21), LayoutOrder = feedOrder,
		TextStrokeTransparency = 0.35,
	})
	local lines = {}
	for _, c in ipairs(ui.feed:GetChildren()) do
		if c:IsA("TextLabel") then table.insert(lines, c) end
	end
	table.sort(lines, function(a, b) return a.LayoutOrder < b.LayoutOrder end)
	for i = 1, #lines - 8 do lines[i]:Destroy() end
	task.delay(4, function()
		for t = 0, 1, 0.1 do
			if not line.Parent then return end
			line.TextTransparency = t
			line.TextStrokeTransparency = 0.45 + 0.55 * t
			task.wait(0.04)
		end
		line:Destroy()
	end)
end

local function onOff(on)
	return on and ('<font color="%s">ON</font>'):format(GOOD) or ('<font color="%s">OFF</font>'):format(BAD)
end

local function say(what, on)
	if on == nil then
		feed(what)
	else
		feed(("%s: %s"):format(what, onOff(on)))
	end
end

-- WHO YOU ARE TO IT: the level the server gave you (ModMenuServer).
local LEVEL_NAMES = { [0] = "Unverified", "Verified", "VIP", "Admin", "Co-Host", "Host" }
local VERIFIED, VIP, ADMIN, COHOST, HOST = 1, 2, 3, 4, 5

local function myLevel() return tonumber(plr:GetAttribute("MenuAccess")) or 0 end
local function levelOf(p) return tonumber(p:GetAttribute("MenuAccess")) or 0 end

-- A developer's is always on (OnlyFor.DEVELOPERS; the server agrees).
local isDeveloper = (function()
	local ok, OnlyFor = pcall(require, ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("OnlyFor"))
	return ok and OnlyFor.IsDeveloper(plr) or false
end)()

local function allowed()
	if isDeveloper then return true end
	return truthy(Config.Get("sv_cheats")) and truthy(Config.Get("sv_modmenu")) and myLevel() >= VERIFIED
end

local actionRemote = nil
local function server(...)
	actionRemote = actionRemote or (ReplicatedStorage:FindFirstChild("GlacierRemotes") or ReplicatedStorage):FindFirstChild("ModMenuAction")
	if actionRemote then
		actionRemote:FireServer(...)
		return true
	end
	feed(('<font color="%s">The mod menu server is not running.</font>'):format(BAD))
	return false
end

-- A line, as if typed. One this screen runs itself (noclip, ragdoll, wedit)
-- runs here; anything else goes to the server, which runs it for you if
-- your level allows -- you need not be an admin, only verified.
local function exec(line)
	local name = line:match("^(%S+)")
	if name and Config.Commands[name] then
		Config.Exec(line, { player = plr, source = "modmenu", ignoreCheats = isDeveloper or nil, reply = function(text, isError)
			if isError then feed(('<font color="%s">%s</font>'):format(BAD, tostring(text))) end
		end })
		return true
	end
	return server("run", line)
end

--=====================================================================
-- WHAT IT KNOWS
--=====================================================================

local function myPuppet()
	local ok, puppet = pcall(Glacier.PuppetOf, plr)
	return ok and puppet or nil
end

local function positionOf(who)
	local ok, pos = pcall(Glacier.PositionOf, who, "player")
	if ok and typeof(pos) == "Vector3" then return pos end
	local body = Workspace:FindFirstChild(tostring(who.UserId) .. "RawBody")
	if body and body:IsA("BasePart") then return body.Position end
	if body and body:IsA("Model") then return body:GetPivot().Position end
	return nil
end

local function setpos(pos)
	exec(("setpos %.2f %.2f %.2f"):format(pos.X, pos.Y, pos.Z))
end

local function heldClass()
	local stats = State.currentWeaponStats
	return stats and WeaponRegistry.Class(stats.name) or nil
end

local function splitAttribute(name)
	local raw = ReplicatedStorage:GetAttribute(name)
	local out = {}
	if type(raw) == "string" then
		for part in string.gmatch(raw, "[^,]+") do table.insert(out, part) end
	end
	return out
end

local function cvarNumber(key, fallback)
	return tonumber(Config.Get(key)) or fallback
end

local function defaultOf(key, fallback)
	local ok, v = pcall(Config.GetDefault, key)
	return (ok and tonumber(v)) or fallback
end

-- Everything that can be given, split into guns and the rest.
local function givables()
	local weapons, items = {}, {}
	local ok, names = pcall(ItemRegistry.MatchNames)
	if not ok or type(names) ~= "table" then return weapons, items end
	for key, class in pairs(names) do
		if key == class and not ItemRegistry.Hidden(class) then
			local stats = ItemRegistry.Stats(class)
			local shown = (type(stats) == "table" and (stats.displayName or stats.name)) or class
			local entry = { class = class, label = tostring(shown) }
			local isWeapon = type(stats) == "table" and (stats.fireRate ~= nil or stats.magSize ~= nil
				or stats.slot == "primary" or stats.slot == "secondary" or stats.slot == "melee")
			table.insert(isWeapon and weapons or items, entry)
		end
	end
	local function byLabel(a, b) return string.lower(a.label) < string.lower(b.label) end
	table.sort(weapons, byLabel)
	table.sort(items, byLabel)
	return weapons, items
end

--=====================================================================
-- PAGES
--=====================================================================
-- A page is { title, items }; an item is one of:
--   { kind = "action", label, run }
--   { kind = "toggle", label, get, set }
--   { kind = "sub",    label, page = function() return page end[, current] }
--   { kind = "option", label, run, current }   -- one of a choice's values
--
-- A CHOICE (slow motion's speed, the menu's colour) is a submenu of its
-- values, the one in use marked, rather than a value stepped with Left and
-- Right -- so Left is always Back, on every row of every page.

local function action(label, run) return { kind = "action", label = label, run = run } end
local function toggle(label, get, set) return { kind = "toggle", label = label, get = get, set = set } end
local function sub(label, page) return { kind = "sub", label = label, page = page } end
local function same(a, b)
	if type(a) == "number" and type(b) == "number" then return math.abs(a - b) < 1e-3 end
	return a == b
end

-- A choice: a submenu with an entry for each value; picking one sets it and
-- stays, so the mark can be seen to move. The row it opens from shows the
-- value in use.
local function choice(label, options, get, set)
	local function now()
		local ok, v = pcall(get)
		if not ok then return nil end
		for _, o in ipairs(options) do
			if same(o.value, v) then return o.label end
		end
		return v ~= nil and tostring(v) or nil
	end
	return { kind = "sub", label = label, current = now, page = function()
		local items = {}
		for _, o in ipairs(options) do
			table.insert(items, { kind = "option", label = o.label,
				current = function()
					local ok, v = pcall(get)
					return ok and same(o.value, v)
				end,
				run = function() set(o.value) end,
			})
		end
		return { title = label, items = items }
	end }
end

local function list(title, entries, onPick, empty)
	local items = {}
	for _, e in ipairs(entries) do
		table.insert(items, action(e.label, function() onPick(e) end))
	end
	if #items == 0 then table.insert(items, action(empty or "(nothing here)", function() end)) end
	return { title = title, items = items }
end

--=====================================================================
-- WHAT IT DOES ON THIS SCREEN, AND THE PAGES
--=====================================================================
-- In their own modules (ModMenu/Effects, ModMenu/Pages): each is handed
-- what it uses from here.

local Effects = require(script:WaitForChild("Effects"))({
	ClientModules = ClientModules, Config = Config, Glacier = Glacier, Input = Input, Players = Players, ReplicatedStorage = ReplicatedStorage,
	RunService = RunService, SoundService = SoundService, State = State, TITLE_FONT = TITLE_FONT, Workspace = Workspace, accent = accent,
	allowed = allowed, feed = feed, gui = gui, hex = hex, make = make, myPuppet = myPuppet,
	plr = plr, positionOf = positionOf, scrollCue = scrollCue, text = text, ui = ui,
})
local Mods, VISIONS, VISION_ORDER, setProMod = Effects.Mods, Effects.VISIONS, Effects.VISION_ORDER, Effects.setProMod
local setUfo = Effects.setUfo

-- The open state: its page stack, the keys it holds, where the list is scrolled.
local menu = { isOpen = false, stack = {}, held = nil, repeatAt = 0, top = 1, visible = 8 }

local Pages = require(script:WaitForChild("Pages"))({
	ADMIN = ADMIN, BAD = BAD, COHOST = COHOST, COLOUR_ORDER = COLOUR_ORDER, COMBOS = COMBOS, COMBO_ORDER = COMBO_ORDER,
	Config = Config, Glacier = Glacier, GrenadeDefs = GrenadeDefs, HOST = HOST, ItemRegistry = ItemRegistry, LEVEL_NAMES = LEVEL_NAMES,
	Mods = Mods, Players = Players, ReplicatedStorage = ReplicatedStorage, State = State, THEME_ORDER = THEME_ORDER, VERIFIED = VERIFIED,
	VIP = VIP, VISIONS = VISIONS, VISION_ORDER = VISION_ORDER, VehicleDefs = VehicleDefs, WeaponTuning = WeaponTuning, Workspace = Workspace,
	action = action, choice = choice, cvarNumber = cvarNumber, defaultOf = defaultOf, exec = exec, feed = feed,
	givables = givables, heldClass = heldClass, levelOf = levelOf, list = list, myLevel = myLevel, myPuppet = myPuppet,
	paintPanel = paintPanel, plr = plr, positionOf = positionOf, say = say, server = server, setProMod = setProMod,
	setUfo = setUfo, Input = Input, isDeveloper = isDeveloper,
	setpos = setpos, splitAttribute = splitAttribute, sub = sub, toggle = toggle, ui = ui, menu = menu,
})

--=====================================================================
-- THE MENU
--=====================================================================

local function current() return menu.stack[#menu.stack] end

local function comboOf()
	return COMBOS[tostring(Config.Get("cl_modmenu_combo") or "")] or COMBOS["aim+melee"]
end

-- As many rows as the screen has room for (the box is never taller than
-- most of it), at most MAX_ROWS.
local function rowsFit()
	local screen = gui.AbsoluteSize.Y
	if screen <= 0 then screen = 720 end
	return math.clamp(math.floor((screen * 0.78 - HEADER_H - FOOTER_H - 8) / ROW_H), 3, MAX_ROWS)
end

-- The box grows and shrinks to the page: `rows` of options.
local function sizeTo(rows)
	rows = math.max(rows, 1)
	local h = HEADER_H + rows * ROW_H + 8 + FOOTER_H
	ui.panel.Size = UDim2.fromOffset(PANEL_W, h)
	ui.list.Size = UDim2.new(1, 0, 0, rows * ROW_H)
end

-- Where the panel sits, and where it slides from: a box on the right (or
-- left) a little down from the top, or in the middle.
function menu.place(instant)
	local side = Config.Get("cl_modmenu_side")
	local inset = 24
	if side == "center" then
		ui.panel.AnchorPoint = Vector2.new(0.5, 0)
		ui.edge.Visible = false
		local shown = UDim2.new(0.5, 0, 0.1, 0)
		if instant then ui.panel.Position = shown end
		return shown, UDim2.new(0.5, 0, -1, 0)
	end
	local left = side == "left"
	ui.edge.Visible = true
	ui.panel.AnchorPoint = Vector2.new(left and 0 or 1, 0)
	-- The coloured strip on the side nearest the middle of the screen.
	ui.edge.Position = left and UDim2.new(1, -2, 0, 0) or UDim2.new(0, 0, 0, 0)
	local shown = left and UDim2.new(0, inset, 0.12, 0) or UDim2.new(1, -inset, 0.12, 0)
	if instant then ui.panel.Position = shown end
	return shown, left and UDim2.new(0, -PANEL_W - 40, 0.12, 0) or UDim2.new(1, PANEL_W + 40, 0.12, 0)
end

local function animated() return Config.Get("cl_modmenu_anim") ~= false end

local function valueText(item, selected)
	if item.kind == "toggle" then
		local ok, on = pcall(item.get)
		return onOff(ok and on == true)
	elseif item.kind == "option" then
		local ok, on = pcall(item.current)
		return (ok and on) and ('<font color="%s">●</font>'):format(hex(accent())) or ""
	elseif item.kind == "sub" then
		if item.current then
			local ok, v = pcall(item.current)
			if ok and v ~= nil then return tostring(v) .. "  >" end
		end
		return ">"
	end
	return ""
end

local function render()
	local entry = current()
	if not entry then return end
	local page = entry.page
	local colour = accent()
	local textColour = colourOf("cl_modmenu_text", Color3.new(1, 1, 1))
	ui.edge.BackgroundColor3 = colour
	ui.stroke.Color = colour
	ui.rule.BackgroundColor3 = colour
	ui.banner.BackgroundColor3 = colourOf("cl_modmenu_title", colour)
	local barColour = colourOf("cl_modmenu_bar", colour)
	ui.bar.BackgroundColor3 = barColour
	ui.barEdge.BackgroundColor3 = barColour:Lerp(Color3.new(1, 1, 1), 0.45)
	-- The title is white on the banner (its colour is the banner's).
	ui.title.TextColor3 = Color3.new(1, 1, 1)
	ui.title.TextStrokeColor3 = Color3.new(0, 0, 0)
	paintPanel()
	local hints = Config.Get("cl_modmenu_hints") ~= false
	ui.footer.Visible = hints
	ui.footStroke.Color = colour
	ui.pageTitle.Text = string.upper(page.title)
	ui.pageTitle.TextColor3 = colour
	ui.status.Text = ('Status: <font color="%s">%s</font>'):format(hex(colour), LEVEL_NAMES[myLevel()] or "?")
	ui.status.TextColor3 = Color3.fromRGB(200, 200, 200)
	menu.visible = math.min(rowsFit(), math.max(#page.items, 1))
	sizeTo(menu.visible)

	local n = #page.items
	entry.index = math.clamp(entry.index, 1, math.max(n, 1))
	ui.counter.Text = n > 0 and ("%d/%d"):format(entry.index, n) or ""
	if entry.index < menu.top then menu.top = entry.index end
	if entry.index > menu.top + menu.visible - 1 then menu.top = entry.index - menu.visible + 1 end
	menu.top = math.clamp(menu.top, 1, math.max(n - menu.visible + 1, 1))

	for i, row in ipairs(ui.rows) do
		local item = page.items[menu.top + i - 1]
		local show = item ~= nil and i <= menu.visible
		row.label.Visible = show
		row.value.Visible = show
		if show then
			local selected = (menu.top + i - 1) == entry.index
			row.label.Text = item.label
			-- The one you are on in full white, the rest a shade dimmer.
			row.label.TextColor3 = selected and textColour or textColour:Lerp(Color3.fromRGB(150, 150, 150), 0.35)
			row.label.TextSize = selected and 19 or 18
			row.label.TextStrokeColor3 = Color3.new(0, 0, 0)
			row.label.TextStrokeTransparency = selected and 0.35 or 0.6
			row.value.Text = valueText(item, selected)
			row.value.TextColor3 = item.kind == "sub" and colour or textColour
		end
	end
	ui.bar.Visible = n > 0
	ui.bar.Position = UDim2.fromOffset(4, (entry.index - menu.top) * ROW_H + 1)
	ui.moreUp.Visible = menu.top > 1
	ui.moreDown.Visible = menu.top + menu.visible - 1 < n
	ui.moreUp.TextColor3, ui.moreDown.TextColor3 = colour, colour

	-- The game's own buttons, as those menus had them: whatever they are
	-- bound to here.
	local c = hex(colour)
	local function key(say, cmd, or_)
		local k = Input.KeyMark(cmd, true) or (or_ and Input.KeyMark(or_, true)) or say
		return ButtonIcons.Has(k) and k or ('<font color="%s">[%s]</font>'):format(c, k)
	end
	local line = ("%s Up    %s Down    %s Select    %s Back")
		:format(key("Aim", "+attack2"), key("Fire", "+attack"), key("Use", "+use", "+usereload"), key("Melee", "+melee"))
	if not Input.UsingPad() then line = line .. "    (arrow keys too)" end
	ButtonIcons.Write(ui.footer, line)
end

local function push(builder)
	local ok, page = pcall(builder)
	if not ok or type(page) ~= "table" then
		feed(('<font color="%s">That page would not open: %s</font>'):format(BAD, tostring(page)))
		return
	end
	table.insert(menu.stack, { page = page, index = 1, builder = builder })
	menu.top = 1
	render()
end

menu.push = push

-- Something typed in: `done(text)` when Enter is pressed on anything at all.
function menu.ask(hint, done)
	menu.asked = done
	ui.input.PlaceholderText = hint
	ui.input.Text = ""
	ui.input.Visible = true
	ui.input:CaptureFocus()
end

local function back()
	if #menu.stack <= 1 then
		menu.close()
		return
	end
	table.remove(menu.stack)
	menu.top = 1
	-- Rebuilt, so a list reads what there is now.
	local entry = current()
	local ok, page = pcall(entry.builder)
	if ok and type(page) == "table" then entry.page = page end
	render()
end

local function move(step)
	local entry = current()
	if not entry then return end
	local n = #entry.page.items
	if n == 0 then return end
	entry.index = ((entry.index - 1 + step) % n) + 1
	scrollCue()
	render()
end

local function pick()
	local entry = current()
	local item = entry and entry.page.items[entry.index]
	if not item then return end
	click()
	if item.kind == "sub" then
		push(item.page)
		return
	elseif item.kind == "toggle" then
		local ok, on = pcall(item.get)
		item.set(not (ok and on == true))
	else
		item.run()
	end
	-- What it did shows a moment later, once the server has done it.
	task.delay(0.25, function() if menu.isOpen then render() end end)
	render()
end

function menu.open()
	if menu.isOpen then return end
	if not allowed() then
		if truthy(Config.Get("sv_modmenu")) then
			feed(('<font color="%s">The mod menu needs sv_cheats 1.</font>'):format(BAD))
		end
		return
	end
	menu.isOpen = true
	-- Freeze Controls When Open: you stand where you are (Input).
	State.menuFreeze = Config.Get("cl_modmenu_freeze") == true or nil
	menu.stack = {}
	ui.hint.Visible = false
	local shown, hidden = menu.place(false)
	ui.panel.Visible = true
	if animated() then
		ui.panel.Position = hidden
		ui.panel:TweenPosition(shown, Enum.EasingDirection.Out, Enum.EasingStyle.Quart, 0.18, true)
	else
		ui.panel.Position = shown
	end
	push(Pages.main)
	click()
end

function menu.close()
	if not menu.isOpen then return end
	menu.isOpen = false
	State.menuFreeze = nil
	ui.footer.Visible = false
	menu.held = nil
	ui.input.Visible = false
	local _, hidden = menu.place(false)
	if not animated() then
		ui.panel.Visible = false
		return
	end
	ui.panel:TweenPosition(hidden, Enum.EasingDirection.In, Enum.EasingStyle.Quart, 0.14, true, function()
		if not menu.isOpen then ui.panel.Visible = false end
	end)
end

local function toggleMenu()
	if menu.isOpen then menu.close() else menu.open() end
end

--=====================================================================
-- INPUT
--=====================================================================

-- NOTHING IS TAKEN FROM THE GAME while it is open: it reads the game's own
-- buttons, as those menus did, and they still do what they do -- aiming
-- scrolls up and aims, firing scrolls down and fires, use picks and uses,
-- melee goes back and swings. Jump, crouch and the rest just happen.
local GAME_KEYS = {
	["+attack2"] = "up", ["+attack"] = "down", ["+use"] = "select", ["+usereload"] = "select",
	["+melee"] = "back",
}
-- And the arrow keys, which the game leaves free.
local KEYS = {
	[Enum.KeyCode.Up] = "up", [Enum.KeyCode.Down] = "down",
	[Enum.KeyCode.Right] = "right", [Enum.KeyCode.Return] = "select", [Enum.KeyCode.KeypadEnter] = "select",
	[Enum.KeyCode.Left] = "left", [Enum.KeyCode.Backspace] = "back",
}

-- Right always opens or picks; Left always goes back -- on every row.
local function press(what)
	if what == "up" then move(-1)
	elseif what == "down" then move(1)
	elseif what == "select" or what == "right" then pick()
	elseif what == "left" or what == "back" then back()
	end
end

UserInputService.InputBegan:Connect(function(input, processed)
	if not menu.isOpen or processed then return end
	local what = KEYS[input.KeyCode]
	if not what then return end
	press(what)
	if what == "up" or what == "down" then
		-- Held: it keeps going, as a held stick scrolls.
		menu.held = { key = input.KeyCode, what = what }
		menu.repeatAt = os.clock() + 0.35
	end
end)

ui.input.FocusLost:Connect(function(enter)
	local text, done = ui.input.Text, menu.asked
	menu.asked = nil
	ui.input.Visible = false
	if enter and done and text:match("%S") then done(text) end
end)

UserInputService.InputEnded:Connect(function(input)
	if menu.held and menu.held.key == input.KeyCode then menu.held = nil end
end)

-- THE COMBO: the second key pressed while the first is held. Open, the
-- game's buttons drive it instead (GAME_KEYS) -- one handler, so the press
-- that opens it is not also read as a step inside it.
Input.ActionPressed.Event:Connect(function(cmd)
	local combo = comboOf()
	local isCombo = cmd == combo[2] and Input.IsDown(combo[1])
	if menu.isOpen then
		local what = GAME_KEYS[cmd]
		if what then
			press(what)
			if what == "up" or what == "down" then
				-- Held: it keeps going, a little slower than the arrows
				-- (Menu Settings' Scroll Speed).
				menu.held = { cmd = cmd, what = what,
					every = math.clamp((tonumber(Config.Get("cl_modmenu_scroll")) or 0.07) * 1.7, 0.03, 0.4) }
				menu.repeatAt = os.clock() + 0.4
			end
		elseif isCombo then
			toggleMenu()
		end
		return
	end
	if not isCombo then return end
	if Input.IsModal() then return end
	-- With the menu not allowed here (no sv_cheats / sv_modmenu, or not
	-- verified), aim + melee is only an aimed swing, and is left alone; the
	-- other combos still say why the menu will not open.
	if not menu.isOpen and not allowed() then
		if cmd ~= "+melee" then toggleMenu() end
		return
	end
	-- The press that opened it is not also an inspect. A melee still swings:
	-- the knife plays as the menu comes up, as it did.
	if cmd == "+lookatweapon" then State.inspectRequested = false end
	toggleMenu()
end)

RunService.RenderStepped:Connect(function()
	if not menu.isOpen then return end
	if not allowed() then
		menu.close()
		feed(('<font color="%s">Mod menu closed: cheats are off.</font>'):format(BAD))
		return
	end
	-- A game button held down (GAME_KEYS) scrolls until it is let go.
	if menu.held and menu.held.cmd and not Input.IsDown(menu.held.cmd) then menu.held = nil end
	if menu.held and os.clock() >= menu.repeatAt then
		menu.repeatAt = os.clock() + (menu.held.every or math.clamp(tonumber(Config.Get("cl_modmenu_scroll")) or 0.07, 0.02, 0.4))
		press(menu.held.what)
	end
	-- Values change under it (the server answers, a mod goes on): kept current.
	render()
end)

--=====================================================================
-- THE HINT
--=====================================================================
-- When it can be opened -- the moment it is allowed, and each time you
-- spawn -- the line those menus put at the bottom of the screen.

local function showHint()
	if Config.Get("cl_modmenu_hints") == false then return end
	local c = comboOf()
	local colour = hex(accent())
	ui.hint.Text = ('Welcome <font color="%s">%s</font>  ·  Status: <font color="%s">%s</font>  ·  Press <font color="%s">[%s]</font> + <font color="%s">[%s]</font> for the menu')
		:format(colour, plr.DisplayName, colour, LEVEL_NAMES[myLevel()] or "?", colour, c[3], colour, c[4])
	-- (On a phone small, where its plan has a line of text.)
	local plan = TouchHud.Now()
	ui.hintFit = ui.hintFit or make("UIScale", ui.hint, { Scale = 1 })
	if plan then
		local inset = plan.whole
		TouchHud.Put(ui.hint, ui.hintFit, plan.hint)
		ui.hint.Position += UDim2.fromOffset(inset.x, inset.y)
	else
		ui.hint.AnchorPoint, ui.hint.Position, ui.hintFit.Scale = Vector2.new(0.5, 1), UDim2.new(0.5, 0, 1, -150), 1
	end
	ui.hint.Visible = true
	ui.hint.TextTransparency = 0
	local shownAt = os.clock()
	ui.hint:SetAttribute("ShownAt", shownAt)
	task.delay(6, function()
		if ui.hint:GetAttribute("ShownAt") ~= shownAt then return end
		for t = 0, 1, 0.1 do
			ui.hint.TextTransparency = t
			task.wait(0.03)
		end
		ui.hint.Visible = false
	end)
end

task.spawn(function()
	local was, lastPuppet = false, nil
	while true do
		task.wait(0.5)
		local now = allowed()
		local puppet = myPuppet()
		if now and not menu.isOpen and ((not was) or (puppet ~= nil and puppet ~= lastPuppet)) then
			showHint()
		end
		was = now
		if puppet then lastPuppet = puppet end
	end
end)

-- What the server says back: results, refusals, and being verified.
task.spawn(function()
	local r = (ReplicatedStorage:FindFirstChild("GlacierRemotes") or ReplicatedStorage):WaitForChild("ModMenuAction", 30)
	if not r then return end
	r.OnClientEvent:Connect(function(what, a, b, c)
		if what == "fx" then
			if a == "fireworks" and typeof(b) == "Vector3" then Effects.fireworks(b)
			elseif a == "blood" and typeof(b) == "Vector3" then Effects.bloodFountain(b)
			elseif a == "lightning" then Effects.lightning(b)
			elseif a == "orbit" then Effects.orbit(tonumber(b) or 0, c == true)
			end
		elseif what == "message" then
			Effects.showMessage(a, b, c)
		elseif what == "sound" then
			if type(a) == "string" then Effects.playKey(a) end
		elseif what == "blind" then
			Effects.blind(a)
		elseif what == "shake" then
			Effects.quake(tonumber(a) or 5)
		elseif what == "say" then
			feed(b and ('<font color="%s">%s</font>'):format(BAD, tostring(a)) or tostring(a))
		elseif what == "access" then
			local level = tonumber(a) or 0
			feed(('Status: <font color="%s">%s</font>  (by %s)'):format(hex(accent()), LEVEL_NAMES[level] or "?", tostring(b)))
			if level >= VERIFIED and not menu.isOpen and allowed() then showHint() end
			if level < VERIFIED and menu.isOpen then menu.close() end
		end
	end)
end)

-- Your level changed while it is open: the pages you may see change too.
plr:GetAttributeChangedSignal("MenuAccess"):Connect(function()
	if menu.isOpen and #menu.stack > 0 then
		menu.stack = { menu.stack[1] }
		local ok, page = pcall(Pages.main)
		if ok then menu.stack[1].page = page end
	end
end)

--=====================================================================
-- COMMANDS
--=====================================================================

Config.Command("modmenu", {
	args = {},
	help = "open or close the mod menu (needs sv_cheats 1 and sv_modmenu 1; opens with aim + inspect)",
	run = function()
		if not menu.isOpen and not allowed() then
			if myLevel() < VERIFIED then return false, "you are not verified for the mod menu (the host verifies people)" end
			return false, "the mod menu needs sv_cheats 1 and sv_modmenu 1"
		end
		toggleMenu()
		return true
	end,
})
