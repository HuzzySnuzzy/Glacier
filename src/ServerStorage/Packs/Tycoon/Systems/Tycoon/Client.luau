-- ModuleScript: Tycoon/Client -- what you see of a tycoon
--
--   bottom left   above the engine's health: your cash, what comes in a second,
--                 and what is waiting at the collector
--   the bottom    what you are hauling, how fast it is going, and what to do next
--                 while you are new (LoadHud); at the top, how long a blizzard has to go
--   the middle    what has just happened (a plot of your own, all of it bought), and
--                 where you have come to: the name of a colder or a hotter place
--   lower         what a button costs that you cannot pay yet; a pick that will not do
--   on the ice    what it is, how much of it is left and whether your pick will do, and what
--                 every blow does (MineHud)
--   the corner    the engine's instrument, counting ice (Glacier.DPad): the d-pad's
--                 left (Z) goes home, down (B) puts the load down, right (N) is the store
--   the menu      the engine's, with the store, your plot's numbers and none of the
--                 armoury (Glacier.FrontMenu)
--   on the plot   over your own buttons, what they buy and the price, green when
--                 you can pay; over your pad, what is waiting
--   the minimap   H: the way home; while you are hauling, the hopper
--
-- It starts in third person, as Roblox does, and the wheel zooms (sv_camera_zoom, which
-- the mode turns on); F goes to first and back. All of it is read from your own attributes and
-- ReplicatedStorage.TycoonGame, or heard over TycoonEvent; it asks to be let in
-- ("ready"), to go home and to drop its load, and the server says whether.
-- The ice in the world is Haul's to draw, what is on the belts Blocks's.

local CollectionService = game:GetService("CollectionService")
local Players           = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService        = game:GetService("RunService")
local TweenService      = game:GetService("TweenService")

local Modules   = ReplicatedStorage:WaitForChild("GlacierModules")
local HudImages = require(Modules:WaitForChild("HudImages"))
local TouchHud  = require(Modules:WaitForChild("TouchHud"))
local UiSound   = require(Modules:WaitForChild("UiSound"))
local GameClock = require(Modules:WaitForChild("GameClock"))
local Rules     = require(script.Parent:WaitForChild("Rules"))
local Blocks    = require(script.Parent:WaitForChild("Blocks"))
local Haul      = require(script.Parent:WaitForChild("Haul"))
local Ice       = require(script.Parent:WaitForChild("Ice"))
local Look      = require(script.Parent:WaitForChild("Look"))
local LoadHud   = require(script.Parent:WaitForChild("LoadHud"))
local MineHud   = require(script.Parent:WaitForChild("MineHud"))

local LOOK = HudImages.Look
local GREEN, DEAR, ICE = Look.MONEY, Look.DEAR, Look.ICE
local OWNER = "Tycoon"
local HUD_CLEAR = 98          -- how far up the engine's health reaches
local SHOWN = 90              -- studs: a price further off is not read

local Client = {}

local plr = Players.LocalPlayer

local function make(class, parent, props)
	local inst = Instance.new(class)
	for k, v in pairs(props or {}) do inst[k] = v end
	inst.Parent = parent
	return inst
end

local function label(parent, props)
	local l = make("TextLabel", nil, {
		BackgroundTransparency = 1, Font = LOOK.font, TextSize = 20, TextColor3 = LOOK.text,
		TextStrokeTransparency = 0.6, TextStrokeColor3 = Color3.new(0, 0, 0), Text = "",
	})
	for k, v in pairs(props or {}) do l[k] = v end
	l.Parent = parent
	return l
end

-- Words over snow: a soft dark band behind them, gone at its ends.
local function shade(parent)
	local f = make("Frame", parent, { Name = "Shade", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.new(1, 0, 1, 12), BackgroundColor3 = Color3.fromRGB(8, 14, 22), BackgroundTransparency = 0, BorderSizePixel = 0, ZIndex = 0 })
	make("UIGradient", f, { Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.3, 0.46), NumberSequenceKeypoint.new(0.7, 0.46), NumberSequenceKeypoint.new(1, 1) }) })
	return f
end

local function middleOf(inst)
	if inst:IsA("Model") then return inst:GetPivot().Position, inst:GetExtentsSize() end
	return inst.Position, inst.Size
