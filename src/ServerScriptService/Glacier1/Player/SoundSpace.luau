-- ModuleScript: Player/SoundSpace
-- HOW A SOUND GETS TO YOU, worked out on this client for each sound placed in
-- the world (Sounds.PlayAt): how long it takes, what is in the way, whether
-- it comes round, and the room you are in. Your own sounds (your gun, your
-- feet) are at your ear and skip all of it, except the room's reverb.
--
--   DELAY (snd_delay)       sound takes time: snd_speed studs a second
--                           (1125, about the speed of sound), so a shot 600
--                           studs off is heard half a second after it.
--   THE WAY TO YOU          a ray from your ear to it counts the walls in
--   (snd_raytrace)          the way; each one makes it quieter and duller.
--                           Blocked, it looks for a way ROUND: points a few
--                           studs round the sound, and round you, that can
--                           see the other end (a doorway, a corner). Through
--                           one it is only a little muffled.
--   THE ROOM (snd_reverb)   a few times a second, rays from your ear find how
--                           closed in you are and how big the space is: a
--                           reverb on all you hear, long and wet in a hall,
--                           near dry in the open. And whether you are under
--                           the sky.
--   DISTANT GUNFIRE         past a gunshot's range (out to its reach,
--   (snd_distant)           SoundKeys.Reach) it is heard dull and thin -- or
--                           as its own <key>_distant sound -- and outdoors
--                           with an echo that grows with the distance.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")
local Players = game:GetService("Players")

local Config = require(ReplicatedStorage:WaitForChild("Config"))

local SoundSpace = {}

local PROBE_RADIUS = 9       -- studs round a sound (and round you) looked at for a way round
local PROBE_DIRS = 8
local MAX_FULL_PER_FRAME = 6 -- full checks (with the way round) a frame; past it, the direct ray only
local CACHE_FOR = 0.2        -- seconds a check is reused for sounds from the same spot
local ROOM_EVERY = 0.3       -- seconds between looks round the room
local ROOM_REACH = 90        -- studs the room's rays go

--------------------------------------------------------------------
-- WHAT SOUND IS STOPPED BY
--------------------------------------------------------------------
-- The world's solid parts: not bodies, not effects, not loose things, not
-- what nothing collides with (RespectCanCollide).
local params = RaycastParams.new()
params.FilterType = Enum.RaycastFilterType.Exclude
params.RespectCanCollide = true
params.IgnoreWater = true
local filterAt = -math.huge

local function refreshFilter()
	if os.clock() - filterAt < 1 then return end
	filterAt = os.clock()
	local list = { Workspace.CurrentCamera }
	for _, name in ipairs({ "NPCs", "BulletFX", "WeaponDrops", "Ragdolls", "Drones", "GlacierAudioAnchors" }) do
		local f = Workspace:FindFirstChild(name)
		if f then table.insert(list, f) end
	end
	for _, plr in ipairs(Players:GetPlayers()) do
		local body = Workspace:FindFirstChild(plr.UserId .. "RawBody")
		if body then table.insert(list, body) end
	end
	params.FilterDescendantsInstances = list
end

-- Walls between a and b: how many, glass and the like (see-through) counting
-- half. Up to 3 looked at.
local function wallsBetween(a, b)
	local dir = b - a
	local dist = dir.Magnitude
	if dist < 0.5 then return 0 end
	local unit = dir / dist
	local walls, from, left = 0, a, dist
	for _ = 1, 3 do
		local hit = Workspace:Raycast(from, unit * left, params)
		if not hit then break end
		local part = hit.Instance
		walls += (part:IsA("BasePart") and part.Transparency > 0.5) and 0.5 or 1
		-- On past it: from just inside (a ray never meets what it starts in).
		local gone = (hit.Position - from).Magnitude + 0.05
		from = hit.Position + unit * 0.05
		left -= gone
		if left <= 0 then break end
	end
	return walls
end

local function clear(a, b)
	local dir = b - a
	if dir.Magnitude < 0.05 then return true end
	return Workspace:Raycast(a, dir, params) == nil
end

-- Points round `at` it can reach without going through anything.
local function probesRound(at)
	local out = {}
	for i = 0, PROBE_DIRS - 1 do
		local a = (i / PROBE_DIRS) * math.pi * 2
		local dir = Vector3.new(math.cos(a), 0.15, math.sin(a)).Unit * PROBE_RADIUS
		local hit = Workspace:Raycast(at, dir, params)
		local reach = hit and math.max(hit.Distance - 0.6, 0) or PROBE_RADIUS
		if reach > 1.5 then table.insert(out, at + dir.Unit * reach) end
	end
	local upHit = Workspace:Raycast(at, Vector3.new(0, PROBE_RADIUS, 0), params)
	local upReach = upHit and math.max(upHit.Distance - 0.6, 0) or PROBE_RADIUS
	if upReach > 1.5 then table.insert(out, at + Vector3.new(0, upReach, 0)) end
	return out
end

--------------------------------------------------------------------
-- THE WAY TO YOU
--------------------------------------------------------------------
local cache = {}
local fullThisFrame, frameAt = 0, -1

local function cellOf(p)
	return math.floor(p.X / 3) .. ":" .. math.floor(p.Y / 3) .. ":" .. math.floor(p.Z / 3)
end

