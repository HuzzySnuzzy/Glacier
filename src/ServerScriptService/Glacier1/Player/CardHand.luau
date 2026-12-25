-- ModuleScript: CardHand
-- Parent: Player
--
-- A CARD BURNING IN THE HAND (docs/CARDS.md). The server says who burnt which
-- (Glacier.BurnCard); it is drawn here:
--
--   YOURS   the gun goes down, your left hand comes up with the card, its
--           back to you; it turns over, and from its top corner it burns
--           away, a ragged line of embers going down it to your fingers. The
--           gun does not fire until it is nearly gone. Done to the clock its
--           effect goes off by (BURNS_AT: the server waits that long).
--   OTHERS' the same card in their left hand (and yours in third person),
--           held up as it burns (BodyPose's Card act, set by the server).
--
-- The card is a sheet of nothing with a SurfaceGui either side: its picture
-- in strips, each with a gradient whose edge is where the fire has got to.
-- Before the pictures are uploaded (CardImages.SHEETS) it is a plain card in
-- its rarity's colour, and burns as well.

local CardHand = {}

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Modules = ReplicatedStorage:WaitForChild("GlacierModules")
local CardImages = require(Modules:WaitForChild("CardImages"))
local GameClock = require(Modules:WaitForChild("GameClock"))
local Glacier = require(ReplicatedStorage:WaitForChild("Glacier"))
local Knife = require(script.Parent:WaitForChild("Knife"))
local MyCards = require(script.Parent:WaitForChild("MyCards"))
local Sounds = require(script.Parent:WaitForChild("Sounds"))
local State = require(script.Parent:WaitForChild("State"))

local plr = Players.LocalPlayer

-- THE CLOCK, in seconds of game time from the button.
local UP = 0.24                     -- the hand is up
local TURN_FROM, TURN_TO = 0.18, 0.46
local LIGHT, GONE = 0.72, 1.5       -- it catches; the last of it goes
local DOWN = 0.22                   -- and the hand after it
CardHand.LENGTH = GONE + DOWN
local BUSY = GONE - 0.15            -- your gun is yours again

-- In your hand, in the view's own space (x right, y up, z back, studs).
local HIGH = 1.02                   -- the card, top to bottom
local CARD_AT = Vector3.new(-0.46, -0.16, -1.75)
local TILT = CFrame.Angles(math.rad(-6), math.rad(9), math.rad(5))
-- The hand's end under it, and the way the forearm comes in to it.
local HAND_AT = Vector3.new(-0.5, -0.98, -1.72)
local ARM_WAY = Vector3.new(0.28, 0.62, -0.74).Unit

local STRIPS = 15
local HOT = ColorSequence.new({
	ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 120, 20)), ColorSequenceKeypoint.new(0.49, Color3.fromRGB(255, 244, 190)),
	ColorSequenceKeypoint.new(0.53, Color3.fromRGB(255, 168, 50)), ColorSequenceKeypoint.new(1, Color3.fromRGB(190, 40, 0)),
})
local HOT_SEEN = NumberSequence.new({
	NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.47, 1), NumberSequenceKeypoint.new(0.495, 0), NumberSequenceKeypoint.new(0.515, 0.15),
	NumberSequenceKeypoint.new(0.56, 1), NumberSequenceKeypoint.new(1, 1),
})
-- The card itself: gone above the line, charred just under it.
local CHAR = ColorSequence.new({
	ColorSequenceKeypoint.new(0, Color3.new(0, 0, 0)), ColorSequenceKeypoint.new(0.5, Color3.fromRGB(20, 8, 4)), ColorSequenceKeypoint.new(0.55, Color3.fromRGB(110, 62, 34)),
	ColorSequenceKeypoint.new(0.66, Color3.new(1, 1, 1)), ColorSequenceKeypoint.new(1, Color3.new(1, 1, 1)),
})
local CHAR_SEEN = NumberSequence.new({
	NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.498, 1), NumberSequenceKeypoint.new(0.504, 0), NumberSequenceKeypoint.new(1, 0),
})

local function smooth(x)
	x = math.clamp(x, 0, 1)
	return x * x * (3 - 2 * x)
end

local function make(class, parent, props)
	local inst = Instance.new(class)
	for k, v in pairs(props) do inst[k] = v end
	inst.Parent = parent
	return inst
end

--=====================================================================
-- THE CARD
--=====================================================================

