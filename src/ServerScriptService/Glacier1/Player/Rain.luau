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
--   SNOW where it is freezing (GlacierModules.Temperature.Snow), cell by cell:
--   flakes drifting down all through the air instead of streaks, silent, with
--   no splash and nothing on the lens. One turns into the other over a few
--   seconds. A cold valley snows while it rains outside it.
--   SPLASHES and rings where it lands round you, on anything facing up.
--   ON THE LENS: drops of real glass before the camera, which bend what is
--   behind them (GlacierModules.LensDrops: they cling, join, run, dry), while
--   the sky is open over it; more as you look up, hardly any looking down.
--   ITS SOUND (SoundKeys' rain_loop; none without an id): full outside,
--   lower and duller under a roof.
--
-- cl_weather_rain (how thick on your screen, snow too, 0 none; its sound stays),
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
local Regions = require(Modules:WaitForChild("Regions"))
local Temperature = require(Modules:WaitForChild("Temperature"))
local SoundClock = require(script.Parent:WaitForChild("SoundClock"))

local Rain = {}

local SPEED = 88            -- studs a second it falls
local SPREAD = 0.08         -- faster or slower by this share, drop to drop
local SLANT_MOST = 0.24     -- radians off straight down, in the hardest wind
local SKY = 220             -- studs over the camera the sky is looked for from
local CELLS_A_FRAME = 8     -- cells looked at each frame, at most
local RECHECK = 6           -- seconds before one is looked at again
-- `cell`: a cell's side; from `inner` to `outer` studs round you; `size` the
-- picture's, `rate` pictures a second in each at amount 1, `up` how high
-- over the camera it starts. `snow`: the size of its picture of flakes, and
-- how many hang in a cell 30 studs high; `dot`, `dots` the same for single
-- flakes, with no picture.
local LAYERS = {
	{ cell = 6, inner = 0, outer = 32, size = 4.5, rate = 13, up = 24, clear = 0.35,
		snow = { size = 5.5, many = 3, dot = 0.17, dots = 10 } },
	{ cell = 18, inner = 32, outer = 92, size = 14, rate = 7.5, up = 40, clear = 0.5,
		snow = { size = 15, many = 3.4, dot = 0.36, dots = 6 } },
}
-- Snow: studs a second, give or take that share, degrees off straight down,
-- seconds a flake is there (over a roof with a room under it: less, so it is
-- gone before it is through), how far under the camera it is drawn.
-- `carry`: how far a flake is off to the side by the end, at most.
local FLAKE = { speed = 7, spread = 0.3, sway = 16, life = 2.6, short = 0.7, down = 40, carry = 6 }
local FLAKE_DOT = "rbxassetid://123412038886388"   -- FlareImages.glow: soft and round
local TURN = 0.4            -- of rain into snow a second, and back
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
local frost = 0             -- the weather's own cold
local snowing = 0           -- how much of it is snow where you are, eased
local wind = Vector3.new(4, 0, 2)       -- as last drawn with (Player/Wind's)
local warmthOf = 0          -- counts the map's warmth being set
ReplicatedStorage:GetAttributeChangedSignal(Regions.MAP_TEMPERATURE):Connect(function() warmthOf += 1 end)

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

-- Flakes come up all through the cell's air, not from the top of it: they
-- fall too slowly to be waited for as you run into it.
local function newFlakes(def)
	local own = imageOf("snow")
	local part = Instance.new("Part")
	part.Name = "Snow"
	part.Anchored = true
	part.CanCollide, part.CanQuery, part.CanTouch, part.CastShadow = false, false, false, false
	part.Transparency = 1
	part.Size = Vector3.new(def.cell, 10, def.cell)
	local e = Instance.new("ParticleEmitter")
	e.Texture = own or FLAKE_DOT
	e.Size = own and NumberSequence.new(def.snow.size) or NumberSequence.new({
		NumberSequenceKeypoint.new(0, def.snow.dot, def.snow.dot * 0.4), NumberSequenceKeypoint.new(1, def.snow.dot, def.snow.dot * 0.4) })
	e.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.18, 0.1),
		NumberSequenceKeypoint.new(0.82, 0.1), NumberSequenceKeypoint.new(1, 1) })
	e.Speed = NumberRange.new(FLAKE.speed * (1 - FLAKE.spread), FLAKE.speed * (1 + FLAKE.spread))
	e.SpreadAngle = Vector2.new(FLAKE.sway, FLAKE.sway)
	e.EmissionDirection = Enum.NormalId.Bottom
	e.Rotation = NumberRange.new(0, 360)
	e.RotSpeed = NumberRange.new(-14, 14)
	e.LightInfluence = 0.85
	e.LightEmission = 0.05
	e.Rate = 0
	e.Parent = part
	part.Parent = folder
	return { part = part, emitter = e, many = own and def.snow.many or def.snow.dots, half = own and def.snow.size * 0.5 or 0 }
end

local function keyOf(i, j) return (i + 4096) * 8192 + (j + 4096) end

