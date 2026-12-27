-- ModuleScript: Player/MuzzleFlash
-- A gun's MUZZLE FLASH, at its MuzzleAttachment, on every screen: yours
-- from the gun you see (the viewmodel's in first person, your body's in
-- third), everyone else's from the gun in their hands (Bullets calls it
-- wherever a shot is drawn). Nothing about it crosses the network.
--
-- Every gun flashes unless it says otherwise; a blade, and a weapon that
-- throws or fires something that flies (a knife, a bolt), does not -- unless
-- it has a muzzleFlash table. In the weapon module:
--
--   muzzleFlash = {
--       color = Color3.fromRGB(255, 196, 120),
--       size = 1,          -- times a rifle's
--       time = 0.05,       -- seconds the flash and its light last
--       light = 10,        -- the light's reach, studs (0: no light)
--       brightness = 4,
--       smoke = true,      -- a wisp of smoke after
--       chance = 1,        -- of a shot flashing (0..1)
--       texture = "rbxassetid://...",  -- the flash's core image
--       star = "rbxassetid://...",     -- the spiky flare over it (false: none)
--       style = "shotgun",  -- which of WeaponFX.STYLES; left out, by its class:
--                           -- pistol, smg, rifle, lmg, shotgun, sniper, heavy, energy
--       jet = 1,            -- times the style's flame out of the barrel (0: none)
--       side = 1,           -- ...and out of its sides
--       sparks = 1,         -- times the style's sparks
--       gas = 1,            -- times the style's smoke
--       dust = 1,           -- times the dust its blast raises (false: none;
--                           -- Player/MuzzleDust)
--   },
--   muzzleFlash = false,   -- none
--
-- YOUR OWN DESIGN: put ParticleEmitters (and lights) inside the gun model's
-- MuzzleAttachment and they ARE the flash -- each emitter Emits its
-- `EmitCount` attribute (1 when unset) per shot and each light comes on for
-- `time` -- in place of the built one.
--
-- A FLASH IS: the burst itself; a tongue of flame down the barrel's line and,
-- on some, out of its sides; sparks; a puff of smoke; and for an upgraded or
-- a charge gun a crackle of electricity in its colour. The pictures are
-- WeaponFX's flipbooks once they are uploaded, Roblox's own until then. A
-- charge gun crackles as it charges, too (Update; your own only).
--
-- Settings: cl_muzzleflash, cl_muzzleflash_light, cl_weaponfx (the extras).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config    = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("Config"))
local HandlePart = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("HandlePart"))
local GameClock = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("GameClock"))
local WeaponFX  = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("WeaponFX"))
local State     = require(script.Parent:WaitForChild("State"))

local BarrelHeat = require(script.Parent.BarrelHeat)
local MuzzleDust = require(script.Parent:WaitForChild("MuzzleDust"))
local Wind = require(script.Parent:WaitForChild("Wind"))

local MuzzleFlash = {}

local DEFAULT = {
	color = Color3.fromRGB(255, 196, 120),
	texture = "rbxasset://textures/particles/fire_main.dds",
	star = "rbxasset://textures/particles/sparkles_main.dds",
	smokeTexture = "rbxasset://textures/particles/smoke_main.dds",
}
local OURS = "GlacierFlash"   -- the attribute on what this module made

local rigs = setmetatable({}, { __mode = "k" })   -- [gun model] = rig

local function cleanTexture(t)
	if type(t) == "number" then return "rbxassetid://" .. string.format("%d", t) end
	if type(t) ~= "string" then return nil end
	t = t:match("^%s*(.-)%s*$")
	if t == "" then return nil end
	if t:match("^%d+$") then return "rbxassetid://" .. t end
	return t
end

local function isMelee(stats)
	return stats.slot == "melee" or (tonumber(stats.range) or 500) < 20
end

-- A weapon's EFFECTS COLOUR (`fxColor = { r, g, b }`, plain data so a
-- derived gun -- an upgraded one, a camo's -- can carry it): its flash and
-- tracers in that colour.
local function fxColorOf(stats)
	local c = type(stats) == "table" and stats.fxColor or nil
	if typeof(c) == "Color3" then return c end
	if type(c) == "table" and tonumber(c[1]) then
		return Color3.fromRGB(tonumber(c[1]) or 0, tonumber(c[2]) or 0, tonumber(c[3]) or 0)
	end
	return nil
end

