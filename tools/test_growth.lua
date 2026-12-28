-- The Tycoon pack's rules for growing (Systems/Tycoon/Growth) and its goals (Goals):
--   lua5.1 tools/test_growth.lua .
local root = arg[1] or "."
local SYS = root .. "/src/ServerStorage/Packs/Tycoon/Systems/Tycoon/"
local bad, n = 0, 0
local function ok(v, what)
	n = n + 1
	if not v then bad = bad + 1 print("FAIL: " .. what) end
end
local function eq(a, b, what) ok(a == b, ("%s: %s, not %s"):format(what, tostring(a), tostring(b))) end
local function near(a, b, e) return math.abs(a - b) <= (e or 1e-6) end
local Growth, Goals, Ice, Rules = dofile(SYS .. "Growth.luau"), dofile(SYS .. "Goals.luau"), dofile(SYS .. "Ice.luau"), dofile(SYS .. "Rules.luau")

---------------------------------------------------------------- the workshop
local s = Growth.New()
eq(Growth.Value(s), 1, "a dollar is a dollar") eq(Growth.Lines(s), 1, "by itself too")
for _, u in ipairs(Growth.LEVELS) do
	eq(Growth.Cost(s, u.key, 1), u.first, u.key .. "'s first level")
	ok(u.says(u.at(1)) ~= "" and u.at(0) ~= nil, u.key .. " says what it does")
	local was = u.at(0)
	for l = 1, u.most do
		local v = u.at(l)
		ok(u.key == "wrap" and v < was or u.key ~= "wrap" and v > was, u.key .. " is better at " .. l)
		was = v
	end
end
eq(Growth.Doubles(9), 1, "nine: not yet") eq(Growth.Doubles(10), 2, "ten doubles it") eq(Growth.Doubles(50), 8, "and again") eq(Growth.NextMark(10), 25, "the next") eq(Growth.NextMark(999), nil, "none after the last")
ok(near(Growth.Level("market").at(10), 4), "ten levels of prices: x4")
local one = Growth.Cost(s, "edge", 1)
local three, got = Growth.Cost(s, "edge", 3)
s.levels.edge = 1 local two = Growth.Cost(s, "edge", 1) s.levels.edge = 2 local last = Growth.Cost(s, "edge", 1)
ok(got == 3 and three == one + two + last and last > two and two > one, "three at once cost what they cost one by one, each dearer")
s.levels.edge = nil
local many, cost = Growth.Afford(s, "edge", 1000)
ok(many > 3 and cost <= 1000 and Growth.Cost(s, "edge", many + 1) > 1000 and Growth.Cost(s, "edge", many) == cost, "as many as the money buys")
eq(Growth.Afford(s, "edge", 5), 0, "none for nothing")
s.levels.arms = 10
local c, k = Growth.Cost(s, "arms", 1)
ok(c == 0 and k == 0 and Growth.Afford(s, "arms", 1e30) == 0, "no more than there are")
eq(select(2, Growth.Cost(s, "nonsense", 1)), 0, "nor of what there is not")
s.levels = {}

---------------------------------------------------------------- rebirth
eq(Growth.CanRebirth(s, 1e6, "value"), false, "not enough") eq(select(2, Growth.CanRebirth(s, 1e6, "value")), "short", "why")
eq(select(2, Growth.CanRebirth(s, 1e99, "nope")), "buff", "no such buff")
ok(Growth.Price(1) > Growth.Price(0) * 5, "each a good deal dearer")
s.levels.market, s.relics[3], s.posts.lake, s.found.blue = 7, true, true, true
eq(Growth.Rebirth(s, "value"), 0, "no money to begin with")
ok(s.times == 1 and next(s.levels) == nil and s.buffs.value == 1 and s.relics[3] and s.posts.lake and s.found.blue, "the workshop goes, the rest stays")
ok(near(Growth.Value(s), 1.4 * 1.25 * 1.05), "worth more for it")
Growth.Rebirth(s, "value")
ok(s.buffs.value == 2 and near(Growth.Value(s), 1.96 * 1.5 * 1.05), "and they stack")
eq(Growth.Rebirth(s, "start"), 2000, "a head start") eq(Growth.Rebirth(s, "start"), 20000, "ten times as much")
for _, b in ipairs(Growth.BUFFS) do
	ok(b.says(b.at(1)) ~= b.says(b.at(2)), b.key .. ": two are more than one")
	ok(b.each ~= "" and b.icon and b.label, b.key .. " is told")
end
s.buffs.cheap = 7
eq(select(2, Growth.CanRebirth(s, 1e99, "cheap")), "most", "as many as there are of that one")
ok(near(Growth.Of(s, "cheap"), 0.88 ^ 7) and Growth.Off(s, 1000) == math.floor(1000 * 0.88 ^ 7 + 0.5), "a bargain")

