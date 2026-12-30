-- tools/test_upsidedown.lua: who is upside down and who may be (GlacierModules/
-- UpsideDown), the triggers that turn a player over and back (TriggerServer), and the
-- console's `upsidedown`. The moving itself: tools/test_ceilings.lua.
-- Run by tools/check_place.py; prints FAIL: lines.
--
--   lua5.1 tools/test_upsidedown.lua <repo root>

local root = arg[1] or "."
local checks, fails = 0, 0
local function check(ok, what) checks = checks + 1 if not ok then fails = fails + 1 print("FAIL: " .. what) end end
local function read(path) local f = assert(io.open(root .. "/src/" .. path)) local s = f:read("*a") f:close() return s end
local function near(a, b) return math.abs(a - b) < 1e-6 end

-- ---- vectors and frames -----------------------------------------------------
local V, C = {}, {}
Vector3 = { new = function(x, y, z) return setmetatable({ X = x or 0, Y = y or 0, Z = z or 0 }, V) end }
local vec = Vector3.new
V.__add = function(a, b) return vec(a.X + b.X, a.Y + b.Y, a.Z + b.Z) end
V.__sub = function(a, b) return vec(a.X - b.X, a.Y - b.Y, a.Z - b.Z) end
V.__mul = function(a, k) return vec(a.X * k, a.Y * k, a.Z * k) end
V.__index = function(v, k)
	if k == "Magnitude" then return math.sqrt(v.X ^ 2 + v.Y ^ 2 + v.Z ^ 2) end
	if k == "Unit" then return v * (1 / v.Magnitude) end
end
local function cross(a, b) return vec(a.Y * b.Z - a.Z * b.Y, a.Z * b.X - a.X * b.Z, a.X * b.Y - a.Y * b.X) end
-- (Three columns and a place.)
local function frame(p, x, y, z) return setmetatable({ Position = p, x = x, y = y, z = z }, C) end
local function spin(c, v) return c.x * v.X + c.y * v.Y + c.z * v.Z end
C.__index = function(c, k)
	if k == "UpVector" then return c.y elseif k == "LookVector" then return c.z * -1 end
	if k == "PointToObjectSpace" then
		return function(_, p)
			local d = p - c.Position
			return vec(d.X * c.x.X + d.Y * c.x.Y + d.Z * c.x.Z, d.X * c.y.X + d.Y * c.y.Y + d.Z * c.y.Z, d.X * c.z.X + d.Y * c.z.Y + d.Z * c.z.Z)
		end
	end
end
C.__mul = function(a, b)
	if getmetatable(b) == V then return a.Position + spin(a, b) end
	return frame(a.Position + spin(a, b.Position), spin(a, b.x), spin(a, b.y), spin(a, b.z))
end
CFrame = {
	new = function(p) return frame(p, vec(1), vec(0, 1), vec(0, 0, 1)) end,
	fromMatrix = frame,
	lookAt = function(p, at)
		local z = (p - at).Unit
		local x = cross(vec(0, 1, 0), z).Unit
		return frame(p, x, cross(z, x), z)
	end,
}
typeof = function(v) local m = getmetatable(v) return m == V and "Vector3" or m == C and "CFrame" or type(v) end
local function same(a, b) return near(a.X, b.X) and near(a.Y, b.Y) and near(a.Z, b.Z) end

-- ---- the engine round it ----------------------------------------------------
local clock = 100
os.clock = function() return clock end
local function thing(name, attrs)
	local o = { Name = name, attrs = attrs or {}, Parent = workspace }
	function o:GetAttribute(k) return self.attrs[k] end
	function o:SetAttribute(k, v) self.attrs[k] = v end
	function o:GetFullName() return self.Name end
	function o:IsA(c) return c == self.class end
	return o
end
local byId = {}
local function player(name, id) local p = thing(name) p.UserId, p.class = id, "Player" byId[id] = p return p end
local Config = { sv_upsidedown = false }
local Players = { GetPlayerByUserId = function(_, id) return byId[id] end }
workspace = thing("Workspace")
local folder = { WaitForChild = function(_, k) return k end }
game = { GetService = function(_, k) return k == "Players" and Players or { WaitForChild = function() return folder end } end }
require = function(k) return assert(({ Config = Config })[k], k) end
local U = assert(loadstring(read("ReplicatedStorage/GlacierModules/UpsideDown.luau"), "@UpsideDown"))()

