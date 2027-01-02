-- tools/test_hudholo.lua: the hologram (GlacierModules/HudHolo, HoloImages) and what
-- Multiplayer has on it (Systems/Multiplayer/Pad): the real modules, on stand-ins that
-- complain of a picture that is not on the sheet. Run by tools/check_place.py.
--
--   lua5.1 tools/test_hudholo.lua <repo root>

local root = arg[1] or "."
local packAt = dofile((arg[1] or ".") .. "/tools/pack_there.lua")
local bad, n = 0, 0
local function check(ok, what) n = n + 1 if not ok then bad = bad + 1 print("FAIL: " .. what) end end
local function read(path) local f = assert(io.open(root .. "/src/" .. path)) local s = f:read("*a") f:close() return s end
local GM, MP = "ReplicatedStorage/GlacierModules/", (packAt("Multiplayer") or "src/ServerStorage/Packs/Multiplayer"):sub(5) .. "/Systems/Multiplayer/"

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
Color3 = { new = colour, fromRGB = function(r, g, b) return colour(r / 255, g / 255, b / 255) end }
Enum = setmetatable({}, { __index = function(_, k) return setmetatable({}, { __index = function(_, name) return k .. "." .. name end }) end })
TweenInfo = { new = function() end }
task = { spawn = function() end }

