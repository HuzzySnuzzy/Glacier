-- ModuleScript: Zombies/Pad -- the d-pad, bottom right by the ammo
--
--   UP     burns the card in your hand, the one a card machine gave you (Z
--          on a keyboard)
--   DOWN   your shield, or back to your gun (4: CraftHud's zombies_shield)
--   RIGHT  a trip mine at your feet -- or, with a gun that has one, its
--          other way of firing (B)
--   LEFT   what the easter egg has you carrying, where it goes (N)
--
-- As Black Ops 3 has it. The d-pad is laid over the engine's while Zombies
-- runs (Input.Overlay): your own binds stay as they are, and any of the four
-- can be put on another key or button (Settings, Controls: "Zombies: ...").
--
-- What there is to use is read here: the card you hold (ZombieCard), the mines
-- left (ZombieMines), the shield, as full as it is (ZombieShield), the item
-- (ZombieEggItem). DIAL draws it, the device your ammo is in; until its picture
-- is uploaded (GlacierModules.DialImages) a plain cross beside the ammo does. On
-- a phone you tap the dial's keys; with the plain cross, each has a button in the
-- top row.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Modules = ReplicatedStorage:WaitForChild("GlacierModules")
local Config = require(Modules:WaitForChild("Config"))
local CardImages = require(Modules:WaitForChild("CardImages"))
local Cards = require(Modules:WaitForChild("Cards"))
local DialImages = require(Modules:WaitForChild("DialImages"))
local HudImages = require(Modules:WaitForChild("HudImages"))
local Inventory = require(Modules:WaitForChild("Inventory"))
local TouchHud = require(Modules:WaitForChild("TouchHud"))

local Pad = {}

local plr = Players.LocalPlayer
local LOOK = HudImages.Look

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
	local function command(name, what, help)
		Config.Command(name, { args = {}, help = help .. " (Zombies)", run = function()
			if on() then ask(what) end
			return true
		end })
	end
	command("zombies_card", "card", "burn the card in your hand")
	command("zombies_gear", "gear", "a trip mine at your feet, or your gun's other way of firing")
	command("zombies_item", "item", "use what the easter egg has you carrying")
	Input.DefineCommand("+zombies_card", { label = "Zombies: Burn Card", order = 41, onPress = function() if on() then ask("card") end end }, "z")
	Input.DefineCommand("zombies_gear", { label = "Zombies: Trip Mine / Alternate Fire", order = 41.2 }, "b")
	Input.DefineCommand("zombies_item", { label = "Zombies: Quest Item", order = 41.3 }, "n")
end

--=====================================================================
-- THE PLAIN ONE: a cross in flat shapes, beside the engine's ammo
--=====================================================================

local function plain(gui)
	local W, H = 144, 164
	local CARD_H = 70
	local CROSS, ARM = 58, 20         -- the cross, and how wide its arms are
	local CX, CY = W / 2, CARD_H + 4 + CROSS / 2
	local LIT, OFF = Color3.fromRGB(236, 231, 216), Color3.fromRGB(58, 60, 64)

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
			frame = arm,
			key = text(arm, { Size = UDim2.fromScale(1, 1), TextSize = 15, TextColor3 = Color3.fromRGB(16, 18, 20), TextStrokeTransparency = 1 }),
		}
	end
	make("Frame", root, {
		Name = "Hub", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(CX, CY), Size = UDim2.fromOffset(ARM - 2, ARM - 2),
		BackgroundColor3 = OFF, BackgroundTransparency = 0.25, BorderSizePixel = 0,
	})

	-- ---- up: the card you hold ----
	local card = CardImages.Make(root, nil, {
		Name = "Held", AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.fromOffset(CX, 0),
		Size = UDim2.fromOffset(math.floor(CARD_H * CardImages.W / CardImages.H + 0.5), CARD_H), Visible = false,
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

	local function itemIcon(what)
		local raw = ReplicatedStorage:GetAttribute("ZombiesIcons")
		if type(raw) ~= "string" then return nil end
		for kind, called, id in string.gmatch(raw, "(%a+):([^=;]+)=(%d+)") do
			if kind == "item" and string.lower(called) == string.lower(what) then return "rbxassetid://" .. id end
		end
		return nil
	end

	local self = {}
	local shown = nil          -- the card that is up

	function self.Paint(s)
		card.Visible = s.card ~= nil
		if s.card and s.card ~= shown then
			CardImages.Set(card, s.card)
			card.Position = UDim2.fromOffset(CX, 8)
			TweenService:Create(card, TweenInfo.new(0.16), { Position = UDim2.fromOffset(CX, 0) }):Play()
		end
		shown = s.card
		mine.Visible = s.mines ~= nil and not s.alt
		mines.Text = s.alt and "ALT" or (s.mines and tostring(s.mines) or "")
		mines.TextColor3 = s.alt and LOOK.key or (s.mines == 0 and LOOK.low or LOOK.text)
		shield.Visible = s.shield ~= nil
		if s.shield then
			local colour = s.shield < 0.3 and LOOK.low or (s.shield < 0.6 and LOOK.key or LOOK.text)
			shield.ImageColor3, shield.BackgroundColor3 = colour, colour
		end
		item.Visible = s.item ~= nil
		if s.item then
			local icon = itemIcon(s.item)
			item.Image, item.BackgroundTransparency = icon or "", icon and 1 or 0
			local letters = ""
			for word in string.gmatch(s.item, "%a+") do letters ..= string.sub(word, 1, 1) end
			itemLetters.Text = icon and "" or string.upper(string.sub(letters, 1, 3))
		end
		-- The arms, with the keys they are on.
		local lit = { card = s.card ~= nil, gear = (s.mines or 0) > 0 or s.alt, shield = s.shield ~= nil, item = s.item ~= nil }
		for id, arm in pairs(arms) do
			arm.frame.BackgroundColor3 = lit[id] and LIT or OFF
			local key = s.key(id)
			arm.key.Text = #key <= 3 and key or ""
			arm.key.TextColor3 = lit[id] and Color3.fromRGB(16, 18, 20) or LOOK.dim
		end
		root.Visible = card.Visible or mine.Visible or s.alt or shield.Visible or item.Visible
	end

	-- A narrow screen: smaller; a touch screen: up beside the round.
	function self.Layout()
		local plan = TouchHud.Now()
		local cam = workspace.CurrentCamera
		local wide = cam and cam.ViewportSize.X or 1280
		if plan then
			-- (Under the engine's ammo.)
			root.AnchorPoint, root.Position = Vector2.new(1, 0), UDim2.fromOffset(plan.deepgun.right, plan.device.y + 60 * plan.k)
			scale.Scale = 0.5 * plan.k
		else
			root.AnchorPoint, root.Position = Vector2.new(1, 1), UDim2.new(1, -420, 1, -14)
			scale.Scale = math.clamp(wide / 1280, 0.65, 1)
		end
	end
	function self.Burning() end
	function self.Over() end
	self.Layout()
	return self
end

--=====================================================================

local face = nil          -- what draws it: Dial's, or the plain one

-- A card of yours that lasts has been burnt; one is over (nil: all are).
function Pad.Burning(id, seconds) if face then face.Burning(id, seconds) end end
function Pad.Over(id) if face then face.Over(id) end end

-- `gui`: the Zombies HUD's ScreenGui. `G`: Glacier.
function Pad.Start(gui, G)
	local Input = G.Input
	commands(G)
	if DialImages.Has() then
		local ok, made = pcall(function() return require(script.Parent:WaitForChild("Dial")).New(gui, G) end)
		if ok then face = made else warn("[Zombies] the dial did not start, a plain one instead: " .. tostring(made)) end
	end
	face = face or plain(gui)

	local def = {}
	for _, a in ipairs(ARMS) do def[a.id] = a end
	-- What is on an arm: nothing on a controller, whose d-pad it is, or a
	-- touch screen, which has buttons.
	local function key(id)
		if Input.UsingPad() or plr:GetAttribute("GlacierTouch") == true then return "" end
		return Input.KeyLabel(def[id].command, true) or (def[id].key and Input.KeyLabel(def[id].key, true)) or ""
	end
	local function paint()
		local id, whole, carried = plr:GetAttribute("ZombieCard"), plr:GetAttribute("ZombieShield"), plr:GetAttribute("ZombieEggItem")
		face.Paint({
			card = Cards.Get(id) and id or nil,
			mines = tonumber(plr:GetAttribute("ZombieMines")),
			alt = Pad.alt == true,
			shield = type(whole) == "number" and whole or nil,
			item = type(carried) == "string" and carried ~= "" and carried or nil,
			key = key,
		})
	end
	local function relayout()
		face.Layout()
		paint()
	end

	for _, what in ipairs({ "ZombieCard", "ZombieMines", "ZombieShield", "ZombieEggItem" }) do
		plr:GetAttributeChangedSignal(what):Connect(paint)
	end
	Input.DeviceChanged:Connect(paint)
	Input.BindingChanged.Event:Connect(function() task.defer(paint) end)
	TouchHud.Connect(relayout)
	relayout()

	-- The d-pad is Zombies' while it runs, and the touch buttons there.
	local laid = false
	local function lay()
		local want = on()
		if want == laid then return end
		laid = want
		Input.Overlay(want and Pad.OVERLAY or nil)
		for _, b in ipairs(face.tapped and {} or TOUCH) do
			if want then G.Touch.AddButton(b[1], b[2], b[3], b[4]) else G.Touch.RemoveButton(b[1]) end
		end
		if not want then face.Over(nil) end
		paint()
	end
	ReplicatedStorage:GetAttributeChangedSignal("ZombiesActive"):Connect(lay)
	lay()

	-- Whether the gun in your hands has another way of firing; the screen's
	-- size. (A few times a second: nothing says when either changes.)
	local okS, State = pcall(function() return G.State end)
	local since, last = 0, Vector2.zero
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
		if cam and cam.ViewportSize ~= last then
			last = cam.ViewportSize
			relayout()
		end
	end)
end

return Pad