-- ---- who ---------------------------------------------------------------------
local ann, bob = player("Ann", 7), player("Bob", 8)
check(not U.Of(ann), "nobody, to begin with")
Config.sv_upsidedown = true
check(U.Of(ann) and U.Of(bob), "sv_upsidedown: everyone")
U.Set(ann, false)
check(not U.Of(ann) and U.Of(bob), "but one player told otherwise")
Config.sv_upsidedown = false
U.Set(ann, true)
check(U.Of(ann) and not U.Of(bob), "one player, and nobody else")
local hull, puppet, arm = thing("7RawBody"), thing("Puppet"), thing("Right Arm")
hull.Parent, puppet.Parent, arm.Parent = workspace, hull, puppet
check(U.OfBody(arm) and U.OfBody(hull) and not U.OfBody(thing("Crate")), "the body says whose it is")
U.Set(ann, nil)
check(not U.Of(ann), "back to what the server has")

for word, want in pairs({ on = true, ["true"] = true, Ceiling = true, ["1"] = true, off = false, NORMAL = false, floor = false }) do
	local v, known = U.Word(word, false)
	check(known and v == want, "the word " .. word)
end
check(U.Word(true) == true and U.Word(false, true) == false, "true and false themselves")
check(U.Word("flip", true) == false and U.Word("flip", false) == true, "flip: the other way from now")
check(select(2, U.Word("default")) and U.Word("default") == nil, "default: as the server has it")
check(not select(2, U.Word("sideways")), "a word it does not know is not taken for one")

-- ---- for this life only --------------------------------------------------------
U.Set(ann, true, true) U.Set(ann, false, true) U.Set(ann, true, true)
U.NewLife(ann)
check(ann.attrs.UpsideDown == nil, "a trigger's is over with that life, however often it was turned")
U.Set(ann, true)
U.Set(ann, false, true)
U.NewLife(ann)
check(ann.attrs.UpsideDown == true, "and leaves what a script had set")
U.Set(ann, false, true) U.Set(ann, true)
U.NewLife(ann)
check(ann.attrs.UpsideDown == true, "what a script sets after it stays")
U.Set(ann, nil)
U.NewLife(ann)
check(ann.attrs.UpsideDown == nil, "nothing left over")

-- ---- the server's say ------------------------------------------------------------
local UP, HEAD = CFrame.new(vec(10, 20, 30)), U.Frame(CFrame.new(vec(10, -20, -30)))
check(U.OnItsHead(HEAD) and not U.OnItsHead(UP) and same(HEAD.Position, vec(10, 20, 30)), "on its head, in the same place")
local lying = frame(vec(), vec(1), vec(0, 0, 1), vec(0, -1))
check(not U.OnItsHead(lying), "lying down is not on its head")
local box = vec(0.2, 0.5, -0.1)       -- from their root to the middle of the box they move as
clock = 200
check(U.May(bob, false) and not U.May(bob, true), "the right way up is all they may be")
local cf, b = U.Righted(bob, { CFRAME = HEAD, BOX = box })
check(not U.OnItsHead(cf) and same(cf.Position + b, HEAD.Position + box), "on its head without leave: stood up, its box where it was")
check(same(cf.LookVector, HEAD.LookVector), "and facing as it did")
cf, b = U.Righted(bob, { CFRAME = UP, BOX = box })
check(cf == UP and b == box, "nothing done to one that is as it should be")
check(not U.OnItsHead((U.Righted(bob, { CFRAME = HEAD }))), "no box sent: stood up all the same")
U.Set(bob, true)
check(U.Righted(bob, { CFRAME = HEAD, BOX = box }) == HEAD, "with leave: as sent")
check(U.May(bob, false), "still the old way up as word gets to them")
clock = clock + 2
check(not U.May(bob, false) and U.May(bob, true), "but not for long")
U.Set(bob, nil)
check(U.May(bob, true), "the same as it ends")
clock = clock + 2
check(not U.May(bob, true), "and then not")

