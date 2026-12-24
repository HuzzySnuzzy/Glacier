-- tools/test_snow.lua: rain that is snow where it freezes (Player/Rain, run as
-- it is, over a made-up yard), the map's warmth being set (Glacier.WeatherNow,
-- SetTemperature, GlacierModules/Regions) and Dev_Baseplate's weather buttons,
-- outside Roblox. Run by tools/check_place.py; prints FAIL: lines.
--
--   lua5.1 tools/test_snow.lua <repo root>

local root = arg[1] or "."
local fails = 0
local function check(cond, what) if not cond then fails = fails + 1 print("FAIL: " .. what) end end
local function read(p) local f = assert(io.open(root .. "/src/" .. p)) local s = f:read("*a") f:close() return s end
-- Luau's a += b, written out.
local function converted(text)
	return (text:gsub("([%a_][%w_%.]*)%s*([%+%-%*/])=%s*([^\n]*)", function(lhs, op, rest)
		local body, tail = rest:match("^(.-)(%s+end%)?%s*)$")
		if not body then body, tail = rest, "" end
		return lhs .. " = " .. lhs .. " " .. op .. " (" .. body .. ")" .. tail
	end))
end

math.clamp = function(v, a, b) assert(a <= b, "clamp the wrong way round") return math.max(a, math.min(b, v)) end
table.clone = function(t) local c = {} for k, v in pairs(t) do c[k] = v end return c end
table.find = table.find or function(t, v) for i, x in ipairs(t) do if x == v then return i end end end

-- VALUES -----------------------------------------------------------------------
local kinds = setmetatable({}, { __mode = "k" })
local function tag(kind, t) kinds[t] = kind return t end
function typeof(v) return kinds[v] or type(v) end
local function num(v) assert(type(v) == "number" and v == v and math.abs(v) < 1e9, "not a number: " .. tostring(v)) return v end
local V = {}
local function vec(x, y, z) return tag("Vector3", setmetatable({ X = num(x), Y = num(y), Z = num(z) }, V)) end
V.__index = function(v, k)
	if V[k] then return V[k] end
	local m = math.sqrt(v.X ^ 2 + v.Y ^ 2 + v.Z ^ 2)
	if k == "Magnitude" then return m elseif k == "Unit" then return vec(v.X / m, v.Y / m, v.Z / m) end
end
V.__add = function(a, b) return vec(a.X + b.X, a.Y + b.Y, a.Z + b.Z) end
V.__sub = function(a, b) return vec(a.X - b.X, a.Y - b.Y, a.Z - b.Z) end
V.__mul = function(a, k) return vec(a.X * k, a.Y * k, a.Z * k) end
function V.Min(a, b) return vec(math.min(a.X, b.X), math.min(a.Y, b.Y), math.min(a.Z, b.Z)) end
function V.Max(a, b) return vec(math.max(a.X, b.X), math.max(a.Y, b.Y), math.max(a.Z, b.Z)) end
Vector3 = { new = vec, zero = vec(0, 0, 0), one = vec(1, 1, 1) }
Vector2 = { new = function(x, y) return tag("Vector2", { X = num(x), Y = num(y) }) end }
Vector2.zero = Vector2.new(0, 0)
local CF = {}
CF.__index = CF
CF.__mul = function(a) return a end
local function frame(p) return tag("CFrame", setmetatable({ Position = p, LookVector = vec(0, 0, -1) }, CF)) end
CFrame = { new = function(x, y, z) return frame(typeof(x) == "Vector3" and x or vec(x, y, z)) end,
	Angles = function() return frame(vec(0, 0, 0)) end }
