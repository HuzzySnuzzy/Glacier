-- ModuleScript: Player/BarrelHeat
--
-- A GUN GETS HOT. Every shot (yours, another player's, an NPC's: MuzzleFlash
-- tells this) warms the gun that fired it, and it cools when it stops.
--
--   SMOKE   after a sustained burst, a thin ribbon of smoke curls off the
--           muzzle once the trigger is let go and RISES -- left behind
--           where the barrel moved, floating up and swaying as it thins --
--           longer and thicker the hotter it got (cl_barrel_smoke). Points
--           let go at the muzzle that drift up on their own, joined by
--           beams; cl_barrel_smoke_trail 0 puffs particles instead.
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
local Regions = require(ReplicatedStorage.GlacierModules:WaitForChild("Regions"))
local Temperature = require(ReplicatedStorage.GlacierModules:WaitForChild("Temperature"))

local BarrelHeat = {}

local SMOKE_TEXTURE = "rbxasset://textures/particles/smoke_main.dds"
local MARK = "GlacierFlash"   -- MuzzleFlash's mark for what the engine made under a muzzle

-- [gun model] = record. Held STRONGLY: a weak key let a destroyed gun (a
-- weapon swapped, a body taken away) be collected before Update saw it
-- gone, and its ribbon's beams were left hanging in the air for good.
-- Update drops a gun the moment it is out of the world.
local guns = {}
-- Every ribbon's pieces, for the sweep in Update: anything of ours in
-- Terrain that no ribbon owns is taken away.
local owned = setmetatable({}, { __mode = "k" })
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

-- THE RIBBON: smoke that rises. While it smokes, a point is let go at the
-- muzzle every RIBBON_EVERY seconds; each floats up on its own (lift, drag,
-- a slow sway) and thins as it ages, and a beam joins each to the next --
-- so the ribbon curls up off the barrel, and where the gun moved it is left
-- hanging in the air. The newest point stays on the muzzle while it smokes.
local RIBBON_POINTS = 14
local RIBBON_EVERY = 0.09     -- seconds between points let go
local RIBBON_LIFE = 1.3       -- seconds a point lasts, at its thickest
local RIBBON_LIFT = 3.2       -- studs/s^2 up
local RIBBON_DRAG = 1.8       -- share of speed lost per second
local RIBBON_SWAY = 0.35      -- studs/s of sideways drift
local RIBBON_WIDTH = 0.06     -- at the muzzle; it spreads to 4x

local function ribbonOf(rec)
	if rec.ribbon then return rec.ribbon end
	local terrain = workspace.Terrain
	local r = { pts = {}, atts = {}, beams = {}, gen = 0, acc = 0 }
	for i = 1, RIBBON_POINTS do
		local a = Instance.new("Attachment")
		a.Name = "BarrelSmoke"
		a:SetAttribute(MARK, true)
		a.Parent = terrain
		owned[a] = true
		r.atts[i] = a
	end
	for i = 1, RIBBON_POINTS - 1 do
		local b = Instance.new("Beam")
		b.Name = "BarrelSmoke"
		b:SetAttribute(MARK, true)
		b.Attachment0, b.Attachment1 = r.atts[i], r.atts[i + 1]
		b.Texture = SMOKE_TEXTURE
		b.TextureMode = Enum.TextureMode.Stretch
		b.FaceCamera = true
		b.Segments = 1
		b.LightEmission = 0
		b.LightInfluence = 1
		b.Color = ColorSequence.new(Color3.fromRGB(214, 214, 214))
		b.Enabled = false
		b.Parent = terrain
		owned[b] = true
		r.beams[i] = b
	end
	rec.ribbon = r
	return r
end

local function freePoint(pos, life, gen)
	return {
		pos = pos,
		vel = Vector3.new((math.random() - 0.5) * 0.3, 0.35 + math.random() * 0.25, (math.random() - 0.5) * 0.3),
		age = 0, life = life, gen = gen, seed = math.random() * 10,
	}
end

