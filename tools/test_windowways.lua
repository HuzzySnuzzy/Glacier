-- tools/test_windowways.lua: which window lets a zombie out, or in
-- (Zombies/WindowWays), over the real sums (Glacier1/PadRoutes), and what its
-- mind (Behaviors/Zombie) makes of it. Outside Roblox, on a made-up map: a hall
-- with a yard behind each of two windows, and a shed only the second yard
-- opens on. Run by tools/check_place.py; prints FAIL: lines.
--
--   lua5.1 tools/test_windowways.lua <repo root>

local root = arg[1] or "."
local fails = 0
local function check(cond, what) if not cond then fails = fails + 1 print("FAIL: " .. what) end end
function warn(m) check(false, m) end

local V = {}
local function at(x, y, z) return setmetatable({ X = x, Y = y, Z = z }, V) end
V.__index = function(v, k)
	if k == "Magnitude" then return math.sqrt(v.X ^ 2 + v.Y ^ 2 + v.Z ^ 2) end
	if k == "Dot" then return function(a, b) return a.X * b.X + a.Y * b.Y + a.Z * b.Z end end
	if k == "Lerp" then return function(a, b, t) return at(a.X + (b.X - a.X) * t, a.Y + (b.Y - a.Y) * t, a.Z + (b.Z - a.Z) * t) end end
end
V.__sub = function(a, b) return at(a.X - b.X, a.Y - b.Y, a.Z - b.Z) end
V.__add = function(a, b) return at(a.X + b.X, a.Y + b.Y, a.Z + b.Z) end
V.__unm = function(a) return at(-a.X, -a.Y, -a.Z) end
Vector3 = { new = at }

local now, later = 100, {}
local Pads = dofile(root .. "/src/ServerScriptService/Glacier1/PadRoutes.luau")
local WindowWays = dofile(root .. "/src/ServerStorage/Packs/Zombies/Gamemodes/Zombies/WindowWays.luau")

-- The hall is x 0..100; yard one x < 0, yard two x > 100, the shed z > 50 of it.
local gate = false   -- a door out into yard one
local function part(p)
	if p.Y > 5 then return "roof" end
	if p.X < 0 then return gate and "hall" or "one" elseif p.X <= 100 then return "hall" end
	return p.Z > 50 and "shed" or "two"
end
local function window(name, x, z, out)
	return { name = name, part = { Position = at(x, 4, z) }, out = out, up = 0, nextTear = 0, sill = at(x, 2, z),
		inside = at(x, 0, z) - out + -out + -out, outside = at(x, 0, z) + out + out + out }
end
local w1, w2 = window("w1", 0, 0, at(-1, 0, 0)), window("w2", 100, 0, at(1, 0, 0))
local w3 = window("w3", 120, 50, at(0, 0, -1))   -- the shed's, out into yard two
local windows, prey = { w1, w2, w3 }, {}
local asked = 0
local function walk(a, b) asked = asked + 1 return part(a) == part(b) end
local ways = WindowWays.New({
	routes = function(extra)
		return Pads.New({ walk = walk, pads = extra, now = function() return now end, spawn = function(f) table.insert(later, f) end, keep = 300, try = 5 })
	end,
	windows = function() return windows end,
	floor = function(p) return at(p.X, 0, p.Z) end,
	prey = function() return prey end,
	now = function() return now end,
	spawn = function(f) table.insert(later, f) end,
})
local function settle(seconds, each)
	for _ = 1, math.floor((seconds or 1) / 0.15) do
		now = now + 0.15
		if each then each() end
		local run = later
		later = {}
		for _, f in ipairs(run) do f() end
	end
end
local walker = { CanWalk = function() return true end }
local function way(p, who)
	local kind, w
	settle(2, function() kind, w = ways:Way(who or walker, p) end)
	return kind, w
end

prey = { { who = "ann", feet = at(50, 0, 0) } }
check(ways:Way(walker, at(20, 0, 0)) == nil, "not known yet")
check(way(at(20, 0, 0)) == "walk", "in the hall with her: on foot")
prey = { { who = "bob", feet = at(-20, 0, 0) } }
local k, w = way(at(80, 0, 0))
check(k == "out" and w == w1, "she is out in yard one: out by its window, not the nearer one")
prey = { { who = "cat", feet = at(130, 0, 80) } }
k, w = way(at(20, 0, 0), { CanWalk = walker.CanWalk })
check(k == "out" and w == w2, "in the shed: out by the second window first")
k, w = way(at(110, 0, 0), { CanWalk = walker.CanWalk })
check(k == "in" and w == w3, "and from that yard in by the shed's")
prey = { { who = "dan", feet = at(50, 9, 0) } }
check(way(at(20, 0, 0), { CanWalk = walker.CanWalk }) == "none", "up out of reach: no way")
local home = { at = at(-25, 0, 0) }
settle(2, function() k, w = ways:Home(walker, at(20, 0, 0), home) end)
check(k == "out" and w == w1, "home, to yard one: by its window")
prey = { { who = "eve", feet = at(-10, 0, 4) } }
settle(2, function() ways:Outside(w1) end)
check(ways:Outside(w1) and not ways:Outside(w2), "somebody is out by the first window, nobody by the second")
-- A crowd shut in together: one asks where they are.
prey = { { who = "fay", feet = at(-20, 0, 0) } }
way(at(20, 0, 0))
asked = 0
for i = 1, 10 do
	local ai = { CanWalk = walker.CanWalk }
	check(ways:Way(ai, at(20 + i * 0.3, 0, 0)) == "out", "the rest know at once")
