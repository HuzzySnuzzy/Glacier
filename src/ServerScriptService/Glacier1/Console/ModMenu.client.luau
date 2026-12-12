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

local menu -- forward: the open state, below

local Pages = {}

function Pages.player()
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
		toggle("UFO Mode", function() return State.noclip == true end, function(on)
			exec("noclip")
			say("UFO Mode", on)
		end),
		toggle("Infinite Ammo", function() return plr:GetAttribute("InfiniteAmmo") == true end, function()
			server("infammo")
		end),
		toggle("Third Person", function() return State.isThirdPerson == true end, function(on)
			State.isThirdPerson = on
			say("Third Person", on)
		end),
		action("Flashlight", function()
			State.flashlightRequested = true
			say("Flashlight toggled")
		end),
		action("Heal", function() exec("heal") say("Healed") end),
		action("Ragdoll", function() exec("ragdoll") say("Ragdolled") end),
		action("Respawn", function() exec("respawn") say("Respawned") end),
		action("Suicide", function() exec("kill") say("Goodbye") end),
	} }
end

function Pages.giveList(which)
	return function()
		local weapons, items = givables()
		local entries = which == "weapons" and weapons or items
		return list(which == "weapons" and "Give Weapon" or "Give Item", entries, function(e)
			exec("give " .. e.class)
			say(("Given: %s"):format(e.label))
		end, "Nothing to give")
	end
end

function Pages.mods()
	local items = {}
	local class = heldClass()
	if not class then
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

function Pages.weapons()
	return { title = "Weapons", items = {
		sub("Give Weapon", Pages.giveList("weapons")),
		sub("Give Item", Pages.giveList("items")),
		sub("Weapon Mods", Pages.mods),
		action("Max Ammo", function() exec("give_ammo all") say("Max Ammo") end),
		action("Drop Weapon", function() exec("dropweapon") say("Dropped") end),
		action("Take All Weapons", function() exec("noweapons") say("Weapons taken") end),
		action("Open Weapon Lab", function()
			menu.close()
			exec("wedit")
		end),
	} }
end

-- Slowest to fastest.
local SLOWMO = {
	{ label = "0.05x", value = 0.05 }, { label = "0.1x", value = 0.1 }, { label = "0.25x", value = 0.25 },
	{ label = "0.5x", value = 0.5 }, { label = "0.75x", value = 0.75 }, { label = "1x  (normal)", value = 1 },
	{ label = "1.5x", value = 1.5 }, { label = "2x", value = 2 }, { label = "3x", value = 3 }, { label = "5x", value = 5 },
}

function Pages.spawnNPC()
	local kinds = splitAttribute("GlacierNPCKinds")
	local entries = {}
	for _, k in ipairs(kinds) do table.insert(entries, { label = k, kind = k }) end
	local page = list("Spawn NPC", entries, function(e)
		exec("npc_create " .. e.kind .. " 1")
		say(("Spawned: %s"):format(e.kind))
	end, "No NPC kinds known")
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
	return list("Spawn Vehicle", entries, function(e)
		exec("vehicle_spawn " .. e.label)
		say(("Spawned: %s"):format(e.label))
	end, "No vehicles")
end

function Pages.grenades()
	local entries = {}
	for kind in pairs(GrenadeDefs.KINDS or {}) do table.insert(entries, { label = kind }) end
	table.sort(entries, function(a, b) return a.label < b.label end)
	return list("Throw Grenade", entries, function(e)
		exec("nade_throw " .. e.label)
		say(("Thrown: %s"):format(e.label))
	end, "No grenades")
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
	for _, name in ipairs({ "BulletFX", "NPCs", "Ragdolls" }) do
		local f = Workspace:FindFirstChild(name)
		if f then table.insert(ignore, f) end
	end
	params.FilterDescendantsInstances = ignore
	local hit = Workspace:Raycast(cam.CFrame.Position, cam.CFrame.LookVector * 2000, params)
	return hit and hit.Position or nil, hit and hit.Normal or nil
