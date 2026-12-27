-- ModuleScript: Player/Gore
--
-- BLOOD where it would be.
--
--   A HIT on a body sprays the wall or floor behind it -- a splash flung the
--   way the round was going, bigger the harder it hit and the further it
--   carried (up to SPRAY studs) -- and sometimes drips on the floor below.
--   A BODY that dies leaves a pool spreading out under it once it lands.
--
-- Drawn with the pictures in ReplicatedStorage.GlacierModules.BloodImages (upload
-- assets/blood and paste the ids); without them, from round blobs and
-- streaks on the surface. Every mark fades after cl_blood_time, the oldest
-- go first past cl_blood_max, and cl_gore 0 turns it all off. Local to each
-- screen: nothing goes over the network, nothing blocks a shot or a step.
--
-- What bleeds: players and NPCs. A puppet with NoBlood set does not (a
-- turret, a training dummy -- tagged TrainingDummy -- never does), and one
-- with BloodColor bleeds that colour (a kind of NPC can bleed green).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local CollectionService = game:GetService("CollectionService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("Config"))
local SurfaceMark = require(script.Parent.SurfaceMark)

local Gore = {}

local BLOOD = Color3.fromRGB(102, 6, 6)
local SPRAY = 9          -- studs behind a hit a splash can land
local FADE = 3           -- seconds a mark takes to fade away
local POOL_GROW = 7      -- seconds a pool takes to spread

local Images = {}
do
	local ok, module = pcall(function()
		return require((ReplicatedStorage:FindFirstChild("GlacierModules") or ReplicatedStorage):WaitForChild("BloodImages", 10))
	end)
	if ok and type(module) == "table" then Images = module end
end

local function idOf(v)
	if type(v) == "number" and v > 0 then return "rbxassetid://" .. string.format("%d", v) end
	if type(v) ~= "string" then return nil end
	v = v:match("^%s*(.-)%s*$")
	if v:match("^%d+$") then return "rbxassetid://" .. v end
	if v:match("^rbxassetid://%d+$") then return v end
	return nil
end

local function splashImage()
	local list = {}
	local raw = Images.splash
	if type(raw) ~= "table" then raw = { raw } end
	for _, v in ipairs(raw) do
		local id = idOf(v)
		if id then table.insert(list, id) end
	end
	return #list > 0 and list[math.random(#list)] or nil
end

local folder
local marks = {}          -- oldest first: { rec (SurfaceMark), born, on }
local sinceCheck = 0
local lastSplashAt, splashesThisFrame = 0, 0

local function on()
	local V = Config.Values
	return V.cl_gore ~= false and V.cl_blood ~= false and V.sv_blood ~= false
end

local function ensureFolder()
	if folder and folder.Parent then return folder end
	folder = Instance.new("Folder")
	folder.Name = "GlacierGore"
	folder.Parent = Workspace
	return folder
end

-- What a splash may land on: the world, not bodies, effects or itself.
local params = RaycastParams.new()
params.FilterType = Enum.RaycastFilterType.Exclude
params.RespectCanCollide = true
local filterAt = 0
local function refreshFilter()
	if os.clock() - filterAt < 1 then return end
	filterAt = os.clock()
	local list = { ensureFolder() }
	local cam = Workspace.CurrentCamera
	if cam then table.insert(list, cam) end
	for _, child in ipairs(Workspace:GetChildren()) do
		local name = child.Name
		if name == "NPCs" or name == "BulletFX" or name == "Ragdolls" or name:sub(-7) == "RawBody"
			or child:GetAttribute("GlacierLoose") == true then
			table.insert(list, child)
		end
	end
	params.FilterDescendantsInstances = list
end

-- What colour the body hit bleeds, or nil when it does not: up from the
-- part that was hit, a TrainingDummy tag or a NoBlood attribute stops it, a
-- BloodColor attribute colours it.
local function bloodOf(inst)
	local node = inst
	while node and node ~= Workspace do
		if CollectionService:HasTag(node, "TrainingDummy") or node:GetAttribute("NoBlood") == true then
			return nil
		end
		local c = node:GetAttribute("BloodColor")
		if typeof(c) == "Color3" then return c end
		node = node.Parent
	end
	return BLOOD
end

-- The part of the body at `pos`, met along `dir` -- whatever it is.
local whoParams = RaycastParams.new()
whoParams.FilterType = Enum.RaycastFilterType.Exclude
local function bodyAt(pos, dir)
	local list = { ensureFolder() }
	local cam = Workspace.CurrentCamera
	if cam then table.insert(list, cam) end
	local fx = Workspace:FindFirstChild("BulletFX")
	if fx then table.insert(list, fx) end
	whoParams.FilterDescendantsInstances = list
	local hit = Workspace:Raycast(pos - dir * 1.2, dir * 2.4, whoParams)
	return hit and hit.Instance or nil
end

-- What moves (a door, a lift, anything loose) is no place for blood: the
-- mark would be left hanging where the surface was.
local function moves(inst)
	if not inst:IsA("BasePart") or not inst.Anchored then return true end
	local node = inst
	while node and node ~= Workspace do
		if CollectionService:HasTag(node, "Mover") then return true end
		node = node.Parent
	end
	return false
end

--=====================================================================
-- MARKS
--=====================================================================
-- Laid with Player/SurfaceMark: cropped to the surface, and a splash near
-- a corner carries on across the floor or round the edge.

local function remember(mark)
	table.insert(marks, mark)
	local max = math.max(math.floor(tonumber(Config.Values.cl_blood_max) or 60), 1)
	while #marks > max do
		local old = table.remove(marks, 1)
		SurfaceMark.Destroy(old.rec)
	end
end

-- Without a picture: round blobs in the picture's space (-1..1, up is +y)
-- -- a splash flung toward +x, with droplets and streaks.
local function splashBlobs(colour)
	local list = {}
	local function add(x, y, w, h, rot, alpha)
		table.insert(list, { x = x, y = y, w = w, h = h, rot = rot, alpha = alpha,
			color = colour:Lerp(Color3.new(0, 0, 0), math.random() * 0.25) })
	end
	local cx = -0.3 + math.random() * 0.1
	add(cx, 0, 0.68, 0.6, math.random(0, 180), 0.05)
	add(cx + 0.08, 0.06, 0.44, 0.44, 0, 0.1)
	for _ = 1, math.random(8, 13) do
		local ang = (math.random() - 0.5) * 1.4
		local d = 0.32 + math.random() * 0.6
		local r = 0.04 + math.random() * 0.09
		add(cx + math.cos(ang) * d, math.sin(ang) * d, r, r, 0, 0.1)
	end
	for _ = 1, math.random(3, 5) do
		local ang = (math.random() - 0.5) * 0.7
		local d = 0.4 + math.random() * 0.3
		local len = 0.24 + math.random() * 0.28
		add(cx + math.cos(ang) * (d + len / 2), math.sin(ang) * (d + len / 2), len, 0.05, math.deg(ang), 0.15)
	end
	return list
end

local function poolBlobs(colour)
	local list = {}
	local function add(x, y, w, h, rot, alpha)
		table.insert(list, { x = x, y = y, w = w, h = h, rot = rot, alpha = alpha, color = colour })
	end
	add(0, 0, 1.72, 1.6, math.random(0, 180), 0.05)
	add((math.random() - 0.5) * 0.4, (math.random() - 0.5) * 0.4, 1.2, 1.32, math.random(0, 180), 0.05)
	add(0, 0, 0.9, 0.84, 0, 0.35)
	return list
end

local function placeable(inst)
	return not moves(inst)
end

-- A splash on a surface: `along` is the way it was flung.
local function splashAt(pos, normal, along, size, colour, onPart)
	local image = splashImage()
	local rec = SurfaceMark.Place({
		part = onPart, point = pos, normal = normal, size = size, along = along,
		image = image, blobs = not image and splashBlobs(colour) or nil,
		color = colour, alpha = 0.97, fold = true,
		params = params, markable = placeable, parent = ensureFolder(), name = "Blood",
	})
	if rec then remember({ rec = rec, born = os.clock(), on = onPart }) end
end

--=====================================================================
-- API
--=====================================================================

-- A round met a body at `pos`, going `dir`, doing `damage`.
-- For the ragdoll's gore (Player/Ragdoll): whether blood is shown at all,
-- the colour a body bleeds (nil: it doesn't), and a splash picture.
function Gore.On() return on() end
function Gore.ColourOf(inst) return bloodOf(inst) end
function Gore.Image() return splashImage() end

function Gore.BodyHit(pos, dir, damage)
	if not on() or typeof(pos) ~= "Vector3" or typeof(dir) ~= "Vector3" or dir.Magnitude < 1e-3 then return end
	-- A shotgun's nine pellets do not paint nine splashes in one frame.
	local now = os.clock()
	if now ~= lastSplashAt then lastSplashAt, splashesThisFrame = now, 0 end
	if splashesThisFrame >= 3 then return end
	splashesThisFrame += 1

	dir = dir.Unit
	local colour = bloodOf(bodyAt(pos, dir))
	if not colour then return end
	refreshFilter()
	damage = tonumber(damage) or 30
	local wall = Workspace:Raycast(pos + dir * 0.6, dir * SPRAY, params)
	if wall and wall.Instance and wall.Instance.Transparency < 0.9 and not moves(wall.Instance) then
		local dist = (wall.Position - pos).Magnitude
		local size = math.clamp(1.1 + damage / 45, 1.1, 3.4) * (1 + dist * 0.07) * (0.85 + math.random() * 0.3)
		splashAt(wall.Position, wall.Normal, dir, size, colour, wall.Instance)
	end
	-- Drips on the floor below, now and then.
	if math.random() < 0.45 then
		local down = Workspace:Raycast(pos, Vector3.new(0, -12, 0), params)
		if down and down.Normal.Y > 0.5 and not moves(down.Instance) then
			local flat = Vector3.new(dir.X, 0, dir.Z)
			splashAt(down.Position, down.Normal, flat.Magnitude > 1e-3 and flat or Vector3.xAxis,
				0.6 + math.random() * 0.5, colour, down.Instance)
		end
	end
end

-- A body died: once it has landed, a pool spreads out under it.
-- `where` gives where it lies now (its ragdoll's torso), or nil.
function Gore.Pool(puppet, where)
	if not on() then return end
	local colour = bloodOf(puppet)
	if not colour then return end
	task.delay(1.3, function()
		if not on() then return end
		local ok, pos = pcall(function()
			if where then return where() end
			return puppet and puppet.Parent and puppet:GetPivot().Position
		end)
		if not ok or typeof(pos) ~= "Vector3" then return end
		refreshFilter()
		local floor = Workspace:Raycast(pos + Vector3.new(0, 1, 0), Vector3.new(0, -8, 0), params)
		if not (floor and floor.Normal.Y > 0.6) or moves(floor.Instance) then return end
		local size = 3 + math.random() * 1.6
		local id = idOf(Images.pool)
		local rec = SurfaceMark.Place({
			part = floor.Instance, point = floor.Position, normal = floor.Normal, size = size,
			along = Vector3.new(math.random() - 0.5, 0, math.random() - 0.5),
			image = id, blobs = not id and poolBlobs(colour) or nil,
			color = colour, alpha = 0.97, fold = false, grow = POOL_GROW,
			params = params, markable = placeable, parent = ensureFolder(), name = "BloodPool",
		})
		if rec then remember({ rec = rec, born = os.clock(), on = floor.Instance }) end
	end)
end

function Gore.Clear()
	for _, m in ipairs(marks) do SurfaceMark.Destroy(m.rec) end
	table.clear(marks)
end

function Gore.Update()
	if #marks == 0 then return end
	if not on() then
		Gore.Clear()
		return
	end
	local now = os.clock()
	local life = math.max(tonumber(Config.Values.cl_blood_time) or 90, 1)
	-- Oldest first: stop at the first that is not due to fade yet.
	local i = 1
	while i <= #marks do
		local m = marks[i]
		local age = now - m.born
		if age < life then break end
		local t = (age - life) / FADE
		if t >= 1 or not SurfaceMark.Alive(m.rec) then
			SurfaceMark.Destroy(m.rec)
			table.remove(marks, i)
		else
			SurfaceMark.Fade(m.rec, t)
			i += 1
		end
	end
	-- A surface gone (a door opened away, a map changed): its blood goes too.
	sinceCheck += 1
	if sinceCheck >= 60 then
		sinceCheck = 0
		for j = #marks, 1, -1 do
			local m = marks[j]
			if not (m.on and m.on:IsDescendantOf(Workspace)) or not SurfaceMark.Alive(m.rec) then
				SurfaceMark.Destroy(m.rec)
				table.remove(marks, j)
			end
		end
	end
end

return Gore
