-- ModuleScript: Player/BulletSounds
-- WHAT ROUNDS SOUND LIKE, on this screen, for every round it draws (yours,
-- everyone else's, NPCs'):
--
--   IMPACTS   where one lands, one of its surface's set at random
--             (ImpactEffects.SoundOf: every material matched to the nearest
--             set -- concrete, glass, metal, wood, sand, dirt, flesh), a
--             little higher or lower each time. A shotgun's pellets landing
--             together are a few of them, not eight; one too far off to
--             hear is not played at all.
--   CRACKS    someone else's round FASTER THAN SOUND (snd_speed) going past:
--             its shock wave's crack, every time, by how near it passed:
--             bullet_crack_close, bullet_crack (medium), bullet_crack_far,
--             out to CRACK_FAR studs. The wave leaves the round at the Mach angle,
--             so it reaches you from a point on the round's path a little
--             before it passed nearest -- not from the gun. It is heard as
--             the round goes by, before the shot's own report.
--   WHIZZES   one SLOWER than sound going past close to your head, now and
--             then: one of bullet_whiz's, where it passed nearest you,
--             louder the closer.
--
-- A round's speed: a flight's as it goes by (drag slows it), a hitscan
-- shot's its weapon's bullet.speed.
--
-- Nothing crosses the network: each screen plays what it draws.
-- cl_bullet_impact_sounds, cl_bullet_crack and cl_bullet_whiz switch them
-- off (cracks off: those rounds whiz instead).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("Config"))
local GameClock = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("GameClock"))
local SoundKeys = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("SoundKeys"))
local BulletPath = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("BulletPath"))
local ImpactEffects = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("ImpactEffects"))
local Sounds = require(script.Parent:WaitForChild("Sounds"))
local Suppression = require(script.Parent:WaitForChild("Suppression"))

local BulletSounds = {}

local PER_BURST = 4          -- impact sounds at most in one BURST seconds
local BURST = 0.06
local SAME_NEAR = 1.5        -- studs: one this close to another just played is the same
local WHIZ_RADIUS = 6        -- studs from your eyes a round passes within to be heard
local WHIZ_CHANCE = 0.7      -- "sometimes"
local WHIZ_GAP = 0.15        -- seconds at least between two
-- A round faster than sound cracks out to CRACK_FAR studs off: close up to
-- CRACK_CLOSE, medium up to CRACK_MEDIUM, far beyond.
local CRACK_CLOSE = 5
local CRACK_MEDIUM = 14
local CRACK_FAR = 40
local CRACK_GAP = 0.05       -- seconds at least between two

local recent = {}            -- { t, pos, key }, newest last
local lastWhiz = -math.huge
local lastCrack = -math.huge
local whizzed = setmetatable({}, { __mode = "k" })   -- [flight] = true: one whiz a round

local function listener()
	local cam = workspace.CurrentCamera
	return cam and cam.CFrame.Position or nil
end

-- A round landing at `pos` on `material` (or a body).
function BulletSounds.Impact(pos, material, isBody)
	if Config.cl_bullet_impact_sounds == false or typeof(pos) ~= "Vector3" then return end
	local key = ImpactEffects.SoundOf(material, isBody)
	local def = key and SoundKeys.Defs[key]
	if not def then return end
	local ear = listener()
	if ear and (pos - ear).Magnitude > (def.range or 60) * 1.1 then return end

	local now = GameClock.Now()
	local i = 1
	while i <= #recent do
		if now - recent[i].t > BURST then table.remove(recent, i) else i += 1 end
	end
	if #recent >= PER_BURST then return end
	for _, r in ipairs(recent) do
		if r.key == key and (r.pos - pos).Magnitude < SAME_NEAR then return end
	end
	table.insert(recent, { t = now, pos = pos, key = key })
	local asset, usedKey = Sounds.PlayAt(key, pos, 0.92 + math.random() * 0.16)
	-- cl_debug_impact_sounds: what each impact was and what it played.
	if Config.cl_debug_impact_sounds == true then
		local name = typeof(material) == "EnumItem" and material.Name or tostring(material)
		print(("[impact] %s%s -> %s -> %s%s"):format(isBody and "body" or name,
			isBody and "" or (" (" .. ImpactEffects.SurfaceOf(material, false) .. ")"), key,
			tostring(asset or "nothing"):gsub("rbxassetid://", ""),
			(usedKey and usedKey ~= key) and (" -- FALLBACK " .. usedKey) or ""))
	end
end

-- A round's speed (studs/s): a number, or its weapon's stats (its bullet's
-- speed); the default round's when neither.
local function speedOf(x)
	if type(x) == "number" then return x end
	return (BulletPath.BulletOf(type(x) == "table" and x or nil))
end

-- Someone else's round from `from` to `to`, at `speed` (studs/s, or its
-- weapon's stats): a crack if faster than sound, else a whiz now and then,
-- if it went by close to your head. `round` (a flight, a path) is heard once.
function BulletSounds.PassBy(from, to, round, speed)
	if round and whizzed[round] then return end
	if type(speed) == "table" and speed.slot == "melee" then return end      -- (a swing is no round)
	if typeof(from) ~= "Vector3" or typeof(to) ~= "Vector3" then return end
	local ear = listener()
	if not ear then return end
	local seg = to - from
	local len = seg.Magnitude
	if len < 1e-3 then return end
	local dir = seg / len
	local t = math.clamp((ear - from):Dot(dir), 0, len)
	local nearest = from + dir * t
	local miss = (ear - nearest).Magnitude
	-- It has to go past: one that stops short of you made no whiz.
	local past = not (t >= len - 0.05 and (to - ear).Magnitude > 1)
	-- UNDER FIRE (Player/Suppression): any that went by close, whizzed or not.
	if past and not (round and whizzed[round]) then Suppression.Near(miss) end
	if not past then return end

	-- FASTER THAN SOUND: its crack. The shock wave leaves the round at the
	-- Mach angle (sin = c / v), so the bit that reaches you left it `back`
	-- studs before it passed nearest.
	local v = speedOf(speed)
	local c = math.max(tonumber(Config.snd_speed) or 1125, 1)
	if Config.cl_bullet_crack ~= false and v > c * 1.02 then
		if miss > CRACK_FAR then return end
		if round then whizzed[round] = true end
		local now = GameClock.Now()
		if now - lastCrack < CRACK_GAP then return end
		lastCrack = now
		local back = miss * c / math.sqrt(v * v - c * c)
		local at = from + dir * math.max(t - back, 0)
		local key = miss <= CRACK_CLOSE and "bullet_crack_close"
			or miss <= CRACK_MEDIUM and "bullet_crack" or "bullet_crack_far"
		if not SoundKeys.Defs[key] then key = "bullet_crack" end
		local def = SoundKeys.Defs[key]
		local pitch = (def and tonumber(def.pitch) or 1) * (0.95 + math.random() * 0.1)
		Sounds.PlayAt(key, at, pitch, 1 - 0.3 * (miss / CRACK_FAR), { now = true })
		return
	end

	if Config.cl_bullet_whiz == false then return end
	if miss > WHIZ_RADIUS then return end
	if round then whizzed[round] = true end
	local now = GameClock.Now()
	if now - lastWhiz < WHIZ_GAP or math.random() > WHIZ_CHANCE then return end
	lastWhiz = now
	-- At once: a round's whiz arrives with the round, not at the speed of sound.
	Sounds.PlayAt("bullet_whiz", nearest, 0.95 + math.random() * 0.13, 1 - 0.4 * (miss / WHIZ_RADIUS), { now = true })
end

return BulletSounds
