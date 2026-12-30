-- tools/test_eyeheight.lua: how high your eye is and what may lower it
-- (Player/EyeHeight), outside Roblox. Run by tools/check_place.py; prints
-- FAIL: lines.
--
--   lua5.1 tools/test_eyeheight.lua <repo root>

local root = arg[1] or "."
local fails = 0
local function check(cond, what) if not cond then fails = fails + 1 print("FAIL: " .. what) end end
function math.clamp(v, lo, hi) return math.max(lo, math.min(hi, v)) end

local EyeHeight = assert(loadfile(root .. "/src/ServerScriptService/Glacier1/Player/EyeHeight.luau"))()

-- The default R6 rig in a 5-stud hull: the head's eye 2.1 over the middle
-- standing; a crouch that brings it to 0.8.
local STAND, DUCK = 2.1, 0.8
local clock = 0
local function eye(e, over)
	local i = { stand = 2, duck = 1, range = 1, rest = STAND, head = STAND, fraction = 0, busy = false, now = clock, scale = 1 }
	for k, v in pairs(over or {}) do i[k] = v end
	clock = clock + 1 / 60
	i.now = clock
	return EyeHeight.Target(e, i)
end
local function near(a, b, by) return math.abs(a - b) <= (by or 1e-6) end

-- Standing, nothing the body does moves the view: a reload that swings the
-- head a stud down, a nod, a stride.
do
	local e, low, high = EyeHeight.New(), 99, -99
	for i = 0, 300 do
		local y = eye(e, { head = STAND - math.abs(math.sin(i / 9)) * 1.4, busy = i % 60 > 30 })
		low, high = math.min(low, y), math.max(high, y)
	end
	check(near(low, STAND) and near(high, STAND), ("standing, the view stays put (it went %.2f to %.2f)"):format(low, high))
end

-- A crouch brings the view down to the head's height, smoothly.
local function crouch(e, over)
	local last, jump = nil, 0
	for i = 0, 12 do
		local f = i / 12
		local o = { fraction = f, head = STAND + (DUCK - STAND) * f }
		for k, v in pairs(over or {}) do o[k] = v end
		local y = eye(e, o)
		if last then jump = math.max(jump, math.abs(y - last)) end
		last = y
	end
	return last, jump
end
do
	local e = EyeHeight.New()
	local y, jump = crouch(e)
	check(near(y, DUCK), ("the first crouch ends at the head (%.2f)"):format(y))
	check(jump < 0.3, ("the first crouch goes down without a jolt (%.2f in a frame)"):format(jump))
	for i = 0, 60 do y = eye(e, { fraction = 1, head = DUCK + math.sin(i / 10) * 0.02 }) end
	check(e.crouch and near(e.crouch, DUCK, 0.03), "a crouch held still is learnt")

	-- Learnt: a reload, a lower weapon hold, a nod: none lowers it.
	local low = 99
	for i = 0, 200 do
		low = math.min(low, eye(e, { fraction = 1, head = DUCK - 0.8 * math.abs(math.sin(i / 20)), busy = i > 100 }))
	end
	for _ = 0, 100 do low = math.min(low, eye(e, { fraction = 1, head = DUCK - 0.5 })) end
	check(low > DUCK - 0.03, ("crouched, nothing on the body lowers the view (%.2f)"):format(low))
	check(near(eye(e, { fraction = 0, head = 0.4 }), STAND), "standing up brings it all the way back")
	y, jump = crouch(e)
	check(near(y, DUCK, 0.03) and jump < 0.3, "the next crouch is the same")
end

-- The first crouch made mid-reload: held, not following it; then learnt.
do
	local e = EyeHeight.New()
	local y = crouch(e, { busy = true, head = -0.5 })
	check(near(y, 1), ("a crouch while reloading takes the fixed height (%.2f)"):format(y))
	for _ = 0, 60 do y = eye(e, { fraction = 1, head = DUCK, busy = true }) end
	check(near(y, 1) and not e.crouch, "nothing is learnt from a body that is busy")
	for _ = 0, 60 do y = eye(e, { fraction = 1, head = DUCK }) end
	check(near(y, DUCK), "it is learnt once the reload is over")
end

-- Odd rigs: never further from the fixed heights than mv_camHeadRange; no
-- head at all: the fixed heights.
do
	check(near(eye(EyeHeight.New(), { rest = 9 }), 3), "a giant's head is held to the range")
	local e = EyeHeight.New()
	for _ = 0, 60 do eye(e, { fraction = 1, head = -4 }) end
	check(near(eye(e, { fraction = 1, head = -4 }), 0), "a crouch into the floor is held to the range")
	e = EyeHeight.New()
	local function bare(f)
		return EyeHeight.Target(e, { stand = 2, duck = 1, range = 1, fraction = f, now = 0, scale = 1 })
	end
	check(near(bare(0), 2) and near(bare(1), 1) and near(bare(0.5), 1.5), "no head: the fixed heights")
end

