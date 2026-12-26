-- ModuleScript: ReplicatedStorage/GlacierModules/HudHolo
-- THE HOLOGRAM: the device in the corner (GlacierModules/HudDevice) made of light
-- instead of ice, with no pouch and no ball. Multiplayer has it up; any mode can, with
-- the calls it would make on the other:
--
--   local d = G.HudDevice({ gui = screenGui, look = "holo", colour = Color3 })
--   d.On  d.Plate  d.Burn  d.Flare  d.Layout  d.Room  d.Moved  d.Destroy     (HudDevice)
--   d.Plate(way, { ..., strong = true })  that plate brighter than those with something
--                                      to use: what is on, what is news
--   d.Middle({ icon, colour, pulse })  what is in the middle of the ring; nil: nothing
--   d.Jolt(much)                       it breaks up for a moment (you were hit), 0 to 1
--   d.Card                             does nothing here
--
-- What is in the gun, in figures and in a row of lights that goes out as you fire,
-- and fills again as you reload; what is left; the grenades; the gun's name. Round
-- the d-pad's four plates a scale that turns with you, its arrow at north. What Burn
-- counts down is in the middle, its seconds large, lights going out round it. It comes
-- on with a flicker, a line of light goes over it now and then, and its parts hang at
-- depths of their own (HudMotion).
--
-- ITS ICONS, by name: scores, person, drop, classes, bomb, and one for each ability
-- (GlacierModules/Abilities' keys); or your own, "rbxassetid://...". They take the
-- colour, so white ones on nothing.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Modules = script.Parent
local Config = require(Modules:WaitForChild("Config"))
local GameClock = require(Modules:WaitForChild("GameClock"))
local HoloImages = require(Modules:WaitForChild("HoloImages"))
local HudDevice = require(Modules:WaitForChild("HudDevice"))
local HudFont = require(Modules:WaitForChild("HudFont"))
local HudImages = require(Modules:WaitForChild("HudImages"))
local HudMotion = require(Modules:WaitForChild("HudMotion"))
local TouchHud = require(Modules:WaitForChild("TouchHud"))

local HudHolo = {}
HudHolo.COLOUR = Color3.fromRGB(96, 226, 255)

local plr = Players.LocalPlayer
local W = 400                               -- px across, as it is laid out below
local K = W / HoloImages.PIECES.body[3]     -- the picture's px to those
local H = math.floor(HoloImages.PIECES.body[4] * K + 0.5)
local SIZE = 0.66                          -- times that on a screen 900 high
local MARGIN = 10
local WAYS = { up = 0, right = 90, down = 180, left = 270 }
local SEGS, TICKS = 20, 24
local DARK_SEG = 0.86                       -- how clear a light that is out is
local BOOT = 0.5                            -- seconds it takes to come on
local SWEEP, SWEEP_EVERY = 0.9, 7           -- the line that goes over it, and how often
local WHITE = Color3.new(1, 1, 1)
local ICON, MIDDLE_ICON = 70, 92            -- on the picture, px

function HudHolo.Has() return HoloImages.Has() end

local function make(class, parent, props)
	local inst = Instance.new(class)
	for k, v in pairs(props) do inst[k] = v end
	inst.Parent = parent
	return inst
end

function HudHolo.New(G, o)
	if not HoloImages.Has() then return nil end
	local TINT = o.colour or HudHolo.COLOUR
	local PALE = TINT:Lerp(WHITE, 0.72)
	local FAINT = TINT:Lerp(Color3.new(0, 0, 0), 0.25)
	local BAD = HudDevice.BAD
	local HOT = BAD:Lerp(WHITE, 0.6)
	local self = { on = false, Moved = nil, ICE = TINT, WARN = HudDevice.WARN, BAD = BAD }
	local CENTRE = Vector2.new(0.5, 0.5)
	local mount = G.HudMount(o.gui, 0.75, 0.75)
	local root = make("Frame", mount, { Name = o.name or "Hologram", Size = UDim2.fromOffset(W, H), BackgroundTransparency = 1, Visible = false })
	local scale = make("UIScale", root, { Scale = 1 })
	-- (All of it: what breaks up when it is jolted.)
	local all = make("Frame", root, { Name = "All", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1 })
	local function layer(name, z, depth)
		local frame = make("Frame", all, { Name = name, Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, ZIndex = z })
		if depth ~= 0 then HudMotion.Layer(frame, depth) end
		return frame
	end
	local behind = layer("Behind", 1, -0.4)
	local body = layer("Body", 2, 0)
	local over = layer("Over", 6, 0.3)
	local front = layer("Front", 10, 0.5)

	-- HOW MUCH OF IT IS THERE: `power`, 0 to 1. Everything has a clearness of its own,
	-- which is what it has at 1.
	local power = 0
	local pictures, words = {}, {}
	local function clear(image, base)
		if pictures[image] == base then return end
		pictures[image] = base
		image.ImageTransparency = 1 - (1 - base) * power
	end
	local function picture(parent, name, piece, x, y, w, h, z, colour, base)
		local image = make("ImageLabel", parent, {
			Name = name, AnchorPoint = CENTRE, Position = UDim2.fromScale(x * K / W, y * K / H), Size = UDim2.fromScale(w * K / W, h * K / H),
			ZIndex = z, BackgroundTransparency = 1, BorderSizePixel = 0, ImageColor3 = colour or TINT,
		})
		if piece then HoloImages.Put(image, piece) end
		clear(image, base or 0)
		return image
	end
	-- (x, y, wide and high in the picture's px.)
	local function word(name, x, y, wide, high, large, align)
		local w = HudFont.New(front, {
			name = name, anchor = CENTRE, position = UDim2.fromOffset(x * K, y * K), wide = wide * K, high = high * K, z = 12, large = large, align = align or "center",
			colour = PALE, glow = TINT,
		})
		local base = 0
		w.Clear = function(c)
			base = c
			w.Fade(1 - (1 - base) * power)
		end
		w.Power = function() w.Fade(1 - (1 - base) * power) end
		table.insert(words, w)
		return w
	end
	local function strength(p)
		if p == power then return end
		power = p
		for image, base in pairs(pictures) do image.ImageTransparency = 1 - (1 - base) * p end
		for _, w in ipairs(words) do w.Power() end
	end

	local P, R = HoloImages.PIECES, HoloImages.RING
	local function spot(deg, far)
		local a = math.rad(deg)
		return R.x + math.sin(a) * far, R.y - math.cos(a) * far
	end

	local orbit = picture(behind, "Orbit", "orbit", R.x, R.y, R.orbit, R.orbit, 1, TINT, 0.25)
	picture(body, "Pane", "body", P.body[3] / 2, P.body[4] / 2, P.body[3], P.body[4], 2)

	-- ---- the plates ----
	local function icon(image, what)
		image.Visible = what ~= nil
		if what == nil then return end
		if HoloImages.Put(image, "icon_" .. tostring(what)) or HudImages.Put(image, what) then return end
		local own = string.find(tostring(what), "^rbx") ~= nil
		image.Image, image.ImageRectOffset, image.ImageRectSize = own and what or "", Vector2.zero, Vector2.zero
	end
	local plates = {}
	for way, deg in pairs(WAYS) do
		local x, y = spot(deg, R.plate)
		local lit = picture(body, way .. "Lit", "plate", x, y, P.plate[3], P.plate[4], 4, TINT, 0)
		lit.Rotation, lit.Visible = deg, false
		local ix, iy = spot(deg, R.icon)
		local sign = picture(over, way .. "Icon", nil, ix, iy, ICON, ICON, 8, FAINT, 0.55)
		sign.ScaleType, sign.Visible = Enum.ScaleType.Fit, false
		-- Its key on one side of the icon, how many on the other.
		local tall = deg % 180 == 0
		plates[way] = {
			lit = lit, icon = sign, was = nil,
			key = tall and word(way .. "Key", ix - 78, iy + 6, 58, 24) or word(way .. "Key", ix, iy - 58, 58, 24),
			count = tall and word(way .. "Count", ix + 80, iy + 6, 64, 28) or word(way .. "Count", ix, iy + 58, 64, 28),
		}
	end

	-- ---- the middle ----
	local halo = picture(behind, "Halo", "halo", R.x, R.y, 330, 330, 1, TINT, 0.6)
	local spin = picture(over, "Spin", "spin", R.x, R.y, P.spin[3] * 0.84, P.spin[4] * 0.84, 7, TINT, 0.15)
	local middle = picture(front, "Middle", nil, R.x, R.y, MIDDLE_ICON, MIDDLE_ICON, 11, PALE, 0)
	middle.ScaleType, middle.Visible = Enum.ScaleType.Fit, false
	local seconds = word("Seconds", R.x, R.y, 130, 66, true)
	local ticks = {}
	for i = 1, TICKS do
		local deg = (i - 0.5) / TICKS * 360
		local x, y = spot(deg, R.ticks)
		local tick = picture(over, "Tick" .. i, "tick", x, y, P.tick[3], P.tick[4], 7, TINT, 0)
		tick.Rotation, tick.Visible = deg, false
		ticks[i] = tick
	end

	-- ---- the ammo ----
	local mag = word("Mag", 218, 288, 196, 100, true, "right")
	local reserve = word("Reserve", 430, 310, 150, 56, true, "left")
	local pockets = {}
	for i, sort in ipairs({ "LETHAL", "TACTICAL" }) do
		local x = i == 1 and 384 or 466
		pockets[i] = { icon = word(i == 1 and "Lethal" or "Tactical", x, 226, 50, 48, true), count = word(i == 1 and "LethalCount" or "TacticalCount", x + 38, 236, 34, 28, false, "left") }
		pockets[i].icon.Set(HudFont[sort])
	end
	local function carry(i, n)
		local p = pockets[i]
		n = tonumber(n) or 0
		if p.n == n then return end
		p.n = n
		p.icon.Clear(n > 0 and 0 or 0.7)
		p.count.Set(n > 1 and tostring(math.min(n, 99)) or "")
	end
	carry(1, 0)
	carry(2, 0)
	local segs = {}
	for i = 1, SEGS do segs[i] = picture(over, "Seg" .. i, "seg", 150 + (i - 1) * 18.6, 379, P.seg[3], P.seg[4], 7, TINT, DARK_SEG) end
	local called = word("Name", 326, 149, 430, 33, false, "right")
	local sweep = picture(front, "Sweep", "sweep", 300, 176, 520, P.sweep[4], 10, TINT, 0.35)
	sweep.Visible = false

	-- A row of lights: `n` of them on, or one part of it chasing the rest.
	local lights = { n = -1, hot = nil }
	local function light(n, hot)
		if n == lights.n and hot == lights.hot then return end
		lights.n, lights.hot = n, hot
		for i, seg in ipairs(segs) do
			seg.ImageColor3 = hot and BAD or TINT
			clear(seg, i <= n and 0 or DARK_SEG)
		end
	end

	local flare, jolt, ripple = 0, 0, -100
	function self.Flare(much) flare = math.min(math.max(flare, 0) + much, 1.2) end
	function self.Jolt(much) jolt = math.clamp(math.max(jolt, tonumber(much) or 0.5), 0, 1) end

	-- What the engine says is in your hands, every frame its HUD is up.
	local seen, loaded, holding = -1, nil, nil
	local function ammo(now, held, lethal, low, tactical)
		seen = now
		local r = HudDevice.Read(held, low)
		mag.Set(r.mag)
		reserve.Set(r.reserve)
		mag.Colour(r.hot and HOT or PALE, r.hot and BAD or TINT)
		reserve.Colour(r.dry and HOT or PALE, r.dry and BAD or TINT)
		local busy = held ~= nil and held.reloading == true
		mag.Clear(busy and math.floor((0.35 + 0.3 * math.sin(now * 9)) * 20) / 20 or 0)
		if not r.gun then
			light(0, false)
		elseif busy then
			light(math.floor(now * 1.6 % 1 * (SEGS + 1)), false)
		else
			light(held.mag <= 0 and 0 or math.clamp(math.ceil(held.mag / math.max(held.stats.magSize, 1) * SEGS - 1e-6), 1, SEGS), r.hot)
		end
		carry(1, lethal)
		carry(2, tactical)
		local class = held and held.class
		if r.gun and class == holding and loaded and held.mag < loaded then self.Flare(0.22) end
		if class ~= holding then ripple = now end      -- (another gun: the line goes over it)
		loaded, holding = r.gun and held.mag or nil, class
		if string.upper(r.name) ~= string.upper(called.text) then called.Write(r.name) end
	end
	local face = { draw = ammo, names = true }

	-- =================================================================

	local burning = nil          -- { colour, seconds, till }
	local inside = nil           -- what Middle was given

	local function clock()
		if burning and burning.till <= GameClock.Now() then burning = nil end
		local left = burning and burning.till - GameClock.Now() or 0
		local lit = burning and left / burning.seconds * TICKS or 0
		for i, tick in ipairs(ticks) do
			tick.Visible = burning ~= nil
			if burning then
				tick.ImageColor3 = burning.colour
				clear(tick, 1 - math.max(math.clamp(lit - i + 1, 0, 1), 0.1))
			end
		end
		spin.Visible = burning == nil
		middle.Visible = burning == nil and inside ~= nil and inside.icon ~= nil
		seconds.Set(burning and tostring(math.ceil(left)) or "")
	end

	function self.Middle(what)
		inside = what
		icon(middle, what and what.icon)
		middle.ImageColor3 = what and what.colour or PALE
		clear(middle, 0)
		clock()
	end

	function self.Plate(way, what)
		local p = plates[way]
		if not p then return end
		what = what or {}
		local lit = what.colour
		if lit and (what.flash or not (p.was and p.was.colour)) then
			p.lit.ImageColor3 = WHITE
			TweenService:Create(p.lit, TweenInfo.new(0.45), { ImageColor3 = lit }):Play()
		elseif lit then
			p.lit.ImageColor3 = lit
		end
		p.lit.Visible = lit ~= nil
		clear(p.lit, what.strong and 0 or 0.5)
		p.was = what
		icon(p.icon, what.icon)
		p.icon.ImageColor3 = lit and lit:Lerp(WHITE, 0.8) or FAINT
		clear(p.icon, lit and 0 or 0.45)
		local key = tostring(what.key or "")
		p.key.Clear(lit and 0.12 or 0.45)
		p.key.Set(#key <= 3 and key or "")
		p.count.Colour(what.hot and HOT or PALE)
		p.count.Set(what.count or "")
	end

	function self.Burn(colour, long, _)
		long = tonumber(long)
		if colour and long and long > 0 then
			burning = { colour = colour, seconds = long, till = GameClock.Now() + long }
			seconds.Colour(colour:Lerp(WHITE, 0.6), colour)
			self.Flare(1)
		else
			burning = nil
		end
		clock()
	end

	function self.Card() end

	-- Bottom right; on a phone where its plan has it, and there its keys can be tapped.
	function self.Layout()
		local plan = TouchHud.Now()
		local cam = workspace.CurrentCamera
		local high = cam and cam.ViewportSize.Y or 900
		local s = SIZE * math.clamp(high / 900, 0.7, 1.6) * math.clamp(tonumber(Config.Values.cl_hud_device_size) or 1, 0.6, 1.6)
		scale.Scale = s
		if plan then
			TouchHud.Put(root, scale, plan.device)
			face.anchor, face.at = Vector2.new(1, 0), HudDevice.Under(plan.gun)
			self.Room = { side = 14, up = plan.device.y + plan.device.h }
		else
			root.AnchorPoint, root.Position = Vector2.new(1, 1), UDim2.new(1, -MARGIN, 1, -MARGIN)
			-- (What the engine still says about the gun: right over its name.)
			face.anchor, face.at = Vector2.new(1, 1), UDim2.new(1, -MARGIN - (W - 541 * K) * s, 1, -MARGIN - (H - 122 * K) * s)
			self.Room = { side = 20, up = MARGIN + H * s + 2 }
		end
		if self.Moved then self.Moved() end
	end
	self.Layout()
	local forget = Config.OnChange("cl_hud_device_size", function() self.Layout() end)
	local unplan = TouchHud.Connect(function() self.Layout() end)
	local keys = make("Frame", root, {
		Name = "Keys", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(R.x * K, R.y * K), Size = UDim2.fromOffset(2 * (R.plate + 40) * K, 2 * (R.plate + 40) * K),
		BackgroundTransparency = 1,
	})
	TouchHud.Dial(self, function() return root.Visible and o.gui.Enabled and keys or nil end)

	function self.On(on)
		on = on == true
		if on == self.on then return end
		self.on = on
		G.AmmoFace(on and face or nil)
		if not on then root.Visible = false end
	end

	local bootAt, turned, since = 0, 0, 0
	local loop = RunService.RenderStepped:Connect(function(dt)
		local now = os.clock()
		local up = self.on and now - seen < 0.3
		if up and not root.Visible then
			bootAt, ripple = now, now + BOOT * 0.6
			strength(0)
		end
		root.Visible = up
		if not up then return end
		-- It comes on: there and gone again a few times, more there each time.
		local p = math.clamp((now - bootAt) / BOOT, 0, 1)
		if p < 1 and math.floor((now - bootAt) * 26) % 3 == 1 then p = p * 0.25 end
		-- Jolted: thrown to one side and the other, half gone.
		if jolt > 0 then
			jolt = math.max(jolt - dt * 4, 0)
			all.Position = UDim2.fromScale((math.random() - 0.5) * 0.05 * jolt, 0)
			if math.random() < 0.5 then p = p * (1 - 0.55 * jolt) end
			if jolt == 0 then all.Position = UDim2.fromScale(0, 0) end
		end
		strength(math.floor(p * 50 + 0.5) / 50)

		flare = flare * math.exp(-4 * dt)
		turned = (turned + dt * (26 + 260 * flare)) % 360
		spin.Rotation = turned
		-- North, on the scale: the way the camera looks is up.
		local cam = workspace.CurrentCamera
		if cam then
			local at = cam.CFrame.LookVector
			orbit.Rotation = -math.deg(math.atan2(at.X, -at.Z))
		end
		local colour = burning and burning.colour or (inside and inside.pulse and inside.colour) or TINT
		if halo.ImageColor3 ~= colour then halo.ImageColor3 = colour end
		local beat = burning and math.max(1 - (burning.till - GameClock.Now()) % 1 * 2.5, 0) or (inside and inside.pulse and 0.5 + 0.5 * math.sin(now * 5) or 0.3 + 0.2 * math.sin(now * 1.7))
		clear(halo, math.floor(math.clamp(0.78 - 0.35 * beat - 0.35 * flare, 0.05, 1) * 40) / 40)
		-- The line of light, down over the ammo.
		local t = (now - ripple) / SWEEP
		if t > SWEEP_EVERY / SWEEP then ripple = now end
		sweep.Visible = t >= 0 and t <= 1
		if sweep.Visible then
			sweep.Position = UDim2.fromScale((300 - 60 * t) * K / W, (186 + 214 * t) * K / H)
			clear(sweep, 0.35 + 0.65 * math.abs(t * 2 - 1) ^ 3)
		end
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

return HudHolo
