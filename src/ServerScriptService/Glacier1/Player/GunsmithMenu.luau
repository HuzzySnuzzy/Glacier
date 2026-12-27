-- ModuleScript: Player/GunsmithMenu
-- THE GUNSMITH: the gun in your hands, its attachments and its camo
-- (ReplicatedStorage.GlacierModules.Gunsmith; docs/ATTACHMENTS.md). N (`gunsmith`) opens and
-- closes it; so do Escape, Backspace and B on a controller.
--
--   left     the gun's slots (only those it has a place for) and Camo, each
--            with what is on it now
--   middle   the gun as it would be, turning slowly (drag it to turn it)
--   right    what goes in the chosen slot: None, then each that fits
--   bottom   what that does to its numbers, against the bare gun
--
-- Picking one puts it on at once: the server makes the gun with it and
-- swaps it into your hands, rounds kept (GunsmithServer). While the game
-- mode does not allow it (sv_attachments, sv_camos 0) the menu says so.
--
-- YOUR PRESETS (OpenPresets; Glacier.OpenGunsmith("presets"), the Zombies
-- lobby's GUNSMITH): the same, for any gun loaded -- the left column lists
-- them, then that gun's slots -- kept in your save, and put on that gun
-- whenever a game gives it to you (Glacier.KittedGun). The guns are in
-- TABS by sort (Pistols, SMGs, Rifles, Shotguns, LMGs, Snipers, Launchers,
-- Special, Other: a gun's ammoType, `special = true`, a projectile; or its
-- own `sort = "..."`); Q / E or LB / RB, or a click, change tab.
--
-- A THEME (OpenPresets(theme); Glacier.OpenGunsmith("presets", theme)) dresses
-- it as a game mode's own -- Zombies' lobby passes its colours, its font and
-- flat rows over its moving background. Fields, all optional:
--   name (tells one from another), title ("GUNSMITH"), font (a font family,
--   "rbxasset://fonts/families/Oswald.json"), accent, panel, row, chosen,
--   text, dim, good, bad (Color3s), shade (0-1: how much of what is behind
--   shows), panelTransparency, viewportTransparency, flat (rows without
--   boxes: a bar on the chosen one), upper (names in capitals).
-- The gun in your hands (N) is always in the engine's own look.

local Players           = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService        = game:GetService("RunService")
local UserInputService  = game:GetService("UserInputService")
local GuiService        = game:GetService("GuiService")

local Config       = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("Config"))
local UiSound      = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("UiSound"))
local Press        = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("Press"))
local ItemRegistry = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("ItemRegistry"))
local Inventory    = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("Inventory"))
local Gunsmith     = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("Gunsmith"))
local OnlyFor      = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("OnlyFor"))
local Loadouts     = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("Loadouts"))
local State        = require(script.Parent:WaitForChild("State"))
local Input        = require(script.Parent:WaitForChild("Input"))
local GunLevels    = require(script.Parent:WaitForChild("GunLevels"))
local MyCareer     = require(script.Parent:WaitForChild("MyCareer"))
local Goods        = require(script.Parent:WaitForChild("Goods"))

local GunsmithMenu = {}

local plr = Players.LocalPlayer
local OWNER = "gunsmith"

-- The look in use: the engine's, or a game mode's theme over it.
local ENGINE_LOOK = {
	accent = Color3.fromRGB(143, 216, 255), panel = Color3.fromRGB(16, 18, 22), row = Color3.fromRGB(28, 31, 37),
	chosen = Color3.fromRGB(34, 52, 66), text = Color3.fromRGB(232, 236, 242), dim = Color3.fromRGB(150, 156, 166),
	good = Color3.fromRGB(120, 210, 120), bad = Color3.fromRGB(230, 110, 100),
	shade = 0.45, panelTransparency = 0.05, viewportTransparency = 0, title = "GUNSMITH",
}
local ACCENT, PANEL_BG, ROW_BG, CHOSEN_BG, TEXT, DIM, GOOD, BAD
local LOOK = ENGINE_LOOK
local FACE, BOLD_FACE = nil, nil   -- the theme's font, when it has one
local function useLook(theme)
	local t = setmetatable({}, { __index = ENGINE_LOOK })
	if type(theme) == "table" then
		for k, v in pairs(theme) do t[k] = v end
	end
	LOOK = t
	ACCENT, PANEL_BG, ROW_BG, CHOSEN_BG = t.accent, t.panel, t.row, t.chosen
	TEXT, DIM, GOOD, BAD = t.text, t.dim, t.good, t.bad
	FACE, BOLD_FACE = nil, nil
	if type(t.font) == "string" and t.font ~= "" then
		local ok, f = pcall(Font.new, t.font, Enum.FontWeight.Medium)
		local okB, fb = pcall(Font.new, t.font, Enum.FontWeight.Bold)
		FACE, BOLD_FACE = ok and f or nil, okB and fb or nil
	end
end
useLook(nil)
local function shout(s)
	s = tostring(s or "")
	return LOOK.upper and string.upper(s) or s
end

-- THE TABS the guns are listed in, in order (Loadouts has the sorts).
local SORTS, sortOf = Loadouts.SORTS, Loadouts.SortOf