-- One side of it: strips of its picture, and what each strip's gradients are.
local function side(part, face, id, edges)
	local W, H = CardImages.W, CardImages.H
	local gui = make("SurfaceGui", part, {
		Name = "Side" .. face.Name, Face = face, Adornee = part, SizingMode = Enum.SurfaceGuiSizingMode.FixedSize, CanvasSize = Vector2.new(W, H),
		LightInfluence = 0.35, ClipsDescendants = true, ResetOnSpawn = false,
	})
	local image, offset = CardImages.Rect(id)
	local colour = CardImages.Colour(id)
	for n = 1, STRIPS do
		local x0, x1 = math.floor((n - 1) * W / STRIPS + 0.5), math.floor(n * W / STRIPS + 0.5)
		local strip = make("ImageLabel", gui, {
			Position = UDim2.fromOffset(x0, 0), Size = UDim2.fromOffset(x1 - x0, H), BorderSizePixel = 0, BackgroundTransparency = image and 1 or 0,
			BackgroundColor3 = colour:Lerp(Color3.fromRGB(8, 12, 18), 0.35), Image = image or "", ScaleType = Enum.ScaleType.Stretch,
		})
		if image then strip.ImageRectOffset, strip.ImageRectSize = offset + Vector2.new(x0, 0), Vector2.new(x1 - x0, H) end
		local char = make("UIGradient", strip, { Rotation = 90, Color = CHAR, Transparency = CHAR_SEEN, Offset = Vector2.new(0, -1) })
		local glow = make("Frame", gui, { Position = strip.Position, Size = strip.Size, BorderSizePixel = 0, BackgroundColor3 = Color3.new(1, 1, 1), ZIndex = 3 })
		local hot = make("UIGradient", glow, { Rotation = 90, Color = HOT, Transparency = HOT_SEEN, Offset = Vector2.new(0, -1) })
		table.insert(edges, { char = char, hot = hot, x = face == Enum.NormalId.Back and n or STRIPS + 1 - n })
	end
	-- Its name, over the strips: it goes when the fire gets to the plate.
	if id then
		local p = CardImages.PLATE
		local name = make("TextLabel", gui, {
			Position = UDim2.fromScale(p[1], p[2]), Size = UDim2.fromScale(p[3], p[4]), BackgroundTransparency = 1, TextScaled = true, ZIndex = 2,
			TextColor3 = Color3.fromRGB(240, 246, 252), FontFace = Font.new("rbxasset://fonts/families/Oswald.json", Enum.FontWeight.Medium), Text = CardImages.Name(id),
		})
		table.insert(edges, { char = make("UIGradient", name, { Rotation = 90, Color = CHAR, Transparency = CHAR_SEEN, Offset = Vector2.new(0, -1) }), text = p })
	end
end

local function emitter(parent, props)
	local e = Instance.new("ParticleEmitter")
	e.Enabled, e.LightInfluence = false, 0
	for k, v in pairs(props) do e[k] = v end
	e.Parent = parent
	return e
end

local function fade(a, b) return NumberSequence.new({ NumberSequenceKeypoint.new(0, a), NumberSequenceKeypoint.new(1, b) }) end

