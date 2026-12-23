-- tools/test_camoart.lua: the pictures the game paints for its camos
-- (GlacierModules/CamoArt) and the camos that wear them, outside Roblox. Run by
-- tools/check_place.py; prints FAIL: lines.
--
--   lua5.1 tools/test_camoart.lua <repo root>

local root = arg[1] or "."
local fails = 0
local function check(cond, what) if not cond then fails = fails + 1 print("FAIL: " .. what) end end

-- Buffers, whole pixels at a time (all CamoArt writes).
local function whole(b, at, n) assert(at % 4 == 0 and n % 4 == 0 and at >= 0 and at + n <= b.n, "outside the buffer, or not a pixel: " .. at) end
local painted = 0
buffer = {
	create = function(n) return { n = n } end,
	writeu32 = function(b, at, v)
		whole(b, at, 4)
		assert(v % 1 == 0 and v >= 0 and v < 4294967296, "not a u32: " .. tostring(v))
		b[at], painted = v, painted + 1
	end,
	copy = function(to, at, from, start, n) whole(to, at, n) whole(from, start, n) for i = 0, n - 4, 4 do to[at + i] = from[start + i] end painted = painted + n / 4 end,
}
local Art = assert(loadfile(root .. "/src/ReplicatedStorage/GlacierModules/CamoArt.luau"))()

local SIZE = 64
local function same(a, b)
	for i = 0, SIZE * SIZE * 4 - 4, 4 do if a[i] ~= b[i] then return false end end
	return true
end
local function copyOf(a) local b = {} for i = 0, SIZE * SIZE * 4 - 4, 4 do b[i] = a[i] end return b end
local function apart(p, q)
	local d = 0
	for i = 0, 3 do d = d + math.abs(math.floor(p / 256 ^ i) % 256 - math.floor(q / 256 ^ i) % 256) end
	return d
end

local kinds, still, moving = Art.Kinds(), 0, 0
for _, k in ipairs(kinds) do
	local name = k.name
	local a = Art.New({ kind = name, seed = 5, speed = 1 }, SIZE)
	local full, shades, seen = true, 0, {}
	for i = 0, SIZE * SIZE * 4 - 4, 4 do
		local v = a.out[i]
		if not v then full = false break end
		if not seen[v] then seen[v], shades = true, shades + 1 end
	end
	check(full, name .. ": painted all over")
	check(shades >= 4, name .. ": a picture, not one colour (" .. shades .. ")")
	check(same(a.out, Art.New({ kind = name, seed = 5, speed = 1 }, SIZE).out), name .. ": the same from the same seed")
	check(not same(a.out, Art.New({ kind = name, seed = 6, speed = 1 }, SIZE).out) or name == "weave" or name == "filigree", name .. ": another from another")
	-- It tiles: no more of a step over the edge than between rows within.
	local function at(x, y) return a.out[(y % SIZE * SIZE + x % SIZE) * 4] end
	local over, most = 0, 0
	for i = 0, SIZE - 1 do over = over + apart(at(-1, i), at(0, i)) + apart(at(i, -1), at(i, 0)) end
	for l = 4, SIZE - 4, 4 do
		local here = 0
		for i = 0, SIZE - 1 do here = here + apart(at(l - 1, i), at(l, i)) + apart(at(i, l - 1), at(i, l)) end
		most = math.max(most, here)
	end
	check(over <= most * 1.15, ("%s: tiles (%d over the edge, %d at most within)"):format(name, over, most))
	if k.colors then
		local c = {}
		for i = 1, #k.colors do c[i] = { 10 * i, 200, 30 } end
		check(not same(a.out, Art.New({ kind = name, seed = 5, colors = c }, SIZE).out), name .. ": in other colours")
	end

	check(Art.Moves({ kind = name, seed = 1 }) == false, name .. ": still without a speed")
	check(Art.Moves({ kind = name, seed = 1, speed = 1 }) == k.moves, name .. ": moves if it can")
	if k.moves then
		moving = moving + 1
		local first = copyOf(a.out)
		check(Art.Light(a, 1), name .. ": it moves")
		Art.Light(a, 1.9)
		local later = copyOf(a.out)
		check(not same(first, later), name .. ": to something else")
		painted = 0
		check(Art.Light(a, 1.9) == false and painted == 0, name .. ": at the same moment nothing is painted")
		local b = Art.New({ kind = name, seed = 5, speed = 1 }, SIZE)
		Art.Light(b, 1.9)
		check(same(later, b.out), name .. ": painted on from what it was, as if afresh")
		Art.Light(a, nil)
		check(same(first, a.out), name .. ": and back to still")
		local slow = Art.New({ kind = name, seed = 5, speed = 0.5 }, SIZE)
		Art.Light(slow, 3.8)
		check(same(later, slow.out), name .. ": half as fast")
		-- Cut: solid but where it glows, more so the brighter.
		check(Art.Glows({ kind = name }) == (name == "hex" or name == "magma" or name == "stars" or name == "code" or name == "glitter"), name .. ": whether it glows")
		if Art.Glows({ kind = name }) then
			local cut = Art.New({ kind = name, seed = 5, speed = 1 }, SIZE, nil, nil, { glass = { 10, 20, 30 }, strong = 1 })
			Art.Light(cut, 1.9)
			local lo, hi, wrong = 255, 0, 0
			for i = 0, SIZE * SIZE * 4 - 4, 4 do
				local solid = math.floor(cut.out[i] / 16777216)
				lo, hi = math.min(lo, solid), math.max(hi, solid)
				if name == "hex" or name == "code" then
					if math.abs(solid - (255 - math.floor(later[i] / 16777216))) > 7 or cut.out[i] % 16777216 == 16777215 then wrong = wrong + 1 end
				end
			end
			check(lo < 90 and hi > 225 and wrong == 0, ("%s: cut, solid where it is dark and open where it glows (%d to %d, %d wrong)"):format(name, lo, hi, wrong))
			local half = Art.New({ kind = name, seed = 5 }, SIZE, nil, nil, { glass = { 10, 20, 30 }, strong = 0.5 })
			local least = 255
			for i = 0, SIZE * SIZE * 4 - 4, 4 do least = math.min(least, math.floor(half.out[i] / 16777216)) end
			check(least >= 120, name .. ": half as strong, half as open (" .. least .. ")")
		end
	else
		still = still + 1
		check(Art.Light(a, 1) == false, name .. ": never painted again")
	end