-- A weapon's flash, filled in; nil when it has none.
function MuzzleFlash.Of(stats)
	if type(stats) ~= "table" then return nil end
	local mf = stats.muzzleFlash
	if mf == false then return nil end
	if type(mf) ~= "table" then
		if isMelee(stats) or type(stats.projectile) == "table" then return nil end
		mf = {}
	end
	local name = WeaponFX.StyleOf(stats)
	local style = WeaponFX.STYLES[name]
	local function times(key)
		if mf[key] == false then return 0 end
		return (style[key] or 0) * math.clamp(tonumber(mf[key]) or 1, 0, 10)
	end
	local tint = fxColorOf(stats)
	return {
		style = name,
		jet = times("jet"), side = times("side"), sparks = times("sparks"), gas = times("gas"),
		thick = style.thick,
		wide = style.size,
		arcs = style.arcs == true or tint ~= nil,
		-- The painted flash, unless the weapon names a picture of its own.
		painted = cleanTexture(mf.texture) == nil and WeaponFX.Painted("flash") ~= nil,
		ownStar = cleanTexture(mf.star) ~= nil,
		color = tint or (typeof(mf.color) == "Color3" and mf.color) or DEFAULT.color,
		size = math.clamp(tonumber(mf.size) or 1, 0.05, 10),
		time = math.clamp(tonumber(mf.time) or 0.05, 0.01, 1),
		light = math.clamp(tonumber(mf.light) or 10, 0, 60),
		brightness = math.clamp(tonumber(mf.brightness) or 4, 0, 40),
		smoke = mf.smoke ~= false,
		chance = math.clamp(tonumber(mf.chance) or 1, 0, 1),
		texture = cleanTexture(mf.texture) or DEFAULT.texture,
		star = mf.star ~= false and (cleanTexture(mf.star) or DEFAULT.star) or nil,
	}
end

-- Where the flash sits: the gun's MuzzleAttachment, or one made at its
-- handle (a placeholder box) -- the same place tracers leave from.
-- Found once per gun model, not searched for through every part (and every
-- camo texture) each time: [gun] = the attachment, or false.
local muzzleFound = setmetatable({}, { __mode = "k" })
local function findOnGun(gun, name)
	local got = muzzleFound[gun]
	if got == nil or (got and not got.Parent) then
		got = gun:FindFirstChild(name, true) or false
		muzzleFound[gun] = got
	end
	return got or nil
end

local function attachmentOf(gun)
	local att = findOnGun(gun, "MuzzleAttachment")
	if att and att:IsA("Attachment") then return att, false end
	local made = gun:FindFirstChild(OURS, true)
	if made and made:IsA("Attachment") then return made, false end
	local handle = HandlePart.Of(gun)
	if not handle then return nil end
	att = Instance.new("Attachment")
	att.Name = OURS
	att:SetAttribute(OURS, true)
	att.Parent = handle
	return att, true
end

local function emitter(parent, name)
	local e = Instance.new("ParticleEmitter")
	e.Name = name
	e:SetAttribute(OURS, true)
	e.Rate = 0
	e.EmissionDirection = Enum.NormalId.Front
	e.Parent = parent
	return e
end

-- The model's own emitters and lights in its MuzzleAttachment, if it has any.
local function customOf(att)
	local emitters, lights = {}, {}
	for _, d in ipairs(att:GetChildren()) do
		if not d:GetAttribute(OURS) then
			if d:IsA("ParticleEmitter") then
				table.insert(emitters, d)
			elseif d:IsA("Light") then
				d.Enabled = false
				table.insert(lights, d)
			end
		end
	end
	if #emitters == 0 and #lights == 0 then return nil end
	return { emitters = emitters, lights = lights }
end

local WHITE = Color3.new(1, 1, 1)

-- One of the extras' emitters, made the first time it is wanted. `ahead`:
-- studs in front of the muzzle, on a point of its own (its middle is there).
local function extra(rig, name, ahead)
	local e = rig[name]
	if e and e.Parent then return e end
	local parent = rig.att
	if ahead then
		parent = Instance.new("Attachment")
		parent.Name = "Flash" .. name
		parent:SetAttribute(OURS, true)
		parent.Parent = rig.att.Parent
	end
	e = emitter(parent, "Flash" .. name)
	rig[name] = e
	return e
end

-- What every flame has in common.
local function burning(e, cfg, white)
	e.Color = ColorSequence.new(cfg.color:Lerp(WHITE, white or 0.15), cfg.color)
	e.LightEmission = 1
	e.LightInfluence = 0
	e.Brightness = 2.4
