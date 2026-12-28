-- tools/test_meshes.lua: WALKING ON MESHES (the WalkMesh tag). The real
-- movement, as tools/test_movement.lua runs it, in places made of one mesh: an
-- arch, stairs, walls and ramps of uneven triangles, a room you are thrown
-- about in. What it guards: being pushed out of a hollow you are only standing
-- in, catching on seams, and getting out through a wall.
-- Run by tools/check_place.py; prints FAIL: lines.
--
--   lua5.1 tools/test_meshes.lua <repo root>
--
-- The world, the player and the helpers are test_movement.lua's own: all of it
-- down to its first test is run in front of what stands below HERE.

local tools = (arg[0] or "tools/test_meshes.lua"):match("^(.*)[/\\]") or "."
if not MESH_TESTS then
	local function read(path)
		local f = assert(io.open(path))
		local src = f:read("*a")
		f:close()
		return src
	end
	local world = read(tools .. "/test_movement.lua")
	local tests = read(arg[0])
	local first = assert(world:find("\n%-%-=+\n%-%- WALLS\n"), "test_movement.lua: where its tests begin")
	local _, here = tests:find("\n%-%-=+ HERE =+\n")
	MESH_TESTS = tools
	assert(loadstring(world:sub(1, first) .. tests:sub(here + 1), "@test_meshes.lua (its lines after test_movement.lua's first)"))(...)
	return
end

--===================================== HERE =====================================
local Mesh = dofile(MESH_TESTS .. "/meshworld.lua")(V3, CF)
do
	local parted = cast
	cast = function(p, e, d, params)
		local only = params and params.FilterType == "Include" and params.FilterDescendantsInstances
		local best = parted(p, e, d, params)
		for _, m in ipairs(Mesh.list) do
			local asked = not only
			for _, o in ipairs(only or {}) do asked = asked or o == m end
			if asked then
				local t, n = Mesh.Cast(m, p, e, d)
				if t and (not best or t * d.Magnitude < best.Distance) then
					best = { Instance = m, Distance = t * d.Magnitude, Normal = n, Material = "Rock", Position = p + d * t - vec(0, e.Y, 0) }
				end
			end
		end
		return best
	end
	local bounds = workspace.GetPartBoundsInBox
	workspace.GetPartBoundsInBox = function(w, c, size, op)
		local out = bounds(w, c, size, op)
		local lo, hi = c.Position - size / 2, c.Position + size / 2
		for _, m in ipairs(Mesh.list) do
			if m.lo.X <= hi.X and m.hi.X >= lo.X and m.lo.Y <= hi.Y and m.hi.Y >= lo.Y and m.lo.Z <= hi.Z and m.hi.Z >= lo.Z then
				table.insert(out, m)
			end
		end
		return out
	end
end
local function clear(floor)
	empty()
	if not floor then parts = {} end
	Mesh.list, Mesh.noise = {}, 0
	math.randomseed(7)
end
local HULL = vec(1.96, 4.96, 1.96)
local function size() return vec(HULL.X, body.Size.Y - 0.04, HULL.Z) end
-- The same boxes, as parts or as one mesh.
local function build(list, meshed)
	local pieces = {}
	for _, b in ipairs(list) do
		if meshed then table.insert(pieces, Mesh.Box(unpack(b))) else box(unpack(b)) end
	end
	if meshed then Mesh.Add(pieces) end
end

--=====================================================================
-- HOLLOWS: an arch, a crawl space, stairs
--=====================================================================

-- Down a row of arches, all one mesh with its floor: as down the same of parts.
do
	local list = { { 0, -0.5, -30, 40, 1, 100 } }
	for i = 0, 5 do
		local z = -10 - i * 8
		table.insert(list, { -5, 5, z, 6, 10, 2 })
		table.insert(list, { 5, 5, z, 6, 10, 2 })
		table.insert(list, { 0, 8.5, z, 4, 3, 2 })
	end
	local ends = {}
	for i, meshed in ipairs({ false, true }) do
		clear() build(list, meshed)
		fresh(0.9, 2.6, 0) State.wantsSprint = true way = AHEAD
		local most, last = 0, nil
		go(2, function(at)
			if last then most = math.max(most, (at - last).Magnitude) end
			last = at
		end)
		ends[i] = body.Position
		check(most < 0.7 and math.abs(feet()) < 0.1, ("arches%s: thrown %.2f in a frame, feet at %.2f"):format(meshed and " in one mesh" or "", most, feet()))
	end
	check(ends[1].Z < -45 and (ends[1] - ends[2]).Magnitude < 0.05, ("arches: %.2f, and %.2f in one mesh"):format(ends[1].Z, ends[2].Z))
