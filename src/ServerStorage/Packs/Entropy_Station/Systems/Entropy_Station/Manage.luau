-- ModuleScript: Entropy_Station/Manage
--
-- THE STATION'S PAGE: an "Entropy Station" button in the main menu (the
-- engine's Glacier.AddMenuButton) opening a page about this world:
--
--   THIS WORLD   whose it is, who hosts, the map, how saving is going,
--                builds and research so far; Save now (admins)
--   YOU          Unstuck (back to your bed, or a spawn: once a minute);
--                start your character over
--   ADMINS       who is one; the host makes and unmakes them here, kept
--                with this world (as `admin <name>` / `unadmin <name>`)
--   WIPE         the host only: the world starts over, with or without
--                everyone's characters
--
-- Anything that cannot be undone takes two clicks. Nothing here changes the
-- world itself: each button asks the server (the "manage" action), which
-- checks who is asking and answers with the page's new contents.

local Players = game:GetService("Players")

local Manage = {}

local plr = Players.LocalPlayer

local ACCENT = Color3.fromRGB(143, 216, 255)
local PANEL_BG = Color3.fromRGB(16, 18, 22)
local ROW_BG = Color3.fromRGB(28, 31, 37)
local TEXT = Color3.fromRGB(232, 236, 242)
local DIM = Color3.fromRGB(150, 156, 166)
local GOOD = Color3.fromRGB(120, 210, 120)
local BAD = Color3.fromRGB(230, 110, 100)
local GOLD = Color3.fromRGB(255, 200, 92)

local G, send
local gui, panel, body, statusLine
local info = nil
local isOpen = false
local armed = {}   -- [key] = os.clock() a two-click button was first clicked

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
		Size = UDim2.new(1, 0, 0, 20),
	}, parent)
	for key, value in pairs(props or {}) do l[key] = value end
	return l
end

