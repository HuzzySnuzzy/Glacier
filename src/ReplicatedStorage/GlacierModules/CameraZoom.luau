-- ModuleScript: ReplicatedStorage/GlacierModules/CameraZoom
-- THE CAMERA ON A WHEEL: scroll out of your own eyes, over your shoulder, and up to
-- a view of the whole place; scroll back in and you are looking down the barrel again.
-- For any mode that turns it on (sv_camera_zoom; the Tycoon pack does). The camera
-- and the wheel go by it (Player/ZoomCam, Visuals, Input); this is what it does and
-- nothing of Roblox's, so tools/test_camerazoom.lua can try it.
--
--   * a notch is a share of how far out you are: fine up close, long far out; notches
--     that come quickly go further each
--   * it swings to where it is going on a spring, and the view opens as it flies out and
--     closes as it dives in (CameraZoom.Push: degrees)
--   * close, it is over the right shoulder, as the engine's third person is; further
--     out it slides behind you and rises, so what is ahead of you is not hidden by you
--   * in past NEAR it goes on through into your eyes: first person, without a cut
--   * scrolled out it is loose (Player/FreeLook): it goes round you while you go your own
--     way. Which way you are turned under it is CameraZoom.Facing
--
-- Plain Lua 5.1.

local CameraZoom = {}

local min, max, exp, floor = math.min, math.max, math.exp, math.floor

CameraZoom.NEAR = 4          -- studs: as close as it stays; in from there is first person
CameraZoom.REST = 10         -- the engine's own third person: where it is without this
CameraZoom.FAR = 45          -- as far out as it goes, unless sv_camera_zoom_max says
CameraZoom.STEP = 1.22       -- a notch out is this many times as far
CameraZoom.QUICK = 0.14      -- seconds: notches closer together than this pile up
CameraZoom.EYE = 0.7         -- nearer than this, going in: it is your eyes'
CameraZoom.LEVELS = { 0, 10, 20 }     -- Roblox's own, for a controller's right stick pressed in
CameraZoom.STOPS = { 0, 7, 16, 32 }   -- what a button steps through (a controller has no wheel)

local SPRING, DAMP = 13, 0.86     -- how briskly it goes there; under 1 it runs a touch past
local PUSH, MOST = 0.11, 7        -- degrees of view for each stud a second; the most

function CameraZoom.New()
	return { want = 0, shown = 0, speed = 0, last = CameraZoom.REST, run = 0, at = nil, push = 0 }
end

local function clamp(v, lo, hi) return max(lo, min(v, hi)) end

-- How far out it may go.
function CameraZoom.Most(limit)
	limit = tonumber(limit) or CameraZoom.FAR
	if limit ~= limit then limit = CameraZoom.FAR end
	return clamp(limit, CameraZoom.NEAR, 200)
end

-- Straight to a distance (0: your eyes).
function CameraZoom.To(z, distance, limit)
	distance = tonumber(distance) or 0
	if distance <= 0 then
		z.want = 0
		return
	end
	z.want = clamp(distance, CameraZoom.NEAR, CameraZoom.Most(limit))
	z.last = z.want
end

-- A NOTCH of the wheel: `out` true or false. `now` in seconds; `speed`: the player's
-- own (1); `much`: how much of a notch (a pinch gives parts of one).
function CameraZoom.Notch(z, out, now, speed, limit, much)
	local dir = out and 1 or -1
	if z.at and now - z.at < CameraZoom.QUICK and z.dir == dir then
		z.run = min(z.run + 0.35, 2)
	else
		z.run = 0
	end
	z.at, z.dir = now, dir
	local by = CameraZoom.STEP ^ (clamp(tonumber(speed) or 1, 0.1, 5) * (1 + z.run) * (much or 1))
	if out then
		z.want = z.want < CameraZoom.NEAR and CameraZoom.NEAR or min(z.want * by, CameraZoom.Most(limit))
	else
		-- (It stops at the shoulder first: one notch more, and in.)
		if z.want <= CameraZoom.NEAR + 1e-3 then
			z.want = 0
		else
			z.want = max(z.want / by, CameraZoom.NEAR)
		end
	end
	if z.want > 0 then z.last = z.want end
end

-- THE BUTTON: the next stop out, and from the furthest back into your eyes.
function CameraZoom.Next(z, limit)
	local most = CameraZoom.Most(limit)
	for _, stop in ipairs(CameraZoom.STOPS) do
		if stop > z.want + 0.5 and stop <= most then
			CameraZoom.To(z, stop, limit)
			return
		end
	end
	z.want = 0
end

-- THE RIGHT STICK PRESSED IN, round Roblox's own three levels the way its camera goes:
-- from your eyes to the furthest, then half way, then your eyes again; from anywhere
-- else, on from the nearest of them.
function CameraZoom.Cycle(z, limit)
	local eyes, middle, far = CameraZoom.LEVELS[1], CameraZoom.LEVELS[2], CameraZoom.LEVELS[3]
	if z.want > (middle + far) / 2 then
		CameraZoom.To(z, middle, limit)
	elseif z.want > (eyes + middle) / 2 then
		CameraZoom.To(z, eyes, limit)
	else
		CameraZoom.To(z, far, limit)
	end
end