end

-- Up a stair, and down it.
for _, rise in ipairs({ 0.5, 1.5 }) do
	for _, up in ipairs({ 1, -1 }) do
		local list, ends = { { 0, -5, 10, 20, 10, 20 } }, {}
		for i = 1, 24 do table.insert(list, { 0, up * i * rise - 20, -i * 1.5 + 0.75, 20, 40, 1.5 }) end
		for i, meshed in ipairs({ false, true }) do
			clear() build(list, meshed)
			fresh(0, 2.6, 5) State.wantsSprint = true way = AHEAD
			go(1.3)
			ends[i] = body.Position
		end
		check(ends[1].Z < -15 and (ends[1] - ends[2]).Magnitude < 0.05,
			("a stair of %.1f, %s: %.2f %.2f, and %.2f %.2f in one mesh"):format(rise, up > 0 and "up" or "down", ends[1].Y, ends[1].Z, ends[2].Y, ends[2].Z))
	end
end

-- Crouched under a slab that is one mesh with the floor: down there, and up after it.
do
	clear() build({ { 0, -0.5, 0, 40, 1, 80 }, { 0, 5, 0, 40, 3, 20 } }, true)
	fresh(0, 2.6, 14) way = AHEAD crouch(true) go(1.2)
	crouch(false) go(0.5)
	check(math.abs(body.Position.Z) < 9 and body.Size.Y < 3.5, ("no standing up into the slab: %.1f tall at %.1f"):format(body.Size.Y, body.Position.Z))
	go(3)
	check(body.Position.Z < -12 and body.Size.Y > 4.9, "and up again out from under it")
end

--=====================================================================
-- UNEVEN TRIANGLES
--=====================================================================

-- Heights that differ by up to `out` either way, the same for the same corner.
local function rough(out)
	local h = {}
	return function(a, b)
		local k = a * 1000 + b
		h[k] = h[k] or (math.random() - 0.5) * 2 * out
		return h[k]
	end
end

-- Over ground that is not flat, at the speed of ground that is.
for _, out in ipairs({ 0.01, 0.4 }) do
	clear()
	local h = rough(out)
	Mesh.Add(Mesh.Ground(h, -6, 6, -60, 9, 3, 3))
	fresh(0, 3.2, 5) State.wantsSprint = true way = AHEAD
	local slowest, frames = math.huge, 0
	go(1.6, function()
		frames = frames + 1
		if frames > 45 then slowest = math.min(slowest, speed()) end
	end)
	check(slowest > 25 and State.isGrounded, ("ground %.2f uneven: down to %.1f"):format(out, slowest))
end

-- Along a wall whose panels lean a degree or two each way.
for _, out in ipairs({ 0.05, 0.25 }) do
	clear(true)
	local h, list = rough(out), {}
	for z = 9, -75, -3 do
		for y = 0, 6, 3 do
			local a, b = vec(4 + h(y, z), y, z), vec(4 + h(y, z - 3), y, z - 3)
			local c, d = vec(4 + h(y + 3, z - 3), y + 3, z - 3), vec(4 + h(y + 3, z), y + 3, z)
			table.insert(list, Mesh.Prism(a, b, c, vec(2, 0, 0)))
			table.insert(list, Mesh.Prism(a, c, d, vec(2, 0, 0)))
		end
	end
	Mesh.Add(list)
	fresh(1.8, 2.6, 0) State.wantsSprint = true
	way = vec(math.sin(math.rad(12)), 0, -math.cos(math.rad(12)))
	local slowest, frames = math.huge, 0
	go(2.4, function()
		frames = frames + 1
		if frames > 45 then slowest = math.min(slowest, speed()) end
	end)
	check(slowest > 22 and body.Position.Z < -45, ("a wall %.2f uneven: down to %.1f, at %.1f"):format(out, slowest, body.Position.Z))
