-- ModuleScript: PacksPage
-- Parent: Player
--
-- THE PACKS PAGE: a "Packs" button in the main menu, under Options, that
-- says what this server runs -- and lets the host (or an admin) change it:
--
--   NOW         the game mode, the map, how it is going, who hosts
--   GAME MODE   every mode installed; choose one
--   MAP         the maps that suit it (a Zombies map has zombie spawns)
--   START       that mode on that map -- everyone back to the join screen
--   PACKS       what is installed; a repo pack that is off can be put in
--               now, for as long as this server runs
--
-- A pack opens it on its own mode: Glacier.OpenPacks("Zombies") -- the
-- Zombies pack's lobby is this page, on Zombies. Everyone can look; the
-- server (LobbyServer) checks who may change anything.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local G = require(ReplicatedStorage:WaitForChild("Glacier"))
local UiSound = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("UiSound"))

local PacksPage = {}

local plr = Players.LocalPlayer

local ACCENT = Color3.fromRGB(143, 216, 255)
local PANEL_BG = Color3.fromRGB(16, 18, 22)
local ROW_BG = Color3.fromRGB(28, 31, 37)
local CHOSEN_BG = Color3.fromRGB(34, 52, 66)
local TEXT = Color3.fromRGB(232, 236, 242)
local DIM = Color3.fromRGB(150, 156, 166)
local GOOD = Color3.fromRGB(120, 210, 120)
local BAD = Color3.fromRGB(230, 110, 100)
local GOLD = Color3.fromRGB(255, 200, 92)

local remote
local gui, body, title, subtitle, statusLine
local info = nil
local isOpen = false
local focus = nil          -- a mode a pack opened the page on ("Zombies"), or nil
local chosenMode, chosenMap = nil, nil
local armed = {}           -- [key] = os.clock() a two-click button was first clicked

local function make(class, props, parent)
	local inst = Instance.new(class)
	for key, value in pairs(props) do inst[key] = value end
	inst.Parent = parent
	return inst
end

local function fontNamed(name, fallback)
	local ok, font = pcall(function() return Enum.Font[name] end)
	return (ok and font) or fallback
end

local function label(parent, text, props)
	local l = make("TextLabel", {
		BackgroundTransparency = 1, Text = text, TextColor3 = TEXT, Font = Enum.Font.Gotham,
		TextSize = 14, TextXAlignment = Enum.TextXAlignment.Left, TextWrapped = true,
		TextTruncate = Enum.TextTruncate.AtEnd, Size = UDim2.new(1, 0, 0, 20),
	}, parent)
	for key, value in pairs(props or {}) do l[key] = value end
	return l
end

local function button(parent, text, onClick, props)
	local b = make("TextButton", {
		AutoButtonColor = true, BackgroundColor3 = Color3.fromRGB(52, 58, 68), BorderSizePixel = 0,
		Font = Enum.Font.GothamMedium, TextSize = 13, TextColor3 = TEXT, Text = text,
		Size = UDim2.fromOffset(120, 28),
	}, parent)
	make("UICorner", { CornerRadius = UDim.new(0, 4) }, b)
	for key, value in pairs(props or {}) do b[key] = value end
	b.Activated:Connect(onClick)
	return b
end

local function say(text, isError)
	if statusLine then
		statusLine.Text = text
		statusLine.TextColor3 = isError and BAD or GOOD
		if isError then UiSound.Menu("error") end
	end
end

local function ask(op, ...)
	if remote then remote:FireServer(op, ...) end
end

--=====================================================================
-- WHAT IS CHOSEN
--=====================================================================

local function modeNamed(name)
	for _, m in ipairs(info and info.modes or {}) do
		if m.name == name then return m end
	end
	return nil
end

local function mapsFor(mode)
	local out = {}
	for _, map in ipairs(info and info.maps or {}) do
		if not mode or not mode.tag or (map.fits and map.fits[mode.name]) then
			table.insert(out, map)
		end
	end
	return out
end