-- One frame. True while the camera is outside you (third person).
function CameraZoom.Step(z, dt, limit)
	dt = clamp(tonumber(dt) or 0, 0, 0.1)
	if z.want > 0 then z.want = clamp(z.want, CameraZoom.NEAR, CameraZoom.Most(limit)) end
	-- (Small steps of its own: it swings the same at 30 frames a second and at 240.)
	local n = max(1, floor(dt / (1 / 240) + 0.5))
	local h = dt / n
	for _ = 1, n do
		z.speed = z.speed + ((z.want - z.shown) * SPRING * SPRING - 2 * DAMP * SPRING * z.speed) * h
		z.shown = z.shown + z.speed * h
	end
	if z.shown < 0 then z.shown, z.speed = 0, max(z.speed, 0) end
	if z.want == 0 and z.shown < CameraZoom.EYE then z.shown, z.speed = 0, 0 end
	local push = clamp(z.speed * PUSH, -MOST, MOST)
	z.push = z.push + (push - z.push) * (1 - exp(-12 * dt))
	if math.abs(z.push) < 0.01 then z.push = 0 end
	return z.want > 0 or z.shown > 0
end

-- In your eyes at once, wherever it was (dead, in a car, through a scope): it comes
-- out from there again.
function CameraZoom.Drop(z)
	z.shown, z.speed, z.push = 0, 0, 0
end

local function smooth(t)
	t = clamp(t, 0, 1)
	return t * t * (3 - 2 * t)
end

-- Where it is from your eyes, in the camera's own right, up and back.
function CameraZoom.Offset(z)
	local d = z.shown
	-- (Loose, it goes round you: you in the middle, not beside it.)
	local side = 2 * min(d / CameraZoom.NEAR, 1) * (1 - smooth((d - CameraZoom.REST) / 14)) * (1 - (z.loose or 0))
	local up = max(d - CameraZoom.REST, 0) * 0.16
	return side, up, d
end

function CameraZoom.Push(z) return z.push end

--=====================================================================
-- LOOSE
--=====================================================================
-- From over your shoulder to right behind you, as it comes loose, and back.
function CameraZoom.Loosen(z, dt, loose)
	local to = loose and 1 or 0
	local now = (z.loose or 0) + (to - (z.loose or 0)) * (1 - exp(-9 * clamp(tonumber(dt) or 0, 0, 0.1)))
	z.loose = math.abs(to - now) < 0.002 and to or now
end

CameraZoom.WALK = 12         -- how briskly you turn the way you walk
CameraZoom.AIM = 30          -- ...to what you are doing something to
CameraZoom.BACK = 20         -- ...and back to the camera's own look, as it locks
CameraZoom.HOLD = 0.45       -- seconds you stay turned to it after you stop
CameraZoom.GO = 24           -- ...the way you really go (Way), which comes round slower than the keys by itself
CameraZoom.LEAD = 12         -- studs a second: how much of that way is the keys', next to your speed
CameraZoom.CREEP = 3         -- ...no key held, any slower than this does not turn you
CameraZoom.SURE = 14         -- ...and this fast turns you as briskly as a key

-- The short way round, from one angle to another (degrees).
local function round(from, to) return (to - from + 180) % 360 - 180 end

-- THE WAY YOU GO, over the ground: vx, vz your speed (studs a second), wx, wz the way the
-- keys ask for (0, 0: none). It is where you are really going -- a glide over ice, a hop
-- curving, the run of a slope -- with a little of the keys in it, which is all there is as
-- you set off or push at a wall, and has you turned about before a skid is over.
-- Returns degrees and how briskly to turn there (Facing's rate); nil: no way in particular.
function CameraZoom.Way(vx, vz, wx, wz)
	local wish = math.sqrt(wx * wx + wz * wz)
	local speed = math.sqrt(vx * vx + vz * vz)
	local x, z, sure = vx, vz, 1
	local creep = CameraZoom.CREEP
	if wish > 0.1 then
		x, z = x + wx / wish * CameraZoom.LEAD, z + wz / wish * CameraZoom.LEAD
	else
		sure = clamp((speed - creep) / (CameraZoom.SURE - creep), 0, 1)
	end
	if sure <= 0 or not (x * x + z * z > 1) then return nil end
	return math.deg(math.atan2(-x, -z)), CameraZoom.GO * sure
end

-- WHICH WAY YOU ARE TURNED under it. `f` is kept from frame to frame ({}). c:
--   loose         it is loose now
--   eyes          you look out of your own eyes: turned as it is, at once
--   camX, camY    the camera's look (degrees)
--   way           the way you go, nil standing still
--   rate          how briskly you turn that way (WALK)
--   acting        doing something to what is at aimX, aimY
--   now           seconds
-- Returns the way you are turned and how far your head is tipped; nil, nil: as it looks.
function CameraZoom.Facing(f, dt, c)
	dt = clamp(tonumber(dt) or 0, 0, 0.1)
	if not c.loose then
		if not f.x or c.eyes then
			f.x, f.y, f.till = nil, nil, nil
			return nil, nil
		end
		local k = 1 - exp(-CameraZoom.BACK * dt)
		f.x = f.x + round(f.x, c.camX) * k
		f.y = f.y + (c.camY - f.y) * k
		if math.abs(round(f.x, c.camX)) < 1 and math.abs(c.camY - f.y) < 1 then f.x, f.y, f.till = nil, nil, nil end
		return f.x, f.y
	end
	if not f.x then f.x, f.y = c.camX, c.camY end
	if c.acting then f.till = c.now + CameraZoom.HOLD end
	if f.till and c.now < f.till and c.aimX then
		local k = 1 - exp(-CameraZoom.AIM * dt)
		f.x = f.x + round(f.x, c.aimX) * k
		f.y = f.y + (c.aimY - f.y) * k
	else
		if c.way then f.x = f.x + round(f.x, c.way) * (1 - exp(-(c.rate or CameraZoom.WALK) * dt)) end
		f.y = f.y * exp(-8 * dt)
	end
	return f.x, f.y
end

return CameraZoom