end

-- Surfing a ramp of them: the speed you came with.
for _, degrees in ipairs({ 50, 60 }) do
	for _, out in ipairs({ 0.05, 0.2 }) do
		clear()
		local h, k = rough(out), math.tan(math.rad(degrees))
		Mesh.Add(Mesh.Ground(function(x, z) return h(x, z) - x * k end, -15, 15, -78, 12, 5, 6))
		fresh(6, 8 - 6 * k, 0)
		State.velocity, way = vec(-14, -5, -45), vec(-1, 0, 0)
		go(1.4)
		check(speed() > 42 and body.Position.Z < -58, ("surfing %d degrees, %.2f uneven: %.1f, at %.1f"):format(degrees, out, speed(), body.Position.Z))
	end
end

-- Wedged where the floor rises and the wall leans over you a hair, no gap left:
-- you can still walk off up the rise.
do
	clear()
	Mesh.Add({
		Mesh.Prism(vec(-20, 0.8, -20), vec(20, -0.8, -20), vec(20, -0.8, 20), vec(0, -3, 0)),
		Mesh.Prism(vec(-20, 0.8, -20), vec(20, -0.8, 20), vec(-20, 0.8, 20), vec(0, -3, 0)),
		Mesh.Prism(vec(-20, -2, -5), vec(20, -2, -5), vec(20, 12, -4.7), vec(0, 0, -2)),
		Mesh.Prism(vec(-20, -2, -5), vec(20, 12, -4.7), vec(-20, 12, -4.7), vec(0, 0, -2)),
	})
	fresh(4, 2.6, 0) way = AHEAD go(1)
	way = vec(-0.999, 0, -0.04) go(1)
	check(body.Position.X < -5, ("along a wall that leans over you, up a rise: to %.1f"):format(body.Position.X))
end

--=====================================================================
-- NEVER THROUGH IT
--=====================================================================

-- Thrown about in a closed room that is one mesh, thin walls, the casts a
-- hair out either way: nobody leaves it.
for turn = 1, 4 do
	clear()
	math.randomseed(40 + turn)
	local w, h = 9, 10
	Mesh.Add({
		Mesh.Box(0, -0.5, 0, 2 * w, 1, 2 * w), Mesh.Box(0, h + 0.5, 0, 2 * w, 1, 2 * w),
		Mesh.Box(-w - 0.5, h / 2, 0, 1, h, 2 * w), Mesh.Box(w + 0.5, h / 2, 0, 1, h, 2 * w),
		Mesh.Box(0, h / 2, -w - 0.5, 2 * w, h, 1), Mesh.Box(0, h / 2, w + 0.5, 2 * w, h, 1),
		Mesh.Prism(vec(-w, 0, -w), vec(-w, 0, -w + 5), vec(-w + 5, 0, -w), vec(0, h, 0)),
		Mesh.Prism(vec(w, 0, w), vec(w, 0, w - 6), vec(w - 6, 0, w), vec(0, 3, 0)),
	})
	Mesh.noise = 0.004
	fresh(0, 3, 0)
	local fps, deepest, out = turn % 2 == 0 and 30 or 60, 0, false
	go(4, function(at)
		local r = math.random()
		if r < 2 / fps then
			local a = math.random() * math.pi * 2
			way = vec(math.cos(a), 0, math.sin(a))
		elseif r < 3 / fps then jump()
		elseif r < 3.5 / fps then crouch(true)
		elseif r < 4.5 / fps then crouch(false)
		elseif r < 5.5 / fps then
			State.isGrounded = false
			State.velocity = vec(math.random(-150, 150), math.random(-80, 80), math.random(-150, 150))
		end
		deepest = math.max(deepest, Mesh.Depth(State.curBodyPos, size()))
		out = math.abs(at.X) > w or math.abs(at.Z) > w or at.Y < 0 or at.Y > h
		return out
	end, fps)
	check(not out, ("room %d: out through a wall, at %.1f %.1f %.1f"):format(turn, body.Position.X, body.Position.Y, body.Position.Z))
	check(deepest < 0.1, ("room %d: %.2f into a wall"):format(turn, deepest))
