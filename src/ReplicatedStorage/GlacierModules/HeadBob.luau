-- ModuleScript: ReplicatedStorage/GlacierModules/HeadBob
-- HOW A HEAD, AND WHAT IS IN THE HANDS, GO AS SOMEBODY WALKS AND RUNS: the sums of
-- Player/ViewBob's modern style. Plain Lua (tools/test_headbob.lua runs it).
--
--   * IN STEP WITH THE FEET THEMSELVES, not only as quick: `swing`, how far the right
--     foot is ahead of the left on the body you have, is followed (a foot comes down as
--     it is furthest ahead). With none to follow, a pace by how fast you go.
--   * UP AND DOWN ONCE A STEP. Walking, the head is lowest just after a foot comes down,
--     with the legs apart, and highest as one passes the other; running it sinks onto
--     the leg, is thrown off it, and sails. SIDE TO SIDE ONCE IN TWO, over whichever leg
--     is stood on, further walking than running.
--   * THE EYES STAY ON WHAT THEY LOOK AT: as the head rises it tips down a hair, and as
--     it goes right it turns left. So what is AHEAD studs off keeps still on the screen,
--     and the crosshair with it, while what is near goes by it.
--   * NO TWO STEPS ALIKE: each a little higher or lower, wider or narrower than the last.
--   * WEIGHT: setting off leaves the head behind for a moment, and stopping carries it on.
--   * WHAT IS IN THE HANDS swings as in the first Modern Warfare: a wide, flat figure
--     eight lying on its side, out over each leg in turn and down twice on the way. It is
--     LOOSE: held on soft springs, each turn of it slower to come than the last (the hands
--     first, then where it points, then how it leans), so it trails, and swings past; it
--     drops as a foot lands, and is left behind as you set off, stop or change your mind.
--     And moving it is CARRIED lower and closer in (`carry`, 0 to 1, by how fast you go),
--     up again where you stop.
--   * AIMED it does none of that, or the sights would be off what you shoot at. What is
--     left (`aim`) is a breath of it, turned about the eye.
--   * BREATH: in quicker than out, then a rest. Sprinting makes it quick and deep, and it
--     takes a while to come back.
--
-- Studs and degrees. A stud is about 35 cm on a body this size: a head goes up and down
-- by 4 cm at a walk and 8 at a run, of which neck and eyes take some: about half of it
-- is here.

local HeadBob = {}

local AHEAD = 26                       -- studs off: what the eyes stay on
local WALK, RUN = 0.45, 0.85           -- of the run speed: a walk up to the one, a run from the other
local RISE = { 0.055, 0.052, 0.012 }   -- the head up and down, each way: at a walk, at a run, and more sprinting
local SIDE = { 0.045, 0.019 }          -- and side to side
local ROLL = { 0.30, 0.42 }            -- and over, degrees
local SURGE = 0.014                    -- held up by each foot as it lands
local SINK = 0.025                     -- knees bent: lower, moving
local HASTE, ELSEWHERE = 160, 60       -- studs a second, a second: as fast as a body gets going; at once, it was put there
local LOCK = 0.35                      -- studs the feet part at least to be followed
local TURN = math.pi * 2

local sin, cos, pi, max, min, abs = math.sin, math.cos, math.pi, math.max, math.min, math.abs
local function clamp(v, a, b) return v < a and a or (v > b and b or v) end
local function mix(a, b, t) return a + (b - a) * t end
local function smooth(t) t = clamp(t, 0, 1) return t * t * (3 - 2 * t) end
local function ease(from, to, rate, dt) return from + (to - from) * (1 - math.exp(-rate * dt)) end
local function wrap(a) return (a + pi) % TURN - pi end

-- Something different for every step, -1 to 1, and the same every time it is asked.
local function odd(n, salt)
	local v = sin(n * 12.9898 + salt * 78.233) * 43758.5453
	return (v - math.floor(v)) * 2 - 1
end

local function spring() return { x = 0, v = 0 } end
local function go(s, to, dt, freq, damp)
	local w = TURN * freq
	local steps = clamp(math.ceil(dt * 240), 1, 24)
	local h = dt / steps
	for _ = 1, steps do
		s.v = s.v + ((to - s.x) * w * w - 2 * damp * w * s.v) * h
		s.x = s.x + s.v * h
	end
	return s.x
end

function HeadBob.New()
	return {
		phase = 0, pace = 0,             -- where in two steps (0: the right foot down, pi: the left), radians a second
		legs = 0,                        -- the same of the legs themselves, where another pace is asked for
		carry = 0, move = 0, gait = 0, sprint = 0,  -- how much of it there is; 0 a walk, 1 a run; 0 to 1
		step = 0, high = 1, wide = 1,    -- which step, and how it differs
		winded = 0, breath = 0, idle = 0,
		jolt = spring(), back = spring(), aside = spring(),
		gx = spring(), gy = spring(), gz = spring(), pitch = spring(), yaw = spring(), roll = spring(),
		vx = 0, vz = 0,
	}
