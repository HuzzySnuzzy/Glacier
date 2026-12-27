-- tools/test_hudsteel.lua: the engine's own dial (GlacierModules/HudSteel, SteelImages)
-- and what puts it up (Player/CoreDial): the real modules, on stand-ins that throw at
-- a picture, a member or a command that is not there. Run by tools/check_place.py.
--
--   lua5.1 tools/test_hudsteel.lua <repo root>

local root = arg[1] or "."
local bad, n = 0, 0
local function check(ok, what) n = n + 1 if not ok then bad = bad + 1 print("FAIL: " .. what) end end
local function read(path) local f = assert(io.open(root .. "/src/" .. path)) local s = f:read("*a") f:close() return s end
local GM, PL = "ReplicatedStorage/GlacierModules/", "ServerScriptService/Glacier1/Player/"

function math.clamp(v, a, b) return math.max(a, math.min(b, v)) end
local clock = 100
os = setmetatable({ clock = function() return clock end }, { __index = os })
local function pair(x, y) return { X = x, Y = y } end
Vector2 = { new = pair, zero = pair(0, 0) }
local function dims(a, b, c, d) return { X = { Scale = a, Offset = b }, Y = { Scale = c, Offset = d } } end
UDim2 = { new = dims, fromOffset = function(x, y) return dims(0, x, 0, y) end, fromScale = function(x, y) return dims(x, 0, y, 0) end }
local function colour(r, g, b)
	return { R = r, G = g, B = b, Lerp = function(s, to, t) return colour(s.R + (to.R - s.R) * t, s.G + (to.G - s.G) * t, s.B + (to.B - s.B) * t) end }
end
UDim = { new = function(s, o) return { Scale = s, Offset = o } end }
Color3 = { new = colour, fromRGB = function(r, g, b) return colour(r / 255, g / 255, b / 255) end }
Enum = setmetatable({}, { __index = function(_, k) return setmetatable({}, { __index = function(_, name) return k .. "." .. name end }) end })
TweenInfo = { new = function() end }
local warned = 0
warn = function() warned = warned + 1 end

local function thing(class)
	local o = { ClassName = class, Visible = true, Enabled = true, attributes = {}, children = {} }
	function o:Destroy() self.gone = true end
	function o:GetAttribute(k) return self.attributes[k] end
	function o:SetAttribute(k, v) self.attributes[k] = v end
	function o:WaitForChild(k) return k end
	return o
end
local named = {}
Instance = { new = function(class)
	return setmetatable(thing(class), { __newindex = function(t, k, v) rawset(t, k, v) if k == "Name" then named[v] = t end end })
end }
local me, step = thing("Player"), nil
local looking = { X = 0, Y = 0, Z = -1 }
workspace = { CurrentCamera = { ViewportSize = pair(1600, 900), CFrame = { LookVector = looking } } }
local here = { WaitForChild = function(_, k) return k end }
local services = {
	Players = { LocalPlayer = me }, ReplicatedStorage = { WaitForChild = function() return here end },
	RunService = { RenderStepped = { Connect = function(_, fn) step = fn return { Disconnect = function() step = nil end } end } },
	TweenService = { Create = function(_, inst, _, goal) return { Play = function() for k, v in pairs(goal) do inst[k] = v end end } end },
}
game = { GetService = function(_, name) return assert(services[name], name) end }

