-- tools/test_temperature.lua: how warm a place is (GlacierModules/Temperature,
-- Regions.TemperatureAt) and what a death barrier reaches (GlacierModules/
-- DeathBarriers), outside Roblox. Run by tools/check_place.py; prints FAIL: lines.
--
--   lua5.1 tools/test_temperature.lua <repo root>

local root = arg[1] or "."
local packAt = dofile((arg[1] or ".") .. "/tools/pack_there.lua")
local fails = 0
local function check(cond, what) if not cond then fails = fails + 1 print("FAIL: " .. what) end end
local MODULES = root .. "/src/ReplicatedStorage/GlacierModules/"

-- STAND-INS ------------------------------------------------------------------
local V = {}
V.__index = V
local function vec(x, y, z) return setmetatable({ X = x, Y = y, Z = z }, V) end
V.__sub = function(a, b) return vec(a.X - b.X, a.Y - b.Y, a.Z - b.Z) end
local function dot(a, b) return a.X * b.X + a.Y * b.Y + a.Z * b.Z end
function V.Min(a, b) return vec(math.min(a.X, b.X), math.min(a.Y, b.Y), math.min(a.Z, b.Z)) end
function V.Max(a, b) return vec(math.max(a.X, b.X), math.max(a.Y, b.Y), math.max(a.Z, b.Z)) end
Vector3 = { new = vec }
function typeof(v) return getmetatable(v) == V and "Vector3" or type(v) end
-- A box's frame, turned `deg` about Z (as a slope is).
local function frame(at, deg)
	local a = math.rad(deg or 0)
	local r, u, l = vec(math.cos(a), math.sin(a), 0), vec(-math.sin(a), math.cos(a), 0), vec(0, 0, -1)
	return { RightVector = r, UpVector = u, LookVector = l,
		PointToObjectSpace = function(_, p) local d = p - at return vec(dot(d, r), dot(d, u), -dot(d, l)) end }
end

local tagged = {}
local world = { name = "workspace" }
workspace = world
local signal = { Connect = function() return { Disconnect = function() end } end }
local function thing(attrs, extra)
	local t = { attrs = attrs or {}, Parent = world,
		GetAttribute = function(self, k) return self.attrs[k] end,
		IsA = function(_, c) return c == "BasePart" end,
		IsDescendantOf = function() return true end }
	for k, v in pairs(extra or {}) do t[k] = v end
	return t
