-- tools/test_wind.lua: the wind (GlacierModules/Wind), and what Player/Wind and
-- Player/RegionFX make of it and of a weather's clouds, outside Roblox. Run by
-- tools/check_place.py; prints FAIL: lines.
--
--   lua5.1 tools/test_wind.lua <repo root>

local root = arg[1] or "."
local fails, checks = 0, 0
local function check(cond, what) checks = checks + 1 if not cond then fails = fails + 1 print("FAIL: " .. what) end end
local function near(a, b, by) return math.abs(a - b) <= (by or 1e-6) end
local function read(p) local f = assert(io.open(root .. "/src/" .. p)); local s = f:read("*a"); f:close(); return s end
-- Lua 5.1 has no `x += y`.
local function converted(text)
	return (text:gsub("([%a_][%w_%.]*)%s*([%+%-%*/])=%s*([^\n]*)", function(lhs, op, rest)
		local body, tail = rest:match("^(.-)(%s+end%)?%s*)$")
		if not body then body, tail = rest, "" end
		return lhs .. " = " .. lhs .. " " .. op .. " (" .. body .. ")" .. tail
	end))
end
math.clamp = function(v, a, b) assert(a <= b) return math.max(a, math.min(b, v)) end
table.clear = function(t) for k in pairs(t) do t[k] = nil end end

-- THE RULES --------------------------------------------------------------------
local W = assert(loadstring(read("ReplicatedStorage/GlacierModules/Wind.luau"), "Wind"))()
do
	local x, z = W.Vector(10, 0)
	check(near(x, 0) and near(z, -10), "0 degrees is north, -Z")
	x, z = W.Vector(10, 90)
	check(near(x, 10) and near(z, 0), "90 is east, +X")
	for d = 0, 345, 15 do
		local s, back = W.Of(W.Vector(7, d))
		check(near(s, 7) and near(back, d, 1e-4), "there and back: " .. d)
	end
	check(W.Of(0, 0) == 0 and select(2, W.Of(0, 0)) == nil, "no wind has no direction")
	check(W.Point(0) == "N" and W.Point(115) == "SE" and W.Point(350) == "N" and W.Point(270) == "W", "the points of the compass")
	check(W.CleanSpeed(-3) == 0 and W.CleanSpeed(1e9) == W.MOST and W.CleanSpeed("12") == 12 and W.CleanSpeed("x") == nil and W.CleanSpeed(0 / 0) == nil, "speeds are kept sane")
	check(W.CleanDirection(-90) == 270 and W.CleanDirection(nil) == nil, "and directions")
	-- Gusts: never backwards, 1 on average, harder with more, none at 0.
	for _, g in ipairs({ 0, 0.35, 0.75, 1 }) do
		local low, high, sum, n, last, jump = math.huge, 0, 0, 0, nil, 0
		for t = 0, 1200, 0.1 do
			local v = W.Gust(t, g)
			low, high, sum, n = math.min(low, v), math.max(high, v), sum + v, n + 1
			if last then jump = math.max(jump, math.abs(v - last)) end
			last = v
		end
		check(low >= 0 and near(sum / n, 1, 0.08), ("gusts of %.2f: %.2f to %.2f, %.2f on average"):format(g, low, high, sum / n))
		check(g == 0 and near(low, 1) and near(high, 1) or g > 0 and high > 1 + g * 0.8 and low < 1 - g * 0.4, "it gusts as much as it is told")
		check(jump < 0.13, "and never in jerks (" .. jump .. ")")
	end
	local s, g = W.Under(4, { wind = 14, windTimes = 1, gust = 0.75 })
	check(s == 18 and g == 0.75, "a weather blows harder")
	s, g = W.Under(4, { wind = 0, windTimes = 0.3 })
	check(near(s, 1.2) and g == W.GUST, "or lies still")
	check(W.Name(0) == "calm" and W.Name(4) == "a light breeze" and W.Name(18) == "windy" and W.Name(60) == "a storm", "by name")
end