local values = { cl_hud_dial = true, cl_hud_device_size = 1 }
local State = { playerPuppet = thing("Model"), touchUI = false, isThirdPerson = false }
State.playerPuppet.attributes.Health = 100
local binds = { dpadup = "+showscores", dpadright = "thirdperson", dpaddown = "drop", dpadleft = "flashlight" }
local icons, torch, pad, down = {}, false, false, {}
local still = false
local loaded = {
	Config = setmetatable({ Values = values, OnChange = function() return function() end end }, { __index = values }),
	GameClock = { Now = function() return clock end },
	HudMotion = { Layer = function() return true end, Mount = function() return thing("Frame") end, Much = function() return still and 0 or 0.5 end },
	DialImages = { Has = function() return false end, PIECES = { body = { 0, 0, 1024, 640 } } },
	HudImages = { Look = { font = "Oswald" }, Shape = function(kind) return kind == "shell" and 0.41 or 0.19 end,
		Put = function(image, piece) if piece == "rifle" or piece == "shell" or piece == "knife" then image.Image = "round" return true end return false end },
	HudFont = { ICE = {}, HOT = {} },
	State = State,
	Flashlight = { IsOn = function() return torch end },
	Input = {
		CommandOn = function(key) return binds[key], icons[binds[key]] end, UsingPad = function() return pad end, UsingTouch = function() return false end, IsDown = function(c) return down[c] == true end,
		KeyLabel = function(c) return ({ ["+showscores"] = "TAB", drop = "H", flashlight = "MOUSE3", inventory = "I" })[c] end,
	},
}
local TouchHud, onPhone = assert(loadfile(root .. "/tools/phone_standin.lua"))()(root)
loaded.TouchHud = TouchHud
script = { Parent = here }
require = function(name)
	if not loaded[name] then
		loaded[name] = assert(loadstring(read((name == "CoreDial" and PL or GM) .. name .. ".luau"), name))()
	end
	return loaded[name]
end
-- (script.Parent.State and the like, in Player.)
setmetatable(here, { __index = function(_, k) return k end })

-- ---- the sheet ----
local Steel = require("SteelImages")
Steel.SHEET = 0
local CoreDial = require("CoreDial")
check(CoreDial.Face() == nil and named.Instrument == nil, "nothing without its sheet: the plain ammo")
Steel.SHEET = 42
local list = {}
for name, p in pairs(Steel.PIECES) do
	check(p[1] >= 0 and p[2] >= 0 and p[1] + p[3] <= 1024 and p[2] + p[4] <= 1024, name .. " is on the sheet")
	for other, q in pairs(list) do
		check(p[1] + p[3] <= q[1] or q[1] + q[3] <= p[1] or p[2] + p[4] <= q[2] or q[2] + q[4] <= p[2], name .. " is clear of " .. other)
	end
	list[name] = p
end
do
	local T, last = Steel.TAPE, #Steel.LETTERS
	check(T.y + math.floor((last - 1) / T.row) * T.stepY + T.h <= 1024 and T.x + (T.row - 1) * T.stepX + T.w <= 1024, "the letters are on it")
	local a, b = {}, {}
	Steel.Letter(a, "B") Steel.Letter(b, "\195\169")
	check(a.ImageRectOffset.X == T.x + T.stepX and a.ImageRectOffset.Y == T.y, "a letter")
	local i = last - 1
	check(b.ImageRectOffset.X == T.x + i % T.row * T.stepX and b.ImageRectOffset.Y == T.y + math.floor(i / T.row) * T.stepY, "one it has not got is a gap")
	local w, wheel = Steel.WHEEL, Steel.PIECES.wheel
	for _, name in ipairs({ "mag", "reserve" }) do
		local at = Steel.AT[name]
		local tall = at[4] / (at[3] / 3 / wheel[3])
		check(w.first - tall / 2 >= 0 and w.first + 10 * w.step + tall / 2 <= wheel[4], "a wheel of the " .. name .. " never shows past its strip")
	end
end

-- ---- pure sums ----
local HudSteel = require("HudSteel")
check(HudSteel.Turn(9, 0) == 1 and HudSteel.Turn(0, 9) == -1 and HudSteel.Turn(2, 4) == 2 and HudSteel.Turn(4, 2) == -2, "a wheel goes the short way round")
local shown, each = HudSteel.Slot(7, 0.41, 476)
check(shown == 7 and each == 1, "seven shells, seven of them")
local room, lie, stands = HudSteel.Count(7, 10, 1, 476)
check(room < 10 and room >= 7 and lie == 7 and stands == 1, "seven pieces are seven in the slot: " .. room .. " " .. lie)
local full = room
room, lie, stands = HudSteel.Count(24, 24, 1, 476)
check(room == full and lie == full and math.ceil(24 / stands) == full, "a full slot stands for all of them")
room, lie, stands = HudSteel.Count(0, 3, 1, 476)
check(room == 3 and lie == 0 and stands == 1, "none, of three")
shown, each = HudSteel.Slot(150, 0.19, 476)
check(shown < 150 and shown > 20 and math.abs(shown * each - 150) < 1e-6, "a belt: each stands for several")