local function thing(class)
	local o = { ClassName = class, Visible = true, attributes = {}, children = {} }
	function o:Destroy() self.gone = true end
	function o:GetAttribute(k) return self.attributes[k] end
	function o:WaitForChild(k) return k end
	function o:FindFirstChild(k) return self.children[k] end
	function o:GetChildren() local out = {} for _, c in pairs(self.children) do out[#out + 1] = c end return out end
	return o
end
local named = {}
Instance = { new = function(class)
	return setmetatable(thing(class), { __newindex = function(t, k, v) rawset(t, k, v) if k == "Name" then named[v] = t end end })
end }
local me, step = thing("Player"), nil
me.Team = { Name = "CT" }
local RS = thing("ReplicatedStorage")
local others = { me }
workspace = { CurrentCamera = { ViewportSize = pair(1600, 900), CFrame = { LookVector = { X = 0, Y = 0, Z = -1 } } }, GetServerTimeNow = function() return clock end }
local services = {
	Players = { LocalPlayer = me, GetPlayers = function() return others end }, ReplicatedStorage = RS,
	RunService = { RenderStepped = { Connect = function(_, fn) step = fn return { Disconnect = function() step = nil end } end } },
	TweenService = { Create = function(_, inst, _, goal) return { Play = function() for k, v in pairs(goal) do inst[k] = v end end } end },
}
game = { GetService = function(_, name) return services[name] end }

local here = { WaitForChild = function(_, k) return k end }
script = { Parent = here }
local loaded = {
	Config = { Values = {}, OnChange = function() return function() end end },
	GameClock = { Now = function() return clock end },
	HudMotion = { Layer = function() return true end },
	DialImages = { Has = function() return false end, PIECES = { body = { 0, 0, 1024, 640 } } },
	HudImages = { Put = function(image, piece) if piece == "grenade" then image.Image = "hud" return true end return false end },
}
local TouchHud, onPhone = assert(loadfile(root .. "/tools/phone_standin.lua"))()(root)
loaded.TouchHud = TouchHud
local words = {}
loaded.HudFont = { ICE = { colour(1, 1, 1), colour(0, 0, 1) }, HOT = { colour(1, 0, 0), colour(1, 0, 0) }, LETHAL = { "lethal" }, TACTICAL = { "tactical" },
	New = function(_, o)
		local w = { text = "", clear = 0 }
		w.Set = function(t) w.text = type(t) == "table" and t[1] or t end
		w.Write = w.Set
		w.Colour = function(c) w.colour = c end
		w.Fade = function(t) w.clear = t end
		words[o.name] = w
		return w
	end }
require = function(name)
	if not loaded[name] then loaded[name] = assert(loadstring(read(GM .. name .. ".luau"), name))() end
	return loaded[name]
end

-- ---- the sheet ----
local Holo = require("HoloImages")
Holo.SHEET = 0
local up = thing("ScreenGui")
local FACE = nil
local G = {
	HudMount = function() return thing("Frame") end, AmmoFace = function(f) FACE = f end, IsAlive = function() return true end,
	MenuOpen = function() return false end, ClassesOpen = function() return false end, OpenClasses = function() end,
	State = { playerPuppet = thing("Model"), currentWeaponStats = { slot = "primary" } },
}
local HudDevice = require("HudDevice")
G.HudDevice = function(o) return HudDevice.New(G, o) end
check(G.HudDevice({ gui = up, look = "holo" }) == nil, "none without its sheet")
Holo.SHEET = 42
local abilities = require("Abilities")
for _, a in ipairs(abilities.LIST) do check(Holo.PIECES["icon_" .. a.key] ~= nil, "an icon for the ability " .. a.key) end
local list = {}
for name, p in pairs(Holo.PIECES) do
	check(p[1] >= 0 and p[2] >= 0 and p[1] + p[3] <= 1024 and p[2] + p[4] <= 1024, name .. " is on the sheet")
	for other, q in pairs(list) do
		check(p[1] + p[3] <= q[1] or q[1] + q[3] <= p[1] or p[2] + p[4] <= q[2] or q[2] + q[4] <= p[2], name .. " is clear of " .. other)
	end
	list[name] = p
end

-- ---- Multiplayer's ----
if packAt("Multiplayer") then
local defined, laid = {}, "none"
G.Input = {
	UsingPad = function() return false end, UsingTouch = function() return false end, KeyLabel = function(c) return ({ ["+showscores"] = "Tab", drop = "H", mp_classes = "L" })[c] end,
	DefineCommand = function(name) defined[name] = true return true end, Overlay = function(m) laid = m end,
}
local Pad = assert(loadstring(read(MP .. "Pad.luau"), "Pad"))()
check(Pad.Nth(1) == "1ST" and Pad.Nth(2) == "2ND" and Pad.Nth(3) == "3RD" and Pad.Nth(4) == "4TH" and Pad.Nth(11) == "11TH" and Pad.Nth(12) == "12TH" and Pad.Nth(21) == "21ST", "how a place is said")
local a, b, c = { score = 100, kills = 1 }, { score = 100, kills = 3 }, { score = 50, kills = 9 }
check(Pad.Place({ a, b, c }, a) == 2 and Pad.Place({ a, b, c }, b) == 1 and Pad.Place({ a, b, c }, c) == 3 and Pad.Place({ a }, nil) == nil, "who is where")
local pad = Pad.New(up, G)
check(pad.device ~= nil and defined.mp_classes, "up, with its button")
local match = thing("Folder")
G.State.playerPuppet.attributes.Health = 100
me.attributes.ClassAbility = "scavenger"
local held = { class = "ak47", stats = { name = "AK-47", magSize = 30 }, mag = 15, reserve = 90 }
local function frames(k)
	for _ = 1, k do
		clock = clock + 1 / 60
		if FACE then FACE.draw(clock, held, 1, false, 0) end
		step(1 / 60)
	end
end
pad.Paint(match)
check(FACE ~= nil and FACE.names and type(laid) == "table", "it has the ammo and the d-pad")
frames(1)
check(named.Hologram.Visible and named.Pane.ImageTransparency == 1, "it comes on")
frames(60)
check(named.Pane.ImageTransparency == 0 and words.Mag.text == "15" and words.Reserve.text == "90" and words.Name.text == "AK-47", "all of it, the ammo")
check(named.Seg10.ImageTransparency == 0 and named.Seg11.ImageTransparency > 0.8, "half its lights")
check(words.upCount.text == "1ST" and words.upKey.text == "Tab" and named.upLit.Visible and not named.rightLit.Visible and named.leftLit.Visible, "its plates")
check(named.Middle.Visible and named.Middle.ImageRectOffset.X == Holo.PIECES.icon_scavenger[1], "the ability")
match.children.Bomb = thing("Folder")
match.children.Bomb.attributes = { State = "planted", Boom = clock + 40 }
pad.Paint(match) frames(6)
check(words.Seconds.text == "40" and not named.Middle.Visible and named.Tick24.Visible, "the bomb's seconds " .. words.Seconds.text)
match.children.Bomb = nil
pad.Paint(match) frames(6)
check(words.Seconds.text == "" and named.Middle.Visible, "and over")
G.State.playerPuppet.attributes.Health = 30
pad.Paint(match) frames(60)
check(named.All.Position.X.Scale == 0 and named.Pane.ImageTransparency == 0, "whole again after a hit")
pad.Paint(nil) frames(1)
check(FACE == nil and laid == nil and not named.Hologram.Visible, "gone with the match")
pad.device.Destroy()
check(step == nil, "taken down")
end

print(("%d checks, %d bad"):format(n, bad))
if bad > 0 then os.exit(1) end
