-- tools/test_movement.lua: the player's own movement -- the real Physics,
-- HullCollision, MovementMath and Water, a tick at a time, in a world of
-- boxes -- outside Roblox. What it guards: things that stopped you dead,
-- left you hanging or shook the view for no reason you could see.
-- Run by tools/check_place.py; prints FAIL: lines.
--
--   lua5.1 tools/test_movement.lua <repo root>
--
-- All of it again upside down is tools/test_ceilings.lua: OVER, the engine is given a
-- world turned over -- every box, every answer of a cast, your body -- and what is
-- written here is as you have it, up being up. Nothing may come out otherwise.

local root = arg[1] or "."
local OVER = arg[2] == "over"
local HALF = tonumber(arg[3])      -- 1 or 2: only the sections of that half (section, below)
local PLAYER = root .. "/src/ServerScriptService/Glacier1/Player/"
local MODULES = root .. "/src/ReplicatedStorage/GlacierModules/"

local checks, fails = 0, 0
local muted = false          -- a section of the other half: nothing moves, nothing is checked
local function section(half) muted = HALF ~= nil and half ~= HALF end
local function check(cond, what)
	if muted then return end
	checks = checks + 1
	if not cond then
		fails = fails + 1
		print("FAIL: " .. what)
	end
end

local function read(path)
	local f = assert(io.open(path))
	local src = f:read("*a")
	f:close()
	return src