-- ---- the turn ------------------------------------------------------------------------
local v = vec(1, 2, 3)
check(same(U.Point(U.Point(v)), v) and same(U.Turn(v, false), v), "there and back is where it was")
check(same(U.Turn(UP, true) * v, U.Point(UP * v)), "a frame and its points go together")
check(same(cross(U.Point(vec(1)), U.Point(vec(0, 1))), U.Point(vec(0, 0, 1))), "a turn and not a mirror: left stays left")
local function look(yaw, pitch)
	yaw, pitch = math.rad(yaw), math.rad(pitch)
	return vec(-math.sin(yaw) * math.cos(pitch), math.sin(pitch), -math.cos(yaw) * math.cos(pitch))
end
for _, a in ipairs({ { 0, 0 }, { 35, 20 }, { -120, -60 }, { 200, 5 } }) do
	check(same(look(U.Angles(a[1], a[2], true)), U.Point(look(a[1], a[2]))), "view angles look the same way in the other world")
end
check(same(U.Up(2, true), vec(0, -2, 0)) and same(U.Up(2, false), vec(0, 2, 0)), "their up")
local last, smooth = math.pi, near(U.Roll(0), math.pi) and U.Roll(U.TIME) == 0
for i = 1, 27 do local r = U.Roll(i / 60) smooth = smooth and r <= last and last - r < 0.2 last = r end
check(smooth, "rolls over evenly, all the way, and stops")

