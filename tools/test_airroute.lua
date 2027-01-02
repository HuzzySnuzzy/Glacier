-- The way through the air (GlacierModules/AirRoute): in small rooms, and over the Tycoon
-- pack's own map, from every drone's dock to the ice it goes for, with nothing built on
-- the plots and with all of it:   lua5.1 tools/test_airroute.lua .  [show]
local root = arg[1] or "."
local packAt = dofile((arg[1] or ".") .. "/tools/pack_there.lua")
local SHOW = arg[2] == "show"
local bad, n = 0, 0
local function ok(v, what)
	n = n + 1
	if not v then bad = bad + 1 print("FAIL: " .. what) end
end
local Air = dofile(root .. "/src/ReplicatedStorage/GlacierModules/AirRoute.luau")
local function p3(x, y, z) return { x = x, y = y, z = z } end

---------------------------------------------------------------- boxes in the way
-- One: its middle, half its size, its own axes (as columns).
local function box(at, size, rows)
	rows = rows or { { 1, 0, 0 }, { 0, 1, 0 }, { 0, 0, 1 } }
	return { at = at, half = { size[1] / 2, size[2] / 2, size[3] / 2 }, rows = rows, reach = math.sqrt(size[1] ^ 2 + size[2] ^ 2 + size[3] ^ 2) / 2 }
end
local function into(b, p)
	local d, out = { p.x - b.at[1], p.y - b.at[2], p.z - b.at[3] }, {}
	for a = 1, 3 do out[a] = d[1] * b.rows[1][a] + d[2] * b.rows[2][a] + d[3] * b.rows[3][a] end
	return out
end
-- Does the line meet it, `more` studs fatter? (Not if it begins inside: a cast does not.)
local function meets(b, from, to, more)
	local o, e = into(b, from), into(b, to)
	local lo, hi, began = 0, 1, false
	for a = 1, 3 do
		local h, v = b.half[a] + more, e[a] - o[a]
		if math.abs(v) < 1e-9 then
			if math.abs(o[a]) > h then return false end
		else
			local t1, t2 = (-h - o[a]) / v, (h - o[a]) / v
			if t1 > t2 then t1, t2 = t2, t1 end
			if t1 > lo then lo, began = t1, true end
			if t2 < hi then hi = t2 end
		end
	end
	return lo <= hi and began
end
local function off(b, p)
	local o, d = into(b, p), 0
	for a = 1, 3 do d = d + math.max(math.abs(o[a]) - b.half[a], 0) ^ 2 end
	return math.sqrt(d)
end
local asked = 0
local CELL = 24
-- What is near a place, off a grid of them.
local function world(list)
	local grid = {}
	for _, b in ipairs(list) do
		for i = math.floor((b.at[1] - b.reach - 5) / CELL), math.floor((b.at[1] + b.reach + 5) / CELL) do
			for k = math.floor((b.at[3] - b.reach - 5) / CELL), math.floor((b.at[3] + b.reach + 5) / CELL) do
				local key = i * 1000 + k
				grid[key] = grid[key] or {}
				table.insert(grid[key], b)
			end
		end
	end
	local stamp = 0
	local function each(x1, x2, z1, z2, fn)
		stamp = stamp + 1
		for i = math.floor(math.min(x1, x2) / CELL), math.floor(math.max(x1, x2) / CELL) do
			for k = math.floor(math.min(z1, z2) / CELL), math.floor(math.max(z1, z2) / CELL) do
				for _, b in ipairs(grid[i * 1000 + k] or {}) do
					if b.stamp ~= stamp then
						b.stamp = stamp
						if fn(b) then return true end
					end
				end
			end
		end
		return false
	end
	return {
		clear = function(size)
			return function(a, b)
				asked = asked + 1
				return not each(a.x, b.x, a.z, b.z, function(one) return meets(one, a, b, size) or meets(one, a, b, 0) end)
			end
		end,
		near = function(p)
			local best = math.huge
			each(p.x, p.x, p.z, p.z, function(one) best = math.min(best, off(one, p)) end)
			return best
		end,
	}
end