-- ---- in the game ----
local face
local function frames(k, held, lethal, low, tactical)
	for _ = 1, k do
		clock = clock + 1 / 60
		face = CoreDial.Face()
		if face then face.draw(clock, held, lethal or 0, low == true, tactical or 0) end
		if step then step(1 / 60) end
	end
end
local mp40 = { class = "mp40", kind = "rifle", stats = { name = "MP40", slot = "primary", magSize = 32 }, mag = 32, reserve = 160 }
State.currentWeaponStats = mp40.stats
-- The figure on a wheel: what is in the middle of its window.
local function on(name, i)
	local w = named[name .. i]
	if w.ImageRectOffset.X == Steel.PIECES.blank[1] then return " " end
	return tostring((w.ImageRectOffset.Y + w.ImageRectSize.Y / 2 - Steel.PIECES.wheel[2] - Steel.WHEEL.first) / Steel.WHEEL.step)
end
local function reads(name) return on(name, 1) .. on(name, 2) .. on(name, 3) end
local function standing()
	local k = 0
	for i = 1, 60 do local r = named["Round" .. i] if r and r.Visible and (r.ImageTransparency or 0) < 0.5 then k = k + 1 end end
	return k
end
frames(60, mp40, 2, false, 0)
check(warned == 0 and face ~= nil and face.names == true and named.Instrument.Visible, "up")
check(reads("mag") == "032" and reads("reserve") == "160", "its counters: " .. reads("mag") .. " " .. reads("reserve"))
check(named.Letter1.Visible and named.Letter4.Visible and named.Letter1.ImageRectOffset.X == Steel.TAPE.x + 12 * Steel.TAPE.stepX, "the name on the tape")
local full = standing()
check(full >= 16, "the slot is full: " .. full)
check(named.LethalCount.Text == "2" and named.Lethal.ImageTransparency == 0 and named.Tactical.ImageTransparency > 0.5, "two lethal, no tactical")
mp40.mag = 31
frames(1, mp40, 2)
local mid = tonumber(on("mag", 3))
check(mid and mid < 2 and mid > 1, "it rolls: " .. tostring(mid))
frames(40, mp40, 2)
check(reads("mag") == "031", "and is there: " .. reads("mag"))
mp40.mag = 16
frames(60, mp40, 2)
check(math.abs(standing() - full / 2) <= 1, "half the rounds are gone: " .. standing())
mp40.mag = 4
frames(60, mp40, 2, true)
check(named.Lamp.Visible and named.mag3.ImageColor3.R > named.mag3.ImageColor3.G and named.mag1.ImageColor3.G == named.mag1.ImageColor3.R, "low: the lamp, and its figures red")
mp40.mag, mp40.reserve = 32, 132
frames(80, mp40, 0)
check(standing() == full and reads("mag") == "032" and not named.Lamp.Visible, "loaded again: " .. standing())
mp40.mag, mp40.reserve = 0, 0
frames(60, mp40, 0, true)
check(standing() == 0 and reads("mag") == "000" and named.Lamp.ImageTransparency == 0, "none left")
mp40.reserve = math.huge
frames(5, mp40)
check(named.reserveEndless.Visible and reads("reserve") == "   ", "no end to it")
-- (At 600 a minute for three seconds the wheels keep up to within a round.)
mp40.mag, mp40.reserve = 30, 90
frames(60, mp40)
for _ = 1, 25 do
	mp40.mag = mp40.mag - 1
	frames(6, mp40)
end
frames(30, mp40)
check(reads("mag") == "005", "after a burst: " .. reads("mag"))

