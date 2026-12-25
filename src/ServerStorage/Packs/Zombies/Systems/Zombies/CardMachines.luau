-- ModuleScript: Systems/Zombies/CardMachines (client)
--
-- WHAT A CARD MACHINE LOOKS LIKE, drawn on every screen from what the game mode
-- puts on it (Gamemodes/Zombies/CardMachine: a part or model tagged
-- ZombieCardMachine, CardState and the rest). Nothing here crosses the network.
--
--   ITS SCREEN  on its face (its Face attribute: Front when left out; a
--               model's: a part named Screen in it): the back of a card, and
--               what the next pull costs YOU, FREE for the round's first. With
--               a card in it, whose turn it is and how long it stands there.
--   THE CARD    comes out of the screen turning, its back to you, and turns
--               over: which one it is, lit in its rarity's colour. It sinks back
--               in as its time runs out; taken, it goes to whoever took it.
--
-- Before the game starts, and in Studio, the machine's own Sign is on it.

local CollectionService = game:GetService("CollectionService")
local Players           = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService        = game:GetService("RunService")
local Workspace         = game:GetService("Workspace")

local Modules = ReplicatedStorage:WaitForChild("GlacierModules")
local CardImages = require(Modules:WaitForChild("CardImages"))
local Cards = require(Modules:WaitForChild("Cards"))
local GameClock = require(Modules:WaitForChild("GameClock"))
local HudImages = require(Modules:WaitForChild("HudImages"))

local CardMachines = {}

local plr = Players.LocalPlayer
local LOOK = HudImages.Look
local TAG = "ZombieCardMachine"
local ICE = Color3.fromRGB(120, 210, 255)
local GOOD = Color3.fromRGB(120, 226, 130)
local HIGH = 2.3                      -- studs, the card (less on a small machine)
local AT = 0.56                       -- how far up its face the card is
local IN, OUT = -0.35, 1.0            -- studs from the face
local TURNS = 3                       -- as it comes out
local OVER = 0.4                      -- seconds it takes to turn over
local SINKS = 3                       -- the last seconds: back in it goes
local TAKEN, BACK = 0.3, 0.45         -- seconds to whoever took it; and back in
local PPS = 100                       -- of the screen, px a stud

local function smooth(a) a = math.clamp(a, 0, 1) return a * a * (3 - 2 * a) end

local function make(class, parent, props)
	local inst = Instance.new(class)
	for k, v in pairs(props) do inst[k] = v end
	inst.Parent = parent
	return inst
end

local fxFolder = nil
local function folder()
	if not (fxFolder and fxFolder.Parent) then fxFolder = make("Folder", Workspace, { Name = "ZombiesCardFX" }) end
	return fxFolder
end

--=====================================================================
-- ITS FACE
--=====================================================================

local SIDES = { front = "Front", back = "Back", left = "Left", right = "Right" }

-- The part its screen is on, and which side of it.
local function faceOf(inst)
	local part = inst:IsA("BasePart") and inst or nil
	if not part then
		local own = inst:FindFirstChild("Screen", true)
		part = own and own:IsA("BasePart") and own or inst.PrimaryPart
	end
	return part, Enum.NormalId[SIDES[string.lower(tostring(inst:GetAttribute("Face") or ""))] or "Front"]
end

-- Where the card is, facing out, and how wide and high the face is.
local function mouthOf(part, side)
	local out = part.CFrame:VectorToWorldSpace(Vector3.FromNormalId(side))
	local size = part.Size
	local across = side == Enum.NormalId.Front or side == Enum.NormalId.Back
	local wide, deep = across and size.X or size.Z, across and size.Z or size.X
	local at = part.CFrame:PointToWorldSpace(Vector3.new(0, size.Y * (AT - 0.5), 0)) + out * (deep / 2)
	return CFrame.lookAt(at, at + out, part.CFrame.UpVector), wide, size.Y
end

local function words(parent, name, y, high, props)
	local t = make("TextLabel", parent, {
		Name = name, BackgroundTransparency = 1, Position = UDim2.fromScale(0.1, y), Size = UDim2.fromScale(0.8, high), Font = LOOK.font,
		TextScaled = true, TextColor3 = LOOK.text, Text = "",
	})
	for k, v in pairs(props or {}) do t[k] = v end
	return t
end

local function screenFor(rec)
	local _, wide, high = mouthOf(rec.part, rec.side)
	local gui = make("SurfaceGui", rec.part, {
		Name = "CardScreen", Face = rec.side, Adornee = rec.part, SizingMode = Enum.SurfaceGuiSizingMode.FixedSize,
		CanvasSize = Vector2.new(wide * PPS, high * PPS), LightInfluence = 0, MaxDistance = 120, ResetOnSpawn = false, Enabled = false,
	})
	local panel = make("Frame", gui, {
		Name = "Panel", Position = UDim2.fromScale(0.08, 0.04), Size = UDim2.fromScale(0.84, 0.92), BackgroundColor3 = Color3.fromRGB(6, 12, 20), BorderSizePixel = 0,
	})
	make("UICorner", panel, { CornerRadius = UDim.new(0, 18) })
	rec.edge = make("UIStroke", panel, { Color = ICE, Thickness = 6 })
	words(panel, "Title", 0.03, 0.1, { Text = "CARDS", TextColor3 = ICE })
	local ch = rec.high * PPS
	rec.window = CardImages.Make(panel, nil, {
		Name = "Window", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, (1 - AT - 0.04) / 0.92), Size = UDim2.fromOffset(ch * CardImages.W / CardImages.H, ch),
	})
	rec.price = words(panel, "Price", 0.76, 0.13)
	rec.says = words(panel, "Says", 0.9, 0.06, { TextColor3 = LOOK.dim })
	rec.bar = make("Frame", panel, { Name = "Bar", Position = UDim2.fromScale(0.1, 0.755), Size = UDim2.fromScale(0.8, 0.012), BackgroundColor3 = ICE, BorderSizePixel = 0, Visible = false })
	rec.gui = gui