local function button(parent, text, onClick, props)
	local b = make("TextButton", {
		AutoButtonColor = true, BackgroundColor3 = Color3.fromRGB(52, 58, 68), BorderSizePixel = 0,
		Font = Enum.Font.GothamMedium, TextSize = 13, TextColor3 = TEXT, Text = text,
		Size = UDim2.fromOffset(150, 28),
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
	end
end

local function ago(seconds)
	seconds = math.max(math.floor(tonumber(seconds) or 0), 0)
	if seconds < 60 then return ("%d s ago"):format(seconds) end
	if seconds < 3600 then return ("%d min ago"):format(math.floor(seconds / 60)) end
	return ("%.1f h ago"):format(seconds / 3600)
end

--=====================================================================
-- DRAWING
--=====================================================================

local order = 0
local function section(title)
	order += 1
	local head = label(body, title:upper(), {
		LayoutOrder = order, Font = Enum.Font.GothamBold, TextSize = 12, TextColor3 = ACCENT,
		Size = UDim2.new(1, 0, 0, 26), TextYAlignment = Enum.TextYAlignment.Bottom,
	})
	return head
end

local function line(text, colour)
	order += 1
	return label(body, text, { LayoutOrder = order, TextColor3 = colour or TEXT })
end

-- A row: words on the left, a button on the right.
local function actionRow(text, note, buttonText, onClick, opts)
	opts = opts or {}
	order += 1
	local row = make("Frame", {
		LayoutOrder = order, Size = UDim2.new(1, 0, 0, note and 46 or 34),
		BackgroundColor3 = ROW_BG, BorderSizePixel = 0,
	}, body)
	make("UICorner", { CornerRadius = UDim.new(0, 5) }, row)
	label(row, text, {
		Position = UDim2.fromOffset(10, note and 5 or 0), Size = UDim2.new(1, -180, 0, note and 18 or 34),
		Font = Enum.Font.GothamMedium, TextColor3 = opts.textColour or TEXT,
	})
	if note then
		label(row, note, {
			Position = UDim2.fromOffset(10, 23), Size = UDim2.new(1, -180, 0, 18),
			TextSize = 11, TextColor3 = DIM,
		})
	end
	if buttonText then
		local b = button(row, buttonText, onClick, {
			AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -8, 0.5, 0),
			BackgroundColor3 = opts.danger and Color3.fromRGB(120, 44, 40) or Color3.fromRGB(52, 58, 68),
		})
		if opts.disabled then
			b.AutoButtonColor = false
			b.Active = false
			b.TextColor3 = DIM
			b.BackgroundTransparency = 0.5
		end
		return row, b
	end
	return row
end

-- Two clicks within four seconds for anything that cannot be undone.
local function twice(key, b, armedText, fire)
	return function()
		local now = os.clock()
		if armed[key] and now - armed[key] < 4 then
			armed[key] = nil
			fire()
			return
		end
		armed[key] = now
		if b() then
			local target = b()
			local was = target.Text
			target.Text = armedText
			task.delay(4, function()
				if target.Parent and target.Text == armedText then target.Text = was end
			end)
		end
	end
end

local function render()
	if not body then return end
	for _, child in ipairs(body:GetChildren()) do
		if child:IsA("GuiObject") then child:Destroy() end
	end
	order = 0
	if not info then
		line("Asking the station...", DIM)
		return
	end

	-- THIS WORLD ----------------------------------------------------------
	section("This world")
	line(("World of %s%s"):format(tostring(info.owner or "nobody"), info.ownerIsYou and "  (you)" or ""))
	line(("Hosted by %s%s"):format(tostring(info.host or "nobody"), info.youHost and "  (you)" or ""), DIM)
	if info.map then line("Map: " .. tostring(info.map), DIM) end
	local saving
	if info.mode == "off" then
		saving = "Saving is off on this server"
	elseif not info.held then
		saving = info.why == "busy" and "Not saving here: this world is open on another server"
			or ("Not saving here (" .. tostring(info.why or "?") .. ")")
	elseif info.mode == "memory" then
		saving = "Kept in memory only (Studio without API access)"
	else
		saving = info.savedAgo and ("Saved " .. ago(info.savedAgo)) or "Not saved yet this session"
	end
	line(saving, (info.mode == "datastore" and info.held) and GOOD or GOLD)
	line(("%d builds   %d things researched"):format(tonumber(info.builds) or 0, tonumber(info.research) or 0), DIM)
	actionRow("Save now", info.youAdmin and "Everyone's characters and the world" or "Admins only",
		"Save", function() send("manage", "save") say("Saving...") end, { disabled = not info.youAdmin })

	-- YOU -----------------------------------------------------------------
	section("You")
	local wait = tonumber(info.unstuckIn) or 0
	actionRow("Unstuck", wait > 0 and ("Again in " .. wait .. " s") or "Back to your bed, or a spawn. Once a minute.",
		"Unstuck", function() send("manage", "unstuck") end, { disabled = wait > 0 })
	local resetButton
	local _, rb = actionRow("Start my character over",
		"Your bag, hotbar, gear, skills, discoveries and bed. Can't be undone.",
		"Start over", twice("resetme", function() return resetButton end, "Click again", function()
			send("manage", "resetme")
			say("Starting over...")
		end), { danger = true })
	resetButton = rb

	-- ADMINS --------------------------------------------------------------
	section("Admins")
	if info.canGrant then
		line("You can make admins. They are kept with this world.", DIM)
	else
		line("The host makes admins.", DIM)
	end
	for _, p in ipairs(info.players or {}) do
		local tag = p.host and "HOST" or (p.admin and "ADMIN") or nil
		local name = p.display ~= p.name and (p.display .. "  @" .. p.name) or p.name
		local buttonText, op = nil, nil
		if info.canGrant and not p.host and p.id ~= plr.UserId then
			if p.admin or p.saved then buttonText, op = "Remove admin", "unadmin"
			else buttonText, op = "Make admin", "admin" end
		end
		actionRow(name, tag, buttonText, function() send("manage", op, p.id) end,
			{ textColour = p.host and GOLD or (p.admin and ACCENT) or TEXT })
	end
	for _, a in ipairs(info.away or {}) do
		actionRow(tostring(a.name), "Admin, not here", info.canGrant and "Remove admin" or nil,
			function() send("manage", "unadmin", a.id) end)
	end

	-- WIPE ----------------------------------------------------------------
	if info.youHost then
		section("Wipe")
		local wipeButton, allButton
		local _, wb = actionRow("Wipe the world",
			"Builds, research, containers and doors start over. Characters are kept.",
			"Wipe world", twice("wipe", function() return wipeButton end, "Click again", function()
				send("manage", "wipe")
				say("Wiping the world...")
			end), { danger = true })
		wipeButton = wb
		local _, ab = actionRow("Wipe the world and everyone here",
			"A completely fresh start: everyone here starts their character over too.",
			"Wipe all", twice("wipeall", function() return allButton end, "Click again", function()
				send("manage", "wipeall")
				say("Wiping everything...")
			end), { danger = true })
		allButton = ab
	end
end

--=====================================================================
-- THE PANEL
--=====================================================================

local function build()
	gui = make("ScreenGui", {
		Name = "EntropyManage", ResetOnSpawn = false, IgnoreGuiInset = true, DisplayOrder = 55,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling, Enabled = false,
	}, plr:WaitForChild("PlayerGui"))
	gui:SetAttribute("OverMenu", true)   -- the main menu under it leaves the keys alone

	panel = make("Frame", {
		Name = "Panel", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.62, 0.5),
		Size = UDim2.new(0, 540, 0.8, 0), BackgroundColor3 = PANEL_BG, BackgroundTransparency = 0.08,
		BorderSizePixel = 0,
	}, gui)
	make("UICorner", { CornerRadius = UDim.new(0, 8) }, panel)
	make("UIStroke", { Color = ACCENT, Transparency = 0.7, Thickness = 1 }, panel)
	make("UISizeConstraint", { MaxSize = Vector2.new(540, 720), MinSize = Vector2.new(360, 300) }, panel)

	label(panel, "ENTROPY", {
		Position = UDim2.fromOffset(20, 14), Size = UDim2.new(1, -80, 0, 28),
		Font = fontNamed("Michroma", Enum.Font.GothamBlack), TextSize = 22, TextWrapped = false,
	})
	label(panel, "S T A T I O N", {
		Position = UDim2.fromOffset(22, 40), Size = UDim2.new(1, -80, 0, 16),
		Font = Enum.Font.GothamBold, TextSize = 11, TextColor3 = ACCENT, TextWrapped = false,
	})
	button(panel, "X", function() Manage.Close() end, {
		AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -14, 0, 14), Size = UDim2.fromOffset(30, 30),
		BackgroundColor3 = Color3.fromRGB(60, 40, 40),
	})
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