end

--=====================================================================
-- TURNED ON: the tag, on the server and from Dev Tools
--=====================================================================

-- A small tree of instances, and the services both scripts ask for.
local function studio()
	local tags, on, off = {}, {}, {}
	local mt = {}
	local function make(class, name, parent, props)
		local i = setmetatable({ ClassName = class, Name = name, kids = {}, attrs = {}, CollisionGroup = "Default",
			Anchored = true, CanCollide = true, DescendantAdded = signal() }, mt)
		for k, v in pairs(props or {}) do i[k] = v end
		i.Parent = parent
		if parent then table.insert(parent.kids, i) end
		return i
	end
	local IS = { MeshPart = { MeshPart = 1, BasePart = 1 }, UnionOperation = { UnionOperation = 1, PartOperation = 1, BasePart = 1 },
		WedgePart = { WedgePart = 1, BasePart = 1 }, Part = { Part = 1, BasePart = 1 }, Model = { Model = 1 }, Folder = { Folder = 1 }, Workspace = {} }
	local m = {}
	mt.__index = m
	function m:IsA(k) return IS[self.ClassName][k] ~= nil end
	function m:GetAttribute(k) return self.attrs[k] end
	function m:SetAttribute(k, v) self.attrs[k] = v end
	function m:GetDescendants()
		local out = {}
		local function down(i) for _, k in ipairs(i.kids) do table.insert(out, k) down(k) end end
		down(self)
		return out
	end
	function m:IsDescendantOf(a)
		local i = self.Parent
		while i do if i == a then return true end i = i.Parent end
		return false
	end
	function m:GetChildren() local out = {} for i, k in ipairs(self.kids) do if k.Parent == self then table.insert(out, k) end end return out end
	function m:FindFirstChild() end
	m.FindFirstChildOfClass = m.FindFirstChild
	local function tag(i) tags[i] = tags[i] or {} return tags[i] end
	local CS = {
		HasTag = function(_, i, t) return tag(i)[t] == true end,
		AddTag = function(_, i, t) if not tag(i)[t] then tag(i)[t] = true if on[t] then on[t](i) end end end,
		RemoveTag = function(_, i, t) if tag(i)[t] then tag(i)[t] = nil if off[t] then off[t](i) end end end,
		GetTagged = function() return {} end,
		GetInstanceAddedSignal = function(_, t) return { Connect = function(_, f) on[t] = f end } end,
		GetInstanceRemovedSignal = function(_, t) return { Connect = function(_, f) off[t] = f end } end,
	}
	return make, CS
end

local function load(path, names)
	local f = assert(loadstring(luau(read(path)), "@" .. path))
	setfenv(f, setmetatable(names, { __index = _G }))
	return f()
end
local vector = { new = function() end }
local MoveShapes = load(MODULES .. "MoveShapes.luau", { game = env.game, Vector3 = vector, workspace = {}, require = function() return {} end,
	Enum = env.Enum, RaycastParams = env.RaycastParams, OverlapParams = env.OverlapParams })
local make, CS = studio()
local world = make("Workspace", "Workspace")
local changed = {}
local hall = make("Model", "Hall", world)
local arch = make("MeshPart", "Arch", hall, { CollisionFidelity = { Name = "Box" } })
local inner = make("Folder", "Inner", hall)
local rock = make("UnionOperation", "Rock", inner, { CollisionFidelity = { Name = "PreciseConvexDecomposition" } })
local leaves = make("MeshPart", "Leaves", inner, { CanCollide = false, CollisionFidelity = { Name = "Default" } })
local lone = make("MeshPart", "Lone", world, { CanCollide = false, CollisionFidelity = { Name = "Hull" } })
local wedge = make("WedgePart", "Wedge", world)
local old = make("MeshPart", "Old", world) old.attrs.KeepCollision = true
local plain = make("Part", "Plain", world)
local serverConfig = { Values = { mv_ignoreMeshes = true, mv_ignoreWedges = true }, OnChange = function(k, f) changed[k] = f end }
load(root .. "/src/ServerScriptService/Glacier1/MoveShapesServer.server.luau", {
	workspace = world, pcall = function() return false end, task = { delay = quiet, defer = quiet },
	game = { GetService = function(_, n)
		if n == "CollectionService" then return CS end
		if n == "PhysicsService" then return {} end
		return services.ReplicatedStorage
	end },
	require = function(n) return n == "Config" and serverConfig or MoveShapes end,
})
local function met(...)
	for _, p in ipairs({ ... }) do if p.CollisionGroup ~= "Default" then return false end end
	return true
