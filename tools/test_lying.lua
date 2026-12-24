-- tools/test_lying.lua: a body going prone, diving and going down (Player/
-- Lying, the real module), outside Roblox: never tipped over by the engine
-- and by its animation both, so never on its head. Run by
-- tools/check_place.py; prints FAIL: lines.
--
--   lua5.1 tools/test_lying.lua <repo root>

local root = arg[1] or "."
local bad, n = 0, 0
local function check(ok, what) n = n + 1 if not ok then bad = bad + 1 print("FAIL: " .. what) end end
math.clamp = math.clamp or function(v, a, b) return math.max(a, math.min(b, v)) end

-- Places and turns, as Roblox has them: nine numbers by rows, and a position.
local V, C = {}, {}
local function vec(x, y, z) return setmetatable({ X = x, Y = y, Z = z }, V) end
V.__index = { Dot = function(a, b) return a.X * b.X + a.Y * b.Y + a.Z * b.Z end }
local function cf(p, r) return setmetatable({ p = p, r = r }, C) end
local function turn(r, v)
	return vec(r[1] * v.X + r[2] * v.Y + r[3] * v.Z, r[4] * v.X + r[5] * v.Y + r[6] * v.Z, r[7] * v.X + r[8] * v.Y + r[9] * v.Z)
end
C.__index = function(c, k)
	if k == "Position" then return c.p end
	if k == "UpVector" then return vec(c.r[2], c.r[5], c.r[8]) end
	if k == "Inverse" then
		return function(o)
			local r = o.r
			local t = { r[1], r[4], r[7], r[2], r[5], r[8], r[3], r[6], r[9] }
			local q = turn(t, o.p)
			return cf(vec(-q.X, -q.Y, -q.Z), t)
		end
	end
end
C.__mul = function(a, b)
	if getmetatable(b) == V then local q = turn(a.r, b) return vec(q.X + a.p.X, q.Y + a.p.Y, q.Z + a.p.Z) end
	local out = {}
	for i = 0, 2 do for j = 1, 3 do out[i * 3 + j] = a.r[i * 3 + 1] * b.r[j] + a.r[i * 3 + 2] * b.r[3 + j] + a.r[i * 3 + 3] * b.r[6 + j] end end
	return cf(a * b.p, out)
end
CFrame = { new = function(x, y, z) return cf(vec(x or 0, y or 0, z or 0), { 1, 0, 0, 0, 1, 0, 0, 0, 1 }) end,
	Angles = function(x) return cf(vec(0, 0, 0), { 1, 0, 0, 0, math.cos(x), -math.sin(x), 0, math.sin(x), math.cos(x) }) end }

local Lying = assert(loadfile(root .. "/src/ServerScriptService/Glacier1/Player/Lying.luau"))()
local HIP, DT = 3, 1 / 60

-- An R6 body's root joint (its axes turned, as Roblox builds it), with an
-- animation laying the torso `deg` over and `drop` studs down from the root.
local AXES = cf(vec(0, 0, 0), { -1, 0, 0, 0, 0, 1, 0, 1, 0 })
local function joint(deg, drop)
	local want = CFrame.new(0, -(drop or 0), 0) * CFrame.Angles(math.rad(deg or 0))
	return { C0 = AXES, C1 = AXES, Transform = AXES:Inverse() * want * AXES }
end
-- What is seen: how far over the torso is (180: on its head), and its height
-- off the floor.
local function seen(pitch, height, j)
	local body = CFrame.new(0, height or HIP, 0) * CFrame.Angles(pitch) * (j.C0 * j.Transform * j.C1:Inverse())
	return math.deg(math.acos(math.clamp(body.UpVector.Y, -1, 1))), body.Position.Y, body
end

-- `sec` of it with an animation that blends in over `fade` to `deg` / `drop`
-- (0: it has none). Gives the most it was over, the lowest it was, the end.
local function go(s, sec, lying, downed, deg, drop, fade, from)
	local most, low, jump, last, over, y = 0, math.huge, 0, nil, nil, nil
	for i = 1, math.floor(sec / DT + 0.5) do
		local k = math.min(i * DT / (fade or 0.15), 1)
		k = from == "out" and 1 - k or k
		local j = joint(deg * k, drop * k)
		local pitch, height = Lying.Step(s, DT, lying, downed, j, 1, HIP)
		over, y = seen(pitch, height, j)
		most, low = math.max(most, over), math.min(low, y)
		if last then jump = math.max(jump, math.abs(y - last)) end
		last = y
	end
	return { most = most, low = low, jump = jump, over = over, y = y }
