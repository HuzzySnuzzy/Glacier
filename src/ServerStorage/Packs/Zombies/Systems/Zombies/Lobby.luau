-- ModuleScript: Zombies/Lobby -- the screen before a game starts
--
-- While the Zombies mode is in its lobby (ReplicatedStorage's ZombiesPhase
-- "lobby", or "loading" while the host's map comes up), this stands in for
-- the engine's main menu (Glacier.CoverMenu):
--
--   left          ZOMBIES, and the menu under it: READY UP (everyone's own;
--                 CANCEL READY once ready), MAP, CUSTOM RULES, GAME MODE
--                 (admins: the engine's Packs page), CLASSES and GUNSMITH
--                 (the engine's), OPTIONS (the engine's), LEAVE GAME -- to
--                 the main menu when the game was started from there. An
--                 official match has no host: map and rules are only looked at
--   bottom left   what the highlighted line does
--   right         who is here, each with a ball before their name -- red,
--                 or green and glowing once ready -- the host marked, and
--                 the companion soldiers that will come in (always ready);
--                 over it, the countdown once enough are ready
--
-- The server (Zombies' Ready) starts a 10 second countdown once three in
-- four are ready, and everyone goes in at 0; one player alone goes in as
-- soon as they ready up.
--   MAP           each map's picture (MapImage); TOP-DOWN VIEW, for one that
--                 has it (MapTopDown), is that over the whole screen
--   behind        an image: sv_zombies_lobby_image (blank: dark), in layers
--                 that move with the mouse and to the music (MenuBackdrop)
--
-- Up and down (arrows, the D-pad or the stick) choose; Enter, A or a click
-- picks; Backspace or B goes back. On a rule, left and right step its value.
-- CUSTOM RULES opens on its categories (each rule's `group`, from the
-- server), a page each, with how many on it the host has changed.
-- Everyone sees the same lobby; only the host and admins change anything --
-- each change asks the server (the ZombiesLobby remote), which checks who
-- is asking and sends everyone the new contents. Once the game starts it
-- goes, and the usual main menu is back.

local Players           = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService        = game:GetService("RunService")
local UserInputService  = game:GetService("UserInputService")
local GuiService        = game:GetService("GuiService")
local TweenService      = game:GetService("TweenService")
local Emblems           = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("Emblems"))
local FriendMark        = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("FriendMark"))
local UiSound           = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("UiSound"))
local Typing            = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("Typing"))
local ButtonIcons       = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("ButtonIcons"))

local Lobby = {}

local plr = Players.LocalPlayer

local OWNER = "zombies_lobby"

local BG = Color3.fromRGB(8, 8, 10)
local TEXT = Color3.fromRGB(240, 240, 240)
local IDLE = Color3.fromRGB(170, 170, 170)
local DIM = Color3.fromRGB(92, 92, 96)
local ACCENT = Color3.fromRGB(255, 146, 38)
local GOLD = Color3.fromRGB(255, 214, 90)
local BAD = Color3.fromRGB(255, 96, 84)
local READY_ON = Color3.fromRGB(70, 232, 112)
local READY_OFF = Color3.fromRGB(214, 52, 44)

-- The light's pictures (the engine's glare and flares): the glow round a
-- ready ball, and its star. Missing ones fall back to a soft disc.
local FLARE = {}
do
	local mod = (ReplicatedStorage:FindFirstChild("GlacierModules") or ReplicatedStorage):FindFirstChild("FlareImages")
	local ok, data = false, nil
	if mod then ok, data = pcall(require, mod) end
	if ok and type(data) == "table" then
		for k, v in pairs(data) do
			if type(v) == "number" and v > 0 then
				FLARE[k] = "rbxassetid://" .. tostring(v)
			elseif type(v) == "string" and v ~= "" then
				FLARE[k] = v
			end
		end
	end
end

local ROW_H = 46
local ROW_GAP = 2
local LIST_Y = 226
local LIST_W = 470

