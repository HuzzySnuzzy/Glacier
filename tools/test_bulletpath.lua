-- tools/test_bulletpath.lua: ReplicatedStorage.GlacierModules.BulletPath -- the hitscan
-- trace and the flying round -- outside Roblox, against stand-in walls.
-- Run by tools/check_place.py; prints FAIL: lines.
--
--   lua5.1 tools/test_bulletpath.lua <repo root>

local root = arg[1] or "."

--=====================================================================
-- STAND-INS: Vector3, Random, Enum, RaycastParams, a workspace of boxes
--=====================================================================

local V3 = {}
V3.__index = function(v, k)
	if k == "Magnitude" then return math.sqrt(v.X * v.X + v.Y * v.Y + v.Z * v.Z) end
	if k == "Unit" then
		local m = math.sqrt(v.X * v.X + v.Y * v.Y + v.Z * v.Z)
		return setmetatable({ X = v.X / m, Y = v.Y / m, Z = v.Z / m }, V3)
	end
	return V3[k]
end
local function vec(x, y, z) return setmetatable({ X = x, Y = y, Z = z }, V3) end
V3.__add = function(a, b) return vec(a.X + b.X, a.Y + b.Y, a.Z + b.Z) end
V3.__sub = function(a, b) return vec(a.X - b.X, a.Y - b.Y, a.Z - b.Z) end
V3.__mul = function(a, b)
	if type(a) == "number" then return vec(b.X * a, b.Y * a, b.Z * a) end
	if type(b) == "number" then return vec(a.X * b, a.Y * b, a.Z * b) end
	return vec(a.X * b.X, a.Y * b.Y, a.Z * b.Z)
end
V3.__div = function(a, b) return vec(a.X / b, a.Y / b, a.Z / b) end
V3.__unm = function(a) return vec(-a.X, -a.Y, -a.Z) end
V3.__eq = function(a, b) return a.X == b.X and a.Y == b.Y and a.Z == b.Z end
function V3.Dot(a, b) return a.X * b.X + a.Y * b.Y + a.Z * b.Z end
function V3.Cross(a, b) return vec(a.Y * b.Z - a.Z * b.Y, a.Z * b.X - a.X * b.Z, a.X * b.Y - a.Y * b.X) end
function V3.Lerp(a, b, t) return a + (b - a) * t end
Vector3 = { new = vec, zero = vec(0, 0, 0), one = vec(1, 1, 1),
	xAxis = vec(1, 0, 0), yAxis = vec(0, 1, 0), zAxis = vec(0, 0, 1) }

Random = { new = function(seed)
	local state = math.floor(tonumber(seed) or 0) % 2147483647
	if state <= 0 then state = state + 2147483646 end
	local r = {}
	function r:NextNumber(a, b)
		state = (state * 16807) % 2147483647
		local u = state / 2147483647
		if a then return a + (b - a) * u end
		return u
	end
	return r
end }

local function enumOf() return setmetatable({}, { __index = function(_, k) return k end }) end
Enum = { Material = enumOf(), RaycastFilterType = { Exclude = "Exclude", Include = "Include" } }

RaycastParams = { new = function()
	return { FilterType = "Exclude", FilterDescendantsInstances = {}, IgnoreWater = false }
end }

math.clamp = math.clamp or function(x, lo, hi) return math.max(lo, math.min(hi, x)) end

table.clone = table.clone or function(t)
	local out = {}
	for k, v in pairs(t) do out[k] = v end
	return out
end

-- The world: axis-aligned boxes { min, max, material, inst }.
local walls = {}
local function wall(name, minV, maxV, material)
	local inst = { Name = name }
	function inst:IsA(c) return c == "BasePart" end
	function inst:FindFirstChildOfClass() return nil end
	function inst:GetAttribute() return nil end
	local w = { min = minV, max = maxV, material = material, inst = inst }
	table.insert(walls, w)
	return w
end

local function listed(list, inst)
	for _, x in ipairs(list) do if x == inst then return true end end
	return false
end

