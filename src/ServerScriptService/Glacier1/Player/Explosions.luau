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
--   SCORCH     a blast mark (one of SCORCH) on EVERY surface the blast
--              reaches, each sized by how close the blast was to it and
--              cropped to its face (Player/SurfaceMark); the one it went
--              off against WRAPS -- across the floor beside a wall, over
--              the edge of a ledge -- as one unbroken mark. Fading after a while
--              (cl_explosion_scorch). A SCORCH id that will not load is
--              left out (said once in the output).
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
local ContentProvider = game:GetService("ContentProvider")

local Config = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("Config"))
local GameClock = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("GameClock"))
local SoundKeys = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("SoundKeys"))
local Sounds = require(script.Parent:WaitForChild("Sounds"))
local WeaponFX = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("WeaponFX"))
local SurfaceMark = require(script.Parent:WaitForChild("SurfaceMark"))
local Ragdoll = require(script.Parent:WaitForChild("Ragdoll"))
local Wind = require(script.Parent:WaitForChild("Wind"))

local Explosions = {}

local FLIPBOOK = "rbxassetid://9180053225"   -- 8x8 fireball, played once
local SCORCH = { "rbxassetid://4798385858", "rbxassetid://272673730", "rbxassetid://272673660" }
-- (Its smoke, sparks, dust and ring are WeaponFX's pictures.)

local LOOK = {
	small  = { fire = 9,  light = 10, lightRange = 26, shadows = false, sparks = 10, smoke = 4,  scorch = 5,  shake = 0.5, sound = "explosion_small" },
	medium = { fire = 16, light = 14, lightRange = 44, shadows = true,  sparks = 18, smoke = 7,  scorch = 8,  shake = 0.9, sound = "explosion" },
	large  = { fire = 26, light = 18, lightRange = 70, shadows = true,  sparks = 30, smoke = 11, scorch = 13, shake = 1.5, sound = "explosion_large" },
}

local MAX_SCORCH = 32        -- marks kept at once; the oldest goes first
local SCORCH_LIFE = 30       -- seconds before a mark starts to fade
local SHAKE_TIME = 0.9       -- seconds a shake lasts
local VISIBLE_FROM = 3000    -- studs: further off, heard and not drawn

local scorches = {}          -- { rec (SurfaceMark), born }
local shakeAmp, shakeUntil = 0, 0
local quakeAmp, quakeFrom, quakeUntil = 0, 0, 0   -- a long rumble (Explosions.Quake)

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
	if WeaponFX.Dress(sparks, "spark") then
		WeaponFX.AlongFlight(sparks)
		sparks.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 2.2, 0.8), NumberSequenceKeypoint.new(1, 0.3) })
		sparks.Brightness = 2
	end
	sparks:Emit(look.sparks)

	local smoke = emitter(host, {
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
	if WeaponFX.Dress(smoke, "puff") then
		-- It billows by itself: thicker, and not turned so fast.
		smoke.RotSpeed = NumberRange.new(-8, 8)
		smoke.Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, look.fire * scale * 0.55, look.fire * scale * 0.1),
			NumberSequenceKeypoint.new(1, look.fire * scale * 1.15, look.fire * scale * 0.2),
		})
		smoke.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.1),
			NumberSequenceKeypoint.new(0.6, 0.3),
			NumberSequenceKeypoint.new(1, 0.7),
		})
	end
	Wind.Blow(smoke, host.CFrame.Position + Vector3.new(0, 1, 0), 0.8)
	task.delay(0.12, function() if smoke.Parent then smoke:Emit(look.smoke) end end)
end