end

function Pages.fun()
	local gravity = defaultOf("sv_gravity", 72.7)
	local speed = defaultOf("sv_maxspeed", 22.7)
	local jump = defaultOf("sv_jump_impulse", 24.4)
	return { title = "Fun Menu", items = {
		choice("Game Speed", SLOWMO, function() return cvarNumber("host_timescale", 1) end, function(v)
			exec("host_timescale " .. v)
			say(("Time: %sx"):format(tostring(v)))
		end),
		toggle("Low Gravity", function() return cvarNumber("sv_gravity", gravity) < gravity * 0.9 end, function(on)
			exec(("sv_gravity %s"):format(on and tostring(gravity * 0.3) or tostring(gravity)))
			say("Low Gravity", on)
		end),
		toggle("Super Speed", function() return cvarNumber("sv_maxspeed", speed) > speed * 1.1 end, function(on)
			exec(("sv_maxspeed %s"):format(on and tostring(speed * 2) or tostring(speed)))
			say("Super Speed", on)
		end),
		toggle("Super Jump", function() return cvarNumber("sv_jump_impulse", jump) > jump * 1.1 end, function(on)
			exec(("sv_jump_impulse %s"):format(on and tostring(jump * 2.5) or tostring(jump)))
			say("Super Jump", on)
		end),
		action("Nuke at Crosshair", function()
			local at = aimPoint()
			if at then server("world", "nuke", at) else say("Aim at something") end
		end),
		action("Grenade Rain at Crosshair", function()
			local at = aimPoint()
			if at then server("world", "rain", at) else say("Aim at something") end
		end),
		action("Disco Lights", function() server("world", "disco") end),
		sub("Spawn NPC", Pages.spawnNPC),
		sub("Spawn Vehicle", Pages.vehicles),
		sub("Throw Grenade", Pages.grenades),
	} }
end

-- Teleporting: saved here, on this screen, for this session.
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

function Pages.teleport()
	return { title = "Teleport", items = {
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
		action("Teleport to Crosshair", function()
			local cam = Workspace.CurrentCamera
			if not cam then return end
			local params = RaycastParams.new()
			params.FilterType = Enum.RaycastFilterType.Exclude
			local ignore = {}
			local body = Workspace:FindFirstChild(tostring(plr.UserId) .. "RawBody")
			if body then table.insert(ignore, body) end
			if plr.Character then table.insert(ignore, plr.Character) end
			for _, name in ipairs({ "BulletFX", "NPCs", "Ragdolls" }) do
				local f = Workspace:FindFirstChild(name)
				if f then table.insert(ignore, f) end
			end
			params.FilterDescendantsInstances = ignore
			local hit = Workspace:Raycast(cam.CFrame.Position, cam.CFrame.LookVector * 2000, params)
			if hit then
				setpos(hit.Position + hit.Normal * 2 + Vector3.new(0, 3, 0))
				say("Teleported")
			else
				say("Nothing there to stand on")
			end
		end),
		sub("Teleport to Player", Pages.teleportPlayers),
	} }
end

function Pages.world()
	local presets = splitAttribute("GlacierLightPresets")
	local maps = {}
	local folder = ReplicatedStorage:FindFirstChild("Maps")
	if folder then
		for _, m in ipairs(folder:GetChildren()) do table.insert(maps, { label = m.Name }) end
	end
	table.sort(maps, function(a, b) return a.label < b.label end)
	local looks = {}
	for _, p in ipairs(presets) do table.insert(looks, { label = p }) end
	return { title = "World", items = {
		sub("Lighting", function()
			return list("Lighting", looks, function(e)
				exec(("light_preset %s 2"):format(e.label))
				say(("Lighting: %s"):format(e.label))
			end, "No lighting presets known")
		end),
		sub("Change Map", function()
			return list("Change Map", maps, function(e)
				exec("changelevel " .. e.label)
				say(("Loading %s"):format(e.label))
			end, "No maps")
		end),
		action("Clear Dropped Weapons", function() exec("cleardrops") say("Drops cleared") end),
		action("Respawn Everyone", function() exec("respawn all") say("Everyone respawned") end),
		action("Restart Game", function() exec("mp_restartgame 1") say("Restarting") end),
	} }
