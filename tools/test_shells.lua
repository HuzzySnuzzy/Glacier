-- tools/test_shells.lua: spent shells (Player/Shells and GlacierModules/
-- ModelAxis, the real modules), outside Roblox: they leave lying along the
-- barrel, neck forward, turning end over end; and there is one for every shot,
-- aimed or not, whether or not the animation played has the event that throws
-- them. Run by tools/check_place.py; prints FAIL: lines.
--
--   lua5.1 tools/test_shells.lua <repo root>

local root = arg[1] or "."
local bad, n = 0, 0
local function check(ok, what) n = n + 1 if not ok then bad = bad + 1 print("FAIL: " .. what) end end
math.clamp = math.clamp or function(v, a, b) return math.max(a, math.min(b, v)) end
table.clear = table.clear or function(t) for k in pairs(t) do t[k] = nil end end
local function read(p) local f = assert(io.open(root .. "/" .. p)) local s = f:read("*a") f:close() return s end
local function load51(p)
	return assert(loadstring((read(p):gsub("([%w_%.]+) ([%+%-%*/])= ([^\n]+)", "%1 = %1 %2 %3")), "@" .. p))()
end

--=====================================================================
-- PLACES AND TURNS
--=====================================================================
local V, C = {}, {}
local function vec(x, y, z) return setmetatable({ X = x or 0, Y = y or 0, Z = z or 0 }, V) end
local methods = {
	Dot = function(a, b) return a.X * b.X + a.Y * b.Y + a.Z * b.Z end,
	Cross = function(a, b) return vec(a.Y * b.Z - a.Z * b.Y, a.Z * b.X - a.X * b.Z, a.X * b.Y - a.Y * b.X) end,
}
V.__index = function(a, k)
	if k == "Magnitude" then return math.sqrt(a:Dot(a)) end
	if k == "Unit" then return a * (1 / a.Magnitude) end
	return methods[k]
end
V.__add = function(a, b) return vec(a.X + b.X, a.Y + b.Y, a.Z + b.Z) end
V.__sub = function(a, b) return vec(a.X - b.X, a.Y - b.Y, a.Z - b.Z) end
V.__unm = function(a) return vec(-a.X, -a.Y, -a.Z) end
V.__mul = function(a, b) if type(a) == "number" then a, b = b, a end return vec(a.X * b, a.Y * b, a.Z * b) end
Vector3 = { new = vec, zero = vec(), one = vec(1, 1, 1), xAxis = vec(1), yAxis = vec(0, 1), zAxis = vec(0, 0, 1) }

-- (Its place, and its three ways: X, Y and Z.)
local function cf(p, x, y, z) return setmetatable({ p = p, x = x, y = y, z = z }, C) end
local function out(c, v) return c.x * v.X + c.y * v.Y + c.z * v.Z end
local cfs = {
	VectorToWorldSpace = out,
	VectorToObjectSpace = function(c, v) return vec(v:Dot(c.x), v:Dot(c.y), v:Dot(c.z)) end,
}
C.__index = function(c, k)
	if k == "Position" then return c.p elseif k == "RightVector" then return c.x elseif k == "UpVector" then return c.y elseif k == "LookVector" then return -c.z end
	return cfs[k]
end
C.__mul = function(a, b)
	if getmetatable(b) == V then return a.p + out(a, b) end
	return cf(a.p + out(a, b.p), out(a, b.x), out(a, b.y), out(a, b.z))
end
CFrame = {
	new = function(x, y, z) return cf(getmetatable(x) == V and x or vec(x, y, z), Vector3.xAxis, Vector3.yAxis, Vector3.zAxis) end,
	fromMatrix = cf,
	fromAxisAngle = function(a, t)
		a = a.Unit
		local function go(v) return v * math.cos(t) + a:Cross(v) * math.sin(t) + a * (a:Dot(v) * (1 - math.cos(t))) end
		return cf(vec(), go(Vector3.xAxis), go(Vector3.yAxis), go(Vector3.zAxis))
	end,
}
CFrame.identity = CFrame.new()

