-- ModuleScript: ReplicatedStorage/GlacierModules/Footing
--
-- HOW AN R15 BODY STANDS ON GROUND THAT IS NOT LEVEL (avi_footik, docs/R15.md): how far
-- the whole body comes down, how far each foot goes up or down from where its animation
-- has it, and which way the foot tilts. On level ground all of that is nothing at all.
--
-- What a player moves as is a box, and on a slope a box rests on its upper edge: a body
-- stood on the box's bottom has air under both feet. So:
--
--   THE BODY   comes down to the ground under its middle (MOST studs at most), and a little
--              more where its lower foot would not reach (MORE).
--   EACH FOOT  goes up or down by how far the ground under IT is from there, and lies as
--              that ground lies. One that has nothing under it, or something too high to
--              step on, stays as the animation has it.
--
-- SMOOTH OVER STAIRS, EXACT ON SLOPES. A step is a jump in the ground, and is taken over
-- a moment and a stride, begun a little before it is come to; along a slope the ground
-- under a foot changes as fast as it runs, and nothing lags behind it. A lift that carries
-- you is no step.
--
--   local f = Footing.New()
--   low = Footing.Body(f, floor, x, z, stands, dt, cast)
--       floor    the height of the bottom of its box
--       stands   whether its feet are on the ground at all (a jump: they are not)
--       cast     cast(x, y, z, down) -> the height of the ground, which way it faces
--                (three numbers), and what it is a part of and how high that is (a lift
--                is known by it); nil: none
--       low      studs the body is to be drawn lower than its box says
--   up, nx, ny, nz, planted = Footing.Foot(f, "Left", x, y, z, dt, cast)
--       x, y, z  where the animation has the sole, in the world
--       up       studs it is to be moved (down: less than 0)
--       n        the way its sole should face, or nil: as it is
--       planted  1 on the ground .. 0 well up in a stride
--   Footing.Reach(f, planted, short)   the leg would need the body `short` studs lower
--
-- Numbers only, no Roblox: tools/test_footing.lua runs it.

local Footing = {}

Footing.MOST = 1.1           -- studs a body comes down: a box on a 45 degree slope is 1 over its middle, one on the next stair as much as that is high
-- The animations a body has its feet on the ground in.
Footing.STANDS = { Idle = true, Walk = true, Sprint = true, CrouchIdle = true, CrouchWalk = true, IdleConfused = true }
Footing.STAIR = 1.7          -- ...and further than this is no stair, but something it walks off
Footing.MORE = 0.45          -- ...and further for a leg that is too short
Footing.UP = 1.65           -- a foot is put on something this much higher at most: what a body can step on
Footing.DEEP = 0.55          -- ...and reaches down this far; from there it gives up, by GONE altogether
Footing.GONE = 1
Footing.STEEP = math.cos(math.rad(50))      -- ground steeper than this is a wall
Footing.OVER = 0.15          -- studs over the highest place a foot is put that a cast starts

local SOFT, FIRM = 0.045, 0.15     -- less than SOFT is level ground (the box floats a little); all of it from FIRM
local STANDS = 14            -- how quickly it starts and stops, a second
local APART = 0.5            -- studs a foot is out from the middle
local STEP, STRIDE = 12, 2.2 -- a step in the ground is got over at this rate, a second and a stud gone
local QUICK, QUICKLY = 26, 3 -- ...and by a foot, which has to be over it sooner
local LIMIT = 0.95           -- ...and never further behind it than this
local AHEAD, FURTHEST = 0.1, 0.8      -- a body looks where it will be in so many seconds, at most so far
local TOE, TOES, REACHES = 0.07, 0.45, 0.9      -- a foot in the air as well, and never less than its toes
local LEG = 4                -- how quickly the body comes down for a short leg: not with every step
local TILT = 16              -- how quickly a foot turns to lie on the ground
local CLEARS = 0.25          -- studs a foot coming forward passes over the ground, at least
local LOW, HIGH = 0.12, 0.55 -- a sole this far over the floor is still planted; this far, not at all

local function clamp(x, a, b) return math.max(a, math.min(b, x)) end

-- 0 for next to nothing, and all of it from FIRM on, with no jump between.
local function settle(x)
	local a = math.abs(x)
	if a <= SOFT then return 0 end
	if a >= FIRM then return x end
	return x * (a - SOFT) / (FIRM - SOFT)
end
Footing.Settle = settle

function Footing.New()
	return { k = 0, low = 0, held = 0, more = 0, wants = 0, middle = {}, Left = {}, Right = {} }
end

