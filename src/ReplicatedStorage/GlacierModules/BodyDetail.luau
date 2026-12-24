-- ModuleScript: BodyDetail
-- Parent: ReplicatedStorage/GlacierModules
--
-- HOW OFTEN A BODY'S POSE IS WORKED OUT, by whether anyone can see it.
--
-- Roblox does not draw what is off the screen or behind a wall, but knows
-- nothing of what our own code does for a body each frame: the aim of its arms
-- and head, a crawl's limbs, its feet put on the floor. That was done for
-- every one of them, every frame, a horde behind your back included.
--
-- ONLY THE LOOK of it is ever put off. Where a body IS is set every frame,
-- seen or not (Player/init.client): what it can be hit at, heard from, or shot
-- through a wall does not change. One behind a wall counts as seen, for the
-- same reason: bullets go through walls.
--
-- Numbers only, so it can be tried without Roblox (tools/test_bodydetail.lua).
-- Player/InView has the camera.

local BodyDetail = {}

BodyDetail.ROOM = 8            -- studs round a body's middle that count as the body: its reach, its gun, a step
BodyDetail.TURN = 1.15         -- the view taken this much wider, for a camera on the turn
BodyDetail.FAR = 160           -- studs: further off, a head's tilt is under a pixel or two
BodyDetail.UNSEEN = 1 / 10     -- seconds between, off the screen (LookPose lets go of a pose after 0.25)
BodyDetail.DISTANT = 1 / 30    -- and far off

-- Whether something `room` studs round can be on the screen: `x`, `y`, `ahead`
-- is where it is from the camera (right, up, forward), `wide` and `high` the
-- tangents of half the view across and up.
function BodyDetail.OnScreen(x, y, ahead, wide, high, room)
	room = room or BodyDetail.ROOM
	if ahead < -room then return false end
	if x * x + y * y + ahead * ahead <= room * room then return true end
	wide, high = wide * BodyDetail.TURN, high * BodyDetail.TURN
	return math.abs(x) <= ahead * wide + room * math.sqrt(1 + wide * wide)
		and math.abs(y) <= ahead * high + room * math.sqrt(1 + high * high)
end

-- Seconds between two goes at its pose; 0: every frame.
function BodyDetail.Every(seen, distance)
	if not seen then return BodyDetail.UNSEEN end
	return distance > BodyDetail.FAR and BodyDetail.DISTANT or 0
end

-- Whether it is due now, and the seconds since it last was (for what eases).
-- `owed`: one body's own record. Off the screen each wait is a little longer or
-- shorter than the last, so a crowd's do not all come on the same frame.
function BodyDetail.Due(owed, dt, seen, distance)
	owed.since = (owed.since or 0) + dt
	local every = BodyDetail.Every(seen, distance)
	if every > 0 then
		owed.mix = owed.mix or 0.8 + 0.4 * math.random()
		if owed.since < every * owed.mix then return false, 0 end
	end
	local since = owed.since
	owed.since, owed.mix = 0, nil
	return true, since
end

-- A STREAM KEPT TO `rate` A SECOND, whatever the frame rate is that feeds it.
-- `pace`: the stream's own record. An early frame is let through (0.004), and
-- one late one made up for, so 60 frames a second still send 60.
function BodyDetail.Pace(pace, now, rate)
	local gap = 1 / rate
	local at = pace.at or now
	if now < at - 0.004 then return false end
	pace.at = math.max(at + gap, now - gap)
	return true
end

return BodyDetail