-- STAND-INS ----------------------------------------------------------------------
local kinds = setmetatable({}, { __mode = "k" })
local function tag(kind, t) kinds[t] = kind return t end
function typeof(v) return kinds[v] or type(v) end
local V = {}
local function vec(x, y, z) return tag("Vector3", setmetatable({ X = x or 0, Y = y or 0, Z = z or 0 }, V)) end
V.__index = function(v, k)
	if V[k] then return V[k] end
	local m = math.sqrt(v.X ^ 2 + v.Y ^ 2 + v.Z ^ 2)
	if k == "Magnitude" then return m elseif k == "Unit" then return vec(v.X / m, v.Y / m, v.Z / m) end
end
V.__add = function(a, b) return vec(a.X + b.X, a.Y + b.Y, a.Z + b.Z) end
V.__sub = function(a, b) return vec(a.X - b.X, a.Y - b.Y, a.Z - b.Z) end
V.__unm = function(a) return vec(-a.X, -a.Y, -a.Z) end
V.__mul = function(a, k) return vec(a.X * k, a.Y * k, a.Z * k) end
V.__eq = function(a, b) return a.X == b.X and a.Y == b.Y and a.Z == b.Z end
function V.Lerp(a, b, e) return a + (b - a) * e end
Vector3 = { new = vec, zero = vec(0, 0, 0) }
CFrame = { Angles = function(_, y) return { VectorToWorldSpace = function(_, v)
	return vec(v.X * math.cos(y) + v.Z * math.sin(y), v.Y, -v.X * math.sin(y) + v.Z * math.cos(y))
end } end }
local C = {}
C.__index = C
local function colour(r, g, b) return tag("Color3", setmetatable({ R = r, G = g, B = b }, C)) end
function C:Lerp(o, k) return colour(self.R + (o.R - self.R) * k, self.G + (o.G - self.G) * k, self.B + (o.B - self.B) * k) end
Color3 = { new = function(r, g, b) return colour(r or 0, g or 0, b or 0) end, fromRGB = function(r, g, b) return colour(r / 255, g / 255, b / 255) end }
Enum = setmetatable({}, { __index = function(_, k) return setmetatable({}, { __index = function(_, n) return k .. "." .. n end }) end })
RaycastParams = { new = function() return {} end }

local PROPS = {
	Sound = { SoundId = 1, Looped = 1, Volume = 1 }, EqualizerSoundEffect = { LowGain = 1, MidGain = 1, HighGain = 1 },
	Atmosphere = { Density = 1, Offset = 1, Haze = 1, Glare = 1, Color = 1, Decay = 1 },
	Clouds = { Cover = 1, Density = 1, Color = 1, Enabled = 1 },
}
local M, I = {}, {}
local function make(class, props)
	local o = tag("Instance", setmetatable({}, I))
	rawset(o, "class", class) rawset(o, "p", { Name = class }) rawset(o, "kids", {})
	if class == "Clouds" then o.p.Cover, o.p.Density, o.p.Color, o.p.Enabled = 0.5, 0.7, colour(1, 1, 1), true end
	if class == "Atmosphere" then for k in pairs(PROPS.Atmosphere) do o.p[k] = 0.3 end o.p.Color, o.p.Decay = colour(1, 1, 1), colour(1, 1, 1) end
	for k, v in pairs(props or {}) do o[k] = v end
	return o
end
I.__index = function(o, k) if M[k] then return M[k] end return o.p[k] end
I.__newindex = function(o, k, v)
	assert(k == "Name" or k == "Parent" or not PROPS[o.class] or PROPS[o.class][k], tostring(k) .. " is not a member of " .. o.class)
	if k == "Parent" then
		if o.p.Parent then for i, c in ipairs(o.p.Parent.kids) do if c == o then table.remove(o.p.Parent.kids, i) break end end end
		if v then table.insert(v.kids, o) end
	end
	o.p[k] = v
end
function M:IsA(c) return self.class == c end
function M:Destroy() self.Parent = nil end
function M:Play() self.p.IsPlaying = true end
function M:GetChildren() local t = {} for i, k in ipairs(self.kids) do t[i] = k end return t end
function M:FindFirstChildOfClass(c) for _, k in ipairs(self.kids) do if k.class == c then return k end end end
function M:FindFirstChild(n) for _, k in ipairs(self.kids) do if k.p.Name == n then return k end end end
function M:GetAttribute() end
Instance = { new = function(class) return make(class) end }