-- The look upward: bodies are passed, a real ceiling is met.
do
	local mine, theirs = { name = "mine" }, { name = "theirs" }
	local stack = { { at = 1, body = mine }, { at = 1.4, body = theirs }, { at = 1.9 } }
	local out = {}
	local function look()
		for _, thing in ipairs(stack) do
			if not (thing.body and out[thing.body]) then return { Instance = thing, at = thing.at } end
		end
	end
	local function bodyOf(thing) return thing.body end
	local hit = EyeHeight.Past(look, bodyOf, function(b) out[b] = true end)
	check(hit and hit.at == 1.9, "a low beam over two bodies is still a ceiling")
	check(out[mine] and out[theirs], "both bodies are left out from then on")
	table.remove(stack)
	check(EyeHeight.Past(look, bodyOf, function() end) == nil, "nothing over you but bodies: no ceiling")
	local casts = 0
	hit = EyeHeight.Past(function() casts = casts + 1 return { Instance = { body = mine } } end, bodyOf, function() end)
	check(hit == nil and casts <= 8, "a body that will not be left out is no ceiling, and is not looked past for ever")
end

-- Where Visuals measures the head: on an R6 rig (turned about X alone), with
-- the real functions. A nod and a head animation do not count; a crouch does.
do
	local V, C = {}, {}
	local function vec(y, z) return setmetatable({ X = 0, Y = y, Z = z }, V) end
	V.__div = function(a, n) return setmetatable({ X = a.X / n, Y = a.Y / n, Z = a.Z / n }, V) end
	Vector3 = { new = function(_, y, z) return vec(y, z) end }
	local function cf(y, z, a) return setmetatable({ y = y, z = z, a = a or 0 }, C) end
	local function at(c, y, z)
		return c.y + y * math.cos(c.a) - z * math.sin(c.a), c.z + y * math.sin(c.a) + z * math.cos(c.a)
	end
	C.__mul = function(a, b)
		if getmetatable(b) == V then return vec(at(a, b.Y, b.Z)) end
		local y, z = at(a, b.y, b.z)
		return cf(y, z, a.a + b.a)
	end
	C.__index = function(c, k)
		if k == "Position" then return vec(c.y, c.z) end
		if k == "Inverse" then
			return function() local y, z = at(cf(0, 0, -c.a), -c.y, -c.z) return cf(y, z, -c.a) end
		end
	end
	CFrame = { new = function() return cf(0, 0) end }

	local rig = { Name = "Puppet", kids = {} }
	local function add(name, class, props)
		local p = props
		p.Name, p.class = name, class
		function p.IsA(_, k) return k == class or (k == "BasePart" and class == "Part") end
		function p.FindFirstAncestorOfClass() return nil end
		function p.IsDescendantOf() return true end
		table.insert(rig.kids, p)
		return p
	end
	function rig.GetDescendants() return rig.kids end
	function rig.FindFirstChild(_, name)
		for _, k in ipairs(rig.kids) do if k.Name == name then return k end end
	end
	local rootPart = add("HumanoidRootPart", "Part", { Size = { X = 2, Y = 2, Z = 1 }, CFrame = cf(10, 0) })
	setmetatable(rootPart.Size, V)
	rig.PrimaryPart = rootPart
	local function limb(name, y) return add(name, "Part", { Size = setmetatable({ X = 1, Y = y, Z = 1 }, V) }) end
	local torso, head, leg = limb("Torso", 2), limb("Head", 1), limb("Left Leg", 2)
	local function joint(name, a, b, c0, c1)
		return add(name, "Motor6D", { Part0 = a, Part1 = b, C0 = c0, C1 = c1, Transform = cf(0, 0) })
	end
	local waist = joint("RootJoint", rootPart, torso, cf(0, 0), cf(0, 0))
	local neck = joint("Neck", torso, head, cf(1, 0), cf(-0.5, 0))
	joint("Left Hip", torso, leg, cf(-1, 0), cf(1, 0))
	local function solve()
		for _, j in ipairs(rig.kids) do
			if j.class == "Motor6D" then
				j.Part1.CFrame = j.Part0.CFrame * j.C0 * j.Transform * j.C1:Inverse()
				j.Part1.Position = j.Part1.CFrame.Position
			end
		end
	end
	rootPart.Position = rootPart.CFrame.Position
	solve()

	local f = assert(io.open(root .. "/src/ServerScriptService/Glacier1/Player/Visuals.luau"))
	local src = f:read("*a"); f:close()
	local from, to = src:find("local hipHeights = ", 1, true), src:find("local eyeKnown, eyeBody", 1, true)
	check(from and to, "Visuals still measures the head where this test looks for it")
	Config, State = {}, { baseSize = { Y = 5 } }
	local over = false        -- upside down (Player/Flip): what it measures is turned, so the same
	Flip = { Turn = function(at) return over and { Y = -at.Y } or at end }
	local standingEye, headOverRoot =
		assert(loadstring(src:sub(from, to - 1) .. "\nreturn standingEye, headOverRoot", "Visuals"))()

	check(near(standingEye(rig, 1), 2.1), ("standing, the eye is at the head of the rig at rest (%.2f)"):format(standingEye(rig, 1)))
	check(near(headOverRoot(rig), 1.5), "the head is over the root where the neck carries it")
	neck.Transform = cf(0, 0, math.rad(-56))
	solve()
	check(head.Position.Y - 10 < 1.4, "(a nod does sink the head)")
	check(near(headOverRoot(rig), 1.5), "looking up or down does not lower the eye")
	over = true
	check(near(headOverRoot(rig), -1.5), "(on its head, the head is that much lower)")
	over = false
	waist.Transform = cf(-0.9, 0, math.rad(-20))
	solve()
	check(headOverRoot(rig) < 0.6, "a crouch that lowers the torso does")
	check(near(standingEye(rig, 1), 2.1), "and leaves the standing height as it was")
end

if fails == 0 then print("eye height ok") end
os.exit(fails == 0 and 0 or 1)
