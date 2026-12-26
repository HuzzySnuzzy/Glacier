-- tools/test_npcways.lua: who a zombie goes for (Glacier1/NPCWays), outside
-- Roblox. Run by tools/check_place.py; prints FAIL: lines.
--
--   lua5.1 tools/test_npcways.lua <repo root>

local root = arg[1] or "."
local fails = 0
local function check(cond, what) if not cond then fails = fails + 1 print("FAIL: " .. what) end end

local V = {}
V.__index = function(v, k)
	if k == "Magnitude" then return math.sqrt(v.X ^ 2 + v.Y ^ 2 + v.Z ^ 2) end
end
V.__sub = function(a, b) return setmetatable({ X = a.X - b.X, Y = a.Y - b.Y, Z = a.Z - b.Z }, V) end
local function at(x, y, z) return setmetatable({ X = x, Y = y, Z = z }, V) end

local Ways = dofile(root .. "/src/ServerScriptService/Glacier1/NPCWays.luau")

local now, later, asked, others, room = 0, {}, 0, {}, true
local length = {}    -- [who] = the way there: studs, false, or nil
local ways = Ways.New({
	now = function() return now end,
	spawn = function(f) table.insert(later, f) end,
	room = function() return room end,
	length = function(_, who) asked = asked + 1 return length[who] end,
	others = function() return others end,
	open = function(npc, p) return math.abs(npc.pos.X - p.X) < 12 end,
})
local function npc(x) return { pos = at(x or 0, 0, 0) } end
local function look(n, who)
	local list = {}
	for name, feet in pairs(who) do table.insert(list, { who = name, feet = feet, straight = (feet - n.pos).Magnitude, point = name }) end
	local best = ways:Choose(n, list)
	n.target = best and best.who
	return n.target
end
local function settle(n, who, seconds)
	for _ = 1, math.floor((seconds or 3) / 0.15) do
		now = now + 0.15
		look(n, who)
		local run = later
		later = {}
		for _, f in ipairs(run) do f() end
	end
	return look(n, who)
end

-- One: nothing to weigh, nothing asked.
length = { ann = 500, bob = 40 }
local z = npc()
check(settle(z, { ann = at(20, 0, 0) }) == "ann" and asked == 0, "one player: gone for, and no route asked about")
check(look(z, {}) == nil, "nobody: nobody")

-- Ann is through the wall, a long way round; Bob further off, in the room.
z = npc()
local both = { ann = at(20, 0, 0), bob = at(35, 0, 0) }
check(look(z, both) == "ann", "nothing known yet: the nearest will do")
check(settle(z, both) == "bob", "the shorter way, not the nearest through a wall")

-- Bob is as good as here: Ann, further than that in a straight line, is not asked about.
asked = 0
z = npc()
length = { ann = 300, bob = 21 }
check(settle(z, { bob = at(20, 0, 0), ann = at(200, 0, 0) }) == "bob" and asked <= 3, "one that can't be the shorter way costs no routes: " .. asked)

-- No way to Ann at all: Bob, however far; and Ann if there is nobody else.
length = { ann = false, bob = 400 }
z = npc()
check(settle(z, { ann = at(8, 9, 0), bob = at(300, 0, 0) }) == "bob", "out of reach comes last")
length = { ann = false, bob = false }
z = npc()
check(settle(z, { ann = at(8, 9, 0), bob = at(300, 0, 0) }) == "ann", "both out of reach: the nearest of them")

-- She comes down: it notices.
length = { ann = false, bob = 400 }
z = npc()
local spots = { ann = at(8, 9, 0), bob = at(300, 0, 0) }
settle(z, spots)
length.ann = 9
spots.ann = at(8, 0, 0)
check(settle(z, spots) == "ann", "within reach again: gone for")

-- Two about as far: it does not dither.
length = { ann = 100, bob = 95 }
z = npc()
spots = { ann = at(80, 0, 0), bob = at(-82, 0, 0) }
local first, turns = settle(z, spots), 0
for i = 1, 60 do
	length.ann, length.bob = 100 + (i % 2) * 8, 95 + (i % 3) * 4
	local was = z.target
	if settle(z, spots, 0.6) ~= was then turns = turns + 1 end
end
check(turns == 0, "two about as far off: it stays with one (" .. turns .. " turns from " .. tostring(first) .. ")")

-- A crowd shares.
length = { ann = 500, bob = 60 }
others, asked = {}, 0
for i = 1, 10 do others[i] = npc(i * 0.5) end
for _ = 1, 12 do
	now = now + 0.15
	for _, o in ipairs(others) do look(o, both) end
	local run = later
	later = {}
	for _, f in ipairs(run) do f() end
end
local all = true
for _, o in ipairs(others) do all = all and o.target == "bob" end
check(all, "the whole crowd goes the shorter way")
check(asked <= 6, "ten together ask a route or two each, not ten times over: " .. asked)

-- No room for routes: it goes by what it can guess, and asks when there is.
others, room = {}, false
z = npc()
asked = 0
check(settle(z, both) == "ann" and asked == 0, "none to spare: the nearest meanwhile")
room = true
check(settle(z, both) == "bob", "and found out after")

if fails == 0 then print("ok: test_npcways") end
