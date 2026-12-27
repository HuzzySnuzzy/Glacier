-- tools/test_career.lua: credits, ranks, prices and clan tags
-- (GlacierModules.Career) outside Roblox, on the game's own settings. Run by
-- tools/check_place.py; prints FAIL: lines.
--
--   lua5.1 tools/test_career.lua <repo root>

local root = arg[1] or "."
local at = root .. "/src/ReplicatedStorage/GlacierModules/"
local Career = dofile(at .. "Career.luau")
local settings = dofile(at .. "CareerSettings.luau")
Career.Loadouts = dofile(at .. "Loadouts.luau")
Career.Use(settings)

local fails = 0
local function check(cond, what)
	if not cond then
		fails = fails + 1
		print("FAIL: " .. what)
	end
end

-- ---- the ranks ----
check(Career.Ranks() == 11 and Career.Prestiges() == 10, "eleven ranks, ten prestiges")
local before = 0
for r = 1, 11 do
	check(Career.Need(0, r) > before, "each rank takes more than the last: " .. r)
	before = Career.Need(0, r)
	check(Career.RankName(0, r) ~= "?", "rank " .. r .. " has a name")
end
check(Career.Whole(10) > Career.Whole(0) * 1.9 and Career.Whole(10) < Career.Whole(0) * 2.1, "the last prestige takes twice the first")
check(Career.RankName(10, 11) == settings.final and Career.RankName(9, 11) == "General", "the last rank of all has a name of its own")
local r, into, need, full = Career.Rank(0, 0)
check(r == 1 and into == 0 and need == Career.Need(0, 1) and not full, "nothing is the first rank")
r, into = Career.Rank(Career.Need(0, 1), 0)
check(r == 2 and into == 0, "a full rank is the next one")
r, into, need, full = Career.Rank(Career.Whole(0), 0)
check(r == 11 and full and into == need, "all of it is the last rank, full")
r, into, need, full = Career.Rank(Career.Whole(0) - 1, 0)
check(r == 11 and not full, "one short of it is not full")

-- ---- a new career, and one with rubbish in it ----
local c = Career.Clean(nil)
check(c.credits == settings.start and c.xp == 0 and c.prestige == 0 and c.tag == "", "a new one is empty")
local raw = { xp = "lots", prestige = 99, credits = -50, guns = { ak47 = true, [1] = true, x = "yes" }, camos = 7, tag = "way too long",
	count = { kill = 3.7, hax = 5 }, part = 9 }
local same = Career.Clean(raw)
check(same == raw, "the same table, put right")
check(same.xp == 0 and same.prestige == 10 and same.credits == 0 and same.part == 0, "numbers in range")
check(same.guns.ak47 == true and same.guns[1] == nil and same.guns.x == nil and next(same.camos) == nil, "only names that are true")
check(same.tag == "" and same.count.kill == 3 and same.count.hax == nil, "no such tag, no such count")
check(same.vs.k == 0 and same.vs.d == 0 and Career.Clean({ vs = { k = 4.5, d = "x", z = 1 } }).vs.k == 4 and Career.Clean({ vs = { k = 1, z = 1 } }).vs.z == nil, "kills and deaths, put right")
do
	local v = Career.Clean(nil)
	for _ = 1, 5 do Career.Versus(v, "k") end
	check(Career.Ratio(v.vs.k, v.vs.d) == "5.00", "no deaths: the kills")
	for _ = 1, 4 do Career.Versus(v, "d") end
	check(Career.Ratio(v.vs.k, v.vs.d) == "1.25" and Career.Ratio(0, 0) == "-" and Career.Ratio(nil, nil) == "-" and Career.Ratio(0, 3) == "0.00", "kills for each death")
end
local nan = Career.Clean({ xp = 0 / 0, credits = 0 / 0 })
check(nan.xp == 0 and nan.credits == 0, "not a number is none")

