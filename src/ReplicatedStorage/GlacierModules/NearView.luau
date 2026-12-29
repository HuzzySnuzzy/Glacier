-- ModuleScript: NearView
-- Parent: ReplicatedStorage.GlacierModules
--
-- AN ARM (a head, a hat) RIGHT AT THE CAMERA: how much of the view it takes, and what is
-- done about it (Player/ArmsClear, Player/Character). Some animations -- a swing, an
-- avatar's own run -- take an arm past your eyes, where one sleeve is the whole screen.
--
--   IN FIRST PERSON the arms are looked for along a net of lines from the eye. Nearer
--   counts for more, and only the middle of the screen counts for how much is taken.
--     NearView.Look(boxes, n, tanX, tanY, reach)  the share taken (0..1), and how near the
--                                   nearest is on the screen (studs; as far as `reach`)
--     NearView.Shove(taken)         how far away they are moved, 0..1 of the setting
--     NearView.See(taken, near, from)  how see-through what is still in the way goes: from
--                                   so many studs off (0: by how much it takes alone)
--   IN THIRD PERSON each part of you by itself, by how near the camera it is:
--     NearView.Part(distance, from) how see-through
--   NearView.Ease(was, want, dt)    there quickly, back slowly
--
-- A box is { x, y, z, rx, ry, rz, ux, uy, uz, bx, by, bz, hx, hy, hz }: its middle, its
-- three directions and half its size, as the camera sees it (x right, y up, -z ahead).
--
-- Plain Lua 5.1 (tools/test_nearview.lua).

local NearView = {}

local min, max, abs, sqrt, huge = math.min, math.max, math.abs, math.sqrt, math.huge

NearView.FAR = 1.9            -- studs along a line: further than this is where arms belong
NearView.CLOSE = 0.9          -- ...nearer than this counts whole
NearView.MOST = 0.88          -- never quite gone in first person: you see it is your arm
NearView.STARTS = 0.4         -- studs off at which it starts to go see-through, unless told (See, Part),
NearView.GONE = 0.4           -- ...and the share of that at which it is all the way there

local ACROSS, DOWN = 11, 7    -- the net
local MIDDLE = 0.72           -- the part of the screen, out from its middle, that counts as taken

local function smooth(from, to, v)
	local t = max(0, min((v - from) / (to - from), 1))
	return t * t * (3 - 2 * t)
end

-- How far along the line (dx, dy, -1) a box is met; nil: it is not. From inside: 0.
local function met(b, dx, dy)
	local near, far = 0, huge
	for i = 0, 2 do
		local ax, ay, az, h = b[4 + i * 3], b[5 + i * 3], b[6 + i * 3], b[13 + i]
		local along = dx * ax + dy * ay - az
		local mid = b[1] * ax + b[2] * ay + b[3] * az
		if abs(along) < 1e-7 then
			if abs(mid) > h then return nil end
		else
			local a, c = (mid - h) / along, (mid + h) / along
			if a > c then a, c = c, a end
			near, far = max(near, a), min(far, c)
			if near > far then return nil end
		end
	end
	return near
end

function NearView.Look(boxes, n, tanX, tanY, reach)
	local close = 0
	reach = max(NearView.FAR, reach or 0)
	-- (Those that could be in the way at all: some of it ahead of the eye, and near.)
	for i = 1, n do
		local b = boxes[i]
		local deep = abs(b[6]) * b[13] + abs(b[9]) * b[14] + abs(b[12]) * b[15]
		b.on = b[3] - deep < 0 and sqrt(b[1] * b[1] + b[2] * b[2] + b[3] * b[3])
			- sqrt(b[13] * b[13] + b[14] * b[14] + b[15] * b[15]) < reach
		if b.on then close = close + 1 end
	end
	if close == 0 then return 0, huge end
	local took, of, nearest = 0, 0, huge
	for i = 0, ACROSS - 1 do
		local sx = (i / (ACROSS - 1) * 2 - 1) * 0.96
		for j = 0, DOWN - 1 do
			local sy = (j / (DOWN - 1) * 2 - 1) * 0.96
			local dx, dy = sx * tanX, sy * tanY
			local long = sqrt(dx * dx + dy * dy + 1)
			local at = huge
			for k = 1, n do
				local b = boxes[k]
				local t = b.on and met(b, dx, dy)
				if t and t * long < at then at = t * long end
			end
			nearest = min(nearest, at)
			if abs(sx) <= MIDDLE and abs(sy) <= MIDDLE then
				of = of + 1
				took = took + max(0, min((NearView.FAR - at) / (NearView.FAR - NearView.CLOSE), 1))
			end
		end
	end
	return took / of, nearest
end

function NearView.Shove(taken) return smooth(0.12, 0.5, taken) end

function NearView.Part(distance, from)
	from = from or NearView.STARTS
	return from > 0 and 1 - smooth(from * NearView.GONE, from, distance) or 0
end

function NearView.See(taken, near, from)
	return max(smooth(0.22, 0.6, taken), NearView.Part(near, from)) * NearView.MOST
end

-- Out of the way before it is in it; back without a flicker.
function NearView.Ease(was, want, dt)
	local now = was + (want - was) * (1 - math.exp(-(want > was and 30 or 7) * max(dt, 0)))
	return abs(now - want) < 0.004 and want or now
end

return NearView
