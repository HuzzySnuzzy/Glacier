-- ModuleScript: CamoStreaks
-- Parent: ReplicatedStorage
--
-- GLOWING STREAKS IN DARK GLASS: the picture of a camo that says `streaks`
-- (Zombies' Obsidian), drawn from a seed, so nothing has to be uploaded for
-- it to be seen. It tiles.
--
--   THE GLASS: faint sheen, as obsidian breaks -- smooth shells with sharp
--   edges and fine ripples round where each was struck. Clear elsewhere: the
--   gun's own dark, shiny colour is what is under it.
--   THE STREAKS: jagged cracks that thin out and fork, white (the camo's
--   colour is the texture's tint), with light running along them.
--
-- Player/CamoMotion lights it, every frame it is drawn; tools/make_camo_
-- textures.py paints the still one (assets/camos/obsidian.png) from this too.
-- Its colour is white where it glows and dark grey elsewhere, so the one
-- picture is also its glow map (EmissiveMask).
--
-- CUT (`cut` = { glass = { r, g, b }, strong = 0 to 1 }): the other way round,
-- to go over a gun that is all light (Neon): the glass solid, and see-through
-- where the streaks are, the more the brighter.

local Streaks = {}

local LANES = 48                       -- places along a streak its light can be
local SPEEDS = { 0.16, 0.25, 0.38 }    -- waves of light a second: a streak has one of these
local WAVE = 0.85                      -- tiles from one wave of light to the next
local DIM = 0.2                        -- how bright a streak is between waves
local STILL = 0.8                      -- and all along one that doesn't move
local LEVELS = 24                      -- steps of brightness
local GREY = 96                        -- the sheen's colour (0-255)
local SHELLS = 9

local function random(seed)
	local s = seed * 7919 % 2147483646 + 1
	return function(a, b)
		s = s * 16807 % 2147483647
		return a + (b - a) * (s / 2147483647)
	end
end

-- The streaks: { { x, y, wide }, ..., from (where its light is), speed } in
-- tiles, some over the edge (they go on at the other side).
function Streaks.Lines(seed)
	local rand = random(seed)
	local lines = {}
	local function crack(x, y, heading, steps, wide, from, speed, forks)
		local line = { from = from, speed = speed }
		local side = rand(0, 1) < 0.5 and 1 or -1
		for i = 0, steps do
			local along = i / steps
			table.insert(line, { x = x, y = y, wide = wide * math.sin(math.pi * (0.06 + 0.9 * along)) ^ 0.8 * rand(0.7, 1.25) })
			side = -side
			local turn = heading + side * rand(0.04, 0.5)
			local far = rand(0.03, 0.095)
			if forks and i > 1 and i < steps - 1 and rand(0, 1) < 0.17 then
				crack(x, y, heading + (rand(0, 1) < 0.5 and 1 or -1) * rand(0.3, 0.8), math.floor(rand(3, 7)), wide * 0.55,
					from + i * 0.05 / WAVE, speed, false)
			end
			x, y = x + math.cos(turn) * far, y + math.sin(turn) * far
		end
		table.insert(lines, line)
	end
	-- One from about each ninth of the tile, so none of it is bare.
	for i = 0, 8 do
		if i ~= 4 then
			crack((i % 3 + rand(0, 0.9)) / 3, (math.floor(i / 3) + rand(0, 0.9)) / 3, rand(0.1, 0.62) * (rand(0, 1) < 0.75 and 1 or -1),
				math.floor(rand(9, 17)), rand(0.0032, 0.0085), rand(0, 1), math.floor(rand(1, 3.999)), true)
		end
	end
	return lines
end

-- size x size: { sheen (0-1, of each pixel from 0), glow (0-1, where there is
-- any), lane (of those) }. `rest`: called now and then, to wait a frame.
function Streaks.Field(seed, size, rest)
	local glow, lane, sheen = {}, {}, {}
	local reach = 0.03
	for _, line in ipairs(Streaks.Lines(seed)) do
		local walked = 0
		for i = 1, #line - 1 do
			local a, b = line[i], line[i + 1]
			local dx, dy = b.x - a.x, b.y - a.y
			local long = math.sqrt(dx * dx + dy * dy)
			for py = math.floor((math.min(a.y, b.y) - reach) * size), math.ceil((math.max(a.y, b.y) + reach) * size) do
				for px = math.floor((math.min(a.x, b.x) - reach) * size), math.ceil((math.max(a.x, b.x) + reach) * size) do
					local x, y = (px + 0.5) / size - a.x, (py + 0.5) / size - a.y
					local k = math.max(0, math.min(1, (x * dx + y * dy) / (long * long)))
					local off = math.sqrt((x - dx * k) ^ 2 + (y - dy * k) ^ 2)
					local wide = a.wide + (b.wide - a.wide) * k
					-- A hard white core, and light bleeding into the glass.
					local core = math.max(0, math.min(1, (wide - off) * math.max(size, 256) * 0.7 + 0.5)) * math.min(1, wide / 0.0022)
					local lit = math.max(core, math.min(1, wide / 0.004) * (0.42 * math.exp(-off / 0.0075) + 0.1 * math.exp(-off / 0.024)))
					if lit > 0.05 then
						local at = py % size * size + px % size
						if lit > (glow[at] or 0) then
							glow[at] = lit
							local place = line.from + (walked + long * k) / WAVE
							lane[at] = math.floor(place % 1 * LANES) % LANES + (line.speed - 1) * LANES
						end
					end
				end
			end
			walked = walked + long
			if rest then rest() end
		end
	end

	local rand = random(seed + 101)
	local shells = {}
	for i = 1, SHELLS do
		local way = rand(0, 2 * math.pi)
		shells[i] = { x = ((i - 1) % 3 + rand(0.1, 0.9)) / 3, y = (math.floor((i - 1) / 3) + rand(0.1, 0.9)) / 3,
			-- Where it was struck, which way its shell faces, how fine its ripples.
			sx = math.cos(way) * 0.3, sy = math.sin(way) * 0.3, lx = math.cos(way + 0.6), ly = math.sin(way + 0.6),
			fine = rand(16, 26), bright = rand(0.35, 1) }
	end
	for py = 0, size - 1 do
		for px = 0, size - 1 do
			local x, y = (px + 0.5) / size, (py + 0.5) / size
			-- A little out of true, so its edges curve.
			local wx = x + 0.022 * math.sin(2 * math.pi * (2 * y + x)) + 0.01 * math.sin(2 * math.pi * 5 * y)
			local wy = y + 0.022 * math.sin(2 * math.pi * (2 * x - y)) + 0.01 * math.sin(2 * math.pi * 4 * x)
			local d1, d2, own, ox, oy = 9, 9, nil, 0, 0
			for i = 1, SHELLS do
				local s = shells[i]
				local dx, dy = (wx - s.x + 0.5) % 1 - 0.5, (wy - s.y + 0.5) % 1 - 0.5
				local d = dx * dx + dy * dy
				if d < d1 then
					d1, d2, own, ox, oy = d, d1, s, dx, dy
				elseif d < d2 then
					d2 = d
				end
			end
			local edge = math.sqrt(d2) - math.sqrt(d1)
			local rx, ry = ox - own.sx, oy - own.sy
			local r = math.sqrt(rx * rx + ry * ry)
			local facing = math.max(0, (ox * own.lx + oy * own.ly) * 4 + 0.35)
			local ripple = math.max(0, math.sin(r * own.fine * 2 * math.pi)) ^ 3 * math.max(0, 1 - edge * 9)
			sheen[py * size + px] = math.min(0.5, own.bright * (0.04 + 0.34 * facing * facing + 0.26 * ripple)
				+ 0.5 * math.max(0, 1 - edge * 80) * own.bright)
		end
		if rest then rest() end
	end
	return { sheen = sheen, glow = glow, lane = lane }
end

-- A pixel: the glass, and a streak over it this bright. Its grey, its opacity.
function Streaks.Over(sheen, lit)
	local solid = sheen + (1 - sheen) * lit
	if solid <= 0 then return GREY, 0 end
	return GREY + (255 - GREY) * lit / solid, solid
end

-- The picture, ready to be lit: { size, out (its pixels), lanes }.
function Streaks.New(seed, size, rest, cut)
	local f = Streaks.Field(seed, size, rest)
	local s = { size = size, out = buffer.create(size * size * 4), lanes = {}, lit = {}, count = 0, strong = cut and cut.strong }
	-- The glass and its sheen, for a cut one.
	local function glass(sheen)
		local c = cut.glass
		return math.floor(c[1] + (GREY - c[1]) * sheen) + math.floor(c[2] + (GREY - c[2]) * sheen) * 256
			+ math.floor(c[3] + (GREY - c[3]) * sheen) * 65536
	end
	for at = 0, size * size - 1 do
		local grey, solid = Streaks.Over(f.sheen[at], 0)
		buffer.writeu32(s.out, at * 4, cut and glass(f.sheen[at]) + 255 * 16777216
			or math.floor(grey) * 65793 + math.floor(solid * 255) * 16777216)
		if f.glow[at] then
			local l = s.lanes[f.lane[at]]
			if not l then
				l = { at = {}, sheen = {}, glow = {} }
				s.lanes[f.lane[at]] = l
			end
			table.insert(l.at, at * 4)
			table.insert(l.sheen, cut and glass(f.sheen[at]) or f.sheen[at])
			table.insert(l.glow, f.glow[at])
			s.count = s.count + 1
		end
		if rest and at % size == 0 then rest() end
	end
	return s
end

-- How bright a place along a streak is at time t (nil: still).
function Streaks.Bright(lane, t)
	if not t then return STILL end
	local speed = SPEEDS[math.floor(lane / LANES) + 1]
	local wave = 0.5 + 0.5 * math.cos(2 * math.pi * (lane % LANES / LANES - t * speed))
	return DIM + (1 - DIM) * wave * wave * wave
end

-- Lit as it is at time t (nil: still), into s.out: only what is brighter or
-- darker than it was is drawn. Whether anything is.
function Streaks.Light(s, t)
	local out, any = s.out, false
	for lane, l in pairs(s.lanes) do
		local level = math.floor(Streaks.Bright(lane, t) * LEVELS + 0.5)
		if level ~= s.lit[lane] then
			s.lit[lane], any = level, true
			local k = level / LEVELS
			local ats, sheens, glows = l.at, l.sheen, l.glow
			if s.strong then
				k = k * s.strong
				for i = 1, #ats do
					buffer.writeu32(out, ats[i], sheens[i] + math.floor((1 - glows[i] * k) * 255) * 16777216)
				end
			else
				for i = 1, #ats do
					local lit, sheen = glows[i] * k, sheens[i]
					local solid = sheen + (1 - sheen) * lit
					buffer.writeu32(out, ats[i], math.floor(GREY + (255 - GREY) * lit / solid) * 65793 + math.floor(solid * 255) * 16777216)
				end
			end
		end
	end
	return any
end

return Streaks
