-- ModuleScript: ReplicatedStorage/GlacierModules/HudDevice
-- THE DEVICE IN THE CORNER: your ammo and the d-pad in one, frozen over, for any
-- mode to put up (Zombies does: Systems/Zombies/Dial). While it is up the engine
-- draws no ammo of its own.
--
-- A block of ice with the ammo glowing in it -- what is in the gun, what is left, the
-- lethal grenades you carry and a pocket for tactical ones -- and the gun's name on
-- a plate over it. Clamped to that a dial, a plate for each way of the d-pad that
-- lights up while there is something to use, and in the middle a ball of energy,
-- alive all the time, that flares as you fire and takes the colour of whatever is
-- running out, its lights going out round it. On top, if you want it, a pouch with a
-- card standing in it. It hangs in front of you as the rest of the HUD does
-- (HudMotion), its parts at depths of their own.
--
-- Or, with look = "holo", THE HOLOGRAM (GlacierModules/HudHolo): the same calls on a
-- thing made of thin light, for what is not frozen over; Multiplayer has that one.
-- Or, with look = "steel", THE ENGINE'S OWN (GlacierModules/HudSteel): a field instrument,
-- up by itself where no mode has a device of its own (Player/CoreDial).
--
--   local d = G.HudDevice({ gui = screenGui, pouch = true })     nil without its pictures
--                                                                (DialImages, HoloImages,
--                                                                SteelImages)
--   d.On(true)                      up, for as long as the engine's HUD is; false: away
--   d.Plate("right", {              up, right, down or left; nil: nothing on it
--       icon = "mine",              card, mine, shield, case; one of HudImages' pieces
--                                   ("grenade", "helmet"); or your own, "rbxassetid://..."
--       colour = Color3,            alight, in this; nil: dark
--       count = "2", hot = false,   in the window beside it (left has none); hot: red
--       key = "B",                  the key it is on, up to three letters
--       flash = true })             white for a moment (it was hit, it was used)
--   d.Burn(Color3, seconds, name)   something is running out; Burn(nil): over
--   d.Card({ image, offset, size,   a card in the pouch; nil: none
--       name, colour, id })         (id: another one slides in)
--   d.Flare(0.5)                    the ball, for a moment
--   d.Middle, d.Jolt                the other two's (HudHolo); nothing on this one
--   d.Layout()                      again (how big: cl_hud_device_size), after the screen or the device changed
--   d.Room                          { side, up }: px from the right edge, and from the
--                                   bottom (on a phone from the top), that are
--                                   clear of it, for what else is in that corner
--   d.Moved = function() end        called when that has changed
--   d.Destroy()

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Modules = script.Parent
local Config = require(Modules:WaitForChild("Config"))
local DialImages = require(Modules:WaitForChild("DialImages"))
local GameClock = require(Modules:WaitForChild("GameClock"))
local HudFont = require(Modules:WaitForChild("HudFont"))
local HudImages = require(Modules:WaitForChild("HudImages"))
local HudMotion = require(Modules:WaitForChild("HudMotion"))
local TouchHud = require(Modules:WaitForChild("TouchHud"))

local HudDevice = {}

local plr = Players.LocalPlayer
local W = 400                               -- px across, as it is laid out below
local SIZE = 0.62                          -- times that on a screen 900 high
local K = W / DialImages.PIECES.body[3]     -- the picture's px to those
local H = math.floor(DialImages.PIECES.body[4] * K + 0.5)
local MARGIN = 8
local WAYS = { "up", "right", "down", "left" }
local TICKS = 24
local RATE = 12                             -- the ball's frames a second
local WHITE = Color3.new(1, 1, 1)
local OFF = Color3.fromRGB(17, 20, 25)      -- an icon cut in a dark plate
local FAINT = Color3.fromRGB(150, 180, 205)
HudDevice.ICE = Color3.fromRGB(78, 186, 255)
HudDevice.WARN = Color3.fromRGB(255, 196, 72)
HudDevice.BAD = Color3.fromRGB(255, 74, 58)
local ICE, HOT = HudFont.ICE, HudFont.HOT
local LOOKS = { holo = "HudHolo", steel = "HudSteel" }      -- (else this one)