-- THE EXTRAS (cl_weaponfx): the shock running out along what it went off
-- against, dust driven along with it, and embers that hang and wink out.
local function shock(at, normal, look, scale)
	if Config.cl_weaponfx == false then return end
	local up = normal or Vector3.yAxis
	local host = anchorPart(at + up * 0.2)
	host.CFrame = CFrame.lookAt(at + up * 0.2, at + up * 1.2)
	host.Parent = folder()
	local reach = look.fire * scale
	if normal then
		local ring = emitter(host, {
			Color = ColorSequence.new(Color3.fromRGB(255, 236, 205), Color3.fromRGB(190, 180, 168)),
			Orientation = Enum.ParticleOrientation.VelocityPerpendicular,
			EmissionDirection = Enum.NormalId.Front,
			Speed = NumberRange.new(0.02),
			Lifetime = NumberRange.new(0.38, 0.38),
			Size = NumberSequence.new({
				NumberSequenceKeypoint.new(0, reach * 0.2),
				NumberSequenceKeypoint.new(0.35, reach * 1.3),
				NumberSequenceKeypoint.new(1, reach * 2.1),
			}),
			Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.25), NumberSequenceKeypoint.new(1, 1) }),
			LightEmission = 0.6,
			LightInfluence = 0.3,
			Rotation = NumberRange.new(0, 360),
		})
		WeaponFX.Dress(ring, "ring")
		ring:Emit(1)
		local dust = emitter(host, {
			Color = ColorSequence.new(Color3.fromRGB(150, 140, 126)),
			EmissionDirection = Enum.NormalId.Front,
			Speed = NumberRange.new(reach * 0.5, reach * 1.1),
			SpreadAngle = Vector2.new(88, 88),
			Drag = 4,
			Lifetime = NumberRange.new(0.9, 1.6),
			Rotation = NumberRange.new(0, 360),
			LightInfluence = 1,
		})
		local own = WeaponFX.Dress(dust, "burst")
		dust.Size = own and NumberSequence.new(reach * 0.45, reach * 0.7) or NumberSequence.new(reach * 0.2, reach * 0.5)
		dust.Transparency = own and NumberSequence.new(0.15, 0.6) or NumberSequence.new(0.6, 1)
		Wind.Blow(dust, at + up, 0.3)
		dust:Emit(math.floor(look.smoke * 0.8 + 0.5))
	end
	local embers = emitter(host, {
		Color = ColorSequence.new(Color3.fromRGB(255, 205, 120), Color3.fromRGB(255, 70, 15)),
		EmissionDirection = Enum.NormalId.Front,
		Speed = NumberRange.new(reach * 0.35, reach * 1.2),
		SpreadAngle = Vector2.new(75, 75),
		Acceleration = Vector3.new(0, -5, 0),
		Drag = 2.2,
		Lifetime = NumberRange.new(1.1, 2.6),
		Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.22, 0.1), NumberSequenceKeypoint.new(1, 0.05) }),
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.45, 0.1), NumberSequenceKeypoint.new(0.55, 0.6),
			NumberSequenceKeypoint.new(0.65, 0.1), NumberSequenceKeypoint.new(1, 1),
		}),
		LightEmission = 1,
		LightInfluence = 0,
		Brightness = 2,
		Texture = "rbxasset://textures/particles/sparkles_main.dds",
	})
	Wind.Blow(embers, at + up, 0.5)
	embers:Emit(look.sparks)
	GameClock.Debris(host, 4)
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

