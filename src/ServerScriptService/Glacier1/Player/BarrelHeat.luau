-- ModuleScript: Player/BarrelHeat
--
-- A GUN GETS HOT. Every shot (yours, another player's, an NPC's: MuzzleFlash
-- tells this) warms the gun that fired it, and it cools when it stops.
--
--   SMOKE   after a sustained burst, a thin strand of smoke curls off the
--           muzzle once the trigger is let go and RISES -- left behind
--           where the barrel moved, floating up and swaying as it thins --
--           longer and thicker the hotter it got (cl_barrel_smoke;
--           Player/BarrelSmoke). cl_barrel_smoke_trail 0 puffs particles
--           instead.
--   GLOW    slower, through a long burst, its barrel glows: from the muzzle
--           back, dull red to orange to nearly white, and back to cold over
--           a few seconds (Player/BarrelGlow; cl_barrel_glow). Any gun does,
--           fired enough: an LMG in one belt, a rifle in two or three
--           magazines, a pistol hardly. Per weapon:
--             barrelGlow = false         never
--             barrelGlow = "Shroud"      on the parts with that name alone
--             barrelGlow = { "A", "B" }  on any of these
--           (true, or left out: on whatever is round its barrel), and on any
--           part with a BarrelGlow attribute set true.
--
-- How fast, per weapon (all optional):
--   heat = { perShot = 0.06, cool = 0.22, glowRate = 0.2, glowCool = 0.06 }
--   perShot   smoke heat a shot adds (0..1; smoke shows past 0.25)
--   cool      smoke heat lost per second, from 0.3 s after the last shot
--   glowRate  share of perShot that goes to the glow (slower: a long burst)
--   glowCool  glow lost per second, from 0.8 s after the last shot
-- (Both sooner in a cold region, slower in a hot one: World_Temperature.)
--
-- All of it is drawn on your screen only: nothing goes over the network.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("Config"))
local GameClock = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("GameClock"))
local WeaponFX = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("WeaponFX"))
local BarrelGlow = require(script.Parent:WaitForChild("BarrelGlow"))
local BarrelSmoke = require(script.Parent:WaitForChild("BarrelSmoke"))
local Wind = require(script.Parent:WaitForChild("Wind"))
local Regions = require(ReplicatedStorage.GlacierModules:WaitForChild("Regions"))
local Temperature = require(ReplicatedStorage.GlacierModules:WaitForChild("Temperature"))

local BarrelHeat = {}

local SMOKE_TEXTURE = "rbxasset://textures/particles/smoke_main.dds"
local MARK = "GlacierFlash"   -- MuzzleFlash's mark for what the engine made under a muzzle

-- [gun model] = record. Held STRONGLY: a weak key let a destroyed gun (a
-- weapon swapped, a body taken away) be collected before Update saw it
-- gone, and its smoke was left hanging in the air for good.
-- Update drops a gun the moment it is out of the world.
local guns = {}
local nextSweep = 0

local function heatOf(stats)
	return type(stats) == "table" and type(stats.heat) == "table" and stats.heat or {}
end

-- Whether a gun's barrel glows at all: it says, or it shoots rounds of its own
-- out of a magazine (not a blade, a rocket, a wand's bolt).
function BarrelHeat.Glows(stats)
	if type(stats) ~= "table" then return false end
	if stats.barrelGlow ~= nil then return stats.barrelGlow ~= false end
	return stats.slot ~= "melee" and stats.projectile == nil
		and (stats.ammoType ~= nil or type(stats.magSize) == "number" and stats.magSize ~= math.huge)
end

-- The parts it glows on, by name; nil: those round the barrel.
local function namesOf(stats)
	local spec = stats and stats.barrelGlow
	if type(spec) ~= "string" and type(spec) ~= "table" then return nil end
	local names = {}
	for _, n in ipairs(type(spec) == "table" and spec or { spec }) do names[tostring(n):lower()] = true end
	return names
end

-- A shot from `gun` (a viewmodel's LocalWeapon, a body's Holding). `att` is
-- its muzzle attachment, where smoke comes out.
function BarrelHeat.Shot(gun, stats, att)
	if typeof(gun) ~= "Instance" then return end
	local rec = guns[gun]
	if not rec then
		rec = { smoke = 0, hot = 0, last = 0 }
		guns[gun] = rec
	end
	rec.stats = stats or rec.stats
	if att then rec.att = att end
	local heat = heatOf(rec.stats)
	local per = math.clamp(tonumber(heat.perShot) or 0.06, 0, 1)
	rec.smoke = math.min(rec.smoke + per, 1)
	if BarrelHeat.Glows(rec.stats) then
		rec.hot = math.min(rec.hot + per * (tonumber(heat.glowRate) or 0.2), 1)
	end
	rec.last = os.clock()
end

local function emitterOf(rec)
	if rec.emitter and rec.emitter.Parent then return rec.emitter end
	local att = rec.att
	if not (att and att.Parent) then return nil end
	local e = Instance.new("ParticleEmitter")
	e.Name = "BarrelSmoke"
	e:SetAttribute(MARK, true)   -- not a custom flash of the weapon's own
	e.Texture = SMOKE_TEXTURE
	e.Color = ColorSequence.new(Color3.fromRGB(205, 205, 205))
	e.LightInfluence = 1
	e.LightEmission = 0
	e.Lifetime = NumberRange.new(1.1, 2)
	e.Speed = NumberRange.new(0.4, 0.9)
	e.SpreadAngle = Vector2.new(12, 12)
	e.EmissionDirection = Enum.NormalId.Top
	e.Acceleration = Vector3.new(0, 1.4, 0)
	e.Drag = 1.6
	e.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.05),
		NumberSequenceKeypoint.new(0.4, 0.22),
		NumberSequenceKeypoint.new(1, 0.55),
	})
	e.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.12, 0.78),
		NumberSequenceKeypoint.new(1, 1),
	})
	e.Rotation = NumberRange.new(0, 360)
	e.RotSpeed = NumberRange.new(-40, 40)
	if WeaponFX.Dress(e, "puff") then
		e.Size = NumberSequence.new(0.12, 0.7)
		e.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1),
			NumberSequenceKeypoint.new(0.12, 0.62),
			NumberSequenceKeypoint.new(1, 0.9),
		})
	end
	e.LockedToPart = false
	e.Rate = 0
	e.Parent = att
	rec.emitter = e
	return e