end

function Client.Start(ctx)
	local G = (ctx and ctx.Glacier) or require(ReplicatedStorage:WaitForChild("Glacier"))
	local state, event = nil, nil
	local blocks, haul, pit = nil, nil, nil

	local gui = make("ScreenGui", plr:WaitForChild("PlayerGui"), {
		Name = "TycoonHud", ResetOnSpawn = false, IgnoreGuiInset = true, DisplayOrder = 6, Enabled = false,
	})
	pcall(function() gui.ScreenInsets = Enum.ScreenInsets.DeviceSafeInsets end)

	-- ---- the money --------------------------------------------------------
	local purse = make("Frame", G.HudMount(gui, -0.85, 0.65), {
		Name = "Purse", AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 20, 1, -HUD_CLEAR), Size = UDim2.fromOffset(236, 84), BackgroundTransparency = 1,
	})
	local purseFit = make("UIScale", purse, { Scale = 1 })
	local back = HudImages.Back(purse, { Position = UDim2.fromOffset(-40, -8), Size = UDim2.fromOffset(300, 98), Rotation = 180, ImageTransparency = 0.3 })
	back.ZIndex = 0
	local cashText = label(purse, { Name = "Cash", Size = UDim2.fromOffset(230, 44), TextSize = 44, TextColor3 = GREEN, TextXAlignment = Enum.TextXAlignment.Left })
	local rateText = label(purse, { Name = "Rate", Position = UDim2.fromOffset(0, 42), Size = UDim2.fromOffset(230, 20), TextSize = 18, TextColor3 = LOOK.dim, TextXAlignment = Enum.TextXAlignment.Left })
	local tillText = label(purse, { Name = "Till", Position = UDim2.fromOffset(0, 62), Size = UDim2.fromOffset(230, 20), TextSize = 18, TextColor3 = LOOK.key, TextXAlignment = Enum.TextXAlignment.Left })
	-- What has just been added or paid, going up beside it.
	local function float(text, colour)
		local l = label(purse, { Position = UDim2.fromOffset(150, 10), Size = UDim2.fromOffset(120, 26), TextSize = 26, Text = text, TextColor3 = colour, TextXAlignment = Enum.TextXAlignment.Left })
		TweenService:Create(l, TweenInfo.new(1.1, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Position = UDim2.fromOffset(150, -24), TextTransparency = 1, TextStrokeTransparency = 1 }):Play()
		task.delay(1.2, function() l:Destroy() end)
	end

	-- ---- what has just happened -------------------------------------------
	local ahead = G.HudMount(gui, 0, -0.6)
	local news = make("Frame", ahead, { Name = "News", AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0.2, 0), Size = UDim2.fromOffset(700, 70), BackgroundTransparency = 1, Visible = false })
	local newsFit = make("UIScale", news, { Scale = 1 })
	local newsShade = shade(news)
	local newsTitle = label(news, { Size = UDim2.new(1, 0, 0, 42), TextSize = 40 })
	local newsUnder = label(news, { Position = UDim2.fromOffset(0, 42), Size = UDim2.new(1, 0, 0, 26), TextSize = 21 })
	local told = 0
	local function tell(title, more, colour, seconds)
		told += 1
		local mine = told
		newsTitle.Text, newsUnder.Text, newsTitle.TextColor3 = title, more or "", colour or ICE
		news.Visible, newsShade.BackgroundTransparency = true, 0
		for _, l in ipairs({ newsTitle, newsUnder }) do l.TextTransparency, l.TextStrokeTransparency = 0, 0.5 end
		task.delay(seconds or 4, function()
			if told ~= mine then return end
			for _, l in ipairs({ newsTitle, newsUnder }) do TweenService:Create(l, TweenInfo.new(0.4), { TextTransparency = 1, TextStrokeTransparency = 1 }):Play() end
			TweenService:Create(newsShade, TweenInfo.new(0.4), { BackgroundTransparency = 1 }):Play()
			task.wait(0.45)
			if told == mine then news.Visible = false end
		end)
	end

	local low = make("Frame", gui, { Name = "Low", AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.fromScale(0.5, 0.66), Size = UDim2.fromOffset(420, 56), BackgroundTransparency = 1, Visible = false })
	local lowFit = make("UIScale", low, { Scale = 1 })
	shade(low)
	local lowTitle = label(low, { Size = UDim2.new(1, 0, 0, 28), TextSize = 26 })
	local lowUnder = label(low, { Position = UDim2.fromOffset(0, 28), Size = UDim2.new(1, 0, 0, 24), TextSize = 20, TextStrokeTransparency = 0.35 })
	local lowTill = 0
	local function say(title, more, colour, seconds)
		lowTitle.Text, lowTitle.TextColor3, lowUnder.Text = title, colour or DEAR, more or ""
		lowTill = os.clock() + (seconds or 2.2)
	end

	-- ---- what you are hauling, and the storm ------------------------------
	local load = LoadHud.New({
		shade = shade,
		make = make, label = label, look = LOOK, back = HudImages.Back, plr = plr, clock = GameClock.Shared,
		under = G.HudMount(gui, 0, 0.8), top = G.HudMount(gui, 0, -0.9),
	})

	-- ---- on your plot -----------------------------------------------------
	local signs = make("ScreenGui", plr.PlayerGui, { Name = "TycoonSigns", ResetOnSpawn = false, DisplayOrder = 1 })
	local over = {}           -- [button or pad] = { gui, name, price }
	local function mine()
		for _, plot in ipairs(CollectionService:GetTagged("tycoon_plot")) do
			if plot:GetAttribute("Owner") == plr.UserId and plot:IsDescendantOf(workspace) then return plot end
		end
		return nil
	end
	local function sign(inst)
		local s = over[inst]
		if s then return s end
		local _, size = middleOf(inst)
		local board = make("BillboardGui", signs, {
			Name = inst.Name, Adornee = inst, Size = UDim2.fromOffset(220, 52), StudsOffsetWorldSpace = Vector3.new(0, size.Y / 2 + 3, 0),
			MaxDistance = SHOWN, LightInfluence = 0, AlwaysOnTop = false, ResetOnSpawn = false,
		})
		s = {
			gui = board,
			name = label(board, { Size = UDim2.new(1, 0, 0, 24), TextSize = 21, TextStrokeTransparency = 0.35 }),
			price = label(board, { Position = UDim2.fromOffset(0, 23), Size = UDim2.new(1, 0, 0, 28), TextSize = 26, TextStrokeTransparency = 0.35 }),
		}
		over[inst] = s
		return s
	end
	local function paint(part, colour)
		for _, p in ipairs(part:IsA("BasePart") and { part } or part:GetDescendants()) do
			if p:IsA("BasePart") and p.Color ~= colour then p.Color = colour end
		end
	end
	local home, sink, cheapest = nil, nil, nil
	local function drawPlot()
		local plot = state and mine() or nil
		local cash, seen = tonumber(plr:GetAttribute("TycoonCash")) or 0, {}
		cheapest = nil
		if plot then
			for _, inst in ipairs(CollectionService:GetTagged("tycoon_button")) do
				if inst:IsDescendantOf(plot) then
					seen[inst] = true
					local s = sign(inst)
					local buys, called = Rules.Names(inst:GetAttribute("Buys")), inst:GetAttribute("Label")
					local price = Rules.Price(inst:GetAttribute("Price"))
					local can = cash >= price
					cheapest = math.min(cheapest or price, price)
					s.name.Text = type(called) == "string" and called ~= "" and string.upper(called) or Rules.Label(buys[1] or inst.Name)
					s.price.Text = price > 0 and Rules.Money(price) or "FREE"
					s.price.TextColor3 = can and GREEN or DEAR
					paint(inst, can and GREEN or DEAR)
				end
			end
			for _, inst in ipairs(CollectionService:GetTagged("tycoon_pad")) do
				if inst:IsDescendantOf(plot) then
					seen[inst] = true
					local s, till = sign(inst), tonumber(plr:GetAttribute("TycoonTill")) or 0
					local auto = plr:GetAttribute("TycoonAuto") == true
					s.name.Text = auto and "COLLECTED FOR YOU" or "COLLECT"
					s.price.Text = auto and "" or Rules.Money(till)
					s.price.TextColor3 = LOOK.key
				end
			end
		end
		for inst, s in pairs(over) do
			if not seen[inst] then
				s.gui:Destroy()
				over[inst] = nil
			end
		end
		if plot ~= home then
			home = plot
			G.MinimapMark("tycoon_home", plot and middleOf(plot) or nil, ICE, "H")
		end
		-- (Where it has to go, while there is something to take there.)
		local hopper = nil
		if plot and (plr:GetAttribute("TycoonLoad") or "") ~= "" then
			for _, inst in ipairs(CollectionService:GetTagged("tycoon_hopper")) do
				if inst:IsDescendantOf(plot) then hopper = inst break end
			end
		end
		if hopper ~= sink then
			sink = hopper
			G.MinimapMark("tycoon_hopper", hopper and middleOf(hopper) or nil, LOOK.key, "$")
		end
	end

	-- What was bought, going up: a flash round it, and it fades in.
	local function built(plot, names)
		if typeof(plot) ~= "Instance" then return end
		local want = {}
		for _, name in ipairs(type(names) == "table" and names or {}) do want[name] = true end
		for _, inst in ipairs(plot:GetDescendants()) do
			if want[inst.Name] and (inst:IsA("Model") or inst:IsA("Folder") or inst:IsA("BasePart")) and not CollectionService:HasTag(inst, "tycoon_button") then
				local parts = inst:IsA("BasePart") and { inst } or {}
				for _, d in ipairs(inst:GetDescendants()) do if d:IsA("BasePart") then table.insert(parts, d) end end
				-- (A folder cannot be outlined; it fades in all the same.)
				local glow = not inst:IsA("Folder") and make("Highlight", signs, { Adornee = inst, FillColor = ICE, OutlineColor = Color3.new(1, 1, 1), FillTransparency = 0.2, OutlineTransparency = 0 }) or nil
				task.spawn(function()
					local from = os.clock()
					while true do
						local k = math.min((os.clock() - from) / 0.6, 1)
						for _, p in ipairs(parts) do p.LocalTransparencyModifier = 1 - k end
						if glow then glow.FillTransparency, glow.OutlineTransparency = 0.2 + 0.8 * k, k end
						if k >= 1 then break end
						RunService.RenderStepped:Wait()
					end
					if glow then glow:Destroy() end
				end)
			end
		end
	end

	-- ---- what the server says ---------------------------------------------
	local HEARD = {
		plot = function(before)
			if before then
				tell("WELCOME BACK", "Your tycoon is as you left it.")
			elseif #CollectionService:GetTagged("tycoon_ice") > 0 then
				tell("THIS PLOT IS YOURS", "Break ice, run it home before it melts, and build.", nil, 7)
			else
				tell("THIS PLOT IS YOURS", "Step on a green button to buy.", nil, 7)
			end
		end,
		note = function(title, more) tell(tostring(title), tostring(more or ""), LOOK.key, 7) end,
		bought = function(_, price)
			UiSound.Play("ty_bought")
			if (tonumber(price) or 0) > 0 then float("-" .. Rules.Money(price), DEAR) end
		end,
		collected = function(n)
			UiSound.Play("xp_gain")
			float("+" .. Rules.Money(n), GREEN)
		end,
		short = function(name, price)
			UiSound.Play("ui_error")
			local cash = tonumber(plr:GetAttribute("TycoonCash")) or 0
			say(("%s   %s"):format(tostring(name), Rules.Money(price)), ("%s more to go"):format(Rules.Money(math.max((tonumber(price) or 0) - cash, 1))))
		end,
		-- ... of the ice
		hard = function(tier)
			local t = Ice.Of(tier)
			say(("%s NEEDS A %s"):format(t.label, Ice.PICKS[t.pick]), "One is for sale on your plot")
		end,
		bare = function() say("NOTHING LEFT OF THIS ONE", "It grows back. Try the next", LOOK.key) end,
		full = function()
			UiSound.Play("ui_error")
			say(("NO ROOM FOR MORE ON %s"):format(load:Sled()), "Home with it. What is on the ground melts too", LOOK.key)
		end,
		melted = function(n, left)
			UiSound.Play("ty_melted")
			if (tonumber(left) or 0) == 0 then say("ALL OF IT HAS MELTED", "Closer to home, or a sled that keeps it cold") else float(("-%d MELTED"):format(tonumber(n) or 1), DEAR) end
		end,
		dropped = function() say("YOU PUT IT DOWN", "Walk back to it to take it up again", LOOK.key) end,
		nohome = function(why, seconds)
			UiSound.Play("ui_error")
			if why == "ice" then say("NOT WITH ICE IN HAND", "That has to be run home") else say(("HOME AGAIN IN %d S"):format(tonumber(seconds) or 1), "", LOOK.key) end
		end,
		tipped = function(n, worth, fresh) load:Sold(tonumber(n) or 0, tonumber(worth) or 0, tonumber(fresh) or 0) end,
		sold = function(n)
			UiSound.Play("xp_gain")
			float("+" .. Rules.Money(n), GREEN)
		end,
		blizzard = function(on)
			if on == "soon" then
				tell("A BLIZZARD IS COMING", "Cosmic ice comes with it, out in the middle.", Look.STORM, 6)
			elseif on then
				UiSound.Play("ty_storm")
				tell("BLIZZARD", "Cosmic ice is out. Everything melts half as fast.", Look.STORM, 6)
			else
				tell("THE BLIZZARD IS OVER", "What you have of it is yours, if you get it home.", ICE, 4)
			end
		end,
		done = function()
			UiSound.Play("medal")
			tell("ALL OF IT IS YOURS", "There is nothing left to buy.", LOOK.key, 7)
		end,
	}

	-- ---- on a phone -------------------------------------------------------
	local function relayout()
		local plan = TouchHud.Now()
		if plan then
			TouchHud.Put(purse, purseFit, plan.own)
			TouchHud.Put(news, newsFit, plan.news)
			TouchHud.Put(low, lowFit, plan.low)
			load:Layout(plan, TouchHud)
		else
			load:Layout(nil)
			for _, fit in ipairs({ purseFit, newsFit, lowFit }) do fit.Scale = 1 end
			purse.AnchorPoint, purse.Position = Vector2.new(0, 1), UDim2.new(0, 20, 1, -HUD_CLEAR)
			news.AnchorPoint, news.Position = Vector2.new(0.5, 0), UDim2.fromScale(0.5, 0.2)
			low.AnchorPoint, low.Position = Vector2.new(0.5, 0), UDim2.fromScale(0.5, 0.66)
		end
	end
	relayout()
	TouchHud.Connect(relayout)

	-- ---- a game, or none --------------------------------------------------
	-- (F, while there is one, for whoever would rather see it down the barrel.)
	local Input = nil
	pcall(function() Input = G.Input end)
	if Input then
		pcall(Input.DefineCommand, "tycoon_view", { label = "Tycoon: First / Third Person", order = 43, onPress = function()
			if state then G.ThirdPerson(not G.State.isThirdPerson) end
		end }, "f")
	end

	-- ---- the d-pad, and the instrument in the corner ----------------------
	local function stormTill()
		return state and state:GetAttribute("Blizzard") == true and tonumber(state:GetAttribute("BlizzardAt")) or nil
	end
	local function hauling() return (plr:GetAttribute("TycoonLoad") or "") ~= "" end
	local function toStore()
		if G.ShopCount() > 0 then G.OpenShop({ accent = Look.ACCENT }) else say("THE STORE IS EMPTY", "Nothing is for sale yet", LOOK.key) end
	end
	local PAD = {
		left = {
			command = "tycoon_home", label = "Tycoon: Go Home", key = "z", icon = { "home", "spare" },
			press = function() if state and event then event:FireServer("home") end end,
			state = function()
				local wait_ = math.ceil((tonumber(plr:GetAttribute("TycoonHomeAt")) or 0) - GameClock.Shared())
				return not hauling() and wait_ <= 0, false, wait_ > 0 and wait_ or nil
			end,
		},
		down = {
			command = "tycoon_drop", label = "Tycoon: Put the Ice Down", key = "b", icon = { "tip", "drop" },
			press = function() if state and event then event:FireServer("drop") end end,
			state = function() return hauling() end,
		},
		right = {
			command = "tycoon_store", label = "Tycoon: The Store", key = "n", icon = { "store", "bag" },
			press = function() if state then toStore() end end,
			state = function() return G.ShopCount() > 0 end,
		},
		look = Look.DIAL,
		show = function() return state and load:Counted() or nil end,
		middle = function()
			local till = stormTill()
			-- (The instrument's clock is the game's own; the storm's, the server's.)
			return till and { till = GameClock.Now() + till - GameClock.Shared(), colour = Look.STORM } or nil
		end,
	}

	-- ---- the menu ---------------------------------------------------------
	local MENU = {
		title = "ICEWORKS",
		subtitle = function()
			local n = tonumber(plr:GetAttribute("TycoonPlot"))
			return n and ("PLOT %d"):format(n) or "WAITING FOR A PLOT"
		end,
		hide = { "class", "gunsmith", "cards", "store", "barracks", "mp", "zm", "packs" },
		lines = {
			{
				text = "STORE", icon = "store", desc = "Passes and extras, for Robux. Nothing in it is left to chance.",
				shown = function() return G.ShopCount() > 0 end, press = function(theme) G.OpenShop(theme) end,
			},
			{
				text = "GO HOME", icon = "home", desc = "Back to your plot. Not with ice in hand: that has to be run.",
				shown = function() return plr:GetAttribute("TycoonPlot") ~= nil and G.IsAlive(plr) and not hauling() end,
				press = function()
					if event then event:FireServer("home") end
					G.CloseMenu()
				end,
			},
		},
		card = function()
			local function money(name) return Rules.Money(plr:GetAttribute(name)) end
			local built = math.clamp(tonumber(plr:GetAttribute("TycoonBuilt")) or 0, 0, 1)
			return {
				title = string.upper(plr.DisplayName), bar = built,
				lines = {
					{ "Cash", money("TycoonCash") }, { "A second", Rules.Rate(plr:GetAttribute("TycoonRate")) },
					{ "Ice sold", tostring(tonumber(plr:GetAttribute("TycoonSold")) or 0) }, { "Earned in all", money("TycoonEarned") },
					{ "Pick", Ice.PICKS[tonumber(plr:GetAttribute("TycoonPick")) or 1] or "-" }, { "Hauls on", load:Sled() },
					{ "Built", ("%d%%"):format(math.floor(built * 100)) },
				},
			}
		end,
		accent = Look.ACCENT, backdrop = "world", skin = Look.MENU,
		icons = { resume = "play", quit = "door" },
	}
	local pad = nil

	-- A blow to the ice, anybody's: chips off it; what it did, for yours.
	local function strike(inst, what, at, who, harm)
		if haul then haul:Strike(inst, what, at) end
		if who == plr and pit then pit:Blow(inst, what, at, harm) end
	end

	local heard = nil
	local function look()
		local was = state
		state = ReplicatedStorage:FindFirstChild("TycoonGame")
		if state == was then return end
		if heard then heard:Disconnect() end
		heard = nil
		if state then
			blocks = blocks or Blocks.New(GameClock.Shared)
			blocks:On(true)
			haul = haul or Haul.New(GameClock.Shared, require(Modules:WaitForChild("AirRoute")))
			haul:On(state)
			pit = pit or MineHud.New({ make = make, label = label, look = LOOK, plr = plr, gui = signs, folder = haul.folder, haul = haul, sound = UiSound.Play })
			pcall(G.FrontMenu, OWNER, MENU)
			if Input then
				local ok, got = pcall(G.DPad, OWNER, PAD)
				if ok then pad = got else warn("[Tycoon] the d-pad: " .. tostring(got)) end
			end
			G.ThirdPerson(true, 15)
			event = G.Remote("TycoonEvent")
			heard = event.OnClientEvent:Connect(function(op, ...)
				if op == "built" then return built(...) end
				if op == "strike" then return strike(...) end
				if op == "tip" then return blocks:Tip(...) end
				local fn = HEARD[op]
				if fn then fn(...) end
			end)
			event:FireServer("ready")
		else
			if blocks then blocks:On(false) end
			if haul then haul:On(nil) end
			if pit then pit:Off() end
			pcall(G.FrontMenu, OWNER, nil)
			if pad then pad.Remove() end
			pad = nil
			news.Visible = false
			G.ThirdPerson(false)
		end
		drawPlot()
	end
	ReplicatedStorage.ChildAdded:Connect(function(c) if c.Name == "TycoonGame" then look() end end)
	ReplicatedStorage.ChildRemoved:Connect(function(c) if c.Name == "TycoonGame" then look() end end)

	-- How to get the pick into your hands, if it is not there (put away, or something else is).
	local function takeUp()
		local held = G.State and G.State.currentWeaponStats
		if type(held) == "table" and Ice.IsPick((string.gsub(tostring(held.name), " ", ""))) then return nil end
		if TouchHud.Now() then return "TAP YOUR PICK" end
		local key = Input and Input.KeyLabel("slot1", true)
		return key and ("TAKE UP YOUR PICK: " .. string.upper(key)) or "TAKE UP YOUR PICK"
	end

	local shown, rateWas, carried = 0, nil, 0
	local function draw(dt)
		local cash = tonumber(plr:GetAttribute("TycoonCash")) or 0
		-- (It runs up to what you have, sooner the further it is.)
		local off = cash - shown
		shown = math.abs(off) < 1 and cash or shown + off * math.min(dt * 9, 1)
		cashText.Text = Rules.Money(shown + 0.5)
		local rate = tonumber(plr:GetAttribute("TycoonRate")) or 0
		if rate ~= rateWas then
			rateWas = rate
			rateText.Text = rate > 0 and ("+%s A SECOND"):format(Rules.Rate(rate)) or "NOTHING COMING IN YET"
		end
		local till = tonumber(plr:GetAttribute("TycoonTill")) or 0
		tillText.Text = till > 0 and ("%s AT THE COLLECTOR"):format(Rules.Money(till)) or ""
		low.Visible = os.clock() < lowTill
		local list, soon, room = load:Now()
		load:drawLoad(list, soon, room)
		load:drawStorm(stormTill())
		local touch = TouchHud.Now() ~= nil
		local swing = touch and "Hold FIRE" or Input and ("Hold " .. (Input.KeyLabel("+attack") or "FIRE")) or "Swing"
		if pit and haul then
			-- (A piece more than before: it is in your arms.)
			if #list > carried then UiSound.Play("ty_take") end
			carried = #list
			local camera = workspace.CurrentCamera
			pit:Step(dt, G.IsAlive(plr) and haul:Me() or nil, G.Look(), camera.CFrame.Position, #list, room, string.upper(swing), takeUp())
		end
		load:drawGuide(list, pit and pit:Near(), {
			swing = swing,
			zoom = touch and "" or "The wheel zooms, F looks through your own eyes",
		}, cheapest, low.Visible)
	end

	-- WHERE YOU ARE: the name of it, as you walk in.
	plr:GetAttributeChangedSignal("TycoonZone"):Connect(function()
		local name = plr:GetAttribute("TycoonZone")
		if not state or type(name) ~= "string" or name == "" then return end
		local melt = 1
		for _, z in ipairs(CollectionService:GetTagged("tycoon_zone")) do
			if z:GetAttribute("Label") == name and z:IsDescendantOf(workspace) then melt = tonumber(z:GetAttribute("Melt")) or 1 end
		end
		tell(name, melt == 0 and "Nothing melts in here." or melt < 1 and "Ice lasts longer in here." or melt > 1 and "Ice melts faster in here. Be quick." or "", melt > 1 and Look.WARM or ICE, 3)
	end)
	Client.Draw = function(dt)       -- (tools)
		draw(dt or 1)
		drawPlot()
	end
	Client.Hear = function(op, ...) if HEARD[op] then HEARD[op](...) end end

	look()
	local acc, menuAcc = 0, 0
	RunService.RenderStepped:Connect(function(dt)
		local on = state ~= nil and not G.MenuOpen()
		if gui.Enabled ~= on then gui.Enabled = on end
		if signs.Enabled ~= on then signs.Enabled = on end
		if state and blocks then blocks:Step() end
		if state and haul then haul:Step(dt) end
		if state and not on then
			-- (Its card goes on counting.)
			menuAcc += dt
			if menuAcc >= 1 then
				menuAcc = 0
				G.RefreshMenu()
			end
		end
		if not on then
			if pit then pit:Off() end
			return
		end
		draw(dt)
		acc += dt
		if acc >= 0.2 then
			acc = 0
			drawPlot()
		end
	end)
end

return Client
