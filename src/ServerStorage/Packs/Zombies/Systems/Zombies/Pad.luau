-- ModuleScript: Zombies/Pad -- the d-pad, bottom right beside the ammo
--
--   UP     a card: tapped, the one on top of your hand is pulled and burns;
--          held, the next one comes up (Z on a keyboard)
--   DOWN   your shield, or back to your gun (4: CraftHud's zombies_shield)
--   RIGHT  a trip mine at your feet -- or, with a gun that has one, its
--          other way of firing (B)
--   LEFT   what the easter egg has you carrying, where it goes (N)
--
-- As Black Ops 3 has it. The d-pad is laid over the engine's while Zombies
-- runs (Input.Overlay): your own binds stay as they are, and any of the four
-- can be put on another key or button (Settings, Controls: "Zombies: ...").
--
-- Drawn: the next card, its name as it changes, dimmed when you have had this
-- round's (ZombieCards, ZombieCardsLeft); the mines left (ZombieMines); the
-- shield, as full as it is (ZombieShield); the item (ZombieEggItem). The
-- arms of the cross have the keys on them for a keyboard, and light for what
-- there is to use. On a touch screen each has a button in the top row.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Modules = ReplicatedStorage:WaitForChild("GlacierModules")
local Config = require(Modules:WaitForChild("Config"))
local CardImages = require(Modules:WaitForChild("CardImages"))
local Cards = require(Modules:WaitForChild("Cards"))
local HudImages = require(Modules:WaitForChild("HudImages"))
local Inventory = require(Modules:WaitForChild("Inventory"))

local Pad = {}

local plr = Players.LocalPlayer
local LOOK = HudImages.Look
local HOLD = 0.32                 -- seconds: longer than a tap, the next card
local NEXT = 0.5                  -- held on: and the one after
local W, H = 144, 164
local CARD_H = 70
local CROSS, ARM = 58, 20         -- the cross, and how wide its arms are
local CX, CY = W / 2, CARD_H + 4 + CROSS / 2
local LIT, OFF = Color3.fromRGB(236, 231, 216), Color3.fromRGB(58, 60, 64)

-- The arms: where, and the command each is for.
local ARMS = {
	{ id = "card",   x = 0,  y = -1, command = "+zombies_card" },
	{ id = "shield", x = 0,  y = 1,  command = "zombies_shield", key = "slot4" },
	{ id = "gear",   x = 1,  y = 0,  command = "zombies_gear" },
	{ id = "item",   x = -1, y = 0,  command = "zombies_item" },
}
Pad.OVERLAY = { dpadup = "+zombies_card", dpaddown = "zombies_shield", dpadright = "zombies_gear", dpadleft = "zombies_item" }
local TOUCH = {
	{ "zombies_card", "CARD", "+zombies_card", "hold" }, { "zombies_gear", "MINE", "zombies_gear", "tap" },
	{ "zombies_shield", "SHIELD", "zombies_shield", "tap" }, { "zombies_item", "ITEM", "zombies_item", "tap" },
}

local function make(class, parent, props)
	local inst = Instance.new(class)
	for k, v in pairs(props or {}) do inst[k] = v end
	inst.Parent = parent
	return inst
end

local function text(parent, props)
	local l = make("TextLabel", parent, {
		BackgroundTransparency = 1, Font = LOOK.font, TextSize = 17, TextColor3 = LOOK.text,
		TextStrokeTransparency = 0.5, TextStrokeColor3 = Color3.new(0, 0, 0), Text = "",
	})
	for k, v in pairs(props or {}) do l[k] = v end
	return l
end

local function ask(what)
	local remote = (ReplicatedStorage:FindFirstChild("GlacierRemotes") or ReplicatedStorage):FindFirstChild("ZombiesPad")
	if remote then remote:FireServer(what) end
end

local function on() return ReplicatedStorage:GetAttribute("ZombiesActive") == true end

-- THE COMMANDS, and their keys.
local function commands(G)
	local Input = G.Input
	-- The card: down and up, so that a tap is one thing and a hold another.
	local press = nil
	local function down()
		if not on() then return end
		local mine = {}
		press = mine
		task.delay(HOLD, function()
			while press == mine and Input.IsDown("+zombies_card") and not Input.IsModal() do
				mine.turned = true
				ask("turn")
				task.wait(NEXT)
			end
		end)
	end
	local function up()
		local mine = press
		press = nil
		-- (A menu opening lets go of every key: not a tap.)
		if mine and not mine.turned and not Input.IsModal() and on() then ask("card") end
	end
	local function command(name, what, help)
		Config.Command(name, { args = {}, help = help .. " (Zombies)", run = function()
			if on() then ask(what) end
			return true
		end })
	end
	command("zombies_card", "card", "pull the card on top of your hand")
	command("zombies_card_next", "turn", "the next card of your hand to the top")
	command("zombies_gear", "gear", "a trip mine at your feet, or your gun's other way of firing")
	command("zombies_item", "item", "use what the easter egg has you carrying")
	Input.DefineCommand("+zombies_card", { label = "Zombies: Card (hold: next)", order = 41, onPress = down, onRelease = up }, "z")
	Input.DefineCommand("zombies_gear", { label = "Zombies: Trip Mine / Alternate Fire", order = 41.2 }, "b")
	Input.DefineCommand("zombies_item", { label = "Zombies: Quest Item", order = 41.3 }, "n")
end

-- `gui`: the Zombies HUD's ScreenGui. `G`: Glacier.
function Pad.Start(gui, G)
	local Input = G.Input
	commands(G)

	local root = make("Frame", gui, {
		Name = "Pad", AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, -420, 1, -14),
		Size = UDim2.fromOffset(W, H), BackgroundTransparency = 1, Visible = false,
	})
	local scale = make("UIScale", root, { Scale = 1 })

	-- ---- the cross ----
	local arms = {}
	for _, a in ipairs(ARMS) do
		local reach = (CROSS - ARM) / 2
		local arm = make("Frame", root, {
			Name = a.id .. "Arm", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(CX + a.x * reach, CY + a.y * reach),
			Size = UDim2.fromOffset(ARM, ARM), BackgroundColor3 = OFF, BackgroundTransparency = 0.25, BorderSizePixel = 0,
		})
		make("UICorner", arm, { CornerRadius = UDim.new(0, 4) })
		arms[a.id] = {
			frame = arm, def = a,
			key = text(arm, { Size = UDim2.fromScale(1, 1), TextSize = 15, TextColor3 = Color3.fromRGB(16, 18, 20), TextStrokeTransparency = 1 }),
		}
	end
	make("Frame", root, {
		Name = "Hub", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(CX, CY), Size = UDim2.fromOffset(ARM - 2, ARM - 2),
		BackgroundColor3 = OFF, BackgroundTransparency = 0.25, BorderSizePixel = 0,
	})

	-- ---- up: the next card ----
	local card = CardImages.Make(root, nil, {
		Name = "Next", AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.fromOffset(CX, 0),
		Size = UDim2.fromOffset(math.floor(CARD_H * CardImages.W / CardImages.H + 0.5), CARD_H), Visible = false,
	})
	local more = text(root, {
		Name = "More", Position = UDim2.fromOffset(CX + 24, CARD_H - 24), Size = UDim2.fromOffset(40, 20), TextSize = 19,
		TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = LOOK.key,
	})
	local name = text(root, {
		Name = "CardName", AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.fromOffset(CX, -4), Size = UDim2.fromOffset(240, 22), TextSize = 20,
		TextTransparency = 1, TextStrokeTransparency = 1,
	})

	-- ---- right: a mine, drawn, and how many ----
	local mine = make("Frame", root, {
		Name = "Mine", AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.fromOffset(CX + CROSS / 2 + 6, CY), Size = UDim2.fromOffset(34, 34),
		BackgroundTransparency = 1, Visible = false,
	})
	for _, p in ipairs({
		{ 5, 13, 22, 12, Color3.fromRGB(96, 108, 74) }, { 9, 25, 2, 7, Color3.fromRGB(70, 74, 78) }, { 21, 25, 2, 7, Color3.fromRGB(70, 74, 78) },
		{ 13, 7, 6, 6, Color3.fromRGB(70, 74, 78) }, { 19, 9, 15, 2, Color3.fromRGB(255, 60, 44) },
	}) do
		make("Frame", mine, { Position = UDim2.fromOffset(p[1], p[2]), Size = UDim2.fromOffset(p[3], p[4]), BackgroundColor3 = p[5], BorderSizePixel = 0 })
	end
	local mines = text(root, {
		Name = "Mines", AnchorPoint = Vector2.new(0, 0), Position = UDim2.fromOffset(CX + CROSS / 2 + 6, CY + 16), Size = UDim2.fromOffset(34, 20), TextSize = 19,
	})

	-- ---- down: the shield ----
	local shield = make("ImageLabel", root, {
		Name = "Shield", AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.fromOffset(CX, CY + CROSS / 2 + 2), Size = UDim2.fromOffset(28, 28),
		BorderSizePixel = 0, BackgroundTransparency = 1, Visible = false,
	})
	if not HudImages.Put(shield, "shield") then
		shield.BackgroundTransparency = 0
		make("UICorner", shield, { CornerRadius = UDim.new(0, 8) })
	end

	-- ---- left: the quest item ----
	local item = make("ImageLabel", root, {
		Name = "Item", AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.fromOffset(CX - CROSS / 2 - 6, CY), Size = UDim2.fromOffset(34, 34),
		BorderSizePixel = 0, BackgroundColor3 = Color3.fromRGB(70, 56, 20), BackgroundTransparency = 1, ScaleType = Enum.ScaleType.Fit, Visible = false,
	})
	make("UICorner", item, { CornerRadius = UDim.new(0, 6) })
	local itemLetters = text(item, { Size = UDim2.fromScale(1, 1), TextSize = 16 })

	-- =================================================================

	local shown = nil          -- the card that is up
	local nameToken = 0
	local function say(id)
		nameToken += 1
		local token = nameToken
		local def = Cards.Get(id)
		if not def then return end
		name.Text, name.TextColor3 = def.name, CardImages.Colour(id)
		name.TextTransparency, name.TextStrokeTransparency = 0, 0.5
		task.delay(2.4, function()
			if token ~= nameToken then return end
			TweenService:Create(name, TweenInfo.new(0.5), { TextTransparency = 1, TextStrokeTransparency = 1 }):Play()
		end)
	end

	local function itemIcon(what)
		local raw = ReplicatedStorage:GetAttribute("ZombiesIcons")
		if type(raw) ~= "string" then return nil end
		for kind, called, id in string.gmatch(raw, "(%a+):([^=;]+)=(%d+)") do
			if kind == "item" and string.lower(called) == string.lower(what) then return "rbxassetid://" .. id end
		end
		return nil
	end

	local function paint()
		local lit = {}
		-- The card.
		local hand = plr:GetAttribute("ZombieCards")
		local id = type(hand) == "string" and string.match(hand, "^[^,]+") or nil
		local left = tonumber(plr:GetAttribute("ZombieCardsLeft")) or 0
		card.Visible = id ~= nil and Cards.Get(id) ~= nil
		if card.Visible then
			if id ~= shown then
				CardImages.Set(card, id)
				say(id)
				card.Position = UDim2.fromOffset(CX, 8)
				TweenService:Create(card, TweenInfo.new(0.16), { Position = UDim2.fromOffset(CX, 0) }):Play()
			end
			lit.card = left ~= 0 or Cards.Earned(id)
			CardImages.Dim(card, lit.card and 0 or 0.65)
		end
		shown = card.Visible and id or nil
		more.Text = card.Visible and left > 1 and ("x%d"):format(left) or ""
		-- The mines (or the gun in hand's other way of firing).
		local n = tonumber(plr:GetAttribute("ZombieMines"))
		mine.Visible = n ~= nil
		mines.Text = n and tostring(n) or ""
		mines.TextColor3 = n == 0 and LOOK.low or LOOK.text
		lit.gear = (n or 0) > 0 or Pad.alt == true
		if Pad.alt then
			mine.Visible, mines.Text, mines.TextColor3 = false, "ALT", LOOK.key
		end
		-- The shield.
		local whole = plr:GetAttribute("ZombieShield")
		shield.Visible = type(whole) == "number"
		if shield.Visible then
			local colour = whole < 0.3 and LOOK.low or (whole < 0.6 and LOOK.key or LOOK.text)
			shield.ImageColor3, shield.BackgroundColor3 = colour, colour
			lit.shield = true
		end
		-- The item.
		local carried = plr:GetAttribute("ZombieEggItem")
		item.Visible = type(carried) == "string" and carried ~= ""
		if item.Visible then
			local icon = itemIcon(carried)
			item.Image, item.BackgroundTransparency = icon or "", icon and 1 or 0
			local letters = ""
			for word in string.gmatch(carried, "%a+") do letters ..= string.sub(word, 1, 1) end
			itemLetters.Text = icon and "" or string.upper(string.sub(letters, 1, 3))
			lit.item = true
		end
		-- The arms, with the keys they are on.
		local pad, touch = Input.UsingPad(), plr:GetAttribute("GlacierTouch") == true
		for id2, arm in pairs(arms) do
			arm.frame.BackgroundColor3 = lit[id2] and LIT or OFF
			local key = ""
			if not pad and not touch then
				key = Input.KeyLabel(arm.def.command, true) or (arm.def.key and Input.KeyLabel(arm.def.key, true)) or ""
			end
			arm.key.Text = #key <= 3 and key or ""
			arm.key.TextColor3 = lit[id2] and Color3.fromRGB(16, 18, 20) or LOOK.dim
		end
		root.Visible = card.Visible or mine.Visible or Pad.alt == true or shield.Visible or item.Visible
	end

	for _, what in ipairs({ "ZombieCards", "ZombieCardsLeft", "ZombieMines", "ZombieShield", "ZombieEggItem" }) do
		plr:GetAttributeChangedSignal(what):Connect(paint)
	end
	Input.DeviceChanged:Connect(paint)
	Input.BindingChanged.Event:Connect(function() task.defer(paint) end)

	-- A narrow screen: smaller; a touch screen: up beside the round.
	local function relayout()
		local touch = plr:GetAttribute("GlacierTouch") == true
		local cam = workspace.CurrentCamera
		local wide = cam and cam.ViewportSize.X or 1280
		if touch then
			root.AnchorPoint, root.Position = Vector2.zero, UDim2.fromOffset(150, 156)
			scale.Scale = 0.55
		else
			root.AnchorPoint, root.Position = Vector2.new(1, 1), UDim2.new(1, -420, 1, -14)
			scale.Scale = math.clamp(wide / 1280, 0.65, 1)
		end
		paint()
	end
	plr:GetAttributeChangedSignal("GlacierTouch"):Connect(relayout)
	relayout()

	-- The d-pad is Zombies' while it runs, and the touch buttons there.
	local laid = false
	local function lay()
		local want = on()
		if want == laid then return end
		laid = want
		Input.Overlay(want and Pad.OVERLAY or nil)
		for _, b in ipairs(TOUCH) do
			if want then G.Touch.AddButton(b[1], b[2], b[3], b[4]) else G.Touch.RemoveButton(b[1]) end
		end
		paint()
	end
	ReplicatedStorage:GetAttributeChangedSignal("ZombiesActive"):Connect(lay)
	lay()

	-- Whether the gun in your hands has another way of firing; the screen's
	-- width. (A few times a second: nothing says when either changes.)
	local okS, State = pcall(function() return G.State end)
	local since, lastWide = 0, 0
	RunService.RenderStepped:Connect(function(dt)
		since += dt
		if since < 0.2 or not laid then return end
		since = 0
		local held = okS and State and Inventory.Get(State, State.activeSlot or 0) or nil
		local stats = held and Inventory.Stats(held) or nil
		local alt = type(stats) == "table" and (type(stats.alt) == "table" or type(stats.altOf) == "string") or false
		if alt ~= (Pad.alt == true) then
			Pad.alt = alt
			paint()
		end
		local cam = workspace.CurrentCamera
		if cam and cam.ViewportSize.X ~= lastWide then
			lastWide = cam.ViewportSize.X
			relayout()
		end
	end)
end

return Pad
