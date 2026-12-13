-- ModuleScript: Player/BarrelHeat
--
-- A GUN GETS HOT. Every shot (yours, another player's, an NPC's: MuzzleFlash
-- tells this) warms the gun that fired it, and it cools when it stops.
--
--   SMOKE   after a sustained burst, a thin ribbon of smoke trails off the
--           muzzle once the trigger is let go -- streaming behind the
--           barrel as it moves, wisping as it sits -- longer and thicker
--           the hotter it got (cl_barrel_smoke). A Trail between two
--           attachments at the muzzle; cl_barrel_smoke_trail 0 puffs
--           particles instead, as it used to.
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

-- THE TRAIL: two attachments a hair apart at the muzzle (the ribbon's
-- width), on the part the muzzle attachment is on, and a Trail between.
local TRAIL_WIDTH = 0.07

local function trailOf(rec)
	if rec.trail and rec.trail.Parent and rec.a0 and rec.a0.Parent then return rec.trail end
	local att = rec.att
	local part = att and att.Parent
	if not (part and part:IsA("BasePart")) then return nil end
	local a0 = Instance.new("Attachment")
	a0.Name = "BarrelSmoke0"
	a0:SetAttribute(MARK, true)
	a0.Position = att.Position
	a0.Parent = part
	local a1 = Instance.new("Attachment")
	a1.Name = "BarrelSmoke1"
	a1:SetAttribute(MARK, true)
	a1.Position = att.Position + Vector3.new(0, TRAIL_WIDTH, 0)
	a1.Parent = part
	local t = Instance.new("Trail")
	t.Name = "BarrelSmoke"
	t:SetAttribute(MARK, true)
	t.Attachment0, t.Attachment1 = a0, a1
	t.Texture = SMOKE_TEXTURE
	t.TextureMode = Enum.TextureMode.Stretch
	t.FaceCamera = true
	t.LightEmission = 0
	t.LightInfluence = 1
	t.Color = ColorSequence.new(Color3.fromRGB(214, 214, 214))
	-- Thin at the muzzle, spreading as it goes.
	t.WidthScale = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.5, 2.6),
		NumberSequenceKeypoint.new(1, 4.5),
	})
	t.MinLength = 0.01
	t.Lifetime = 1
	t.Enabled = false
	t.Parent = part
	rec.trail, rec.a0, rec.a1, rec.base = t, a0, a1, att.Position
	return t
end

-- How much of it there is (0..1): the ribbon's opacity and length.
local function shadeTrail(rec, k)
	local t = rec.trail
	if not t then return end
	local q = math.floor(k * 20 + 0.5) / 20
	if rec.shade == q then return end
	rec.shade = q
	local start = 1 - (0.2 + 0.45 * q)
	t.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, math.clamp(start + 0.15, 0, 1)),
		NumberSequenceKeypoint.new(0.15, start),
		NumberSequenceKeypoint.new(1, 1),
	})
	t.Lifetime = 0.45 + 1.1 * q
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
	for _, inst in ipairs({ rec.trail, rec.a0, rec.a1 }) do
		if inst then inst:Destroy() end
	end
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
			local k = math.clamp((rec.smoke - 0.25) / 0.75, 0, 1)
			if Config.Values.cl_barrel_smoke_trail ~= false then
				if rec.emitter then rec.emitter.Rate = 0 end
				local t = (want or rec.trail) and trailOf(rec)
				if t then
					t.Enabled = want
					if want then
						shadeTrail(rec, k)
						-- A drift at the muzzle, so a gun held still still
						-- draws a wisp (a trail only draws as it moves).
						rec.phase = (rec.phase or math.random() * 10) + dt
						local p = rec.phase
						local drift = Vector3.new(math.sin(p * 2.3) * 0.035, math.sin(p * 1.7) * 0.03 + 0.02, math.cos(p * 2.9) * 0.035)
						rec.a0.Position = rec.base + drift
						rec.a1.Position = rec.base + drift + Vector3.new(0, TRAIL_WIDTH, 0)
					end
				end
			else
				if rec.trail then rec.trail.Enabled = false end
				local e = (want or rec.emitter) and emitterOf(rec)
				if e then e.Rate = want and (3 + 20 * k) or 0 end
			end

			local t = glowOn and math.clamp((rec.hot - 0.3) / 0.7, 0, 1) or 0
			if rec.glowParts or t > 0 then setGlow(rec, gun, t) end

			if rec.smoke <= 0 and rec.hot <= 0 and idle > 4 then drop(gun, rec) end
		end
	end
end

return BarrelHeat
