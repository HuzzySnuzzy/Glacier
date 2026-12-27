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
local function decode(s)
	local i = 1
	local value
	local function skip() i = string.find(s, "[^ \n\r\t]", i) or #s + 1 end
	local function str()
		local j = i + 1
		while true do
			local ch = string.sub(s, j, j)
			if ch == "\\" then j = j + 2 elseif ch == '"' then break else j = j + 1 end
		end
		local out = string.gsub(string.sub(s, i + 1, j - 1), "\\(.)", "%1")
		i = j + 1
		return out
	end
	function value()
		skip()
		local ch = string.sub(s, i, i)
		if ch == "{" then
			local out = {}
			i = i + 1
			skip()
			while string.sub(s, i, i) ~= "}" do
				skip()
				local k = str()
				skip()
				i = i + 1
				out[k] = value()
				skip()
				if string.sub(s, i, i) == "," then i = i + 1 end
				skip()
			end
			i = i + 1
			return out
		elseif ch == "[" then
			local out = {}
			i = i + 1
			skip()
			while string.sub(s, i, i) ~= "]" do
				out[#out + 1] = value()
				skip()
				if string.sub(s, i, i) == "," then i = i + 1 end
				skip()
			end
			i = i + 1
			return out
		elseif ch == '"' then return str()
		elseif string.sub(s, i, i + 3) == "true" then i = i + 4 return true
		elseif string.sub(s, i, i + 4) == "false" then i = i + 5 return false
		elseif string.sub(s, i, i + 3) == "null" then i = i + 4 return nil end
		local a_, b_ = string.find(s, "^-?[%d%.eE%+%-]+", i)
		i = b_ + 1
		return tonumber(string.sub(s, a_, b_))
	end
	return value()
end

local V = {}
V.__index = V
V.__mul = function(p, k) return setmetatable({ X = p.X * k, Y = p.Y * k, Z = p.Z * k }, V) end
local function v3(x_, y_, z_) return setmetatable({ X = x_, Y = y_, Z = z_ }, V) end
local tags = {}
local Inst = {}
Inst.__index = Inst
function Inst:IsA(class) return self.ClassName == class or class == "BasePart" and (self.ClassName == "Part" or self.ClassName == "WedgePart") end
function Inst:IsDescendantOf(o)
	local p = self.Parent
	while p do if p == o then return true end p = p.Parent end
	return false
end
function Inst:GetAttribute(k) local v = self.attrs[k] return v end
function Inst:GetDescendants()
	local out = {}
	local function go(p) for _, ch in ipairs(p.kids) do out[#out + 1] = ch go(ch) end end
	go(self)
	return out
end
function Inst:GetBoundingBox()
	local lo, hi = { 1e9, 1e9, 1e9 }, { -1e9, -1e9, -1e9 }
	for _, d in ipairs(self:GetDescendants()) do
		if d.CFrame then
			for i, axis in ipairs({ "X", "Y", "Z" }) do
				local r = d.CFrame.rows[i]
				local h = (math.abs(r[1]) * d.Size.X + math.abs(r[2]) * d.Size.Y + math.abs(r[3]) * d.Size.Z) / 2
				lo[i], hi[i] = math.min(lo[i], d.CFrame.Position[axis] - h), math.max(hi[i], d.CFrame.Position[axis] + h)
			end
		end
	end
	return { Position = v3((lo[1] + hi[1]) / 2, (lo[2] + hi[2]) / 2, (lo[3] + hi[3]) / 2), RightVector = v3(1, 0, 0), UpVector = v3(0, 1, 0), LookVector = v3(0, 0, -1) },
		v3(hi[1] - lo[1], hi[2] - lo[2], hi[3] - lo[3])
end
local function build(node, parent, name)
	local p = node.properties or {}
	local inst = setmetatable({ ClassName = node.className, Name = node.name or name, Parent = parent, attrs = node.attributes or {}, kids = {} }, Inst)
	if p.Size and p.CFrame then
		local cf = p.CFrame.CFrame
		local o = cf.orientation
		inst.Size = v3(p.Size[1], p.Size[2], p.Size[3])
		inst.CFrame = { rows = o, Position = v3(cf.position[1], cf.position[2], cf.position[3]), RightVector = v3(o[1][1], o[2][1], o[3][1]),
			UpVector = v3(o[1][2], o[2][2], o[3][2]), LookVector = v3(-o[1][3], -o[2][3], -o[3][3]) }
	end
	for _, tag in ipairs(p.Tags and p.Tags.Tags or {}) do
		tags[tag] = tags[tag] or {}
		table.insert(tags[tag], inst)
	end
	for _, k in ipairs(node.children or {}) do table.insert(inst.kids, build(k, inst)) end
	return inst
end

local Read
do
	local src = assert(io.open(PACK .. "Systems/Tycoon/Read.luau")):read("*a")
	local env = setmetatable({
		game = { GetService = function() return { GetTagged = function(_, tag) return tags[tag] or {} end } end },
		script = { Parent = { WaitForChild = function(_, k) return k end } },
		require = function(k) return assert(({ Rules = Rules, Ice = Ice })[k], k) end,
	}, { __index = _G })
	Read = assert(loadstring(src, "Read"))
	setfenv(Read, env)
	Read = Read()
end

for _, name in ipairs({ "TY_IceWorks" }) do
	tags = {}
	local f = assert(io.open(PACK .. "Maps/" .. name .. ".model.json"))
	local map = build(decode(f:read("*a")), nil, name)
	f:close()
	local plots = tags.tycoon_plot or {}
	eq(#plots, 6, name .. ": plots")
	ok(#(tags.spawn_any or {}) >= 4, name .. ": somewhere to stand for whoever has no plot")
	-- The ice, out on the map.
	local nodes, kinds = {}, {}
	for _, inst in ipairs(tags.tycoon_ice or {}) do
		local n_ = Read.Node(inst)
		nodes[#nodes + 1] = n_
		kinds[n_.node.tier] = (kinds[n_.node.tier] or 0) + 1
		eq(n_.only, n_.node.tier == "mythic", name .. ": " .. inst.Name .. " only in a blizzard")
		local shards = 0
		for _, k in ipairs(inst.kids) do if string.find(k.Name, "^Shard%d+$") then shards = shards + 1 end end
		eq(shards, n_.node.chunks, name .. ": as many shards to " .. inst.Name .. " as pieces")
	end
	ok((kinds.common or 0) >= 18 and (kinds.uncommon or 0) >= 12 and (kinds.rare or 0) >= 8 and (kinds.mythic or 0) >= 4, name .. ": ice of every kind")
	local zones = {}
	for _, inst in ipairs(tags.tycoon_zone or {}) do zones[#zones + 1] = Read.Zone(inst) end
	eq(#zones, 2, name .. ": two places it melts at its own pace")
	for _, n_ in ipairs(nodes) do
		local melt = 1
		for _, z_ in ipairs(zones) do if Rules.Within(z_.box, { x = n_.x, y = 3, z = n_.z }) then melt = z_.melt end end
		eq(melt, ({ common = 1, uncommon = 0.5, rare = 1.5, mythic = 1 })[n_.node.tier], name .. ": where " .. n_.inst.Name .. " stands")
	end
	local rates, ice = {}, Read.Ice(map)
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
		for tag, most in pairs({ tycoon_spawn = 1, tycoon_sign = 1, tycoon_collector = 1, tycoon_hopper = 1, tycoon_pad = 0 }) do
			eq(#Read.Tagged(plot, tag), most, where .. ": " .. tag)
		end
		-- As it is with those things bought.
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
		local function lines(h) return Read.Lines(plot, up(h)) end
		-- By hand: the best there is for that pick and sled, somebody not too quick about it.
		local function byHand(h) return Read.ByHand(plot, up(h), ice) end
		local function earns(h) return Read.Income(lines(h)) + (byHand(h)) end
		ok(buttons[1].price > 0 and buttons[1].price / earns({}) < 60, where .. ": the first within a minute of coming in")
		local order_, left_, all = Rules.Play(buttons, earns)
		eq(#left_, 0, where .. ": everything can be bought")
		-- At no point does anything it makes go to waste.
		local h = {}
		for _, o in ipairs(order_) do
			for _, thing in ipairs(o.button.buys) do h[thing] = true end
			for _, l in ipairs(lines(h)) do
				eq(l.way.ends, "paid", where .. ": " .. l.inst.Parent.Name .. "'s blocks, after " .. o.button.name)
			end
			eq(Read.Hoppers(plot, up(h))[1].way.ends, "paid", where .. ": what goes in the hopper, after " .. o.button.name)
		end
		local done = order_[#order_].at
		ok(done > 30 * 60 and done < 80 * 60, where .. (": all of it in %.0f minutes"):format(done / 60))
		-- No long wait for any one thing, or everybody has gone home by it.
		local was = 0
		for _, o in ipairs(order_) do
			ok(o.at - was < 11 * 60, where .. (": %.1f minutes of nothing before %s"):format((o.at - was) / 60, o.button.name))
			was = o.at
		end
		local perks = Read.Perks(plot, up(all))
		ok(perks.pick == 4 and perks.melt == 0 and perks.sled == "Motor" and perks.carry == 24, where .. ": the best of everything at the end")
		for _, l in ipairs(lines(all)) do eq(#l.way.met, 3, where .. ": " .. l.inst.Parent.Name .. "'s ice goes through all three machines") end
		rates[#rates + 1] = Read.Income(lines(all))
		if SHOW and plot == plots[1] then
			local hh = {}
			for _, o in ipairs(order_) do
				for _, thing in ipairs(o.button.buys) do hh[thing] = true end
				local hand, what = byHand(hh)
				print(("%6.1f min  %-16s %-8s then %s a second by hand (%s), %s by drones"):format(o.at / 60, o.button.label, Rules.Money(o.button.price), Rules.Rate(hand), tostring(what), Rules.Rate(Read.Income(lines(hh)))))
			end
			for _, l in ipairs(lines(all)) do print(l.inst.Parent.Name, l.way.value, ("%.1f s"):format(l.way.travel), #l.way.points .. " points") end
		end
	end
	for i = 2, #rates do ok(near(rates[i], rates[1], 0.01), name .. ": every plot earns the same") end
end

if bad == 0 then print("test_tycoon: " .. n .. " ok") else os.exit(1) end
