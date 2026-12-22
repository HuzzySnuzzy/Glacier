-- tools/test_soldier_sense.lua: what the soldiers decide, outside Roblox --
-- swap or reload (Glacier1/GunSense), doors and reviving (Zombies'
-- SoldierSense). Run by tools/check_place.py; prints FAIL: lines.
--
--   lua5.1 tools/test_soldier_sense.lua <repo root>

local root = arg[1] or "."
local Gun = dofile(root .. "/src/ServerScriptService/Glacier1/GunSense.luau")
local Sense = dofile(root .. "/src/ServerStorage/Packs/Zombies/Gamemodes/Zombies/SoldierSense.luau")

local fails = 0
local function check(cond, what)
	if not cond then
		fails = fails + 1
		print("FAIL: " .. what)
	end
end

-- ---- swap or reload ----
local function empty(over)
	local f = { reload = 2.5, swap = 0.55, reach = 1, rounds = 8, damage = 40, interval = 0.35, hp = 150 }
	for k, v in pairs(over or {}) do f[k] = v end
	return Gun.Empty(f)
end
check(empty() == "swap", "one nearly on it, a pistol that hurts: swap")
check(empty({ reach = 6 }) == "reload", "time to reload: reload")
check(empty({ reach = math.huge }) == "reload", "nothing coming: reload")
check(empty({ reload = 0.7 }) == "reload", "a reload as quick as a swap: reload")
check(empty({ rounds = 0 }) == "reload", "the other gun empty: reload")
check(empty({ hp = 2000 }) == "reload", "a pistol against a late round's zombie: reload")
check(empty({ reach = 0, hp = 100 }) == "swap", "someone shooting at it: swap")

check(Gun.Back({ since = 5, reach = 10, swap = 0.55, rounds = 4, reload = 1.6, ownRounds = 0, ownReload = 2.5 }), "room to reload its own: back to it")
check(not Gun.Back({ since = 5, reach = 2, swap = 0.55, rounds = 4, reload = 1.6, ownRounds = 0, ownReload = 2.5 }), "no room: keeps the pistol")
check(not Gun.Back({ since = 0.5, reach = 10, swap = 0.55, rounds = 4, reload = 1.6, ownRounds = 0, ownReload = 2.5 }), "only just drew it: keeps it")
check(Gun.Back({ since = 0.5, reach = 0.5, swap = 0.55, rounds = 0, reload = 1.6, ownRounds = 12, ownReload = 2.5 }), "its own is loaded and this is empty: back")
check(not Gun.Back({ since = 5, reach = 1, swap = 0.55, rounds = 0, reload = 1.6, ownRounds = 0, ownReload = 2.5 }), "both empty, one on it: reloads the quicker")
check(Gun.Early({ rounds = 6, mag = 30, reload = 2.5, reach = 5 }), "nearly out, them far off: reload early")
check(not Gun.Early({ rounds = 6, mag = 30, reload = 2.5, reach = 2 }), "nearly out, them close: keep firing")
check(not Gun.Early({ rounds = 20, mag = 30, reload = 2.5, reach = 50 }), "plenty left: keep firing")

-- ---- doors ----
check(Sense.DoorsBy(1) == 0 and Sense.DoorsBy(2) == 1 and Sense.DoorsBy(5) == 2 and Sense.DoorsBy(10) == 5, "a door by round 2, then every other round")
do
	local near = { cost = 750, new = true, far = 20 }
	local dear = { cost = 3000, new = true, far = 5 }
	local old = { cost = 500, new = false, far = 5 }
	local d, pays = Sense.PickDoor({ dear, near, old }, 1000)
	check(d == near and pays, "the near one it can pay for, that opens somewhere new")
	d, pays = Sense.PickDoor({ dear, near }, 100)
	check(d ~= nil and not pays, "none it can pay for: one to save for")
	local toward = { cost = 1000, new = true, far = 60, toWant = 10 }
	near.toWant = 80
	d = Sense.PickDoor({ near, toward }, 2000)
	check(d == toward, "the one nearest what it wants")
	check(Sense.PickDoor({}, 1000) == nil, "no doors: none")
end

-- ---- who goes to revive ----
do
	local at = { a = 0, b = 10, c = 50 }
	local function dist(d, h) return math.abs(d.at - at[h]) end
	local function always() return true end
	local function count(t) local n = 0 for _ in pairs(t) do n = n + 1 end return n end
	local one = { { who = "you", left = 20, at = 8 } }
	local out = Sense.PairUp(one, { "a", "b", "c" }, dist, always, 3)
	check(count(out) == 1 and out.b == "you", "one down: only the nearest goes")
	out = Sense.PairUp({ { who = "you", left = 20, at = 6, keep = "a" } }, { "a", "b", "c" }, dist, always, 3)
	check(out.a == "you" and count(out) == 1, "the one on its way keeps at it")
	local two = { { who = "x", left = 25, at = 0 }, { who = "y", left = 5, at = 4 } }
	out = Sense.PairUp(two, { "a", "b" }, dist, always, 2)
	check(out.a == "y" and out.b == "x", "the one with least time left first, one to each")
	out = Sense.PairUp(two, { "a", "b" }, dist, always, 1)
	check(count(out) == 1 and out.a == "y", "one left fighting")
	out = Sense.PairUp(one, { "a", "b" }, dist, function(_, h) return h == "a" end, 2)
	check(out.a == "you", "not one that can't be in time")
	check(Sense.MostRescuers(3, 0) == 2 and Sense.MostRescuers(1, 0) == 1 and Sense.MostRescuers(2, 1) == 2, "someone stays fighting")
end

-- ---- go in, or clear first ----
local function rescue(over)
	local f = { near = 1, mine = 0, health = 1, left = 25, takes = 6, last = false, going = false }
	for k, v in pairs(over or {}) do f[k] = v end
	return Sense.Rescue(f)
end
check(rescue() == "go", "one about: go")
check(rescue({ near = 8 }) == "clear", "a crowd on them: clear it first")
check(rescue({ near = 3, last = true }) == "clear", "the last one standing takes no chances")
check(rescue({ near = 3, health = 0.3 }) == "clear", "hurt: clear it first")
check(rescue({ left = 3 }) == "leave", "it can't be in time")
check(rescue({ near = 4 }) == "clear" and rescue({ near = 4, going = true }) == "go", "already at it: sees it through")
check(rescue({ near = 4, left = 9 }) == "go", "now or never")
check(rescue({ near = 9, left = 9 }) == "clear", "not into a crowd, even then")

print(("soldier sense: %d failures"):format(fails))
