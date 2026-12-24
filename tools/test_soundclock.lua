-- tools/test_soundclock.lua: sounds and particles through slow motion and
-- back (Player/SoundClock, Player/TimeScaleFX and GlacierModules/GameClock,
-- the real modules), outside Roblox. Run by tools/check_place.py; prints
-- FAIL: lines.
--
--   lua5.1 tools/test_soundclock.lua <repo root>

local root = arg[1] or "."
local bad, n = 0, 0
local function check(ok, what) n = n + 1 if not ok then bad = bad + 1 print("FAIL: " .. what) end end
local function near(a, b, by) return math.abs(a - b) <= (by or 1e-3) end
math.clamp = math.clamp or function(v, a, b) return math.max(a, math.min(b, v)) end
table.pack = table.pack or function(...) return { n = select("#", ...), ... } end
table.unpack = table.unpack or unpack

local PLAYER = root .. "/src/ServerScriptService/Glacier1/Player/"
local MODULES = root .. "/src/ReplicatedStorage/GlacierModules/"

local function signal()
	local s = { fns = {} }
	function s:Connect(f) table.insert(self.fns, f) end
	function s:Once(f) table.insert(self.fns, f) end
	function s:Fire(...) for _, f in ipairs(self.fns) do f(...) end end
	return s
end

-- Time: frames of a sixtieth, and threads that wait for them.
local clock, waiting = 0, {}
local heartbeat = signal()
task = {
	wait = function(sec) table.insert(waiting, { co = coroutine.running(), at = clock + (sec or 0) }) coroutine.yield() end,
	spawn = function(f, ...) local co = coroutine.create(f) assert(coroutine.resume(co, ...)) return co end,
}
local function run(sec)
	for _ = 1, math.floor(sec * 60 + 0.5) do
		clock = clock + 1 / 60
		heartbeat:Fire(1 / 60)
		local due = waiting
		waiting = {}
		for _, w in ipairs(due) do
			if clock >= w.at - 1e-9 then assert(coroutine.resume(w.co)) else table.insert(waiting, w) end
		end
	end
end

local Config = { Values = { host_timescale = 1 } }
local world = { list = {}, DescendantAdded = signal(), DescendantRemoving = signal(), FindFirstChild = function() end,
	GetServerTimeNow = function() return clock end, SetAttribute = function() end, GetAttribute = function() end }
function world:GetDescendants() return self.list end
workspace = world
Instance = { new = function() local e = signal() return { Event = e, Fire = function(_, ...) e:Fire(...) end } end }
local mods = {}

game = { GetService = function(_, k)
	if k == "RunService" then return { Heartbeat = heartbeat, IsServer = function() return false end } end
	return { WaitForChild = function() return { WaitForChild = function(_, m) return m end } end }
end }
script = { Parent = { WaitForChild = function(_, k) return k end } }
require = function(k) return assert(mods[k], "no stand-in for " .. tostring(k)) end
mods.Config = Config
local function load(path)
	local f = assert(io.open(path))
	local src = f:read("*a"):gsub("([%w_%.]+) ([%+%-%*/])= ([^\n]+)", "%1 = %1 %2 (%3)")
	f:close()
	return assert(loadstring(src, "@" .. path))()
end
mods.GameClock = load(MODULES .. "GameClock.luau")
mods.SoundClock = load(PLAYER .. "SoundClock.luau")
local GameClock, SoundClock, FX = mods.GameClock, mods.SoundClock, load(PLAYER .. "TimeScaleFX.luau")

local function make(class, props)
	local o = { ClassName = class, Destroying = signal(), PlaybackSpeed = 1, TimeScale = 1 }
	for k, v in pairs(props or {}) do o[k] = v end
	function o:IsA(c) return self.ClassName == c end
	return o
end
local function enter(o) table.insert(world.list, o) world.DescendantAdded:Fire(o) return o end
local function leave(o) world.DescendantRemoving:Fire(o) end
local function scale(v) Config.Values.host_timescale = v run(1 / 60) end

--=====================================================================
-- SOUNDS TOLD THEIR SPEED
--=====================================================================
local early = make("AudioPlayer")
SoundClock.Set(early, 1.2)
check(early.PlaybackSpeed == 1.2, "at its own speed")
scale(0.25)
check(near(early.PlaybackSpeed, 0.3), "playing as time slows: slowed with it")
local late = make("AudioPlayer")
SoundClock.Set(late, 0.8)
check(near(late.PlaybackSpeed, 0.2), "started in it: slow")
local boom = make("AudioPlayer")
SoundClock.Set(boom, 3)
SoundClock.Real(boom, 1)
for _, v in ipairs({ 0.4, 0.6, 0.85 }) do
	scale(v)
	check(near(early.PlaybackSpeed, 1.2 * v) and near(late.PlaybackSpeed, 0.8 * v), "each step of the way back: " .. v)
