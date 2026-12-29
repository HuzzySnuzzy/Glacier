-- ModuleScript: Tails
-- Parent: ReplicatedStorage.GlacierModules
--
-- TAILS THAT SWAY: what a body wears on its hip (Waist) or its back (Back) that is
-- called "Tail". The server finds them as a body is dressed and marks them
-- (Glacier1/WornMarks); each screen moves the ones it can see (Player/WornSway).
-- Here: which they are, where one is held, and the sums.
--
--   Tails.Called(name)              whether a name says it is a tail
--   Tails.Spot(type, attachments)   "hip", "back", or nil: worn somewhere else
--   Tails.Root(limb, limbSize, box, boxSize)   where it is held, in the limb's space:
--                                   the point of it nearest the small of the back
--   Tails.New(root, middle, seed)   one hanging still
--   Tails.Step(tail, dt, limb)      a moment on; the limb's CFrame now
--   Tails.Turn(tail, much)          how it is turned now, about its root, in the limb's
--                                   space: what its joint is multiplied by
--
-- HOW IT MOVES: a weight on a rod from the root, sprung to where the tail hangs still,
-- with the air against it. So it trails as the body runs, swings on when it stops, comes
-- round late when it turns, lifts in a fall and drops at a landing. By itself it wags a
-- little, and with each stride. It never swings far into the body.
--
-- ANY OTHER PIECE: an accessory with the attribute Sway (1 as much as a tail, 0.5 half,
-- 0 never), wherever it is worn. Plain Lua 5.1 (tools/test_tails.lua).

local Tails = {}

Tails.TAG = "GlacierTail"
Tails.SWAY = "Sway"
Tails.ID = "CatalogId"         -- on an accessory: what it is in the catalog
Tails.VAR = "avi_tail_sway"

local V3 = Vector3.new

--=====================================================================
-- WHICH ONES
--=====================================================================

local OTHERS = { "ponytail", "pony tail", "pigtail", "pig tail", "cocktail", "detail", "retail", "tailor", "tailcoat", "tail coat",
	"coattail", "tailgate", "tailpipe", "tailwind" }
function Tails.Called(name)
	if type(name) ~= "string" then return false end
	local s = string.lower(name)
	for _, word in ipairs(OTHERS) do s = string.gsub(s, word, " ") end
	return string.find(s, "tail", 1, true) ~= nil
end

local TYPES = { Waist = "hip", Back = "back" }
local POINTS = { WaistBackAttachment = "hip", WaistCenterAttachment = "hip", WaistFrontAttachment = "hip", BodyBackAttachment = "back" }
-- `type`: its AccessoryType's name. One put on by hand has none (Unknown): by the
-- attachment it hangs from.
function Tails.Spot(type, attachments)
	if TYPES[type] then return TYPES[type] end
	if type ~= nil and type ~= "Unknown" then return nil end
	for _, name in ipairs(attachments or {}) do
		if POINTS[name] then return POINTS[name] end
	end
	return nil
end

--=====================================================================
-- WHERE IT IS HELD
--=====================================================================

local function clamp(x, a, b) return math.max(a, math.min(b, x)) end

-- The small of the back, from the middle of the limb it hangs on.
local function small(limb, size)
	local y = -size.Y * 0.4                                   -- (an R6 torso)
	if limb == "LowerTorso" then y = 0
	elseif limb == "UpperTorso" then y = -size.Y / 2 - 0.2 end      -- (the hips below it)
	return V3(0, y, size.Z / 2)
end

function Tails.Root(limb, size, box, boxSize)
	local at = box:Inverse() * small(limb, size)
	return box * V3(
		clamp(at.X, -boxSize.X / 2, boxSize.X / 2),
		clamp(at.Y, -boxSize.Y / 2, boxSize.Y / 2),
		clamp(at.Z, -boxSize.Z / 2, boxSize.Z / 2))
end

--=====================================================================
-- THE SWING
--=====================================================================

local ROD = 1.2                -- studs: every tail alike, however long
local SPRING = 70              -- how firmly it is held where it hangs (about 1.3 swings a second)
local INNER = 4                -- ...and how soon that settles
local AIR = 2                  -- the air: at 16 studs a second, about 20 degrees
local MOST = math.rad(60)      -- it swings no further from where it hangs
local INTO = 0.3               -- studs its end comes nearer the body than it hangs,
local CLEAR = 0.3              -- ...or one that stands well out, this near it at all
local WAG = math.rad(10)       -- by itself, standing
local EVERY = 2.6              -- seconds a wag
local STRIDE = math.rad(12)    -- side to side with the steps, at a run
local STEP = 5                 -- studs a step
local FAR = 6                  -- studs in a frame: put somewhere else, not moved
local MOMENT = 1 / 90          -- the sums' own step

