-- tools/test_slowmotion.lua: the big moments in slow motion -- the numbers
-- (GlacierModules/SlowMotion), the server that plays them (TimeScaleServer) and
-- what goes with them on a screen (Player/SlowMotionFX), outside Roblox: down
-- and back by themselves, to whatever the time scale was. Run by
-- tools/check_place.py; prints FAIL: lines.
--
--   lua5.1 tools/test_slowmotion.lua <repo root>

local root = arg[1] or "."
local fails = 0
local function check(cond, what) if not cond then fails = fails + 1 print("FAIL: " .. what) end end
local function near(a, b, by) return type(a) == "number" and math.abs(a - b) <= (by or 1e-6) end

-- Luau's += and its like, as Lua 5.1 has them.
local function load51(path, env)
	local f = assert(io.open(root .. "/src/" .. path), path)
	local text = f:read("*a") f:close()
	text = ("\n" .. text):gsub("\n(%s*)([%w_%.]+) ([%+%-%*])= ([^\n]+)", "\n%1%2 = %2 %3 (%4)"):sub(2)
	return setfenv(assert(loadstring(text, "@" .. path)), setmetatable(env, { __index = _G }))
end
math.clamp = function(v, a, b) assert(a <= b) return math.max(a, math.min(b, v)) end

-- THE NUMBERS ------------------------------------------------------------------
local Slow = load51("ReplicatedStorage/GlacierModules/SlowMotion.luau", {})()
for kind, def in pairs(Slow.KINDS) do
	check(def.scale >= 0.05 and def.scale < 1 and def.hold <= 10, kind .. ": slow, and not for ever")
	local hold, whole = Slow.Length(def)
	check(whole > hold and whole < 6, kind .. ": over in a few seconds")
	local last, lowest = 1, 1
	for i = 0, 600 do
		local v, over = Slow.At(def, i / 100, 1, 1)
		check(near(v, last, 0.4) and v <= 1 + 1e-9 and v >= def.scale - 1e-9, kind .. ": out of its range at " .. i / 100)
		check(over == (i / 100 >= whole - 1e-9) or near(i / 100, whole, 0.011), kind .. ": over at the wrong time")
		last, lowest = v, math.min(lowest, v)
	end
	check(near(last, 1) and near(lowest, def.scale), kind .. ": all the way down, and all the way back")
	check(near(Slow.Depth(def, def.scale), 1) and Slow.Depth(def, 1) == 0, kind .. ": its look follows it")
end
check(Slow.KINDS.final.rank > Slow.KINDS.blast.rank and Slow.KINDS.blast.rank > Slow.KINDS.kill.rank, "the bigger the moment, the higher its rank")
check(Slow.Def("nothing") == nil, "no such kind")
local own = Slow.Def("final", { scale = 0.5, hold = 1e9, into = 0 / 0, out = "x", rank = 99 })
check(own.scale == 0.5 and own.hold == 10 and own.into == Slow.KINDS.final.into and own.rank == Slow.KINDS.final.rank, "its numbers changed, within reason")
check(Slow.KINDS.final.scale ~= 0.5, "for that once only")

