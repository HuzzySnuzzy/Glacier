-- tools/test_padroutes.lua: the way over the jump pads (Glacier1/PadRoutes),
-- outside Roblox, on a made-up map: a yard, a roof, a bridge and an island
-- nothing reaches. Run by tools/check_place.py; prints FAIL: lines.
--
--   lua5.1 tools/test_padroutes.lua <repo root>

local root = arg[1] or "."
local fails = 0
local function check(cond, what) if not cond then fails = fails + 1 print("FAIL: " .. what) end end
function warn(m) check(false, m) end

local Routes = dofile(root .. "/src/ServerScriptService/Glacier1/PadRoutes.luau")

-- THE MAP: which part a spot is in goes by its height. A door between the
-- yard and the shed (both on the ground, shed east of x 100) starts shut.
local function V(x, y, z) return { X = x, Y = y, Z = z } end
local doorOpen, asked, answers = false, 0, true
local function part(p)
	if p.Y > 50 then return "island" elseif p.Y > 20 then return "bridge" elseif p.Y > 8 then return "roof" end
	return (p.X > 100 and not doorOpen) and "shed" or "yard"
end
local pads = {
	{ key = "up", top = V(0, 0, 0), land = V(0, 10, 20), time = 2 },         -- yard > roof
	{ key = "over", top = V(0, 10, 40), land = V(0, 30, 80), time = 2 },     -- roof > bridge
	{ key = "down", top = V(0, 30, 100), land = V(20, 0, 100), time = 1.5 }, -- bridge > yard
	{ key = "far", top = V(-600, 0, 0), land = V(0, 30, 90), time = 2 },     -- yard > bridge, a long walk off
}
local now, later = 0, {}
local env = {
	walk = function(a, b)
		asked = asked + 1
		if not answers then return nil end
		return part(a) == part(b)
	end,
	pads = function() return pads end,
	now = function() return now end,
	spawn = function(f) table.insert(later, f) end,
}
local function settle() while later[1] do table.remove(later, 1)() end end
local r = Routes.New(env)
local z, plr = {}, {}

-- Not worked out yet: no answer, and it starts.
check(r:Leg(z, V(5, 0, 5), plr, V(0, 10, 25)) == nil, "no leg before it is worked out")
check(r:Reaches(z, V(5, 0, 5), plr, V(0, 10, 25)) == nil, "no yes or no before it is worked out")
settle()
check(r:Ready(), "worked out")
check(#r.isles == 3, "three isles joined by pads: " .. #r.isles)
local cost = asked
check(cost <= 20, "few routes asked for: " .. cost)

-- Up onto the roof: the pad in the yard. Known after Reaches, then free.
check(r:Reaches(z, V(5, 0, 5), plr, V(0, 10, 25)) == true, "the roof is reached")
asked = 0
local leg = r:Leg(z, V(5, 0, 5), plr, V(0, 10, 25))
check(leg and leg.key == "up", "by the yard's pad")
check(asked == 0, "without asking again")

-- Onto the bridge: over the roof, not the long walk to the pad that goes
-- straight there -- unless it is next to that one.
check(r:Reaches(z, V(5, 0, 5), "b", V(0, 30, 85)) == true, "the bridge is reached")
leg = r:Leg(z, V(5, 0, 5), "b", V(0, 30, 85))
check(leg and leg.key == "up", "over the roof")
leg = r:Leg(z, V(-590, 0, 0), "b", V(0, 30, 85))
check(leg and leg.key == "far", "by the far pad, from beside it")

-- Landed: it is on the roof now, and the next pad is the roof's.
r:Landed(z, "up")
leg = r:Leg(z, V(0, 10, 20), "b", V(0, 30, 85))
check(leg and leg.key == "over", "then the roof's pad")
check(r:Leg(z, V(0, 10, 20), plr, V(0, 10, 25)) == nil, "no pad to somebody on the same roof")

-- They come down: placed afresh, in the background.
now = 1
check(r:Leg(z, V(0, 10, 20), plr, V(20, 0, 60)) == nil, "not known at once")
settle()
leg = r:Leg(z, V(0, 10, 20), plr, V(20, 0, 60))
check(leg and leg.key == "over", "round by the bridge and down")

-- Nowhere any pad goes.
check(r:Reaches(z, V(0, 10, 20), "i", V(0, 60, 0)) == false, "the island is out of reach")
check(r:Reaches(z, V(0, 10, 20), "s", V(150, 0, 0)) == false, "so is the shed, its door shut")
-- Its door opens: known again after a moment.
doorOpen = true
now = 2
r:Changed()
now = 3.5
check(r:Ready(), "what it knew serves meanwhile")
settle()
check(r:Reaches(z, V(0, 10, 20), "s", V(150, 0, 0)) == true, "the shed, once its door is open")

-- One that is lost is asked about where it stands; no answer is not a no.
r:Forget(z)
check(r:Leg(z, V(5, 0, 5), "b", V(0, 30, 85)) == nil, "no pad for one it has lost track of")
answers = false
check(r:Reaches({}, V(5, 0, 5), "n", V(0, 200, 0)) ~= true, "no answer is not a yes")
answers = true

-- Two after one player: the second does not ask the same again meanwhile.
local r2 = Routes.New(env)
r2:Ready() settle()
local waiting
env.walk = function(a, b)
	if not waiting then
		waiting = true
		check(r2:Reaches({}, V(5, 0, 5), plr, V(0, 10, 25)) == nil, "the second waits for the first")
	end
	return part(a) == part(b)
end
check(r2:Reaches({}, V(6, 0, 5), plr, V(0, 10, 25)) == true, "the first gets its answer")

-- No pads at all: nothing to say, and nothing asked.
pads = {}
local r3 = Routes.New(env)
r3:Ready() settle()
asked = 0
check(r3:Reaches(z, V(0, 0, 0), plr, V(0, 10, 0)) == false and asked == 0, "a map without pads costs nothing")

print(fails == 0 and "ok: test_padroutes" or (fails .. " failed"))