end
-- Luau's compound assignment, for Lua 5.1 (one to a statement; an `end` that
-- closes a block on the same line stays outside it).
local function luau(src)
	return (src:gsub("([%a_][%w_%.]*)%s*([%+%-%*/])=%s*([^\n]*)", function(lhs, op, rest)
		local tail = rest:match("%s+end%s*$") or ""
		rest = rest:sub(1, #rest - #tail)
		return lhs .. " = " .. lhs .. " " .. op .. " (" .. rest .. ")" .. tail
	end))
end

math.clamp = math.clamp or function(x, lo, hi) return math.max(lo, math.min(hi, x)) end
math.sign = math.sign or function(x) return x > 0 and 1 or x < 0 and -1 or 0 end
table.clear = table.clear or function(t) for k in pairs(t) do t[k] = nil end end

--=====================================================================
-- VECTORS AND FRAMES
--=====================================================================

local vmt, vm = {}, {}
local function vec(x, y, z) return setmetatable({ X = x, Y = y, Z = z }, vmt) end
function vm.Dot(a, b) return a.X * b.X + a.Y * b.Y + a.Z * b.Z end
function vm.Cross(a, b) return vec(a.Y * b.Z - a.Z * b.Y, a.Z * b.X - a.X * b.Z, a.X * b.Y - a.Y * b.X) end
function vm.Lerp(a, b, t) return vec(a.X + (b.X - a.X) * t, a.Y + (b.Y - a.Y) * t, a.Z + (b.Z - a.Z) * t) end
vmt.__index = function(a, k)
	if k == "Magnitude" then return math.sqrt(a.X * a.X + a.Y * a.Y + a.Z * a.Z) end
	if k == "Unit" then
		local m = math.sqrt(a.X * a.X + a.Y * a.Y + a.Z * a.Z)
		return vec(a.X / m, a.Y / m, a.Z / m)
	end
	return vm[k]
end
vmt.__add = function(a, b) return vec(a.X + b.X, a.Y + b.Y, a.Z + b.Z) end
vmt.__sub = function(a, b) return vec(a.X - b.X, a.Y - b.Y, a.Z - b.Z) end
vmt.__unm = function(a) return vec(-a.X, -a.Y, -a.Z) end
vmt.__mul = function(a, b)
	if type(a) == "number" then return vec(a * b.X, a * b.Y, a * b.Z) end
	if type(b) == "number" then return vec(a.X * b, a.Y * b, a.Z * b) end
	return vec(a.X * b.X, a.Y * b.Y, a.Z * b.Z)
end
vmt.__div = function(a, b)
	if type(b) == "number" then return vec(a.X / b, a.Y / b, a.Z / b) end
	return vec(a.X / b.X, a.Y / b.Y, a.Z / b.Z)
end
vmt.__eq = function(a, b) return a.X == b.X and a.Y == b.Y and a.Z == b.Z end
local V3 = {
	new = function(x, y, z) return vec(x or 0, y or 0, z or 0) end,
	zero = vec(0, 0, 0), one = vec(1, 1, 1),
	xAxis = vec(1, 0, 0), yAxis = vec(0, 1, 0), zAxis = vec(0, 0, 1),
}

-- A frame: a position, and its right, up and back.
local cmt, cm = {}, {}
local function cf(p, r, u, b) return setmetatable({ Position = p, r = r, u = u, b = b }, cmt) end
function cm.VectorToWorldSpace(c, v) return c.r * v.X + c.u * v.Y + c.b * v.Z end
function cm.VectorToObjectSpace(c, v) return vec(c.r:Dot(v), c.u:Dot(v), c.b:Dot(v)) end
function cm.PointToWorldSpace(c, v) return c.Position + c:VectorToWorldSpace(v) end
function cm.PointToObjectSpace(c, v) return c:VectorToObjectSpace(v - c.Position) end
function cm.Inverse(c)
	local i = cf(V3.zero, vec(c.r.X, c.u.X, c.b.X), vec(c.r.Y, c.u.Y, c.b.Y), vec(c.r.Z, c.u.Z, c.b.Z))
	i.Position = i:VectorToWorldSpace(-c.Position)
	return i
end
cmt.__index = function(c, k)
	if k == "RightVector" then return c.r elseif k == "UpVector" then return c.u elseif k == "LookVector" then return -c.b end
	if k == "X" or k == "Y" or k == "Z" then return c.Position[k] end
	return cm[k]
end
cmt.__mul = function(a, b)
	if getmetatable(b) == vmt then return a:PointToWorldSpace(b) end
	return cf(a:PointToWorldSpace(b.Position), a:VectorToWorldSpace(b.r), a:VectorToWorldSpace(b.u), a:VectorToWorldSpace(b.b))
end
cmt.__add = function(a, v) return cf(a.Position + v, a.r, a.u, a.b) end
cmt.__eq = function(a, b) return a.Position == b.Position and a.r == b.r and a.u == b.u and a.b == b.b end
local CF = {
	new = function(x, y, z)
		return cf(getmetatable(x) == vmt and x or vec(x or 0, y or 0, z or 0), V3.xAxis, V3.yAxis, V3.zAxis)
	end,
	fromMatrix = function(p, r, u, b) return cf(p, r, u, b or r:Cross(u)) end,
	Angles = function(_, y) -- (turned about the upright only: all it is asked for)
		return cf(V3.zero, vec(math.cos(y), 0, -math.sin(y)), V3.yAxis, vec(math.sin(y), 0, math.cos(y)))
	end,
}
CF.identity = CF.new()

--=====================================================================
-- THE WORLD: boxes, and a box swept against them
--=====================================================================

-- OVER: from what is written here to the world the engine is given, or back.
local function real(v)
	if not OVER or v == nil then return v end
	if getmetatable(v) == cmt then return cf(real(v.Position), real(v.r), real(v.u), real(v.b)) end
	return vec(v.X, -v.Y, -v.Z)
end
local IN_IT = { Position = true, CFrame = true, AssemblyLinearVelocity = true }
local seenAs = setmetatable({}, { __mode = "k" })
-- A thing as the engine sees it.
local function given(p)
	if not OVER or p == nil then return p end
	if not seenAs[p] then
		local was, now = {}, {}
		seenAs[p] = setmetatable({}, {
			__index = function(_, k)
				local v = p[k]
				if not IN_IT[k] then return v end
				if not rawequal(was[k], v) then was[k], now[k] = v, real(v) end
				return now[k]
			end,
			__newindex = function(_, k, v) if IN_IT[k] then v = real(v) end p[k] = v end,
		})
	end
	return seenAs[p]
end

local parts = {}
local function add(size, frame)
	local p = { Name = "Box", Size = size, CFrame = frame, Position = frame.Position, half = size / 2,
		CanCollide = true, Shape = "Block", Parent = true, IsA = function(_, k) return k == "Part" or k == "BasePart" end }
	table.insert(parts, p)
	return p
end
local function box(x, y, z, sx, sy, sz) return add(vec(sx, sy, sz), CF.new(x, y, z)) end
-- A slab whose top runs from (x0, y0) to (x1, y1), 60 long in z.
local function slope(x0, y0, x1, y1)
	local along = vec(x1 - x0, y1 - y0, 0)
	local r = along.Unit
	local u = vec(-r.Y, r.X, 0)
	return add(vec(along.Magnitude, 1, 60), CF.fromMatrix(vec((x0 + x1) / 2, (y0 + y1) / 2, 0) - u * 0.5, r, u))
end

local AXES = { V3.xAxis, V3.yAxis, V3.zAxis }
-- Every axis two boxes can be apart along: three of the world's, three of
-- the part's, nine across both.
local function axesOf(q)
	if not q.axes then
		local c = q.CFrame
		q.axes = { V3.xAxis, V3.yAxis, V3.zAxis }
		if c.r ~= V3.xAxis then
			for _, a in ipairs({ c.r, c.u, c.b }) do
				table.insert(q.axes, a)
				for _, w in ipairs(AXES) do
					local x = a:Cross(w)
					if x.Magnitude > 1e-5 then table.insert(q.axes, x.Unit) end
				end
			end
		end
		q.reach = {}
		for i, a in ipairs(q.axes) do
			q.reach[i] = math.abs(c.r:Dot(a)) * q.half.X + math.abs(c.u:Dot(a)) * q.half.Y + math.abs(c.b:Dot(a)) * q.half.Z
		end
	end
	return q.axes, q.reach
end
-- When (0..1) a box of half `e` at `p`, moved by `d`, first touches `q`, and
-- the face it touches; nil if it doesn't, or began inside (as Roblox has it).
local function against(p, e, d, q)
	local axes, reach = axesOf(q)
	local o = q.Position
	local fx, fy, fz, dx, dy, dz = p.X - o.X, p.Y - o.Y, p.Z - o.Z, d.X, d.Y, d.Z
	-- (Nowhere near it on the way: most of them.)
	local rx, ry, rz = reach[1] + e.X + 0.01, reach[2] + e.Y + 0.01, reach[3] + e.Z + 0.01
	if fx > rx and fx + dx > rx or fx < -rx and fx + dx < -rx or fy > ry and fy + dy > ry
		or fy < -ry and fy + dy < -ry or fz > rz and fz + dz > rz or fz < -rz and fz + dz < -rz then return nil end
	local t0, t1, normal, inside = -math.huge, math.huge, nil, true
	for i = 1, #axes do
		local a = axes[i]
		local ax, ay, az = a.X, a.Y, a.Z
		local r = reach[i] + math.abs(ax) * e.X + math.abs(ay) * e.Y + math.abs(az) * e.Z
		local s, v = fx * ax + fy * ay + fz * az, dx * ax + dy * ay + dz * az
		if math.abs(s) >= r - 1e-6 then inside = false end
		if math.abs(v) < 1e-9 then
			if math.abs(s) >= r - 1e-6 then return nil end
		else
			local x, y = (-r - s) / v, (r - s) / v
			if x > y then x, y = y, x end
			if x > t0 then t0, normal = x, i end
			t1 = math.min(t1, y)
			if t0 > t1 then return nil end
		end
	end
	if inside or t0 < -1e-6 or t0 > 1 then return nil end
	normal = axes[normal]
	return math.max(t0, 0), normal * (d:Dot(normal) > 0 and -1 or 1)
end
local function cast(p, e, d)
	local best, first, normal = nil, math.huge, nil
	for _, q in ipairs(parts) do
		if q.CanCollide then
			local t, n = against(p, e, d, q)
			if t and t < first then best, first, normal = q, t, n end
		end
	end
	return best and { Instance = best, Distance = d.Magnitude * first, Normal = normal, Position = p + d * first - vec(0, e.Y, 0) } or nil
end
-- TERRAIN, as Roblox has it: no box query ever finds it, and a box swept from
-- inside it does not meet it. A slope: solid under y = x * terrain.k.
local terrain = { k = nil, CanCollide = true, IsA = function() return false end, GetAttribute = function() end }
terrain.CountCells = function() return terrain.k and 1 or 0 end
local function castTerrain(p, e, d)
	if not terrain.k then return nil end
	local n = vec(-terrain.k, 1, 0).Unit
	local gap = p:Dot(n) - (math.abs(n.X) * e.X + n.Y * e.Y)
	local into = -d:Dot(n)
	if gap < -1e-9 or into <= 1e-12 or gap > into then return nil end
	local t = math.max(gap, 0) / into
	return { Instance = terrain, Distance = d.Magnitude * t, Normal = n, Material = "Grass", Position = p + d * t - vec(0, e.Y, 0) }
end
local parted = cast
cast = function(p, e, d, params)
	local only = params and params.FilterType == "Include"
	local hit = not only and parted(p, e, d) or nil
	local ground = castTerrain(p, e, d)
	return ground and (not hit or ground.Distance < hit.Distance) and ground or hit
end
local function answer(hit)
	if not (OVER and hit) then return hit end
	return { Instance = hit.Instance == terrain and terrain or given(hit.Instance), Distance = hit.Distance,
		Normal = real(hit.Normal), Position = real(hit.Position), Material = hit.Material }
end
local workspace = {
	Terrain = terrain,
	CurrentCamera = { CFrame = CF.new() }, FallenPartsDestroyHeight = -500,
	Raycast = function(_, p, d, how) return answer(cast(real(p), V3.zero, real(d), how)) end,
	Blockcast = function(_, c, size, d, how) return answer(cast(real(c.Position), size / 2, real(d), how)) end,
	GetPartBoundsInBox = function(_, c, size)
		local out, at, far = {}, real(c.Position), size.Magnitude / 2
		for _, q in ipairs(parts) do
			if not rawequal(q.farOf, q.half) then q.farOf, q.far = q.half, q.half.Magnitude end
			local o, reach = q.Position, q.far + far
			local x, y, z = o.X - at.X, o.Y - at.Y, o.Z - at.Z
			if x * x + y * y + z * z <= reach * reach then table.insert(out, given(q)) end
		end
		return out
	end,
	GetServerTimeNow = function() return 0 end, FindFirstChild = function() end, GetChildren = function() return {} end,
}

--=====================================================================
-- THE REST OF THE GAME
--=====================================================================

-- Every number and yes/no in Config, as it is set.
local values = {}
for name, value in read(MODULES .. "Config.luau"):gmatch('\nDefine%("([%w_]+)",%s*([^,%)]+)') do
	if value == "true" or value == "false" then values[name] = value == "true"
	else values[name] = tonumber(value) end
end
values.sv_terrainwater = false
check(values.mv_cornerSlide ~= nil and values.sv_stepsize ~= nil, "Config: the movement settings are read")
-- Multiplayer's and Zombies' feel.
for name, value in pairs({ sv_movescale = 0.8, sv_sprintspeed = 34, sv_sprint_time = 4, sv_sprint_recharge = 2.5,
	sv_sprint_min = 1, mv_proneSpeed = 5, sv_jump_impulse = 22.7, sv_accelerate = 8, sv_friction = 5, sv_airaccelerate = 3 }) do
	values[name] = value
end
local function quiet() end
local Config = setmetatable({ Values = values, Command = quiet }, { __index = values })

local function no() return false end
local function one() return 1 end
local function signal() return { Connect = function() return { Disconnect = quiet } end } end
local waterAdded
local tagged = {}
local LocalPlayer = { attrs = {}, GetAttribute = function(self, k) return self.attrs[k] end }
local fallen = 0             -- times the server was told of a fall
local remotes = { FindFirstChild = function(_, n) return { FireServer = function() if n == "FallDamage" then fallen = fallen + 1 end end } end }
local services = {
	Players = { LocalPlayer = LocalPlayer },
	CollectionService = {
		HasTag = function(_, p, t) return p.tags ~= nil and p.tags[t] == true end,
		GetTagged = function(_, t) return tagged[t] or {} end,
		GetInstanceRemovedSignal = signal,
		GetInstanceAddedSignal = function(_, t)
			return { Connect = function(_, f)
				if t == "Water" then waterAdded = f end
				return { Disconnect = quiet }
			end }
		end,
	},
	ReplicatedStorage = {
		WaitForChild = function(_, n)
			return n == "GlacierRemotes" and remotes or { WaitForChild = function(_, m) return m end }
		end,
		FindFirstChild = function(_, n) return n == "GlacierRemotes" and remotes or nil end,
	},
}
local heard = {}   -- [sound] = times
local loaded = {
	Config = Config,
	Visuals = { PlayAnim = quiet }, Sounds = { Push = function(kind) heard[kind] = (heard[kind] or 0) + 1 end },
	ViewBob = { Punch = quiet, Land = quiet }, ViewSway = { Land = quiet, Jump = quiet },
	Flinch = { SpeedScale = one }, Regions = { GravityAt = one },
	PlayerMods = { On = no, Scale = one }, MoveShapes = { Apply = function(p) return p end },
	JumpPadRide = { Check = no, Step = quiet },
	-- (Nobody else about: test_bodyboxes.lua is theirs.)
	BodyBoxes = { Hulls = function() return {} end, Clip = function(_, v) return v end, Block = function(p, v) return p, v end },
}
local material = setmetatable({}, { __index = function(_, k) return k end })
local env
local function run(path)
	local f = assert(loadstring(luau(read(path)), "@" .. path))
	setfenv(f, env)
	return f()
end
local clock = 0
env = setmetatable({
	Vector3 = V3, CFrame = CF, Vector2 = { zero = { X = 0, Y = 0 }, new = function(x, y) return { X = x, Y = y } end },
	Enum = setmetatable({}, { __index = function() return material end }),
	RaycastParams = { new = function() return {} end }, OverlapParams = { new = function() return {} end },
	workspace = workspace, warn = quiet,
	typeof = function(v) return getmetatable(v) == vmt and "Vector3" or getmetatable(v) == cmt and "CFrame" or type(v) end,
	game = { GetService = function(_, n) return services[n] end },
	os = { clock = function() return clock end, time = os.time },
	script = { Parent = setmetatable({ WaitForChild = function(_, n) return n end }, { __index = function(_, k) return k end }) },
	require = function(name)
		if loaded[name] == nil then
			local mine = io.open(PLAYER .. name .. ".luau")
			if mine then mine:close() end
			loaded[name] = run((mine and PLAYER or MODULES) .. name .. ".luau")
		end
		return loaded[name]
	end,
}, { __index = _G })

local State = env.require("State")
local Physics = env.require("Physics")
local atFirst = {}
for k, v in pairs(State) do atFirst[k] = v end

--=====================================================================
-- A PLAYER
--=====================================================================

local body, way
local axes   -- the keys held ({ forward, side }), nil: forward alone
local waters = {}
local function fresh(x, y, z)
	for k in pairs(State) do State[k] = nil end
	for k, v in pairs(atFirst) do State[k] = v end
	table.clear(LocalPlayer.attrs)
	body = { Size = vec(2, 5, 2), CFrame = CF.new(x, y, z), attrs = {} }
	body.GetAttribute = function(self, k) return self.attrs[k] end
	setmetatable(body, { __index = function(t, k) if k == "Position" then return t.CFrame.Position end end })
	State.playerBody, State.gameTime, State.cameraX, State.upsideDown = given(body), 0, 0, OVER
	State.currentCamHeight = values.cl_standingCamHeight
	State.playerPuppet = { FindFirstChild = quiet }
	way, axes = V3.zero, nil
end
local function empty()
	parts = {}
	for _, w in ipairs(waters) do w.Parent = nil end
	waters = {}
	box(0, -2, 0, 800, 4, 800)
end
-- The keys, as Input has them.
local function jump()
	State.spaceHeld, State.jumpBufferTimer = false, values.mv_jumpBuffer
end
local function crouch(held)
	State.cIsHeld, State.wantsStand = held, not held
	if held then State.isCrouching, State.isProne = true, false end
end
local function prone()
	State.isProne = not State.isProne
	if State.isProne then State.isCrouching = false end
end
-- `t` seconds of it; each(where it is drawn, the eye's height), a frame.
local function go(t, each, fps)
	if muted then return end
	local dt = 1 / (fps or 60)
	for _ = 1, math.floor(t / dt + 0.5) do
		clock, State.gameTime = clock + dt, State.gameTime + dt
		State.wishDir = (LocalPlayer.attrs.Frozen or State.isDiving) and V3.zero or way
		local held = State.wishDir.Magnitude > 0 and (axes or { 1, 0 }) or { 0, 0 }
		State.forwardMoveAxis, State.sideMoveAxis = held[1], held[2]
		Physics.Update(dt)
		-- (Visuals: the eye eases to its stance's height over the drawn place.)
		local want = (State.isProne or State.isDiving) and values.cl_proneCamHeight
			or State.isCrouching and values.cl_crouchingCamHeight or values.cl_standingCamHeight
		State.currentCamHeight = State.currentCamHeight + (want - State.currentCamHeight) * (1 - math.exp(-12 * dt))
		if each then
			local at = State.prevBodyPos and real(State.prevBodyPos:Lerp(State.curBodyPos, State.tickAlpha)) or body.Position
			if each(at, at.Y + State.currentCamHeight) then return end
		end
	end
end
local function feet() return body.Position.Y - body.Size.Y / 2 end
local function speed() return math.sqrt(State.velocity.X ^ 2 + State.velocity.Z ^ 2) end
local AHEAD = vec(0, 0, -1)

--=====================================================================
-- WALLS
--=====================================================================
section(1)

-- Along a wall of panels, every other one a hair proud of the last: never a
-- stop. (Pressed into it by a few degrees, as anyone hugging a wall is.)
for _, proud in ipairs({ 0.005, 0.02, 0.05 }) do
	for _, degrees in ipairs({ 2, 10, 30 }) do
		empty()
		for i = 0, 25 do box(3 - (i % 2 == 1 and proud or 0), 5, 100 - i * 5 - 2.5, 2, 10, 5) end
		fresh(0.9, 2.6, 95)
		State.wantsSprint = true
		way = vec(math.sin(math.rad(degrees)), 0, -math.cos(math.rad(degrees)))
		local slowest, frames = math.huge, 0
		go(2.5, function()
			frames = frames + 1
			if frames > 45 then slowest = math.min(slowest, speed()) end
		end)
		check(slowest > 15, ("a wall of panels %.3f proud, met at %d degrees, slows you to %.1f"):format(proud, degrees, slowest))
	end
end

-- A doorway met a little off: round its frame, at the speed you had.
local function doorway(over, reach)
	local was = values.mv_cornerSlide
	values.mv_cornerSlide = reach or was
	empty()
	box(-12, 5, -20, 20, 10, 1)
	box(12, 5, -20, 20, 10, 1)
	fresh(1.02 + over, 2.6, -6)
	State.wantsSprint = true
	way = AHEAD
	local slowest, most, last = math.huge, 0, nil
	go(1.2, function(at)
		if at.Z < -17 and at.Z > -22 then slowest = math.min(slowest, speed()) end
		if last then most = math.max(most, math.abs(at.X - last)) end
		last = at.X
	end)
	values.mv_cornerSlide = was
	return body.Position.Z < -22, slowest, most
end
for _, over in ipairs({ 0.02, 0.1, 0.24 }) do
	local through, slowest, most = doorway(over)
	check(through and slowest > 20, ("a doorway met %.2f off: through %s, slowest %.1f"):format(over, tostring(through), slowest))
	check(most < 0.3, ("and slid round, not thrown: %.2f in a frame"):format(most))
end
check(not doorway(0.6), "a wall in the way by more than that is a wall")
check(not doorway(0.1, 0), "mv_cornerSlide 0: stopped by the frame, as Source is")

-- Square to a wall: still, and out of it.
empty()
box(0, 5, -20, 60, 10, 1)
fresh(0, 2.6, -10)
way = AHEAD
go(1.5)
local stood = body.Position
go(0.5)
check((body.Position - stood).Magnitude < 0.01 and speed() < 0.5 and math.abs(stood.Z + 18.52) < 0.02, "square to a wall you stand at it")

--=====================================================================
-- THE GROUND
--=====================================================================
section(1)

-- Down a stair you are on it all the way.
for _, rise in ipairs({ 0.5, 1, 1.5 }) do
	empty()
	parts = {}
	for i = 0, 25 do box(0, -i * rise - 5, -i * 1.5 - 0.75, 20, 10, 1.5) end
	box(0, -5, 10, 20, 10, 20)
	fresh(0, 2.6, 5)
	way = AHEAD
	local frames, air = 0, 0
	go(1.8, function()
		if body.Position.Z < 0 and body.Position.Z > -34 then
			frames = frames + 1
			if not State.isGrounded then air = air + 1 end
		end
	end)
	check(frames > 30 and air == 0, ("down steps of %.1f: in the air %d of %d frames"):format(rise, air, frames))
end

-- Up a ramp beside a wall built of layers, each a little out of line with the
-- last (`layers`: height and how far it stands out, over and over): never a stop,
-- whatever your head comes up under. The ramp is 4 wide, its wall at z = 0.
local function ramp(degrees, long)
	local a = math.rad(degrees)
	local r = vec(math.cos(a), math.sin(a), 0)
	local u = vec(-r.Y, r.X, 0)
	return add(vec(long, 1, 4), CF.fromMatrix(r * (long / 2) - u * 0.5 + vec(0, 0, 2), r, u))
end
local function besideWall(degrees, layers, into, sprint, from)
	empty()
	ramp(degrees, 32)
	local y, i = 0, 0
	while y < 24 do
		local l = layers[i % #layers + 1]
		box(10, y + l[1] / 2, -1 + l[2] / 2, 80, l[1], 2 + l[2])
		y, i = y + l[1], i + 1
	end
	fresh(from or -3, 2.6, 1 + 0.02)
	State.wantsSprint = sprint
	way = vec(math.cos(math.rad(into)), 0, -math.sin(math.rad(into)))
	local still, most, last = 0, 0, nil
	go(sprint and 2.5 or 3, function()
		local x = body.Position.X
		if x > 26 * math.cos(math.rad(degrees)) then return true end
		still = last and State.gameTime > 0.5 and x - last < 0.02 and still + 1 or 0
		most, last = math.max(most, still), x
	end)
	return body.Position.X > 26 * math.cos(math.rad(degrees)) and most < 5, most
end
for _, proud in ipairs({ 0.01, 0.1, 0.4 }) do
	for name, layers in pairs({ ["a lip over the wall"] = { { 13, 0 }, { 1, proud }, { 10, 0 } },
		["planks"] = { { 1.3, 0 }, { 1.3, proud } }, ["a lip at the foot"] = { { 5, 0 }, { 19, proud } } }) do
		for _, degrees in ipairs({ 28, 38 }) do
			for _, into in ipairs({ 3, 40 }) do
				local up, still = besideWall(degrees, layers, into, into == 3)
				check(up, ("up %d degrees by %s %.2f proud, %d to it: stopped %d frames"):format(degrees, name, proud, into, still))
			end
		end
	end
end
do   -- What is over all of you is a roof, not a lip.
	empty() ramp(28, 32) box(10, 14, 0, 40, 10, 40)
	fresh(-3, 2.6, 2) way = vec(1, 0, 0) go(2)
	check(body.Position.X < 14 and math.abs(body.Position.Z - 2) < 0.05, "under a low roof you stop, and are not moved aside")
	empty() ramp(28, 32) box(10, 14, 2 + 1.1, 40, 10, 2)
	fresh(-3, 2.6, 2) way = vec(1, 0, 0) go(2)
	check(body.Position.X < 14 and math.abs(body.Position.Z - 2) < 0.05, "nor by a beam over most of you")
end
-- Off the open side of a ramp, on the last inch of it: over the edge, not held there.
for _, off in ipairs({ 0.01, 0.05 }) do
	for _, degrees in ipairs({ 5, 30 }) do
		empty() ramp(28, 32)
		fresh(8, 8 * math.tan(math.rad(28)) + 2.5 + 0.6, 4 + 0.98 - off) go(0.2)
		way = vec(math.cos(math.rad(degrees)), 0, math.sin(math.rad(degrees)))
		State.wantsSprint = true
		local high = body.Position.Y
		go(1, function() high = math.max(high, body.Position.Y) end)
		check(feet() < 0.1 and body.Position.Z > 5, ("over the side of a ramp by %.2f, %d degrees out: %.2f, %.2f up"):format(off, degrees, body.Position.Z, feet()))
		check(high < 9, "and not thrown up by it")
	end
end

-- JUMPING INTO A SLOPE you can stand on is landing on it: on at your pace, on
-- the ground, with a jump to be had. Never a slide up it.
for _, degrees in ipairs({ 20, 30, 40 }) do
	for _, from in ipairs({ -4, -1.6, 4 }) do
		empty() ramp(degrees, 50)
		local t = math.tan(math.rad(degrees))
		fresh(from - 14, 2.6, 2)
		if from > 0 then ramp(degrees, 50) fresh(from, from * t + 1 * t + 2.6, 2) end
		State.wantsSprint = true
		way = vec(1, 0, 0)
		go(9, function() return body.Position.X > from + (from > 0 and 4 or 0) end)
		local pace = speed()
		jump() go(0.35)
		local air = 0
		go(0.35, function() if not State.isGrounded then air = air + 1 end end)
		check(air < 12 and speed() > pace - 0.5, ("jumping into %d degrees from %.1f at %.1f: %d frames off it, %.1f after"):format(degrees, from, pace, air, speed()))
	end
end
do   -- Far faster than a run it is a trick (mv_rampSlide): up it and off the top.
	local function fast(at, slides)
		local was = values.mv_rampSlide
		values.mv_rampSlide = slides or was
		empty() ramp(28, 16)
		fresh(-6, 2.6, 2) go(0.1) way = vec(1, 0, 0)
		State.velocity = vec(at, 0, 0) jump()
		local top = 0
		go(1.2, function() top = math.max(top, feet()) end)
		values.mv_rampSlide = was
		return top
	end
	check(fast(56) > 10, ("a ramp taken at 56 throws you off its top: %.1f"):format(fast(56)))
	check(fast(56, 0) < fast(56) - 1, ("mv_rampSlide 0: you land on it: %.1f"):format(fast(56, 0)))
end

-- Down between two faces too steep to stand on: held, but not for good.
for _, degrees in ipairs({ 50, 70 }) do
	empty()
	local x, y = 10 * math.cos(math.rad(degrees)), 10 * math.sin(math.rad(degrees))
	slope(-x, y, 0, 0)
	slope(0, 0, x, y)
	parts[1].CanCollide = false
	fresh(0.3, 12, 0)
	go(2)
	local y0, top = feet(), -math.huge
	check(State.isGrounded, ("held between two %d-degree faces, you stand"):format(degrees))
	jump()
	go(0.6, function() top = math.max(top, feet()) end)
	check(top - y0 > 3, ("and can jump out: %.2f"):format(top - y0))
end
-- One such face alone is still a slide.
empty()
slope(-20, 24, 0, 0)
parts[1].CanCollide = false
fresh(-12, 19, 0)
local held = 0
go(0.5, function() if State.isGrounded then held = held + 1 end end)
check(held == 0, "a steep face with nothing in the way is slid down, not stood on")

--=====================================================================
-- CROUCH AND PRONE
--=====================================================================
section(1)

-- Onto the highest shelf a jump reaches, with a key pressed on the way up.
local function shelf(height, key)
	empty()
	box(0, height / 2, -40, 20, height, 60)
	fresh(0, 2.6, 5)
	State.wantsSprint = true
	way = AHEAD
	local jumped, pressed = false, false
	go(1.6, function(at)
		if not jumped and at.Z < -4.5 then jumped = true jump()
		elseif jumped and not pressed and not State.isGrounded then pressed = true if key then key() end end
	end)
	return feet() > height - 0.1
end
check(shelf(4.5) and not shelf(5.5), "a jump gets onto 4.5, not 5.5")
check(shelf(6.5, function() crouch(true) end), "a crouch-jump gets onto 6.5")
check(not shelf(5.5, prone), "prone in the air is no higher jump")

empty()
fresh(0, 2.6, 0)
go(0.2)
jump()
go(0.2)
prone()
go(0.1)
check(body.Size.Y == 5 and not State.isProne, "prone pressed in the air waits")
go(1.2)
check(State.isProne and math.abs(body.Size.Y - 1.5) < 0.01, "and is done on landing")
prone()
go(1)
jump()
go(0.2)
prone()
go(0.1)
prone()
go(1.2)
check(not State.isProne and body.Size.Y == 5, "pressed twice in the air, it is forgotten")

-- The eye never jumps: a stance taken in the air moves the feet.
for _, key in ipairs({ function() crouch(true) end, prone }) do
	fresh(0, 2.6, 0)
	go(0.2)
	jump()
	local frames, last, step, before = 0, nil, nil, nil
	local worst = 0
	go(0.5, function(_, eye)
		frames = frames + 1
		if frames == 13 then key() end
		if last then
			step = eye - last
			if before and frames > 5 then worst = math.max(worst, math.abs(step - before)) end
			before = step
		end
		last = eye
	end)
	check(worst < 0.12, ("a stance taken in the air jolts the eye by %.2f"):format(worst))
end

-- Under something too low to stand: jump asks to stand, and forgets it.
empty()
box(0, 8.6, -30, 20, 10, 40)   -- 3.6 over the floor, from z -10
fresh(0, 2.6, -5)
crouch(true)
go(0.6)
way = AHEAD
go(2)
check(body.Position.Z < -13 and body.Size.Y < 3.1, "crouched, you go under it")
way = V3.zero
jump()
go(1)
check(not State.wantsStand, "no room to stand and jump: not kept for later")
way = -AHEAD
go(3)
check(body.Position.Z > -8 and body.Size.Y < 3.1, "clear of it, crouch still held: crouched")

-- Let go of crouch as you go under: a crouch until you are out, not a run.
empty()
box(0, 9.2, -30, 20, 10, 40)   -- 4.2 over the floor
fresh(0, 2.6, -8)
crouch(true)
go(0.6)
way = AHEAD
go(1, function(at) return at.Z < -9.5 end)
crouch(false)
go(1)
check(State.isCrouching and speed() < 12, ("let go under a low roof: crouched, at %.1f"):format(speed()))
way = -AHEAD
go(2.5)
check(not State.isCrouching and body.Size.Y == 5, "and up again once clear")

--=====================================================================
-- FROZEN, DIVES, WATER
--=====================================================================
section(2)

empty()
fresh(0, 2.6, 0)
State.wantsSprint = true
way = AHEAD
go(1)
LocalPlayer.attrs.Frozen = true
go(0.1, nil, 144)
local lo, hi = math.huge, -math.huge
go(0.5, function(at) lo, hi = math.min(lo, at.Z), math.max(hi, at.Z) end, 144)
check(hi - lo == 0, ("frozen, you are drawn still: moved about by %.3f"):format(hi - lo))
jump()
go(0.5)
LocalPlayer.attrs.Frozen = nil
way = V3.zero
local top = 0
go(0.8, function() top = math.max(top, feet()) end)
check(top < 0.05, ("a jump pressed frozen does not go off after: %.2f"):format(top))

local function water()
	local w = box(0, -20, -60, 200, 40, 100)   -- its top at 0, from z -10
	w.CanCollide = false
	w.tags = { Water = true }
	w.GetAttribute = quiet
	w.IsDescendantOf = function() return true end
	w = given(w)
	table.insert(waters, w)
	tagged.Water = waters
	waterAdded(w)
end
empty()
parts = {}
box(0, -20, 40, 200, 40, 100)
box(0, -42, -60, 200, 4, 100)
water()
fresh(0, 2.6, 5)
State.wantsSprint = true
way = AHEAD
go(0.4)
State.diveRequested = true
go(1.5)
check(not State.isDiving and not State.isProne, "a dive into deep water ends there")
State.spaceHeld = true
local from = feet()
go(1)
check(feet() > from + 2, ("and you swim: up by %.1f"):format(feet() - from))
State.spaceHeld = false
prone()
go(0.5)
check(not State.isProne and body.Size.Y == 5, "no lying down in the water")

-- On land it ends lying down, as ever.
empty()
fresh(0, 2.6, 50)
State.wantsSprint = true
way = AHEAD
go(0.8)
State.diveRequested = true
go(0.15)
check(State.isDiving, "sprinting, a dive")
go(1.2)
check(not State.isDiving and State.isProne, "and down where it lands")

--=====================================================================
-- TRICKS (mv_tricks)
--=====================================================================
section(2)

local RIGHT = vec(1, 0, 0)
local hopFeel = { mv_hopDownhill = values.mv_hopDownhill, mv_bounce = values.mv_bounce, mv_tricks = values.mv_tricks }
local function with(over, fn)
	for k, v in pairs(over) do values[k] = v end
	local a, b, c = fn()
	for k, v in pairs(hopFeel) do values[k] = v end
	return a, b, c
end

-- HOPS: down (or up) a long slope `deg` steep, jumping on every landing or
-- `late` seconds after it. The speed at the start and at the last.
local function hop(deg, late, seconds)
	empty()
	local rise = math.tan(math.rad(deg)) * 600
	slope(-20, 0, 580, -rise)
	parts[1].Position = vec(0, -600, 0)
	parts[1].CFrame = CF.new(0, -600, 0)
	fresh(-10, 2.6 - math.tan(math.rad(deg)) * 10 + 0.5, 0)
	State.wantsSprint = true
	way = RIGHT
	go(1)
	local first, down = speed(), 0
	go(seconds or 5, function()
		down = State.isGrounded and down + 1 / 60 or 0
		if late == 0 or down > (late or 99) then jump() end
	end)
	return first, speed()
end
local a, b = hop(20, 0)
check(b > a + 20, ("hopping down 20 degrees you gain: %.1f to %.1f"):format(a, b))
check(b <= values.mv_trickMaxSpeed + 0.5, ("and no more than mv_trickMaxSpeed: %.1f"):format(b))
a, b = hop(10, 0)
check(b > a + 10, ("10 degrees gives less, but gives: %.1f to %.1f"):format(a, b))
a, b = hop(35, 0)
check(b <= values.mv_trickMaxSpeed + 0.5, ("a steep one stops at the cap too: %.1f"):format(b))
a, b = hop(0, 0)
check(math.abs(b - a) < 0.5, ("flat ground gives nothing: %.1f to %.1f"):format(a, b))
a, b = hop(-15, 0, 2)
check(b < a + 0.5, ("nor does uphill: %.1f to %.1f"):format(a, b))
a, b = hop(20, 0.2, 3)
check(b < a + 0.5, ("a jump long after landing is just a jump: %.1f to %.1f"):format(a, b))
a, b = hop(20, nil, 2)
check(math.abs(b - a) < 0.5, ("nor does running down it: %.1f to %.1f"):format(a, b))
for _, deg in ipairs({ 10, 20, 30, 35 }) do
	a, b = with({ mv_tricks = false }, function() return hop(deg, 0) end)
	check(math.abs(b - a) < 0.5, ("off, a slope of %d gives nothing by luck: %.1f to %.1f"):format(deg, a, b))
end

-- BOUNCES: off a tower `high` up, onto a face `deg` steep whose foot is
-- `out` studs from it, strafed at (W and D, or the `keys` given; `turn`: how
-- far off the way you go they push). How far up you go after, and where you
-- come down. NOTHING SAYS A BOUNCE HAPPENED, so it is known by the fall
-- turning into a climb.
local STRAFE = { 1, 1 }
local fell
local function thrown()
	local was, now = fell, State.velocity.Y
	fell = now
	return (was or 0) < -20 and now > 1
end
local function fall(high, deg, out, over, keys, turn)
	return with(over or {}, function()
		empty()
		box(-30, high / 2, 0, 60, high, 60)
		local r = math.rad(deg)
		slope(out, 0, out + 14 * math.cos(r), 14 * math.sin(r))
		fresh(-20, high + 2.6, 0)
		State.wantsSprint = true
		way, axes, fell = RIGHT, keys or STRAFE, nil
		for k in pairs(heard) do heard[k] = nil end
		local top
		local times = 0
		go(4, function()
			if thrown() then times = times + 1 end
			if times > 0 then top = math.max(top or 0, feet()) end
			-- (Off the tower: the keys as asked, and the way they push.)
			if turn and body.Position.X > 0 then way = vec(math.cos(math.rad(turn)), 0, math.sin(math.rad(turn))) end
			return State.isGrounded and body.Position.X > 2 or nil
		end)
		return top, body.Position.X, times
	end)
end
local top, x, times = fall(16, 55, 12)
check(top and times == 1, "a fall onto a steep face at a strafe angle is a bounce, once")
local told
for k in pairs(heard) do if k ~= "land" then told = k end end
check(not told, "and nothing says so: " .. tostring(told))
for _, c in ipairs({ { "W+A", { 1, -1 } }, { "S+A", { -1, -1 } }, { "S+D", { -1, 1 } }, { "a stick well over to the side", { 0.5, 0.87 } } }) do
	check(fall(16, 55, 12, nil, c[2]), c[1] .. " bounces too")
end
for _, c in ipairs({ { "W", { 1, 0 } }, { "S", { -1, 0 } }, { "A", { 0, -1 } }, { "D", { 0, 1 } }, { "a stick nearly straight", { 0.97, 0.25 } }, { "no key", { 0, 0 } } }) do
	check(not fall(16, 55, 12, nil, c[2]), c[1] .. " alone slides you off")
end
check(not fall(16, 55, 12, nil, STRAFE, 45), "nor does the side key tapped in the air, the view as it was")
check(fall(16, 55, 12, nil, STRAFE, 20), "a little off the angle is near enough")
check(top and top > 13 and x > 30, ("up off it and over: %.1f high, down %.1f out"):format(top or 0, x))
local shallow, far = fall(16, 45, 12)
check(shallow and top and shallow < top and far > x, ("a flatter face throws you further, not so high: %.1f high, %.1f out"):format(shallow or 0, far))
top = fall(16, 55, 12, { mv_bounce = false })
check(not top, "not with mv_bounce off")
top = fall(16, 55, 12, { mv_tricks = false })
check(not top, "nor with mv_tricks off")
top, x = fall(16, 38, 12)
check(not top, "a slope you can stand on is landed on")
top = fall(16, 78, 8)
check(not top, "a wall, near enough, is a wall")
top = fall(3, 55, 3)
check(not top, "a small drop only slides")

-- Its speed is all kept, whatever way it is turned.
do
	empty()
	box(-30, 8, 0, 60, 16, 60)
	local r = math.rad(55)
	slope(12, 0, 12 + 14 * math.cos(r), 14 * math.sin(r))
	fresh(-20, 18.6, 0)
	State.wantsSprint = true
	way, axes, fell = RIGHT, STRAFE, nil
	local before, after
	go(3, function()
		local v = State.velocity.Magnitude
		if thrown() then after = v return true end
		before = v
	end, 120)
	check(after and math.abs(after - before) < 3, ("all your speed comes with you: %.1f to %.1f"):format(before or 0, after or 0))
end

-- Along the face, falling as fast: a surf, not a bounce.
do
	empty()
	box(-30, 8, 0, 60, 16, 60)
	local r = math.rad(55)
	slope(3, -8, 3 + 26 * math.cos(r), -8 + 26 * math.sin(r))
	fresh(-6, 18.6, 25)
	State.wantsSprint = true
	way, axes, fell = vec(0.35, 0, -1).Unit, STRAFE, nil
	local up
	go(1.5, function() up = thrown() or up end)
	check(not up, "ridden along, a steep face is a surf")
end

-- Jumping about on the flat, at walls and up steps, never bounces.
do
	empty()
	box(20, 4, 0, 4, 8, 60)
	box(8, 0.75, 0, 6, 1.5, 60)
	fresh(-20, 2.6, 0)
	State.wantsSprint = true
	way, axes, fell = RIGHT, STRAFE, nil
	local up
	go(4, function() up = up or thrown() and not State.isGrounded and heard.jump == nil if State.isGrounded then heard.jump = nil jump() end end)
	check(not up, "a jump is a jump")
end

--=====================================================================
-- ICE, CONVEYORS, SLIDES
--=====================================================================
section(2)

-- However slippery the floor, you get going from a standstill.
for _, friction in ipairs({ 0.1, 0.03, 0 }) do
	for _, how in ipairs({ "run", "crouch", "prone" }) do
		empty()
		parts[1].CurrentPhysicalProperties = { Friction = friction }
		fresh(0, 2.6, 0)
		go(0.3)
		if how == "crouch" then crouch(true) elseif how == "prone" then prone() end
		go(0.9)
		way = AHEAD
		go(0.5)
		local half = speed()
		go(1.5)
		check(half > 2 and speed() > math.min(half + 1, 3.9), ("on friction %.2f, a %s from a standstill: %.1f, then %.1f"):format(friction, how, half, speed()))
		way = V3.zero
		go(12)
		check(speed() == 0, ("and it stops in the end (%.2f)"):format(speed()))
	end
end

local function belt(p, attrs)
	p.tags, p.attrs = { Conveyor = true }, attrs
	p.GetAttribute = function(self, k) return self.attrs[k] end
	return p
end
-- A slope whose front faces from (x0, y0) to (x1, y1), 60 wide.
local function facing(x0, y0, x1, y1, attrs)
	local p = slope(x0, y0, x1, y1)
	p.CFrame = CF.fromMatrix(p.Position, V3.zAxis, p.CFrame.u, V3.zAxis:Cross(p.CFrame.u))
	p.Size = vec(p.Size.Z, p.Size.Y, p.Size.X)
	p.half, p.axes = p.Size / 2, nil
	return belt(p, attrs)
end
local function pace(axis, t) local a = body.Position[axis] go(t or 0.5) return (body.Position[axis] - a) / (t or 0.5) end

-- A conveyor: 60 long, running to -z.
do
	local function on(z, attrs) empty() belt(box(0, 0, 0, 8, 1, 60), attrs or { Speed = 10 }) fresh(0, 3.05, z) end
	on(20) go(0.4)
	check(math.abs(pace("Z") + 10) < 0.3 and speed() < 0.2, "a conveyor carries you, standing still on it")
	on(20, {}) go(0.4)
	check(math.abs(pace("Z") + 8) < 0.3, "at 8 with no Speed")
	on(-20, { Speed = -10 }) go(0.4)
	check(math.abs(pace("Z") - 10) < 0.3, "backwards under 0")
	on(0, { Speed = 10, Enabled = false }) go(0.4)
	check(math.abs(pace("Z")) < 0.01, "not while it is off")
	on(28) way = AHEAD go(0.6)
	local with = -pace("Z", 0.3)
	on(-28) way = vec(0, 0, 1) go(0.6)
	local against = pace("Z", 0.3)
	check(math.abs(with - against - 20) < 1 and against > 5, ("running with it %.1f, against it %.1f"):format(with, against))
	on(10) go(0.4) jump() go(0.1)
	check(math.abs(State.velocity.Z + 12) < 0.6 and not State.isGrounded, ("a jump off takes it along: %.1f"):format(-State.velocity.Z))
	-- Off the end onto the floor: no jerk, and to a stop.
	empty() box(0, 0, 0, 200, 1, 200) belt(box(0, 0.01, 0, 8, 1, 20), { Speed = 10 }) fresh(0, 3.05, 5)
	local last, prev, jerk
	go(3, function(at) if prev then local v = (at.Z - prev) * 60 if last and State.gameTime > 0.4 then jerk = math.max(jerk or 0, math.abs(v - last)) end last = v end prev = at.Z end)
	jerk = jerk or 0
	check(jerk < 1.6 and body.Position.Z < -10 and body.Position.Z > -14, ("off its end you run it off: %.1f, by at most %.1f at once"):format(body.Position.Z, jerk))
	-- Against a wall.
	empty() belt(box(0, 0, 0, 8, 1, 40), { Speed = 20 }) box(0, 5, -20, 10, 10, 2) fresh(0, 3.05, 0) go(2)
	check(math.abs(body.Position.Z + 18) < 0.1, "held at a wall, not pushed into it")
	-- Up and down a slope, on your feet.
	for _, way_ in ipairs({ 1, -1 }) do
		empty()
		facing(-20, 0, 20, 20, { Speed = 10 * way_ }) fresh(0, 14, 0) go(0.5)
		local a = body.Position go(0.5)
		local d = (body.Position - a) * 2
		check(math.abs(d.Magnitude - 10) < 0.6 and d.X * way_ > 0 and State.isGrounded and not State.isProne, ("a slope's: %.1f along, %.1f up"):format(d.X, d.Y))
	end
	-- Roblox's own.
	empty() local p = box(0, 0, 0, 40, 1, 40) p.Anchored, p.AssemblyLinearVelocity = true, vec(6, 0, 0) fresh(0, 3.05, 0) go(0.4)
	check(math.abs(pace("X") - 6) < 0.3, "an anchored part with a velocity of its own carries you too")
end

-- A slide: flat, sloping, and steeper than you could stand on.
for _, degrees in ipairs({ 0, 25, 60 }) do
	empty()
	local a = math.rad(degrees)
	facing(-60 * math.cos(a), 60 * math.sin(a) + 0.1, 0, 0.1, { Speed = 30, Slide = true })
	fresh(-56 * math.cos(a), 56 * math.sin(a) + 5, 0)
	local lay, fast, off, rode = false, 0, 0, 0
	go(6, function()
		if State.sliding then
			rode = rode + 1
			lay = lay or State.isProneStance
			fast = math.max(fast, speed())
			if not State.isGrounded then off = off + 1 end
			if rode == 50 then jump() end
		end
	end)
	check(rode > 60 and lay and off < 8, ("a slide of %d degrees has you prone, and on it (%d of %d frames off)"):format(degrees, off, rode))
	check(math.abs(fast - 30 * math.cos(a)) < 3, ("...at its speed: %.1f across the ground"):format(fast))
	check(not State.sliding and not State.isProne and body.Size.Y > 4.9 and speed() == 0, "...and up again at the end")
end
do
	empty() belt(box(0, 0, 0, 40, 1, 200), { Speed = 25, Slide = true })
	fresh(0, 3.05, 90) way = RIGHT go(1.5)
	check(math.abs(State.velocity.X - 7) < 0.5, "you can lean across a slide")
	way = vec(0, 0, 1) go(1)
	check(math.abs(State.velocity.Z + 25) < 0.5, "but not run back up it")
	empty() belt(box(0, 0, 0, 40, 1, 20), { Speed = 25, Slide = true })
	fresh(0, 3.05, 0) prone() go(2.5)
	check(State.isProne and not State.sliding and body.Position.Z < -10, "lying down before it, you stay so after")
	fresh(0, 3.05, 0) crouch(true) go(2.5)
	check(State.isCrouching and not State.isProne, "with crouch held you end up crouched")
end

--=====================================================================
-- ROBLOX TERRAIN  (GlacierModules/TerrainHull): never through it
--=====================================================================
section(2)

local function land(k, up)
	parts, terrain.k = {}, k
	fresh(0, 2.5 + (up or 0.05), 0)
end
local function under() return feet() - terrain.k * body.Position.X end
for _, k in ipairs({ 0, 0.4, 0.8 }) do
	local on = ("terrain sloping %d%%: "):format(k * 100)
	land(k) go(1)
	local at, most, off = body.Position, 0, 0
	go(1.5, function() most = math.max(most, (body.Position - at).Magnitude) if not State.isGrounded then off = off + 1 end end)
	check(off == 0 and most < 0.02, on .. ("standing on it (moved %.3f, %d frames off it)"):format(most, off))
	-- Crouched in the air, the feet come back down on the way: into the ground, once.
	way = RIGHT
	local low = 0
	local function see() low = math.min(low, under()) end
	for _ = 1, 5 do
		jump() crouch(true) go(0.25, see) crouch(false) go(0.9, see)
	end
	check(low > -0.3, on .. ("crouch-jumping up it (lowest %.2f)"):format(low))
	way = RIGHT go(0.6) local x = body.Position.X go(0.5)
	local up = (body.Position.X - x) * 2
	land(0) go(0.3) way = RIGHT go(0.9) x = body.Position.X go(0.5)
	check(math.abs(up - (body.Position.X - x) * 2) < 0.5, on .. "as fast as on the flat")
end
do
	land(0) go(0.3) box(0.4, 5.6, 0, 6, 2, 6) go(1)
	check(feet() > -0.3, "a rock on your head does not push you through the ground")
	land(0) go(0.3) prone() go(1) prone() go(1)
	check(feet() > -0.1 and body.Size.Y > 4.9, "down and up again on it")
	-- Sent later than you were. (Nobody waits for the ground who falls up.)
	if not OVER then
	land(nil) body.CFrame = CF.new(0, 9, 0) body.attrs.Footing = vec(0, 0, 0) go(3)
	check(math.abs(body.Position.Y - 9) < 0.01, "spawned over terrain that is still on its way: held")
	terrain.k = 0 go(1.5)
	check(State.isGrounded and math.abs(feet()) < 0.2, "and down onto it once it is here")
	end
	land(nil) body.CFrame = CF.new(0, 9, 0) go(0.5)
	check(body.Position.Y < 8.5, "nobody waits where the server saw none")
	terrain.k = nil
end

--=====================================================================
-- TURNED OVER, and back  (Player/Flip)
--=====================================================================
section(2)
if not OVER then
	local Flip, LOST = env.require("Flip"), env.require("UpsideDown").LOST
	LocalPlayer.UserId = 1
	local function near(a, b, by) return math.abs(a - b) < (by or 0.02) end
	-- A hall: its floor at 0, its ceiling at 20, both 800 across.
	local function hall()
		empty() box(0, 22, 0, 800, 4, 800)
		fresh(0, 2.6, 0)
		go(0.3)
	end
	hall()
	way = AHEAD go(1)
	local run = State.velocity
	local at = body.Position
	local told = nil
	Flip.OnTurn(function(over) told = over end)
	Flip.Set(true)
	check(told == true and State.upsideDown and (body.Position - at).Magnitude == 0, "turned over where you stand")
	check(near(State.velocity.Z, -run.Z) and near(State.velocity.X, run.X), "running the same way, in the world")
	check(near(State.cameraX % 360, 180) and near(Flip.AnglesTo(vec(0, 0, -1)) % 360, 180), "and looking the same way")
	check(near(Flip.Roll(), math.pi), "the view has all of its roll to come")
	local quick = run.Magnitude
	way = vec(0, 0, 1)      -- (what was ahead, as you have it now)
	local top, slow = 0, math.huge
	go(0.25, function() slow = math.min(slow, speed()) end)
	check(not State.isGrounded and body.Position.Y > at.Y + 1.5, ("you fall up: %.2f to %.2f"):format(at.Y, body.Position.Y))
	check(slow > quick - 0.5, ("at the pace you had: %.1f of %.1f"):format(slow, quick))
	go(1)
	check(Flip.Roll() == 0, "rolled over")
	check(State.isGrounded and near(body.Position.Y, 17.5, 0.1), ("and stand on the ceiling: %.2f"):format(body.Position.Y))
	local z = body.Position.Z
	go(0.5)
	check(body.Position.Z < z - 8, ("running on along it: %.1f"):format(body.Position.Z - z))
	jump() go(0.05)
	local lowest = body.Position.Y
	go(1, function() lowest = math.min(lowest, body.Position.Y) end)
	check(lowest < 16 and lowest > 12 and State.isGrounded, ("a jump is down off it (%.1f), and back"):format(17.5 - lowest))
	crouch(true) go(0.6)
	check(near(body.Position.Y + body.Size.Y / 2, 20, 0.1) and body.Size.Y < 4, "crouched, your feet stay on it")
	crouch(false) go(0.6)
	-- Back: down to the floor.
	way = V3.zero go(1)
	Flip.Set(false)
	check(told == false and near(State.cameraX % 360, 0), "back the right way up, looking where you were")
	go(1.5)
	check(State.isGrounded and near(body.Position.Y, 2.5, 0.1) and speed() < 0.1, ("and down on the floor: %.2f"):format(body.Position.Y))
	-- In the middle of a jump: how fast you rise is how fast you fall, turned.
	hall() jump() go(0.1)
	local rise = State.velocity.Y
	Flip.Set(true)
	check(rise > 5 and near(State.velocity.Y, -rise), "in mid-jump: what you had is kept")
	Flip.Set(false)
	check(near(State.velocity.Y, rise), "there and back is as it was")
	-- To the server's word, and never while you drive.
	hall()
	LocalPlayer.attrs.UpsideDown = true
	Flip.Follow()
	check(State.upsideDown and Flip.Roll() == 0, "a new body starts the way up it is to be")
	State.inVehicle = true Flip.Follow()
	check(not State.upsideDown, "in a car, the right way up")
	State.inVehicle = false Flip.Follow()
	check(State.upsideDown and Flip.Roll() > 3, "out of it, over you go")
	LocalPlayer.attrs.UpsideDown = nil Flip.Follow()
	check(not State.upsideDown, "and back when the server says")
	values.sv_upsidedown = true Flip.Follow()
	check(State.upsideDown, "sv_upsidedown 1: everybody")
	LocalPlayer.attrs.UpsideDown = false Flip.Follow()
	check(not State.upsideDown, "but whom it says not")
	values.sv_upsidedown = false
	-- Nothing up there: you are gone, a good way over where you turned.
	empty() fresh(0, 2.6, 0) go(0.3)
	Flip.Set(true)
	local from = body.Position.Y
	fallen = 0
	go(60, function() return fallen > 0 end)
	check(fallen > 0 and body.Position.Y - from > LOST and body.Position.Y - from < LOST + 350,
		("into the sky: gone, %.0f studs up"):format(body.Position.Y - from))
	check(near(State.velocity.Y, 0), "and stopped there")
	Flip.Set(false)
end

print((OVER and "ceilings" or "movement") .. (": %d checks, %d failed"):format(checks, fails))
os.exit(fails == 0 and 0 or 1)