end

local function size(from, to, vary)
	return NumberSequence.new({
		NumberSequenceKeypoint.new(0, from, from * (vary or 0)),
		NumberSequenceKeypoint.new(1, to, to * (vary or 0)),
	})
end

-- The extras a flash has, set up for this weapon.
local function configureExtras(rig, cfg)
	local s = cfg.size
	if cfg.jet > 0 then
		local long = cfg.jet * s
		local e = extra(rig, "Jet", long)
		e.Parent.CFrame = rig.att.CFrame * CFrame.new(0, 0, -long * 0.42)
		local own = WeaponFX.Dress(e, "jet")
		burning(e, cfg)
		WeaponFX.AlongFlight(e)
		if not own then pcall(function() e.Squash = NumberSequence.new(1.1) end) end
		e.Speed = NumberRange.new(0.05)
		e.Lifetime = NumberRange.new(cfg.time * 0.8, cfg.time * 1.2)
		e.Size = own and size(long * 1.15, long * 0.7, 0.18) or size(long * 0.6, long * 0.3, 0.18)
		e.Transparency = NumberSequence.new(own and 0 or 0.25, 0.8)
		e.LockedToPart = true
		e.ZOffset = 0.2
	end
	if cfg.side > 0 then
		-- One across the muzzle: a flame out of each side of it.
		local wide = cfg.side * s
		local e = extra(rig, "Side")
		local own = WeaponFX.Dress(e, "jet")
		burning(e, cfg)
		e.EmissionDirection = Enum.NormalId.Right
		WeaponFX.AlongFlight(e)
		if not own then pcall(function() e.Squash = NumberSequence.new(1.4) end) end
		e.Speed = NumberRange.new(0.05)
		e.Lifetime = NumberRange.new(cfg.time * 0.7, cfg.time)
		e.Size = own and size(wide * 1.1, wide * 0.6, 0.2) or size(wide * 0.55, wide * 0.25, 0.2)
		e.Transparency = NumberSequence.new(own and 0.1 or 0.4, 0.9)
		e.LockedToPart = true
		e.ZOffset = 0.15
	end
	if cfg.sparks > 0 then
		local e = extra(rig, "Sparks")
		local own = WeaponFX.Dress(e, "spark")
		e.Color = ColorSequence.new(cfg.color:Lerp(WHITE, 0.4), cfg.color)
		e.LightEmission = 1
		e.LightInfluence = 0
		e.Brightness = 2
		WeaponFX.AlongFlight(e)
		if not own then pcall(function() e.Squash = NumberSequence.new(1.6) end) end
		e.Speed = NumberRange.new(10, 34)
		local wide = cfg.style == "shotgun" and 17 or cfg.style == "heavy" and 14 or 9
		e.SpreadAngle = Vector2.new(wide, wide)
		e.Lifetime = NumberRange.new(0.07, 0.24)
		e.Size = own and NumberSequence.new(0.42 * s, 0.06) or NumberSequence.new(0.09 * s, 0.02)
		e.Transparency = NumberSequence.new(0, 0.4)
		e.Acceleration = Vector3.new(0, -26, 0)
		e.Drag = 5
	end
	if cfg.arcs and WeaponFX.Painted("arcs") then
		local e = extra(rig, "Arcs")
		WeaponFX.Dress(e, "arcs")
		e.Color = ColorSequence.new(cfg.color:Lerp(WHITE, 0.45), cfg.color)
		e.LightEmission = 1
		e.LightInfluence = 0
		e.Brightness = 3
		e.Speed = NumberRange.new(0)
		e.Lifetime = NumberRange.new(0.09, 0.16)
		e.Size = size(0.75 * s, 1.1 * s, 0.25)
		e.Transparency = NumberSequence.new(0.05, 0.7)
		e.Rotation = NumberRange.new(0, 360)
		e.LockedToPart = true
		e.ZOffset = 0.35
	end
end

