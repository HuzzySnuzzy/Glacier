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
--   },
--   muzzleFlash = false,   -- none
--
-- YOUR OWN DESIGN: put ParticleEmitters (and lights) inside the gun model's
-- MuzzleAttachment and they ARE the flash -- each emitter Emits its
-- `EmitCount` attribute (1 when unset) per shot and each light comes on for
-- `time` -- in place of the built one.
--
-- Settings: cl_muzzleflash, cl_muzzleflash_light.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config    = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("Config"))
local GameClock = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("GameClock"))
local State     = require(script.Parent:WaitForChild("State"))

local BarrelHeat = require(script.Parent.BarrelHeat)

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
	return {
		color = fxColorOf(stats) or (typeof(mf.color) == "Color3" and mf.color) or DEFAULT.color,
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
	local handle = gun.PrimaryPart or gun:FindFirstChildWhichIsA("BasePart", true)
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

local function configure(rig, cfg)
	local key = ("%s|%.3f|%.3f|%.2f|%.2f|%s|%s|%s"):format(tostring(cfg.color), cfg.size, cfg.time,
		cfg.light, cfg.brightness, tostring(cfg.smoke), cfg.texture, tostring(cfg.star))
	if rig.key == key then return end
	rig.key = key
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

	local star = rig.star
	star.Enabled = cfg.star ~= nil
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
	rig.core:Emit(2)
	if cfg.star then rig.star:Emit(1) end
	if cfg.smoke then rig.smoke:Emit(2) end
	if cfg.light > 0 then lightUp(rig, { rig.light }, cfg.time) end
end

-- YOUR SHOT: from the gun you see. Looking through a scope that hides the
-- gun, only its light -- a flare drawn at a hidden barrel sits in the lens.
function MuzzleFlash.Own(stats)
	local cfg = MuzzleFlash.Of(stats)
	if not cfg then return end
	local gun
	if State.isThirdPerson then
		local puppet = State.playerPuppet
		gun = puppet and puppet:FindFirstChild("Holding")
	else
		local vm = State.viewmodel
		gun = vm and vm:FindFirstChild("LocalWeapon")
	end
	if not gun then return end
	-- The gun warms with every shot, flash or none (Player/BarrelHeat).
	BarrelHeat.Shot(gun, stats, attachmentOf(gun))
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
	MuzzleFlash.Flash(gun, MuzzleFlash.Of(stats))
end

return MuzzleFlash
