-- tools/test_ice.lua: the ice tycoon's rules (Packs/Tycoon/Systems/Tycoon/Ice): kinds and
-- picks, melting and what it costs, sleds, places to mine growing back, a swing finding
-- what it is at, tipping a load in, blizzards, drones. Run by tools/check_place.py;
-- prints FAIL: lines.   lua5.1 tools/test_ice.lua <repo root>

local root = arg[1] or "."
local Ice = dofile(root .. "/src/ServerStorage/Packs/Tycoon/Systems/Tycoon/Ice.luau")
local bad, n = 0, 0
local function check(ok, what) n = n + 1 if not ok then bad = bad + 1 print("FAIL: " .. what) end end
local function near(a, b, e) return math.abs(a - b) <= (e or 1e-3) end

-- KINDS
check(#Ice.ORDER == 13, "thirteen kinds")
do local n_ = 0 for _ in pairs(Ice.TIERS) do n_ = n_ + 1 end check(n_ == #Ice.ORDER, "every one of them in its place") end
check(#Ice.PICKS == #Ice.PICK_CLASS, "a weapon for every pick")
for i, name in ipairs(Ice.ORDER) do
	local t = Ice.TIERS[name]
	check(t and t.order == i, name .. " is number " .. i)
	check(i == 1 or t.value > Ice.TIERS[Ice.ORDER[i - 1]].value * 2, name .. " is worth a good deal more than the last")
	check(t.pick >= 1 and t.pick <= #Ice.PICKS, name .. "'s pick is one there is")
	check(i == 1 or t.pick >= Ice.TIERS[Ice.ORDER[i - 1]].pick and t.hard > Ice.TIERS[Ice.ORDER[i - 1]].hard, name .. " takes no less than the last")
end
check(Ice.Tier("RARE") == "rare" and Ice.Tier(nil) == "common" and Ice.Tier("tin") == "common" and Ice.Tier(5) == "common", "a kind by name")

-- PICKS AND PERKS
local bare = Ice.Perks({})
check(bare.pick == 1 and bare.carry == 3 and bare.melt == 1 and bare.sled == nil, "with nothing bought")
local p = Ice.Perks({ { Pick = 2, Power = 2 }, { Carry = 8, Sled = "Wood" }, { Carry = 14, Melt = 0.7, Sled = "Steel" }, { Feed = 0.25 } })
check(p.pick == 2 and p.power == 2 and p.carry == 14 and p.melt == 0.7 and p.sled == "Steel" and p.feed == 0.25, "the best of each")
p = Ice.Perks({ { Carry = 14, Melt = 0.7, Sled = "Steel" }, { Carry = 8, Sled = "Wood" } })
check(p.carry == 14 and p.sled == "Steel", "whichever way round they were bought")
check(Ice.Perks({ { Pick = 99, Melt = -3, Feed = 0 } }).pick == #Ice.PICKS and Ice.Perks({ { Melt = -3 } }).melt == 0 and Ice.Perks({ { Feed = 0 } }).feed == 0.02, "nonsense is held in")
check(Ice.Blows("common", bare) == 2, "two blows to the first ice")
check(Ice.Blows("uncommon", bare) == nil and Ice.Blows("rare", Ice.Perks({ { Pick = 2 } })) == nil, "a pick that is not enough does nothing")
check(Ice.Blows("rare", Ice.Perks({ { Pick = 3, Power = 4 } })) == 3 and Ice.Blows("mythic", Ice.Perks({ { Pick = 4, Power = 8 } })) == 3, "and one that is")

-- MELTING
check(near(Ice.Left("common", 1, 0, 1, 22.5), 0.5) and Ice.Left("common", 1, 0, 1, 100) == 0, "half gone half way, then gone")
check(Ice.Left("common", 1, 0, 0, 1e6) == 1, "insulated: not at all")
check(near(Ice.Left("common", 0.8, 10, 1, 5), 0.8), "never more than there was, whatever the clocks say")
local load = Ice.Load(0, 1)
Ice.Put(load, "common", 1, 0)
Ice.Put(load, "uncommon", 1, 10)
check(#load.items == 2 and near(load.items[1].left, 1 - 10 / 45) and load.items[2].left == 1 and load.at == 10, "the first has melted while the second was got")
check(near(Ice.LoadWorth(load, 10), 6 * (1 - 10 / 45) + 30, 0.01), "what it is all worth")
local before = Ice.LoadWorth(load, 20)
check(Ice.Settle(load, 20, 0.5) == 0 and near(Ice.LoadWorth(load, 20), before, 0.01), "a new rate changes nothing of what is there")
check(near(Ice.Left("uncommon", load.items[2].left, load.at, load.rate, 34), 1 - 10 / 70 - 7 / 70), "and counts from then on")
check(near(Ice.Soonest(load), 20 + load.items[1].left * 45 / 0.5), "when the first of it goes")
check(Ice.Settle(load, 20 + 80) == 1 and #load.items == 1 and load.items[1].tier == "uncommon", "what is gone is out of it")
Ice.Settle(load, 100, 0)
check(Ice.Soonest(load) == nil, "on an insulated sled, never")
check(Ice.Worth("common", 0.001) == 0.5 and Ice.Worth("common", 0) == 0, "worth something to the last of it")
check(Ice.Side(1) == 1 and Ice.Side(0) > 0.3 and Ice.Side(0.5) < 1, "it shrinks")

-- AS AN ATTRIBUTE
local again = Ice.Unpack(Ice.Pack(load))
check(#again.items == 1 and again.items[1].tier == "uncommon" and near(again.items[1].left, load.items[1].left) and again.rate == 0 and near(again.at, 100, 0.01), "written and read back")
check(Ice.Pack(Ice.Load(5)) == "" and #Ice.Unpack("").items == 0 and #Ice.Unpack(nil).items == 0 and #Ice.Unpack("x|y|z").items == 0 and #Ice.Unpack("1|1|99:1").items == 0, "none, and nonsense")
local big = Ice.Load(123456.78, 0.35)
for i = 1, 30 do Ice.Put(big, Ice.ORDER[i % 4 + 1], 1, 123456.78) end
check(#Ice.Unpack(Ice.Pack(big)).items == 30 and #Ice.Pack(big) < 400, "a full sled is a short text")

-- A PLACE TO MINE
local node = Ice.Node("common", 3, 10)
check(Ice.Strike(node, bare, 0) == "hit" and Ice.Strike(node, bare, 1) == "piece" and node.left == 2, "two blows, a piece")
check(node.next == 11, "it starts growing back")
for t = 2, 5 do Ice.Strike(node, bare, t) end
check(node.left == 0 and Ice.Strike(node, bare, 6) == "none", "nothing left of it")
check(node.next == 11, "one clock, from the first piece")
check(not Ice.Grow(node, 10) and Ice.Grow(node, 11) and node.left == 1 and node.next == 21, "one at a time")
check(Ice.Grow(node, 500) and node.left == 3 and node.next == nil, "all of it back, and no more than that")
local hard = Ice.Node("uncommon", 3, 10)
check(Ice.Strike(hard, bare, 0) == "hard" and hard.hurt == 0, "too hard for that pick")
check(Ice.Strike(hard, Ice.Perks({ { Pick = 2, Power = 1 } }), 0) == "hit" and near(hard.hurt, 0.25), "a quarter of a piece")
check(Ice.Strike(hard, Ice.Perks({ { Pick = 4, Power = 8 } }), 0) == "piece", "a better pick finishes it")
check(Ice.Node("common", 0, 0).chunks == 1 and Ice.Node(nil, nil, nil).chunks == 6, "nonsense is held in")

-- WHICH ONE A SWING IS AT
local nodes = { { x = 0, y = 2, z = -8, r = 3 }, { x = 6, y = 2, z = -5, r = 3 }, { x = 0, y = 2, z = 40, r = 3 } }
local eye = { x = 0, y = 4, z = 0 }
check(Ice.Aimed(nodes, eye, { x = 0, y = 0, z = -1 }) == 1, "straight ahead")
check(Ice.Aimed(nodes, eye, { x = 0.77, y = 0, z = -0.64 }) == 2, "to the side")
check(Ice.Aimed(nodes, eye, { x = 0, y = 0, z = 1 }) == nil, "behind you is not in front of you; too far is too far")
check(Ice.Aimed({ { x = 0, y = 2, z = -1, r = 3 } }, eye, { x = 0, y = -1, z = 0 }) == 1, "against it, looking down")
check(Ice.Aimed({ { x = 0, y = 60, z = -5, r = 3 } }, eye, { x = 0, y = 0, z = -1 }) == nil, "not one up on a ledge")
check(Ice.Aimed({}, eye, { x = 0, y = 0, z = -1 }) == nil, "none there")

-- ON THE LINE
local v, makes = Ice.Made(10, { { times = 1.5, adds = 0, makes = "Water" }, { times = 2, adds = 5, makes = "Cubes" } })
check(v == 35 and makes == "Cubes", "through two machines: 35, ice cubes")
v, makes = Ice.Made(10, {})
check(v == 10 and makes == nil, "through none: ice")
local times, free = Ice.Tip(3, 100, nil, 0.5)
check(#times == 3 and near(times[1], 100.25) and near(times[3], 101.25) and near(free, 101.75), "tipped in, one after another")
times = Ice.Tip(1, 100.5, free, 0.5)
check(near(times[1], 101.75), "after what the hopper still has")

-- BLIZZARDS
local B = { every = 360, first = 240, lasts = 75 }
local on, t = Ice.Blizzard(0, B)
check(on == false and t == 240, "the first is on its way")
on, t = Ice.Blizzard(250, B)
check(on == true and t == 315, "it blows")
on, t = Ice.Blizzard(320, B)
check(on == false and t == 600, "over, and when the next is")
on, t = Ice.Blizzard(240 + 360 * 7 + 74, B)
check(on == true and t == 240 + 360 * 7 + 75, "the eighth is as the first")

-- DRONES
-- How many it takes: near, far, and never more than the most.
check(Ice.Drones(36, 3) == 2 and Ice.Drones(36, 6) == 1 and Ice.Drones(200, 4) == 4 and Ice.Drones(5000, 3) == Ice.DRONE.most and Ice.Drones(0, 3) == 1, "how many drones")
for _, c in ipairs({ { 1, 3 }, { 2, 3 }, { 4, 4 }, { 5, 0.5 } }) do
	local n, every = c[1], c[2]
	local from, digs = 100, Ice.Digs(n, every)
	check(digs > 0 and digs <= 0.4, "some of it digging, most of it flying")
	-- Each k-th piece comes with a drone that is home just then, and each has its turn.
	for k = 0, 12 do
		local i = k % n
		local trip, f = Ice.TripOf(i, n, from + k * every - 1e-6, from, every)
		check(trip == k and f > 0.999, ("piece %d of %d drones: %s %s"):format(k, n, tostring(trip), tostring(f)))
		trip, f = Ice.TripOf(i, n, from + k * every + 1e-6, from, every)
		check(trip == k + n and f < 0.001, "and off again")
	end
	check(Ice.TripOf(0, n, from - n * every - 0.01, from, every) < 0 and Ice.TripOf(0, n, from - n * every + 0.01, from, every) == 0, "not before they begin")
	check(Ice.TripOf(n - 1, n, from - every - 0.01, from, every) < 0 and Ice.TripOf(n - 1, n, from - every + 0.01, from, every) == n - 1, "the last of them after the others")
	-- Out, at it, and back, without a jump.
	local was, seen, order = 0, nil, ""
	for s = 0, 2000 do
		local along, doing = Ice.Trip(s / 2000, digs)
		check(along >= -1e-9 and along <= 1 + 1e-9 and math.abs(along - was) < 0.004, "smooth: " .. along .. " after " .. was)
		if doing ~= seen then seen, order = doing, order .. doing .. " " end
		if doing == "digs" then check(along == 1, "it digs at the ice") end
		was = along
	end
	check(order == "out digs back " and was < 1e-6, "there and back: " .. order)
end
-- What it takes grows back in its own time, beside what is mined by hand.
local place = Ice.Node("common", 6, 10)
check(Ice.Take(place, 0) and Ice.Take(place, 3) and place.left == 4 and place.next == nil, "two gone")
Ice.Strike(place, bare, 4) Ice.Strike(place, bare, 5)
check(place.left == 3 and place.next == 15, "and one by hand")
local back = Ice.DRONE.back
check(back < 10 and Ice.Grow(place, back) and place.left == 4 and not Ice.Grow(place, back + 2.9), "the first a drone took is back, sooner than what is mined")
check(Ice.Grow(place, back + 3) and place.left == 5 and Ice.Grow(place, 15) and place.left == 6 and place.next == nil, "all of it, and no more")
check(not Ice.Grow(place, 1000) and place.left == 6, "never more than there was")
place.left = 0
check(not Ice.Take(place, 0), "nothing off what is bare")

-- EARNING BY HAND: each step up pays better.
local a = Ice.Earns("common", bare, 50, {}, 20, 1.25, 1)
local b = Ice.Earns("common", Ice.Perks({ { Carry = 8, Sled = "Wood" } }), 50, {}, 20, 1.25, 1)
local c = Ice.Earns("uncommon", Ice.Perks({ { Carry = 8, Sled = "Wood" }, { Pick = 2, Power = 2 } }), 150, {}, 20, 1.25, 0.6)
check(a > 0.8 and a < 4, ("the first minute is worth playing: $%.2f a second"):format(a))
check(b > a * 1.15 and c > b * 2, ("a sled, then the cave: $%.2f, $%.2f a second"):format(b, c))
check(Ice.Earns("rare", bare, 50, {}) == 0, "nothing from ice you cannot break")

-- WHAT IS IN YOUR HANDS. A shot says its weapon's NAME; the picks are known by their
-- modules': the mode has to ask which module that is, or no swing ever does anything.
local pack = root .. "/src/ServerStorage/Packs/Tycoon/"
local function read(path) local f = assert(io.open(pack .. path)) local s = f:read("*a") f:close() return s end
local seen = {}
for i, class in ipairs(Ice.PICK_CLASS) do
	local src = read("Weapons/" .. class .. ".luau")
	local name = src:match('name%s*=%s*"([^"]+)"')
	check(name and not seen[name:lower()], class .. " has a name of its own")
	seen[(name or ""):lower()] = true
	check(name and name:upper() == Ice.PICKS[i], class .. " is called what the signs call it")
	check(i == 1 or src:find('"IcePick"', 1, true) ~= nil, class .. " is the Ice Pick over again")
	-- Its point is on the far side of it from you (-X), the head at its back end (+Z).
	local model = read("Weapons/" .. class .. ".model.json")
	local x, _, z = model:match('"name": "Point".-"position": %[%s*([%-%d%.]+),%s*([%-%d%.]+),%s*([%-%d%.]+)')
	check(tonumber(x) and tonumber(x) < -0.5 and tonumber(z) > 0.5, class .. "'s point faces what it is swung at")
	check(model:find('^{%s*"className": "Model",%s*"children": %[%s*{%s*"name": "Handle"') ~= nil, class .. "'s handle comes first")
end
check(read("Weapons/IcePick.luau"):find('slot = "melee"', 1, true) ~= nil and read("Weapons/IcePick.luau"):find("bodyGrip", 1, true) ~= nil, "a blade to the engine, held by its grip")
do
	-- Your own hand closes in the wrapping (first person).
	local at = tonumber(read("Weapons/IcePick.luau"):match("holdAt = Vector3%.new%(0, 0, ([%-%d%.]+)%)"))
	local mid, long = read("Weapons/IcePick.model.json"):match('"name": "Grip".-"Size": %[%s*[%d%.]+,%s*[%d%.]+,%s*([%d%.]+)'), nil
	long = tonumber(mid)
	mid = tonumber(read("Weapons/IcePick.model.json"):match('"name": "Grip".-"position": %[%s*[%-%d%.]+,%s*[%-%d%.]+,%s*([%-%d%.]+)'))
	check(at and mid and long and math.abs(at - mid) < long / 2, "your hand closes on its wrapping")
end
check(read("Gamemodes/Tycoon/Mine.luau"):find("IsPick(g.G.WeaponClass(class)", 1, true) ~= nil, "the mode asks which weapon that name is")

-- IN NUMBERS
for _, tier in ipairs(Ice.ORDER) do
	for power = 1, 8 do
		local with = Ice.Perks({ { Pick = 8, Power = power * power } })
		check(math.ceil(Ice.Health(tier) / Ice.Damage(with) - 1e-6) == Ice.Blows(tier, with), ("%s at power %d: the numbers add up to the blows"):format(tier, power))
	end
end

print(("ice: %d checks, %d failed"):format(n, bad))
