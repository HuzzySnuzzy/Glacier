-- lua5.1 tools/test_npcsteer.lua [repo root]
--
-- Runs the real SlipRound (Glacier1/SlipRound.luau) in a small world of upright
-- boxes: what an NPC heads for when something stands in its way.

local root = (arg and arg[1]) or "."
local fails, checks = 0, 0
local function check(ok, what)
	checks = checks + 1
	if not ok then fails = fails + 1 print("FAIL: " .. what) end
end

-- Vectors.
local V, vm = {}, {}
local function vec(x, y, z) return setmetatable({ X = x or 0, Y = y or 0, Z = z or 0 }, vm) end
function V.Dot(a, b) return a.X * b.X + a.Y * b.Y + a.Z * b.Z end
vm.__index = function(v, k)
	if k == "Magnitude" then return math.sqrt(v.X * v.X + v.Y * v.Y + v.Z * v.Z) end
	if k == "Unit" then return v / v.Magnitude end
	return V[k]
end
vm.__add = function(a, b) return vec(a.X + b.X, a.Y + b.Y, a.Z + b.Z) end
vm.__sub = function(a, b) return vec(a.X - b.X, a.Y - b.Y, a.Z - b.Z) end
vm.__unm = function(a) return vec(-a.X, -a.Y, -a.Z) end
vm.__mul = function(a, b)
	if type(a) == "number" then a, b = b, a end
	return vec(a.X * b, a.Y * b, a.Z * b)
end
vm.__div = function(a, b) return vec(a.X / b, a.Y / b, a.Z / b) end
Vector3 = { new = vec }
CFrame = { new = function(at) return { Position = at } end }
function math.clamp(x, a, b) return math.max(a, math.min(b, x)) end
function math.sign(x) return x > 0 and 1 or x < 0 and -1 or 0 end

-- The world: boxes { lo, hi }, and a box swept through it.
local boxes, casts = {}, 0
local AXES = { "X", "Y", "Z" }
local function box(x, y, z, sx, sy, sz)
	table.insert(boxes, { lo = vec(x - sx / 2, y - sy / 2, z - sz / 2), hi = vec(x + sx / 2, y + sy / 2, z + sz / 2) })
end
workspace = {}
function workspace:Blockcast(cf, size, by, _)
	casts = casts + 1
	local from, best = cf.Position, nil
	for _, b in ipairs(boxes) do
		local t0, t1, axis = -math.huge, math.huge, nil
		for _, k in ipairs(AXES) do
			local lo, hi = b.lo[k] - size[k] / 2, b.hi[k] + size[k] / 2
			if math.abs(by[k]) < 1e-9 then
				if from[k] <= lo or from[k] >= hi then t0, t1 = 1, 0 end
			else
				local a, z = (lo - from[k]) / by[k], (hi - from[k]) / by[k]
				if a > z then a, z = z, a end
				if a > t0 then t0, axis = a, k end
				t1 = math.min(t1, z)
			end
		end
		if t0 < t1 and t0 >= 0 and t0 <= 1 and (not best or t0 < best.t) then
			local n = { X = 0, Y = 0, Z = 0 }
			n[axis] = by[axis] > 0 and -1 or 1
			best = { t = t0, Normal = vec(n.X, n.Y, n.Z), Distance = t0 * by.Magnitude, Top = b.hi.Y }
		end
	end
	if best then
		local at = from + by * best.t
		best.Position = vec(at.X, best.Normal.Y > 0 and best.Top or at.Y, at.Z)
	end
	return best
end

local function read(path)
	local f = assert(io.open(root .. "/" .. path, "r"))
	local s = f:read("*a")
	f:close()
	return s
end
local text = read("src/ServerScriptService/Glacier1/SlipRound.luau")
text = text:gsub("([%w_%.]+)%s*([%+%-])=%s*([^\n]-) end\n", "%1 = %1 %2 (%3) end\n"):gsub("([%w_%.]+)%s*([%+%-])=%s*([^\n]+)", "%1 = %1 %2 (%3)")
local Slip = assert(loadstring(text, "SlipRound"))()

