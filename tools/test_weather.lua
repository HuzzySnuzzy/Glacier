-- tools/test_weather.lua: weathers by name and how one becomes another
-- (ReplicatedStorage.GlacierModules.WeatherKinds), outside Roblox. Run by
-- tools/check_place.py; prints FAIL: lines.
--
--   lua5.1 tools/test_weather.lua <repo root>

local root = arg[1] or "."
local fails = 0
local function check(cond, what) if not cond then fails = fails + 1 print("FAIL: " .. what) end end
local function near(a, b) return math.abs(a - b) < 1e-6 end

local C = {}
C.__index = C
function C:Lerp(b, e) return Color3.fromRGB(self.r + (b.r - self.r) * e, self.g + (b.g - self.g) * e, self.b + (b.b - self.b) * e) end
Color3 = { fromRGB = function(r, g, b) return setmetatable({ r = r, g = g, b = b }, C) end }

local W = assert(loadfile(root .. "/src/ReplicatedStorage/GlacierModules/WeatherKinds.luau"))()

for _, name in ipairs(W.Names()) do
	local k = W.Get(name)
	check(type(k.fadeIn) == "number" and type(k.fadeOut) == "number", name .. " has no fades")
	for _, f in ipairs({ "density", "offset", "haze", "glare", "color", "decay" }) do
		check(k.fog and k.fog[f] ~= nil, name .. "'s fog has no " .. f .. " (it would jump changing to another)")
	end
end
check(W.Get("DownPour") == W.KINDS.downpour, "names in any case")
check(W.Get("clear") == nil and W.Get(nil) == nil, "clear is none")

local none, pour = W.Look(nil), W.Look(W.KINDS.downpour)
local ice = W.Look({ fog = { density = 0.82, color = Color3.fromRGB(196, 214, 228) }, ground = { amount = 1.3 } })
check(none.rain == 0 and none.fogShare == 0 and none.ground == 0, "no weather is nothing")
check(near(W.Blend(none, pour, 0.5).rain, 0.8) and near(W.Blend(none, pour, 0.5).fogShare, 0.5), "rolls in")
-- The downpour to the ice round's fog: never through clear.
local mid = W.Blend(pour, ice, 0.5)
check(near(mid.fogShare, 1), "fog stays whole between two weathers")
check(near(mid.fog.density, (0.42 + 0.82) / 2) and near(mid.fog.color.r, (74 + 196) / 2), "fog goes across")
check(near(mid.rain, 0.8) and near(mid.ground, 0.65), "rain thins as the mist comes")
check(W.Blend(pour, ice, 1).rain == 0, "and stops")
-- Cold comes and goes with it.
check(W.KINDS.freeze and W.Look(W.KINDS.freeze).frost == 1 and pour.frost == 0, "a freeze is cold, a downpour is not")
check(near(W.Blend(pour, W.Look(W.KINDS.freeze), 0.5).frost, 0.5) and W.Look({ frost = { amount = 9 } }).frost == 1, "frost rolls in")
-- What falls is as cold from its first flake to its last as it is in between, or a
-- snowfall would begin and end as rain.
local T = assert(loadfile(root .. "/src/ReplicatedStorage/GlacierModules/Temperature.luau"))()
local flakes = W.Look(W.KINDS.snow)
for i = 1, 19 do
	local e = i / 20
	check(T.Snow(21, W.Blend(none, flakes, e).chill) == 1, "it snows from the first, " .. e)
	check(T.Snow(21, W.Blend(flakes, none, e).chill) == 1, "and to the last, " .. e)
	check(T.Snow(21, W.Blend(none, pour, e).chill) == 0 and T.Snow(21, W.Blend(pour, W.Look(W.KINDS.freeze), e).chill) == 0, "rain is rain, a freeze after it or not, " .. e)
end
local turning = W.Blend(pour, flakes, 0.5)
check(turning.chill > pour.chill and turning.chill < flakes.chill, "rain into snow turns by degrees")
check(near(W.Blend(W.Blend(none, flakes, 0.5), none, 0.5).chill, flakes.chill), "turned back half way it is snow still")
-- The Tycoon's blizzard, on a map a few degrees over freezing.
if dofile((arg[1] or ".") .. "/tools/pack_there.lua")("Tycoon") then
local mine = (function() local f = assert(io.open(root .. "/src/ServerStorage/Packs/Tycoon/Gamemodes/Tycoon/Mine.luau")) local s = f:read("*a") f:close() return s end)()
local cold = tonumber(mine:match("local BLIZZARD = {.-frost = { amount = ([%d%.]+) }"))
check(cold and T.Snow(6, cold) == 1 and T.Snow(21, cold) == 1, "a blizzard is snow, all of it")
end

-- The sky closes over with it, and the wind gets up.
for _, name in ipairs(W.Names()) do
	local k = W.Look(W.Get(name))
	check(k.cloudShare == 1 and k.clouds.cover > 0.5 and k.clouds.cover <= 1 and k.clouds.density > 0.3 and k.clouds.density <= 1
		and k.clouds.color, name .. " brings no clouds")
	check(k.gust and k.gust >= 0 and k.gust <= 1, name .. "'s wind has no gusts")
end
check(none.cloudShare == 0 and none.wind == 0 and none.windTimes == 1, "no weather leaves the sky and the wind alone")
check(pour.clouds.cover > W.Look(W.KINDS.rain).clouds.cover and pour.clouds.density > W.Look(W.KINDS.snow).clouds.density, "a downpour's are the heaviest")
check(near(W.Blend(none, pour, 0.5).cloudShare, 0.5) and W.Blend(none, pour, 0.5).clouds.cover == pour.clouds.cover, "clouds come over")
check(near(W.Blend(pour, W.Look(W.KINDS.fog), 0.5).wind, 7) and near(W.Blend(pour, W.Look(W.KINDS.fog), 0.5).windTimes, 0.65), "and the wind drops into a fog")

-- Turned back half way: from where it is.
check(near(W.Blend(mid, pour, 0).rain, 0.8) and near(W.Blend(mid, pour, 1).rain, 1.6), "turned back from where it is")

-- The Depot rains, and Zombies puts the map's weather back after a special round.
local function read(p) local f = assert(io.open(root .. "/" .. p)); local s = f:read("*a"); f:close(); return s end
if dofile((arg[1] or ".") .. "/tools/pack_there.lua")("Zombies") then
local kind = read("src/ServerStorage/Packs/Zombies/Maps/Zombies_Depot.model.json"):match('"Weather": "(%w+)"')
check(kind == "downpour" and W.Get(kind), "the Depot's weather is a downpour")

-- Luau allows 200 locals at a file's top level, and Zombies' main module is
-- at the edge: one over and the whole mode fails to load.
local count = 0
for line in read("src/ServerStorage/Packs/Zombies/Gamemodes/Zombies/init.luau"):gmatch("[^\n]+") do
	if line:match("^local function") then count = count + 1
	elseif line:match("^local ") then
		local names = line:sub(7):gsub("%-%-.*", ""):gsub("=.*", "")
		count = count + 1 + select(2, names:gsub(",", ""))
	end
end
check(count > 100 and count <= 200, "Zombies' main module has " .. count .. " top-level locals (200 at most): hang new ones on Zombies")
end

print(fails == 0 and "weather: ok" or (fails .. " failed"))
os.exit(fails == 0 and 0 or 1)
