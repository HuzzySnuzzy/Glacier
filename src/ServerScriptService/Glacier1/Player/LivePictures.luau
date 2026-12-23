-- ModuleScript: LivePictures
-- Parent: Player
--
-- PICTURES THAT CHANGE ON A GUN, WITHOUT TOUCHING THE GUN.
--
-- Setting anything on a Texture (its offset, tint, transparency) has Roblox
-- build again the geometry it lies on: for a gun in a character's hands, or
-- in the viewmodel's, that is the gun and the arms, every triangle. Once is
-- nothing; many times a second is a stutter, worse the finer the mesh.
--
-- So a picture that moves is an EditableImage, put on the gun ONCE; then only
-- its pixels are drawn again. What that costs is the picture's size, not the
-- gun's, and one picture serves every part and every gun that wears it.
--
-- EditableImages work in a published game only when it allows them: the
-- experience's settings, Security, "Allow Mesh / Image APIs". One is made
-- from an uploaded picture only if the game's owner (or the player) owns it or
-- has it shared with them. Without them (Live.Why says) nothing here is drawn,
-- and who uses it goes without.
--
-- Roblox shows a change to ONE of them a frame, so they take turns (Draw).
--
-- ONE THAT HAS COME OFF WHAT IT WAS ON IS NOT PUT ON ANYTHING ELSE: Roblox may
-- never draw it again (a known fault of its own: blank for good, whatever is
-- then drawn into it), and a gun that glows would be a bare shape of light. A
-- new one is made (New, Write), which always shows, and the old one let go
-- once nothing wears it (Drop).
--
-- Used by CamoMotion (moving camos) and Wetness (beads of water, frost).

local AssetService = game:GetService("AssetService")

local Live = {}

local off = false          -- there can be none in this game
local why = nil            -- the last thing that went wrong
local SPARE = 0.002        -- seconds of a frame given to getting a picture ready

function Live.Why() return why end

-- A new square picture, clear; nil when there can't be one.
function Live.New(size)
	if off then return nil end
	local ok, image = pcall(function() return AssetService:CreateEditableImage({ Size = Vector2.new(size, size) }) end)
	if not ok then
		off, why = true, tostring(image)
		return nil
	end
	if not image then why = "no memory left for another" end
	return image
end

local function write(image, size, pixels)
	return pcall(function() image:WritePixelsBuffer(Vector2.zero, Vector2.new(size, size), pixels) end)
end

-- Drawn at once: a new one, before it is put on. The others wait a frame for
-- it, so that it is the one Roblox shows.
local hold, HOLD_MOST = 0, 10
function Live.Write(image, size, pixels)
	hold = math.min(hold + 1, HOLD_MOST)
	return write(image, size, pixels)
end

-- Drawn in its turn: one a frame, the one that has waited longest. (Asked for
-- again meanwhile: once, as it is by then.) `mine`: on the gun in your own
-- hands, which has every other turn.
local waiting, asked = {}, 0      -- [image] = { size, pixels, nth, mine }
local wasMine = false
function Live.Draw(image, size, pixels, mine)
	local w = waiting[image]
	if w then
		w.pixels, w.mine = pixels, mine
	else
		asked = asked + 1
		waiting[image] = { size = size, pixels = pixels, nth = asked, mine = mine }
	end
end

function Live.Waiting(image) return waiting[image] ~= nil end

-- Done with: nothing wears it any more. Its memory back at once.
function Live.Drop(image)
	waiting[image] = nil
	pcall(function() image:Destroy() end)
end

-- Every frame, after who draws them.
function Live.Update()
	if hold > 0 then
		hold = hold - 1
		return
	end
	local image, first = nil, nil
	for i, w in pairs(waiting) do
		local before = first == nil
		if first and (w.mine == true) ~= (first.mine == true) then
			before = (w.mine == true) ~= wasMine
		elseif first then
			before = w.nth < first.nth
		end
		if before then image, first = i, w end
	end
	if not first then return end
	waiting[image] = nil
	wasMine = first.mine == true
	write(image, first.size, first.pixels)