-- A mode and a map that make sense: what was chosen if it still does, else
-- the page's own mode, else what is running; the map up now if it suits.
local function settle()
	if not info then return end
	if not modeNamed(chosenMode) then
		chosenMode = (focus and modeNamed(focus) and focus)
			or (info.current and info.current.mode) or (info.modes[1] and info.modes[1].name)
	end
	local fitting = mapsFor(modeNamed(chosenMode))
	local still = false
	for _, map in ipairs(fitting) do
		if map.name == chosenMap then still = true break end
	end
	if not still then
		chosenMap = nil
		for _, map in ipairs(fitting) do
			if map.name == info.map then chosenMap = map.name break end
		end
		if not chosenMap and fitting[1] then chosenMap = fitting[1].name end
	end
end

--=====================================================================
-- DRAWING
--=====================================================================

local order = 0
local function section(text)
	order += 1
	return label(body, text:upper(), {
		LayoutOrder = order, Font = Enum.Font.GothamBold, TextSize = 12, TextColor3 = ACCENT,
		Size = UDim2.new(1, 0, 0, 26), TextYAlignment = Enum.TextYAlignment.Bottom,
	})
end

local function line(text, colour)
	order += 1
	return label(body, text, { LayoutOrder = order, TextColor3 = colour or TEXT, TextTruncate = Enum.TextTruncate.None,
		AutomaticSize = Enum.AutomaticSize.Y })
end

-- A row: words on the left, a button on the right.
local function row(text, note, buttonText, onClick, opts)
	opts = opts or {}
	order += 1
	local r = make("Frame", {
		LayoutOrder = order, Size = UDim2.new(1, 0, 0, note and 46 or 34),
		BackgroundColor3 = opts.chosen and CHOSEN_BG or ROW_BG, BorderSizePixel = 0,
	}, body)
	make("UICorner", { CornerRadius = UDim.new(0, 5) }, r)
	if opts.chosen then make("UIStroke", { Color = ACCENT, Transparency = 0.35, Thickness = 1 }, r) end
	local room = buttonText and -150 or -20
	label(r, text, {
		Position = UDim2.fromOffset(10, note and 5 or 0), Size = UDim2.new(1, room, 0, note and 18 or 34),
		Font = Enum.Font.GothamMedium, TextColor3 = opts.textColour or TEXT, TextWrapped = false,
	})
	if note then
		label(r, note, {
			Position = UDim2.fromOffset(10, 23), Size = UDim2.new(1, room, 0, 18),
			TextSize = 11, TextColor3 = DIM, TextWrapped = false,
		})
	end
	if buttonText then
		local b = button(r, buttonText, onClick or function() end, {
			AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -8, 0.5, 0),
			BackgroundColor3 = opts.go and Color3.fromRGB(46, 104, 62)
				or opts.danger and Color3.fromRGB(120, 44, 40) or Color3.fromRGB(52, 58, 68),
		})
		if opts.disabled then
			b.AutoButtonColor = false
			b.Active = false
			b.Selectable = false
			b.TextColor3 = DIM
			b.BackgroundTransparency = 0.5
		end
		return r, b
	end
	return r
end

-- Two clicks within four seconds for anything everyone will feel.
local function twice(key, getButton, armedText, fire)
	return function()
		local now = os.clock()
		if armed[key] and now - armed[key] < 4 then
			armed[key] = nil
			fire()
			return
		end
		armed[key] = now
		local target = getButton()
		if target then
			local was = target.Text
			target.Text = armedText
			task.delay(4, function()
				if target.Parent and target.Text == armedText then target.Text = was end
			end)
		end
	end
end

local render

