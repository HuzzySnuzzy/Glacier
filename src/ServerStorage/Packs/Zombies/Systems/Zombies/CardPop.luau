-- ModuleScript: Zombies/CardPop -- the card you have just taken out of a card
-- machine, up on the screen for a few seconds: its picture turned over, its
-- name, how rare it is, what it does, how long it lasts and what burns it.
--
-- Low in the middle, under the crosshair and what +use says, and nothing waits
-- for it: it goes by itself, or at once when the card is burnt.
--
--   CardPop.Start(gui, G)   the Zombies HUD's ScreenGui, and Glacier
--   CardPop.Show(id)        (the server's "card_got")
--   CardPop.Hide()

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Modules = ReplicatedStorage:WaitForChild("GlacierModules")
local ButtonIcons = require(Modules:WaitForChild("ButtonIcons"))
local CardImages = require(Modules:WaitForChild("CardImages"))
local Cards = require(Modules:WaitForChild("Cards"))
local HudFont = require(Modules:WaitForChild("HudFont"))
local HudImages = require(Modules:WaitForChild("HudImages"))
local TouchHud = require(Modules:WaitForChild("TouchHud"))

local CardPop = {}

CardPop.STAYS = 6          -- seconds it is up
local plr = Players.LocalPlayer
local LOOK = HudImages.Look
local CARD_H = 168
local CARD_W = math.floor(CARD_H * CardImages.W / CardImages.H + 0.5)
local W, H = 520, 150
local LEFT = CARD_W + 24   -- where the words begin

local root, scale, card, words
local ink = {}             -- { what, the property that fades it, that when it is up }
local token = 0
local showing = nil        -- the card that is up

local function text(name, y, high, props)
	local l = Instance.new("TextLabel")
	l.Name, l.BackgroundTransparency, l.Font = name, 1, LOOK.font
	l.Position, l.Size = UDim2.fromOffset(LEFT, y), UDim2.fromOffset(W - LEFT - 16, high)
	l.TextXAlignment, l.TextColor3, l.ZIndex = Enum.TextXAlignment.Left, LOOK.text, 3
	l.TextStrokeColor3, l.TextStrokeTransparency, l.TextTransparency, l.Text = Color3.new(0, 0, 0), 1, 1, ""
	for k, v in pairs(props) do l[k] = v end
	l.Parent = root
	table.insert(ink, { l, "TextTransparency", 0 })
	table.insert(ink, { l, "TextStrokeTransparency", 0.5 })
	return l
end

local function fade(up, seconds)
	words.name.Fade(up and 0 or 1, seconds)
	for _, one in ipairs(ink) do
		TweenService:Create(one[1], TweenInfo.new(seconds), { [one[2]] = up and one[3] or 1 }):Play()
	end
	if card.Image == "" then
		TweenService:Create(card, TweenInfo.new(seconds), { BackgroundTransparency = up and 0 or 1 }):Play()
	end
end

-- "1:30", "45 seconds"
local function long(seconds)
	if seconds < 60 then return ("%d seconds"):format(seconds) end
	return ("%d:%02d"):format(math.floor(seconds / 60), seconds % 60)
end

-- What burns it, in the words of what they are holding.
local function how(G)
	if TouchHud.Using() and TouchHud.HasDial() then return "Tap it, up on the dial, to burn it" end
	local key = G.Input.KeyMark("+zombies_card", true)
	if not key then return "" end
	return ('<font color="%s">%s</font>  burns it'):format(LOOK.keyHex, string.upper(key))
end

local function relayout()
	local plan = TouchHud.Now()
	local cam = workspace.CurrentCamera
	scale.Scale = math.clamp((cam and cam.ViewportSize.Y or 900) / 900, 0.6, 1.25)
	if plan then
		-- (Thumbs are over the bottom: up at the top instead, under the medals, between
		-- what is at either side.)
		TouchHud.Put(root, nil, plan.banner)
		scale.Scale = math.min(plan.banner.room * plan.banner.scale / W, 0.75 * plan.k)
	else
		root.AnchorPoint, root.Position = Vector2.new(0.5, 1), UDim2.new(0.5, 0, 1, -156)
	end
end

function CardPop.Start(gui, G)
	root = Instance.new("Frame")
	root.Name, root.BackgroundTransparency, root.Visible = "CardPop", 1, false
	root.Size = UDim2.fromOffset(W, H)
	scale = Instance.new("UIScale")
	scale.Parent = root
	local back = Instance.new("Frame")
	back.Name, back.BorderSizePixel, back.BackgroundColor3, back.BackgroundTransparency = "Back", 0, Color3.fromRGB(8, 11, 15), 1
	back.Size, back.ZIndex = UDim2.fromScale(1, 1), 1
	local away = Instance.new("UIGradient")
	away.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.6, 0.15), NumberSequenceKeypoint.new(1, 1),
	})
	away.Parent = back
	back.Parent = root
	table.insert(ink, { back, "BackgroundTransparency", 0.28 })
	card = CardImages.Make(root, nil, {
		AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0, CARD_W / 2 + 6, 0.5, 0), Size = UDim2.fromOffset(CARD_W, CARD_H), ZIndex = 4,
	})
	CardImages.Dim(card, 1)
	table.insert(ink, { card, "ImageTransparency", 0 })
	table.insert(ink, { card.Plate, "TextTransparency", 0 })
	table.insert(ink, { card.Letters, "TextTransparency", 0 })
	table.insert(ink, { card.Edge, "Transparency", 0 })
	words = {
		name = HudFont.New(root, { name = "PopName", position = UDim2.fromOffset(LEFT, 14), wide = W - LEFT - 16, high = 23, z = 3 }),
		sort = text("Rarity", 43, 20, { TextSize = 17 }),
		does = text("Does", 66, 50, { TextSize = 21, TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top }),
		key = text("Key", 120, 22, { TextSize = 19, RichText = true, TextColor3 = LOOK.dim }),
	}
	words.name.Fade(1)
	root.Parent = gui

	local function rekey() if showing then ButtonIcons.Write(words.key, how(G)) end end
	G.Input.DeviceChanged:Connect(rekey)
	G.Input.BindingChanged.Event:Connect(function() task.defer(rekey) end)
	TouchHud.Connect(relayout)
	-- Burnt, or lost, with it still up.
	plr:GetAttributeChangedSignal("ZombieCard"):Connect(function()
		if showing and plr:GetAttribute("ZombieCard") ~= showing then CardPop.Hide() end
	end)
	CardPop.key = function() return how(G) end
