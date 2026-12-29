-- tools/test_footing.lua: feet on ground that is not level (avi_footik), outside Roblox:
-- the rules (GlacierModules/Footing) and the leg they bend (GlacierModules/R15Skin), both the
-- real ones, on a body walked over flat ground, slopes, stairs and ledges as the box it
-- moves as goes over them. ABOVE ALL: on level ground every joint is to the last digit
-- where the animation has it, the avatar's own or the engine's. Run by
-- tools/check_place.py; prints FAIL: lines.
--
--   lua5.1 tools/test_footing.lua <repo root>

collectgarbage("setpause", 400)
local root = arg[1] or "."
local dumping = arg[2] == "dump"
local bad, n = 0, 0
local function check(ok, what) n = n + 1 if not ok then bad = bad + 1 print("FAIL: " .. what) end end

arg = { [1] = root, [2] = "dump" }
local T = assert(loadfile(root .. "/tools/test_r15skin.lua"))(root, "dump")
local vec, rot, X, Y, Z, M = T.vec, T.rot, T.X, T.Y, T.Z, T.M
local Footing = dofile(root .. "/src/ReplicatedStorage/GlacierModules/Footing.luau")
local DT = 1 / 60
local HALF, FLOATS = 1, 0.02         -- the box a player moves as: this far to each side; and it floats a little

--=====================================================================
-- GROUNDS: fn(x, z) -> height, and which way it faces. Forward is -Z.
--=====================================================================
local function flat() return 0, 0, 1, 0 end
local function slope(deg, across)
	local t, c, s = math.tan(math.rad(deg)), math.cos(math.rad(deg)), math.sin(math.rad(deg))
	if across then return function(x) return x * t, -s, c, 0 end end
	return function(_, z) return -z * t, 0, c, s end
end
-- Flat, then steps up from z = -3 on.
local function stairs(rise, run)
	return function(_, z) return math.max(0, math.min(12, math.floor((-z - 3) / run) + 1)) * rise, 0, 1, 0 end
end
local function block(high) return function(x) return x > 0 and high or 0, 0, 1, 0 end end
-- A ledge: ground at 0 behind z = -edge, and `deep` lower in front of it.
local function ledge(edge, deep) return function(_, z) return z < -edge and -deep or 0, 0, 1, 0 end end

-- `lift.y`: all of it is that much higher now. (What is hit: one thing, that high up.)
local function caster(ground, lift)
	return function(x, y, z, down)
		local h, nx, ny, nz = ground(x, z)
		h = h + lift.y
		if h <= y and h >= y - down then return h, nx, ny, nz, ground, lift.y end
		return nil
	end
end
-- The bottom of the box there: on the highest thing under it.
local function boxOn(ground, x, z)
	local top = -math.huge
	for i = -1, 1 do
		for k = -4, 4 do top = math.max(top, (ground(x + i * HALF * 0.999, z + k / 4 * HALF * 0.999))) end
	end
	return top + FLOATS
end

--=====================================================================
-- ANIMATIONS, written on the R15 joints as an Animator does
--=====================================================================
local A = CFrame.Angles
local function legs(b, side, hip, knee, ankle, out)
	b[side .. "UpperLeg"].Transform = A(hip, 0, out or 0)
	b[side .. "LowerLeg"].Transform = A(-knee, 0, 0)
	b[side .. "Foot"].Transform = A(ankle, 0, 0)