local knife = { class = "Bayonet", kind = "rifle", stats = { name = "Bayonet", slot = "melee", magSize = math.huge }, mag = math.huge, reserve = math.huge }
State.currentWeaponStats = knife.stats
frames(20, knife)
check(reads("mag") == "   " and standing() == 0 and named.Letter7.Visible and named.downIcon.ImageTransparency > 0 and not named.downLit.Visible, "a blade: nothing to count, nothing to drop")
frames(5, { class = "frag", kind = "rifle", stats = { name = "Frag", throwable = {} }, stack = 3, mag = 1, reserve = 0 }, 3)
check(reads("mag") == "003", "a stack of grenades: " .. reads("mag"))
frames(5, nil)
check(reads("mag") == "   " and not named.Tape.Visible, "empty hands")

-- ---- the keys are the d-pad's ----
State.currentWeaponStats = mp40.stats
frames(10, mp40)
local function sign(way) return named[way .. "Icon"].ImageRectOffset.X end
check(sign("up") == Steel.PIECES.icon_scores[1] and sign("right") == Steel.PIECES.icon_person[1] and sign("down") == Steel.PIECES.icon_drop[1] and sign("left") == Steel.PIECES.icon_torch[1], "what each does")
check(named.upKey.Text == "TAB" and named.leftKey.Text == "M3" and named.rightKey.Text == "", "on which key")
check(named.leftLit.ImageTransparency > 0.3 and named.rightLit.ImageTransparency > 0.3, "none of them on")
torch, State.isThirdPerson = true, true
frames(10, mp40)
check(named.leftLit.ImageTransparency == 0 and named.rightLit.ImageTransparency == 0, "the torch and third person, on")
pad = true
binds.dpadup, icons.inventory, binds.dpaddown, binds.dpadleft = "inventory", "bag", "somebodys_own", nil
frames(10, mp40)
check(sign("up") == Steel.PIECES.icon_bag[1] and sign("down") == Steel.PIECES.icon_spare[1] and not named.leftIcon.Visible and not named.leftLit.Visible, "a pack's own, one nobody has a picture of, and none")
check(named.upKey.Text == "" and named.downKey.Text == "", "no keyboard keys to one on a controller")

-- ---- the compass ----
looking.X, looking.Z = 1, 0                    -- east
frames(1, mp40)
check(math.abs(named.Compass.Rotation) < 60, "it does not jump round")
local past = 0
for _ = 1, 120 do frames(1, mp40) past = math.min(past, named.Compass.Rotation) end
check(past < -92, "it swings past: " .. past)
frames(120, mp40)
check(math.abs(named.Compass.Rotation + 90) < 1, "and settles, east under the mark: " .. named.Compass.Rotation)
State.playerPuppet.attributes.Health = 40
local far = 0
for _ = 1, 60 do frames(1, mp40) far = math.max(far, math.abs(named.Compass.Rotation + 90)) end
check(far > 5, "a hit knocks it: " .. far)
still = true
looking.X, looking.Z = 0, 1
frames(1, mp40)
check(math.abs(math.abs(named.Compass.Rotation) - 180) < 1, "nothing swings for one who has the HUD still")