-- ---- earning ----
c = Career.Clean(nil)
local xp, cr, new = Career.Earn(c, "kill")
check(xp == 100 and cr == 10 and #new == 0 and c.xp == 100 and c.credits == 10 and c.count.kill == 1, "a kill")
xp, cr = Career.Earn(c, "kill", 1, 2)
check(xp == 200 and cr == 20, "twice it at a scale of 2")
check(Career.Earn(c, "nothing") == nil and Career.Earn(c, "kill", 0) == nil and Career.Earn(c, "kill", 1, 0) == nil, "nothing for nothing")
c = Career.Clean(nil)
for _ = 1, 9 do Career.Earn(c, "objective") end
check(c.credits == 0, "nine tenths of a credit is none yet")
Career.Earn(c, "objective")
check(c.credits == 1 and c.part == 0, "ten tenths are one")
for _ = 1, 300 do Career.Earn(c, "objective") end
check(c.credits == 31 and c.part == 0, "three hundred more are thirty: " .. c.credits)
c = Career.Clean(nil)
Career.AddXP(c, Career.Need(0, 1) - 1)
xp, cr, new = Career.Earn(c, "kill")
check(#new == 1 and new[1] == 2 and cr == 10 + settings.promotion, "a new rank is paid for")
new = Career.AddXP(c, 1e8)
check(#new == 9 and new[9] == 11, "every rank passed is told")
check(c.xp == Career.Whole(0), "no XP over a full last rank")
Career.AddCredits(c, -1e12)
check(c.credits == 0 and c.part == 0, "never below none")

-- ---- prestige ----
check(Career.CanPrestige(c), "with the last rank full")
c.guns.ak47 = true
check(Career.Prestige(c) and c.prestige == 1 and c.xp == 0 and c.credits == settings.prestige and c.guns.ak47, "a prestige up, with what was bought")
check(not Career.CanPrestige(c) and Career.Prestige(c) == false, "not again until it is full")
for _ = 2, 10 do
	Career.AddXP(c, 1e8)
	check(Career.Prestige(c), "to " .. c.prestige)
end
Career.AddXP(c, 1e8)
check(c.prestige == 10 and Career.Rank(c.xp, 10) == 11 and not Career.CanPrestige(c), "nothing after the tenth")

-- ---- prices ----
local ar = { fireRate = 600, magSize = 30, ammoType = "ar" }
local p, own = Career.GunPrice("ak47", ar)
check(p == settings.prices.ak47 and own == false, "the game's price")
check(Career.GunPrice("AK47", ar) == settings.prices.ak47, "however it is written")
p, own = Career.GunPrice("ak47", { fireRate = 600, magSize = 30, ammoType = "ar", price = 99.9 })
check(p == 99 and own == true, "its own goes over it")
check(Career.GunPrice("ak47", { fireRate = 600, magSize = 30, price = 0 }) == 0, "0 is free")
check(Career.GunPrice("Mystery", ar) == settings.sorts.ar, "by its sort")
check(Career.GunPrice("Club", { fireRate = 60, slot = "melee" }) == settings.sorts.melee, "a blade's")
check(Career.GunPrice("Frag", { throwable = {} }) == settings.sorts.grenade, "a grenade's")
check(Career.GunPrice("Medkit", { useTime = 3 }) == 0, "what goes in no class is not sold")
-- What a new player goes in with is there from the start.
local free = { primary = 0, secondary = 0, melee = 0 }
for name, cost in pairs(settings.prices) do
	if cost == 0 then
		for _, d in ipairs(Career.Loadouts.DEFAULTS) do
			for part in pairs(free) do
				for _, want in ipairs(d[part] or {}) do if want == name then free[part] = free[part] + 1 end end
			end
		end
	end
end
check(free.primary > 0 and free.secondary > 0 and free.melee > 0, "a new player has something for each part of a class")

check(Career.CamoPrice({ price = 2500 }) == 2500 and Career.CamoPrice({ price = 0 }) == nil and Career.CamoPrice({}) == nil and Career.CamoPrice(nil) == nil, "a camo's price, or none")

-- ---- buying ----
c = Career.Clean(nil)
check(Career.Owns(c, "gun", "M4A1", 0) and not Career.Owns(c, "gun", "ak47", 1500), "free is owned, the rest is not")
local ok, why = Career.Buy(c, "gun", "ak47", 1500)
check(not ok and why:find("1,500", 1, true), "not without the credits: " .. tostring(why))
Career.AddCredits(c, 1600)
check(Career.Buy(c, "gun", "ak47", 1500) and c.credits == 100 and Career.Owns(c, "gun", "ak47", 1500), "bought")
check(not Career.Buy(c, "gun", "ak47", 1500) and c.credits == 100, "once")
check(not Career.Buy(c, "hat", "ak47", 1) and c.credits == 100, "no such kind")
check(not Career.Owns(c, "camo", "ak47", 1), "a gun is not a camo")
check(Career.Words(1234567) == "1,234,567" and Career.Words(999) == "999", "thousands")

-- ---- how big a rank up it is ----
local function up(a, b, x, y) return Career.Fanfare({ rank = a, prestige = b }, { rank = x, prestige = y }) end
local last = #settings.ranks
check(up(1, 0, 2, 0) == "low" and up(5, 0, 6, 0) == "low", "an ordinary rank")
check(up(6, 0, 7, 0) == "medium" and up(1, 2, last - 1, 2) == "medium", "an officer's")
check(up(last - 1, 0, last, 0) == "high" and up(last, 0, 1, 1) == "high", "the last, and a prestige")

-- ---- tags ----
check(Career.Tag(" ice ") == "ice" and Career.Tag("") == "" and Career.Tag(nil) == "", "a tag, or none")
check(Career.Tag("GLCR") == "GLCR" and Career.Tag("GLACR") == nil and Career.Tag("a-b") == nil and Career.Tag("^1a") == nil, "four letters, no codes")
check(Career.Tag("dev") == nil and Career.Tag("dev", true) == "dev", "DEV is the developers'")

if fails == 0 then print("career ok") end