-- The numbers shown, and which way is better.
local STAT_ROWS = {
	{ "magSize", "Magazine", 1, "" },
	{ "reloadTime", "Reload", -1, "s" },
	{ "recoil.scale", "Recoil", -1, "x" },
	{ "accuracy.base", "Spread", -1, "" },
	{ "accuracy.moving", "Spread moving", -1, "" },
	{ "accuracy.air", "Spread jumping", -1, "" },
	{ "ads.zoom", "Aimed view", 0, "" },
	{ "ads.time", "Aim time", -1, "s" },
	{ "equipTime", "Draw time", -1, "s" },
	{ "maxPlayerSpeed", "Move speed", 1, "" },
	{ "damage", "Damage", 1, "" },
	{ "range", "Range", 1, "" },
}

local function valueAt(t, path)
	for part in string.gmatch(path, "[^%.]+") do
		if type(t) ~= "table" then return nil end
		t = t[part]
	end
	return t
end

local function fmt(v, unit)
	if type(v) ~= "number" then return "-" end
	if v == math.huge then return "inf" end
	if math.abs(v - math.floor(v)) < 1e-6 then return tostring(math.floor(v)) .. unit end
	return string.format(math.abs(v) < 0.1 and "%.3f" or "%.2f", v) .. unit
end

-- What an attachment does, in a few words: "Recoil -15%, Magazine +10".
local NAMES = {}
for _, row in ipairs(STAT_ROWS) do NAMES[row[1]] = row[2] end
local function summary(def)
	local parts = {}
	local s = type(def.stats) == "table" and def.stats or {}
	for path, f in pairs(type(s.scale) == "table" and s.scale or {}) do
		if type(f) == "number" and f ~= 1 then
			table.insert(parts, ("%s %s%d%%"):format(NAMES[path] or path, f > 1 and "+" or "", math.floor((f - 1) * 100 + 0.5)))
		end
	end
	for path, n in pairs(type(s.add) == "table" and s.add or {}) do
		if type(n) == "number" and n ~= 0 then
			table.insert(parts, ("%s %s%s"):format(NAMES[path] or path, n > 0 and "+" or "", fmt(n, "")))
		end
	end
	for path, v in pairs(type(s.set) == "table" and s.set or {}) do
		if type(v) == "number" then table.insert(parts, ("%s %s"):format(NAMES[path] or path, fmt(v, ""))) end
	end
	if def.slot == "optic" and tonumber(def.zoom) then table.insert(parts, ("Aimed view %d"):format(def.zoom)) end
	if type(def.laser) == "table" then table.insert(parts, "Laser") end
	if type(def.flashlight) == "table" then table.insert(parts, "Light (flashlight key)") end
	if def.slot == "charm" then table.insert(parts, "Looks only") end
	if type(def.desc) == "string" and def.desc ~= "" then table.insert(parts, 1, def.desc) end
	table.sort(parts)
	return table.concat(parts, ", ")
end
GunsmithMenu.Summary = summary      -- (Player/ClassMenu says it too)

--=====================================================================
-- THE SCREEN
--=====================================================================

local gui, panel, title, subtitle, slotList, optionList, statsLabel, notice, viewport, vcam = nil
local body, tabBar = nil, nil   -- everything on the screen (rebuilt for a new theme), the tabs
local builtLook = nil           -- the theme's name it was built in
local gunTab = nil              -- the tab of guns shown
local isOpen = false
local chosenSlot = "optic"
local preview, previewKey = nil, nil
local turn, dragging, lastX = 0, false, 0
local remote = nil
local noticeToken = 0

local function make(class, parent, props)
	local inst = Instance.new(class)
	for k, v in pairs(props or {}) do inst[k] = v end
	inst.Parent = parent
	return inst
end

local function label(parent, props)
	local l = make("TextLabel", parent, {
		BackgroundTransparency = 1, TextColor3 = TEXT, Font = Enum.Font.GothamMedium, TextSize = 15,
		TextXAlignment = Enum.TextXAlignment.Left, TextWrapped = true,
	})
	for k, v in pairs(props or {}) do l[k] = v end
	-- The theme's font, bold where the engine's is.
	local face = (l.Font == Enum.Font.GothamBold) and BOLD_FACE or FACE
	if face then l.FontFace = face end
	return l
end

local function say(text, bad)
	noticeToken += 1
	local token = noticeToken
	notice.Text = tostring(text or "")
	notice.TextColor3 = bad and BAD or GOOD
	if bad then UiSound.Menu("error") end
	task.delay(3, function()
		if token == noticeToken then notice.Text = "" end
	end)
end

