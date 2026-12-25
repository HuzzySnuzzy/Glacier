-- ModuleScript: Player/Projectiles
-- Draws things that fly: a rogue's thrown knives, a healer's bolts, anything
-- with `projectile = { ... }` in its weapon module (WeaponServer flies the
-- real one and decides what it hits).
--
-- YOUR OWN leaves the muzzle the moment you fire (Predict) and flies here on
-- the same speed and gravity the server uses; when the server says where it
-- stopped, it stops there. EVERYONE ELSE'S starts when the server's
-- ProjectileFX launch arrives and ends at its stop.
--
-- How it looks, from the weapon's projectile table:
--   color   Color3 (pale yellow; a heal bolt green)
--   size    studs across (radius * 2, at least 0.3)
--   light   true: a small glow (heal bolts glow anyway)
--   model   "self": a copy of the weapon's own model, spinning end over end;
--           or the name of a Model or part at the ReplicatedStorage root (a
--           pack's Assets), flying nose first (spin = true to tumble it).
--           Either is turned by its long side, or its ForwardAxis
--           attribute (ReplicatedStorage.GlacierModules.ModelAxis; Dev Tools' Bullets tab).
--
-- A ROCKET (launchSpeed below speed: ReplicatedStorage.GlacierModules.ProjectileMotor)
-- leaves slowly, and when its motor lights a flame and a smoke trail start
-- from its tail (exhaust = false: none) and it drives up to speed. As it is
-- fired, fire and smoke blow out of the back of the launcher.

local Players           = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Content = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("Content"))   -- GlacierAssets / GlacierContent
local RunService        = game:GetService("RunService")

local Config = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("Config"))
local GameClock = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("GameClock"))
local WeaponRegistry = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("WeaponRegistry"))
local ModelAxis = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("ModelAxis"))
local ProjectileMotor = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("ProjectileMotor"))
local BulletPath = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("BulletPath"))
local WeaponFX = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("WeaponFX"))
local ImpactFX = require(script.Parent:WaitForChild("ImpactFX"))
local MuzzleDust = require(script.Parent:WaitForChild("MuzzleDust"))
local Wind = require(script.Parent:WaitForChild("Wind"))

local plr = Players.LocalPlayer

local Projectiles = {}

local folder = nil
local live = {}        -- each { part, pos, vel, gravity, age, life, spin, id, shotId, own, stopAt }
local byId = {}        -- server id -> entry
local ownByShot = {}   -- shotId -> entry (yours, before the server names it)

local function getFolder()
	if folder and folder.Parent then return folder end
	folder = Instance.new("Folder")
	folder.Name = "Projectiles"
	folder.Parent = workspace
	return folder
end

local function settingsOf(stats)
	local cfg = type(stats) == "table" and stats.projectile
	return type(cfg) == "table" and cfg or {}
end

local function modelOf(stats)
	local name = type(stats) == "table" and stats.name
	if not name then return nil end
	local ok, model = pcall(WeaponRegistry.Model, name)
	if ok and typeof(model) == "Instance" then return model end
	return nil
end

