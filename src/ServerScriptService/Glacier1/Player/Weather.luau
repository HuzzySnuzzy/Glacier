-- ModuleScript: Weather
-- Parent: Player
--
-- THE WEATHER THE SERVER SETS (Glacier.SetWeather: ReplicatedStorage's
-- GlacierWeather), rolled in and out on this screen:
--
--   FOG: the Atmosphere taken toward the weather's -- dense, close, in its
--   colour -- over whatever the region or the place has (RegionFX.Overlay),
--   over the weather's fadeIn seconds, and back to it over fadeOut once the
--   server clears it.
--   GROUND FOG: banks of mist drifting low along the floor round the
--   camera, thickening as it comes in and thinning as it goes, in the
--   weather's colour (cl_weather_ground 0: the distance fog only).
--   RAIN: Player/Rain, as much of it as the weather has: snow where it is
--   freezing, and the fog paler with it.
--   CLOUDS: the sky closed over with the weather's own, over the place's (or
--   the region's, or none), and cleared again.
--   WIND: Player/Wind, harder by what the weather adds: always on, weather or
--   not.
--   FROST: how cold it is (Weather.Cold): bodies, guns and the edges of your
--   view freeze over (Player/Wetness, Player/FrostEdge).
--
-- One weather after another goes straight across: a downpour thins as the
-- ice round's fog closes in, and comes back after it.
--
-- Eased in and out (slow to start, slow to settle), so it creeps in rather
-- than switches on.

local Workspace = game:GetService("Workspace")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local HttpService = game:GetService("HttpService")

local Config = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("Config"))
local WeatherKinds = require(ReplicatedStorage.GlacierModules:WaitForChild("WeatherKinds"))
local RegionFX = require(script.Parent:WaitForChild("RegionFX"))
local Rain = require(script.Parent:WaitForChild("Rain"))
local Wind = require(script.Parent:WaitForChild("Wind"))

local Weather = {}

local ATTR = "GlacierWeather"
local GROUND_RATE = 22            -- mist puffs a second at amount 1, fully in
local GROUND_SIZE = Vector3.new(120, 2, 120)
local GROUND_TEXTURE = "rbxasset://textures/particles/smoke_main.dds"
local FIND_FLOOR_EVERY = 0.25

local spec = nil      -- the weather now, decoded
local look = WeatherKinds.Look(nil)             -- what is on screen now (WeatherKinds)
local fromLook, toLook = look, look             -- on the way from one to the other
local along, time = 1, 1                        -- how far, 0..1, linear; over how long
local ground = nil    -- { part, emitter }
local floorY, floorAt = nil, 0
local idle = true     -- nothing on: nothing to do each frame

local function smooth(x)
	x = math.clamp(x, 0, 1)
	return x * x * (3 - 2 * x)
end

-- { rgb = { r, g, b } } back to a Color3, all the way down.
local function revive(v)
	if type(v) ~= "table" then return v end
	if type(v.rgb) == "table" and #v.rgb == 3 then
		return Color3.fromRGB(tonumber(v.rgb[1]) or 0, tonumber(v.rgb[2]) or 0, tonumber(v.rgb[3]) or 0)
	end
	local out = {}
	for k, x in pairs(v) do out[k] = revive(x) end
	return out
end

local function read()
	local text = ReplicatedStorage:GetAttribute(ATTR)
	if type(text) ~= "string" or text == "" then return nil end
	local ok, t = pcall(function() return HttpService:JSONDecode(text) end)
	if not ok or type(t) ~= "table" then return nil end
	return revive(t)
end

-- The fog's fields as the Atmosphere's properties. `snow`: how much of what
-- falls is snow, which is lighter to look through than rain.
local SNOWY, SNOWY_FAR = Color3.fromRGB(198, 206, 216), Color3.fromRGB(140, 150, 164)
local function fogProps(fog, snow)
	if type(fog) ~= "table" then return nil end
	local a = {}
	if type(fog.density) == "number" then a.Density = math.clamp(fog.density, 0, 1) end
	if type(fog.offset) == "number" then a.Offset = math.clamp(fog.offset, 0, 1) end
	if type(fog.haze) == "number" then a.Haze = math.clamp(fog.haze, 0, 10) end
	if type(fog.glare) == "number" then a.Glare = math.clamp(fog.glare, 0, 10) end
	if typeof(fog.color) == "Color3" then a.Color = fog.color:Lerp(SNOWY, 0.6 * snow) end
	if typeof(fog.decay) == "Color3" then a.Decay = fog.decay:Lerp(SNOWY_FAR, 0.6 * snow) end
	if next(a) == nil then return nil end
	return a
end

-- The clouds' fields as the Clouds' properties: brighter over snow, as the
-- light comes back up off the ground.
local function cloudProps(clouds, snow)
	if type(clouds) ~= "table" then return nil end
	local c = {}
	if type(clouds.cover) == "number" then c.Cover = math.clamp(clouds.cover, 0, 1) end
	if type(clouds.density) == "number" then c.Density = math.clamp(clouds.density, 0, 1) end
	if typeof(clouds.color) == "Color3" then c.Color = clouds.color:Lerp(SNOWY, 0.6 * snow) end
	if next(c) == nil then return nil end
	return c
end

--=====================================================================
-- GROUND FOG
--=====================================================================

