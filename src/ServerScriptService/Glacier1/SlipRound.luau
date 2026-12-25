-- ModuleScript: SlipRound
-- child of Glacier1
--
-- ROUND WHAT STANDS IN THE WAY, WITHOUT STOPPING: a pole, a lamp post, a
-- tree, a pillar, the edge of a doorway. An NPC on its way somewhere feels
-- ahead with its whole body (not with rays, which pass either side of a thin
-- pole), and where that meets something it could go round it is given a spot
-- beside it to head for instead. Seen from a few strides off that is a slight
-- bend in its way, and the way straight on opens again as it passes: it slips
-- round, as water does. Those coming at the left of it go left and those at
-- the right, right, so a crowd parts round a pole and closes behind it.
--
-- Only what is narrow. A wall, a corner too far off, a fence no gap in which
-- it fits: that is what routes are for (NPCServer: travelTo), and it says so.
--
--   SlipRound.Look(feet, size, to, look, params, opts) -> spot, side, blocked
--     feet, size   where it stands and its hull
--     to, look     where it is going, and how far ahead to feel
--     params       what is solid to it (RaycastParams)
--     opts.step    the highest step it walks up (what is lower is not in the way)
--     opts.side    the side it is already going round (1, -1): it keeps to it,
--     opts.keep    unless the other is shorter by more than this many studs
--     opts.held    it is up against something, not getting on
--     opts.safe    function(spot): whether it may stand there
--     spot         where to head (feet), or nil: the way is open, or it is not
--                  something to slip round
--     side         which side of it that is: 1 or -1
--     blocked      no way past it was found (there can be a spot all the same:
--                  a step aside, right up against it, to look again from)

local SlipRound = {}

local ASIDE = 2.7    -- studs further out than its own half width it looks for a way past
local PAST = 4       -- and how far on from there has to be open
local ROOM = 0.25    -- kept off it as it goes by
local GAP = 0.05     -- short of what a cast met
local RISES = 4      -- steps and ramps followed up, looking ahead
local NEAR = 2.5     -- "right up against it"
local STRIDES = { 3, 1.6 }
local TURNS = { math.rad(25), math.rad(45), math.rad(65), math.rad(85), math.rad(105) }

local function flat(v) return Vector3.new(v.X, 0, v.Z) end

function SlipRound.Look(feet, size, to, look, params, opts)
	local way = flat(to - feet)
	local far = way.Magnitude
	if far < 0.5 then return nil, nil, false end
	local dir = way / far

	-- Its body, from over what it can step onto to the top of its head. (A hair
	-- wider than it is, so what it would only just clip counts; less than the
	-- gap it keeps off a wall it walks along, HullCollision.SKIN. Held against
	-- something, a hair slimmer: a cast that starts in a thing doesn't see it.)
	local step = opts.step
	local tall = math.max(size.Y - step - 0.2, 0.5)
	local hair = opts.held and -0.04 or 0.02
	local hull = Vector3.new(size.X + hair, tall, size.Z + hair)
	local up = Vector3.new(0, step + 0.1 + tall / 2, 0)
	local function cast(from, by) return workspace:Blockcast(CFrame.new(from + up), hull, by, params) end

	-- WHAT IS AHEAD. Up a ramp or a flight of steps the body meets the ground
	-- itself: on from there, from as high as that is.
	local at, left, met = feet, math.min(far, look), nil
	for _ = 1, RISES do
		local hit = cast(at, dir * left)
		if not hit then return nil, nil, false end
		local go = math.max(hit.Distance - GAP, 0)
		local there = at + dir * go
		local floor = workspace:Blockcast(CFrame.new(there + Vector3.new(0, step + 0.1, 0)),
			Vector3.new(hull.X, 0.05, hull.Z) + Vector3.new(0.12, 0, 0.12), Vector3.new(0, -step, 0), params)
		if floor and floor.Normal.Y > 0.3 and floor.Position.Y > there.Y + 0.2 then
			at = Vector3.new(there.X, floor.Position.Y, there.Z)
			left -= go
			if left < 0.1 then return nil, nil, false end
		else
			at, met = there, hit
			break
		end
	end
	if not met or met.Normal.Y > 0.3 then return nil, nil, false end

	-- PAST IT, along the face it met, to either side: as far as there is
	-- room, and if the way on is open from there, the least of it that will do.
	local face = flat(met.Normal)
	face = face.Magnitude > 1e-3 and face.Unit or -dir
	local along = Vector3.new(-face.Z, 0, face.X)
	local aside = math.max(size.X, size.Z) / 2 + ASIDE
	local on = dir * math.clamp(far - flat(at - feet).Magnitude, 1.5, PAST)
	local best, bestSide, bestCost, bestShut = nil, nil, math.huge, false
	for _, s in ipairs({ 1, -1 }) do
		local out = along * s
		local wall = cast(at, out * aside)
		local open = wall and math.max(wall.Distance - GAP, 0) or aside
		if open > 0.05 and cast(at + out * open, on) == nil then
			local short, enough = 0, open
			for _ = 1, 4 do
				local mid = (short + enough) / 2
				if cast(at + out * mid, on) then short = mid else enough = mid end
			end
			local spot = at + out * math.min(enough + ROOM, open)
			local leg = flat(spot - feet)
			-- Left or right of its way (going along a face, neither).
			local turn = dir.X * leg.Z - dir.Z * leg.X
			local side = math.abs(turn) > 0.05 and math.sign(turn) or opts.side or s
			local cost = leg.Magnitude + flat(to - spot).Magnitude
			if side == opts.side then cost -= opts.keep or 0 end
			-- (Something else in front of that one: only if it must.)
			local shut = math.abs(at.Y - feet.Y) < 0.2 and leg.Magnitude > 0.1 and cast(feet, leg) ~= nil
			if shut then cost += 3 end
			if cost < bestCost and (not opts.safe or opts.safe(spot)) then
				best, bestSide, bestCost, bestShut = spot, side, cost, shut
			end
		end
	end
	if best and not bestShut then return best, bestSide, false end

	-- RIGHT UP AGAINST IT AND NO SUCH WAY PAST, or not from here (between
	-- trees, a post at a skew): the smallest turn off its way that has room for
	-- a stride or two, and from there it looks again.
	if math.abs(at.Y - feet.Y) < 0.2 and flat(at - feet).Magnitude < NEAR then
		local first = opts.side or 1
		-- (All of the side it is already going before any of the other: turn
		-- about, turn about, it would stand there and shake.)
		local firm = (opts.keep or 0) > 1
		for i = 0, 2 * #TURNS * #STRIDES - 1 do
			local stride = math.min(far, STRIDES[math.floor(i / (2 * #TURNS)) + 1])
			local k = i % (2 * #TURNS) + 1
			local turn, s
			if firm then
				turn, s = TURNS[(k - 1) % #TURNS + 1], k <= #TURNS and first or -first
			else
				turn, s = TURNS[math.ceil(k / 2)], k % 2 == 1 and first or -first
			end
			local c, n = math.cos(turn), math.sin(turn) * s
			local go = Vector3.new(dir.X * c - dir.Z * n, 0, dir.Z * c + dir.X * n) * stride
			if cast(feet, go) == nil and (not opts.safe or opts.safe(feet + go)) then
				return feet + go, s, best == nil
			end
		end
	end
	return best, bestSide, best == nil
end

return SlipRound