-- The thing that flies: a glowing ball, or the weapon's own model.
local function makeVisual(stats)
	local cfg = settingsOf(stats)
	local heal = (tonumber(cfg.heal) or 0) > 0
	local color = typeof(cfg.color) == "Color3" and cfg.color
		or (heal and Color3.fromRGB(110, 235, 130) or Color3.fromRGB(255, 235, 170))

	if type(cfg.model) == "string" and cfg.model ~= "" then
		local source
		if cfg.model == "self" then
			source = modelOf(stats)
		else
			source = Content.Find(cfg.model)
			if source and not (source:IsA("Model") or source:IsA("BasePart")) then source = nil end
		end
		if source then
			-- Nose first along its flight (its long side, or ForwardAxis).
			local fix = ModelAxis.Fix(source, -Vector3.zAxis)
			local copy = source:Clone()
			for _, d in ipairs(copy:GetDescendants()) do
				if d:IsA("BasePart") then
					d.Anchored = true
					d.CanCollide = false
					d.CanQuery = false
					d.CanTouch = false
					d.CastShadow = false
				elseif d:IsA("Script") or d:IsA("LocalScript") or d:IsA("Sound") then
					d:Destroy()
				end
			end
			if copy:IsA("Model") and not copy.PrimaryPart then
				ModelAxis.SetPrimary(copy, copy:FindFirstChildWhichIsA("BasePart", true))
			end
			if not copy:IsA("Model") or copy.PrimaryPart then
				copy.Parent = getFolder()
				return copy, fix
			end
			copy:Destroy()
		end
	end

	local size = math.max((tonumber(cfg.size) or (tonumber(cfg.radius) or 0.25) * 2), 0.3)
	local ball = Instance.new("Part")
	ball.Name = "Projectile"
	ball.Shape = Enum.PartType.Ball
	ball.Size = Vector3.one * size
	ball.Material = Enum.Material.Neon
	ball.Color = color
	ball.Anchored = true
	ball.CanCollide = false
	ball.CanQuery = false
	ball.CanTouch = false
	ball.CastShadow = false
	if heal or cfg.light == true then
		local light = Instance.new("PointLight")
		light.Color = color
		light.Range = 8
		light.Brightness = 1.5
		light.Parent = ball
	end
	local trail = Instance.new("Trail")
	local a0, a1 = Instance.new("Attachment"), Instance.new("Attachment")
	a0.Position = Vector3.new(0, size * 0.3, 0)
	a1.Position = Vector3.new(0, -size * 0.3, 0)
	a0.Parent, a1.Parent = ball, ball
	trail.Attachment0, trail.Attachment1 = a0, a1
	trail.Lifetime = 0.15
	trail.Color = ColorSequence.new(color)
	trail.Transparency = NumberSequence.new(0.3, 1)
	trail.LightEmission = 1
	trail.FaceCamera = true
	trail.Parent = ball
	ball.Parent = getFolder()
	return ball
end

-- The motor's flame and smoke, from a point behind the round.
local SMOKE = "rbxasset://textures/particles/smoke_main.dds"
local FIRE = "rbxasset://textures/particles/fire_main.dds"

local function lightMotor(entry)
	local cfg = entry.cfg or {}
	if cfg.exhaust == false then return end
	local p = Instance.new("Part")
	p.Name = "Exhaust"
	p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
	p.Transparency = 1
	p.Size = Vector3.one * 0.2
	pcall(function() p.AudioCanCollide = false end)
	local att = Instance.new("Attachment")
	att.Parent = p
	local flame = Instance.new("ParticleEmitter")
	flame.Name = "Flame"
	flame.Texture = FIRE
	flame.Color = ColorSequence.new(Color3.fromRGB(255, 230, 160), Color3.fromRGB(255, 110, 30))
	flame.LightEmission = 1
	flame.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.9), NumberSequenceKeypoint.new(1, 0.1) })
	flame.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.1), NumberSequenceKeypoint.new(1, 1) })
	flame.Lifetime = NumberRange.new(0.06, 0.12)
	flame.Rate = 120
	flame.Speed = NumberRange.new(2, 4)
	flame.LockedToPart = true
	if WeaponFX.Dress(flame, "jet") then
		-- Tongues of flame laid along the way it came.
		WeaponFX.AlongFlight(flame)
		flame.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 2.6, 0.5), NumberSequenceKeypoint.new(1, 1.5, 0.3) })
		flame.Transparency = NumberSequence.new(0, 0.7)
		flame.Brightness = 2.4
		flame.LightInfluence = 0
		flame.Speed = NumberRange.new(6, 9)
		flame.Rate = 70
	end
	flame.Parent = att
	local smoke = Instance.new("ParticleEmitter")
	smoke.Name = "Smoke"
	smoke.Texture = SMOKE
	smoke.Color = ColorSequence.new(Color3.fromRGB(205, 205, 205), Color3.fromRGB(150, 150, 150))
	smoke.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.6), NumberSequenceKeypoint.new(1, 3.2) })
	smoke.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.35), NumberSequenceKeypoint.new(1, 1) })
	smoke.Lifetime = NumberRange.new(1.6, 2.6)
	smoke.Rate = 70
	smoke.Speed = NumberRange.new(0.5, 1.5)
	smoke.SpreadAngle = Vector2.new(12, 12)
	smoke.Drag = 1.5
	smoke.Acceleration = Vector3.new(0, 1.2, 0)
	smoke.RotSpeed = NumberRange.new(-40, 40)
	smoke.Rotation = NumberRange.new(0, 360)
	if WeaponFX.Dress(smoke, "puff") then
		smoke.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1.3, 0.3), NumberSequenceKeypoint.new(1, 4.2, 0.8) })
		smoke.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.15), NumberSequenceKeypoint.new(1, 0.6) })
		smoke.Lifetime = NumberRange.new(1.4, 2.8)
		smoke.Rate = 55
	end
	smoke.Parent = att
	entry.smoke = smoke
	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(255, 160, 80)
	light.Range = 10
	light.Brightness = 2.5
	light.Parent = p
	p.Parent = getFolder()
	entry.exhaust = p