-- THE GUNSMITH, dressed as the lobby (Glacier.OpenGunsmith's theme): its
-- font and colours, flat rows over the moving background -- the lobby's
-- own lines hide while it is up.
local SMITH_THEME = {
	name = "zombies", title = "GUNSMITH", font = "rbxasset://fonts/families/Oswald.json",
	accent = ACCENT, panel = BG, row = Color3.fromRGB(24, 24, 28), chosen = Color3.fromRGB(70, 38, 10),
	text = TEXT, dim = IDLE, good = READY_ON, bad = BAD,
	shade = 0.45, panelTransparency = 1, viewportTransparency = 0.55, flat = true, upper = true,
}

-- YOUR CLASSES, in the lobby's colours, and the gunsmith from there too.
local CLASS_THEME = table.clone(SMITH_THEME)
CLASS_THEME.look = "zombies"

local function face(weight)
	local ok, f = pcall(Font.new, "rbxasset://fonts/families/Oswald.json", weight or Enum.FontWeight.Bold)
	return ok and f or nil
end
local HEAVY = face(Enum.FontWeight.Bold)
local MEDIUM = face(Enum.FontWeight.Medium)

local function make(class, parent, props)
	local inst = Instance.new(class)
	for k, v in pairs(props or {}) do inst[k] = v end
	inst.Parent = parent
	return inst
end

local function text(parent, props)
	local t = make("TextLabel", parent, {
		BackgroundTransparency = 1, BorderSizePixel = 0, TextColor3 = TEXT,
		Font = Enum.Font.GothamBold, TextXAlignment = Enum.TextXAlignment.Left,
	})
	if props.FontFace == nil and MEDIUM then t.FontFace = MEDIUM end
	for k, v in pairs(props) do t[k] = v end
	return t
end

-- 2500 -> "2,500"
local function commas(n)
	local s = tostring(math.floor(n))
	local out = s:reverse():gsub("(%d%d%d)", "%1,"):reverse()
	return (out:gsub("^,", ""))
end

local function valueText(rule, v)
	if rule.names then
		for i, c in ipairs(rule.choices) do
			if c == v then return rule.names[i] end
		end
	end
	if type(v) == "boolean" then return v and "On" or "Off" end
	if type(v) == "number" then
		if rule.fmt == "x" then return "x" .. tostring(v) end
		if rule.fmt == "s" then return tostring(v) .. "s" end
		if v == math.floor(v) and math.abs(v) >= 1000 then return commas(v) end
		return tostring(v)
	end
	return tostring(v)
end

local function imageOf(id)
	id = tostring(id or "")
	if id == "" then return "" end
	if id:match("^%d+$") then return "rbxassetid://" .. id end
	return id
end

function Lobby.Start(ctx)
	local G = (ctx and ctx.Glacier) or require(ReplicatedStorage:WaitForChild("Glacier"))
	local Input = nil
	pcall(function() Input = G.Input end)

	local playerGui = plr:WaitForChild("PlayerGui")
	local gui = make("ScreenGui", playerGui, {
		Name = "ZombiesLobby", ResetOnSpawn = false, IgnoreGuiInset = true, Enabled = false,
		-- Under the menu (50): Options opens over the lobby, from it.
		DisplayOrder = 49, ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
	})
	gui:SetAttribute("OwnSounds", true)      -- (its own, here: not Player/MenuSounds')

	-- ---- behind ----
	local back = make("ImageButton", gui, {
		Name = "Background", Size = UDim2.fromScale(1, 1), BackgroundColor3 = BG, BorderSizePixel = 0,
		AutoButtonColor = false, Selectable = false, ScaleType = Enum.ScaleType.Crop, Image = "",
	})
	-- The picture in layers, alive and moving to the music (MenuBackdrop): inside
	-- the background, under the shade. Without it, the one picture as it is.
	local fx = nil
	do
		local ok, made = pcall(function()
			return require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("MenuBackdrop")).new(back, "zombies")
		end)
		if ok then fx = made else warn("[Zombies] the lobby's moving background did not start: " .. tostring(made)) end
	end
	local shade = make("Frame", gui, {
		Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.new(0, 0, 0), BorderSizePixel = 0,
	})
	make("UIGradient", shade, {
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.2), NumberSequenceKeypoint.new(0.45, 0.6), NumberSequenceKeypoint.new(1, 0.75),
		}),
	})
	-- THE CONTENT, on a root inside the screen's safe area (clear of a
	-- phone's notch or Dynamic Island, corners and home bar), laid out for
	-- 1280 x 760 and scaled down to fit anything smaller; 1:1 on anything
	-- bigger. The background above, and the fade, stay edge to edge.
	local probe = make("ScreenGui", playerGui, { Name = "ZombiesLobbySafe", ResetOnSpawn = false, DisplayOrder = -10 })
	pcall(function() probe.ScreenInsets = Enum.ScreenInsets.DeviceSafeInsets end)
	local safe = make("Frame", probe, { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1) })
	local root = make("Frame", gui, { Name = "Root", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 2 })
	local rootScale = make("UIScale", root, { Scale = 1 })
	local function fitRoot()
		local at, size = safe.AbsolutePosition - gui.AbsolutePosition, safe.AbsoluteSize
		if size.X <= 0 or size.Y <= 0 then return end
		local scale = math.clamp(math.min(size.X / 1280, size.Y / 760), 0.4, 1)
		rootScale.Scale = scale
		root.Position = UDim2.fromOffset(at.X, at.Y)
		root.Size = UDim2.fromOffset(size.X / scale, size.Y / scale)
	end
	safe:GetPropertyChangedSignal("AbsoluteSize"):Connect(fitRoot)
	safe:GetPropertyChangedSignal("AbsolutePosition"):Connect(fitRoot)
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(fitRoot)
	task.defer(fitRoot)

	local floor = make("Frame", gui, {
		AnchorPoint = Vector2.new(0, 1), Position = UDim2.fromScale(0, 1), Size = UDim2.new(1, 0, 0, 220),
		BackgroundColor3 = Color3.new(0, 0, 0), BorderSizePixel = 0,
	})
	make("UIGradient", floor, {
		Rotation = 90,
		Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(1, 0.15) }),
	})

	-- ---- the title ----
	local title = text(gui, {
		Position = UDim2.fromOffset(60, 52), Size = UDim2.fromOffset(600, 84),
		Text = "ZOMBIES", TextSize = 82, TextColor3 = TEXT,
		TextStrokeTransparency = 0.6,
	})
	if HEAVY then title.FontFace = HEAVY end
	local subtitle = text(gui, {
		Position = UDim2.fromOffset(64, 138), Size = UDim2.fromOffset(600, 24),
		Text = "CUSTOM GAME", TextSize = 20, TextColor3 = ACCENT,
	})
	-- In a submenu, "< CUSTOM RULES": click it to go back.
	local heading = make("TextButton", root, {
		Position = UDim2.fromOffset(56, 192), Size = UDim2.fromOffset(LIST_W, 30),
		BackgroundTransparency = 1, BorderSizePixel = 0, AutoButtonColor = false, Selectable = false,
		Text = "", TextSize = 20, TextColor3 = IDLE, Font = Enum.Font.GothamBold,
		TextXAlignment = Enum.TextXAlignment.Left,
	})
	if MEDIUM then heading.FontFace = MEDIUM end
	heading.MouseEnter:Connect(function() if heading.Text ~= "" then heading.TextColor3 = ACCENT end end)
	heading.MouseLeave:Connect(function() heading.TextColor3 = IDLE end)

	-- ---- the list ----
	-- As many lines as there is room for above the description; a longer
	-- page (the Mystery Crate, with a line for each gun) scrolls, by the
	-- wheel, a finger, or the cursor going past the end of it.
	local list = make("ScrollingFrame", root, {
		Position = UDim2.fromOffset(44, LIST_Y), Size = UDim2.fromOffset(LIST_W + 16, 8 * (ROW_H + ROW_GAP)),
		BackgroundTransparency = 1, BorderSizePixel = 0, Selectable = false,
		CanvasSize = UDim2.fromOffset(0, 0), ScrollingDirection = Enum.ScrollingDirection.Y,
		ScrollBarThickness = 5, ScrollBarImageColor3 = ACCENT, ScrollBarImageTransparency = 0.3,
		ElasticBehavior = Enum.ElasticBehavior.Never,
	})
	make("UIListLayout", list, { Padding = UDim.new(0, ROW_GAP), SortOrder = Enum.SortOrder.LayoutOrder })
	local function fitList()
		local scale = rootScale.Scale
		local descTop = gui.AbsoluteSize.Y - 142 -- the description's (below), which is not scaled
		local room = (descTop - root.Position.Y.Offset) / scale - LIST_Y - 8
		local fits = math.clamp(math.floor(room / (ROW_H + ROW_GAP)), 8, 16)
		list.Size = UDim2.fromOffset(LIST_W + 16, fits * (ROW_H + ROW_GAP))
	end
	root:GetPropertyChangedSignal("Size"):Connect(fitList)
	rootScale:GetPropertyChangedSignal("Scale"):Connect(fitList)
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(fitList)
	task.defer(fitList)
	local noRing = make("Frame", root, { Name = "NoRing", BackgroundTransparency = 1, Size = UDim2.fromOffset(0, 0), Visible = false })

	-- ---- what it does ----
	local desc = text(gui, {
		AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 60, 1, -78), Size = UDim2.fromOffset(600, 64),
		Text = "", TextSize = 19, TextColor3 = TEXT, TextWrapped = true,
		TextYAlignment = Enum.TextYAlignment.Bottom,
	})
	local hints = text(gui, {
		AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 60, 1, -36), Size = UDim2.fromOffset(700, 22),
		Text = "", TextSize = 16, TextColor3 = DIM,
	})
	local notice = text(gui, {
		AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -130), Size = UDim2.fromOffset(700, 28),
		Text = "", TextSize = 22, TextColor3 = BAD, TextXAlignment = Enum.TextXAlignment.Center,
		TextStrokeTransparency = 0.5, TextTransparency = 1,
	})

	-- ---- the map's picture (its MapImage): on MAP, and in the map list ----
	local preview = make("Frame", root, {
		Position = UDim2.fromOffset(560, 226), Size = UDim2.fromOffset(448, 286),
		BackgroundColor3 = Color3.new(0, 0, 0), BackgroundTransparency = 0.35, BorderSizePixel = 0, Visible = false,
	})
	make("UIStroke", preview, { Color = ACCENT, Thickness = 1, Transparency = 0.5 })
	local previewImage = make("ImageLabel", preview, {
		Position = UDim2.fromOffset(4, 4), Size = UDim2.new(1, -8, 0, 252),
		BackgroundColor3 = Color3.fromRGB(14, 14, 18), BorderSizePixel = 0, ScaleType = Enum.ScaleType.Crop, Image = "",
	})
	local previewNone = text(previewImage, {
		Size = UDim2.fromScale(1, 1), Text = "NO PICTURE", TextSize = 18, TextColor3 = DIM,
		TextXAlignment = Enum.TextXAlignment.Center,
	})
	local previewName = text(preview, {
		Position = UDim2.new(0, 10, 1, -28), Size = UDim2.new(1, -20, 0, 26), Text = "", TextSize = 20, TextColor3 = TEXT,
	})
	if HEAVY then previewName.FontFace = HEAVY end
	local function imageId(id)
		id = tostring(id or "")
		if id == "" then return "" end
		if string.match(id, "^%d+$") then return "rbxassetid://" .. id end
		return id
	end

	-- ---- the map from above (its MapTopDown): the whole screen, until a
	-- click or back ----
	local above = make("TextButton", gui, {
		Name = "TopDown", Size = UDim2.fromScale(1, 1), BackgroundColor3 = BG, BackgroundTransparency = 0.04,
		BorderSizePixel = 0, Text = "", AutoButtonColor = false, Selectable = false, Visible = false, ZIndex = 10,
	})
	text(above, {
		Size = UDim2.new(1, 0, 1, -48), Text = "LOADING THE PICTURE", TextSize = 18, TextColor3 = DIM,
		TextXAlignment = Enum.TextXAlignment.Center,
	})
	local aboveImage = make("ImageLabel", above, {
		Position = UDim2.fromOffset(16, 12), Size = UDim2.new(1, -32, 1, -60),
		BackgroundTransparency = 1, ScaleType = Enum.ScaleType.Fit, Image = "",
	})
	text(above, {
		AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -14), Size = UDim2.fromOffset(500, 24),
		Text = "Click, or press back, to close", TextSize = 16, TextColor3 = IDLE,
		TextXAlignment = Enum.TextXAlignment.Center,
	})
	local aboveCountdown = text(above, {
		AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, -24, 1, -12), Size = UDim2.fromOffset(300, 28),
		Text = "", TextSize = 22, TextColor3 = ACCENT, TextXAlignment = Enum.TextXAlignment.Right,
	})

	-- ---- who is here ----
	local side = make("Frame", root, {
		AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -60, 0, 196), Size = UDim2.fromOffset(380, 460),
		BackgroundTransparency = 1,
	})
	local count = text(side, {
		Size = UDim2.new(1, 0, 0, 26), Text = "", TextSize = 22, TextColor3 = TEXT,
	})
	make("Frame", side, {
		Position = UDim2.fromOffset(0, 30), Size = UDim2.new(1, 0, 0, 2), BackgroundColor3 = ACCENT, BorderSizePixel = 0,
	})
	local readyCount = text(side, {
		AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, 0, 0, 0), Size = UDim2.new(0.5, 0, 0, 26),
		Text = "", TextSize = 18, TextColor3 = IDLE, TextXAlignment = Enum.TextXAlignment.Right,
	})
	local roster = make("Frame", side, {
		Position = UDim2.fromOffset(0, 40), Size = UDim2.new(1, 0, 1, -40), BackgroundTransparency = 1,
	})
	make("UIListLayout", roster, { Padding = UDim.new(0, 4), SortOrder = Enum.SortOrder.LayoutOrder })
	-- THE COUNTDOWN, over who is here, once enough are ready.
	local countdown = text(root, {
		AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, -60, 0, 186), Size = UDim2.fromOffset(380, 50),
		Text = "", TextSize = 34, TextColor3 = ACCENT, TextXAlignment = Enum.TextXAlignment.Right,
		TextStrokeTransparency = 0.6, Visible = false,
	})
	local countdownScale = make("UIScale", countdown, { Scale = 1 })

	local fade = make("Frame", gui, {
		Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.new(0, 0, 0), BorderSizePixel = 0,
		BackgroundTransparency = 1, ZIndex = 20,
	})

	--=================================================================
	-- STATE
	--=================================================================

	local remote = nil
	local state = nil          -- what the server last said (see Zombies' lobbyState)
	local showing = false
	local menu = "main"        -- main | maps | above | rules | group | crate | quit
	local group = nil          -- the category of rules open (menu "group")
	local cursor = 1
	local cameFrom = {}        -- [menu] = the main line it was opened from
	local items = {}
	local rows = {}
	local noticeToken = 0
	local countdownEnds = nil  -- os.clock() when the countdown reaches 0 (nil: none)
	local leaving = false      -- asked to go back to the main menu

	local function send(...)
		if remote then remote:FireServer(...) end
	end

	-- Who is ready: [UserId] = true (the server's list).
	local function readySet()
		local out = {}
		for _, id in ipairs(state and state.ready or {}) do out[id] = true end
		return out
	end

	local function amReady()
		return readySet()[plr.UserId] == true
	end

	local function official() return state ~= nil and state.match == "official" end

	-- The host and admins -- or anyone, with neither here (the server's rule).
	-- An official match: nobody.
	local function canChange()
		if official() then return false end
		if G.IsAdmin(plr) then return true end
		for _, p in ipairs(Players:GetPlayers()) do
			if G.IsAdmin(p) then return false end
		end
		return true
	end

	-- What of their class they go in with here (sv_zombies_class).
	local function classText()
		local part = "sidearm"
		for _, rule in ipairs(state and state.rules or {}) do
			if rule.key == "sv_zombies_class" then part = rule.value end
		end
		return part == "pistol" and "In this game everyone starts with the map's own pistol."
			or part == "all" and "The pistol you start with, and an ability; and your multiplayer class's guns with them."
			or "The pistol you start with, its attachments and camo, and an ability."
	end

	-- What the server said of a map: { name, label, image, top }.
	local function mapEntry(name)
		for _, m in ipairs(state and state.maps or {}) do
			if m.name == name then return m end
		end
		return nil
	end

	local function mapLabel(name)
		local entry = mapEntry(name)
		if entry then return entry.label end
		local label = string.gsub(tostring(name or ""), "^Zombies_", "")
		label = string.gsub(label, "_", " ")
		return label
	end

	local function say(msg, bad)
		noticeToken += 1
		local token = noticeToken
		notice.Text = tostring(msg)
		notice.TextColor3 = bad and BAD or TEXT
		notice.TextTransparency = 0
		task.delay(3, function()
			if token ~= noticeToken then return end
			TweenService:Create(notice, TweenInfo.new(0.4), { TextTransparency = 1 }):Play()
		end)
	end

	local function usingPad()
		local ok, yes = pcall(function() return Input and Input.UsingPad() end)
		return ok and yes == true
	end

	-- Something of the engine's is up over the lobby: Options, Packs, the
	-- classes or the gunsmith.
	local function covered()
		if G.SettingsOpen() then return true end
		local okC, classes = pcall(G.ClassesOpen)
		if okC and classes then return true end
		local okS, store = pcall(G.CareerOpen)
		if okS and store then return true end
		local okD, cards = pcall(G.CardsOpen)
		if okD and cards then return true end
		local okF, friends = pcall(G.FriendsOpen)
		if okF and friends then return true end
		local okG, smith = pcall(G.GunsmithOpen)
		if okG and smith then return true end
		local packs = playerGui:FindFirstChild("GlacierPacks")
		return packs ~= nil and packs:IsA("ScreenGui") and packs.Enabled
	end

	--=================================================================
	-- THE LINES
	--=================================================================

	local rebuild -- forward
	local paintRoster -- forward

	local function open(which)
		cameFrom[which] = cursor
		menu = which
		cursor = 1
		rebuild()
	end

	-- A page inside another goes back to it: the crate and each category
	-- are among the rules, a map from above among the maps.
	local PARENT = { crate = "rules", group = "rules", above = "maps" }

	-- The rules by category, in the order the server lists them:
	-- { { name, rules = { rule }, changed = how many are not as usual } }.
	local function ruleGroups()
		local out, byName = {}, {}
		for _, rule in ipairs(state and state.rules or {}) do
			local name = tostring(rule.group or "Other")
			local g = byName[name]
			if not g then
				g = { name = name, rules = {}, changed = 0 }
				byName[name] = g
				table.insert(out, g)
			end
			table.insert(g.rules, rule)
			if rule.default ~= nil and rule.value ~= rule.default then g.changed += 1 end
		end
		return out
	end

	local function goBack()
		if menu == "main" then return end
		UiSound.Menu("back")
		local was = menu
		menu = PARENT[was] or "main"
		cursor = cameFrom[was] or 1
		rebuild()
	end

	heading.Activated:Connect(function()
		if showing and not covered() then goBack() end
	end)
	above.Activated:Connect(function()
		if showing and menu == "above" and not covered() then goBack() end
	end)

	local function stepRule(rule, step)
		if not (state and rule) then return end
		if not canChange() then
			return say(official() and "An official match plays by the usual rules" or "Only the host can change the rules", true)
		end
		local choices = rule.choices or {}
		if #choices == 0 then return end
		local at = table.find(choices, rule.value)
		if not at then
			-- Set from the console to something not on the list: from the nearest.
			at = step > 0 and 0 or #choices + 1
			if type(rule.value) == "number" then
				for i, c in ipairs(choices) do
					if type(c) == "number" and c <= rule.value then at = i end
				end
			end
		end
		local nextAt = ((at - 1 + step) % #choices) + 1
		rule.value = choices[nextAt]
		send("rule", rule.key, rule.value)
		rebuild()
	end

	local function lines()
		local out = {}
		local function add(item) table.insert(out, item) end
		if not state then
			add({ text = "CONNECTING", disabled = true, desc = "Asking the server about the game." })
			return out
		end
		local can = canChange()
		local mapName = state.map ~= "" and state.map or state.current
		local mapText = mapLabel(mapName)

		if menu == "main" then
			if state.phase == "loading" then
				add({ text = "LOADING " .. string.upper(mapText), disabled = true,
					desc = "The map is coming up. Everyone goes in when it is ready." })
			else
				-- READY UP: everyone's own. The server counts down once
				-- enough are ready; one player alone goes in at once.
				local ready = amReady()
				local function toggle()
					local want = not amReady()
					-- Shown at once; the server's next word settles it.
					local ids = {}
					for _, id in ipairs(state.ready or {}) do
						if id ~= plr.UserId then table.insert(ids, id) end
					end
					if want then table.insert(ids, plr.UserId) end
					state.ready = ids
					send("ready", want)
					rebuild()
					paintRoster()
				end
				if ready then
					add({ text = "CANCEL READY",
						desc = "You are ready. Pick this if you are not, after all.",
						press = toggle })
				else
					add({ text = "READY UP",
						desc = ("Tell everyone you are ready to play %s. The game starts once enough of you are."):format(mapText),
						press = toggle })
				end
			end
			-- (An official match was found on its map: there is no picking another.)
			add({ text = "MAP", value = string.upper(mapText), map = mapName, disabled = official(),
				desc = can and "Choose the map." or official() and "The map this match is on. For another, leave, and pick it under FIND A MATCH." or "The map the host picked.",
				press = not official() and function() open("maps") end or nil })
			add({ text = official() and "RULES" or "CUSTOM RULES",
				desc = can and "Starting round, points, zombie health, the power, the companions, the Mystery Crate and more."
					or official() and "The usual rules: every official match plays by them." or "The rules the host set for this game.",
				press = function() open("rules") end })
			if can and not state.match then
				add({ text = "GAME MODE", desc = "Another game mode, or more packs: the Packs page.",
					press = function() pcall(G.OpenPacks, nil) end })
			end
			add({ text = "CREATE A CLASS", desc = classText(),
				press = function() pcall(G.OpenClasses, CLASS_THEME) end })
			add({ text = "GUNSMITH", desc = "Your guns: attachments and a camo on each, yours whenever you get it in a game "
				.. "-- off a wall, out of the crate, from the upgrader.",
				press = function() pcall(G.OpenGunsmith, "presets", SMITH_THEME) end })
			add({ text = "CARDS", desc = "Your deck for this game, every card there is, and Essence to get more.",
				press = function() pcall(G.OpenCards, CLASS_THEME) end })
			add({ text = "STORE", desc = "Weapons, and camos for all of them, for the credits you earn by playing.",
				press = function() pcall(G.OpenCareer, "store", CLASS_THEME) end })
			add({ text = "BARRACKS", desc = "Your rank and its emblem, prestige, your clan tag, and what you have done.",
				press = function() pcall(G.OpenCareer, "barracks", CLASS_THEME) end })
			add({ text = "FRIENDS", desc = "Who is online. Join them, or ask them in to this game.",
				press = function() pcall(G.OpenFriends, CLASS_THEME) end })
			add({ text = "OPTIONS", desc = "Controls, sound, graphics: your own settings.",
				press = function() pcall(G.OpenSettings) end })
			add({ text = "LEAVE GAME", desc = state.match and "Back to the main menu." or "Leave this server.",
				press = function() open("quit") end })

		elseif menu == "maps" then
			local maps = state.maps or {}
			if #maps == 0 then
				add({ text = "NO ZOMBIES MAPS", disabled = true, desc = "No installed map has zombie spawns (ZombieSpawn)." })
			end
			for _, m in ipairs(maps) do
				local chosen = m.name == mapName
				add({ text = string.upper(m.label), value = chosen and "SELECTED" or nil, disabled = not can, map = m.name,
					desc = chosen and ("%s: the game starts here."):format(m.label)
						or (can and ("Start the game on %s."):format(m.label) or "Only the host picks the map."),
					press = can and function()
						state.map = m.name
						send("map", m.name)
						goBack()
					end or nil })
			end
			local entry = mapEntry(mapName)
			if entry and entry.top then
				add({ text = "TOP-DOWN VIEW", map = mapName, desc = ("%s from above, over the whole screen."):format(mapText),
					press = function() open("above") end })
			end
			add({ text = "BACK", desc = "Back to the lobby.", press = goBack, back = true })

		elseif menu == "above" then
			add({ text = "BACK", desc = "Back to the maps.", press = goBack, back = true })

		elseif menu == "crate" then
			local crate = state.crate or { guns = {} }
			-- Each one's own: step it, tell the server, show it at once.
			local function setGun(g, on)
				g.on = on
				send("crate_gun", g.class, on)
				rebuild()
			end
			add({ text = "UPGRADED WEAPONS", value = crate.upgraded and "On" or "Off", disabled = not can,
				desc = "Upgraded guns come out too, a quarter as often as their own: another weapon (the Flintlock's is the Hellock), or the gun made better (Mk II).",
				step = can and function()
					crate.upgraded = not crate.upgraded
					send("crate_upgraded", crate.upgraded)
					rebuild()
				end or nil })
			for _, g in ipairs(crate.guns or {}) do
				add({ text = string.upper(g.label), value = g.on and "In" or "Out", disabled = not can,
					desc = g.on and ("The %s can come out of the crate."):format(g.label)
						or ("The %s stays out of the crate."):format(g.label),
					step = can and function() setGun(g, not g.on) end or nil })
			end
			if can then
				add({ text = "ALL IN", desc = "Every gun in the crate.", press = function()
					for _, g in ipairs(crate.guns or {}) do g.on = true end
					send("crate_all", true)
					rebuild()
				end })
				add({ text = "ALL OUT", desc = "Every gun out -- then tick the ones you want.", press = function()
					for _, g in ipairs(crate.guns or {}) do g.on = false end
					send("crate_all", false)
					rebuild()
				end })
				add({ text = "RESET TO DEFAULTS", desc = "The crate as the pack has it (Dev Tools' Hooks tab (Zombies)).", press = function()
					send("crate_reset")
				end })
			end
			add({ text = "BACK", desc = "Back to the custom rules.", press = goBack, back = true })

		elseif menu == "group" then
			for _, g in ipairs(ruleGroups()) do
				if g.name == group then
					for _, rule in ipairs(g.rules) do
						local def = rule.default ~= nil and (" Usually " .. valueText(rule, rule.default) .. ".") or ""
						add({ text = string.upper(rule.label), value = valueText(rule, rule.value), rule = rule,
							disabled = not can, desc = tostring(rule.desc or "") .. def,
							press = can and function() stepRule(rule, 1) end or nil })
					end
				end
			end
			add({ text = "BACK", desc = "Back to the custom rules.", press = goBack, back = true })

		elseif menu == "rules" then
			-- A line for each category: what is in it, and how many of its
			-- rules are not as usual.
			for _, g in ipairs(ruleGroups()) do
				local names = {}
				for _, rule in ipairs(g.rules) do table.insert(names, rule.label) end
				add({ text = string.upper(g.name), value = g.changed > 0 and ("%d CHANGED"):format(g.changed) or nil,
					desc = table.concat(names, ", ") .. ".",
					press = function()
						group = g.name
						open("group")
					end })
			end
			do
				local crate = state.crate or {}
				local n, all = 0, 0
				for _, g in ipairs(crate.guns or {}) do
					all += 1
					if g.on then n += 1 end
				end
				add({ text = "MYSTERY CRATE", value = (n == all) and "ALL GUNS" or ("%d OF %d"):format(n, all),
					desc = can and "Which guns can come out of the Mystery Crate, and whether upgraded ones can."
						or "The guns the host put in the Mystery Crate.",
					press = function() open("crate") end })
			end
			if can then
				add({ text = "RESET TO DEFAULTS", desc = "Every rule back to how the game usually plays.",
					press = function()
						for _, rule in ipairs(state.rules or {}) do rule.value = rule.default end
						send("reset")
						rebuild()
					end })
			end
			add({ text = "BACK", desc = "Back to the lobby.", press = goBack, back = true })

		elseif menu == "quit" then
			if leaving then
				add({ text = "LEAVING", disabled = true, desc = "On the way back to the main menu." })
				return out
			end
			if state.match then
				local function leave(with)
					leaving = true
					G.Remote("GlacierHub"):FireServer("leave", with)
					rebuild()
				end
				local leads = G.LeadsParty(plr) and #G.PartyHere(plr) > 0
				if leads then
					add({ text = "LEAVE WITH YOUR PARTY", desc = "All of you, back to the main menu, for the next game.", press = function() leave("party") end })
				end
				add({ text = leads and "LEAVE ALONE" or "TO THE MAIN MENU", desc = leads and "Your party plays on without you." or "Leave this match, and back to the main menu.",
					press = function() leave() end })
			else
				add({ text = "LEAVE THE GAME", desc = "You will be taken out of this server.",
					press = function() plr:Kick("You left the game.") end })
			end
			add({ text = "BACK", desc = "Stay, and back to the lobby.", press = goBack, back = true })
		end
		return out
	end

	local HEADINGS = { main = "", maps = "<   MAP", above = "<   MAP", rules = "<   CUSTOM RULES", crate = "<   MYSTERY CRATE", quit = "<   LEAVE GAME" }

	local function paintRow(i)
		local row, item = rows[i], items[i]
		if not (row and item) then return end
		local hot = i == cursor
		row.bar.Visible = hot
		row.label.TextColor3 = item.disabled and (hot and IDLE or DIM) or (hot and TEXT or IDLE)
		if row.value then
			row.value.TextColor3 = hot and (item.disabled and IDLE or ACCENT) or DIM
			if (item.rule or item.step) and hot and not item.disabled then
				row.value.Text = "<  " .. item.value .. "  >"
			else
				row.value.Text = item.value or ""
			end
		end
	end

	local function paintPreview(item)
		local name = item and item.map
		if not name then
			preview.Visible = false
			return
		end
		local entry = mapEntry(name)
		previewImage.Image = imageId(entry and entry.image)
		previewNone.Visible = previewImage.Image == ""
		previewName.Text = string.upper(entry and entry.label or mapLabel(name))
		preview.Visible = true
	end

	local function paint()
		for i = 1, #rows do paintRow(i) end
		local item = items[cursor]
		desc.Text = item and item.desc or ""
		paintPreview(item)
		if menu == "above" then
			local entry = mapEntry(state and (state.map ~= "" and state.map or state.current))
			aboveImage.Image = imageId(entry and entry.top)
		end
		above.Visible = menu == "above" and gui:GetAttribute("SmithUp") ~= true
	end

	local function setCursor(i, fromPad)
		if #items == 0 then return end
		i = math.clamp(i, 1, #items)
		if i ~= cursor then UiSound.Menu("move") end
		cursor = i
		paint()
		if not fromPad and rows[cursor] and GuiService.SelectedObject ~= nil then
			GuiService.SelectedObject = rows[cursor].button
		end
	end

	-- Scrolls the list until the cursor's line is on it. By how far the line
	-- is off the edge, a frame at a time until it is on: the list is scaled
	-- with the screen, so one step can fall a little short.
	local revealing = 0
	local movedAt = -1 -- when the list last moved itself (see MouseEnter)
	local function reveal()
		revealing += 1
		local mine = revealing
		task.spawn(function()
			for _ = 1, 12 do
				RunService.RenderStepped:Wait()
				local row = rows[cursor]
				if mine ~= revealing or not showing or not row then return end
				local top = row.button.AbsolutePosition.Y - list.AbsolutePosition.Y
				local under = top + row.button.AbsoluteSize.Y - list.AbsoluteSize.Y
				local off = top < 0 and top or math.max(under, 0)
				if math.abs(off) < 1 then return end
				movedAt = os.clock()
				list.CanvasPosition = Vector2.new(0, math.max(0, list.CanvasPosition.Y + off))
			end
		end)
	end

	local function press(i)
		local item = items[i]
		if not item then return end
		if item.step or item.press or item.rule then UiSound.Menu("click") end
		if item.step and not item.press then
			item.step(1)
		elseif item.press then
			item.press()
		elseif item.rule then
			stepRule(item.rule, 1) -- (not theirs to change: it says so)
		elseif item.disabled and menu ~= "main" then
			say(item.desc or "", true)
		end
	end

	local builtPage = nil -- the page the list was last built for
	rebuild = function()
		local hadPad = GuiService.SelectedObject ~= nil and GuiService.SelectedObject:IsDescendantOf(gui)
		for _, row in ipairs(rows) do row.button:Destroy() end
		rows = {}
		items = lines()
		heading.Text = menu == "group" and ("<   CUSTOM RULES  /  " .. string.upper(tostring(group)))
			or HEADINGS[menu] or ""
		if official() then heading.Text = string.gsub(heading.Text, "CUSTOM RULES", "RULES") end
		cursor = math.clamp(cursor, 1, math.max(#items, 1))
		-- The same page again (a value changed) stays scrolled where it was;
		-- another starts at its top, or wherever its cursor is.
		list.CanvasSize = UDim2.fromOffset(0, #items * (ROW_H + ROW_GAP) - ROW_GAP)
		local page = menu == "group" and ("group:" .. tostring(group)) or menu
		if page ~= builtPage then
			builtPage = page
			list.CanvasPosition = Vector2.zero
			reveal()
		end
		for i, item in ipairs(items) do
			local button = make("TextButton", list, {
				Name = "Line" .. i, LayoutOrder = i, Size = UDim2.fromOffset(LIST_W, ROW_H),
				BackgroundTransparency = 1, BorderSizePixel = 0, Text = "", AutoButtonColor = false,
				-- Never Roblox's controller selection: the lobby moves its own
				-- cursor (THE LOBBY MOVES ITS OWN CURSOR, below).
				Selectable = false, SelectionImageObject = noRing,
			})
			local bar = make("Frame", button, {
				Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.fromRGB(255, 255, 255),
				BorderSizePixel = 0, Visible = false,
			})
			make("UIGradient", bar, {
				Transparency = NumberSequence.new({
					NumberSequenceKeypoint.new(0, 0.78), NumberSequenceKeypoint.new(0.7, 0.92), NumberSequenceKeypoint.new(1, 1),
				}),
			})
			make("Frame", bar, {
				Size = UDim2.new(0, 4, 1, 0), BackgroundColor3 = ACCENT, BorderSizePixel = 0,
			})
			local label = text(button, {
				Position = UDim2.fromOffset(16, 0), Size = UDim2.new(1, -24, 1, 0),
				Text = item.text, TextSize = item.rule and 26 or 32, TextColor3 = IDLE,
			})
			if HEAVY then label.FontFace = HEAVY end
			local value = nil
			if item.value then
				value = text(button, {
					AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -12, 0, 0), Size = UDim2.new(0.5, 0, 1, 0),
					Text = item.value, TextSize = 20, TextColor3 = DIM, TextXAlignment = Enum.TextXAlignment.Right,
				})
			end
			local row = { button = button, bar = bar, label = label, value = value }
			rows[i] = row
			button.MouseEnter:Connect(function()
				-- Not a line the list slid under a mouse lying still.
				if os.clock() - movedAt > 0.25 then setCursor(i) end
			end)
			button.Activated:Connect(function()
				cursor = i
				paint()
				press(i)
			end)
			button.MouseButton2Click:Connect(function()
				if item.rule or item.step then UiSound.Menu("click") end
				if item.rule then stepRule(item.rule, -1) elseif item.step then item.step(-1) end
			end)
		end
		paint()
		if hadPad and rows[cursor] then GuiService.SelectedObject = rows[cursor].button end
	end

	--=================================================================
	-- WHO IS HERE
	--=================================================================

	-- THE READY BALL before each name: a shaded ball, red until they are
	-- ready, then green, lit by the engine's glare pictures (a glow round
	-- it, a faint star turning through it) that breathe while it waits.
	local BALL = 16
	local function readyBall(frame)
		local holder = make("Frame", frame, {
			AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(20, 18), Size = UDim2.fromOffset(BALL, BALL),
			BackgroundTransparency = 1, ZIndex = 3,
		})
		local glow
		if FLARE.glow then
			glow = make("ImageLabel", holder, {
				AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(48, 48),
				BackgroundTransparency = 1, Image = FLARE.glow, ImageColor3 = READY_ON, ImageTransparency = 1, ZIndex = 2,
			})
		else
			glow = make("Frame", holder, {
				AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(30, 30),
				BackgroundColor3 = READY_ON, BackgroundTransparency = 1, BorderSizePixel = 0, ZIndex = 2,
			})
			make("UICorner", glow, { CornerRadius = UDim.new(0.5, 0) })
		end
		local star = FLARE.star and make("ImageLabel", holder, {
			AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(58, 58),
			BackgroundTransparency = 1, Image = FLARE.star, ImageColor3 = READY_ON, ImageTransparency = 1, ZIndex = 2,
		}) or nil
		local ball = make("Frame", holder, {
			Size = UDim2.fromScale(1, 1), BackgroundColor3 = READY_OFF, BorderSizePixel = 0, ZIndex = 4,
		})
		make("UICorner", ball, { CornerRadius = UDim.new(0.5, 0) })
		make("UIStroke", ball, { Color = Color3.new(0, 0, 0), Thickness = 1, Transparency = 0.35 })
		-- Shaded: lit from the top left, dark underneath.
		make("UIGradient", ball, {
			Rotation = 55,
			Color = ColorSequence.new({
				ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 255, 255)),
				ColorSequenceKeypoint.new(0.5, Color3.fromRGB(200, 200, 200)),
				ColorSequenceKeypoint.new(1, Color3.fromRGB(80, 80, 80)),
			}),
		})
		local shine = make("Frame", ball, {
			Position = UDim2.fromScale(0.22, 0.16), Size = UDim2.fromScale(0.32, 0.28),
			BackgroundColor3 = Color3.new(1, 1, 1), BackgroundTransparency = 0.35, BorderSizePixel = 0, ZIndex = 5,
		})
		make("UICorner", shine, { CornerRadius = UDim.new(0.5, 0) })
		local scale = make("UIScale", holder, { Scale = 1 })
		return { holder = holder, ball = ball, glow = glow, star = star, scale = scale, on = nil }
	end

	local function paintBall(b, on, bot)
		if b.on == on then return end
		local was = b.on
		b.on = on
		b.ball.BackgroundColor3 = on and READY_ON or READY_OFF
		local isImage = b.glow:IsA("ImageLabel")
		if not on then
			if isImage then b.glow.ImageTransparency = 1 else b.glow.BackgroundTransparency = 1 end
			if b.star then b.star.ImageTransparency = 1 end
			return
		end
		-- Just readied (not on first sight, nor a soldier): a flash and a pop.
		if was == false and not bot then
			b.scale.Scale = 1.5
			TweenService:Create(b.scale, TweenInfo.new(0.35, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
			if isImage then
				b.glow.Size = UDim2.fromOffset(96, 96)
				b.glow.ImageTransparency = 0
				TweenService:Create(b.glow, TweenInfo.new(0.5), { Size = UDim2.fromOffset(48, 48) }):Play()
			end
		end
	end

	local rosterRows = {}
	local function rosterRow(i)
		local r = rosterRows[i]
		if r then return r end
		local frame = make("Frame", roster, {
			LayoutOrder = i, Size = UDim2.new(1, 0, 0, 36), BackgroundColor3 = Color3.new(0, 0, 0),
			BackgroundTransparency = 0.4, BorderSizePixel = 0,
		})
		local name = text(frame, {
			Position = UDim2.fromOffset(38, 0), Size = UDim2.new(1, -136, 1, 0), Text = "", TextSize = 20,
			TextTruncate = Enum.TextTruncate.AtEnd,
		})
		local tag = text(frame, {
			AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -12, 0, 0), Size = UDim2.fromOffset(100, 36),
			Text = "", TextSize = 16, TextXAlignment = Enum.TextXAlignment.Right,
		})
		r = { frame = frame, name = name, tag = tag, ball = readyBall(frame), emblem = Emblems.Make(frame, nil, 32, { Position = UDim2.fromOffset(36, 2) }) }
		rosterRows[i] = r
		return r
	end

	paintRoster = function()
		local host = G.Host()
		local all = Players:GetPlayers()
		table.sort(all, function(a, b)
			if (a == host) ~= (b == host) then return a == host end
			return a.DisplayName:lower() < b.DisplayName:lower()
		end)
		local entries = {}
		local ready = readySet()
		local readyN = 0
		for _, p in ipairs(all) do
			local tag, colour = "", IDLE
			if p == host then
				tag, colour = "HOST", GOLD
			elseif G.IsAdmin(p) then
				tag, colour = "ADMIN", IDLE
			end
			local on = ready[p.UserId] == true
			if on then readyN += 1 end
			table.insert(entries, { name = p.DisplayName, mark = Emblems.MarkOf(p), me = p == plr, friend = FriendMark.Is(p), tag = tag, colour = colour, ready = on })
		end
		-- The soldiers the mode brings in (Companion Soldiers): Soldier,
		-- Soldier 2...
		local bots = state and tonumber(state.bots) or 0
		for i = 1, bots do
			local base = tostring(state.botName or "Soldier")
			-- Soldiers are always ready.
			table.insert(entries, { name = i == 1 and base or ("%s %d"):format(base, i), tag = "COMPANION", colour = DIM, bot = true, ready = true })
			readyN += 1
		end
		local most = state and tonumber(state.maxPlayers) or Players.MaxPlayers
		count.Text = ("%d PLAYER%s  (%d MAX)"):format(#all, #all == 1 and "" or "S", most)
		-- How many are ready, of how many it takes (the server's count).
		local need = state and tonumber(state.need) or #entries
		readyCount.Text = ("%d READY  /  %d NEEDED"):format(readyN, need)
		readyCount.TextColor3 = readyN >= need and READY_ON or IDLE
		for i, e in ipairs(entries) do
			local r = rosterRow(i)
			r.frame.Visible = true
			r.name.Text = Emblems.Name(e.name, e.mark)
			r.name.Position, r.name.Size = UDim2.fromOffset(e.mark and 74 or 38, 0), UDim2.new(1, e.mark and -172 or -136, 1, 0)
			Emblems.Set(r.emblem, e.mark)
			r.name.TextColor3 = e.bot and IDLE or (e.me and TEXT or e.friend and FriendMark.COLOUR or Color3.fromRGB(205, 205, 205))
			r.tag.Text = e.tag
			r.tag.TextColor3 = e.colour
			r.frame.BackgroundTransparency = e.me and 0.25 or 0.45
			-- A row moves to another player as people come and go: start its
			-- ball afresh (no flash) when it does.
			local who = e.bot and ("bot:" .. e.name) or e.name
			if r.who ~= who then
				r.who = who
				r.ball.on = nil
			end
			paintBall(r.ball, e.ready == true, e.bot)
		end
		for i = #entries + 1, #rosterRows do rosterRows[i].frame.Visible = false end
	end

	local function paintHints()
		if usingPad() then
			local mark = ButtonIcons.Mark
			ButtonIcons.Write(hints, ("%s  select        %s  back        %s  choose / change        %s  friends")
				:format(mark("buttona"), mark("buttonb"), mark("dpad"), mark("buttony")))
		else
			ButtonIcons.Write(hints, "Arrows  choose        Enter  select        Backspace  back        Left / Right  change        F  friends")
		end
	end

	local function paintBackground()
		local image = imageOf(state and state.image)
		if fx then
			back.Image = ""
			fx:SetImage(state and state.image)
		else
			back.Image = image
		end
		shade.BackgroundTransparency = 0
		local mapName = state and (state.map ~= "" and state.map or state.current) or nil
		local kind = official() and "OFFICIAL MATCH" or "CUSTOM GAME"
		subtitle.Text = mapName and (kind .. "  /  " .. string.upper(mapLabel(mapName))) or kind
	end

	--=================================================================
	-- SHOWN WHILE THE GAME WAITS
	--=================================================================

	local function wanted()
		if ReplicatedStorage:GetAttribute("ZombiesActive") ~= true then return false end
		local phase = ReplicatedStorage:GetAttribute("ZombiesPhase")
		return phase == "lobby" or phase == "loading"
	end

	local function show()
		if showing then return end
		showing = true
		menu, cursor, leaving = "main", 1, false
		gui.Enabled = true
		fade.BackgroundTransparency = 0
		TweenService:Create(fade, TweenInfo.new(0.5), { BackgroundTransparency = 1 }):Play()
		task.spawn(pcall, G.CoverMenu, OWNER, true)
		pcall(function() if Input then Input.SetModal(OWNER, true) end end)
		send("state")
		rebuild()
		paintRoster()
		paintHints()
		paintBackground()
		-- The title songs while it is up (MenuMusic).
		pcall(function() require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("MenuMusic")).Title() end)
	end

	local function hide()
		if not showing then return end
		showing = false
		gui.Enabled = false
		pcall(G.CloseClasses)
		pcall(G.CloseCareer)
		pcall(G.CloseCards)
		pcall(G.CloseFriends)
		-- The next lobby starts with nobody ready and no countdown.
		countdownEnds = nil
		UiSound.Tick("clock_low", nil, "lobby")
		if state then state.ready, state.countdown = {}, nil end
		pcall(function() require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("MenuMusic")).Stop("title") end)
		pcall(function() if Input then Input.SetModal(OWNER, false) end end)
		local sel = GuiService.SelectedObject
		if sel and sel:IsDescendantOf(gui) then GuiService.SelectedObject = nil end
		-- A moment's grace: the server is putting everyone in, and the join
		-- screen under the lobby would otherwise flash up first.
		task.delay(0.6, function()
			if not showing then pcall(G.CoverMenu, OWNER, false) end
		end)
	end

	task.spawn(function()
		remote = (ReplicatedStorage:FindFirstChild("GlacierRemotes") or ReplicatedStorage):WaitForChild("ZombiesLobby", math.huge)
		remote.OnClientEvent:Connect(function(what, a, b)
			if what == "state" and type(a) == "table" then
				state = a
				-- The countdown, from the seconds the server says are left.
				local left = tonumber(a.countdown)
				countdownEnds = (left and a.phase == "lobby") and (os.clock() + left) or nil
				if showing then
					rebuild()
					paintRoster()
					paintBackground()
				end
			elseif what == "notice" then
				say(a, b)
			end
		end)
		if showing then send("state") end
	end)
	-- The way back to the main menu, if it does not work out.
	task.spawn(function()
		local hub = (ReplicatedStorage:FindFirstChild("GlacierRemotes") or ReplicatedStorage):WaitForChild("GlacierHub", math.huge)
		hub.OnClientEvent:Connect(function(what, a, b)
			if not (showing and leaving) then return end
			if what == "going" and a == nil then
				leaving = false
				rebuild()
			elseif what == "notice" then
				say(a, b)
			end
		end)
	end)

	-- ---- keys ----
	-- THE LOBBY MOVES ITS OWN CURSOR, keyboard and controller alike: up and
	-- down go up and down the lines, left and right change a value (or left
	-- goes back), A or Enter picks, B or Backspace goes back. Roblox's own
	-- controller selection is kept off it -- it took left and right for a
	-- move to the next line.
	local KEY_UP = { [Enum.KeyCode.Up] = true, [Enum.KeyCode.DPadUp] = true }
	local KEY_DOWN = { [Enum.KeyCode.Down] = true, [Enum.KeyCode.DPadDown] = true }
	local KEY_PICK = { [Enum.KeyCode.Return] = true, [Enum.KeyCode.KeypadEnter] = true, [Enum.KeyCode.Space] = true,
		[Enum.KeyCode.ButtonA] = true }
	local KEY_BACK = { [Enum.KeyCode.Backspace] = true, [Enum.KeyCode.ButtonB] = true }
	local KEY_LEFT = { [Enum.KeyCode.Left] = true, [Enum.KeyCode.DPadLeft] = true }
	local KEY_RIGHT = { [Enum.KeyCode.Right] = true, [Enum.KeyCode.DPadRight] = true }

	local function act(what)
		local item = items[cursor]
		if what == "up" then
			setCursor(cursor <= 1 and #items or cursor - 1)
			reveal()
		elseif what == "down" then
			setCursor(cursor >= #items and 1 or cursor + 1)
			reveal()
		elseif what == "pick" then
			press(cursor)
		elseif what == "back" then
			goBack()
		elseif what == "left" then
			if item and (item.rule or item.step) then UiSound.Menu("move") end
			if item and item.rule then
				stepRule(item.rule, -1)
			elseif item and item.step then
				item.step(-1)
			else
				goBack()
			end
		elseif what == "right" then
			if item and (item.rule or item.step) then UiSound.Menu("move") end
			if item and item.rule then
				stepRule(item.rule, 1)
			elseif item and item.step then
				item.step(1)
			end
		end
	end

	UserInputService.InputBegan:Connect(function(input)
		if not showing or covered() then return end
		if Typing.Now() then return end
		local kc = input.KeyCode
		if KEY_UP[kc] then act("up")
		elseif KEY_DOWN[kc] then act("down")
		elseif KEY_PICK[kc] then act("pick")
		elseif KEY_BACK[kc] then act("back")
		elseif KEY_LEFT[kc] then act("left")
		elseif KEY_RIGHT[kc] then act("right")
		elseif kc == Enum.KeyCode.F or kc == Enum.KeyCode.ButtonY then pcall(G.OpenFriends, CLASS_THEME)
		end
	end)

	-- The left stick too: one step each time it is pushed past halfway.
	local stick = { x = 0, y = 0 }
	UserInputService.InputChanged:Connect(function(input)
		if input.KeyCode ~= Enum.KeyCode.Thumbstick1 then return end
		if not showing or covered() then
			stick.x, stick.y = 0, 0
			return
		end
		local function edge(axis, value, onLow, onHigh)
			local now = value > 0.6 and 1 or (value < -0.6 and -1 or 0)
			if now ~= 0 and now ~= stick[axis] then act(now < 0 and onLow or onHigh) end
			stick[axis] = now
		end
		edge("y", input.Position.Y, "down", "up")
		edge("x", input.Position.X, "left", "right")
	end)

	GuiService:GetPropertyChangedSignal("SelectedObject"):Connect(function()
		local sel = GuiService.SelectedObject
		if not (showing and sel) then return end
		for i, row in ipairs(rows) do
			if row.button == sel then
				if cursor ~= i then setCursor(i, true) end
				return
			end
		end
	end)

	-- THE COUNTDOWN: the number big over who is here, with a kick each
	-- second; "STARTING" at 0, while the server puts everyone in.
	local shownSecond = nil
	local function paintCountdown()
		UiSound.Tick("clock_low", countdownEnds and countdownEnds - os.clock() or nil, "lobby")
		if not countdownEnds then
			countdown.Visible = false
			aboveCountdown.Text = ""
			shownSecond = nil
			return
		end
		local left = math.max(0, math.ceil(countdownEnds - os.clock()))
		countdown.Visible = true
		if left == shownSecond then return end
		shownSecond = left
		countdown.Text = left > 0 and ("STARTING IN %d"):format(left) or "STARTING"
		countdown.TextColor3 = left <= 3 and READY_ON or ACCENT
		aboveCountdown.Text, aboveCountdown.TextColor3 = countdown.Text, countdown.TextColor3
		countdownScale.Scale = 1.25
		TweenService:Create(countdownScale, TweenInfo.new(0.3, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Scale = 1 }):Play()
	end

	-- The ready balls breathe: their glow swells and fades, their star turns.
	local function breathe(dt)
		local t = os.clock()
		for i, r in ipairs(rosterRows) do
			local b = r.ball
			if r.frame.Visible and b.on then
				local want = 0.32 + 0.14 * math.sin(t * 3 + i)
				local k = math.min(1, dt * 4)
				if b.glow:IsA("ImageLabel") then
					b.glow.ImageTransparency += (want - b.glow.ImageTransparency) * k
				else
					local disc = 0.55 + 0.15 * math.sin(t * 3 + i)
					b.glow.BackgroundTransparency += (disc - b.glow.BackgroundTransparency) * k
				end
				if b.star then
					b.star.Rotation = (t * 25 + i * 40) % 360
					b.star.ImageTransparency += ((want + 0.4) - b.star.ImageTransparency) * k
				end
			end
		end
	end

	local slow = 0
	local lastReady, lastCan = nil, nil
	RunService.RenderStepped:Connect(function(dt)
		local want = wanted()
		if want and not showing then
			show()
		elseif showing and not want then
			hide()
		end
		if not showing then return end
		-- Roblox's controller selection stays off the lobby's lines (unless
		-- Options or Packs is over it): the lobby moves its own cursor.
		if not covered() then
			local sel = GuiService.SelectedObject
			if sel ~= nil and sel:IsDescendantOf(gui) then GuiService.SelectedObject = nil end
		end
		-- Under the gunsmith: only the moving background shows, its lines
		-- and title hidden (put back as they were when it closes).
		local okS, smithUp = pcall(G.GunsmithOpen)
		smithUp = okS and smithUp == true
		if not smithUp then
			local okC, classes = pcall(G.ClassesOpen)
			local okB, store = pcall(G.CareerOpen)
			local okD, cards = pcall(G.CardsOpen)
			local okF, friends = pcall(G.FriendsOpen)
			smithUp = okC and classes == true or okB and store == true or okD and cards == true or okF and friends == true
		end
		if smithUp ~= (gui:GetAttribute("SmithUp") == true) then
			gui:SetAttribute("SmithUp", smithUp)
			for _, c in ipairs(gui:GetChildren()) do
				if c:IsA("GuiObject") and c ~= back and c ~= shade and c ~= fade then
					if smithUp then
						c:SetAttribute("ShownBeforeSmith", c.Visible)
						c.Visible = false
					else
						c.Visible = c:GetAttribute("ShownBeforeSmith") ~= false
					end
				end
			end
		end
		paintCountdown()
		breathe(dt)
		if fx then
			local ok, err = pcall(fx.Step, fx, dt)
			if not ok then
				-- Once: the plain picture from here on.
				warn("[Zombies] the lobby's moving background stopped: " .. tostring(err))
				pcall(function() fx:Destroy() end)
				fx = nil
				paintBackground()
			end
		end
		slow += dt
		if slow > 0.5 then
			slow = 0
			paintRoster()
			paintHints()
			-- Host or admin can change hands while it is up, and the server can
			-- set you not ready (a map that would not load): the lines follow.
			local can, ready = canChange(), amReady()
			if menu == "main" and state and (can ~= lastCan or ready ~= lastReady) then
				rebuild()
			end
			lastCan, lastReady = can, ready
		end
	end)
end

return Lobby