end
check(asked == 0, "without a route each: " .. asked)
-- A way round on foot: that window parts nothing.
gate = true
ways:Changed()
settle(5, function() ways:Outside(w1) end)
check(not ways:Outside(w1), "a door opened into the yard: they come in as they always did")
check(way(at(20, 0, 0)) == "walk", "and out to her on foot")
gate = false
ways:Changed()
settle(5, function() ways:Outside(w1) end)

-- ITS MIND, over that: a body that is where it is sent a moment later.
game = { GetService = function() return { WaitForChild = function(_, _) return { WaitForChild = function() return "GameClock" end } end } end }
require = function() return { Now = function() return now end, Delay = function(t, f) table.insert(later, f) end } end
local Zombie = dofile(root .. "/src/ServerStorage/Packs/Zombies/Behaviors/Zombie.luau")
local sent, far, seen, reach = 0, 110, false, nil
local model = {}
local records = {}
local world = {
	Current = function() return true end, Zombies = function() return records end, Windows = function() return windows end,
	TearBoard = function(x) x.up = math.max(x.up - 1, 0) end, Victims = function() return {} end, PositionOf = function() end,
	Damage = function() end, Growl = function() return false end, Sound = function() end,
	Prey = function() local o = {} for _, p in ipairs(prey) do table.insert(o, p.feet) end return o end,
	SendBack = function() sent = sent + 1 end, StrandedGiveUp = function() return 12 end, TooFar = function() return far end,
	Seen = function() return seen end,
	Way = function(ai, p) return ways:Way(ai, p) end, WayHome = function(ai, p, h) return ways:Home(ai, p, h) end,
	Outside = function(x) return ways:Outside(x) end, Climbed = function(ai, x, s) ways:Climbed(ai, x, s) end,
}
local function zombie(p)
	local z = { pos = p, lost = nil }
	local ai = { model = model, def = {}, data = { phase = "hunt", born = now, home = home, world = world } }
	function ai:Position() return z.pos end
	function ai:Alive() return true end
	function ai:Order(goal) z.order, z.due = goal, now + 1.5 end
	function ai:Arrived() return z.order ~= nil and now >= z.due and now or false end
	function ai:Vault(to) z.order, z.glide, z.glideAt = nil, to, now + 1.5 end
	function ai:Moving() return z.glide ~= nil end
	function ai:Target() return prey[1] and prey[1].who end
	function ai:Stunned() return false end
	function ai:Stranded() return z.lost and now - z.lost or false end
	function ai:TryAgain() z.lost = nil end
	function ai:WayLeft() return z.left or 0 end
	function ai:CanWalk() return true end
	function ai:SetAct(a) z.act = a end
	function ai:Act() return z.act end
	function ai:Beat() end
	function ai:Tune() end
	function ai:Swing() end
	z.ai, z.data = ai, ai.data
	records = { [model] = ai.data }
	return z
end
local function live(z, seconds, till)
	settle(seconds, function()
		if sent > 0 then return end
		if z.glide and now >= z.glideAt then z.pos, z.glide = z.glide, nil end
		if z.order and now >= z.due then z.pos = z.order end
		-- (Lost, as the engine finds it: hunting somebody in another part.)
		local there = prey[1] and part(prey[1].feet) == part(z.pos)
		if z.data.phase ~= "hunt" or there then z.lost = nil elseif prey[1] then z.lost = z.lost or now end
		if there and z.data.phase == "hunt" and not z.slow then z.pos = at(prey[1].feet.X + 1, 0, prey[1].feet.Z) end
		if not till or not till(z.data.phase) then Zombie.Think(z.ai, now) end
	end)
	return z.data.phase
end

prey = { { who = "bob", feet = at(-20, 0, 0) } }
w1.up = 3
local z = zombie(at(30, 0, 0))
check(live(z, 20) == "hunt" and z.data.out and part(z.pos) == "one", "she is outside: out by the window after her")
check(w1.up == 0 and z.act == nil, "the boards came off from inside, and it is done clawing")
prey = { { who = "bob", feet = at(50, 0, 0) } }
check(live(z, 15) == "hunt" and not z.data.out and part(z.pos) == "hall" and sent == 0, "she goes back in: in again after her")
-- Out of reach for good: out and home, and there it stays a while.
prey = { { who = "bob", feet = at(50, 9, 0) } }
check(live(z, 8) == "hunt", "out of reach: not at once")
check(live(z, 17) == "home" and part(z.pos) == "one" and sent == 0, "home after sv_zombies_stranded: " .. z.data.phase)
prey = { { who = "bob", feet = at(50, 0, 0) } }
check(live(z, 15) == "hunt" and part(z.pos) == "hall" and sent == 0, "she comes down: in again")
prey = { { who = "bob", feet = at(50, 9, 0) } }
live(z, 25)
seen = true
live(z, 60)
check(sent == 0, "not swapped for another while somebody looks")
seen = false
live(z, 2)
check(sent == 1, "but once nobody does")
-- Too far off: home, and gone from there to come again nearer.
sent, far = 0, 40
prey = { { who = "bob", feet = at(98, 0, 0) } }
z = zombie(at(10, 0, 0))
z.data.born, z.slow = now - 60, true
live(z, 2, function(phase) return phase == "leave" end)
check(z.data.phase == "leave", "too far off: it leaves (" .. z.data.phase .. ")")
live(z, 12)
check(sent == 1 and part(z.pos) == "one", "and goes from its spawn, not from the middle of the hall")
-- Nowhere to leave by: as it always was.
sent, far, windows = 0, 110, {}
ways:Changed()
settle(3, function() ways:Way(walker, at(20, 0, 0)) end)
prey = { { who = "bob", feet = at(50, 9, 0) } }
z = zombie(at(30, 0, 0))
live(z, 26)
check(sent == 1, "no windows on the map: it goes, and comes again from a spawn")

if fails == 0 then print("ok: test_windowways") end