end

local function placeExhaust(entry, look)
	local p = entry.exhaust
	if not p then return end
	local back = math.max((entry.length or 1) * 0.5, 0.3)
	local at = entry.pos - look * back
	-- The flame faces back down the way it came.
	p.CFrame = CFrame.lookAt(at, at - look) * CFrame.Angles(math.rad(-90), 0, 0)
	if entry.smoke then Wind.Blow(entry.smoke, at, 0.5) end
end

local function place(entry)
	local inst = entry.part
	if not inst or not inst.Parent then return end
	local look = entry.vel.Magnitude > 1e-3 and entry.vel.Unit or Vector3.zAxis
	placeExhaust(entry, look)
	local cf = CFrame.lookAt(entry.pos, entry.pos + look)
	if entry.spin then
		cf = cf * CFrame.Angles(-entry.age * 18, 0, 0)
	end
	cf = cf * (entry.fix or CFrame.identity)
	if inst:IsA("Model") then
		inst:PivotTo(cf)
	else
		inst.CFrame = cf
	end
end

local function remove(entry)
	for i, e in ipairs(live) do
		if e == entry then
			table.remove(live, i)
			break
		end
	end
	if entry.id then byId[entry.id] = nil end
	if entry.shotId and ownByShot[entry.shotId] == entry then ownByShot[entry.shotId] = nil end
	-- Its smoke hangs where it flew, and fades.
	if entry.exhaust then
		for _, e in ipairs(entry.exhaust:GetDescendants()) do
			if e:IsA("ParticleEmitter") then e.Enabled = false end
			if e:IsA("PointLight") then e.Enabled = false end
		end
		GameClock.Debris(entry.exhaust, 3)
		entry.exhaust = nil
	end
	local inst = entry.part
	if inst then
		-- Let a trail finish rather than vanish.
		local trail = inst:FindFirstChildOfClass("Trail")
		if trail then
			if inst:IsA("BasePart") then inst.Transparency = 1 end
			local light = inst:FindFirstChildOfClass("PointLight")
			if light then light.Enabled = false end
			GameClock.Debris(inst, trail.Lifetime + 0.05)
		else
			inst:Destroy()
		end
	end
end

local function start(stats, origin, velocity, opts)
	local cfg = settingsOf(stats)
	local visual, fix = makeVisual(stats)
	local length = 1
	if visual then
		local size = visual:IsA("Model") and visual:GetExtentsSize() or visual.Size
		length = math.max(size.X, size.Y, size.Z)
	end
	local entry = {
		part = visual,
		fix = fix,
		cfg = cfg,
		length = length,
		motor = ProjectileMotor.Of(cfg),
		pos = origin,
		vel = velocity,
		gravity = tonumber(cfg.gravity) or 0.5,
		age = 0,
		life = (tonumber(cfg.life) or 3) + 0.5,
		spin = (cfg.model == "self" and cfg.spin ~= false) or cfg.spin == true,
		own = opts.own == true,
		shotId = opts.shotId,
		params = opts.params,
	}
	table.insert(live, entry)
	place(entry)
	-- A ROCKET'S BACKBLAST, behind whoever fired it, and the dust it raises.
	if entry.motor and cfg.exhaust ~= false and velocity.Magnitude > 1e-3 then
		local look = velocity.Unit
		ImpactFX.Throw("backblast", origin - look * 4, -look, 1)
		MuzzleDust.Shot(entry, origin - look * 4, -look, WeaponFX.DustOf(stats, 1.3), opts.own and 0.8 or 1)
	end
	return entry
