-- ModuleScript: ReplicatedStorage/GlacierModules/HudSteel
-- THE ENGINE'S OWN DIAL: the device in the corner (GlacierModules/HudDevice) as a field
-- instrument, worn paint on steel. Player/CoreDial has it up wherever no game mode has a
-- device of its own; a mode can have it too, with the calls it would make on the others:
--
--   local d = G.HudDevice({ gui = screenGui, look = "steel" })
--   d.On  d.Plate  d.Burn  d.Flare  d.Layout  d.Room  d.Moved  d.Destroy     (HudDevice)
--   d.Plate(way, { ..., strong = true })   that key's lamp bright: what is on
--   d.Middle({ icon, colour })             over the compass; nil: the compass alone
--   d.Jolt(much)                           it is knocked: the compass swings, 0 to 1
--   d.Card                                 does nothing here
--   d.Show(what)                           on its counters, in its slot and on its tape
--                                          what a pack counts, in place of the gun's (nil:
--                                          the gun's again): { have, of, name, warn = "low"
--                                          or "out", rounds = { Color3, ... }, round = a
--                                          piece of its look's }
--
-- COUNTERS: what is in the gun and what is left, on wheels that roll round to it as an
-- odometer's do. THE SLOT under them holds the rounds themselves, of the kind the gun
-- fires (HudImages): they feed along toward the ring as you shoot, and drop in as you
-- reload; a magazine longer than the slot has one stand for several. TWO POCKETS for
-- grenades. THE NAME on a strip of label tape. A LAMP that blinks red when it is low.
-- THE COMPASS turns as the camera does, on a pivot: it swings past and settles, and a
-- shot shakes it. What Burn counts down is over it, lights going out round it.
--
-- ITS ICONS, by name: scores, person, drop, torch, inspect, classes, bomb, spare, frag,
-- smoke; or your own, "rbxassetid://...", white on nothing. A list of them is the first
-- there is. `skin` (SteelImages.Skin) draws all of it in other pictures.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Modules = script.Parent
local Config = require(Modules:WaitForChild("Config"))
local GameClock = require(Modules:WaitForChild("GameClock"))
local HudDevice = require(Modules:WaitForChild("HudDevice"))
local HudImages = require(Modules:WaitForChild("HudImages"))
local HudKit = require(Modules:WaitForChild("HudKit"))
local HudMotion = require(Modules:WaitForChild("HudMotion"))
local SteelImages = require(Modules:WaitForChild("SteelImages"))
local TouchHud = require(Modules:WaitForChild("TouchHud"))

local HudSteel = {}
HudSteel.LAMP = Color3.fromRGB(255, 190, 96)

local plr = Players.LocalPlayer
local W = 400                               -- px across, as it is laid out below
local K = W / SteelImages.PIECES.body[3]    -- the picture's px to those
local H = math.floor(SteelImages.PIECES.body[4] * K + 0.5)
local SIZE = 0.64                          -- times that on a screen 900 high
local MARGIN = 8
local WAYS = { up = 0, right = 90, down = 180, left = 270 }
local TICKS = 24
local IVORY = Color3.fromRGB(236, 229, 208)
local FAINT = Color3.fromRGB(122, 122, 114)
local RED = Color3.fromRGB(255, 70, 44)
local WHITE = Color3.new(1, 1, 1)
local ZERO = Color3.fromRGB(120, 120, 120)  -- a wheel's 0 before the number
local LOW = Color3.fromRGB(255, 92, 66)     -- its figures, when it is
local ICON, MIDDLE_ICON = 66, 92            -- on the picture, px
local ROUND, GAP = 52, 2                    -- a round in the slot, how high; and between two
local ROLL = 17                             -- how fast a wheel comes round, and
local FEED = 20                             -- the rounds move up
local FILL, STAGGER = 0.14, 0.010           -- a new one drops in, each that much after the last
local SWING, DAMP = 1.5, 0.34               -- the compass: times a second, how soon it is still

function HudSteel.Has() return SteelImages.Has() end

local function make(class, parent, props)
	local inst = Instance.new(class)
	for k, v in pairs(props) do inst[k] = v end
	inst.Parent = parent
	return inst
