-- ModuleScript: MenuBackdrop -- a menu's background, alive
--
-- Behind the main menu (Player/FrontMenu) and Zombies' lobby, a picture in
-- layers, each at its own depth -- back to front:
--
--   sky     space and the planet (MenuArt's sky), drifting slowly
--   halo    round the planet: its rim of light, two hex rings turning
--           opposite ways, and the glow the ice stands in
--   back    the tall shards behind (iceBack)
--   mid     chips of ice flung out from the planet, and a ring of crystal
--           slivers orbiting it (fading as they pass behind it)
--   front   the shards in front (iceFront), a glint sweeping over them now
--           and then
--   fore    embers (or snow) rising, sparks, a few big chips drifting past
--           close up
--
--   MenuBackdrop.new(host, look)   look: "zombies" (default) or "glacier"
--   fx:SetImage(id)   a whole picture (sv_zombies_lobby_image), or true for the
--                     look's own layers
--   fx:Step(dt), fx:Destroy()
--
-- Each layer shifts with the mouse by its depth (on a controller or a
-- phone, a slow sway), so the picture has depth to it.
--
-- TO THE MUSIC (MenuMusic.Loudness: the title songs): the louder it gets,
-- the brighter the glows, the faster the rings and slivers turn and the
-- faster the embers rise. ON THE BEAT (BeatTracker: the song's tempo and
-- where its beat falls, found from its hits): the rings and the front
-- shards kick, sparks flash, and every fourth beat the glint sweeps. Until
-- it has the beat (a song's first seconds), each hit does instead.
--
-- Without the layers uploaded (MenuArt at 0) the one picture stands in for
-- all three, with everything else still over it; without the sprite sheet,
-- the particles are plain shapes. An image of your own gets only the
-- embers, sparks and glow (no planet to ring). Settings > Graphics > Moving
-- menu backgrounds (cl_menu_fx) off: the picture stands still.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local ContentProvider = game:GetService("ContentProvider")

local Config = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("Config"))
local Art = require(script.Parent:WaitForChild("MenuArt"))
local Music = require(script.Parent:WaitForChild("MenuMusic"))
local BeatTracker = require(script.Parent:WaitForChild("BeatTracker"))
local TouchHud = require(script.Parent:WaitForChild("TouchHud"))

local MenuBackdrop = {}
MenuBackdrop.__index = MenuBackdrop

local function asset(v)
	if type(v) == "number" then
		return v > 0 and ("rbxassetid://" .. tostring(math.floor(v))) or nil
	end
	if type(v) == "string" and v ~= "" and v ~= "0" then
		if string.match(v, "^%d+$") then return "rbxassetid://" .. v end
		return v
	end
	return nil
end

-- The engine's glare pictures, for a sprite sheet not yet uploaded.
local FLARE = {}
do
	local mod = (ReplicatedStorage:FindFirstChild("GlacierModules") or ReplicatedStorage):FindFirstChild("FlareImages")
	local ok, data = false, nil
	if mod then ok, data = pcall(require, mod) end
	if ok and type(data) == "table" then
		for k, v in pairs(data) do FLARE[k] = asset(v) end
	end
end


local W, H = Art.size[1], Art.size[2]
local ASPECT = W / H
local OVERSCAN = 1.08   -- the picture a little bigger than the screen: room to move
local EARTH = Art.earth

-- A LOOK'S LIGHT: the ice (hot, pale, mid, dark), what rises, the planet's
-- rim, the glow the ice stands in, and chips close up (out of focus).
local LOOKS = {
	zombies = {
		hot = Color3.fromRGB(255, 150, 40), pale = Color3.fromRGB(255, 226, 170),
		mid = Color3.fromRGB(235, 96, 18), dark = Color3.fromRGB(70, 18, 4),
		ember = Color3.fromRGB(255, 140, 50), rim = Color3.fromRGB(120, 255, 160),
		under = Color3.fromRGB(255, 96, 20), near = Color3.fromRGB(150, 110, 95),
		glint = Color3.fromRGB(255, 246, 228),
	},
	glacier = {
		hot = Color3.fromRGB(110, 200, 255), pale = Color3.fromRGB(224, 246, 255),
		mid = Color3.fromRGB(30, 120, 200), dark = Color3.fromRGB(6, 24, 52),
		ember = Color3.fromRGB(200, 236, 255), rim = Color3.fromRGB(140, 220, 255),
		under = Color3.fromRGB(40, 140, 255), near = Color3.fromRGB(100, 130, 155),
		glint = Color3.fromRGB(236, 250, 255),
	},
}

-- A look's pictures: its own when all three layers are there, else
-- zombies'. `whole`: an image shown whole (SetImage) that means "the layers".
local function picturesOf(look)
	local own = type(Art[look]) == "table" and Art[look] or {}
	local lent = Art.zombies or {}
	local from = (asset(own.sky) and asset(own.iceBack) and asset(own.iceFront)) and own or lent
	return {
		sky = asset(from.sky), back = asset(from.iceBack), front = asset(from.iceFront),
		sheet = asset(from.sprites),
		base = asset(lent.base), mine = from == own,
	}
end

-- Back to front: how far each moves with the mouse (a share of the width)
-- and how much it slowly swells and settles.
local LAYERS = {
	{ name = "sky", depth = 0.006, drift = 0.015, kick = 0.004 },
	{ name = "halo", depth = 0.008, drift = 0.015, kick = 0 },
	{ name = "back", depth = 0.014, drift = 0.02, kick = 0.006 },
	{ name = "mid", depth = 0.02, drift = 0.02, kick = 0 },
	{ name = "front", depth = 0.028, drift = 0.025, kick = 0.012 },
	{ name = "fore", depth = 0.045, drift = 0.03, kick = 0 },
}

local COUNT = { chips = 24, slivers = 7, embers = 40, fore = 5, sparks = 10 }

local function rand(a, b) return a + math.random() * (b - a) end

local function make(class, parent, props)
	local inst = Instance.new(class)
	for k, v in pairs(props or {}) do inst[k] = v end
	inst.Parent = parent
	return inst
end

--=====================================================================
-- SPRITES: a cell of the sheet, else a glare picture, else a plain shape
--=====================================================================

local function cellOf(kind, variant)
	local sheet = Art.sheet
	if kind == "chip" then return sheet.chips[(variant % #sheet.chips) + 1] end
	if kind == "sliver" then return sheet.slivers[(variant % #sheet.slivers) + 1] end
	return sheet[kind]
end

local function sprite(self, kind, variant, parent, z)
	local C, SHEET = self.colours, self.pictures.sheet
	local base = { AnchorPoint = Vector2.new(0.5, 0.5), BorderSizePixel = 0, ZIndex = z or 1 }
	if SHEET then
		local c = Art.sheet.cell
		local i = cellOf(kind, variant or 0)
		local img = make("ImageLabel", parent, base)
		img.BackgroundTransparency = 1
		img.Image = SHEET
		img.ImageRectOffset = Vector2.new((i % 4) * c, math.floor(i / 4) * c)
		img.ImageRectSize = Vector2.new(c, c)
		return { gui = img, image = true, aspect = 1 }
	end
	local flare = (kind == "ember" or kind == "glow") and FLARE.glow
		or (kind == "spark" and FLARE.star) or (kind == "hex" and FLARE.hex) or nil
	if flare then
		local img = make("ImageLabel", parent, base)
		img.BackgroundTransparency = 1
		img.Image = flare
		img.ImageColor3 = kind == "ember" and C.ember or Color3.new(1, 1, 1)
		return { gui = img, image = true, aspect = 1 }
	end
	-- Plain shapes.
	local f = make("Frame", parent, base)
	f.BackgroundColor3 = Color3.new(1, 1, 1)
	if kind == "chip" or kind == "sliver" then
		-- A diamond (a turned square) or a tall sliver, shaded like the ice.
		make("UIGradient", f, {
			Rotation = 45,
			Color = ColorSequence.new({
				ColorSequenceKeypoint.new(0, C.pale),
				ColorSequenceKeypoint.new(0.45, C.hot),
				ColorSequenceKeypoint.new(0.75, C.mid),
				ColorSequenceKeypoint.new(1, C.dark),
			}),
		})
		local stroke = make("UIStroke", f, { Color = C.pale, Thickness = 1, Transparency = 0.4 })
		return { gui = f, image = false, aspect = kind == "sliver" and 0.24 or 1, stroke = stroke, turn = kind == "chip" and 45 or 0 }
	end
	if kind == "hex" then
		-- A ring.
		f.BackgroundTransparency = 1
		make("UICorner", f, { CornerRadius = UDim.new(0.5, 0) })
		local stroke = make("UIStroke", f, { Color = Color3.new(1, 1, 1), Thickness = 3, Transparency = 0.5 })
		return { gui = f, image = false, aspect = 1, ring = true, stroke = stroke }
	end
	-- A soft round dot (ember, glow, spark).
	make("UICorner", f, { CornerRadius = UDim.new(0.5, 0) })
	f.BackgroundColor3 = kind == "ember" and C.ember or Color3.new(1, 1, 1)
	return { gui = f, image = false, aspect = 1, dot = true }
end

local function setSize(s, px)
	s.gui.Size = UDim2.fromOffset(px * (s.aspect or 1), px)
end

local function setAlpha(s, a)
	a = math.clamp(a, 0, 1)
	if s.image then
		s.gui.ImageTransparency = a
	elseif s.ring then
		s.stroke.Transparency = a
	else
		-- A plain dot is harder than a soft picture: kept fainter.
		s.gui.BackgroundTransparency = s.dot and (0.35 + 0.65 * a) or a
		if s.stroke then s.stroke.Transparency = math.max(a, 0.4) end
	end
end

local function setTint(s, colour)
	if s.image then
		s.gui.ImageColor3 = colour
	elseif s.ring then
		s.stroke.Color = colour
	elseif s.dot then
		s.gui.BackgroundColor3 = colour
	end
end

--=====================================================================
-- MAKING IT
--=====================================================================

-- The look `look` really comes to: "zombies" while its own pictures are not
-- uploaded. (The main menu's colours go by it.)
function MenuBackdrop.Look(look)
	return LOOKS[look] and picturesOf(look).mine and look or "zombies"
end

function MenuBackdrop.new(host, look)
	local self = setmetatable({}, MenuBackdrop)
	look = LOOKS[look] and look or "zombies"
	self.pictures = picturesOf(look)
	-- Borrowed pictures keep their own light: blue sparks over orange ice
	-- would look like a mistake.
	self.look = self.pictures.mine and look or "zombies"
	self.colours = LOOKS[self.look]
	local C = self.colours
	self.host = host
	self.t = 0
	-- The music, heard: level (0..1, the loudness against the loudest
	-- lately), kick (1 on a beat, dying away).
	self.level, self.peak, self.kick = 0, 150, 0
	self.beat = BeatTracker.new()
	self.serial = nil
	self.par = Vector2.zero
	self.nextGlint = 4
	self.nextSpark = 1.5

	self.canvas = make("Frame", host, {
		Name = "MenuBackdrop", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5),
		BackgroundTransparency = 1, ZIndex = 1,
	})
	self.layers = {}
	for i, def in ipairs(LAYERS) do
		local f = make("Frame", self.canvas, {
			Name = def.name, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, ZIndex = i,
		})
		self.layers[def.name] = { frame = f, scale = make("UIScale", f, {}), def = def, phase = rand(0, 10) }
	end
	local function picture(layer, name, z)
		return make("ImageLabel", self.layers[layer].frame, {
			Name = name, Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Image = "", ZIndex = z or 1,
		})
	end
	self.sky = picture("sky", "Sky")
	self.iceBack = picture("back", "IceBack")
	self.iceFront = picture("front", "IceFront")
	-- The glint: the front shards again, pale, seen only through a band
	-- that sweeps across them.
	self.glint = picture("front", "Glint", 2)
	self.glint.ImageColor3 = C.glint
	self.glint.Visible = false
	self.glintBand = make("UIGradient", self.glint, {
		Rotation = 25, Offset = Vector2.new(-2, 0),
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.4, 1),
			NumberSequenceKeypoint.new(0.5, 0.25), NumberSequenceKeypoint.new(0.6, 1),
			NumberSequenceKeypoint.new(1, 1),
		}),
	})

	-- Round the Earth.
	local halo = self.layers.halo.frame
	self.under = sprite(self, "glow", 0, halo, 1)
	setTint(self.under, C.under)
	if FLARE.ring then
		self.rim = { gui = make("ImageLabel", halo, {
			AnchorPoint = Vector2.new(0.5, 0.5), BackgroundTransparency = 1, Image = FLARE.ring,
			ImageColor3 = C.rim, ZIndex = 2,
		}), image = true, aspect = 1 }
	else
		-- No glare ring: the hex ring stands in for the rim.
		self.rim = sprite(self, "hex", 0, halo, 2)
		setTint(self.rim, C.rim)
	end
	self.hexA = sprite(self, "hex", 0, halo, 3)
	self.hexB = sprite(self, "hex", 0, halo, 3)
	setTint(self.hexA, C.hot)
	setTint(self.hexB, C.pale)
	self.hexA.rot, self.hexB.rot = 0, 30

	local mid, fore = self.layers.mid.frame, self.layers.fore.frame
	self.slivers = {}
	for i = 1, COUNT.slivers do
		table.insert(self.slivers, {
			s = sprite(self, "sliver", i, mid, 3),
			a = (i - 1) / COUNT.slivers * math.pi * 2 + rand(-0.2, 0.2),
			size = rand(0.045, 0.07),
		})
	end
	self.chips = {}
	for i = 1, COUNT.chips do
		local c = { s = sprite(self, "chip", i, mid, 2) }
		self:spawnChip(c, true)
		table.insert(self.chips, c)
	end
	self.embers = {}
	for i = 1, COUNT.embers do
		local e = { s = sprite(self, "ember", 0, fore, 2) }
		self:spawnEmber(e, true)
		table.insert(self.embers, e)
	end
	self.fore = {}
	for i = 1, COUNT.fore do
		local c = { s = sprite(self, "chip", i + 3, fore, 1) }
		setTint(c.s, C.near)   -- out of focus: dimmer
		self:spawnFore(c, true)
		table.insert(self.fore, c)
	end
	self.sparks = {}
	for i = 1, COUNT.sparks do
		local k = { s = sprite(self, "spark", 0, fore, 3), life = 1, maxLife = 0 }
		k.s.gui.Visible = false
		table.insert(self.sparks, k)
	end

	self:SetImage(nil)
	return self
end

--=====================================================================
-- THE PICTURE
--=====================================================================

-- The lobby's image (sv_zombies_lobby_image, as the server sends it): the
-- picture the layers were cut from gets them, and the Earth's rings; any
-- other gets only what floats; none leaves it dark.
function MenuBackdrop:SetImage(raw)
	local id = raw == true and self.pictures.base or asset(raw)
	if self.image == id and self.set then return end
	self.set = true
	self.image = id
	self.earth = id ~= nil and id == self.pictures.base
	self.custom = id ~= nil and not self.earth
	self.layered = false
	self.loadToken = nil
	-- (The whole picture is zombies': another look starts from its own sky.)
	self.sky.Image = (self.earth and self.look ~= "zombies" and self.pictures.sky) or id or ""
	self.sky.ScaleType = self.custom and Enum.ScaleType.Crop or Enum.ScaleType.Stretch
	self.iceBack.Image, self.iceFront.Image, self.glint.Image = "", "", ""
	self.glint.Visible = false
	for _, s in ipairs({ self.rim, self.hexA, self.hexB }) do s.gui.Visible = self.earth end
	for _, v in ipairs(self.slivers) do v.s.gui.Visible = self.earth end
	-- Chips fly off the Earth, or anywhere without one.
	for _, c in ipairs(self.chips) do self:spawnChip(c, true) end
	local SKY, BACK, FRONT = self.pictures.sky, self.pictures.back, self.pictures.front
	if self.earth and SKY and BACK and FRONT then
		-- The layers once they have loaded (the one picture until then).
		local token = {}
		self.loadToken = token
		task.spawn(function()
			pcall(function() ContentProvider:PreloadAsync({ SKY, BACK, FRONT }) end)
			if self.loadToken ~= token then return end
			self.sky.Image = SKY
			self.iceBack.Image = BACK
			self.iceFront.Image = FRONT
			self.glint.Image = FRONT
			self.glint.Visible = true
			self.layered = true
		end)
	end
end

--=====================================================================
-- WHAT FLOATS
--=====================================================================

-- A chip of ice, flung out from the Earth (or up from the ice, without one).
function MenuBackdrop:spawnChip(c, anywhere)
	if self.earth then
		c.cx, c.cy = EARTH.x, EARTH.y
		c.ang = rand(0, math.pi * 2)
		c.r = rand(1.0, 1.3) * EARTH.r
	else
		c.cx, c.cy = rand(0.4, 1.0), rand(0.55, 1.0)
		c.ang = rand(-2.5, -0.6)
		c.r = 0
	end
	c.speed = rand(0.01, 0.035)
	c.size = rand(0.006, 0.02)
	c.rot, c.spin = rand(0, 360), rand(-45, 45)
	c.maxLife = rand(8, 16)
	c.life = anywhere and rand(0, c.maxLife * 0.8) or 0
	c.r += c.speed * c.life
end

function MenuBackdrop:spawnEmber(e, anywhere)
	e.x = rand(0.3, 1.0)
	e.y = anywhere and rand(0.3, 1.05) or rand(1.02, 1.08)
	e.vy = rand(0.03, 0.08)
	e.wob, e.wobF, e.wobP = rand(0.003, 0.012), rand(0.6, 1.6), rand(0, 6.28)
	e.size = rand(0.004, 0.011)
	e.flick, e.flickP = rand(3, 9), rand(0, 6.28)
	e.life, e.maxLife = 0, rand(6, 12)
end

function MenuBackdrop:spawnFore(c, anywhere)
	c.x = anywhere and rand(0.45, 1.05) or rand(1.05, 1.12)
	c.y = rand(0.15, 0.95)
	c.vx, c.vy = -rand(0.004, 0.012), -rand(0.002, 0.008)
	c.size = rand(0.035, 0.07)
	c.rot, c.spin = rand(0, 360), rand(-12, 12)
end

-- A spark: on the Earth's edge, or on the tips of the ice.
function MenuBackdrop:spark()
	for _, k in ipairs(self.sparks) do
		if k.life >= k.maxLife then
			if self.earth and math.random() < 0.5 then
				local a = rand(0, math.pi * 2)
				k.x = EARTH.x + math.cos(a) * EARTH.r / ASPECT
				k.y = EARTH.y + math.sin(a) * EARTH.r
			else
				k.x, k.y = rand(0.5, 0.97), rand(0.55, 0.85)
			end
			k.life, k.maxLife = 0, rand(0.4, 0.8)
			k.size = rand(0.025, 0.055)
			k.rot = rand(0, 90)
			k.s.gui.Visible = true
			return
		end
	end
end

--=====================================================================
-- THE MUSIC, HEARD
--=====================================================================

function MenuBackdrop:listen(dt, now)
	local ok, raw = pcall(Music.Loudness)
	raw = ok and tonumber(raw) or 0
	-- LOUDNESS against the loudest lately (so it follows any song, at any
	-- volume): the glows and the speeds.
	self.peak = math.max(raw, self.peak - self.peak * 0.12 * dt, 60)
	local norm = math.clamp(raw / self.peak, 0, 1)
	local rate = norm > self.level and 14 or 3
	self.level += (norm - self.level) * math.min(1, dt * rate)
	-- THE BEAT, on the clock the song plays by (not the game's: a hitch must
	-- not move it). A new song: found afresh.
	if Music.serial ~= self.serial then
		self.serial = Music.serial
		self.beat:Reset()
	end
	local clock = os.clock()
	local beat = self.beat:Update(raw, clock)
	local phase = self.beat:Phase(clock)
	if phase then
		-- Sure of it: the kick IS the beat -- full on it, falling away to the
		-- next -- so it pulses in time even through a quiet bar.
		self.kick = math.max(self.kick - dt * 3.2, (1 - phase) ^ 4)
	else
		self.kick = math.max(0, self.kick - dt * 3.2)
		if beat then self.kick = 1 end
	end
	if beat then
		if math.random() < 0.7 then self:spark() end
		-- The glint on the bar's first beat (every fourth).
		if self.layered and self.beat.count % 4 == 0 and now >= self.nextGlint - 6 then self.nextGlint = now end
	end
end

--=====================================================================
-- EACH FRAME
--=====================================================================

local function placeAt(s, x, y, px, rot)
	s.gui.Position = UDim2.fromScale(x, y)
	setSize(s, px)
	if rot then s.gui.Rotation = rot + (s.turn or 0) end
end

function MenuBackdrop:Step(dt)
	dt = math.min(dt, 0.1)
	self.t += dt
	local t = self.t
	local hs = self.host.AbsoluteSize
	if hs.X < 2 or hs.Y < 2 then return end
	-- The picture covering the screen, a little over.
	local cw, ch
	if hs.X / hs.Y > ASPECT then
		cw = hs.X
		ch = cw / ASPECT
	else
		ch = hs.Y
		cw = ch * ASPECT
	end
	cw *= OVERSCAN
	ch *= OVERSCAN
	self.canvas.Size = UDim2.fromOffset(cw, ch)

	local moving = Config.cl_menu_fx ~= false
	self.layers.mid.frame.Visible = moving
	self.layers.fore.frame.Visible = moving
	if moving then
		self:listen(dt, t)
	else
		self.level, self.kick = 0, 0
	end
	local lv, kk = self.level, self.kick

	-- Depth: each layer shifts with the mouse (a slow sway without one),
	-- and slowly swells and settles; the beat thumps the near ones.
	local want = Vector2.zero
	if moving then
		local last = UserInputService:GetLastInputType()
		if string.find(last.Name, "Mouse") and not TouchHud.Using() then
			local m = UserInputService:GetMouseLocation()
			local cam = workspace.CurrentCamera
			local vp = cam and cam.ViewportSize or hs
			want = Vector2.new(m.X / math.max(1, vp.X) * 2 - 1, m.Y / math.max(1, vp.Y) * 2 - 1)
		else
			want = Vector2.new(math.sin(t * 0.13), math.sin(t * 0.09 + 1) * 0.6)
		end
	end
	self.par += (want - self.par) * math.min(1, dt * 2)
	for _, L in pairs(self.layers) do
		local d = L.def
		if moving then
			L.frame.Position = UDim2.new(0.5, -self.par.X * d.depth * cw, 0.5, -self.par.Y * d.depth * cw * 0.6)
			L.scale.Scale = 1 + d.drift * (0.5 + 0.5 * math.sin(t * 0.06 + L.phase)) + d.kick * kk
		else
			L.frame.Position = UDim2.fromScale(0.5, 0.5)
			L.scale.Scale = 1
		end
	end

	-- The glow the ice stands in (any picture): brighter with the music.
	placeAt(self.under, self.earth and 0.66 or 0.62, 1.0, ch * (1.15 + 0.12 * lv + 0.08 * kk))
	setAlpha(self.under, 0.72 - 0.3 * lv - 0.12 * kk)

	if self.earth then
		local R = EARTH.r * ch
		-- The sick rim, breathing; the hex rings turning, faster with the
		-- music, kicking out on the beat.
		placeAt(self.rim, EARTH.x, EARTH.y, R * 2.16 * (1 + 0.02 * kk))
		setAlpha(self.rim, 0.78 - 0.3 * lv - 0.2 * kk + (moving and 0.06 * math.sin(t * 1.7) or 0))
		if moving then
			self.hexA.rot += dt * (7 + 28 * lv)
			self.hexB.rot -= dt * (4 + 16 * lv)
		end
		placeAt(self.hexA, EARTH.x, EARTH.y, R * 2.55 * (1 + 0.06 * kk), self.hexA.rot)
		placeAt(self.hexB, EARTH.x, EARTH.y, R * 3.05 * (1 + 0.03 * kk), self.hexB.rot)
		setAlpha(self.hexA, 0.74 - 0.28 * lv - 0.15 * kk)
		setAlpha(self.hexB, 0.86 - 0.2 * lv)

		-- The slivers orbiting it, on a tilted ring: bigger and brighter
		-- coming round the front, fading as they pass behind it.
		if moving then
			local rx, ry, tilt = EARTH.r * 1.6, EARTH.r * 0.42, -0.35
			local ct, st = math.cos(tilt), math.sin(tilt)
			local turn = dt * (0.2 + 0.55 * lv + 0.4 * kk)
			for _, v in ipairs(self.slivers) do
				v.a += turn
				local ex, ey = math.cos(v.a) * rx, math.sin(v.a) * ry
				local x, y = ex * ct - ey * st, ex * st + ey * ct
				local depth = math.sin(v.a)   -- 1: in front, -1: behind
				local px = v.size * ch * (0.75 + 0.2 * (depth + 1)) * (1 + 0.15 * kk)
				local dx, dy = -math.sin(v.a) * rx, math.cos(v.a) * ry
				local tx, ty = dx * ct - dy * st, dx * st + dy * ct
				placeAt(v.s, EARTH.x + x / ASPECT, EARTH.y + y, px, math.deg(math.atan2(ty, tx)) + 90)
				local a = 0.05 + 0.35 * math.max(0, -depth)
				if depth < 0 and math.abs(x) < EARTH.r * 0.95 then
					a = math.max(a, math.min(1, -depth * 2.5))
				end
				setAlpha(v.s, a)
			end
		end
	end
	if not moving then return end

	-- Chips of ice, flung out and spinning, faster with the music.
	local push = 1 + lv + 2 * kk
	for _, c in ipairs(self.chips) do
		c.life += dt
		c.r += c.speed * dt * push
		c.rot += c.spin * dt
		if c.life >= c.maxLife then self:spawnChip(c, false) end
		local squash = self.earth and 0.8 or 1
		local x = c.cx + math.cos(c.ang) * c.r / ASPECT
		local y = c.cy + math.sin(c.ang) * c.r * squash
		placeAt(c.s, x, y, c.size * ch, c.rot)
		local fade = math.min(1, c.life / 1.2, (c.maxLife - c.life) / 2)
		setAlpha(c.s, 1 - 0.9 * fade)
	end

	-- Embers rising, flickering, quicker with the music.
	local rise = 1 + 1.2 * lv
	for _, e in ipairs(self.embers) do
		e.life += dt
		e.y -= e.vy * dt * rise
		if e.y < 0.25 or e.life > e.maxLife then self:spawnEmber(e, false) end
		local x = e.x + math.sin(t * e.wobF + e.wobP) * e.wob / ASPECT
		placeAt(e.s, x, e.y, e.size * ch * (1 + 0.3 * kk))
		local fade = math.min(1, e.life / 1, (e.maxLife - e.life) / 1.5, (e.y - 0.25) / 0.15)
		local flick = 0.5 + 0.5 * math.sin(t * e.flick + e.flickP)
		setAlpha(e.s, 1 - math.max(0, fade) * (0.45 + 0.35 * flick + 0.2 * lv))
	end

	-- Big chips drifting past close up, out of focus.
	for _, c in ipairs(self.fore) do
		c.x += c.vx * dt
		c.y += c.vy * dt
		c.rot += c.spin * dt
		if c.x < -0.1 or c.y < -0.1 then self:spawnFore(c, false) end
		placeAt(c.s, c.x, c.y, c.size * ch, c.rot)
		setAlpha(c.s, 0.55)
	end

	-- Sparks: on the beat (listen), and now and then anyway.
	if t >= self.nextSpark then
		self.nextSpark = t + rand(1.5, 3.5)
		self:spark()
	end
	for _, k in ipairs(self.sparks) do
		if k.life < k.maxLife then
			k.life += dt
			local p = math.clamp(k.life / k.maxLife, 0, 1)
			local swell = math.sin(p * math.pi)
			placeAt(k.s, k.x, k.y, k.size * ch * swell, k.rot + p * 40)
			setAlpha(k.s, 1 - swell)
			if k.life >= k.maxLife then k.s.gui.Visible = false end
		end
	end

	-- The glint over the front shards, now and then (sooner on a big beat).
	if self.layered then
		if t >= self.nextGlint then
			self.nextGlint = t + rand(7, 11)
			self.glintAt = t
		end
		if self.glintAt then
			local p = (t - self.glintAt) / 1.6
			if p >= 1 then
				self.glintAt = nil
				self.glintBand.Offset = Vector2.new(-2, 0)
			else
				self.glintBand.Offset = Vector2.new(-1.1 + 2.2 * p, 0)
			end
		end
	end
end

function MenuBackdrop:Destroy()
	self.loadToken = nil
	self.canvas:Destroy()
end

return MenuBackdrop
