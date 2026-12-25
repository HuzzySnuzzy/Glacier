-- ModuleScript: CamoArt
-- Parent: ReplicatedStorage
--
-- CAMOS THE GAME PAINTS ITSELF: the picture of a camo that says
--   drawn = { kind = "blobs", seed = 3, colors = { {r,g,b}, ... }, speed = 1 }
-- from a seed, so nothing has to be uploaded for it to be seen. They all tile.
--
-- STILL (painted once):
--   blobs      patches of paint, one colour over the other (Woodland)
--   shards     splinters, each lit from one side (Arctic)
--   stripes    a tiger's: the first colour, a lighter one, the stripes'
--   pixels     blocks of colour, big patches and small (Digital)
--   weave      carbon fibre: the dark, the light
--   folds      folded steel: the dark lines, the light
--   filigree   scrolls cut into the metal, clear between: the cut, its edge
--              (this and weave are the same from any seed)
-- MOVING (`speed`, 1 as it is made; without one it stays still):
--   hex        cells lighting up as waves go through them (white: tinted)
--   facets     cut glass going round the rainbow (Prism)
--   magma      cracks between plates, heat moving along them
--   stars      a nebula turning colour, stars twinkling (Galaxy)
--   caustics   light through water: the deep, the shallow, the light (Tide)
--   code       signs falling in columns (white: tinted)
--   glitter    flakes catching the light one after another, and sparks that
--              flare over them: the deep, the light, the sparks (Glitter)
--
-- HOW ONE MOVES: every pixel has a number, and pixels of the same number are
-- always of the same colour. A frame works out each number's colour (a few
-- hundred) and paints only the pixels of those that changed. (caustics: each
-- pixel from two waves.)
--
-- ONES THAT GLOW (hex, magma, stars, code, glitter) can be painted CUT, to go over a gun
-- that is all light (Neon): see-through where they glow, the more the brighter
-- (`cut` = { glass = { r, g, b }, strong = 0 to 1 }: the gun's colour, solid
-- under a tinted one; how much of the light is let through).
--
-- Player/CamoMotion shows them; tools/make_camo_textures.py paints the same
-- ones as pictures to upload (assets/camos), sharper, for where the game may
-- not paint its own.

local Art = {}

local floor, sqrt, sin, cos, abs, exp = math.floor, math.sqrt, math.sin, math.cos, math.abs, math.exp
local max, min, pi = math.max, math.min, math.pi

local function random(seed)
	local s = seed * 7919 % 2147483646 + 1
	return function(a, b)
		s = s * 16807 % 2147483647
		return a + (b - a) * (s / 2147483647)
	end
end

local function rgba(r, g, b, a)
	return floor(max(0, min(255, r))) + floor(max(0, min(255, g))) * 256 + floor(max(0, min(255, b))) * 65536
		+ floor(max(0, min(1, a)) * 255) * 16777216
end

local function smooth(from, to, v)
	local k = max(0, min(1, (v - from) / (to - from)))
	return k * k * (3 - 2 * k)
end

local function mix(a, b, k)
	return a[1] + (b[1] - a[1]) * k, a[2] + (b[2] - a[2]) * k, a[3] + (b[3] - a[3]) * k
end

-- Smooth noise that tiles, about -0.7 to 0.7: `px` x `py` bumps to a tile.
local function noise(rand, px, py)
	py = py or px
	local gx, gy = {}, {}
	for i = 0, px * py - 1 do
		local a = rand(0, 2 * pi)
		gx[i], gy[i] = cos(a), sin(a)
	end
	return function(x, y)
		x, y = x * px, y * py
		local x0, y0 = floor(x), floor(y)
		local fx, fy = x - x0, y - y0
		local u, v = fx * fx * fx * (fx * (fx * 6 - 15) + 10), fy * fy * fy * (fy * (fy * 6 - 15) + 10)
		local xa, xb, ya, yb = x0 % px, (x0 + 1) % px, y0 % py * px, (y0 + 1) % py * px
		local a, b, c, d = ya + xa, ya + xb, yb + xa, yb + xb
		local p = gx[a] * fx + gy[a] * fy
		local q = gx[b] * (fx - 1) + gy[b] * fy
		local r = gx[c] * fx + gy[c] * (fy - 1)
		local s = gx[d] * (fx - 1) + gy[d] * (fy - 1)
		p, r = p + (q - p) * u, r + (s - r) * u
		return p + (r - p) * v
	end
end

-- Points scattered evenly over a tile, n x n; the nearest two to a place:
-- near(x, y) -> the nearest, from it to there (dx, dy), how far, how far the next.
local function scatter(rand, n, loose)
	local px, py = {}, {}
	for j = 0, n - 1 do
		for i = 0, n - 1 do
			px[j * n + i] = (i + 0.5 + rand(-loose, loose)) / n
			py[j * n + i] = (j + 0.5 + rand(-loose, loose)) / n
		end
	end
	return function(x, y)
		local ci, cj = floor(x * n), floor(y * n)
		local d1, d2, own, ox, oy = 9, 9, 0, 0, 0
		for j = cj - 2, cj + 2 do
			for i = ci - 2, ci + 2 do
				local at = j % n * n + i % n
				local dx = x - px[at] - floor(i / n)
				local dy = y - py[at] - floor(j / n)
				local d = dx * dx + dy * dy
				if d < d1 then
					d1, d2, own, ox, oy = d, d1, at, dx, dy
				elseif d < d2 then
					d2 = d
				end
			end
		end
		return own, ox, oy, sqrt(d1), sqrt(d2)
	end
end

local KINDS = {}