end

-- YOUR OWN: from your muzzle, now. `params` (optional) is the raycast
-- filter Bullets built for your shot, so it stops on the first wall here too.
function Projectiles.Predict(stats, origin, direction, shotId, params)
	if typeof(origin) ~= "Vector3" or typeof(direction) ~= "Vector3" or direction.Magnitude < 1e-6 then return end
	local cfg = settingsOf(stats)
	local entry = start(stats, origin, direction.Unit * ProjectileMotor.LaunchSpeed(cfg), {
		own = true, shotId = shotId, params = params,
	})
	if shotId ~= nil then ownByShot[shotId] = entry end
end

local function onFX(packet)
	if type(packet) ~= "table" then return end
	if packet.stop ~= nil then
		local entry = byId[packet.id]
		if entry then
			if typeof(packet.stop) == "Vector3" then
				entry.pos = packet.stop
				place(entry)
			end
			remove(entry)
		end
		return
	end
	if typeof(packet.origin) ~= "Vector3" or typeof(packet.velocity) ~= "Vector3" then return end
	if packet.shooter == plr then
		local entry = packet.shotId ~= nil and ownByShot[packet.shotId]
		if entry then
			ownByShot[packet.shotId] = nil
			entry.id = packet.id
			byId[packet.id] = entry
			return
		end
	end
	local stats = nil
	if packet.weapon then
		local ok, s = pcall(WeaponRegistry.Stats, packet.weapon)
		if ok then stats = s end
	end
	local entry = start(stats or {}, packet.origin, packet.velocity, {})
	entry.id = packet.id
	byId[packet.id] = entry
end

local function advance(entry, dt, g)
	local vel = entry.vel - Vector3.new(0, g * entry.gravity * dt, 0)
	if entry.motor then
		local before = entry.age - dt
		vel = ProjectileMotor.Push(entry.motor, vel, before, dt)
		if not entry.exhaust and not entry.lit and ProjectileMotor.Lit(entry.motor, entry.age) then
			entry.lit = true
			lightMotor(entry)
		end
	end
	local move = (entry.vel + vel) * 0.5 * dt
	entry.vel = vel
	-- Yours stops on the first wall here; the server's word ends it anyway.
	if entry.own and entry.params and move.Magnitude > 1e-4 then
		-- (Through player clips and Zombies windows, as the server's does.)
		local hit = BulletPath.CastPastClips(entry.pos, move, entry.params)
		if hit then
			entry.pos = hit.Position
			entry.frozen = true
			place(entry)
			return
		end
	end
	entry.pos += move
	place(entry)
end

local function step(realDt)
	if #live == 0 then return end
	local dt = GameClock.Delta(realDt)
	local g = tonumber(Config.sv_gravity) or 72.7
	for i = #live, 1, -1 do
		local entry = live[i]
		entry.age += dt
		if not entry.frozen then advance(entry, dt, g) end
		if entry.age > entry.life then remove(entry) end
	end
end

local started = false
function Projectiles.Init()
	if started then return end
	started = true
	RunService.RenderStepped:Connect(step)
	task.spawn(function()
		local remote = (ReplicatedStorage:FindFirstChild("GlacierRemotes") or ReplicatedStorage):WaitForChild("ProjectileFX", 30)
		if remote then remote.OnClientEvent:Connect(onFX) end
	end)
end

Projectiles.Init()

return Projectiles
