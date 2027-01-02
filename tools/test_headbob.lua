-- Headless checks for how the view and the weapon go as you walk (GlacierModules/HeadBob),
-- the real module, outside Roblox. Run by tools/check_place.py; prints FAIL: lines.
--
--   lua5.1 tools/test_headbob.lua <repo root>

local root = arg[1] or "."
local bad, n = 0, 0
local function check(ok, what) n = n + 1 if not ok then bad = bad + 1 print("FAIL: " .. what) end end
local H = assert(loadfile(root .. "/src/ReplicatedStorage/GlacierModules/HeadBob.luau"))()

local TURN = 2 * math.pi
-- A body walking: its legs go round `f` times a second. What was seen of it, from `from` on.
local function play(speed, o)
	o = o or {}
	local s, dt = o.s or H.New(), 1 / (o.fps or 60)
	local out = { s = s, rows = {}, off = 0 }
	local leg, t = o.leg or 2, 0
	for _ = 1, math.floor((o.time or 10) / dt) do
		t, leg = t + dt, leg + TURN * (o.f or 1.6) * dt
		local swing = nil
		if not o.free then swing = (o.part or 2.6) * (math.cos(leg) + 0.12 * math.cos(3 * leg + 0.4)) end
		local h, g, a = H.Step(s, dt, { speed = speed, run = 22.7, sprintSpeed = 29.1, steps = not o.air, adrift = o.adrift, little = o.low and 0.6 or 1, low = o.low,
			sprinting = speed > 24, swing = swing, rate = o.rate or 1, vx = o.vx or 0, vz = o.vz or -speed, yaw = o.yaw or 0, breathe = o.breathe or 1 })
		if t >= (o.from or 5) then
			local row = { t = t, leg = leg, step = s.step, pace = s.pace, winded = s.winded }
			for k, v in pairs(h) do row[k] = v end
			for k, v in pairs(g) do row["g" .. k] = v end
			for k, v in pairs(a) do row["a" .. k] = v end
			table.insert(out.rows, row)
			if not o.free then out.off = math.max(out.off, math.abs((s.phase - leg + math.pi) % TURN - math.pi)) end
		end
	end
	return out
end
local function span(p, k)
	local lo, hi = math.huge, -math.huge
	for _, r in ipairs(p.rows) do lo, hi = math.min(lo, r[k]), math.max(hi, r[k]) end
	return hi - lo, lo, hi
end

local still, walk, run, sprint = play(0, { free = true }), play(10, { f = 0.95 }), play(22.7), play(29.1, { f = 1.8 })

-- IN STEP WITH THE FEET, whatever they do and however quick the screen is.
for _, c in ipairs({ { 22.7, {} }, { 22.7, { fps = 144 } }, { 22.7, { fps = 240 } }, { 10, { f = 0.9 } }, { 29.1, { f = 2.4 } }, { 9, { f = 0.9, low = true, part = 1.2 } }, { 22.7, { leg = 4.9 } } }) do
	local p = play(c[1], c[2])
	check(p.off < math.rad(14), ("on the body's own feet: %.0f degrees off at most (%g studs a second, %g times round)"):format(math.deg(p.off), c[1], c[2].f or 1.6))
end
check(play(22.7, { fps = 30 }).off < math.rad(22), "and at 30 frames a second")
check(math.abs(play(22.7, { free = true }).s.pace / TURN - 1.65) < 0.05, "no legs to go by: a run's usual pace")
check(play(22.7, { part = 0.1 }).s.pace / TURN > 1.5, "legs that hardly part: the same")
local odd = play(22.7, { rate = 1.3 })
check(math.abs(odd.s.pace / TURN - 1.6) < 0.1, "quicker than the legs is asked for: still by their pace")

-- HOW MUCH: nothing standing; a few centimetres walking and running; the crosshair as good as still.
check(span(still, "y") < 0.03 and span(still, "x") == 0 and span(still, "roll") == 0, "standing still: only breath")
for name, p in pairs({ walk = walk, run = run, sprint = sprint }) do
	local y, x, roll = span(p, "y"), span(p, "x"), span(p, "roll")
	check(y > 0.05 and y < 0.17, ("%s: up and down %.3f studs"):format(name, y))
	check(x > 0.03 and x < 0.08, ("%s: side to side %.3f"):format(name, x))
	check(roll > 0.2 and roll < 1.3, ("%s: over %.2f degrees"):format(name, roll))
	local _, lo, hi = span(p, "pitch")
	check(math.max(-lo, hi) < 0.22, ("%s: the crosshair off by %.2f degrees at most"):format(name, math.max(-lo, hi)))
	-- What is 26 studs off stays where it is on the screen: up, and the eyes go down by as much.
	local worst = 0
	for _, r in ipairs(p.rows) do worst = math.max(worst, math.abs(r.x - 26 * math.tan(math.rad(r.yaw)))) end
	check(worst < 0.02, name .. ": the eyes stay on what they look at")
