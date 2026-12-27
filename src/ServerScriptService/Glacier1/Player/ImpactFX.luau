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
-- The pictures are WeaponFX's: painted flipbooks once they are uploaded,
-- Roblox's own until then. ImpactFX.Throw does the same for things that are
-- not a surface (ImpactEffects.Sets): a rocket's backblast, a case thrown,
-- the crackle where an upgraded gun's round lands.
--
-- Settings: cl_weaponfx (the extras), cl_impactFX (any at all), cl_impactParticles (how many: 8 is
-- as ImpactEffects says, 16 twice, 0 none), cl_impactBlood (bodies),
-- cl_bulletHoles / cl_bulletHoleLife / cl_bulletHoleTexture. A weapon's
-- `impact = { particles = 8, size = 1, holeSize = 0.25 }` scales its own:
-- particles 8 is as many as ImpactEffects says (16 twice), size their size,
-- holeSize its holes (0: none) over the surface's.
--
-- A HOLE is the colour of what it is in: the part under it is looked up, and
-- its colour, with some of what is under its face (ImpactEffects.HOLES), tints
-- the picture. One somebody chose for themselves is left as it is.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config        = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("Config"))
local GameClock     = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("GameClock"))
local ImpactEffects = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("ImpactEffects"))
local WeaponFX      = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("WeaponFX"))
local BulletSounds  = require(script.Parent:WaitForChild("BulletSounds"))
local Wind          = require(script.Parent:WaitForChild("Wind"))
local ContentProvider = game:GetService("ContentProvider")

local ImpactFX = {}

local holder = nil      -- the pool's part
local sets = {}         -- [surface] = { att, emitters = { { emitter, spec, scale } } }
local NEAR = 130        -- studs from the camera: further off, no extras
local OWN_HOLE = "rbxassetid://6032220890"   -- cl_bulletHoleTexture as it comes

-- The painted ones loaded now, so the first shot is not a blank.
task.spawn(function()
	local list = WeaponFX.All()
	if #list > 0 then pcall(function() ContentProvider:PreloadAsync(list) end) end
end)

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

-- `tint`: the colour for one that takes whatever it is thrown with.
local function build(emitter, spec, own, tint)
	emitter.Rate = 0
	if own then WeaponFX.Dress(emitter, spec.sheet) else emitter.Texture = cleanTexture(spec.texture) end
	local c = spec.color
	if spec.tint and typeof(tint) == "Color3" then
		-- White hot, then its colour.
		emitter.Color = ColorSequence.new(tint:Lerp(Color3.new(1, 1, 1), 0.45), tint)
	elseif typeof(c) == "Color3" then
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
	emitter.ZOffset = tonumber(spec.lift) or 0
	if (tonumber(spec.glow) or 0) >= 1 then emitter.Brightness = 2 end
	if spec.streak then
		WeaponFX.AlongFlight(emitter)
		-- The painted spark is a streak already; a round one is drawn out to one.
		if not own then pcall(function() emitter.Squash = NumberSequence.new(1.6) end) end
	elseif spec.flat then
		emitter.Orientation = Enum.ParticleOrientation.VelocityPerpendicular
	elseif spec.upright then
		emitter.Orientation = Enum.ParticleOrientation.FacingCameraWorldUp
		emitter.Rotation = NumberRange.new(0)
	end
end