end
local services = {
	CollectionService = {
		GetTagged = function(_, tag) local out = {} for _, t in ipairs(tagged[tag] or {}) do out[#out + 1] = t end return out end,
		HasTag = function() return false end,
		GetInstanceAddedSignal = function() return signal end, GetInstanceRemovedSignal = function() return signal end,
	},
}
local engineDefault = thing({ World_Temperature = 21 })
local modules = setmetatable({ WaitForChild = function(_, n) return n end }, { __index = function(_, k) return k end })
local mapSet = nil   -- Glacier.SetTemperature
services.ReplicatedStorage = { GetAttribute = function(_, k) return k == "GlacierTemperature" and mapSet or nil end, GlacierModules = modules, WaitForChild = function() return modules end,
	FindFirstChild = function(_, n) return n == "GlacierContent" and { FindFirstChild = function() return engineDefault end } or nil end }
game = { GetService = function(_, n) return services[n] end }
Instance = { new = function() return { Event = signal, Fire = function() end } end }
task = { spawn = function(f, ...) f(...) end }
table.find = table.find or function(t, v) for i, x in ipairs(t) do if x == v then return i end end end
local loaded = {}
require = function(n)
	loaded[n] = loaded[n] or assert(loadfile(MODULES .. n .. ".luau"))()
	return loaded[n]
end
local clock = 0
os.clock = function() return clock end

-- DEGREES ----------------------------------------------------------------------
local T = require("Temperature")
check(T.Cold(21) == 0 and T.Heat(21) == 0 and T.Cooling(21) == 1, "comfortable is neither cold nor hot")
check(T.Cold(-10) == 1 and T.Cold(-40) == 1 and T.Heat(50) == 1 and T.Heat(900) == 1, "all the way, and no further")
check(T.Cold(0) > 0.3 and T.Cold(0) < 0.4 and T.Cold(5) == 0, "water's freezing point is cold already")
check(T.Heat(30) == 0 and T.Heat(40) == 0.5, "warm by degrees")
for t = -60, 90 do check(T.Cold(t) == 0 or T.Heat(t) == 0, t .. " is cold and hot at once") end
check(T.Clean(nil) == 21 and T.Clean("nonsense") == 21 and T.Clean(0 / 0) == 21 and T.Clean("-4") == -4, "what is no number is comfortable")
check(T.Frost(-20, 0) == 1 and T.Frost(21, 0.55) == 0.55, "a cold room freezes in any weather; the weather's frost elsewhere")
check(T.Frost(55, 1) == 0 and T.Frost(40, 1) == 0.5, "a hot room keeps the ice round's frost off")
check(T.Cooling(-20) > 1.5 and T.Cooling(60) == 0.5, "a barrel cools soon in the cold, slowly in the heat")

-- BY REGION ----------------------------------------------------------------------
local Regions = require("Regions")
local far = vec(500, 0, 0)
check(Regions.TemperatureAt(far) == 21, "nowhere in particular is comfortable")
check(not Regions.AnyCold(), "nowhere is cold on a map with no cold region")
tagged.GlacierRegion = {
	thing({ IsDefault = true, World_Temperature = 12 }),
	thing({ Min = vec(-50, -10, -50), Max = vec(50, 40, 50), World_Temperature = -20 }),
	thing({ Min = vec(-5, -10, -5), Max = vec(5, 10, 5), World_Temperature = 24 }),
	thing({ Min = vec(20, -10, 20), Max = vec(30, 10, 30), DisplayName = "A shed" }),
}
clock = 2
check(Regions.AnyCold(), "a cold region is found")
check(Regions.TemperatureAt(far) == 12, "the map's default where no region is")
check(Regions.TemperatureAt(vec(40, 0, 0)) == -20, "a region's own")
check(Regions.TemperatureAt(vec(0, 0, 0)) == 24, "a warm hut in the snow")
check(Regions.TemperatureAt(vec(25, 0, 25)) == -20, "a region that sets none has the one's under it")

-- The map's warmth set while it is played, in its default region's place.
mapSet = -15
check(Regions.TemperatureAt(far) == -15 and Regions.TemperatureAt(vec(0, 0, 0)) == 24, "set for the map: not for a region with its own")
tagged.GlacierRegion = {}
clock = 4
check(Regions.TemperatureAt(far) == -15 and Regions.AnyCold(), "on a map with no regions at all, and it counts as cold")
mapSet = nil
clock = 6
check(Regions.TemperatureAt(far) == 21 and not Regions.AnyCold(), "and put back")

-- DEATH BARRIERS --------------------------------------------------------------
local slab = thing({}, { CFrame = frame(vec(0, -60, 0)), Size = vec(200, 1, 200) })
local lava = thing({ BarrierFor = "players", BarrierCause = "lava" }, { CFrame = frame(vec(300, 0.35, 0)), Size = vec(12, 0.7, 12) })
local slope = thing({ BarrierFor = "npcs" }, { CFrame = frame(vec(600, 0, 0), 45), Size = vec(40, 1, 10) })
tagged.DeathBarrier = { slab, lava, slope }
local B = require("DeathBarriers")
local function at(x, y, z, kind) local p = vec(x, y, z) return B.Hit(p, p, kind or "player") end
check(at(0, -58, 0) == slab and at(0, -50, 0) == nil and at(120, -60, 0) == nil, "in it, over it, past its edge")
check(B.Hit(vec(0, -40, 0), vec(0, -75, 0), "npc") == slab, "falling right through it between two looks")
check(B.Hit(vec(-150, -40, 0), vec(150, -40, 0), "npc") == nil, "passing over it")
check(at(300, 2.45, 0) == lava and at(300, 9, 0) == nil, "standing in a pool of it, jumping over")
check(at(300, 2.45, 0, "npc") == nil, "for players: not NPCs")
check(at(306.5, 2.45, 0) == lava and at(307.5, 2.45, 0) == nil, "a foot in it, and none")
check(at(307, 9.5, 0) == nil, "beside and over it")
check(at(600, 0, 0, "npc") == slope and at(610, 10, 0, "npc") == slope and at(610, 0, 0, "npc") == nil, "one that slopes")
check(at(600, 0, 0) == nil, "for NPCs: not players")
check(B.Cause(lava) == "lava" and B.Cause(slab) == "death barrier", "what killed them")
lava.attrs.BarrierEnabled = false
check(at(300, 2.45, 0) == nil, "switched off")
-- Standing on a floor flush over it, or against a wall it is behind.
local under = thing({}, { CFrame = frame(vec(900, -0.5, 0)), Size = vec(50, 1, 50) })
check(not B.Meets(under.CFrame, under.Size, vec(900, 2.45, 0), vec(900, 2.45, 0), B.BODY), "through a floor")

-- Every map the repo ships has one under it.
local function read(p) local f = assert(io.open(root .. "/" .. p)); local s = f:read("*a"); f:close(); return s end
for _, map in ipairs({ "src/ReplicatedStorage/Maps/Dev_Baseplate.model.json", (packAt("Zombies") or "src/ServerStorage/Packs/Zombies") .. "/Maps/Zombies_Depot.model.json" }) do
	if map:find("/Packs/", 1, true) and not packAt("Zombies") then else check(read(map):find('"DeathBarrier_Under"', 1, true), map .. " has no death barrier under it") end
end

print(fails == 0 and "temperature: ok" or (fails .. " failed"))
os.exit(fails == 0 and 0 or 1)