end
check(span(sprint, "y") > span(run, "y"), "more sprinting than running")
check(span(walk, "x") / span(walk, "y") > 1.4 * span(run, "x") / span(run, "y"), "a walk goes more to the sides, a run more up and down")
check(span(play(8, { f = 0.9, low = true }), "y") < span(walk, "y"), "less crouched")
check(span(play(22.7, { air = true }), "y") < 0.03, "nothing in the air")
check(span(play(12, { air = true, adrift = 0.35, free = true }), "y") > 0.02, "swimming, it rocks")

-- TWICE UP AND DOWN FOR ONCE SIDE TO SIDE; lowest as the weight is on a leg.
local function turns(p, k)
	local c, was = 0, nil
	local _, lo, hi = span(p, k)
	local mid = (lo + hi) / 2
	for _, r in ipairs(p.rows) do local up = r[k] > mid if was ~= nil and up and not was then c = c + 1 end was = up end
	return c
end
check(math.abs(turns(run, "y") - 2 * turns(run, "x")) <= 1, ("up and down %d times, side to side %d"):format(turns(run, "y"), turns(run, "x")))
local function lowest(p)
	local low, at = {}, {}
	for _, r in ipairs(p.rows) do if r.y < (low[r.step] or 1) then low[r.step], at[r.step] = r.y, (r.leg / math.pi) % 1 end end
	local sum, c = 0, 0
	for k, v in pairs(at) do if low[k + 1] and low[k - 1] then sum, c = sum + ((v + 0.5) % 1 - 0.5), c + 1 end end
	return sum / c, low
end
local w, r = lowest(walk), lowest(run)
check(w > -0.02 and w < 0.16, ("walking, lowest as the foot comes down: %.2f of a step on"):format(w))
check(r > 0.1 and r < 0.35, ("running, as it sinks onto the leg: %.2f"):format(r))

-- NO TWO STEPS ALIKE, and no jump between one and the next.
local _, lows = lowest(run)
local lo, hi = 1, -1
for k, v in pairs(lows) do if lows[k + 1] and lows[k - 1] then lo, hi = math.min(lo, v), math.max(hi, v) end end
check(hi - lo > 0.006 and hi - lo < 0.05, ("every step a little other: lows %.3f to %.3f"):format(lo, hi))
for _, p in ipairs({ walk, run, sprint, play(29.1, { f = 1.8, fps = 240 }) }) do
	local worst, was = 0, nil
	for _, q in ipairs(p.rows) do
		if was then for _, k in ipairs({ "x", "y", "z" }) do worst = math.max(worst, math.abs(q[k] - was[k]) / (q.t - was.t)) end end
		was = q
	end
	check(worst < 2.8, ("never thrown: %.2f studs a second at most"):format(worst))
end

-- WHAT IS IN THE HANDS goes its own way, late, and not far.
check(span(run, "gx") > 0.15 and span(run, "gx") < 0.25 and span(run, "gy") > 0.07 and span(run, "gy") < 0.13, "the weapon swings")
check(span(run, "gyaw") > 3 and span(run, "gyaw") < 6 and span(run, "groll") > 4 and span(run, "groll") < 7 and span(run, "gpitch") > 1.5 and span(run, "gpitch") < 3.5, "and turns as it does")
local best, lag = -math.huge, 0
for d = 0, 18 do
	local sum = 0
	for i = 1, #run.rows - 20 do sum = sum + run.rows[i].x * run.rows[i + d].gx end
	if sum > best then best, lag = sum, d end
end
check(lag >= 2 and lag <= 8, ("after the body: %d frames"):format(lag))

-- LOOSE: where it points comes after where it is, and how it leans after that; stopped
-- dead, it swings on past the middle before it is still.
local function after(a, b, sign)
	local best, at = -math.huge, 0
	for d = -6, 18 do
		local sum = 0
		for i = 7, #run.rows - 20 do sum = sum + sign * run.rows[i][a] * run.rows[i + d][b] end
		if sum > best then best, at = sum, d end
	end
	return at
end
local points, leans = after("gx", "gyaw", -1), after("gx", "groll", 1)
check(points >= 2 and leans > points and leans <= 10, ("the muzzle trails the hands by %d frames, the lean by %d"):format(points, leans))

-- AIMED it is next to nothing, whatever you do.
for name, p in pairs({ still = still, walk = walk, run = run, sprint = sprint }) do
	local _, lo, hi = span(p, "apitch")
	local _, left, right = span(p, "ayaw")
	check(math.max(-lo, hi, -left, right) < 0.2, ("%s, aimed: %.2f up or down, %.2f across"):format(name, math.max(-lo, hi), math.max(-left, right)))
	check(span(p, "aroll") < 2.2, name .. ", aimed: hardly over")
end

