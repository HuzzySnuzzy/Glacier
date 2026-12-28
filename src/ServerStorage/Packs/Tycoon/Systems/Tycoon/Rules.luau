-- ModuleScript: Tycoon/Rules -- a tycoon's rules, and nothing of Roblox's:
-- what can be bought when, where what a dropper makes ends up and what it is
-- worth by then, how money is written, what is saved. The server (Gamemodes/
-- Tycoon) plays by it, every client draws by it, Glacier Dev Tools checks a plot
-- with it, and tools/test_tycoon.lua tests it.
--
-- Plain Lua 5.1 (Dev Tools runs it too). Points are { x, y, z }; a box is
-- { at = point, size = point, right =, up =, back = } (the last three its own axes;
-- its front is the other way from `back`, as a part's is).

local Rules = {}

local floor, max, min, abs, sqrt = math.floor, math.max, math.min, math.abs, math.sqrt

--=====================================================================
-- MONEY
--=====================================================================

-- (K, M, B, T, then quadrillions, quintillions, sextillions... as every such game writes them.)
local STEPS = { { 1e33, "Dc" }, { 1e30, "No" }, { 1e27, "Oc" }, { 1e24, "Sp" }, { 1e21, "Sx" }, { 1e18, "Qi" }, { 1e15, "Q" }, { 1e12, "T" }, { 1e9, "B" }, { 1e6, "M" }, { 1e3, "K" } }

-- "$1,250", "$12.5K", "$3.4M". All of it up to 9,999.
function Rules.Money(n)
	n = tonumber(n) or 0
	if n ~= n then n = 0 end
	local sign = n < 0 and "-" or ""
	n = floor(abs(n) + 1e-6)
	if n >= 10000 then
		for _, s in ipairs(STEPS) do
			if n >= s[1] then
				-- (Down, not to the nearest: never more than there is.)
				local v = n / s[1]
				local places = v >= 100 and 0 or v >= 10 and 1 or 2
				local by = 10 ^ places
				local text = string.format("%." .. places .. "f", floor(v * by + 1e-6) / by)
				if string.find(text, ".", 1, true) then text = string.gsub(string.gsub(text, "0+$", ""), "%.$", "") end
				return sign .. "$" .. text .. s[2]
			end
		end
	end
	local text = string.format("%d", n)
	if #text > 3 then text = string.sub(text, 1, #text - 3) .. "," .. string.sub(text, -3) end
	return sign .. "$" .. text
end

-- What comes in a second, which starts out small: "$1.5", "$12", "$3.4K".
function Rules.Rate(n)
	n = max(tonumber(n) or 0, 0)
	if n < 10 and n * 10 % 10 >= 0.5 then
		local text = string.format("%.1f", n)
		return "$" .. (string.gsub(text, "%.0$", ""))
	end
	return Rules.Money(floor(n + 0.5))
end

--=====================================================================
-- BUTTONS
--=====================================================================

-- "Walls, Roof" -> { "Walls", "Roof" }: each once, in the order written.
function Rules.Names(text)
	local out, seen = {}, {}
	for part in string.gmatch(type(text) == "string" and text or "", "[^,;]+") do
		part = string.gsub(string.gsub(part, "^%s+", ""), "%s+$", "")
		if part ~= "" and not seen[part] then
			seen[part] = true
			table.insert(out, part)
		end
	end
	return out
end

-- What a thing is called on its button when nobody has said: "UpperFloor_2" ->
-- "UPPER FLOOR 2".
function Rules.Label(name)
	name = string.gsub(tostring(name or ""), "_", " ")
	name = string.gsub(name, "(%l)(%u)", "%1 %2")
	name = string.gsub(name, "(%a)(%d)", "%1 %2")
	return string.upper((string.gsub(string.gsub(name, "%s+", " "), "^%s+", "")))
end

-- A button: { buys = { names }, after = { names }, price }. `have`: a set of the
-- names bought. It is done with once all it buys is had.
function Rules.Done(button, have)
	if #button.buys == 0 then return false end
	for _, name in ipairs(button.buys) do
		if not have[name] then return false end
	end
	return true
end

-- Is it for somebody with so many rebirths behind them? (`times` nil: whoever they are.)
function Rules.Born(button, times) return times == nil or times >= (button.times or 0) end

-- How much of all there is to buy, 0 to 100. (Of what those rebirths let them, that is.)
function Rules.Built(buttons, have, times)
	local n, of = 0, 0
	for _, b in ipairs(buttons) do
		if Rules.Born(b, times) then
			of = of + 1
			if Rules.Done(b, have) then n = n + 1 end
		end
	end
	return of > 0 and floor(n / of * 100) or 0
end

-- Up to be bought: not had, and everything it comes after is.
function Rules.Open(button, have, times)
	if #button.buys == 0 or Rules.Done(button, have) or not Rules.Born(button, times) then return false end
	for _, name in ipairs(button.after) do
		if not have[name] then return false end
	end
	return true
end

function Rules.Price(n)
	n = tonumber(n) or 0
	if n ~= n or n < 0 then return 0 end
	return floor(n)
end

--=====================================================================
-- THE LINE: from a dropper to the collector
--=====================================================================
-- Nothing is simulated: the way a block goes is worked out once, from where the
-- belts are, and everybody -- the server paying for it, every client drawing it --
-- knows from the clock alone where each one is. So it cannot jam, fall off
-- because somebody lagged, or cost the server anything.

local function vec(x, y, z) return { x = x, y = y, z = z } end
local function add(a, b, k) return vec(a.x + b.x * k, a.y + b.y * k, a.z + b.z * k) end
local function sub(a, b) return vec(a.x - b.x, a.y - b.y, a.z - b.z) end
local function dot(a, b) return a.x * b.x + a.y * b.y + a.z * b.z end
local function dist(a, b) local d = sub(a, b) return sqrt(dot(d, d)) end

Rules.GRAVITY = 90          -- studs a second a second: how fast a block falls onto the belt
Rules.BELT = 8              -- a belt's studs a second, unless it says
Rules.EVERY = 2             -- a dropper's seconds, unless it says
Rules.VALUE = 5
Rules.FALL = 60             -- as far down as a block looks for something to land on
local MOST = 40             -- pieces to a way: past it, it goes round and round

-- A point as the box has it: along its right, its up, its back.
local function inside(box, p)
	local d = sub(p, box.at)
	return dot(d, box.right), dot(d, box.up), dot(d, box.back)
end

-- Straight down from `p`: where the box's top is, or nil if it is not under it.
local function topUnder(box, p)
	if box.up.y < 0.2 then return nil end
	local middle = add(box.at, box.up, box.size.y / 2)
	local t = dot(sub(p, middle), box.up) / box.up.y
	if t < -0.6 or t > Rules.FALL then return nil end
	local at = vec(p.x, p.y - t, p.z)
	local x, _, z = inside(box, at)
	if abs(x) > box.size.x / 2 + 0.05 or abs(z) > box.size.z / 2 + 0.05 then return nil end
	return at, t
end

-- How far along from `a` towards `b` (0 to 1) it comes into the box; nil: it does not.
local function enters(box, a, b)
	local ax, ay, az = inside(box, a)
	local bx, by, bz = inside(box, b)
	local from, to = 0, 1
	for _, axis in ipairs({ { ax, bx, box.size.x / 2 }, { ay, by, box.size.y / 2 }, { az, bz, box.size.z / 2 } }) do
		local p, q, h = axis[1], axis[2], axis[3]
		local d = q - p
		if abs(d) < 1e-9 then
			if abs(p) > h then return nil end
		else
			local t1, t2 = (-h - p) / d, (h - p) / d
			if t1 > t2 then t1, t2 = t2, t1 end
			from, to = max(from, t1), min(to, t2)
			if from > to then return nil end
		end
	end
	return from
end

-- THE WAY of what this dropper makes. `dropper`: { box, value }; `belts`:
-- { { box, speed } }; `upgraders`: { { box, times, adds } }; `collectors`: { { box } };
-- `size`: how big the block is. Returns
--   { points = { { at, t, fall } }, travel = seconds, ends = "paid" | "falls" | "round",
--     value = what it is worth at the end, ups = { t, ... }, last = the belt it left,
--     met = { { times, adds, makes }, ... } the upgraders, in the order of ups }
-- where a point's `fall` is true if it falls to it, and points are where the
-- block's middle is.
function Rules.Way(dropper, belts, upgraders, collectors, size)
	local half = (size or 1) / 2
	local value = tonumber(dropper.value) or Rules.VALUE
	local out = { points = {}, ups = {}, met = {}, ends = "falls", value = 0 }
	local lift = vec(0, half, 0)
	local t = 0
	local used = {}

	local function put(at, dt, fall)
		t = t + dt
		table.insert(out.points, { at = add(at, lift, 1), t = t, fall = fall or nil })
	end
	local function paid(at)
		out.ends, out.value, out.travel = "paid", value, t
		return out
	end
	-- What it passes through on the way: each once.
	local function pass(a, b, from, dt)
		local met = {}
		for i, u in ipairs(upgraders or {}) do
			if not used[i] then
				local k = enters(u.box, add(a, lift, 1), add(b, lift, 1))
				if k then table.insert(met, { k = k, i = i, u = u }) end
			end
		end
		table.sort(met, function(x, y) return x.k == y.k and x.i < y.i or x.k < y.k end)
		for _, m in ipairs(met) do
			used[m.i] = true
			value = value * (tonumber(m.u.times) or 1) + (tonumber(m.u.adds) or 0)
			table.insert(out.ups, from + dt * m.k)
			table.insert(out.met, { times = tonumber(m.u.times) or 1, adds = tonumber(m.u.adds) or 0, makes = m.u.makes })
		end
	end

	-- What is under a point: the highest belt or collector top.
	local function under(p, but)
		local best, at, d, kind
		for _, b in ipairs(belts or {}) do
			if b ~= but then
				local hit, far = topUnder(b.box, p)
				if hit and (not d or far < d) then best, at, d, kind = b, hit, far, "belt" end
			end
		end
		for _, c in ipairs(collectors or {}) do
			local hit, far = topUnder(c.box, p)
			if hit and (not d or far < d) then best, at, d, kind = c, hit, far, "collector" end
		end
		return best, at, max(d or 0, 0), kind
	end

	local p = add(dropper.box.at, dropper.box.up, -dropper.box.size.y / 2)
	p.y = p.y - half * 2
	put(p, 0)
	local on, centre = nil, false
	for _ = 1, MOST do
		-- DOWN, onto whatever is there.
		local belt, at, down, kind = under(p, on)
		if not belt then
			local low = vec(p.x, p.y - 12, p.z)
			put(low, sqrt(2 * 12 / Rules.GRAVITY), true)
			out.travel, out.last = t, on
			return out
		end
		if down > 0.05 then
			local dt = sqrt(2 * down / Rules.GRAVITY)
			pass(p, at, t, dt)
			put(at, dt, true)
		end
		p = at
		if kind == "collector" then return paid(p) end

		-- ALONG IT to its front end; first to its middle, coming off another belt.
		local speed = max(tonumber(belt.speed) or Rules.BELT, 0.5)
		local box = belt.box
		local legs = {}
		local x, _, z = inside(box, p)
		if centre and abs(x) > 0.05 then
			local mid = add(p, box.right, -x)
			table.insert(legs, mid)
			p = mid
		end
		local run = z + box.size.z / 2
		if run > 0.01 then table.insert(legs, add(p, box.back, -run)) end
		local from = at
		for _, to in ipairs(legs) do
			local first
			for _, c in ipairs(collectors or {}) do
				local k = enters(c.box, add(from, lift, 1), add(to, lift, 1))
				if k and (not first or k < first) then first = k end
			end
			local stop = first and add(from, sub(to, from), first) or to
			local dt = dist(from, stop) / speed
			pass(from, stop, t, dt)
			if dt > 0 then put(stop, dt) end
			if first then return paid(stop) end
			from = stop
		end
		-- A little past the end of it, to see what is next.
		on, centre = belt, true
		p = add(from, box.back, -(half * 0.5 + 0.3))
	end
	out.ends, out.travel = "round", t
	return out
end

-- Where a block is `age` seconds after it was dropped; nil: not on its way.
function Rules.At(points, age)
	if age < 0 then return nil end
	for i = 2, #points do
		local b = points[i]
		if age <= b.t then
			local a = points[i - 1]
			local dt = b.t - a.t
			local k = dt > 0 and (age - a.t) / dt or 1
			local y = b.fall and k * k or k
			return a.at.x + (b.at.x - a.at.x) * k, a.at.y + (b.at.y - a.at.y) * y, a.at.z + (b.at.z - a.at.z) * k
		end
	end
	return nil
end

-- How many blocks have come to the end by `now`, the first dropped at `from`.
function Rules.Arrived(now, from, every, travel)
	local t = now - from - travel
	if t < 0 then return 0 end
	return floor(t / max(every, 0.05) + 1e-6) + 1
end

-- The way, as an attribute can hold it, and back.
function Rules.Pack(points)
	local out = {}
	for _, p in ipairs(points) do
		table.insert(out, string.format("%s%.2f,%.2f,%.2f,%.3f", p.fall and "f" or "", p.at.x, p.at.y, p.at.z, p.t))
	end
	return table.concat(out, ";")
end

function Rules.Unpack(text)
	local out = {}
	for fall, x, y, z, t in string.gmatch(type(text) == "string" and text or "", "(f?)(%-?[%d%.]+),(%-?[%d%.]+),(%-?[%d%.]+),(%-?[%d%.]+)") do
		table.insert(out, { at = vec(tonumber(x), tonumber(y), tonumber(z)), t = tonumber(t), fall = fall == "f" or nil })
	end
	return out
end

-- What a set of droppers brings in a second: { { ends, value, every } }.
function Rules.Income(ways)
	local n = 0
	for _, w in ipairs(ways) do
		if w.ends == "paid" then n = n + w.value / max(w.every, 0.05) end
	end
	return n
end

--=====================================================================
-- STANDING ON THINGS
--=====================================================================

-- Are these feet on it? (`more`: studs out from its edges.)
function Rules.On(box, feet, more)
	local x, y, z = inside(box, feet)
	more = more or 0.6
	return abs(x) <= box.size.x / 2 + more and abs(z) <= box.size.z / 2 + more and y >= -box.size.y / 2 - 1 and y <= box.size.y / 2 + 2.5
end

-- Within a box (a plot), whatever the height over it.
function Rules.Within(box, p, more)
	local x, y, z = inside(box, p)
	more = more or 0
	return abs(x) <= box.size.x / 2 + more and abs(z) <= box.size.z / 2 + more and y >= -box.size.y / 2 - 10 and y <= box.size.y / 2 + 60
end

--=====================================================================
-- SAVES
--=====================================================================
-- section.maps[<map>] = { cash = 1250, bought = { "Saw1", "Saw2" }, stats = { sold = 12 } }: a
-- tycoon for each map. Read as if anybody had written it.

Rules.STATS = { "sold", "earned", "mined" }     -- what is counted, for ever

-- (The last of what it returns: what Growth keeps, as it was written.)
function Rules.Read(section, map)
	local maps = type(section) == "table" and type(section.maps) == "table" and section.maps or {}
	local s = type(maps[map]) == "table" and maps[map] or {}
	local cash = tonumber(s.cash) or 0
	if cash ~= cash or cash < 0 or cash == math.huge then cash = 0 end
	local have = {}
	for _, name in pairs(type(s.bought) == "table" and s.bought or {}) do
		if type(name) == "string" then have[name] = true end
	end
	local stats = {}
	for _, k in ipairs(Rules.STATS) do
		local n = tonumber(type(s.stats) == "table" and s.stats[k]) or 0
		stats[k] = n == n and n > 0 and n < math.huge and floor(n) or 0
	end
	return floor(cash), have, stats, s.grow
end

function Rules.Write(section, map, cash, have, stats, grow)
	if type(section) ~= "table" then return end
	if type(section.maps) ~= "table" then section.maps = {} end
	local list = {}
	for name in pairs(have) do table.insert(list, name) end
	table.sort(list)
	local counts = {}
	for _, k in ipairs(Rules.STATS) do counts[k] = floor(max(tonumber(stats and stats[k]) or 0, 0)) end
	section.maps[map] = { cash = floor(max(tonumber(cash) or 0, 0)), bought = list, stats = counts, grow = grow }
end

--=====================================================================
-- CHECKING A PLOT
--=====================================================================

-- PLAYED THROUGH, always buying the cheapest there is: { { button, at (seconds) } }, and
-- the buttons never got to. `earns(have)`: what comes in a second with those things.
-- `start`: the money begun with.
-- `times`: with so many rebirths behind them (nil: enough for anything).
function Rules.Play(buttons, earns, start, times)
	local have, cash, t = {}, start or 0, 0
	local order, left = {}, {}
	for _ = 1, #buttons do
		local best
		for _, b in ipairs(buttons) do
			if Rules.Open(b, have, times) and (not best or b.price < best.price) then best = b end
		end
		if not best then break end
		if best.price > cash then
			local rate = earns(have)
			if rate <= 0 then break end
			t = t + (best.price - cash) / rate
			cash = best.price
		end
		cash = cash - best.price
		for _, name in ipairs(best.buys) do have[name] = true end
		table.insert(order, { button = best, at = t })
	end
	for _, b in ipairs(buttons) do
		if not Rules.Done(b, have) then table.insert(left, b) end
	end
	return order, left, have
end

-- WHAT IS WRONG with a plot's buttons: { { text, button } }. `things`: a set of the
-- names there are in it.
function Rules.Wrong(buttons, things)
	local out, by = {}, {}
	for _, b in ipairs(buttons) do
		if #b.buys == 0 then table.insert(out, { b.name .. " buys nothing: say what in Buys", b }) end
		for _, name in ipairs(b.buys) do
			if not things[name] then
				table.insert(out, { b.name .. " buys " .. name .. ", and there is no " .. name .. " in the plot", b })
			end
			if by[name] then
				table.insert(out, { b.name .. " and " .. by[name].name .. " both buy " .. name, b })
			end
			by[name] = by[name] or b
		end
	end
	for _, b in ipairs(buttons) do
		for _, name in ipairs(b.after) do
			if not by[name] then
				table.insert(out, { b.name .. " comes after " .. name .. ", which no button buys: it never shows up", b })
			end
		end
	end
	-- (Round in a circle: each waits for the other.)
	local have = {}
	for _ = 1, #buttons do
		for _, b in ipairs(buttons) do
			if Rules.Open(b, have) then for _, name in ipairs(b.buys) do have[name] = true end end
		end
	end
	for _, b in ipairs(buttons) do
		local known = #b.buys > 0
		for _, name in ipairs(b.after) do known = known and by[name] ~= nil end
		if known and not Rules.Done(b, have) then
			table.insert(out, { b.name .. " can never be bought: what it comes after waits for it, or never shows up itself", b })
		end
	end
	return out
end

return Rules
