-- ModuleScript: Zombies/Dial -- the device in the corner: your ammo and the
-- d-pad in one, as Black Ops 3 has it, frozen over
--
-- A block of ice with the ammo glowing in it: what is in the gun, what is left,
-- a grenade for each you carry. Clamped to it a dial, a plate for each way of
-- the d-pad that lights up while there is something to use:
--
--   UP     the card in your hand, in its rarity's colour. The card itself is in
--          the core, and one that is burning stays there with a ring round it
--          running out, its seconds in the window on top
--   RIGHT  trip mines, how many in the window beside it
--   DOWN   your shield, how much of it is left in the window below
--   LEFT   what the easter egg has you carrying
--
-- On a keyboard each plate has its key on it. The pictures are
-- GlacierModules.DialImages' (dial.png); without them Pad draws a plain cross and
-- the engine its own ammo. The ammo is what Player/AmmoHud says it is
-- (Glacier.AmmoFace): while this is up the engine draws none itself.
--
--   Dial.New(gui, G)     { Paint(s), Layout(), Burning(id, seconds), Over(id) }
--                        (Pad: s, what there is to use)
--   Dial.LIFT            how far up from the bottom it reaches (Client puts the
--                        points over it); nil while it is not in use

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Modules = ReplicatedStorage:WaitForChild("GlacierModules")
local CardImages = require(Modules:WaitForChild("CardImages"))
local Cards = require(Modules:WaitForChild("Cards"))
local DialImages = require(Modules:WaitForChild("DialImages"))
local GameClock = require(Modules:WaitForChild("GameClock"))
local HudImages = require(Modules:WaitForChild("HudImages"))

local Dial = {}

local plr = Players.LocalPlayer
local LOOK = HudImages.Look
local W = 400                               -- px across, at 900 high
local K = W / DialImages.PIECES.body[3]     -- the picture's px to those
local H = math.floor(DialImages.PIECES.body[4] * K + 0.5)
local MARGIN = 8
local WAYS = { "up", "right", "down", "left" }
local USE = { up = "card", right = "gear", down = "shield", left = "item" }
local ICE = Color3.fromRGB(78, 186, 255)
local WHITE = Color3.new(1, 1, 1)
local WARN = Color3.fromRGB(255, 196, 72)
local BAD = Color3.fromRGB(255, 74, 58)
-- The figures: white hot at the top, ice at the bottom.
local COLD = ColorSequence.new(Color3.fromRGB(255, 255, 255), Color3.fromRGB(142, 214, 255))
local HOT = ColorSequence.new(Color3.fromRGB(255, 226, 214), Color3.fromRGB(255, 84, 60))
local COLD_EDGE, HOT_EDGE = Color3.fromRGB(0, 86, 190), Color3.fromRGB(150, 12, 0)

local function make(class, parent, props)
	local inst = Instance.new(class)
	for k, v in pairs(props) do inst[k] = v end
	inst.Parent = parent
	return inst
end

-- Where a piece of the device is: its middle and size, in px here.
local function at(name)
	local a = DialImages.AT[name]
	return (a[1] + a[3] / 2) * K, (a[2] + a[4] / 2) * K, a[3] * K, a[4] * K
end

