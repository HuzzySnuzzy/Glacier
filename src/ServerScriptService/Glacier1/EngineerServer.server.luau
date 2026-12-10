-- Script: EngineerServer
-- Parent: Glacier1
--
-- AN ENGINEER'S DRONES AND TURRETS (docs/CLASSES.md).
--
--   DroneRoute    parts tagged this are the drones' road: points they fly
--                 between. Points within sv_drone_linkrange (or the
--                 point's own LinkRange) that can see each other join up;
--                 Links = "Name, Name" joins named ones whatever the
--                 distance; NoAutoLink = true joins a point only by Links.
--                 A drone flies to the nearest point it can see, along the
--                 route by A*, and off it at the point nearest where it is
--                 going -- or straight there when nothing is in the way.
--   DroneDepot    the base stockpile: Materials (a number). Players
--                 deposit with E: every item whose module says
--                 `material = n` is worth n (DepotAccepts = "ScrapMetal=1,
--                 Wire=2" lists what this one takes instead).
--   DroneStation  where drones live: an engineer's own (placed with
--                 Glacier.PlaceDroneStation, Owner = their UserId) or the
--                 map's (no Owner; Drones = how many). An engineer's has as
--                 many drones as their gear's `drones`.
--   TurretSite    a spot a turret goes: the map's (no Owner: any station
--                 serves it) or one an engineer marked (Glacier.
--                 MarkTurretSite). Cost, BuildTime, Weapon (a weapon module
--                 the turret fires; a light gun when left out), TurretModel
--                 (a model at the ReplicatedStorage root to build; a plain
--                 turret when left out).
--
-- YOUR OWN LOOKS: Models at the ReplicatedStorage root named DroneModel,
-- TurretModel and DroneStationModel replace the plain ones (a pack's
-- Assets can carry them). A turret model has a Model named Head that turns
-- (its PrimaryPart its middle) and an Attachment named Muzzle in it.
--
-- THE JOB: a drone with nothing to do looks for the nearest empty site its
-- station serves that a depot can pay for, flies to that depot, takes the
-- cost, flies to the site and builds the turret (sv_turret_buildtime, less
-- with the owner's buildSpeed), then flies home. An engineer has at most
-- sv_turret_cap turrets (plus gear's `turrets`).
--
-- TURRETS shoot hostile NPCs in range and in sight, never players, with
-- the owner's engineer damage bonus. Drones and turrets are drawn on each
-- client (Player/Drones) from attributes the server sets: one per leg of a
-- flight, not one per frame.

local CollectionService = game:GetService("CollectionService")
local Players           = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config    = require(ReplicatedStorage:WaitForChild("Config"))
local GameClock = require(ReplicatedStorage:WaitForChild("GameClock"))
local Classes   = require(ReplicatedStorage:WaitForChild("Classes"))
local ItemRegistry = require(ReplicatedStorage:WaitForChild("ItemRegistry"))
local Glacier   = require(ReplicatedStorage:WaitForChild("Glacier"))
local Registry  = require(script.Parent:WaitForChild("Registry"))

local TAG = {
	route = "DroneRoute",
	depot = "DroneDepot",
	station = "DroneStation",
	site = "TurretSite",
	drone = "GlacierDrone",
	turret = "GlacierTurret",
}

local function num(name, fallback)
	return tonumber(Config.Values[name]) or fallback
end

local function inWorld(inst)
	return inst and inst:IsDescendantOf(workspace)
end

local function posOf(inst)
	if inst:IsA("BasePart") then return inst.Position end
	if inst:IsA("Model") then return inst:GetPivot().Position end
	return nil
end

local function tagged(tag)
	local out = {}
	for _, inst in ipairs(CollectionService:GetTagged(tag)) do
		if inWorld(inst) and posOf(inst) then table.insert(out, inst) end
	end
	return out
end

local function ownerOf(inst)
	local id = inst:GetAttribute("Owner")
	if id == nil then return nil end
	return Players:GetPlayerByUserId(tonumber(id) or 0)
end

local function folderOf(name)
	local f = workspace:FindFirstChild(name)
	if not f then
		f = Instance.new("Folder")
		f.Name = name
		f.Parent = workspace
	end
	return f
end

local function isEngineer(plr)
	return Classes.Bonus(plr, "engineer", "drones") > 0 or Classes.Bonus(plr, "engineer", "turrets") > 0
end

--=====================================================================
-- THE ROUTE: points, links, A*
--=====================================================================

-- What a flight's line of sight ignores: anything that flies or is
-- carried, and the route points themselves (often small parts).
local function sightParams()
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local list = {}
	for _, name in ipairs({ "Drones", "Turrets", "NPCs", "BulletFX" }) do
		local f = workspace:FindFirstChild(name)
		if f then table.insert(list, f) end
	end
	for _, plr in ipairs(Players:GetPlayers()) do
		local body = workspace:FindFirstChild(plr.UserId .. "RawBody")
		if body then table.insert(list, body) end
	end
	for _, tag in ipairs({ TAG.route, TAG.site, TAG.turret, TAG.station, TAG.depot }) do
		for _, inst in ipairs(CollectionService:GetTagged(tag)) do table.insert(list, inst) end
	end
	params.FilterDescendantsInstances = list
	params.RespectCanCollide = true
	return params
end

local function clear(a, b, params)
	local v = b - a
	if v.Magnitude < 0.05 then return true end
	return workspace:Raycast(a, v, params) == nil
end

local graph = nil          -- { nodes = { {part, pos} }, links = { [i] = { [j] = dist } } }
local graphDirty = true
local graphBuilt = -math.huge

local function markDirty() graphDirty = true end

local function buildGraph()
	local params = sightParams()
	local nodes, byName = {}, {}
	for _, part in ipairs(tagged(TAG.route)) do
		table.insert(nodes, { part = part, pos = posOf(part) })
		byName[part.Name] = byName[part.Name] or {}
		table.insert(byName[part.Name], #nodes)
	end
	local links = {}
	for i = 1, #nodes do links[i] = {} end
	local function join(i, j)
		if i == j then return end
		local d = (nodes[i].pos - nodes[j].pos).Magnitude
		links[i][j], links[j][i] = d, d
	end
	local defaultRange = num("sv_drone_linkrange", 40)
	for i = 1, #nodes do
		local a = nodes[i]
		local named = a.part:GetAttribute("Links")
		if type(named) == "string" then
			for name in named:gmatch("[^,]+") do
				for _, j in ipairs(byName[name:match("^%s*(.-)%s*$")] or {}) do join(i, j) end
			end
		end
		if a.part:GetAttribute("NoAutoLink") ~= true then
			local range = tonumber(a.part:GetAttribute("LinkRange")) or defaultRange
			for j = i + 1, #nodes do
				local b = nodes[j]
				if b.part:GetAttribute("NoAutoLink") ~= true and (a.pos - b.pos).Magnitude <= range
					and clear(a.pos, b.pos, params) then
					join(i, j)
				end
			end
		end
	end
	graph = { nodes = nodes, links = links }
	graphDirty = false
	graphBuilt = GameClock.Now()
end

local function getGraph()
	if not graph or (graphDirty and GameClock.Now() - graphBuilt > 1) then buildGraph() end
	return graph
end

for _, tag in ipairs({ TAG.route }) do
	CollectionService:GetInstanceAddedSignal(tag):Connect(markDirty)
	CollectionService:GetInstanceRemovedSignal(tag):Connect(markDirty)
end

-- The route point nearest `pos` that it can see (or, when none can be seen,
-- the nearest at all).
local function nearestNode(g, pos, params)
	local best, bestD, seen, seenD = nil, math.huge, nil, math.huge
	for i, n in ipairs(g.nodes) do
		local d = (n.pos - pos).Magnitude
		if d < bestD then best, bestD = i, d end
		if d < seenD and clear(pos, n.pos, params) then seen, seenD = i, d end
	end
	return seen or best
end

local function astar(g, start, goal)
	if start == goal then return { start } end
	local open, came = { [start] = true }, {}
	local gScore, fScore = { [start] = 0 }, {}
	local goalPos = g.nodes[goal].pos
	fScore[start] = (g.nodes[start].pos - goalPos).Magnitude
	while next(open) do
		local current, best = nil, math.huge
		for i in pairs(open) do
			if fScore[i] < best then current, best = i, fScore[i] end
		end
		if current == goal then
			local path = { goal }
			while came[current] do
				current = came[current]
				table.insert(path, 1, current)
			end
			return path
		end
		open[current] = nil
		for j, d in pairs(g.links[current]) do
			local tentative = gScore[current] + d
			if tentative < (gScore[j] or math.huge) then
				came[j] = current
				gScore[j] = tentative
				fScore[j] = tentative + (g.nodes[j].pos - goalPos).Magnitude
				open[j] = true
			end
		end
	end
	return nil
end

-- The points a flight from `from` to `to` passes, `to` last.
local function routeBetween(from, to)
	local params = sightParams()
	if clear(from, to, params) then return { to } end
	local g = getGraph()
	if #g.nodes == 0 then return { to } end
	local a, b = nearestNode(g, from, params), nearestNode(g, to, params)
	local path = a and b and astar(g, a, b)
	local out = {}
	if path then
		for _, i in ipairs(path) do table.insert(out, g.nodes[i].pos) end
	end
	table.insert(out, to)
	return out
end

--=====================================================================
-- MODELS: drones, turrets, sites, stations (a default each)
--=====================================================================

local function plainPart(name, size, color, parent)
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.Color = color
	p.Material = Enum.Material.Metal
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = parent
	return p
end

local function fromTemplate(name)
	local m = type(name) == "string" and ReplicatedStorage:FindFirstChild(name)
	if m and m:IsA("Model") then
		local copy = m:Clone()
		for _, d in ipairs(copy:GetDescendants()) do
			if d:IsA("BasePart") then d.Anchored = true end
		end
		if not copy.PrimaryPart then copy.PrimaryPart = copy:FindFirstChildWhichIsA("BasePart", true) end
		if copy.PrimaryPart then return copy end
		copy:Destroy()
	end
	return nil
end

local function makeDrone(at)
	local model = fromTemplate("DroneModel")
	if not model then
		model = Instance.new("Model")
		model.Name = "Drone"
		local body = plainPart("Body", Vector3.new(1.6, 0.5, 1.6), Color3.fromRGB(70, 75, 85), model)
		local eye = plainPart("Eye", Vector3.new(0.4, 0.2, 0.1), Color3.fromRGB(255, 190, 70), model)
		eye.Material = Enum.Material.Neon
		eye.CFrame = CFrame.new(0, 0, -0.82)
		for i, offset in ipairs({ Vector3.new(1, 0.25, 1), Vector3.new(-1, 0.25, 1),
			Vector3.new(1, 0.25, -1), Vector3.new(-1, 0.25, -1) }) do
			local rotor = plainPart("Rotor" .. i, Vector3.new(0.1, 0.9, 0.9), Color3.fromRGB(40, 40, 45), model)
			rotor.Shape = Enum.PartType.Cylinder
			rotor.Transparency = 0.4
			rotor.CFrame = CFrame.new(offset) * CFrame.Angles(0, 0, math.rad(90))
		end
		model.PrimaryPart = body
	end
	model:PivotTo(CFrame.new(at))
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("BasePart") then
			d.CanCollide = false
			d.CanQuery = false
			d.CanTouch = false
		end
	end
	CollectionService:AddTag(model, TAG.drone)
	model.Parent = folderOf("Drones")
	return model
end

-- A turret: a Base that stays and a Head model (with a Muzzle attachment)
-- the clients turn towards what it aims at.
local function makeTurret(site)
	local named = site:GetAttribute("TurretModel")
	local model = fromTemplate((type(named) == "string" and named ~= "") and named or "TurretModel")
	-- Stood on the site's floor, turned as the site is turned.
	local cf = site:IsA("BasePart") and site.CFrame or site:GetPivot()
	local _, yaw = cf:ToEulerAnglesYXZ()
	local floor = cf.Position - Vector3.new(0, site:IsA("BasePart") and site.Size.Y / 2 or 0, 0)
	local footing = CFrame.new(floor) * CFrame.Angles(0, yaw, 0)
	if not model then
		model = Instance.new("Model")
		model.Name = "Turret"
		local base = plainPart("Base", Vector3.new(1.2, 2.4, 2.4), Color3.fromRGB(60, 64, 72), model)
		base.Shape = Enum.PartType.Cylinder
		base.CFrame = CFrame.new(0, 0.6, 0) * CFrame.Angles(0, 0, math.rad(90))
		base.CanQuery = true
		local head = Instance.new("Model")
		head.Name = "Head"
		head.Parent = model
		local box = plainPart("Housing", Vector3.new(1.6, 1.1, 1.8), Color3.fromRGB(90, 96, 108), head)
		box.CFrame = CFrame.new(0, 1.85, 0)
		local barrel = plainPart("Barrel", Vector3.new(0.3, 0.3, 1.6), Color3.fromRGB(35, 35, 40), head)
		barrel.CFrame = CFrame.new(0, 1.85, -1.6)
		local lens = plainPart("Lens", Vector3.new(0.5, 0.25, 0.1), Color3.fromRGB(255, 80, 60), head)
		lens.Material = Enum.Material.Neon
		lens.CFrame = CFrame.new(0, 2.15, -0.92)
		local muzzle = Instance.new("Attachment")
		muzzle.Name = "Muzzle"
		muzzle.Position = Vector3.new(0, 0, -0.85)
		muzzle.Parent = barrel
		head.PrimaryPart = box
		model.PrimaryPart = base
		-- Its pivot on the ground under it, upright: the footing goes there.
		base.PivotOffset = base.CFrame:Inverse()
	end
	model:PivotTo(footing)
	CollectionService:AddTag(model, TAG.turret)
	model.Parent = folderOf("Turrets")
	return model
end

local function makeSite(plr, position)
	local p = plainPart("TurretSite", Vector3.new(3, 0.2, 3), Color3.fromRGB(255, 200, 60), nil)
	p.Material = Enum.Material.Neon
	p.Transparency = 0.6
	p.CFrame = CFrame.new(position + Vector3.new(0, 0.1, 0))
	p:SetAttribute("Owner", plr.UserId)
	p:SetAttribute("EngineerMade", true)
	CollectionService:AddTag(p, TAG.site)
	p.Parent = folderOf("Turrets")
	return p
end

local function makeStation(plr, cf)
	local model = fromTemplate("DroneStationModel")
	if not model then
		model = Instance.new("Model")
		model.Name = "DroneStation"
		local pad = plainPart("Pad", Vector3.new(4, 0.4, 4), Color3.fromRGB(55, 60, 70), model)
		pad.CFrame = CFrame.new(0, 0.2, 0)
		pad.CanCollide = true
		pad.CanQuery = true
		local ring = plainPart("Ring", Vector3.new(0.2, 3, 3), Color3.fromRGB(255, 190, 70), model)
		ring.Shape = Enum.PartType.Cylinder
		ring.Material = Enum.Material.Neon
		ring.CFrame = CFrame.new(0, 0.45, 0) * CFrame.Angles(0, 0, math.rad(90))
		model.PrimaryPart = pad
		pad.PivotOffset = pad.CFrame:Inverse()
	end
	model:PivotTo(cf)
	model:SetAttribute("Owner", plr.UserId)
	model:SetAttribute("EngineerMade", true)
	CollectionService:AddTag(model, TAG.station)
	model.Parent = folderOf("Drones")
	return model
end

--=====================================================================
-- DEPOTS
--=====================================================================

local function stockOf(depot) return tonumber(depot:GetAttribute("Materials")) or 0 end

local function setStock(depot, n)
	depot:SetAttribute("Materials", math.max(math.floor(n + 0.5), 0))
end

-- What a depot takes: { [itemClass] = worth }.
local function acceptsOf(depot)
	local list = depot:GetAttribute("DepotAccepts")
	local out = {}
	if type(list) == "string" and list:match("%S") then
		for entry in list:gmatch("[^,]+") do
			local name, worth = entry:match("^%s*([%w_]+)%s*=?%s*([%d%.]*)%s*$")
			if name then out[name] = tonumber(worth) or 1 end
		end
		return out
	end
	for class, stats in pairs(ItemRegistry.All()) do
		if type(stats) == "table" and tonumber(stats.material) then
			out[class] = tonumber(stats.material)
		end
	end
	return out
end

local function deposit(plr, depot)
	local worth = 0
	local names = {}
	for class, value in pairs(acceptsOf(depot)) do
		local have = Glacier.CountItem(plr, class)
		if have > 0 then
			local taken = Glacier.TakeItem(plr, class, have)
			if taken > 0 then
				worth += taken * value
				table.insert(names, ("%s x%d"):format(class, taken))
			end
		end
	end
	if worth > 0 then
		setStock(depot, stockOf(depot) + worth)
		table.sort(names)
		Glacier.Tell(plr, ("Deposited %s (+%d materials, %d in store)")
			:format(table.concat(names, ", "), worth, stockOf(depot)))
	else
		Glacier.Tell(plr, "Nothing to deposit -- this takes building materials", true)
	end
end

local function setUpDepot(depot)
	if depot:GetAttribute("Materials") == nil then depot:SetAttribute("Materials", 0) end
	if not CollectionService:HasTag(depot, "GlacierUse") then
		CollectionService:AddTag(depot, "GlacierUse")
	end
	if depot:GetAttribute("UseVerb") == nil then depot:SetAttribute("UseVerb", "Deposit materials") end
	if depot:GetAttribute("UseLabel") == nil then depot:SetAttribute("UseLabel", "Depot") end
end

for _, depot in ipairs(CollectionService:GetTagged(TAG.depot)) do setUpDepot(depot) end
CollectionService:GetInstanceAddedSignal(TAG.depot):Connect(setUpDepot)

Glacier.On("Used", function(plr, inst)
	local node = inst
	while node and node ~= workspace do
		if CollectionService:HasTag(node, TAG.depot) then
			deposit(plr, node)
			return
		end
		node = node.Parent
	end
end)

-- The nearest depot to `pos` holding at least `cost`, or nil.
local function depotFor(pos, cost)
	local best, bestD = nil, math.huge
	for _, depot in ipairs(tagged(TAG.depot)) do
		if stockOf(depot) >= cost then
			local d = (posOf(depot) - pos).Magnitude
			if d < bestD then best, bestD = depot, d end
		end
	end
	return best
end

--=====================================================================
-- SITES, TURRETS, CAPS
--=====================================================================

local turretOfSite = {}   -- [site] = turret model
local reserved = {}       -- [site] = drone

local function capOf(plr)
	return math.max(math.floor(num("sv_turret_cap", 2) + Classes.Bonus(plr, "engineer", "turrets") + 0.5), 0)
end

-- An engineer's turrets: built, being built, and sites waiting.
local function countOwned(plr)
	local n = 0
	for _, site in ipairs(tagged(TAG.site)) do
		if ownerOf(site) == plr then n += 1 end
	end
	return n
end

local function costOf(site)
	local cost = tonumber(site:GetAttribute("Cost"))
	if cost and cost > 0 then return cost end
	return num("sv_turret_cost", 5)
end

-- The nearest empty site this station serves.
local function siteFor(station)
	local owner = ownerOf(station)
	local from = posOf(station)
	local best, bestD = nil, math.huge
	for _, site in ipairs(tagged(TAG.site)) do
		local siteOwner = site:GetAttribute("Owner")
		local mine = siteOwner == nil or (owner ~= nil and ownerOf(site) == owner)
		if mine and not turretOfSite[site] and not reserved[site] then
			local d = (posOf(site) - from).Magnitude
			if d < bestD then best, bestD = site, d end
		end
	end
	return best
end

--=====================================================================
-- DRONES
--=====================================================================

local drones = {}   -- [model] = { station, pos, busy }

-- Fly a drone through `points`, one leg at a time; false when it was
-- removed on the way.
local function fly(drone, points)
	local rec = drones[drone]
	for _, target in ipairs(points) do
		if not (rec and drone.Parent) then return false end
		local to = target
		local dist = (to - rec.pos).Magnitude
		local speed = math.max(num("sv_drone_speed", 22), 1)
		local seconds = dist / speed
		if seconds > 0.02 then
			drone:SetAttribute("FlyFrom", rec.pos)
			drone:SetAttribute("FlyTo", to)
			drone:SetAttribute("FlyStart", GameClock.Shared())   -- the same clock on every client
			drone:SetAttribute("FlyTime", seconds)
			GameClock.Wait(seconds)
			if not drone.Parent then return false end
			drone:PivotTo(CFrame.lookAt(to, to + (to - rec.pos) * Vector3.new(1, 0, 1) + Vector3.new(0, 0, 1e-3)))
		end
		rec.pos = to
	end
	return true
end

local HOVER = Vector3.new(0, 3, 0)

-- The turret on a site, now. TurretBuilt on the site says it stands: a
-- save keeps it, and a map can set it to start with one built.
local function putTurret(site)
	local turret = makeTurret(site)
	turret:SetAttribute("Owner", site:GetAttribute("Owner"))
	turret:SetAttribute("Weapon", site:GetAttribute("Weapon"))
	turretOfSite[site] = turret
	site:SetAttribute("TurretBuilt", true)
	if site:IsA("BasePart") and site.Name == "TurretSite" and site:GetAttribute("Owner") ~= nil then
		site.Transparency = 1
	end
	return turret
end

local function buildAt(drone, site, owner)
	local seconds = (tonumber(site:GetAttribute("BuildTime")) or num("sv_turret_buildtime", 6))
		/ math.max(1 + Classes.Bonus(owner, "engineer", "buildSpeed"), 0.1)
	site:SetAttribute("Building", true)
	drone:SetAttribute("Building", true)
	local steps = math.max(math.floor(seconds / 0.25), 1)
	for i = 1, steps do
		GameClock.Wait(seconds / steps)
		if not (drone.Parent and site.Parent) then
			if site.Parent then
				site:SetAttribute("Building", nil)
				site:SetAttribute("BuildProgress", nil)
			end
			return false
		end
		site:SetAttribute("BuildProgress", i / steps)
	end
	drone:SetAttribute("Building", nil)
	site:SetAttribute("Building", nil)
	site:SetAttribute("BuildProgress", nil)
	putTurret(site)
	return true
end

-- One drone's life: find work, do it, go home, again.
local function droneLoop(drone)
	local rec = drones[drone]
	while rec and drone.Parent and rec.station.Parent do
		local station = rec.station
		local owner = ownerOf(station)
		local home = posOf(station) + HOVER
		local site = siteFor(station)
		local depot = site and depotFor(rec.pos, costOf(site))
		if site and depot then
			reserved[site] = drone
			local ok = fly(drone, routeBetween(rec.pos, posOf(depot) + HOVER))
			-- Paid for at the depot: if it was emptied meanwhile, try again.
			if ok and stockOf(depot) >= costOf(site) and site.Parent and not turretOfSite[site] then
				setStock(depot, stockOf(depot) - costOf(site))
				drone:SetAttribute("Carrying", true)
				ok = fly(drone, routeBetween(rec.pos, posOf(site) + HOVER))
				if ok and site.Parent then
					buildAt(drone, site, owner)
				elseif depot.Parent then
					setStock(depot, stockOf(depot) + costOf(site))   -- never built: given back
				end
				drone:SetAttribute("Carrying", nil)
			end
			reserved[site] = nil
			if drone.Parent then fly(drone, routeBetween(rec.pos, home)) end
		else
			if (rec.pos - home).Magnitude > 1 then fly(drone, routeBetween(rec.pos, home)) end
			GameClock.Wait(1.5)
		end
	end
	drones[drone] = nil
	if drone.Parent then drone:Destroy() end
end

local stationDrones = {}   -- [station] = { drone models }

local function wantedDrones(station)
	local owner = ownerOf(station)
	if station:GetAttribute("Owner") == nil then
		return math.max(math.floor(tonumber(station:GetAttribute("Drones")) or 1), 0)
	end
	if not owner then return 0 end
	return math.max(math.floor(Classes.Bonus(owner, "engineer", "drones") + 0.5), 0)
end

local function refreshStation(station)
	local list = stationDrones[station] or {}
	stationDrones[station] = list
	for i = #list, 1, -1 do
		if not list[i].Parent then table.remove(list, i) end
	end
	local want = inWorld(station) and wantedDrones(station) or 0
	while #list < want do
		local at = posOf(station) + HOVER
		local drone = makeDrone(at)
		drone:SetAttribute("Owner", station:GetAttribute("Owner"))
		drones[drone] = { station = station, pos = at }
		table.insert(list, drone)
		task.spawn(droneLoop, drone)
	end
	while #list > want do
		local drone = table.remove(list)
		drones[drone] = nil
		drone:Destroy()
	end
end

--=====================================================================
-- TURRETS SHOOT
--=====================================================================

local DEFAULT_TURRET = {
	name = "Turret",
	class = "engineer",
	damage = 10,
	range = 160,
	fireRate = 360,
	headshotMultiplier = 1.5,
	penetration = 1,
}

local function turretStats(turret)
	local name = turret:GetAttribute("Weapon")
	local stats = type(name) == "string" and name ~= "" and ItemRegistry.Stats(name)
	if type(stats) == "table" then return name, stats end
	return DEFAULT_TURRET.name, DEFAULT_TURRET
end

-- Where it sees from: its Head's middle. The clients turn the head; the
-- server's stays at rest, so a shot leaves from the middle along the aim,
-- as far out as the muzzle sits from it at rest.
local function eyeOf(turret)
	local head = turret:FindFirstChild("Head")
	if head and (head:IsA("Model") or head:IsA("BasePart")) then return posOf(head) end
	return posOf(turret) + Vector3.new(0, 1.8, 0)
end

local function reachOf(turret, eye)
	local att = turret:FindFirstChild("Muzzle", true)
	if att and att:IsA("Attachment") then return (att.WorldPosition - eye).Magnitude end
	return 1.5
end

local function hostile(npc, owner)
	if not npc.alive then return false end
	local def = npc.def or {}
	if def.hostile == false or npc.ignorePlayers then return false end
	if def.team and owner and owner.Team and owner.Team.Name == def.team then return false end
	return true
end

local nextShot = {}   -- [turret] = game time

local function turretThink(turret, now, params)
	local api = Registry.NPC
	local ws = Registry.WeaponServer
	if not (api and ws and api.List) then return end
	local owner = ownerOf(turret)
	local name, stats = turretStats(turret)
	local range = tonumber(stats.range) or 160
	local eye = eyeOf(turret)
	local best, bestD, bestPos = nil, range, nil
	for _, npc in ipairs(api.List()) do
		if hostile(npc, owner) and npc.model and npc.model.Parent then
			local root = npc.model:FindFirstChild("HumanoidRootPart") or npc.model.PrimaryPart
			local at = root and root.Position
			if at then
				local d = (at - eye).Magnitude
				if d < bestD and clear(eye, at, params) then best, bestD, bestPos = npc, d, at end
			end
		end
	end
	if not best then
		turret:SetAttribute("AimAt", nil)
		return
	end
	turret:SetAttribute("AimAt", bestPos)
	if now < (nextShot[turret] or 0) then return end
	nextShot[turret] = now + 60 / math.max(tonumber(stats.fireRate) or 360, 1)
	local dir = (bestPos - eye).Unit
	local from = eye + dir * reachOf(turret, eye)
	local spread = math.rad(1.2)
	dir = (CFrame.lookAt(Vector3.zero, dir) * CFrame.Angles(
		(math.random() - 0.5) * spread, (math.random() - 0.5) * spread, 0)).LookVector
	ws.ShootFrom(turret, name, from, dir, {
		stats = stats,
		noPlayers = true,
		damageScale = owner and Classes.DamageScale(owner, { class = "engineer" }) or 1,
		through = function(model)
			local npc = api.Of and api.Of(model)
			return npc ~= nil and not hostile(npc, owner)
		end,
	})
	local sounds = stats.sounds
	local key = sounds and sounds.Fire and sounds.Fire.netKey or "fire_default"
	Glacier.SoundKeyAt(key, from)
end

task.spawn(function()
	while true do
		GameClock.Wait(0.1)
		local list = tagged(TAG.turret)
		if #list > 0 then
			local params = sightParams()
			local now = GameClock.Now()
			for _, turret in ipairs(list) do
				local ok, err = pcall(turretThink, turret, now, params)
				if not ok then warn("[Engineer] turret: " .. tostring(err)) end
			end
		end
	end
end)

--=====================================================================
-- KEEPING UP: stations, sites, owners
--=====================================================================

task.spawn(function()
	while true do
		for _, station in ipairs(CollectionService:GetTagged(TAG.station)) do
			refreshStation(station)
		end
		for station, list in pairs(stationDrones) do
			if not inWorld(station) then
				for _, drone in ipairs(list) do
					drones[drone] = nil
					drone:Destroy()
				end
				stationDrones[station] = nil
			end
		end
		for site, turret in pairs(turretOfSite) do
			if not inWorld(site) then
				if turret.Parent then turret:Destroy() end
				turretOfSite[site] = nil
			elseif not turret.Parent then
				turretOfSite[site] = nil
				site:SetAttribute("TurretBuilt", nil)
				if site:IsA("BasePart") and site.Name == "TurretSite" and site:GetAttribute("Owner") ~= nil then
					site.Transparency = 0.6
				end
			end
		end
		-- Sites that say a turret stands on them (a save, a map) get it.
		for _, site in ipairs(tagged(TAG.site)) do
			if site:GetAttribute("TurretBuilt") == true and not turretOfSite[site] and not reserved[site] then
				putTurret(site)
			end
		end
		GameClock.Wait(1)
	end
end)

-- An engineer who leaves takes the station and sites this script made for
-- them (and the turrets on them). Ones a pack built -- a saved build -- stay
-- in the world, idle until their engineer is back.
Players.PlayerRemoving:Connect(function(plr)
	for _, tag in ipairs({ TAG.station, TAG.site }) do
		for _, inst in ipairs(CollectionService:GetTagged(tag)) do
			if inst:GetAttribute("Owner") == plr.UserId and inst:GetAttribute("EngineerMade") == true then
				local turret = turretOfSite[inst]
				if turret then turret:Destroy() end
				turretOfSite[inst] = nil
				inst:Destroy()
			end
		end
	end
end)

--=====================================================================
-- API (Registry.Engineer; Glacier.PlaceDroneStation and friends)
--=====================================================================

local API = {}

-- An engineer's drone station at `cf`. Returns it, or nil and why.
function API.PlaceStation(plr, cf)
	if typeof(cf) == "Vector3" then cf = CFrame.new(cf) end
	if typeof(cf) ~= "CFrame" then return nil, "no place given" end
	if not isEngineer(plr) then return nil, "Only an engineer can place a drone station" end
	local have = 0
	for _, station in ipairs(CollectionService:GetTagged(TAG.station)) do
		if station:GetAttribute("Owner") == plr.UserId then have += 1 end
	end
	if have >= num("sv_drone_stations", 1) then return nil, "You already have a drone station" end
	local station = makeStation(plr, cf)
	refreshStation(station)
	return station
end

-- Whether `plr` may have one more: "station" or "site". true, or false and
-- why -- for a pack that builds them itself (asked before it does).
function API.Can(plr, kind)
	if not isEngineer(plr) then
		return false, kind == "station" and "Only an engineer can place a drone station"
			or "Only an engineer can mark a turret site"
	end
	if kind == "station" then
		local have = 0
		for _, station in ipairs(CollectionService:GetTagged(TAG.station)) do
			if station:GetAttribute("Owner") == plr.UserId then have += 1 end
		end
		if have >= num("sv_drone_stations", 1) then return false, "You already have a drone station" end
		return true
	end
	if countOwned(plr) >= capOf(plr) then
		return false, ("You have all your turrets (%d) -- remove one first"):format(capOf(plr))
	end
	return true
end

-- A model or part a pack built, made an engineer's station or turret site
-- (kind "station" | "site"): tagged, and theirs by Owner. No checks here --
-- Can first.
function API.Adopt(inst, kind, ownerId)
	if typeof(inst) ~= "Instance" then return false end
	if ownerId ~= nil then inst:SetAttribute("Owner", ownerId) end
	CollectionService:AddTag(inst, kind == "station" and TAG.station or TAG.site)
	return true
end

-- A turret site an engineer marks at `position`. Returns it, or nil and why.
function API.MarkSite(plr, position)
	if typeof(position) == "CFrame" then position = position.Position end
	if typeof(position) ~= "Vector3" then return nil, "no place given" end
	if not isEngineer(plr) then return nil, "Only an engineer can mark a turret site" end
	if countOwned(plr) >= capOf(plr) then
		return nil, ("You have all your turrets (%d) -- remove one first"):format(capOf(plr))
	end
	for _, site in ipairs(tagged(TAG.site)) do
		if (posOf(site) - position).Magnitude < 3 then return nil, "Too close to another turret" end
	end
	return makeSite(plr, position)
end

-- Takes a site away, and its turret.
function API.RemoveSite(site)
	if not (typeof(site) == "Instance" and CollectionService:HasTag(site, TAG.site)) then return false end
	local turret = turretOfSite[site]
	if turret then turret:Destroy() end
	turretOfSite[site] = nil
	reserved[site] = nil
	site:Destroy()
	return true
end

-- The site (and turret) of an engineer nearest `position`, within `radius`.
function API.SiteNear(plr, position, radius)
	local best, bestD = nil, radius or 6
	for _, site in ipairs(tagged(TAG.site)) do
		if plr == nil or ownerOf(site) == plr then
			local d = (posOf(site) - position).Magnitude
			if d < bestD then best, bestD = site, d end
		end
	end
	return best
end

function API.Stock(depot) return stockOf(depot) end
function API.AddStock(depot, n)
	setStock(depot, stockOf(depot) + (tonumber(n) or 0))
	return stockOf(depot)
end
function API.Deposit(plr, depot) deposit(plr, depot) end
function API.Route(from, to) return routeBetween(from, to) end
function API.Cap(plr) return capOf(plr), countOwned(plr) end

Registry.Engineer = API

--=====================================================================
-- CONSOLE
--=====================================================================

local F = Config.FCVAR

Config.Command("drone_status", {
	args = {},
	flag = F.REPLICATED,
	help = "Drone stations, drones, depots and turrets",
	run = function(ctx)
		local g = getGraph()
		local links = 0
		for _, l in pairs(g.links) do for _ in pairs(l) do links += 1 end end
		ctx.reply(("route: %d points, %d links"):format(#g.nodes, links / 2))
		for _, depot in ipairs(tagged(TAG.depot)) do
			ctx.reply(("depot %s: %d materials"):format(depot:GetFullName(), stockOf(depot)))
		end
		for station, list in pairs(stationDrones) do
			local owner = ownerOf(station)
			ctx.reply(("station %s (%s): %d drones"):format(station.Name, owner and owner.Name or "map", #list))
		end
		local built = 0
		for _ in pairs(turretOfSite) do built += 1 end
		ctx.reply(("%d turret sites, %d turrets built"):format(#tagged(TAG.site), built))
		if ctx.player then
			local cap, have = capOf(ctx.player), countOwned(ctx.player)
			ctx.reply(("you: %d of %d turrets%s"):format(have, cap, isEngineer(ctx.player) and "" or " (not an engineer)"))
		end
	end,
})

Config.Command("depot_give", {
	args = { "amount" },
	flag = F.REPLICATED + F.CHEAT,
	help = "Add materials to every depot",
	run = function(ctx, amount)
		local n = tonumber(amount) or 20
		for _, depot in ipairs(tagged(TAG.depot)) do API.AddStock(depot, n) end
		ctx.reply(("added %d materials to %d depots"):format(n, #tagged(TAG.depot)))
	end,
})

print("[Engineer] ready")