---------------------------------------------------------------- small rooms
local FREE = function() return true end
local way = Air.Find(p3(0, 0, 0), p3(40, 0, 0), FREE)
ok(#way == 4 and way[1].x == 0 and way[2].y == 8 and way[3].x == 40 and way[3].y == 8 and way[4].y == 0, "up, across and down with nothing in the way")
way = Air.Find(p3(0, 0, 0), p3(40, 0, 0), FREE, { lift = 0 })
ok(#way == 2, "straight there, asked not to climb: " .. #way)
-- A wall between: over it, and no higher than it has to be.
local wall = world({ box({ 20, 10, 0 }, { 2, 40, 400 }) })
way = Air.Find(p3(0, 0, 0), p3(40, 0, 0), wall.clear(2))
local top = 0
for _, p in ipairs(way) do top = math.max(top, p.y) end
ok(top > 32 and top < 45, "over the wall: " .. top)
-- A room with a door in the far side: in by the door.
local ROOM = { box({ 40, 20, 0 }, { 40, 2, 40 }), box({ 20, 10, 0 }, { 2, 20, 40 }), box({ 40, 10, -20 }, { 40, 20, 2 }), box({ 40, 10, 20 }, { 40, 20, 2 }),
	box({ 60, 10, -13 }, { 2, 20, 14 }), box({ 60, 10, 13 }, { 2, 20, 14 }), box({ 40, -1, 0 }, { 400, 2, 400 }) }
local room = world(ROOM)
way = Air.Find(p3(0, 4, 0), p3(40, 4, 0), room.clear(2))
ok(way ~= nil, "a way in")
local east = 0
for _, p in ipairs(way or {}) do east = math.max(east, p.x) end
ok(east > 60, "round and in by the door: " .. east)
ok(way ~= nil and #way <= 9, "only the points it turns at: " .. #(way or {}))
for i = 2, #(way or {}) do ok(room.clear(1.9)(way[i - 1], way[i]), "each leg of it is clear") end
-- No door: none, and it says so before long.
local shut = {}
for i, b in ipairs(ROOM) do shut[i] = b end
table.insert(shut, box({ 60, 10, 0 }, { 2, 20, 40 }))
asked = 0
local none, why = Air.Find(p3(0, 4, 0), p3(40, 4, 0), world(shut).clear(2))
ok(none == nil and why == "closed in", "shut in: " .. tostring(why))
ok(asked < 6000, "found out soon: " .. asked)
asked = 0
none, why = Air.Find(p3(40, 4, 0), p3(0, 4, 0), world(shut).clear(2))
ok(none == nil and why == "closed in" and asked < 1500, "and the same the other way: " .. asked)
none, why = Air.Find(p3(0, 4, 0), p3(40, 4, 0), room.clear(2), { most = 5 })
ok(none == nil and why == "too far", "it stops looking: " .. tostring(why))

---------------------------------------------------------------- flying it
local sharp = { p3(0, 0, 0), p3(0, 10, 0), p3(30, 10, 0), p3(30, 0, 0) }
local soft = Air.Round(sharp, 3)
local flown = Air.Way(soft)
ok(flown.long < 50 and flown.long > 45, "a little shorter for the curves: " .. flown.long)
local wide = 0
for s = 0, 200 do
	local x, y = Air.At(flown, flown.long * s / 200)
	local d = math.min(math.max(math.abs(x), y - 10, 0), math.max(math.abs(y - 10), 0), math.abs(x - 30))
	wide = math.max(wide, d)
end
ok(wide < 1.1, "near the way as it was: " .. wide)
local x, y, z, dx, dy = Air.At(flown, 0)
ok(x == 0 and y == 0 and dy == 1 and dx == 0, "it starts at the start, going up")
x, y = Air.At(flown, 1e9)
ok(x == 30 and y == 0, "and ends at the end")
x, y, z, dx, dy = Air.At(flown, flown.long / 2)
ok(math.abs(x - 15) < 1e-6 and y == 10 and dx == 1 and dy == 0, "half way, on its way across")
local back = Air.Unpack(Air.Pack(sharp))
ok(#back == 4 and back[3].x == 30 and back[3].y == 10, "there and back through an attribute")
ok(Air.Unpack(nil) == nil and Air.Unpack("rubbish") == nil and Air.Unpack("") == nil, "nothing, and rubbish")
ok(select("#", Air.At(Air.Way({ p3(1, 2, 3) }), 5)) == 6, "one point is a place too")

---------------------------------------------------------------- THE ICE WORKS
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

if packAt("Tycoon") then
local file = assert(io.open(root .. "/" .. packAt("Tycoon") .. "/Maps/TY_IceWorks.model.json"))
local map = decode(file:read("*a"))
file:close()
local START = { Ground = true }                 -- (of a plot: what is there before anything is bought)
local solid, bought, docks, ice = {}, {}, {}, {}
local function tagged(node, tag)
	local tags = node.properties and node.properties.Tags or {}
	for _, t in ipairs(tags.Tags or tags) do if t == tag then return true end end
	return false
end
local function walk(node, plot, thing)
	local p = node.properties or {}
	if tagged(node, "tycoon_plot") then plot = node.name end
	if tagged(node, "tycoon_ice") then
		local lo, hi = { 1e9, 1e9, 1e9 }, { -1e9, -1e9, -1e9 }
		for _, kid in ipairs(node.children) do
			local at, size, rows = kid.properties.CFrame.CFrame.position, kid.properties.Size, kid.properties.CFrame.CFrame.orientation
			for a = 1, 3 do
				local h = (math.abs(rows[a][1]) * size[1] + math.abs(rows[a][2]) * size[2] + math.abs(rows[a][3]) * size[3]) / 2
				lo[a], hi[a] = math.min(lo[a], at[a] - h), math.max(hi[a], at[a] + h)
			end
		end
		table.insert(ice, { tier = node.attributes.Tier, name = node.name, at = p3((lo[1] + hi[1]) / 2, hi[2], (lo[3] + hi[3]) / 2) })
	end
	if p.Size and p.CFrame then
		local cf = p.CFrame.CFrame
		if tagged(node, "tycoon_dropper") and node.attributes.Drone then table.insert(docks, { plot = plot, tier = node.attributes.Drone, at = p3(cf.position[1], cf.position[2], cf.position[3]) }) end
		if p.CanCollide ~= false then table.insert((plot and thing) and bought or solid, box(cf.position, p.Size, cf.orientation)) end
	end
	-- (What is in a model of its own on a plot is what a button buys.)
	for _, kid in ipairs(node.children or {}) do walk(kid, plot, thing or (plot and node.name ~= plot and node.className == "Model" and node.name) or nil) end
end
walk(map, nil, nil)
ok(#docks == 42 and #solid > 200 and #bought > 200, ("the map: %d docks, %d parts, %d more to buy"):format(#docks, #solid, #bought))
local all = {}
for _, b in ipairs(solid) do table.insert(all, b) end
for _, b in ipairs(bought) do table.insert(all, b) end
local UP, HOVER, SIZE, BODY = 2.6, 2.4, 3.4, 2.2        -- (Gamemodes/Tycoon/Drones)
for _, case in ipairs({ { "bare", world(solid) }, { "all built", world(all) } }) do
	local name, w = case[1], case[2]
	local clear = w.clear(SIZE)
	local worst, longest, spent = 0, 0, 0
	for _, d in ipairs(docks) do
		local list = {}
		for _, one in ipairs(ice) do if one.tier == d.tier then table.insert(list, { one = one, far = Air.Far(d.at, one.at) }) end end
		table.sort(list, function(a, b) return a.far < b.far end)
		for i = 1, 3 do
			local to = list[i].one
			local home = p3(d.at.x, d.at.y + UP, d.at.z)
			asked = 0
			local found, no = Air.Find(home, Air.Spot(p3(to.at.x, to.at.y + HOVER, to.at.z), clear), clear)
			worst, spent = math.max(worst, asked), spent + asked
			local label = ("%s, %s's %s drone to %s"):format(name, d.plot, d.tier, to.name)
			ok(found ~= nil, label .. ": no way (" .. tostring(no) .. ")")
			if found then
				local go = Air.Way(Air.Round(found, 3))
				longest = math.max(longest, go.long)
				ok(#found <= 14, label .. ": " .. #found .. " points")
				-- Nothing solid where its rotors are, once it is up from its dock.
				local touch, where = math.huge, nil
				for s = 3, go.long, 0.5 do
					local px, py, pz = Air.At(go, s)
					local at = w.near(p3(px, py, pz))
					if at < touch then touch, where = at, ("%.0f %.0f %.0f"):format(px, py, pz) end
				end
				ok(touch >= BODY, ("%s: %.2f from something at %s"):format(label, touch, tostring(where)))
				if SHOW and i == 1 then print(("%-46s %4.0f studs, %2d points, %5d lines, nearest %.1f"):format(label, go.long, #found, asked, touch)) end
			end
		end
	end
	for _, one in ipairs(ice) do
		local at = Air.Spot(p3(one.at.x, one.at.y + HOVER, one.at.z), clear)
		ok(w.near(at) >= BODY and Air.Far(at, one.at) < HOVER + 4, name .. ": nowhere to hang over " .. one.name)
	end
	if SHOW then print(name, "most lines looked along for one: " .. worst, "all: " .. spent, "longest " .. longest) end
	ok(worst < 6000, name .. ": looking takes too much: " .. worst)
end
end

print(("air route: %d checks, %d failed"):format(n, bad))
os.exit(bad == 0 and 0 or 1)