end

-- WHERE THE STEP IS. `swing` nil: nothing to follow.
local function follow(s, dt, swing, usual, rate)
	local pace = s.pace
	if swing and s.swing and dt > 0 then
		s.parting = ease(s.parting or 0, (swing - s.swing) / dt, 45, dt)
		local w = max(pace, 2)
		if (swing * swing + (s.parting / w) ^ 2) > LOCK * LOCK then
			local off = wrap(math.atan2(-s.parting / w, swing) - s.legs)
			pace = clamp(pace + off * 24 * dt, TURN * 0.3, TURN * 3)
			s.legs = s.legs + off * min(7 * dt, 1)
		else
			pace = ease(pace, usual, 5, dt)
		end
	else
		s.parting = 0
		pace = ease(pace, usual, 5, dt)
	end
	s.swing = swing
	s.pace = pace
	s.legs = s.legs + pace * dt
	s.phase = rate == 1 and s.legs or s.phase + pace * rate * dt
end

-- How high the head is in a step, `u` 0 to 1 from one foot down to the other.
local function height(u, gait)
	local walk = -cos(TURN * (u - 0.06))
	local a = TURN * (u - 0.2)
	return mix(walk, -(cos(a) + 0.18 * cos(2 * a)), gait)      -- (a run: a sharp dip, and a long way through the air)
end

-- The hands down and up, twice in two steps: sharper at the bottom than over the top.
local function bounce(a) return 0.14 * cos(4 * a) - sin(2 * a) end

-- In (0 to 1) quicker than out, and then nothing for a moment.
local function lungs(u)
	if u < 0.38 then return smooth(u / 0.38) end
	return 1 - smooth((u - 0.38) / 0.47)
end