local clock, shared = 0, 0
os.clock = function() return clock end
local cam = make("Camera", { CFrame = { Position = vec(0, 5, 0) } })
local terrain, lighting, soundService = make("Terrain"), make("Lighting"), make("SoundService")
workspace = { CurrentCamera = cam, Terrain = terrain, GlobalWind = vec(0, 0, 0), casts = 0, FindFirstChild = function() end }

-- THE YARD: open but for a house, x 10 to 50, z -20 to 20, 12 high, open on
-- its west side but for its corners: a porch. A long wall stands at z 60.
local function inHouse(p) return p.X > 10 and p.X < 50 and math.abs(p.Z) < 20 and p.Y < 12 end
function workspace:Raycast(from, dir)
	self.casts = self.casts + 1
	for i = 1, 60 do
		local p = from + dir * (i / 60)
		if p.X > 24 and p.X < 25 and math.abs(p.Z) < 20 and p.Y < 12 or math.abs(p.Z - 60) < 0.5 and p.Y < 20 then
			return { Instance = { CanCollide = true, Transparency = 0 } }
		end
	end
end
local Rain = { Open = function(p) return not inHouse(p) end }
local config, state = { cl_weather_wind = 1, cl_ambience_volume = 1, volume = 1, Command = function() end }, {}
local modules = { Config = config, GameClock = { Shared = function() return shared end, Now = function() return shared end }, Wind = W, State = state, Rain = Rain,
	SoundKeys = { Defs = { wind_loop = { ids = { "rbxassetid://1" }, volume = 0.5 } } },
	SoundClock = { Set = function(s, own) rawset(s, "speed", own) end }, AssetId = {}, Temperature = {} }
local holder = setmetatable({ WaitForChild = function(_, n) return n end }, { __index = function(_, n) return n end })
game = { GetService = function(_, n)
	if n == "ReplicatedStorage" then return { WaitForChild = function() return holder end, FindFirstChild = function() return holder end, GlacierModules = holder } end
	return ({ Workspace = workspace, Lighting = lighting, SoundService = soundService, RunService = {} })[n]
end }
script = { Parent = holder }
require = function(n) return assert(modules[n], "no stand-in for " .. tostring(n)) end
local function load(name) return assert(loadstring(converted(read("ServerScriptService/Glacier1/Player/" .. name .. ".luau")), name))() end

-- ON THE SCREEN ------------------------------------------------------------------
local Wind = load("Wind")
local none = { wind = 0, windTimes = 1 }
local function run(seconds, look)
	local least, most, writes, last = math.huge, 0, 0, nil
	for _ = 1, seconds * 60 do
		clock, shared = clock + 1 / 60, shared + 1 / 60
		Wind.Update(1 / 60, look or none)
		local v = workspace.GlobalWind
		if v ~= last then writes = writes + 1 end
		last = v
		least, most = math.min(least, v.Magnitude), math.max(most, v.Magnitude)
	end
	return least, most, writes
end
Wind.Update(1 / 60, none)
check(workspace.GlobalWind.Magnitude == 0 and Wind.At(vec(0, 5, 0)).Magnitude == 0, "nothing before the regions are looked at")
state.regionWind = { 4, 115, false }
local low, high, writes = run(60)
check(low > 1 and high > 5 and high < 8, ("a light breeze, coming and going (%.1f to %.1f)"):format(low, high))
check(writes < 60 * 15, "set now and then, not every frame (" .. writes .. ")")
check(workspace.GlobalWind.X > 0 and workspace.GlobalWind.Z > -1, "to the south-east")
check(soundService:FindFirstChild("GlacierWind") == nil or soundService:FindFirstChild("GlacierWind").Volume < 0.03, "a light breeze is hardly heard")
local pour = { wind = 14, windTimes = 1, gust = 0.75 }
run(8, pour)
low, high = run(60, pour)
check(low > 4 and high > 26 and high < 42, ("a downpour's, harder and in gusts (%.1f to %.1f)"):format(low, high))
local heard = soundService:FindFirstChild("GlacierWind")
check(heard and heard.IsPlaying and heard.Volume > 0.05, "and it is heard")
local outside = heard.Volume
state.regionWind = { 18, 90, true }
run(20, pour)
check(near(Wind.Now().Unit.X, 1, 0.1) and Wind.Now().Magnitude < 40, "set by hand, the weather adds nothing, and it turns")