end

-- Onto a Texture, a Decal or a mesh: once. (`only`: that property of it, not
-- its picture.)
function Live.Put(inst, image, only)
	local content = Content.fromObject(image)
	for _, prop in ipairs(only and { only } or { "ColorMapContent", "TextureContent" }) do
		if pcall(function() inst[prop] = content end) then return true end
	end
	return false
end

--=====================================================================
-- GETTING ONE READY
--=====================================================================

-- Waits a frame whenever this one has given enough.
local function breather()
	local from = os.clock()
	return function()
		if os.clock() - from > SPARE then
			task.wait()
			from = os.clock()
		end
	end
end

-- Pixels w x h made size x size, each the mean of those it covers (a clear
-- one's colour counts for nothing, or edges would go dark).
function Live.Shrink(from, w, h, size, rest)
	local out = buffer.create(size * size * 4)
	for y = 0, size - 1 do
		local y0 = math.floor(y * h / size)
		local y1 = math.max(math.floor((y + 1) * h / size) - 1, y0)
		for x = 0, size - 1 do
			local x0 = math.floor(x * w / size)
			local x1 = math.max(math.floor((x + 1) * w / size) - 1, x0)
			local r, g, b, a, n = 0, 0, 0, 0, 0
			for sy = y0, y1 do
				for sx = x0, x1 do
					local at = (sy * w + sx) * 4
					local k = buffer.readu8(from, at + 3)
					r = r + buffer.readu8(from, at) * k
					g = g + buffer.readu8(from, at + 1) * k
					b = b + buffer.readu8(from, at + 2) * k
					a = a + k
					n = n + 1
				end
			end
			if a > 0 then
				local at = (y * size + x) * 4
				buffer.writeu8(out, at, math.floor(r / a + 0.5))
				buffer.writeu8(out, at + 1, math.floor(g / a + 0.5))
				buffer.writeu8(out, at + 2, math.floor(b / a + 0.5))
				buffer.writeu8(out, at + 3, math.floor(a / n + 0.5))
			end
		end
		if rest then rest() end
	end
	return out
end

local loads = {}           -- [id @ size] = { pixels } or { waiting = { fn } }

-- An uploaded picture's pixels, size x size, to done(pixels); done(nil) when
-- it can't be read. Kept, so asked again it is there at once.
function Live.Load(id, size, done)
	local key = id .. "@" .. size
	local l = loads[key]
	if l and l.waiting then
		table.insert(l.waiting, done)
		return
	elseif l then
		task.spawn(done, l.pixels)
		return
	end
	l = { waiting = { done } }
	loads[key] = l
	task.spawn(function()
		local ok, image = pcall(function() return AssetService:CreateEditableImageAsync(Content.fromUri(id)) end)
		if ok and image then
			local w, h = image.Size.X, image.Size.Y
			local read, pixels = pcall(function() return image:ReadPixelsBuffer(Vector2.zero, image.Size) end)
			image:Destroy()
			if read then l.pixels = Live.Shrink(pixels, w, h, size, breather()) else why = tostring(pixels) end
		else
			why = id .. ": " .. tostring(image)      -- (that one: others may be read)
		end
		local waiting = l.waiting
		l.waiting = nil
		for _, fn in ipairs(waiting) do task.spawn(fn, l.pixels) end
	end)
end

--=====================================================================
-- A PICTURE THAT SLIDES
--=====================================================================

-- What Slide draws from: the pixels that show, listed.
function Live.Sliding(pixels, size)
	local s = { size = size, x = {}, y = {}, r = {}, g = {}, b = {}, a = {}, out = buffer.create(size * size * 4) }
	local n = 0
	for y = 0, size - 1 do
		for x = 0, size - 1 do
			local at = (y * size + x) * 4
			local a = buffer.readu8(pixels, at + 3)
			if a > 3 then
				n = n + 1
				s.x[n], s.y[n], s.a[n] = x, y, a
				s.r[n], s.g[n], s.b[n] = buffer.readu8(pixels, at), buffer.readu8(pixels, at + 1), buffer.readu8(pixels, at + 2)
			end
		end
	end
	return s
end

local function rgba(r, g, b, a)
	return math.floor(r) + math.floor(g) * 256 + math.floor(b) * 65536 + math.floor(a) * 16777216
end

-- One pixel all over it: written once, then doubled.
local function fill(out, size, px)
	local whole, done = size * size * 4, 4
	buffer.writeu32(out, 0, px)
	while done < whole do
		local count = math.min(done, whole - done)
		buffer.copy(out, done, out, 0, count)
		done = done + count
	end
end

-- Moved on by u, v (0 to 1 of a tile), tinted, `strong` 0 (gone) to 1. Into
-- s.out, or `out`.
function Live.Slide(s, u, v, tint, strong, out)
	out = out or s.out
	local size = s.size
	local dx, dy = math.floor(u * size) % size, math.floor(v * size) % size
	local tr, tg, tb = tint.R, tint.G, tint.B
	-- Clear all over, in the tint (a clear pixel of another colour would show
	-- as a dark edge).
	fill(out, size, rgba(tr * 255, tg * 255, tb * 255, 0))
	if strong <= 0 then return out end
	local xs, ys, rs, gs, bs, as = s.x, s.y, s.r, s.g, s.b, s.a
	for i = 1, #xs do
		local x, y = xs[i] + dx, ys[i] + dy
		if x >= size then x = x - size end
		if y >= size then y = y - size end
		buffer.writeu32(out, (y * size + x) * 4, rgba(rs[i] * tr, gs[i] * tg, bs[i] * tb, as[i] * strong))
	end
	return out
end

--=====================================================================
-- A PICTURE THAT GATHERS, OR GROWS
--=====================================================================
-- A COAT: an uploaded picture and when each pixel of it comes, in `steps`
-- steps from none of it to all:
--   { size, steps, at, px = the pixels in the order they come, upto = [step]
--     how many are there by then, comes = when each does, pixels, clear }

local NEVER = 255

local function coat(size, steps, pixels)
	local g = { size = size, steps = steps, at = {}, px = {}, upto = { [0] = 0 }, pixels = pixels,
		comes = buffer.create(size * size), sum = { 0, 0, 0 } }
	for i = 0, size * size - 1 do buffer.writeu8(g.comes, i, NEVER) end
	return g
end

local function comes(g, i, step)
	local n = #g.at + 1
	g.at[n], g.px[n] = i * 4, buffer.readu32(g.pixels, i * 4)
	buffer.writeu8(g.comes, i, step)
	for c = 1, 3 do g.sum[c] = g.sum[c] + buffer.readu8(g.pixels, i * 4 + c - 1) end
end

-- All in: how many by each step, and the colour of a clear pixel (the mean of
-- the rest, or edges would go dark).
local function done(g)
	for step = 1, g.steps do g.upto[step] = g.upto[step] or g.upto[step - 1] end
	local n = math.max(#g.at, 1)
	g.clear = rgba(g.sum[1] / n, g.sum[2] / n, g.sum[3] / n, 0)
	return g
end

-- `pixels` with all of it `k` as solid.
function Live.Fade(pixels, size, k)
	local out = buffer.create(size * size * 4)
	buffer.copy(out, 0, pixels, 0, size * size * 4)
	for at = 3, size * size * 4 - 1, 4 do
		buffer.writeu8(out, at, math.floor(math.min(buffer.readu8(pixels, at) * k, 255) + 0.5))
	end
	return out
end

-- GATHERING: a picture of many separate bits (drops) taken apart, each given
-- its time to come, small ones sooner. (A bit over the picture's edge goes on
-- at the other side, as it is tiled.)
function Live.Gathering(pixels, size, steps, rest)
	local n = size * size
	local bit, bits = {}, {}
	for i = 0, n - 1 do
		if not bit[i] and buffer.readu8(pixels, i * 4 + 3) > 3 then
			local b = { i }
			bit[i] = true
			local k = 1
			while k <= #b do
				local x, y = b[k] % size, math.floor(b[k] / size)
				for _, j in ipairs({ y * size + (x + 1) % size, y * size + (x - 1) % size,
					(y + 1) % size * size + x, (y - 1) % size * size + x }) do
					if not bit[j] and buffer.readu8(pixels, j * 4 + 3) > 3 then
						bit[j] = true
						b[#b + 1] = j
					end
				end
				k = k + 1
			end
			bits[#bits + 1] = b
		end
		if rest and i % size == 0 then rest() end
	end
	local most, seed = 1, 7
	for _, b in ipairs(bits) do most = math.max(most, #b) end
	for i, b in ipairs(bits) do
		seed = (seed * 16807) % 2147483647
		b.nth = i
		b.when = 0.65 * seed / 2147483647 + 0.35 * math.sqrt(#b / most)
	end
	table.sort(bits, function(p, q) return p.when < q.when or (p.when == q.when and p.nth < q.nth) end)
	local g = coat(size, steps, pixels)
	g.bits = #bits
	for i, b in ipairs(bits) do
		local step = math.max(math.ceil(i / #bits * steps - 1e-9), 1)
		for _, j in ipairs(b) do comes(g, j, step) end
		g.upto[step] = #g.at
		if rest then rest() end
	end
	return done(g)
end

-- GROWING: outward from `seeds` ({ { x, y } }, shares of the tile), on round
-- its edges: a pixel comes when the front reaches it, the faint ones between
-- the crystals after them.
local LAG = 0.12           -- of a tile, that the faintest come behind
function Live.Growing(pixels, size, steps, seeds, rest)
	local when, far = {}, 1e-6
	for y = 0, size - 1 do
		for x = 0, size - 1 do
			local i = y * size + x
			local a = buffer.readu8(pixels, i * 4 + 3)
			if a > 3 then
				local near = 2
				for _, s in ipairs(seeds) do
					local dx, dy = math.abs((x + 0.5) / size - s[1]), math.abs((y + 0.5) / size - s[2])
					dx, dy = math.min(dx, 1 - dx), math.min(dy, 1 - dy)
					near = math.min(near, dx * dx + dy * dy)
				end
				local w = math.sqrt(near) + LAG * (1 - a / 255) + 0.02 * (i * 7919 % 101) / 101
				when[i] = w
				far = math.max(far, w)
			end
		end
		if rest then rest() end
	end
	local by = {}
	for step = 1, steps do by[step] = {} end
	for i = 0, size * size - 1 do
		if when[i] then table.insert(by[math.min(math.floor(when[i] / far * steps) + 1, steps)], i) end
	end
	local g = coat(size, steps, pixels)
	for step, list in ipairs(by) do
		for _, i in ipairs(list) do comes(g, i, step) end
		g.upto[step] = #g.at
		if rest then rest() end
	end
	return done(g)
end

-- A picture that wears coats, one over another, with none of them there yet:
-- { out, at = { [nth coat] = its step } }. `was`: one to be used again.
function Live.Empty(size, clear, was)
	local p = was or { out = buffer.create(size * size * 4) }
	fill(p.out, size, clear)
	p.at = {}
	return p
end

-- The k-th of `coats` ({ coat or false }, the undermost first) taken to
-- `step`: only what comes or goes is drawn, under those over it and over those
-- under. Whether anything did.
function Live.Lay(coats, p, k, step)
	local g = coats[k]
	if not g then return false end
	step = math.max(0, math.min(g.steps, step))
	local a, b = g.upto[p.at[k] or 0], g.upto[step]
	p.at[k] = step
	for n = math.min(a, b) + 1, math.max(a, b) do
		local at, px = g.at[n], g.clear
		for j = #coats, 1, -1 do
			local o = coats[j]
			if o and buffer.readu8(o.comes, at / 4) <= (p.at[j] or 0) then
				px = buffer.readu32(o.pixels, at)
				break
			end
		end
		buffer.writeu32(p.out, at, px)
	end
	return a ~= b
end

Live.Breather = breather

return Live
