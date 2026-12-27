-- tools/test_stride.lua: how fast an avatar's walk and run play (GlacierModules/Stride,
-- the real one), outside Roblox: the step of made-up animations measured at any frame
-- rate and any pace, and legs that no longer race ahead of the body. Run by
-- tools/check_place.py; prints FAIL: lines.
--
--   lua5.1 tools/test_stride.lua <repo root>

local root = arg[1] or "."
local bad, n = 0, 0
local function check(ok, what) n = n + 1 if not ok then bad = bad + 1 print("FAIL: " .. what) end end
local M = assert(loadfile(root .. "/src/ReplicatedStorage/GlacierModules/Stride.luau"))()

-- A leg's foot in an animation of `T` seconds that goes `pace` studs a second: down for
-- `duty` of it going straight back, then up to `lift` and round to the front.
local function foot(t, T, pace, duty, lift)
	local p = (t / T) % 1
	local half = pace * duty * T / 2
	if p < duty then return 0, -half + 2 * half * p / duty end
	local q = (p - duty) / (1 - duty)
	local s = q * q * (3 - 2 * q)
	return lift * math.sin(q * math.pi), half - 2 * half * s
end
local function measure(o)
	local m, t = M.New(), o.from or 0
	local seconds = 0
	math.randomseed(7)
	for frame = 1, 4000 do
		local dt = 1 / o.fps * (o.ragged and (0.5 + math.random()) or 1)
		t = t + dt * o.rate
		-- (Throttled: the body is only posed every other frame.)
		local shown = o.throttle and t - (frame % 2) * dt * o.rate or t
		local ly, lz = foot(shown, o.T, o.pace, o.duty, o.lift)
		local ry, rz = foot(shown + o.T / 2, o.T, o.pace, o.duty, o.lift)
		seconds = seconds + dt
		local got = M.Feed(m, dt, o.rate, ly - 3 + 0.03 * math.sin(shown * 9), lz, ry - 3 + 0.03 * math.sin(shown * 9), rz)
		if got ~= nil then return got, seconds end
	end
	return nil, seconds
end

-- RUNS AND WALKS, long and short steps, at the rates and frame rates they are seen at.
for _, a in ipairs({
	{ "a run as Roblox's", 0.7, 12.8, 0.35, 1.2 }, { "a pack with long steps", 0.8, 19, 0.32, 1.4 },
	{ "a shuffling run", 0.6, 9, 0.45, 0.5 }, { "a walk", 1.0, 6.4, 0.6, 0.35 }, { "a stroll", 1.3, 4, 0.62, 0.25 },
}) do
	for _, fps in ipairs({ 30, 60, 144, 240 }) do
		for _, rate in ipairs({ 1, 1.5, 2.2, -1.4 }) do
			local got, took = measure({ T = a[2], pace = a[3], duty = a[4], lift = a[5], fps = fps, rate = rate })
			check(got and math.abs(got - a[3]) / a[3] < 0.08, ("%s, %d frames a second at %.1f: %s for %.1f"):format(a[1], fps, rate, tostring(got), a[3]))
			check(took < 4, ("%s: known after %.1f s"):format(a[1], took))
		end
	end
	local got = measure({ T = a[2], pace = a[3], duty = a[4], lift = a[5], fps = 60, rate = 1.3, ragged = true })
	check(got and math.abs(got - a[3]) / a[3] < 0.1, ("%s, uneven frames: %s"):format(a[1], tostring(got)))
	got = measure({ T = a[2], pace = a[3], duty = a[4], lift = a[5], fps = 120, rate = 1.3, throttle = true })
	check(got and math.abs(got - a[3]) / a[3] < 0.2, ("%s, posed every other frame: %s"):format(a[1], tostring(got)))
end
-- One that flies: its feet hang still. Said so, and not waited for for ever.
local m, got, took = M.New(), nil, 0
while got == nil and took < 20 do took = took + 1 / 60 got = M.Feed(m, 1 / 60, 1.4, -2, 0.3, -2.1, 0.4) end
check(got == false and took < 6, "one that flies has no step: " .. tostring(got) .. " after " .. took)
-- Or drifts about, swimming through the air.
m, got, took = M.New(), nil, 0
while got == nil and took < 20 do took = took + 1 / 60 got = M.Feed(m, 1 / 60, 1.4, -2 + 0.1 * math.sin(took * 3), 0.3 + 0.05 * math.sin(took * 2), -2.1 + 0.1 * math.sin(took * 3 + 1), 0.4 + 0.05 * math.cos(took * 2)) end
check(got == false and took < 8, "nor one that drifts: " .. tostring(got) .. " after " .. took)
-- Standing, or one long frame: nothing is read off it.
m = M.New()
check(M.Feed(m, 0.5, 1, 0, 0, 1, 1) == nil and M.Feed(m, 1 / 60, 0, 0, 0, 1, 1) == nil and m.seen == 0, "a hitch is not measured")

-- WHAT IS PLAYED
local function rate(speed, walk, run, times) return M.Pace(M.Gait(nil, speed, walk, run), speed, walk, run, times) end
check(M.Gait(nil, 3.2) == "Walk" and math.abs(rate(3.2) - 0.5) < 1e-9, "a slow walk, at half")
check(M.Gait(nil, 16) == "Run" and math.abs(rate(16) - 1.25) < 1e-9, "at 16 as on Roblox")
check(M.Gait(nil, 8) == "Walk" and M.Gait(nil, 10) == "Run", "one or the other between them")
check(rate(9) < 1.45 and rate(9.1) > 0.7, "neither rushed nor dragged where they meet")
-- Right at the change it does not go to and fro.
local gait, changes = "Walk", 0
math.randomseed(3)
for i = 1, 2000 do
	local now = M.Gait(gait, 9.05 + (math.random() - 0.5) * 1.2)
	if now ~= gait then gait, changes = now, changes + 1 end
end
check(changes <= 1, "at the change, a speed that shivers does not flip it: " .. changes)
check(M.Gait("Walk", 11) == "Run" and M.Gait("Run", 7.5) == "Walk", "a real change does")
check(rate(22.7) < 1.5 and rate(29.1) < 1.7, ("running %.2f and sprinting %.2f, not 1.77 and 2.27"):format(rate(22.7), rate(29.1)))
check(rate(29.1) > rate(22.7) and rate(22.7) > rate(16), "still quicker the faster you go")
check(rate(22.7, nil, 19) < rate(22.7) and math.abs(rate(19, nil, 19) - 1) < 1e-9, "longer steps, slower legs")
check(rate(16, nil, 7) == rate(16) and rate(4, 3) == rate(4), "never quicker than Roblox for short ones")
check(math.abs(rate(22.7, nil, nil, 0.8) - rate(22.7) * 0.8) < 1e-9 and math.abs(rate(10, nil, nil, 0.8) - rate(10) * 0.8) < 1e-9, "the setting times it")
check(rate(22.7, nil, nil, "x") == rate(22.7) and rate(22.7, nil, nil, 0) > 0, "and cannot stop it")
-- No jump in it anywhere, as you speed up.
for _, run in ipairs({ false, 15, 19, 26 }) do
	for _, one in ipairs({ "Walk", "Run" }) do
		local was
		for s = 0, 40, 0.05 do
			local now = M.Pace(one, s, nil, run or nil)
			check(not was or math.abs(now - was) < 0.02, ("smooth at %.2f"):format(s))
			was = now
		end
	end
end
print(("stride: %d checks, %d bad"):format(n, bad))
