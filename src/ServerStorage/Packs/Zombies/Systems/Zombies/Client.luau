-- ModuleScript: Zombies/Client -- the Zombies HUD
--
-- Shown while the Zombies game mode runs (ReplicatedStorage's ZombiesActive):
--   bottom left   the round, as World at War counts it: marks scratched in
--                 blood, five and five, then figures from eleven -- and how
--                 many are left in it -- above the engine's health, never
--                 over it. The first comes up in the middle and goes down
--                 to its corner; after that they blink as a round ends and
--                 the next begins, and nothing else is said
--   bottom right  your points (and everyone else's above, each name in its
--                 colour), every gain bursting off the score it went to --
--                 yours and each teammate's -- above the ammo
--   above them    your perks
--   over heads    everyone else's name, and the companion's (red when down)
--   the d-pad     beside the ammo: your card, shield, trip mines and quest
--                 item (Pad)
--   the lobby     before a game (and after game over): the Lobby module,
--                 in place of the main menu -- the map, the custom rules,
--                 who is here; it starts once enough are ready
--   the middle    special rounds, the power coming on, being down,
--                 game over -- and why a buy was refused, below the crosshair
--   the egg       a quiet line up top as the map's easter egg moves on,
--                 souls flying into what collects them, what you carry
--   power-ups     dropped ones turning and bobbing (blinking before they
--                 go); taken, its name big, and a timed one's seconds left
--                 at the bottom
-- Everything it shows the server decides; this only draws it.

local Players           = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local CollectionService = game:GetService("CollectionService")
local RunService        = game:GetService("RunService")
local SoundService      = game:GetService("SoundService")
local TweenService      = game:GetService("TweenService")

local SoundKeys = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("SoundKeys"))
local GameClock = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("GameClock"))
local Config = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("Config"))
local UiSound = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("UiSound"))
local HudImages = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("HudImages"))
local Emblems = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("Emblems"))
local FriendMark = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("FriendMark"))
local TouchHud = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("TouchHud"))
local CardImages = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("CardImages"))
local Cards = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("Cards"))

local Client = {}

local plr = Players.LocalPlayer

local RED = Color3.fromRGB(150, 10, 6)
local DARK_RED = Color3.fromRGB(60, 2, 2)
local GOLD = HudImages.Look.key
local GOOD = Color3.fromRGB(110, 230, 110)
local BAD = Color3.fromRGB(255, 90, 80)
-- How far up from the bottom the engine's own HUD reaches (Player/Hud:
-- health and armour bottom left, the gun and its ammo bottom right, each
-- 70 px tall, 20 px up). Everything here sits above it.
local HUD_CLEAR = 98
local ROUND_FONT = Enum.Font.Fondamento
local TEXT_FONT = HudImages.Look.font

local PERK_COLOURS = {
	ironhide = Color3.fromRGB(200, 40, 40), quickhands = Color3.fromRGB(60, 200, 90),
	rapidround = Color3.fromRGB(240, 170, 40), fleetfoot = Color3.fromRGB(70, 170, 255),
	thirdhand = Color3.fromRGB(150, 90, 220), secondwind = Color3.fromRGB(240, 240, 240),
}

-- NAMES OVER HEADS, as Call of Duty's zombies has them: each other
-- player's in a colour of their own (by when they joined), the
-- companion's in grey -- seen through walls, so you can find each other --
-- and red while they are down.
local NAME_COLOURS = {
	Color3.fromRGB(255, 255, 255), Color3.fromRGB(110, 170, 255),
	Color3.fromRGB(255, 220, 90), Color3.fromRGB(120, 230, 120),
}
local NAME_BOT = Color3.fromRGB(200, 200, 190)
local NAME_DOWN = Color3.fromRGB(255, 70, 60)
local BOT_KIND = "zombies_survivor"