-- The emitters of `list` (a surface's, or one of ImpactEffects.Sets), kept
-- under `key`; made the first time.
local function setFor(key, list, folder, tint)
	local set = sets[key]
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
	local att = Instance.new("Attachment")
	att.Name = key
	att.Parent = holder
	set = { att = att, emitters = {} }
	for _, raw in ipairs(list or {}) do
		local own = raw.sheet ~= nil and WeaponFX.Painted(raw.sheet) ~= nil
		local spec = ImpactEffects.As(raw, own)
		if (tonumber(spec.count) or 4) > 0 then
			local e = Instance.new("ParticleEmitter")
			build(e, spec, own, tint)
			e.Parent = att
			table.insert(set.emitters, { emitter = e, spec = spec, scale = 1 })
		end
	end
	sets[key] = set
	return set
end

-- What is light enough for the wind to take, and how much of it (Player/Wind).
local LIGHT = { puff = 0.45, haze = 0.5, burst = 0.25, leaf = 0.8 }

-- `set` thrown at `pos` along `dir`: `count` times as many, `scale` times
-- the size, without its extras when `plain`.
local function emit(set, pos, dir, count, scale, plain)
	set.att.WorldCFrame = CFrame.lookAt(pos + dir * 0.05, pos + dir)
	for _, entry in ipairs(set.emitters) do
		if not (plain and entry.spec.extra) then
			if entry.scale ~= scale then
				entry.scale = scale
				entry.emitter.Size = sizeSequence(entry.spec, scale)
			end
			local n = (tonumber(entry.spec.count) or 4) * count
			-- A fraction left over is thrown as often as it is a fraction of one.
			n = math.floor(n) + ((math.random() < n % 1) and 1 or 0)
			if n > 0 then
				local light = LIGHT[entry.spec.sheet]
				if light then Wind.Blow(entry.emitter, pos + dir * 0.5, light) end
				entry.emitter:Emit(n)
			end
		end
	end
end

-- The extras: on, and near enough to see.
local function extras(pos)
	if Config.cl_weaponfx == false then return false end
	local cam = workspace.CurrentCamera
	return cam ~= nil and (cam.CFrame.Position - pos).Magnitude <= NEAR
end

-- Particles of `surface` at `pos`, thrown out along `normal`.
local function particles(surface, pos, normal, stats, folder)
	local count = math.clamp(tonumber(Config.cl_impactParticles) or 8, 0, 64) / 8
	local cfg = type(stats) == "table" and type(stats.impact) == "table" and stats.impact or nil
	if cfg and tonumber(cfg.particles) then count *= math.clamp(tonumber(cfg.particles), 0, 64) / 8 end
	if count <= 0 then return end
	local scale = cfg and math.clamp(tonumber(cfg.size) or 1, 0.1, 10) or 1

	local def = ImpactEffects.Surfaces[surface] or ImpactEffects.Surfaces.default
	local more = extras(pos)
	emit(setFor(surface, def.emit, folder), pos, normal, count, scale, not more)
	-- An upgraded gun's round, or a charge gun's, lands with a crackle in its
	-- own colour.
	if more then
		local tint = ImpactFX.EnergyOf(stats)
		-- (Not every pellet of a shotgun's: eight at once is a white-out.)
		if tint and ((tonumber(stats.pellets) or 1) <= 1 or math.random() < 0.4) then
			ImpactFX.Throw("energy", pos, normal, scale, tint, folder)
		end
	end
end

-- The colour a weapon crackles in where it lands, or nil: an upgraded gun's
-- (its fxColor), a charge gun's (its beam's or its flash's, else blue-white).
function ImpactFX.EnergyOf(stats)
	if type(stats) ~= "table" then return nil end
	if typeof(stats.fxColor) == "Color3" then return stats.fxColor end
	local cr, cg, cb = WeaponFX.Tint(stats)
	if cr then return Color3.fromRGB(cr, cg, cb) end
	if stats.fireMode ~= "charge" then return nil end
	for _, t in ipairs({ stats.beam or false, stats.muzzleFlash or false }) do
		if type(t) == "table" and typeof(t.color) == "Color3" then return t.color end
	end
	return Color3.fromRGB(150, 205, 255)
end

-- One of ImpactEffects.Sets at `pos`, thrown along `dir`.
function ImpactFX.Throw(name, pos, dir, scale, tint, folder)
	local list = ImpactEffects.Sets[name]
	if not list or not extras(pos) then return end
	if typeof(dir) ~= "Vector3" or dir.Magnitude < 1e-3 then dir = Vector3.yAxis end
	local key = name
	if typeof(tint) == "Color3" then
		key = ("%s %d %d %d"):format(name, tint.R * 255 + 0.5, tint.G * 255 + 0.5, tint.B * 255 + 0.5)
	end
	emit(setFor(key, list, folder or workspace:FindFirstChild("BulletFX"), tint), pos, dir.Unit, 1,
		math.clamp(tonumber(scale) or 1, 0.1, 10))
end

-- A painted hole is wider than its hole: cracks, a crater. One that would
-- hang off the edge of what was hit is drawn smaller.
local holeRay = RaycastParams.new()
holeRay.FilterType = Enum.RaycastFilterType.Exclude
local function room(cf, half, folder)
	holeRay.FilterDescendantsInstances = { folder or workspace:FindFirstChild("BulletFX") }
	local into = -cf.LookVector * 0.5
	for _, way in ipairs({ cf.RightVector, -cf.RightVector, cf.UpVector, -cf.UpVector }) do
		if not workspace:Raycast(cf.Position + way * half + cf.LookVector * 0.2, into, holeRay) then return false end
	end
	return true
end

-- The face a round met at `pos`, or nil: through clip walls and triggers, and
-- not the gun held up against it.
local function faceAt(pos, normal, folder)
	holeRay.FilterDescendantsInstances = { folder or workspace:FindFirstChild("BulletFX") or workspace.CurrentCamera, workspace.CurrentCamera }
	local from, left = pos + normal * 0.2, 0.5
	for _ = 1, 4 do
		local hit = workspace:Raycast(from, normal * -left, holeRay)
		if not hit then return nil end
		if hit.Instance.Transparency < 0.95 then return hit end
		left = left - (hit.Position - from).Magnitude - 0.01
		if left <= 0 then return nil end
		from = hit.Position - normal * 0.01
	end
	return nil
end

-- The colour it is there. A picture wrapped round a mesh hides the part's own:
-- half way to a plain grey.
local GREY = Color3.fromRGB(150, 147, 142)
local function colourOf(hit)
	local part = hit.Instance
	if part:IsA("Terrain") then
		local ok, c = pcall(part.GetMaterialColor, part, hit.Material)
		return ok and c or GREY
	end
	if (part:IsA("MeshPart") and part.TextureID ~= "") or part:FindFirstChildOfClass("SurfaceAppearance") then
		return part.Color:Lerp(GREY, 0.5)
	end
	return part.Color
end

local HOLE = "BulletHole"
local function hole(def, pos, normal, stats, folder)
	if Config.cl_bulletHoles == false or def.hole == false then return end
	local cfg = type(stats) == "table" and type(stats.impact) == "table" and stats.impact or nil
	local wanted = cfg and tonumber(cfg.holeSize)
	if wanted and wanted <= 0 then return end
	local size = math.clamp(wanted or tonumber(def.size) or 0.25, 0.02, 4)
	-- (Where a round came out, `normal` is the way it flew: lie on the face.)
	local face = faceAt(pos, normal, folder)
	if face then pos, normal = face.Position, face.Normal end
	-- Facing out of the surface (LookVector = the normal), a hair off it, and
	-- turned at random so a wall of holes is not a wall of the same hole.
	local facing = CFrame.lookAt(pos + normal * 0.015, pos + normal * 2)
	local turn, squash = math.random() * math.pi * 2, 1
	-- Its own picture: the surface's `hole`, else the one painted for it --
	-- unless cl_bulletHoleTexture has been set to something -- else that.
	local plain = Config.cl_bulletHoleTexture or OWN_HOLE
	local texture = (type(def.hole) == "string" or type(def.hole) == "number") and cleanTexture(def.hole) or nil
	if not texture and def.holeSheet and plain == OWN_HOLE then
		texture = WeaponFX.Painted(def.holeSheet)
		if texture then
			local wide = size * (tonumber(def.holeScale) or 1) * (0.72 + math.random() * 0.42)
			if room(facing, wide * 0.42, folder) then
				size, squash = wide, 0.88 + math.random() * 0.24   -- no two quite the same shape
			end
			if def.upright then turn = math.random(0, 1) * math.pi + (math.random() - 0.5) * 0.2 end
		end
	end
	local p = Instance.new("Part")
	p.Name = HOLE
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Size = Vector3.new(size * squash, size / squash, 0.02)
	p.Transparency = 1
	p.CFrame = facing * CFrame.Angles(0, 0, turn)
	p.Parent = folder or workspace
	local decal = Instance.new("Decal")
	decal.Texture = texture or plain
	-- (Not one somebody chose.)
	local ours = plain == OWN_HOLE and not (type(def.hole) == "string" or type(def.hole) == "number")
	local tint = face and ours and ImpactEffects.HoleColour(def, colourOf(face))
	if tint then decal.Color3 = tint end
	decal.Face = Enum.NormalId.Front
	decal.Parent = p
	GameClock.Debris(p, Config.cl_bulletHoleLife or 12)
end

-- A shot landing at `pos` on a surface facing `normal`, of `material`.
-- `isBody`: on a player's, an NPC's or a ragdoll's body -- blood, no hole
-- (the body moves on; the hole would hang in the air where it stood).
-- `folder`: where the pool and holes live (workspace.BulletFX).
function ImpactFX.Play(pos, normal, material, stats, isBody, folder)
	-- Its sound, whether or not the particles are on (`impact.sound = false`: whatever it
	-- hits has one of its own).
	local own = type(stats) == "table" and type(stats.impact) == "table" and stats.impact or nil
	if not (own and own.sound == false) then BulletSounds.Impact(pos, material, isBody) end
	if Config.cl_impactFX == false then return end
	if typeof(pos) ~= "Vector3" then return end
	if typeof(normal) ~= "Vector3" or normal.Magnitude < 1e-3 then normal = Vector3.yAxis end
	normal = normal.Unit
	local surface = ImpactEffects.SurfaceOf(material, isBody)
	if surface == "flesh" and (Config.cl_impactBlood == false or Config.cl_blood == false or Config.sv_blood == false) then
		surface = "default"
	end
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

-- Every bullet hole gone (Player/MapClean).
function ImpactFX.ClearHoles()
	local folder = workspace:FindFirstChild("BulletFX")
	if not folder then return end
	for _, p in ipairs(folder:GetChildren()) do
		if p.Name == HOLE then p:Destroy() end
	end
end

-- The pool gone (the folder it was in went).
function ImpactFX.Reset()
	if holder then holder:Destroy() end
	holder = nil
	table.clear(sets)
end

return ImpactFX