local C = {}
C.__index = C
local function colour(r, g, b) return tag("Color3", setmetatable({ R = num(r), G = num(g), B = num(b) }, C)) end
function C:Lerp(o, k) return colour(self.R + (o.R - self.R) * k, self.G + (o.G - self.G) * k, self.B + (o.B - self.B) * k) end
Color3 = { new = colour, fromRGB = function(r, g, b) return colour(r / 255, g / 255, b / 255) end }
ColorSequence = { new = function(a) assert(typeof(a) == "Color3") return tag("ColorSequence", { a }) end }
NumberRange = { new = function(a, b) b = b or a assert(num(a) <= num(b), "NumberRange the wrong way round") return tag("NumberRange", { Min = a, Max = b }) end }
NumberSequenceKeypoint = { new = function(t, v, e) assert(not e or e <= v) return { Time = num(t), Value = num(v) } end }
NumberSequence = { new = function(a, b)
	if type(a) == "number" then a = { NumberSequenceKeypoint.new(0, a), NumberSequenceKeypoint.new(1, b or a) } end
	assert(a[1].Time == 0 and a[#a].Time == 1, "NumberSequence runs 0 to 1")
	return tag("NumberSequence", a)
end }
Enum = setmetatable({}, { __index = function(_, k) return setmetatable({}, { __index = function(_, n) return k .. "." .. n end }) end })
Random = { new = function() return { NextNumber = function(_, a, b) return (a or 0) + math.random() * ((b or 1) - (a or 0)) end } end }

-- INSTANCES --------------------------------------------------------------------
-- Strict about what a part and an emitter have; anything goes on the rest.
local function set(text) local t = {} for w in text:gmatch("%S+") do t[w] = true end return t end
local PROPS = {
	Part = set("Anchored CanCollide CanQuery CanTouch CastShadow Transparency Size CFrame Color Material"),
	ParticleEmitter = set("Texture Size Transparency Speed SpreadAngle Acceleration EmissionDirection Orientation Rotation RotSpeed"
		.. " LightInfluence LightEmission Rate Lifetime Color FlipbookLayout FlipbookMode"),
	Attachment = set("WorldPosition"), Folder = {},
}
local M, I = {}, {}
local function signal()
	local s = { list = {} }
	function s.Connect(_, f) local c = { f = f } s.list[c] = true return { Disconnect = function() s.list[c] = nil end } end
	function s.Fire(_, ...) local now = {} for c in pairs(s.list) do now[#now + 1] = c end for _, c in ipairs(now) do c.f(...) end end
	return s
end
local function make(class, props)
	local o = tag("Instance", setmetatable({}, I))
	for k, v in pairs({ class = class, p = { Name = class }, kids = {}, attrs = {}, changed = {}, emitted = 0, Destroying = signal() }) do rawset(o, k, v) end
	for k, v in pairs(props or {}) do o[k] = v end
	return o
end
I.__index = function(o, k)
	if M[k] then return M[k] end
	if o.p[k] ~= nil then return o.p[k] end
	for _, c in ipairs(o.kids) do if c.p.Name == k then return c end end
end
I.__newindex = function(o, k, v)
	local has = PROPS[o.class]
	assert(k == "Name" or k == "Parent" or not has or has[k], tostring(k) .. " is not a member of " .. o.class)
	if k == "Parent" then
		if o.p.Parent then for i, c in ipairs(o.p.Parent.kids) do if c == o then table.remove(o.p.Parent.kids, i) break end end end
		if v then table.insert(v.kids, o) end
	end
	o.p[k] = v
end
function M:Destroy() self.Destroying:Fire() self.Parent = nil end
function M:IsA(c) return self.class == c end
function M:GetChildren() return table.clone(self.kids) end
function M:FindFirstChild(n, deep)
	for _, k in ipairs(self.kids) do
		if k.p.Name == n then return k end
		local d = deep and k:FindFirstChild(n, true)
		if d then return d end
	end
end
M.WaitForChild = M.FindFirstChild
function M:IsDescendantOf() return true end
function M:GetAttribute(k) return self.attrs[k] end
function M:GetAttributeChangedSignal(k) self.changed[k] = self.changed[k] or signal() return self.changed[k] end
function M:SetAttribute(k, v)
	if self.attrs[k] == v then return end
	self.attrs[k] = v
	if self.changed[k] then self.changed[k]:Fire() end
end
function M:Emit(n) self.emitted = self.emitted + n end
function M:Play() self.p.IsPlaying = true rawset(self, "played", (rawget(self, "played") or 0) + 1) end
Instance = { new = function(class) return make(class) end }
RaycastParams = { new = function() return {} end }

-- THE YARD: bare ground, and off to the east a shed with a flat roof. Down is
-- the only way anything is looked at here.
local ground = { top = 0, bottom = -4 }
local shed = { top = 12, bottom = 11, x0 = 6, x1 = 30, z0 = -14, z1 = 14 }
local world = make("Workspace")
local solid = { Transparency = 0 }
rawset(world, "Raycast", function(_, from, dir)
	assert(dir.X == 0 and dir.Z == 0 and dir.Y < 0)
	local best
	for _, b in ipairs({ ground, shed }) do
		if (not b.x0 or (from.X >= b.x0 and from.X <= b.x1 and from.Z >= b.z0 and from.Z <= b.z1))
			and from.Y > b.top and from.Y + dir.Y <= b.top and (not best or b.top > best) then best = b.top end
	end
	return best and { Position = vec(from.X, best, from.Z), Normal = vec(0, 1, 0), Instance = solid } or nil
end)
rawset(world, "BulkMoveTo", function() end)
workspace = world

local clock = 100
os.clock = function() return clock end
local storage, sounds = make("ReplicatedStorage"), make("SoundService")
local folder = make("Folder", { Name = "GlacierModules", Parent = storage })
local content = make("Folder", { Name = "GlacierContent", Parent = storage })
local regions = {}
local encoded = {}
local services = { Workspace = world, ReplicatedStorage = storage, SoundService = sounds,
	Players = { GetPlayers = function() return {} end },
	HttpService = { JSONEncode = function(_, t) local k = "json" .. #encoded + 1 encoded[#encoded + 1] = t return k end,
		JSONDecode = function(_, k) return assert(encoded[tonumber(k:match("%d+"))]) end },
	CollectionService = { GetTagged = function(_, t) return t == "GlacierRegion" and table.clone(regions) or {} end,
		HasTag = function() return false end, GetInstanceAddedSignal = signal, GetInstanceRemovedSignal = signal } }
game = { GetService = function(_, n) return assert(services[n], n) end }
task = { spawn = function(f, ...) f(...) end, delay = function(_, f, ...) f(...) end }

local images = { streaks = 1, splash = 2, ripple = 3, snow = 4 }
local config = { cl_weather_rain = 1, cl_weather_lens = 1 }
local loaded = {
	Config = config, RainImages = images, Water = { Contains = function() return false end },
	SoundKeys = { Defs = { rain_loop = { ids = { "rain" }, volume = 0.6 } } },
}
for _, n in ipairs({ "Config", "RainImages", "Water", "SoundKeys", "LensDrops", "Regions", "RegionFields", "Temperature", "WeatherKinds", "DeathBarriers" }) do
	make("ModuleScript", { Name = n, Parent = folder })
end
require = function(m)
	local n = type(m) == "string" and m or m.Name
	if not loaded[n] then loaded[n] = assert(loadstring(converted(read("ReplicatedStorage/GlacierModules/" .. n .. ".luau")), n))() end
	return loaded[n]
end
local Fields = require("RegionFields")
make("Configuration", { Name = Fields.ENGINE_DEFAULT, Parent = content }):SetAttribute("World_Temperature", 21)
local function region(attrs) local r = make("Configuration", { Parent = world }) for k, v in pairs(attrs) do r:SetAttribute(k, v) end table.insert(regions, r) return r end

-- HOW MUCH IS SNOW ---------------------------------------------------------------
local T, Regions, Kinds = require("Temperature"), require("Regions"), require("WeatherKinds")
check(T.Snow(21, 0) == 0 and T.Snow(3, 0) == 0 and T.Snow(0, 0) == 1 and T.Snow(-30) == 1, "rain above freezing, snow under it")
check(T.Snow(1.5, 0) > 0.4 and T.Snow(1.5, 0) < 0.6, "sleet between")
local snowy = Kinds.Look(Kinds.KINDS.snow)
check(snowy.rain > 0 and T.Snow(21, snowy.frost) == 1, "the snow weather snows on a mild map")
check(T.Snow(55, 1) == 0, "and not in a boiler room")
check(T.Snow(21, Kinds.Look(Kinds.KINDS.downpour).frost) == 0, "a downpour is rain")

-- THE RAIN ITSELF ------------------------------------------------------------------
local cam = make("Camera", { Name = "Camera", CFrame = frame(vec(0, 5, 0)), ViewportSize = Vector2.new(1600, 900), FieldOfView = 70, NearPlaneZ = -0.1, Parent = world })
world.CurrentCamera = cam
region({ Min = vec(-300, -10, -300), Max = vec(-40, 60, 300), World_Temperature = -12 })     -- a cold valley to the west
region({ Min = vec(5, -1, -15), Max = vec(31, 11, 15), World_Temperature = -20 })            -- the shed is a freezer
loaded.SoundClock = { Set = function(s, own) s.PlaybackSpeed = own end }      -- (tools/test_soundclock.lua is about it)
script = { Parent = { WaitForChild = function(_, n) return n end } }
local Rain = assert(loadstring(converted(read("ServerScriptService/Glacier1/Player/Rain.luau")), "Rain"))()
local function run(seconds, amount, cold)
	for _ = 1, math.floor(seconds * 30 + 0.5) do clock = clock + 1 / 30 Rain.Update(1 / 30, amount, Color3.new(0.7, 0.75, 0.8), cold or 0) end
end
local function falling()
	local f, out = cam:FindFirstChild("GlacierRain"), { rain = {}, snow = {}, alive = 0 }
	for _, p in ipairs(f and f.kids or {}) do
		local e = p:FindFirstChild("ParticleEmitter")
		if e and (p.Name == "Rain" or p.Name == "Snow") and e.Rate > 0 then
			table.insert(p.Name == "Rain" and out.rain or out.snow, { part = p, e = e })
			out.alive = out.alive + e.Rate * e.Lifetime.Max
		end
	end
	return out
end
local function splashes()
	local n = 0
	local s = cam:FindFirstChild("GlacierRain"):FindFirstChild("RainSplashes")
	for _, a in ipairs(s and s.kids or {}) do for _, e in ipairs(a.kids) do n = n + e.emitted end end
	return n
end

run(3, 1.6)
local now = falling()
check(#now.rain > 100, "it rains")
local west, wrong = 0, 0
for _, d in ipairs(now.snow) do if d.part.CFrame.Position.X < -40 then west = west + 1 else wrong = wrong + 1 end end
check(west > 10 and wrong == 0, ("snow in the cold valley only (%d there, %d not)"):format(west, wrong))
for _, d in ipairs(now.rain) do if d.part.CFrame.Position.X < -48 then wrong = wrong + 1 end end
check(wrong == 0, "and no rain in it")
check(Rain.Snow() == 0 and splashes() > 50 and sounds.GlacierRain.Volume > 0.1, "splashes and its sound, where you are")
check(Rain.Over(vec(0, 3, 0)) == 1.6 and Rain.Over(vec(15, 3, 0)) == 0 and Rain.Over(vec(-60, 3, 0)) == 0, "wet in the open, not under the roof, nor in the snow")

-- Set to freezing, it turns.
storage:SetAttribute("GlacierTemperature", -15)
check(Regions.TemperatureAt(vec(0, 0, 0)) == -15 and Regions.MapTemperature() == -15, "the map is as cold as it is set")
check(Regions.TemperatureAt(vec(-60, 0, 0)) == -12 and Regions.TemperatureAt(vec(15, 3, 0)) == -20, "a region of its own temperature keeps it")
run(1.2, 1.6)
now = falling()
check(#now.rain > 50 and #now.snow > 50 and Rain.Snow() > 0.2 and Rain.Snow() < 0.8, "half way, some of each")
run(3.5, 1.6)
now = falling()
check(#now.rain == 0 and #now.snow > 100 and Rain.Snow() == 1, "then all snow")
check(now.alive < 1100, ("no more pictures than a screen can take (%d)"):format(now.alive))
local before = splashes()
run(1, 1.6)
check(splashes() == before and sounds.GlacierRain.Volume == 0, "snow lands without a splash or a sound")
check(Rain.Over(vec(0, 3, 0)) == 0 and Rain.Amount() == 1.6, "and wets nobody")
local low, over = 0, 0
for _, d in ipairs(now.snow) do
	local at, size = d.part.CFrame.Position, d.part.Size
	local foot = at.Y - size.Y / 2
	check(size.X == size.Z and d.e.Lifetime.Min > 0.3, "flakes fill a cell")
	if at.X > shed.x0 and at.X < shed.x1 and math.abs(at.Z) < 14 then
		over = over + 1
		if foot - d.e.Speed.Max * d.e.Lifetime.Max - d.e.Size[1].Value / 2 < shed.top - 0.01 then low = low + 1 end
	elseif at.X < -20 and foot > 0.01 then
		low = low + 1
	end
end
check(over > 5 and low == 0, ("down to the ground, never through the shed's roof (%d of %d wrong)"):format(low, over))

-- And back.
storage:SetAttribute("GlacierTemperature", nil)
run(4, 1.6)
now = falling()
check(#now.rain > 100 and Rain.Snow() == 0 and Regions.MapTemperature() == 21, "warm again, it rains again")

-- A cold weather does it too; and with no picture there are plain flakes.
run(1, 0)
check(cam:FindFirstChild("GlacierRain") == nil and Rain.Snow() == 0, "it stops")
images.snow = 0
run(3, 1, snowy.frost)
now = falling()
check(#now.snow > 100 and #now.rain == 0, "the snow weather snows from the first flake")
check(now.snow[1].e.Texture:find("%d%d%d%d") and now.snow[1].e.Size[1].Value < 1 and now.alive < 1800, "one by one, with no picture")
run(1, 0)

-- THE WEATHER BUTTONS ----------------------------------------------------------------
-- Glacier's own functions, cut out of it.
local Glacier = {}
do
	local text = read("ReplicatedStorage/Glacier.luau")
	local cut = "local Glacier, ReplicatedStorage, requireServer = ...\n"
	for _, n in ipairs({ "SetWeather", "SetTemperature", "WeatherNow" }) do
		cut = cut .. assert(text:match("\n(function Glacier%." .. n .. "%(.-\nend\n)"), n)
	end
	assert(loadstring(converted(cut), "Glacier"))(Glacier, storage, function() end)
end
check(Glacier.WeatherNow().rain == 0 and Glacier.WeatherNow().name == nil and Glacier.WeatherNow().temperature == 21, "a clear mild day")

-- The panel, from the map's own file.
local map = read("ReplicatedStorage/Maps/Dev_Baseplate.model.json")
local at = assert(map:find('"name": "WeatherPanel"', 1, true), "no WeatherPanel on Dev_Baseplate")
map = map:sub(at, assert(map:find('"name": "AmmoDemo"', at, true)))
local function source(after)
	local s = assert(map:match('"name": "' .. after .. '",%s*"className": "ModuleScript",%s*"properties": {%s*"Source": "(.-[^\\])"\n'), after)
	return (s:gsub("\\(.)", function(c) return ({ n = "\n", t = "\t" })[c] or c end))
end
local Panel = assert(loadstring(converted(source("Panel")), "Panel"))()
check(source("Behavior"):find("OnDamaged = Panel.Press", 1, true) and source("Behavior"):find("OnUse = Panel.Press", 1, true), "shot or used, a button is pressed")
local panel, buttons, shapes = make("Model", { Name = "WeatherPanel" }), {}, {}
for name, size, pos, rest in map:gmatch('"name": "(%w+)",%s*"className": "Part",%s*"properties": {%s*"Anchored": true,%s*"Size": (%b[]),%s*"CFrame": {%s*"CFrame": {%s*"position": (%b[])(.-)"children"') do
	local attrs = rest:match('"attributes": (%b{})')
	if attrs then
		check(rest:find('"Destructible"', 1, true) and rest:find('"GlacierUse"', 1, true), name .. " can be shot and used")
		local b = make("Part", { Name = name, Color = Color3.new(0.5, 0.7, 0.9), Material = "x", Parent = panel })
		make("TextLabel", { Name = "Label", Parent = b })
		make("Sound", { Name = "Click", Parent = b })
		for k, v in attrs:gmatch('"(%w+)": ([^,\n}]+)') do b:SetAttribute(k, tonumber(v) or v:match('"(.*)"')) end
		buttons[name] = b
		local w, h = size:match("([%d%.]+),%s*([%d%.]+)")
		local x, y = pos:match("(%-?[%d%.]+),%s*(%-?[%d%.]+)")
		table.insert(shapes, { name = name, x = tonumber(x), y = tonumber(y), w = tonumber(w), h = tonumber(h) })
	end
end
check(#shapes == 9, "nine buttons (" .. #shapes .. ")")
for i, a in ipairs(shapes) do
	for j = i + 1, #shapes do
		local b = shapes[j]
		check(math.abs(a.x - b.x) >= (a.w + b.w) / 2 or math.abs(a.y - b.y) >= (a.h + b.h) / 2, a.name .. " is over " .. b.name)
	end
end
local display = make("Part", { Name = "Display", Parent = panel })
local screen = make("TextLabel", { Name = "Now", Parent = display })
for _, b in pairs(buttons) do Panel.Init({ instance = b, Glacier = Glacier }) end
local function press(name, extra)
	clock = clock + 1
	local ctx = { instance = buttons[name], Glacier = Glacier, kind = "bullet" }
	for k, v in pairs(extra or {}) do ctx[k] = v end
	check(Panel.Press(ctx) == 0, "a shot never hurts " .. name)
end
local function lit(name) return tostring(buttons[name].Material):find("Neon") ~= nil end
check(screen.Text == "CLEAR   21 °C" and lit("Clear") and lit("Normal") and not lit("Rain"), "clear and mild to begin with: " .. tostring(screen.Text))
press("Rain")
check(screen.Text == "RAIN   21 °C" and lit("Rain") and not lit("Clear"), "rain: " .. screen.Text)
press("Freezing")
check(screen.Text == "SNOW   -15 °C" and lit("Freezing") and lit("Rain") and not lit("Normal"), "rain and freezing is snow: " .. screen.Text)
press("Downpour")
check(screen.Text == "HEAVY SNOW   -15 °C", "a downpour of it: " .. screen.Text)
press("Hot")
check(screen.Text == "DOWNPOUR   45 °C" and lit("Hot"), "and hot is rain: " .. screen.Text)
press("Normal")
for _ = 1, 4 do press("Colder") end
check(Glacier.WeatherNow().temperature == 1 and screen.Text:find("^SLEET"), "five degrees at a time, by sleet: " .. screen.Text)
-- A shotgun's pellets are one press; a blast is none.
for _ = 1, 8 do Panel.Press({ instance = buttons.Colder, Glacier = Glacier, kind = "bullet" }) end
check(Glacier.WeatherNow().temperature == 1, "pellets straight after a press do nothing more")
press("Warmer", { kind = "explosion" })
check(Glacier.WeatherNow().temperature == 1, "a blast presses nothing")
for _ = 1, 40 do press("Warmer") end
check(Glacier.WeatherNow().temperature == 70, "no hotter than it should go")
press("Clear") press("Normal")
check(screen.Text == "CLEAR   21 °C" and storage:GetAttribute("GlacierWeather") == nil and storage:GetAttribute("GlacierTemperature") == nil, "and all put back")
-- Set from the console, it shows; and the map gone, it lets go.
Glacier.SetWeather("Fog")
check(screen.Text == "FOG   21 °C" and lit("Fog"), "set elsewhere, it shows: " .. screen.Text)
check(Kinds.KINDS.fog.name == nil and not Glacier.SetWeather("nonsense"), "the weathers themselves are left alone")
panel:Destroy()
Glacier.SetWeather(nil)
check(screen.Text == "FOG   21 °C", "a panel that is gone listens no more")

print(fails == 0 and "snow: ok" or (fails .. " failed"))
os.exit(fails == 0 and 0 or 1)