end

-- How many rounds of `shape` (wide for one high) the slot takes of a magazine of `size`,
-- and how many each of them stands for.
function HudSteel.Slot(size, shape, long)
	local wide = math.max(ROUND * shape, 4)
	local room = math.max(math.floor((long + GAP) / (wide + GAP)), 1)
	local shown = math.clamp(math.floor(size), 1, room)
	return shown, size / shown, wide
end

-- ...and of things that are carried, not fired: one for each as long as they fit, and the
-- slot full of them from there on. How many there is room for, how many are in it, and
-- how many each of those stands for.
function HudSteel.Count(have, of, shape, long)
	local room = math.min(math.max(of or have, have, 1), (HudSteel.Slot(1000, shape, long)))
	local lie = math.min(have, room)
	return room, lie, math.max(have / room, 1)
end

-- The way round from one figure to another: the short one.
function HudSteel.Turn(from, to)
	return (to - from + 5) % 10 - 5
end

function HudSteel.New(G, o)
	local SteelImages = o.skin and SteelImages.Skin(o.skin) or SteelImages
	if not SteelImages.Has() then return nil end
	local LAMP = o.colour or HudSteel.LAMP
	local self = { on = false, Moved = nil, ICE = LAMP, WARN = HudDevice.WARN, BAD = RED }
	local CENTRE = Vector2.new(0.5, 0.5)
	local P, AT, R = SteelImages.PIECES, SteelImages.AT, SteelImages.RING
	local mount = G.HudMount(o.gui, 0.75, 0.75)
	local root = make("Frame", mount, { Name = o.name or "Instrument", Size = UDim2.fromOffset(W, H), BackgroundTransparency = 1, Visible = false })
	local scale = make("UIScale", root, { Scale = 1 })
	local all = make("Frame", root, { Name = "All", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, ZIndex = 1 })
	local over = make("Frame", all, { Name = "Over", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, ZIndex = 9 })
	HudMotion.Layer(over, 0.12)

	-- (x, y, w and h in the picture's px, x and y its middle.)
	local function picture(parent, name, piece, x, y, w, h, z, colour)
		local image = make("ImageLabel", parent, {
			Name = name, AnchorPoint = CENTRE, Position = UDim2.fromScale(x * K / W, y * K / H), Size = UDim2.fromScale(w * K / W, h * K / H),
			ZIndex = z, BackgroundTransparency = 1, BorderSizePixel = 0, ImageColor3 = colour or WHITE,
		})
		if piece then SteelImages.Put(image, piece) end
		return image
	end
	local function text(name, x, y, w, h, size, z, align)
		return make("TextLabel", over, {
			Name = name, AnchorPoint = CENTRE, Position = UDim2.fromOffset(x * K, y * K), Size = UDim2.fromOffset(w * K, h * K), ZIndex = z,
			BackgroundTransparency = 1, Font = HudImages.Look.font, TextSize = size, TextColor3 = IVORY, TextStrokeTransparency = 0.55, Text = "",
			TextXAlignment = align or Enum.TextXAlignment.Center,
		})
	end
	local function say(label, s)
		if label.Text ~= s then label.Text = s end
	end
	picture(all, "Case", "body", P.body[3] / 2, P.body[4] / 2, P.body[3], P.body[4], 2)

	-- ---- the counters ----
	local function counter(name)
		local at = AT[name]
		local wide = at[3] / 3
		local tall = at[4] / (wide / P.wheel[3])      -- how much of the strip shows
		local c = { wheels = {}, value = nil }
		for i = 1, 3 do
			local x, y = at[1] + (i - 0.5) * wide, at[2] + at[4] / 2
			local wheel = picture(all, name .. i, "blank", x, y, wide, at[4], 3)
			picture(all, name .. "Curve" .. i, "curve", x, y, wide, at[4], 5)
			c.wheels[i] = { image = wheel, at = 0, to = nil, tall = tall }
		end
		c.endless = picture(all, name .. "Endless", "endless", at[1] + at[3] / 2, at[2] + at[4] / 2, at[3], at[4], 4)
		c.endless.Visible = false
		return c
	end
	local function turnTo(w)
		w.image.ImageRectOffset = Vector2.new(P.wheel[1], P.wheel[2] + SteelImages.WHEEL.first + (w.at % 10) * SteelImages.WHEEL.step - w.tall / 2)
	end
	-- `value`: a number, math.huge, or nil (nothing on it). Wheels that had nothing on
	-- them come up as they are to be; the rest roll.
	local function count(c, value, colour)
		if value ~= c.value then
			c.value = value
			c.endless.Visible = value == math.huge
			local n = value and value ~= math.huge and math.clamp(math.floor(value), 0, 999) or nil
			for i, w in ipairs(c.wheels) do
				local part = 10 ^ (3 - i)
				local to = n and math.floor(n / part) % 10 or nil
				w.lead = n ~= nil and i < 3 and n < part
				if to and not w.to then
					w.image.ImageRectSize = Vector2.new(P.wheel[3], w.tall)
					w.at = to
					turnTo(w)
				elseif not to and w.to then
					SteelImages.Put(w.image, "blank")
				end
				w.to = to
			end
			c.colour = nil
		end
		if colour ~= c.colour then
			c.colour = colour
			for _, w in ipairs(c.wheels) do w.image.ImageColor3 = w.lead and ZERO or colour end
		end
	end
	local function roll(c, k)
		for _, w in ipairs(c.wheels) do
			if w.to and w.at ~= w.to then
				local left = HudSteel.Turn(w.at, w.to)
				w.at = math.abs(left) < 0.015 and w.to or w.at + left * k
				turnTo(w)
			end
		end
	end
	local mag, reserve = counter("mag"), counter("reserve")

	-- ---- the pockets ----
	local pockets = {}
	for i, sort in ipairs({ "lethal", "tactical" }) do
		local at = AT[sort]
		local x, y = at[1] + at[3] / 2, at[2] + at[4] / 2
		pockets[i] = {
			icon = picture(all, i == 1 and "Lethal" or "Tactical", i == 1 and "frag" or "smoke", x, y, 54, 54, 4, IVORY),
			count = text(i == 1 and "LethalCount" or "TacticalCount", x + 12, y + 22, 36, 34, 15, 12, Enum.TextXAlignment.Right),
		}
	end
	local function carry(i, n)
		local p = pockets[i]
		n = tonumber(n) or 0
		if p.n == n then return end
		p.n = n
		p.icon.ImageTransparency = n > 0 and 0 or 0.84
		p.count.Text = n > 1 and tostring(math.min(n, 99)) or ""
	end
	carry(1, 0)
	carry(2, 0)

	-- ---- the slot ----
	-- The rounds stand on a belt, the next to be fired at its right end. Firing moves the
	-- belt that much to the right, and what goes past the end is gone.
	local S = AT.slot
	local belt = make("Frame", all, { Name = "Belt", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, ZIndex = 3 })
	local rounds, cut = {}, {}
	local load = { key = nil, shown = 0, each = 1, wide = 0, feed = 0, to = 0, last = nil, filled = nil }
	local function lay(kind, size)
		local own = P[kind]
		local shown, each, wide = HudSteel.Slot(size, own and own[3] / own[4] or HudImages.Shape(kind), S[3] - 10)
		load.shown, load.each, load.wide = shown, each, wide
		for i = 1, math.max(shown, #rounds) do
			local round = rounds[i]
			if not round and i <= shown then
				round = picture(belt, "Round" .. i, nil, 0, 0, 10, 10, 3)
				rounds[i] = round
			end
			if i <= shown then
				round.ImageColor3 = WHITE
				if not (own and SteelImages.Put(round, kind)) and not HudImages.Put(round, kind) then
					-- (No picture of that kind: a plain block, its corners off.)
					round.Image, round.BackgroundTransparency, round.BackgroundColor3 = "", 0, Color3.fromRGB(200, 152, 70)
					cut[i] = cut[i] or make("UICorner", round, { Name = "Cut", CornerRadius = UDim.new(0.18, 0) })
				elseif cut[i] then
					cut[i]:Destroy()
					cut[i] = nil
				end
				round.Size = UDim2.fromScale(wide * K / W, ROUND * K / H)
			else
				round.Visible = false
			end
		end
	end
	local function stand(i, lift, clear)
		local round = rounds[i]
		round.Position = UDim2.fromScale((S[1] + S[3] - 5 - load.wide / 2 - (i - 1) * (load.wide + GAP)) * K / W, (S[2] + S[4] / 2 - lift) * K / H)
		round.ImageTransparency = clear
		if round.Image == "" then round.BackgroundTransparency = clear end
	end
	-- Which are there, and how far the first has gone.
	local function show()
		belt.Position = UDim2.fromScale(load.feed * (load.wide + GAP) * K / W, 0)
		local gone = math.floor(load.feed)
		for i = 1, load.shown do rounds[i].Visible = i > gone end
		local first = rounds[gone + 1]
		if first and gone < load.shown then
			local clear = load.feed - gone
			first.ImageTransparency = clear
			if first.Image == "" then first.BackgroundTransparency = clear end
		end
	end
	local function rack(now, class, kind, size, held)
		if not size then
			if load.key then
				load.key = nil
				for i = 1, load.shown do rounds[i].Visible = false end
				load.shown = 0
			end
			return
		end
		size = math.max(size, held, 1)
		local key = tostring(class) .. "|" .. kind .. "|" .. size
		if key ~= load.key then
			load.key = key
			lay(kind, size)
			load.last, load.to = 0, load.shown      -- (all of it drops in)
			load.feed = load.shown
			-- (Nothing in it, and nothing to drop in: none of them is seen.)
			for i = 1, load.shown do stand(i, 0, 1) end
			show()
		end
		if held == load.last then return end
		local to = load.shown - held / load.each
		if held > load.last then
			-- MORE: they drop in behind those there were.
			load.filled = { at = now, from = math.ceil(load.shown - load.to) }
			load.feed = to
			for i = 1, load.shown do stand(i, 0, 0) end
			show()
		end
		load.last, load.to = held, to
	end
	local function feed(now, dt)
		if load.shown == 0 then return end
		if load.feed ~= load.to then
			local left = load.to - load.feed
			load.feed = math.abs(left) < 0.02 and load.to or load.feed + left * (1 - math.exp(-FEED * dt))
			show()
		end
		local f = load.filled
		if f then
			local base, busy = math.floor(load.feed), false
			for i = base + 1 + f.from, load.shown do
				local t = math.clamp((now - f.at - (i - base - 1 - f.from) * STAGGER) / FILL, 0, 1)
				if t < 1 then busy = true end
				stand(i, 16 * (1 - t) ^ 2, 1 - t)
			end
			if not busy then load.filled = nil end
		end
	end

	-- ---- the tape ----
	local T = AT.tape
	local tape = make("Frame", all, { Name = "Tape", AnchorPoint = CENTRE, BackgroundTransparency = 1, ZIndex = 3 })
	local ends = {}
	for i = 1, 2 do
		ends[i] = make("ImageLabel", tape, { Name = "End" .. i, BackgroundTransparency = 1, BorderSizePixel = 0, ZIndex = 3 })
		SteelImages.Put(ends[i], "tape_end")
	end
	ends[2].Rotation = 180
	local letters, called, stuck = {}, nil, -10
	local tapeHigh = (T[4] - 2) * K
	local endWide = P.tape_end[3] / P.tape_end[4] * tapeHigh
	local function label(name, now)
		if name == called then return end
		called, stuck = name, now
		local list = {}
		for c in string.gmatch(string.upper(name), "[%z\1-\127\194-\244][\128-\191]*") do list[#list + 1] = c end
		local room = T[3] * K - endWide * 2
		local wide = #list > 0 and math.min(tapeHigh * SteelImages.TAPE.w / SteelImages.TAPE.h, room / #list) or 0
		tape.Visible = #list > 0
		tape.Size = UDim2.fromOffset(wide * #list + endWide * 2, tapeHigh)
		for i = 1, math.max(#list, #letters) do
			local image = letters[i]
			if not image then
				image = make("ImageLabel", tape, { Name = "Letter" .. i, BackgroundTransparency = 1, BorderSizePixel = 0, ZIndex = 3 })
				letters[i] = image
			end
			image.Visible = i <= #list
			if i <= #list then
				SteelImages.Letter(image, list[i])
				-- (A hair wider than it is: no seams.)
				image.Position, image.Size = UDim2.fromOffset(endWide + (i - 1) * wide, 0), UDim2.new(0, wide + 0.4, 1, 0)
			end
		end
		ends[1].Position, ends[1].Size = UDim2.fromOffset(0, 0), UDim2.new(0, endWide + 0.4, 1, 0)
		ends[2].Position, ends[2].Size = UDim2.new(1, -endWide, 0, 0), UDim2.new(0, endWide, 1, 0)
		tape.Rotation = (#list * 37 % 5 - 2) * 0.22         -- (stuck on by hand)
	end
	local function stick(now)
		local t = math.clamp((now - stuck) / 0.16, 0, 1)
		if t == 1 and stuck < 0 then return end
		if t == 1 then stuck = -10 end
		tape.Position = UDim2.fromOffset(T[1] * K + tape.Size.X.Offset / 2 - 10 * (1 - t) ^ 2, (T[2] + T[4] / 2) * K)
	end

	-- ---- the lamp ----
	local L = AT.lamp
	local lamp = picture(all, "Lamp", "lamp", L[1] + L[3] / 2, L[2] + L[4] / 2, 74, 74, 4, RED)
	lamp.Visible = false

	-- ---- the keys ----
	local function spot(deg, far)
		local a = math.rad(deg)
		return R.x + math.sin(a) * far, R.y - math.cos(a) * far
	end
	local function icon(image, what)
		image.Visible = what ~= nil
		if what == nil then return end
		if type(what) == "table" then
			for i, one in ipairs(what) do
				if i == #what or P["icon_" .. one] or P[one] or HudKit.Has() and HudKit.PIECES["icon_" .. one] or string.find(one, "^rbx") then
					what = one
					break
				end
			end
		end
		if SteelImages.Put(image, "icon_" .. tostring(what)) or SteelImages.Put(image, what) or HudImages.Put(image, what) or HudKit.Put(image, "icon_" .. tostring(what)) then return end
		local own = string.find(tostring(what), "^rbx") ~= nil
		image.Image, image.ImageRectOffset, image.ImageRectSize = own and what or "", Vector2.zero, Vector2.zero
	end
	local plates = {}
	for way, deg in pairs(WAYS) do
		local x, y = spot(deg, R.key)
		local lit = picture(all, way .. "Lit", "key", x, y, P.key[3], P.key[4], 3, LAMP)
		lit.Rotation, lit.Visible = deg, false
		local ix, iy = spot(deg, R.icon)
		local sign = picture(over, way .. "Icon", nil, ix, iy, ICON, ICON, 10, FAINT)
		sign.ScaleType, sign.Visible = Enum.ScaleType.Fit, false
		-- Its key on one side of the icon, how many on the other.
		local tall = deg % 180 == 0
		plates[way] = {
			lit = lit, icon = sign, was = nil,
			key = tall and text(way .. "Key", ix - 66, iy + 3, 56, 32, 13, 11) or text(way .. "Key", ix, iy - 50, 60, 32, 13, 11),
			count = tall and text(way .. "Count", ix + 66, iy + 3, 60, 34, 15, 11) or text(way .. "Count", ix, iy + 50, 60, 34, 15, 11),
		}
	end

	-- ---- the compass, and what stands over it ----
	local card = picture(all, "Compass", "card", R.x, R.y, R.card, R.card, 4)
	local ticks = {}
	for i = 1, TICKS do
		local deg = (i - 0.5) / TICKS * 360
		local x, y = spot(deg, R.ticks)
		local tick = picture(all, "Tick" .. i, "tick", x, y, P.tick[3] * 0.8, P.tick[4] * 0.8, 6, LAMP)
		tick.Rotation, tick.Visible = deg, false
		ticks[i] = tick
	end
	local middle = picture(all, "Middle", nil, R.x, R.y, MIDDLE_ICON, MIDDLE_ICON, 7, IVORY)
	middle.ScaleType, middle.Visible = Enum.ScaleType.Fit, false
	local seconds = text("Seconds", R.x, R.y, 150, 90, 36, 11)
	picture(over, "Glass", "glass", R.x, R.y, R.glass, R.glass, 12)

	local flare, knock = 0, 0
	function self.Flare(much) flare = math.min(math.max(flare, 0) + much, 1.2) end
	function self.Jolt(much) knock = knock + math.clamp(tonumber(much) or 0.5, 0, 1) end

	-- What the engine says is in your hands, every frame its HUD is up.
	local seen, holding, loaded = -1, nil, nil
	local warn = nil
	local told = nil
	function self.Show(what) told = what end
	-- What a pack counts: how many there are, of how many, each in its own colour.
	local function counted(now)
		local have, of = math.max(math.floor(tonumber(told.have) or 0), 0), tonumber(told.of)
		count(mag, have, told.warn == "low" and LOW or WHITE)
		count(reserve, of, told.warn == "out" and LOW or WHITE)
		local kind = told.round or "rifle"
		local own = P[kind]
		local room, lie, each = math.max(of or have, 1), have, 1
		if told.rounds then room, lie, each = HudSteel.Count(have, of, own and own[3] / own[4] or HudImages.Shape(kind), S[3] - 10) end
		rack(now, "told", kind, room, lie)
		for j, colour in ipairs(told.rounds or {}) do
			local round = rounds[load.shown - lie + math.ceil(j / each)]
			if round and round.ImageColor3 ~= colour then round.ImageColor3 = colour end
			if round and round.Image == "" then round.BackgroundColor3 = colour end
		end
		warn, holding, loaded = told.warn, nil, nil
		label(told.name or "", now)
	end
	local function ammo(now, held, lethal, low, tactical)
		seen = now
		if told then
			carry(1, lethal)
			carry(2, tactical)
			return counted(now)
		end
		local r = HudDevice.Read(held, low)
		count(mag, held and held.stack or (r.gun and held.mag or nil), r.hot and LOW or WHITE)
		count(reserve, r.gun and (held.reserve or 0) or nil, r.dry and LOW or WHITE)
		rack(now, held and held.class, held and held.kind or "rifle", r.gun and held.stats.magSize or nil, r.gun and held.mag or 0)
		carry(1, lethal)
		carry(2, tactical)
		warn = r.hot and (r.dry and held.mag <= 0 and "out" or "low") or nil
		local class = held and held.class
		if r.gun and class == holding and loaded and held.mag < loaded then self.Flare(0.3) end
		holding, loaded = class, r.gun and held.mag or nil
		label(r.name, now)
	end
	local face = { draw = ammo, names = true }

	-- =================================================================

	local burning, inside = nil, nil      -- { colour, seconds, till }; what Middle was given

	local function clock()
		if burning and burning.till <= GameClock.Now() then burning = nil end
		local left = burning and burning.till - GameClock.Now() or 0
		local lit = burning and left / burning.seconds * TICKS or 0
		for i, tick in ipairs(ticks) do
			tick.Visible = burning ~= nil
			if burning then
				tick.ImageColor3 = burning.colour
				tick.ImageTransparency = 1 - math.max(math.clamp(lit - i + 1, 0, 1), 0.12)
			end
		end
		middle.Visible = burning == nil and inside ~= nil and inside.icon ~= nil
		local covered = burning ~= nil or middle.Visible
		card.ImageColor3 = covered and Color3.fromRGB(70, 70, 70) or WHITE
		say(seconds, burning and tostring(math.ceil(left)) or "")
	end

	function self.Middle(what)
		inside = what
		icon(middle, what and what.icon)
		middle.ImageColor3 = what and what.colour or IVORY
		clock()
	end

	function self.Plate(way, what)
		local p = plates[way]
		if not p then return end
		what = what or {}
		local lit = what.colour
		if lit and (what.flash or not (p.was and p.was.colour)) then
			p.lit.ImageColor3 = WHITE
			TweenService:Create(p.lit, TweenInfo.new(0.35), { ImageColor3 = lit }):Play()
		elseif lit then
			p.lit.ImageColor3 = lit
		end
		p.lit.Visible = lit ~= nil
		p.lit.ImageTransparency = what.strong and 0 or 0.62
		p.was = what
		icon(p.icon, what.icon)
		p.icon.ImageColor3 = lit and (what.strong and IVORY:Lerp(lit, 0.35) or IVORY) or FAINT
		p.icon.ImageTransparency = lit and 0 or 0.45
		local key = string.gsub(tostring(what.key or ""), "^MOUSE(%d)$", "M%1")
		say(p.key, #key <= 3 and key or "")
		p.key.TextColor3 = lit and IVORY or FAINT
		p.count.TextColor3 = what.hot and LOW or IVORY
		say(p.count, what.count or "")
	end

	function self.Burn(colour, long, _)
		long = tonumber(long)
		if colour and long and long > 0 then
			burning = { colour = colour, seconds = long, till = GameClock.Now() + long }
			seconds.TextColor3 = colour:Lerp(WHITE, 0.35)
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
			-- (What the engine still says about the gun: right over the box, its XP between.)
			face.anchor, face.at = Vector2.new(1, 1), UDim2.new(1, -MARGIN - (W - 524 * K) * s, 1, -MARGIN - (H - 138 * K) * s - 8)
			self.Room = { side = 20, up = MARGIN + H * s + 2 }
		end
		if self.Moved then self.Moved() end
	end
	self.Layout()
	local forget = Config.OnChange("cl_hud_device_size", function() self.Layout() end)
	local unplan = TouchHud.Connect(function() self.Layout() end)
	local keys = make("Frame", root, {
		Name = "Keys", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(R.x * K, R.y * K), Size = UDim2.fromOffset(2 * (R.key + 60) * K, 2 * (R.key + 60) * K),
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

	local heading, spin, upAt, since = nil, 0, 0, 0
	local loop = RunService.RenderStepped:Connect(function(dt)
		local now = os.clock()
		local up = self.on and now - seen < 0.3
		if up and not root.Visible then
			upAt, heading = now, nil
		end
		root.Visible = up
		if not up then return end
		dt = math.min(dt, 0.1)
		-- It comes up from under the edge.
		local rise = math.clamp((now - upAt) / 0.3, 0, 1)
		all.Position = UDim2.fromScale(0, 0.5 * (1 - rise) ^ 3)

		local k = 1 - math.exp(-ROLL * dt)
		roll(mag, k)
		roll(reserve, k)
		feed(now, dt)
		stick(now)

		-- THE LAMP: blinking while it is low, on when there is no more.
		lamp.Visible = warn ~= nil
		if warn then lamp.ImageTransparency = warn == "out" and 0 or (now * 2.2 % 1 < 0.5 and 0.05 or 0.75) end

		-- THE COMPASS: the way the camera looks is under the mark. It is hung in oil:
		-- it goes past and comes back. (Nothing swings for one who has the HUD hold still.)
		flare = flare * math.exp(-7 * dt)
		local cam = workspace.CurrentCamera
		if cam then
			local at = cam.CFrame.LookVector
			local want = -math.deg(math.atan2(at.X, -at.Z))
			local loose = HudMotion.Much() > 0
			if not heading or not loose then
				heading, spin = want, 0
			else
				if knock > 0 then spin = spin + (math.random() < 0.5 and -1 or 1) * 220 * knock end
				local w = 2 * math.pi * SWING
				local steps = math.ceil(dt / 0.017)
				local h = dt / steps
				for _ = 1, steps do
					local off = (want - heading + 180) % 360 - 180
					spin = spin + (w * w * off - 2 * DAMP * w * spin) * h
					heading = heading + spin * h
				end
			end
			knock = 0
			card.Rotation = heading + (loose and math.sin(now * 61) * 3.2 * flare or 0)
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

return HudSteel
