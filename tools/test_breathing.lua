-- tools/test_breathing.lua: how somebody breathes (GlacierModules/Breathing), and how cold
-- it has to be for it to show (GlacierModules/Temperature.Breath).
-- Usage: lua5.1 tools/test_breathing.lua [repo root]

local root = arg and arg[1] or "."
local M = root .. "/src/ReplicatedStorage/GlacierModules/"
local B, T = dofile(M .. "Breathing.luau"), dofile(M .. "Temperature.luau")
local checks, failed = 0, 0
local function check(ok, what)
	checks = checks + 1
	if not ok then failed = failed + 1 print("not ok: " .. what) end
end
local function near(a, b, by) return math.abs(a - b) <= (by or 1e-6) end

-- `seconds` at `effort`: how many breaths began, and how much went out.
local function run(lungs, seconds, effort, dt)
	local begun, out = 0, 0
	for _ = 1, math.floor(seconds / dt + 0.5) do
		local share, first = B.Step(lungs, dt, effort)
		check(share >= 0 and share <= 1 + 1e-9, "a share of a breath: " .. share)
		if first then begun = begun + 1 end
		out = out + share
	end
	return begun, out
end

-- The same air whatever the frame rate, and one breath at a time.
for _, fps in ipairs({ 240, 60, 30, 9 }) do
	local begun, out = run(B.New(0), B.REST * 10, 0, 1 / fps)
	check(begun >= 10 and begun <= 11, fps .. " a second: " .. begun .. " breaths in the time of ten")
	check(near(out, 10, 0.15), fps .. " a second: " .. out .. " breaths of air")
end
-- Off for a long time (the window away): one breath at most.
local share = B.Step(B.New(0.2), 900, 0)
check(share <= 1, "after a long gap: " .. share)
check(B.Step(B.New(0), 0, 1) == 0 and B.Step(B.New(0.1), -5, 0) == 0, "no time, no breath")

-- Tired by a sprint, over some seconds; still puffing once stopped; then rested.
local l = B.New(0)
run(l, 1, 1, 1 / 60)
check(l.tired > 0.15 and l.tired < 0.35, "one second of a sprint: " .. l.tired)
run(l, 14, 1, 1 / 60)
check(l.tired > 0.97, "fifteen of them: " .. l.tired)
local fast = run(l, 6, 1, 1 / 60)
check(fast >= 4 and fast <= 6, "breaths in six seconds of it: " .. fast)
run(l, 3, 0, 1 / 60)
check(l.tired > 0.5, "three seconds after it: " .. l.tired)
run(l, 30, 0, 1 / 60)
check(l.tired < 0.03, "half a minute after: " .. l.tired)

-- How hard: a walk is next to nothing, a run something, a sprint all.
check(B.Effort(0, 29.1) == 0 and B.Effort(29.1, 29.1) == 1 and B.Effort(80, 29.1) == 1, "standing, and flat out")
check(B.Effort(11, 29.1) < 0.2 and B.Effort(22.7, 29.1) > 0.4 and B.Effort(22.7, 29.1) < 0.75, "walking and running")
check(B.Effort(20, 0) == 0 and B.Effort(nil, nil) == 0 and B.Effort(0 / 0, 29) == 0, "nonsense")

-- COLD ENOUGH: none in comfort, some in a chill, all of it freezing; a freezing weather
-- brings it to a warm map, and not to a hot room.
check(T.Breath(21) == 0 and T.Breath(T.CHILL) == 0, "none when it is not cold")
check(T.Breath(6) > 0.25 and T.Breath(6) < 0.6, "some at 6: " .. T.Breath(6))
check(T.Breath(0) == 1 and T.Breath(-40) == 1, "all of it, freezing")
check(near(T.Breath(21, 1), 1) and near(T.Breath(21, 0.5), 0.5), "a freezing weather's")
check(T.Breath(50, 1) == 0, "none in a furnace")
local last = 2
for t = -20, 40 do
	local v = T.Breath(t, 0.3)
	check(v >= 0 and v <= 1 and v <= last + 1e-9, "never more as it warms up, at " .. t)
	last = v
end

if failed > 0 then print(("%d of %d checks failed"):format(failed, checks)) os.exit(1) end
print(("breathing: %d ok"):format(checks))