local function forget(f)
	for _, name in ipairs({ "middle", "Left", "Right" }) do
		local s = f[name]
		s.h, s.r, s.tx, s.ty, s.tz, s.wx = nil, 0, nil, nil, nil, nil
	end
	f.more, f.wants, f.floor = 0, 0, nil
end

-- How fast one that is at x, z now goes, and how far on to look: as far as it goes in
-- `soon` seconds, from `least` to `most`.
local function further(s, x, z, dt, soon, least, most)
	local vx, vz = 0, 0
	if s.wx and dt > 0 then vx, vz = (x - s.wx) / dt, (z - s.wz) / dt end
	s.wx, s.wz = x, z
	local speed = math.sqrt(vx * vx + vz * vz)
	if speed > 150 then return 0, 0, 0, 0 end          -- (put somewhere else)
	local long = clamp(speed * soon, least * math.min(speed / 3, 1), most)
	if speed < 1e-3 then return 0, 0, 0, 0 end
	return vx * long / speed, vz * long / speed, vx, vz
end

-- The ground at one place that moves about: `h` there now, facing n. What it is taken to
-- be, with a jump in it (a step, the edge of something) spread out.
local function follow(s, x, z, h, nx, ny, nz, part, high, dt, rate, stride)
	if s.h then
		local dx, dz = x - s.x, z - s.z
		local gone = math.sqrt(dx * dx + dz * dz)
		if gone > 8 then
			s.r, s.v = 0, 0                        -- (put somewhere else)
		else
			-- What the slope it was on makes of the way it went; the rest is a jump.
			local jump = h - (s.h - (s.nx * dx + s.nz * dz) / s.ny)
			-- (What it stood on has itself gone up or down: it is carried.)
			if part and part == s.part then jump = jump - (high - s.high) end
			-- (Neither set off nor stopped with a jerk: a spring that never swings past.)
			local by = rate * dt + stride * gone
			local r = clamp(s.r - jump, -LIMIT, LIMIT)
			local push, keeps = (s.v + r) * by, math.exp(-by)
			s.r, s.v = (r + push) * keeps, (s.v - push) * keeps
			if math.abs(s.r) < 0.003 and math.abs(s.v) < 0.003 then s.r, s.v = 0, 0 end
		end
	else
		s.r, s.v = 0, 0
	end
	s.x, s.z, s.h, s.nx, s.ny, s.nz, s.part, s.high = x, z, h, nx, ny, nz, part, high
	return h + s.r
end

--=====================================================================
-- THE BODY
--=====================================================================

-- What one with its box on `floor` stands on at x, z; `goes`: it is on its way.
local function stoodOn(floor, x, z, goes, cast)
	local top = 0.6
	local h, nx, ny, nz, part, high = cast(x, floor + top, z, top + Footing.STAIR + 0.1)
	if not h or ny < Footing.STEEP or h > floor + 0.5 then return floor, 0, 1, 0, nil end
	if floor - h > Footing.MOST then
		-- A slope, or going down stairs: as far as it may. A ledge it stands on the edge of:
		-- not at all.
		if ny > 0.985 and not (goes and floor - h <= Footing.STAIR) then return floor, 0, 1, 0, nil end
		h = floor - Footing.MOST
	end
	return h, nx, ny, nz, part, high
end

-- The same of one seen only now and then (the server, for what a round hits): about how
-- much lower it is drawn, from where it is alone. ax, az: which way its right arm points.
function Footing.Drop(floor, x, z, ax, az, cast)
	local h, nx, ny, nz = stoodOn(floor, x, z, false, cast)
	local across = math.abs(nx * ax + nz * az) / ny          -- (one leg has further to reach)
	return clamp(settle(floor - h), 0, Footing.MOST) + clamp(across * APART, 0, Footing.MORE)
end

function Footing.Body(f, floor, x, z, stands, dt, cast)
	f.k = f.k + ((stands and 1 or 0) - f.k) * (1 - math.exp(-STANDS * dt))
	if not stands then
		-- (Up again as it leaves the ground: by as much as it was down.)
		if f.k < 0.01 then f.k, f.low, f.held = 0, 0, 0 forget(f) end
		f.low = f.held * f.k
		return f.low
	end
	if f.k > 0.99 then f.k = 1 end
	local m = f.middle
	local lx, lz, vx, vz = further(m, x, z, dt, AHEAD, 0, FURTHEST)
	local h, nx, ny, nz, part, high = stoodOn(floor, x + lx, z + lz, math.abs(lx) + math.abs(lz) > 0.2, cast)
	f.shown = follow(m, x + lx, z + lz, h, nx, ny, nz, part, high, dt, STEP, STRIDE) + (nx * lx + nz * lz) / ny
	f.x, f.z, f.vx, f.vz = x, z, vx, vz
	f.floor = floor
	f.more = f.more + (f.wants - f.more) * (1 - math.exp(-LEG * dt))
	if f.wants == 0 and f.more < 0.004 then f.more = 0 end
	f.held = clamp(settle(floor - f.shown), 0, Footing.MOST + LIMIT / 2) + f.more
	f.low = f.held * f.k
	f.need = 0
	return f.low