-- A ray against one box: distance along `dir` (not unit) as a fraction, and
-- the face's normal.
local function rayBox(o, d, w)
	local tmin, tmax = -math.huge, math.huge
	local normal = nil
	for _, axis in ipairs({ "X", "Y", "Z" }) do
		if math.abs(d[axis]) < 1e-12 then
			if o[axis] < w.min[axis] or o[axis] > w.max[axis] then return nil end
		else
			local t1 = (w.min[axis] - o[axis]) / d[axis]
			local t2 = (w.max[axis] - o[axis]) / d[axis]
			local n1 = vec(axis == "X" and -1 or 0, axis == "Y" and -1 or 0, axis == "Z" and -1 or 0)
			local n2 = -n1
			if t1 > t2 then t1, t2, n1, n2 = t2, t1, n2, n1 end
			if t1 > tmin then tmin, normal = t1, n1 end
			if t2 < tmax then tmax = t2 end
			if tmin > tmax then return nil end
		end
	end
	if tmax < 0 or tmin < 0 or tmin > 1 then return nil end
	return tmin, normal
end

workspace = {}
-- As Roblox: a ray longer than its limit finds nothing.
local RAY_LIMIT = 15000
function workspace:Raycast(origin, dir, params)
	if dir.Magnitude > RAY_LIMIT then return nil end
	local best, bestT, bestN = nil, math.huge, nil
	for _, w in ipairs(walls) do
		if not (params.IgnoreWater and w.material == "Water") then
		local include = params.FilterType == "Include"
		local inList = listed(params.FilterDescendantsInstances, w.inst)
		if (include and inList) or (not include and not inList) then
			local t, n = rayBox(origin, dir, w)
			if t and t < bestT then best, bestT, bestN = w, t, n end
		end
		end
	end
	if not best then return nil end
	local pos = origin + dir * bestT
	return { Position = pos, Normal = bestN, Material = best.material, Instance = best.inst,
		Distance = (dir * bestT).Magnitude }
end

local Config = { Values = { sv_penetration = true, sv_penetration_scale = 1, sv_ricochet = true,
	sv_ricochet_scale = 1, sv_penetration_body = 2.5, sv_collateral_max = 5,
	sv_ballistics = true, sv_bullet_speed = 2200, sv_bullet_drop = 1,
	-- No drag unless a test asks: the flight tests below check the plain arc.
	sv_bullet_drag = 0 } }