-- THE SERVER -------------------------------------------------------------------
local clock, threads, warned = 0, {}, {}
local values = { host_timescale = 1, host_timescaleMin = 0.05, host_timescaleHz = 20 }
local attrs, commands, sets = {}, {}, 0
local function signal() local l = {} return { Connect = function(_, f) l[#l + 1] = f end, Fire = function(_, ...) for _, f in ipairs(l) do f(...) end end } end
local function resume(co, ...)
	local ok, wait_ = coroutine.resume(co, ...)
	if not ok then check(false, "a thread broke: " .. tostring(wait_)) return end
	if coroutine.status(co) ~= "dead" then threads[#threads + 1] = { co = co, at = clock + math.max(wait_ or 0, 1 / 60) } end
end
local function run(seconds)
	local till = clock + seconds
	while clock < till - 1e-9 do
		clock = clock + 1 / 60
		local due = threads threads = {}
		for _, t in ipairs(due) do if t.at <= clock + 1e-9 then resume(t.co, 0) else threads[#threads + 1] = t end end
	end
end
local task = { spawn = function(f) resume(coroutine.create(f)) end, wait = function(s) return coroutine.yield(s or 0) end }

local changed = signal()
local rescaled = {}
local Config = {
	FCVAR = { CHEAT = 1, REPLICATED = 2 }, OnChanged = signal(),
	Get = function(k) return values[k] end,
	Command = function(name, c) commands[name] = c end,
}
function Config.Set(k, v)
	local old = values[k] values[k] = v sets = sets + 1
	if k == "host_timescale" and old ~= v then changed:Fire(v, old) end
	return true
end
local Clock = { Scale = function() return values.host_timescale end, ScaleChanged = changed,
	-- (A pause's own part of it: tools/test_gamepause.lua, with the real one.)
	Follow = function(parts, new, old)
		for _, p in ipairs(parts) do p.speed = p.speed * math.max(new, 1e-4) / math.max(old, 1e-4) rescaled[p] = true end
	end }
local parts, added = {}, signal()
local function part(speed) return { speed = speed, Parent = true, Anchored = false, IsA = function(_, c) return c == "BasePart" end, GetNetworkOwner = function() return nil end } end
local world = { Gravity = 72, GetDescendants = function() local t = {} for i, p in ipairs(parts) do t[i] = p end return t end, DescendantAdded = added }
local Registry = {}
local mods = { Config = Config, GameClock = Clock, SlowMotion = Slow, Registry = Registry }
local remotes = { WaitForChild = function(s, n) return s[n] end }
local RS = { SetAttribute = function(_, k, v) attrs[k] = v end, GetAttribute = function(_, k) return attrs[k] end,
	WaitForChild = function(_, n) if n == "GlacierRemotes" then return remotes end return { WaitForChild = function(_, m) return m end } end }
local env = {
	game = { GetService = function() return RS end }, workspace = world, task = task,
	os = { clock = function() return clock end }, warn = function(m) warned[#warned + 1] = m end,
	require = function(m) return assert(mods[m], tostring(m)) end,
	script = { Parent = { WaitForChild = function(_, n) return n end } },
	table = setmetatable({ clone = function(t) local c = {} for k, v in pairs(t) do c[k] = v end return c end }, { __index = table }),
	Instance = { new = function() local s = signal() local e = { Event = s, Fire = function(_, ...) s:Fire(...) end }
		return setmetatable({}, { __index = e, __newindex = function(t, k, v) rawset(t, k, v) if k == "Parent" then v[t.Name] = t end end }) end },
}
load51("ServerScriptService/Glacier1/TimeScaleServer.server.luau", env)()
local play = Registry.TimeScale.SlowMotion
local function scale() return values.host_timescale end
local function kind() return attrs.GlacierSlowMotion end

local falling = part(10) parts[1] = falling
local hold, whole = play("final")
check(near(hold, 2.08) and near(whole, 3.08), "how long it holds, and lasts, is told")
check(kind() == "final", "and every screen which it is")
run(0.3) check(near(scale(), 0.2), "down at once: " .. scale())
check(near(world.Gravity, 72 * 0.04, 1e-6) and near(falling.speed, 2, 1e-6), "what Roblox moves slowed with it: " .. falling.speed)
local dropped = part(4 * 0.2) parts[2] = dropped added:Fire(dropped)     -- a gun let go of in the middle, at the pace of it
check(select(2, play("kill")) == 0 and select(2, play("final")) == 0 and kind() == "final", "nothing smaller, or the same, cuts in")
run(1.6) check(near(scale(), 0.2), "held") run(1.4)
check(scale() == 1 and kind() == nil, "and back, by itself: " .. scale())
check(near(world.Gravity, 72, 1e-6) and near(falling.speed, 10, 1e-6) and near(dropped.speed, 4, 1e-6), "everything as fast as it was: " .. falling.speed .. " " .. dropped.speed)

play("kill") run(0.3) check(near(scale(), 0.3), "a round's last kill")
play("final") check(kind() == "final", "a bigger one takes over") run(0.02) check(scale() <= 0.3 + 1e-6, "from where it was: " .. scale())
run(3.2) check(scale() == 1 and kind() == nil, "back to normal, not to the smaller one: " .. scale())

values.host_timescale = 0.5     -- typed by somebody
play("kill") run(0.4) check(near(scale(), 0.15), "a share of the time there is: " .. scale())
play("final") run(0.4) check(near(scale(), 0.1), "still")
run(4) check(scale() == 0.5, "and back to theirs: " .. scale())
play("final") run(0.5) values.host_timescale = 0.8 run(4)
check(scale() == 0.8 and kind() == nil, "typed in the middle of one, it stays: " .. scale())
values.host_timescale = 1

play("down") run(0.5) remotes.SetTimescale:Fire(1, 0)
check(scale() == 1 and kind() == nil, "SetTimescale(1, 0) ends it") local n = sets run(4) check(scale() == 1 and sets == n, "for good")
remotes.SetTimescale:Fire(0.25, 0.5) run(1) check(near(scale(), 0.25) and kind() == "effect", "a script's own slow motion has a look too")
play("final") run(3.5) check(scale() == 1 and kind() == nil, "a moment over it comes back to normal: " .. scale())
remotes.SetTimescale:Fire(0.25, 0) run(45)
check(scale() == 1 and #warned == 1 and warned[1]:find("stuck at 0.250"), "one left behind is put right: " .. scale() .. " " .. tostring(warned[1]))
values.host_timescale = 0.25 run(45) check(scale() == 0.25, "one set by hand is not") values.host_timescale = 1

values.sv_slowmo = false local a, b = play("final") run(1) check(a == 0 and b == 0 and scale() == 1 and kind() == nil, "sv_slowmo 0: none") values.sv_slowmo = nil
a, b = play("nonsense") check(a == 0 and b == 0 and #warned == 2, "no such moment is said")
check(commands.slowmo.run({}, "nonsense") == false and commands.slowmo.run({}, "BIG") == true and kind() == "big", "slowmo big, to see one") run(4)

-- THE SCREEN -------------------------------------------------------------------
local made, played = {}, {}
local function thing(class)
	local t = { ClassName = class } made[#made + 1] = t
	t.Destroy = function(s) s.Parent = nil end
	return t
end
local cam = { CFrame = { Position = 0 } }
local playerGui = {}
local State = { timeScale = 1 }
local client = { cl_slowmo = 1 }
local fxmods = { Config = client, SlowMotion = Slow, State = State, Sounds = { PlayAt = function(key, _, pitch, v, opts) played[#played + 1] = { key, v, pitch, opts.real } end } }
local FX = load51("ServerScriptService/Glacier1/Player/SlowMotionFX.luau", {
	game = { GetService = function(_, s)
		if s == "Players" then return { LocalPlayer = { WaitForChild = function() return playerGui end } } end
		if s == "Workspace" then return { CurrentCamera = cam } end
		return RS
	end },
	require = function(m) return assert(fxmods[m], tostring(m)) end,
	script = { Parent = { State = "State", WaitForChild = function(_, n) return n end } },
	Instance = { new = thing }, Color3 = { new = function() end }, Vector2 = { new = function() end },
	UDim2 = { fromScale = function(x, y) return { x = x, y = y } end },
})()
local function frames(k) for _ = 1, k do FX.Update(1 / 60) end end
frames(30) check(#made == 0 and FX.Push() == 0, "nothing made until it is needed")
attrs.GlacierSlowMotion, State.timeScale = "final", 0.2 frames(120)
check(near(FX.Push(), 7, 0.05), "the view closes in: " .. FX.Push())
local cc, gui, top
for _, t in ipairs(made) do
	if t.ClassName == "ColorCorrectionEffect" then cc = t elseif t.ClassName == "ScreenGui" then gui = t elseif not top then top = t end
end
check(#made == 4 and cc.Parent == cam and gui.Parent == playerGui, "one of each, however many frames: " .. #made)
check(cc.Enabled and near(cc.Saturation, -0.4, 0.01) and cc.Contrast > 0.1, "the picture drains")
check(gui.Enabled and near(top.Size.y, 0.09, 0.002), "the bars are in: " .. top.Size.y)
check(#played == 1 and played[1][1] == "slowmo" and played[1][2] == 1 and played[1][3] == 1 and played[1][4], "one hit, at its own pitch")
State.timeScale = 0.6 frames(60) check(near(FX.Push(), 3.5, 0.05), "it goes as time comes back: " .. FX.Push())
attrs.GlacierSlowMotion, State.timeScale = nil, 1 frames(120)
check(FX.Push() == 0 and cc.Enabled == false and gui.Enabled == false, "and is gone")
attrs.GlacierSlowMotion, State.timeScale = "kill", 0.3 frames(60)
check(cc.Enabled and gui.Enabled == false and FX.Push() > 2.5, "a round's last kill: no bars")
attrs.GlacierSlowMotion, State.timeScale = nil, 0.3 frames(120) check(cc.Enabled == false and FX.Push() == 0, "slowed by hand: none of it")
client.cl_slowmo, attrs.GlacierSlowMotion, State.timeScale, played = 0, "final", 0.2, {} frames(60)
check(cc.Enabled == false and FX.Push() == 0 and #played == 0, "cl_slowmo 0: none of it")

if fails == 0 then print("slowmotion: ok") end
os.exit(fails == 0 and 0 or 1)
