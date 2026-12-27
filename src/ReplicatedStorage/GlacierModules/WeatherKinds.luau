-- ModuleScript: WeatherKinds
-- Parent: ReplicatedStorage
--
-- WEATHERS BY NAME, for Glacier.SetWeather("downpour"), a map's `Weather`
-- attribute and the `weather` command. Add your own to KINDS: the fields
-- are Glacier.SetWeather's (docs/REGIONS.md, Weather over it).
--
-- And how one weather becomes another (Look, Blend), for Player/Weather.
-- Plain Lua, so tools/test_weather.lua can run it.

local WeatherKinds = {}

local function rgb(r, g, b) return Color3.fromRGB(r, g, b) end

WeatherKinds.KINDS = {
	rain = {
		fog = { density = 0.32, offset = 0.1, haze = 1.4, glare = 0,
			color = rgb(96, 106, 120), decay = rgb(52, 58, 68) },
		clouds = { cover = 0.86, density = 0.72, color = rgb(158, 166, 178) },
		wind = { add = 5, gust = 0.45 },
		rain = { amount = 0.6, color = rgb(196, 208, 224) },
		fadeIn = 8, fadeOut = 8,
	},
	-- Heavy: sheets of it, the far end of a yard greyed out.
	downpour = {
		fog = { density = 0.42, offset = 0.05, haze = 2, glare = 0,
			color = rgb(74, 84, 98), decay = rgb(38, 44, 54) },
		clouds = { cover = 0.97, density = 0.95, color = rgb(92, 100, 114) },
		wind = { add = 14, gust = 0.75 },
		rain = { amount = 1.6, color = rgb(188, 202, 220) },
		fadeIn = 6, fadeOut = 8,
	},
	-- Any rain is snow where it is freezing (Temperature.Snow). This one is snow
	-- on a map of any warmth: it brings its own cold.
	snow = {
		fog = { density = 0.4, offset = 0.08, haze = 1.8, glare = 0,
			color = rgb(172, 182, 194), decay = rgb(112, 122, 136) },
		clouds = { cover = 0.92, density = 0.6, color = rgb(212, 218, 226) },
		wind = { add = 3, gust = 0.5 },
		rain = { amount = 1, color = rgb(214, 222, 232) },
		frost = { amount = 0.7 },
		fadeIn = 8, fadeOut = 8,
	},
	fog = {
		fog = { density = 0.6, offset = 0.08, haze = 2.4, glare = 0,
			color = rgb(150, 158, 166), decay = rgb(92, 98, 106) },
		clouds = { cover = 0.8, density = 0.45, color = rgb(190, 196, 204) },
		wind = { times = 0.3, gust = 0.15 },          -- (it would blow a fog away)
		ground = { color = rgb(170, 178, 186), amount = 1 },
		fadeIn = 10, fadeOut = 9,
	},
	-- Freezing: a pale, close cold that frosts over everyone and their guns.
	freeze = {
		fog = { density = 0.5, offset = 0.12, haze = 2.2, glare = 0,
			color = rgb(196, 214, 228), decay = rgb(120, 142, 162) },
		clouds = { cover = 0.72, density = 0.4, color = rgb(206, 220, 234) },
		wind = { add = 2, gust = 0.5 },
		ground = { color = rgb(214, 228, 240), amount = 0.8 },
		frost = { amount = 1 },
		fadeIn = 10, fadeOut = 8,
	},
}

-- A kind's settings by its name (any case), or nil: "", "none" and "clear"
-- are no weather.
function WeatherKinds.Get(name)
	if type(name) ~= "string" then return nil end
	return WeatherKinds.KINDS[string.lower(name)]
end

function WeatherKinds.Names()
	local out = {}
	for name in pairs(WeatherKinds.KINDS) do table.insert(out, name) end
	table.sort(out)
	return out
end

--=====================================================================
-- FROM ONE TO THE NEXT
--=====================================================================
-- A LOOK is what is on screen now:
--   { fog = { density = ... } or nil, fogShare = 0..1, ground = amount,
--     groundColor, rain = amount, rainColor, frost = amount,
--     chill = the frost of the weather what falls is from, whole: what makes
--     it snow (Temperature.Snow), from the first flake to the last,
--     clouds = { cover, density, color } or nil, cloudShare = 0..1,
--     wind = studs a second more, windTimes, gust = 0..1 or nil (Wind.Under) }

local function clampAmount(v, most)
	return math.max(0, math.min(tonumber(v) or 1, most))
end

-- What a weather looks like fully in; nil: none.
function WeatherKinds.Look(spec)
	local look = { fogShare = 0, ground = 0, rain = 0, frost = 0, chill = 0, cloudShare = 0, wind = 0, windTimes = 1 }
	if type(spec) ~= "table" then return look end
	if type(spec.fog) == "table" then
		look.fog, look.fogShare = spec.fog, 1
	end
	if type(spec.ground) == "table" then
		look.ground = clampAmount(spec.ground.amount, 3)
		look.groundColor = spec.ground.color or (look.fog and look.fog.color)
	end
	if type(spec.rain) == "table" then
		look.rain = clampAmount(spec.rain.amount, 3)
		look.rainColor = spec.rain.color
	end
	if type(spec.frost) == "table" then look.frost = clampAmount(spec.frost.amount, 1) end
	look.chill = look.frost
	if type(spec.clouds) == "table" then look.clouds, look.cloudShare = spec.clouds, 1 end
	if type(spec.wind) == "table" then
		look.wind = tonumber(spec.wind.add) or 0
		look.windTimes = math.max(tonumber(spec.wind.times) or 1, 0)
		look.gust = spec.wind.gust and clampAmount(spec.wind.gust, 1) or nil
	end
	return look
end

local function mix(a, b, e)
	if a == nil then return b end
	if b == nil then return a end
	if type(a) == "number" and type(b) == "number" then return a + (b - a) * e end
	if type(a) == "number" or type(b) == "number" then return b end
	return a:Lerp(b, e)
end

-- A table of settings (a fog, clouds) mixed field by field.
local function mixAll(a, b, e)
	if not (a and b) then return a or b end
	local out = {}
	for k, v in pairs(a) do out[k] = mix(v, b[k], e) end
	for k, v in pairs(b) do
		if out[k] == nil then out[k] = v end
	end
	return out
end

-- `e` (0..1) of the way from look `a` to look `b`.
function WeatherKinds.Blend(a, b, e)
	if e <= 0 then return a end
	if e >= 1 then return b end
	return {
		fog = mixAll(a.fog, b.fog, e),
		fogShare = mix(a.fogShare, b.fogShare, e),
		ground = mix(a.ground, b.ground, e),
		groundColor = mix(a.groundColor, b.groundColor, e),
		rain = mix(a.rain, b.rain, e),
		rainColor = mix(a.rainColor, b.rainColor, e),
		frost = mix(a.frost, b.frost, e),
		-- (Not eased in with the frost, or every snowfall began and ended as
		-- rain. Between two that both fall, one does turn into the other.)
		chill = b.rain <= 0 and a.chill or a.rain <= 0 and b.chill or mix(a.chill, b.chill, e),
		clouds = mixAll(a.clouds, b.clouds, e),
		cloudShare = mix(a.cloudShare, b.cloudShare, e),
		wind = mix(a.wind, b.wind, e),
		windTimes = mix(a.windTimes, b.windTimes, e),
		gust = mix(a.gust, b.gust, e),
	}
end

return WeatherKinds