-- From `source` to your ear: { gain, cutoff (Hz, nil: clear), walls, round }.
function SoundSpace.Path(source, ear)
	if Config.snd_raytrace == false then return { gain = 1, walls = 0 } end
	refreshFilter()
	local now = os.clock()
	local key = cellOf(source) .. "|" .. cellOf(ear)
	local hit = cache[key]
	if hit and now - hit.at < CACHE_FOR then return hit end

	local walls = wallsBetween(ear, source)
	local result
	if walls <= 0 then
		result = { gain = 1, walls = 0 }
	else
		-- Through the walls: each one quieter and duller.
		local gain = ({ 0.45, 0.25, 0.15 })[math.min(math.ceil(walls), 3)]
		if walls < 1 then gain = 0.7 end
		local cutoff = walls < 1 and 2500 or ({ 1400, 700, 450 })[math.min(math.ceil(walls), 3)]
		result = { gain = gain, cutoff = cutoff, walls = walls }
		-- A WAY ROUND: a point near it that sees you, or a point near you
		-- that sees it. Only so many a frame (a firefight is many sounds).
		if frameAt ~= now then frameAt, fullThisFrame = now, 0 end
		if fullThisFrame < MAX_FULL_PER_FRAME then
			fullThisFrame += 1
			local round = false
			for _, p in ipairs(probesRound(source)) do
				if clear(p, ear) then round = true break end
			end
			if not round then
				for _, p in ipairs(probesRound(ear)) do
					if clear(p, source) then round = true break end
				end
			end
			if round then
				result = { gain = math.max(gain, 0.75), cutoff = math.max(cutoff, 3500), walls = walls, round = true }
			end
		end
	end
	result.at = now
	cache[key] = result
	return result
end

-- Seconds a sound at `source` takes to reach your ear.
function SoundSpace.Delay(source, ear)
	if Config.snd_delay == false then return 0 end
	local speed = math.max(tonumber(Config.snd_speed) or 1125, 50)
	return (source - ear).Magnitude / speed
end

--------------------------------------------------------------------
-- THE ROOM YOU ARE IN
--------------------------------------------------------------------
local room = { enclosed = 0, size = ROOM_REACH, outdoors = true }
local roomAt = -math.huge
local reverb = nil
local shown = { wet = -60, decay = 0.4, early = 0.01 }

-- The reverb on everything you hear (Sounds wires it after the listener).
function SoundSpace.SetReverb(effect)
	reverb = effect
end

function SoundSpace.Room() return room end

local ROOM_DIRS = {}
for i = 0, 7 do
	local a = (i / 8) * math.pi * 2
	table.insert(ROOM_DIRS, Vector3.new(math.cos(a), 0.1, math.sin(a)).Unit)
end
table.insert(ROOM_DIRS, Vector3.yAxis)
for i = 0, 3 do
	local a = (i / 4) * math.pi * 2 + math.pi / 4
	table.insert(ROOM_DIRS, Vector3.new(math.cos(a) * 0.6, 0.8, math.sin(a) * 0.6).Unit)
end

local function lookRound(ear)
	refreshFilter()
	local hits, total, count = 0, 0, 0
	for _, dir in ipairs(ROOM_DIRS) do
		local hit = Workspace:Raycast(ear, dir * ROOM_REACH, params)
		count += 1
		if hit then
			hits += 1
			total += hit.Distance
		else
			total += ROOM_REACH
		end
	end
	local sky = Workspace:Raycast(ear, Vector3.new(0, 400, 0), params) == nil
	room = { enclosed = hits / count, size = total / count, outdoors = sky }
end

local function lerp(a, b, t) return a + (b - a) * t end

-- Each frame: look round now and then, and ease the reverb to fit.
function SoundSpace.Update(dt, ear)
	if not ear then return end
	if os.clock() - roomAt > ROOM_EVERY then
		roomAt = os.clock()
		lookRound(ear)
	end
	if not reverb then return end
	if Config.snd_reverb == false then
		reverb.Bypass = true
		return
	end
	reverb.Bypass = false
	-- Closed in and big: long and wet. Open: near dry, a short tail.
	local e = room.enclosed
	if room.outdoors then e *= 0.5 end
	local wet = lerp(-42, -9, e)
	local decay = math.clamp(0.3 + (room.size / 45) * 2.4 * e, 0.2, 3.5)
	local early = math.clamp(room.size / 1125 * 1.5, 0.004, 0.09)
	local k = 1 - math.exp(-4 * math.max(dt, 0))
	shown.wet = lerp(shown.wet, wet, k)
	shown.decay = lerp(shown.decay, decay, k)
	shown.early = lerp(shown.early, early, k)
	pcall(function()
		reverb.WetLevel = shown.wet
		reverb.DryLevel = 0
		reverb.DecayTime = shown.decay
		reverb.EarlyDelayTime = shown.early
		reverb.LateDelayTime = math.clamp(shown.early * 1.6, 0.005, 0.1)
	end)
end

--------------------------------------------------------------------
-- DISTANT GUNFIRE
--------------------------------------------------------------------
-- How a gunshot `distance` away, `range` its own, is heard: nil (near), or
-- { cutoff, gain, echo = { delay, wet } | nil }.
function SoundSpace.Distant(distance, range)
	if Config.snd_distant == false then return nil end
	local from = range * 0.6
	if distance <= from then return nil end
	local t = math.clamp((distance - from) / math.max(range * 2.4, 1), 0, 1)
	local out = {
		cutoff = lerp(6000, 900, t),
		gain = lerp(1, 0.55, t),
	}
	-- Outdoors, off hills and buildings: an echo that comes later the
	-- further away the shot was.
	if room.outdoors and room.enclosed < 0.6 then
		out.echo = { delay = math.clamp(0.12 + distance / 1800, 0.12, 0.9), wet = lerp(-14, -6, t) }
	end
	return out
end

return SoundSpace
