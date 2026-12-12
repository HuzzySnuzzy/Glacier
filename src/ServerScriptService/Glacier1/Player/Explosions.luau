-- ModuleScript: Player/Explosions
-- WHAT AN EXPLOSION LOOKS, SOUNDS AND FEELS LIKE on this screen, for every
-- one the server sets off (Glacier1.Explosions -> the ExplosionFX remote):
--
--   FIREBALL   the 8x8 flipbook (FLIPBOOK), played once through, with a
--              second, smaller one turned the other way for depth
--   FLASH      a warm light that lights the room for a moment, casting
--              shadows (medium and large)
--   DEBRIS     sparks and bits thrown out and falling, and smoke rising
--              and spreading after
--   SCORCH     a blast mark (one of SCORCH, turned at random) on the
--              surface it went off against, fading after a while
--              (cl_explosion_scorch)
--   SHAKE      the view shaken by how near it was (cl_explosion_shake)
--   SOUND      its grade's sound key (explosion_small / explosion /
--              explosion_large, or the one the server named), through the
--              sound engine: late by the distance, muffled through walls,
--              distant far off (Player/Sounds, Player/SoundSpace)
--   DEAFENED   close by, everything you hear is muffled for a few seconds
--              and comes back (Sounds.Deafen; cl_explosion_deafen)
--
-- Everything is in the BulletFX folder, so it slows with host_timescale
-- (TimeScaleFX), and is cleaned up after.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")
local Players = game:GetService("Players")

local Config = require(ReplicatedStorage:WaitForChild("Config"))
local GameClock = require(ReplicatedStorage:WaitForChild("GameClock"))
local SoundKeys = require(ReplicatedStorage:WaitForChild("SoundKeys"))
local Sounds = require(script.Parent:WaitForChild("Sounds"))

local Explosions = {}

local FLIPBOOK = "rbxassetid://9180053225"   -- 8x8 fireball, played once
local SCORCH = { "rbxassetid://4798385858", "rbxassetid://272673730", "rbxassetid://272673660" }
local SPARK = "rbxasset://textures/particles/sparkles_main.dds"
local SMOKE = "rbxasset://textures/particles/smoke_main.dds"

local LOOK = {
	small  = { fire = 9,  light = 10, lightRange = 26, shadows = false, sparks = 10, smoke = 4,  scorch = 5,  shake = 0.5, sound = "explosion_small" },
	medium = { fire = 16, light = 14, lightRange = 44, shadows = true,  sparks = 18, smoke = 7,  scorch = 8,  shake = 0.9, sound = "explosion" },
	large  = { fire = 26, light = 18, lightRange = 70, shadows = true,  sparks = 30, smoke = 11, scorch = 13, shake = 1.5, sound = "explosion_large" },
}

local MAX_SCORCH = 32        -- marks kept at once; the oldest goes first
local SCORCH_LIFE = 30       -- seconds before a mark starts to fade
local SHAKE_TIME = 0.9       -- seconds a shake lasts
local VISIBLE_FROM = 3000    -- studs: further off, heard and not drawn

local scorches = {}          -- { part, born }
local shakeAmp, shakeUntil = 0, 0

local function folder()
	local fx = Workspace:FindFirstChild("BulletFX")
	if not fx then
		fx = Instance.new("Folder")
		fx.Name = "BulletFX"
		fx.Parent = Workspace
	end
	return fx
end

local function anchorPart(at, size)
	local p = Instance.new("Part")
	p.Name = "Explosion"
	p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
	p.Transparency = 1
	p.Size = Vector3.one * (size or 0.2)
	p.CFrame = CFrame.new(at)
	pcall(function() p.AudioCanCollide = false end)
	return p
end

local function emitter(parent, props)
	local e = Instance.new("ParticleEmitter")
	e.Enabled = false
	e.Rate = 0
	for k, v in pairs(props) do pcall(function() e[k] = v end) end
	e.Parent = parent
	return e
end