end

local function drop(gun, rec)
	guns[gun] = nil
	if rec.emitter then pcall(rec.emitter.Destroy, rec.emitter) end
	pcall(BarrelSmoke.Drop, rec)
	pcall(BarrelGlow.Drop, rec)
end

-- Smoke or glow of ours that no gun owns (left by anything that went wrong):
-- gone.
local function sweep()
	BarrelSmoke.Sweep()
	BarrelGlow.Sweep()
end

function BarrelHeat.Update(dt)
	dt = GameClock.Delta(math.max(dt or 0, 0))
	local now = os.clock()
	local smokeOn = Config.Values.cl_barrel_smoke ~= false
	local glowOn = Config.Values.cl_barrel_glow ~= false
	if now >= nextSweep then
		nextSweep = now + 5
		sweep()
	end
	for gun, rec in pairs(guns) do
		if not gun.Parent or not gun:IsDescendantOf(game) then
			drop(gun, rec)
		else
			-- One gun going wrong must not stop the rest cooling (or leave
			-- its own smoke hanging): it is dropped.
			local ok, err = pcall(function()
			local heat = heatOf(rec.stats)
			local idle = now - rec.last
			-- How fast it cools where it is, asked now and then.
			if now >= (rec.airAt or 0) and rec.att and rec.att.Parent then
				rec.airAt = now + 0.5
				rec.air = Temperature.Cooling(Regions.TemperatureAt(rec.att.WorldPosition))
			end
			local cooling = dt * (rec.air or 1)
			if idle > 0.3 then rec.smoke = math.max(rec.smoke - (tonumber(heat.cool) or 0.22) * cooling, 0) end
			if idle > 0.8 then rec.hot = math.max(rec.hot - (tonumber(heat.glowCool) or 0.06) * cooling, 0) end

			-- Smoke once the shooting stops (the flash makes its own while firing).
			local want = smokeOn and idle > 0.12 and rec.smoke > 0.25
			local k = math.clamp((rec.smoke - 0.25) / 0.75, 0, 1)
			if Config.Values.cl_barrel_smoke_trail ~= false then
				if rec.emitter then rec.emitter.Rate = 0 end
				if want or rec.strand then
					local att = rec.att
					local muzzle = att and att.Parent and att:IsDescendantOf(workspace) and att.WorldPosition or nil
					if not BarrelSmoke.Step(rec, dt, want, k, muzzle, muzzle and Wind.At(muzzle)) and not want then BarrelSmoke.Drop(rec) end
				end
			else
				BarrelSmoke.Drop(rec)
				local e = (want or rec.emitter) and emitterOf(rec)
				if e then
					e.Rate = want and (3 + 20 * k) or 0
					Wind.Blow(e, rec.att.WorldPosition, 0.3)
				end
			end

			local t = glowOn and math.clamp((rec.hot - 0.3) / 0.7, 0, 1) or 0
			if rec.glow or t > 0 then BarrelGlow.Set(rec, gun, rec.att, namesOf(rec.stats), t) end

			if rec.smoke <= 0 and rec.hot <= 0 and idle > 4 then drop(gun, rec) end
			end)
			if not ok then
				warn("[BarrelHeat] " .. tostring(err))
				drop(gun, rec)
			end
		end
	end
end

-- How hot `gun` is from firing, 0..1 (frost melts off it: Player/Wetness).
function BarrelHeat.Of(gun)
	local rec = gun and guns[gun]
	return rec and rec.smoke or 0
end

-- Everything taken away at once (a map change, the client resetting).
function BarrelHeat.Clear()
	for gun, rec in pairs(guns) do drop(gun, rec) end
	sweep()
end

return BarrelHeat