local SIZE, STEP = vec(2, 5, 2), 2.2
local function look(from, to, opts, ahead)
	opts = opts or {}
	opts.step = STEP
	return Slip.Look(from, SIZE, to, ahead or 10, {}, opts)
end
local function clear() boxes = {} box(0, -0.5, 0, 400, 1, 400) end

-- WALKED THERE: a body that heads where it is told, by small steps, and never
-- goes into anything. How far it went, the closest it came to stopping, and
-- the side it passed the middle on.
local function walk(from, to, side0)
	local at, side, last, long, held, over, stopped = from, side0, nil, 0, 0, nil, false
	for i = 1, 400 do
		if (to - at).Magnitude < 1 then return true, long, held, over end
		local spot, s = look(at, to, { side = side or 1, keep = last and i - last < 14 and 5 or 0.2, held = stopped })
		if spot then side, last = s, i end
		local go = (spot or to) - at
		go = go * (math.min(0.5, go.Magnitude) / math.max(go.Magnitude, 1e-6))
		-- (Along what it touches, as moveBody's sweep goes.)
		local left, moved = go, vec()
		for _ = 1, 3 do
			if left.Magnitude < 1e-6 then break end
			local hit = workspace:Blockcast(CFrame.new(at + moved + vec(0, 3.8, 0)), vec(2, 2.4, 2), left)
			if not hit then moved = moved + left break end
			local into = -hit.Normal:Dot(left.Unit)
			local done = left.Unit * math.max(hit.Distance - 0.02 / into, 0)
			moved, left = moved + done, left - done
			left = left - hit.Normal * left:Dot(hit.Normal)
		end
		stopped = moved.Magnitude < go.Magnitude * 0.3
		if stopped then held = held + 1 end
		go = moved
		if at.X < 0 and at.X + go.X >= 0 then over = at.Z end
		at, long = at + go, long + go.Magnitude
	end
	return false, long, held, over
end

-- OPEN GROUND.
clear()
local spot, side, blocked = look(vec(-10, 0, 0), vec(10, 0, 0))
check(spot == nil and side == nil and blocked == false, "nothing in the way: straight on")
casts = 0
look(vec(-10, 0, 0), vec(10, 0, 0))
check(casts == 1, "and that costs one cast, not " .. casts)
check(look(vec(0, 0, 0), vec(0.2, 0, 0)) == nil, "there already")

-- POLES of every width, met dead on and to either side.
for _, w in ipairs({ 0.3, 0.6, 1, 1.5, 2, 3 }) do
	for _, off in ipairs({ -1.4, -0.9, -0.3, 0, 0.3, 0.9, 1.4 }) do
		clear()
		box(0, 7, 0, w, 14, w)
		local name = ("a pole %.1f thick, %.1f to the side"):format(w, off)
		local from, to = vec(-16, 0, off), vec(16, 0, off)
		local there, long, held = walk(from, to)
		check(there, name .. ": got past")
		check(held == 0, name .. ": never up against it (" .. held .. ")")
		check(long < 32 + 1.8, name .. (": only a slight bend (%.1f studs for 32)"):format(long))
		if math.abs(off) < w / 2 + 0.98 then
			local s, _, b = look(vec(-6, 0, off), to)
			check(s ~= nil and b == false, name .. ": seen from 6 studs")
			if s then
				check(math.abs(s.Z) > w / 2 + 1, name .. ": a body's width clear of it")
				if math.abs(off) > 0.2 then check(s.Z * off > 0, name .. ": by the nearer side") end
			end
		end
	end
end

-- DEAD ON: the side it is given, so a crowd parts.
clear()
box(0, 7, 0, 1, 14, 1)
local to = vec(16, 0, 0)
local a = look(vec(-8, 0, 0), to, { side = 1, keep = 0.2 })
local b = look(vec(-8, 0, 0), to, { side = -1, keep = 0.2 })
check(a and b and a.Z * b.Z < 0, "dead on, one goes left and one right")
-- KEEPING TO IT: a little over to the other side, still the way it was going.
local c = look(vec(-4, 0, 0.3), to, { side = a.Z > 0 and -1 or 1, keep = 0.2 })
check(c and c.Z > 0, "coming fresh, the nearer side")
local _, sb = look(vec(-8, 0, 0), to, { side = -1, keep = 0.2 })
local d, sd = look(vec(-4, 0, b.Z > 0 and -0.3 or 0.3), to, { side = sb, keep = 5 })
check(d and sd == sb and d.Z * b.Z > 0, "already going round, the side it chose")

-- TOO FAR OFF to mind yet, and beyond where it is going.
check(look(vec(-20, 0, 0), to) == nil, "a pole further off than it looks")
check(look(vec(-8, 0, 0), vec(-3, 0, 0)) == nil, "a pole behind where it is going")

-- A WALL is not something to slip round.
clear()
box(0, 6, 0, 1, 12, 60)
local s, _, shut = look(vec(-8, 0, 0), to)
check(s == nil and shut == true, "a wall: no way past, and it says so")

-- WHERE IT MAY NOT STAND: the other side, or neither.
clear()
box(0, 7, 0, 1, 14, 1)
local e = look(vec(-8, 0, 0.2), to, { side = 1, keep = 0.2, safe = function(at) return at.Z < 0 end })
check(e and e.Z < 0, "a drop on the nearer side: round the other")
local f, _, g = look(vec(-8, 0, 0.2), to, { side = 1, keep = 0.2, safe = function() return false end })
check(f == nil and g == true, "a drop on both: neither")

-- BESIDE A WALL: round the open side.
clear()
box(0, 7, 0, 1, 14, 1)
box(0, 6, 2.5, 40, 12, 1)
local h = look(vec(-8, 0, 0.6), to)
check(h and h.Z < 0, "a wall close on the nearer side: round the other")
check((walk(vec(-16, 0, 0.5), vec(16, 0, 0.5))), "and it gets there")

-- STEPS AND LOW THINGS are walked over, not round.
clear()
box(0, 1, 0, 3, 2, 3)
check(look(vec(-8, 0, 0), to) == nil, "what it can step onto is not in its way")
clear()
for i = 1, 6 do box(-10 + 2 * i, i / 2, 0, 2, i, 6) end
check(look(vec(-12, 0, 0), vec(2, 6, 0), nil, 12) == nil, "nor is a flight of steps")
box(-2, 12, 0, 0.8, 14, 0.8)
local p = look(vec(-12, 0, 0), vec(8, 6, 0), nil, 12)
check(p ~= nil and math.abs(p.Z) > 1.3, "a pole on the steps is")

-- A DOORWAY it isn't lined up with, and two poles with room between.
clear()
box(0, 6, -9, 1, 12, 14)
box(0, 6, 9, 1, 12, 14)
local there, long, held = walk(vec(-12, 0, 1.6), vec(12, 0, 1.6))
check(there and held == 0, "through a doorway, not against the side of it")
clear()
box(0, 7, -1.8, 1, 14, 1)
box(0, 7, 1.8, 1, 14, 1)
check((walk(vec(-12, 0, 0.6), vec(12, 0, 0.6))), "between two poles")

-- UP AGAINST ONE with another beside it: a step aside, and it gets out.
clear()
box(4, 7, -0.6, 1.5, 14, 1.5)
box(0, 7, -4, 1.5, 14, 1.5)
box(1, 7, 4, 1.5, 14, 1.5)
check((walk(vec(2.2, 0, -0.25), vec(12, 0, -0.2))), "stood between three trees, it finds its way out")

-- THE ENGINE USES IT: every NPC, before it moves.
local server = read("src/ServerScriptService/Glacier1/NPCServer.server.luau")
local at1 = server:find("\n\tfollowPath(npc, now)\n\tAPI.Slip(npc, now)\n\tmoveBody(npc, dt)", 1, true)
check(at1 ~= nil, "NPCServer looks before each move")
check(server:find("npc.slip and npc.slip.at or npc.moveTo", 1, true) ~= nil, "and moves by what it found")

print(("npc steering: %d checks, %d failed"):format(checks, fails))
os.exit(fails == 0 and 0 or 1)