function Manage.Open()
	if not gui then return end
	isOpen = true
	gui.Enabled = true
	say("")
	render()
	send("manage", "info")
	-- Kept current while it is up, and closed with the menu.
	task.spawn(function()
		local nextAsk = os.clock() + 5
		while isOpen do
			task.wait(0.25)
			if not G.MenuOpen() then
				Manage.Close()
				break
			end
			if os.clock() >= nextAsk then
				nextAsk = os.clock() + 5
				send("manage", "info")
			end
		end
	end)
end

function Manage.Close()
	isOpen = false
	if gui then gui.Enabled = false end
end

function Manage.Toggle()
	if isOpen then Manage.Close() else Manage.Open() end
end

-- The server's answer: the page's contents.
function Manage.Update(packet)
	if type(packet) ~= "table" then return end
	info = packet
	if isOpen then render() end
end

-- A notice for this page while it is up (the server's toasts).
function Manage.Notice(text, isError)
	if isOpen then say(tostring(text), isError) end
end

-- ctx: { Glacier, send = fn(op, ...) }
function Manage.Start(ctx)
	G = ctx.Glacier
	send = ctx.send
	build()
	local ok, why = pcall(G.AddMenuButton, "Entropy Station", Manage.Toggle, 20)
	if not ok then warn("[Entropy Station] no menu button: " .. tostring(why)) end
end

return Manage
