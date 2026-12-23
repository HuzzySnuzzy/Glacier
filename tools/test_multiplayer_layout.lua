-- tools/test_multiplayer_layout.lua: the Multiplayer pack's DevTools/Layout --
-- where Dev Tools puts spawns, flags, hardpoints and bomb sites on a map that
-- has none -- outside Roblox, on floors drawn here. Run by
-- tools/check_place.py; prints FAIL: lines.
--
--   lua5.1 tools/test_multiplayer_layout.lua <repo root>

local root = arg[1] or "."
local Layout = dofile(root .. "/src/ServerStorage/Packs/Multiplayer/DevTools/Layout.luau")

local fails = 0
local function check(cond, what)
	if not cond then
		fails = fails + 1
		print("FAIL: " .. what)
	end
end

-- A floor from rows of characters, 5 studs each: . floor, # wall, ^ a roof
-- 14 up (over a wall), 1 2 3 steps up.
local STEP = 5
local function floor(rows)
	local spots, cells = {}, {}
	for j, row in ipairs(rows) do
		for i = 1, #row do
			local c = row:sub(i, i)
			cells[i .. "," .. j] = c
			local y = c == "." and 0 or c == "^" and 14 or tonumber(c) and tonumber(c) * 2.5 or nil
			if y then table.insert(spots, { i = i, j = j, x = i * STEP, y = y, z = j * STEP }) end
		end
	end
	for _, s in ipairs(spots) do
		local n = 0
		for r = 1, 3 do
			local ok = true
			for a = -r, r do
				for b = -r, r do
					local c = cells[(s.i + a) .. "," .. (s.j + b)]
					if c == nil or c == "#" then ok = false end
				end
			end
			if not ok then break end
			n = r
		end
		s.clear = math.min(2.6 + n * STEP, 12)
	end
	return spots
end

local function wide(w, h, walls)
	local rows = {}
	for j = 1, h do
		local r = {}
		for i = 1, w do r[i] = (i == 1 or j == 1 or i == w or j == h) and "#" or "." end
		rows[j] = r
	end
	for _, q in ipairs(walls or {}) do
		for i = q[1], q[3] do
			for j = q[2], q[4] do rows[j][i] = q[5] or "#" end
		end
	end
	for j = 1, h do rows[j] = table.concat(rows[j]) end
	return rows
end

local function plan(rows, near)
	local spots = floor(rows)
	local links = Layout.Link(spots)
	local ground = Layout.Ground(spots, links, near)
	local p, why = Layout.Plan(ground, links)
	return p, why, links, ground, spots
end

local function apart(list, of)
	local least = math.huge
	for a = 1, #list do
		for b = a + 1, #list do least = math.min(least, Layout.Dist(of and list[a].spot or list[a], of and list[b].spot or list[b])) end
	end
	return least
end

local function sound(name, p, links)
	check(p ~= nil, name .. ": a plan")
	if not p then return end
	check(#p.ct == 6 and #p.t == 6, name .. ": six a side")
	check(#p.ffa == 10 and #p.any == 6, name .. ": spawns for everyone")
	check(#p.flags == 3, name .. ": three flags")
	check(#p.hardpoints == 5, name .. ": five hardpoints")
	check(#p.sites == 2, name .. ": two bomb sites")
	check(apart(p.ct, true) >= 6 and apart(p.t, true) >= 6, name .. ": no two spawns on top of each other")
	check(apart(p.hardpoints) >= 15, name .. ": hardpoints apart (" .. apart(p.hardpoints) .. ")")
	check(apart(p.sites) >= 25, name .. ": bomb sites apart (" .. apart(p.sites) .. ")")
	local fromCT, fromT = Layout.Walk(links, p.ct[1].spot), Layout.Walk(links, p.t[1].spot)
	local all = {}
	for _, k in ipairs({ "ct", "t", "ffa", "any" }) do
		for _, s in ipairs(p[k]) do
			table.insert(all, s.spot)
			check(math.abs(s.look.x * s.look.x + s.look.z * s.look.z - 1) < 1e-6, name .. ": a spawn faces somewhere")
		end
	end
	for _, k in ipairs({ "flags", "hardpoints", "sites" }) do
		for _, s in ipairs(p[k]) do table.insert(all, s) end
	end
	for _, s in ipairs(all) do check(fromCT[s] and fromT[s], name .. ": everything is reached from both ends") end
	local near, far = 0, 0
	for _, s in ipairs(p.ct) do
		near, far = math.max(near, fromCT[s.spot]), math.min(far == 0 and 1e9 or far, fromT[s.spot])
	end
	check(far > near * 2, name .. ": the sides start well apart")
	for _, s in ipairs(p.sites) do check(fromCT[s] < fromT[s], name .. ": the defenders are nearer the bomb sites") end
	check(math.abs(fromCT[p.flags[2]] - fromT[p.flags[2]]) <= p.long * 0.15, name .. ": the middle flag is in the middle")
	check(fromCT[p.flags[1]] < fromT[p.flags[1]] and fromCT[p.flags[3]] > fromT[p.flags[3]], name .. ": a flag nearer each side")
	check(math.abs(fromCT[p.hardpoints[1]] - fromT[p.hardpoints[1]]) <= p.long * 0.15, name .. ": the first hardpoint is in the middle")
	-- The way they face is somewhere to go: the floor goes on that way.
	for _, k in ipairs({ "ct", "t" }) do
		for _, s in ipairs(p[k]) do
			local on = false
			for o in pairs(fromCT) do
				local x, z = o.x - s.spot.x, o.z - s.spot.z
				local d = x * s.look.x + z * s.look.z
				if d > 4 and d < 12 and math.abs(x * s.look.z - z * s.look.x) < 4 then on = true end
			end
			check(on, name .. ": a side's spawn faces open floor")
		end
	end
end

-- An empty yard.
local p, _, links = plan(wide(42, 26))
sound("yard", p, links)

-- Walls across it with doors at either end, a block in the middle.
p, _, links = plan(wide(44, 30, { { 12, 1, 12, 22 }, { 33, 9, 33, 30 }, { 20, 12, 25, 18 } }))
sound("walls", p, links)

-- Standing long ways up instead.
p, _, links = plan(wide(24, 46, { { 8, 20, 17, 26 } }))
sound("tall", p, links)
check(p and math.abs(p.ct[1].spot.z - p.t[1].spot.z) > 100, "tall: the ends are along its length")

-- A roof over most of it, wider than the ground there is left: with a spawn
-- already on the ground, the ground is what is played.
local rows = wide(46, 40, { { 2, 14, 45, 39, "^" } })
p, _, links = plan(rows, { x = 50, y = 1, z = 25 })
check(p ~= nil, "roof: a plan")
if p then
	for _, k in ipairs({ "ct", "t", "ffa" }) do
		for _, s in ipairs(p[k]) do check(s.spot.y == 0, "roof: nobody starts up there") end
	end
end
local up = plan(rows)
check(up and up.ct[1].spot.y == 14, "roof: with nothing to say otherwise, the biggest floor")

-- Steps up to a second level: walked as one.
p, _, links = plan(wide(44, 24, { { 20, 1, 20, 24, "1" }, { 21, 1, 21, 24, "2" }, { 22, 1, 44, 24, "3" } }))
sound("steps", p, links)

-- Nowhere to play.
local none, why = plan(wide(6, 6))
check(none == nil and why ~= nil, "a cupboard is not a map")

if fails == 0 then print("ok: multiplayer layout") else os.exit(1) end