-- ---- a pack's own d-pad (GlacierModules/PackPad, Glacier.DPad) ----
still = false
do
	local Input, PackPad = loaded.Input, require("PackPad")
	local made, over = {}, nil
	Input.DefineCommand = function(name, def, key, padKey) made[name] = { def = def, key = key, pad = padKey } end
	Input.Overlay = function(ways) over = ways end
	local plain = Input.CommandOn
	Input.CommandOn = function(key) if over and over[key] then return over[key] end return plain(key) end
	local went, load, hot = 0, 3, false
	local storm = nil
	local spec = {
		left = { command = "ice_home", label = "Go Home", key = "z", press = function() went = went + 1 end, icon = { "home", "spare" }, state = function() return load > 0, hot, load, { R = 1, G = 0, B = 0 } end },
		down = { command = "drop" },
		look = { sheet = 77, pieces = { icon_home = { 900, 900, 60, 60 }, chunk = { 800, 900, 30, 60 } } },
		show = function() return { have = load, of = 12, name = "STEEL PICK", warn = load >= 3 and "low" or nil, round = "chunk", rounds = { { R = 0.1, G = 0.2, B = 0.3 }, { R = 0.4, G = 0.5, B = 0.6 }, { R = 0.7, G = 0.8, B = 0.9 } } } end,
		middle = function() return storm end,
	}
	local mine = PackPad.New(Input, "Ice", spec)
	frames(60, mp40)
	check(over.dpadleft == "ice_home" and over.dpaddown == "drop" and over.dpadup == nil, "the two it said, and no more")
	check(made.ice_home.key == "z" and made.ice_home.def.label == "Go Home" and made.drop == nil, "its own is a control like any other; the engine's is left as it is")
	made.ice_home.def.onPress() check(went == 1, "pressed")
	check(named.Instrument.Visible and named.leftIcon.Image == "rbxassetid://77" and named.leftIcon.ImageRectOffset.X == 900, "in its own pictures: " .. tostring(named.leftIcon.Image))
	check(named.downIcon.ImageRectOffset.X == Steel.PIECES.icon_drop[1] and named.mag3.Image == "rbxassetid://77", "the rest laid out as steel.png is")
	check(reads("mag") == "003" and reads("reserve") == "012", "it counts what the pack counts: " .. reads("mag") .. " " .. reads("reserve"))
	check(standing() == 3, "each of them in the slot: " .. standing())
	local tints = {}
	for i = 1, 60 do local r = named["Round" .. i] if r and r.Visible and (r.ImageTransparency or 0) < 0.5 then table.insert(tints, r.ImageColor3.R) end end
	check(tints[1] == 0.1 and tints[2] == 0.4 and tints[3] == 0.7, "each in its own colour: " .. table.concat(tints, " "))
	check(named.Round1.ImageRectOffset.X == 800, "and its own picture")
	check(named.Letter1.ImageRectOffset.X == Steel.TAPE.x + 18 % Steel.TAPE.row * Steel.TAPE.stepX, "its name on the tape, not the gun's")
	check(named.mag3.ImageColor3.R > named.mag3.ImageColor3.G, "and says when that is running out")
	check(named.leftCount == nil or named.leftCount.Text == "3", "a number by a key")
	load, hot = 0, true
	frames(60, mp40)
	check(standing() == 0 and reads("mag") == "000" and named.mag3.ImageColor3.R == named.mag3.ImageColor3.G, "all gone")
	storm = { till = clock + 5, colour = Color3.new(0, 1, 1) }
	frames(3, mp40)
	check(warned == 0, "a count down over the compass")
	storm = { icon = "home" }
	frames(3, mp40)
	storm = nil
	mine.Set("left", { command = "somebodys_own" })
	frames(3, mp40)
	check(over.dpadleft == "somebodys_own", "changed as it runs")
	mine.Remove()
	State.currentWeaponStats = mp40.stats
	frames(60, mp40)
	check(over == nil and named.mag3.Image == "rbxassetid://42" and reads("mag") == "005", "taken off: the engine's again: " .. reads("mag"))
	made.ice_home.def.onPress() check(went == 1, "and its control does nothing")
	Input.CommandOn = plain
end
still = true

-- ---- a phone, another mode's, off, and a fault ----
check(named.Instrument.AnchorPoint.Y == 1, "at the bottom, on a desk")
onPhone(true)
frames(10, mp40)
do
	local at, plan = named.Instrument, TouchHud.Now()
	check(at.AnchorPoint.X == 1 and at.AnchorPoint.Y == 0 and at.Position.X.Offset == plan.device.right and at.Position.Y.Offset == plan.device.y, "a phone: up in the corner its plan has for it")
	check(TouchHud.HasDial() and named.upKey ~= nil, "and its keys can be tapped")