end

local function on() return ReplicatedStorage:GetAttribute("ZombiesActive") == true end

local function paint(rec)
	local inst = rec.inst
	local state = inst:GetAttribute("CardState")
	local live = on() and state ~= nil
	if live and not rec.gui then screenFor(rec) end
	if rec.sign then rec.sign.Enabled = not live end
	if not rec.gui then return end
	rec.gui.Enabled = live
	if not live then return end
	local price = tonumber(plr:GetAttribute("ZombieCardPrice"))
	local big, small, colour = "", "", LOOK.text
	if state == "drawing" or state == "offer" then
		local mine = inst:GetAttribute("CardBy") == plr.UserId
		big = not mine and "IN USE" or state == "offer" and "TAKE IT" or "..."
		small = mine and state == "offer" and "OR IT GOES BACK IN" or ""
		colour = mine and LOOK.key or LOOK.dim
	elseif inst:GetAttribute("UseEnabled") == false then
		big, colour = "OFF", LOOK.dim
	elseif not price or price < 0 then
		big, small, colour = "NO MORE", "THIS ROUND", LOOK.dim
	elseif price == 0 then
		big, small, colour = "FREE", "THE FIRST OF THE ROUND", GOOD
	else
		big, small = tostring(price), "POINTS"
		colour = (tonumber(plr:GetAttribute("ZombiePoints")) or 0) < price and LOOK.low or LOOK.key
	end
	rec.price.Text, rec.price.TextColor3, rec.says.Text = big, colour, small
	rec.window.Visible = state == "idle"
	rec.bar.Visible = state == "offer"
	rec.edge.Color = state == "offer" and CardImages.Colour(inst:GetAttribute("CardId")) or ICE
	rec.bar.BackgroundColor3 = rec.edge.Color
end

--=====================================================================
-- THE CARD
--=====================================================================

