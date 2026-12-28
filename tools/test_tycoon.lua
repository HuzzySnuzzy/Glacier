-- The Tycoon pack's rules, its reading of a plot, and its own map played through
-- (Packs/Tycoon):   lua5.1 tools/test_tycoon.lua .  [show]
local root = arg[1] or "."
local SHOW = arg[2] == "show"
local PACK = root .. "/src/ServerStorage/Packs/Tycoon/"
local bad, n = 0, 0
local function ok(v, what)
	n = n + 1
	if not v then bad = bad + 1 print("FAIL: " .. what) end
end
local function eq(a, b, what) ok(a == b, ("%s: %s, not %s"):format(what, tostring(a), tostring(b))) end
local function near(a, b, e) return math.abs(a - b) <= (e or 0.01) end

local Rules = dofile(PACK .. "Systems/Tycoon/Rules.luau")
local Ice = dofile(PACK .. "Systems/Tycoon/Ice.luau")

---------------------------------------------------------------- money
for n_, text in pairs({ [0] = "$0", [7] = "$7", [999] = "$999", [1250] = "$1,250", [9999] = "$9,999", [10000] = "$10K", [12500] = "$12.5K", [12599] = "$12.5K",
	[100000] = "$100K", [999999] = "$999K", [1000000] = "$1M", [3450000] = "$3.45M", [2.5e9] = "$2.5B", [1e15] = "$1Q", [-1250] = "-$1,250" }) do
	eq(Rules.Money(n_), text, "money " .. n_)
end
eq(Rules.Money(12.9), "$12", "whole ones")
eq(Rules.Money(0 / 0), "$0", "not a number")
eq(Rules.Money("x"), "$0", "nonsense")
eq(Rules.Rate(1.5), "$1.5", "a rate") eq(Rules.Rate(2), "$2", "a whole rate") eq(Rules.Rate(12.4), "$12", "a big rate") eq(Rules.Rate(3456), "$3,456", "a bigger")
eq(Rules.Rate(-4), "$0", "nothing under nothing")