function Tails.New(root, middle, seed)
	local way = middle - root
	way = way.Magnitude > 0.05 and way.Unit or V3(0, 0, 1)
	-- What turns its end from side to side.
	local side = way:Cross(V3(1, 0, 0))
	side = side.Magnitude > 0.1 and side.Unit or V3(0, 1, 0)
	return { root = root, way = way, side = side, clock = (seed or 0) * EVERY, stride = 0, pace = 0 }
end

function Tails.Still(tail)
	tail.at, tail.now, tail.pace = nil, nil, 0
end

local function turnBetween(a, b)
	local axis = a:Cross(b)
	local s, c = axis.Magnitude, a:Dot(b)
	if s < 1e-5 then return V3(0, 1, 0), 0 end
	return axis / s, math.atan2(s, c)
end

function Tails.Step(tail, dt, limb)
	if dt <= 0 then return end
	local turn = limb - limb.Position
	local root = limb * tail.root
	local before = tail.at
	if not before or (root - before).Magnitude > FAR then
		tail.at, tail.tip, tail.speed = root, root + turn * tail.way * ROD, V3(0, 0, 0)
		tail.going, tail.from, tail.now = V3(0, 0, 0), turn, tail.way
		return
	end
	-- How the body goes, smoothed: one drawn from the network moves in small jumps.
	local going = (root - before) / dt
	tail.going = tail.going + (going - tail.going) * (1 - math.exp(-18 * dt))
	local pace = math.sqrt(tail.going.X * tail.going.X + tail.going.Z * tail.going.Z)
	local level = math.abs(tail.going.Y) < 6 and clamp(pace / 18, 0, 1) or 0
	tail.pace = tail.pace + (level - tail.pace) * (1 - math.exp(-6 * dt))
	tail.stride = (tail.stride + pace * dt / STEP * math.pi) % (2 * math.pi)
	tail.clock = tail.clock + dt

	-- Where it would hang by itself: a wag, never twice the same, and the stride's.
	local t = tail.clock * 2 * math.pi / EVERY
	local wag = WAG * math.sin(t) * (0.6 + 0.4 * math.sin(t * 0.37)) * (1 - 0.6 * tail.pace)
		+ STRIDE * math.sin(tail.stride) * tail.pace
	local hangs = CFrame.fromAxisAngle(tail.side, wag) * tail.way * ROD

	local count = math.max(1, math.ceil(dt / MOMENT))
	local h = dt / count
	local was = tail.from
	for i = 1, count do
		local part = i / count
		local here = before + (root - before) * part
		local facing = part >= 1 and turn or was:Lerp(turn, part)
		local want = here + facing * hangs
		local v = tail.speed
		v = v + ((want - tail.tip) * SPRING - (v - tail.going) * INNER - v * AIR) * h
		local p = tail.tip + v * h
		-- On its rod.
		local out = p - here
		if out.Magnitude < 1e-3 then out = facing * tail.way end
		out = out.Unit
		-- Not round to the other side, nor into the back.
		local mine = facing:Inverse() * out
		local axis, angle = turnBetween(tail.way, mine)
		local held = false
		if angle > MOST then
			mine, held = CFrame.fromAxisAngle(axis, MOST) * tail.way, true
		end
		local near = math.min(tail.way.Z - INTO / ROD, CLEAR / ROD)
		if mine.Z < near then
			local flat = math.sqrt(math.max(1 - near * near, 0) / math.max(mine.X * mine.X + mine.Y * mine.Y, 1e-6))
			mine, held = V3(mine.X * flat, mine.Y * flat, near), true
		end
		if held then out = facing * mine end
		local at = here + out * ROD
		-- (Only what the rod lets it keep: along it, and past where it is held, none.)
		v = held and (at - tail.tip) / h or v - out * (v - tail.going):Dot(out)
		if v.Magnitude > 200 then v = v.Unit * 200 end
		tail.speed, tail.tip = v, at
	end
	tail.at, tail.from = root, turn
	tail.now = turn:Inverse() * ((tail.tip - root) / ROD)
end

function Tails.Turn(tail, much)
	if not tail.now then return CFrame.new() end
	local axis, angle = turnBetween(tail.way, tail.now)
	angle = clamp(angle * (much or 1), 0, math.rad(80))
	return CFrame.new(tail.root) * CFrame.fromAxisAngle(axis, angle) * CFrame.new(tail.root * -1)
end

return Tails