-- One step: `emit` whether it is smoking now, `k` how much (0..1), `muzzle`
-- the muzzle's world position (nil: the gun has none to come out of).
local function stepRibbon(rec, dt, emit, k, muzzle)
	local r = ribbonOf(rec)
	local pts = r.pts
	local life = RIBBON_LIFE * (0.45 + 0.55 * k)
	emit = emit and muzzle ~= nil
	local head = pts[1]
	if emit then
		if not (head and head.pinned) then
			r.gen = r.gen + 1
			table.insert(pts, 1, { pos = muzzle, vel = Vector3.zero, age = 0, life = life, gen = r.gen, pinned = true, seed = 0 })
			r.acc = 0
		end
		pts[1].pos = muzzle
		r.acc = r.acc + dt
		while r.acc >= RIBBON_EVERY do
			r.acc = r.acc - RIBBON_EVERY
			table.insert(pts, 2, freePoint(muzzle, life, r.gen))
		end
	elseif head and head.pinned then
		-- Let go: the last of it floats off with the rest.
		head.pinned = false
		head.vel = Vector3.new(0, 0.4, 0)
		head.life = life
	end
	local now = GameClock.Now()
	for i = #pts, 1, -1 do
		local p = pts[i]
		if not p.pinned then
			p.age = p.age + dt
			if p.age >= p.life or i > RIBBON_POINTS then
				table.remove(pts, i)
			else
				local sway = Vector3.new(math.sin(now * 1.3 + p.seed), 0, math.cos(now * 1.1 + p.seed * 1.7)) * RIBBON_SWAY
				p.vel = (p.vel + Vector3.new(0, RIBBON_LIFT * dt, 0)) * math.max(1 - RIBBON_DRAG * dt, 0)
				p.pos = p.pos + (p.vel + sway * math.min(p.age * 2, 1)) * dt
			end
		end
	end

	-- Drawn: each point's attachment where it is, a beam to the next one let
	-- go in the same breath, thicker and fainter as it ages.
	local base = 1 - (0.2 + 0.45 * k)
	local function fade(p)
		local f = p.pinned and 0 or math.clamp(p.age / p.life, 0, 1)
		return f, math.clamp(base + (1 - base) * f + (p.pinned and 0.12 or 0), 0, 1)
	end
	for i, a in ipairs(r.atts) do
		local p = pts[i]
		if p then a.WorldPosition = p.pos end
	end
	for i, b in ipairs(r.beams) do
		local p0, p1 = pts[i], pts[i + 1]
		local on = p0 ~= nil and p1 ~= nil and p0.gen == p1.gen
		if on then
			local f0, t0 = fade(p0)
			local f1, t1 = fade(p1)
			b.Width0 = RIBBON_WIDTH * (1 + 3 * f0)
			b.Width1 = RIBBON_WIDTH * (1 + 3 * f1)
			b.Transparency = NumberSequence.new(t0, t1)
		end
		if b.Enabled ~= on then b.Enabled = on end
	end
	return #pts > 0
end

local function dropRibbon(rec)
	local r = rec.ribbon
	if not r then return end
	for _, b in ipairs(r.beams) do owned[b] = nil b:Destroy() end
	for _, a in ipairs(r.atts) do owned[a] = nil a:Destroy() end
	rec.ribbon = nil
end

local function drop(gun, rec)
	guns[gun] = nil
	if rec.emitter then pcall(rec.emitter.Destroy, rec.emitter) end
	dropRibbon(rec)
	pcall(BarrelGlow.Drop, rec)
end

-- Smoke of ours in Terrain that no ribbon owns, or glow no gun of ours (left by anything that
-- went wrong): gone.
local function sweep()
	for _, d in ipairs(workspace.Terrain:GetChildren()) do
		if d.Name == "BarrelSmoke" and d:GetAttribute(MARK) == true and not owned[d] then d:Destroy() end
	end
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
				if want or rec.ribbon then
					local att = rec.att
					local muzzle = att and att.Parent and att:IsDescendantOf(workspace) and att.WorldPosition or nil
					if not stepRibbon(rec, dt, want, k, muzzle) and not want then dropRibbon(rec) end
				end
			else
				dropRibbon(rec)
				local e = (want or rec.emitter) and emitterOf(rec)
				if e then e.Rate = want and (3 + 20 * k) or 0 end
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
