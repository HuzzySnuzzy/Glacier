-- ModuleScript: Ears
-- Parent: ReplicatedStorage.GlacierModules
--
-- EARS THAT MOVE: what a body wears on its head that is called "Ears" (cat ears, bunny
-- ears). The server finds them as a body is dressed and marks them (Glacier1/WornMarks);
-- each screen moves the ones it can see (Player/WornSway). Here: which they are, where
-- they are held, and the sums. The same calls as Tails.
--
--   Ears.Called(name)               whether a name says they are ears
--   Ears.Much(name, type)           how much of it they move: 1, or less for a hat or a
--                                   head of hair with ears on it, which moves whole
--   Ears.Root(limb, limbSize, box, boxSize)   where they are held, in the head's space
--   Ears.New(root, middle, seed)    a pair at rest
--   Ears.Step(ears, dt, head)       a moment on; the head's CFrame now
--   Ears.Turn(ears, much)           how they are turned now, about their root, in the
--                                   head's space: what their joint is multiplied by
--
-- HOW THEY MOVE: on a spring, so they lag as the head sets off, bounce as it lands, and
-- come round after it. They lie back at a run, prick up now and then while standing, and
-- flick two to five times a minute, one side lower than the other. A pair is mostly one mesh: it
-- turns as one. Plain Lua 5.1 (tools/test_ears.lua).

local Ears = {}

Ears.TAG = "GlacierEars"
Ears.MUCH = "EarsMuch"         -- on an accessory: Ears.Much
Ears.VAR = "avi_ear_move"

local V3 = Vector3.new

--=====================================================================
-- WHICH ONES
--=====================================================================

-- The words of a name: "FoxEars_v2" is fox, ears, v.
local function words(name)
	local out = {}
	name = string.gsub(name, "(%l)(%u)", "%1 %2")
	for w in string.gmatch(string.lower(name), "%a+") do table.insert(out, w) end
	return out
end

local function set(list)
	local out = {}
	for w in string.gmatch(list, "%S+") do out[w] = true end
	return out
end
-- (catears, foxears... are ears; these only end like them.)
local OTHERS = set("years bears tears gears pears spears shears wears fears hears nears clears smears swears sears rears appears dears lightyears teddybears")
-- What goes in, on or over an ear.
local JEWELS = set("ring rings piercing piercings stud studs gauge gauges cuff cuffs plug plugs bud buds muff muffs pod pods tag tags chain chains clip clips cap caps warmer warmers phone phones monitor monitors")
function Ears.Called(name)
	if type(name) ~= "string" then return false end
	local list = words(name)
	for i, w in ipairs(list) do
		if (w == "ear" or string.sub(w, -4) == "ears" and not OTHERS[w]) and not JEWELS[list[i + 1] or ""] then return true end
	end
	return false
end

local HATS = set("hat cap beanie hood hoodie helmet headphones headphone headset mask beret bonnet hair wig bun buns bangs balaclava")
local PART = 0.3
function Ears.Much(name, kind)
	if kind == "Hair" then return PART end
	for _, w in ipairs(words(type(name) == "string" and name or "")) do
		if HATS[w] then return PART end
	end
	return 1
end

--=====================================================================
-- WHERE THEY ARE HELD
--=====================================================================

local function clamp(x, a, b) return math.max(a, math.min(b, x)) end

-- The point of them nearest the crown: the foot of a pair that stands, the top of one
-- that hangs beside the face.
function Ears.Root(_, size, box, boxSize)
	local at = box:Inverse() * V3(0, size.Y / 2, 0)
	return box * V3(
		clamp(at.X, -boxSize.X / 2, boxSize.X / 2),
		clamp(at.Y, -boxSize.Y / 2, boxSize.Y / 2),
		clamp(at.Z, -boxSize.Z / 2, boxSize.Z / 2))
end

--=====================================================================
-- HOW THEY MOVE
--=====================================================================

local SPRING, SETTLES = 400, 23          -- gristle, not cloth: about three swings a second, gone in a fifth of one
local LAG = 0.8                          -- how far they are left behind,
local HARD = 140                         -- ...at no more than this (studs a second a second)
local BACK = math.rad(12)                -- at a run
local BOUNCE, STEP = math.rad(2.6), 5    -- with the steps; studs each
local PRICK = math.rad(5)                -- forward: hearing something, or falling
local BREATH = math.rad(1.2)
local FLICK, DIP = 3.4, 5.8              -- a flick, back and to one side (radians a second)
local TRAIL, MOSTTRAIL = 0.022, math.rad(6)     -- behind a head that turns
local FORE, AFT, SIDE = math.rad(-7), math.rad(19), math.rad(11)
local FAR = 6                            -- studs in a frame: put somewhere else, not moved
local MOMENT = 1 / 120

local function rand(e, a, b)
	e.dice = (e.dice * 16807) % 2147483647
	return a + (b - a) * e.dice / 2147483647
