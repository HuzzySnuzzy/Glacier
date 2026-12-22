-- ModuleScript: Player/ImpactFX
-- A shot landing: the particles its surface throws up (ReplicatedStorage.
-- ImpactEffects, one set per surface, each with its own textures) and the
-- bullet hole it leaves.
--
-- POOLED: one invisible part, and under it one Attachment per surface with
-- that surface's emitters, made the first time the surface is hit. An impact
-- moves the attachment to the spot and Emits -- the particles stay where
-- they were thrown -- so a hundred impacts a second make no Instances but
-- their holes.
--
-- Settings: cl_impactFX (any at all), cl_impactParticles (how many: 8 is
-- as ImpactEffects says, 16 twice, 0 none), cl_impactBlood (bodies),
-- cl_bulletHoles / cl_bulletHoleLife / cl_bulletHoleTexture. A weapon's
-- `impact = { particles = 8, size = 1, holeSize = 0.25 }` scales its own:
-- particles 8 is as many as ImpactEffects says (16 twice), size their size,
-- holeSize its holes (0: none) over the surface's.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config        = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("Config"))
local GameClock     = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("GameClock"))
local ImpactEffects = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("ImpactEffects"))
local BulletSounds  = require(script.Parent:WaitForChild("BulletSounds"))

local ImpactFX = {}

local holder = nil      -- the pool's part
local sets = {}         -- [surface] = { att, emitters = { { emitter, spec, scale } } }

local function cleanTexture(t)
	if type(t) == "number" then return "rbxassetid://" .. string.format("%d", t) end
	if type(t) == "string" and t:match("^%d+$") then return "rbxassetid://" .. t end
	return type(t) == "string" and t or ""
end

local function range(v, a, b)
	if type(v) == "table" then return tonumber(v[1]) or a, tonumber(v[2]) or tonumber(v[1]) or b end
	if tonumber(v) then return tonumber(v), tonumber(v) end
	return a, b
end

local function sizeSequence(spec, scale)
	local s0, s1 = range(spec.size, 0.2, 0.1)
	return NumberSequence.new(math.max(s0 * scale, 0), math.max(s1 * scale, 0))
end

local function build(emitter, spec)
	emitter.Rate = 0
	emitter.Texture = cleanTexture(spec.texture)
	local c = spec.color
	if typeof(c) == "Color3" then
		emitter.Color = ColorSequence.new(c)
	elseif type(c) == "table" and typeof(c[1]) == "Color3" then
		emitter.Color = ColorSequence.new(c[1], typeof(c[2]) == "Color3" and c[2] or c[1])
	end
	emitter.Lifetime = NumberRange.new(range(spec.life, 0.3, 0.6))
	emitter.Speed = NumberRange.new(range(spec.speed, 4, 9))
	local spread = math.clamp(tonumber(spec.spread) or 30, 0, 180)
	emitter.SpreadAngle = Vector2.new(spread, spread)
	emitter.Size = sizeSequence(spec, 1)
	emitter.Transparency = NumberSequence.new(range(spec.fade, 0, 1))
	emitter.Acceleration = Vector3.new(0, -(tonumber(spec.fall) or 0), 0)
	emitter.Drag = tonumber(spec.drag) or 0
	emitter.LightEmission = math.clamp(tonumber(spec.glow) or 0, 0, 1)
	emitter.LightInfluence = (tonumber(spec.glow) or 0) > 0 and 0 or 1
	emitter.Rotation = NumberRange.new(0, 360)
	emitter.RotSpeed = NumberRange.new(range(spec.spin, 0, 0))
	emitter.EmissionDirection = Enum.NormalId.Front
	emitter.LockedToPart = false
	if spec.streak then
		emitter.Orientation = Enum.ParticleOrientation.VelocityParallel
		pcall(function() emitter.Squash = NumberSequence.new(1.6) end)
	end
end

local function setFor(surface, folder)
	local set = sets[surface]
	if set and set.att.Parent and set.att.Parent.Parent then return set end
	if not (holder and holder.Parent) then
		holder = Instance.new("Part")
		holder.Name = "ImpactPool"
		holder.Anchored = true
		holder.CanCollide = false
		holder.CanQuery = false
		holder.CanTouch = false
		holder.CastShadow = false
		holder.Transparency = 1
		holder.Size = Vector3.new(0.05, 0.05, 0.05)
		holder.CFrame = CFrame.identity
		holder.Parent = folder or workspace
		table.clear(sets)
	end
	local def = ImpactEffects.Surfaces[surface] or ImpactEffects.Surfaces.default
	local att = Instance.new("Attachment")
	att.Name = surface
	att.Parent = holder
	set = { att = att, emitters = {} }
	for _, spec in ipairs(def.emit or {}) do
		local e = Instance.new("ParticleEmitter")
		build(e, spec)
		e.Parent = att
		table.insert(set.emitters, { emitter = e, spec = spec, scale = 1 })
	end
	sets[surface] = set
	return set
