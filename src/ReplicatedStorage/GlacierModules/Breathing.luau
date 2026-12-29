-- ModuleScript: ReplicatedStorage/GlacierModules/Breathing
--
-- HOW SOMEBODY BREATHES: in and out, slowly standing about, fast and hard after a run,
-- and for a while after they have stopped. Player/Breath draws the cloud of it in the
-- cold (Temperature.Breath says how cold is cold enough).
--
--   local lungs = Breathing.New(0.3)            0..1: where in a breath it starts
--   local share, first = Breathing.Step(lungs, dt, Breathing.Effort(speed, sprint))
--       share   how much of one breath went out in that time: all of them in one breath
--               come to 1, whatever dt is
--       first   true as one starts to go out
--   lungs.tired                                 0 rested .. 1 out of breath
--
-- Numbers only, no Roblox: tools/test_breathing.lua runs it.

local Breathing = {}

Breathing.REST, Breathing.SPENT = 3.8, 1.2          -- seconds a breath takes: rested, out of breath
Breathing.TIRES, Breathing.RECOVERS = 3.5, 7        -- seconds two thirds of the way to either takes
local OUT_REST, OUT_SPENT = 0.36, 0.5               -- of it, how much is breathing out
local LONGEST = 1                                   -- seconds in one go

-- How hard going at `speed` is, 0..1, for somebody whose sprint is `sprint`.
function Breathing.Effort(speed, sprint)
	speed, sprint = tonumber(speed) or 0, tonumber(sprint) or 0
	if sprint <= 0 or speed ~= speed then return 0 end
	return math.max(0, math.min(speed / sprint, 1)) ^ 2.2
end

function Breathing.New(at)
	return { at = (tonumber(at) or 0) % 1, tired = 0 }
end

-- How much has gone out `x` of the way (0..1) through breathing out: at once, and less
-- and less.
local function gone(x)
	x = math.max(0, math.min(x, 1))
	return 1 - (1 - x) ^ 2
end

function Breathing.Step(lungs, dt, effort)
	dt = math.max(0, math.min(tonumber(dt) or 0, LONGEST))
	effort = math.max(0, math.min(tonumber(effort) or 0, 1))
	local over = effort > lungs.tired and Breathing.TIRES or Breathing.RECOVERS
	lungs.tired = lungs.tired + (effort - lungs.tired) * (1 - math.exp(-dt / over))
	local t = lungs.tired
	local out = OUT_REST + (OUT_SPENT - OUT_REST) * t
	local was = lungs.at
	local now = was + dt / (Breathing.REST + (Breathing.SPENT - Breathing.REST) * t)
	local share = gone(now / out) - gone(was / out)
	local first = was == 0 and now > 0
	if now >= 1 then           -- the next one
		now = now - math.floor(now)
		share, first = share + gone(now / out), true
	end
	lungs.at = now
	return share, first
end

return Breathing
