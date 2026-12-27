-- ModuleScript: ReplicatedStorage/GlacierModules/TouchHud
-- WHERE EVERYTHING GOES ON A PHONE: one plan of the screen, read by the engine's HUD,
-- the touch controls (Player/Touch) and a pack's own HUD, so that nothing lies on
-- anything else. (Tablets too; and it says whether you play by touch at all.)
--
--      Roblox's buttons                     MENU SCORES CHAT LIGHT VIEW
--      map     health                                          the dial
--              the mode's own            banner
--      zone    who killed whom
--      FIRE    chat                       (you)     USE    NADE  JUMP
--      (stick)                       what to do here    RELOAD   FIRE
--                                     hint, guns     MELEE AIM  CROUCH
--
--   TouchHud.On()              you play by touch, so the phone's layout is up, dead or in a
--                              menu too (the player's GlacierTouch attribute)
--   TouchHud.Using()           you play by touch: for what to call a button. In menus too
--   TouchHud.Now()             the plan for this screen (below), or nil when On() is not
--   TouchHud.Connect(fn)       fn() when any of that changes. Returns what stops it
--
-- A plan's places are { x, y, w, h, scale }: px in a ScreenGui whose ScreenInsets are
-- DeviceSafeInsets; w and h are what it takes up. What goes in one keeps its own
-- size and has a UIScale of `scale`, its AnchorPoint 0, 0 -- or, where the place says
-- `right` (its right edge) or `middle` (its middle), 1, 0 or 0.5, 0.
--
--   health   the engine's            device  the dial, top right
--   map      the minimap             deep    the same with something standing on it
--   zone     the name under it               (Zombies' card), and left of what stands:
--   own      a mode's: its score,    points  a mode's number,
--            its round               beside  and the others' under it
--   second   ...a row under that,    prompt  under the crosshair: what USE does here
--   third    ...and one more         note    ...a word on that, or on your ammo
--   feed     who killed whom: so     low     ...down, or dead: how long
--            many `rows`             timers  ...what is running out
--   chat     what is said (it        hint    ...a line of text
--            grows from the bottom)  say     ...what somebody says (from the bottom)
--   parts    under it: a list        guns    the hotbar: `w` all there is room for
--   banner   the middle, at the top; news    what has just happened. `room`: how wide it
--                                            may be there, at that scale
--   gun      under the dial: what is said of the gun; deepgun, under the deep one
--   whole    x, y: what to add to a place in a ScreenGui that covers the whole screen
--
-- THE DIAL IS A BUTTON TOO, four of them: a tap on one of its keys is that key of a
-- controller's d-pad (Player/Touch). What draws one says where it is:
--
--   TouchHud.Dial(key, fn)     fn(): the frame its ring is in, or nil when it is not up;
--                              after it, what else is its "up" (the card in it). No fn: gone
--   TouchHud.DialAt(x, y)      "up", "right", "down", "left"; nil: not on it
--   TouchHud.HasDial()         there is one to tap
--   TouchHud.DialFrame()       its ring, or nil
--
-- TO MOVE SOMETHING, change it in Plan; tools/test_touchhud.lua then says what it
-- lies on, on every phone and tablet it knows.

local TouchHud = {}

local function clamp(v, a, b) return v < a and a or (v > b and b or v) end

--=====================================================================
-- THE BUTTONS
--=====================================================================
-- Places are from the bottom right corner, in shares of the screen's short side (what
-- is under Roblox's bar, at most BIGGEST: a tablet's are no bigger than a hand); `r`
-- the radius, the same. LEFT's are from the bottom left.

TouchHud.BIGGEST = 480
TouchHud.DEEP = 352        -- Zombies' dial with a card standing in it, px high (400 across)
TouchHud.CLUSTER = {
	fire    = { 0.21, 0.21, 0.100 },
	aim     = { 0.45, 0.17, 0.075 },
	crouch  = { 0.06, 0.08, 0.060 },
	jump    = { 0.08, 0.36, 0.070 },
	reload  = { 0.39, 0.36, 0.060 },
	grenade = { 0.23, 0.42, 0.055 },
	melee   = { 0.62, 0.12, 0.055 },
	use     = { 0.42, 0.52, 0.065 },
}
TouchHud.DRIVING = { handbrake = { 0.21, 0.21, 0.100 }, exit = { 0.45, 0.17, 0.075 } }
TouchHud.LEFT = { fire2 = { 0.12, 0.50, 0.065 } }
-- The stick may come up anywhere left of this share of the width, under Roblox's bar
-- and the map.
TouchHud.STICK = 0.42

-- The row at the top: `n` buttons beside Roblox's own, from the right. Their middles
-- { x, y }, and their radius; smaller when there are too many for the room.
function TouchHud.Row(v, n)
	local tall = v.top >= 30 and v.top or 44
	local r = math.min(tall / 2 - 4, 21)
	local gap = 6
	local from = v.top >= 30 and v.bar + 8 or 8
	local room = v.w - 8 - from
	if n * (2 * r + gap) - gap > room then r = math.max((room + gap) / n / 2 - gap / 2, 8) end
	local out = {}
	for i = 1, n do out[i] = { v.w - 8 - r - (n - i) * (2 * r + gap), tall / 2 } end
	return out, r
end

--=====================================================================
-- THE PLAN
--=====================================================================

-- `v`: { w, h } what is clear of the notch and the corners; `top` how far down Roblox's
-- own bar comes in that; `bar` where its buttons end, across; `map` whether there is a
-- minimap; `size` what the player has the buttons at (cl_touch_scale); `device` what
-- they have the dial at (cl_hud_device_size); `cx`, `cy` where the crosshair is, if that
-- is not the middle of w and h (a notch on one side only).
function TouchHud.Plan(v)
	local W, H = v.w, v.h
	local k = clamp(H / 440, 0.8, 1.35)
	local top = v.top + 4
	local S = math.min(W, H - v.top, TouchHud.BIGGEST) * clamp(v.size or 1, 0.6, 1.5)
	-- (However large, there is room for the guns between the thumbs.)
	S = math.min(S, (W - (v.cx or W / 2) - 94) / (TouchHud.CLUSTER.melee[1] + TouchHud.CLUSTER.melee[3]))
	local cx, cy = v.cx or W / 2, v.cy or H / 2
	local p = { k = k, S = S, top = v.top, whole = { x = v.left or 0, y = v.above or 0 } }
	local function place(x, y, w, h, scale) return { x = x, y = y, w = w * scale, h = h * scale, scale = scale } end

	-- The left: the map under Roblox's buttons, and beside it what there is of you.
	local side = 8
	local map = math.floor(108 * k)
	p.map = { x = side, y = top, w = map, h = map, scale = 1 }
	p.zone = { x = side, y = top + map + 1, w = map, h = math.floor(16 * k), scale = 1 }
	local x = v.map and side + map + math.floor(12 * k) or side + 4
	p.health = place(x, top, 220, 50, 0.66 * k)
	p.own = place(x, p.health.y + p.health.h + 6 * k, 236, 84, 0.58 * k)
	p.second = place(x, p.own.y + p.own.h + 3 * k, 440, 40, 0.5 * k)
	p.feed = place(x, p.own.y + p.own.h + 4 * k, 296, 72, 0.6 * k)
	p.feed.rows = 3
	p.third = place(x, p.second.y + p.second.h + 2 * k, 260, 22, 0.62 * k)

	-- The right: the dial, and under it.
	local d = 0.47 * k * clamp(v.device or 1, 0.6, 1.3)
	p.device = { right = W - 8, y = v.top + 1, w = 400 * d, h = 219 * d, scale = d }
	p.device.x = p.device.right - p.device.w
	-- (Its pouch is at the right; over the box at the left of it there is nothing.)
	local e = 0.42 * k * clamp(v.device or 1, 0.6, 1.2)
	p.deep = { right = W - 8, y = v.top + 1, w = 400 * e, h = TouchHud.DEEP * e, scale = e, x = W - 8 - 400 * e }
	p.points = { right = W - 8 - 208 * e, y = v.top + 3, w = 120 * 0.62 * k, h = 44 * 0.62 * k, scale = 0.62 * k }
	p.points.x = p.points.right - p.points.w
	p.beside = { right = p.deep.x - 4, y = p.points.y + p.points.h + 2, w = 130 * 0.56 * k, h = 66 * 0.56 * k, scale = 0.56 * k }
	p.beside.x = p.beside.right - p.beside.w
	-- (Under each, beside USE, over JUMP.)
	local C = TouchHud.CLUSTER
	local function gun(over)
		local w = math.min(320 * 0.6 * k, (C.use[1] - C.use[3]) * S - 14)
		return { right = W - 8, x = W - 8 - w, y = over.y + over.h + 2, w = w, h = 40 * k, scale = 0.6 * k }
	end
	p.gun, p.deepgun = gun(p.device), gun(p.deep)

	-- The middle, between those two and under a medal.
	local from, to = p.health.x + p.own.w + 8, p.device.x - 8
	local half = math.max(math.min(cx - from, to - cx), 80)
	local function middle(y, w, h, scale) return { middle = cx, x = cx - w * scale / 2, y = y, w = w * scale, h = h * scale, scale = scale, room = half * 2 / scale } end
	p.banner = middle(v.top + 24 * k, 300, 178, 0.55 * k)
	p.news = middle(v.top + 28 * k, 380, 64, 0.6 * k)

	-- Under the crosshair, between the thumbs, one under the other.
	local free = math.min(2 * (W - cx - (C.aim[1] + C.aim[3]) * S) - 12, W * 0.54)
	local y = cy + 22 * k
	local function under(high, wide, scale, gap)
		local at = middle(y, math.min(wide * scale, free) / scale, high / scale, scale)
		y = y + high + (gap or 2) * k
		return at
	end
	p.prompt = under(24 * k, 600, 0.8 * k)
	p.note = under(17 * k, 500, 0.7 * k)
	p.low = under(38 * k, 420, 0.7 * k)
	p.timers = under(20 * k, 600, 0.7 * k)
	p.hint = under(17 * k, 600, 0.72 * k)
	-- The bottom: your guns; and chat over the thumb that steers, faint as it is, clear
	-- of the button there.
	local gun = math.floor(34 * k)
	p.guns = { middle = cx, y = H - 5 - gun, w = 2 * (W - cx - (C.melee[1] + C.melee[3]) * S) - 12, h = gun, scale = 1 }
	p.guns.x = cx - p.guns.w / 2
	p.say = middle(p.hint.y + p.hint.h + 2 * k, math.min(free, p.guns.w) / (0.66 * k), (p.guns.y - 2 - p.hint.y - p.hint.h - 2 * k) / (0.66 * k), 0.66 * k)
	local fire = TouchHud.LEFT.fire2
	local chat = math.floor((fire[1] + fire[3]) * S + 10)
	local from_ = p.feed.y + p.feed.h + 4 * k
	p.chat = { x = chat, y = from_, w = math.floor(math.min(W * 0.34, 330 * k, cx - free / 2 - chat - 4)), h = 58 * k, scale = 1 }
	p.parts = place(chat, from_ + 60 * k, 230, 102, 0.5 * k)
	return p
end

-- A plan's buttons as { x, y, r }, by name: x, y the middle.
function TouchHud.Buttons(v, S, lefty)
	local out = {}
	local function put(list, left)
		for id, b in pairs(list) do
			local x = left and b[1] * S or v.w - b[1] * S
			out[id] = { x = lefty and v.w - x or x, y = v.h - b[2] * S, r = b[3] * S }
		end
	end
	put(TouchHud.CLUSTER)
	put(TouchHud.DRIVING)
	put(TouchHud.LEFT, true)
	return out
end

--=====================================================================
-- THE DIAL'S KEYS
--=====================================================================

local dials = {}

function TouchHud.Dial(key, fn) dials[key] = fn end

-- The ring of the one that is up, or nil.
function TouchHud.DialFrame()
	for _, fn in pairs(dials) do
		local ring = fn()
		if ring then return ring end
	end
	return nil
end

-- Which key: dx, dy off the middle, `r` as far out as the ring goes. A thumb may land
-- a little off it; the very middle is no key.
function TouchHud.KeyOf(dx, dy, r)
	local far = math.sqrt(dx * dx + dy * dy)
	if far > r * 1.25 or far < r * 0.22 then return nil end
	if math.abs(dx) > math.abs(dy) then return dx > 0 and "right" or "left" end
	return dy > 0 and "down" or "up"
end

function TouchHud.HasDial()
	for _, fn in pairs(dials) do if fn() then return true end end
	return false
end

function TouchHud.DialAt(x, y)
	for _, fn in pairs(dials) do
		local ring, top = fn()
		if ring and top then
			local at, size = top.AbsolutePosition, top.AbsoluteSize
			if x >= at.X and x <= at.X + size.X and y >= at.Y and y <= at.Y + size.Y then return "up" end
		end
		if ring then
			local at, size = ring.AbsolutePosition, ring.AbsoluteSize
			local way = TouchHud.KeyOf(x - at.X - size.X / 2, y - at.Y - size.Y / 2, size.X / 2)
			if way then return way end
		end
	end
	return nil
end

--=====================================================================
-- BY TOUCH, OR NOT
--=====================================================================
-- Roblox makes mouse events out of a finger, for what was only made for a mouse. So
-- something else than touch has to be there, and not have come with a finger.

TouchHud.GRACE = 0.6       -- seconds after a finger was on the screen

-- `kind`: "Touch", "Mouse", "Keyboard", "Gamepad". `was`: by touch until now. `since`:
-- seconds since a finger was on the screen. `there`: a mouse, a keyboard or a
-- controller is connected, and in use (nothing but a touch screen: not).
function TouchHud.After(was, kind, since, there)
	if kind == "Touch" or not there then return true end
	if since < TouchHud.GRACE then return was end
	return false
end

local by = nil             -- as Player/Touch has it

function TouchHud.Say(touching) by = touching end

function TouchHud.Using()
	if by ~= nil then return by end
	local input = game:GetService("UserInputService")
	return input:GetLastInputType() == Enum.UserInputType.Touch
end

--=====================================================================
-- THIS SCREEN
--=====================================================================

local watched = nil        -- { device, core, bar, whole }: empty ScreenGuis, as large as what is clear
local plan, planOf = nil, nil
local waiting, asked = {}, false

local function me() return game:GetService("Players").LocalPlayer end

function TouchHud.On()
	local plr = me()
	return plr ~= nil and plr:GetAttribute("GlacierTouch") == true
end

local function changed()
	if asked then return end
	asked = true
	task.defer(function()
		asked = false
		for fn in pairs(waiting) do task.spawn(fn) end
	end)
end

local function watch()
	if watched then return watched end
	local plr = me()
	local at = plr and plr:FindFirstChildOfClass("PlayerGui")
	if not at then return nil end
	watched = {}
	for name, inset in pairs({ device = "DeviceSafeInsets", core = "CoreUISafeInsets", bar = "TopbarSafeInsets", whole = "None" }) do
		local gui = Instance.new("ScreenGui")
		gui.Name, gui.ResetOnSpawn, gui.DisplayOrder = "GlacierSafe_" .. name, false, -20
		pcall(function() gui.ScreenInsets = Enum.ScreenInsets[inset] end)
		gui.Parent = at
		watched[name] = gui
		gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(changed)
		gui:GetPropertyChangedSignal("AbsolutePosition"):Connect(changed)
	end
	return watched
end

-- What Plan is given, for this screen; nil while there is none.
function TouchHud.View()
	local w = watch()
	if not w then return nil end
	local size, at = w.device.AbsoluteSize, w.device.AbsolutePosition
	if size.X < 10 or size.Y < 10 then return nil end
	local Config = require(script.Parent:WaitForChild("Config"))
	local bar = w.bar.AbsoluteSize.X > 10 and w.bar.AbsolutePosition.X - at.X or 130
	local middle = w.whole.AbsolutePosition + w.whole.AbsoluteSize / 2 - at
	return {
		w = size.X, h = size.Y,
		top = clamp(w.core.AbsolutePosition.Y - at.Y, 0, 90),
		bar = clamp(bar, 0, size.X * 0.6),
		cx = middle.X, cy = middle.Y,
		left = at.X - w.whole.AbsolutePosition.X, above = at.Y - w.whole.AbsolutePosition.Y,
		map = me():GetAttribute("GlacierMinimap") ~= nil,
		size = tonumber(Config.Values.cl_touch_scale) or 1,
		device = tonumber(Config.Values.cl_hud_device_size) or 1,
	}
end

function TouchHud.Now()
	if not TouchHud.On() then return nil end
	local v = TouchHud.View()
	if not v then return nil end
	local of = ("%d %d %d %d %d %d %s %.2f %.2f"):format(v.w, v.h, v.top, v.bar, v.cx, v.cy, tostring(v.map), v.size, v.device)
	if of ~= planOf then plan, planOf = TouchHud.Plan(v), of end
	return plan
end

local heard = false
function TouchHud.Connect(fn)
	waiting[fn] = true
	if not heard then
		heard = true
		local plr = me()
		plr:GetAttributeChangedSignal("GlacierTouch"):Connect(changed)
		plr:GetAttributeChangedSignal("GlacierMinimap"):Connect(changed)
		watch()
	end
	return function() waiting[fn] = nil end
end

-- `gui` (a GuiObject) into a place: its corner there, its UIScale (`scale`) to match.
function TouchHud.Put(inst, scale, at)
	local anchor = at.right and 1 or (at.middle and 0.5 or 0)
	inst.AnchorPoint = Vector2.new(anchor, 0)
	inst.Position = UDim2.fromOffset(at.right or at.middle or at.x, at.y)
	if scale then scale.Scale = at.scale end
end

return TouchHud
