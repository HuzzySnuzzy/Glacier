-- ModuleScript: Tycoon/Client -- what you see of a tycoon
--
--   bottom left   above the engine's health: your cash, what comes in a second, what is
--                 waiting at the collector, and how far off the next thing to buy is
--   the left      what to do next, what is ordered, and a marker over where (GoalHud)
--   the bottom    what you are hauling and how fast it is going (LoadHud); at the top, how
--                 long a blizzard has to go
--   the middle    what has just happened (a plot of your own, a goal, a relic, a rebirth),
--                 one after the other, and where you have come to
--   lower         what a button costs that you cannot pay yet; a pick that will not do
--   on the ice    what it is, how much of it is left and whether your pick will do, and what
--                 every blow does (MineHud)
--   the corner    the engine's instrument, counting ice (Glacier.DPad): the d-pad's
--                 up (X) is the workshop and the rest of Pages, left (Z) goes home -- or, at
--                 home, travels -- down (B) puts the load down, right (N) is the store
--   the menu      the engine's, with Pages, the store, your plot's numbers and none of the
--                 armoury (Glacier.FrontMenu)
--   in the world  gates, outposts, relics, the motherlode, dynamite (World)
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
local Shapes    = require(script.Parent:WaitForChild("Shapes"))
local Read      = require(script.Parent:WaitForChild("Read"))
local Growth    = require(script.Parent:WaitForChild("Growth"))
local Growing   = require(script.Parent:WaitForChild("Growing"))
local Goals     = require(script.Parent:WaitForChild("Goals"))
local GoalHud   = require(script.Parent:WaitForChild("GoalHud"))
local Pages     = require(script.Parent:WaitForChild("Pages"))
local World     = require(script.Parent:WaitForChild("World"))