local function configure(rig, cfg)
	local key = ("%s|%.3f|%.3f|%.2f|%.2f|%s|%s|%s|%s|%.2f|%.2f|%.2f|%.2f|%s"):format(tostring(cfg.color), cfg.size, cfg.time,
		cfg.light, cfg.brightness, tostring(cfg.smoke), cfg.texture, tostring(cfg.star),
		cfg.style, cfg.jet, cfg.side, cfg.sparks, cfg.gas, tostring(cfg.arcs))
	if rig.key == key then return end
	rig.key = key
	configureExtras(rig, cfg)
	local s = cfg.size
	local core = rig.core
	core.Texture = cfg.texture
	core.Color = ColorSequence.new(cfg.color)
	core.LightEmission = 1
	core.LightInfluence = 0
	core.Lifetime = NumberRange.new(cfg.time, cfg.time * 1.3)
	core.Speed = NumberRange.new(0)
	core.Size = NumberSequence.new(0.55 * s, 0.25 * s)
	core.Transparency = NumberSequence.new(0.05, 0.85)
	core.Rotation = NumberRange.new(0, 360)
	core.LockedToPart = true
	core.ZOffset = 0.25
	if cfg.painted then
		-- One of the painted bursts: it fills its picture less, and has its own
		-- spikes.
		WeaponFX.Dress(core, "flash")
		burning(core, cfg, 0.1)
		core.Size = size(1.25 * s * cfg.wide, 0.75 * s * cfg.wide, 0.2)
		core.Transparency = NumberSequence.new(0, 0.6)
	end

	local star = rig.star
	star.Enabled = cfg.star ~= nil and not (cfg.painted and not cfg.ownStar)
	if cfg.star then
		star.Texture = cfg.star
		star.Color = ColorSequence.new(cfg.color:Lerp(Color3.new(1, 1, 1), 0.4))
		star.LightEmission = 1
		star.LightInfluence = 0
		star.Lifetime = NumberRange.new(cfg.time * 0.8, cfg.time * 1.1)
		star.Speed = NumberRange.new(0)
		star.Size = NumberSequence.new(0.9 * s, 0.4 * s)
		star.Transparency = NumberSequence.new(0.1, 1)
		star.Rotation = NumberRange.new(0, 360)
		star.LockedToPart = true
		star.ZOffset = 0.3
	end

	local smoke = rig.smoke
	smoke.Texture = DEFAULT.smokeTexture
	smoke.Color = ColorSequence.new(Color3.fromRGB(170, 170, 170))
	smoke.LightEmission = 0
	smoke.Lifetime = NumberRange.new(0.4, 0.9)
	smoke.Speed = NumberRange.new(0.6, 1.6)
	smoke.SpreadAngle = Vector2.new(20, 20)
	smoke.Size = NumberSequence.new(0.12 * s, 0.8 * s)
	smoke.Transparency = NumberSequence.new(0.72, 1)
	smoke.Acceleration = Vector3.new(0, 1.5, 0)
	smoke.Drag = 2
	smoke.Rotation = NumberRange.new(0, 360)
	smoke.RotSpeed = NumberRange.new(-30, 30)
	smoke.LockedToPart = false
	if WeaponFX.Dress(smoke, "puff") then
		-- Blown out ahead and stopped by the air, then drifting.
		local clear = 1 - cfg.thick
		smoke.Lifetime = NumberRange.new(0.5, 1.0)
		smoke.Speed = NumberRange.new(2, 7 + 8 * cfg.thick)
		smoke.SpreadAngle = Vector2.new(14, 14)
		smoke.Size = size(0.45 * s * cfg.wide, 1.25 * s * cfg.wide, 0.2)
		smoke.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, math.min(clear + 0.1, 1)),
			NumberSequenceKeypoint.new(0.15, clear),
			NumberSequenceKeypoint.new(1, math.min(clear + 0.3, 1)),
		})
		smoke.Drag = 6
		smoke.Color = ColorSequence.new(Color3.fromRGB(196, 194, 190))
	end

	local light = rig.light
	light.Range = cfg.light
	light.Brightness = cfg.brightness
	light.Color = cfg.color
	light.Shadows = false
end

local function rigOf(gun)
	local rig = rigs[gun]
	if rig and rig.att.Parent and rig.att:IsDescendantOf(gun) then return rig end
	local att = attachmentOf(gun)
	if not att then return nil end
	rig = { att = att, gen = 0, custom = customOf(att) }
	if not rig.custom then
		rig.core = emitter(att, "FlashCore")
		rig.star = emitter(att, "FlashStar")
		rig.smoke = emitter(att, "FlashSmoke")
		local light = Instance.new("PointLight")
		light.Name = "FlashLight"
		light:SetAttribute(OURS, true)
		light.Enabled = false
		light.Parent = att
		rig.light = light
	end
	rigs[gun] = rig
	return rig