-- Shelter.
check(Wind.Share(vec(-60, 5, 0)) == 1, "all of it in the open")
check(Wind.Share(vec(40, 5, 0)) < 0.1, "next to none in the house")
clock = clock + 1 Wind.Update(1 / 60, none)
check(near(Wind.Share(vec(14, 5, 0)), 0.4), "some on the porch, where it blows in")
state.regionWind = { 18, 180, true }
run(20)
check(near(Wind.Share(vec(-100, 5, 66)), 0.45), "less behind a wall")
workspace.casts = 0
for i = 1, 200 do Wind.Share(vec(i * 7, 5, 300)) end
check(workspace.casts <= 4, "a few looks a frame, however much asks (" .. workspace.casts .. ")")

-- What it carries.
local function smoke(up, life) return { Acceleration = vec(0, up, 0), Lifetime = { Max = life } } end
state.regionWind = { 18, 90, true }
run(20)
local out, inside = smoke(1.5, 2), smoke(1.5, 2)
Wind.Blow(out, vec(-60, 5, 0), 0.5)
Wind.Blow(inside, vec(40, 5, 0), 0.5)
check(out.Acceleration.X > 1 and near(out.Acceleration.Y, 1.5), "smoke goes with it, and still up")
check(inside.Acceleration.X < 0.4 and near(inside.Acceleration.Y, 1.5), "straight up indoors")
for _ = 1, 50 do run(0.1) Wind.Blow(out, vec(-60, 5, 0), 0.5) end
check(out.Acceleration.X < 14 * 0.5 / 2 + 0.01 and near(out.Acceleration.Y, 1.5), "however often it is asked, never more than its share")
out.Acceleration = vec(0, 9, 0)
Wind.Blow(out, vec(-60, 5, 0), 0.5)
check(near(out.Acceleration.Y, 9), "a new rise of its own is kept")
cam.CFrame = { Position = vec(40, 5, 0) }
run(4)
local peak = 0
for _ = 1, 600 do clock, shared = clock + 1 / 60, shared + 1 / 60 Wind.Update(1 / 60, pour) peak = math.max(peak, heard.Volume) end
check(peak < 0.3 and heard:FindFirstChild("EqualizerSoundEffect").HighGain < -15, "low and dull from in the house")
config.cl_weather_wind = 0
run(20, pour)
check(workspace.GlobalWind == vec(0, 0, 0) and heard.Volume == 0, "and none, turned off")

-- THE CLOUDS (RegionFX.Overlay) --------------------------------------------------
local FX = load("RegionFX")
local dark = { Clouds = { Cover = 0.97, Density = 0.95, Color = colour(0.3, 0.3, 0.4) }, Atmosphere = { Density = 0.4 } }
FX.Overlay(dark, { Clouds = 0.5, Atmosphere = 0.25 })
local made = terrain:FindFirstChildOfClass("Clouds")
check(made and near(made.Cover, 0.485) and near(made.Density, 0.475), "a place with no clouds is given some, coming in from none")
check(lighting:FindFirstChildOfClass("Atmosphere") and near(lighting:FindFirstChildOfClass("Atmosphere").Density, 0.1), "each by its own share")
FX.Overlay(dark, { Clouds = 1, Atmosphere = 1 })
check(near(made.Cover, 0.97) and near(made.Color.R, 0.3), "closed over")
FX.Overlay(nil)
check(#terrain.kids == 0 and #lighting.kids == 0, "and taken away again")
-- The place's own, back as they were; one turned off is not one.
local off = make("Clouds", { Enabled = false, Parent = terrain })
local mine = make("Clouds", { Cover = 0.4, Density = 0.2, Parent = terrain })
FX.Overlay(dark, { Clouds = 0.5 })
check(near(mine.Cover, 0.685) and off.Cover == 0.5 and #terrain.kids == 2, "over the place's own")
mine.Cover = 0.1
FX.Overlay(dark, { Clouds = 0.5 })
check(near(mine.Cover, 0.535), "changed underneath meanwhile, over that")
FX.Overlay(dark, { Clouds = 0 })
check(near(mine.Cover, 0.1) and near(mine.Density, 0.2) and #terrain.kids == 2, "and back to it")

print(("wind: %d checks, %d bad"):format(checks, fails))
os.exit(fails == 0 and 0 or 1)