function HudDevice.Has() return DialImages.Has() end

local function make(class, parent, props)
	local inst = Instance.new(class)
	for k, v in pairs(props) do inst[k] = v end
	inst.Parent = parent
	return inst
end

-- Where a piece of it is: its middle and size, in px here.
local function at(name)
	local a = DialImages.AT[name]
	return (a[1] + a[3] / 2) * K, (a[2] + a[4] / 2) * K, a[3] * K, a[4] * K
end

-- What to say about what is in your hands (AmmoHud's `held`): { gun = it has a
-- magazine, mag, reserve and name to write, hot = low, dry = nothing left }.
local function whole(n)
	if n == nil then return "" end
	if n == math.huge then return "\u{221E}" end
	return tostring(math.floor(n))
end
function HudDevice.Read(held, low)
	local stats = held and held.stats
	local known = type(stats) == "table"
	local gun = held ~= nil and not held.stack and held.mag ~= nil and known and type(stats.magSize) == "number" and stats.magSize ~= math.huge
	return {
		gun = gun, hot = gun and low == true, dry = gun and held.reserve == 0,
		mag = held and held.stack and tostring(held.stack) or (gun and whole(held.mag) or ""),
		reserve = gun and whole(held.reserve) or "",
		name = known and type(stats.name) == "string" and stats.name ~= "" and stats.name or tostring(held and held.class or ""),
	}
end

-- On a phone: where the engine's box goes for what it still says of the gun (its level,
-- its XP: the bottom of the box) to be in `place`, one of TouchHud's.
function HudDevice.Under(place) return UDim2.fromOffset(place.right, place.y - 58 * place.scale) end