-- How far off straight down it falls, in radians.
local function slantOf() return math.min(math.atan(wind.Magnitude / SPEED), SLANT_MOST) end

-- A cell's emitter over what it lands on, `top` studs up.
local function placeCell(layer, cell, camY, rate)
	local def = layer.def
	local top = camY + def.up
	local fall = cell.y and (top - cell.y) or (def.up + 60)
	if cell.y and fall < 5 then
		cell.drop.emitter.Rate = 0   -- a roof higher than it starts
		return
	end
	-- Started upwind, so it lands on its own cell; straight down behind a wall,
	-- or it would come through it.
	local slant = cell.lee and 0 or slantOf()
	local way = wind.Magnitude > 0.1 and wind.Unit or Vector3.new(1, 0, 0)
	cell.drop.part.CFrame = CFrame.new(cell.x - way.X * math.tan(slant) * fall, top, cell.z - way.Z * math.tan(slant) * fall)
		* CFrame.fromAxisAngle(Vector3.new(-way.Z, 0, way.X), slant)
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

-- A cell's flakes, `amount` of them, from what they land on to over the camera.
local function placeFlakes(layer, cell, camY, amount)
	local set, def = cell.flakes, layer.def
	local foot, life = camY - FLAKE.down, FLAKE.life
	if cell.y and cell.y > foot then
		foot = cell.y
		if cell.hollow then
			life = FLAKE.short
			foot += FLAKE.speed * (1 + FLAKE.spread) * life + set.half
		end
	end
	local high = camY + def.up - foot
	if high < 2 then
		set.emitter.Rate = 0
		return
	end
	set.part.Size = Vector3.new(def.cell, high, def.cell)
	set.part.CFrame = CFrame.new(cell.x, foot + high / 2, cell.z)
	set.emitter.Color = ColorSequence.new(colour:Lerp(Color3.new(1, 1, 1), 0.75))
	set.emitter.Lifetime = NumberRange.new(life * 0.8, life)
	-- (Carried sideways: not into the wall beside it.)
	local drift = cell.held and Vector3.zero or wind * (1 / life)
	local most = 2 * FLAKE.carry / (life * life)
	set.emitter.Acceleration = drift.Magnitude > most and drift.Unit * most or drift
	set.emitter.Rate = set.many * amount * high / 30 / life
end

-- How warm it is over what a cell lands on: over a roof, not in the room.
local function feel(cell, camY)
	cell.warm, cell.felt = Regions.TemperatureAt(Vector3.new(cell.x, (cell.y or camY) + 3, cell.z)), warmthOf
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
	-- Out of the wind: rain with something in the way of it slanting in, and
	-- snow beside a wall it would be carried through.
	local way = wind.Magnitude > 0.1 and wind.Unit or Vector3.new(1, 0, 0)
	local foot = Vector3.new(cell.x, math.max(high or camY, camY - 6) + 2, cell.z)
	local up = math.max(camY + layer.def.up - foot.Y, 4)
	cell.lee = Workspace:Raycast(foot, Vector3.new(-way.X * math.tan(SLANT_MOST) * up, up, -way.Z * math.tan(SLANT_MOST) * up), params) ~= nil
	cell.held = cell.lee or Workspace:Raycast(foot, way * (layer.def.cell / 2 + FLAKE.carry), params) ~= nil
	cell.y, cell.hollow, cell.at = high, hollow, os.clock()
	feel(cell, camY)
end

local function retire(layer, cell)
	for name, pool in pairs({ drop = layer.pool, flakes = layer.snowPool }) do
		if cell[name] then
			cell[name].emitter.Rate = 0
			table.insert(pool, cell[name])
			cell[name] = nil
		end
	end
end

-- As much rain and as much snow as its `mix` says.
local function drawCell(layer, cell)
	cell.drawn = cell.mix
	local rain, snow = layer.rate * (1 - cell.mix), layer.amount * cell.mix
	if rain > 0.01 and imageOf("streaks") then
		cell.drop = cell.drop or table.remove(layer.pool) or newDrop(layer.def)
		cell.drop.emitter.Color = ColorSequence.new(colour)
		placeCell(layer, cell, layer.y, rain)
	elseif cell.drop then
		cell.drop.emitter.Rate = 0
	end
	if snow > 0.01 then
		cell.flakes = cell.flakes or table.remove(layer.snowPool) or newFlakes(layer.def)
		placeFlakes(layer, cell, layer.y, snow)
	elseif cell.flakes then
		cell.flakes.emitter.Rate = 0
	end
end

local function toward(v, goal, by)
	return v < goal and math.min(v + by, goal) or math.max(v - by, goal)
end

-- `blow`: the wind now. Its gusts are followed in steps: every cell is drawn
-- again for one.
local drawnWind = -math.huge

-- The pictures stand upright, so in a wind they are turned to lie along their
-- fall: how far, in degrees clockwise, seen from here.
local function leanNow()
	local cam = Workspace.CurrentCamera
	if not cam or wind.Magnitude < 0.1 then return 0 end
	local across = wind.Unit:Dot(cam.CFrame.RightVector)
	return -math.floor(math.deg(math.atan(math.tan(slantOf()) * across)) / 3 + 0.5) * 3