end
clock = clock + 1                              -- (a mode's own has the corner: nothing draws this one)
step(1 / 60)
check(not named.Instrument.Visible and not TouchHud.HasDial(), "it makes way by itself, and what was its keys is not one")
onPhone(false)
frames(5, mp40)
check(named.Instrument.Visible, "and is back after")
CoreDial.Shown(false)
check(named.CoreDial.Enabled == false, "away with the HUD")
CoreDial.Shown(true)
values.cl_hud_dial = false
frames(3, mp40)
check(face == nil and not named.Instrument.Visible, "switched off")
values.cl_hud_dial = true
frames(10, mp40)
check(face ~= nil and named.Instrument.Visible and named.upIcon.Visible, "and on again")
check(warned == 0, "nothing went wrong")
face.draw(clock, { class = "x", stats = { name = 5, magSize = 3 }, mag = "three", reserve = 1 }, 0, false, 0)
check(warned == 1 and named.CoreDial.gone and CoreDial.Face() == nil and step == nil, "a fault says so once, and the plain ammo is back")

-- What is what on another's: Burn, Middle, Card, a key with a count.
local d = require("HudDevice").New({ HudMount = function() return thing("Frame") end, AmmoFace = function(f) face = f end }, { gui = thing("ScreenGui"), look = "steel", name = "Two" })
d.On(true)
d.Plate("left", { icon = "rbxassetid://7", colour = d.ICE, count = "9", hot = true, flash = true })
d.Plate("nowhere", {})
d.Card({})
d.Burn(d.BAD, 24, "bomb")
frames(0)
clock = clock + 12.5
face.draw(clock, mp40, 0, false, 0)
for _ = 1, 6 do step(1 / 60) end
check(named.leftCount.Text == "9" and named.leftIcon.Image == "rbxassetid://7", "a mode's own key")
check(named.Seconds.Text == "12" and named.Tick1.ImageTransparency < 0.1 and named.Tick24.ImageTransparency > 0.8, "half its time: " .. named.Seconds.Text)
clock = clock + 20
face.draw(clock, mp40, 0, false, 0)
for _ = 1, 6 do step(1 / 60) end
check(named.Seconds.Text == "" and not named.Tick1.Visible, "over")
d.Middle({ icon = "bomb" })
check(named.Middle.Visible and named.Middle.ImageRectOffset.X == Steel.PIECES.icon_bomb[1], "over the compass")
d.Middle(nil)
check(not named.Middle.Visible, "the compass alone")
d.Destroy()
check(face == nil and step == nil, "taken down")

-- ---- a dial made with nothing in hand, and no picture for what it counts: the ice miner's
do
	local face, load, before = nil, 0, warned
	local d = require("HudSteel").New({ HudMount = function() return thing("Frame") end, AmmoFace = function(f) face = f end }, { gui = thing("ScreenGui"), name = "Three" })
	d.On(true)
	local function draw(k)
		for _ = 1, k do
			clock = clock + 1 / 60
			d.Show({ have = load, of = 7, name = "ICE PICK", round = "chunk", rounds = load > 0 and { { R = 0.1, G = 0.2, B = 0.3 } } or {} })
			face.draw(clock, mp40, 0, false, 0)
			step(1 / 60)
		end
	end
	local function blocks()
		local out = {}
		for i = 1, 60 do local r = named["Round" .. i] if r and r.Visible and not r.gone and (r.BackgroundTransparency or 0) < 0.5 then table.insert(out, r) end end
		return out
	end
	for i = 1, 60 do named["Round" .. i] = nil end
	draw(1)
	check(named.Round1 ~= nil and #blocks() == 0, "nothing in hand: nothing in the slot, from the first frame: " .. #blocks())
	draw(60)
	check(#blocks() == 0, "nor after it: " .. #blocks())
	load = 1
	draw(60)
	local one = blocks()
	check(#one == 1 and one[1].BackgroundColor3.B == 0.3 and named.Cut ~= nil, "one: a block of its own colour: " .. #one)
	check(one[1] and one[1].Position and one[1].Position.X.Scale > 0.05, "in the slot, not up in the corner")
	load = 0
	draw(60)
	check(#blocks() == 0 and warned == before, "and gone again")
end

print(("%d checks, %d bad"):format(n, bad))
if bad > 0 then os.exit(1) end