local function makeGround()
	local part = Instance.new("Part")
	part.Name = "GlacierGroundFog"
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Transparency = 1
	part.Size = GROUND_SIZE
	local e = Instance.new("ParticleEmitter")
	e.Name = "Mist"
	e.Texture = GROUND_TEXTURE
	e.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 9),
		NumberSequenceKeypoint.new(0.5, 15),
		NumberSequenceKeypoint.new(1, 20),
	})
	e.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.25, 0.84),
		NumberSequenceKeypoint.new(0.75, 0.87),
		NumberSequenceKeypoint.new(1, 1),
	})
	e.Lifetime = NumberRange.new(8, 12)
	e.Speed = NumberRange.new(0.4, 1.2)
	e.SpreadAngle = Vector2.new(180, 10)
	e.EmissionDirection = Enum.NormalId.Top
	e.Drag = 0.4
	e.Rotation = NumberRange.new(0, 360)
	e.RotSpeed = NumberRange.new(-6, 6)
	e.LightInfluence = 1
	e.LightEmission = 0
	e.Rate = 0
	e.Parent = part
	part.Parent = Workspace.CurrentCamera or Workspace
	ground = { part = part, emitter = e }
end

-- The floor under the camera (not bodies, not this mist), now and then.
local function floorUnder(at)
	local now = os.clock()
	if floorY and now - floorAt < FIND_FLOOR_EVERY then return floorY end
	floorAt = now
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local skip = { Workspace.CurrentCamera }
	local npcs = Workspace:FindFirstChild("NPCs")
	if npcs then table.insert(skip, npcs) end
	for _, child in ipairs(Workspace:GetChildren()) do
		if string.find(child.Name, "RawBody", 1, true) then table.insert(skip, child) end
	end
	params.FilterDescendantsInstances = skip
	local hit = Workspace:Raycast(at, Vector3.new(0, -300, 0), params)
	floorY = hit and hit.Position.Y or (at.Y - 6)
	return floorY
end

Weather.FloorUnder = floorUnder   -- (Player/Heat's air comes off it too)

local function stepGround(now)
	local want = Config.cl_weather_ground ~= false and now.ground > 0.01
	if not want then
		if ground then
			ground.emitter.Rate = 0
			-- Gone once the last of it has faded.
			if now.ground <= 0 and not ground.dying then
				local dead = ground
				dead.dying = true
				ground = nil
				task.delay(13, function() dead.part:Destroy() end)
			end
		end
		return
	end
	if not (ground and ground.part.Parent) then makeGround() end
	local cam = Workspace.CurrentCamera
	if not cam then return end
	local at = cam.CFrame.Position
	local y = floorUnder(at)
	ground.part.CFrame = CFrame.new(at.X, y + 1.2, at.Z)
	local colour = now.groundColor
	if typeof(colour) == "Color3" and ground.colour ~= colour then
		ground.colour = colour
		ground.emitter.Color = ColorSequence.new(colour)
	end
	ground.emitter.Rate = GROUND_RATE * now.ground
	-- Banks rolling across, faster in a wind: never quite still.
	local wind = Wind.Now()
	local way = wind.Magnitude > 0.1 and wind.Unit or Vector3.new(0.9, 0, 0.44)
	local push = way * math.min(0.45 + wind.Magnitude * 0.11, 1.7)
	if not ground.push or (push - ground.push).Magnitude > 0.05 then
		ground.push = push
		ground.emitter.Acceleration = push
	end
end

--=====================================================================

-- A new weather, or none: from whatever is on screen now to it.
local function onChanged()
	local now = read()
	fromLook, toLook, along = look, WeatherKinds.Look(now), 0
	if now then
		time = tonumber(now.fadeIn) or 8
	else
		time = spec and tonumber(spec.fadeOut) or 6
	end
	time = math.max(time, 0.05)
	spec = now
	idle = false
end

function Weather.Update(dt)
	if idle then
		Wind.Update(dt, look)
		return
	end
	along = math.min(along + dt / time, 1)
	look = WeatherKinds.Blend(fromLook, toLook, smooth(along))
	Wind.Update(dt, look)
	local snow = Rain.Snow()
	RegionFX.Overlay({ Atmosphere = fogProps(look.fog, snow), Clouds = cloudProps(look.clouds, snow) },
		{ Atmosphere = look.fogShare, Clouds = look.cloudShare })
	stepGround(look)
	Rain.Update(dt, look.rain, look.rainColor, look.frost, Wind.Now())
	if along >= 1 and not spec then
		RegionFX.Overlay(nil)
		idle = not Rain.Drying()
	end
end

-- How cold it is now: the weather's frost, as far in as it is (0 none).
function Weather.Cold() return look.frost end

function Weather.Init()
	ReplicatedStorage:GetAttributeChangedSignal(ATTR):Connect(onChanged)
	onChanged()
end

-- weather_info: what the weather is and how far in.
Config.Command("weather_info", {
	args = {},
	help = "the weather the server has set and how far it has rolled in on your screen",
	run = function(ctx)
		local text = ReplicatedStorage:GetAttribute(ATTR)
		local reply = ctx and ctx.reply or print
		reply(("weather: %s\n  in: %d%%  ground fog: %s  frost: %.2f\n  rain: %s\n  wind: %s"):format(
			(type(text) == "string" and text ~= "") and text or "none",
			math.floor(smooth(along) * 100 + 0.5), ground and "on" or "off", look.frost, Rain.Info(), Wind.Info()))
		return true
	end,
})

return Weather