---------------------------------------------------------------- buttons
local names = Rules.Names(" Walls ,Roof;Walls,, Lamps")
eq(table.concat(names, "|"), "Walls|Roof|Lamps", "names")
eq(#Rules.Names(nil), 0, "no names")
eq(Rules.Label("UpperFloor_2"), "UPPER FLOOR 2", "a label") eq(Rules.Label("Saw1"), "SAW 1", "another")
local function button(name, buys, price, after) return { name = name, buys = Rules.Names(buys), price = price, after = Rules.Names(after) } end
local a, b, c = button("A", "Saw", 0), button("B", "Walls,Door", 100, "Saw"), button("C", "Roof", 200, "Walls, Saw")
ok(Rules.Open(a, {}) and not Rules.Open(b, {}), "the first alone")
ok(not Rules.Open(a, { Saw = true }) and Rules.Open(b, { Saw = true }) and not Rules.Open(c, { Saw = true }), "then the next")
ok(Rules.Open(b, { Saw = true, Walls = true }) and not Rules.Done(b, { Walls = true }), "half of it had: still up")
ok(not Rules.Open(button("N", "", 0), {}), "one that buys nothing is never up")
eq(Rules.Price(-5), 0, "no price under nothing") eq(Rules.Price(12.7), 12, "whole prices") eq(Rules.Price(0 / 0), 0, "nor nonsense")

---------------------------------------------------------------- the line
local function box(x, y, z, sx, sy, sz, back)
	back = back or { x = 0, y = 0, z = 1 }
	return { at = { x = x, y = y, z = z }, size = { x = sx, y = sy, z = sz }, right = { x = back.z, y = 0, z = -back.x }, up = { x = 0, y = 1, z = 0 }, back = back }
end
local toZ = { x = 0, y = 0, z = -1 }       -- (its front: +z)
local drop = { box = box(0, 10, 0, 2, 2, 2), value = 5 }
local belt = { box = box(0, 1.5, 5, 4, 1, 12, toZ), speed = 5 }          -- z -1 to 11, top at 2
local bin = { box = box(0, 2, 13, 4, 4, 5) }                             -- z 10.5 to 15.5
local way = Rules.Way(drop, { belt }, {}, { bin }, 1)
eq(way.ends, "paid", "to the collector")
eq(way.value, 5, "worth what it was")
ok(near(way.travel, math.sqrt(2 * 6 / Rules.GRAVITY) + 10.5 / 5, 0.02), "in so many seconds: " .. way.travel)
local x, y, z = Rules.At(way.points, 0)
ok(near(y, 8.5) and near(z, 0), "from under the dropper")
x, y, z = Rules.At(way.points, way.travel)
ok(near(y, 2.5) and near(z, 10.5), "to the collector's mouth, on the belt")
ok(Rules.At(way.points, way.travel + 0.01) == nil and Rules.At(way.points, -1) == nil, "and nowhere else")
local seen = 0
for t = 0, way.travel, 0.02 do local _, yy, zz = Rules.At(way.points, t) ok(yy <= 8.5 and yy >= 2.49 and zz >= seen - 1e-9, "never back") seen = zz end
-- Upgraders: each once, in the order they are met.
local gates = { { box = box(0, 3, 8, 4, 3, 1), times = 2 }, { box = box(0, 3, 4, 4, 3, 1), adds = 10 } }
way = Rules.Way(drop, { belt }, gates, { bin }, 1)
eq(way.value, 30, "plus ten, then doubled")
ok(#way.ups == 2 and way.ups[1] < way.ups[2], "when, too")
-- Off the end of one belt onto another across it, along its middle, to a second collector.
local short = { box = box(0, 5.5, 3, 4, 1, 8, toZ), speed = 8 }           -- ends z = 7
local across = { box = box(6, 1.5, 7.5, 4, 1, 20, { x = -1, y = 0, z = 0 }), speed = 8 }     -- goes +x, z 5.5 to 9.5
local bin2 = { box = box(17, 2, 7.5, 4, 4, 4) }
way = Rules.Way(drop, { short, across }, {}, { bin2 }, 1)
eq(way.ends, "paid", "two belts")
x, y, z = Rules.At(way.points, way.travel)
ok(near(z, 7.5, 0.06) and near(x, 15), "down the middle of the second: " .. tostring(x) .. " " .. tostring(z))
eq(Rules.Way(drop, {}, {}, {}, 1).ends, "falls", "nothing under it")
eq(Rules.Way(drop, { short }, {}, { bin2 }, 1).ends, "falls", "off the end")
eq(Rules.Way(drop, {}, {}, { { box = box(0, 1, 0, 4, 2, 4) } }, 1).ends, "paid", "straight in")
local r1, r2 = { box = box(0, 1.5, 3, 4, 1, 8, toZ), speed = 8 }, { box = box(0, 1.4, 6, 4, 0.9, 14, { x = 0, y = 0, z = 1 }), speed = 8 }
ok(Rules.Way(drop, { r1, r2 }, {}, {}, 1).ends ~= "paid", "round and round ends")
ok(#Rules.Way(drop, { r1, r2 }, {}, {}, 1).points < 200, "...and does not go on for ever")
-- There and back through an attribute.
way = Rules.Way(drop, { belt }, gates, { bin }, 1)
local back = Rules.Unpack(Rules.Pack(way.points))
eq(#back, #way.points, "as many points")
for t = 0, way.travel, 0.1 do
	local _, y1, z1 = Rules.At(way.points, t)
	local _, y2, z2 = Rules.At(back, t)
	ok(y2 ~= nil and near(y1, y2, 0.05) and near(z1, z2, 0.05), "the same way at " .. t)
end
eq(#Rules.Unpack(nil), 0, "nothing said") eq(#Rules.Unpack("rubbish"), 0, "nor rubbish")
-- How many are in.
eq(Rules.Arrived(10, 10, 2, 3), 0, "none yet") eq(Rules.Arrived(13, 10, 2, 3), 1, "the first") eq(Rules.Arrived(16.9, 10, 2, 3), 2, "two") eq(Rules.Arrived(17, 10, 2, 3), 3, "three")
ok(near(Rules.Income({ { ends = "paid", value = 10, every = 2 }, { ends = "falls", value = 99, every = 1 } }), 5), "what comes in")

---------------------------------------------------------------- standing on things
local pad = box(10, 0.1, 10, 4, 0.2, 4)
ok(Rules.On(pad, { x = 11, y = 0, z = 11 }) and Rules.On(pad, { x = 12.4, y = 0.3, z = 10 }), "on it")
ok(not Rules.On(pad, { x = 14, y = 0, z = 10 }) and not Rules.On(pad, { x = 10, y = 14, z = 10 }), "off it, and over it")
ok(Rules.Within(box(0, 10, 0, 60, 20, 60), { x = 29, y = 40, z = -29 }) and not Rules.Within(box(0, 10, 0, 60, 20, 60), { x = 31, y = 0, z = 0 }), "in the plot")

---------------------------------------------------------------- saves
local section = {}
Rules.Write(section, "TY_A", 1234.9, { Walls = true, Saw = true })
Rules.Write(section, "TY_B", 5, {})
local cash, have = Rules.Read(section, "TY_A")
ok(cash == 1234 and have.Walls and have.Saw and not have.Roof, "back as it was")
cash, have = Rules.Read(section, "TY_B")
ok(cash == 5 and next(have) == nil, "each map its own")
for _, junk in ipairs({ false, "x", {}, { maps = 3 }, { maps = { TY_A = "x" } }, { maps = { TY_A = { cash = "lots", bought = 7 } } }, { maps = { TY_A = { cash = 0 / 0, bought = { 1, {}, false } } } },
	{ maps = { TY_A = { cash = -50 } } }, { maps = { TY_A = { cash = math.huge } } } }) do
	cash, have = Rules.Read(junk, "TY_A")
	ok(cash == 0 and next(have) == nil, "a broken save is an empty one")
end

---------------------------------------------------------------- checking a plot's buttons
local function wrong(list, things)
	local set = {}
	for _, t in ipairs(things) do set[t] = true end
	return Rules.Wrong(list, set)
end
eq(#wrong({ a, b, c }, { "Saw", "Walls", "Door", "Roof" }), 0, "nothing wrong")
eq(#wrong({ a, b }, { "Saw", "Walls" }), 1, "buys what is not there")
eq(#wrong({ a, button("A2", "Saw", 5) }, { "Saw" }), 1, "two buy one thing")
eq(#wrong({ a, button("D", "Lamp", 5, "Nobody") }, { "Saw", "Lamp" }), 1, "after what nothing buys")
eq(#wrong({ button("P", "One", 1, "Two"), button("Q", "Two", 1, "One") }, { "One", "Two" }), 2, "round in a circle")
eq(#wrong({ button("E", "", 1) }, {}), 1, "buys nothing")
local order, left = Rules.Play({ a, b, c }, function(h) return h.Saw and 10 or 0 end)
ok(#order == 3 and #left == 0 and near(order[2].at, 10) and near(order[3].at, 30), "played through")
order, left = Rules.Play({ b }, function() return 0 end)
ok(#order == 0 and #left == 1, "stuck")

---------------------------------------------------------------- THE MAP: read by Read itself, off its file
for _, name in ipairs({ "TY_IceWorks" }) do
	local M = dofile(root .. "/tools/tycoon_map.lua")(root, name)
	local Read, Growth, Goals, tags, map = M.Read, M.Growth, M.Goals, M.tags, M.map
	Rules, Ice = M.Rules, M.Ice
	local plots = tags.tycoon_plot or {}
	table.sort(plots, function(a_, b_) return a_.Name < b_.Name end)
	eq(#plots, 6, name .. ": plots")
	ok(#(tags.spawn_any or {}) >= 4, name .. ": somewhere to stand for whoever has no plot")

	-- THE PLACES: each with its own ice, an outpost to build, and a gate if it is for the reborn.
	local ice = Read.Ice(map)
	local areas, tiers, labels = {}, {}, {}
	for _, z_ in ipairs(ice.zones) do
		if z_.area then
			ok(not areas[z_.area], name .. ": one place called " .. z_.area)
			areas[z_.area] = z_
			ok(z_.label ~= nil and not labels[z_.label], name .. ": " .. z_.area .. " has a name of its own")
			labels[z_.label or ""] = true
		end
	end
	local gates, posts = {}, {}
	for _, inst in ipairs(tags.tycoon_gate or {}) do
		local g = Read.Gate(inst)
		gates[g.area] = g
		ok(areas[g.area] and areas[g.area].times == g.times and g.times > 0, name .. ": the gate to " .. tostring(g.area) .. " opens as its ice does")
	end
	for _, inst in ipairs(tags.tycoon_post or {}) do
		local p = Read.Post(inst)
		ok(areas[p.area] and not posts[p.area], name .. ": an outpost for " .. p.area)
		ok(p.price > 0 and p.box ~= nil, name .. ": " .. p.area .. "'s outpost costs something")
		posts[p.area] = p
	end
	local many = 0
	for key, z_ in pairs(areas) do
		many = many + 1
		ok(posts[key] ~= nil, name .. ": " .. key .. " has an outpost")
		ok(z_.times == 0 or gates[key] ~= nil, name .. ": " .. key .. " is shut until " .. z_.times .. " rebirths, so it has a gate")
	end
	ok(many >= 12, name .. ": twelve places to go")

	-- THE ICE, out on the map.
	local kinds, held = {}, {}
	for _, n_ in ipairs(ice.nodes) do
		local tier = n_.node.tier
		kinds[tier] = (kinds[tier] or 0) + 1
		local z_ = Read.ZoneAt(ice.zones, { x = n_.x, y = n_.y, z = n_.z })
		if z_ and z_.area then held[z_.area] = true end
		if tier ~= "mythic" then ok(not n_.only, name .. ": " .. n_.inst.Name .. " is there all the time") end
		local shards = 0
		for _, k in ipairs(n_.inst.kids) do if string.find(k.Name, "^Shard%d+$") then shards = shards + 1 end end
		eq(shards, n_.node.chunks, name .. ": as many shards to " .. n_.inst.Name .. " as pieces")
	end
	for _, tier in ipairs(Ice.ORDER) do ok((kinds[tier] or 0) >= 4, name .. ": enough " .. tier .. " ice") end
	for key in pairs(areas) do ok(held[key], name .. ": something to mine in " .. key) end

	-- RELICS: numbered from one, a stand for each on every plot.
	local relics = {}
	for _, inst in ipairs(tags.tycoon_relic or {}) do
		local r = Read.Relic(inst)
		ok(r.number >= 1 and not relics[r.number], name .. ": relic " .. r.number .. " once")
		relics[r.number] = r
	end
	eq(#relics, 12, name .. ": twelve relics")
	eq(#(tags.tycoon_stand or {}), 12 * #plots, name .. ": a stand for every relic on every plot")

	-- THE GOALS are about what is there.
	do
		local things = {}
		for _, b_ in ipairs(Read.Buttons(plots[1])) do for _, t in ipairs(b_.buys) do things[t] = true end end
		local world = { things = things, areas = {}, tiers = {}, relics = #relics, posts = many }
		for key in pairs(areas) do world.areas[key] = true end
		for tier in pairs(kinds) do world.tiers[tier] = true end
		for _, g in ipairs(Goals.LIST) do ok(Goals.Fits(g, world), name .. ": goal " .. g.key .. " is about something that is there") end
	end

	local rates = {}
	for _, plot in ipairs(plots) do
		local where = name .. " " .. plot.Name
		local buttons = Read.Buttons(plot)
		local things = Read.Things(plot, buttons)
		local set, home = {}, {}
		for thing, list in pairs(things) do
			set[thing] = true
			eq(#list, 1, where .. ": one " .. thing)
			for _, inst in ipairs(list) do home[inst] = thing end
		end
		for _, w in ipairs(Rules.Wrong(buttons, set)) do ok(false, where .. ": " .. w[1]) end
		for tag, most in pairs({ tycoon_spawn = 1, tycoon_sign = 1, tycoon_hopper = 1, tycoon_pad = 0 }) do
			eq(#Read.Tagged(plot, tag), most, where .. ": " .. tag)
		end
		eq(#Read.Tagged(plot, "tycoon_collector"), 5, where .. ": a bay in the yard and one in each hall")
		local function up(h)
			return function(inst)
				local p = inst
				while p and p ~= plot do
					if home[p] and not h[home[p]] then return false end
					p = p.Parent
				end
				return true
			end
		end
		local order_, left_, all = Rules.Play(buttons, function() return 1 end)
		eq(#left_, 0, where .. ": everything can be bought")
		-- At no point does anything it makes go to waste. (Every plot is the same one put down
		-- again: one of each side is looked over a step at a time.)
		if plot == plots[1] or plot == plots[#plots] then
			local h = {}
			for _, o in ipairs(order_) do
				local touched = false
				for _, thing in ipairs(o.button.buys) do h[thing] = true end
				for _, tag in ipairs({ "tycoon_dropper", "tycoon_conveyor", "tycoon_upgrader", "tycoon_collector" }) do
					for _, inst in ipairs(Read.Tagged(plot, tag, up(h))) do
						for _, thing in ipairs(o.button.buys) do if inst.Name == thing or inst.Parent.Name == thing then touched = true end end
					end
				end
				if touched then
					for _, l in ipairs(Read.Lines(plot, up(h))) do eq(l.way.ends, "paid", where .. ": " .. l.inst.Parent.Name .. "'s ice, after " .. o.button.name) end
					eq(Read.Hoppers(plot, up(h))[1].way.ends, "paid", where .. ": what goes in the hopper, after " .. o.button.name)
				end
			end
		end
		local perks = Read.Perks(plot, up(all))
		ok(perks.pick == 8 and perks.melt == 0 and perks.sled == "Cargo" and perks.carry == 48 and #perks.items == 2, where .. ": the best of everything at the end")
		local lines, drones = Read.Lines(plot, up(all)), 0
		for _, l in ipairs(lines) do
			eq(l.way.ends, "paid", where .. ": " .. l.inst.Parent.Name .. "'s ice is sold")
			eq(#l.way.met, 3, where .. ": " .. l.inst.Parent.Name .. "'s ice goes through three machines")
			if l.drone then drones = drones + 1 end
		end
		ok(#lines == 15 and drones == 7, where .. ": eight bores and seven docks")
		rates[#rates + 1] = Read.Income(lines)
	end
	for i = 2, #rates do ok(near(rates[i], rates[1], rates[1] * 1e-6), name .. ": every plot earns the same") end

	-- PLAYED, LIFE AFTER LIFE (tools/tycoon_pace.lua), by somebody who never wastes a second:
	-- so most people take half as long again, or twice.
	local P = dofile(root .. "/tools/tycoon_pace.lua")(M)
	local state, start, got = Growth.New(), 0, {}
	ok(P.buttons[1].price / P.income({}, state) < 60, name .. ": the first thing within a minute of coming in")
	for life, buff in ipairs({ "value", "lines", "power", "value", "fresh", "lines", "value", "power", "lines", "value" }) do
		local r, why = P.play(state, start)
		ok(r ~= nil, name .. ": life " .. life .. ": " .. tostring(why))
		if not r then break end
		local min_, wait = r.seconds / 60, r.longest / 60
		if SHOW then print(("life %2d: %5.1f min, %d%% built, longest wait %.1f min, %s a second"):format(life, min_, Rules.Built(P.buttons, r.have, state.times), wait, Rules.Rate(r.income))) end
		if life == 1 then
			ok(min_ > 18 and min_ < 32, name .. (": the first life in %.0f minutes"):format(min_))
			ok(r.have.Foundry and r.have.CrystalPick, name .. ": the first life gets as far as the Foundry and the Crystal Pick")
		else
			ok(min_ > 7 and min_ < 20, name .. (": life %d in %.0f minutes"):format(life, min_))
		end
		ok(wait < 5, name .. (": life %d, %.1f minutes of nothing to buy"):format(life, wait))
		ok(Rules.Built(P.buttons, r.have, state.times) >= 60, name .. ": life " .. life .. " gets to see most of its plot")
		-- Something new to buy in every life there is something new for.
		local fresh = 0
		for thing in pairs(r.have) do if not got[thing] then got[thing] = true fresh = fresh + 1 end end
		for _, z_ in pairs(areas) do if z_.times == state.times and life > 1 then fresh = fresh + 1 end end
		if life <= 8 then ok(fresh > 0, name .. ": something new in life " .. life .. ", to buy or to go to") end
		state.relics[life] = true
		start = Growth.Rebirth(state, buff)
	end
	for _, b_ in ipairs(P.buttons) do for _, t in ipairs(b_.buys) do ok(got[t], name .. ": " .. t .. " is had some time in ten lives") end end
end

if bad == 0 then print("test_tycoon: " .. n .. " ok") else os.exit(1) end