local function render_()
	if not body then return end
	for _, child in ipairs(body:GetChildren()) do
		if child:IsA("GuiObject") then child:Destroy() end
	end
	order = 0
	local focusMode = focus and info and modeNamed(focus) or nil
	if title then
		title.Text = focusMode and string.upper(focusMode.label) or "GLACIER"
		subtitle.Text = focusMode and "L O B B Y" or "P A C K S"
	end
	if not info then
		line("Asking the server...", DIM)
		return
	end
	settle()
	local admin = info.youAdmin == true
	local mode = modeNamed(chosenMode)

	-- NOW -----------------------------------------------------------------
	section("Now")
	local now = info.current and info.current.label or "Nothing"
	line(("%s%s"):format(now, info.map and ("  on  " .. info.map) or ""))
	if info.current and info.current.status then line(info.current.status, DIM) end
	line(("Hosted by %s%s"):format(tostring(info.host or "nobody"), info.youHost and "  (you)" or ""), DIM)
	if not admin then
		line("Only the host or an admin can change what the server runs.", GOLD)
	end

	-- GAME MODE -----------------------------------------------------------
	if focusMode then
		section("Game mode")
		row(focusMode.label, focusMode.desc, "Other modes", function()
			focus = nil
			render()
		end, { chosen = true })
	else
		section("Game mode")
		for _, m in ipairs(info.modes or {}) do
			local chosen = m.name == chosenMode
			local note = m.desc
			if m.tag then note = (note and (note .. "  ") or "") .. "Needs a map with " .. m.tag .. "." end
			row(m.label, note, chosen and "Chosen" or "Choose", function()
				chosenMode = m.name
				chosenMap = nil
				render()
			end, { chosen = chosen, textColour = (info.current and info.current.mode == m.name) and GOLD or TEXT })
		end
	end

	-- MAP -----------------------------------------------------------------
	section("Map")
	local fitting = mapsFor(mode)
	if #fitting == 0 then
		line(mode and mode.tag and ("No installed map has " .. mode.tag .. ". Install a pack that brings one, below.")
			or "No maps are installed.", GOLD)
	end
	for _, map in ipairs(fitting) do
		local chosen = map.name == chosenMap
		local note = map.pack and ("From " .. map.pack) or nil
		if map.name == info.map then note = (note and (note .. "  ·  ") or "") .. "Up now" end
		row(map.name, note, chosen and "Chosen" or "Choose", function()
			chosenMap = map.name
			render()
		end, { chosen = chosen })
	end

	-- START ---------------------------------------------------------------
	if mode and chosenMap then
		local same = info.current and info.current.mode == mode.name and info.map == chosenMap
		local startButton
		local _, sb = row(("%s %s on %s"):format(same and "Start over:" or "Start", mode.label, chosenMap),
			admin and "Everyone goes back to the join screen." or "The host or an admin starts it.",
			same and "Start over" or "Start",
			twice("start", function() return startButton end, "Click again", function()
				ask("start", mode.name, chosenMap)
				say("Starting " .. mode.label .. "...")
			end), { go = true, disabled = not admin })
		startButton = sb
	end

	-- PACKS ---------------------------------------------------------------
	section("Packs")
	if not info.ready then line("Still loading packs from Roblox...", DIM) end
	for _, p in ipairs(info.packs or {}) do
		local bits = {}
		if p.version then table.insert(bits, "v" .. p.version) end
		if p.author then table.insert(bits, "by " .. p.author) end
		if p.on then
			table.insert(bits, p.source == "local" and "installed from this place" or "installed")
			row(p.name, table.concat(bits, "  ·  "), nil, nil, { textColour = TEXT })
		else
			table.insert(bits, "off -- installs now, until this server closes; everyone respawns")
			local loadButton
			local _, lb = row(p.name, table.concat(bits, "  ·  "), "Install",
				twice("pack:" .. p.name, function() return loadButton end, "Click again", function()
					ask("pack", p.name)
					say("Installing " .. p.name .. "...")
				end), { disabled = not admin, textColour = DIM })
			loadButton = lb
		end
	end
end
render = render_

--=====================================================================
-- THE PANEL
--=====================================================================