function HudDevice.New(G, o)
	if LOOKS[o.look] then return require(Modules:WaitForChild(LOOKS[o.look])).New(G, o) end
	if not DialImages.Has() then return nil end
	local self = { on = false, Moved = nil, ICE = HudDevice.ICE, WARN = HudDevice.WARN, BAD = HudDevice.BAD }
	local MIDDLE = Vector2.new(0.5, 0.5)
	local mount = G.HudMount(o.gui, 0.75, 0.75)
	local root = make("Frame", mount, { Name = o.name or "Device", Size = UDim2.fromOffset(W, H), BackgroundTransparency = 1, Visible = false })
	local scale = make("UIScale", root, { Scale = 1 })
	-- Its parts at their depths: the card behind, the ball down in it, the figures and
	-- the icons over it.
	local function layer(name, z, depth)
		local frame = make("Frame", root, { Name = name, Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, ZIndex = z })
		if depth ~= 0 then HudMotion.Layer(frame, depth) end
		return frame
	end
	local behind = layer("Behind", 1, -0.22)
	local body = layer("Body", 3, 0)
	local deep = layer("Deep", 8, -0.28)
	local front = layer("Front", 11, 0)
	local over = layer("Over", 12, 0.26)

	local function picture(parent, name, piece, x, y, w, h, z)
		local image = make("ImageLabel", parent, {
			Name = name, AnchorPoint = MIDDLE, Position = UDim2.fromOffset(x, y), Size = UDim2.fromOffset(w, h),
			ZIndex = z, BackgroundTransparency = 1, BorderSizePixel = 0,
		})
		if piece then DialImages.Put(image, piece) end
		return image
	end
	local function words(name, x, y, wide, high, z, large, align)
		return HudFont.New(over, {
			name = name, anchor = MIDDLE, position = UDim2.fromOffset(x, y), wide = wide, high = high, z = z, large = large, align = align or "center",
		})
	end

	-- ---- the pouch, and what stands in it ----
	local P = DialImages.POUCH
	local pouch = nil
	local LIFT = 0             -- px over the dial that it all goes
	if o.pouch then
		local k = P.scale * K
		local pw, ph = DialImages.CORE_PIECES.pouch[3] * k, DialImages.CORE_PIECES.pouch[4] * k
		local px, py = P.x * K, P.y * K + ph / 2
		local lip = (P.y + P.hide[2] * P.scale) * K
		local cw = P.card * K
		local ch = cw * 341 / 204
		pouch = { x = px, up = lip - P.out * K + ch / 2, down = lip + ch / 2 + 4, w = cw, h = ch }
		picture(behind, "PouchBack", "back", px, py, pw, ph, 1)
		pouch.card = make("ImageLabel", behind, {
			Name = "Card", AnchorPoint = MIDDLE, Position = UDim2.fromOffset(px, pouch.down), Size = UDim2.fromOffset(cw, ch), ZIndex = 2,
			BackgroundTransparency = 1, BorderSizePixel = 0, Visible = false,
		})
		make("UICorner", pouch.card, { CornerRadius = UDim.new(0.04, 0) })
		picture(body, "Pouch", "pouch", px, py, pw, ph, 3)
		local n = P.name
		pouch.name = words("CardName", (P.x + (n[1] + n[3] / 2 - 160) * P.scale) * K, (P.y + (n[2] + n[4] / 2) * P.scale) * K, n[3] * k - 8, 14, 13)
		LIFT = -(lip - P.out * K)
	end

	picture(body, "Shell", "body", W / 2, H / 2, W, H, 4)

	-- ---- the plates ----
	local plates = {}
	for _, way in ipairs(WAYS) do
		local x, y, w, h = at(way)
		local glow = picture(body, way .. "Lit", way, x, y, w, h, 5)
		glow.Visible = false
		local ix, iy, iw, ih = at("icon_" .. way)
		local icon = picture(over, way .. "Icon", nil, ix, iy, iw, ih, 12)
		icon.ScaleType, icon.Visible = Enum.ScaleType.Fit, false
		-- Its key: beside the icon, or under it where the plate is narrow.
		local tall = way == "up" or way == "down"
		local key = words(way .. "Key", tall and ix + 28 or ix, tall and iy or iy + 24, 28, 12, 13)
		plates[way] = { glow = glow, icon = icon, key = key, was = nil }
		if way ~= "left" then
			local wx, wy, ww = at("window_" .. way)
			plates[way].count = words(way .. "Count", wx, wy, ww - 3, way == "right" and 17 or 15, 13)
		end
	end
	local function icon(image, what, lit)
		image.Visible = what ~= nil
		if what == nil then return end
		local piece = DialImages.ICONS[what] or (DialImages.PIECES[what] and what)
		if piece then
			DialImages.Put(image, piece)
		elseif not HudImages.Put(image, what) then
			local own = string.find(tostring(what), "^rbx") ~= nil
			image.Image, image.ImageRectOffset, image.ImageRectSize = own and what or "", Vector2.zero, Vector2.zero
		end
		image.ImageColor3, image.ImageTransparency = lit and WHITE or OFF, lit and 0 or 0.12
	end

	-- ---- the ball ----
	local cx, cy, cw, ch = at("lens")
	local across = math.max(cw, ch)
	local halo = picture(body, "Halo", "halo", cx, cy, across * 2.1, across * 2.1, 6)
	local ball = {}
	for i = 1, 4 do ball[i] = picture(deep, (i <= 2 and "Ball" or "Fire") .. i, nil, cx, cy, across - 1, across - 1, 7 + i) end
	local glass = picture(front, "Glass", "glass", cx, cy, across + 3, across + 3, 12)
	glass.ImageTransparency = 0.3
	-- (Its light, through the glass: what makes it glow.)
	local bloom = picture(front, "Bloom", "halo", cx, cy, across * 1.5, across * 1.5, 12)
	-- The lights round it, that go out as its time does: from the top, clockwise.
	local rx, ry, rw = at("channel")
	local ticks = {}
	for i = 1, TICKS do
		local a = (i - 0.5) / TICKS * 2 * math.pi
		local far = rw / 2 * 0.875
		local tick = picture(body, "Tick" .. i, "tick", rx + math.sin(a) * far, ry - math.cos(a) * far, 56 * K * 0.66, 48 * K * 0.66, 7)
		tick.Rotation, tick.Visible = math.deg(a), false
		ticks[i] = tick
	end

	-- ---- the ice ----
	local slab = DialImages.AT.slab
	local function ice(x, y) return (slab[1] + x) * K, (slab[2] + y) * K end
	local mx, my = ice(118, 121)
	local mag = words("Mag", mx, my, 186 * K, 48, 12, true, "right")
	local bx, by = ice(282, 160)
	local reserve = words("Reserve", bx, by, 112 * K, 25, 12, true, "left")
	-- A pocket each for what you throw: lethal, and tactical.
	local pockets = {}
	for i, sort in ipairs({ "LETHAL", "TACTICAL" }) do
		local x, y = ice(i == 1 and 238 or 306, 72)
		local pocket = {
			icon = words(i == 1 and "Lethal" or "Tactical", x, y, 24, 20, 12, true),
			count = words(i == 1 and "LethalCount" or "TacticalCount", x + 19, y + 4, 16, 12, 14, false, "left"),
		}
		pocket.icon.Set(HudFont[sort])
		pockets[i] = pocket
	end
	local function carry(i, n)
		local p = pockets[i]
		n = tonumber(n) or 0
		if p.n == n then return end
		p.n = n
		p.icon.Colour(n > 0 and ICE[1] or FAINT, n > 0 and ICE[2] or Color3.fromRGB(20, 60, 110))
		p.icon.Fade(n > 0 and 0 or 0.66)
		p.count.Set(n > 1 and tostring(math.min(n, 99)) or "")
	end
	carry(1, 0)
	carry(2, 0)

	-- The gun's name, on its plate.
	local nx, ny, nw = at("window_name")
	local name = words("Name", nx, ny, nw - 10, 16, 13)

	local flare = 0            -- how much brighter the ball is, for a moment
	function self.Flare(much) flare = math.min(math.max(flare, 0) + much, 1.2) end

	-- What the engine says is in your hands, every frame its HUD is up.
	local seen, loaded, holding = -1, nil, nil
	local function ammo(now, held, lethal, low, tactical)
		seen = now
		local r = HudDevice.Read(held, low)
		mag.Set(r.mag)
		reserve.Set(r.reserve)
		mag.Colour(r.hot and HOT[1] or ICE[1], r.hot and HOT[2] or ICE[2])
		reserve.Colour(r.dry and HOT[1] or ICE[1], r.dry and HOT[2] or ICE[2])
		mag.Fade(held and held.reloading and math.floor((0.35 + 0.3 * math.sin(now * 9)) * 20) / 20 or 0)
		carry(1, lethal)
		carry(2, tactical)
		-- (A shot: the ball feels it.)
		local class = held and held.class
		if r.gun and class == holding and loaded and held.mag < loaded then self.Flare(0.22) end
		loaded, holding = r.gun and held.mag or nil, class
		if string.upper(r.name) ~= string.upper(name.text) then name.Write(r.name) end
	end
	-- (`names`: the gun's name is on it, the engine says only what goes with that.)
	local face = { draw = ammo, names = true }

	-- =================================================================

	local burning = nil          -- { colour, seconds, till, name }
	local card = nil             -- what is in the pouch
	local tint = HudDevice.ICE   -- the ball's, on its way to where it is going

	local function label()
		if not pouch then return end
		local what = card or burning
		pouch.name.Colour(what and what.colour:Lerp(WHITE, 0.25) or WHITE)
		pouch.name.Set(what and what.name or "")
	end

	local function count(way, what, hot)
		local w = plates[way].count
		if not w then return end
		w.Colour(hot and Color3.fromRGB(255, 116, 92) or ICE[1])
		w.Set(what or "")
	end

	local function clock()
		if burning and burning.till <= GameClock.Now() then
			burning = nil
			label()
		end
		local left = burning and burning.till - GameClock.Now() or 0
		local lit = burning and left / burning.seconds * TICKS or 0
		for i, tick in ipairs(ticks) do
			local a = math.clamp(lit - i + 1, 0, 1)
			tick.Visible = burning ~= nil
			if burning then tick.ImageColor3, tick.ImageTransparency = burning.colour:Lerp(WHITE, 0.25), 1 - math.max(a, 0.08) end
		end
		local up = plates.up.was
		if burning then
			count("up", tostring(math.ceil(left)), left < 10)
		else
			count("up", up and up.count or "", up and up.hot)
		end
	end

	function self.Plate(way, what)
		local p = plates[way]
		if not p then return end
		what = what or {}
		local lit = what.colour
		if lit and (what.flash or not (p.was and p.was.colour)) then
			p.glow.ImageColor3 = WHITE
			TweenService:Create(p.glow, TweenInfo.new(0.45), { ImageColor3 = lit }):Play()
			self.Flare(0.5)
		elseif lit then
			p.glow.ImageColor3 = lit
		end
		p.glow.Visible = lit ~= nil
		p.was = what
		icon(p.icon, what.icon, lit ~= nil)
		local key = tostring(what.key or "")
		p.key.Colour(lit and WHITE or FAINT)
		p.key.Set(#key <= 3 and key or "")
		if way == "up" then clock() else count(way, what.count, what.hot) end
	end

	function self.Burn(colour, seconds, called)
		seconds = tonumber(seconds)
		if colour and seconds and seconds > 0 then
			burning = { colour = colour, seconds = seconds, till = GameClock.Now() + seconds, name = called or "" }
			self.Flare(1)
		else
			burning = nil
		end
		label()
		clock()
	end

	function self.Middle() end
	function self.Jolt() end

	function self.Card(what)
		if not pouch then return end
		local was = card
		card = what
		label()
		local image = pouch.card
		if what then
			image.Image = what.image or ""
			image.ImageRectOffset, image.ImageRectSize = what.offset or Vector2.zero, what.size or Vector2.zero
			image.BackgroundColor3, image.BackgroundTransparency = what.colour:Lerp(Color3.new(0, 0, 0), 0.5), what.image and 1 or 0
			if was and was.id == what.id then return end
			-- (Down into it from above.)
			image.Visible, image.ImageTransparency = true, 0
			image.Position = UDim2.fromOffset(pouch.x, pouch.up - 26)
			TweenService:Create(image, TweenInfo.new(0.35, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Position = UDim2.fromOffset(pouch.x, pouch.up) }):Play()
		elseif was then
			-- (Taken out of it.)
			TweenService:Create(image, TweenInfo.new(0.25), { Position = UDim2.fromOffset(pouch.x, pouch.up - 40), ImageTransparency = 1, BackgroundTransparency = 1 }):Play()
			task.delay(0.26, function()
				if card == nil then image.Visible = false end
			end)
		end
	end

	-- Bottom right; on a phone where its plan has it, and there its keys can be tapped.
	function self.Layout()
		local plan = TouchHud.Now()
		local cam = workspace.CurrentCamera
		local high = cam and cam.ViewportSize.Y or 900
		local s = SIZE * math.clamp(high / 900, 0.7, 1.6) * math.clamp(tonumber(Config.Values.cl_hud_device_size) or 1, 0.6, 1.6)
		scale.Scale = s
		local iceX = (DialImages.AT.window_name[1] + DialImages.AT.window_name[3]) * K
		local iceY = (DialImages.AT.window_name[2] - 36) * K        -- (over its plate, the gun's level between)
		local side = pouch and (P.x - (160 - P.hide[1]) * P.scale) * K or W
		if plan then
			-- (Its place is for all of it, the pouch and what stands in it.)
			local at = pouch and plan.deep or plan.device
			TouchHud.Put(root, scale, at)
			root.Position = UDim2.fromOffset(at.right, at.y + LIFT * at.scale)
			face.anchor, face.at = Vector2.new(1, 0), HudDevice.Under(pouch and plan.deepgun or plan.gun)
			self.Room = { side = 14, up = at.y + at.h }
		else
			root.AnchorPoint, root.Position = Vector2.new(1, 1), UDim2.new(1, -MARGIN, 1, -MARGIN)
			-- (What the engine still says about the gun: right over its name.)
			face.anchor, face.at = Vector2.new(1, 1), UDim2.new(1, -MARGIN - (W - iceX) * s, 1, -MARGIN - (H - iceY) * s)
			self.Room = pouch and { side = MARGIN + (W - side) * s + 8, up = MARGIN + (H - iceY) * s + 32 } or { side = 20, up = MARGIN + H * s + 2 }
		end
		if self.Moved then self.Moved() end
	end
	self.Layout()
	local forget = Config.OnChange("cl_hud_device_size", function() self.Layout() end)
	local unplan = TouchHud.Connect(function() self.Layout() end)
	local ringX, _, ringW = at("right")
	local reach = ringX + ringW / 2 - cx
	local keys = make("Frame", root, {
		Name = "Keys", AnchorPoint = MIDDLE, Position = UDim2.fromOffset(cx, cy), Size = UDim2.fromOffset(2 * reach, 2 * reach), BackgroundTransparency = 1,
	})
	TouchHud.Dial(self, function()
		if not (root.Visible and o.gui.Enabled) then return nil end
		return keys, pouch and pouch.card.Visible and pouch.card or nil
	end)

	function self.On(on)
		on = on == true
		if on == self.on then return end
		self.on = on
		G.AmmoFace(on and face or nil)
		if not on then root.Visible = false end
	end

	local began, since = os.clock(), 0
	local loop = RunService.RenderStepped:Connect(function(dt)
		local now = os.clock()
		root.Visible = self.on and now - seen < 0.3
		if not root.Visible then return end
		-- The ball: from one frame into the next; quicker with something running out.
		flare = flare * math.exp(-4 * dt)
		local to = burning and burning.colour or HudDevice.ICE
		tint = tint:Lerp(to, 1 - math.exp(-6 * dt))
		began = began - dt * ((burning and 0.7 or 0) + flare)       -- (that much further on)
		local t = (now - began) * RATE
		local i = math.floor(t)
		local part = t - i
		local bright = tint:Lerp(WHITE, math.clamp(0.10 + flare * 0.5, 0, 0.7))
		for n = 1, 2 do
			local fade = n == 1 and 0 or 1 - part
			DialImages.Frame(ball[n], i + n - 1)
			ball[n].ImageColor3, ball[n].ImageTransparency = bright, fade
			DialImages.Frame(ball[n + 2], i + n - 1, true)
			ball[n + 2].ImageTransparency = n == 1 and part or 1 - part
		end
		local breath = 0.5 + 0.5 * math.sin(now * 2.1)
		local dim = 0.14 * breath + 0.3 * flare + (burning and 0.1 or 0)
		halo.ImageColor3, bloom.ImageColor3 = tint, tint:Lerp(WHITE, 0.15 + 0.3 * math.min(flare, 1))
		halo.ImageTransparency = math.clamp(0.38 - dim, 0.05, 1)
		bloom.ImageTransparency = math.clamp(0.44 - dim, 0.08, 1)
		since = since + dt
		if since < 0.05 or not burning then return end
		since = 0
		clock()
	end)

	function self.Destroy()
		self.On(false)
		loop:Disconnect()
		if forget then forget() end
		unplan()
		TouchHud.Dial(self, nil)
		mount:Destroy()
	end
	return self
end

return HudDevice