-- A FIGURE EIGHT ON ITS SIDE: wider than it is high, down twice for once across, and
-- through the middle the same way up both times.
for name, p in pairs({ walk = walk, run = run, sprint = sprint }) do
	check(span(p, "gx") > 1.3 * span(p, "gy"), ("%s: wide %.3f, high %.3f"):format(name, span(p, "gx"), span(p, "gy")))
	check(math.abs(turns(p, "gy") - 2 * turns(p, "gx")) <= 2, name .. ": down twice for once across")
	local _, lo, hi = span(p, "gx")
	local right, left, was = {}, {}, nil
	for _, r in ipairs(p.rows) do
		if was and (was.gx < 0) ~= (r.gx < 0) then table.insert(r.gx > 0 and right or left, r.gy) end
		was = r
	end
	local function mean(t) local sum = 0 for _, v in ipairs(t) do sum = sum + v end return sum / #t end
	check(math.abs(mean(right) - mean(left)) < 0.3 * span(p, "gy"), name .. ": crossing in the middle")
end

-- CARRIED LOWER as you go, by how fast; up again as you stop; sprinting has its own way.
local function carried(p) return p.rows[#p.rows].gcarry end
check(carried(still) == 0 and carried(run) > 0.98, "standing: none; at a run: all")
check(carried(walk) > 0.25 and carried(walk) < 0.6, ("walking: %.2f of it"):format(carried(walk)))
check(carried(sprint) < 0.05, "sprinting: the sprint's own")
check(carried(play(22.7, { air = true })) > 0.9, "a jump does not bring it up")
local stop = play(22.7).s
local p1 = play(0, { s = stop, free = true, time = 0.1, from = 0 })
check(carried(p1) > 0.3 and carried(p1) < 0.8, "it comes up in no hurry")
check(carried(play(0, { s = stop, free = true, time = 0.8, from = 0 })) < 0.02, "but is up in under a second")

-- WEIGHT: stopping carries you on, setting off leaves you behind, whichever way you look.
local function change(from, to, yaw)
	local s = play(math.abs(from), { vz = from, yaw = yaw, free = true, time = 2, from = 9 }).s
	local p = play(math.abs(to), { s = s, vz = to, yaw = yaw, free = true, time = 0.5, from = 0 })
	return p
end
local _, ahead = span(change(-22.7, 0), "z")
local _, _, behind = span(change(0, -22.7), "z")
check(ahead < -0.03 and ahead >= -0.09 - 0.015, ("stopped dead: %.3f on ahead"):format(-ahead))
check(behind > 0.03 and behind <= 0.09 + 0.015, ("off at a run: %.3f behind"):format(behind))
local _, _, other = span(change(-22.7, 0, math.pi), "z")
check(other > 0.03, "running backward, the other way")
-- Turning to look round while running is no change of speed.
local s = play(22.7).s
local most = 0
for i = 1, 120 do
	local h = H.Step(s, 1 / 60, { speed = 22.7, run = 22.7, sprintSpeed = 29.1, steps = true, rate = 1, vx = 0, vz = -22.7, yaw = i / 10, breathe = 1 })
	most = math.max(most, math.abs(h.z))
end
check(most < 0.02, "looking round throws nothing")
-- Put somewhere else, or thrown by a pad: not a jolt either.
local h = H.Step(s, 1 / 60, { speed = 300, run = 22.7, sprintSpeed = 29.1, steps = true, rate = 1, vx = 300, vz = 0, yaw = 0, breathe = 1 })
check(math.abs(h.x) < 0.2 and math.abs(h.z) < 0.2, "nor does being put elsewhere")

-- BREATH: quicker and deeper after a sprint, and back after a while; none at 0.
local out = play(29.1, { f = 1.8, time = 14, from = 20 })
check(out.s.winded > 0.8, "out of breath after a long sprint")
local after = play(0, { s = out.s, free = true, time = 6, from = 2 })
check(span(after, "y") > 1.4 * span(still, "y") and span(after, "gpitch") > 1.3 * span(still, "gpitch"), "deeper")
check(turns(after, "y") >= 2, "and quicker")
play(0, { s = out.s, free = true, time = 30, from = 60 })
check(out.s.winded < 0.1, "got back in half a minute")
check(span(play(0, { free = true, breathe = 0 }), "gy") == 0, "none where it is turned off")

-- However long a frame, or none at all.
s = H.New()
for _, dt in ipairs({ 0, 1 / 15, 0, 1 / 15, 1e-5, 1 / 240 }) do
	local a, b, c = H.Step(s, dt, { speed = 29.1, run = 22.7, sprintSpeed = 29.1, steps = true, sprinting = true, swing = 1, rate = 1, vx = 29, vz = 3, yaw = 1, breathe = 1 })
	for _, q in ipairs({ a, b, c }) do for k, v in pairs(q) do check(v == v and math.abs(v) < 30, "a frame of " .. dt .. ": " .. k) end end
end

print(("headbob: %d checks, %d failed"):format(n, bad))
os.exit(bad == 0 and 0 or 1)