--=====================================================================
-- SCORCH MARKS
--=====================================================================
-- Which of SCORCH load. A Decal's Texture wants an IMAGE id; the number a
-- Creator Store decal shows is the decal's own, which loads nothing -- so one
-- of three ids being that would leave every third blast without a mark.
-- Checked once; the ones that fail are left out and named in the output.
local scorchBad = {}
task.spawn(function()
	local probes = {}
	for _, id in ipairs(SCORCH) do
		local d = Instance.new("Decal")
		d.Texture = id
		table.insert(probes, d)
	end
	pcall(function()
		ContentProvider:PreloadAsync(probes, function(id, status)
			if status == Enum.AssetFetchStatus.Failure then scorchBad[id] = true end
		end)
	end)
	local bad = {}
	for id in pairs(scorchBad) do table.insert(bad, id) end
	if #bad > 0 then
		warn(("[Explosions] scorch texture%s %s would not load -- left out. A Decal's Texture wants an IMAGE id: "
			.. "paste the id into a Decal's Texture in Studio and use the number it turns into.")
			:format(#bad == 1 and "" or "s", table.concat(bad, ", ")))
	end
	for _, d in ipairs(probes) do d:Destroy() end
end)

local function scorchTexture()
	local good = {}
	for _, id in ipairs(SCORCH) do
		if not scorchBad[id] then table.insert(good, id) end
	end
	if #good == 0 then good = SCORCH end   -- none known to load: try them all
	return good[math.random(1, #good)]
end

-- Every way out from the blast a mark is looked for: the six sides and the
-- eight corners between them, so a corner's floor and both walls are found.
local SCORCH_DIRS = {}
for _, d in ipairs({
	Vector3.new(0, -1, 0), Vector3.new(0, 1, 0),
	Vector3.new(1, 0, 0), Vector3.new(-1, 0, 0), Vector3.new(0, 0, 1), Vector3.new(0, 0, -1),
	Vector3.new(1, -1, 1), Vector3.new(-1, -1, 1), Vector3.new(1, -1, -1), Vector3.new(-1, -1, -1),
	Vector3.new(1, 1, 1), Vector3.new(-1, 1, 1), Vector3.new(1, 1, -1), Vector3.new(-1, 1, -1),
}) do table.insert(SCORCH_DIRS, d.Unit) end

local function scorchParams()
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local ignore = { folder() }
	for _, name in ipairs({ "NPCs", "Ragdolls", "WeaponDrops", "Grenades",
		"Projectiles", "Ballistics", "Drones", "Turrets" }) do
		local f = Workspace:FindFirstChild(name)
		if f then table.insert(ignore, f) end
	end
	for _, f in ipairs(Workspace:GetChildren()) do
		if f:GetAttribute("GlacierLoose") == true and f.Name ~= "WeaponDrops" then table.insert(ignore, f) end
	end
	for _, plr in ipairs(Players:GetPlayers()) do
		local body = Workspace:FindFirstChild(plr.UserId .. "RawBody")
		if body then table.insert(ignore, body) end
		if plr.Character then table.insert(ignore, plr.Character) end
	end
	params.FilterDescendantsInstances = ignore
	pcall(function() params.RespectCanCollide = true end)
	return params
end

-- Only what stays put takes a mark: a loose barrel, a body or a door would
-- leave it hanging in the air when it moves.
local function markable(inst)
	if inst:IsA("Terrain") then return true end
	if not inst:IsA("BasePart") or not inst.Anchored or inst.Transparency >= 0.95 then return false end
	local model = inst:FindFirstAncestorWhichIsA("Model")
	if model and model:FindFirstChildWhichIsA("Humanoid") then return false end
	return true
end

-- Laid with Player/SurfaceMark: cropped to the face it lands on, and the
-- one on the surface the blast went off against carried on across the
-- floor beside it and round the edges it reaches.
local function remember(rec)
	table.insert(scorches, { rec = rec, born = GameClock.Now() })
	while #scorches > MAX_SCORCH do
		local old = table.remove(scorches, 1)
		SurfaceMark.Destroy(old.rec)
	end
end

-- Blast marks on every surface within reach. The blast is a ball of `reach`
-- studs; where it meets a surface it leaves a round mark, as wide as the
-- ball is across at that plane -- full size on the wall it went off against,
-- smaller on the floor a metre below, nothing on a ceiling out of reach.
local function scorch(at, normal, look, scale)
	if Config.cl_explosion_scorch == false then return end
	local reach = look.scorch * 0.5 * math.clamp(scale or 1, 0.85, 1.5) * (0.85 + math.random() * 0.3)
	local params = scorchParams()
	local origin = normal and (at + normal * 0.25) or at

	local dirs = table.clone(SCORCH_DIRS)
	if normal then table.insert(dirs, 1, -normal) end

	local surfaces = {}   -- [key] = { part, point, n, gap }
	for _, d in ipairs(dirs) do
		local hit = Workspace:Raycast(origin, d * reach * 1.6, params)
		if hit and markable(hit.Instance) then
			local n = hit.Normal
			-- How far the blast is from this surface's plane, and the
			-- nearest point of the plane to it.
			local gap = (origin - hit.Position):Dot(n)
			if gap > -0.5 and gap < reach * 0.92 then
				local key = ("%s|%d|%d|%d"):format(hit.Instance:GetFullName(),
					math.floor(n.X * 4 + 0.5), math.floor(n.Y * 4 + 0.5), math.floor(n.Z * 4 + 0.5))
				local was = surfaces[key]
				if not was or gap < was.gap then
					surfaces[key] = { part = hit.Instance, point = origin - n * gap, n = n, gap = math.max(gap, 0) }
				end
			end
		end
	end

	-- Nearest first: the surface it went off against is laid first and
	-- folds across what is beside it; a surface a fold already covers gets
	-- no second mark of its own.
	local list = {}
	for _, sfc in pairs(surfaces) do table.insert(list, sfc) end
	table.sort(list, function(a, b) return a.gap < b.gap end)
	local texture = scorchTexture()
	local covered = {}
	local placed = 0
	for i, sfc in ipairs(list) do
		if placed >= 5 then break end
		local radius = math.sqrt(math.max(reach * reach - sfc.gap * sfc.gap, 0))
		if radius >= 0.6 and not covered[sfc.part] then
			local rec = SurfaceMark.Place({
				part = sfc.part, point = sfc.point, normal = sfc.n, size = radius * 2,
				image = texture, alpha = 0.95, fold = i == 1,
				params = params, markable = markable, parent = folder(), name = "Scorch",
			})
			if rec then
				for p in pairs(rec.covered) do covered[p] = true end
				remember(rec)
				placed += 1
			end
		end
	end
end

-- The view shaken by how near (Visuals adds ViewOffset to the camera).
function Explosions.ViewOffset()
	local now = os.clock()
	local out = Vector2.zero
	if quakeUntil > now and quakeAmp > 1e-3 then
		-- Up to strength over the first second, and down over the last two.
		local amp = quakeAmp * math.min((now - quakeFrom) / 1, 1, (quakeUntil - now) / 2)
		local t = now * 9
		out = Vector2.new(math.noise(t, 3.7) * amp, math.noise(t, 7.9) * amp)
	end
	local left = shakeUntil - now
	if left <= 0 or shakeAmp <= 1e-3 then return out end
	local amp = shakeAmp * (left / SHAKE_TIME) ^ 1.5
	local t = now * 24
	return out + Vector2.new(math.noise(t, 11.3) * amp, math.noise(t, 19.1) * amp)
end

-- A long rumble: an earthquake (the mod menu's), seconds long, in degrees.
function Explosions.Quake(seconds, amp)
	local now = os.clock()
	quakeFrom = now
	quakeUntil = now + math.clamp(tonumber(seconds) or 4, 0.5, 30)
	quakeAmp = math.clamp(tonumber(amp) or 2.5, 0, 10)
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
		shock(at, normal, look, scale)
		GameClock.Debris(host, 6)
		scorch(at, normal, look, scale)
	end

	-- THE CORPSES near it thrown, and torn (Player/Ragdoll).
	pcall(Ragdoll.Blast, at, radius)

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

-- Every scorch mark gone (Player/MapClean).
function Explosions.Clear()
	for _, s in ipairs(scorches) do SurfaceMark.Destroy(s.rec) end
	table.clear(scorches)
end

-- Old marks fade and go.
function Explosions.Update()
	if #scorches == 0 then return end
	local now = GameClock.Now()
	for i = #scorches, 1, -1 do
		local s = scorches[i]
		local age = now - s.born
		if not SurfaceMark.Alive(s.rec) then
			SurfaceMark.Destroy(s.rec)
			table.remove(scorches, i)
		elseif age > SCORCH_LIFE then
			local t = (age - SCORCH_LIFE) / 5
			if t >= 1 then
				SurfaceMark.Destroy(s.rec)
				table.remove(scorches, i)
			else
				SurfaceMark.Fade(s.rec, t)
			end
		end
	end
end

function Explosions.Init()
	task.spawn(function()
		local remote = (ReplicatedStorage:FindFirstChild("GlacierRemotes") or ReplicatedStorage):WaitForChild("ExplosionFX", 60)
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