end

local function stepFalling(dt, at, amount, blow)
	local turned = false
	if blow and (blow - wind).Magnitude > math.max(1.5, wind.Magnitude * 0.2) and os.clock() - drawnWind > 0.35 then
		wind, drawnWind, turned = blow, os.clock(), true
	end
	local budget, feels = CELLS_A_FRAME, CELLS_A_FRAME * 3
	local lean = leanNow()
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
		local again = moved or turned or math.abs(rate - (layer.rate or -1)) > 0.05
		if again then layer.rate, layer.amount = rate, amount end
		local now = os.clock()
		for _, cell in ipairs(layer.order) do
			local fresh = false
			if budget > 0 and now - cell.at > RECHECK then
				budget -= 1
				lookAt(layer, cell, at.Y)
				fresh = true
			end
			if cell.at > 0 then
				if cell.felt ~= warmthOf and feels > 0 then
					feels -= 1
					feel(cell, at.Y)
				end
				local goal = Temperature.Snow(cell.warm, frost)
				cell.mix = cell.mix and toward(cell.mix, goal, TURN * dt) or goal
				local mixed = cell.mix ~= cell.drawn
					and (cell.mix == goal or cell.drawn == nil or math.abs(cell.mix - cell.drawn) > 0.08)
				if fresh or again or mixed then drawCell(layer, cell) end
				local drop, tilt = cell.drop, cell.lee and 0 or lean
				if drop and drop.lean ~= tilt then
					drop.lean = tilt
					drop.emitter.Rotation = NumberRange.new(tilt)
				end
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
local snowGoal = nil

local function stepOpen(dt, at)
	local now = os.clock()
	if now - openAt > 0.2 then
		openAt = now
		local function clear(x, z)
			local hit = skyHit(x, z, at.Y)
			return (not hit or hit.Y <= at.Y + 0.5) and 1 or 0
		end
		over = clear(at.X, at.Z)
		-- In the air over the roof you are under, if you are under one.
		local top = skyHit(at.X, at.Z, at.Y)
		local first = snowGoal == nil
		snowGoal = Temperature.Snow(Regions.TemperatureAt(Vector3.new(at.X, math.max(top and top.Y + 3 or at.Y, at.Y), at.Z)), frost)
		if first then snowing = snowGoal end
		local sum = over * 2
		for i = 0, 5 do
			local a = i / 6 * 2 * math.pi
			sum += clear(at.X + math.cos(a) * 11, at.Z + math.sin(a) * 11)
		end
		round = sum / 8
	end
	snowing = toward(snowing, snowGoal or 0, TURN * dt)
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
		SoundClock.Set(sound, tonumber(def.speed) or 1)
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
		layers[i] = { def = def, cells = {}, pool = {}, snowPool = {}, order = {} }
	end
	splashes, splashDue = nil, 0
	snowGoal, openAt = nil, -math.huge
end

local function stop()
	running = false
	if folder then folder:Destroy() end
	folder, splashes = nil, nil
	layers = {}
	snowing = 0
	if sound then sound:Destroy() end
	sound, duller = nil, nil
end

-- Every frame: `amount` of it now (0 none), in `color`; `cold`: the weather's
-- own frost (0..1), which makes it snow as a cold place does; `blow`: the wind.
function Rain.Update(dt, amount, color, cold, blow)
	amount = tonumber(amount) or 0
	falling, frost = amount, tonumber(cold) or 0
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
	stepFalling(dt, at, thick, blow)
	local wet = 1 - snowing
	if thick * wet > 0.01 then stepSplashes(dt, cam, thick * wet) end
	stepLens(dt, cam, amount * wet, overNow)
	stepSound(amount * wet)
end

-- One of RainImages' pictures as an id, or nil.
Rain.Image = imageOf

-- How much is falling now (0 none), and how much rain on `point`: none under a
-- roof, and snow is not wet.
function Rain.Amount() return running and falling or 0 end
function Rain.Over(point)
	if not running or falling <= 0.01 or not Rain.Open(point) then return 0 end
	return falling * (1 - Temperature.Snow(Regions.TemperatureAt(point), frost))
end

-- How much of it is snow where you are, 0..1.
function Rain.Snow() return running and snowing or 0 end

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
	for _, key in ipairs({ "streaks", "splash", "ripple", "snow" }) do
		if not imageOf(key) then table.insert(missing, key) end
	end
	return ("%d cells, %d%% snow, sky %d%% open, %d drops on the lens%s%s"):format(cells, math.floor(snowing * 100 + 0.5),
		math.floor(roundNow * 100 + 0.5), #lens.list,
		#missing > 0 and ("; no picture (RainImages) for " .. table.concat(missing, ", ")) or "",
		sound and "" or "; no sound (SoundKeys rain_loop)")
end

return Rain
