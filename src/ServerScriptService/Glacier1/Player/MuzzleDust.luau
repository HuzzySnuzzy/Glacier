-- ModuleScript: Player/MuzzleDust
-- THE DUST A BIG GUN RAISES: its blast hits the ground round whoever fired
-- it, and what was lying there jumps -- a skirt of dust driven outward, grit
-- hopping off the floor, and a haze that rises and hangs for a few seconds.
-- Indoors it is shaken off the walls close by and trickles from the ceiling.
-- MuzzleFlash calls it for every shot drawn, Projectiles for a rocket.
--
-- HOW MUCH is the gun's (WeaponFX.DustOf: none for a pistol or an SMG, most
-- for a sniper rifle or a railgun), times how near the ground it was fired
-- (crouched raises more; from high up, nothing), times how dusty that ground
-- is (ImpactEffects.Dust: sand and dirt most, glass next to none). Out in the
-- rain, or over water, it is a spray instead: wet ground gives off no dust.
--
-- IT BUILDS UP and levels off. Each gun has a `level` that every shot raises
-- and that settles by itself; the higher it is the less the next shot adds,
-- so a machine gun ends up standing in haze and not in a solid wall of it.
--
-- POOLED, like ImpactFX: a few unseen parts per kind of ground, moved to the
-- spot and Emitted from. They take turns, so two shots in one frame are not
-- both thrown from the second's place.
--
-- Settings: cl_muzzledust (0 none .. 2 twice), cl_weaponfx (off: none).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players           = game:GetService("Players")

local Modules       = ReplicatedStorage:WaitForChild("GlacierModules")
local Config        = require(Modules:WaitForChild("Config"))
local GameClock     = require(Modules:WaitForChild("GameClock"))
local ImpactEffects = require(Modules:WaitForChild("ImpactEffects"))
local Water         = require(Modules:WaitForChild("Water"))
local WeaponFX      = require(Modules:WaitForChild("WeaponFX"))
local Rain          = require(script.Parent:WaitForChild("Rain"))
local Wind          = require(script.Parent:WaitForChild("Wind"))

local MuzzleDust = {}

local REACH = 10        -- studs over the ground a blast still lifts something
local WIDE = 6.5        -- studs out from under the muzzle the haze comes up
local NEAR = 130        -- studs from the camera: further off, none
local DETAIL = 60       -- ...and past this no grit, walls or ceiling
local WALL = 4.5        -- studs to a wall that is shaken
local CEILING = 8       -- studs up to a ceiling that is
local KEEP = 0.5        -- seconds a gun's surroundings are taken to be the same
local SETTLE = 0.5      -- share of a gun's level lost a second, about
local TURNS = 3         -- parts in the pool for each kind of ground
local BUDGET = 70       -- puffs a second, everyone's together

--=====================================================================
-- WHAT IS ROUND THE GUN
--=====================================================================

local params = RaycastParams.new()
params.FilterType = Enum.RaycastFilterType.Exclude
local paramsAt = -math.huge
local MOVES = { "NPCs", "Ragdolls", "WeaponDrops", "Grenades", "BulletFX" }

-- What moves about is no ground: bodies, drops, what hangs off the camera.
local function refreshParams(now)
	if now - paramsAt < 1 and now >= paramsAt then return end
	paramsAt = now
	local skip = { workspace.CurrentCamera }
	for _, name in ipairs(MOVES) do
		local folder = workspace:FindFirstChild(name)
		if folder then table.insert(skip, folder) end
	end
	for _, child in ipairs(workspace:GetChildren()) do
		if string.find(child.Name, "RawBody", 1, true) then table.insert(skip, child) end
	end
	for _, plr in ipairs(Players:GetPlayers()) do
		if plr.Character then table.insert(skip, plr.Character) end
	end
	params.FilterDescendantsInstances = skip
end

