-- ModuleScript: Wind
-- Parent: ReplicatedStorage/GlacierModules
--
-- HOW HARD THE WIND BLOWS, AND WHICH WAY. A speed in studs a second and a
-- direction it blows toward, in degrees as on a compass: 0 north (-Z, up on the
-- minimap), 90 east (+X). From, the first that has one:
--
--   Glacier.SetWind, or `wind` in the console     this map's, until it goes;
--                                                 weather adds nothing to it
--   a region's World_Wind, World_WindDirection    a map's own in its default
--                                                 region; a canyon, a hall
--   Workspace.GlobalWind as the place was saved   (Studio: Workspace > AirProperties)
--   a light breeze (Wind.BREEZE)
--
-- Weather comes on top (WeatherKinds' `wind`): `add` studs a second more,
-- `times` that (fog lies still), and how much it gusts.
--
-- Gusts are worked out from the game's clock, so it gusts on every screen at
-- once, and stands still when the game does. Player/Wind puts it on the
-- screen. Plain Lua: tools/test_wind.lua runs it.

local Wind = {}

Wind.ATTRIBUTE = "GlacierWind"     -- ReplicatedStorage's: Vector2(speed, direction)
Wind.BREEZE = 4                    -- studs a second where nothing says
Wind.DIRECTION = 115               -- ...and which way
Wind.GUST = 0.35                   -- how much a wind gusts by itself, 0..1
Wind.MOST = 80

local function number(v)
	v = tonumber(v)
	if v == nil or v ~= v or v == math.huge or v == -math.huge then return nil end
	return v
end

function Wind.CleanSpeed(v)
	v = number(v)
	return v and math.max(0, math.min(v, Wind.MOST)) or nil
end

function Wind.CleanDirection(v)
	v = number(v)
	return v and v % 360 or nil
end

-- x, z of a wind of `speed` toward `direction`.
function Wind.Vector(speed, direction)
	local a = math.rad(direction)
	return math.sin(a) * speed, -math.cos(a) * speed
end

-- And back: the speed and the direction of x, z (no direction for no wind).
function Wind.Of(x, z)
	local speed = math.sqrt(x * x + z * z)
	if speed < 1e-3 then return 0, nil end
	return speed, math.deg(math.atan2(x, -z)) % 360
end

-- The speed and gust with a weather's `look` (WeatherKinds.Look) on top.
function Wind.Under(speed, look)
	local add, times, gust = look and look.wind or 0, look and look.windTimes or 1, look and look.gust
	return math.min((speed + add) * times, Wind.MOST), gust or Wind.GUST
end

-- How hard it blows at `t` seconds on the game's clock, times its speed: three
-- slow waves that never fall into step, sharper on top than below, 1 on
-- average. `gust` 0 is a steady wind, 1 comes and goes.
function Wind.Gust(t, gust)
	local s = math.sin(t * 0.43) * 0.5 + math.sin(t * 0.97 + 1.7) * 0.32 + math.sin(t * 2.11 + 4.1) * 0.18
	local up = (s * 0.5 + 0.5) ^ 1.7          -- 0..1, mostly low
	return math.max(0, 1 + gust * (up - 0.36) * 1.9)
end

-- It veers a little as it gusts, in degrees.
function Wind.Veer(t, gust)
	return math.sin(t * 0.23 + 0.6) * 14 * gust + math.sin(t * 0.61) * 6 * gust
end

-- What people call it (the Dev_Baseplate board, weather_info).
function Wind.Name(speed)
	if speed < 1 then return "calm" end
	if speed < 7 then return "a light breeze" end
	if speed < 14 then return "a breeze" end
	if speed < 24 then return "windy" end
	if speed < 40 then return "a gale" end
	return "a storm"
end

-- North, north-east...: the point of the compass nearest `direction`.
local POINTS = { "N", "NE", "E", "SE", "S", "SW", "W", "NW" }
function Wind.Point(direction)
	return POINTS[math.floor((direction % 360) / 45 + 0.5) % 8 + 1]
end

return Wind
