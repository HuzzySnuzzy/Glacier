-- ModuleScript: ReplicatedStorage.GlacierModules.Temperature
--
-- HOW WARM A PLACE IS, in degrees Celsius: a region's World_Temperature
-- (Regions.TemperatureAt), COMFORTABLE where nothing sets one.
--
--   -10 and under   everything in it is frozen over (Player/Wetness, FrostEdge)
--     5             ...from here down, by degrees
--    21             comfortable: nothing
--    30             warm from here up, by degrees: a warm light, air rising off
--    50 and over    the floor (Player/Heat), and guns slow to cool
--
-- Numbers only, no Roblox: tools/test_temperature.lua runs it.

local Temperature = {}

Temperature.COMFORTABLE = 21
Temperature.COLD, Temperature.FROZEN = 5, -10
Temperature.WARM, Temperature.HOT = 30, 50

local function share(v) return math.max(0, math.min(v, 1)) end

-- A region's value as degrees; anything that is not a number is comfortable.
function Temperature.Clean(v)
	v = tonumber(v)
	if v == nil or v ~= v then return Temperature.COMFORTABLE end
	return v
end

-- How freezing, and how hot, 0..1. At most one of them is over 0.
function Temperature.Cold(t)
	return share((Temperature.COLD - t) / (Temperature.COLD - Temperature.FROZEN))
end

function Temperature.Heat(t)
	return share((t - Temperature.WARM) / (Temperature.HOT - Temperature.WARM))
end

-- How frozen a body gets at `t` with `weather` of frost (0..1) reaching it: a
-- cold room is cold whatever the weather, and a hot one keeps the weather's off.
function Temperature.Frost(t, weather)
	return math.max(Temperature.Cold(t), share(weather or 0) * (1 - Temperature.Heat(t)))
end

-- Times as fast a hot barrel cools.
function Temperature.Cooling(t)
	return 1 + 0.8 * Temperature.Cold(t) - 0.5 * Temperature.Heat(t)
end

return Temperature