-- ---- triggers --------------------------------------------------------------------------
do
	local src = read("ServerScriptService/Glacier1/TriggerServer.server.luau")
	local from, to = src:find("-- TriggerUpsideDown: as a player comes in", 1, true), src:find("-- Those that go off once", 1, true)
	src = src:sub(from, to - 1):gsub("([%w_%.]+) ([%+%-])= ", "%1 = %1 %2 ")
	local people, inside, warned, dead = {}, {}, {}, {}
	local env = setmetatable({
		UpsideDown = U, inside = inside, call = function() end, warn = function(s) table.insert(warned, s) end,
		everyone = function() local out = {} for _, p in ipairs(people) do if not dead[p.who] then table.insert(out, p) end end return out end,
		Glacier = { Tell = function() end, IsAlive = function(p) return not dead[p] end, Damage = function() end },
		Triggers = {
			Enabled = function(t) return t.attrs.TriggerEnabled ~= false and not t.attrs.TriggerSpent end,
			For = function(t, kind) return kind == (t.attrs.TriggerFor == "npcs" and "npc" or "player") or t.attrs.TriggerFor == "all" end,
			Contains = function(t, at) return math.abs(at - t.at) < 1 end,
		},
	}, { __index = _G })
	local chunk = assert(loadstring(src .. "\nreturn step", "@TriggerServer"))
	setfenv(chunk, env)
	local step = chunk()
	local function trigger(at, attrs)
		local t = thing("Trigger" .. at, attrs)
		t.at = at
		function t:IsDescendantOf() return self.Parent ~= nil end
		inside[t] = {}
		return t
	end
	local me, other = player("Me", 1), player("Other", 2)
	local mine, theirs = { who = me, kind = "player", at = 0 }, { who = other, kind = "player", at = 0 }
	people = { mine, theirs }
	local function go(p, at) p.at = at step(0.1) end
	local on, off = trigger(10, { TriggerUpsideDown = "on" }), trigger(20, { TriggerUpsideDown = "off" })
	go(mine, 10)
	check(U.Of(me) and not U.Of(other), "whoever walks in, and only them")
	go(mine, 0)
	check(U.Of(me), "and they stay so as they leave it")
	go(mine, 20)
	check(not U.Of(me), "back to normal at the other one")
	trigger(30, { TriggerUpsideDown = true })
	go(mine, 30)
	check(U.Of(me), "true is on")
	U.NewLife(me)
	check(not U.Of(me), "until they die at most")

	trigger(40, { TriggerUpsideDown = "flip" })
	go(mine, 40) check(U.Of(me), "flip: over") step(0.1) step(0.1)
	check(U.Of(me), "once as they come in, not again while they are in it")
	go(mine, 0) go(mine, 40)
	check(not U.Of(me), "and back the next time")

	local room = trigger(50, { TriggerUpsideDown = "Inside" })
	go(mine, 50) check(U.Of(me), "inside: over")
	go(mine, 0) check(not U.Of(me), "and back as they leave")
	go(mine, 50)
	room.attrs.TriggerEnabled = false step(0.1)
	check(not U.Of(me), "switched off with them in it: back")
	room.attrs.TriggerEnabled = nil step(0.1)
	check(U.Of(me), "(on again)")
	room.Parent = nil step(0.1)
	check(not U.Of(me) and inside[room] == nil, "the map taken away with them in it: back")
	room = trigger(50, { TriggerUpsideDown = "inside" })
	U.Set(me, true) go(mine, 50) go(mine, 0)
	check(U.Of(me), "one who was upside down before stays so after")
	U.Set(me, nil) go(mine, 50)
	dead[me] = true step(0.1) U.NewLife(me) dead[me] = nil go(mine, 0)
	check(not U.Of(me), "killed in it: the next life is the right way up")

	trigger(60, { TriggerUpsideDown = "sideways" })
	go(mine, 60) go(mine, 0) go(mine, 60)
	check(not U.Of(me) and #warned == 1 and warned[1]:find("sideways", 1, true), "a word it does not know: said once, and nothing done")
	trigger(70, { TriggerUpsideDown = "on", TriggerFor = "all" })
	local zed = thing("Zed")
	table.insert(people, { who = zed, kind = "npc", at = 70 })
	step(0.1)
	check(zed.attrs.UpsideDown == nil, "an NPC in it stays on its feet")
	trigger(80, { TriggerUpsideDown = "on", TriggerOnce = true })
	go(theirs, 80) go(mine, 80)
	check(U.Of(other) and not U.Of(me), "TriggerOnce: the first one only")
	on.Parent, off.Parent = nil, nil
end

-- ---- the console's --------------------------------------------------------------------------
do
	local src = read("ServerScriptService/Glacier1/CSCommandsServer.server.luau")
	local from = assert(src:find('Config.Command("upsidedown"', 1, true))
	local to = select(2, assert(src:find("\n})\n", from, true)))
	local run, said
	local cat, dog = player("Cat", 21), player("Dog", 22)
	local chunk = assert(loadstring(src:sub(from, to)))
	setfenv(chunk, setmetatable({
		Config = { Command = function(_, spec) run = spec.run check(spec.flag == "CHEAT", "a cheat, and the server's") end }, SERVER_CHEAT = "CHEAT", UpsideDown = U,
		Glacier = { IsUpsideDown = U.Of, SetUpsideDown = function(p, on) U.Set(p, on) end },
		reply = function(_, s) said = s end,
		resolveTargets = function(ctx, who)
			if not who then return { ctx.player } end
			if who == "@all" then return { cat, dog } end
			for _, p in ipairs({ cat, dog }) do if p.Name == who then return { p } end end
			return nil, "nobody called " .. who
		end,
	}, { __index = _G }))
	chunk()
	local ctx = { player = cat }
	check(run(ctx) and U.Of(cat) and said:find("Cat ON", 1, true), "on its own: you, over")
	check(run(ctx) and not U.Of(cat), "and back")
	check(run(ctx, "on", "Dog") and U.Of(dog) and not U.Of(cat), "somebody, by name")
	check(run(ctx, "Dog") and not U.Of(dog), "or just the name")
	check(run(ctx, "on", "@all") and U.Of(cat) and U.Of(dog), "everybody there is")
	check(run(ctx, "default", "@all") and cat.attrs.UpsideDown == nil, "as the server has it")
	check(run(ctx, "sideways") == false, "a word that is neither: said so")
end

print(("upside down: %d checks, %d failed"):format(checks, fails))
os.exit(fails == 0 and 0 or 1)