local function buildBody()
	if body then body:Destroy() end
	if preview then preview:Destroy() preview, previewKey = nil, nil end
	builtLook = LOOK.name
	body = make("Frame", gui, { Name = "Body", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1) })
	make("Frame", body, { Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.new(0, 0, 0),
		BackgroundTransparency = LOOK.shade, BorderSizePixel = 0 })
	panel = make("Frame", body, {
		AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(0.86, 0.82),
		BackgroundColor3 = PANEL_BG, BackgroundTransparency = LOOK.panelTransparency, BorderSizePixel = 0,
	})
	make("UISizeConstraint", panel, { MaxSize = Vector2.new(1180, 680) })
	if not LOOK.flat then
		make("UICorner", panel, { CornerRadius = UDim.new(0, 6) })
		make("UIStroke", panel, { Color = ACCENT, Transparency = 0.6, Thickness = 1 })
	end
	make("UIPadding", panel, {
		PaddingTop = UDim.new(0, 14), PaddingBottom = UDim.new(0, 14), PaddingLeft = UDim.new(0, 16), PaddingRight = UDim.new(0, 16),
	})
	title = label(panel, { Size = UDim2.new(1, 0, 0, 28), Font = Enum.Font.GothamBold, TextSize = LOOK.flat and 30 or 24,
		Text = LOOK.title })
	subtitle = label(panel, { Position = UDim2.fromOffset(0, 30), Size = UDim2.new(1, 0, 0, 18), TextColor3 = LOOK.flat and ACCENT or DIM,
		TextSize = 13, Text = "N, Escape or B to close" })
	-- The tabs of guns (your presets' list only).
	tabBar = make("Frame", panel, { Position = UDim2.fromOffset(0, 58), Size = UDim2.new(1, 0, 0, 30),
		BackgroundTransparency = 1, Visible = false })
	make("UIListLayout", tabBar, { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 6),
		SortOrder = Enum.SortOrder.LayoutOrder, VerticalAlignment = Enum.VerticalAlignment.Center })

	slotList = make("ScrollingFrame", panel, {
		Position = UDim2.fromOffset(0, 60), Size = UDim2.new(0, 250, 1, -150), BackgroundTransparency = 1, Selectable = false,
		BorderSizePixel = 0, ScrollBarThickness = 4, AutomaticCanvasSize = Enum.AutomaticSize.Y, CanvasSize = UDim2.new(),
	})
	make("UIListLayout", slotList, { Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder })

	viewport = make("ViewportFrame", panel, {
		Position = UDim2.new(0, 266, 0, 60), Size = UDim2.new(1, -266 - 316, 1, -150),
		BackgroundColor3 = LOOK.flat and PANEL_BG or Color3.fromRGB(10, 12, 15), BackgroundTransparency = LOOK.viewportTransparency,
		BorderSizePixel = 0, Ambient = Color3.fromRGB(150, 150, 160),
		LightColor = Color3.fromRGB(255, 250, 240), LightDirection = Vector3.new(-1, -1, -1),
	})
	if not LOOK.flat then make("UICorner", viewport, { CornerRadius = UDim.new(0, 4) }) end
	vcam = make("Camera", viewport, { FieldOfView = 30 })
	viewport.CurrentCamera = vcam
	viewport.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			dragging, lastX = true, input.Position.X
		end
	end)
	-- Hooked once: the body is built again for another theme, and a second
	-- pair would turn it twice as fast. (This returned from the build here
	-- before -- so a rebuilt body had no option list, and picking a slot
	-- showed nothing.)
	if not gui:GetAttribute("DragHooked") then
		gui:SetAttribute("DragHooked", true)
		UserInputService.InputEnded:Connect(function(input)
			if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
				dragging = false
			end
		end)
		UserInputService.InputChanged:Connect(function(input)
			if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
				turn += (input.Position.X - lastX) * 0.01
				lastX = input.Position.X
			end
		end)
	end

	optionList = make("ScrollingFrame", panel, {
		AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, 0, 0, 60), Size = UDim2.new(0, 300, 1, -150),
		BackgroundTransparency = 1, BorderSizePixel = 0, ScrollBarThickness = 4, Selectable = false,
		AutomaticCanvasSize = Enum.AutomaticSize.Y, CanvasSize = UDim2.new(),
	})
	make("UIListLayout", optionList, { Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder })

	statsLabel = label(panel, {
		AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 0, 1, -22), Size = UDim2.new(1, 0, 0, 58),
		TextSize = 14, TextColor3 = DIM, TextYAlignment = Enum.TextYAlignment.Top, RichText = true, Text = "",
	})
	notice = label(panel, {
		AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 0, 1, 0), Size = UDim2.new(1, 0, 0, 20),
		TextSize = 14, Text = "",
	})
end

local function build()
	if not gui then
		gui = make("ScreenGui", plr:WaitForChild("PlayerGui"), {
			-- Over a game mode's own menus (the Zombies lobby is 49).
			Name = "GlacierGunsmith", ResetOnSpawn = false, IgnoreGuiInset = true, DisplayOrder = 60, Enabled = false,
			ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		})
	end
	if not body or builtLook ~= LOOK.name then buildBody() end
end

-- The lists below the tabs while they show, else up under the title.
local function layoutFor(tabs)
	local top = tabs and 98 or 60
	local h = UDim2.new(0, 0, 1, -(top + 90))
	slotList.Position = UDim2.fromOffset(0, top)
	slotList.Size = UDim2.new(0, 250, h.Height.Scale, h.Height.Offset)
	viewport.Position = UDim2.new(0, 266, 0, top)
	viewport.Size = UDim2.new(1, -266 - 316, h.Height.Scale, h.Height.Offset)
	optionList.Position = UDim2.new(1, 0, 0, top)
	optionList.Size = UDim2.new(0, 300, h.Height.Scale, h.Height.Offset)
	tabBar.Visible = tabs
end

--=====================================================================
-- WHAT IS IN YOUR HANDS
--=====================================================================

local function heldItem()
	local slot = State.activeSlot
	local item = nil
	pcall(function() item = Inventory.Get(State, slot) end)
	return item, slot
end