-- ONE FRAME. `see`:
--   speed, run, sprintSpeed   studs a second: now, and what those are here
--   steps                     on your feet, so that there are steps at all
--   little                    less of it, 0 to 1 (crouched, swimming)
--   low                       crouched: more side to side
--   sprinting, swing, rate (times the legs' own pace), vx, vz (the world's, so it does not
--   matter that you look round), yaw (radians), breathe (times)
-- Gives three lots, the same tables every time: the head's x, y, z, pitch, yaw, roll; what
-- is in the hands, over and above the head: the same (turned about where it is held), and
-- carry (0 to 1); and aimed: pitch, yaw and roll about the eye.
local head, hands, aim = {}, {}, {}
function HeadBob.Step(s, dt, see)
	local run = max(see.run, 0.1)
	local sprint = max(see.sprintSpeed, run + 0.01)
	local share = min(see.speed / run, sprint / run)

	local want = (see.steps and share or 0) * (see.little or 1)
	if not see.steps and see.adrift then want = share * see.adrift end       -- (swimming: it rocks)
	s.move = ease(s.move, want, want > s.move and 7 or 5, dt)
	if s.move < 0.0005 and want == 0 then s.move = 0 end
	s.gait = ease(s.gait, see.low and 0 or smooth((share - WALK) / (RUN - WALK)), 6, dt)
	s.sprint = ease(s.sprint, see.sprinting and clamp((see.speed - run) / (sprint - run), 0, 1) or 0, 6, dt)

	-- A pace by speed: 1.3 times two steps a second walking, 1.65 running, hardly more sprinting.
	local usual = (see.speed > 0.5 and (see.steps or see.adrift)) and TURN * (0.85 + 0.8 * min(share, 1) + 0.15 * s.sprint) or 0
	follow(s, dt, see.steps and see.speed > 0.5 and see.swing or nil, usual, see.rate or 1)

	-- A FOOT DOWN.
	local step = math.floor(s.phase / pi + 1e-6)
	local m, gait = s.move, s.gait
	local strength = m ^ 1.1 * (1 + 0.25 * s.sprint)
	if step < s.step - 1 then s.step = step end
	if step > s.step then
		s.step = step
		s.toHigh, s.toWide = 1 + 0.13 * odd(step, 1), 1 + 0.22 * odd(step, 2)
		if see.steps and m > 0.08 then
			local hard, side = strength * mix(0.45, 1, gait) * (1 + 0.2 * odd(step, 3)), step % 2 == 0 and 1 or -1
			s.jolt.v = s.jolt.v - 0.42 * hard * gait
			s.gy.v = s.gy.v - 0.34 * hard
			s.pitch.v = s.pitch.v - 13 * hard
			s.roll.v = s.roll.v - 10 * hard * side
		end
	end
	s.high, s.wide = ease(s.high, s.toHigh or 1, 9, dt), ease(s.wide, s.toWide or 1, 9, dt)

	local u = (s.phase / pi) % 1
	local over = cos(s.phase - pi * mix(0.5, 0.3, gait))        -- 1: over the right leg; -1: the left
	s.idle = s.idle + dt
	local drift = sin(s.idle * 1.9) * 0.6 + sin(s.idle * 3.1 + 1) * 0.4      -- (and never quite true)

	-- SETTING OFF AND STOPPING.
	-- (All at once, as the engine has it, it would be a blow: the body takes HASTE to it.)
	local dx, dz = see.vx - s.vx, see.vz - s.vz
	local change = math.sqrt(dx * dx + dz * dz)
	if not see.steps or change > ELSEWHERE then
		s.vx, s.vz, dx, dz = see.vx, see.vz, 0, 0
	else
		if change > HASTE * dt then dx, dz = dx * HASTE * dt / change, dz * HASTE * dt / change end
		s.vx, s.vz = s.vx + dx, s.vz + dz
	end
	local c, n = cos(see.yaw), sin(see.yaw)
	local right, behind = dx * c - dz * n, dx * n + dz * c
	s.back.v = s.back.v - behind * 0.085
	s.aside.v = s.aside.v - right * 0.045
	-- (The gun more than the head: it is only held.)
	s.gz.v, s.pitch.v = s.gz.v - behind * 0.07, s.pitch.v + behind * 1.1
	s.gx.v, s.yaw.v, s.roll.v = s.gx.v - right * 0.06, s.yaw.v + right * 1.5, s.roll.v + right * 1.7
	local back = clamp(go(s.back, 0, dt, 2.3, 0.55), -0.09, 0.09)
	local aside = clamp(go(s.aside, 0, dt, 2.3, 0.55), -0.05, 0.05)

	-- BREATH.
	local work = (see.sprinting and m > 0.5) and 1 or 0.3 * min(m, 1)
	s.winded = ease(s.winded, work, work > s.winded and 1 / 7 or 1 / 10, dt)
	s.breath = (s.breath + dt * (0.25 + 0.33 * s.winded)) % 1
	local still = max(1 - m * 1.5, 0) * (see.breathe or 1)
	local air = (lungs(s.breath) - 0.42) * still

	-- THE HEAD.
	-- (A slow walk's is not so much less than a quick one's.)
	local much = min(m, 1.1) ^ 0.6
	local rise = (mix(RISE[1], RISE[2], gait) + RISE[3] * s.sprint) * much * s.high
	local side = mix(SIDE[1], SIDE[2], gait) * much * s.wide * (see.low and 1.4 or 1)
	local y = height(u, gait) * rise
	local x = over * side + drift * 0.005 * m
	head.y = y - SINK * min(m, 1) + go(s.jolt, 0, dt, 11, 0.4) + air * 0.022 * (1 + 1.6 * s.winded) - 0.25 * (abs(back) + abs(aside))
	head.x = x + aside
	head.z = back + SURGE * gait * m * sin(TURN * (u - 0.1))
	head.pitch = -math.deg(math.atan2(y, AHEAD))
	head.yaw = math.deg(math.atan2(x, AHEAD))
	head.roll = -over * mix(ROLL[1], ROLL[2], gait) * much * s.wide - drift * 0.08 * m

	-- THE HANDS: late after the body, on springs (which the 0.2 makes up for, in part).
	local a = s.phase + pi * mix(0, 0.2, gait)
	local sway = sin(a)
	strength = strength * (1 - 0.2 * s.sprint)
	s.carry = ease(s.carry, clamp((see.speed - 2) / (run - 2), 0, 1), 7, dt)
	hands.carry = s.carry * (1 - s.sprint)
	hands.x = go(s.gx, sway * 0.088 * strength * s.wide, dt, 3.6, 0.5)
	hands.y = go(s.gy, bounce(a) * 0.040 * strength * s.high, dt, 4.2, 0.5) + air * 0.022 * (1 + 1.4 * s.winded)
	hands.z = go(s.gz, -cos(2 * a) * 0.018 * strength, dt, 3.2, 0.45)
	hands.pitch = go(s.pitch, bounce(a - 0.3) * 1.1 * strength, dt, 3.4, 0.45) + air * 0.8 * (1 + 1.2 * s.winded)
	hands.yaw = go(s.yaw, -sin(a - 0.45) * 1.9 * strength * s.wide, dt, 2.9, 0.45) + sin(s.idle * 0.9 + 2) * 0.12 * still
	hands.roll = go(s.roll, sin(a - 0.8) * 2.1 * strength * s.wide, dt, 2.5, 0.42) + (sin(s.idle * 0.8) * 0.2 + drift * 0.1) * still

	-- AIMED: under a sixth of a degree off, running; a lean about the sights may be more.
	aim.pitch, aim.yaw = hands.pitch * 0.05, hands.yaw * 0.04
	aim.roll = hands.roll * 0.25
	return head, hands, aim
end

return HeadBob