-- (The engine's modules sit in ReplicatedStorage.GlacierModules.)
local rsStub
rsStub = { WaitForChild = function(_, name) if name == "GlacierModules" then return rsStub end return "ConfigModule" end }
game = { GetService = function() return rsStub end }
local realRequire = require
require = function(m) if m == "ConfigModule" then return Config end return realRequire(m) end

-- Luau's compound assignment, for Lua 5.1.
local function luau(src)
	src = src:gsub("([%a_][%w_%.]*)%s*([%+%-%*/])=%s*([^\n]*)", function(lhs, op, rest)
		local body, tail = rest:match("^(.-)(%s+end%s*)$")
		if not body then body, tail = rest, "" end
		return lhs .. " = " .. lhs .. " " .. op .. " (" .. body .. ")" .. tail
	end)
	return src
end
local f = assert(io.open(root .. "/src/ReplicatedStorage/GlacierModules/BulletPath.luau"))
local chunk = assert(loadstring(luau(f:read("*a")), "BulletPath"))
f:close()
local BulletPath = chunk()

--=====================================================================
-- TESTS
--=====================================================================

local failures = 0
local function check(cond, msg)
	if not cond then
		failures = failures + 1
		print("FAIL: " .. msg)
	end
end
local function near(a, b, tol) return math.abs(a - b) <= (tol or 1e-6) end

local G = 72.7
local function params() return RaycastParams.new() end
local rifle = { range = 1000, slot = "primary", damage = 33, penetration = 2.5 }

-- 1. Open air: it drops as a body falls, and ends at its range.
do
	walls = {}
	local fl = BulletPath.NewFlight(vec(0, 100, 0), vec(2200, 0, 0), rifle, params(), 1)
	local steps, lastSegs = 0, nil
	while not fl.done and steps < 10000 do
		lastSegs = BulletPath.StepFlight(fl, G)
		steps = steps + 1
		if steps == 30 then
			local t = 30 * BulletPath.FLIGHT_STEP
			check(near(fl.pos.Y, 100 - 0.5 * G * t * t, 1e-6), ("drop after %.3fs is %.6f, not %.6f"):format(t, 100 - fl.pos.Y, 0.5 * G * t * t))
			check(near(fl.pos.X, 2200 * t, 1e-6), "it keeps its speed across")
		end
	end
	check(fl.done, "a flight in the open ends")
	check(near(fl.travelled, 1000, 0.01), ("it ends at its range (travelled %.3f)"):format(fl.travelled))
	check(lastSegs and lastSegs[#lastSegs] and lastSegs[#lastSegs].kind == "end", "its last stretch is \"end\"")
end

-- 2. Its life runs out before its range.
do
	walls = {}
	local fl = BulletPath.NewFlight(vec(0, 0, 0), vec(100, 0, 0), { range = 1000, bullet = { life = 0.1, drop = 0 } }, params(), 1)
	while not fl.done do BulletPath.StepFlight(fl, G) end
	check(fl.age >= 0.1 - 1e-9 and fl.age < 0.1 + BulletPath.FLIGHT_STEP * 1.01, "it lasts its life")
	check(near(fl.pos.Y, 0), "drop = 0 flies straight")
end

-- 3. A concrete wall stops it.
do
	walls = {}
	wall("Concrete", vec(50, -10, -10), vec(60, 10, 10), "Concrete")
	local fl = BulletPath.NewFlight(vec(0, 0, 0), vec(500, 0, 0), rifle, params(), 1)
	local kinds = {}
	while not fl.done do
		for _, seg in ipairs(BulletPath.StepFlight(fl, 0)) do table.insert(kinds, seg.kind) end
	end
	check(kinds[#kinds] == "stop", "a thick concrete wall stops it (last: " .. tostring(kinds[#kinds]) .. ")")
	check(near(fl.pos.X, 50, 1e-6), "it stops at the wall's face")
end

-- 3b. A LOOSE thing (a gun on the floor): straight through, pushed once.
do
	walls = {}
	local gun = wall("Gun", vec(50, -1, -1), vec(51, 1, 1), "Metal")
	function gun.inst:GetAttribute(name) return name == "GlacierLoose" or nil end
	wall("Concrete", vec(80, -10, -10), vec(90, 10, 10), "Concrete")
	local pushed = {}
	BulletPath.OnLoose = function(model, at, dir) table.insert(pushed, { model = model, at = at, dir = dir }) end
	local fl = BulletPath.NewFlight(vec(0, 0, 0), vec(500, 0, 0), rifle, params(), 1)
	while not fl.done do BulletPath.StepFlight(fl, 0) end
	BulletPath.OnLoose = nil
	check(#pushed == 1 and pushed[1].model == gun.inst, "a loose thing is pushed once (" .. #pushed .. ")")
	check(#pushed == 1 and near(pushed[1].at.X, 50, 1e-6), "where the round met it")
	check(near(fl.pos.X, 80, 1e-6), "and the round goes on to the wall behind it")
end

-- 3c. A PLAYER CLIP (a prop's walking box): rounds go straight through.
do
	walls = {}
	local clip = wall("Clip", vec(40, -5, -5), vec(60, 5, 5), "Plastic")
	function clip.inst:GetAttribute(name) return name == "PlayerClip" or nil end
	wall("Concrete", vec(80, -10, -10), vec(90, 10, 10), "Concrete")
	local fl = BulletPath.NewFlight(vec(0, 0, 0), vec(500, 0, 0), rifle, params(), 1)
	local kinds = {}
	while not fl.done do
		for _, seg in ipairs(BulletPath.StepFlight(fl, 0)) do table.insert(kinds, seg.kind) end
	end
	check(near(fl.pos.X, 80, 1e-6), "a player clip doesn't stop a round (stopped at " .. tostring(fl.pos.X) .. ")")
end

-- 4. A thin plank: through it, and on.
do
	walls = {}
	wall("Plank", vec(50, -10, -10), vec(50.5, 10, 10), "WoodPlanks")
	local fl = BulletPath.NewFlight(vec(0, 0, 0), vec(500, 0, 0), { range = 100, slot = "primary", damage = 33, penetration = 2.5 }, params(), 1)
	local pierced = false
	while not fl.done do
		for _, seg in ipairs(BulletPath.StepFlight(fl, 0)) do
			if seg.kind == "pierce" then
				pierced = true
				check(seg.exit and near(seg.exit.X, 50.5, 1e-6), "it comes out the far side")
			end
		end
	end
	check(pierced, "a rifle goes through a plank")
	check(fl.travelled >= 99.9, "and carries on to its range")
	check(fl.mult < 1, "and loses some damage doing it")
	-- The same through the hitscan trace.
	local segs = BulletPath.Trace(vec(0, 0, 0), vec(1, 0, 0), 100, { range = 100, slot = "primary", damage = 33, penetration = 2.5 }, params(), 1)
	check(#segs == 2 and segs[1].kind == "pierce" and segs[2].kind == "end", "the hitscan trace: pierce, then end")
end

-- 4b. A very long reach (a railgun's 100,000): past Roblox's ray limit, it
-- is cast in pieces and still finds what is in the way, near or far.
do
	walls = {}
	wall("Near", vec(30, -2, -2), vec(31, 2, 2), "Concrete")
	local stats = { range = 100000, slot = "primary", damage = 550, penetration = 0 }
	local segs = BulletPath.Trace(vec(0, 0, 0), vec(1, 0, 0), 100000, stats, params(), 1)
	local last = segs[#segs]
	check(last and last.hit and near(last.to.X, 30, 1e-6), "a 100,000-stud reach hits a wall 30 studs off")
	walls = {}
	wall("Far", vec(23000, -2, -2), vec(23001, 2, 2), "Concrete")
	segs = BulletPath.Trace(vec(0, 0, 0), vec(1, 0, 0), 100000, stats, params(), 1)
	last = segs[#segs]
	check(last and last.hit and near(last.to.X, 23000, 1e-3), "and one 23,000 studs off")
	check(#segs == 2 and segs[1].kind == "fly", "the clear air before it is one stretch")
	walls = {}
	segs = BulletPath.Trace(vec(0, 0, 0), vec(1, 0, 0), 100000, stats, params(), 1)
	last = segs[#segs]
	check(last and not last.hit and near(last.to.X, 100000, 1e-3), "with nothing in the way it flies its whole reach")
end

-- 4c. A thin floor laid on a thick slab (touching): through the floor, and
-- stopped by the slab -- not through both for the price of the floor.
do
	walls = {}
	wall("Floor", vec(-50, -0.2, -50), vec(50, 0, 50), "WoodPlanks")
	wall("Slab", vec(-50, -4.2, -50), vec(50, -0.2, 50), "Concrete")
	local dir = vec(1, -1, 0)
	dir = dir / dir.Magnitude
	local segs = BulletPath.Trace(vec(0, 5, 0), dir, 100,
		{ range = 100, slot = "primary", damage = 33, penetration = 2.5 }, params(), 1)
	local kinds = {}
	for _, seg in ipairs(segs) do table.insert(kinds, seg.kind .. (seg.hit and (":" .. seg.hit.Instance.Name) or "")) end
	check(segs[1] and segs[1].kind == "pierce" and segs[1].hit.Instance.Name == "Floor", "it pierces the floor")
	local last = segs[#segs]
	check(last and last.hit and last.hit.Instance.Name == "Slab",
		"and meets the slab under it (got " .. table.concat(kinds, " > ") .. ")")
end

-- 4d. Into water: a splash at the surface, on under it at half damage --
-- through to a body below -- and stopped within sv_water_bullet_reach.
do
	Config.Values.sv_water_bullet_reach = 6
	walls = {}
	wall("Pool", vec(-50, -20, -50), vec(50, 0, 50), "Water")
	local down = vec(0, -1, 0)
	local stats = { range = 100, slot = "primary", damage = 33, penetration = 2.5 }
	local segs = BulletPath.Trace(vec(0, 10, 0), down, 100, stats, params(), 1)
	check(segs[1] and segs[1].kind == "water" and near(segs[1].to.Y, 0, 1e-6), "a round splashes in at the surface")
	local last = segs[#segs]
	check(last and near(last.to.Y, -6, 1e-3), "and stops 6 studs under it (got " .. tostring(last and last.to.Y) .. ")")
	check(last and near(last.mult, 0.5, 1e-6), "at half damage")
	wall("Rock", vec(-50, -4, -50), vec(50, -3, 50), "Rock")
	segs = BulletPath.Trace(vec(0, 10, 0), down, 100, stats, params(), 1)
	local metRock = false
	for _, seg in ipairs(segs) do
		if seg.hit and seg.hit.Instance.Name == "Rock" then metRock = true end
	end
	check(metRock, "it hits what is under the surface, within reach")
	Config.Values.sv_water_bullet_reach = 0
	walls = {}
	wall("Pool", vec(-50, -20, -50), vec(50, 0, 50), "Water")
	segs = BulletPath.Trace(vec(0, 10, 0), down, 100, stats, params(), 1)
	check(#segs == 1 and segs[1].hit and segs[1].hit.Instance.Name == "Pool", "reach 0: water stops it")
	Config.Values.sv_water_bullet_reach = 6
end

-- 4e. AIR DRAG: it slows as it flies; the same end point however finely
-- it is stepped (the server's long steps, a screen's short ones); and over
-- the same distance it has dropped more than without.
do
	walls = {}
	local function fly(dragShare, stepDt, seconds, gravity)
		local stats = { range = 100000, slot = "primary", damage = 30, bullet = { drag = dragShare, drop = 1, life = 30 } }
		local f = BulletPath.NewFlight(vec(0, 0, 0), vec(1000, 0, 0), stats, params(), 1)
		local steps = math.floor(seconds / stepDt + 0.5)
		for _ = 1, steps do BulletPath.StepFlight(f, gravity, stepDt) end
		return f
	end
	local f = fly(0.2, 1 / 120, 1, 0)
	check(near(f.vel.X, 800, 1e-6), "drag 0.2: 80% of its speed after a second (got " .. f.vel.X .. ")")
	local fine, coarse = fly(0.3, 1 / 120, 1, 72.7), fly(0.3, 1 / 20, 1, 72.7)
	check(near(fine.pos.X, coarse.pos.X, 1e-6) and near(fine.pos.Y, coarse.pos.Y, 1e-6),
		"stepped finely or coarsely, it ends in the same place")
	-- The drop where it has gone 500 studs along: more with drag.
	local function dropAt(dragShare)
		local stats = { range = 100000, slot = "primary", damage = 30, bullet = { drag = dragShare, drop = 1, life = 30 } }
		local g = BulletPath.NewFlight(vec(0, 0, 0), vec(1000, 0, 0), stats, params(), 1)
		while g.pos.X < 500 do BulletPath.StepFlight(g, 72.7, 1 / 120) end
		return -g.pos.Y
	end
	local plain, dragged = dropAt(0), dropAt(0.4)
	check(dragged > plain * 1.1, ("over 500 studs it drops more with drag (%.2f against %.2f)"):format(dragged, plain))
end

-- 5. Grazing metal with a sure ricochet: it glances off, slower.
do
	walls = {}
	wall("Floor", vec(-1000, -5, -1000), vec(1000, 0, 1000), "Metal")
	local stats = { range = 1000, slot = "primary", damage = 33, penetration = 0,
		ricochet = { chance = 1, maxAngle = 89, bounces = 1, spread = 0, damage = 0.5 }, bullet = { drop = 0 } }
	local fl = BulletPath.NewFlight(vec(0, 5, 0), vec(1000, -100, 0), stats, params(), 7)
	local bounced = false
	while not fl.done and not bounced do
		for _, seg in ipairs(BulletPath.StepFlight(fl, 0)) do
			if seg.kind == "ricochet" then bounced = true end
		end
	end
	check(bounced, "a grazing round off metal ricochets")
	check(fl.vel.Y > 0, "it comes off upward")
	check(near(fl.vel.Magnitude, vec(1000, -100, 0).Magnitude * 0.7, 1e-6), "at 0.7 of its speed")
end

-- 6. The same shot twice: the same flight, step for step.
do
	walls = {}
	wall("Plank", vec(80, -10, -10), vec(80.3, 10, 10), "Wood")
	wall("Metal", vec(-1000, -5, -1000), vec(1000, -4, 1000), "Metal")
	local stats = { range = 600, slot = "primary", damage = 33, ricochet = { chance = 0.5 } }
	local a = BulletPath.NewFlight(vec(0, 2, 0), vec(1800, -40, 30), stats, params(), 4242)
	local b = BulletPath.NewFlight(vec(0, 2, 0), vec(1800, -40, 30), stats, params(), 4242)
	local same = true
	while not a.done or not b.done do
		BulletPath.StepFlight(a, G)
		BulletPath.StepFlight(b, G)
		if not (a.pos == b.pos) or a.done ~= b.done then same = false break end
	end
	check(same, "two flights of one shot agree at every step")
end

-- 6b. The server's long steps land on the same curve as the screens' short ones.
do
	walls = {}
	local fine = BulletPath.NewFlight(vec(0, 50, 0), vec(2000, 30, -50), rifle, params(), 3)
	local coarse = BulletPath.NewFlight(vec(0, 50, 0), vec(2000, 30, -50), rifle, params(), 3)
	for _ = 1, 24 do BulletPath.StepFlight(fine, G) end   -- 0.2 s in 1/120 steps
	for _ = 1, 4 do BulletPath.StepFlight(coarse, G, 1 / 20) end   -- 0.2 s in 1/20 steps
	check((fine.pos - coarse.pos).Magnitude < 1e-6, ("long steps end on the same curve (off by %.2e)"):format((fine.pos - coarse.pos).Magnitude))
	check((fine.vel - coarse.vel).Magnitude < 1e-6, "and at the same speed")
	-- Into a wall: both stop at it.
	walls = {}
	wall("Concrete", vec(300, -100, -100), vec(320, 200, 100), "Concrete")
	fine = BulletPath.NewFlight(vec(0, 50, 0), vec(2000, 30, 0), rifle, params(), 3)
	coarse = BulletPath.NewFlight(vec(0, 50, 0), vec(2000, 30, 0), rifle, params(), 3)
	while not fine.done do BulletPath.StepFlight(fine, G) end
	while not coarse.done do BulletPath.StepFlight(coarse, G, 1 / 20) end
	check(near(fine.pos.X, 300) and near(coarse.pos.X, 300), "both stop at the wall")
	check(math.abs(fine.pos.Y - coarse.pos.Y) < 0.05, ("within a corner-cut of each other (%.4f)"):format(math.abs(fine.pos.Y - coarse.pos.Y)))
end

-- 7. What flies.
do
	check(BulletPath.Ballistic({ range = 500, slot = "primary" }), "a gun flies")
	check(not BulletPath.Ballistic({ range = 6, slot = "melee" }), "a blade does not")
	check(BulletPath.Blade({ range = 7, slot = "melee" }) and BulletPath.Blade({ range = 5 }), "a pick is swung: no streak")
	check(not BulletPath.Blade({ range = 500 }) and not BulletPath.Blade({ slot = "melee", projectile = {} }) and not BulletPath.Blade(nil), "a gun, a thrown knife: not")
	check(not BulletPath.Ballistic({ range = 500, ballistic = false }), "ballistic = false does not")
	check(not BulletPath.Ballistic({ range = 500, projectile = {} }), "a thrown projectile does not (it has its own)")
	Config.Values.sv_ballistics = false
	check(not BulletPath.Ballistic({ range = 500, slot = "primary" }), "sv_ballistics 0: nothing flies")
	Config.Values.sv_ballistics = true
	local speed, drop = BulletPath.BulletOf({ bullet = { speed = 3000, drop = 0.5 } })
	check(speed == 3000 and drop == 0.5, "a weapon's own speed and drop")
	speed, drop = BulletPath.BulletOf({})
	check(speed == 2200 and drop == 1, "the defaults")
end

-- 8. Scopes (ReplicatedStorage.GlacierModules.WeaponScope).
do
	local sf = assert(io.open(root .. "/src/ReplicatedStorage/GlacierModules/WeaponScope.luau"))
	local WeaponScope = assert(loadstring(luau(sf:read("*a")), "WeaponScope"))()
	sf:close()
	check(WeaponScope.Of({}) == nil, "no scope table: no scope")
	local sniper = WeaponScope.Of({ scope = { zoom = { 40, 15 }, overlay = true } })
	check(sniper and #sniper.levels == 2 and sniper.levels[2] == 15, "zoom levels are read")
	check(sniper.hideViewmodel == true and sniper.spread == 0.25, "an overlay scope hides the gun and tightens the spread")
	local dot = WeaponScope.Of({ scope = { zoom = 55 } })
	check(dot and dot.levels[1] == 55 and dot.hideViewmodel == false, "one zoom number; a red dot keeps the gun in view")
	check(WeaponScope.SpreadScale({ scope = { hipSpread = 4 } }, false) == 4, "out of the scope: hipSpread")
	check(WeaponScope.SpreadScale({}, true) == 1, "no scope: spread unchanged")
	check(WeaponScope.Of({ scope = { zoom = 500 } }).levels[1] == 120, "a zoom is kept to 120 or less")
	check(sniper.sideBars == true and WeaponScope.Of({ scope = { sideBars = false } }).sideBars == false,
		"side bars: on unless the weapon turns them off")

	-- Aiming down the sights: a gun's own `ads`, or every gun with sv_ads.
	local savedTypeof = typeof
	typeof = typeof or type
	local gun = { fireRate = 600, slot = "primary" }
	check(WeaponScope.Of(gun) == nil, "sv_ads off: a gun with no scope has none")
	local own = WeaponScope.Of({ fireRate = 600, ads = { zoom = 50 } })
	check(own and own.ads == true and own.levels[1] == 50 and own.overlay == false and own.hideViewmodel == false,
		"a gun's own ads: a zoom, no picture, the gun stays")
	Config.Values.sv_ads = true
	local aimed = WeaponScope.Of(gun)
	check(aimed and aimed.ads == true and aimed.spread < 1, "sv_ads on: every gun aims, tighter")
	check(WeaponScope.Of({ fireRate = 1, slot = "melee" }) == nil, "a knife does not aim")
	check(WeaponScope.Of({ fireRate = 1, throwable = {} }) == nil, "a grenade does not aim")
	check(WeaponScope.Of({ fireRate = 100, slot = "any", range = 5 }) == nil, "nor do fists")
	check(WeaponScope.Of({ fireRate = 60, slot = "any", shield = {} }) == nil, "nor a shield")
	check(WeaponScope.Of({ fireRate = 70, range = 120 }) ~= nil, "a shotgun does")
	check(WeaponScope.Of({ fireRate = 600, ads = false }) == nil, "ads = false: never")
	check(WeaponScope.Of({ fireRate = 600, scope = { zoom = 30, overlay = true } }).ads == nil,
		"a gun with a scope keeps its scope")
	check(WeaponScope.Aimed(gun, true) ~= nil and WeaponScope.Aimed(gun, false) == nil,
		"an aimed shot has its aim settings; a hip shot none")
	check(WeaponScope.SpreadScale(gun, true) == 1 and aimed.spread == 0 and aimed.moveSpread == 1,
		"aimed: on the sights standing, moving still throws it (worked out by Recoil.inaccuracy)")
	Config.Values.sv_ads = nil
	typeof = savedTypeof
end

-- 9. Impact effects: every surface's numbers make valid emitters (a range
-- the wrong way round errors in the game), and every material names one.
do
	local savedColor3, savedTypeof = Color3, typeof
	typeof = typeof or type
	Color3 = Color3 or { fromRGB = function(r, g, b) return { r = r, g = g, b = b } end }
	local ef = assert(io.open(root .. "/src/ReplicatedStorage/GlacierModules/ImpactEffects.luau"))
	local Impact = assert(loadstring(luau(ef:read("*a")), "ImpactEffects"))()
	ef:close()
	local function ordered(v, what)
		if v == nil then return end
		if type(v) == "number" then return end
		check(type(v) == "table" and type(v[1]) == "number", what .. " is a number or { min, max }")
		if type(v) == "table" and type(v[2]) == "number" then
			check(v[1] <= v[2], what .. " runs min to max")
		end
	end
	check(Impact.Surfaces.default ~= nil and Impact.Surfaces.flesh ~= nil, "default and flesh surfaces exist")
	for name, def in pairs(Impact.Surfaces) do
		check(type(def.emit) == "table" and #def.emit > 0, name .. " throws something")
		for i, spec in ipairs(def.emit or {}) do
			local tag = ("%s emitter %d"):format(name, i)
			check(type(spec.texture) == "string" and spec.texture ~= "", tag .. " has a texture")
			check((tonumber(spec.count) or 0) > 0, tag .. " has a count")
			ordered(spec.life, tag .. " life")
			ordered(spec.speed, tag .. " speed")
			ordered(spec.spin, tag .. " spin")
			check(spec.spread == nil or (spec.spread >= 0 and spec.spread <= 180), tag .. " spread is 0..180")
		end
	end
	for material, surface in pairs(Impact.MATERIALS) do
		check(Impact.Surfaces[surface] ~= nil, material .. " names a surface that exists")
	end
	check(Impact.SurfaceOf("Concrete") == "concrete" and Impact.SurfaceOf("Nothing") == "default"
		and Impact.SurfaceOf(nil, true) == "flesh", "SurfaceOf: listed, unlisted, a body")
	Color3, typeof = savedColor3, savedTypeof
end

print(("bulletpath: %d failures"):format(failures))
os.exit(failures == 0 and 0 or 1)
