-- ModuleScript: Player/BarrelHeat
--
-- A GUN GETS HOT. Every shot (yours, another player's, an NPC's: MuzzleFlash
-- tells this) warms the gun that fired it, and it cools when it stops.
--
--   SMOKE   after a sustained burst, thin smoke curls up from the muzzle once
--           the trigger is let go, more the hotter it got (cl_barrel_smoke).
--   GLOW    a gun whose module says barrelGlow heats slower and glows from
--           dull red to orange through a long burst, cooling back over a few
--           seconds -- an LMG's barrel (cl_barrel_glow):
--             barrelGlow = true          parts named "Barrel" (any case)
--             barrelGlow = "Shroud"      parts with that name
--             barrelGlow = { "A", "B" }  any of these
--           and any part with a BarrelGlow attribute set true.
--
-- How fast, per weapon (all optional):
--   heat = { perShot = 0.06, cool = 0.22, glowRate = 0.2, glowCool = 0.06 }
--   perShot   smoke heat a shot adds (0..1; smoke shows past 0.25)
--   cool      smoke heat lost per second, from 0.3 s after the last shot
--   glowRate  share of perShot that goes to the glow (slower: a long burst)
--   glowCool  glow lost per second, from 0.8 s after the last shot
--
-- All of it is drawn on your screen only: nothing goes over the network.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Config"))

local BarrelHeat = {}

local SMOKE_TEXTURE = "rbxasset://textures/particles/smoke_main.dds"
local MARK = "GlacierFlash"   -- MuzzleFlash's mark for what the engine made under a muzzle
local DULL = Color3.fromRGB(110, 26, 12)
local HOT = Color3.fromRGB(255, 125, 45)

local guns = setmetatable({}, { __mode = "k" })   -- [gun model] = record

local function heatOf(stats)
	return type(stats) == "table" and type(stats.heat) == "table" and stats.heat or {}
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
	if rec.stats and rec.stats.barrelGlow then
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
	e.LockedToPart = false
	e.Rate = 0
	e.Parent = att
	rec.emitter = e
	return e
end

local function glowPartsOf(rec, gun)
	if rec.glowParts then return rec.glowParts end
	local spec = rec.stats and rec.stats.barrelGlow
	local list = {}
	if spec then
		local names = {}
		if type(spec) == "string" then
			names[spec:lower()] = true
		elseif type(spec) == "table" then
			for _, n in ipairs(spec) do names[tostring(n):lower()] = true end
		else
			names.barrel = true
		end
		for _, d in ipairs(gun:GetDescendants()) do
			if d:IsA("BasePart") and (names[d.Name:lower()] or d:GetAttribute("BarrelGlow") == true) then
				table.insert(list, { part = d, color = d.Color, material = d.Material, t = 0 })
			end
		end
	end
	rec.glowParts = list
	return list
end

local function setGlow(rec, gun, t)
	for _, g in ipairs(glowPartsOf(rec, gun)) do
		local p = g.part
		if p.Parent and (math.abs(t - g.t) > 0.015 or (t == 0 and g.t ~= 0)) then
			g.t = t
			if t <= 0 then
				p.Color = g.color
				p.Material = g.material
			else
				local colour = t < 0.5 and g.color:Lerp(DULL, t * 2) or DULL:Lerp(HOT, (t - 0.5) * 2)
				p.Color = colour
				p.Material = t > 0.4 and Enum.Material.Neon or g.material
			end
		end
	end
end

local function drop(gun, rec)
	if rec.emitter then rec.emitter:Destroy() end
	if gun.Parent then setGlow(rec, gun, 0) end
	guns[gun] = nil
end

function BarrelHeat.Update(dt)
	dt = math.max(dt or 0, 0)
	local now = os.clock()
	local smokeOn = Config.Values.cl_barrel_smoke ~= false
	local glowOn = Config.Values.cl_barrel_glow ~= false
	for gun, rec in pairs(guns) do
		if not gun.Parent then
			drop(gun, rec)
		else
			local heat = heatOf(rec.stats)
			local idle = now - rec.last
			if idle > 0.3 then rec.smoke = math.max(rec.smoke - (tonumber(heat.cool) or 0.22) * dt, 0) end
			if idle > 0.8 then rec.hot = math.max(rec.hot - (tonumber(heat.glowCool) or 0.06) * dt, 0) end

			-- Smoke once the shooting stops (the flash makes its own while firing).
			local want = smokeOn and idle > 0.12 and rec.smoke > 0.25
			local e = (want or rec.emitter) and emitterOf(rec)
			if e then e.Rate = want and (3 + 20 * (rec.smoke - 0.25) / 0.75) or 0 end

			local t = glowOn and math.clamp((rec.hot - 0.3) / 0.7, 0, 1) or 0
			if rec.glowParts or t > 0 then setGlow(rec, gun, t) end

			if rec.smoke <= 0 and rec.hot <= 0 and idle > 4 then drop(gun, rec) end
		end
	end
end

return BarrelHeat
