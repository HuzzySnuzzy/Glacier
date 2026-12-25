-- tools/test_gamepause.lua: everyone's pause menu up, and the game waits --
-- who counts (GamePauseServer), each screen saying so (Player/PauseSay), time
-- easing to a stop and back (TimeScaleServer's Pause), and what the stop is
-- (GlacierModules/GameClock) -- the real scripts, together, outside Roblox.
-- Run by tools/check_place.py; prints FAIL: lines.
--
--   lua5.1 tools/test_gamepause.lua <repo root>

local root = arg[1] or "."
local fails, n = 0, 0
local function check(ok, what) n = n + 1 if not ok then fails = fails + 1 print("FAIL: " .. what) end end
local function near(a, b, by) return type(a) == "number" and math.abs(a - b) <= (by or 1e-6) end
math.clamp = function(v, a, b) assert(a <= b) return math.max(a, math.min(b, v)) end
table.pack = table.pack or function(...) return { n = select("#", ...), ... } end
table.unpack = table.unpack or unpack
table.clone = table.clone or function(t) local c = {} for k, v in pairs(t) do c[k] = v end return c end

local function load51(path, env)
	local f = assert(io.open(root .. "/src/" .. path), path)
	local text = f:read("*a") f:close()
	text = text:gsub("([%a_][%w_%.]*) ([%+%-%*])= (%d+)%f[^%w%.]", "%1 = %1 %2 %3")
	text = ("\n" .. text):gsub("\n(%s*)([%w_%.]+) ([%+%-%*])= ([^\n]+)", "\n%1%2 = %2 %3 (%4)"):sub(2)
	return setfenv(assert(loadstring(text, "@" .. path)), setmetatable(env, { __index = _G }))
end

local function signal()
	local s = { fns = {} }
	function s:Connect(f) table.insert(self.fns, f) return { Disconnect = function() end } end
	function s:Fire(...) for _, f in ipairs(self.fns) do f(...) end end
	return s
end

-- TIME: frames of a sixtieth, and the threads that wait for them.
local clock, threads, warned = 0, {}, {}
local function resume(co, ...)
	local ok, wait_ = coroutine.resume(co, ...)
	if not ok then check(false, "a thread broke: " .. tostring(wait_)) return end
	if coroutine.status(co) ~= "dead" then table.insert(threads, { co = co, at = clock + math.max(wait_ or 0, 1 / 60) }) end
end
local task = {
	spawn = function(f, ...) local co = coroutine.create(f) resume(co, ...) return co end,
	wait = function(s) return coroutine.yield(s or 0) end,
}
local heartbeat = signal()
local function run(seconds)
	for _ = 1, math.floor(seconds * 60 + 0.5) do
		clock = clock + 1 / 60
		heartbeat:Fire(1 / 60)
		local due = threads
		threads = {}
		for _, t in ipairs(due) do if t.at <= clock + 1e-9 then resume(t.co, 0) else table.insert(threads, t) end end
	end
end

-- THE PLACE ---------------------------------------------------------------------
local function attributes(t)
	local at = {}
	t.SetAttribute = function(_, k, v) at[k] = v end
	t.GetAttribute = function(_, k) return at[k] end
	return t
end
local V = {}
V.__index = function(v, k) if k == "Magnitude" then return math.abs(v.x) end return V[k] end
V.__mul = function(a, b) return setmetatable({ x = a.x * b }, V) end
V.__div = function(a, b) return setmetatable({ x = a.x / b }, V) end
local function vec(x) return setmetatable({ x = x }, V) end

local parts = {}
local world = attributes({ Gravity = 72, DescendantAdded = signal(), GetServerTimeNow = function() return 5000 + clock end,
	GetDescendants = function() local t = {} for i, p in ipairs(parts) do t[i] = p end return t end })
local function part(speed)
	local p = { AssemblyLinearVelocity = vec(speed), AssemblyAngularVelocity = vec(speed / 2), Parent = true, Anchored = false,
		IsA = function(_, c) return c == "BasePart" end, GetNetworkOwner = function() return nil end }
	p.AssemblyRootPart = p
	table.insert(parts, p) world.DescendantAdded:Fire(p)
	return p
end

local remotes = { WaitForChild = function(s, k) return assert(rawget(s, k), k) end }
local RS = attributes({ WaitForChild = function(_, k)
	if k == "GlacierRemotes" then return remotes end
	return { WaitForChild = function(_, m) return m end }
end })
local players, leaving = {}, signal()
local gui = {}                  -- (this screen's: PauseSay's)
local GuiService = { MenuIsOpen = false }
local services = {
	ReplicatedStorage = RS, GuiService = GuiService,
	RunService = { Heartbeat = heartbeat, IsServer = function() return true end },
	Players = { GetPlayers = function() return players end, PlayerRemoving = leaving },
}
local game = { GetService = function(_, k) return assert(services[k], k) end }
local Instance = { new = function()
	local s = signal()
	local e = { Event = s, Fire = function(_, ...) s:Fire(...) end }
	return setmetatable({}, { __index = e, __newindex = function(t, k, v) rawset(t, k, v) if k == "Parent" then v[t.Name] = t end end })
end }

local Config = { FCVAR = { CHEAT = 1, REPLICATED = 2 }, OnChanged = signal(), Command = function() end,
	Values = { host_timescale = 1, host_timescaleMin = 0.05, host_timescaleHz = 20, sv_pause_all = true } }
function Config.Get(k) return Config.Values[k] end
function Config.Set(k, v) Config.Values[k] = v return true end
local alive = {}
local Glacier = {
	IsAlive = function(p) return alive[p] == true end,
	EnsureRemote = function(name) remotes[name] = { OnServerEvent = signal() } return remotes[name] end,
}
local Registry = {}
local mods = { Config = Config, Glacier = Glacier, Registry = Registry }
RS.WaitForChild = function(_, k)
	if k == "GlacierRemotes" then return remotes end
	if k == "Glacier" then return "Glacier" end
	return { WaitForChild = function(_, m) return m end }
end
local function env(more)
	local e = {
		game = game, workspace = world, task = task, Instance = Instance,
		os = { clock = function() return clock end }, warn = function(m) table.insert(warned, m) end,
		require = function(m) return assert(mods[m], "no stand-in for " .. tostring(m)) end,
		script = { Parent = { WaitForChild = function(_, k) return k end } },
	}
	for k, v in pairs(more or {}) do e[k] = v end
	return e
end
mods.SlowMotion = load51("ReplicatedStorage/GlacierModules/SlowMotion.luau", env())()
mods.GameClock = load51("ReplicatedStorage/GlacierModules/GameClock.luau", env())()
local GameClock = mods.GameClock
load51("ServerScriptService/Glacier1/TimeScaleServer.server.luau", env())()
task.spawn(load51("ServerScriptService/Glacier1/GamePauseServer.server.luau", env()))

local function join(name, living)
	local p = { DisplayName = name }
	table.insert(players, p)
	alive[p] = living or nil
	return p
end
local function leave(p)
	for i, q in ipairs(players) do if q == p then table.remove(players, i) break end end
	alive[p] = nil
	leaving:Fire(p)
end
local function menu(p, up) remotes.PauseSaid.OnServerEvent:Fire(p, up) end
local function scale() return Config.Values.host_timescale end
local function stopped() return RS:GetAttribute("GlacierPaused") == true end
local function pausers() return RS:GetAttribute("GlacierPausers") end

-- WHO COUNTS --------------------------------------------------------------------
local a = join("A", true)
menu(a, false) run(1)
check(scale() == 1 and not stopped() and pausers() == nil, "nobody paused: it plays")
menu(a, true) run(0.4)
check(scale() < 0.95 and scale() > 0, "alone, the menu up: it slows down first: " .. scale())
run(1)
check(scale() == 0 and stopped() and pausers() == "1/1" and GameClock.Paused(), "and then stands still: " .. scale())
local before, shared = GameClock.Now(), GameClock.Shared()
run(600)
check(GameClock.Now() - before < 0.1 and near(GameClock.Shared() - shared, 0, 0.1), "ten minutes away, and nothing has moved on")
menu(a, false) run(0.4)
check(scale() > 0.02 and scale() < 1 and not stopped() and pausers() == nil, "back: it eases in again: " .. scale())
run(1) check(scale() == 1 and not GameClock.Paused(), "to how it was: " .. scale())

local b = join("B")     -- still loading: neither a menu nor a body yet
menu(a, true) run(1.5) check(scale() == 0, "one on the way in does not hold it up")
menu(b, false) run(1.5) check(scale() == 0, "nor while only their screen has said hello")
alive[b] = true run(1.5) check(scale() == 1 and pausers() == "1/2", "in the game, and not paused: it goes on for everyone " .. tostring(pausers()))
menu(b, true) run(1.5) check(scale() == 0 and pausers() == "2/2", "both: it waits")
menu(b, false) run(1.5) check(scale() == 1 and pausers() == "1/2", "until either is back")
alive[b] = nil run(0.5) check(scale() == 1, "out, and watching: still not paused, so it plays")
menu(b, true) run(1.5) check(scale() == 0, "out, with the menu up: it waits")
menu(b, false) menu(a, true) run(1.5) check(scale() == 1, "watching again")
leave(b) run(1.5) check(scale() == 0 and pausers() == "1/1", "the one who was not paused leaves: it waits")
alive[a] = nil run(1.5) check(scale() == 1 and not stopped() and pausers() == nil, "nobody alive: nothing to pause")
alive[a] = true run(1.5) check(scale() == 0, "alive, menu still up")
Config.Values.sv_pause_all = false run(1.5) check(scale() == 1 and not stopped(), "sv_pause_all 0: it goes on, menu or not")
menu(a, false) Config.Values.sv_pause_all = true run(1) check(scale() == 1, "ready for the rest")

-- FAST HANDS, AND WHAT ELSE MOVES TIME --------------------------------------------
for i = 1, 30 do menu(a, i % 2 == 1) run(0.05 + (i * 7 % 11) / 10) end
menu(a, false) run(2) check(scale() == 1, "in and out of the menu, and always back to full speed: " .. scale())
Registry.TimeScale.SlowMotion("final") run(0.5) check(near(scale(), 0.2), "a last kill, slowed")
menu(a, true) run(1.5) check(scale() == 0 and RS:GetAttribute("GlacierSlowMotion") == nil, "paused in the middle of it")
check(select(2, Registry.TimeScale.SlowMotion("final")) == 0, "none is played while nothing moves")
remotes.SetTimescale:Fire(0.25, 0) run(0.2) check(scale() == 0, "nor a script's own")
menu(a, false) run(3) check(scale() == 1, "and it goes on at full speed, not the kill's: " .. scale())
Config.Values.host_timescale = 0.5 menu(a, true) run(1.5) check(scale() == 0, "typed 0.5, then paused")
run(60) check(#warned == 0, "nothing takes it for stuck: " .. tostring(warned[1]))
menu(a, false) run(0.3) menu(a, true) run(1.5) menu(a, false) run(1.5)
check(scale() == 0.5, "back to theirs, paused again on the way there or not: " .. scale())
Config.Values.host_timescale = 1 menu(a, true) run(1.5) Config.Values.host_timescale = 0.8 run(1) check(scale() == 0.8, "typed while paused: that is meant")
menu(a, false) run(1.5) check(scale() == 0.8, "and stays: " .. scale())
Config.Values.host_timescale = 1 run(0.1)

-- WHAT IS IN THE AIR ----------------------------------------------------------------
parts = {}
local shard, still = part(30), part(0)
run(0.1)
menu(a, true) run(0.6) check(shard.AssemblyLinearVelocity.x < 30 and shard.AssemblyLinearVelocity.x > 0, "slowing with the rest")
run(1) check(shard.AssemblyLinearVelocity.x == 0 and shard.AssemblyAngularVelocity.x == 0 and world.Gravity < 1e-5, "held in the air")
run(300)
menu(a, false) run(0.35)
check(shard.AssemblyLinearVelocity.x > 0 and near(shard.AssemblyLinearVelocity.x, 30 * world:GetAttribute("GlacierClockScale"), 0.01),
	("let go of, at the pace of it: %.3f at %.3f"):format(shard.AssemblyLinearVelocity.x, world:GetAttribute("GlacierClockScale")))
run(1.5) check(near(shard.AssemblyLinearVelocity.x, 30, 1e-3) and near(shard.AssemblyAngularVelocity.x, 15, 1e-3), "as fast as it was: " .. shard.AssemblyLinearVelocity.x)
check(still.AssemblyLinearVelocity.x == 0 and near(world.Gravity, 72, 1e-3), "what lay still lies still, and things fall as before: " .. world.Gravity)
menu(a, true) run(1.5) shard.Parent = nil menu(a, false) run(1.5) check(#warned == 0, "one gone meanwhile is nothing to it")

-- WAITS IN GAME TIME -----------------------------------------------------------------
local done = nil
local started = clock
GameClock.Delay(3, function() done = clock end)
run(1) menu(a, true) run(30) check(done == nil, "a timer under way waits too")
menu(a, false) run(4) check(done ~= nil and done - started > 32 and done - started < 34.5, "and has as long left as it had: " .. tostring(done and done - started))

-- EACH SCREEN SAYS SO -----------------------------------------------------------------
local sent = {}
local menuGui = { Enabled = true }
gui.WaitForChild = function() return menuGui end
services.Players = { LocalPlayer = { WaitForChild = function() return gui end } }
remotes.PauseSaid = { FireServer = function(_, up) table.insert(sent, up) end }
load51("ServerScriptService/Glacier1/Player/PauseSay.luau", env())().Init()
run(0.2) check(#sent == 1 and sent[1] == true, "what it is at first")
menuGui.Enabled = false run(1) check(#sent == 2 and sent[2] == false, "resumed, said once")
GuiService.MenuIsOpen = true run(1) check(#sent == 3 and sent[3] == true, "Roblox's own menu counts")
menuGui.Enabled = true run(1) GuiService.MenuIsOpen = false run(1) check(#sent == 3, "and one under the other is still paused")
menuGui.Enabled = false run(1) check(#sent == 4 and sent[4] == false, "out of both")

if fails == 0 then print(("test_gamepause: ok (%d checks)"):format(n)) end
os.exit(fails == 0 and 0 or 1)