end

local function lightUp(rig, lights, time)
	if Config.cl_muzzleflash_light == false or #lights == 0 then return end
	rig.gen += 1
	local gen = rig.gen
	for _, l in ipairs(lights) do l.Enabled = true end
	GameClock.Delay(time, function()
		if rig.gen ~= gen then return end
		for _, l in ipairs(lights) do
			if l.Parent then l.Enabled = false end
		end
	end)
end

-- `n` out of an emitter: a fraction left over is as often one more as it is
-- a fraction of one.
local function throw(e, n)
	n = math.floor(n) + ((math.random() < n % 1) and 1 or 0)
	if e and n > 0 then e:Emit(n) end
end

-- A flash at `gun` (a weapon model: a viewmodel's LocalWeapon, a body's
-- Holding), as `cfg` (MuzzleFlash.Of) says.
function MuzzleFlash.Flash(gun, cfg)
	if Config.cl_muzzleflash == false or not (gun and cfg) then return end
	if cfg.chance < 1 and math.random() > cfg.chance then return end
	local rig = rigOf(gun)
	if not rig then return end
	if rig.custom then
		for _, e in ipairs(rig.custom.emitters) do
			if e.Parent then e:Emit(tonumber(e:GetAttribute("EmitCount")) or 1) end
		end
		lightUp(rig, rig.custom.lights, cfg.time)
		return
	end
	configure(rig, cfg)
	rig.core:Emit(cfg.painted and 1 or 2)
	if cfg.star and rig.star.Enabled then rig.star:Emit(1) end
	if cfg.smoke then
		Wind.Blow(rig.smoke, rig.att.WorldPosition, 0.4)
		throw(rig.smoke, WeaponFX.Painted("puff") and cfg.gas or 2)
	end
	if cfg.light > 0 then lightUp(rig, { rig.light }, cfg.time) end
	if Config.cl_weaponfx == false then return end
	if cfg.jet > 0 then throw(rig.Jet, 1) end
	if cfg.side > 0 then throw(rig.Side, 1) end
	if cfg.sparks > 0 then throw(rig.Sparks, cfg.sparks) end
	if cfg.arcs then throw(rig.Arcs, 0.8) end
end

-- The gun you see: the viewmodel's in first person, your body's in third.
local function ownGun()
	if State.isThirdPerson then
		local puppet = State.playerPuppet
		return puppet and puppet:FindFirstChild("Holding")
	end
	local vm = State.viewmodel
	return vm and vm:FindFirstChild("LocalWeapon")
end

-- What its blast raises off the ground. `share`: of it, how much to draw.
local function dust(gun, stats, share)
	local power = WeaponFX.DustOf(stats)
	if power <= 0 then return end
	local att = attachmentOf(gun)
	if att then MuzzleDust.Shot(gun, att.WorldPosition, att.WorldCFrame.LookVector, power, share) end
end

-- YOUR SHOT: from the gun you see. Looking through a scope that hides the
-- gun, only its light -- a flare drawn at a hidden barrel sits in the lens.
function MuzzleFlash.Own(stats)
	local cfg = MuzzleFlash.Of(stats)
	if not cfg then return end
	local gun = ownGun()
	if not gun then return end
	-- The gun warms with every shot, flash or none (Player/BarrelHeat).
	BarrelHeat.Shot(gun, stats, attachmentOf(gun))
	-- (You stand in your own: thinner, so you can see out, and more so zoomed.)
	dust(gun, stats, State.isThirdPerson and 1 or State.scoped and 0.45 or 0.7)
	if State.scoped and State.scopeHideViewmodel and not State.isThirdPerson then
		local rig = rigOf(gun)
		if rig and rig.light and cfg.light > 0 then
			configure(rig, cfg)
			lightUp(rig, { rig.light }, cfg.time)
		end
		return
	end
	MuzzleFlash.Flash(gun, cfg)
end

-- SOMEONE ELSE'S SHOT (a player's body or an NPC's): the gun in its hands.
function MuzzleFlash.Remote(model, stats)
	if not model then return end
	local gun = model:FindFirstChild("Holding")
	if gun then BarrelHeat.Shot(gun, stats, attachmentOf(gun)) end
	local cfg = MuzzleFlash.Of(stats)
	if gun and cfg then dust(gun, stats) end
	MuzzleFlash.Flash(gun, cfg)
end