local function build()
	gui = make("ScreenGui", {
		Name = "GlacierPacks", ResetOnSpawn = false, IgnoreGuiInset = true, DisplayOrder = 56,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling, Enabled = false,
	}, plr:WaitForChild("PlayerGui"))
	gui:SetAttribute("OverMenu", true)   -- the main menu under it leaves the keys alone
	-- Glacier.OpenPacks(mode) fires this.
	local open = make("BindableEvent", { Name = "Open" }, gui)
	open.Event:Connect(function(mode) PacksPage.Open(mode) end)

	local panel = make("Frame", {
		Name = "Panel", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.62, 0.5),
		Size = UDim2.new(0, 560, 0.8, 0), BackgroundColor3 = PANEL_BG, BackgroundTransparency = 0.08,
		BorderSizePixel = 0,
	}, gui)
	make("UICorner", { CornerRadius = UDim.new(0, 8) }, panel)
	make("UIStroke", { Color = ACCENT, Transparency = 0.7, Thickness = 1 }, panel)
	make("UISizeConstraint", { MaxSize = Vector2.new(560, 760), MinSize = Vector2.new(360, 300) }, panel)

	title = label(panel, "GLACIER", {
		Position = UDim2.fromOffset(20, 14), Size = UDim2.new(1, -80, 0, 28),
		Font = fontNamed("Michroma", Enum.Font.GothamBlack), TextSize = 22, TextWrapped = false,
	})
	subtitle = label(panel, "P A C K S", {
		Position = UDim2.fromOffset(22, 40), Size = UDim2.new(1, -80, 0, 16),
		Font = Enum.Font.GothamBold, TextSize = 11, TextColor3 = ACCENT, TextWrapped = false,
	})
	local shut = button(panel, "X", function() PacksPage.Close() end, {
		AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -14, 0, 14), Size = UDim2.fromOffset(30, 30),
		BackgroundColor3 = Color3.fromRGB(110, 40, 40),
	})
	shut:SetAttribute("MenuSound", "back")
	make("Frame", {   -- a rule under the title
		Position = UDim2.fromOffset(20, 64), Size = UDim2.new(1, -40, 0, 1), BackgroundColor3 = ACCENT,
		BackgroundTransparency = 0.6, BorderSizePixel = 0,
	}, panel)

	body = make("ScrollingFrame", {
		Name = "Body", Position = UDim2.fromOffset(20, 72), Size = UDim2.new(1, -40, 1, -112),
		BackgroundTransparency = 1, BorderSizePixel = 0, ScrollBarThickness = 4,
		ScrollBarImageColor3 = ACCENT, CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y,
		ScrollingDirection = Enum.ScrollingDirection.Y,
	}, panel)
	make("UIListLayout", { Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder }, body)
	make("UIPadding", { PaddingRight = UDim.new(0, 8), PaddingBottom = UDim.new(0, 8) }, body)

	statusLine = label(panel, "", {
		AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 20, 1, -12), Size = UDim2.new(1, -40, 0, 18),
		TextSize = 12, TextColor3 = DIM,
	})
end

-- `mode`: open on that game mode (a pack's lobby), or nil for all of them.
function PacksPage.Open(mode)
	if not gui then return end
	focus = type(mode) == "string" and mode or nil
	if focus then chosenMode, chosenMap = focus, nil end
	if isOpen then
		render()
		return
	end
	isOpen = true
	gui.Enabled = true
	say("")
	render()
	ask("info")
	-- Kept current while it is up, and closed with the menu.
	task.spawn(function()
		local nextAsk = os.clock() + 5
		while isOpen do
			task.wait(0.25)
			if not G.MenuOpen() then
				PacksPage.Close()
				break
			end
			if os.clock() >= nextAsk then
				nextAsk = os.clock() + 5
				ask("info")
			end
		end
	end)
end

function PacksPage.Close()
	isOpen = false
	if gui then gui.Enabled = false end
end

function PacksPage.Toggle()
	if isOpen and not focus then PacksPage.Close() else PacksPage.Open(nil) end
end

function PacksPage.Init()
	build()
	task.spawn(function()
		local ok, found = pcall(G.Remote, "GlacierLobby", 30)
		remote = ok and found or nil
		if not remote then
			warn("[PacksPage] no GlacierLobby remote -- LobbyServer is not running")
			return
		end
		remote.OnClientEvent:Connect(function(kind, a, b)
			if kind == "info" and type(a) == "table" then
				info = a
				if isOpen then render() end
			elseif kind == "notice" and isOpen then
				say(tostring(a), b == true)
			end
		end)
	end)
	task.spawn(function()
		local ok, why = pcall(G.AddMenuButton, "Packs", PacksPage.Toggle, 10)
		if not ok then return warn("[PacksPage] no menu button: " .. tostring(why)) end
		if typeof(why) == "Instance" then why:SetAttribute("FrontMenu", false) end   -- the menu in front has a line of its own for it
	end)
end

return PacksPage