-- A whole card, `high` studs tall. `near`: in your own hand, its sparks kept
-- to it as you move.
local function build(id, high, near)
	local wide = high * CardImages.W / CardImages.H
	local part = Instance.new("Part")
	part.Name, part.Size, part.Transparency = "GlacierCard", Vector3.new(wide, high, 0.02), 1
	part.CanCollide, part.CanQuery, part.CanTouch, part.CastShadow, part.Massless = false, false, false, false, true
	local card = { part = part, edges = {}, seed = math.random() * 100, high = high, wide = wide, id = id }
	side(part, Enum.NormalId.Back, id, card.edges)
	side(part, Enum.NormalId.Front, nil, card.edges)
	-- Where the fire is: a thin line across it, going down.
	local line = Instance.new("Part")
	line.Name, line.Size, line.Transparency = "Fire", Vector3.new(wide * 0.9, 0.02, 0.02), 1
	line.CanCollide, line.CanQuery, line.CanTouch, line.CastShadow, line.Massless = false, false, false, false, true
	card.line = line
	card.weld = make("Weld", line, { Part0 = part, Part1 = line, C0 = CFrame.new(0, high / 2, 0) })
	line.Parent = part
	local k = high / 1.02
	card.fire = {
		emitter(line, { Texture = "rbxasset://textures/particles/fire_main.dds", LightEmission = 1, Rate = 70, Lifetime = NumberRange.new(0.12, 0.3), Speed = NumberRange.new(0.5 * k, 1.4 * k),
			Color = ColorSequence.new(Color3.fromRGB(255, 200, 110), Color3.fromRGB(255, 90, 20)), Size = fade(0.2 * k, 0), Transparency = fade(0.35, 1),
			EmissionDirection = Enum.NormalId.Top, SpreadAngle = Vector2.new(20, 20), Rotation = NumberRange.new(0, 360), LockedToPart = near }),
		emitter(line, { Texture = "rbxasset://textures/particles/sparkles_main.dds", LightEmission = 1, Rate = 55, Lifetime = NumberRange.new(0.3, 0.9), Speed = NumberRange.new(0.6 * k, 2.4 * k),
			Color = ColorSequence.new(Color3.fromRGB(255, 226, 150), CardImages.Colour(id)), Size = fade(0.045 * k, 0), Acceleration = Vector3.new(0, 1.6 * k, 0), Drag = 1.5,
			EmissionDirection = Enum.NormalId.Top, SpreadAngle = Vector2.new(55, 55), LockedToPart = near }),
		emitter(line, { Texture = "rbxasset://textures/particles/smoke_main.dds", LightInfluence = 1, Rate = 10, Lifetime = NumberRange.new(0.5, 1.1), Speed = NumberRange.new(0.5 * k, 1.1 * k),
			Color = ColorSequence.new(Color3.fromRGB(70, 66, 64)), Size = fade(0.12 * k, 0.5 * k), Transparency = fade(0.82, 1),
			EmissionDirection = Enum.NormalId.Top, SpreadAngle = Vector2.new(25, 25), Rotation = NumberRange.new(0, 360), LockedToPart = near }),
	}
	card.light = make("PointLight", line, { Color = Color3.fromRGB(255, 160, 70), Range = 7, Brightness = 0, Shadows = false })
	return card
end