local function button(parent, text, sub, chosen, order, onClick)
	local flat = LOOK.flat == true
	local b = make("TextButton", parent, {
		Size = UDim2.new(1, -6, 0, sub and 50 or 34), BackgroundColor3 = chosen and CHOSEN_BG or ROW_BG,
		BackgroundTransparency = flat and (chosen and 0.35 or 1) or 0,
		BorderSizePixel = 0, AutoButtonColor = not flat, Text = "", LayoutOrder = order, Selectable = true,
	})
	if flat then
		-- A game mode's flat rows: a bar beside the chosen one, the name lit
		-- under the pointer.
		if chosen then make("Frame", b, { Size = UDim2.new(0, 3, 1, 0), BackgroundColor3 = ACCENT, BorderSizePixel = 0 }) end
	else
		make("UICorner", b, { CornerRadius = UDim.new(0, 4) })
		if chosen then make("UIStroke", b, { Color = ACCENT, Transparency = 0.2, Thickness = 1 }) end
	end
	local name = label(b, { Position = UDim2.fromOffset(10, 4), Size = UDim2.new(1, -20, 0, 22), Text = shout(text),
		Font = Enum.Font.GothamBold, TextSize = flat and 17 or 15, TextTruncate = Enum.TextTruncate.AtEnd, TextWrapped = false,
		TextColor3 = (flat and chosen) and ACCENT or TEXT })
	if flat then
		b.MouseEnter:Connect(function() name.TextColor3 = ACCENT end)
		b.MouseLeave:Connect(function() name.TextColor3 = chosen and ACCENT or TEXT end)
		b.SelectionGained:Connect(function() name.TextColor3 = ACCENT end)
		b.SelectionLost:Connect(function() name.TextColor3 = chosen and ACCENT or TEXT end)
	end
	if sub then
		label(b, { Position = UDim2.fromOffset(10, 25), Size = UDim2.new(1, -20, 0, 20), Text = sub,
			TextColor3 = DIM, TextSize = 12, TextTruncate = Enum.TextTruncate.AtEnd, TextWrapped = false })
	end
	b:SetAttribute("Chosen", chosen == true)
	b.Activated:Connect(onClick)
	return b
end

-- Not to be had yet (locked): faded.
local function dimmed(b)
	if LOOK.flat then
		for _, l in ipairs(b:GetChildren()) do
			if l:IsA("TextLabel") then l.TextTransparency = 0.5 end
		end
	else
		b.BackgroundTransparency = 0.55
	end
end

local function clear(frame)
	for _, c in ipairs(frame:GetChildren()) do
		if c:IsA("GuiObject") then c:Destroy() end
	end
end

local function setPreview(state, attached, camo)
	local key = Gunsmith.ClassFor(state.base, attached, camo)
	if key == previewKey and preview and preview.Parent then return end
	previewKey = key
	if preview then preview:Destroy() preview = nil end
	local ok, model = pcall(Gunsmith.Build, state.base, attached, camo, "Preview")
	if not (ok and model) then return end
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("BasePart") then d.Anchored = true end
	end
	model.Parent = viewport
	preview = model
end

local function frameCamera()
	if not (preview and preview.Parent) then return end
	local cf, size = preview:GetBoundingBox()
	local axes = { { size.X, cf.RightVector }, { size.Y, cf.UpVector }, { size.Z, cf.LookVector } }
	table.sort(axes, function(a, b) return a[1] < b[1] end)
	local side, up, long = axes[1][2], axes[2][2], axes[3][1]
	local dist = (long / 2) / math.tan(math.rad(vcam.FieldOfView / 2)) * 1.35 + axes[1][1]
	local sway = math.sin(os.clock() * 0.6) * 0.35 + turn
	local around = CFrame.fromAxisAngle(up, sway)
	local eye = cf.Position + around:VectorToWorldSpace(side) * dist
	vcam.CFrame = CFrame.lookAt(eye, cf.Position, up)
end

local refresh -- forward

local function send(attached, camo)
	local _, slot = heldItem()
	remote = remote or (ReplicatedStorage:FindFirstChild("GlacierRemotes") or ReplicatedStorage):FindFirstChild("GunsmithRequest")
	if not remote then return say("The gunsmith isn't ready", true) end
	remote:FireServer("set", slot, attached, camo)
end