local LOOK = HudImages.Look
local GREEN, DEAR, ICE = Look.MONEY, Look.DEAR, Look.ICE
local OWNER = "Tycoon"
local HUD_CLEAR = 98          -- how far up the engine's health reaches
local SHOWN = 90              -- studs: a price further off is not read
local LEAST = 1.5             -- seconds news is up at least, with more of it waiting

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
	local blocks, haul, pit, world = nil, nil, nil, nil
	local pages = nil

	local gui = make("ScreenGui", plr:WaitForChild("PlayerGui"), {
		Name = "TycoonHud", ResetOnSpawn = false, IgnoreGuiInset = true, DisplayOrder = 6, Enabled = false,
	})
	pcall(function() gui.ScreenInsets = Enum.ScreenInsets.DeviceSafeInsets end)

	-- ---- the money --------------------------------------------------------
	local purse = make("Frame", G.HudMount(gui, -0.85, 0.65), {
		Name = "Purse", AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 20, 1, -HUD_CLEAR), Size = UDim2.fromOffset(236, 110), BackgroundTransparency = 1,
	})
	local purseFit = make("UIScale", purse, { Scale = 1 })
	local back = HudImages.Back(purse, { Position = UDim2.fromOffset(-40, -8), Size = UDim2.fromOffset(320, 126), Rotation = 180, ImageTransparency = 0.3 })
	back.ZIndex = 0
	local cashText = label(purse, { Name = "Cash", Size = UDim2.fromOffset(230, 44), TextSize = 44, TextColor3 = GREEN, TextXAlignment = Enum.TextXAlignment.Left })
	local rateText = label(purse, { Name = "Rate", Position = UDim2.fromOffset(0, 42), Size = UDim2.fromOffset(230, 20), TextSize = 18, TextColor3 = LOOK.dim, TextXAlignment = Enum.TextXAlignment.Left })
	local tillText = label(purse, { Name = "Till", Position = UDim2.fromOffset(0, 62), Size = UDim2.fromOffset(230, 20), TextSize = 18, TextColor3 = LOOK.key, TextXAlignment = Enum.TextXAlignment.Left })
	-- (What comes next, and how much of the money for it there is.)
	local nextText = label(purse, { Name = "Next", Position = UDim2.fromOffset(0, 84), Size = UDim2.fromOffset(230, 17), TextSize = 15, TextColor3 = LOOK.dim, TextXAlignment = Enum.TextXAlignment.Left, TextTruncate = Enum.TextTruncate.AtEnd })
	local nextBar = make("Frame", purse, { Name = "NextBar", Position = UDim2.fromOffset(1, 103), Size = UDim2.fromOffset(200, 5), BackgroundColor3 = Color3.new(1, 1, 1), BackgroundTransparency = 0.8, BorderSizePixel = 0 })
	make("UICorner", nextBar, { CornerRadius = UDim.new(0, 2) })
	local nextFill = make("Frame", nextBar, { Name = "Fill", Size = UDim2.fromScale(0, 1), BackgroundColor3 = GREEN, BorderSizePixel = 0 })
	make("UICorner", nextFill, { CornerRadius = UDim.new(0, 2) })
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
	local newsTitle = label(news, { Name = "Title", Size = UDim2.new(1, 0, 0, 42), TextSize = 40 })
	local newsUnder = label(news, { Name = "More", Position = UDim2.fromOffset(0, 42), Size = UDim2.new(1, 0, 0, 26), TextSize = 21 })
	-- ONE AFTER THE OTHER: several at once (a goal done, somewhere new, a relic there) are
	-- each up for a moment. The same title again is the same news.
	local telling, waiting = nil, {}
	local function show(one)
		telling = one
		one.from = os.clock()
		newsTitle.Text, newsUnder.Text, newsTitle.TextColor3 = one.title, one.more, one.colour
	end
	local function tell(title, more, colour, seconds)
		local one = { title = title, more = more or "", colour = colour or ICE, lasts = seconds or 4 }
		for _, was in ipairs({ telling, table.unpack(waiting) }) do
			if was.title == title then
				if #one.more > #was.more then
					was.more = one.more
					if was == telling then newsUnder.Text = one.more end
				end
				return
			end
		end
		if not telling then return show(one) end
		if #waiting >= 5 then table.remove(waiting, 1) end
		table.insert(waiting, one)
	end
	local function hush() telling, waiting, news.Visible = nil, {}, false end
	local function stepNews()
		local one = telling
		if one then
			local age = os.clock() - one.from
			if age >= (waiting[1] and math.min(one.lasts, LEAST) or one.lasts + 0.4) then
				telling = nil
				one = nil
				if waiting[1] then
					show(table.remove(waiting, 1))
					one = telling
				end
			end
		end
		news.Visible = one ~= nil
		if not one then return end
		local gone = math.clamp((os.clock() - one.from - one.lasts) / 0.4, 0, 1)
		newsShade.BackgroundTransparency = gone
		for _, l in ipairs({ newsTitle, newsUnder }) do l.TextTransparency, l.TextStrokeTransparency = gone, 0.5 + 0.5 * gone end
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
	local home, sink, cheapest = nil, nil, nil       -- cheapest: { price, name }, of the plot's buttons
	local function drawPlot()
		local plot = state and mine() or nil
		local cash, seen = tonumber(plr:GetAttribute("TycoonCash")) or 0, {}
		cheapest = nil
		local grown = Growing.Of(plr)
		if plot then
			for _, inst in ipairs(CollectionService:GetTagged("tycoon_button")) do
				if inst:IsDescendantOf(plot) then
					seen[inst] = true
					local s = sign(inst)
					local buys, called = Rules.Names(inst:GetAttribute("Buys")), inst:GetAttribute("Label")
					local price = Growth.Off(grown, Rules.Price(inst:GetAttribute("Price")))
					local can = cash >= price
					s.name.Text = type(called) == "string" and called ~= "" and string.upper(called) or Rules.Label(buys[1] or inst.Name)
					if price > 0 and (not cheapest or price < cheapest.price) then cheapest = { price = price, name = s.name.Text } end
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
				tell("THIS PLOT IS YOURS", "Break ice, run it home before it melts, and build.", nil, 5)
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
			say(("%s NEEDS %s"):format(t.label, Ice.PickFor(tier)), "Buy a better pick on your plot")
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
		-- ... of getting on
		level = function(_, _, doubled)
			UiSound.Play(doubled and "ty_double" or "ty_level")
			if doubled then pages:Say("TWICE AS GOOD AS BEFORE") end
		end,
		goal = function(key, pays)
			local g = Goals.Get(key)
			UiSound.Play("ty_goal")
			float("+" .. Rules.Money(pays), GREEN)
			tell(g and g.title or "DONE", ("Done. +%s"):format(Rules.Money(pays)), Look.ACCENT, 3)
		end,
		order = function(tier, n, pays, buyer)
			UiSound.Play("ty_goal")
			float("+" .. Rules.Money(pays), GREEN)
			tell("ORDER FILLED", ("%d %s for %s. +%s"):format(tonumber(n) or 0, Ice.Of(tier).label, tostring(buyer), Rules.Money(pays)), Look.WARM, 3)
		end,
		kind = function(tier)
			UiSound.Play("ty_place")
			tell("NEW: " .. Ice.Of(tier).label, "The first you ever sold. It is in your collection.", Shapes.Mark(tier), 3)
		end,
		found = function(_, called)
			UiSound.Play("ty_place")
			tell(tostring(called), "Somewhere new.", ICE, 4)
		end,
		relic = function(_, called, have, of)
			UiSound.Play("ty_relic")
			tell(tostring(called), ("A relic, %d of %d. All you sell is worth %d%% more for it."):format(tonumber(have) or 1, tonumber(of) or 1, math.floor(Growth.RELIC * 100 + 0.5)), Look.WARM, 5)
		end,
		post = function(_, called, price)
			UiSound.Play("ty_place")
			if (tonumber(price) or 0) > 0 then float("-" .. Rules.Money(price), DEAR) end
			tell(tostring(called), "Yours. Sell ice here, and travel here from home.", GREEN, 5)
		end,
		shut = function(called, times)
			UiSound.Play("ui_error")
			say(("%s IS SHUT TO YOU"):format(tostring(called)), times == 1 and "It opens when you are reborn" or ("It opens after %d rebirths"):format(tonumber(times) or 1))
		end,
		rests = function(item, seconds)
			UiSound.Play("ui_error")
			say(("%s AGAIN IN %d S"):format(string.upper(tostring(item)), tonumber(seconds) or 1), "", LOOK.key)
		end,
		still = function(seconds)
			UiSound.Play("ty_level")
			say(("NOTHING MELTS FOR %d S"):format(tonumber(seconds) or 0), "Run for it", ICE, 3)
		end,
		handed = function(n, worth, called)
			UiSound.Play("xp_gain")
			float("+" .. Rules.Money(worth), GREEN)
			say(("%d SOLD"):format(tonumber(n) or 0), tostring(called), GREEN)
		end,
		away = function(came, seconds)
			local minutes = math.floor((tonumber(seconds) or 0) / 60 + 0.5)
			UiSound.Play("xp_gain")
			float("+" .. Rules.Money(came), GREEN)
			tell("WHILE YOU WERE AWAY", ("Your plot made %s in %s."):format(Rules.Money(came), minutes >= 90 and ("%.1f hours"):format(minutes / 60) or minutes == 1 and "a minute" or ("%d minutes"):format(minutes)), GREEN, 5)
		end,
		reborn = function(times, buff)
			local b = Growth.Buff(buff)
			pages:Close()
			if G.MenuOpen() then G.CloseMenu() end
			UiSound.Play("ty_rebirth")
			hush()
			tell("REBORN", ("Rebirth %d%s. Everything is worth more from here."):format(tonumber(times) or 1, b and ": " .. b.label or ""), Look.WARM, 7)
		end,
		-- ... of anybody's
		rebirth = function(who, times)
			if who ~= plr and typeof(who) == "Instance" then say(string.upper(who.DisplayName) .. " IS REBORN", ("For the %s time"):format(times == 1 and "first" or times == 2 and "second" or times == 3 and "third" or tostring(times) .. "th"), Look.WARM, 3) end
		end,
		lode = function(tier)
			local grown, t = Growing.Of(plr), Ice.Of(tier)
			if (tonumber(state and state:GetAttribute("LodeTimes")) or 0) > grown.times or t.pick > (tonumber(plr:GetAttribute("TycoonPick")) or 1) then return end
			UiSound.Play("ty_place")
			tell("A MOTHERLODE", ("%s, two pieces for one. It is under the pillar of light."):format(t.label), Look.WARM, 5)
		end,
		fuse = function(inst, who, at) if world then world:Fuse(inst, who, at) end end,
		blast = function(inst, at) if world then world:Blast(inst, at) end end,
		handover = function(inst)
			local pad = typeof(inst) == "Instance" and (inst:FindFirstChild("Pad", true) or inst) or nil
			if pad and haul then haul:burst(middleOf(pad) + Vector3.new(0, 2, 0), ICE, 14, 10) end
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
			tell("ALL OF IT IS YOURS", "There is nothing left to buy. Be reborn, and be better.", LOOK.key, 7)
		end,
	}

	-- ---- what to do next --------------------------------------------------
	local Input = nil
	pcall(function() Input = G.Input end)
	local marks = make("ScreenGui", plr.PlayerGui, { Name = "TycoonMarks", ResetOnSpawn = false, IgnoreGuiInset = true, DisplayOrder = 5, Enabled = false })
	local goal = GoalHud.New({
		make = make, label = label, shade = shade, look = LOOK, plr = plr, clock = GameClock.Shared, over = marks, side = G.HudMount(gui, -0.85, -0.6),
		mark = function(...) G.MinimapMark(...) end,
		key = function(command)
			local key = Input and Input.KeyLabel(command, true)
			return key and string.upper(key) or nil
		end,
	})

	-- ---- on a phone -------------------------------------------------------
	local small = false
	local function relayout()
		local plan = TouchHud.Now()
		if plan then
			TouchHud.Put(purse, purseFit, plan.own)
			TouchHud.Put(news, newsFit, plan.news)
			TouchHud.Put(low, lowFit, plan.low)
			load:Layout(plan, TouchHud)
			goal:Layout(plan, TouchHud)
			-- (Only the bar, close under the money: the load is right below.)
			nextText.Visible, back.Size, small = false, UDim2.fromOffset(320, 92), true
		else
			load:Layout(nil)
			goal:Layout(nil)
			nextText.Visible, back.Size, small = true, UDim2.fromOffset(320, 126), false
			for _, fit in ipairs({ purseFit, newsFit, lowFit }) do fit.Scale = 1 end
			purse.AnchorPoint, purse.Position = Vector2.new(0, 1), UDim2.new(0, 20, 1, -HUD_CLEAR)
			news.AnchorPoint, news.Position = Vector2.new(0.5, 0), UDim2.fromScale(0.5, 0.2)
			low.AnchorPoint, low.Position = Vector2.new(0.5, 0), UDim2.fromScale(0.5, 0.66)
		end
	end
	relayout()
	TouchHud.Connect(relayout)
	plr:GetAttributeChangedSignal("GlacierMinimap"):Connect(relayout)

	-- ---- a game, or none --------------------------------------------------
	-- (F, while there is one, for whoever would rather see it down the barrel.)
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
	pages = Pages.New({
		G = G, plr = plr, clock = GameClock.Shared, hauling = hauling,
		fire = function(...) if state and event then event:FireServer(...) end end,
		world = function() return goal:map(os.clock()) end,
		alive = function() return G.IsAlive(plr) == true end,
	})
	local function toPages(tab)
		if state and plr:GetAttribute("TycoonPlot") ~= nil then pages:Open(tab) elseif state then say("NO PLOT YET", "The next one to be free is yours", LOOK.key) end
	end
	-- (On your own ground there is nowhere to go home to: where else, then.)
	local function atHome()
		local me = haul and haul:Me()
		return me ~= nil and home ~= nil and Rules.Within(Read.Box(home), { x = me.X, y = me.Y, z = me.Z })
	end
	local PAD = {
		up = {
			command = "tycoon_book", label = "Tycoon: Workshop and More", key = "x", icon = { "book", "classes" },
			press = function() if pages:IsOpen() then pages:Close() else toPages() end end,
			state = function()
				local grown, cash = Growing.Of(plr), tonumber(plr:GetAttribute("TycoonCash")) or 0
				-- (Lit up: being reborn is to be had.)
				return true, cash >= Growth.Price(grown.times)
			end,
		},
		left = {
			command = "tycoon_home", label = "Tycoon: Go Home / Travel", key = "z", icon = { "home", "spare" },
			press = function()
				if not (state and event) then return end
				if atHome() then toPages("travel") else event:FireServer("home") end
			end,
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
	local function placed() return plr:GetAttribute("TycoonPlot") ~= nil end
	local MENU = {
		title = "ICEWORKS",
		subtitle = function()
			local n = tonumber(plr:GetAttribute("TycoonPlot"))
			return n and ("PLOT %d"):format(n) or "WAITING FOR A PLOT"
		end,
		hide = { "class", "gunsmith", "cards", "store", "barracks", "mp", "zm", "packs" },
		lines = {
			{ text = "WORKSHOP", icon = "pick", desc = "Better at all of it, a level at a time.", shown = placed, press = function() toPages("works") end },
			{ text = "REBIRTH", icon = "flake", desc = "Start over, for something that stays: a buff of your choice, and all you sell worth more.", shown = placed, press = function() toPages("rebirth") end },
			{ text = "TRAVEL", icon = "sled", desc = "Home, and to the outposts you have built.", shown = placed, press = function() toPages("travel") end },
			{ text = "COLLECTION", icon = "crate", desc = "Every kind of ice, every relic, every place: what you have found and what is left to find.", shown = placed, press = function() toPages("book") end },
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
			local built, grown = math.clamp((tonumber(plr:GetAttribute("TycoonBuilt")) or 0) / 100, 0, 1), Growing.Of(plr)
			return {
				title = string.upper(plr.DisplayName), bar = built,
				lines = {
					{ "Cash", money("TycoonCash") }, { "A second", Rules.Rate(plr:GetAttribute("TycoonRate")) },
					{ "Rebirths", tostring(grown.times) }, { "Relics", tostring(Growth.Count(grown.relics)) },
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
	local function strike(inst, what, at, who, harm, pieces, lucky)
		if haul then haul:Strike(inst, what, at) end
		if who == plr and pit then pit:Blow(inst, what, at, harm, pieces, lucky) end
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
			world = world or World.New({
				make = make, label = label, look = LOOK, plr = plr, clock = GameClock.Shared, signs = signs, folder = haul.folder,
				burst = function(...) haul:burst(...) end,
			})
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
			if world then world:Off() end
			goal:Off()
			pages:Close()
			pcall(G.FrontMenu, OWNER, nil)
			if pad then pad.Remove() end
			pad = nil
			hush()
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
		-- (All of it bought: what being reborn costs.)
		local aim = cheapest or home and { price = Growth.Price(Growing.Of(plr).times), name = "REBIRTH" } or nil
		nextBar.Visible = aim ~= nil
		nextBar.Position = UDim2.fromOffset(1, not small and 103 or tillText.Text ~= "" and 83 or 66)
		local words = ""
		if aim then
			local k = math.clamp(cash / aim.price, 0, 1)
			nextFill.Size = UDim2.fromScale(k, 1)
			words = ("%s   %s"):format(aim.name, k >= 1 and "READY" or Rules.Money(aim.price))
		end
		if nextText.Text ~= words then nextText.Text = words end
		stepNews()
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
			local me = G.IsAlive(plr) and haul:Me() or nil
			goal:Step(dt, camera, me, function()
				local hopper = nil
				for _, inst in ipairs(home and CollectionService:GetTagged("tycoon_hopper") or {}) do if inst:IsDescendantOf(home) then hopper = inst break end end
				return {
					me = me, plot = home, home = home and (middleOf(hopper or home)) or nil, nodes = haul.nodes, list = list, soon = soon, room = room,
					cash = cash, pick = tonumber(plr:GetAttribute("TycoonPick")) or 1, game = state,
				}
			end)
			-- (One thing at a time: not while the engine is showing a new player its keys.)
			if G.TutorialUp() then goal.root.Visible = false end
			pit:Step(dt, me, G.Look(), camera.CFrame.Position, #list, room, string.upper(swing), takeUp())
		end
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
	Client.Pages = pages

	-- The main menu, coming or going, puts them away.
	task.spawn(function()
		local menu = plr.PlayerGui:WaitForChild("menu", 60)
		if menu then menu:GetPropertyChangedSignal("Enabled"):Connect(function() pages:Close() end) end
	end)

	look()
	local acc, menuAcc = 0, 0
	RunService.RenderStepped:Connect(function(dt)
		local menu = G.MenuOpen()
		local on = state ~= nil and not menu and not pages:IsOpen()
		for _, g in ipairs({ gui, signs, marks }) do if g.Enabled ~= on then g.Enabled = on end end
		if state then pages:Step(dt) end
		if state and world then world:Step(dt, state) end
		if state and blocks then blocks:Step() end
		if state and haul then haul:Step(dt) end
		if state and menu then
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