local function cardFor(rec)
	local size = Vector3.new(rec.high * CardImages.W / CardImages.H, rec.high, 0.03)
	local part = make("Part", nil, {
		Name = "MachineCard", Size = size, Anchored = true, CanCollide = false, CanQuery = false, CanTouch = false, CastShadow = false,
		Color = Color3.fromRGB(14, 20, 28), Material = Enum.Material.SmoothPlastic,
	})
	local card = { part = part, size = size }
	for _, side in ipairs({ Enum.NormalId.Front, Enum.NormalId.Back }) do
		local gui = make("SurfaceGui", part, {
			Name = side.Name, Face = side, Adornee = part, SizingMode = Enum.SurfaceGuiSizingMode.FixedSize,
			CanvasSize = Vector2.new(CardImages.W, CardImages.H), LightInfluence = 0.15, ResetOnSpawn = false,
		})
		card[side.Name] = CardImages.Make(gui, nil, { Size = UDim2.fromScale(1, 1) })
	end
	card.light = make("PointLight", part, { Color = ICE, Range = 11, Brightness = 1.4, Shadows = false })
	card.glints = make("ParticleEmitter", part, {
		Enabled = false, Texture = "rbxasset://textures/particles/sparkles_main.dds", LightEmission = 1, LightInfluence = 0,
		Lifetime = NumberRange.new(0.4, 0.9), Speed = NumberRange.new(2, 5), SpreadAngle = Vector2.new(180, 180), Drag = 3, Rate = 0,
		Size = NumberSequence.new(0.22, 0), Transparency = NumberSequence.new(0, 1),
	})
	rec.card = card
	return card
end

-- Where whoever took it is: you, just under what you see; anyone else, them.
local function handOf(id)
	if id == plr.UserId then
		local cam = Workspace.CurrentCamera
		return cam and cam.CFrame:PointToWorldSpace(Vector3.new(-0.5, -0.9, -1.2)) or nil
	end
	local who = type(id) == "number" and Players:GetPlayerByUserId(id) or nil
	local puppet = who and CardMachines.G.PuppetOf(who)
	return puppet and puppet:GetPivot().Position or nil
end

-- A frame of it. False once there is nothing to draw.
local function step(rec, now)
	local inst = rec.inst
	local state = inst:GetAttribute("CardState")
	local at = tonumber(inst:GetAttribute("CardAt")) or now
	local busy = state == "drawing" or state == "offer"
	if busy and not on() then busy = false end
	if state ~= rec.state then
		if rec.state == "offer" and state == "idle" and rec.pose and on() then
			local to = inst:GetAttribute("CardBy")
			rec.going = { at = now, from = rec.pose, to = to, lasts = to and TAKEN or BACK }
		elseif busy then
			rec.going = nil
		end
		rec.state = state
	end
	local card = rec.card
	if not busy and not rec.going then
		if card then card.part.Parent = nil end
		rec.pose, rec.front = nil, nil
		return false
	end
	card = card or cardFor(rec)
	local mouth = mouthOf(rec.part, rec.side)
	local pose, light, colour, size = nil, 1.4, ICE, card.size
	local front = nil                       -- the card its face shows; nil: another back
	if busy then
		local out, turn = 1, 0
		if state == "drawing" then
			local p = math.clamp((now - at) / math.max(tonumber(inst:GetAttribute("CardDraw")) or 1.5, 0.1), 0, 1)
			out = smooth(p * 1.5)
			turn = math.pi + TURNS * 2 * math.pi * (1 - p) ^ 2
		else
			local lasts = math.max(tonumber(inst:GetAttribute("CardOffer")) or 10, 0.1)
			local t = math.max(now - at, 0)
			front = inst:GetAttribute("CardId")
			colour = CardImages.Colour(front)
			turn = math.pi * (1 - smooth(t / OVER))
			local last = math.clamp(1 - (lasts - t) / SINKS, 0, 1)
			out = 1 - 0.7 * smooth(last)
			light = 2 * (last > 0 and 0.65 + 0.35 * math.cos(now * 12) or 1)
			rec.bar.Size = UDim2.fromScale(0.8 * math.clamp(1 - t / lasts, 0, 1), 0.012)
			if rec.burst ~= at and t > OVER * 0.5 then
				rec.burst = at
				card.glints.Color = ColorSequence.new(colour)
				card.glints:Emit(8 * math.max(Cards.Rank(front), 1))
			end
		end
		pose = mouth * CFrame.new(0, 0.05 * math.sin(now * 2.2), -(IN + (OUT - IN) * out)) * CFrame.Angles(0, turn, 0)
	else
		local g = rec.going
		local p = (now - g.at) / g.lasts
		if p >= 1 or p < 0 then
			rec.going = nil
			return step(rec, now)
		end
		front = rec.front
		colour = front and CardImages.Colour(front) or ICE
		local hand = g.to and handOf(g.to)
		if hand then
			pose = g.from:Lerp(CFrame.new(hand) * g.from.Rotation, p * p)
			size = card.size * (1 - 0.75 * p)
		else
			pose = g.from:Lerp(mouth * CFrame.new(0, 0, -IN), smooth(p))
		end
		light = 1.4 * (1 - p)
	end
	if rec.front ~= front or rec.front == nil and card.shown ~= nil then
		rec.front, card.shown = front, front
		CardImages.Set(card.Front, front)
	end
	card.part.Size, card.part.CFrame = size, pose
	card.light.Brightness, card.light.Color = light, colour
	if card.part.Parent ~= folder() then card.part.Parent = folder() end
	rec.pose = pose
	return true