function Dial.New(gui, G)
	local self = {}
	local root = make("Frame", gui, {
		Name = "Dial", Size = UDim2.fromOffset(W, H), BackgroundTransparency = 1, Visible = false,
	})
	local scale = make("UIScale", root, { Scale = 1 })

	local MIDDLE = Vector2.new(0.5, 0.5)
	local function picture(name, piece, x, y, w, h, z, parent)
		local image = make("ImageLabel", parent or root, {
			Name = name, AnchorPoint = MIDDLE, Position = UDim2.fromOffset(x, y), Size = UDim2.fromOffset(w, h),
			ZIndex = z, BackgroundTransparency = 1, BorderSizePixel = 0,
		})
		if piece then DialImages.Put(image, piece) end
		return image
	end
	-- Figures that glow.
	local function figures(name, x, y, w, h, size, align)
		local l = make("TextLabel", root, {
			Name = name, AnchorPoint = MIDDLE, Position = UDim2.fromOffset(x, y), Size = UDim2.fromOffset(w, h), ZIndex = 5,
			BackgroundTransparency = 1, Font = LOOK.font, TextSize = size, TextColor3 = WHITE, Text = "",
			TextStrokeColor3 = COLD_EDGE, TextStrokeTransparency = 0.35, TextXAlignment = align or Enum.TextXAlignment.Center,
		})
		make("UIGradient", l, { Color = COLD, Rotation = 90 })
		return l
	end
	local function heat(l, hot)
		if l:GetAttribute("Hot") == hot then return end
		l:SetAttribute("Hot", hot)
		l:FindFirstChildOfClass("UIGradient").Color = hot and HOT or COLD
		l.TextStrokeColor3 = hot and HOT_EDGE or COLD_EDGE
	end

	picture("Body", "body", W / 2, H / 2, W, H, 1)

	-- ---- the plates ----
	local plates = {}
	for _, way in ipairs(WAYS) do
		local x, y, w, h = at(way)
		local glow = picture(way .. "Lit", way, x, y, w, h, 2)
		glow.Visible = false
		-- Its key: beside the icon, or under it where the plate is narrow.
		local ix, iy, iw, ih = at("icon_" .. way)
		local tall = way == "up" or way == "down"
		local key = make("TextLabel", root, {
			Name = way .. "Key", AnchorPoint = MIDDLE, ZIndex = 5, BackgroundTransparency = 1, Font = LOOK.font, TextSize = 16, Text = "",
			Position = tall and UDim2.fromOffset(ix + iw / 2 + 12, iy) or UDim2.fromOffset(ix, iy + ih / 2 + 9), Size = UDim2.fromOffset(30, 18),
			TextColor3 = LOOK.dim, TextStrokeColor3 = Color3.new(0, 0, 0), TextStrokeTransparency = 0.4,
		})
		plates[way] = { glow = glow, key = key }
	end
	local function light(way, colour)
		local p = plates[way]
		local was = p.colour
		p.colour = colour
		p.glow.Visible = colour ~= nil
		p.key.TextColor3 = colour and WHITE or LOOK.dim
		if colour and colour ~= was then
			-- (A flash as it comes on, or changes.)
			p.glow.ImageColor3 = WHITE
			TweenService:Create(p.glow, TweenInfo.new(0.45), { ImageColor3 = colour }):Play()
		end
	end

	-- ---- the core: the card, under glass, and the ring round it ----
	local cx, cy, cw, ch = at("lens")
	local across = math.max(cw, ch)
	local card = picture("Card", nil, cx, cy, across, across, 3)
	card.Visible, card.ScaleType = false, Enum.ScaleType.Crop
	make("UICorner", card, { CornerRadius = UDim.new(0.5, 0) })
	picture("Glass", "glass", cx, cy, across + 3, across + 3, 4)
	-- The ring, in two halves: a gradient that hides half of it, turned, shows
	-- as much of each as is left.
	local rx, ry, rw, rh = at("channel")
	local ring = make("Frame", root, {
		Name = "Ring", AnchorPoint = MIDDLE, Position = UDim2.fromOffset(rx, ry), Size = UDim2.fromOffset(rw, rh), ZIndex = 3,
		BackgroundTransparency = 1, Visible = false,
	})
	local halves = {}
	for i = 0, 1 do
		-- (0: the right one, the first of it round from the top.)
		local half = make("Frame", ring, {
			Name = i == 0 and "Right" or "Left", Position = UDim2.fromOffset(i == 0 and rw / 2 or 0, 0), ZIndex = 3,
			Size = UDim2.fromOffset(rw / 2 + i, rh), BackgroundTransparency = 1, ClipsDescendants = true,       -- (a px over, so no seam shows)
		})
		local image = picture("Arc", "ring", 0, 0, rw, rh, 3, half)
		image.AnchorPoint, image.Position = Vector2.zero, UDim2.fromOffset(i == 0 and -rw / 2 or 0, 0)
		halves[i] = { image = image, turn = make("UIGradient", image, {
			Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.5, 0), NumberSequenceKeypoint.new(0.501, 1), NumberSequenceKeypoint.new(1, 1),
			}),
		}) }
	end
	local function sweep(share)
		local a = 360 * math.clamp(share, 0, 1)
		halves[0].turn.Rotation = math.min(a, 180)
		halves[1].turn.Rotation = math.max(a, 180)
	end

	-- ---- the windows ----
	local windows = {}
	for _, way in ipairs({ "up", "right", "down" }) do
		local x, y, w, h = at("window_" .. way)
		windows[way] = figures(way .. "Count", x, y, w + 8, h, way == "right" and 21 or 17)
	end
	local function window(way, what, hot)
		windows[way].Text = what or ""
		heat(windows[way], hot == true)
	end

	-- ---- the ice ----
	local sx, sy, sw, sh = at("slab")
	local mag = figures("Mag", sx - sw * 0.20, sy, sw * 0.62, sh, 62)
	local reserve = figures("Reserve", sx + sw * 0.25, sy + sh * 0.17, sw * 0.46, 34, 32)
	local pockets = {}
	for i = 1, 4 do
		local image = make("ImageLabel", root, {
			Name = "Grenade" .. i, AnchorPoint = MIDDLE, ZIndex = 5, BackgroundTransparency = 1, BorderSizePixel = 0, Visible = false, Size = UDim2.fromOffset(20, 20),
		})
		if not HudImages.Put(image, "grenade", ICE) then
			image.BackgroundTransparency, image.BackgroundColor3, image.Size = 0, ICE, UDim2.fromOffset(9, 11)
			make("UICorner", image, { CornerRadius = UDim.new(0.5, 0) })
		end
		pockets[i] = image
	end
	local pocketed = -1
	local function grenades(n)
		n = math.min(n, #pockets)
		if n == pocketed then return end
		pocketed = n
		for i, image in ipairs(pockets) do
			image.Visible = i <= n
			image.Position = UDim2.fromOffset(sx + sw * 0.25 + (i - (n + 1) / 2) * 15, sy - sh * 0.20)
		end
	end

	local function whole(n)
		if n == nil then return "" end
		if n == math.huge then return "\u{221E}" end
		return tostring(math.floor(n))
	end

	-- What the engine says is in your hands, every frame its HUD is up.
	local seen = -1
	local function ammo(now, held, count, low)
		seen = now
		local gun = held and not held.stack and held.mag ~= nil and type(held.stats) == "table" and type(held.stats.magSize) == "number" and held.stats.magSize ~= math.huge
		local a = held and held.stack and tostring(held.stack) or (gun and whole(held.mag) or "")
		if mag.Text ~= a then
			mag.Text = a
			mag.TextSize = #a > 2 and 46 or 62
		end
		local b = gun and whole(held.reserve) or ""
		if reserve.Text ~= b then reserve.Text = b end
		heat(mag, gun and low == true)
		heat(reserve, gun and held.reserve == 0)
		mag.TextTransparency = held and held.reloading and 0.35 + 0.3 * math.sin(now * 9) or 0
		grenades(count or 0)
	end
	local face = { draw = ammo }

	-- =================================================================

	local state = nil            -- what Pad last said
	local burning = nil          -- { id, seconds, till }: the card that is on
	local inside = nil           -- the one in the core

	local function core()
		local id = state and state.card or (burning and burning.id) or nil
		if id ~= inside then
			inside = id
			card.Visible = id ~= nil
			if id then
				local image, offset = CardImages.Rect(id)
				card.Image = image or ""
				card.BackgroundColor3, card.BackgroundTransparency = CardImages.Colour(id):Lerp(Color3.new(0, 0, 0), 0.5), image and 1 or 0
				-- (The square of its picture; one with a picture of its own, all of it.)
				local def = Cards.Get(id)
				local own = image == nil or def.image ~= nil
				local p = CardImages.PICTURE
				card.ImageRectOffset = own and Vector2.zero or offset + Vector2.new(p[1], p[2])
				card.ImageRectSize = own and Vector2.zero or Vector2.new(p[3], p[3])
				card.Size = UDim2.fromOffset(across * 0.4, across * 0.4)
				TweenService:Create(card, TweenInfo.new(0.3, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Size = UDim2.fromOffset(across, across) }):Play()
			end
		end
		-- One that is only burning: dimmer than one there is to burn.
		card.ImageColor3 = state and state.card and WHITE or Color3.fromRGB(150, 160, 172)
	end

	local function clock()
		if burning and burning.till <= GameClock.Now() then burning = nil end
		ring.Visible = burning ~= nil
		if burning then
			local left = burning.till - GameClock.Now()
			sweep(left / burning.seconds)
			window("up", tostring(math.ceil(left)), left < 10)
		else
			window("up", state and state.card and "1" or "")
		end
	end

	-- `s`: card (its id), mines,
	-- alt (the gun has another way of firing), shield (0 to 1), item, and
	-- key(id), what is on that arm.
	function self.Paint(s)
		local was = state
		state = s
		light("up", s.card and CardImages.Colour(s.card):Lerp(WHITE, 0.12) or nil)
		light("right", (s.alt or (s.mines or 0) > 0) and ICE or nil)
		window("right", s.alt and "ALT" or (s.mines and tostring(s.mines) or ""), not s.alt and s.mines == 0)
		windows.right.TextSize = s.alt and 13 or 21
		local colour = s.shield and (s.shield < 0.3 and BAD or (s.shield < 0.6 and WARN or ICE)) or nil
		if s.shield and was and was.shield and s.shield < was.shield then plates.down.colour = nil end     -- (hit: it flashes)
		light("down", colour)
		window("down", s.shield and tostring(math.max(math.ceil(s.shield * 100), 0)) or "", s.shield ~= nil and s.shield < 0.3)
		light("left", s.item and ICE or nil)
		for way, use in pairs(USE) do
			local key = s.key(use)
			plates[way].key.Text = #key <= 3 and key or ""
		end
		core()
		clock()
	end

	function self.Burning(id, seconds)
		if not tonumber(seconds) or not Cards.Get(id) then return end
		burning = { id = id, seconds = seconds, till = GameClock.Now() + seconds }
		for i = 0, 1 do halves[i].image.ImageColor3 = CardImages.Colour(id):Lerp(WHITE, 0.25) end
		core()
		clock()
	end

	-- One is over before its time, or all of them (nil).
	function self.Over(id)
		if burning and (id == nil or burning.id == id) then
			burning = nil
			core()
			clock()
		end
	end

	-- Bottom right; on a touch screen top right, under the top bar, where the
	-- engine has its ammo.
	function self.Layout()
		local touch = plr:GetAttribute("GlacierTouch") == true
		local cam = workspace.CurrentCamera
		local high = cam and cam.ViewportSize.Y or 900
		local s = touch and 0.5 or math.clamp(high / 900, 0.62, 1.4)
		scale.Scale = s
		if touch then
			root.AnchorPoint, root.Position = Vector2.new(1, 0), UDim2.new(1, -8, 0, 60)
			face.anchor, face.at = Vector2.new(1, 0), UDim2.new(1, -14 - W * s, 0, 6)
		else
			root.AnchorPoint, root.Position = Vector2.new(1, 1), UDim2.new(1, -MARGIN, 1, -MARGIN)
			-- (The gun's name, over the ice.)
			face.anchor, face.at = Vector2.new(1, 1), UDim2.new(1, -MARGIN - (W - sx - sw / 2 + 30) * s, 1, -MARGIN - (H - sy + sh / 2 + 10) * s)
		end
		Dial.LIFT = MARGIN + H * s
		if Dial.Moved then Dial.Moved() end
	end
	self.Layout()

	-- Up while Zombies runs and the engine's HUD is.
	local since = 0
	RunService.RenderStepped:Connect(function(dt)
		local on = ReplicatedStorage:GetAttribute("ZombiesActive") == true
		if on ~= (self.on == true) then
			self.on = on
			G.AmmoFace(on and face or nil)
		end
		root.Visible = on and os.clock() - seen < 0.3
		since += dt
		if since < 0.05 or not root.Visible then return end
		since = 0
		if burning then
			clock()
			if not burning then core() end
		end
	end)
	return self
end

return Dial