--=====================================================================
-- HOW ONE LEAVES
--=====================================================================
local Axis = load51("src/ReplicatedStorage/GlacierModules/ModelAxis.luau")
local function facing(f, up) return cf(vec(3, 5, 9), f:Cross(up), up, -f) end
math.randomseed(7)
local TURN = 2 * math.pi
local guns = {
	{ "level", facing(vec(0, 0, -1), vec(0, 1, 0)) }, { "turned", facing(vec(0.6, 0, 0.8), vec(0, 1, 0)) },
	{ "up a hill", facing(vec(0, 0.6, -0.8), vec(0, 0.8, 0.6)) }, { "held on its side", facing(vec(1, 0, 0), vec(0, 0, 1)) },
}
for _, gun in ipairs(guns) do
	local g = gun[2]
	for _, port in ipairs({ { "right", g.x }, { "right and back", (g.x + g.z * 0.6).Unit }, { "up", g.y }, { "left", -g.x } }) do
		local along, neck, over, least, most, away = 1, 1, 1, math.huge, 0, math.huge
		for _ = 1, 200 do
			local t, v, s = Axis.Throw(port[2], g.LookVector, 8, 6, 1, math.random)
			along = math.min(along, t.x:Dot(g.LookVector))
			neck = math.min(neck, t.x:Dot(port[2] - g.LookVector * port[2]:Dot(g.LookVector)))
			check(math.abs(t.x:Dot(t.y)) < 1e-6 and (t.x:Cross(t.y) - t.z).Magnitude < 1e-6, "a turn, and not a mirror")
			-- (End over end: about a line square to its own length.)
			over = math.min(over, 1 - math.abs(s.Unit:Dot(g.LookVector)))
			least, most = math.min(least, s.Magnitude / TURN), math.max(most, s.Magnitude / TURN)
			away = math.min(away, v:Dot(port[2]))
		end
		local what = gun[1] .. ", out " .. port[1] .. ": "
		check(along > math.cos(math.rad(31)), what .. "it lies along the barrel, neck forward: " .. along)
		check(neck > 0, what .. "swinging out, not into the gun: " .. neck)
		check(over > 0.55, what .. "end over end, not spinning like a drill: " .. over)
		check(least > 4 and most < 9, what .. ("about six turns a second: %.1f to %.1f"):format(least, most))
		check(away > 1.5, what .. "and it goes out: " .. away)
	end
end
do
	local g = guns[2][2]
	local t = Axis.Throw(g.x, nil, 8, 6, 1, function() return 0 end)
	check(t.x:Dot(g.LookVector) > 0.9, "no muzzle to go by: out to the right of the barrel, so the barrel is known")
	local _, _, still = Axis.Throw(g.x, g.LookVector, 8, 0, 1, math.random)
	check(still.Magnitude < 1e-9, "spin 0: none")
	local _, v1, s1 = Axis.Throw(g.x, g.LookVector, 8, 6, 1, function() return 0.5 end)
	local _, v2, s2 = Axis.Throw(g.x, g.LookVector, 8, 6, 2, function() return 0.5 end)
	check(v2:Dot(g.x) < v1:Dot(g.x) and s2.Magnitude < s1.Magnitude, "a handful: the rest slower")
	-- Along the barrel itself, or no way at all: still a turn.
	for _, way in ipairs({ g.LookVector, vec(0, 1, 0) }) do
		local e = Axis.Throw(way, nil, 8, 6, 1, math.random)
		check(e.x.Magnitude > 0.99 and e.x.Magnitude < 1.01 and e.y.Magnitude > 0.99, "nothing to go by: a turn all the same")
	end
end
-- Dev Tools' shot test throws them the same way.
for _, fn in ipairs({ "Barrel", "Throw" }) do
	local function body(p, name)
		local s = read(p)
		local a = assert(s:find("function " .. name .. "." .. fn .. "(", 1, true), p .. ": no " .. fn)
		return s:sub(s:find("(", a, true), s:find("\nend\n", a, true))
	end
	check(body("src/ReplicatedStorage/GlacierModules/ModelAxis.luau", "ModelAxis") == body("plugin/Axis.luau", "Axis"), fn .. " is not the same in the plugin (plugin/Axis.luau)")
end

--=====================================================================
-- ONE FOR EVERY SHOT
--=====================================================================
local now, later = 0, {}
local GameClock = { Now = function() return now end, Scale = function() return 1 end, Delta = function(d) return d end,
	Delay = function(s, f) table.insert(later, { at = now + s, f = f }) end }
