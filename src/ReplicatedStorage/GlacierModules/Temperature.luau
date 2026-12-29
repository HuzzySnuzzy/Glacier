-- ModuleScript: ReplicatedStorage.GlacierModules.Temperature
--
-- HOW WARM A PLACE IS, in degrees Celsius: a region's World_Temperature
-- (Regions.TemperatureAt), COMFORTABLE where nothing sets one.
--
--   -10 and under   everything in it is frozen over (Player/Wetness, FrostEdge)
--     5             ...from here down, by degrees
--     3 to 0        rain turns to snow (Player/Rain)
--    10 to 0        people's breath shows, more and more (Player/Breath)
--    21             comfortable: nothing
--    30             warm from here up, by degrees: a warm light, air rising off
--    50 and over    the floor (Player/Heat), and guns slow to cool
--
-- Numbers only, no Roblox: tools/test_temperature.lua runs it.

local Temperature = {}

Temperature.COMFORTABLE = 21
Temperature.COLD, Temperature.FROZEN = 5, -10
Temperature.WARM, Temperature.HOT = 30, 50
Temperature.SLEET, Temperature.SNOW = 3, 0
Temperature.CHILL = 10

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

-- How much of what falls there is snow, 0..1, the rest rain: by how cold it
-- is, or by a freezing weather's frost where it is not hot.
function Temperature.Snow(t, weather)
	return math.max(share((Temperature.SLEET - t) / (Temperature.SLEET - Temperature.SNOW)),
		share((share(weather or 0) - 0.3) / 0.35) * (1 - Temperature.Heat(t)))
end

-- How much of somebody's breath shows, 0..1: by how cold it is, or by a freezing
-- weather's frost where it is not hot.
function Temperature.Breath(t, weather)
	return math.max(share((Temperature.CHILL - t) / Temperature.CHILL), share(weather or 0) * (1 - Temperature.Heat(t)))
end

-- Times as fast a hot barrel cools.
function Temperature.Cooling(t)
	return 1 + 0.8 * Temperature.Cold(t) - 0.5 * Temperature.Heat(t)
end

return Temperature