--=====================================================================
-- STILL: paint(x, y) -> r, g, b, a of the place x, y (0 to 1) on the tile
--=====================================================================

KINDS.blobs = { colors = { { 104, 112, 66 }, { 62, 78, 42 }, { 92, 68, 44 }, { 26, 28, 22 } }, still = function(s, rand, size)
	local c = s.colors
	local wx, wy, rag, grain = noise(rand, 6), noise(rand, 6), noise(rand, 26), noise(rand, 90)
	local layers = {}
	for i = 2, #c do
		layers[i] = { big = noise(rand, 3, 5), small = noise(rand, 7, 11), over = i == #c and 0.13 or 0.045, move = rand(0, 1) }
	end
	local soft = 4 / size
	return function(x, y)
		local r, g, b = c[1][1], c[1][2], c[1][3]
		local px, py = x + 0.045 * wx(x, y) + 0.006 * rag(x, y), y + 0.045 * wy(x, y) + 0.006 * rag(y, x)
		for i = 2, #c do
			local l = layers[i]
			local v = l.big(px + l.move, py) + 0.45 * l.small(px, py + l.move)
			local k = smooth(l.over - soft, l.over + soft, v)
			if k > 0 then
				r, g, b = r + (c[i][1] - r) * k, g + (c[i][2] - g) * k, b + (c[i][3] - b) * k
			end
		end
		local dust = 1 + 0.09 * grain(x, y)
		return r * dust, g * dust, b * dust, 1
	end
end }

KINDS.shards = { colors = { { 238, 244, 249 }, { 205, 219, 231 }, { 156, 180, 201 }, { 96, 122, 147 }, { 52, 68, 88 } }, still = function(s, rand, size)
	local c = s.colors
	local near = scatter(rand, 7, 0.48)
	local fine = scatter(rand, 13, 0.48)
	local own, way, turn = {}, {}, {}
	for i = 0, 48 do
		-- The light ones the most.
		own[i] = min(#c, 1 + floor(rand(0, 1) ^ 1.7 * #c))
		way[i], turn[i] = rand(0, 2 * pi), rand(0, 1)
	end
	local chip = {}
	for i = 0, 168 do chip[i] = rand(-1, 1) end
	local frost = noise(rand, 60)
	return function(x, y)
		-- Leaning, so they are splinters and not cells.
		local sx = x + y
		local i, dx, dy, d1, d2 = near(sx, y)
		local col = c[own[i]]
		local slope = (dx * cos(way[i]) + dy * sin(way[i])) * 7
		local f, _, _, e1, e2 = fine(sx + 0.31, y)
		local lit = 1 + 0.12 * slope + 0.05 * chip[f] + 0.05 * frost(x, y)
		local edge = 1 - smooth(0.2 / size, 2.4 / size + 0.003, d2 - d1)
		local crack = (1 - smooth(0, 1.6 / size + 0.0015, e2 - e1)) * (chip[f] > 0.1 and 0.22 or 0)
		local r, g, b = col[1] * lit, col[2] * lit, col[3] * lit
		local k = edge * 0.75 + crack
		return r + (252 - r) * k, g + (254 - g) * k, b + (255 - b) * k, 1
	end
end }

KINDS.stripes = { colors = { { 226, 112, 26 }, { 250, 186, 96 }, { 17, 12, 11 } }, still = function(s, rand, size)
	local c = s.colors
	local bend, bend2, break1, break2 = noise(rand, 2, 2), noise(rand, 5, 6), noise(rand, 4, 4), noise(rand, 6, 5)
	local fur, glow = noise(rand, 14, 90), noise(rand, 2, 2)
	local hair = noise(rand, 40, 120)
	return function(x, y)
		-- Across the tile, bending; pinched out where the breaks are.
		local at = 6 * y + 1.25 * bend(x, y) + 0.45 * bend2(x, y) + 0.05 * hair(y, x)
		local wave = abs((at % 1) - 0.5) * 2
		local fork = abs(((at * 2 + 0.5) % 1) - 0.5) * 2
		local wide = min(0.62, 0.36 + 0.75 * break1(x, y) + 0.3 * break2(x, y))
		local thin = 0.12 + 0.85 * break2(x, y) - 0.4 * break1(x, y)
		local soft = 9 / size + 0.015
		local k = max(smooth(-soft, soft, wide - wave), smooth(-soft, soft, thin * 0.6 - fork))
		local r, g, b = mix(c[1], c[2], smooth(-0.35, 0.5, glow(x, y) + 0.25 * bend2(y, x)))
		local coat = 1 + 0.16 * fur(y, x)
		r, g, b = r * coat, g * coat, b * coat
		return r + (c[3][1] - r) * k, g + (c[3][2] - g) * k, b + (c[3][3] - b) * k, 1
	end
end }

KINDS.pixels = { colors = { { 150, 158, 166 }, { 98, 108, 120 }, { 56, 65, 78 }, { 23, 27, 34 } }, still = function(s, rand)
	local c, n = s.colors, 32
	local cells = {}
	local big, mid = noise(rand, 3, 4), noise(rand, 8, 10)
	for j = 0, n - 1 do
		for i = 0, n - 1 do
			-- Two sizes of block: some places in pairs.
			local hi, hj = floor(i / 2) * 2, floor(j / 2) * 2
			local x, y = (i + 0.5) / n, (j + 0.5) / n
			if mid(hi / n + 0.4, hj / n) > -0.08 then x, y = (hi + 1) / n, (hj + 1) / n end
			local v = 0.5 + 0.95 * big(x, y) + 0.55 * mid(x, y) + rand(-0.1, 0.1)
			cells[j * n + i] = max(1, min(#c, 1 + floor(v * #c)))
		end
	end
	return function(x, y)
		local i, j = floor(x * n), floor(y * n)
		local col = c[cells[j * n + i]]
		return col[1], col[2], col[3], 1
	end
end }

KINDS.weave = { colors = { { 12, 13, 15 }, { 92, 97, 105 } }, still = function(s, rand)
	local c, n = s.colors, 16
	local strand = noise(rand, 3, 128)
	return function(x, y)
		local i, j = floor(x * n), floor(y * n)
		local fx, fy = x * n - i, y * n - j
		-- Two over, two under, one along each row.
		local step = (i + j) % 4
		local flat = step < 2
		local along = flat and (step + fx) / 2 or (step - 2 + fy) / 2
		local across = flat and fy or fx
		local round = sin(across * pi) ^ 0.6
		local rise = sin(max(0, min(1, along)) * pi)
		local lines = 1 + 0.28 * (flat and strand(x, y) or strand(y, x))
		local shine = (flat and 0.95 or 0.42) * (0.35 + 0.65 * rise) * round * lines
		local r, g, b = mix(c[1], c[2], max(0, min(1, shine)))
		local gap = min(1, across * 9, (1 - across) * 9)
		return r * gap, g * gap, b * gap, 1
	end
end }

KINDS.folds = { colors = { { 58, 63, 72 }, { 192, 198, 207 } }, still = function(s, rand, size)
	local c = s.colors
	local a, b2, w1, w2, grain = noise(rand, 2, 3), noise(rand, 5, 6), noise(rand, 4), noise(rand, 4), noise(rand, 40, 120)
	return function(x, y)
		local px, py = x + 0.09 * w1(x, y), y + 0.09 * w2(x, y)
		local v = (a(px, py) + 0.32 * b2(px, py)) * 11 + y * 5
		local band = 0.5 + 0.5 * sin(v * 2 * pi)
		-- Each fold its own weight of line.
		local heavy = 0.5 + 0.8 * w1(floor(v) * 0.37, 0.2)
		local k = smooth(heavy - 0.32, heavy + 0.32, band)
		local r, g, b = mix(c[1], c[2], k)
		local lit = 1 + 0.12 * grain(x, y) + 0.12 * a(py, px)
		return r * lit, g * lit, b * lit, 1
	end
end }

-- Lines laid down on a tile, over its edges: how deep each place is cut.
local function cut(size, lines, rest)
	local deep = {}
	for _, l in ipairs(lines) do
		for i = 1, #l - 1 do
			local a, b = l[i], l[i + 1]
			local dx, dy = b[1] - a[1], b[2] - a[2]
			local long = max(1e-9, dx * dx + dy * dy)
			local reach = max(a[3], b[3]) + 2 / size
			for py = floor((min(a[2], b[2]) - reach) * size), floor((max(a[2], b[2]) + reach) * size) + 1 do
				for px = floor((min(a[1], b[1]) - reach) * size), floor((max(a[1], b[1]) + reach) * size) + 1 do
					local x, y = (px + 0.5) / size - a[1], (py + 0.5) / size - a[2]
					local k = max(0, min(1, (x * dx + y * dy) / long))
					local off = sqrt((x - dx * k) ^ 2 + (y - dy * k) ^ 2)
					local v = max(0, min(1, (a[3] + (b[3] - a[3]) * k - off) * size * 0.6 + 0.5))
					local at = py % size * size + px % size
					if v > (deep[at] or 0) then deep[at] = v end
				end
			end
		end
		if rest then rest() end
	end
	return deep
end

KINDS.filigree = { colors = { { 74, 44, 8 }, { 255, 241, 188 } }, still = function(s, rand, size, rest)
	local c, lines = s.colors, {}
	-- A curl, winding in, with leaves off its back.
	local function curl(x, y, heading, side, long, wide, leaves)
		local line, steps = {}, 34
		local px, py, way = x, y, heading
		for i = 0, steps do
			local k = i / steps
			table.insert(line, { px, py, wide * (0.45 + 0.75 * sin(pi * min(1, k * 1.15 + 0.08))) })
			if leaves and i % 5 == 4 and i < 26 then
				local leaf, lx, ly, lw, far = {}, px, py, way - side * 0.8, long * 0.026 * (1.3 - i * 0.03)
				for n = 0, 9 do
					table.insert(leaf, { lx, ly, wide * 1.7 * sin(pi * (0.06 + 0.92 * n / 9)) })
					lw = lw + side * 0.17
					lx, ly = lx + cos(lw) * far, ly + sin(lw) * far
				end
				table.insert(lines, leaf)
			end
			way = way + side * (0.055 + 0.30 * k * k)
			px, py = px + cos(way) * long / steps, py + sin(way) * long / steps
		end
		line[#line][3] = wide * 2.1
		table.insert(lines, line)
	end
	-- One motif and the same half a tile on, as cloth is printed; between
	-- them a smaller one, the other way up.
	local function motif(x, y, big, up)
		local w = 0.0045 + 0.0025 * big
		for _, side in ipairs({ 1, -1 }) do
			local turn = side * up
			curl(x, y + 0.2 * big * up, up * -pi / 2 + turn * 0.25, turn, 0.66 * big, w, true)
			curl(x, y + 0.2 * big * up, up * pi / 2 - turn * 0.5, -turn, 0.44 * big, w * 0.85, true)
			curl(x, y - 0.03 * big * up, up * -pi / 2 - turn * 0.12, -turn, 0.34 * big, w * 0.75, true)
		end
		for i = 0, 7 do
			local a, fy = i * pi / 4, y - 0.2 * big * up
			local c1, s1 = cos(a) * big, sin(a) * big
			table.insert(lines, { { x + c1 * 0.012, fy + s1 * 0.012, 0.002 }, { x + c1 * 0.03, fy + s1 * 0.03, 0.0085 * big },
				{ x + c1 * 0.046, fy + s1 * 0.046, 0.0015 } })
		end
	end
	for n = 0, 1 do
		motif(0.25 + n * 0.5, 0.25 + n * 0.5, 1, 1)
		motif(0.75 - n * 0.5, 0.25 + n * 0.5, 0.52, -1)
	end
	local deep = cut(size, lines, rest)
	local off = max(1, floor(size / 256 + 0.5))
	return function(x, y)
		local i, j = floor(x * size), floor(y * size)
		local d = deep[j * size + i] or 0
		-- Lit from above: the far lip of each cut shines.
		local lip = max(0, (deep[(j - off) % size * size + (i - off) % size] or 0) - d)
		local a = d * 0.88 + lip * 0.8
		if a <= 0.004 then return c[1][1], c[1][2], c[1][3], 0 end
		local r, g, b = mix(c[1], c[2], lip * 0.8 / a)
		return r, g, b, a
	end
end }

--=====================================================================
-- MOVING: at(x, y) -> the number of the place x, y; colour(number, t) -> r, g, b, a
--=====================================================================

-- (`glows`: its colours come with a fifth, how much of one is light, 0 to 1 --
-- or, `tinted`, their opacity is that.)

-- As it is without moving, a moment that shows it well.
local STILL = 2.6

local PH = 32              -- steps of a wave's going round (times `detail`, as all the steps below)

KINDS.hex = { fine = 256, glows = true, tinted = true, moving = function(s, rand)
	local PH, SH = PH * s.detail, 14 * s.detail
	local nx, rows = 7, 8          -- (an even number of rows: every other is half a cell over)
	-- Waves from two places; a little out of step, cell by cell.
	local ax, ay, bx, by = rand(0, 1), rand(0, 1), rand(0, 1), rand(0, 1)
	local phase = {}
	local function from(x, y, cx, cy)
		local dx, dy = abs(x - cx) % 1, abs(y - cy) % 1
		dx, dy = min(dx, 1 - dx), min(dy, 1 - dy)
		return sqrt(dx * dx + dy * dy)
	end
	for j = 0, rows - 1 do
		for i = 0, nx - 1 do
			local x, y = (i + (j % 2) * 0.5) / nx, j / rows
			phase[j * nx + i] = floor((from(x, y, ax, ay) * 1.5 + from(x, y, bx, by) * 0.8 + rand(0, 0.13)) * PH) % PH
		end
	end
	return function(x, y)
		-- The nearest middle of a cell, in its own measure.
		local best, own, bdx, bdy = 9, 0, 0, 0
		local r = floor(y * rows)
		for j = r - 1, r + 1 do
			local half = (j % 2) * 0.5
			local i = floor(x * nx - half + 0.5)
			for q = i - 1, i + 1 do
				local dx, dy = x * nx - half - q, (y * rows - j) * 0.866
				local d = dx * dx + dy * dy
				if d < best then best, own, bdx, bdy = d, j % rows * nx + q % nx, dx, dy end
			end
		end
		bdx, bdy = abs(bdx), abs(bdy)
		local out = max(bdx, bdx * 0.5 + bdy * 0.866) * 2     -- 0 its middle, 1 its edge
		return phase[own] * SH + min(SH - 1, floor(out * SH))
	end, function(n, t)
		local p, sh = floor(n / SH) / PH, (n % SH + 0.5) / SH
		local wave = 0.5 + 0.5 * cos(2 * pi * (p - t * 0.32))
		wave = wave * wave * wave * wave
		local edge = smooth(0.78, 0.9, sh) * (1 - 0.75 * smooth(0.93, 1, sh))
		local bevel = 0.05 + 0.1 * sh
		local lit = edge * (0.22 + 0.78 * wave) + (bevel + 0.42 * wave * (0.35 + 0.65 * sh)) * (1 - edge)
		return 255, 255, 255, lit
	end
end }

KINDS.facets = { fine = 256, step = 8, rate = 20, moving = function(s, rand)
	local n, G = 6, 4 * s.detail
	-- A net of points, each square of it cut in two.
	local px, py = {}, {}
	for j = 0, n - 1 do
		for i = 0, n - 1 do
			px[j * n + i], py[j * n + i] = (i + rand(-0.32, 0.32)) / n, (j + rand(-0.32, 0.32)) / n
		end
	end
	local tris = {}
	local function point(i, j) local at = j % n * n + i % n return { px[at] + floor(i / n), py[at] + floor(j / n) } end
	for j = 0, n - 1 do
		for i = 0, n - 1 do
			local a, b, c, d = point(i, j), point(i + 1, j), point(i, j + 1), point(i + 1, j + 1)
			local cutA = rand(0, 1) < 0.5
			for _, t in ipairs(cutA and { { a, b, c }, { b, d, c } } or { { a, b, d }, { a, d, c } }) do
				local mx, my = (t[1][1] + t[2][1] + t[3][1]) / 3, (t[1][2] + t[2][2] + t[3][2]) / 3
				local way = rand(0, 2 * pi)
				table.insert(tris, { t[1], t[2], t[3], mx = mx, my = my, gx = cos(way), gy = sin(way),
					hue = mx + my + rand(-0.07, 0.07), lit = rand(0, 1), blink = rand(0, 1), kind = rand(0, 1) })
			end
		end
	end
	local function inside(t, x, y)
		local far = 9
		for k = 1, 3 do
			local p, q = t[k], t[k % 3 + 1]
			local ex, ey = q[1] - p[1], q[2] - p[2]
			local s = ((x - p[1]) * ey - (y - p[2]) * ex) / sqrt(ex * ex + ey * ey)
			far = min(far, -s)
		end
		return far
	end
	return function(x, y)
		local best, own, ox, oy = -9, 1, 0, 0
		local ci, cj = floor(x * n), floor(y * n)
		for j = cj - 1, cj + 1 do
			for i = ci - 1, ci + 1 do
				local sx, sy = x - floor(i / n), y - floor(j / n)
				local first = (j % n * n + i % n) * 2
				for k = first + 1, first + 2 do
					local d = inside(tris[k], sx, sy)
					if d > best then best, own, ox, oy = d, k, sx, sy end
				end
			end
		end
		local t = tris[own]
		local g = ((ox - t.mx) * t.gx + (oy - t.my) * t.gy) * n * 0.85 + 0.5
		g = max(0, min(G - 1, floor(g * G)))
		local rim = best < 0.0035 and 1 or 0
		return ((own - 1) * G + g) * 2 + rim
	end, function(number, t)
		local rim = number % 2
		local g = floor(number / 2) % G
		local f = tris[floor(number / 2 / G) + 1]
		local h = (f.hue + g / G * 0.06 + t * 0.09) % 1 * 6
		-- A flash as it catches the light.
		local flash = max(0, cos(2 * pi * (f.blink + t * 0.21))) ^ 10
		local v = 0.34 + 0.5 * f.lit + 0.14 * g / G
		local s = 0.86 - 0.26 * f.kind
		local r = max(0, min(1, abs((h - 3)) - 1))
		local gr = max(0, min(1, 2 - abs(h - 2)))
		local b = max(0, min(1, 2 - abs(h - 4)))
		local white = min(1, 0.6 * flash + 0.2 * rim)
		local function c(k) k = v * (1 - s + s * k) return (k + (1 - k) * white) * 255 end
		return c(r), c(gr), c(b), 1
	end
end }

KINDS.magma = { fine = 256, glows = true, moving = function(s, rand)
	local PH, H, R = PH * s.detail, 20 * s.detail, 14 * s.detail
	local near = scatter(rand, 5, 0.46)
	local fine = scatter(rand, 12, 0.46)
	local wx, wy, w2, flow, rock, rough = noise(rand, 5), noise(rand, 5), noise(rand, 16), noise(rand, 3), noise(rand, 9), noise(rand, 48)
	return function(x, y)
		local px, py = x + 0.055 * wx(x, y) + 0.018 * w2(x, y), y + 0.055 * wy(x, y) + 0.018 * w2(y, x)
		local _, dx, dy, d1, d2 = near(px, py)
		local _, _, _, e1, e2 = fine(px, py)
		local far = d2 - d1
		local open = 0.65 + 1.1 * flow(x, y)                -- wide here, all but shut there
		local heat = max(exp(-far / (0.021 * max(0.35, open))), 0.5 * exp(-(e2 - e1) / 0.008) * exp(-far / 0.05))
		if heat < 0.09 then
			local lit = 0.42 + 0.9 * rock(x, y) + 0.5 * rough(x, y) - (dx + dy) * 3.2
			return PH * H + max(0, min(R - 1, floor(lit * R)))
		end
		return floor((flow(y, x) * 2.2 + d1 * 1.5) * PH) % PH * H + min(H - 1, floor(heat * H))
	end, function(n, t)
		if n >= PH * H then
			local k = (n - PH * H + 0.5) / R
			return 15 + 38 * k, 12 + 27 * k, 13 + 24 * k, 1
		end
		local p, heat = floor(n / H) / PH, (n % H + 0.5) / H
		local wave = 0.5 + 0.5 * cos(2 * pi * (p - t * 0.17))
		local k = heat * (0.62 + 0.62 * wave * wave)
		-- As hot things glow: red, orange, yellow, nearly white.
		return 22 + 300 * smooth(0.05, 0.55, k), 12 + 235 * smooth(0.3, 1.02, k), 12 + 150 * smooth(0.72, 1.25, k), 1,
			0.9 * smooth(0.12, 0.7, k)
	end
end }

KINDS.stars = { fine = 256, glows = true, colors = { { 12, 14, 46 }, { 74, 30, 140 }, { 196, 48, 158 }, { 34, 128, 196 } }, moving = function(s, rand, size, rest)
	local c, PH, D = s.colors, PH * s.detail, 22 * s.detail
	local w1, w2, n1, n2, n3, hue = noise(rand, 3), noise(rand, 3), noise(rand, 3), noise(rand, 7), noise(rand, 17), noise(rand, 2)
	local stars, at = {}, {}
	for i = 1, 120 do
		local big = i <= 9
		stars[i] = { x = rand(0, 1), y = rand(0, 1), r = big and rand(0.0055, 0.0085) or rand(0.0018, 0.0036), big = big, when = rand(0, 1),
			fast = floor(rand(1, 3.99)), warm = rand(0, 1) }
	end
	local LV = 5
	for i, st in ipairs(stars) do
		if rest and i % 8 == 0 then rest() end
		local reach = st.big and st.r * 5.5 or st.r * 1.6 + 1 / size
		for py = floor((st.y - reach) * size), floor((st.y + reach) * size) do
			for px = floor((st.x - reach) * size), floor((st.x + reach) * size) do
				local dx, dy = abs((px + 0.5) / size - st.x), abs((py + 0.5) / size - st.y)
				local d = sqrt(dx * dx + dy * dy)
				local v = max(0, min(1, 1.35 - d / st.r))
				if st.big then
					-- Four points.
					v = max(v, 0.85 * max(0, 1 - max(dx, dy) / reach) * max(0, 1 - min(dx, dy) / (st.r * 0.42)), 0.35 * exp(-d / st.r * 0.9))
				end
				local level = floor(v * LV + 0.35)
				local place = py % size * size + px % size
				if level > 0 and level > (at[place] or 0) % 8 then at[place] = i * 8 + min(level, LV) end
			end
		end
	end
	local clouds = PH * D
	return function(x, y, i, j)
		local star = at[j * size + i]
		if star then return clouds + star end
		local px, py = x + 0.16 * w1(x, y), y + 0.16 * w2(x, y)
		local v = 0.36 + 0.95 * n1(px, py) + 0.42 * n2(px, py) + 0.2 * n3(px, py)
		return floor((hue(px, py) * 1.6 + 0.5) * PH) % PH * D + max(0, min(D - 1, floor(v * D)))
	end, function(n, t)
		if n >= clouds then
			local st = stars[floor((n - clouds) / 8)]
			local v = (n - clouds) % 8 / LV
			local k = v * (0.45 + 0.55 * (0.5 + 0.5 * sin(2 * pi * (st.when + t * (0.1 + 0.13 * st.fast)))))
			return 40 + 215 * k, 36 + (205 - 25 * st.warm) * k + 14 * k, 80 + (175 - 60 * st.warm) * k, 1, 0.95 * k
		end
		local v = (n % D + 0.5) / D
		local p = (floor(n / D) / PH + t * 0.045) % 1 * 3
		-- From one of its three lights to the next, over the dark.
		local i, k = floor(p), p % 1
		local r, g, b = mix(c[i + 2], c[(i + 1) % 3 + 2], smooth(0, 1, k))
		local lit = v * v * 1.25
		return 5 + c[1][1] * v + r * lit, 5 + c[1][2] * v + g * lit, 12 + c[1][3] * v + b * lit, 1, min(0.24, lit * 0.22)
	end
end }

KINDS.code = { fine = 256, glows = true, tinted = true, moving = function(_, rand)
	local W, SH = 16, 3
	-- Signs, 5 x 7.
	local signs = {
		{ 31, 1, 1, 6, 4, 8, 16 }, { 2, 4, 12, 20, 4, 4, 4 }, { 4, 31, 17, 1, 2, 4, 8 }, { 31, 4, 4, 4, 4, 4, 31 },
		{ 2, 31, 2, 6, 10, 18, 2 }, { 8, 31, 9, 9, 9, 17, 2 }, { 4, 31, 4, 31, 4, 4, 4 }, { 15, 9, 17, 1, 2, 4, 24 },
		{ 10, 31, 10, 2, 2, 4, 8 }, { 31, 1, 2, 4, 10, 17, 0 }, { 8, 31, 9, 10, 8, 8, 7 }, { 17, 17, 9, 1, 2, 4, 8 },
		{ 14, 0, 31, 4, 4, 4, 8 }, { 8, 8, 8, 12, 10, 8, 8 }, { 4, 4, 31, 4, 4, 8, 16 }, { 14, 17, 19, 21, 25, 17, 14 },
	}
	local a, b, start, fast, swap = {}, {}, {}, {}, {}
	for i = 0, W * W - 1 do
		a[i], b[i], swap[i] = signs[1 + floor(rand(0, 15.999))], signs[1 + floor(rand(0, 15.999))], rand(0, 1)
	end
	for i = 0, W - 1 do start[i], fast[i] = rand(0, W), 1 + floor(rand(0, 2.999)) end
	local function has(sign, x, y)
		if x < 0 or y < 0 or x > 4 or y > 6 then return false end
		return floor(sign[y + 1] / 2 ^ (4 - x)) % 2 == 1
	end
	return function(x, y)
		local i, j = floor(x * W), floor(y * W)
		local cell = j * W + i
		local gx, gy = floor((x * W - i) * 8 - 1.5 + 0.001), floor((y * W - j) * 8 - 0.5 + 0.001)
		local inA, inB = has(a[cell], gx, gy), has(b[cell], gx, gy)
		return cell * 4 + (inA and 1 or 0) + (inB and 2 or 0)
	end, function(n, t)
		local kind, cell = n % 4, floor(n / 4)
		local i, j = cell % W, floor(cell / W)
		local behind = (start[i] + t * (2.4 + 1.7 * fast[i]) - j) % W
		local lit = max(0, 1 - behind / (W * 0.8))
		lit = lit * lit
		if kind == 0 then return 255, 255, 255, 0.015 + 0.075 * lit end
		-- Now and then a sign turns into another.
		local other = (swap[cell] + t * 0.23) % 1 < 0.35
		if kind ~= 3 and (kind == 2) ~= other then return 255, 255, 255, 0.015 + 0.075 * lit end
		return 255, 255, 255, behind < 1 and 1 or 0.09 + 0.7 * lit
	end
end }

-- Glitter: flakes of foil lying every way, each flashing as the light comes
-- round to it, and here and there a spark that flares and is gone.
KINDS.glitter = { fine = 256, glows = true, colors = { { 158, 8, 84 }, { 255, 84, 172 }, { 255, 255, 255 } }, moving = function(s, rand, size, rest)
	local c, T, F = s.colors, 6 * s.detail, 24 * s.detail
	local n = 52
	local near = scatter(rand, n, 0.45)
	local satin, sheen = noise(rand, 2, 3), noise(rand, 5)
	local phase, wide = {}, {}
	for i = 0, n * n - 1 do phase[i], wide[i] = floor(rand(0, 0.9999) * F), rand(0.16, 0.44) / n end
	-- The sparks: a middle, four long points and four short.
	local LV, FLAKES = 6, 3
	local sparks, at = {}, {}
	for i = 1, 54 do
		local r = i <= 20 and rand(0.050, 0.085) or rand(0.022, 0.036)
		sparks[i] = { x = rand(0, 1), y = rand(0, 1), r = r, when = rand(0, 1), fast = rand(0.22, 0.5) }
	end
	for i, sp in ipairs(sparks) do
		if rest then rest() end
		for py = floor((sp.y - sp.r) * size), floor((sp.y + sp.r) * size) do
			for px = floor((sp.x - sp.r) * size), floor((sp.x + sp.r) * size) do
				local dx, dy = abs((px + 0.5) / size - sp.x) / sp.r, abs((py + 0.5) / size - sp.y) / sp.r
				local d = sqrt(dx * dx + dy * dy)
				local long = max(0, 1 - max(dx, dy)) * max(0, 1 - min(dx, dy) / 0.075)
				local q, w = (dx + dy) * 0.7071, abs(dx - dy) * 0.7071
				local short = max(0, 1 - q / 0.5) * max(0, 1 - w / 0.075)
				local v = min(1, max(long ^ 0.7, short ^ 0.8 * 0.8, 1.5 - d / 0.13, 0.7 * exp(-d * 5.5)))
				local level = floor(v * LV + 0.4)
				local place = py % size * size + px % size
				if level > 0 and level > (at[place] or 0) % 8 then at[place] = i * 8 + min(level, LV) end
			end
		end
	end
	local flakes = T
	local over = flakes + F * 4
	return function(x, y, i, j)
		local own, dx, dy, d1 = near(x, y)
		-- (A flake is a bit of a square, turned its own way.)
		local a = phase[own] / F * 6.283
		local u, v = abs(dx * cos(a) + dy * sin(a)), abs(dy * cos(a) - dx * sin(a))
		local on = max(u, v, d1 * 0.8) < wide[own]
		local spark = at[j * size + i]
		if spark then return over + spark * (FLAKES + 1) + (on and 1 + phase[own] % FLAKES or 0) end
		if on then return flakes + phase[own] * 4 + min(3, floor((0.5 + 0.7 * satin(x, y)) * 4)) end
		return max(0, min(T - 1, floor((0.42 + 0.75 * satin(x, y) + 0.35 * sheen(x, y)) * T)))
	end, function(num, t)
		if num < flakes then
			local r, g, b = mix(c[1], c[2], 0.7 * (num + 0.5) / T)
			return r, g, b, 1, 0
		end
		if num < over then
			local p, tone = floor((num - flakes) / 4) / F, (num - flakes) % 4
			local flash = max(0, cos(2 * pi * (p + t * 0.27))) ^ 26
			local r, g, b = mix(c[1], c[2], 0.12 + 0.2 * tone + 0.42 * abs(cos(pi * (p * 5 + t * 0.09))))
			return r + (c[3][1] - r) * flash, g + (c[3][2] - g) * flash, b + (c[3][3] - b) * flash, 1, 0.75 * flash
		end
		num = num - over
		local under = num % (FLAKES + 1)
		num = floor(num / (FLAKES + 1))
		local sp = sparks[floor(num / 8)]
		-- It opens from the middle out, and shuts again.
		local open = max(0, cos(2 * pi * (sp.when + t * sp.fast))) ^ 3
		local v = max(0, min(1, (num % 8 / LV - (1 - open)) * 1.5))
		local r, g, b = mix(c[1], c[2], under == 0 and 0.35 or 0.25 + 0.2 * under)
		return r + (c[3][1] - r) * v, g + (c[3][2] - g) * v, b + (c[3][3] - b) * v, 1, 0.97 * v
	end
end }

-- Light through water: two waves crossing, bright where they cancel.
KINDS.caustics = { fine = 128, rate = 20, colors = { { 4, 44, 78 }, { 18, 132, 158 }, { 214, 255, 248 } }, waves = function(_, rand)
	local w1, w2, n1, n2 = noise(rand, 4), noise(rand, 4), noise(rand, 3), noise(rand, 5)
	return function(x, y)
		local px, py = x + 0.10 * w1(x, y), y + 0.10 * w2(x, y)
		local one = 2 * px + py + 1.1 * n1(px, py)
		local two = px - 2 * py + 0.9 * n2(py, px)
		return one % 1, two % 1
	end
end }

--=====================================================================
-- PAINTING THEM
--=====================================================================

-- Every kind, in order: { name, moves, colors (its own) }.
function Art.Kinds()
	local out = {}
	for name, k in pairs(KINDS) do table.insert(out, { name = name, moves = k.still == nil, colors = k.colors }) end
	table.sort(out, function(a, b)
		if a.moves ~= b.moves then return b.moves end
		return a.name < b.name
	end)
	return out
end

function Art.Kind(drawn)
	return type(drawn) == "table" and KINDS[drawn.kind] or nil
end

-- Whether it moves: one that can, given a speed.
function Art.Moves(drawn)
	local k = Art.Kind(drawn)
	return k ~= nil and k.still == nil and (tonumber(drawn.speed) or 0) ~= 0
end

-- Whether it can be painted cut.
function Art.Glows(drawn)
	local k = Art.Kind(drawn)
	return k ~= nil and k.glows == true
end

-- How many times a second is enough for it.
function Art.Rate(drawn)
	local k = Art.Kind(drawn)
	return k and k.rate or 30
end

-- Pixels a side it is best painted at.
function Art.Size(drawn)
	local k = Art.Kind(drawn)
	return k and k.fine or 256
end

-- The picture of `drawn`, size x size, as it is still: { size, out (its
-- pixels) } and, one that moves, what it is lit by. `rest`: called now and
-- then, to wait a frame. `detail` (1): times the steps of colour in one that
-- moves (a picture to upload: 4).
function Art.New(drawn, size, rest, detail, cut)
	local kind = Art.Kind(drawn)
	if not kind then return nil end
	local own = { colors = {}, detail = detail or 1 }
	local given = type(drawn.colors) == "table" and drawn.colors or {}
	for i, c in ipairs(kind.colors or {}) do own.colors[i] = type(given[i]) == "table" and given[i] or c end
	for i = #own.colors + 1, #given do own.colors[i] = given[i] end
	local rand = random(tonumber(drawn.seed) or 1)
	local out = buffer.create(size * size * 4)
	local s = { size = size, out = out, speed = tonumber(drawn.speed) or 0, step = detail and 1 or kind.step or 4 }

	if kind.still then
		local paint = kind.still(own, rand, size, rest)
		for j = 0, size - 1 do
			for i = 0, size - 1 do
				buffer.writeu32(out, (j * size + i) * 4, rgba(paint((i + 0.5) / size, (j + 0.5) / size)))
			end
			if rest then rest() end
		end
		return s
	end

	if kind.waves then
		local at = kind.waves(own, rand, size)
		s.one, s.two = {}, {}
		for j = 0, size - 1 do
			for i = 0, size - 1 do
				local a, b = at((i + 0.5) / size, (j + 0.5) / size)
				s.one[j * size + i + 1], s.two[j * size + i + 1] = floor(a * 256) % 256 + 1, floor(b * 256) % 256 + 1
			end
			if rest then rest() end
		end
		-- Its colours: from the deep, by how near the waves are to cancelling.
		local c = own.colors
		s.ramp = {}
		for v = 0, 510 do
			local k = 1 - abs(v - 255) / 255
			local r, g, b = mix(c[1], c[2], smooth(0.05, 0.85, k))
			local l = smooth(0.62, 1, k) ^ 2
			s.ramp[v] = rgba(r + (c[3][1] - r) * l, g + (c[3][2] - g) * l, b + (c[3][3] - b) * l, 1)
		end
		Art.Light(s, nil)
		return s
	end

	local at, colour = kind.moving(own, rand, size, rest)
	if cut and kind.glows then
		local whole, glass, strong = colour, cut.glass, cut.strong
		colour = function(n, t)
			local r, g, b, a, light = whole(n, t)
			if kind.tinted then return glass[1], glass[2], glass[3], 1 - a * strong end
			return r, g, b, 1 - (light or 0) * strong
		end
	end
	s.colour, s.of, s.lit = colour, {}, {}
	for j = 0, size - 1 do
		for i = 0, size - 1 do
			local n = at((i + 0.5) / size, (j + 0.5) / size, i, j)
			local list = s.of[n]
			if not list then
				list = {}
				s.of[n] = list
			end
			list[#list + 1] = (j * size + i) * 4
		end
		if rest then rest() end
	end
	-- Mostly long runs of one number along a row: painted a run at a time.
	s.brush = buffer.create(size * 4)
	for n, list in pairs(s.of) do
		local runs = { long = 0 }
		for i, place in ipairs(list) do
			if i > 1 and list[i - 1] == place - 4 and place % (size * 4) ~= 0 then
				runs[#runs] = runs[#runs] + 4
			else
				runs[#runs + 1], runs[#runs + 2] = place, 4
			end
			runs.long = max(runs.long, runs[#runs])
		end
		if #list > #runs * 2 then s.of[n] = runs end
	end
	Art.Light(s, nil)
	return s
end

-- As it is at time t (nil: still), into s.out. Whether anything changed.
function Art.Light(s, t)
	t = t and t * s.speed or STILL
	local out = s.out
	if s.ramp then
		local tick = floor(t * 60)
		if s.tick == tick then return false end
		s.tick = tick
		local a, b = s.a or {}, s.b or {}
		s.a, s.b = a, b
		for i = 1, 256 do
			a[i] = floor(128 + 127.5 * sin(2 * pi * (i / 256 + t * 0.19)))
			b[i] = floor(128 + 127.5 * sin(2 * pi * (i / 256 - t * 0.23)))
		end
		local one, two, ramp = s.one, s.two, s.ramp
		for i = 1, #one do
			buffer.writeu32(out, i * 4 - 4, ramp[a[one[i]] + b[two[i]]])
		end
		return true
	end
	if not s.of then return false end
	local any, step, brush = false, s.step, s.brush
	for n, list in pairs(s.of) do
		local r, g, b, a = s.colour(n, t)
		-- In steps too small to see, so a slow one is not painted for nothing.
		local c = rgba(floor(r / step + 0.5) * step, floor(g / step + 0.5) * step, floor(b / step + 0.5) * step, floor(a * 48 + 0.5) / 48)
		if s.lit[n] ~= c then
			s.lit[n], any = c, true
			if list.long then
				-- The brush loaded with it, as long as the longest: one, then doubled.
				local done = 4
				buffer.writeu32(brush, 0, c)
				while done < list.long do
					local count = min(done, list.long - done)
					buffer.copy(brush, done, brush, 0, count)
					done = done + count
				end
				for i = 1, #list, 2 do buffer.copy(out, list[i], brush, 0, list[i + 1]) end
			else
				for i = 1, #list do buffer.writeu32(out, list[i], c) end
			end
		end
	end
	return any
end

return Art