end
check(not met(arch) and not met(rock) and not met(lone) and not met(wedge), "meshes, unions and wedges are left out of the movement")
check(met(old) and met(plain), "KeepCollision and plain parts are met")
CS:AddTag(hall, "WalkMesh")
check(met(arch, rock) and arch.attrs[MoveShapes.MARK] == nil and not met(lone), "a model tagged while playing: all in it is met, and nothing else")
CS:RemoveTag(hall, "WalkMesh")
check(not met(arch) and not met(rock), "and not once the tag is off")
serverConfig.Values.mv_ignoreMeshes = false changed.mv_ignoreMeshes()
check(met(arch, rock, lone) and not met(wedge), "mv_ignoreMeshes 0: every mesh")
serverConfig.Values.mv_ignoreMeshes = true changed.mv_ignoreMeshes()

-- The button.
local picked = {}
local Fidelity = setmetatable({}, { __index = function(_, k) return { Name = k } end })
local Create = load(root .. "/plugin/Create.luau", {
	script = { Parent = {} }, Vector3 = vector, CFrame = vector, Color3 = vector, UDim2 = vector, workspace = world,
	Enum = setmetatable({}, { __index = function() return Fidelity end }),
	game = { GetService = function(_, n) return n == "CollectionService" and CS or { Get = function() return picked end, Set = quiet } end },
	require = function() return { Record = function(_, f) f() return true end } end,
})
local ok, err = Create.WalkMesh()
check(ok == false and type(err) == "string", "Walk on mesh with nothing selected says so")
picked = { plain }
ok, err = Create.WalkMesh()
check(ok == false and type(err) == "string" and not CS:HasTag(plain, "WalkMesh"), "and with a plain part, which needs none")
picked = { hall, lone }
local said
ok, err, said = Create.WalkMesh()
check(ok and met(arch, rock, lone), "Walk on mesh: the selected are met")
check(arch.CollisionFidelity.Name == "PreciseConvexDecomposition" and lone.CollisionFidelity.Name == "PreciseConvexDecomposition", "with doorways open")
check(lone.CanCollide and not leaves.CanCollide and tostring(said):find("1 of them do not collide", 1, true) ~= nil,
	"one picked by itself is solid; what does not collide in a model stays so, and is told: " .. tostring(said))
arch.CollisionFidelity = { Name = "Hull" }
ok = Create.WalkMesh()
check(ok and CS:HasTag(hall, "WalkMesh") and arch.CollisionFidelity.Name == "PreciseConvexDecomposition", "pressed on one whose doorways are filled: opened")
ok = Create.WalkMesh()
check(ok and not CS:HasTag(hall, "WalkMesh") and not met(arch) and not met(lone), "pressed again: no longer")
-- One that was given a box before (the Props tab): walked on instead of it.
local crate = make("Model", "Crate", world)
local at = { Size = vec(4, 4, 4), Position = vec(1, 2, 3), CanCollide = false }
local body2 = make("MeshPart", "Body", crate, { Size = at.Size, Position = at.Position, CanCollide = false, CollisionFidelity = { Name = "Default" } })
local ours = make("Part", "PlayerClip", crate, { Size = at.Size, Position = at.Position }) ours.attrs.PlayerClip = true
local theirs = make("Part", "PlayerClip", crate, { Size = vec(1, 9, 1), Position = at.Position }) theirs.attrs.PlayerClip = true
picked = { crate }
ok = Create.WalkMesh()
check(ok and body2.CanCollide and ours.Parent == nil and theirs.Parent == crate, "a mesh boxed before is walked on instead of its box; other brushes stay")

print(("meshes: %d checks, %d failed"):format(checks, fails))
os.exit(fails == 0 and 0 or 1)