-- PRESETS (GunsmithMenu.OpenPresets): every gun loaded, not just the one in
-- your hands -- what you put on one here is put on it whenever a game
-- gives you that gun (Glacier.KittedGun: Zombies' buys, crate, upgrader),
-- kept in your save for the whole game.
local mode = "held"        -- held | presets
local presetGun = nil      -- the gun being set up (presets), nil: the list
local buying, buyingAt = nil, 0      -- a camo picked once to be bought, and when
local presets = {}         -- yours, from the server: [gun] = { attached, camo }
local wantFocus = nil      -- where a controller's cursor goes after the next redraw: { list, order }

local function askPresets()
	remote = remote or (ReplicatedStorage:FindFirstChild("GlacierRemotes") or ReplicatedStorage):FindFirstChild("GunsmithRequest")
	if remote then remote:FireServer("presets") end
end

local function sendPreset(gun, attached, camo)
	remote = remote or (ReplicatedStorage:FindFirstChild("GlacierRemotes") or ReplicatedStorage):FindFirstChild("GunsmithRequest")
	if not remote then return say("The gunsmith isn't ready", true) end
	-- Shown at once; the server's answer settles it.
	presets[gun] = (next(attached) ~= nil or camo) and { attached = attached, camo = camo } or nil
	remote:FireServer("preset", gun, attached, camo or false)
end

-- Every gun there is to set up: guns, not made from another (an upgraded
-- or kitted one counts as its gun), with a place for something or a camo.
local function gunList()
	local out = {}
	local camos = false
	for _, c in ipairs(Gunsmith.Camos()) do
		if not Gunsmith.Hidden(c) then camos = true break end
	end
	for class, s in pairs(ItemRegistry.All()) do
		if type(s) == "table" and type(s.fireRate) == "number" and s.slot ~= "melee"
			and type(s.throwable) ~= "table" and s.derivedFrom == nil and s.attachBase == nil
			and not ItemRegistry.Hidden(class) then
			if camos or next(Gunsmith.SlotsFor(class)) ~= nil then
				table.insert(out, { class = class, name = type(s.name) == "string" and s.name ~= "" and s.name or class,
					sort = sortOf(s) })
			end
		end
	end
	table.sort(out, function(a, b) return string.lower(a.name) < string.lower(b.name) end)
	return out
end

local function presetSummary(p)
	if type(p) ~= "table" then return nil end
	local parts = {}
	for _, slot in ipairs(Gunsmith.SLOTS) do
		local a = p.attached and p.attached[slot] and Gunsmith.Attachment(p.attached[slot])
		if a then table.insert(parts, a.label) end
	end
	local c = p.camo and Gunsmith.Camo(p.camo)
	if c then table.insert(parts, c.label .. " camo") end
	return #parts > 0 and table.concat(parts, ", ") or nil
end

-- The tabs there are guns for, in order: { key, label, guns }.
local function gunTabs(list)
	local by, out = {}, {}
	for _, g in ipairs(list) do
		by[g.sort] = by[g.sort] or {}
		table.insert(by[g.sort], g)
	end
	for _, t in ipairs(SORTS) do
		if by[t.key] then
			table.insert(out, { key = t.key, label = t.label, guns = by[t.key] })
			by[t.key] = nil
		end
	end
	local extra = {}
	for key in pairs(by) do table.insert(extra, key) end
	table.sort(extra)
	for _, key in ipairs(extra) do
		table.insert(out, { key = key, label = key:sub(1, 1):upper() .. key:sub(2), guns = by[key] })
	end
	return out
end
local shownTabs = {}

local function drawGunList()
	title.Text = shout(LOOK.title .. "  /  YOUR GUNS")
	subtitle.Text = "Q / E or LB / RB: another tab.  Escape, Backspace or B to close"
	statsLabel.Text = "Pick a gun. What you put on it here is on it whenever a game gives it to you (in Zombies: off a wall, "
		.. "out of the crate, from the upgrader), as far as its level has unlocked."
	local all = gunList()
	shownTabs = gunTabs(all)
	local tab = nil
	for _, t in ipairs(shownTabs) do
		if t.key == gunTab then tab = t end
	end
	tab = tab or shownTabs[1]
	gunTab = tab and tab.key or nil
	-- The tabs.
	for _, c in ipairs(tabBar:GetChildren()) do
		if c:IsA("GuiObject") then c:Destroy() end
	end
	layoutFor(#shownTabs > 0)
	for i, t in ipairs(shownTabs) do
		local on = t.key == gunTab
		local b = make("TextButton", tabBar, {
			AutomaticSize = Enum.AutomaticSize.X, Size = UDim2.fromOffset(0, 28), LayoutOrder = i, Selectable = false,
			BackgroundColor3 = on and CHOSEN_BG or ROW_BG, BackgroundTransparency = LOOK.flat and (on and 0.35 or 1) or 0,
			BorderSizePixel = 0, AutoButtonColor = not LOOK.flat, Text = "",
		})
		if not LOOK.flat then make("UICorner", b, { CornerRadius = UDim.new(0, 4) }) end
		make("UIPadding", b, { PaddingLeft = UDim.new(0, 12), PaddingRight = UDim.new(0, 12) })
		local l = label(b, { AutomaticSize = Enum.AutomaticSize.X, Size = UDim2.fromScale(0, 1), TextWrapped = false,
			Font = Enum.Font.GothamBold, TextSize = 14, Text = shout(t.label) .. "  " .. #t.guns,
			TextColor3 = on and ACCENT or DIM })
		if on then
			make("Frame", b, { AnchorPoint = Vector2.new(0, 1), Position = UDim2.fromScale(0, 1), Size = UDim2.new(1, 0, 0, 2),
				BackgroundColor3 = ACCENT, BorderSizePixel = 0 })
		end
		b.MouseEnter:Connect(function() l.TextColor3 = ACCENT end)
		b.MouseLeave:Connect(function() l.TextColor3 = on and ACCENT or DIM end)
		b.Activated:Connect(function()
			gunTab = t.key
			wantFocus = { list = "slots" }
			refresh()
		end)
	end
	local list = tab and tab.guns or {}
	for i, g in ipairs(list) do
		button(slotList, g.name, presetSummary(presets[g.class]) or "As it comes", false, i, function()
			presetGun = g.class
			wantFocus = { list = "slots" }
			refresh()
		end)
	end
	label(optionList, { Size = UDim2.new(1, -6, 0, 60), TextColor3 = DIM, TextSize = 14, LayoutOrder = 1,
		Text = #all > 0 and "Pick a gun on the left to set it up." or "No guns are installed." })
	if preview then preview:Destroy() preview, previewKey = nil, nil end
end

-- The slots, what goes in them, the numbers and the preview, for `state`
-- ({ base, attached, camo }): the gun in your hands (`item`), or a preset.
local function drawEditor(state, item)
	local isPreset = item == nil
	local stats = ItemRegistry.Stats(state.base) or {}
	layoutFor(false)
	title.Text = shout(LOOK.title) .. "  /  " .. (isPreset and "YOUR " or "") .. string.upper(tostring(stats.name or state.base))
	if GunLevels.On() then
		local _, level, into, need = GunLevels.Get(state.base)
		title.Text = title.Text .. (need == math.huge and "   LV MAX" or ("   LV %d  (%d / %d XP)"):format(level, into, need))
	end
	-- Not unlocked yet: dimmed, the level it takes said, and refused.
	local function locked(kind, name)
		local ok, need, cost = GunLevels.Unlocked(state.base, kind, name)
		if ok then return nil end
		return need and ("Unlocks at level " .. need) or cost and Goods.Price(kind, name) or "Locked", cost
	end
	local slots = Gunsmith.SlotsFor(state.base)
	local options = Gunsmith.OptionsFor(state.base)
	local camos = Gunsmith.Camos()
	-- Only what is for you (OnlyFor: the engine's examples are its owner's),
	-- and whatever the gun already has on.
	local me = game:GetService("Players").LocalPlayer
	for slot, list in pairs(options) do
		local kept = {}
		for _, a in ipairs(list) do
			if state.attached[slot] == a.name or OnlyFor.Allows(me, a.def) then table.insert(kept, a) end
		end
		options[slot] = kept
	end
	-- Hidden camos (Gunsmith.Hidden: Zombies' Upgraded) are never listed;
	-- a gun that has one keeps it, and its camo can't be changed.
	local fixedCamo = state.camo and Gunsmith.Hidden(state.camo) and Gunsmith.Camo(state.camo) or nil
	do
		local kept = {}
		for _, c in ipairs(camos) do
			if not Gunsmith.Hidden(c) and (state.camo == c.name or OnlyFor.Allows(me, c.def)) then table.insert(kept, c) end
		end
		camos = kept
	end
	-- A preset is yours to set whatever this game allows in hand.
	local attachOk = isPreset or Config.sv_attachments ~= false
	local camoOk = isPreset or Config.sv_camos ~= false
	-- Put it on: the gun in your hands at once, or the preset kept.
	local function choose(slotDelta, camoDelta)
		if not isPreset then return send(slotDelta, camoDelta) end
		local attached = table.clone(state.attached)
		for s, n in pairs(slotDelta) do attached[s] = n or nil end
		local camo = state.camo
		if camoDelta ~= nil then camo = camoDelta or nil end
		sendPreset(state.base, attached, camo)
		refresh()
	end

	-- A camo that is for sale: picked twice, it is bought, and goes on.
	local function buy(c, cost)
		local short = cost - MyCareer.Credits()
		if short > 0 then return say(("%s: you need %d more credits"):format(c.label, short), true) end
		if buying ~= c.name or os.clock() - buyingAt > 4 then
			buying, buyingAt = c.name, os.clock()
			return say(("Buy %s, for every weapon? Pick it again"):format(c.label))
		end
		buying = nil
		MyCareer.Buy("camo", c.name, function(done, why)
			if not done then return say(c.label .. ": " .. tostring(why), true) end
			say(c.label .. " is yours, on every weapon")
			-- (If they are still at that gun.)
			local at = isPreset and presetGun or (not isPreset and State.playerBody and (heldItem() or {}).class or nil)
			if isOpen and at == (isPreset and state.base or item.class) then choose({}, c.name) elseif isOpen then refresh() end
		end)
	end

	-- The slots this gun has (and Camo); a preset's list back first.
	local order, any = 0, false
	if isPreset then
		button(slotList, "\u{2039}  All guns", nil, false, -1, function()
			presetGun = nil
			refresh()
		end)
	end
	for _, slot in ipairs(Gunsmith.SLOTS) do
		if slots[slot] then
			any = true
			order += 1
			local on = state.attached[slot]
			local a = on and Gunsmith.Attachment(on)
			button(slotList, Gunsmith.SLOT_LABEL[slot], a and a.label or "None", chosenSlot == slot, order, function()
				chosenSlot = slot
				wantFocus = { list = "options" }
				refresh()
			end)
		end
	end
	if #camos > 0 or fixedCamo then
		any = true
		local c = state.camo and Gunsmith.Camo(state.camo)
		button(slotList, "Camo", c and c.label or "None", chosenSlot == "camo", 99, function()
			chosenSlot = "camo"
			wantFocus = { list = "options" }
			refresh()
		end)
	end
	if not any then
		statsLabel.Text = "This gun takes no attachments, and there are no camos."
	end
	if chosenSlot ~= "camo" and not slots[chosenSlot] then
		for _, slot in ipairs(Gunsmith.SLOTS) do
			if slots[slot] then chosenSlot = slot break end
		end
		if not slots[chosenSlot] and (#camos > 0 or fixedCamo) then chosenSlot = "camo" end
	end

	-- What goes in the chosen one.
	if chosenSlot == "camo" and fixedCamo then
		button(optionList, fixedCamo.label, "Comes with this gun", true, 0, function()
			say(fixedCamo.label .. " comes with this gun and can't be changed", true)
		end)
	elseif chosenSlot == "camo" then
		button(optionList, "None", "The gun as it comes", state.camo == nil, 0, function()
			if not camoOk then return say("Camos can't be changed here", true) end
			choose({}, false)
		end)
		for i, c in ipairs(camos) do
			local moves = Gunsmith.Moves(c.def)
			local why, cost
			if state.camo ~= c.name then why, cost = locked("camo", c.name) end
			local b = button(optionList, c.label, why or (moves and "Moving" or nil), state.camo == c.name, i, function()
				if not camoOk then return say("Camos can't be changed here", true) end
				if cost then return buy(c, cost) end
				if why then return say(c.label .. ": " .. string.lower(why), true) end
				choose({}, c.name)
			end)
			if why then dimmed(b) end
		end
	elseif slots[chosenSlot] then
		local slot = chosenSlot
		button(optionList, "None", nil, state.attached[slot] == nil, 0, function()
			if not attachOk then return say("Attachments can't be changed here", true) end
			choose({ [slot] = false }, nil)
		end)
		for i, a in ipairs(options[slot] or {}) do
			local why = state.attached[slot] ~= a.name and locked("attachment", a.name) or nil
			local b = button(optionList, a.label, why or summary(a.def), state.attached[slot] == a.name, i, function()
				if not attachOk then return say("Attachments can't be changed here", true) end
				if why then return say(a.label .. ": " .. string.lower(why), true) end
				choose({ [slot] = a.name }, nil)
			end)
			if why then dimmed(b) end
		end
		if #(options[slot] or {}) == 0 then
			label(optionList, { Size = UDim2.new(1, -6, 0, 40), TextColor3 = DIM, TextSize = 13, LayoutOrder = 99,
				Text = "Nothing installed fits here." })
		end
	end

	-- Its numbers now, against the bare gun.
	local now
	if isPreset then
		now = Gunsmith.PreviewStats(state.base, state.attached, state.camo) or stats
	else
		now = ItemRegistry.Stats(item.class) or stats
	end
	local lines = {}
	for _, row in ipairs(STAT_ROWS) do
		local before, after = valueAt(stats, row[1]), valueAt(now, row[1])
		if type(before) == "number" and type(after) == "number" and math.abs(before - after) > 1e-6 then
			local better = (after - before) * row[3]
			local colour = better > 0 and "#78d278" or (better < 0 and "#e66e64" or "#e8ecf2")
			table.insert(lines, ('%s <font color="%s">%s → %s</font>'):format(row[2], colour, fmt(before, row[4]), fmt(after, row[4])))
		end
	end
	if any then
		statsLabel.Text = #lines > 0 and table.concat(lines, "      ") or "As it comes."
	end
	if isPreset then
		subtitle.Text = "Yours whenever a game gives you this gun.  Escape, Backspace or B: all guns"
	elseif not attachOk and not camoOk then
		subtitle.Text = "Changing guns is off here.  N, Escape or B to close"
	else
		subtitle.Text = "N, Escape or B to close"
	end
	setPreview(state, state.attached, state.camo)
end

local function redraw()
	if not gui then return end
	clear(slotList)
	clear(optionList)
	if mode == "presets" then
		if not presetGun then return drawGunList() end
		local p = presets[presetGun] or {}
		return drawEditor({
			base = presetGun,
			attached = table.clone(type(p.attached) == "table" and p.attached or {}),
			camo = p.camo,
		}, nil)
	end
	local item = heldItem()
	local state = item and Gunsmith.StateOf(item.class)
	layoutFor(false)
	if not state then
		title.Text = shout(LOOK.title)
		statsLabel.Text = "Hold a gun to change it."
		if preview then preview:Destroy() preview, previewKey = nil, nil end
		return
	end
	drawEditor(state, item)
end

-- ON A CONTROLLER the cursor is kept: the lines are made again on every
-- change, and it goes back to the same line (or where a press sent it:
-- a gun's slots, a slot's options), else the chosen one, else the first.
local function padOn()
	local pad = false
	pcall(function() pad = Input.UsingPad() end)
	return pad
end
local function pickIn(frame, order)
	local byOrder, chosen, first = nil, nil, nil
	for _, c in ipairs(frame:GetChildren()) do
		if c:IsA("TextButton") then
			if order ~= nil and c.LayoutOrder == order then byOrder = c end
			if c:GetAttribute("Chosen") then chosen = chosen or c end
			if c.LayoutOrder >= 0 and (not first or c.LayoutOrder < first.LayoutOrder) then first = c end
		end
	end
	return byOrder or chosen or first
		or frame:FindFirstChildWhichIsA("TextButton")
end
local function focusOn(list, order)
	if not padOn() then return end
	local target = pickIn(list == "options" and optionList or slotList, order)
	if target then GuiService.SelectedObject = target end
end

refresh = function()
	local sel = GuiService.SelectedObject
	local list, order = nil, nil
	if gui and sel and sel:IsDescendantOf(gui) then
		list = (sel.Parent == optionList and "options") or (sel.Parent == slotList and "slots") or nil
		order = sel.LayoutOrder
	end
	if wantFocus then
		list, order = wantFocus.list, wantFocus.order
		wantFocus = nil
	end
	redraw()
	if list then focusOn(list, order) end
end

--=====================================================================
-- OPEN AND SHUT
--=====================================================================

function GunsmithMenu.SetOpen(open)
	if open == isOpen then return end
	-- The gun in your hands needs you alive; your presets do not.
	if open and mode == "held" and (State.dead or not State.playerBody) then return end
	-- Closed in this game (sv_gunsmith 0, Zombies): not on the gun in your
	-- hands -- your presets still open.
	if open and mode == "held" and Config.sv_gunsmith == false then return end
	-- The gun in your hands: always the engine's own look.
	if open and mode == "held" then useLook(nil) end
	build()
	isOpen = open
	gui.Enabled = open
	pcall(Input.SetModal, OWNER, open)
	if open then
		turn = 0
		refresh()
		-- (Opened by A: not before it is up, or it presses the first slot too.)
		Press.WhenUp(function() if isOpen then focusOn("slots") end end)
	else
		local sel = GuiService.SelectedObject
		if sel and sel:IsDescendantOf(gui) then GuiService.SelectedObject = nil end
		if preview then preview:Destroy() preview, previewKey = nil, nil end
		mode, presetGun = "held", nil
	end
end

function GunsmithMenu.IsOpen() return isOpen end

-- YOUR PRESETS: every gun loaded, to set up for whenever a game gives you
-- one (the Zombies lobby's GUNSMITH; Glacier.OpenGunsmith("presets")).
function GunsmithMenu.OpenPresets(theme)
	if isOpen then GunsmithMenu.SetOpen(false) end
	useLook(theme)
	mode, presetGun = "presets", nil
	askPresets()
	GunsmithMenu.SetOpen(true)
end

function GunsmithMenu.Init()
	Config.Command("gunsmith", {
		args = {},
		help = "open or close the gunsmith: the attachments and camo on the gun in your hands",
		run = function()
			if not isOpen and Config.sv_gunsmith == false then
				return false, "the gunsmith doesn't open in this game"
			end
			GunsmithMenu.SetOpen(not isOpen)
			return true
		end,
	})
	pcall(Input.DefineCommand, "gunsmith", { label = "Gunsmith", order = 41, modalPassthrough = true }, "n")
	UserInputService.InputBegan:Connect(function(input)
		if not isOpen then return end
		local kc = input.KeyCode
		-- Another tab of guns (your presets' list).
		local step = (kc == Enum.KeyCode.Q or kc == Enum.KeyCode.ButtonL1) and -1
			or (kc == Enum.KeyCode.E or kc == Enum.KeyCode.ButtonR1) and 1 or nil
		if step and mode == "presets" and not presetGun and #shownTabs > 1 then
			if not Press.Take(input) then return end
			local at = 1
			for i, t in ipairs(shownTabs) do
				if t.key == gunTab then at = i end
			end
			gunTab = shownTabs[(at - 1 + step) % #shownTabs + 1].key
			UiSound.Menu("click")
			wantFocus = { list = "slots" }
			refresh()
			return
		end
		if kc == Enum.KeyCode.Escape or kc == Enum.KeyCode.Backspace or kc == Enum.KeyCode.ButtonB then
			if not Press.Take(input) then return end
			UiSound.Menu("back")
			-- Back a step: from a slot's options to the slots, from a
			-- preset's slots to the list of guns (on the gun it was), then shut.
			local sel = GuiService.SelectedObject
			if kc == Enum.KeyCode.ButtonB and sel and optionList and sel.Parent == optionList then
				focusOn("slots")
				return
			end
			if mode == "presets" and presetGun then
				local was = presetGun
				presetGun = nil
				local order = nil
				for _, t in ipairs(shownTabs) do
					for i, g in ipairs(t.guns) do
						if g.class == was then gunTab, order = t.key, i end
					end
				end
				wantFocus = { list = "slots", order = order }
				refresh()
				return
			end
			GunsmithMenu.SetOpen(false)
		end
	end)
	task.spawn(function()
		remote = (ReplicatedStorage:FindFirstChild("GlacierRemotes") or ReplicatedStorage):WaitForChild("GunsmithRequest", 60)
		if not remote then return end
		remote.OnClientEvent:Connect(function(what, a)
			if what == "presets" then
				presets = type(a) == "table" and a or {}
				if isOpen and mode == "presets" then refresh() end
				return
			end
			if not gui then return end
			if what == "refused" then
				say(a, true)
				-- A preset it would not keep: back to what it has.
				if mode == "presets" then askPresets() end
			elseif what == "done" then
				say("Done", false)
			end
		end)
	end)
	local lastRev, lastSlot = nil, nil
	RunService.RenderStepped:Connect(function()
		if not isOpen then return end
		if mode == "held" then
			if State.dead then
				GunsmithMenu.SetOpen(false)
				return
			end
			-- The gun changed (the server's answer, another slot): drawn again.
			local rev = State.inventoryRev
			if rev ~= lastRev or State.activeSlot ~= lastSlot then
				lastRev, lastSlot = rev, State.activeSlot
				refresh()
			end
		end
		frameCamera()
	end)
	-- Opened from elsewhere (Glacier.OpenGunsmith): ("presets") or the gun
	-- in your hands.
	if not gui then build() end
	local opener = Instance.new("BindableEvent")
	opener.Name = "Open"
	opener.Parent = gui
	opener.Event:Connect(function(which, theme)
		if which == "presets" then GunsmithMenu.OpenPresets(theme) else GunsmithMenu.SetOpen(true) end
	end)
end

return GunsmithMenu
