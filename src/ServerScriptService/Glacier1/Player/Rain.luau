-- ModuleScript: Rain
-- Parent: Player
--
-- RAIN on this screen (Player/Weather says how much: a weather's `rain`),
-- drawn with the pictures in GlacierModules.RainImages:
--
--   FALLING: the world round the camera in square cells, small ones near and
--   big ones far. Each finds what is under the open sky there -- a roof, the
--   ground, a truck -- and rains down onto that and no further. So it stays
--   out of rooms, and is seen falling outside from in one.
--   SPLASHES and rings where it lands round you, on anything facing up.
--   ON THE LENS: drops of real glass before the camera, which bend what is
--   behind them (GlacierModules.LensDrops: they cling, join, run, dry), while
--   the sky is open over it; more as you look up, hardly any looking down.
--   ITS SOUND (SoundKeys' rain_loop; none without an id): full outside,
--   lower and duller under a roof.
--
-- cl_weather_rain (how thick on your screen, 0 none; its sound stays),
-- cl_weather_lens (the lens, 0 none), cl_ambience_volume (the sound).
-- r_rainlens_clear, r_rainlens_bulge: how clear a drop is, how far it bulges.

local Workspace = game:GetService("Workspace")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")

local Modules = ReplicatedStorage:WaitForChild("GlacierModules")
local Config = require(Modules:WaitForChild("Config"))
local SoundKeys = require(Modules:WaitForChild("SoundKeys"))
local Water = require(Modules:WaitForChild("Water"))
local LensDrops = require(Modules:WaitForChild("LensDrops"))

local Rain = {}

local SPEED = 88            -- studs a second it falls
local SPREAD = 0.08         -- faster or slower by this share, drop to drop
local SLANT = 0.06          -- radians off straight down
local SKY = 220             -- studs over the camera the sky is looked for from
local CELLS_A_FRAME = 8     -- cells looked at each frame, at most
local RECHECK = 6           -- seconds before one is looked at again
-- `cell`: a cell's side; from `inner` to `outer` studs round you; `size` the
-- picture's, `rate` pictures a second in each at amount 1, `up` how high
-- over the camera it starts.
local LAYERS = {
	{ cell = 6, inner = 0, outer = 32, size = 4.5, rate = 13, up = 24, clear = 0.35 },
	{ cell = 18, inner = 32, outer = 92, size = 14, rate = 7.5, up = 40, clear = 0.5 },
}
local SPLASH_RATE = 110     -- a second at amount 1
local SPLASH_REACH = 26
local SPLASH_POOL = 40
local LENS_RATE = 12        -- drops a second at amount 1, looking level

local images = {}
do
	local ok, module = pcall(function() return require(Modules:WaitForChild("RainImages", 10)) end)
	if ok and type(module) == "table" then images = module end
end

local function imageOf(key)
	local id = string.match(tostring(images[key] or ""), "%d+")
	if not id or tonumber(id) == 0 then return nil end
	return "rbxassetid://" .. id
end

local rng = Random.new()
local running = false
local falling = 0           -- how much, as last told
local folder = nil
local colour = Color3.new(1, 1, 1)

--=====================================================================
-- THE SKY
--=====================================================================

local params = RaycastParams.new()
params.FilterType = Enum.RaycastFilterType.Exclude
local paramsAt = -math.huge

-- What moves about is no roof: bodies, NPCs, what hangs off the camera.
local function refreshParams()
	local now = os.clock()
	if now - paramsAt < 1 then return end
	paramsAt = now
	local skip = { Workspace.CurrentCamera }
	local npcs = Workspace:FindFirstChild("NPCs")
	if npcs then table.insert(skip, npcs) end
	for _, child in ipairs(Workspace:GetChildren()) do
		if string.find(child.Name, "RawBody", 1, true) then table.insert(skip, child) end
	end
	for _, plr in ipairs(Players:GetPlayers()) do
		if plr.Character then table.insert(skip, plr.Character) end
	end
	params.FilterDescendantsInstances = skip
end

-- What the sky falls on at x, z: the point and which way it faces, or nil.
-- Unseen parts (clip walls and their lids, triggers) let it through.
local function skyHit(x, z, camY)
	local from, left = Vector3.new(x, camY + SKY, z), SKY + 260
	for _ = 1, 8 do
		local hit = Workspace:Raycast(from, Vector3.new(0, -left, 0), params)
		if not hit then return nil end
		if hit.Instance.Transparency < 0.95 then return hit.Position, hit.Normal end
		from = hit.Position - Vector3.new(0, 0.02, 0)
		left = from.Y - (camY - 260)
		if left <= 0 then return nil end
	end
	return nil
end

--=====================================================================
-- FALLING
--=====================================================================

local layers = {}   -- [i] = { def, cells = { [key] = cell }, pool, queue, ci, cj }

local function newDrop(def)
	local part = Instance.new("Part")
	part.Name = "Rain"
	part.Anchored = true
	part.CanCollide, part.CanQuery, part.CanTouch, part.CastShadow = false, false, false, false
	part.Transparency = 1
	part.Size = Vector3.new(def.cell, 0.2, def.cell)
	local e = Instance.new("ParticleEmitter")
	e.Texture = imageOf("streaks")
	e.Size = NumberSequence.new(def.size)
	e.Transparency = NumberSequence.new(def.clear)
	e.Speed = NumberRange.new(SPEED * (1 - SPREAD), SPEED * (1 + SPREAD))
	e.SpreadAngle = Vector2.zero
	e.EmissionDirection = Enum.NormalId.Bottom
	e.Orientation = Enum.ParticleOrientation.FacingCameraWorldUp
	e.Rotation = NumberRange.new(0)
	e.LightInfluence = 0.75
	e.LightEmission = 0.1
	e.Rate = 0
	e.Parent = part
	part.Parent = folder
	return { part = part, emitter = e }
end

local function keyOf(i, j) return (i + 4096) * 8192 + (j + 4096) end

-- A cell's emitter over what it lands on, `top` studs up.
local function placeCell(layer, cell, camY, rate)
	local def = layer.def
	local top = camY + def.up
	local fall = cell.y and (top - cell.y) or (def.up + 60)
	if cell.y and fall < 5 then
		cell.drop.emitter.Rate = 0   -- a roof higher than it starts
		return
	end
	-- Started upwind, so it lands on its own cell.
	cell.drop.part.CFrame = CFrame.new(cell.x - math.tan(SLANT) * fall, top, cell.z) * CFrame.Angles(0, 0, SLANT)
	-- A roof with room under it: gone before the foot of even the fastest
	-- picture reaches it, or it hangs through the ceiling. Solid ground hides
	-- the foot, so there it may sink in a little.
	local life = (fall - def.size * 0.3) / SPEED
	if cell.hollow then life = (fall - def.size * 0.5 - 0.2) / (SPEED * (1 + SPREAD)) end
	if life <= 0.03 then
		cell.drop.emitter.Rate = 0
		return
	end
	cell.drop.emitter.Lifetime = NumberRange.new(math.min(life, 1.6))
	cell.drop.emitter.Rate = rate
end

-- Whether there is room (a room, a shed) under the surface at `at`.
local function hollowUnder(at)
	local hit = Workspace:Raycast(at - Vector3.new(0, 0.05, 0), Vector3.new(0, -60, 0), params)
	return hit ~= nil and at.Y - hit.Position.Y > 2
end

-- The highest of nine points over it and past its edges, by half a picture
-- and the slant: beside a wall it lands on the roof rather than leak in.
local function lookAt(layer, cell, camY)
	local r = layer.def.cell / 2 + layer.def.size * 0.5 + 0.8
	local high, hollow = nil, false
	for i = -1, 1 do
		for j = -1, 1 do
			local at = skyHit(cell.x + i * r, cell.z + j * r, camY)
			if at and (not high or at.Y > high + 0.01) then
				high, hollow = at.Y, hollowUnder(at)
			end
		end
	end
	cell.y, cell.hollow, cell.at = high, hollow, os.clock()
end

local function retire(layer, cell)
	if not cell.drop then return end
	cell.drop.emitter.Rate = 0
	table.insert(layer.pool, cell.drop)
	cell.drop = nil
end

local function stepFalling(at, amount)
	local budget = CELLS_A_FRAME
	for _, layer in ipairs(layers) do
		local def = layer.def
		local ci, cj = math.floor(at.X / def.cell), math.floor(at.Z / def.cell)
		if ci ~= layer.ci or cj ~= layer.cj then
			layer.ci, layer.cj = ci, cj
			local reach, want = math.ceil(def.outer / def.cell), {}
			layer.order = {}
			for i = ci - reach, ci + reach do
				for j = cj - reach, cj + reach do
					local d = math.sqrt((i - ci) ^ 2 + (j - cj) ^ 2) * def.cell
					if d >= def.inner and d <= def.outer then
						local key = keyOf(i, j)
						want[key] = true
						local cell = layer.cells[key]
						if not cell then
							cell = { x = (i + 0.5) * def.cell, z = (j + 0.5) * def.cell, at = -math.huge }
							layer.cells[key] = cell
						end
						cell.d = d
						table.insert(layer.order, cell)
					end
				end
			end
			for key, cell in pairs(layer.cells) do
				if not want[key] then
					retire(layer, cell)
					layer.cells[key] = nil
				end
			end
			table.sort(layer.order, function(a, b) return a.d < b.d end)
		end

		local rate = def.rate * amount
		local moved = layer.y == nil or math.abs(at.Y - layer.y) > 3
		if moved then layer.y = at.Y end
		local again = moved or math.abs(rate - (layer.rate or -1)) > 0.05
		if again then layer.rate = rate end
		local now = os.clock()
		for _, cell in ipairs(layer.order) do
			local fresh = false
			if budget > 0 and now - cell.at > RECHECK then
				budget -= 1
				lookAt(layer, cell, at.Y)
				fresh = true
			end
			if cell.at > 0 and (fresh or again) then
				cell.drop = cell.drop or table.remove(layer.pool) or newDrop(def)
				cell.drop.emitter.Color = ColorSequence.new(colour)
				placeCell(layer, cell, layer.y, layer.rate)
			end
		end
	end
end

--=====================================================================
-- SPLASHES
--=====================================================================

local splashes, splashAt, splashDue = nil, 0, 0

local function makeSplashes()
	splashes = {}
	local ring, burst = imageOf("ripple"), imageOf("splash")
	if not (ring or burst) then return end
	local part = Instance.new("Part")
	part.Name = "RainSplashes"
	part.Anchored = true
	part.CanCollide, part.CanQuery, part.CanTouch, part.CastShadow = false, false, false, false
	part.Transparency = 1
	part.Size = Vector3.one
	part.Parent = folder
	for i = 1, SPLASH_POOL do
		local a = Instance.new("Attachment")
		a.Parent = part
		local s = { at = a }
		if ring then
			local e = Instance.new("ParticleEmitter")
			e.Texture = ring
			e.Orientation = Enum.ParticleOrientation.VelocityPerpendicular   -- flat on the ground
			e.Speed = NumberRange.new(0.02)
			e.SpreadAngle = Vector2.zero
			e.Lifetime = NumberRange.new(0.28, 0.42)
			e.Size = NumberSequence.new(0.12, 0.95)
			e.Transparency = NumberSequence.new(0.45, 1)
			e.LightInfluence = 0.85
			e.Rate = 0
			e.Parent = a
			s.ring = e
		end
		if burst then
			local up = Instance.new("Attachment")
			up.Parent = part
			local e = Instance.new("ParticleEmitter")
			e.Texture = burst
			e.FlipbookLayout = Enum.ParticleFlipbookLayout.Grid2x2
			e.FlipbookMode = Enum.ParticleFlipbookMode.OneShot
			e.Orientation = Enum.ParticleOrientation.FacingCameraWorldUp
			e.Speed = NumberRange.new(0)
			e.Lifetime = NumberRange.new(0.16, 0.24)
			e.Size = NumberSequence.new(0.8)
			e.Transparency = NumberSequence.new(0.35, 0.7)
			e.LightInfluence = 0.8
			e.Rate = 0
			e.Parent = up
			s.up, s.burst = up, e
		end
		splashes[i] = s
	end
end

local function stepSplashes(dt, cam, amount)
	if not splashes then makeSplashes() end
	if #splashes == 0 then return end
	splashDue = math.min(splashDue + SPLASH_RATE * amount * dt, 6)
	local at, look = cam.CFrame.Position, cam.CFrame.LookVector
	local flat = Vector3.new(look.X, 0, look.Z)
	flat = flat.Magnitude > 0.05 and flat.Unit or Vector3.zero
	while splashDue >= 1 do
		splashDue -= 1
		-- Mostly ahead of you, where you are looking.
		local turn, out = rng:NextNumber(0, 2 * math.pi), SPLASH_REACH * math.sqrt(rng:NextNumber())
		local x = at.X + flat.X * SPLASH_REACH * 0.6 + math.cos(turn) * out
		local z = at.Z + flat.Z * SPLASH_REACH * 0.6 + math.sin(turn) * out
		local hit, normal = skyHit(x, z, at.Y)
		if hit and normal.Y > 0.7 and hit.Y < at.Y + 2 then
			splashAt = splashAt % SPLASH_POOL + 1
			local s = splashes[splashAt]
			if s.ring then
				s.at.WorldPosition = hit + Vector3.new(0, 0.05, 0)
				s.ring.Color = ColorSequence.new(colour)
				s.ring:Emit(1)
			end
			if s.burst then
				s.up.WorldPosition = hit + Vector3.new(0, 0.32, 0)
				s.burst.Color = ColorSequence.new(colour)
				s.burst:Emit(1)
			end
		end
	end
end

--=====================================================================
-- ON THE LENS
--=====================================================================
-- Real glass, not a picture: each drop (LensDrops says where and how big) is
-- a flattened ball of Glass just past the camera's near plane, moved
-- with it. The engine bends what is behind through it. (Glass bends light at
-- higher graphics levels, not on phones; elsewhere they are faint beads. And
-- only solid things show through it, so falling rain does not, inside one.)

local lens = LensDrops.new(function() return rng:NextNumber() end)
local lensFolder = nil
local beads, beadsUsed = {}, 0        -- the pool: { part, mesh, scale }
local LENS_UNIT = 0.05                -- a bead's Part, studs; its mesh is scaled over it
local AWAY = CFrame.new(0, -5000, 0)

local function newBead()
	local part = Instance.new("Part")
	part.Name = "LensDrop"
	part.Anchored = true
	part.CanCollide, part.CanQuery, part.CanTouch, part.CastShadow = false, false, false, false
	part.Material = Enum.Material.Glass
	part.Color = Color3.fromRGB(214, 226, 236)
	part.Size = Vector3.one * LENS_UNIT
	local mesh = Instance.new("SpecialMesh")
	mesh.MeshType = Enum.MeshType.Sphere
	mesh.Parent = part
	part.Parent = lensFolder
	return { part = part, mesh = mesh, scale = Vector3.zero, clear = -1 }
end

local function clearLens()
	if lensFolder then lensFolder:Destroy() end
	lensFolder, beads, beadsUsed = nil, {}, 0
	lens.list, lens.due = {}, 0
end

-- open: how open the sky is over the camera, 0..1.
local function stepLens(dt, cam, amount, open)
	local scale = math.clamp(tonumber(Config.cl_weather_lens) or 1, 0, 2)
	-- Under water there are none to see.
	if scale <= 0 or Water.Contains(cam.CFrame.Position) then
		if lensFolder then clearLens() end
		return
	end
	local view = cam.ViewportSize
	local aspect = view.X / math.max(view.Y, 1)
	-- More as you look up into it, hardly any looking down.
	local pitch = math.clamp(0.7 + cam.CFrame.LookVector.Y * 1.6, 0.1, 2.2)
	lens:Step(math.min(dt, 0.1), LENS_RATE * amount * scale * open * pitch, aspect, 1 + 2 * (1 - open))
	if #lens.list == 0 and beadsUsed == 0 then return end
	if not (lensFolder and lensFolder.Parent) then
		beads, beadsUsed = {}, 0
		lensFolder = Instance.new("Folder")
		lensFolder.Name = "GlacierLensDrops"
		lensFolder.Parent = cam
	end

	local away = math.abs(cam.NearPlaneZ) + 0.1
	local high = 2 * away * math.tan(math.rad(cam.FieldOfView) / 2)   -- the view's height there, studs
	local eye = cam.CFrame
	local clear = math.clamp(tonumber(Config.r_rainlens_clear) or 0.9, 0, 0.99)
	local bulge = math.clamp(tonumber(Config.r_rainlens_bulge) or 0.6, 0.05, 2)
	local parts, frames, n = {}, {}, 0
	local function bead(x, y, w, h, turn)
		n += 1
		local b = beads[n]
		if not b then
			b = newBead()
			beads[n] = b
		end
		local size = Vector3.new(w * 2, h * 2, math.min(w, h) * 2 * bulge) * (high / LENS_UNIT)
		if (size - b.scale).Magnitude > b.scale.Magnitude * 0.015 then
			b.scale = size
			b.mesh.Scale = size
		end
		if b.clear ~= clear then
			b.clear = clear
			b.part.Transparency = clear
		end
		parts[n] = b.part
		frames[n] = eye * CFrame.new((x - aspect / 2) * high, (0.5 - y) * high, -away) * CFrame.Angles(0, 0, turn)
	end
	for _, d in ipairs(lens.list) do bead(LensDrops.Shape(d)) end
	local used = n
	for i = used + 1, beadsUsed do   -- not needed this frame: out of sight
		n += 1
		parts[n], frames[n] = beads[i].part, AWAY
	end
	beadsUsed = used
	Workspace:BulkMoveTo(parts, frames, Enum.BulkMoveMode.FireCFrameChanged)
end

--=====================================================================
-- ITS SOUND, and how open the sky is
--=====================================================================

local sound, duller = nil, nil
local over, round = 1, 1          -- 0..1: straight over the camera; and round it
local overNow, roundNow = 1, 1    -- eased
local openAt = -math.huge

local function stepOpen(dt, at)
	local now = os.clock()
	if now - openAt > 0.2 then
		openAt = now
		local function clear(x, z)
			local hit = skyHit(x, z, at.Y)
			return (not hit or hit.Y <= at.Y + 0.5) and 1 or 0
		end
		over = clear(at.X, at.Z)
		local sum = over * 2
		for i = 0, 5 do
			local a = i / 6 * 2 * math.pi
			sum += clear(at.X + math.cos(a) * 11, at.Z + math.sin(a) * 11)
		end
		round = sum / 8
	end
	overNow += (over - overNow) * math.min(dt * 7, 1)
	roundNow += (round - roundNow) * math.min(dt * 3, 1)
end

local function stepSound(amount)
	local def = SoundKeys.Defs.rain_loop
	local id = def and def.ids and def.ids[1]
	if not id then return end
	if not sound then
		sound = Instance.new("Sound")
		sound.Name = "GlacierRain"
		sound.Looped = true
		sound.Volume = 0
		duller = Instance.new("EqualizerSoundEffect")
		duller.LowGain, duller.MidGain, duller.HighGain = 0, 0, 0
		duller.Parent = sound
		sound.Parent = SoundService
	end
	if sound.SoundId ~= id then sound.SoundId = id end
	if not sound.IsPlaying then sound:Play() end
	local master = (tonumber(Config.cl_ambience_volume) or 1) * (tonumber(Config.volume) or 1)
	sound.Volume = (tonumber(def.volume) or 0.6) * math.min(amount, 1.6) / 1.6 * (0.4 + 0.6 * roundNow) * master
	duller.HighGain = -22 * (1 - roundNow)
	duller.MidGain = -8 * (1 - roundNow)
end

--=====================================================================

local function start()
	running = true
	folder = Instance.new("Folder")
	folder.Name = "GlacierRain"
	folder.Parent = Workspace.CurrentCamera or Workspace
	layers = {}
	for i, def in ipairs(LAYERS) do
		layers[i] = { def = def, cells = {}, pool = {}, order = {} }
	end
	splashes, splashDue = nil, 0
end

local function stop()
	running = false
	if folder then folder:Destroy() end
	folder, splashes = nil, nil
	layers = {}
	if sound then sound:Destroy() end
	sound, duller = nil, nil
end

-- Every frame: `amount` of it now (0 none), in `color`.
function Rain.Update(dt, amount, color)
	amount = tonumber(amount) or 0
	falling = amount
	local cam = Workspace.CurrentCamera
	if amount <= 0.01 or not cam then
		if running then stop() end
		-- What is on the lens still dries off.
		if #lens.list > 0 and cam then stepLens(dt, cam, 0, 0) end
		return
	end
	if running and not (folder and folder.Parent) then stop() end
	if not running then start() end
	if typeof(color) == "Color3" then colour = color end
	refreshParams()
	local at = cam.CFrame.Position
	stepOpen(dt, at)
	local thick = amount * math.clamp(tonumber(Config.cl_weather_rain) or 1, 0, 2)
	if imageOf("streaks") then stepFalling(at, thick) end
	if thick > 0.01 then stepSplashes(dt, cam, thick) end
	stepLens(dt, cam, amount, overNow)
	stepSound(amount)
end

-- One of RainImages' pictures as an id, or nil.
Rain.Image = imageOf

-- How much is falling now (0 none), and how much on `point`: none under a roof.
function Rain.Amount() return running and falling or 0 end
function Rain.Over(point)
	if not running or falling <= 0.01 then return 0 end
	return Rain.Open(point) and falling or 0
end

-- Whether the sky is open over `point`, raining or not.
function Rain.Open(point)
	refreshParams()
	local hit = skyHit(point.X, point.Z, point.Y)
	return not hit or hit.Y <= point.Y + 0.6
end

-- Drops still on the lens after it: keep calling Update until they are gone.
function Rain.Drying() return #lens.list > 0 end

-- weather_info's line.
function Rain.Info()
	if not running then return "off" end
	local cells = 0
	for _, layer in ipairs(layers) do cells += #layer.order end
	local missing = {}
	for _, key in ipairs({ "streaks", "splash", "ripple" }) do
		if not imageOf(key) then table.insert(missing, key) end
	end
	return ("%d cells, sky %d%% open, %d drops on the lens%s%s"):format(cells, math.floor(roundNow * 100 + 0.5), #lens.list,
		#missing > 0 and ("; no picture (RainImages) for " .. table.concat(missing, ", ")) or "",
		sound and "" or "; no sound (SoundKeys rain_loop)")
end

return Rain