end

function Ears.New(root, middle, seed)
	local e = { root = root, up = middle.Y - root.Y < -0.05 and -1 or 1, dice = math.floor((seed or 0) * 2147483000) + 1,
		clock = 0, stride = 0, pace = 0, back = 0, side = 0, twist = 0, vb = 0, vs = 0, vt = 0 }
	for _ = 1, 3 do rand(e, 0, 1) end
	e.flick = rand(e, 4, 20)
	e.prick, e.pricked = rand(e, 6, 20), 0
	return e
end

function Ears.Still(e)
	e.at, e.pace = nil, 0
	e.back, e.side, e.twist, e.vb, e.vs, e.vt = 0, 0, 0, 0, 0, 0
end

function Ears.Step(e, dt, head)
	if dt <= 0 then return end
	local turn = head - head.Position
	local at = head * e.root
	local before = e.at
	if not before or (at - before).Magnitude > FAR then
		e.at, e.from, e.going, e.round, e.push = at, turn, V3(0, 0, 0), V3(0, 0, 0), V3(0, 0, 0)
		return
	end
	-- How the head goes and turns, smoothed: one drawn from the network moves in small jumps.
	local soon = 1 - math.exp(-18 * dt)
	local going = e.going + ((at - before) / dt - e.going) * soon
	local push = turn:Inverse() * ((going - e.going) / dt)
	if push.Magnitude > HARD then push = push.Unit * HARD end
	e.push = e.push + (push - e.push) * (1 - math.exp(-40 * dt))
	e.going = going
	local axis, angle = (e.from:Inverse() * turn):ToAxisAngle()
	e.round = e.round + (axis * (angle / dt) - e.round) * soon
	e.at, e.from = at, turn
	local pace = math.sqrt(going.X * going.X + going.Z * going.Z)
	local level = math.abs(going.Y) < 6 and clamp(pace / 18, 0, 1) or 0
	e.pace = e.pace + (level - e.pace) * (1 - math.exp(-6 * dt))
	e.stride = (e.stride + pace * dt / STEP * math.pi) % (2 * math.pi)
	e.clock = e.clock + dt

	-- By themselves.
	if e.clock >= e.flick then
		e.vb = e.vb + FLICK
		e.vs = e.vs + DIP * (rand(e, 0, 1) < 0.5 and -1 or 1)
		-- (Now and then twice.)
		e.flick = e.clock + (rand(e, 0, 1) < 0.15 and 0.22 or rand(e, 10, 28))
	end
	if e.clock >= e.prick then
		e.pricked = e.clock + rand(e, 0.5, 1.4)
		e.prick = e.clock + rand(e, 14, 35)
	end

	-- (Falling, whichever way that is for them: UpsideDown.)
	local falls = (turn * V3(0, 1, 0)).Y < 0 and going.Y or -going.Y
	local function trail(w) return clamp(-w * TRAIL, -MOSTTRAIL, MOSTTRAIL) end
	local back = BACK * e.pace + BOUNCE * math.sin(e.stride * 2) * e.pace
		+ BREATH * math.sin(e.clock * 1.7)
		- PRICK * ((e.clock < e.pricked and 1 - e.pace or 0) + clamp((falls - 8) / 30, 0, 1))
		+ trail(e.round.X)
	local side, twist = trail(e.round.Z), trail(e.round.Y)
	local count = math.max(1, math.ceil(dt / MOMENT))
	local h = dt / count
	-- (Setting off forward leaves them back; a landing drops them back too.)
	local lagBack, lagSide = LAG * (-e.push.Z + 0.6 * math.max(e.push.Y, 0)), LAG * e.push.X
	for _ = 1, count do
		e.vb = e.vb + ((back - e.back) * SPRING - e.vb * SETTLES + lagBack) * h
		e.vs = e.vs + ((side - e.side) * SPRING - e.vs * SETTLES + lagSide) * h
		e.vt = e.vt + ((twist - e.twist) * SPRING - e.vt * SETTLES) * h
		e.back, e.side, e.twist = e.back + e.vb * h, e.side + e.vs * h, e.twist + e.vt * h
		-- As far as they go.
		if e.back > AFT or e.back < FORE then e.back, e.vb = clamp(e.back, FORE, AFT), 0 end
		if math.abs(e.side) > SIDE then e.side, e.vs = clamp(e.side, -SIDE, SIDE), 0 end
	end
end

local MOST = math.rad(35)
function Ears.Turn(e, much)
	much = much or 1
	local back, side = clamp(e.back * much, -MOST, MOST), clamp(e.side * much, -MOST, MOST)
	return CFrame.new(e.root) * CFrame.Angles(back * e.up, clamp(e.twist * much, -MOST, MOST), side * e.up) * CFrame.new(e.root * -1)
end

return Ears