local function fireball(host, look, scale)
	local size = look.fire * scale
	local main = emitter(host, {
		Texture = FLIPBOOK,
		FlipbookLayout = Enum.ParticleFlipbookLayout.Grid8x8,
		FlipbookMode = Enum.ParticleFlipbookMode.OneShot,
		Lifetime = NumberRange.new(1.0, 1.15),
		Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, size * 0.75),
			NumberSequenceKeypoint.new(1, size * 1.1),
		}),
		Speed = NumberRange.new(0),
		Rotation = NumberRange.new(0, 360),
		LightEmission = 0.35,
		LightInfluence = 0,
		Brightness = 2,
		ZOffset = 1,
	})
	main:Emit(1)
	-- A second, smaller and turned, a touch later: a fireball with depth.
	local second = main:Clone()
	second.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, size * 0.5),
		NumberSequenceKeypoint.new(1, size * 0.85),
	})
	second.ZOffset = 1.5
	second.Parent = host
	task.delay(0.05, function() if second.Parent then second:Emit(1) end end)
end

local function debris(host, look, scale)
	local sparks = emitter(host, {
		Texture = SPARK,
		Color = ColorSequence.new(Color3.fromRGB(255, 200, 120), Color3.fromRGB(255, 120, 40)),
		Lifetime = NumberRange.new(0.5, 1.3),
		Speed = NumberRange.new(30 * scale, 70 * scale),
		SpreadAngle = Vector2.new(180, 180),
		Acceleration = Vector3.new(0, -70, 0),
		Drag = 1.5,
		Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.35),
			NumberSequenceKeypoint.new(1, 0.05),
		}),
		LightEmission = 1,
		LightInfluence = 0,
	})
	sparks:Emit(look.sparks)

	local smoke = emitter(host, {
		Texture = SMOKE,
		Color = ColorSequence.new(Color3.fromRGB(70, 66, 62), Color3.fromRGB(120, 116, 112)),
		Lifetime = NumberRange.new(2.5, 4.5),
		Speed = NumberRange.new(3 * scale, 9 * scale),
		SpreadAngle = Vector2.new(70, 70),
		EmissionDirection = Enum.NormalId.Top,
		Acceleration = Vector3.new(0, 2.5, 0),
		Drag = 0.8,
		Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, look.fire * scale * 0.35),
			NumberSequenceKeypoint.new(1, look.fire * scale * 0.9),
		}),
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.35),
			NumberSequenceKeypoint.new(0.6, 0.6),
			NumberSequenceKeypoint.new(1, 1),
		}),
		Rotation = NumberRange.new(0, 360),
		RotSpeed = NumberRange.new(-20, 20),
		LightInfluence = 1,
	})
	task.delay(0.12, function() if smoke.Parent then smoke:Emit(look.smoke) end end)
end

local function flash(host, look)
	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(255, 170, 90)
	light.Brightness = look.light
	light.Range = look.lightRange
	light.Shadows = look.shadows
	light.Parent = host
	local t0 = GameClock.Now()
	local life = 0.45
	task.spawn(function()
		while light.Parent do
			local t = (GameClock.Now() - t0) / life
			if t >= 1 then break end
			light.Brightness = look.light * (1 - t) * (1 - t)
			task.wait()
		end
		light:Destroy()
	end)
end