-- The first thing to be seen along `way`, through clip walls and triggers.
local function cast(from, way)
	local far, unit = way.Magnitude, way.Unit
	for _ = 1, 6 do
		local hit = workspace:Raycast(from, unit * far, params)
		if not hit then return nil end
		if hit.Instance.Transparency < 0.95 then return hit end
		far = far - (hit.Position - from).Magnitude - 0.02
		if far <= 0 then return nil end
		from = hit.Position + unit * 0.02
	end
	return nil
end

-- How far the haze may spread along `way` from `knee`: not through a wall,
-- nor out over a drop. And the wall, when there is one.
local function roomTo(knee, way, normal)
	local hit = cast(knee, way * WIDE)
	local far = hit and math.max((hit.Position - knee).Magnitude - 0.4, 0) or WIDE
	for _ = 1, 3 do
		if far < 0.6 or cast(knee + way * far, normal * -3) then break end
		far = far * 0.5
	end
	return math.max(far, 0.3), hit
end

local function survey(pos, look)
	local down = cast(pos, Vector3.new(0, -REACH, 0))
	if not down then return { high = true } end
	local n, at = down.Normal, down.Position
	local ahead = look - n * look:Dot(n)
	if ahead.Magnitude < 0.05 then
		-- Fired straight down: any way along the ground will do.
		ahead = math.abs(n.X) < 0.9 and Vector3.new(1, 0, 0) or Vector3.new(0, 0, 1)
		ahead = ahead - n * ahead:Dot(n)
	end
	ahead = ahead.Unit
	local side = ahead:Cross(n)
	local knee = at + n * 1.2

	local site = { height = (pos - at).Magnitude, walls = {} }
	local a, wallA = roomTo(knee, ahead, n)
	local b, wallB = roomTo(knee, -ahead, n)
	local c, wallC = roomTo(knee, side, n)
	local d, wallD = roomTo(knee, -side, n)
	site.cf = CFrame.fromMatrix(at + n * 0.25 + ahead * ((a - b) / 2) + side * ((c - d) / 2), side, n, -ahead)
	site.middle = at + n * 0.25
	site.size = Vector3.new(c + d, 0.4, a + b)

	local above = at + Vector3.new(0, 0.3, 0)
	if Water.Contains(above) then
		site.kind, site.wet = "water", true
		-- Off the top of it, not the bottom.
		local pool = Water.PartAt(above)
		if pool then
			local up = pool.Position.Y + pool.Size.Y / 2 - site.cf.Position.Y
			if up > 0 then
				site.cf = site.cf + Vector3.new(0, up, 0)
				site.middle = site.middle + Vector3.new(0, up, 0)
				site.height = math.max(site.height - up, 0)
			end
		end
	else
		site.kind = ImpactEffects.SurfaceOf(down.Material, false)
		if site.kind == "water" then
			site.wet = true
		elseif site.kind ~= "snow" and Rain.Over(above) > 0.15 then
			site.kind, site.wet = "wet", true
		end
	end
	if not site.wet then
		for _, hit in pairs({ wallA or false, wallB or false, wallC or false, wallD or false }) do
			if hit and (hit.Position - knee).Magnitude <= WALL then table.insert(site.walls, hit) end
		end
		site.ceiling = cast(pos, Vector3.new(0, CEILING, 0))
	end
	return site
end

--=====================================================================
-- THE POOL
--=====================================================================

local holder = nil      -- the folder they are in
local pool = {}         -- [kind of ground] = { turn, rigs }

local function keys(...)
	local list = {}
	for i, k in ipairs({ ... }) do list[i] = NumberSequenceKeypoint.new(k[1], k[2], k[3] or 0) end
	return NumberSequence.new(list)
end

local function emitter(parent, name, sheet, color)
	local e = Instance.new("ParticleEmitter")
	e.Name = name
	e.Rate = 0
	e.Color = ColorSequence.new(color)
	e.EmissionDirection = Enum.NormalId.Top
	e.Rotation = NumberRange.new(0, 360)
	e.LightEmission = 0
	e.LightInfluence = 1       -- lit by the place, and by the flash
	e.LockedToPart = false
	local own = WeaponFX.Dress(e, sheet)
	e.Parent = parent
	return e, own