local function signal() local s = {} function s:Connect(f) s[#s + 1] = f return { Disconnect = function() end } end function s:Fire(...) for _, f in ipairs(s) do f(...) end end return s end
local I = {}
I.__index = function(o, k) return rawget(I, k) end
local function make(class, props) local o = setmetatable({ ClassName = class, kids = {}, Name = class, Transparency = 0 }, I) for k, v in pairs(props or {}) do o[k] = v end return o end
function I.IsA(o, c) return o.ClassName == c or c == "BasePart" and o.ClassName == "Part" or c == "PVInstance" and (o.ClassName == "Part" or o.ClassName == "Model") end
function I.GetDescendants() return {} end
I.GetChildren = I.GetDescendants
function I.FindFirstChild(o, name) return o.kids[name] end
function I.GetPivot(o) return o.CFrame end
function I.PivotTo(o, c) o.placed = c end
function I.GetAttribute() end
function I.Destroy(o) o.Parent = nil end
Instance = { new = function(c) return make(c, { CFrame = CFrame.new() }) end }
PhysicalProperties = { new = function() end }
Color3 = { fromRGB = function() end }
Enum = setmetatable({}, { __index = function() return setmetatable({}, { __index = function(_, k) return k end }) end })
typeof = function(v) return getmetatable(v) == V and "Vector3" or type(v) end
local eye = make("Camera", { CFrame = CFrame.new() })
local fx = make("Folder")
workspace = make("Workspace", { CurrentCamera = eye }) workspace.kids.BulletFX = fx

local gunCF = guns[1][2]
local function gun(where)
	local part = make("Part", { CFrame = where, Position = where.p, Size = vec(0.2, 0.4, 2) })
	local g = make("Model", { CFrame = where, PrimaryPart = part })
	g.kids.ShellEject = make("Attachment", { Parent = part, WorldPosition = where.p, WorldAxis = where.x })
	g.kids.MuzzleAttachment = make("Attachment", { Parent = part, WorldPosition = where * vec(0, 0, -1.2), WorldCFrame = where * CFrame.new(0, 0, -1.2) })
	g.GetDescendants = function() return { part } end
	return g
end
local State = { velocity = vec(), viewmodel = make("Model"), isThirdPerson = false }
State.viewmodel.kids.LocalWeapon = gun(gunCF)
local thrown = {}
local mods = {
	Flip = { Turn = function(v) return v end },
	Content = { Find = function() end }, Config = { cl_shells = true, cl_shells_max = 500, Values = {} }, GameClock = GameClock, State = State,
	RoundView = { Hook = function() end }, ModelAxis = Axis, HandlePart = load51("src/ReplicatedStorage/GlacierModules/HandlePart.luau"), SoundKeys = { Defs = {} }, Sounds = {},
	ImpactFX = { Throw = function(name) table.insert(thrown, { name = name, at = now }) end },
}
game = { GetService = function(_, s)
	if s == "RunService" then return { Heartbeat = signal() } end
	return { WaitForChild = function() return { WaitForChild = function(_, m) return m end } end }
end }
script = { Parent = { WaitForChild = function(_, m) return m end } }
require = function(m) return assert(mods[m], m) end
local Shells = load51("src/ServerScriptService/Glacier1/Player/Shells.luau")

-- An animation `length` long, with the event at `event` (nil: without it).
local function track(length, event)
	local t = { Length = length, event = event, sig = signal(), KeyframeReached = signal() }
	function t:GetMarkerReachedSignal(name) return name == "Eject" and self.sig or signal() end
	return t
end
local playing = {}
local function play(t) if t then playing[t] = now end end
local function run(sec)
	for _ = 1, math.floor(sec * 60 + 0.5) do
		now = now + 1 / 60
		for t, at in pairs(playing) do
			if t.event and now - at >= t.event then playing[t] = nil t.sig:Fire() elseif now - at >= t.Length then playing[t] = nil end
		end
		for i = #later, 1, -1 do if now >= later[i].at then table.remove(later, i).f() end end
	end
end
local AK = { name = "ak47", shells = { fire = { marker = "Eject" }, sound = false } }
-- `shots` with `anim`, `every` seconds apart; how many came out.
local function fire(stats, anim, shots, every)
	local before = #thrown
	for _ = 1, shots do
		play(anim and State.vmWeaponTracks[anim])
		Shells.Fired(stats, anim)
		run(every)
	end
	run(1.5)
	return #thrown - before
end
local function hold(tracks, stats)
	State.vmWeaponTracks = tracks
	Shells.Hook(tracks, stats, "viewmodel")
end

hold({ Fire = track(0.3, 0.05) }, AK)
check(fire(AK, nil, 1, 1) == 1, "aimed, before it was ever fired from the hip: one")
check(fire(AK, "Fire", 5, 0.5) == 5, "from the hip: one a shot, by the event")
local before, t0 = #thrown, now
play(State.vmWeaponTracks.Fire) Shells.Fired(AK, "Fire") run(0.02)
check(#thrown == before, "not before the event") run(0.3)
check(fire(AK, nil, 5, 0.1) == 5, "aimed, and no animation played: one a shot all the same")
t0, before = now, #thrown
Shells.Fired(AK, nil) run(0.5)
check(math.abs(thrown[before + 1].at - t0 - 0.05) < 0.04, "as long after the shot as the event is")
check(fire(AK, "Fire", 20, 0.1) == 20, "held down: every one")

hold({ Fire = track(0.3, 0.05), FireAim = track(0.2, 0.03) }, AK)
check(fire(AK, "FireAim", 6, 0.3) == 6, "an aimed animation with the event throws them itself")
hold({ Fire = track(0.3, 0.05), FireAim = track(0.2) }, AK)
fire(AK, "FireAim", 1, 0.5)
check(fire(AK, "FireAim", 6, 0.5) == 6, "one without it: found out, and one a shot")
check(fire(AK, "Fire", 6, 0.5) == 6, "and from the hip as before")
hold({ Fire = track(0.6, 0.3) }, AK)
check(fire(AK, "Fire", 10, 0.1) == 10, "fired again before the event can come: none is lost, none is thrown twice")
-- Cut short (the gun put away), then fired again much later.
hold({ Fire = track(0.5, 0.2) }, AK)
play(State.vmWeaponTracks.Fire) Shells.Fired(AK, "Fire") run(0.05) playing = {} run(5)
check(fire(AK, "Fire", 4, 0.7) == 4, "one cut short does not make it two a shot after")
local NONE = { name = "bolt", shells = { reload = { marker = "Dump" }, sound = false } }
hold({ Fire = track(0.3) }, NONE)
check(fire(NONE, "Fire", 3, 0.3) == 0 and fire(NONE, nil, 3, 0.3) == 0, "a gun that throws none as it fires")
local PLAIN = { name = "smg", shells = { fire = true, sound = false } }
hold({ Fire = track(0.3) }, PLAIN)
check(fire(PLAIN, "Fire", 3, 0.3) == 3 and fire(PLAIN, nil, 3, 0.3) == 3, "one with no event asked for: at once, aimed or not")

-- As it is put in the world.
hold({ Fire = track(0.3, 0.05) }, AK)
local made = {}
local pivot = I.PivotTo
I.PivotTo = function(o, c) made[#made + 1] = { o = o, c = c } pivot(o, c) end
fire(AK, nil, 20, 0.1)
check(#made == 20, "twenty of them: " .. #made)
for _, m in ipairs(made) do
	local body = m.o.PrimaryPart
	check(m.c.x:Dot(gunCF.LookVector) > 0.85, "put along the barrel")
	check((m.c.p - gunCF.p).Magnitude < 1e-6, "at the port")
	check(body.AssemblyAngularVelocity.Magnitude > 20 and body.AssemblyLinearVelocity:Dot(gunCF.x) > 3, "flung out and turning")
end

-- Somebody else's.
local function theirs(at) local p = make("Model", { CFrame = CFrame.new(at) }) p.kids.Holding = gun(gunCF) return p end
local near, far = theirs(vec(0, 0, -20)), theirs(vec(0, 0, -400))
local function shoots(puppet, t, shots, every)
	local had = #thrown
	for _ = 1, shots do play(t) Shells.Remote(puppet, AK, "Fire", t) run(every) end
	run(1.5)
	return #thrown - had
end
check(shoots(near, nil, 4, 0.2) == 4, "a body with no animation for it: one a shot")
local theirFire = track(0.3, 0.05)
Shells.Hook({ Fire = theirFire }, AK, "remote", near)
check(shoots(near, theirFire, 4, 0.4) == 4, "one with the event: by it, once each")
local dumb = track(0.3)
Shells.Hook({ Fire = dumb }, AK, "remote", near)
shoots(near, dumb, 1, 0.5)
check(shoots(near, dumb, 4, 0.5) == 4, "one without it: one a shot")
check(shoots(far, nil, 4, 0.2) == 0, "too far off to be seen: none")

print(("shells: %d checks, %d bad"):format(n, bad))
os.exit(bad == 0 and 0 or 1)