end
-- A stride: the foot on the ground goes back as fast as the body goes on, flat, and
-- comes forward through the air. `speed` studs a second, `share` of it on the ground,
-- hips `low` studs down, foot picked up `lift`, leaning `lean`.
local BONES = nil
local function gait(b, t, speed, share, low, lift, lean)
	if not BONES then BONES = (T.bodies()).limbs for _, g in ipairs(BONES) do if not g.arm then BONES = g break end end end
	local up, down = BONES.a, BONES.b
	local cycle = speed > 12 and 0.55 or 0.72
	b.LowerTorso.Transform = CFrame.new(0, -low, 0) * A(-lean, 0, 0)
	b.UpperTorso.Transform = A(-lean * 0.5, -0.12 * math.sin(t / cycle * 2 * math.pi), 0)
	for i, side in ipairs({ "Left", "Right" }) do
		local p = (t / cycle + i * 0.5) % 1
		local half = speed * cycle * share / 2
		local z, y, toe = nil, 0, 0
		if p < share then
			z = -half + 2 * half * p / share
			toe = -math.max(0, p / share - 0.75) * 1.2
			y = -toe * 0.35
		else
			local q = (p - share) / (1 - share)
			local eased = q * q * (3 - 2 * q)
			z, y, toe = half - 2 * half * eased, 0.1 * (1 - q) + lift * math.sin(math.pi * q), -0.3 * (1 - q) + 0.25 * q * math.sin(math.pi * q)
		end
		local high = up + down - low - y
		local long = math.min(math.sqrt(z * z + high * high), (up + down) * 0.9995)
		local at = math.atan2(-z, high)
		local a = math.acos(math.max(-1, math.min(1, (up * up + long * long - down * down) / (2 * up * long))))
		local k = math.pi - math.acos(math.max(-1, math.min(1, (up * up + down * down - long * long) / (2 * up * down))))
		legs(b, side, at + a + lean, k, k - at - a + toe)
	end
end
local ANIMS = {
	-- An avatar's idle: weight on one leg, breathing.
	idle = function(b, t)
		local d = 0.03 * math.sin(t * 2)
		b.LowerTorso.Transform = CFrame.new(0, -0.03 + d * 0.3, 0)
		legs(b, "Left", 0.12, 0.2, 0.08, -0.05)
		legs(b, "Right", -0.02, 0.05, 0.07, 0.06)
		b.UpperTorso.Transform = A(d, 0.05, 0)
	end,
	-- ...its legs dead straight, as Roblox's own are.
	stiff = function(b)
		for _, name in ipairs(M.PARTS) do b[name].Transform = CFrame.new() end
	end,
	walk = function(b, t) gait(b, t, 8, 0.55, 0.12, 0.35, 0.05) end,
	run = function(b, t) gait(b, t, 20, 0.36, 0.22, 0.8, 0.16) end,
}
-- ...and the engine's, on the R6 ones.
local R6 = {
	stand = function() end,
	step = function(a, t)
		T.set(a["Left Leg"], rot(X, 35 * math.sin(t * 8)))
		T.set(a["Right Leg"], rot(X, -35 * math.sin(t * 8)))
	end,
	crouch = function(a)
		a.Torso.Transform = a.Torso.C0.Rotation:Inverse() * CFrame.new(0, -1.1, 0) * a.Torso.C0.Rotation
		for _, side in ipairs({ "Left", "Right" }) do T.set(a[side .. " Leg"], rot(X, 8), vec(0, 1.1, 0)) end
	end,
}