end

local function newRig(kind)
	local def = ImpactEffects.Dust[kind] or ImpactEffects.Dust.default
	local wet = def.wet == true
	local p = Instance.new("Part")
	p.Name = "MuzzleDust"
	p.Anchored = true
	p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = false, false, false, false
	p.Transparency = 1
	p.Size = Vector3.new(1, 0.4, 1)
	-- (The haze and the grit come up all over it; the skirt runs out from here.)
	local middle = Instance.new("Attachment")
	middle.Name = "Middle"
	middle.Parent = p

	-- THE HAZE: thrown up, then hanging; wide and see-through, one bank of it
	-- run into the next, and a while in going.
	local haze, own = emitter(p, "Haze", "haze", def.color)
	haze.Lifetime = wet and NumberRange.new(0.9, 1.8) or NumberRange.new(2.6, 5)
	haze.Speed = wet and NumberRange.new(3, 9) or NumberRange.new(2, 8)
	haze.SpreadAngle = Vector2.new(48, 48)
	haze.Acceleration = Vector3.new(0, wet and -5 or 0.2, 0)
	haze.Drag = 1.5
	haze.RotSpeed = NumberRange.new(-12, 12)
	haze.Size = keys({ 0, own and 2.6 or 1.8, 0.5 }, { 0.2, own and 6.5 or 4.6, 1.2 }, { 1, own and 10 or 7, 1.8 })
	local clear = own and 0.83 or 0.91     -- thin: a shot's worth is barely there, a burst's a haze
	haze.Transparency = keys({ 0, 1 }, { 0.08, clear }, { 0.5, clear + 0.06 }, { 1, 1 })

	-- THE SKIRT: driven out along the ground, and stopped by the air.
	local skirt, kicked = emitter(middle, "Skirt", "haze", def.color)
	skirt.Lifetime = NumberRange.new(0.5, 1.1)
	skirt.Speed = NumberRange.new(7, 17)
	skirt.SpreadAngle = Vector2.new(84, 84)
	skirt.Acceleration = Vector3.new(0, wet and -9 or -3, 0)
	skirt.Drag = 5
	skirt.RotSpeed = NumberRange.new(-20, 20)
	skirt.Size = kicked and NumberSequence.new(0.9, 4.2) or NumberSequence.new(0.6, 2.8)
	skirt.Transparency = kicked and NumberSequence.new(0.66, 1) or NumberSequence.new(0.8, 1)

	-- THE GRIT: whatever was lying there, jumping (drops, off wet ground).
	local grit = emitter(p, "Grit", wet and "spark" or "chip", def.grit or def.color)
	grit.Lifetime = NumberRange.new(0.3, 0.6)
	grit.Speed = NumberRange.new(4, 12)
	grit.SpreadAngle = Vector2.new(24, 24)
	grit.Acceleration = Vector3.new(0, -42, 0)
	grit.RotSpeed = NumberRange.new(-500, 500)
	grit.Size = NumberSequence.new(0.09, 0.07)
	grit.Transparency = wet and NumberSequence.new(0.35, 0.8) or NumberSequence.new(0, 0.2)

	p.Parent = holder
	return { part = p, middle = middle, haze = haze, skirt = skirt, grit = grit }
end

local function rigFor(kind)
	if not (holder and holder.Parent) then
		holder = Instance.new("Folder")
		holder.Name = "MuzzleDust"
		holder.Parent = workspace:FindFirstChild("BulletFX") or workspace
		table.clear(pool)
	end
	local set = pool[kind]
	if not set then
		set = { turn = 0, rigs = {} }
		pool[kind] = set
	end
	set.turn = set.turn % TURNS + 1
	if not set.rigs[set.turn] then set.rigs[set.turn] = newRig(kind) end
	return set.rigs[set.turn]
end

