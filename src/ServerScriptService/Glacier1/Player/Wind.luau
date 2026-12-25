-- ModuleScript: Wind
-- Parent: Player
--
-- THE WIND ON YOUR SCREEN: the wind of where you are (GlacierModules/Wind; the
-- region's or the map's), harder in bad weather, gusting.
--
--   Workspace.GlobalWind follows it: Roblox moves the grass and the clouds
--   with that, and any emitter of a map's own with WindAffectsDrag on.
--   The engine's own smoke, dust, embers and leaves are carried by Wind.Blow:
--   outdoors only. Under a roof there is next to none (a gun smokes straight
--   up in a room with a gale outside), some on a porch or behind a wall.
--   Rain and snow slant with it (Player/Rain).
--   ITS SOUND (SoundKeys' wind_loop; none without an id): from a breeze up,
--   louder and higher as it gusts, low and dull indoors.
--
-- cl_weather_wind: how much of it there is on your screen (0 still air).

local Workspace = game:GetService("Workspace")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")

local Modules = ReplicatedStorage:WaitForChild("GlacierModules")
local Config = require(Modules:WaitForChild("Config"))
local GameClock = require(Modules:WaitForChild("GameClock"))
local Rules = require(Modules:WaitForChild("Wind"))
local SoundKeys = require(Modules:WaitForChild("SoundKeys"))
local Rain = require(script.Parent:WaitForChild("Rain"))
local SoundClock = require(script.Parent:WaitForChild("SoundClock"))
local State = require(script.Parent:WaitForChild("State"))

local Wind = {}

local EASE = 0.7            -- of the way to a new wind a second
local CELL = 6              -- studs: how finely shelter is looked up
local KEEP = 6              -- seconds one is kept
local LOOKS = 4             -- looked up afresh each frame, at most
local INDOORS, PORCH, LEE = 0.06, 0.4, 0.45
local PUSH_MOST = 14        -- studs a second: a gale does not whip smoke off screen
local AUDIBLE, LOUD = 5, 34 -- studs a second: where it starts to be heard, and is loudest

local mean = nil            -- the wind without its gusts, eased towards where you are
local now = Vector3.zero    -- with them
local written = nil
local gust = Rules.GUST
local around = 1            -- how much of it reaches you, eased

local shelter, kept = {}, 0 -- [cell] = { share, at }
local looks = LOOKS

--=====================================================================
-- OUT OF IT
--=====================================================================

local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Exclude

local function solidWithin(from, way)
	local cam = Workspace.CurrentCamera
	rayParams.FilterDescendantsInstances = { cam, Workspace:FindFirstChild("NPCs"), Workspace:FindFirstChild("BulletFX") }
	local hit = Workspace:Raycast(from, way, rayParams)
	return hit ~= nil and hit.Instance.CanCollide and hit.Instance.Transparency < 0.95
end

-- How much of the wind there is at `point`, 0..1.
local function shareAt(point)
	local from = now.Magnitude > 0.5 and -now.Unit or Vector3.new(-1, 0, 0)     -- where it comes from
	local at = point + Vector3.new(0, 0.5, 0)
	if Rain.Open(at) then return solidWithin(at, from * 7) and LEE or 1 end
	if solidWithin(at, from * 9) then return INDOORS end
	return Rain.Open(at + from * 9) and PORCH or INDOORS
end

function Wind.Share(point)
	local key = math.floor(point.X / CELL) * 73856093 + math.floor(point.Y / CELL) * 19349663 + math.floor(point.Z / CELL) * 83492791
	local held, t = shelter[key], os.clock()
	if held and (t - held.at < KEEP or looks <= 0) then return held.share end
	if looks <= 0 then return around end
	looks -= 1
	if not held then
		if kept > 600 then shelter, kept = {}, 0 end
		held = {}
		shelter[key], kept = held, kept + 1
	end
	held.share, held.at = shareAt(point), t
	return held.share
end

--=====================================================================
-- WHAT IT MOVES
--=====================================================================

-- The wind now, gusts and all, out in the open; and at `point`.
function Wind.Now() return now end
function Wind.At(point)
	if now.Magnitude < 0.05 then return Vector3.zero end
	return now * Wind.Share(point)
end

local own = setmetatable({}, { __mode = "k" })     -- [emitter] = { base, wrote }

-- `emitter`'s smoke or dust carried off by the wind at `point`: by the end of
-- its life it is going at `share` of the wind. Call it as it is let go; what
-- the emitter had of Acceleration by itself stays.
function Wind.Blow(emitter, point, share)
	local held = own[emitter]
	local has = emitter.Acceleration
	if not held then
		held = { base = has }
		own[emitter] = held
	elseif has ~= held.wrote then
		held.base = has          -- given a new one since
	end
	local at = Wind.At(point)
	local speed = at.Magnitude
	if speed > PUSH_MOST then at = at * (PUSH_MOST / speed) end
	held.wrote = held.base + at * (share / math.max(emitter.Lifetime.Max, 0.4))
	if has ~= held.wrote then
		emitter.Acceleration = held.wrote
		held.wrote = emitter.Acceleration
	end
end

--=====================================================================
-- ITS SOUND
--=====================================================================

local sound, duller = nil, nil

local function stepSound()
	local def = SoundKeys.Defs.wind_loop
	local id = def and def.ids and def.ids[1]
	local loud = math.clamp((now.Magnitude - AUDIBLE) / (LOUD - AUDIBLE), 0, 1)
	if not id or loud <= 0 then
		if sound then sound.Volume = 0 end
		return
	end
	if not sound then
		sound = Instance.new("Sound")
		sound.Name = "GlacierWind"
		sound.Looped = true
		duller = Instance.new("EqualizerSoundEffect")
		duller.LowGain = 0
		duller.Parent = sound
		sound.Parent = SoundService
	end
	if sound.SoundId ~= id then sound.SoundId = id end
	if not sound.IsPlaying then sound:Play() end
	-- Higher as it gusts.
	SoundClock.Set(sound, (tonumber(def.speed) or 1) * (0.9 + 0.25 * loud))
	local master = (tonumber(Config.cl_ambience_volume) or 1) * (tonumber(Config.volume) or 1)
	sound.Volume = (tonumber(def.volume) or 0.5) * loud * (0.35 + 0.65 * around) * master
	duller.HighGain = -20 * (1 - around)
	duller.MidGain = -7 * (1 - around)
end

--=====================================================================

-- Every frame, with the weather's look (WeatherKinds.Look).
function Wind.Update(dt, look)
	looks = LOOKS
	local place = State.regionWind
	local cam = Workspace.CurrentCamera
	if not (place and cam) then return end
	local speed, way, set = place[1], place[2], place[3]
	local wantGust = Rules.GUST
	if not set then speed, wantGust = Rules.Under(speed, look) end
	speed *= math.clamp(tonumber(Config.cl_weather_wind) or 1, 0, 2)

	local x, z = Rules.Vector(speed, way)
	local goal = Vector3.new(x, 0, z)
	local e = 1 - math.exp(-EASE * dt)
	mean = mean and mean:Lerp(goal, e) or goal
	gust += (wantGust - gust) * e

	local t = GameClock.Shared()
	local turn = math.rad(Rules.Veer(t, gust))
	now = CFrame.Angles(0, turn, 0):VectorToWorldSpace(mean) * Rules.Gust(t, gust)
	if now.Magnitude < 0.05 then now = Vector3.zero end
	if written == nil or (now - written).Magnitude > 0.15 or (now == Vector3.zero and written ~= now) then
		written = now
		Workspace.GlobalWind = now
	end
	around += (Wind.Share(cam.CFrame.Position) - around) * math.min(dt * 3, 1)
	stepSound()
end

-- weather_info's line.
function Wind.Info()
	local speed, way = Rules.Of(now.X, now.Z)
	return ("%.0f studs/s%s, %s; %d%% of it where you are%s"):format(speed, way and (" to the " .. Rules.Point(way)) or "",
		Rules.Name(mean and mean.Magnitude or 0), math.floor(around * 100 + 0.5),
		(SoundKeys.Defs.wind_loop and SoundKeys.Defs.wind_loop.ids[1]) and "" or "; no sound (SoundKeys wind_loop)")
end

return Wind
