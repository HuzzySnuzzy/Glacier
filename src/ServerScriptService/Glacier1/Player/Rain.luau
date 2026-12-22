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
--   ON THE LENS: beads and spatter, some running down, while the sky is open
--   over your camera; more as you look up, hardly any looking down.
--   ITS SOUND (SoundKeys' rain_loop; none without an id): full outside,
--   lower and duller under a roof.
--
-- cl_weather_rain (how thick on your screen, 0 none; its sound stays),
-- cl_weather_lens (the lens, 0 none), cl_ambience_volume (the sound).

local Workspace = game:GetService("Workspace")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")

local Modules = ReplicatedStorage:WaitForChild("GlacierModules")
local Config = require(Modules:WaitForChild("Config"))
local SoundKeys = require(Modules:WaitForChild("SoundKeys"))
local Water = require(Modules:WaitForChild("Water"))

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
local LENS_MAX = 34
local LENS_RATE = 9         -- drops a second at amount 1, looking level
local LENS_CELL = 512       -- a quarter of the sheet, pixels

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

local gui = nil
local drops, lensDue = {}, 0

local function lensImage(cellX, cellY, z)
	local img = Instance.new("ImageLabel")
	img.AnchorPoint = Vector2.new(0.5, 0.5)
	img.BackgroundTransparency = 1
	img.Image = imageOf("lens")
	img.ImageRectOffset = Vector2.new(cellX * LENS_CELL, cellY * LENS_CELL)
	img.ImageRectSize = Vector2.new(LENS_CELL, LENS_CELL)
	img.ImageTransparency = 1
	img.ZIndex = z
	img.Parent = gui
	return img
end

local function addDrop(view)
	local kind = rng:NextNumber()
	local d = { x = rng:NextNumber(0.01, 0.99), y = rng:NextNumber(-0.02, 0.98), age = 0, turn = 0 }
	if kind < 0.2 then
		d.img = lensImage(0, 1, 1)                        -- spatter
		d.size, d.life, d.opacity = rng:NextNumber(0.16, 0.34), rng:NextNumber(1.5, 3), 0.55
		d.turn = rng:NextNumber(-25, 25)
	else
		d.img = lensImage(rng:NextInteger(0, 1), 0, 3)    -- a bead
		d.size = 0.014 + 0.05 * rng:NextNumber() ^ 2.4
		d.life, d.opacity = rng:NextNumber(1.6, 4.5), rng:NextNumber(0.6, 0.85)
		d.turn = rng:NextNumber(-12, 12)
		-- The heavy ones run.
		if d.size > 0.026 and rng:NextNumber() < 0.6 then
			d.trail = lensImage(1, 1, 2)
			d.trail.AnchorPoint = Vector2.new(0.5, 1)
			d.runAt, d.speed, d.pace, d.paceAt = rng:NextNumber(0.2, 1), 0, 0, 0
			d.top = d.y
			d.life += 1.5
		end
	end
	d.img.Rotation = d.turn
	d.img.Size = UDim2.fromOffset(d.size * view.Y, d.size * view.Y)
	table.insert(drops, d)
end

local function dropGone(i)
	local d = drops[i]
	d.img:Destroy()
	if d.trail then d.trail:Destroy() end
	table.remove(drops, i)
end

-- open: how open the sky is over the camera, 0..1.
local function stepLens(dt, cam, amount, open)
	local scale = math.clamp(tonumber(Config.cl_weather_lens) or 1, 0, 2)
	local on = scale > 0 and imageOf("lens") ~= nil
	if not on and #drops == 0 then return end
	if not (gui and gui.Parent) then
		local plr = Players.LocalPlayer
		local playerGui = plr and plr:FindFirstChildOfClass("PlayerGui")
		if not playerGui then return end
		drops = {}
		gui = Instance.new("ScreenGui")
		gui.Name = "GlacierRainLens"
		gui.IgnoreGuiInset = true
		gui.ResetOnSpawn = false
		gui.DisplayOrder = -9   -- over the glare, under the HUD
		gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
		gui.Parent = playerGui
	end
	local view = cam.ViewportSize
	-- Under water there are none to see.
	local under = Water.Contains(cam.CFrame.Position)
	if on and not under then
		local pitch = math.clamp(0.7 + cam.CFrame.LookVector.Y * 1.6, 0.1, 2.2)
		lensDue = math.min(lensDue + LENS_RATE * amount * scale * open * pitch * dt, 3)
		while lensDue >= 1 do
			lensDue -= 1
			if #drops < LENS_MAX then addDrop(view) end
		end
	end
	for i = #drops, 1, -1 do
		local d = drops[i]
		d.age += dt * ((under or not on) and 12 or 1)
		if d.age >= d.life or d.y > 1.08 then
			dropGone(i)
		else
			local show = math.min(d.age / 0.07, 1) * math.clamp((d.life - d.age) / 0.8, 0, 1)
			if d.trail and d.age > d.runAt then
				-- In fits and starts: it catches, gathers, runs on.
				if d.age > d.paceAt then
					d.pace = rng:NextNumber() < 0.3 and 0.01 or rng:NextNumber(0.12, 0.6)
					d.paceAt = d.age + rng:NextNumber(0.12, 0.45)
				end
				d.speed += (d.pace - d.speed) * math.min(dt * 9, 1)
				d.y += d.speed * dt
				local long = math.min(d.y - d.top, 0.34)
				d.trail.Position = UDim2.fromOffset(d.x * view.X, d.y * view.Y)
				d.trail.Size = UDim2.fromOffset(d.size * 2.2 * view.Y, long * view.Y)
				d.trail.ImageColor3 = colour
				d.trail.ImageTransparency = 1 - show * 0.5
			end
			d.img.Position = UDim2.fromOffset(d.x * view.X, d.y * view.Y)
			d.img.ImageColor3 = colour
			d.img.ImageTransparency = 1 - d.opacity * show
		end
	end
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
	local cam = Workspace.CurrentCamera
	if amount <= 0.01 or not cam then
		if running then stop() end
		-- What is on the lens still dries off.
		if #drops > 0 and cam then stepLens(dt, cam, 0, 0) end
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

-- Drops still on the lens after it: keep calling Update until they are gone.
function Rain.Drying() return #drops > 0 end

-- weather_info's line.
function Rain.Info()
	if not running then return "off" end
	local cells = 0
	for _, layer in ipairs(layers) do cells += #layer.order end
	local missing = {}
	for _, key in ipairs({ "streaks", "splash", "ripple", "lens" }) do
		if not imageOf(key) then table.insert(missing, key) end
	end
	return ("%d cells, sky %d%% open, %d drops on the lens%s%s"):format(cells, math.floor(roundNow * 100 + 0.5), #drops,
		#missing > 0 and ("; no picture (RainImages) for " .. table.concat(missing, ", ")) or "",
		sound and "" or "; no sound (SoundKeys rain_loop)")
end

return Rain