end

--=====================================================================
-- START
--=====================================================================

function CardMachines.Start(G)
	CardMachines.G = G
	local list = {}      -- [inst] = record
	local function add(inst)
		if list[inst] or not inst:IsDescendantOf(Workspace) then return end
		local part, side = faceOf(inst)
		if not part then return warn("[Zombies] a card machine has no Screen part to draw on: " .. inst:GetFullName()) end
		local rec = { inst = inst, part = part, side = side }
		local _, wide, high = mouthOf(part, side)
		rec.high = math.min(HIGH, high * 0.4, wide * 0.7 * CardImages.H / CardImages.W)
		local sign = part:FindFirstChild("Sign")
		rec.sign = sign and sign:IsA("SurfaceGui") and sign or nil
		rec.conns = {}
		for _, key in ipairs({ "CardState", "UseEnabled" }) do
			table.insert(rec.conns, inst:GetAttributeChangedSignal(key):Connect(function() paint(rec) end))
		end
		list[inst] = rec
		paint(rec)
	end
	local function drop(inst)
		local rec = list[inst]
		if not rec then return end
		list[inst] = nil
		for _, c in ipairs(rec.conns) do c:Disconnect() end
		if rec.gui then rec.gui:Destroy() end
		if rec.card then rec.card.part:Destroy() end
	end
	for _, inst in ipairs(CollectionService:GetTagged(TAG)) do add(inst) end
	CollectionService:GetInstanceAddedSignal(TAG):Connect(add)
	CollectionService:GetInstanceRemovedSignal(TAG):Connect(drop)
	local function all() for _, rec in pairs(list) do paint(rec) end end
	for _, key in ipairs({ "ZombieCardPrice", "ZombiePoints" }) do plr:GetAttributeChangedSignal(key):Connect(all) end
	ReplicatedStorage:GetAttributeChangedSignal("ZombiesActive"):Connect(all)
	RunService.RenderStepped:Connect(function()
		local now = nil
		for inst, rec in pairs(list) do
			if rec.pose or inst:GetAttribute("CardState") ~= rec.state then
				now = now or GameClock.Shared()
				local ok, err = pcall(step, rec, now)
				if not ok then
					warn("[Zombies] a card machine's look stopped: " .. tostring(err))
					drop(inst)
				end
			end
		end
	end)
end

return CardMachines