end

-- Particles of `surface` at `pos`, thrown out along `normal`.
local function particles(surface, pos, normal, stats, folder)
	local count = math.clamp(tonumber(Config.cl_impactParticles) or 8, 0, 64) / 8
	local cfg = type(stats) == "table" and type(stats.impact) == "table" and stats.impact or nil
	if cfg and tonumber(cfg.particles) then count *= math.clamp(tonumber(cfg.particles), 0, 64) / 8 end
	if count <= 0 then return end
	local scale = cfg and math.clamp(tonumber(cfg.size) or 1, 0.1, 10) or 1

	local set = setFor(surface, folder)
	set.att.WorldCFrame = CFrame.lookAt(pos + normal * 0.05, pos + normal)
	for _, entry in ipairs(set.emitters) do
		if entry.scale ~= scale then
			entry.scale = scale
			entry.emitter.Size = sizeSequence(entry.spec, scale)
		end
		local n = (tonumber(entry.spec.count) or 4) * count
		-- A fraction left over is thrown as often as it is a fraction of one.
		n = math.floor(n) + ((math.random() < n % 1) and 1 or 0)
		if n > 0 then entry.emitter:Emit(n) end
	end
end

local function hole(def, pos, normal, stats, folder)
	if Config.cl_bulletHoles == false or def.hole == false then return end
	local cfg = type(stats) == "table" and type(stats.impact) == "table" and stats.impact or nil
	local wanted = cfg and tonumber(cfg.holeSize)
	if wanted and wanted <= 0 then return end
	local size = math.clamp(wanted or tonumber(def.size) or 0.25, 0.02, 4)
	local p = Instance.new("Part")
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Size = Vector3.new(size, size, 0.02)
	p.Transparency = 1
	-- Facing out of the surface (LookVector = the normal), a hair off it, and
	-- turned at random so a wall of holes is not a wall of the same hole.
	p.CFrame = CFrame.lookAt(pos + normal * 0.015, pos + normal * 2) * CFrame.Angles(0, 0, math.random() * math.pi * 2)
	p.Parent = folder or workspace
	local decal = Instance.new("Decal")
	decal.Texture = (type(def.hole) == "string" or type(def.hole) == "number") and cleanTexture(def.hole)
		or Config.cl_bulletHoleTexture or "rbxassetid://6032220890"
	decal.Face = Enum.NormalId.Front
	decal.Parent = p
	GameClock.Debris(p, Config.cl_bulletHoleLife or 12)
end

-- A shot landing at `pos` on a surface facing `normal`, of `material`.
-- `isBody`: on a player's, an NPC's or a ragdoll's body -- blood, no hole
-- (the body moves on; the hole would hang in the air where it stood).
-- `folder`: where the pool and holes live (workspace.BulletFX).
function ImpactFX.Play(pos, normal, material, stats, isBody, folder)
	-- Its sound, whether or not the particles are on.
	BulletSounds.Impact(pos, material, isBody)
	if Config.cl_impactFX == false then return end
	if typeof(pos) ~= "Vector3" then return end
	if typeof(normal) ~= "Vector3" or normal.Magnitude < 1e-3 then normal = Vector3.yAxis end
	normal = normal.Unit
	local surface = ImpactEffects.SurfaceOf(material, isBody)
	if surface == "flesh" and Config.cl_impactBlood == false then surface = "default" end
	local def = ImpactEffects.Surfaces[surface] or ImpactEffects.Surfaces.default
	particles(surface, pos, normal, stats, folder)
	if not isBody then hole(def, pos, normal, stats, folder) end
end

-- sv_showimpacts: a red box where THIS screen drew one of your shots land
-- (the server puts a blue one where its round did).
function ImpactFX.Mark(pos, folder)
	if not Config.sv_showimpacts or typeof(pos) ~= "Vector3" then return end
	local p = Instance.new("Part")
	p.Name = "ClientImpact"
	p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch = true, false, false, false
	p.CastShadow = false
	p.Material = Enum.Material.Neon
	p.Transparency = 0.35
	p.Color = Color3.fromRGB(255, 70, 70)
	p.Size = Vector3.new(0.34, 0.34, 0.34)
	p.CFrame = CFrame.new(pos)
	p.Parent = folder or workspace:FindFirstChild("BulletFX") or workspace
	GameClock.Debris(p, 4)
end

-- The pool gone (the folder it was in went).
function ImpactFX.Reset()
	if holder then holder:Destroy() end
	holder = nil
	table.clear(sets)
end

return ImpactFX