local spent, spentAt = 0, 0

-- `n` of them: a fraction left over is one more as often as it is one.
local function throw(e, n)
	n = math.floor(n) + ((math.random() < n % 1) and 1 or 0)
	if n > 0 then e:Emit(n) end
	return n
end

local function kick(kind, cf, size, middle, haze, skirt, grit)
	local rig = rigFor(kind)
	rig.part.Size = size
	rig.part.CFrame = cf
	rig.middle.WorldPosition = middle
	Wind.Blow(rig.haze, middle, 0.6)
	Wind.Blow(rig.skirt, middle, 0.3)
	spent = spent + throw(rig.haze, haze) + throw(rig.skirt, skirt)
	throw(rig.grit, grit)
end

-- Off a wall or a ceiling at `hit`: `size` studs of it.
local function shake(hit, size, much, haze, skirt, grit)
	local kind = ImpactEffects.SurfaceOf(hit.Material, false)
	much = much * (ImpactEffects.Dust[kind] or ImpactEffects.Dust.default).much
	if much < 0.05 then return end
	local n = hit.Normal
	local side = (math.abs(n.Y) < 0.9 and Vector3.yAxis or Vector3.new(1, 0, 0)):Cross(n).Unit
	local at = hit.Position + n * 0.25
	kick(kind, CFrame.fromMatrix(at, side, n, side:Cross(n)), Vector3.new(size, 0.2, size), at, haze * much, skirt * much, grit * much)
end

--=====================================================================
-- A SHOT
--=====================================================================

local guns = setmetatable({}, { __mode = "k" })   -- [gun] = { level, at, site, siteAt, pos }

-- `gun` (whatever stands for it) fired from `pos` along `look`. `power`: how
-- much it raises (WeaponFX.DustOf). `share`: of that, how much to draw.
function MuzzleDust.Shot(gun, pos, look, power, share)
	power = tonumber(power) or 0
	local much = math.clamp(tonumber(Config.cl_muzzledust) or 1, 0, 2) * (share or 1)
	if power <= 0 or much <= 0 or Config.cl_weaponfx == false then return end
	local cam = workspace.CurrentCamera
	if not cam then return end
	local away = (cam.CFrame.Position - pos).Magnitude
	if away > NEAR then return end

	local now = GameClock.Now()
	spent = math.max(spent - math.max(now - spentAt, 0) * BUDGET, 0)
	spentAt = now
	if spent > BUDGET * 1.3 then return end

	local g = guns[gun]
	if not g then
		g = { level = 0, at = now }
		guns[gun] = g
	end
	if not g.site or now - g.siteAt > KEEP or now < g.siteAt or (g.pos - pos).Magnitude > 1.5 then
		refreshParams(now)
		g.site, g.siteAt, g.pos = survey(pos, look), now, pos
	end
	local site = g.site
	if site.high then return end

	g.level = g.level * math.exp(-SETTLE * math.max(now - g.at, 0))
	g.at = now
	-- A small gun levels off sooner, and lower.
	local fresh = math.max(1 - g.level / math.clamp(power * 1.5, 0.2, 1), 0)
	g.level = g.level + math.min(power, 1.5) * 0.3 * fresh

	-- Nearer the ground, and pointed at it, is more.
	local near = math.clamp((REACH - site.height) / 6.5, 0, 1) * (1 - 0.4 * look.Y)
	local ground = ImpactEffects.Dust[site.kind] or ImpactEffects.Dust.default
	local k = power * near * fresh * much
	local floor = k * ground.much
	if floor > 0.02 then
		kick(site.kind, site.cf, site.size, site.middle, 9 * floor, 5 * floor, away <= DETAIL and 9 * floor or 0)
	end
	if power < 0.5 or away > DETAIL then return end
	for _, hit in ipairs(site.walls) do shake(hit, 3, k, 1, 1.5, 2) end
	if site.ceiling then shake(site.ceiling, 6, k, 3, 0, 7) end
end

return MuzzleDust