end

-- A DIVE, the prone animation lying the body down itself.
local s = Lying.New()
local r = go(s, 0.35, true, false, -90, 2.4)
check(r.most < 95, ("diving, never past lying flat: %.0f degrees"):format(r.most))
check(r.over > 80 and r.over < 95, ("flat out by the landing: %.0f"):format(r.over))
check(r.low > 0.1, ("nor through the floor: %.2f"):format(r.low))
check(r.jump < 0.5, ("and down smoothly: %.2f studs in a frame at the most"):format(r.jump))
-- Landed: prone, lying the same, and it stays so.
r = go(s, 2, true, false, -90, 2.4, 0.001)
check(r.most < 95 and math.abs(r.over - 90) < 1 and math.abs(r.y - 0.55) < 0.05, ("landed, on its front on the floor: %.0f degrees, %.2f up"):format(r.over, r.y))
-- And up.
r = go(s, 1, false, false, -90, 2.4, 0.15, "out")
check(r.most < 95 and r.over < 1, ("up again, never over the top: %.0f"):format(r.most))

-- However quick or slow the animation blends in, whatever it was made at.
for _, fade in ipairs({ 0.001, 0.05, 0.3, 1 }) do
	for _, deg in ipairs({ -70, -80, -90, -95 }) do
		local got = go(Lying.New(), 1.5, true, false, deg, 2.4, fade)
		check(got.most < 100 and got.over > 60, ("an animation of %d degrees over %.2f s: %.0f at the most, %.0f after"):format(-deg, fade, got.most, got.over))
	end
end

-- NONE OF ITS OWN: the engine tips it, all the way.
s = Lying.New()
r = go(s, 2, true, false, 0, 0)
check(math.abs(r.over - 80) < 1 and math.abs(r.y - 0.8) < 0.05, ("with none, the engine's: %.0f degrees, %.2f up"):format(r.over, r.y))
local _, _, body = seen(Lying.Step(s, DT, true, false, joint(0), 1, HIP), 0.8, joint(0))
check(body.r[8] < -0.9, "face down: the head forward")
-- (An idle that leans a little is not lying down.)
r = go(Lying.New(), 2, true, false, -6, 0.05)
check(r.over > 80 and r.over < 90, ("a lean in the pose under it changes nothing: %.0f"):format(r.over))

-- A LAST STAND: on its back, propped up; from prone to it and back.
s = Lying.New()
r = go(s, 2, true, true, 0, 0)
check(math.abs(r.over - 55) < 1 and math.abs(r.y - 1.15) < 0.05, ("down: propped up on its back: %.0f degrees, %.2f up"):format(r.over, r.y))
r = go(s, 2, true, false, -90, 2.4)
check(r.most < 95 and math.abs(r.y - 0.55) < 0.05, ("and onto its front: %.0f at the most"):format(r.most))

-- A body twice the size.
s = Lying.New()
local _, height
for _ = 1, 200 do _, height = Lying.Step(s, DT, true, false, joint(0), 2, HIP * 2) end
check(math.abs(height - 1.6) < 0.05, "scaled with the body")
-- A rig with no such joint.
check(Lying.Step(Lying.New(), DT, true, false, nil, 1, HIP) < 0, "no joint to read: tipped by the engine")

-- WHERE IT IS USED: a dive is lying down like any other.
local f = assert(io.open(root .. "/src/ServerScriptService/Glacier1/Player/Visuals.luau"))
local src = f:read("*a")
f:close()
check(src:find("local lying = State.isDiving or State.isProne", 1, true) and src:find("Lying.Step(lie, deltaTime, lying, ", 1, true), "Visuals puts the dive through it")

print(("lying down: %d checks, %d bad"):format(n, bad))
os.exit(bad == 0 and 0 or 1)