-- A blast mark on what it went off against: the surface along -normal, or
-- the ground under it.
local function scorch(at, normal, look, radius)
	if Config.cl_explosion_scorch == false then return end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local ignore = { folder() }
	for _, name in ipairs({ "NPCs", "Ragdolls", "WeaponDrops", "Grenades", "Projectiles", "Ballistics" }) do
		local f = Workspace:FindFirstChild(name)
		if f then table.insert(ignore, f) end
	end
	for _, plr in ipairs(Players:GetPlayers()) do
		local body = Workspace:FindFirstChild(plr.UserId .. "RawBody")
		if body then table.insert(ignore, body) end
	end
	params.FilterDescendantsInstances = ignore
	pcall(function() params.RespectCanCollide = true end)

	local dirs = {}
	if normal then table.insert(dirs, -normal) end
	table.insert(dirs, -Vector3.yAxis)
	local hit
	for _, d in ipairs(dirs) do
		local from = at - d * 1.5
		hit = Workspace:Raycast(from, d * math.max(radius * 0.6, 4), params)
		if hit then break end
	end
	if not hit then return end

	local n = hit.Normal
	local size = look.scorch * (0.8 + math.random() * 0.4)
	local mark = Instance.new("Part")
	mark.Name = "Scorch"
	mark.Anchored, mark.CanCollide, mark.CanQuery, mark.CanTouch, mark.CastShadow = true, false, false, false, false
	mark.Transparency = 1
	mark.Size = Vector3.new(size, size, 0.05)
	local pos = hit.Position + n * 0.03
	mark.CFrame = CFrame.lookAt(pos, pos + n) * CFrame.Angles(0, 0, math.random() * math.pi * 2)
	pcall(function() mark.AudioCanCollide = false end)
	local decal = Instance.new("Decal")
	decal.Texture = SCORCH[math.random(1, #SCORCH)]
	decal.Face = Enum.NormalId.Front
	decal.Transparency = 0.05
	decal.Parent = mark
	mark.Parent = folder()

	table.insert(scorches, { part = mark, decal = decal, born = GameClock.Now() })
	while #scorches > MAX_SCORCH do
		local old = table.remove(scorches, 1)
		if old.part then old.part:Destroy() end
	end
end

-- The view shaken by how near (Visuals adds ViewOffset to the camera).
function Explosions.ViewOffset()
	local left = shakeUntil - os.clock()
	if left <= 0 or shakeAmp <= 1e-3 then return Vector2.zero end
	local amp = shakeAmp * (left / SHAKE_TIME) ^ 1.5
	local t = os.clock() * 24
	return Vector2.new(math.noise(t, 11.3) * amp, math.noise(t, 19.1) * amp)
end

function Explosions.Play(data)
	if type(data) ~= "table" or typeof(data.at) ~= "Vector3" then return end
	local at = data.at
	local look = LOOK[data.grade] or LOOK.medium
	local radius = tonumber(data.radius) or 20
	local normal = typeof(data.normal) == "Vector3" and data.normal or nil
	local cam = Workspace.CurrentCamera
	local ear = cam and cam.CFrame.Position
	local distance = ear and (ear - at).Magnitude or 0

	-- THE BANG, through the sound engine (late by the distance, through
	-- walls, distant far off).
	local key = (type(data.sound) == "string" and SoundKeys.Defs[data.sound]) and data.sound or look.sound
	local def = SoundKeys.Defs[key]
	local pitch = (def and tonumber(def.pitch) or 1) * (0.94 + math.random() * 0.12)
	Sounds.PlayAt(key, at, pitch)

	if distance <= VISIBLE_FROM then
		-- Bigger for a bigger blast than its grade's own.
		local base = ({ small = 10, medium = 20, large = 32 })[data.grade] or 20
		local scale = math.clamp(radius / base, 0.6, 1.8)
		local host = anchorPart(normal and (at + normal * 0.6) or at)
		host.Parent = folder()
		fireball(host, look, scale)
		debris(host, look, scale)
		flash(host, look)
		GameClock.Debris(host, 6)
		scorch(at, normal, look, radius)
	end

	-- FELT: the view shaken, and close by, deafened for a moment.
	local strength = math.clamp(1 - distance / (radius * 4), 0, 1)
	if strength > 0 then
		local amp = look.shake * strength * math.clamp(tonumber(Config.cl_explosion_shake) or 1, 0, 2)
		if amp > shakeAmp * math.max(shakeUntil - os.clock(), 0) / SHAKE_TIME then
			shakeAmp = amp
			shakeUntil = os.clock() + SHAKE_TIME
		end
	end
	local near = math.clamp(1 - distance / (radius * 1.6), 0, 1)
	if near > 0 and Config.cl_explosion_deafen ~= false and Sounds.Deafen then
		-- After the bang itself has started: it rings, then comes back.
		task.delay(0.12, function() Sounds.Deafen(1.5 + 3 * near, near) end)
	end
end

-- Old marks fade and go.
function Explosions.Update()
	if #scorches == 0 then return end
	local now = GameClock.Now()
	for i = #scorches, 1, -1 do
		local s = scorches[i]
		local age = now - s.born
		if not s.part.Parent then
			table.remove(scorches, i)
		elseif age > SCORCH_LIFE then
			local t = (age - SCORCH_LIFE) / 5
			if t >= 1 then
				s.part:Destroy()
				table.remove(scorches, i)
			else
				s.decal.Transparency = 0.05 + 0.95 * t
			end
		end
	end
end

function Explosions.Init()
	task.spawn(function()
		local remote = ReplicatedStorage:WaitForChild("ExplosionFX", 60)
		if not remote then
			warn("[Explosions] ExplosionFX remote missing -- explosions will not show")
			return
		end
		remote.OnClientEvent:Connect(function(data)
			local ok, err = pcall(Explosions.Play, data)
			if not ok then warn("[Explosions] " .. tostring(err)) end
		end)
	end)
end

return Explosions
