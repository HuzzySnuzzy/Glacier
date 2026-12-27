-- ModuleScript: Stride
-- Parent: ReplicatedStorage.GlacierModules
--
-- HOW FAST AN AVATAR'S WALK AND RUN SHOULD PLAY (roblox_avataranims, Player/R15Drive).
--
-- Roblox plays them all by one rule: made for a walk of 6.4 studs a second and a run of
-- 12.8, faster than that in proportion. Two things are wrong with that here:
--
--   * ANIMATION PACKS STEP DIFFERENTLY. One with longer steps has feet that go faster
--     than the ground under them. So the step is MEASURED, on the body that wears it:
--     how fast the foot that is down goes backward is how fast that animation goes.
--   * GLACIER IS FASTER. Roblox walks at 16; here you run at 22.7 and sprint at 29, and
--     legs at 1.8 and 2.3 times look wound up. Somebody who runs faster takes longer
--     steps more than quicker ones: past what Roblox's own 16 plays at, only EASY of
--     the rest is given to the legs.
--
--   Stride.Gait(was, speed, walk, run)  "Walk" or "Run", for `speed` studs a second.
--                      `was`: which it is now (it takes a bit more to change over than to
--                      stay). walk, run: what each goes at rate 1 (nil: Roblox's)
--   Stride.Pace(gait, speed, walk, run, times)  the rate it plays at. times: the setting
--                      (roblox_animspeed)
--                      ONE OF THEM, never a share of each: the two are as long as whoever
--                      made them liked, so mixed they drift out of step and the legs jerk.
--   Stride.Calm(rate)  a rate past USUAL, eased
--   Stride.New()       a measuring; Stride.Feed(m, dt, rate, ly, lz, ry, rz) each frame
--                      with how high both feet are and how far back (their body's own
--                      space): nil until it knows, then the studs a second at rate 1, or
--                      false for one whose feet do not step (a flying one)
--
-- Plain Lua 5.1 (tools/test_stride.lua).

local Stride = {}

Stride.WALK, Stride.RUN = 6.4, 12.8      -- studs a second at rate 1, as Roblox has them
Stride.USUAL = 1.25                      -- the rate of a run at Roblox's own 16 studs a second
Stride.EASY = 0.4
Stride.MOST = 30                         -- a step longer than this is no step (a dash, a roll)

local max, min = math.max, math.min

function Stride.Calm(rate)
	if rate <= Stride.USUAL then return rate end
	return Stride.USUAL + (rate - Stride.USUAL) * Stride.EASY
end

local HOLD = 1.08                        -- this much past half way between them, to change over
-- (Never quicker than Roblox would: a pack of tiny steps is left as it is.)
local function both(walk, run)
	local w = max(walk or 0, Stride.WALK)
	return w, max(run or 0, Stride.RUN, w + 1)
end

function Stride.Gait(was, speed, walk, run)
	local w, r = both(walk, run)
	-- (Half way in proportion: the walk is as much too quick there as the run too slow.)
	local half = math.sqrt(w * r)
	local runs = speed > half * (was == "Run" and 1 / HOLD or was == "Walk" and HOLD or 1)
	return runs and "Run" or "Walk"
end

function Stride.Pace(gait, speed, walk, run, times)
	local w, r = both(walk, run)
	return Stride.Calm(max(speed, 0) / (gait == "Run" and r or w)) * max(0.2, min(tonumber(times) or 1, 3))
end

--=====================================================================
-- MEASURING ONE
--=====================================================================

local LOOK = 0.45           -- seconds of it (at rate 1) first, for how high its feet go
local ENOUGH = 0.30         -- ...then this much of a foot on the floor, over
local LONG = 1.2            -- ...at least so much of it, both feet
local STILL = 3             -- seconds of feet that do not move at all
local GIVE_UP = 6           -- seconds of it with no foot found on the floor
local BAND = 0.16           -- a foot is down within this share of its height's range from the lowest

function Stride.New()
	return { seen = 0, low = math.huge, high = -math.huge, on = { 0, 0 }, paces = {} }
end

function Stride.Feed(m, dt, rate, ly, lz, ry, rz)
	if m.done ~= nil then return m.done end
	-- (Posed less often than drawn: feet exactly where they were. The time goes on the next.)
	local was = m.at
	if was and was.y[1] == ly and was.y[2] == ry and was.z[1] == lz and was.z[2] == rz then
		m.owed = (m.owed or 0) + dt
		if m.owed > STILL then m.done = false end        -- (they hang there: it has no step)
		return m.done
	end
	dt, m.owed = dt + (m.owed or 0), 0
	local ran = dt * math.abs(rate)
	-- (A long frame, or hardly moving: nothing to be read off it.)
	if dt <= 0 or dt > 0.05 or ran < 1e-4 then
		m.at = nil
		return nil
	end
	local y, z = { ly, ry }, { lz, rz }
	m.seen = m.seen + ran
	m.low, m.high = min(m.low, ly, ry), max(m.high, ly, ry)
	local at = m.at
	m.at = { y = y, z = z }
	if not at or m.seen < LOOK then return nil end
	local range = m.high - m.low
	local down = m.low + max(range * BAND, 0.02)
	-- The lower of the two, both now and a frame ago; going back, or it is the other
	-- one coming past.
	local i = ly <= ry and 1 or 2
	if y[i] <= down and at.y[i] <= down and at.y[i] <= at.y[3 - i] then
		local back = (z[i] - at.z[i]) * (rate < 0 and -1 or 1)
		if back >= 0 then
			m.on[i] = m.on[i] + ran
			m.paces[#m.paces + 1] = back / ran
		end
	end
	local on = m.on[1] + m.on[2]
	if m.seen >= LOOK + LONG and on >= ENOUGH and m.on[1] > 0 and m.on[2] > 0 then
		-- The middle one of them all: a foot just setting down or lifting off is slower.
		table.sort(m.paces)
		local k = #m.paces
		local pace = (m.paces[math.floor((k + 1) / 2)] + m.paces[math.floor(k / 2) + 1]) / 2
		m.done = pace >= 2 and pace <= Stride.MOST and pace or false
		return m.done
	end
	if m.seen > GIVE_UP then m.done = false end
	return m.done
end

return Stride
