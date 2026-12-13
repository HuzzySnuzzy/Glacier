-- LocalScript: ModMenu
-- Parent: PlayerGui  (it builds its own ScreenGui; the parent needs no children)
--
-- A MOD MENU in the style of the console mod menus of the late 2000s: a
-- dark bar down the side of the screen, a big title in the menu's colour,
-- white options with a coloured bar behind the one you are on, ON/OFF
-- beside the toggles, and messages fed in at the bottom left as you use
-- it. Scrolled with the ARROW KEYS or the D-PAD; Right (or Enter, or A)
-- picks, Left (or Backspace, or B) goes back -- always, on every row: a
-- choice (game speed, the menu's colour) is a submenu of its values.
--
-- OPENED WITH A COMBO, as those menus were with aim + knife. Glacier has no
-- knife while a gun is out, so Inspect stands in: hold AIM and press
-- INSPECT (right mouse + F; LT + d-pad left). cl_modmenu_combo picks
-- another (crouch+inspect, aim+use); `modmenu` opens it from the console
-- or a bind. The same combo closes it.
--
-- A CHEAT: it opens only with sv_cheats 1 AND sv_modmenu 1. Everything it
-- does is an ordinary console command or cvar (god, noclip, give,
-- host_timescale, npc_create, wedit_mod...), so the server's own rules
-- still decide; the menu is a faster way to type them.
--
-- While it is open, the d-pad's own binds (scores, drop, inspect, third
-- person) are held off, and on a controller A and B too; you still move and
-- look.

local Players           = game:GetService("Players")
local UserInputService  = game:GetService("UserInputService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService        = game:GetService("RunService")
local SoundService      = game:GetService("SoundService")
local Workspace         = game:GetService("Workspace")

local Glacier      = require(ReplicatedStorage:WaitForChild("Glacier"))
local Config       = require(ReplicatedStorage:WaitForChild("Config"))
local ItemRegistry = require(ReplicatedStorage:WaitForChild("ItemRegistry"))
local WeaponRegistry = require(ReplicatedStorage:WaitForChild("WeaponRegistry"))
local WeaponTuning = require(ReplicatedStorage:WaitForChild("WeaponTuning"))
local VehicleDefs  = require(ReplicatedStorage:WaitForChild("VehicleDefs"))
local GrenadeDefs  = require(ReplicatedStorage:WaitForChild("GrenadeDefs"))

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
	["aim+inspect"] = { "+attack2", "+lookatweapon", "Aim", "Inspect" },
	["crouch+inspect"] = { "+duck", "+lookatweapon", "Crouch", "Inspect" },
	["aim+use"] = { "+attack2", "+use", "Aim", "Use" },
}
local COMBO_ORDER = { "aim+inspect", "crouch+inspect", "aim+use" }

local PANEL_W = 360
local ROW_H = 32
local HEADER_H = 138
local FOOTER_H = 54
local MAX_ROWS = 16
local TITLE_FONT = Enum.Font.Oswald
local TEXT_FONT = Enum.Font.SourceSansBold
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
	Name = "Menu", Size = UDim2.new(0, PANEL_W, 1, 0), BackgroundColor3 = Color3.new(0, 0, 0),
	BackgroundTransparency = 0.28, BorderSizePixel = 0, Visible = false,
})
ui.edge = make("Frame", ui.panel, { Size = UDim2.new(0, 3, 1, 0), BorderSizePixel = 0 })

ui.title = text(ui.panel, {
	Font = TITLE_FONT, TextSize = 52, Text = "GLACIER", Position = UDim2.fromOffset(26, 18),
	Size = UDim2.new(1, -52, 0, 56), TextStrokeTransparency = 0.35,
})
ui.kicker = text(ui.panel, {
	TextSize = 15, Text = "M O D   M E N U", Position = UDim2.fromOffset(28, 70),
	Size = UDim2.new(1, -56, 0, 18), TextColor3 = Color3.fromRGB(200, 200, 200),
})
-- Your status, as those menus showed it: Host, Co-Host, Admin, VIP, Verified.
ui.status = text(ui.panel, {
	TextSize = 15, Position = UDim2.fromOffset(28, 70), Size = UDim2.new(1, -56, 0, 18),
	TextXAlignment = Enum.TextXAlignment.Right,
})
ui.pageTitle = text(ui.panel, {
	TextSize = 24, Position = UDim2.fromOffset(26, 96), Size = UDim2.new(1, -52, 0, 28),
})
ui.rule = make("Frame", ui.panel, {
	Position = UDim2.fromOffset(26, 128), Size = UDim2.new(1, -52, 0, 2), BorderSizePixel = 0,
})

ui.list = make("Frame", ui.panel, {
	Position = UDim2.fromOffset(0, HEADER_H + 6), Size = UDim2.new(1, 0, 1, -(HEADER_H + FOOTER_H + 12)),
	BackgroundTransparency = 1, ClipsDescendants = true,
})
ui.bar = make("Frame", ui.list, {
	Position = UDim2.fromOffset(14, 0), Size = UDim2.new(1, -28, 0, ROW_H - 2),
	BorderSizePixel = 0, BackgroundTransparency = 0.15,
})
make("UIGradient", ui.bar, {
	Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.05), NumberSequenceKeypoint.new(0.7, 0.35), NumberSequenceKeypoint.new(1, 1),
	}),
})

ui.rows = {}
for i = 1, MAX_ROWS do
	local label = text(ui.list, {
		Position = UDim2.fromOffset(28, (i - 1) * ROW_H), Size = UDim2.new(1, -130, 0, ROW_H),
		TextTruncate = Enum.TextTruncate.AtEnd, ZIndex = 2,
	})
	local value = text(ui.list, {
		AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -26, 0, (i - 1) * ROW_H),
		Size = UDim2.fromOffset(110, ROW_H), TextXAlignment = Enum.TextXAlignment.Right, ZIndex = 2,
	})
	ui.rows[i] = { label = label, value = value }
end

ui.moreUp = text(ui.panel, {
	Text = "▲", TextSize = 14, TextXAlignment = Enum.TextXAlignment.Center,
	AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, HEADER_H - 6), Size = UDim2.fromOffset(40, 14),
})
ui.moreDown = text(ui.panel, {
	Text = "▼", TextSize = 14, TextXAlignment = Enum.TextXAlignment.Center,
	AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -FOOTER_H + 2), Size = UDim2.fromOffset(40, 14),
})

ui.footRule = make("Frame", ui.panel, {
	AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 26, 1, -FOOTER_H + 6), Size = UDim2.new(1, -52, 0, 1),
	BorderSizePixel = 0, BackgroundColor3 = Color3.fromRGB(120, 120, 120), BackgroundTransparency = 0.5,
})
ui.footer = text(ui.panel, {
	TextSize = 16, AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 26, 1, -12),
	Size = UDim2.new(1, -52, 0, 34), TextWrapped = true, TextColor3 = Color3.fromRGB(215, 215, 215),
	TextYAlignment = Enum.TextYAlignment.Center,
})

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
	TextXAlignment = Enum.TextXAlignment.Center, TextSize = 22, Visible = false, TextStrokeTransparency = 0.4,
})