end

local function optionsOf(order)
	local out = {}
	for _, v in ipairs(order) do
		table.insert(out, { label = (v:gsub("^%l", string.upper)), value = v })
	end
	return out
end

function Pages.settings()
	return { title = "Menu Settings", items = {
		choice("Theme", optionsOf(THEME_ORDER), function() return Config.Get("cl_modmenu_theme") end, function(v)
			Config.Set("cl_modmenu_theme", v)
		end),
		choice("Side", optionsOf({ "right", "left" }), function() return Config.Get("cl_modmenu_side") end, function(v)
			Config.Set("cl_modmenu_side", v)
			menu.place(true)
		end),
		choice("Open With", optionsOf(COMBO_ORDER), function() return Config.Get("cl_modmenu_combo") end, function(v)
			Config.Set("cl_modmenu_combo", v)
			local c = COMBOS[v]
			if c then say(("Opens with %s + %s"):format(c[3], c[4])) end
		end),
		toggle("Sounds", function() return Config.Get("cl_modmenu_sounds") ~= false end, function(on)
			Config.Set("cl_modmenu_sounds", on)
		end),
		action("Close Menu", function() menu.close() end),
	} }
end

--=====================================================================
-- PLAYERS
--=====================================================================
-- Each player, and what can be done to them: verifying them, god, freeze,
-- bring, launch, blow up... The server checks your level against theirs
-- for every one of these.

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
		local items = {
			{ kind = "sub", label = "Verification", page = Pages.verify(p),
				current = function() return LEVEL_NAMES[levelOf(p)] end },
			toggle("God Mode", function()
				local puppet = targetPuppet(p)
				return puppet ~= nil and puppet:GetAttribute("God") == true
			end, function() onPlayer(p, "god") end),
			toggle("Demi-God", function()
				local puppet = targetPuppet(p)
				return puppet ~= nil and puppet:GetAttribute("Buddha") == true
			end, function() onPlayer(p, "buddha") end),
			toggle("Freeze", function() return p:GetAttribute("Frozen") == true end,
				function() onPlayer(p, "freeze") end),
			toggle("Infinite Ammo", function() return p:GetAttribute("InfiniteAmmo") == true end,
				function() onPlayer(p, "infammo") end),
			action("Teleport To Them", function() onPlayer(p, "goto") end),
			action("Bring Them Here", function() onPlayer(p, "bring") end),
			action("Heal", function() onPlayer(p, "heal") end),
			action("Respawn", function() onPlayer(p, "respawn") end),
			action("Kill", function() onPlayer(p, "kill") end),
			action("Launch Into The Sky", function() onPlayer(p, "launch") end),
			action("Blow Them Up", function() onPlayer(p, "explode") end),
			sub("Give Weapon", Pages.giveTo(p)),
			action("Take Their Weapons", function() onPlayer(p, "strip") end),
		}
		if myLevel() >= COHOST then
			table.insert(items, action("Kick", function() onPlayer(p, "kick") end))
		end
		if myLevel() >= HOST then
			table.insert(items, action("Make Them Host", function() onPlayer(p, "makehost") end))
		end
		return { title = p.DisplayName, items = items }
	end
end

function Pages.players()
	local items = {}
	local list_ = Players:GetPlayers()
	table.sort(list_, function(a, b) return levelOf(a) > levelOf(b) end)
	for _, p in ipairs(list_) do
		if p ~= plr then
			table.insert(items, { kind = "sub", label = p.DisplayName, page = Pages.playerPage(p),
				current = function() return LEVEL_NAMES[levelOf(p)] end })
		end
	end
	if #items == 0 then table.insert(items, action("Nobody else is here", function() end)) end
	return { title = "Players", items = items }