end
scale(1)
check(early.PlaybackSpeed == 1.2 and late.PlaybackSpeed == 0.8, "and exactly itself at the end")
check(boom.PlaybackSpeed == 1, "one at its own pace is let be, all through")
SoundClock.Set(boom, 0.9) scale(0.5)
check(near(boom.PlaybackSpeed, 0.45), "until it is given another sound")
-- Told every frame, as a loop is.
SoundClock.Set(early, 1.5)
check(near(early.PlaybackSpeed, 0.75), "a new speed in slow motion")
scale(1)
check(early.PlaybackSpeed == 1.5, "is its own after")
scale(10) check(early.PlaybackSpeed == 15, "fast motion too") SoundClock.Set(early, 4) check(early.PlaybackSpeed == 20, "as fast as Roblox plays") scale(1)
check(early.PlaybackSpeed == 4, "and back")

--=====================================================================
-- THE WORLD'S OWN
--=====================================================================
local hum = make("Sound", { PlaybackSpeed = 0.7 })
local smoke = make("ParticleEmitter", { TimeScale = 0.6 })
world.list = { hum, smoke, make("Part") }
FX.Init()
scale(0.25)
check(near(hum.PlaybackSpeed, 0.175) and near(smoke.TimeScale, 0.15), "a map's hum and its smoke, slowed")
local crate, spark = enter(make("Sound", { PlaybackSpeed = 1 })), enter(make("ParticleEmitter", { TimeScale = 1 }))
check(near(crate.PlaybackSpeed, 0.25) and near(spark.TimeScale, 0.25), "what comes into the world in the middle of it")
collectgarbage()
-- Put away in slow motion, and out again after it.
local pooled, puff = enter(make("Sound", { PlaybackSpeed = 1.1 })), enter(make("ParticleEmitter", { TimeScale = 0.9 }))
leave(pooled) leave(puff)
check(near(pooled.PlaybackSpeed, 1.1) and near(puff.TimeScale, 0.9), "put away: as it was made")
-- Told by its owner before the world heard of it (a car's engine).
local engine = make("AudioPlayer", { PlaybackSpeed = 1 })
SoundClock.Set(engine, 1.4)
enter(engine)
scale(1)
check(near(hum.PlaybackSpeed, 0.7) and near(smoke.TimeScale, 0.6), "all of it as the map has it, after")
check(crate.PlaybackSpeed == 1 and spark.TimeScale == 1, "what came in the middle of it too")
check(near(engine.PlaybackSpeed, 1.4), "an engine at the speed its car gave it")
enter(pooled) enter(puff)
check(near(pooled.PlaybackSpeed, 1.1) and near(puff.TimeScale, 0.9), "out again")
-- A map's script changes one.
hum.PlaybackSpeed = 2
scale(0.5) check(near(hum.PlaybackSpeed, 1), "somebody else's change is its own from then on") scale(1) check(near(hum.PlaybackSpeed, 2), "kept")
-- Gone.
local gone = make("AudioPlayer")
SoundClock.Set(gone, 1) gone.Destroying:Fire() gone.PlaybackSpeed = 7 scale(0.5)
check(gone.PlaybackSpeed == 7, "one that is destroyed is let go of")
scale(1)

--=====================================================================
-- WAITS IN GAME TIME
--=====================================================================
local function timed(seconds, changes)
	local t0, done = clock, nil
	GameClock.Delay(seconds, function() done = clock - t0 end)
	for _, c in ipairs(changes) do Config.Values.host_timescale = c[1] run(c[2]) end
	Config.Values.host_timescale = 1
	run(30)
	return done or math.huge
end
check(near(timed(2, {}), 2, 0.05), "two seconds")
check(near(timed(2, { { 0.25, 30 } }), 8, 0.1), "eight at a quarter speed")
local took = timed(2, { { 0.25, 1 } })
check(near(took, 2.75, 0.1), ("a second of slow motion, then normal: 2.75, not the 8 it began with: %.2f"):format(took))
took = timed(2, { { 1, 1 }, { 0.25, 2 } })
check(near(took, 3 + 0.5, 0.1), ("slow motion in the middle of it: %.2f"):format(took))
Config.Values.host_timescale = 4
check(near(timed(2, { { 4, 5 } }), 0.5, 0.05), "and quicker than life")

--=====================================================================
-- NOBODY SETS A SPEED PAST IT
--=====================================================================
-- (Shells' is as it is made, before it is in the world.)
local ok = { ["SoundClock.luau"] = true, ["Shells.luau"] = true }
local p = assert(io.popen("grep -rlE '\\.PlaybackSpeed *[-+*/]?= ' '" .. PLAYER .. "'"))
for path in p:lines() do
	local file = path:match("([^/]+)$")
	check(ok[file], file .. " sets a sound's PlaybackSpeed itself: SoundClock.Set, or it stays slow after slow motion")
end
p:close()

print(("sounds in slow motion: %d checks, %d bad"):format(n, bad))
os.exit(bad == 0 and 0 or 1)