-- Typing a message of your own (Message Menu): Enter sends it, Escape or
-- clicking away drops it.
ui.input = make("TextBox", gui, {
	AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.45), Size = UDim2.fromOffset(560, 44),
	BackgroundColor3 = Color3.new(0, 0, 0), BackgroundTransparency = 0.2, BorderSizePixel = 0,
	Font = TEXT_FONT, TextSize = 22, TextColor3 = Color3.new(1, 1, 1), PlaceholderText = "Type a message, Enter to send",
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
		Text = message, TextSize = 20, Size = UDim2.new(1, 0, 0, 22), LayoutOrder = feedOrder,
		TextStrokeTransparency = 0.45,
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

local function allowed()
	return truthy(Config.Get("sv_cheats")) and truthy(Config.Get("sv_modmenu")) and myLevel() >= VERIFIED
end

local actionRemote = nil
local function server(...)
	actionRemote = actionRemote or ReplicatedStorage:FindFirstChild("ModMenuAction")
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
		Config.Exec(line, { player = plr, source = "modmenu", reply = function(text, isError)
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
		if key == class then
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
-- WHAT IT DOES ON THIS SCREEN
--=====================================================================
-- Everything here is yours alone: the aimbot, ESP, visions, the FPS and
-- position readout, and how the server's shows (fireworks, lightning,
-- messages, an earthquake) are drawn.

local Lighting          = game:GetService("Lighting")
local CollectionService = game:GetService("CollectionService")
local TweenService      = game:GetService("TweenService")
local SoundKeys         = require(ReplicatedStorage:WaitForChild("SoundKeys"))

local ExplosionsFX = nil
task.spawn(function()
	local m = ClientModules:WaitForChild("Explosions", 10)
	if m then
		local ok, mod = pcall(require, m)
		if ok then ExplosionsFX = mod end
	end
end)

local Mods = {
	unfair = false, aimAt = "Head", autoShoot = false, adsOnly = true,
	wallhack = false, espBoxes = false, espNames = false,
	showFps = false, showCoords = false, vision = "default", proMod = false,
}

local function fxFolder()
	local f = Workspace:FindFirstChild("ModMenuFX")
	if not f then
		f = Instance.new("Folder")
		f.Name = "ModMenuFX"
		f.Parent = Workspace
	end
	return f
end

local function localPart(props)
	local p = Instance.new("Part")
	p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
	p.Material = Enum.Material.Neon
	p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
	for k, v in pairs(props) do p[k] = v end
	p.Parent = fxFolder()
	return p
end

-- ---- who there is to aim at, or see ----

-- The bodies there are, as controller aim assist finds them: an NPC is
-- its Puppet (tagged AimAssistTarget) hanging off its hull; a player's is
-- the Puppet under their RawBody. `root` is the whole body, for sight.
local function aimTargets()
	local out = {}
	local function living(model)
		return model:GetAttribute("Dead") ~= true and (tonumber(model:GetAttribute("Health")) or 1) > 0
	end
	for _, model in ipairs(CollectionService:GetTagged("AimAssistTarget")) do
		if model:IsA("Model") and model:IsDescendantOf(Workspace) and living(model) then
			table.insert(out, { model = model, root = model.Parent or model })
		end
	end
	for _, other in ipairs(Players:GetPlayers()) do
		if other ~= plr and other:GetAttribute("Invisible") ~= true then
			local body = Workspace:FindFirstChild(other.UserId .. "RawBody")
			local puppet = body and body:FindFirstChild("Puppet")
			if puppet and living(puppet) then
				table.insert(out, { model = puppet, root = body, player = other })
			end
		end
	end
	return out
end

local AIM_PARTS = { Head = { "Head" }, Chest = { "Torso", "UpperTorso" }, Feet = { "Left Leg", "LeftFoot", "Right Leg" } }

local function aimPartOf(model)
	for _, name in ipairs(AIM_PARTS[Mods.aimAt] or AIM_PARTS.Head) do
		local p = model:FindFirstChild(name)
		if p and p:IsA("BasePart") then return p end
	end
	return model.PrimaryPart or model:FindFirstChildWhichIsA("BasePart")
end

local function ownIgnore()
	local ignore = { fxFolder() }
	local body = Workspace:FindFirstChild(tostring(plr.UserId) .. "RawBody")
	if body then table.insert(ignore, body) end
	local puppet = myPuppet()
	if puppet then table.insert(ignore, puppet) end
	for _, name in ipairs({ "BulletFX", "Ragdolls", "WeaponDrops" }) do
		local f = Workspace:FindFirstChild(name)
		if f then table.insert(ignore, f) end
	end
	return ignore
end

local function canSee(from, part, root)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = ownIgnore()
	local hit = Workspace:Raycast(from, part.Position - from, params)
	return hit == nil or hit.Instance == root or hit.Instance:IsDescendantOf(root)
end

-- ---- the aimbot ----
-- Aimbot (given by the server, the Aimbot attribute, so the host can give
-- it): while you aim, the view snaps to the nearest one you can see near
-- your crosshair. Unfair Aimbot: any of them, anywhere, through walls,
-- aiming or not. Auto Shoot pulls the trigger while it is locked on.

local autoFiring = false
local function releaseTrigger()
	if autoFiring then
		autoFiring = false
		State.triggerDown = false
	end
end

local function aimbotStep()
	local given = plr:GetAttribute("Aimbot") == true
	if not (given or Mods.unfair) or not allowed() or State.wheelOpen then return releaseTrigger() end
	if not State.currentWeaponStats then return releaseTrigger() end
	if not Mods.unfair and Mods.adsOnly and not Input.IsDown("+attack2") then return releaseTrigger() end
	local cam = Workspace.CurrentCamera
	if not cam then return end
	local from = cam.CFrame.Position
	local look = cam.CFrame.LookVector
	local best, bestScore = nil, math.huge
	for _, t in ipairs(aimTargets()) do
		local part = aimPartOf(t.model)
		if part then
			local d = part.Position - from
			local dist = d.Magnitude
			if dist > 1 and dist < (Mods.unfair and 3000 or 600) then
				local angle = math.acos(math.clamp(look:Dot(d.Unit), -1, 1))
				local ok = Mods.unfair or (angle < math.rad(30) and canSee(from, part, t.root or t.model))
				local score = Mods.unfair and dist or angle
				if ok and score < bestScore then best, bestScore = part, score end
			end
		end
	end
	if not best then return releaseTrigger() end
	local aimAt = best.Position
	if Mods.aimAt == "Feet" then aimAt -= Vector3.new(0, best.Size.Y * 0.4, 0) end
	local v = aimAt - from
	local flat = Vector2.new(v.X, v.Z).Magnitude
	local yaw = math.deg(math.atan2(-v.X, -v.Z))
	local pitch = math.deg(math.atan2(v.Y, flat))
	local cur = State.cameraX or 0
	State.cameraX = cur + ((yaw - cur + 180) % 360 - 180)
	State.cameraY = math.clamp(pitch, -89, 89)
	if Mods.autoShoot then
		autoFiring = true
		-- Every other frame, so a semi-automatic's trigger is pulled again.
		State.triggerDown = not State.triggerDown
	else
		releaseTrigger()
	end
end
RunService:BindToRenderStep("GlacierModMenuAim", Enum.RenderPriority.Input.Value + 2, aimbotStep)

-- ---- ESP, wallhack and thermal ----

local espMarks = {}   -- [model] = { highlight, box, name }
local function clearMark(model)
	local m = espMarks[model]
	if not m then return end
	for _, inst in pairs(m) do if typeof(inst) == "Instance" then inst:Destroy() end end
	espMarks[model] = nil
end

local function espStep()
	local thermal = Mods.vision == "thermal"
	local want = (Mods.wallhack or Mods.espBoxes or Mods.espNames or thermal) and allowed()
	local seen = {}
	if want then
		local cam = Workspace.CurrentCamera
		local from = cam and cam.CFrame.Position or Vector3.zero
		local list = aimTargets()
		table.sort(list, function(a, b)
			return (a.model:GetPivot().Position - from).Magnitude < (b.model:GetPivot().Position - from).Magnitude
		end)
		for i, t in ipairs(list) do
			if i > 28 then break end
			local model = t.model
			seen[model] = true
			local m = espMarks[model] or {}
			espMarks[model] = m
			local hot = thermal or Mods.wallhack
			if hot then
				if not m.highlight or not m.highlight.Parent then
					m.highlight = Instance.new("Highlight")
					m.highlight.Adornee = model
					m.highlight.Parent = fxFolder()
				end
				m.highlight.DepthMode = Mods.wallhack and Enum.HighlightDepthMode.AlwaysOnTop or Enum.HighlightDepthMode.Occluded
				m.highlight.FillColor = thermal and Color3.fromRGB(255, 120, 40) or (t.player and Color3.fromRGB(80, 170, 255) or Color3.fromRGB(255, 60, 60))
				m.highlight.FillTransparency = thermal and 0.15 or 0.55
				m.highlight.OutlineColor = Color3.new(1, 1, 1)
			elseif m.highlight then
				m.highlight:Destroy()
				m.highlight = nil
			end
			if Mods.espBoxes then
				if not m.box or not m.box.Parent then
					m.box = Instance.new("SelectionBox")
					m.box.Adornee = model
					m.box.LineThickness = 0.05
					m.box.Parent = fxFolder()
				end
				m.box.Color3 = accent()
			elseif m.box then
				m.box:Destroy()
				m.box = nil
			end
			if Mods.espNames then
				local head = model:FindFirstChild("Head") or model.PrimaryPart
				if head and (not m.name or not m.name.Parent) then
					local bb = Instance.new("BillboardGui")
					bb.AlwaysOnTop = true
					bb.Size = UDim2.fromOffset(200, 40)
					bb.StudsOffsetWorldSpace = Vector3.new(0, 2.6, 0)
					bb.Adornee = head
					bb.LightInfluence = 0
					bb.Parent = fxFolder()
					text(bb, { Size = UDim2.fromScale(1, 1), TextXAlignment = Enum.TextXAlignment.Center,
						TextSize = 16, Name = "Line", TextStrokeTransparency = 0.3 })
					m.name = bb
				end
				if m.name then
					local hp = tonumber(model:GetAttribute("Health"))
					local dist = (model:GetPivot().Position - from).Magnitude
					m.name.Line.Text = ("%s\n%s%dm"):format(t.player and t.player.DisplayName or model.Name,
						hp and ("%d HP  ·  "):format(hp) or "", math.floor(dist * 0.28 + 0.5))
				end
			elseif m.name then
				m.name:Destroy()
				m.name = nil
			end
		end
	end
	for model in pairs(espMarks) do
		if not seen[model] then clearMark(model) end
	end
end

-- ---- other players the menu made invisible ----

local hiddenPlayers = {}
local function invisibleStep()
	for _, other in ipairs(Players:GetPlayers()) do
		if other ~= plr then
			local hide = other:GetAttribute("Invisible") == true
			if hide or hiddenPlayers[other] then
				local ok, puppet = pcall(Glacier.PuppetOf, other)
				if ok and puppet then
					for _, d in ipairs(puppet:GetDescendants()) do
						if d:IsA("BasePart") or d:IsA("Decal") then d.LocalTransparencyModifier = hide and 1 or 0 end
					end
				end
				hiddenPlayers[other] = hide or nil
			end
		end
	end
end

-- ---- visions ----

local VISIONS = {
	default = { label = "Default" },
	thermal = { label = "Thermal", Saturation = -1, Contrast = 0.6, Brightness = -0.05, TintColor = Color3.fromRGB(150, 170, 255) },
	night = { label = "Night Vision", Saturation = -1, Contrast = 0.35, Brightness = 0.3, TintColor = Color3.fromRGB(90, 255, 110) },
	bw = { label = "Black & White", Saturation = -1, Contrast = 0.15 },
	blue = { label = "Blue Tint", TintColor = Color3.fromRGB(150, 190, 255) },
	red = { label = "Red Tint", TintColor = Color3.fromRGB(255, 150, 150) },
	green = { label = "Green Tint", TintColor = Color3.fromRGB(165, 255, 165) },
	fog = { label = "Low Visibility Fog", Saturation = -0.3, fog = true },
	rainbow = { label = "Rainbow Vision", rainbow = true },
	disco = { label = "Disco Fog", fog = true, disco = true },
	cartoon = { label = "Cartoon", Saturation = 1, Contrast = 0.35, Brightness = 0.05 },
	chrome = { label = "Chrome", Saturation = -0.85, Contrast = 0.6, Brightness = 0.12, TintColor = Color3.fromRGB(215, 230, 255) },
}
local VISION_ORDER = { "default", "thermal", "night", "bw", "blue", "red", "green", "fog", "rainbow", "disco", "cartoon", "chrome" }

local visionFx = nil
local fogWas = nil
local function visionStep()
	local v = VISIONS[Mods.vision] or VISIONS.default
	local on = Mods.vision ~= "default" and allowed()
	if on and (not visionFx or not visionFx.Parent) then
		visionFx = Instance.new("ColorCorrectionEffect")
		visionFx.Name = "ModMenuVision"
		visionFx.Parent = Lighting
	end
	if visionFx then
		visionFx.Enabled = on
		if on then
			local t = os.clock()
			visionFx.Saturation = v.Saturation or 0
			visionFx.Contrast = v.Contrast or 0
			visionFx.Brightness = v.Brightness or 0
			visionFx.TintColor = v.rainbow and Color3.fromHSV((t * 0.25) % 1, 0.45, 1) or (v.TintColor or Color3.new(1, 1, 1))
		end
	end
	local atmosphere = Lighting:FindFirstChildOfClass("Atmosphere")
	if on and v.fog then
		if not fogWas then
			fogWas = { start = Lighting.FogStart, finish = Lighting.FogEnd, color = Lighting.FogColor,
				density = atmosphere and atmosphere.Density, haze = atmosphere and atmosphere.Haze,
				acolor = atmosphere and atmosphere.Color, atmosphere = atmosphere }
		end
		local colour = v.disco and Color3.fromHSV((os.clock() * 0.6) % 1, 0.8, 0.9) or Color3.fromRGB(150, 155, 160)
		Lighting.FogStart, Lighting.FogEnd, Lighting.FogColor = 0, 70, colour
		if atmosphere then
			atmosphere.Density, atmosphere.Haze, atmosphere.Color = 0.7, 3, colour
		end
	elseif fogWas then
		Lighting.FogStart, Lighting.FogEnd, Lighting.FogColor = fogWas.start, fogWas.finish, fogWas.color
		local a = fogWas.atmosphere
		if a and a.Parent then a.Density, a.Haze, a.Color = fogWas.density, fogWas.haze, fogWas.acolor end
		fogWas = nil
	end
end

-- Pro Mod: no bob, no breathing -- the old competitive configs.
local PRO_KEYS = { "cl_bobEnabled", "cl_bob_camera_amount", "cl_bob_idle", "cl_bob_tilt" }
local proWas = nil
local function setProMod(on)
	Mods.proMod = on
	if on and not proWas then
		proWas = {}
		for _, k in ipairs(PRO_KEYS) do proWas[k] = Config.Get(k) end
		Config.Set("cl_bobEnabled", false)
		Config.Set("cl_bob_camera_amount", 0)
		Config.Set("cl_bob_idle", 0)
		Config.Set("cl_bob_tilt", 0)
	elseif not on and proWas then
		for k, v in pairs(proWas) do Config.Set(k, v) end
		proWas = nil
	end
end

-- ---- FPS and where you are ----

ui.info = text(gui, {
	Position = UDim2.fromOffset(18, 64), Size = UDim2.fromOffset(460, 48), TextSize = 18,
	TextYAlignment = Enum.TextYAlignment.Top, Visible = false, TextStrokeTransparency = 0.35,
})
local fpsAvg = 60
local function infoStep(dt)
	if dt > 0 then fpsAvg = fpsAvg + (1 / dt - fpsAvg) * 0.08 end
	local lines = {}
	if Mods.showFps then table.insert(lines, ("FPS: %d"):format(math.floor(fpsAvg + 0.5))) end
	if Mods.showCoords then
		local at = positionOf(plr)
		if at then table.insert(lines, ("X %.1f   Y %.1f   Z %.1f"):format(at.X, at.Y, at.Z)) end
	end
	ui.info.Visible = #lines > 0
	if #lines > 0 then
		ui.info.Text = table.concat(lines, "\n")
		ui.info.TextColor3 = accent()
	end
end

-- ---- the server's shows ----

local orbiting = {}   -- [userId] = { parts, angle }
local function orbit(userId, on)
	local was = orbiting[userId]
	if was then
		for _, p in ipairs(was.parts) do p:Destroy() end
		orbiting[userId] = nil
	end
	if not on then return end
	local parts = {}
	for i = 1, 4 do
		parts[i] = localPart({ Size = Vector3.new(1.6, 1.6, 1.6), Color = Color3.fromHSV(i / 4, 0.8, 1), Shape = Enum.PartType.Block })
	end
	orbiting[userId] = { parts = parts, angle = 0 }
end

local function orbitStep(dt)
	for userId, o in pairs(orbiting) do
		local who = Players:GetPlayerByUserId(userId)
		local at = who and positionOf(who)
		if not at then
			orbit(userId, false)
		else
			o.angle += dt * 2.4
			for i, p in ipairs(o.parts) do
				local a = o.angle + i / #o.parts * math.pi * 2
				p.CFrame = CFrame.new(at + Vector3.new(math.cos(a) * 6, 1.5 + math.sin(o.angle * 2 + i) * 1.2, math.sin(a) * 6))
					* CFrame.Angles(o.angle * 2, o.angle, 0)
			end
		end
	end
end

local function burst(at, colour)
	local holder = localPart({ Size = Vector3.one, Transparency = 1, CFrame = CFrame.new(at) })
	local att = Instance.new("Attachment")
	att.Parent = holder
	local pe = Instance.new("ParticleEmitter")
	pe.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	pe.Color = ColorSequence.new(colour)
	pe.LightEmission = 1
	pe.Speed = NumberRange.new(18, 30)
	pe.SpreadAngle = Vector2.new(180, 180)
	pe.Lifetime = NumberRange.new(1, 1.6)
	pe.Drag = 2
	pe.Acceleration = Vector3.new(0, -8, 0)
	pe.Size = NumberSequence.new(1.2, 0)
	pe.Rate = 0
	pe.Parent = att
	pe:Emit(90)
	local light = Instance.new("PointLight")
	light.Color, light.Range, light.Brightness = colour, 40, 4
	light.Parent = holder
	TweenService:Create(light, TweenInfo.new(0.8), { Brightness = 0 }):Play()
	task.delay(2.5, function() holder:Destroy() end)
end

local function fireworks(pos)
	for i = 1, 7 do
		task.delay(i * 0.25 + math.random() * 0.2, function()
			local colour = Color3.fromHSV(math.random(), 0.85, 1)
			local from = pos + Vector3.new(math.random(-6, 6), 1, math.random(-6, 6))
			local to = from + Vector3.new(math.random(-10, 10), 45 + math.random() * 25, math.random(-10, 10))
			local rocket = localPart({ Size = Vector3.new(0.5, 0.5, 0.5), Color = colour, CFrame = CFrame.new(from), Shape = Enum.PartType.Ball })
			local a0, a1 = Instance.new("Attachment"), Instance.new("Attachment")
			a0.Position, a1.Position = Vector3.new(0, 0.2, 0), Vector3.new(0, -0.2, 0)
			a0.Parent, a1.Parent = rocket, rocket
			local trail = Instance.new("Trail")
			trail.Attachment0, trail.Attachment1 = a0, a1
			trail.Color = ColorSequence.new(colour)
			trail.LightEmission = 1
			trail.Lifetime = 0.5
			trail.Parent = rocket
			local tween = TweenService:Create(rocket, TweenInfo.new(1, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { CFrame = CFrame.new(to) })
			tween:Play()
			tween.Completed:Connect(function()
				burst(to, colour)
				rocket:Destroy()
			end)
		end)
	end
end

local function bloodFountain(pos)
	local holder = localPart({ Size = Vector3.one, Transparency = 1, CFrame = CFrame.new(pos + Vector3.new(0, 0.5, 0)) })
	local att = Instance.new("Attachment")
	att.Parent = holder
	local pe = Instance.new("ParticleEmitter")
	pe.Color = ColorSequence.new(Color3.fromRGB(150, 0, 0), Color3.fromRGB(90, 0, 0))
	pe.Speed = NumberRange.new(28, 42)
	pe.SpreadAngle = Vector2.new(14, 14)
	pe.EmissionDirection = Enum.NormalId.Top
	pe.Acceleration = Vector3.new(0, -70, 0)
	pe.Lifetime = NumberRange.new(1.2, 1.8)
	pe.Size = NumberSequence.new(0.5, 0.2)
	pe.Rate = 160
	pe.Parent = att
	task.delay(5, function() pe.Enabled = false end)
	task.delay(7.5, function() holder:Destroy() end)
end

local function lightning(points)
	if type(points) ~= "table" then return end
	local parts = {}
	for i = 1, #points - 1 do
		local a, b = points[i], points[i + 1]
		if typeof(a) == "Vector3" and typeof(b) == "Vector3" then
			local last = a
			for s = 1, 7 do
				local p = a:Lerp(b, s / 7)
				if s < 7 then p += Vector3.new(math.random() - 0.5, math.random() - 0.5, math.random() - 0.5) * 2.2 end
				local len = (p - last).Magnitude
				if len > 1e-3 then
					table.insert(parts, localPart({ Size = Vector3.new(0.22, 0.22, len), Color = Color3.fromRGB(140, 220, 255),
						CFrame = CFrame.lookAt((last + p) / 2, p) }))
				end
				last = p
			end
		end
	end
	for _, p in ipairs(parts) do
		TweenService:Create(p, TweenInfo.new(0.35), { Transparency = 1 }):Play()
	end
	task.delay(0.4, function() for _, p in ipairs(parts) do p:Destroy() end end)
end

-- ---- messages ----

ui.big = text(gui, {
	AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.28), Size = UDim2.new(0.8, 0, 0, 60),
	TextXAlignment = Enum.TextXAlignment.Center, Font = TITLE_FONT, TextSize = 46, Visible = false,
	TextStrokeTransparency = 0.25, TextWrapped = true,
})
ui.tickerBar = make("Frame", gui, {
	AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 0, 1, 0), Size = UDim2.new(1, 0, 0, 30),
	BackgroundColor3 = Color3.new(0, 0, 0), BackgroundTransparency = 0.35, BorderSizePixel = 0,
	Visible = false, ClipsDescendants = true,
})
ui.ticker = text(ui.tickerBar, { Size = UDim2.new(0, 2000, 1, 0), TextSize = 20 })
ui.blind = make("Frame", gui, {
	Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.new(0, 0, 0), BorderSizePixel = 0,
	Visible = false, ZIndex = 50,
})

local bigToken = 0
local function typewriter(message)
	bigToken += 1
	local mine = bigToken
	ui.big.Visible = true
	ui.big.TextTransparency = 0
	ui.big.TextColor3 = Color3.new(1, 1, 1)
	ui.big.TextStrokeColor3 = accent()
	for i = 1, #message do
		if bigToken ~= mine then return end
		ui.big.Text = message:sub(1, i)
		if message:sub(i, i) ~= " " then scrollCue() end
		task.wait(0.045)
	end
	task.wait(3)
	if bigToken ~= mine then return end
	for t = 0, 1, 0.1 do
		ui.big.TextTransparency = t
		task.wait(0.03)
	end
	if bigToken == mine then ui.big.Visible = false end
end

local function flashing(message)
	bigToken += 1
	local mine = bigToken
	ui.big.Visible = true
	ui.big.Text = message
	ui.big.TextTransparency = 0
	local stop = os.clock() + 4.5
	while os.clock() < stop and bigToken == mine do
		ui.big.TextColor3 = Color3.fromHSV((os.clock() * 2) % 1, 0.8, 1)
		ui.big.TextStrokeColor3 = Color3.new(0, 0, 0)
		ui.big.TextTransparency = (math.floor(os.clock() * 4) % 2 == 0) and 0 or 0.6
		task.wait(0.05)
	end
	if bigToken == mine then ui.big.Visible = false end
end

local tickerX = 0
local function tickerStep(dt)
	if not ui.tickerBar.Visible then return end
	local w = ui.ticker.TextBounds.X + 40
	tickerX -= dt * 140
	if tickerX < -w then tickerX = ui.tickerBar.AbsoluteSize.X end
	ui.ticker.Position = UDim2.fromOffset(tickerX, 0)
	ui.ticker.Size = UDim2.new(0, math.max(w, 10), 1, 0)
end

local function showMessage(style, message, from)
	message = tostring(message or "")
	from = tostring(from or "")
	if style == "typewriter" then
		task.spawn(typewriter, message)
	elseif style == "flash" then
		task.spawn(flashing, message)
	elseif style == "ticker" then
		ui.ticker.Text = message
		ui.tickerBar.Visible = message ~= ""
		tickerX = ui.tickerBar.AbsoluteSize.X
	elseif style == "tickeroff" then
		ui.tickerBar.Visible = false
	else
		feed(('<font color="%s">[%s]</font> %s'):format(hex(accent()), from, message))
	end
end

local function blind(seconds)
	ui.blind.Visible = true
	ui.blind.BackgroundTransparency = 0
	task.delay(math.clamp(tonumber(seconds) or 5, 1, 20), function()
		for t = 0, 1, 0.05 do
			ui.blind.BackgroundTransparency = t
			task.wait(0.04)
		end
		ui.blind.Visible = false
	end)
end

-- ---- sounds the server plays for everyone ----

local playing = {}
local function playKey(key)
	if key == "stop" then
		for s in pairs(playing) do s:Stop() s:Destroy() end
		table.clear(playing)
		return
	end
	local def = SoundKeys.Defs[key]
	local id = def and def.ids and def.ids[1]
	if not id then return end
	local s = Instance.new("Sound")
	s.SoundId = id
	s.Volume = math.clamp((tonumber(def.volume) or 0.6) * 1.4, 0, 3)
	s.Looped = false
	s.Parent = SoundService
	playing[s] = true
	s.Ended:Connect(function() playing[s] = nil s:Destroy() end)
	s:Play()
	task.delay(30, function() if s.Parent then playing[s] = nil s:Destroy() end end)
end

RunService.RenderStepped:Connect(function(dt)
	infoStep(dt)
	tickerStep(dt)
	orbitStep(dt)
	visionStep()
end)
task.spawn(function()
	while true do
		task.wait(0.2)
		pcall(espStep)
		pcall(invisibleStep)
	end
end)


local menu -- forward: the open state, below

local Pages = {}

local function me(name) return plr:GetAttribute(name) == true end
local function selfFlag(label, attribute)
	return toggle(label, function() return me(attribute) end, function()
		server("self", attribute)
	end)
end
local function selfScale(label, attribute, options)
	return choice(label, options, function() return tonumber(plr:GetAttribute(attribute)) or 1 end, function(v)
		server("self", attribute, v)
	end)
end
local function localFlag(label, key, onChange)
	return toggle(label, function() return Mods[key] == true end, function(on)
		Mods[key] = on
		if onChange then onChange(on) end
		say(label, on)
	end)
end
local function times(list)
	local out = {}
	for _, v in ipairs(list) do table.insert(out, { label = (v == 1 and "x1  (normal)" or ("x" .. tostring(v))), value = v }) end
	return out
end

-- Where the crosshair meets the world, or nil.
local function aimPoint()
	local cam = Workspace.CurrentCamera
	if not cam then return nil end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local ignore = {}
	local body = Workspace:FindFirstChild(tostring(plr.UserId) .. "RawBody")
	if body then table.insert(ignore, body) end
	if plr.Character then table.insert(ignore, plr.Character) end
	local puppet = myPuppet()
	if puppet then table.insert(ignore, puppet) end
	for _, name in ipairs({ "BulletFX", "NPCs", "Ragdolls", "ModMenuFX" }) do
		local f = Workspace:FindFirstChild(name)
		if f then table.insert(ignore, f) end
	end
	params.FilterDescendantsInstances = ignore
	local hit = Workspace:Raycast(cam.CFrame.Position, cam.CFrame.LookVector * 2000, params)
	return hit and hit.Position or nil, hit and hit.Normal or nil
end

local function atCrosshair(op, arg)
	return function()
		local at = aimPoint()
		if at then server("world", op, at, arg) else say("Aim at something") end
	end
end

--=====================================================================
-- 1. MAIN MODS
--=====================================================================

local FOVS = {
	{ label = "65", value = 65 }, { label = "80  (default)", value = 80 }, { label = "90", value = 90 },
	{ label = "100", value = 100 }, { label = "110", value = 110 }, { label = "120", value = 120 },
}
local GRAVITIES = {
	{ label = "Normal", value = 1 }, { label = "Low", value = 0.4 }, { label = "Moon", value = 0.16 },
	{ label = "Zero", value = 0 }, { label = "Heavy", value = 2 },
}

function Pages.mainMods()
	return { title = "Main Mods", items = {
		toggle("God Mode", function()
			local p = myPuppet()
			return p and p:GetAttribute("God") == true
		end, function(on)
			exec("god")
			say("God Mode", on)
		end),
		toggle("Demi-God", function()
			local p = myPuppet()
			return p and p:GetAttribute("Buddha") == true
		end, function(on)
			exec("buddha")
			say("Demi-God", on)
		end),
		selfFlag("Infinite Ammo", "InfiniteAmmo"),
		selfFlag("Infinite Grenades", "InfiniteGrenades"),
		selfFlag("No Recoil", "NoRecoil"),
		selfFlag("No Spread", "NoSpread"),
		selfFlag("Rapid Fire", "RapidFire"),
		toggle("No Clip / UFO Mode", function() return State.noclip == true end, function(on)
			exec("noclip")
			say("UFO Mode", on)
		end),
		selfFlag("Invisible", "Invisible"),
		selfScale("Super Speed", "ModSpeed", times({ 1, 2, 5, 10 })),
		selfScale("Super Jump", "JumpScale", times({ 1, 2, 4, 8 })),
		selfScale("Gravity", "GravityScale", GRAVITIES),
		toggle("Third Person", function() return State.isThirdPerson == true end, function(on)
			State.isThirdPerson = on
			say("Third Person", on)
		end),
		choice("FOV Editor", FOVS, function() return cvarNumber("fov", 80) end, function(v)
			Config.Set("fov", v)
			say(("FOV: %d"):format(v))
		end),
		selfFlag("Unlimited Stamina", "NoStamina"),
		selfFlag("Auto Revive", "AutoRevive"),
		localFlag("Show Coordinates", "showCoords"),
		localFlag("Show FPS", "showFps"),
		action("Flashlight", function()
			State.flashlightRequested = true
			say("Flashlight toggled")
		end),
		action("Heal", function() exec("heal") say("Healed") end),
		action("Ragdoll", function() exec("ragdoll") say("Ragdolled") end),
		action("Clone Yourself", function() server("do", "clone") end),
		action("Dead Clone", function() server("do", "deadclone") end),
		action("Respawn", function() exec("respawn") say("Respawned") end),
		action("Suicide", function() exec("kill") say("Goodbye") end),
	} }
end

--=====================================================================
-- 2. AIMBOT
--=====================================================================

function Pages.aimbot()
	return { title = "Aimbot Menu", items = {
		selfFlag("Aimbot", "Aimbot"),
		localFlag("Unfair Aimbot", "unfair"),
		choice("Aim Target", { { label = "Head", value = "Head" }, { label = "Chest", value = "Chest" }, { label = "Feet", value = "Feet" } },
			function() return Mods.aimAt end, function(v)
				Mods.aimAt = v
				say(("Aiming at: %s"):format(v))
			end),
		localFlag("Auto Shoot", "autoShoot"),
		localFlag("Required Aim (ADS only)", "adsOnly"),
		localFlag("Wallhack", "wallhack"),
		localFlag("ESP Boxes", "espBoxes"),
		localFlag("ESP Names", "espNames"),
	} }
end

--=====================================================================
-- 3. WEAPONS
--=====================================================================

local CLASS_NAMES = {
	ar = "Rifles", smg = "SMGs", lmg = "LMGs", shotgun = "Shotguns", sniper = "Snipers", pistol = "Pistols",
	rocket = "Launchers", launcher = "Launchers", explosive = "Launchers", melee = "Melee",
}

local function weaponGroups()
	local weapons = givables()
	local groups, order = {}, {}
	for _, e in ipairs(weapons) do
		local stats = ItemRegistry.Stats(e.class)
		local key = type(stats) == "table" and (stats.ammoType or (stats.projectile and "launcher") or stats.slot) or nil
		local name = CLASS_NAMES[tostring(key)] or (key and (tostring(key):gsub("^%l", string.upper))) or "Other"
		if not groups[name] then
			groups[name] = {}
			table.insert(order, name)
		end
		table.insert(groups[name], e)
	end
	table.sort(order)
	return groups, order
end

local function giveFrom(title, entries)
	return function()
		return list(title, entries, function(e)
			exec("give " .. e.class)
			say(("Given: %s"):format(e.label))
		end, "Nothing to give")
	end
end

function Pages.giveWeapons()
	local groups, order = weaponGroups()
	local items = {}
	for _, name in ipairs(order) do
		table.insert(items, { kind = "sub", label = name, page = giveFrom(name, groups[name]),
			current = function() return tostring(#groups[name]) end })
	end
	if #items == 0 then table.insert(items, action("No weapons", function() end)) end
	return { title = "Give Weapon", items = items }
end

function Pages.mods()
	local items = {}
	if not heldClass() then
		table.insert(items, action("Hold a weapon first", function() end))
	end
	for _, mod in ipairs(WeaponTuning.MODS) do
		if mod.roll then
			table.insert(items, action(mod.name, function()
				exec("wedit_mod " .. mod.id)
				say(mod.name .. ": rolled")
			end))
		else
			table.insert(items, toggle(mod.name, function()
				local held = heldClass()
				return held ~= nil and WeaponTuning.ModOn(held, mod)
			end, function(on)
				exec(("wedit_mod %s %s"):format(mod.id, on and "on" or "off"))
				say(mod.name, on)
			end))
		end
	end
	table.insert(items, action("Reset This Weapon", function() exec("wedit_reset") say("Weapon reset") end))
	return { title = "Weapon Mods", items = items }
end

function Pages.grenades()
	local entries = {}
	for kind in pairs(GrenadeDefs.KINDS or {}) do table.insert(entries, { label = kind }) end
	table.sort(entries, function(a, b) return a.label < b.label end)
	local page = list("Equipment", entries, function(e)
		exec("nade_throw " .. e.label)
		say(("Thrown: %s"):format(e.label))
	end, "No grenades")
	table.insert(page.items, 1, action("Give Dev Nades x16", function() exec("give dev_nade 16") say("Dev Nades x16") end))
	return page
end

local function upgradeAll()
	local mod = WeaponTuning.FindMod and WeaponTuning.FindMod("upgrade")
	if not mod then return say("No upgrade mod") end
	local done, seen = 0, {}
	local okInv, Inventory = pcall(require, ReplicatedStorage:WaitForChild("Inventory"))
	if not okInv then return say("No inventory") end
	for slot = 1, 10 do
		local item = Inventory.Get(State, slot)
		local class = item and item.class
		local stats = class and ItemRegistry.Stats(class)
		if class and not seen[class] and type(stats) == "table" and (stats.fireRate or stats.magSize) then
			seen[class] = true
			if not WeaponTuning.ModOn(class, mod) then
				exec(("wedit_mod upgrade on %s"):format(class))
				done += 1
			end
		end
	end
	say(("Upgraded %d weapon%s"):format(done, done == 1 and "" or "s"))
end

function Pages.weapons()
	return { title = "Weapons Menu", items = {
		sub("Give Weapon", Pages.giveWeapons),
		sub("Give Item", function()
			local _, items = givables()
			return giveFrom("Give Item", items)()
		end),
		sub("Equipment", Pages.grenades),
		action("Pack-a-Punch Current Weapon", function()
			if not heldClass() then return say("Hold a weapon first") end
			exec("wedit_mod upgrade on")
			say("Weapon upgraded")
		end),
		action("Upgrade All Weapons", upgradeAll),
		sub("Weapon Mods", Pages.mods),
		action("Death Machine", function()
			if not heldClass() then return say("Hold a weapon first") end
			exec("wedit_mod minigun on")
			if not me("InfiniteAmmo") then server("self", "InfiniteAmmo", true) end
			say("Death Machine", true)
		end),
		action("Give Random Weapon", function() server("do", "random") end),
		action("Give All Weapons", function() server("do", "giveall") end),
		action("Take All Weapons", function() exec("noweapons") say("Weapons taken") end),
		action("Drop Current Weapon", function() exec("dropweapon") say("Dropped") end),
		action("Refill Ammo", function() exec("give_ammo all") say("Max Ammo") end),
		action("Open Weapon Lab", function()
			menu.close()
			exec("wedit")
		end),
	} }
end

--=====================================================================
-- 4. BULLETS
--=====================================================================

local BULLETS = {
	{ "normal", "Normal Bullets" }, { "explosive", "Explosive Bullets" }, { "rocket", "Rocket Bullets" },
	{ "nuke", "Nuke Gun" }, { "molotov", "Molotov Bullets" }, { "lightning", "Lightning Bullets" },
	{ "magic", "Magic Bullets" }, { "teleport", "Teleport Gun" }, { "delete", "Delete Gun" },
	{ "model", "Spawn Model Gun" }, { "gravity", "Gravity Gun" }, { "npc", "NPC Spawn Gun" },
}
local MODELS = { "crate", "barrel", "wall", "ramp", "tower", "platform", "ball" }

-- THE PACKS' PROPS (every pack's Assets/Props, as the server lists them in
-- ReplicatedStorage's GlacierProps): browsed like Dev Tools' Props tab -- a
-- pack, then its folders, then the props.
local function propTree()
	local root = { folders = {}, order = {}, props = {} }
	local raw = ReplicatedStorage:GetAttribute("GlacierProps")
	if type(raw) ~= "string" then return root end
	for path in string.gmatch(raw, "[^\n]+") do
		local parts = string.split(path, "/")
		local node = root
		for i = 1, #parts - 1 do
			local name = parts[i]
			if not node.folders[name] then
				node.folders[name] = { folders = {}, order = {}, props = {} }
				table.insert(node.order, name)
			end
			node = node.folders[name]
		end
		table.insert(node.props, { label = parts[#parts], path = path })
	end
	return root
end

local function countProps(node)
	local n = #node.props
	for _, child in pairs(node.folders) do n += countProps(child) end
	return n
end

-- A page of one shelf: its folders, then its props. `onPick(path, label)`;
-- `current(path)` marks the one in use, when there is one.
local function shelfPage(title, node, onPick, current, extra)
	return function()
		local items = {}
		for _, item in ipairs(extra or {}) do table.insert(items, item) end
		table.sort(node.order)
		for _, name in ipairs(node.order) do
			local child = node.folders[name]
			table.insert(items, { kind = "sub", label = name, page = shelfPage(name, child, onPick, current),
				current = function() return tostring(countProps(child)) end })
		end
		table.sort(node.props, function(a, b) return a.label < b.label end)
		for _, prop in ipairs(node.props) do
			if current then
				table.insert(items, { kind = "option", label = prop.label,
					current = function() return current(prop.path) end,
					run = function() onPick(prop.path, prop.label) end })
			else
				table.insert(items, action(prop.label, function() onPick(prop.path, prop.label) end))
			end
		end
		if #items == 0 then table.insert(items, action("No props in any pack's Assets/Props", function() end)) end
		return { title = title, items = items }
	end
end

local function basicShapes(onPick, current)
	local items = {}
	for _, m in ipairs(MODELS) do
		local label = (m:gsub("^%l", string.upper))
		if current then
			table.insert(items, { kind = "option", label = label, current = function() return current(m) end,
				run = function() onPick(m, label) end })
		else
			table.insert(items, action(label, function() onPick(m, label) end))
		end
	end
	return { title = "Basic Shapes", items = items }
end

function Pages.bullets()
	local items = {}
	for _, b in ipairs(BULLETS) do
		local id, label = b[1], b[2]
		table.insert(items, { kind = "option", label = label,
			current = function()
				local mode = plr:GetAttribute("BulletMode")
				return (mode == nil and id == "normal") or mode == id
			end,
			run = function() server("self", "BulletMode", id) end })
	end
	local function gunModel() return plr:GetAttribute("BulletModel") or "crate" end
	local function setGunModel(path) server("self", "BulletModel", path) end
	local function isGunModel(path) return gunModel() == path end
	table.insert(items, { kind = "sub", label = "Model Gun Fires",
		current = function() return (string.match(gunModel(), "([^/]+)$")) end,
		page = shelfPage("Model Gun Fires", propTree(), setGunModel, isGunModel, {
			sub("Basic Shapes", function() return basicShapes(setGunModel, isGunModel) end),
		}) })
	local kinds = {}
	for _, k in ipairs(splitAttribute("GlacierNPCKinds")) do table.insert(kinds, { label = k, value = k }) end
	if #kinds > 0 then
		table.insert(items, choice("NPC Gun Spawns", kinds, function() return plr:GetAttribute("BulletNPC") or kinds[1].value end,
			function(v) server("self", "BulletNPC", v) end))
	end
	return { title = "Bullets Menu", items = items }
end

--=====================================================================
-- 5. FUN
--=====================================================================

-- Slowest to fastest.
local SLOWMO = {
	{ label = "0.05x", value = 0.05 }, { label = "0.1x", value = 0.1 }, { label = "0.25x", value = 0.25 },
	{ label = "0.5x", value = 0.5 }, { label = "0.75x", value = 0.75 }, { label = "1x  (normal)", value = 1 },
	{ label = "1.5x", value = 1.5 }, { label = "2x", value = 2 }, { label = "3x", value = 3 }, { label = "5x", value = 5 },
}

local function kindList(title, onPick)
	return function()
		local entries = {}
		for _, k in ipairs(splitAttribute("GlacierNPCKinds")) do table.insert(entries, { label = k, kind = k }) end
		return list(title, entries, onPick, "No NPC kinds known")
	end
end

function Pages.spawnNPC()
	local page = kindList("Spawn NPC", function(e)
		exec("npc_create " .. e.kind .. " 1")
		say(("Spawned: %s"):format(e.kind))
	end)()
	table.insert(page.items, action("Kill All NPCs", function() exec("npc_kill") say("Every NPC killed") end))
	table.insert(page.items, action("Clear All NPCs", function() exec("npc_clear") say("Every NPC removed") end))
	return page
end

function Pages.vehicles()
	local names, seen = {}, {}
	for name in pairs(VehicleDefs.Classes or {}) do
		if not seen[name] then seen[name] = true table.insert(names, name) end
	end
	local folder = ReplicatedStorage:FindFirstChild("Vehicles")
	if folder then
		for _, m in ipairs(folder:GetChildren()) do
			if m:IsA("Model") and not seen[m.Name] then seen[m.Name] = true table.insert(names, m.Name) end
		end
	end
	table.sort(names)
	local entries = {}
	for _, n in ipairs(names) do table.insert(entries, { label = n }) end
	return list("Ride a Vehicle", entries, function(e)
		exec("vehicle_spawn " .. e.label)
		say(("Spawned: %s"):format(e.label))
	end, "No vehicles")
end

local SKY_TEXTS = { "GLACIER", "MODDED BY THE HOST", "HELLO WORLD", "GG", "ENTROPY STATION", "LOBBY" }

function Pages.fun()
	local skyTexts = {}
	for _, t in ipairs(SKY_TEXTS) do table.insert(skyTexts, { label = t }) end
	table.insert(skyTexts, 1, { label = plr.DisplayName })
	return { title = "Fun Menu", items = {
		choice("Game Speed", SLOWMO, function() return cvarNumber("host_timescale", 1) end, function(v)
			exec("host_timescale " .. v)
			say(("Time: %sx"):format(tostring(v)))
		end),
		selfFlag("Jetpack (hold jump)", "Jetpack"),
		selfFlag("Human Torch", "Torch"),
		action("Disco Mode", function() server("world", "disco") end),
		action("Earthquake", function() server("world", "earthquake") end),
		action("Rain Explosions", function() server("world", "rainexplode") end),
		action("Grenade Rain at Crosshair", atCrosshair("rain")),
		action("Artillery Strike at Crosshair", atCrosshair("artillery")),
		action("Napalm Strike at Crosshair", atCrosshair("napalm")),
		action("Kamikaze Plane at Crosshair", atCrosshair("kamikaze")),
		action("Nuke at Crosshair", atCrosshair("nuke")),
		sub("NPC Strike at Crosshair", kindList("NPC Strike", function(e)
			local at = aimPoint()
			if at then server("world", "npcstrike", at, e.kind) else say("Aim at something") end
		end)),
		action("Fireworks", atCrosshair("fireworks")),
		action("Blood Fountain", atCrosshair("blood")),
		action("Spinning Models", function() server("do", "spin") end),
		action("Spawn Stairway to Heaven", atCrosshair("stairway")),
		action("Spawn Skybase", function() server("world", "skybase") end),
		action("Spawn Bunker", atCrosshair("bunker")),
		sub("Spawn Sky Text", function()
			return list("Sky Text", skyTexts, function(e)
				local at = aimPoint()
				if at then server("world", "skytext", at, e.label) else say("Aim at something") end
			end)
		end),
		sub("Spawn NPC", Pages.spawnNPC),
		sub("Ride a Vehicle", Pages.vehicles),
	} }
end

--=====================================================================
-- 6. MODELS
--=====================================================================

local LOOKS = { "default", "zombie", "ghost", "gold", "shadow", "neon", "chrome" }

function Pages.models()
	local looks = {}
	for _, l in ipairs(LOOKS) do table.insert(looks, { label = (l:gsub("^%l", string.upper)), value = l }) end
	local function putDown(path)
		local at = aimPoint()
		if at then server("world", "model", at, path) else say("Aim at something") end
	end
	return { title = "Model Menu", items = {
		choice("Change Player Model", looks, function() return plr:GetAttribute("ModLook") or "default" end,
			function(v) server("self", "Look", v) end),
		sub("Spawn Model at Crosshair", shelfPage("Spawn Model", propTree(), putDown, nil, {
			sub("Basic Shapes", function() return basicShapes(putDown) end),
		})),
		action("Delete All Spawned Models", function() server("world", "clearbuilds") end),
	} }
end

--=====================================================================
-- 7. TELEPORT
--=====================================================================

local savedPosition = nil

function Pages.teleportPlayers()
	local entries = {}
	for _, other in ipairs(Players:GetPlayers()) do
		if other ~= plr then table.insert(entries, { label = other.DisplayName, player = other }) end
	end
	return list("Teleport to Player", entries, function(e)
		local pos = e.player.Parent and positionOf(e.player)
		if pos then
			setpos(pos + Vector3.new(0, 1, 0))
			say(("Teleported to %s"):format(e.label))
		else
			say(("%s has no body to go to"):format(e.label))
		end
	end, "Nobody else is here")
end

-- The map's spawn points (its spawn_ tags), its middle, and high above it.
function Pages.locations()
	local entries = {}
	for _, tag in ipairs(CollectionService:GetAllTags()) do
		if string.sub(tag, 1, 6) == "spawn_" then
			for i, part in ipairs(CollectionService:GetTagged(tag)) do
				if part:IsA("BasePart") then
					local name = (tag:sub(7):gsub("^%l", string.upper))
					table.insert(entries, { label = ("Spawn: %s %d"):format(name, i), at = part.Position + Vector3.new(0, 4, 0) })
				end
			end
		end
	end
	table.sort(entries, function(a, b) return a.label < b.label end)
	local map = Workspace:FindFirstChild("Map")
	if map and map:IsA("Model") then
		local cf, size = map:GetBoundingBox()
		table.insert(entries, { label = "Map Centre (on top)", at = cf.Position + Vector3.new(0, size.Y / 2 + 4, 0) })
		table.insert(entries, { label = "Out of Map (above it)", at = cf.Position + Vector3.new(0, size.Y / 2 + 120, 0) })
	end
	return list("Map Locations", entries, function(e)
		setpos(e.at)
		say(("Teleported: %s"):format(e.label))
	end, "No spawn points on this map")
end

function Pages.teleport()
	return { title = "Teleport Menu", items = {
		action("Teleport to Crosshair", function()
			local at, normal = aimPoint()
			if at then
				setpos(at + (normal or Vector3.yAxis) * 2 + Vector3.new(0, 3, 0))
				say("Teleported")
			else
				say("Nothing there to stand on")
			end
		end),
		action("Teleport to Sky", function() server("do", "sky") end),
		action("Save Position", function()
			savedPosition = positionOf(plr)
			say(savedPosition and "Position saved" or "No body to save the position of")
		end),
		action("Load Position", function()
			if savedPosition then
				setpos(savedPosition)
				say("Position loaded")
			else
				say("Nothing saved yet")
			end
		end),
		sub("Teleport to Player", Pages.teleportPlayers),
		action("Teleport All to Me", function() server("all", "bring") end),
		sub("Map Locations", Pages.locations),
	} }
end

--=====================================================================
-- 8. VISIONS
--=====================================================================

function Pages.visions()
	local items = {}
	for _, id in ipairs(VISION_ORDER) do
		table.insert(items, { kind = "option", label = VISIONS[id].label,
			current = function() return Mods.vision == id end,
			run = function()
				Mods.vision = id
				say(("Vision: %s"):format(VISIONS[id].label))
			end })
	end
	table.insert(items, toggle("Pro Mod (no sway / bob)", function() return Mods.proMod end, function(on)
		setProMod(on)
		say("Pro Mod", on)
	end))
	return { title = "Visions Menu", items = items }
end

--=====================================================================
-- 9. MESSAGES
--=====================================================================

local PRESETS = {
	"Welcome to the lobby!", "Modded by the host", "Don't forget to have fun", "GG everyone",
	"Glacier Engine", "Stay frosty", "Hold aim + inspect for the menu", "Lobby closing soon",
}

local function typeMessage(style)
	return action("Type Your Own...", function()
		ui.input.Visible = true
		ui.input.Text = ""
		ui.input:SetAttribute("Style", style)
		ui.input:CaptureFocus()
	end)
end

local function presetPage(title, style)
	return function()
		local items = { typeMessage(style) }
		for _, p in ipairs(PRESETS) do
			table.insert(items, action(p, function() server("message", style, p) end))
		end
		return { title = title, items = items }
	end
end

function Pages.messages()
	return { title = "Message Menu", items = {
		sub("Typewriter Text", presetPage("Typewriter Text", "typewriter")),
		sub("Print Message to All", presetPage("Print to All", "print")),
		action("Flashing Welcome Message", function()
			server("message", "flash", ("Welcome to %s's lobby"):format(plr.DisplayName))
		end),
		sub("Flashing Message", presetPage("Flashing Message", "flash")),
		toggle("Scrolling Ticker Text", function() return ui.tickerBar.Visible end, function(on)
			if on then
				server("message", "ticker", ("%s's lobby  ·  Glacier Engine  ·  Hold aim + inspect for the menu  ·  Have fun"):format(plr.DisplayName))
			else
				server("message", "tickeroff", "")
			end
		end),
		sub("Custom Ticker", presetPage("Custom Ticker", "ticker")),
	} }
end

--=====================================================================
-- 10. SOUNDS
--=====================================================================

function Pages.sounds()
	local keys = {}
	for key, def in pairs(SoundKeys.Defs) do
		if type(def) == "table" and def.ids and #def.ids > 0 and not def.loop and not key:match("__") then
			table.insert(keys, { label = key })
		end
	end
	table.sort(keys, function(a, b) return a.label < b.label end)
	local page = list("Sounds Menu", keys, function(e)
		server("sound", e.label)
	end, "No sounds")
	table.insert(page.items, 1, action("Stop All Sounds", function() server("sound", "stop") end))
	return page
end

--=====================================================================
-- 11. GAME MODES
--=====================================================================

function Pages.gamemodes()
	local names = {}
	local raw = Workspace:GetAttribute("GlacierGamemodes")
	if type(raw) == "string" then
		for n in string.gmatch(raw, "[^,]+") do table.insert(names, { label = n }) end
	end
	local page = list("Game Modes", names, function(e)
		server("gamemode", e.label)
		say(("Game mode: %s"):format(e.label))
	end, "No game modes")
	table.insert(page.items, action("Restart This Game Mode", function() exec("gamemode_restart") say("Restarting") end))
	return page
end

--=====================================================================
-- 12. PLAYERS
--=====================================================================
-- Each player -- you too -- and what can be done to them. The server
-- checks your level against theirs for every one of these.

local function targetPuppet(p)
	local ok, puppet = pcall(Glacier.PuppetOf, p)
	return ok and puppet or nil
end

local function onPlayer(p, op, arg)
	if not p.Parent then return say("They left") end
	server("player", p.UserId, op, arg)
end

function Pages.verify(p)
	return function()
		local items = {}
		local mine = myLevel()
		for level = 0, COHOST do
			if level < mine and (mine >= COHOST or level <= VIP) then
				table.insert(items, { kind = "option", label = LEVEL_NAMES[level],
					current = function() return levelOf(p) == level end,
					run = function() onPlayer(p, "access", level) end })
			end
		end
		if #items == 0 then table.insert(items, action("You cannot verify anyone", function() end)) end
		return { title = "Verify " .. p.DisplayName, items = items }
	end
end

function Pages.giveTo(p)
	return function()
		local weapons = givables()
		return list("Give " .. p.DisplayName, weapons, function(e)
			onPlayer(p, "give", e.class)
		end, "Nothing to give")
	end
end

function Pages.playerPage(p)
	return function()
		local isMe = p == plr
		local items = {}
		if not isMe then
			table.insert(items, { kind = "sub", label = "Verification", page = Pages.verify(p),
				current = function() return LEVEL_NAMES[levelOf(p)] end })
		end
		local more = {
			toggle("Give God Mode", function()
				local puppet = targetPuppet(p)
				return puppet ~= nil and puppet:GetAttribute("God") == true
			end, function() onPlayer(p, "god") end),
			toggle("Give Demi-God", function()
				local puppet = targetPuppet(p)
				return puppet ~= nil and puppet:GetAttribute("Buddha") == true
			end, function() onPlayer(p, "buddha") end),
			toggle("Give Infinite Ammo", function() return p:GetAttribute("InfiniteAmmo") == true end,
				function() onPlayer(p, "infammo") end),
			toggle("Give Aimbot", function() return p:GetAttribute("Aimbot") == true end,
				function() onPlayer(p, "aimbot") end),
			action("Give All Weapons", function() onPlayer(p, "giveall") end),
			sub("Give Weapon", Pages.giveTo(p)),
			action("Teleport to Me", function() onPlayer(p, "bring") end),
			action("Teleport to Them", function() onPlayer(p, "goto") end),
			toggle("Freeze", function() return p:GetAttribute("Frozen") == true end,
				function() onPlayer(p, "freeze") end),
			action("Blind Player", function() onPlayer(p, "blind") end),
			action("Send to Sky", function() onPlayer(p, "launch") end),
			action("Heal", function() onPlayer(p, "heal") end),
			action("Respawn", function() onPlayer(p, "respawn") end),
			action("Kill Player", function() onPlayer(p, "kill") end),
			action("Blow Them Up", function() onPlayer(p, "explode") end),
			action("Take Weapons", function() onPlayer(p, "strip") end),
			toggle("Make Them Invisible", function() return p:GetAttribute("Invisible") == true end,
				function() onPlayer(p, "invisible") end),
			sub("Spawn NPC on Them", kindList("Spawn on " .. p.DisplayName, function(e)
				onPlayer(p, "npc", e.kind)
			end)),
			action("Print Their Info", function() onPlayer(p, "info") end),
		}
		for _, item in ipairs(more) do table.insert(items, item) end
		if not isMe and myLevel() >= COHOST then
			table.insert(items, action("Kick Player", function() onPlayer(p, "kick") end))
		end
		if not isMe and myLevel() >= HOST then
			table.insert(items, action("Make Them Host", function() onPlayer(p, "makehost") end))
		end
		return { title = isMe and (p.DisplayName .. " (You)") or p.DisplayName, items = items }
	end
end

function Pages.players()
	local items = {}
	local everyone = Players:GetPlayers()
	table.sort(everyone, function(a, b)
		if (a == plr) ~= (b == plr) then return a == plr end
		return levelOf(a) > levelOf(b)
	end)
	for _, p in ipairs(everyone) do
		table.insert(items, { kind = "sub", label = p == plr and (p.DisplayName .. "  (You)") or p.DisplayName,
			page = Pages.playerPage(p), current = function() return LEVEL_NAMES[levelOf(p)] end })
	end
	return { title = "Players Menu", items = items }
end

--=====================================================================
-- 13. ALL PLAYERS
--=====================================================================

function Pages.allPlayers()
	local function all(label, op)
		return action(label, function() server("all", op) end)
	end
	local items = {
		all("All God Mode", "god"),
		all("All Infinite Ammo", "infammo"),
		action("All Verified", function() server("allaccess", VERIFIED) end),
		action("All VIP", function() server("allaccess", VIP) end),
		action("Unverify All", function() server("allaccess", 0) end),
		all("Kill All", "kill"),
		all("Freeze All", "freeze"),
		all("Teleport All to Me", "bring"),
		all("Teleport All to Sky", "launch"),
		all("Heal All", "heal"),
		all("Respawn All", "respawn"),
		all("Blow Up All", "explode"),
		all("Take All Weapons", "strip"),
	}
	if myLevel() >= COHOST then
		table.insert(items, action("Kick All", function() server("kickall") end))
	end
	return { title = "All Players Menu", items = items }
end

--=====================================================================
-- 14. LOBBY / HOST
--=====================================================================

function Pages.lobby()
	local gravity = defaultOf("sv_gravity", 72.7)
	local speed = defaultOf("sv_maxspeed", 22.7)
	local jump = defaultOf("sv_jump_impulse", 24.4)
	local function scaled(label, key, base, options)
		local opts = {}
		for _, o in ipairs(options) do table.insert(opts, { label = o[1], value = o[2] }) end
		return choice(label, opts, function() return cvarNumber(key, base) / base end, function(v)
			exec(("%s %s"):format(key, tostring(base * v)))
			say(("%s: x%s"):format(label, tostring(v)))
		end)
	end
	local presets = splitAttribute("GlacierLightPresets")
	local looks = {}
	for _, p in ipairs(presets) do table.insert(looks, { label = p }) end
	local maps = {}
	local folder = ReplicatedStorage:FindFirstChild("Maps")
	if folder then
		for _, m in ipairs(folder:GetChildren()) do table.insert(maps, { label = m.Name }) end
	end
	table.sort(maps, function(a, b) return a.label < b.label end)
	local items = {
		scaled("Gravity", "sv_gravity", gravity, { { "Normal", 1 }, { "Low", 0.4 }, { "Moon", 0.16 }, { "Heavy", 2 } }),
		choice("Timescale", SLOWMO, function() return cvarNumber("host_timescale", 1) end, function(v)
			exec("host_timescale " .. v)
			say(("Time: %sx"):format(tostring(v)))
		end),
		scaled("Jump Height Editor", "sv_jump_impulse", jump, { { "x1  (normal)", 1 }, { "x1.5", 1.5 }, { "x2", 2 }, { "x3", 3 } }),
		scaled("Speed Editor", "sv_maxspeed", speed, { { "x1  (normal)", 1 }, { "x1.5", 1.5 }, { "x2", 2 }, { "x3", 3 } }),
		toggle("Pause Game", function() return Workspace:GetAttribute("ModMenuPaused") ~= nil end,
			function() server("lobby", "pause") end),
		action("Fast Restart", function() exec("mp_restartgame 1") say("Fast restart") end),
		action("Restart Map", function() server("lobby", "restartmap") end),
		action("End Game", function() server("lobby", "endgame") end),
		sub("Change Map", function()
			return list("Change Map", maps, function(e)
				exec("changelevel " .. e.label)
				say(("Loading %s"):format(e.label))
			end, "No maps")
		end),
		sub("Lighting", function()
			return list("Lighting", looks, function(e)
				exec(("light_preset %s 2"):format(e.label))
				say(("Lighting: %s"):format(e.label))
			end, "No lighting presets known")
		end),
		action("Clear Dropped Weapons", function() exec("cleardrops") say("Drops cleared") end),
		action("Delete All Spawned Models", function() server("world", "clearbuilds") end),
		action("Respawn Everyone", function() exec("respawn all") say("Everyone respawned") end),
	}
	if myLevel() >= COHOST then
		table.insert(items, 5, toggle("Anti-Join", function() return Workspace:GetAttribute("ModMenuAntiJoin") == true end,
			function() server("lobby", "antijoin") end))
	end
	if myLevel() >= HOST then
		table.insert(items, 6, toggle("Lock Menu for Others", function() return Workspace:GetAttribute("ModMenuLocked") == true end,
			function() server("lobby", "lockmenu") end))
	end
	return { title = "Lobby / Host Menu", items = items }
end

--=====================================================================
-- 15. MENU CUSTOMIZATION
--=====================================================================

local function optionsOf(order)
	local out = {}
	for _, v in ipairs(order) do
		table.insert(out, { label = (v:gsub("^%l", string.upper)), value = v })
	end
	return out
end

local CUSTOM_KEYS = { "cl_modmenu_theme", "cl_modmenu_bar", "cl_modmenu_bg", "cl_modmenu_title", "cl_modmenu_text",
	"cl_modmenu_side", "cl_modmenu_alpha", "cl_modmenu_anim", "cl_modmenu_sounds", "cl_modmenu_hints" }

function Pages.settings()
	local function colours(label, key, withTheme)
		local order = {}
		if withTheme then table.insert(order, "theme") end
		for _, n in ipairs(COLOUR_ORDER) do table.insert(order, n) end
		return choice(label, optionsOf(order), function() return Config.Get(key) end, function(v)
			Config.Set(key, v)
			paintPanel()
		end)
	end
	local alphas = {}
	for _, a in ipairs({ 0, 0.15, 0.28, 0.45, 0.6, 0.75 }) do
		table.insert(alphas, { label = ("%d%%"):format(math.floor((1 - a) * 100 + 0.5)), value = a })
	end
	return { title = "Menu Customization", items = {
		choice("Menu Theme", optionsOf(THEME_ORDER), function() return Config.Get("cl_modmenu_theme") end, function(v)
			Config.Set("cl_modmenu_theme", v)
		end),
		colours("Scrollbar Color", "cl_modmenu_bar", true),
		colours("Background Color", "cl_modmenu_bg", false),
		colours("Title Color", "cl_modmenu_title", true),
		colours("Text Color", "cl_modmenu_text", false),
		choice("Menu Position", optionsOf({ "left", "center", "right" }), function() return Config.Get("cl_modmenu_side") end, function(v)
			Config.Set("cl_modmenu_side", v)
			menu.place(true)
		end),
		choice("Menu Shader", alphas, function() return cvarNumber("cl_modmenu_alpha", 0.28) end, function(v)
			Config.Set("cl_modmenu_alpha", v)
			paintPanel()
		end),
		toggle("Menu Animations", function() return Config.Get("cl_modmenu_anim") ~= false end, function(on)
			Config.Set("cl_modmenu_anim", on)
		end),
		toggle("Scroll Sounds", function() return Config.Get("cl_modmenu_sounds") ~= false end, function(on)
			Config.Set("cl_modmenu_sounds", on)
		end),
		toggle("Instructions HUD", function() return Config.Get("cl_modmenu_hints") ~= false end, function(on)
			Config.Set("cl_modmenu_hints", on)
		end),
		choice("Open With", optionsOf(COMBO_ORDER), function() return Config.Get("cl_modmenu_combo") end, function(v)
			Config.Set("cl_modmenu_combo", v)
			local c = COMBOS[v]
			if c then say(("Opens with %s + %s"):format(c[3], c[4])) end
		end),
		action("Reset to Default", function()
			for _, k in ipairs(CUSTOM_KEYS) do
				local ok, v = pcall(Config.GetDefault, k)
				if ok then Config.Set(k, v) end
			end
			paintPanel()
			menu.place(true)
			say("Menu reset")
		end),
	} }
end

--=====================================================================
-- PACKS' PAGES
--=====================================================================
-- A pack adds its own page with a Commands module (ReplicatedStorage.
-- PackCommands): its items run console lines -- its own commands -- which
-- the server checks against the level the pack gave each.

local PackCommands = require(ReplicatedStorage:WaitForChild("PackCommands"))

local function packItems(list)
	local items = {}
	for _, it in ipairs(type(list) == "table" and list or {}) do
		if type(it) == "table" then
			local label = tostring(it.label or "?")
			if type(it.items) == "table" then
				local inner = it.items
				table.insert(items, sub(label, function() return { title = label, items = packItems(inner) } end))
			elseif type(it.run) == "string" then
				local line = it.run
				if type(it.on) == "function" then
					local on = it.on
					table.insert(items, toggle(label, function()
						local ok, v = pcall(on, plr)
						return ok and v == true
					end, function(now)
						exec(line)
						say(label, now)
					end))
				else
					table.insert(items, action(label, function()
						exec(line)
						say(label)
					end))
				end
			elseif type(it.run) == "function" then
				-- Runs here, on this screen.
				local fn = it.run
				table.insert(items, action(label, function()
					local ok, why = pcall(fn, plr)
					if not ok then feed(('<font color="%s">%s</font>'):format(BAD, tostring(why))) end
				end))
			end
		end
	end
	if #items == 0 then table.insert(items, action("(nothing here)", function() end)) end
	return items
end

-- Each page with the least level it needs; the server checks again.
function Pages.main()
	local items = {}
	local mine = myLevel()
	local function add(level, item)
		if mine >= level then table.insert(items, item) end
	end
	add(VERIFIED, sub("Main Mods", Pages.mainMods))
	add(VERIFIED, sub("Aimbot Menu", Pages.aimbot))
	add(VERIFIED, sub("Weapons Menu", Pages.weapons))
	add(VERIFIED, sub("Bullets Menu", Pages.bullets))
	add(VIP, sub("Fun Menu", Pages.fun))
	add(VERIFIED, sub("Model Menu", Pages.models))
	add(VERIFIED, sub("Teleport Menu", Pages.teleport))
	add(VERIFIED, sub("Visions Menu", Pages.visions))
	add(VIP, sub("Message Menu", Pages.messages))
	add(VIP, sub("Sounds Menu", Pages.sounds))
	add(ADMIN, sub("Game Modes", Pages.gamemodes))
	add(ADMIN, sub("Players Menu", Pages.players))
	add(ADMIN, sub("All Players Menu", Pages.allPlayers))
	add(ADMIN, sub("Lobby / Host Menu", Pages.lobby))
	-- Then every installed pack's own page.
	local okMenus, menus = pcall(PackCommands.Menus)
	for _, m in ipairs(okMenus and menus or {}) do
		local entry = m
		add(entry.level, sub(entry.title, function() return { title = entry.title, items = packItems(entry.items) } end))
	end
	add(VERIFIED, sub("Menu Customization", Pages.settings))
	add(VERIFIED, action("Close Menu", function() menu.close() end))
	return { title = "Main Menu", items = items }
end


--=====================================================================
-- THE MENU
--=====================================================================

menu = { isOpen = false, stack = {}, claims = {}, held = nil, repeatAt = 0, top = 1, visible = 8 }

local function current() return menu.stack[#menu.stack] end

local function comboOf()
	return COMBOS[tostring(Config.Get("cl_modmenu_combo") or "")] or COMBOS["aim+inspect"]
end

local function rowsFit()
	local h = ui.list.AbsoluteSize.Y
	return math.clamp(math.floor(h / ROW_H), 3, MAX_ROWS)
end

-- Where the panel sits, and where it slides from.
function menu.place(instant)
	local side = Config.Get("cl_modmenu_side")
	if side == "center" then
		-- In the middle, as a box: drops in from the top.
		ui.panel.AnchorPoint = Vector2.new(0.5, 0)
		ui.panel.Size = UDim2.new(0, PANEL_W + 40, 0.86, 0)
		ui.edge.Position = UDim2.new(0, 0, 0, 0)
		ui.edge.Size = UDim2.new(1, 0, 0, 3)
		local shown = UDim2.new(0.5, 0, 0.07, 0)
		if instant then ui.panel.Position = shown end
		return shown, UDim2.new(0.5, 0, -1, 0)
	end
	local left = side == "left"
	ui.panel.Size = UDim2.new(0, PANEL_W, 1, 0)
	ui.edge.Size = UDim2.new(0, 3, 1, 0)
	ui.panel.AnchorPoint = Vector2.new(left and 0 or 1, 0)
	local shown = left and UDim2.new(0, 0, 0, 0) or UDim2.new(1, 0, 0, 0)
	ui.edge.Position = left and UDim2.new(1, -3, 0, 0) or UDim2.new(0, 0, 0, 0)
	if instant then ui.panel.Position = shown end
	return shown, left and UDim2.new(0, -PANEL_W, 0, 0) or UDim2.new(1, PANEL_W, 0, 0)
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
			if ok and v ~= nil then return tostring(v) .. "  ›" end
		end
		return "›"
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
	ui.rule.BackgroundColor3 = colour
	ui.bar.BackgroundColor3 = colourOf("cl_modmenu_bar", colour)
	ui.title.TextColor3 = colourOf("cl_modmenu_title", colour)
	paintPanel()
	local hints = Config.Get("cl_modmenu_hints") ~= false
	ui.footer.Visible, ui.footRule.Visible = hints, hints
	ui.pageTitle.Text = page.title
	ui.status.Text = LEVEL_NAMES[myLevel()] or ""
	ui.status.TextColor3 = colour
	menu.visible = rowsFit()

	local n = #page.items
	entry.index = math.clamp(entry.index, 1, math.max(n, 1))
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
			row.label.TextColor3 = textColour
			row.label.TextSize = selected and 24 or 22
			row.label.TextStrokeColor3 = selected and colour or Color3.new(0, 0, 0)
			row.label.TextStrokeTransparency = selected and 0.55 or 0.7
			row.value.Text = valueText(item, selected)
			row.value.TextColor3 = item.kind == "sub" and colour or textColour
		end
	end
	ui.bar.Visible = n > 0
	ui.bar.Position = UDim2.fromOffset(14, (entry.index - menu.top) * ROW_H + 1)
	ui.moreUp.Visible = menu.top > 1
	ui.moreDown.Visible = menu.top + menu.visible - 1 < n
	ui.moreUp.TextColor3, ui.moreDown.TextColor3 = colour, colour

	local c = comboOf()
	if Input.UsingPad() then
		ui.footer.Text = ("D-Pad ▲▼ Scroll   A / ► Select   B / ◄ Back\n%s + %s to close"):format(c[3], c[4])
	else
		ui.footer.Text = ("[↑][↓] Scroll   [→] Select   [←] Back\n%s + %s to close"):format(c[3], c[4])
	end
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

-- While it is open the d-pad's own binds rest, and on a controller A and B
-- -- whatever is on them, a pack's too (Entropy's backpack is on d-pad up).
local REST = { "+showscores", "drop", "thirdperson", "+lookatweapon" }
local NAV_KEYS = { "dpadup", "dpaddown", "dpadleft", "dpadright", "up", "down", "left", "right",
	"uparrow", "downarrow", "leftarrow", "rightarrow", "return", "enter", "backspace" }

local function restingCommands()
	local out, seen = {}, {}
	local function add(cmd)
		if type(cmd) == "string" and cmd ~= "" and not seen[cmd] then
			seen[cmd] = true
			table.insert(out, cmd)
		end
	end
	for _, cmd in ipairs(REST) do add(cmd) end
	local keys = table.clone(NAV_KEYS)
	if Input.UsingPad() then
		table.insert(keys, "buttona")
		table.insert(keys, "buttonb")
	end
	for _, key in ipairs(keys) do
		local ok, cmd = pcall(Input.GetBind, key)
		if ok then add(cmd) end
	end
	return out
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
	menu.stack = {}
	for _, cmd in ipairs(restingCommands()) do table.insert(menu.claims, Input.Claim(cmd)) end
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
	menu.held = nil
	for _, release in ipairs(menu.claims) do pcall(release) end
	table.clear(menu.claims)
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

local KEYS = {
	[Enum.KeyCode.Up] = "up", [Enum.KeyCode.Down] = "down",
	[Enum.KeyCode.Right] = "right", [Enum.KeyCode.Return] = "select", [Enum.KeyCode.KeypadEnter] = "select",
	[Enum.KeyCode.Left] = "left", [Enum.KeyCode.Backspace] = "back",
	[Enum.KeyCode.DPadUp] = "up", [Enum.KeyCode.DPadDown] = "down",
	[Enum.KeyCode.DPadRight] = "right", [Enum.KeyCode.ButtonA] = "select",
	[Enum.KeyCode.DPadLeft] = "left", [Enum.KeyCode.ButtonB] = "back",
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
	local message = ui.input.Text
	local style = ui.input:GetAttribute("Style") or "print"
	ui.input.Visible = false
	if enter and message:match("%S") then server("message", style, message:sub(1, 140)) end
end)

UserInputService.InputEnded:Connect(function(input)
	if menu.held and menu.held.key == input.KeyCode then menu.held = nil end
end)

-- THE COMBO: the second key pressed while the first is held.
Input.ActionPressed.Event:Connect(function(cmd)
	local combo = comboOf()
	if cmd ~= combo[2] or not Input.IsDown(combo[1]) then return end
	if not menu.isOpen and Input.IsModal() then return end
	-- The press that opened it is not also an inspect.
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
	if menu.held and os.clock() >= menu.repeatAt then
		menu.repeatAt = os.clock() + 0.07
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
	local r = ReplicatedStorage:WaitForChild("ModMenuAction", 30)
	if not r then return end
	r.OnClientEvent:Connect(function(what, a, b, c)
		if what == "fx" then
			if a == "fireworks" and typeof(b) == "Vector3" then fireworks(b)
			elseif a == "blood" and typeof(b) == "Vector3" then bloodFountain(b)
			elseif a == "lightning" then lightning(b)
			elseif a == "orbit" then orbit(tonumber(b) or 0, c == true)
			end
		elseif what == "message" then
			showMessage(a, b, c)
		elseif what == "sound" then
			if type(a) == "string" then playKey(a) end
		elseif what == "blind" then
			blind(a)
		elseif what == "shake" then
			if ExplosionsFX and ExplosionsFX.Quake then ExplosionsFX.Quake(tonumber(a) or 5, 2.5) end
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