end

function CardPop.Show(id)
	local def = Cards.Get(id)
	if not (root and def) then return end
	token += 1
	local mine = token
	showing = id
	local colour, rarity = CardImages.Colour(id), Cards.Rarity(id)
	words.name.Colour(colour:Lerp(Color3.new(1, 1, 1), 0.15))
	words.name.Set(def.name)
	words.sort.Text = rarity.name .. (def.seconds and "   lasts " .. long(def.seconds) or "")
	words.does.Text = def.text
	ButtonIcons.Write(words.key, CardPop.key())
	relayout()
	-- Its back first, turned over: narrower to nothing, and wide again.
	CardImages.Set(card, nil)
	card.Size = UDim2.fromOffset(CARD_W, CARD_H)
	root.Visible = true
	fade(true, 0.15)
	TweenService:Create(card, TweenInfo.new(0.16, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { Size = UDim2.fromOffset(0, CARD_H) }):Play()
	task.delay(0.16, function()
		if token ~= mine then return end
		CardImages.Set(card, id)
		TweenService:Create(card, TweenInfo.new(0.2, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Size = UDim2.fromOffset(CARD_W, CARD_H) }):Play()
	end)
	task.delay(CardPop.STAYS, function()
		if token == mine then CardPop.Hide() end
	end)
end

function CardPop.Hide()
	if not showing then return end
	showing = nil
	token += 1
	local mine = token
	fade(false, 0.3)
	task.delay(0.32, function()
		if token == mine then root.Visible = false end
	end)
end

return CardPop