--=====================================================================
-- CHARGING UP (WeaponCharge): your own gun, while you hold the trigger
--=====================================================================
-- Electricity crawls out of the muzzle, more and bigger the fuller it is,
-- with a light that grows and, once full, trembles.
local charging = nil     -- { gun, arcs, glow, light }

local function endCharging()
	local c = charging
	if not c then return end
	charging = nil
	if c.arcs.Parent then c.arcs.Rate = 0 end
	if c.motes.Parent then c.motes.Rate = 0 end
	if c.light.Parent then c.light.Enabled = false end
end

local function chargeRig(gun)
	local att = attachmentOf(gun)
	if not att then return nil end
	local arcs = att:FindFirstChild("ChargeArcs") or emitter(att, "ChargeArcs")
	local motes = att:FindFirstChild("ChargeMotes") or emitter(att, "ChargeMotes")
	local light = att:FindFirstChild("ChargeLight")
	if not light then
		light = Instance.new("PointLight")
		light.Name = "ChargeLight"
		light:SetAttribute(OURS, true)
		light.Shadows = false
		light.Parent = att
	end
	return { gun = gun, arcs = arcs, motes = motes, light = light }
end

function MuzzleFlash.Update()
	local charge = State.charge
	local level = tonumber(State.chargeFraction)
	local stats = charge and charge.stats or nil
	local hidden = State.scoped and State.scopeHideViewmodel and not State.isThirdPerson
	if not (charge and level and stats) or Config.cl_weaponfx == false or Config.cl_muzzleflash == false or hidden then
		endCharging()
		return
	end
	local gun = ownGun()
	if not gun then
		endCharging()
		return
	end
	if not (charging and charging.gun == gun and charging.arcs.Parent) then
		endCharging()
		charging = chargeRig(gun)
		if not charging then return end
		local mf = type(stats.muzzleFlash) == "table" and stats.muzzleFlash or {}
		local beam = type(stats.beam) == "table" and stats.beam or {}
		local color = fxColorOf(stats) or (typeof(beam.color) == "Color3" and beam.color)
			or (typeof(mf.color) == "Color3" and mf.color) or Color3.fromRGB(150, 205, 255)
		local scale = math.clamp(tonumber(mf.size) or 1, 0.05, 10)
		charging.scale = scale
		local arcs, motes = charging.arcs, charging.motes
		charging.own = WeaponFX.Dress(arcs, "arcs")
		arcs.Color = ColorSequence.new(color:Lerp(WHITE, 0.45), color)
		arcs.LightEmission, arcs.LightInfluence, arcs.Brightness = 1, 0, 3
		arcs.Speed = NumberRange.new(0)
		arcs.Lifetime = NumberRange.new(0.08, 0.18)
		arcs.Rotation = NumberRange.new(0, 360)
		arcs.Transparency = NumberSequence.new(0.1, 0.8)
		arcs.LockedToPart = true
		arcs.ZOffset = 0.3
		-- Motes of light drawn off it.
		local streak = WeaponFX.Dress(motes, "spark")
		motes.Color = ColorSequence.new(WHITE, color)
		motes.LightEmission, motes.LightInfluence, motes.Brightness = 1, 0, 2
		WeaponFX.AlongFlight(motes)
		motes.Speed = NumberRange.new(1, 3.5)
		motes.SpreadAngle = Vector2.new(180, 180)
		motes.Lifetime = NumberRange.new(0.15, 0.35)
		motes.Size = streak and NumberSequence.new(0.24 * scale, 0.03) or NumberSequence.new(0.05 * scale, 0.01)
		motes.Transparency = NumberSequence.new(0, 0.6)
		motes.LockedToPart = true
		charging.light.Color = color
		charging.step = nil
	end
	-- In steps, not every frame: emitters are not free to change.
	local step = math.floor(math.clamp(level, 0, 1) * 12 + 0.5)
	local c = charging
	if c.step ~= step then
		c.step = step
		local k = step / 12
		local wide = (0.22 + 0.75 * k) * c.scale * (c.own and 1 or 0.4)
		c.arcs.Size = size(wide, wide * 1.2, 0.25)
		c.arcs.Rate = 8 + 26 * k
		c.motes.Rate = 6 + 34 * k
		c.light.Range = 4 + 9 * k
	end
	c.light.Enabled = Config.cl_muzzleflash_light ~= false
	c.light.Brightness = 0.4 + 2.6 * level + (level >= 1 and math.random() * 1.4 or 0)
end

return MuzzleFlash