---------------------------------------------------------------- all of it together
s = Growth.New()
local bare = Ice.Perks({ { Pick = 2, Power = 2 }, { Carry = 10, Melt = 0.7, Sled = "Steel" }, { Sells = 1.5 }, { Sells = 1.2 }, { Item = "Thermos" }, { Item = "Dynamite" } })
ok(near(bare.sells, 1.8) and table.concat(bare.items, " ") == "Dynamite Thermos", "what makes sales better is multiplied; what is given, given")
local p = Growth.Perks(bare, s)
ok(p.power == 2 and p.carry == 10 and p.melt == 0.7 and p.speed == 1 and p.grab == 0 and p.second == 0 and p.fresh == 1 and p.sled == "Steel", "nothing bought: as it was")
s.levels = { edge = 10, straps = 4, wrap = 5, boots = 20, arms = 3 }
s.buffs = { carry = 2, second = 3, speed = 5, fresh = 2 }
p = Growth.Perks(bare, s)
ok(near(p.power, 2 * 2.5 * 2) and p.carry == 24 and near(p.melt, 0.7 * 0.95 ^ 5) and near(p.speed, 1.3 * 1.3) and p.grab == 3 and near(p.second, 0.45) and near(p.fresh, 2.56) and bare.power == 2, "and on top")
s.levels.straps, s.buffs.carry = 24, 6
eq(Growth.Perks({ power = 1, carry = 48, melt = 1, speed = 1.6 }, s).carry, 60, "nobody carries more than that")
-- Several at a blow, once there is enough behind it.
eq(Ice.Off("common", { power = 1 }), 1, "one at a time") eq(Ice.Off("common", { power = 4 }), 2, "two") eq(Ice.Off("common", { power = 1e9 }), Ice.OFF, "never the whole mountain")
local node = Ice.Node("common", 5, 5)
local what, off = Ice.Strike(node, { pick = 1, power = 6 }, 0)
ok(what == "piece" and off == 3 and node.left == 2, "three off at a blow")
what, off = Ice.Strike(node, { pick = 1, power = 6 }, 0)
ok(off == 2 and node.left == 0, "no more than there are")
node = Ice.Node("zero", 4, 5)
ok(Ice.Blast(node, 0) == 4 and node.left == 0 and node.next == 5 and Ice.Blast(node, 1) == 0, "all of it at once, however hard")

---------------------------------------------------------------- away
s = Growth.New()
eq(Growth.Away(s, 30, 100), 0, "that was no time at all") eq(Growth.Away(s, 1000, 100), 25000, "a quarter of it")
eq(Growth.Away(s, 1e9, 1), 1800, "two hours of it") eq(Growth.Away(s, 1000, 0), 0, "nothing makes nothing")
s.buffs.away = 1
eq(Growth.Away(s, 1e9, 1), 7200, "half of it for four") eq(Growth.Away(s, 0 / 0, 1), 0, "nonsense")

---------------------------------------------------------------- saved
s = Growth.New()
s.levels, s.buffs, s.times, s.relics, s.posts, s.found, s.seen, s.sold = { edge = 12 }, { value = 2 }, 2, { [3] = true, [11] = true }, { lake = true }, { common = true, blue = true }, { cave = true }, { blue = 40 }
s.goal, s.order, s.count = "cave", 4, 6
local r = Growth.Read(Growth.Write(s, 123))
ok(r.levels.edge == 12 and r.buffs.value == 2 and r.times == 2 and r.relics[3] and r.relics[11] and r.posts.lake and r.found.blue and r.seen.cave and r.sold.blue == 40 and r.goal == "cave" and r.order == 4 and r.count == 6 and r.at == 123, "back as it was")
for _, junk in ipairs({ false, "x", 7, {}, { levels = 3, buffs = "x", relics = { "a", {}, false }, posts = 9, times = -4, sold = { [3] = 1 } }, { levels = { edge = 1e9, nope = 3, boots = 0 / 0 }, buffs = { carry = 99 }, times = 0 / 0 } }) do
	r = Growth.Read(junk)
	ok(r.times == 0 and (r.levels.edge or 0) <= 200 and r.levels.nope == nil and (r.levels.boots or 0) == 0 and (r.buffs.carry or 0) <= 6 and next(r.relics) == nil and r.order == 1, "a broken save is an empty one")