--=====================================================================
-- A BODY WALKED OVER IT, in the order the engine does it: posed for where it was last
-- drawn, then put where it is now, and that is the frame that is seen.
--=====================================================================
-- o: ground, anim (own) or r6, speed, x, z, yaw, seconds, off (no foot IK), stands(t),
-- lift(t) (the ground and all on it that much higher), air(t) (the body off it),
-- jumps(t, x, z) -> x, z (put somewhere else),
-- each(frame), from (seconds; `each` from then on), last (only the last one)
local function walk(o)
	local rig, a, b, _, sizes = T.bodies()
	local lift = { y = 0 }
	local cast, f = caster(o.ground, lift), Footing.New()
	local x, z, t = o.x or 0, o.z or 0, 0
	local spin = rot(Y, o.yaw or 0)
	local up = o.lean and rot(X, -o.lean) or CFrame.new()
	local at, ground = nil, nil
	ground = {
		up = up:Inverse() * Y,
		under = function(side, sole)
			local on = at * sole
			local lift, nx, ny, nz, planted = Footing.Foot(f, side, on.X, on.Y, on.Z, DT, cast)
			local tilt = nil
			if nx then
				local axis = at.Rotation:Inverse() * vec(nz, 0, -nx)
				tilt = CFrame.fromAxisAngle(axis.Unit, math.acos(math.min(1, ny)))
			end
			return lift, tilt, planted
		end,
		reach = function(_, planted, short) Footing.Reach(f, planted, short) end,
	}
	ground.up = (spin * up):Inverse() * Y
	local opts = { own = o.anim and { legs = o.share or 1, waist = 1, arms = 1 } or nil }
	local frames = math.ceil((o.seconds or 2) / DT)
	for i = 1, frames do
		t = i * DT
		local posed = nil
		if at then
			if o.anim then ANIMS[o.anim](b, t) end
			if o.r6 then R6[o.r6](a, t) end
			local soles = nil
			opts.ground = (not o.off and f.floor and f.k > 0) and ground or nil
			M.Pose(rig, opts)
			if opts.ground then Footing.Rest(f) end
		end
		local go = spin * vec(0, 0, -(o.speed or 0) * DT)
		x, z = x + go.X, z + go.Z
		if o.jumps then x, z = o.jumps(t, x, z) end
		lift.y = o.lift and o.lift(t) or 0
		local floor = boxOn(o.ground, x, z) + lift.y + (o.air and o.air(t) or 0)
		local stands = not o.stands or o.stands(t)
		local low = o.off and 0 or Footing.Body(f, floor, x, z, stands, DT, cast)
		at = CFrame.new(x, floor + 3 - low, z) * spin * up
		if i > 1 and o.each and (not o.last or i == frames) and t >= (o.from or 0) then
			local _, on = T.look(a, b)
			local out = { t = t, i = i, x = x, z = z, floor = floor, low = low, at = at, joints = b, on = on, sizes = sizes, f = f, sole = {}, knee = {} }
			for _, side in ipairs({ "Left", "Right" }) do
				local s = at * (on[side .. "Foot"] * vec(0, -sizes[side .. "Foot"].Y / 2, 0))
				out.sole[side] = s
				out.knee[side] = at * (on[side .. "LowerLeg"] * rig.j15[side .. "LowerLeg"].C1.Position)
				out[side] = s.Y - lift.y - (o.ground(s.X, s.Z))
			end
			o.each(out)
		end
	end
	return f, rig
end

if dumping then
	return { T = T, walk = walk, flat = flat, slope = slope, stairs = stairs, block = block, ledge = ledge, Footing = Footing }
end

--=====================================================================
-- LEVEL GROUND: NOTHING, to the last digit
--=====================================================================
local NUMBERS = { "RightVector", "UpVector", "b", "Position" }
local function copy(joints)
	local out = {}
	for _, name in ipairs(M.PARTS) do
		local c = joints[name].Transform
		for _, k in ipairs(NUMBERS) do
			local v = c[k]
			if v then table.insert(out, v.X) table.insert(out, v.Y) table.insert(out, v.Z) end
		end
	end
	return out