end
check(still >= 7 and moving >= 6, "seven still, six moving (" .. still .. ", " .. moving .. ")")
check(Art.New({ kind = "nope" }, SIZE) == nil and Art.Moves(nil) == false and Art.Kind({}) == nil, "one it doesn't know: none")

-- THE CAMOS ---------------------------------------------------------------------
local CAMOS = root .. "/src/ReplicatedStorage/GlacierContent/Camos/"
local levels = dofile(root .. "/src/ReplicatedStorage/GlacierModules/WeaponLevels.luau")
local at, count = {}, 0
for level, list in pairs(levels.unlocks["*"]) do
	for _, n in ipairs(list) do
		local camo = string.match(n, "^camo:(.+)$")
		if camo then
			check(not at[camo], camo .. " is on the ladder once")
			at[camo], count = level, count + 1
			local ok, def = pcall(dofile, CAMOS .. camo .. ".luau")
			check(ok and type(def) == "table", camo .. " on the ladder is there")
			if ok then
				check(Art.Kind(def.drawn) and def.drawn.seed, camo .. ": a kind there is")
				check(type(def.name) == "string" and type(def.partColor) == "table" and type(def.tile) == "number", camo .. ": all it needs")
				check((tonumber(def.drawn.speed) or 0) == 0 or Art.Moves(def.drawn), camo .. ": given a speed, it moves")
				check(def.texture == "" or string.match(def.texture, "^rbxassetid://%d+$"), camo .. ": its picture's id, or none")
				local png = io.open(root .. "/assets/camos/" .. string.lower(camo) .. ".png", "rb")
				check(png, camo .. ": a picture to upload (python3 tools/make_camo_textures.py)")
				if png then png:close() end
			end
		end
	end
end
local files = io.popen('ls "' .. CAMOS .. '"')
for f in files:lines() do
	local n = string.match(f, "^(.+)%.luau$")
	-- (One with a price is for sale instead: on no gun's ladder.)
	local ok, def = pcall(dofile, CAMOS .. f)
	local sold = ok and type(def) == "table" and type(def.price) == "number" and def.price > 0
	check(not n or (at[n] ~= nil) ~= sold, tostring(n) .. (sold and " is for sale, not on the ladder" or " is on the ladder"))
	if n and sold then
		count = count + 1
		check(Art.Kind(def.drawn) and type(def.name) == "string" and type(def.partColor) == "table", n .. ": all it needs")
		local png = io.open(root .. "/assets/camos/" .. string.lower(n) .. ".png", "rb")
		check(png, n .. ": a picture to upload (python3 tools/make_camo_textures.py)")
		if png then png:close() end
	end
end
files:close()
check(count == 14, "fourteen of them (" .. count .. ")")
check(at.Arctic == 5 and at.HexGrid == 10 and at.Prism == 16 and at.Gold == 20, "the first four where they were")

print(fails == 0 and "camo art: ok" or (fails .. " failed"))
os.exit(fails == 0 and 0 or 1)