end
eq(Growth.Pack({ edge = 3, market = 12, gone = 0 }), "edge:3,market:12", "packed") eq(Growth.Pack({ [1] = true, [4] = true }), "1,4", "a set") eq(Growth.Pack({}), "", "nothing")
ok(Growth.Unpack("edge:3,market:12").market == 12 and Growth.Unpack("1,4")[4] == true and Growth.Unpack("lake,cave").cave == true and next(Growth.Unpack(nil)) == nil, "and back")
-- An old save, from before any of this, is still read; a new one goes round.
local section = { maps = { TY = { cash = 50, bought = { "Walls" }, stats = { sold = 3 } } } }
local cash, have, stats, grow = Rules.Read(section, "TY")
ok(cash == 50 and have.Walls and stats.sold == 3 and grow == nil and Growth.Read(grow).times == 0, "a save from before")
Rules.Write(section, "TY", cash, have, stats, Growth.Write(s))
ok(select(4, Rules.Read(section, "TY")).levels.edge == 12, "with it in")

---------------------------------------------------------------- big money, buttons for the reborn
eq(Rules.Money(2.5e18), "$2.5Qi", "quintillions") eq(Rules.Money(1.25e33), "$1.25Dc", "decillions") eq(Rules.Money(7e21), "$7Sx", "sextillions")
local lab = { buys = { "Lab" }, after = {}, price = 5, times = 1 }
ok(not Rules.Open(lab, {}, 0) and Rules.Open(lab, {}, 1) and Rules.Open(lab, {}), "only for the reborn")
eq(Rules.Built({ lab, { buys = { "A" }, after = {}, price = 1 } }, { A = true }, 0), 100, "all there is for them") eq(Rules.Built({ lab, { buys = { "A" }, after = {}, price = 1 } }, { A = true }, 1), 50, "half")

---------------------------------------------------------------- goals
local seen = {}
for _, g in ipairs(Goals.LIST) do
	ok(not seen[g.key], g.key .. " twice") seen[g.key] = true
	ok(g.title and g.how and g.kind and g.pays > 0 and g.at, g.key .. " is all there")
	if g.kind == "level" then ok(Growth.Level(g.what) and g.n == nil or g.n <= Growth.Level(g.what).most, g.key .. "'s level is one there is") end
	if g.kind == "sold" and g.what then ok(Ice.TIERS[g.what] ~= nil, g.key .. "'s ice is one there is") end
	local kind, what_ = string.match(g.at, "^(%a+):?(.*)$")
	ok(({ ice = 1, hopper = 1, button = 1, area = 1, relic = 1, post = 1, page = 1 })[kind] and (kind ~= "ice" or Ice.TIERS[what_]), g.key .. " is somewhere")
end
local function set(...) local o = {} for _, v in ipairs({ ... }) do o[v] = true end return o end
local world = { things = set("WoodSled", "Crusher"), areas = set("lake"), tiers = set("common", "blue"), relics = 2, posts = 0 }
local view = { mined = 0, sold = 0, soldOf = {}, have = {}, levels = {}, seen = {}, relics = 0, posts = 0, times = 0 }
local g = Goals.From(nil, world)
eq(g.key, "break", "first things first")
view.mined = 2
local a, b = Goals.Progress(g, view)
ok(a == 2 and b == 3 and not Goals.Done(g, view), "two of three")
view.mined = 9
ok(Goals.Done(g, view) and Goals.Progress(g, view) == 3, "done, and no more than that")
eq(Goals.From("break", world, true).key, "haul", "the next")
eq(Goals.From("lakeice", world, true).key, "market", "not the steel pick, on a map with none")
eq(Goals.From("no such goal", world).key, "break", "one there is no more: from the beginning")
eq(Goals.From("reborn10", world, true), nil, "that was all of them")
view.sold, view.have.WoodSled, view.have.Crusher = 40, true, true
eq(Goals.Resume(view, world).key, "edge", "a save from before: on from what they have done")
eq(Goals.Resume({ mined = 0, sold = 0, soldOf = {}, have = {}, levels = {}, seen = {}, relics = 0, posts = 0, times = 0 }, world).key, "break", "a new one: the first")
-- Orders.
local tiers, kinds = { "common", "blue", "uncommon", "amber" }, {}
for i = 1, 40 do
	local o = Goals.Order(i, tiers, Ice.Of)
	ok(o.n >= 10 and o.n <= 25 and o.pays > 0 and o.buyer and o.tier ~= "common", "order " .. i)
	kinds[o.tier] = (kinds[o.tier] or 0) + 1
end
ok(kinds.blue and kinds.uncommon and kinds.amber, "all of the best three")
ok(Goals.Order(5, { "common" }, Ice.Of).tier == "common" and Goals.Order(5, {}, Ice.Of) == nil, "what there is")

if bad == 0 then print("test_growth: " .. n .. " ok") else os.exit(1) end
