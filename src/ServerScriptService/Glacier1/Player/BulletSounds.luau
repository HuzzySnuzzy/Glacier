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
--   WHIZZES   someone else's round going past close to your head, now and
--             then: one of bullet_whiz's, where it passed nearest you,
--             louder the closer.
--
-- Nothing crosses the network: each screen plays what it draws.
-- cl_bullet_impact_sounds and cl_bullet_whiz switch them off.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Config"))
local GameClock = require(ReplicatedStorage:WaitForChild("GameClock"))
local SoundKeys = require(ReplicatedStorage:WaitForChild("SoundKeys"))
local ImpactEffects = require(ReplicatedStorage:WaitForChild("ImpactEffects"))
local Sounds = require(script.Parent:WaitForChild("Sounds"))
local Suppression = require(script.Parent:WaitForChild("Suppression"))

local BulletSounds = {}

local PER_BURST = 4          -- impact sounds at most in one BURST seconds
local BURST = 0.06
local SAME_NEAR = 1.5        -- studs: one this close to another just played is the same
local WHIZ_RADIUS = 6        -- studs from your eyes a round passes within to be heard
local WHIZ_CHANCE = 0.7      -- "sometimes"
local WHIZ_GAP = 0.15        -- seconds at least between two

local recent = {}            -- { t, pos, key }, newest last
local lastWhiz = -math.huge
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

-- Someone else's round from `from` to `to`: a whiz, now and then, if it
-- went by close to your head. `round` (a flight, a path) is whizzed once.
function BulletSounds.PassBy(from, to, round)
	if Config.cl_bullet_whiz == false then return end
	if round and whizzed[round] then return end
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
	if miss > WHIZ_RADIUS then return end
	if not past then return end
	if round then whizzed[round] = true end
	local now = GameClock.Now()
	if now - lastWhiz < WHIZ_GAP or math.random() > WHIZ_CHANCE then return end
	lastWhiz = now
	-- At once: a round's whiz arrives with the round, not at the speed of sound.
	Sounds.PlayAt("bullet_whiz", nearest, 0.95 + math.random() * 0.13, 1 - 0.4 * (miss / WHIZ_RADIUS), { now = true })
end

return BulletSounds