-- The cues, as engine sound keys: swap any for your own.
-- (zombies_round_start is the pack's own: Sounds.)
local CUE = { round = "zombies_round_start", roundover = "power_up", power = "power_up", perk = "power_switch", over = "death" }

local function make(class, parent, props)
	local inst = Instance.new(class)
	for k, v in pairs(props or {}) do inst[k] = v end
	inst.Parent = parent
	return inst
end

local function label(parent, props)
	local l = make("TextLabel", parent, {
		BackgroundTransparency = 1, Font = TEXT_FONT, TextSize = 20, TextColor3 = Color3.new(1, 1, 1),
		TextStrokeTransparency = 0.55, TextStrokeColor3 = Color3.new(0, 0, 0), Text = "",
	})
	for k, v in pairs(props or {}) do l[k] = v end
	return l
end

local function cue(key)
	local def = SoundKeys.Defs[key]
	local id = def and def.ids and def.ids[1]
	if not id then return end
	local s = Instance.new("Sound")
	s.SoundId = id
	s.Volume = math.clamp((tonumber(def.volume) or 0.6), 0, 2)
	s.PlaybackSpeed = tonumber(def.speed) or 1
	pcall(function() SoundService:PlayLocalSound(s) end)
	-- (Kept long enough for the longest cue: the round start runs ten.)
	task.delay(20, function() s:Destroy() end)
end

local function perkNames()
	local out = {}
	local raw = ReplicatedStorage:GetAttribute("ZombiesPerkInfo")
	if type(raw) == "string" then
		for id, name in string.gmatch(raw, "([%w_]+):([^,]+)") do out[id] = name end
	end
	return out
end

function Client.Start(ctx)
	local G = (ctx and ctx.Glacier) or require(ReplicatedStorage:WaitForChild("Glacier"))
	-- GAME OVER: the end screen (rounds, everyone's tally, the best round),
	-- until the game moves on (the lobby, a new game).
	local EndScreen = require(script.Parent:WaitForChild("EndScreen"))
	ReplicatedStorage:GetAttributeChangedSignal("ZombiesPhase"):Connect(function()
		if ReplicatedStorage:GetAttribute("ZombiesPhase") ~= "over" then EndScreen.Hide() end
	end)
	-- THE CRATE AND THE UPGRADER at work: lids, floating guns, the slide.
	task.spawn(function()
		local ok, why = pcall(function()
			require(script.Parent:WaitForChild("Machines")).Start()
		end)
		if not ok then warn("[Zombies] the crate and upgrader won't be drawn: " .. tostring(why)) end
	end)
	-- THE CARD MACHINES: their screens, and the card coming out.
	task.spawn(function()
		local ok, why = pcall(function()
			require(script.Parent:WaitForChild("CardMachines")).Start(G)
		end)
		if not ok then warn("[Zombies] the card machines won't be drawn: " .. tostring(why)) end
	end)
	-- THE MINIMAP: the perk and card machines, and the guns on the walls.
	task.spawn(function()
		local ok, why = pcall(function()
			require(script.Parent:WaitForChild("MapMarks")).Start(G, PERK_COLOURS)
		end)
		if not ok then warn("[Zombies] nothing of its own on the minimap: " .. tostring(why)) end
	end)
	-- THE LOBBY: before a game starts, in place of the main menu.
	task.spawn(function()
		local ok, why = pcall(function()
			require(script.Parent:WaitForChild("Lobby")).Start(ctx)
		end)
		if not ok then warn("[Zombies] no lobby: " .. tostring(why)) end
	end)

	local gui = make("ScreenGui", plr:WaitForChild("PlayerGui"), {
		Name = "ZombiesHud", ResetOnSpawn = false, IgnoreGuiInset = true, DisplayOrder = 6, Enabled = false,
		ZIndexBehavior = Enum.ZIndexBehavior.Global,   -- (a smear goes under its label's own letters)
	})
	-- THE PARTS BOX, the shield, the grenades (CraftHud), and the d-pad (Pad).
	do
		local okCraft, whyCraft = pcall(function() require(script.Parent:WaitForChild("CraftHud")).Start(gui, G) end)
		local okPad, whyPad = pcall(function() require(script.Parent:WaitForChild("Pad")).Start(gui, G) end)
		if not okPad then warn("[Zombies] the d-pad did not start: " .. tostring(whyPad)) end
		-- The card you have just taken, and what it does.
		local okPop, whyPop = pcall(function() require(script.Parent:WaitForChild("CardPop")).Start(gui, G) end)
		if not okPop then warn("[Zombies] a card taken won't be shown: " .. tostring(whyPop)) end
		if not okCraft then warn("[Zombies] no parts box: " .. tostring(whyCraft)) end
	end

	-- ---- the round ----
	-- (What is in the corners hangs in front of you, as the engine's HUD does.)
	local corner, pile, middle = G.HudMount(gui, -0.85, 0.6), G.HudMount(gui, 0.6, 0.45), G.HudMount(gui, 0, 0.8)
	local round = label(corner, {
		AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 24, 1, -HUD_CLEAR), Size = UDim2.fromOffset(260, 110),
		Font = ROUND_FONT, TextSize = 104, TextColor3 = RED, TextXAlignment = Enum.TextXAlignment.Left,
		TextStrokeColor3 = DARK_RED, TextStrokeTransparency = 0.2,
	})
	-- THE TALLY: marks scratched in a row, the fifth struck through the other
	-- four, and five more beside them; the number from eleven on (painted
	-- figures, or without the HUD's pictures, letters).
	local tally = make("Frame", corner, {
		AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 24, 1, -HUD_CLEAR), Size = UDim2.fromOffset(260, 110),
		BackgroundTransparency = 1, Visible = false,
	})
	local TILT = { -3, 2, -1.5, 3.5 }
	local marks = {}      -- [1..10] = the mark
	local figures = {}    -- the number's, up to three
	local COUNTED = 10
	local painted = HudImages.Has()
	for n = 1, COUNTED do
		local i, x = (n - 1) % 5 + 1, n > 5 and 132 or 0
		local bar
		if painted then
			bar = make("ImageLabel", tally, {
				AnchorPoint = Vector2.new(0.5, 0.5), BackgroundTransparency = 1, Visible = false,
				Position = i < 5 and UDim2.new(0, x + 18 + (i - 1) * 25, 0.5, 0) or UDim2.new(0, x + 56, 0.5, 0),
				Size = i < 5 and UDim2.fromOffset(34, 106) or UDim2.fromOffset(142, 94),
			})
			HudImages.Put(bar, "mark" .. i, RED)
		else
			bar = make("Frame", tally, {
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = i < 5 and UDim2.new(0, x + 22 + (i - 1) * 24, 0.5, 4) or UDim2.new(0, x + 58, 0.5, 4),
				Size = i < 5 and UDim2.fromOffset(11, 84) or UDim2.fromOffset(11, 124),
				Rotation = i < 5 and TILT[i] or 62,
				BackgroundColor3 = RED, BorderSizePixel = 0, Visible = false,
			})
			make("UICorner", bar, { CornerRadius = UDim.new(0, 3) })
			make("UIStroke", bar, { Color = DARK_RED, Thickness = 2, Transparency = 0.2 })
		end
		marks[n] = bar
	end
	for i = 1, painted and 3 or 0 do
		figures[i] = make("ImageLabel", tally, {
			Position = UDim2.fromOffset((i - 1) * 50, 0), Size = UDim2.fromOffset(49, 110), BackgroundTransparency = 1, Visible = false,
		})
	end
	-- What is coloured of it: the property that holds its colour.
	local INK = painted and "ImageColor3" or "BackgroundColor3"
	local left = label(corner, {
		AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 30, 1, -HUD_CLEAR - 110), Size = UDim2.fromOffset(260, 22),
		TextSize = 20, TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = HudImages.Look.dim,
	})

	-- ---- points ----
	local pointsBox = make("Frame", pile, {
		AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, -20, 1, -HUD_CLEAR), Size = UDim2.fromOffset(150, 44),
		BackgroundTransparency = 1,
	})
	-- (In a splash of blood, as World at War's.)
	HudImages.Back(pointsBox, {
		AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, 24, 0.5, -4), Size = UDim2.fromOffset(206, 66), ImageTransparency = 0.12,
	}, HudImages.Look.blood, "blood")
	local points = label(pointsBox, {
		Size = UDim2.new(1, -4, 1, -8), TextSize = 40, TextColor3 = HudImages.Look.text, Text = "0",
		TextXAlignment = Enum.TextXAlignment.Right,
	})
	-- WHO YOU ARE: one of the four (the mode's Cast), beside your points.
	local whoAmI = label(pointsBox, {
		AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(0, -22, 0.5, 0), Size = UDim2.fromOffset(160, 24),
		TextSize = 24, TextXAlignment = Enum.TextXAlignment.Right,
	})
	local function paintWho()
		local name = plr:GetAttribute("ZombiesCharacter")
		local colour = plr:GetAttribute("ZombiesCharacterColour")
		whoAmI.Text = type(name) == "string" and name or ""
		whoAmI.TextColor3 = typeof(colour) == "Color3" and colour or Color3.new(1, 1, 1)
	end
	plr:GetAttributeChangedSignal("ZombiesCharacter"):Connect(paintWho)
	paintWho()
	local others = make("Frame", pile, {
		AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, -20, 1, -HUD_CLEAR - 52), Size = UDim2.fromOffset(300, 200),
		BackgroundTransparency = 1,
	})
	make("UIListLayout", others, {
		VerticalAlignment = Enum.VerticalAlignment.Bottom, HorizontalAlignment = Enum.HorizontalAlignment.Right,
		SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 2),
	})

	-- ---- perks ----
	-- (and after them, what the easter egg has you carrying: one row, under
	-- the chat)
	local perks = make("Frame", corner, {
		AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 30, 1, -HUD_CLEAR - 138), Size = UDim2.fromOffset(440, 40),
		BackgroundTransparency = 1,
	})
	make("UIListLayout", perks, {
		FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder,
	})

	-- ---- the middle ----
	local big = label(gui, {
		AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.3), Size = UDim2.new(0.8, 0, 0, 70),
		TextSize = 60, TextColor3 = RED, TextStrokeColor3 = Color3.new(0, 0, 0),
		TextTransparency = 1, TextStrokeTransparency = 1,
	})
	local small = label(gui, {
		AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0.3, 40), Size = UDim2.new(0.8, 0, 0, 26),
		TextSize = 24, TextTransparency = 1, TextStrokeTransparency = 1,
	})
	-- DOWN: how long until you bleed out (or Second Wind has you up).
	local downBox = make("Frame", gui, {
		AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0.62, 0), Size = UDim2.fromOffset(320, 48),
		BackgroundTransparency = 1, Visible = false,
	})
	local downText = label(downBox, {
		Size = UDim2.new(1, 0, 0, 26), TextSize = 24, TextColor3 = BAD, Text = "",
	})
	local downTrack = make("Frame", downBox, {
		Position = UDim2.fromOffset(0, 30), Size = UDim2.new(1, 0, 0, 8),
		BackgroundColor3 = Color3.new(0, 0, 0), BackgroundTransparency = 0.4, BorderSizePixel = 0,
	})
	local downFill = make("Frame", downTrack, {
		Size = UDim2.fromScale(1, 1), BackgroundColor3 = BAD, BorderSizePixel = 0,
	})
	local downUntil, downFor = 0, 1
	-- Being revived: who, since when, how long it takes, and what was left
	-- of the bleed-out (which waits meanwhile).
	local revive = { start = nil, len = 3, left = 0 }

	local refusal = label(gui, {
		AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0.5, 76), Size = UDim2.fromOffset(500, 24),
		TextSize = 22, TextColor3 = BAD, TextTransparency = 1, TextStrokeTransparency = 1,
	})

	-- ---- the easter egg ----
	local eggLine = label(gui, {
		AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0.16, 0), Size = UDim2.fromOffset(700, 24),   -- (under the medals)
		TextSize = 23, TextColor3 = GOLD, TextTransparency = 1, TextStrokeTransparency = 1,
	})
	local eggToken = 0
	local function eggSay(text, colour)
		if not text or text == "" then return end
		eggToken += 1
		local mine = eggToken
		eggLine.Text = text
		eggLine.TextColor3 = colour or GOLD
		eggLine.TextTransparency, eggLine.TextStrokeTransparency = 0, 0.5
		task.delay(4, function()
			if eggToken ~= mine then return end
			TweenService:Create(eggLine, TweenInfo.new(1), { TextTransparency = 1, TextStrokeTransparency = 1 }):Play()
		end)
	end
	-- ---- power-ups ----
	local POWERUP_COLOURS = {
		fullreload = Color3.fromRGB(90, 210, 100), onehit = Color3.fromRGB(230, 60, 60),
		doublepay = Color3.fromRGB(255, 205, 60), blast = Color3.fromRGB(255, 130, 40),
		boardsup = Color3.fromRGB(170, 120, 70), bargain = Color3.fromRGB(80, 175, 255),
	}
	local timers = make("Frame", middle, {
		AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -HUD_CLEAR - 10), Size = UDim2.fromOffset(600, 30),
		BackgroundTransparency = 1,
	})
	make("UIListLayout", timers, {
		FillDirection = Enum.FillDirection.Horizontal, HorizontalAlignment = Enum.HorizontalAlignment.Center,
		Padding = UDim.new(0, 10), SortOrder = Enum.SortOrder.LayoutOrder,
	})

	-- ---- the four, talking (the mode's Voice): subtitles ----
	-- Each line: who says it, in their colour, and what -- up while it takes
	-- to read, three at most (one, on a phone; the oldest goes). A line with a
	-- recording plays it from the one saying it (your own, in your ears).
	local subs = make("Frame", gui, {
		AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -HUD_CLEAR - 46),
		Size = UDim2.new(0.7, 0, 0, 140), BackgroundTransparency = 1,
	})
	make("UIListLayout", subs, {
		VerticalAlignment = Enum.VerticalAlignment.Bottom, HorizontalAlignment = Enum.HorizontalAlignment.Center,
		SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 4),
	})
	local subMost, subWide = 3, 720

	-- ON A PHONE (you play by touch): each where the plan of its screen has it
	-- (GlacierModules/TouchHud), and smaller: thumbs are over the bottom.
	-- Clear of the notch or Dynamic Island and the corners always.
	pcall(function() gui.ScreenInsets = Enum.ScreenInsets.DeviceSafeInsets end)
	local shrink = {}
	for _, inst in ipairs({ round, tally, left, perks, pointsBox, others, big, small, downBox, refusal, eggLine, timers, subs }) do
		shrink[inst] = make("UIScale", inst, { Scale = 1 })
	end
	local listLayout = others:FindFirstChildOfClass("UIListLayout")
	-- (The device in the corner, when its pictures are there: the points go beside its
	-- pouch, over the gun's name.)
	local device = require(ReplicatedStorage.GlacierModules:WaitForChild("DialImages")).Has() and require(script.Parent:WaitForChild("Dial")).device or nil
	local function relayout()
		local plan = TouchHud.Now()
		for _, scale in pairs(shrink) do scale.Scale = 1 end
		-- (Whose name it is goes where there is room for it.)
		whoAmI.Visible = plan == nil
		subMost, subWide = plan and 1 or 3, plan and math.floor(plan.say.w / plan.say.scale) or 720
		subs.Size = plan and UDim2.fromOffset(subWide, plan.say.h / plan.say.scale) or UDim2.new(0.7, 0, 0, 140)
		if plan then
			for inst, at in pairs({
				[left] = plan.third, [perks] = plan.second, [pointsBox] = plan.points, [others] = plan.beside, [downBox] = plan.low,
				[refusal] = plan.note, [eggLine] = plan.hint, [timers] = plan.timers, [subs] = plan.say, [small] = plan.news, [big] = plan.news,
			}) do
				TouchHud.Put(inst, shrink[inst], at)
			end
			-- (The words of a round over their second line; the count as high
			-- as a mode's own row there.)
			small.Position = UDim2.fromOffset(plan.news.middle, plan.news.y + 66 * plan.news.scale)
			local own = plan.own
			local s = own.h / 110
			for _, inst in ipairs({ round, tally }) do
				shrink[inst].Scale = s
				inst.AnchorPoint, inst.Position = Vector2.zero, UDim2.fromOffset(own.x, own.y)
			end
			if listLayout then listLayout.VerticalAlignment = Enum.VerticalAlignment.Top end
		else
			big.AnchorPoint, big.Position = Vector2.new(0.5, 0.5), UDim2.fromScale(0.5, 0.3)
			small.Position, downBox.Position = UDim2.new(0.5, 0, 0.3, 40), UDim2.new(0.5, 0, 0.62, 0)
			refusal.Position, eggLine.Position = UDim2.new(0.5, 0, 0.5, 76), UDim2.new(0.5, 0, 0.16, 0)
			subs.AnchorPoint, subs.Position = Vector2.new(0.5, 1), UDim2.new(0.5, 0, 1, -HUD_CLEAR - 46)
			round.AnchorPoint, round.Position = Vector2.new(0, 1), UDim2.new(0, 24, 1, -HUD_CLEAR)
			tally.AnchorPoint, tally.Position = Vector2.new(0, 1), UDim2.new(0, 24, 1, -HUD_CLEAR)
			left.AnchorPoint, left.Position = Vector2.new(0, 1), UDim2.new(0, 30, 1, -HUD_CLEAR - 110)
			perks.AnchorPoint, perks.Position = Vector2.new(0, 1), UDim2.new(0, 30, 1, -HUD_CLEAR - 138)
			pointsBox.AnchorPoint, pointsBox.Position = Vector2.new(1, 1), UDim2.new(1, -20, 1, -HUD_CLEAR)
			others.AnchorPoint, others.Position = Vector2.new(1, 1), UDim2.new(1, -20, 1, -HUD_CLEAR - 52)
			if listLayout then listLayout.VerticalAlignment = Enum.VerticalAlignment.Bottom end
			timers.AnchorPoint, timers.Position = Vector2.new(0.5, 1), UDim2.new(0.5, 0, 1, -HUD_CLEAR - 10)
			if device then
				local r = device.Room
				pointsBox.Position, others.Position = UDim2.new(1, -r.side, 1, -r.up), UDim2.new(1, -r.side, 1, -r.up - 52)
			end
		end
	end
	if device then device.Moved = relayout end
	relayout()
	TouchHud.Connect(relayout)

	local running = {}   -- [id] = { label, untilT }
	local function powerupTimer(id, name, seconds)
		local r = running[id]
		if not r then
			local l = label(timers, {
				Size = UDim2.fromOffset(150, 30), TextSize = 22, TextColor3 = POWERUP_COLOURS[id] or GOLD,
			})
			HudImages.Back(l, {
				AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.new(1, 24, 1, 14),
			}, Color3.new(0, 0, 0), "smear")
			r = { label = l, name = name }
			running[id] = r
		end
		r.untilT = GameClock.Now() + seconds   -- (game time: a pause holds them)
	end
	local function paintTimers()
		local now = GameClock.Now()
		for id, r in pairs(running) do
			local left = r.untilT - now
			if left <= 0 then
				r.label:Destroy()
				running[id] = nil
			else
				-- (One that waits for something, no clock on it: Haggle.)
				r.label.Text = left == math.huge and r.name or ("%s  %d"):format(r.name, math.ceil(left))
				r.label.TextTransparency = (left < 5 and math.floor(left * 4) % 2 == 0) and 0.6 or 0
			end
		end
	end
	local function clearTimers()
		for id, r in pairs(running) do
			r.label:Destroy()
			running[id] = nil
		end
	end
	-- Dropped ones turn, bob and rock where they lie (only here: the server
	-- set them down once), their light breathing, and blink when they are
	-- about to go. The same sums as the game mode's Powerups.Pose and
	-- Powerups.Breath (Dev Tools' preview uses those).
	-- Held strongly and let go of when the part goes: a weak key can be
	-- dropped while the part lives, and the place it is turning at would
	-- then be taken for where it lies.
	local seenPU = {}
	RunService.RenderStepped:Connect(function()
		local t = GameClock.Now()
		for part in pairs(seenPU) do
			if not part:IsDescendantOf(workspace) then seenPU[part] = nil end
		end
		for _, part in ipairs(CollectionService:GetTagged("ZombiesPowerup")) do
			if part:IsA("BasePart") and part:IsDescendantOf(workspace) then
				local r = seenPU[part]
				if not r then
					local p = part.Position
					local light = part:FindFirstChild("Glow")
					local halo = part:FindFirstChild("Halo")
					r = {
						base = part.CFrame,
						phase = (p.X * 0.37 + p.Z * 0.61) % (math.pi * 2),
						light = light and light:IsA("PointLight") and light or nil,
						bright = light and light:IsA("PointLight") and light.Brightness or 0,
						range = light and light:IsA("PointLight") and light.Range or 0,
						halo = halo and halo:FindFirstChild("Image"),
						aura = part:FindFirstChild("Aura"),
					}
					seenPU[part] = r
				end
				local ph = r.phase
				-- Drifting into play (the server's Glide): where it has got to.
				local base = r.base
				local to = part:GetAttribute("GlideTo")
				local from = part:GetAttribute("GlideFrom")
				if typeof(to) == "Vector3" and typeof(from) == "Vector3" then
					local time = math.max(tonumber(part:GetAttribute("GlideTime")) or 1, 0.1)
					local start = tonumber(part:GetAttribute("GlideStart")) or 0
					local a = math.clamp((GameClock.Shared() - start) / time, 0, 1)
					a = a * a * (3 - 2 * a)
					base = CFrame.new(from:Lerp(to, a))
				end
				part.CFrame = base * CFrame.new(0, math.sin(t * 2.2 + ph) * 0.35, 0)
					* CFrame.Angles(0, t * 1.8 + ph, 0)
					* CFrame.Angles(math.sin(t * 1.6 + ph) * 0.22, 0, math.cos(t * 1.3 + ph) * 0.22)
				local breath = 0.8 + 0.3 * math.sin(t * 4.2 + ph) + 0.1 * math.sin(t * 11.3 + ph * 2)
				local off = part:GetAttribute("Blink") == true and math.floor(t * 6) % 2 == 0
				part.LocalTransparencyModifier = off and 0.85 or 0
				if r.light then
					r.light.Enabled = not off
					r.light.Brightness = r.bright * breath
					r.light.Range = r.range * (0.92 + 0.08 * math.sin(t * 2.7 + ph))
				end
				if r.halo and r.halo:IsA("ImageLabel") then
					r.halo.ImageTransparency = off and 1 or math.clamp(0.75 - 0.3 * breath, 0, 1)
				end
				if r.aura and r.aura:IsA("ParticleEmitter") then r.aura.Enabled = not off end
			end
		end
	end)

	-- A soul: a wisp from where the zombie fell into what collects them.
	local function soul(from, to)
		if typeof(from) ~= "Vector3" or typeof(to) ~= "Vector3" then return end
		local wisp = Instance.new("Part")
		wisp.Name = "ZombieSoul"
		wisp.Shape = Enum.PartType.Ball
		wisp.Size = Vector3.new(0.6, 0.6, 0.6)
		wisp.Material = Enum.Material.Neon
		wisp.Color = Color3.fromRGB(150, 220, 255)
		wisp.Anchored, wisp.CanCollide, wisp.CanQuery, wisp.CanTouch, wisp.CastShadow = true, false, false, false, false
		wisp.Position = from + Vector3.new(0, 2.5, 0)
		local glow = Instance.new("PointLight")
		glow.Color, glow.Range, glow.Brightness = wisp.Color, 8, 2
		glow.Parent = wisp
		wisp.Parent = workspace
		local up = TweenService:Create(wisp, TweenInfo.new(0.35, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
			{ Position = from + Vector3.new(0, 5, 0) })
		up:Play()
		up.Completed:Connect(function()
			local fly = TweenService:Create(wisp, TweenInfo.new(0.7, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
				{ Position = to, Size = Vector3.new(0.2, 0.2, 0.2) })
			fly:Play()
			fly.Completed:Connect(function() wisp:Destroy() end)
		end)
		task.delay(3, function() if wisp.Parent then wisp:Destroy() end end)
	end

	local bigToken = 0
	local function announce(text, sub, colour)
		bigToken += 1
		local mine = bigToken
		big.Text = text
		big.TextColor3 = colour or RED
		small.Text = sub or ""
		big.TextTransparency, big.TextStrokeTransparency = 0, 0.2
		small.TextTransparency, small.TextStrokeTransparency = 0, 0.4
		task.delay(3.5, function()
			if bigToken ~= mine then return end
			TweenService:Create(big, TweenInfo.new(0.8), { TextTransparency = 1, TextStrokeTransparency = 1 }):Play()
			TweenService:Create(small, TweenInfo.new(0.8), { TextTransparency = 1, TextStrokeTransparency = 1 }):Play()
		end)
	end

	local refuseToken = 0
	local function refuse(text)
		refuseToken += 1
		local mine = refuseToken
		refusal.Text = text
		refusal.TextTransparency, refusal.TextStrokeTransparency = 0, 0.4
		task.delay(1.8, function()
			if refuseToken ~= mine then return end
			TweenService:Create(refusal, TweenInfo.new(0.5), { TextTransparency = 1, TextStrokeTransparency = 1 }):Play()
		end)
	end

	-- POINTS BURSTING OFF THE SCORE, as Call of Duty's do: each gain flies
	-- out to the left of the score it went to -- yours, and every
	-- teammate's -- in a little arc, swelling as it leaves and shrinking as
	-- it fades. The bigger the gain the bigger and brighter (a hundred and up
	-- glows); a spend drops away in red. `x`: where it starts, from the left
	-- of `host`.
	local POP_FONT = TEXT_FONT
	local pops = {}
	local function pop(host, n, x)
		n = math.floor(tonumber(n) or 0)
		if n == 0 or not (host and host.Parent) then return end
		local a = math.abs(n)
		local size = a >= 100 and 30 or (a >= 50 and 25 or (a >= 20 and 22 or 19))
		local l = label(host, {
			AnchorPoint = Vector2.new(1, 0.5), Size = UDim2.fromOffset(140, size + 8), TextSize = size,
			Font = POP_FONT, Text = (n > 0 and "+" or "") .. tostring(n), ZIndex = 5,
			TextXAlignment = Enum.TextXAlignment.Right,
			TextColor3 = n < 0 and BAD or (a >= 100 and Color3.fromRGB(255, 246, 180) or GOLD),
			TextStrokeColor3 = (n > 0 and a >= 100) and Color3.fromRGB(210, 90, 0) or Color3.new(0, 0, 0),
			TextStrokeTransparency = 0.15, Position = UDim2.new(0, x or -6, 0.5, 0),
		})
		local gain = n > 0
		table.insert(pops, {
			label = l, scale = make("UIScale", l, { Scale = 0.3 }), t0 = os.clock(),
			dur = a >= 100 and 1.15 or 0.95, x0 = x or -6,
			dx = -math.random(55, 105) * (a >= 100 and 1.25 or 1),
			dy = gain and math.random(-32, 16) or math.random(22, 40),
			arc = gain and -math.random(14, 30) or 4,
			spin = math.random(-10, 10),
		})
	end
	RunService.RenderStepped:Connect(function()
		local now = os.clock()
		for i = #pops, 1, -1 do
			local p = pops[i]
			local t = (now - p.t0) / p.dur
			if t >= 1 or not p.label.Parent then
				p.label:Destroy()
				table.remove(pops, i)
			else
				local e = 1 - (1 - t) ^ 2
				p.label.Position = UDim2.new(0, p.x0 + p.dx * e, 0.5, p.dy * e + p.arc * 4 * t * (1 - t))
				p.label.Rotation = p.spin * t
				p.scale.Scale = t < 0.12 and (0.3 + t / 0.12)
					or (t < 0.3 and (1.3 - 0.3 * (t - 0.12) / 0.18) or (1 - 0.15 * (t - 0.3) / 0.7))
				local fade = t < 0.5 and 0 or (t - 0.5) / 0.5
				p.label.TextTransparency = fade
				p.label.TextStrokeTransparency = 0.15 + 0.85 * fade
			end
		end
	end)

	-- ---- kept current ----
	local shownRound = -1
	local roundAnim = 0
	local function showRound(r)
		local marked = r >= 1 and r <= COUNTED
		tally.Visible = marked or painted
		round.Visible = not tally.Visible
		round.Text = (r > 0 and not marked) and tostring(r) or ""
		for i, bar in ipairs(marks) do bar.Visible = marked and i <= r end
		local digits = (r > COUNTED) and tostring(r) or ""
		for i, figure in ipairs(figures) do
			local d = digits:sub(i, i)
			figure.Visible = d ~= "" and HudImages.Put(figure, "digit" .. d)
		end
	end
	-- Every part of it, `fn(part, the property its colour is in)`.
	local function eachMark(fn)
		fn(round, "TextColor3")
		for _, bar in ipairs(marks) do fn(bar, INK) end
		for _, figure in ipairs(figures) do fn(figure, "ImageColor3") end
	end
	local function paintRound(colour)
		eachMark(function(part, ink) part[ink] = colour end)
	end
	local function settleRound(seconds, colour)
		local info = TweenInfo.new(seconds)
		eachMark(function(part, ink) TweenService:Create(part, info, { [ink] = colour }):Play() end)
	end
	-- A SPECIAL ROUND (the mode's Specials): the count in its colour while it
	-- lasts (ZombiesSpecialColour), red again after.
	local function roundColour()
		local c = ReplicatedStorage:GetAttribute("ZombiesSpecialColour")
		return typeof(c) == "Color3" and c or RED
	end
	-- THE FIRST ROUND: "Round" and its mark in the middle of the screen, big,
	-- then down to their corner.
	local intro = label(gui, {
		AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 0.42, -70), Size = UDim2.fromOffset(300, 60),
		TextSize = 54, TextColor3 = RED, TextStrokeTransparency = 1, TextTransparency = 1, Text = "Round",
	})
	local function openRound(colour)
		local plan = TouchHud.Now()
		local info = TweenInfo.new(1.4)
		local mark, scale = marks[1], shrink[tally]
		local size = scale.Scale
		intro.TextColor3, intro.TextTransparency, intro.TextStrokeTransparency = Color3.new(1, 1, 1), 1, 1
		-- (One mark is at the left of the tally: its place, not the tally's middle.)
		tally.AnchorPoint = Vector2.new(0.07, 0.5)
		tally.Position = UDim2.new(0.5, 0, 0.42, 0)
		scale.Scale = size * 1.35
		mark[INK] = Color3.new(1, 1, 1)
		TweenService:Create(intro, TweenInfo.new(0.7), { TextTransparency = 0, TextStrokeTransparency = 0.6 }):Play()
		TweenService:Create(intro, info, { TextColor3 = colour }):Play()
		TweenService:Create(mark, info, { [INK] = colour }):Play()
		task.wait(2.6)
		TweenService:Create(intro, TweenInfo.new(0.7), { TextTransparency = 1, TextStrokeTransparency = 1 }):Play()
		task.wait(0.5)
		-- Down to where relayout keeps it.
		local home = plan and UDim2.fromOffset(plan.own.x, plan.own.y + 55 * size) or UDim2.new(0, 24, 1, -HUD_CLEAR - 55 * size)
		local go = TweenInfo.new(1.1, Enum.EasingStyle.Quad, Enum.EasingDirection.InOut)
		TweenService:Create(tally, go, { Position = home + UDim2.fromOffset(0.07 * 260 * size, 0) }):Play()
		TweenService:Create(scale, go, { Scale = size }):Play()
		task.wait(1.15)
		relayout()
	end
	-- A NEW ROUND: the count blinks white a few times, then settles back to
	-- red. (Coming in mid-game, it is simply there.)
	local function pulseRound(r, quiet)
		roundAnim += 1
		local mine = roundAnim
		showRound(r)
		if quiet or r <= 0 then
			paintRound(roundColour())
			return
		end
		if r == 1 then
			task.spawn(openRound, roundColour())
			return
		end
		paintRound(Color3.new(1, 1, 1))
		local holder = tally.Visible and tally or round
		task.spawn(function()
			for _ = 1, 3 do
				holder.Visible = false
				task.wait(0.14)
				if roundAnim ~= mine then return end
				holder.Visible = true
				task.wait(0.2)
				if roundAnim ~= mine then return end
			end
			settleRound(1.6, roundColour())
		end)
	end
	-- A ROUND SURVIVED: the count goes white and back, three slow beats, till
	-- the next one starts.
	local function restRound()
		roundAnim += 1
		local mine = roundAnim
		task.spawn(function()
			for _ = 1, 3 do
				settleRound(0.7, Color3.new(1, 1, 1))
				task.wait(0.8)
				if roundAnim ~= mine then return end
				settleRound(0.7, roundColour())
				task.wait(0.8)
				if roundAnim ~= mine then return end
			end
		end)
	end
	ReplicatedStorage:GetAttributeChangedSignal("ZombiesSpecialColour"):Connect(function()
		settleRound(1.2, roundColour())
	end)
	-- ...and the world goes cold (ZombiesSpecialTint): a tint over the picture,
	-- strong as the round starts, settling to a chill while it lasts, gone after.
	local tintFx = nil
	local function setTint()
		local c = ReplicatedStorage:GetAttribute("ZombiesSpecialTint")
		if typeof(c) == "Color3" then
			if not (tintFx and tintFx.Parent) then
				tintFx = Instance.new("ColorCorrectionEffect")
				tintFx.Name = "ZombiesSpecialTint"
				tintFx.Parent = game:GetService("Lighting")
			end
			local fx = tintFx
			TweenService:Create(fx, TweenInfo.new(0.6), { TintColor = c, Saturation = -0.3, Brightness = 0.05 }):Play()
			task.delay(2.5, function()
				if tintFx ~= fx or not fx.Parent then return end
				TweenService:Create(fx, TweenInfo.new(3), {
					TintColor = Color3.new(1, 1, 1):Lerp(c, 0.45), Saturation = -0.12, Brightness = 0,
				}):Play()
			end)
		elseif tintFx then
			local fx = tintFx
			tintFx = nil
			local tween = TweenService:Create(fx, TweenInfo.new(2), { TintColor = Color3.new(1, 1, 1), Saturation = 0, Brightness = 0 })
			tween.Completed:Connect(function() fx:Destroy() end)
			tween:Play()
		end
	end
	ReplicatedStorage:GetAttributeChangedSignal("ZombiesSpecialTint"):Connect(setTint)
	task.defer(setTint)

	-- The icons Loot gives them (ZombiesIcons: "perk:ironhide=123;item:Fuse=456").
	local function icons()
		local out = { perk = {}, item = {} }
		local raw = ReplicatedStorage:GetAttribute("ZombiesIcons")
		if type(raw) == "string" then
			for kind, name, id in string.gmatch(raw, "(%a+):([^=;]+)=(%d+)") do
				if out[kind] then out[kind][string.lower(name)] = "rbxassetid://" .. id end
			end
		end
		return out
	end

	-- A tile: the icon, else the name's initials on its colour. A perk's
	-- (`gem`) is its icon as cut -- the pack's are crystal gems, see-through
	-- round the edge -- or a round badge; anything else a rounded square.
	local function tile(order, name, colour, image, stroke, gem)
		local t = make("Frame", perks, {
			Size = UDim2.fromOffset(34, 34), BackgroundColor3 = colour, BackgroundTransparency = image and 1 or 0,
			BorderSizePixel = 0, LayoutOrder = order, Name = name,
		})
		make("UICorner", t, { CornerRadius = gem and UDim.new(0.5, 0) or UDim.new(0, 6) })
		make("UIStroke", t, { Color = stroke or Color3.new(1, 1, 1), Thickness = 1.5, Transparency = image and 1 or 0.3 })
		if image then
			local pic = make("ImageLabel", t, { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Image = image, ScaleType = Enum.ScaleType.Fit })
			if not gem then make("UICorner", pic, { CornerRadius = UDim.new(0, 6) }) end
		else
			local initials = ""
			for word in string.gmatch(name, "%a+") do initials = initials .. string.sub(word, 1, 1) end
			label(t, { Size = UDim2.fromScale(1, 1), Text = string.upper(string.sub(initials, 1, 3)), TextSize = 16 })
		end
		return t
	end

	local function paintPerks()
		for _, c in ipairs(perks:GetChildren()) do
			if c:IsA("Frame") then c:Destroy() end
		end
		local names = perkNames()
		local got = icons()
		local i = 0
		local raw = plr:GetAttribute("ZombiePerks")
		if type(raw) == "string" then
			for id in string.gmatch(raw, "[^,]+") do
				i += 1
				tile(i, names[id] or id, PERK_COLOURS[id] or Color3.fromRGB(120, 120, 120), got.perk[string.lower(id)], nil, true)
			end
		end
		-- What the easter egg has you carrying, after a gap, edged in gold.
		local item = plr:GetAttribute("ZombieEggItem")
		if type(item) == "string" and item ~= "" then
			if i > 0 then
				make("Frame", perks, { Size = UDim2.fromOffset(8, 34), BackgroundTransparency = 1, LayoutOrder = 50 })
			end
			tile(51, item, Color3.fromRGB(70, 56, 20), got.item[string.lower(item)], GOLD)
		end
	end

	-- EVERYONE ELSE'S POINTS, a row each over yours -- players in their
	-- colour (the one over their heads), the crew (ZombiesBot:
	-- "name|points|state|rrggbb") with its tag in Glacier's blue and the name
	-- in its own; red while they are down, grey while they are out. Rows are
	-- kept, so a gain bursts off the row it went to.
	local rows = {}   -- [key] = { frame, bar, name, pts, n }
	local ROW_W, PTS_W, GAP = 280, 64, 10
	local TAG_HEX = "#8fdcff"
	local function hexOf(c)
		return ("#%02x%02x%02x"):format(math.floor(c.R * 255 + 0.5), math.floor(c.G * 255 + 0.5), math.floor(c.B * 255 + 0.5))
	end
	local function esc(t)
		return (tostring(t):gsub("&", "&amp;"):gsub("<", "&lt;"):gsub(">", "&gt;"))
	end
	local function rowFor(key)
		local r = rows[key]
		if r and r.frame.Parent then return r end
		local frame = make("Frame", others, { Size = UDim2.fromOffset(ROW_W, 22), BackgroundTransparency = 1, Name = key })
		r = {
			frame = frame,
			bar = HudImages.Back(frame, {
				AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, 14, 0.5, 0), Size = UDim2.fromOffset(110, 32), ImageTransparency = 0.45,
			}, HudImages.Look.blood, "blood"),
			pts = label(frame, {
				AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -8, 0, 0), Size = UDim2.new(0, PTS_W, 1, 0),
				TextSize = 22, TextXAlignment = Enum.TextXAlignment.Right,
			}),
			name = label(frame, {
				AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -8 - PTS_W - GAP, 0, 0),
				Size = UDim2.new(0, ROW_W - PTS_W - GAP - 12, 1, 0), TextSize = 19, RichText = true,
				TextXAlignment = Enum.TextXAlignment.Right, TextTruncate = Enum.TextTruncate.AtEnd,
			}),
			emblem = Emblems.Make(frame, nil, 22, { AnchorPoint = Vector2.new(1, 0) }),
		}
		rows[key] = r
		return r
	end
	local function setRow(key, order, nameRich, colour, n, down, out, mark)
		local r = rowFor(key)
		r.frame.LayoutOrder = order
		r.name.Text = nameRich .. (down and '  <font color="#ff5a50">DOWN</font>' or "")
		r.name.TextColor3 = down and BAD or (out and Color3.fromRGB(140, 130, 120) or colour)
		r.pts.Text = tostring(n)
		r.pts.TextColor3 = out and Color3.fromRGB(140, 130, 120) or colour
		-- Their emblem, off the left of their name.
		local key_ = Emblems.Key(mark)
		if r.mark ~= key_ then
			r.mark = key_
			Emblems.Set(r.emblem, mark)
			r.name.Size = UDim2.new(0, ROW_W - PTS_W - GAP - (mark and 38 or 12), 1, 0)
		end
		local x = ROW_W - 8 - PTS_W - GAP - math.min(r.name.TextBounds.X, r.name.Size.X.Offset) - 4
		r.emblem.Position = UDim2.fromOffset(x, 0)
		if mark then x -= 24 end
		-- A gain or a spend since it was last drawn: to the left of that.
		if r.n ~= nil and n ~= r.n then
			x -= 2
			pop(r.frame, n - r.n, x)
		end
		r.n = n
	end
	local function paintOthers()
		local seen = {}
		local order = 0
		-- Players, in the order they are in the game (their colours too).
		local i = 0
		for _, p in ipairs(Players:GetPlayers()) do
			local n = p:GetAttribute("ZombiePoints")
			if type(n) == "number" then
				i += 1
				if p ~= plr then
					order += 1
					local key = "p" .. p.UserId
					seen[key] = true
					local colour = NAME_COLOURS[(i - 1) % #NAME_COLOURS + 1]
					-- As one of the four (Cast): their name in their colour, the player's after it.
					local who, whoColour = p:GetAttribute("ZombiesCharacter"), p:GetAttribute("ZombiesCharacterColour")
					local mark = Emblems.MarkOf(p)
					local called = esc(Emblems.Name(p.DisplayName, mark))
					local rich = called
					if type(who) == "string" and who ~= "" then
						if typeof(whoColour) == "Color3" then colour = whoColour end
						rich = ('%s <font size="16" color="#bdb5a5">%s</font>'):format(esc(who), called)
					end
					setRow(key, order, rich, colour, n, p:GetAttribute("Downed") == true, false, mark)
				end
			end
		end
		-- The crew.
		local raw = ReplicatedStorage:GetAttribute("ZombiesBot")
		if type(raw) == "string" then
			for entry in string.gmatch(raw, "[^;]+") do
				local name, n, state, hex = string.match(entry, "^(.-)|(%d+)|(%a*)|?(%x*)$")
				if name then
					order += 1
					local key = "c" .. name
					seen[key] = true
					local colour = NAME_BOT
					if #hex == 6 then
						colour = Color3.fromRGB(tonumber(hex:sub(1, 2), 16), tonumber(hex:sub(3, 4), 16), tonumber(hex:sub(5, 6), 16))
					end
					local tag, rest = string.match(name, "^(%[[^%]]+%])%s+(.+)$")
					local rich = tag and ('<font color="%s">%s</font> <font color="%s">%s</font>'):format(
						TAG_HEX, esc(tag), hexOf(colour), esc(rest)) or esc(name)
					if state == "down" or state == "out" then rich = esc(name) end
					setRow(key, order, rich, colour, tonumber(n) or 0, state == "down", state == "out")
				end
			end
		end
		for key, r in pairs(rows) do
			if not seen[key] then
				r.frame:Destroy()
				rows[key] = nil
			end
		end
	end
	-- What one of the four says (subs, above).
	local subOrder = 0
	local voiceDuck = nil   -- the engine's Sounds.Duck, found the first time a line plays
	local function subtitle(speaker, name, hex, text, soundId, len)
		subOrder += 1
		local shown = {}
		for _, child in ipairs(subs:GetChildren()) do
			if child:IsA("TextLabel") then table.insert(shown, child) end
		end
		table.sort(shown, function(x, y) return x.LayoutOrder < y.LayoutOrder end)
		while #shown >= subMost do table.remove(shown, 1):Destroy() end
		local line = label(subs, {
			AutomaticSize = Enum.AutomaticSize.XY, Size = UDim2.fromOffset(0, 0), TextSize = 22,
			RichText = true, TextWrapped = true, LayoutOrder = subOrder,
			BackgroundColor3 = Color3.new(0, 0, 0), BackgroundTransparency = 0.5,
			Text = ('<font color="#%s"><b>%s:</b></font> %s'):format(
				tostring(hex or "ffffff"), esc(name or "?"), esc(text or "")),
		})
		make("UISizeConstraint", line, { MaxSize = Vector2.new(subWide, 200) })
		make("UIPadding", line, {
			PaddingLeft = UDim.new(0, 8), PaddingRight = UDim.new(0, 8), PaddingTop = UDim.new(0, 3), PaddingBottom = UDim.new(0, 3),
		})
		make("UICorner", line, { CornerRadius = UDim.new(0, 4) })
		GameClock.Delay(math.clamp(tonumber(len) or 3, 1.5, 9), function()
			if not line.Parent then return end
			local fade = TweenInfo.new(0.4)
			TweenService:Create(line, fade, { TextTransparency = 1, TextStrokeTransparency = 1, BackgroundTransparency = 1 }):Play()
			task.delay(0.45, function() line:Destroy() end)
		end)
		-- Its recording, once it has one (Lines: { text, sound }).
		-- (A long id as a number: written out whole, never as 1.2e+14.)
		local id = (type(soundId) == "number" and soundId > 0 and soundId == math.floor(soundId))
			and string.format("%d", soundId) or (soundId and tostring(soundId):match("(%d+)"))
		-- At the voices' volume (Settings > Audio > Voices: snd_voices), well
		-- over the rest: a line is meant to be heard.
		local voice = Config.cl_soundsEnabled == false and 0
			or (tonumber(Config.volume) or 1) * (tonumber(Config.snd_voices) or 1)
		if id and voice > 0 then
			local s = Instance.new("Sound")
			s.SoundId = "rbxassetid://" .. id
			-- From the speaker: a teammate's body, or a soldier who is one of
			-- the four (its own model); your own lines in your ears.
			local root = nil
			if typeof(speaker) == "Instance" and speaker:IsA("Player") and speaker ~= plr then
				local body = workspace:FindFirstChild(speaker.UserId .. "RawBody")
				root = body and body:FindFirstChild("Puppet") and body.Puppet.PrimaryPart
			elseif typeof(speaker) == "Instance" and speaker:IsA("Model") and speaker.Parent then
				root = speaker.PrimaryPart or speaker:FindFirstChild("Head")
			end
			if root then
				-- Full up to 24 studs, falling away gently to nothing at 160:
				-- a teammate across the room is still plain to hear.
				s.Volume = math.clamp(2.2 * voice, 0, 10)
				s.RollOffMode = Enum.RollOffMode.InverseTapered
				s.RollOffMinDistance = 24
				s.RollOffMaxDistance = 160
				s.Parent = root
				s:Play()
			else
				-- (Straight under workspace: heard everywhere, and slowed with
				-- the rest of the world in slow motion.)
				s.Volume = math.clamp(2.6 * voice, 0, 10)
				s.Parent = workspace
				s:Play()
			end
			-- THE REST DIPS while it plays (the engine's Sounds.Duck; Settings >
			-- Audio > Quieter under voices, snd_voice_ducking, to snd_voice_duck):
			-- yours, or one said near you.
			local duck = math.clamp(tonumber(Config.snd_voice_duck) or 0.5, 0, 1)
			local cam = workspace.CurrentCamera
			local near = not root or (cam and (cam.CFrame.Position - root.Position).Magnitude < 70)
			if near and Config.snd_voice_ducking ~= false and duck < 0.999 then
				voiceDuck = voiceDuck or (function()
					local okF, folder = pcall(function() return G.ClientFolder and G.ClientFolder() end)
					local mod = okF and folder and folder:FindFirstChild("Sounds")
					local okS, Sounds = pcall(function() return mod and require(mod) end)
					return (okS and type(Sounds) == "table" and Sounds.Duck) or function() end
				end)()
				pcall(voiceDuck, duck, math.max(tonumber(len) or 2, 1))
				-- As long as the recording really is, once it's loaded.
				task.spawn(function()
					local t0 = os.clock()
					while not s.IsLoaded and os.clock() - t0 < 3 do task.wait(0.1) end
					if s.IsLoaded and s.TimeLength > 0 then pcall(voiceDuck, duck, s.TimeLength + 0.3) end
				end)
			end
			task.delay(20, function() s:Destroy() end)
		end
	end

	-- At once on a change, so each gain bursts off as it comes.
	local function watchPlayer(p)
		if p == plr then return end
		p:GetAttributeChangedSignal("ZombiePoints"):Connect(paintOthers)
		p:GetAttributeChangedSignal("Downed"):Connect(paintOthers)
		for _, key in ipairs({ "Rank", "Prestige", "ClanTag" }) do p:GetAttributeChangedSignal(key):Connect(paintOthers) end
	end
	for _, p in ipairs(Players:GetPlayers()) do watchPlayer(p) end
	Players.PlayerAdded:Connect(watchPlayer)
	ReplicatedStorage:GetAttributeChangedSignal("ZombiesBot"):Connect(paintOthers)

	-- ---- names over heads ----
	local nameFolder = Instance.new("Folder")
	nameFolder.Name = "ZombiesNames"
	nameFolder.Parent = plr:WaitForChild("PlayerGui")
	local nameTags = {}   -- [body model] = { gui, label }

	local function tagFor(model)
		local tag = nameTags[model]
		if tag and tag.gui.Parent then return tag end
		local bb = Instance.new("BillboardGui")
		bb.Name = "Name"
		bb.Size = UDim2.fromOffset(220, 24)
		bb.StudsOffset = Vector3.new(0, 1.9, 0)
		bb.AlwaysOnTop = true
		bb.LightInfluence = 0
		bb.MaxDistance = 160
		bb.ResetOnSpawn = false
		-- (The emblem and the name side by side, together in the middle.)
		local holder = Instance.new("Frame")
		holder.BackgroundTransparency, holder.Size = 1, UDim2.fromScale(1, 1)
		local side = Instance.new("UIListLayout")
		side.FillDirection, side.HorizontalAlignment, side.VerticalAlignment = Enum.FillDirection.Horizontal, Enum.HorizontalAlignment.Center, Enum.VerticalAlignment.Center
		side.SortOrder, side.Padding = Enum.SortOrder.LayoutOrder, UDim.new(0, 3)
		side.Parent = holder
		holder.Parent = bb
		local emblem = Emblems.Make(holder, nil, 24, { LayoutOrder = 1 })
		local l = label(holder, {
			Size = UDim2.fromScale(0, 1), AutomaticSize = Enum.AutomaticSize.X, TextSize = 21, Font = TEXT_FONT,
			TextStrokeTransparency = 0.35, LayoutOrder = 2,
		})
		l.RichText = true
		bb.Parent = nameFolder
		tag = { gui = bb, label = l, emblem = emblem, friend = FriendMark.Make(holder, { LayoutOrder = 3 }) }
		nameTags[model] = tag
		return tag
	end

	-- A crew tag in front ("[GLCR] Voss") in Glacier's blue, the name in
	-- its own colour (down: all of it red).
	local TAG_COLOUR = "#8fdcff"
	local function rich(text)
		return (tostring(text):gsub("&", "&amp;"):gsub("<", "&lt;"):gsub(">", "&gt;"))
	end
	local function show(model, text, colour, seen, down, mark, friend)
		local head = model:FindFirstChild("Head")
		if not head then return end
		local tag = tagFor(model)
		tag.gui.Adornee = head
		if tag.mark ~= Emblems.Key(mark) then
			tag.mark = Emblems.Key(mark)
			Emblems.Set(tag.emblem, mark)
		end
		text = Emblems.Name(text, mark)
		local crewTag, rest = string.match(tostring(text), "^(%[[^%]]+%])%s+(.+)$")
		if crewTag and not down then
			tag.label.Text = ('<font color="%s">%s</font> %s'):format(TAG_COLOUR, rich(crewTag), rich(rest))
		else
			tag.label.Text = rich(text)
		end
		tag.label.TextColor3 = colour
		tag.friend.Visible = friend == true
		tag.gui.Enabled = true
		seen[model] = true
	end

	local function paintNames(on)
		local seen = {}
		if on then
			-- Players: a colour each, in the order they are in the game.
			local others = {}
			for _, p in ipairs(Players:GetPlayers()) do
				if type(p:GetAttribute("ZombiePoints")) == "number" then table.insert(others, p) end
			end
			for i, p in ipairs(others) do
				if p ~= plr then
					local body = workspace:FindFirstChild(p.UserId .. "RawBody")
					local puppet = body and body:FindFirstChild("Puppet")
					if puppet and puppet:GetAttribute("Dead") ~= true then
						local down = p:GetAttribute("Downed") == true or puppet:GetAttribute("Downed") == true
						show(puppet, p.DisplayName, down and NAME_DOWN or NAME_COLOURS[(i - 1) % #NAME_COLOURS + 1], seen, down, Emblems.MarkOf(p), FriendMark.Is(p))
					end
				end
			end
			-- The crew, by kind, each with the name the server gave it.
			local npcs = workspace:FindFirstChild("NPCs")
			if npcs then
				for _, body in ipairs(npcs:GetChildren()) do
					local puppet = body:FindFirstChild("Puppet")
					local name = puppet and puppet:GetAttribute("ZombiesName")
					if puppet and type(name) == "string" and puppet:GetAttribute("NPC") == BOT_KIND
						and puppet:GetAttribute("Dead") ~= true then
						local down = puppet:GetAttribute("Downed") == true
						local own = puppet:GetAttribute("ZombiesNameColor")
						show(puppet, name, down and NAME_DOWN or (typeof(own) == "Color3" and own or NAME_BOT), seen, down)
					end
				end
			end
		end
		for model, tag in pairs(nameTags) do
			if not seen[model] then
				if model.Parent and on then
					tag.gui.Enabled = false
				else
					tag.gui:Destroy()
					nameTags[model] = nil
				end
			end
		end
	end

	local slow = 0
	local nameAt = 0
	RunService.RenderStepped:Connect(function(dt)
		local on = ReplicatedStorage:GetAttribute("ZombiesActive") == true
		local phase0 = ReplicatedStorage:GetAttribute("ZombiesPhase")
		-- Not over the lobby: nothing to show until the game starts. Nor under
		-- SELECT A CLASS.
		gui.Enabled = on and phase0 ~= "lobby" and phase0 ~= "loading" and not G.ClassesOpen()
		nameAt += dt
		if nameAt > 0.2 then
			nameAt = 0
			paintNames(on and not G.EspNames)
		end
		if not on then return end
		local r = tonumber(ReplicatedStorage:GetAttribute("ZombiesRound")) or 0
		if r ~= shownRound then
			local first = shownRound < 0
			shownRound = r
			pulseRound(r, first)
		end
		local phase = ReplicatedStorage:GetAttribute("ZombiesPhase")
		local n = tonumber(ReplicatedStorage:GetAttribute("ZombiesLeft")) or 0
		if phase == "round" then
			left.Text = ("%d left"):format(n)
		elseif phase == "break" then
			left.Text = "next round coming"
		elseif phase == "waiting" then
			left.Text = "waiting for players"
		else
			left.Text = ""
		end
		points.Text = tostring(tonumber(plr:GetAttribute("ZombiePoints")) or 0)
		paintTimers()
		if downBox.Visible then
			if revive.start then
				-- Filling up, green: the revive under way.
				downFill.Size = UDim2.fromScale(math.clamp((GameClock.Now() - revive.start) / revive.len, 0, 1), 1)
			else
				local leftFor = math.max(downUntil - GameClock.Now(), 0)
				downFill.Size = UDim2.fromScale(leftFor / downFor, 1)
				if plr:GetAttribute("Downed") ~= true and leftFor < downFor - 0.5 then downBox.Visible = false end
			end
		end
		slow += dt
		if slow > 0.5 then
			slow = 0
			paintOthers()
		end
	end)
	plr:GetAttributeChangedSignal("ZombiePerks"):Connect(paintPerks)
	plr:GetAttributeChangedSignal("ZombieEggItem"):Connect(paintPerks)
	ReplicatedStorage:GetAttributeChangedSignal("ZombiesIcons"):Connect(paintPerks)
	paintPerks()

	-- ---- what the server says ----
	task.spawn(function()
		local remote = (ReplicatedStorage:FindFirstChild("GlacierRemotes") or ReplicatedStorage):WaitForChild("ZombiesEvent", math.huge)
		remote.OnClientEvent:Connect(function(what, a, b, c, d, e, f)
			if what == "voice" then
				-- One of the four says something (the mode's Voice): a, the
				-- player; b, their character; c, its colour; d, the line; e, its
				-- recording; f, how long it's up.
				subtitle(a, b, c, d, e, f)
			elseif what == "points" then
				pop(pointsBox, tonumber(a) or 0, -8)
			elseif what == "round" then
				-- A special round says what it is (b: its name), in its colour.
				if b then
					announce(tostring(b), ("Round %d"):format(tonumber(a) or 0), roundColour())
				end
				cue(CUE.round)
			elseif what == "roundover" then
				restRound()
				cue(CUE.roundover)
			elseif what == "power" then
				announce("The power is on", a and ("thrown by " .. tostring(a)) or nil, GOLD)
				cue(CUE.power)
			elseif what == "perk" then
				announce(tostring(b or a), "perk", PERK_COLOURS[a] or GOLD)
				cue(CUE.perk)
			elseif what == "bought" then
				small.Text = ""
			elseif what == "deny" then
				refuse(tostring(a))
			elseif what == "downed" then
				-- Down, not out: a teammate can get you up (Second Wind: yourself).
				require(script.Parent.CardPop).Hide()
				downFor = math.max(tonumber(a) or 30, 0.5)
				downUntil = GameClock.Now() + downFor
				downText.Text = b and "Second Wind..." or "You're down -- hold on"
				downText.TextColor3 = BAD
				downFill.BackgroundColor3 = b and GOOD or BAD
				revive.start = nil
				downBox.Visible = true
			elseif what == "reviving" then
				-- Someone is getting you up: the bleed-out waits.
				revive.left = math.max(downUntil - GameClock.Now(), 0)
				revive.len = math.max(tonumber(b) or 3, 0.2)
				revive.start = GameClock.Now() - math.clamp(tonumber(c) or 0, 0, revive.len)
				downText.Text = ("%s is reviving you"):format(tostring(a or "Someone"))
				downText.TextColor3 = GOOD
				downFill.BackgroundColor3 = GOOD
				downBox.Visible = true
			elseif what == "revive_stop" then
				-- They stopped: the bleed-out goes on from where it was.
				revive.start = nil
				downUntil = GameClock.Now() + math.max(tonumber(a) or revive.left, 0)
				downText.Text = "You're down -- hold on"
				downText.TextColor3 = BAD
				downFill.BackgroundColor3 = BAD
			elseif what == "revived" then
				revive.start = nil
				downBox.Visible = false
				announce("Back up", a and ("thanks to " .. tostring(a)) or nil, GOOD)
			elseif what == "shield_hit" then
				-- Your shield took a blow (Shield).
				require(script.Parent:WaitForChild("CraftHud")).ShieldHit(a)
			elseif what == "craft" then
				-- A part found, or something built (Craft).
				require(script.Parent:WaitForChild("CraftHud")).Event(a, b, c, d, announce)
			elseif what == "song" then
				-- The hidden song: every one of the map's song eggs found.
				require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("MenuMusic")).Song(tostring(a))
			elseif what == "song_stop" then
				require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("MenuMusic")).Stop("song")
			elseif what == "link" then
				-- A teleporter's link under way (Teleporter): to the mainframe
				-- in time. (It counts over the mainframe as well.)
				powerupTimer("link", "LINK THE TELEPORTER", tonumber(a) or 30)
				local r = running.link
				if r then
					r.label.Size = UDim2.fromOffset(260, 30)
					r.label.TextColor3 = Color3.fromRGB(110, 190, 255)
				end
			elseif what == "link_end" then
				local r = running.link
				if r then
					r.label:Destroy()
					running.link = nil
				end
				if a == "linked" then
					announce("Teleporter linked", "Hold use on the pad to go", Color3.fromRGB(110, 190, 255))
				end
			elseif what == "cutscene" then
				-- A teleport (Teleporter): the camera cut away for a moment.
				if typeof(a) == "CFrame" then pcall(G.Cutscene, a, tonumber(b) or 2.5, { flash = true }) end
			elseif what == "double" then
				-- Second Wind: up as your double; your body is down back there.
				announce("Second Wind", "Get back to your body and revive yourself", Color3.fromRGB(110, 190, 255))
				powerupTimer("secondwind", "REVIVE YOURSELF", tonumber(a) or 45)
				local r = running.secondwind
				if r then
					r.label.Size = UDim2.fromOffset(220, 30)
					r.label.TextColor3 = Color3.fromRGB(110, 190, 255)
				end
			elseif what == "double_end" then
				local r = running.secondwind
				if r then
					r.label:Destroy()
					running.secondwind = nil
				end
				if b == "back" then
					announce("Back in your body", a and ("thanks to " .. tostring(a)) or nil, GOOD)
				end
			elseif what == "down" then
				downBox.Visible = false
				announce("You're out", ("back when round %d starts"):format(tonumber(a) or 0), BAD)
			elseif what == "over" then
				downBox.Visible = false
				EndScreen.Show(tonumber(a) or 0, b)
				cue(CUE.over)
			elseif what == "powerup" then
				-- (id, name, seconds for a timed one, who took it)
				announce(tostring(b or a), d and ("taken by " .. tostring(d)) or nil, POWERUP_COLOURS[a] or GOLD)
				cue("power_up")
				if tonumber(c) then powerupTimer(a, tostring(b or a), tonumber(c)) end
			elseif what == "powerup_clear" then
				clearTimers()
			elseif what == "card" then
				-- A card has burnt (Cards): a, which; b, seconds, for one that
				-- lasts; c, who burnt an Exotic (that is everyone's).
				local card, colour = Cards.Get(a), CardImages.Colour(a)
				if card then
					require(script.Parent.Pad).Burning(a, tonumber(b))
					if c then announce(card.name, "burnt by " .. tostring(c), colour) end
					local waits = a == "Haggle"
					if tonumber(b) or waits then
						powerupTimer("card_" .. a, waits and "NEXT BUY HALF PRICE" or string.upper(card.name), waits and math.huge or tonumber(b))
						local r = running["card_" .. a]
						r.label.TextColor3 = colour
						r.label.Size = UDim2.fromOffset(math.max(150, #r.name * 11 + 44), 30)
					end
				end
			elseif what == "card_got" then
				-- Out of the machine and in your hand: what it is.
				require(script.Parent.CardPop).Show(a)
			elseif what == "card_end" then
				-- One is over (a), or all of them.
				require(script.Parent.Pad).Over(a)
				for id, r in pairs(running) do
					if a and id == "card_" .. a or not a and string.sub(id, 1, 5) == "card_" then
						r.label:Destroy()
						running[id] = nil
					end
				end
			elseif what == "exotic" then
				-- A mission done: an Exotic of your own.
				local card = Cards.Get(a)
				if card then
					announce(card.name, "Exotic card earned: yours for good", CardImages.Colour(a))
					cue(CUE.perk)
				end
			elseif what == "cards" then
				-- What the game was worth in cards, on its end screen.
				EndScreen.Cards(a)
			elseif what == "crate_moved" then
				eggSay("The Mystery Crate has moved on", Color3.fromRGB(120, 200, 255))
			elseif what == "egg" then
				-- The easter egg (Gamemodes/Zombies/Quest): a, b as each says.
				if a == "part" then
					eggSay(b)
				elseif a == "step" then
					local done, total = tonumber(b), tonumber(c)
					eggSay(done and total and ("Something has changed  (%d / %d)"):format(done, total) or "Something has changed")
				elseif a == "wrong" then
					eggSay("Nothing. Start again.", BAD)
				elseif a == "soul" then
					soul(b, c)
				elseif a == "done" then
					announce("Easter egg complete", b or "Something waits for you", GOLD)
					cue(CUE.power)
					UiSound.Play("victory")
				end
			elseif what == "note" then
				refusal.TextColor3 = Color3.fromRGB(230, 230, 230)
				refuse(tostring(a))
				task.delay(2, function() refusal.TextColor3 = BAD end)
			end
		end)
	end)
end

return Client
