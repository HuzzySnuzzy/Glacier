-- tools/test_movement.lua: the player's own movement -- the real Physics,
-- HullCollision, MovementMath and Water, a tick at a time, in a world of
-- boxes -- outside Roblox. What it guards: things that stopped you dead,
-- left you hanging or shook the view for no reason you could see.
-- Run by tools/check_place.py; prints FAIL: lines.
--
--   lua5.1 tools/test_movement.lua <repo root>

local root = arg[1] or "."
local PLAYER = root .. "/src/ServerScriptService/Glacier1/Player/"
local MODULES = root .. "/src/ReplicatedStorage/GlacierModules/"

local checks, fails = 0, 0
local function check(cond, what)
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
	local from = p - q.Position
	local t0, t1, normal, inside = -math.huge, math.huge, nil, true
	for i, a in ipairs(axes) do
		local r = reach[i] + math.abs(a.X) * e.X + math.abs(a.Y) * e.Y + math.abs(a.Z) * e.Z
		local s, v = from:Dot(a), d:Dot(a)
		if math.abs(s) >= r - 1e-6 then inside = false end
		if math.abs(v) < 1e-9 then
			if math.abs(s) >= r - 1e-6 then return nil end
		else
			local x, y = (-r - s) / v, (r - s) / v
			if x > y then x, y = y, x end
			if x > t0 then t0, normal = x, a * (v > 0 and -1 or 1) end
			t1 = math.min(t1, y)
			if t0 > t1 then return nil end
		end
	end
	if inside or t0 < -1e-6 or t0 > 1 then return nil end
	return math.max(t0, 0), normal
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
local workspace = {
	CurrentCamera = { CFrame = CF.new() }, FallenPartsDestroyHeight = -500,
	Raycast = function(_, p, d) return cast(p, V3.zero, d) end,
	Blockcast = function(_, c, size, d) return cast(c.Position, size / 2, d) end,
	GetPartBoundsInBox = function(_, c, size)
		local out = {}
		for _, q in ipairs(parts) do
			local reach = q.half.Magnitude + size.Magnitude / 2
			if (q.Position - c.Position).Magnitude <= reach then table.insert(out, q) end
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
local remotes = { FindFirstChild = function() return { FireServer = quiet } end }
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
local loaded = {
	Config = Config,
	Visuals = { PlayAnim = quiet }, Sounds = { Push = quiet },
	ViewBob = { Punch = quiet, Land = quiet }, ViewSway = { Land = quiet, Jump = quiet },
	Flinch = { SpeedScale = one }, Regions = { GravityAt = one },
	PlayerMods = { On = no, Scale = one }, MoveShapes = { Apply = function(p) return p end },
	JumpPadRide = { Check = no, Step = quiet },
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
local waters = {}
local function fresh(x, y, z)
	for k in pairs(State) do State[k] = nil end
	for k, v in pairs(atFirst) do State[k] = v end
	table.clear(LocalPlayer.attrs)
	body = { Size = vec(2, 5, 2), CFrame = CF.new(x, y, z) }
	setmetatable(body, { __index = function(t, k) if k == "Position" then return t.CFrame.Position end end })
	State.playerBody, State.gameTime, State.cameraX = body, 0, 0
	State.currentCamHeight = values.cl_standingCamHeight
	State.playerPuppet = { FindFirstChild = quiet }
	way = V3.zero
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
	local dt = 1 / (fps or 60)
	for _ = 1, math.floor(t / dt + 0.5) do
		clock, State.gameTime = clock + dt, State.gameTime + dt
		State.wishDir = (LocalPlayer.attrs.Frozen or State.isDiving) and V3.zero or way
		State.forwardMoveAxis = State.wishDir.Magnitude > 0 and 1 or 0
		Physics.Update(dt)
		-- (Visuals: the eye eases to its stance's height over the drawn place.)
		local want = (State.isProne or State.isDiving) and values.cl_proneCamHeight
			or State.isCrouching and values.cl_crouchingCamHeight or values.cl_standingCamHeight
		State.currentCamHeight = State.currentCamHeight + (want - State.currentCamHeight) * (1 - math.exp(-12 * dt))
		if each then
			local at = State.prevBodyPos and State.prevBodyPos:Lerp(State.curBodyPos, State.tickAlpha) or body.Position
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

print(("movement: %d checks, %d failed"):format(checks, fails))
os.exit(fails == 0 and 0 or 1)