end

function Pages.allPlayers()
	local function all(label, op)
		return action(label, function() server("all", op) end)
	end
	return { title = "All Players", items = {
		all("God Mode All", "god"),
		all("Freeze All", "freeze"),
		all("Infinite Ammo All", "infammo"),
		all("Bring All", "bring"),
		all("Heal All", "heal"),
		all("Respawn All", "respawn"),
		all("Launch All", "launch"),
		all("Kill All", "kill"),
		all("Blow Up All", "explode"),
		all("Take All Weapons", "strip"),
	} }
end

-- Each page with the least level it needs; the server checks again.
function Pages.main()
	local items = {}
	local mine = myLevel()
	local function add(level, item)
		if mine >= level then table.insert(items, item) end
	end
	add(VERIFIED, sub("Main Mods", Pages.player))
	add(VERIFIED, sub("Weapons", Pages.weapons))
	add(VERIFIED, sub("Teleport", Pages.teleport))
	add(VIP, sub("Fun Menu", Pages.fun))
	add(ADMIN, sub("World", Pages.world))
	add(ADMIN, sub("Players", Pages.players))
	add(ADMIN, sub("All Players", Pages.allPlayers))
	add(VERIFIED, sub("Menu Settings", Pages.settings))
	return { title = "Main Menu", items = items }
end

--=====================================================================
-- THE MENU
--=====================================================================

menu = { isOpen = false, stack = {}, claims = {}, held = nil, repeatAt = 0, top = 1, visible = 8 }

local function current() return menu.stack[#menu.stack] end

local function allowed()
	return truthy(Config.Get("sv_cheats")) and truthy(Config.Get("sv_modmenu")) and myLevel() >= VERIFIED
end

local function comboOf()
	return COMBOS[tostring(Config.Get("cl_modmenu_combo") or "")] or COMBOS["aim+inspect"]
end

local function rowsFit()
	local h = ui.list.AbsoluteSize.Y
	return math.clamp(math.floor(h / ROW_H), 3, MAX_ROWS)
end

-- Where the panel sits, and where it slides from.
function menu.place(instant)
	local left = Config.Get("cl_modmenu_side") == "left"
	ui.panel.AnchorPoint = Vector2.new(left and 0 or 1, 0)
	local shown = left and UDim2.new(0, 0, 0, 0) or UDim2.new(1, 0, 0, 0)
	ui.edge.Position = left and UDim2.new(1, -3, 0, 0) or UDim2.new(0, 0, 0, 0)
	if instant then ui.panel.Position = shown end
	return shown, left and UDim2.new(0, -PANEL_W, 0, 0) or UDim2.new(1, PANEL_W, 0, 0)
end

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
	ui.edge.BackgroundColor3 = colour
	ui.rule.BackgroundColor3 = colour
	ui.bar.BackgroundColor3 = colour
	ui.title.TextColor3 = colour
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
			row.label.TextSize = selected and 24 or 22
			row.label.TextStrokeColor3 = selected and colour or Color3.new(0, 0, 0)
			row.label.TextStrokeTransparency = selected and 0.55 or 0.7
			row.value.Text = valueText(item, selected)
			row.value.TextColor3 = item.kind == "sub" and colour or Color3.new(1, 1, 1)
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
	ui.panel.Position = hidden
	ui.panel.Visible = true
	ui.panel:TweenPosition(shown, Enum.EasingDirection.Out, Enum.EasingStyle.Quart, 0.18, true)
	push(Pages.main)
	click()
end

function menu.close()
	if not menu.isOpen then return end
	menu.isOpen = false
	menu.held = nil
	for _, release in ipairs(menu.claims) do pcall(release) end
	table.clear(menu.claims)
	local _, hidden = menu.place(false)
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
	r.OnClientEvent:Connect(function(what, a, b)
		if what == "say" then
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