end
local function same(what, o)
	local with, without = {}, {}
	o.each = function(s) check(s.low == 0, what .. ": the body is not lowered on level ground") table.insert(with, copy(s.joints)) end
	walk(o)
	o.off, o.each = true, function(s) table.insert(without, copy(s.joints)) end
	walk(o)
	local worst = 0
	for i, one in ipairs(with) do for k, v in ipairs(one) do worst = math.max(worst, math.abs(v - without[i][k])) end end
	check(#with == #without and #with > 100, what .. ": as many frames")
	check(worst == 0, ("%s: on level ground every joint is where the animation has it (off by %g)"):format(what, worst))
end
same("an avatar's idle", { ground = flat, anim = "idle" })
same("an avatar's straight idle", { ground = flat, anim = "stiff" })
same("an avatar's walk", { ground = flat, anim = "walk", speed = 8 })
same("an avatar's run", { ground = flat, anim = "run", speed = 20 })
same("an avatar's run, turned and leaning", { ground = flat, anim = "run", speed = 20, yaw = 70, lean = 6 })
same("half the avatar's", { ground = flat, anim = "walk", r6 = "step", share = 0.5, speed = 8 })
same("the engine's stand", { ground = flat, r6 = "stand" })
same("the engine's step", { ground = flat, r6 = "step", speed = 10 })
same("the engine's crouch", { ground = flat, r6 = "crouch" })

--=====================================================================
-- STANDING ON A SLOPE: both feet on it, flat on it, and without it they were not
--=====================================================================
for _, deg in ipairs({ 12, 25, 40 }) do
	for _, across in ipairs({ false, true }) do
		for _, yaw in ipairs({ 0, 35, 180 }) do
			for _, anim in ipairs({ "idle", "stiff" }) do
				local ground = slope(deg, across)
				local last, before = nil, nil
				walk({ ground = ground, anim = anim, yaw = yaw, seconds = 1.2, last = true, each = function(s) last = s end })
				local on = last
				walk({ ground = ground, anim = anim, yaw = yaw, off = true, seconds = 0.05, each = function(s) before = s end })
				local what = ("%s, %d degrees%s, facing %d"):format(anim, deg, across and " across" or "", yaw)
				for _, side in ipairs({ "Left", "Right" }) do
					check(math.abs(on[side]) < 0.12, ("%s: %s foot on the ground (%.2f off; before %.2f)"):format(what, side, on[side], before[side]))
					local up = (on.at * on.on[side .. "Foot"]).UpVector
					local _, nx, ny, nz = ground(0, 0)
					check(math.deg(math.acos(math.min(1, up:Dot(vec(nx, ny, nz))))) < 12, what .. ": and flat on it")
				end
				check(on.low > 0 and on.low < 1.46, ("%s: lowered by %.2f"):format(what, on.low))
			end
		end
	end
end

--=====================================================================
-- WALKING AND RUNNING ON ONE: a planted foot stays with the ground, the body does not bob
--=====================================================================
for _, anim in ipairs({ "walk", "run" }) do
	local level = {}
	walk({ ground = flat, anim = anim, speed = anim == "run" and 20 or 8, from = 0.6, seconds = 1.6, each = function(s) level[s.i] = { s.Left, s.Right } end })
	for _, deg in ipairs({ 15, 30 }) do
		for _, yaw in ipairs({ 0, 180, 90 }) do
			local ground = slope(deg)
			local sum, count, low, high, jerk, was = 0, 0, 9, 0, 0, nil
			local worst, off = 0, 0
			walk({ ground = ground, anim = anim, speed = anim == "run" and 20 or 8, yaw = yaw, from = 0.6, seconds = 1.6, each = function(s)
				for k, side in ipairs({ "Left", "Right" }) do
					-- (How far over the ground it is here, next to how far on the flat.)
					local d = math.abs(s[side] - level[s.i][k])
					if level[s.i][k] < 0.1 then worst = math.max(worst, d) sum, count = sum + d, count + 1 end
				end
				low, high = math.min(low, s.low), math.max(high, s.low)
				if was then jerk = math.max(jerk, math.abs(s.low - was)) end
				was = s.low
			end })
			walk({ ground = ground, anim = anim, speed = anim == "run" and 20 or 8, yaw = yaw, from = 0.6, seconds = 1.6, off = true, each = function(s)
				for k, side in ipairs({ "Left", "Right" }) do if level[s.i][k] < 0.1 then off = math.max(off, math.abs(s[side] - level[s.i][k])) end end
			end })
			local what = ("%s on %d degrees, facing %d"):format(anim, deg, yaw)
			check(sum / count < 0.1, ("%s: a planted foot is %.2f off the ground (worst %.2f; before %.2f)"):format(what, sum / count, worst, off))
			check(worst < off * 0.75, ("%s: never as far as it was (%.2f, was %.2f)"):format(what, worst, off))
			check(high - low < 0.3 and jerk < 0.03, ("%s: the body goes along it evenly (%.2f up and down, %.3f a frame)"):format(what, high - low, jerk))
		end
	end
end

--=====================================================================
-- STAIRS, UP AND DOWN: smoothly, never sunk into them, the feet on the steps
--=====================================================================
local function rides(o, what)
	local was, wasBox, jump, boxJump, sunk, knee, feet, count, kneeWas = nil, nil, 0, 0, 0, 0, 0, 0, {}
	o.each = function(s)
		local h = s.floor - s.low
		if was then jump, boxJump = math.max(jump, math.abs(h - was)), math.max(boxJump, math.abs(s.floor - wasBox)) end
		was, wasBox = h, s.floor
		for _, side in ipairs({ "Left", "Right" }) do
			sunk = math.min(sunk, s[side])
			if s.sole[side].Y - h < 0.1 then feet, count = feet + math.abs(s[side]), count + 1 end
			if kneeWas[side] then knee = math.max(knee, (s.knee[side] - kneeWas[side]).Magnitude) end
			kneeWas[side] = s.knee[side]
		end
	end
	walk(o)
	return jump, boxJump, sunk, feet / math.max(count, 1), knee
end
for _, st in ipairs({ { 0.5, 1 }, { 0.75, 1.2 }, { 1, 1.5 } }) do
	for _, way in ipairs({ "up", "down" }) do
		for _, gait in ipairs({ { "walk", 8 }, { "run", 20 } }) do
			local up = way == "up"
			local long = 12 * st[2] + 8
			local o = { ground = stairs(st[1], st[2]), anim = gait[1], speed = gait[2], z = up and 0 or -long, yaw = up and 0 or 180, seconds = long / gait[2] }
			local jump, box, sunk, feet, knee = rides(o)
			local what = ("%s %s stairs of %.2f"):format(gait[1], way, st[1])
			if os.getenv("SHOW") then print(what, ("body %.2f a frame (its box %.2f), deepest foot %.2f, planted %.2f off, knee %.2f a frame"):format(jump, box, sunk, feet, knee)) end
			o.off = true
			local _, _, sunkOff, feetOff, kneeOff = rides(o)
			if os.getenv("SHOW") then print("", ("without: deepest %.2f, planted %.2f off, knee %.2f"):format(sunkOff, feetOff, kneeOff)) end
			check(jump < box * 0.5, ("%s: the body rises evenly, %.2f a frame (its box jumps %.2f)"):format(what, jump, box))
			check(feet < 0.35 and feet < feetOff, ("%s: a planted foot is %.2f off a step (it was %.2f)"):format(what, feet, feetOff))
			check(sunk > math.min(sunkOff, -0.2) - 0.36, ("%s: no foot goes deeper into a step than it did (%.2f, was %.2f)"):format(what, sunk, sunkOff))
			check(knee < kneeOff * 1.15, ("%s: no knee jumps (%.2f a frame, was %.2f)"):format(what, knee, kneeOff))
		end
	end
end

--=====================================================================
-- UNEVEN GROUND, STANDING
--=====================================================================
for _, high in ipairs({ 0.4, 0.8, 1 }) do
	for _, anim in ipairs({ "idle", "stiff" }) do
		local last = nil
		walk({ ground = block(high), anim = anim, seconds = 1.2, last = true, each = function(s) last = s end })
		check(math.abs(last.Left) < 0.12 and math.abs(last.Right) < 0.12, ("%s, one foot on something %.1f high: both on what is under them (%.2f, %.2f off)"):format(anim, high, last.Left, last.Right))
	end
end
-- On the edge of a drop, its middle past it: not sunk down beside it, the feet not either.
for _, deep in ipairs({ 1.2, 3, 40 }) do
	local lowest, deepest = 0, 9
	walk({ ground = ledge(0, deep), anim = "idle", z = -0.8, seconds = 1.2, each = function(s)
		lowest = math.max(lowest, s.low)
		for _, side in ipairs({ "Left", "Right" }) do deepest = math.min(deepest, s.sole[side].Y) end
	end })
	check(lowest < 0.05, ("on the edge of a drop of %.1f: it stands on the edge (%.2f lower)"):format(deep, lowest))
	check(deepest > -0.6, ("on the edge of a drop of %.1f: no leg reaches down it (%.2f)"):format(deep, deepest))
end

--=====================================================================
-- OFF THE GROUND AND BACK; CARRIED; PUT SOMEWHERE ELSE
--=====================================================================
do
	local jerk, was, inAir, down = 0, nil, 9, nil
	walk({ ground = slope(30), anim = "stiff", seconds = 2.4,
		stands = function(t) return t < 1 or t > 1.6 end,
		air = function(t) local u = (t - 1) / 0.6 return u > 0 and u < 1 and 4 * 4 * u * (1 - u) or 0 end,
		each = function(s)
			if was then jerk = math.max(jerk, math.abs(s.low - was)) end
			was = s.low
			if s.t > 1.4 and s.t < 1.6 then inAir = math.min(inAir, s.low) end
			down = s
		end })
	check(inAir < 0.01, ("a jump on a slope: in the air it is where it is (%.3f lower)"):format(inAir))
	check(jerk < 0.2, ("a jump on a slope: up and down without a jerk (%.2f a frame)"):format(jerk))
	check(math.abs(down.Left) < 0.12 and math.abs(down.Right) < 0.12, "a jump on a slope: and its feet are on it again")
end
for _, way in ipairs({ 1, -1 }) do
	local still, worst, most, off = nil, 0, 0, 0
	walk({ ground = slope(25), anim = "stiff", seconds = 1.2, last = true, each = function(s) still = s.low end })
	walk({ ground = slope(25), anim = "stiff", seconds = 2.4, from = 1.1, lift = function(t) return way * math.max(0, t - 1.1) * 25 end, each = function(s)
		worst = math.max(worst, math.abs(s.low - still))
		off = math.max(off, math.abs(s.Left), math.abs(s.Right))
	end })
	walk({ ground = flat, anim = "stiff", seconds = 1.6, lift = function(t) return way * t * 25 end, each = function(s) most = math.max(most, math.abs(s.low)) end })
	local what = way > 0 and "carried up" or "carried down"
	check(worst < 0.05 and off < 0.25, ("%s by a lift: it stands as it stood (%.2f of a difference, feet %.2f off)"):format(what, worst, off))
	check(most == 0, ("%s by a level lift: nothing (%.3f)"):format(what, most))
end
-- From a slope on to level ground: nothing of it stays.
do
	local last = nil
	local ground = function(x, z) if z > -6 then return math.min(-z, 6) * math.tan(math.rad(30)) - 6 * math.tan(math.rad(30)), 0, math.cos(math.rad(30)), math.sin(math.rad(30)) end return flat() end
	for _, anim in ipairs({ "stiff", "idle" }) do
		walk({ ground = ground, anim = anim, speed = 0, seconds = 4, last = true, jumps = function(t, x) return x, t < 1.5 and -3 or -7.5 end, each = function(s) last = s end })
		check(last.low == 0, ("%s, off a slope on to level ground: not a trace of it stays (%.4f)"):format(anim, last.low))
	end
end
do
	local worst, sane, last = 0, true, nil
	local ground = function(x, z) if x < 50 then return flat() end return slope(30)(x, z) end
	walk({ ground = ground, anim = "walk", speed = 8, seconds = 2.4, jumps = function(t, x, z) if t > 1 and x < 50 then return 100, 40 end return x, z end, each = function(s)
		for _, side in ipairs({ "Left", "Right" }) do
			local p = s.sole[side]
			if not (p.X == p.X and p.Y == p.Y and p.Z == p.Z) then sane = false end
		end
		if s.t > 2 then worst = math.max(worst, math.min(math.abs(s.Left), math.abs(s.Right))) end
		last = s
	end })
	check(sane and last.x > 50, "put somewhere else: every number is one")
	check(worst < 0.3, ("put somewhere else: at home there at once (%.2f)"):format(worst))
end
-- The world stopped (host_timescale 0), one long frame, no ground at all.
do
	local f, cast = Footing.New(), caster(slope(30), { y = 0 })
	local sane = true
	for i, dt in ipairs({ 1 / 60, 0, 0, 0.5, 1 / 60, 3, 0, 1 / 60 }) do
		local low = Footing.Body(f, 0.6, 0, -i * 0.1, true, dt, i == 5 and function() end or cast)
		local up, nx, ny, _, planted = Footing.Foot(f, "Left", -0.5, 0.6 - low, -i * 0.1, dt, i == 6 and function() end or cast)
		for _, v in ipairs({ low, up, planted, nx or 0, ny or 1 }) do if v ~= v or math.abs(v) > 3 then sane = false end end
	end
	check(sane, "stopped, a long frame, no ground: still sane")
end

print(("footing: %d checks, %d failed"):format(n, bad))
if bad > 0 then os.exit(1) end