-- How far down it is burnt, `u` 0 to 1, `t` for the flicker.
local function burn(card, u, t)
	local alight = u > 0 and u < 1
	local at = -0.12 + 1.26 * u
	for _, e in ipairs(card.edges) do
		local y
		if e.text then
			-- (The middle of the line, in the label's own height.)
			y = (at - e.text[2]) / e.text[4]
		else
			-- From one corner, so it runs across as it goes down.
			local slant = (e.x / STRIPS - 0.5) * 0.16
			y = at + slant + math.noise(e.x * 0.42, card.seed, t * 1.3) * 0.13 + math.noise(e.x * 1.7, card.seed + 9, t * 4) * 0.03
		end
		local offset = Vector2.new(0, u <= 0 and -1 or math.clamp(y, -1, 2) - 0.5)
		e.char.Offset = offset
		if e.hot then e.hot.Offset = offset end
	end
	if card.alight ~= alight then
		card.alight = alight
		for _, f in ipairs(card.fire) do f.Enabled = alight end
	end
	card.weld.C0 = CFrame.new(0, card.high * (0.5 - math.clamp(at, 0, 1)), 0)
	card.light.Brightness = alight and 1.6 + math.noise(t * 9, card.seed) * 1.2 or 0
end

--=====================================================================
-- YOURS
--=====================================================================

local own = nil        -- { start, card, rig, armAt }

-- The left arm of the view's rig, the rest of it not seen.
local rig, armAt = nil, nil
local function arms()
	if rig and rig.PrimaryPart then return rig end
	rig = Knife.Rig("CardArms")
	local torso, arm = rig and rig.PrimaryPart, rig and rig:FindFirstChild("Left Arm")
	if not (torso and arm) then
		if rig then rig:Destroy() end
		rig = nil
		return nil
	end
	for _, d in ipairs(rig:GetChildren()) do
		if d:IsA("BasePart") and d ~= arm then d.LocalTransparencyModifier = 1 end
		if d.Name == "Head" then
			for _, face in ipairs(d:GetChildren()) do if face:IsA("Decal") then face.Transparency = 1 end end
		end
	end
	-- Where the arm is from the torso: their joint's word, which holds before
	-- anything has moved.
	local joint = torso:FindFirstChild("Left Shoulder")
	armAt = joint and joint:IsA("JointInstance") and joint.C0 * joint.C1:Inverse() or CFrame.new(-1.5, 0, 0)
	Knife.Strip(rig)
	return rig
end

local function put()
	if own then own.card.part:Destroy() end
	own = nil
	if rig then rig.Parent = nil end
end

local function mine(id)
	put()
	local now = State.gameTime or 0
	own = { start = now, card = build(id, HIGH, true), rig = arms(), id = id }
	own.card.part.Anchored = true
	if own.rig then Knife.Dress(own.rig) end
	State.meleeUntil = math.max(State.meleeUntil or 0, now + BUSY)
	Sounds.PlayAt("card_pull", workspace.CurrentCamera.CFrame.Position)
end

-- Your hands are full of it (Character: your body's own arms put away).
function CardHand.Out() return own ~= nil end

-- WHERE IT ALL IS THIS FRAME (Visuals), `view` your eyes; nil: put away.
-- How far down your gun goes, 0 to 1.
function CardHand.Place(view)
	if not own then return 0 end
	local cam = workspace.CurrentCamera
	local t = (State.gameTime or 0) - own.start
	if not (view and cam) or t > CardHand.LENGTH or t < 0 then
		put()
		return 0
	end
	local up = smooth(t / UP) * (1 - smooth((t - GONE) / DOWN))
	local low = CFrame.new(-0.12 * (1 - up), -1.35 * (1 - up), 0.25 * (1 - up))
	-- It turns over, and is lifted a little as it catches.
	local turn = 1 - smooth((t - TURN_FROM) / (TURN_TO - TURN_FROM))
	local lift = 0.05 * smooth((t - LIGHT) / 0.3)
	local card = own.card
	card.part.CFrame = view * low * CFrame.new(CARD_AT + Vector3.new(0, lift, 0)) * TILT * CFrame.Angles(0, math.pi * turn, 0)
	if card.part.Parent ~= cam then card.part.Parent = cam end
	burn(card, (t - LIGHT) / (GONE - LIGHT), t)
	if t >= LIGHT and not own.lit then
		own.lit = true
		Sounds.PlayAt("card_burn", view.Position)
	end
	if own.rig then
		if own.rig.Parent ~= cam then own.rig.Parent = cam end
		-- (An arm's hand is its lower end: -Y runs along it.)
		local arm = CFrame.fromMatrix(HAND_AT + Vector3.new(0, lift, 0) - ARM_WAY, ARM_WAY:Cross(Vector3.yAxis).Unit, -ARM_WAY)
		own.rig:PivotTo(view * low * arm * armAt:Inverse())
	end
	return smooth(t / 0.12) * (1 - smooth((t - BUSY) / 0.18))
end

--=====================================================================
-- OTHERS'
--=====================================================================

local held = {}        -- { { card, start } }: in puppets' hands

local function theirs(who, id)
	local puppet = Glacier.PuppetOf(who)
	local arm = puppet and puppet:FindFirstChild("Left Arm")
	local cam = workspace.CurrentCamera
	if not (arm and arm:IsA("BasePart") and cam) or (arm.Position - cam.CFrame.Position).Magnitude > 160 then return end
	local card = build(id, 1.25, false)
	card.part.CFrame = arm.CFrame
	-- Up out of the fist, its face to whoever holds it.
	make("Weld", card.part, { Part0 = arm, Part1 = card.part, C0 = CFrame.new(0, -1.05, -0.62) * CFrame.Angles(math.rad(-90), 0, 0) })
	card.part.Parent = workspace:FindFirstChild("BulletFX") or workspace
	table.insert(held, { card = card, start = GameClock.Now(), arm = arm })
end

function CardHand.Update()
	if #held == 0 then return end
	local now = GameClock.Now()
	for i = #held, 1, -1 do
		local h = held[i]
		local t = now - h.start
		if t > GONE + 0.6 or not h.arm:IsDescendantOf(workspace) then
			h.card.part:Destroy()
			table.remove(held, i)
		else
			burn(h.card, (t - LIGHT) / (GONE - LIGHT), t)
			if t >= LIGHT and not h.lit then
				h.lit = true
				Sounds.PlayAt("card_burn", h.arm.Position)
			end
		end
	end
end

function CardHand.Init()
	MyCards.Burnt.Event:Connect(function(who, id)
		if typeof(who) ~= "Instance" then return end
		if who == plr and State.playerBody and not State.isThirdPerson then
			mine(id)
		else
			if who == plr then State.meleeUntil = math.max(State.meleeUntil or 0, (State.gameTime or 0) + BUSY) end
			theirs(who, id)
		end
	end)
end

return CardHand