end

--=====================================================================
-- A FOOT
--=====================================================================

function Footing.Foot(f, side, x, y, z, dt, cast)
	local m, s = f.middle, f[side]
	if not (f.floor and m.h) or f.k <= 0 then return 0, nil, nil, nil, 0 end
	local base = f.floor - f.low                 -- (the floor the body is drawn to stand on)
	local air = clamp((y - base - LOW) / (HIGH - LOW), 0, 1)
	local planted = 1 - air * air * (3 - 2 * air)

	-- Where the ground its middle is on would be here.
	-- (Where it will be when it is drawn: with the body, a frame on.)
	local lx, lz = further(s, x, z, dt, TOE, TOES, REACHES)
	local ox, oz, tx, tz = f.vx * dt, f.vz * dt, lx * air, lz * air
	x, z = x + ox + tx, z + oz + tz
	local along = clamp(-(m.nx * (x - f.x) + m.nz * (z - f.z)) / m.ny, -1.5, 1.5)
	local plain = f.shown + along
	local top = math.max(f.floor, f.shown) + Footing.UP + Footing.OVER
	local h, nx, ny, nz, part, high = cast(x, top, z, top - math.min(f.shown, plain) + Footing.GONE)
	local under = math.min(plain, f.shown)
	if tx * tx + tz * tz > 0.02 then
		-- (Still over the step it comes from: not down into that one.)
		local h2, x2, y2, z2, part2, high2 = cast(x - tx, top, z - tz, top - math.min(f.shown, plain) + Footing.GONE)
		if h2 and (not h or h2 > h) and y2 >= Footing.STEEP then
			h, nx, ny, nz, part, high = h2, x2, y2, z2, part2, high2
			x, z, tx, tz = x - tx, z - tz, 0, 0
		end
	end
	lx, lz = ox + tx, oz + tz
	if not h or ny < Footing.STEEP or h > f.shown + Footing.UP or h < under - Footing.GONE then
		h, nx, ny, nz, part = plain, m.nx, m.ny, m.nz, nil
	elseif h < under - Footing.DEEP then
		-- (Too low to stand on: it lets go of it, the lower the more.)
		local left = (h - (under - Footing.GONE)) / (Footing.GONE - Footing.DEEP)
		h, nx, ny, nz, part = under - Footing.DEEP * left, 0, 1, 0, nil
	end
	local shown = follow(s, x, z, h, nx, ny, nz, part, high, dt, QUICK, QUICKLY) + (nx * lx + nz * lz) / ny

	local up = settle(shown - base)
	-- (A foot in the air has to clear the ground, and need not go all the way up or down
	-- with it.)
	local free = up < 0 and up * 0.35 or math.min(math.max(up * 0.5, up + CLEARS - (y - base)), up)
	up = free + (up - free) * planted
	up = clamp(up, -1.3, 1.5) * f.k

	-- Lying as the ground does, as far as it is on it.
	local w = (1 - math.exp(-TILT * dt))
	if not s.tx then s.tx, s.ty, s.tz, w = nx, ny, nz, 1 end
	s.tx, s.ty, s.tz = s.tx + (nx - s.tx) * w, s.ty + (ny - s.ty) * w, s.tz + (nz - s.tz) * w
	local on = planted * f.k
	local tx, ty, tz = s.tx * on, 1 + (s.ty - 1) * on, s.tz * on
	local long = math.sqrt(tx * tx + ty * ty + tz * tz)
	tx, ty, tz = tx / long, ty / long, tz / long
	if ty > 0.9995 then return up, nil, nil, nil, planted end          -- (under two degrees: level)
	return up, tx, ty, tz, planted
end

-- How much lower the body would have to be for this leg to reach (less than 0: it has that
-- much to spare), with the body as low as it is now. Both feet said, then Rest.
function Footing.Reach(f, planted, short)
	f.need = math.max(f.need or 0, planted * (f.more + short))
end
function Footing.Rest(f)
	-- (What is next to nothing is nothing here too, or a trace of the last slope would stay
	-- on level ground: too little for a foot to be lifted by, and so for ever.)
	f.wants = settle(clamp(f.need or 0, 0, Footing.MORE))
end

return Footing
