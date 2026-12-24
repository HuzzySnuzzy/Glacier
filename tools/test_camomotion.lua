-- tools/test_camomotion.lua: pictures that change on a gun without touching
-- the gun (Player/LivePictures) and the camos that move by them
-- (Player/CamoMotion), outside Roblox, on stand-ins. Run by
-- tools/check_place.py; prints FAIL: lines.
--
--   lua5.1 tools/test_camomotion.lua <repo root>

local root = arg[1] or "."
local fails = 0
local function check(cond, what) if not cond then fails = fails + 1 print("FAIL: " .. what) end end

-- STAND-INS ------------------------------------------------------------------
table.find = function(t, v) for i, x in ipairs(t) do if x == v then return i end end end
math.clamp = function(v, a, b) return math.max(a, math.min(b, v)) end
local function inside(b, at, n) assert(at % 1 == 0 and at >= 0 and at + n <= b.n, "outside the buffer: " .. at) end
buffer = {
	create = function(n) local b = { n = n } for i = 0, n - 1 do b[i] = 0 end return b end,
	readu8 = function(b, at) inside(b, at, 1) return b[at] end,
	writeu8 = function(b, at, v) inside(b, at, 1) assert(v % 1 == 0 and v >= 0 and v < 256, "not a byte: " .. v) b[at] = v end,
	readu32 = function(b, at) inside(b, at, 4) return b[at] + b[at + 1] * 256 + b[at + 2] * 65536 + b[at + 3] * 16777216 end,
	writeu32 = function(b, at, v)
		inside(b, at, 4)
		assert(v % 1 == 0 and v >= 0 and v < 4294967296, "not a u32: " .. v)
		for i = 0, 3 do b[at + i] = v % 256 v = math.floor(v / 256) end
	end,
	copy = function(to, at, from, start, n) inside(to, at, n) inside(from, start, n) for i = 0, n - 1 do to[at + i] = from[start + i] end end,
}
local later = {}
task = { wait = function() end, spawn = function(f, ...) f(...) end, delay = function(s, f) table.insert(later, { at = os.clock() + s, f = f }) end }
Enum = { Material = { Neon = "Neon", SmoothPlastic = "SmoothPlastic" } }
Vector2 = { new = function(x, y) return { X = x, Y = y } end, zero = { X = 0, Y = 0 } }
local V = {}
V.__index = function(v, k) if k == "Magnitude" then return math.sqrt(v.X ^ 2 + v.Y ^ 2 + v.Z ^ 2) end end
V.__sub = function(a, b) return Vector3.new(a.X - b.X, a.Y - b.Y, a.Z - b.Z) end
Vector3 = { new = function(x, y, z) return setmetatable({ X = x, Y = y, Z = z }, V) end }
local C = {}
C.__index = C
C.__eq = function(a, b) return math.abs(a.R - b.R) + math.abs(a.G - b.G) + math.abs(a.B - b.B) < 1e-6 end
function C.ToHSV(c)
	local hi, lo = math.max(c.R, c.G, c.B), math.min(c.R, c.G, c.B)
	local d, h = hi - lo, 0
	if d > 0 then
		if hi == c.R then h = (c.G - c.B) / d % 6 elseif hi == c.G then h = (c.B - c.R) / d + 2 else h = (c.R - c.G) / d + 4 end
	end
	return h / 6, hi > 0 and d / hi or 0, hi
end
Color3 = { new = function(r, g, b) return setmetatable({ R = r, G = g, B = b }, C) end }
Color3.fromHSV = function(h, s, v)
	local function f(n) local k = (n + h * 6) % 6 return v - v * s * math.max(0, math.min(k, 4 - k, 1)) end
	return Color3.new(f(5), f(3), f(1))
end
function typeof(v) return getmetatable(v) == C and "Color3" or type(v) end
Content = { fromUri = function(u) return { uri = u } end, fromObject = function(o) return { object = o } end }

local clock = 100
os.clock = function() return clock end
local allowed, uploads, wrote = true, {}, 0
room, imagesMade = nil, 0   -- how many more live pictures there is memory for; how many were made
local assets = {
	CreateEditableImage = function(_, o)
		if not allowed then error("Mesh / Image APIs are not enabled") end
		if room and room <= 0 then return nil end
		if room then room = room - 1 end
		imagesMade = imagesMade + 1
		return { Size = o.Size, WritePixelsBuffer = function(self, _, size, b)
			assert(size.X * size.Y * 4 == b.n, "the wrong size")
			self.pixels = b
			wrote = wrote + 1
			assert(not self.gone, "drawn into after it was let go")
		end, Destroy = function(self) self.gone = true if room then room = room + 1 end end }
	end,
	CreateEditableImageAsync = function(_, content)
		if not allowed then error("Mesh / Image APIs are not enabled") end
		local u = assert(uploads[content.uri], "no such picture")
		return { Size = Vector2.new(u.w, u.h), ReadPixelsBuffer = function() return u.pixels end, Destroy = function() end }
	end,
}

-- THE PICTURES ---------------------------------------------------------------
local function blank(size) return buffer.create(size * size * 4) end
local function dot(b, size, x, y, r, g, bl, a)
	for i, v in ipairs({ r, g, bl, a }) do buffer.writeu8(b, (y * size + x) * 4 + i - 1, v) end
end
local function at(b, size, x, y)
	local k = (y * size + x) * 4
	return b[k], b[k + 1], b[k + 2], b[k + 3]
end
local function shows(b) local n = 0 for i = 3, b.n - 1, 4 do if b[i] > 0 then n = n + 1 end end return n end

game = { GetService = function() return assets end }
local LIVE = root .. "/src/ServerScriptService/Glacier1/Player/LivePictures.luau"
local Live = assert(loadfile(LIVE))()

local big = blank(8)
dot(big, 8, 0, 0, 200, 100, 0, 255)
dot(big, 8, 1, 0, 0, 0, 0, 0)
local small = Live.Shrink(big, 8, 8, 4)
local r, g, b, a = at(small, 4, 0, 0)
check(r == 200 and g == 100 and b == 0 and a == 64, "shrunk: a quarter of a dot, its colour kept")
check(shows(small) == 1, "and only that")
check(shows(Live.Shrink(small, 4, 4, 8)) == 4, "a small picture made bigger")

local pic = blank(4)
dot(pic, 4, 3, 1, 200, 100, 50, 255)
local s = Live.Sliding(pic, 4)
local out = Live.Slide(s, 0.25, 0.5, Color3.new(1, 0.5, 1), 0.5)
r, g, b, a = at(out, 4, 0, 3)
check(r == 200 and g == 50 and b == 50 and a == 127, "slid over the edge and on at the other, tinted, half gone")
check(shows(out) == 1, "one dot is still one")
r, g, b, a = at(out, 4, 2, 2)
check(r == 255 and g == 127 and a == 0, "clear is clear, in the tint")
check(shows(Live.Slide(s, 0, 0, Color3.new(1, 1, 1), 0)) == 0, "gone is gone")

-- Drops: one of four over the edge, five of one.
local rain = blank(8)
for _, p in ipairs({ { 0, 2 }, { 7, 2 }, { 0, 3 }, { 7, 3 }, { 2, 0 }, { 4, 0 }, { 6, 5 }, { 3, 5 }, { 4, 7 } }) do dot(rain, 8, p[1], p[2], 90, 100, 110, 200) end
local drops = Live.Gathering(rain, 8, 10)
check(drops.bits == 5, "drops told apart, one over the edge being one (" .. drops.bits .. ")")
local p = Live.Empty(8, drops.clear)
check(shows(p.out) == 0, "none at first")
local last = 0
for step = 1, 10 do
	Live.Lay({ drops }, p, 1, step)
	local n = shows(p.out)
	check(n >= last, "more and more")
	last = n
end
check(last == 9, "to all of them")
r, g, b, a = at(p.out, 8, 7, 2)
check(r == 90 and g == 100 and b == 110 and a == 200, "as they were painted")
check(Live.Lay({ drops }, p, 1, 10) == false and Live.Lay({ drops }, p, 1, 0) == true and shows(p.out) == 0, "and back to none")

-- Frost: from its seeds outward, round the tile's edges, over the drops and
-- off them again.
local ice = blank(8)
for i = 0, 63 do dot(ice, 8, i % 8, math.floor(i / 8), 240, 250, 255, 255) end
local grown = Live.Growing(ice, 8, 10, { { 0, 0 } })
local both = { drops, grown }
p = Live.Empty(8, drops.clear, p)
Live.Lay(both, p, 1, 10)
Live.Lay(both, p, 2, 3)
local function iced(x, y) return at(p.out, 8, x, y) == 240 end
check(iced(0, 0) and iced(7, 7) and not iced(4, 4) and not iced(4, 0), "frost starts at its seed and goes on over the edge")
local some = shows(p.out)
check(some > 9 and some < 40, "a part of it (" .. some .. ")")
Live.Lay(both, p, 1, 0)
check(iced(0, 0) and select(4, at(p.out, 8, 6, 5)) == 0, "drops go from under it, not it")
Live.Lay(both, p, 1, 10)
check(iced(0, 0) and at(p.out, 8, 6, 5) == 90, "and come only where it is not")
Live.Lay(both, p, 2, 10)
check(shows(p.out) == 64 and iced(4, 4) and iced(6, 5), "to all over")
Live.Lay(both, p, 2, 0)
check(shows(p.out) == 9 and at(p.out, 8, 7, 2) == 90, "melted: the drops under it again")
check(select(4, at(Live.Fade(rain, 8, 0.5), 8, 0, 2)) == 100, "half as solid")
check(Live.Lay({ false, grown }, Live.Empty(8, grown.clear), 1, 5) == false, "one not ready yet is not drawn")

-- STREAKS ----------------------------------------------------------------------
local STREAKS = root .. "/src/ReplicatedStorage/GlacierModules/CamoStreaks.luau"
local Streaks = assert(loadfile(STREAKS))()
local Art = assert(loadfile(root .. "/src/ReplicatedStorage/GlacierModules/CamoArt.luau"))()
local one = Streaks.New(23, 64)
check(one.count > 64 * 64 * 0.1 and one.count < 64 * 64 * 0.45, "cracks, not a sheet of light (" .. one.count .. ")")
Streaks.Light(one, 1)
Streaks.Light(one, 1.7)
local two = Streaks.New(23, 64)
Streaks.Light(two, 1.7)
local differ = 0
for i = 0, one.out.n - 1 do if one.out[i] ~= two.out[i] then differ = differ + 1 end end
check(differ == 0, "drawn on from what it was, it is as if drawn afresh")
check(Streaks.Light(one, 1.7) == false, "nothing moved, nothing drawn")
local lo, hi = 9, 0
for lane = 0, 143 do for t = 0, 20 do local k = Streaks.Bright(lane, t * 0.37) lo, hi = math.min(lo, k), math.max(hi, k) end end
check(lo >= 0.19 and lo < 0.25 and hi <= 1 and hi > 0.95, "never quite out, never past full")
check(Streaks.Bright(3) == Streaks.Bright(90), "still: lit evenly")
-- It tiles: no more of a step over the edge than anywhere else.
local f = Streaks.Field(23, 64)
local function step(ax, ay, bx, by) return math.abs((f.glow[ay * 64 + ax] or 0) - (f.glow[by * 64 + bx] or 0)) end
local over, within = 0, 0
for i = 0, 63 do
	over = over + step(63, i, 0, i) + step(i, 63, i, 0)
	within = within + step(31, i, 32, i) + step(i, 31, i, 32) + step(15, i, 16, i) + step(i, 47, i, 48)
end
check(over < within, ("it tiles (%.1f over the edge, %.1f within)"):format(over, within))

-- CAMOS ------------------------------------------------------------------------
local IS = { MeshPart = "BasePart", Part = "BasePart", SpecialMesh = "DataModelMesh" }
local M, I = {}, {}
local touched = 0           -- things set on a texture that is on a gun
local tagged, signals = {}, {}
local function make(class, parent, props)
	local o = setmetatable({}, I)
	rawset(o, "p", { ClassName = class, Color = Color3.new(1, 0, 0), Size = Vector3.new(1, 1, 1), Position = Vector3.new(0, 0, 0), Transparency = 0, LocalTransparencyModifier = 0 })
	rawset(o, "attrs", {})
	for k, v in pairs(props or {}) do o.p[k] = v end
	rawset(o, "kids", {})
	o.p.Parent = parent
	if parent then table.insert(parent.kids, o) end
	return o
end
function M:IsA(c) return self.p.ClassName == c or IS[self.p.ClassName] == c end
function M:GetChildren() return self.kids end
function M:FindFirstChildWhichIsA(c) for _, k in ipairs(self.kids) do if k:IsA(c) then return k end end end
function M:GetAttribute(k) return self.attrs[k] end
function M:SetAttribute(k, v) self.attrs[k] = v end
function M:FindFirstAncestorWhichIsA(c) local n = self.p.Parent while n do if n:IsA(c) then return n end n = n.p.Parent end end
function M:IsDescendantOf(x) local n = self.p.Parent while n do if n == x then return true end n = n.p.Parent end return false end
I.__index = function(o, k) return M[k] or o.p[k] end
I.__newindex = function(o, k, v)
	if o.p.ClassName == "Texture" then
		if (k == "ColorMapContent" or k == "TextureContent") and noContent then error("no such property") end
		touched = touched + 1
	elseif k == "ColorMapContent" then
		error("ColorMapContent is not a member of " .. o.p.ClassName)
	end
	o.p[k] = v
end
local place = make("DataModel")
local world = make("Workspace", place)
local cam = make("Camera", world)
rawset(cam.p, "CFrame", { Position = Vector3.new(0, 0, 0) })
world.p.CurrentCamera = cam

local WHITE = Color3.new(1, 1, 1)
local camos = {
	Hex = { texture = "hex", tile = 0.5, color = Color3.new(0, 1, 1), scroll = { 0.25, 0 }, pulse = { speed = 0.5, min = 0.2, max = 0.6 } },
	Film = { frames = { "a", "b" }, fps = 10 },
	Prism = { hue = 0.1 },
	Lost = { texture = "nothing", scroll = { 1, 0 } },
	Glass_Red = { streaks = { seed = 23 }, glow = 2, color = Color3.new(1, 0, 0) },
	Glass_Blue = { streaks = { seed = 23 }, glow = 2, color = Color3.new(0, 0, 1) },
	Steel = { drawn = { kind = "weave", seed = 1 } },
	Sea = { drawn = { kind = "caustics", seed = 1, speed = 1 } },
	Odd = { drawn = { kind = "nope" } },
}
uploads.hex = { w = 128, h = 128, pixels = blank(128) }
dot(uploads.hex.pixels, 128, 5, 5, 255, 255, 255, 255)
for i, id in ipairs({ "a", "b" }) do
	uploads[id] = { w = 128, h = 128, pixels = blank(128) }
	for x = 1, i do dot(uploads[id].pixels, 128, x * 9, 0, 255, 255, 255, 255) end
end
local Gunsmith = {
	CAMO_TAG = "tex", CAMO_PART_TAG = "part", CAMO_GLOW = "CamoGlow",
	Camo = function(n) return camos[n] and { name = n, def = camos[n], family = string.match(n, "^(Glass)_") } end,
	Colour = function(v, other) return v or other end,
	Moves = function(d) return d.scroll ~= nil or d.frames ~= nil or d.hue ~= nil or d.pulse ~= nil or d.streaks ~= nil or d.drawn ~= nil and d.drawn.speed ~= nil end,
	Drawn = function(d) return d.streaks ~= nil or d.drawn ~= nil end,
	MeshOf = function(o) return o end,
}
local Config = { cl_camo_motion = 2, cl_camo_rate = 30, Command = function() end }
local stubs = {}
local function finder() return setmetatable({ WaitForChild = function(_, n) return n end }, { __index = function(_, k) return k end }) end
local function signal(tag, what) return { Connect = function(_, f) signals[tag .. what] = f end } end
script = { Parent = finder() }
require = function(n) return assert(stubs[n], "no stand-in for " .. tostring(n)) end
local CollectionService = {
	GetTagged = function(_, tag) return tagged[tag] or {} end,
	GetInstanceAddedSignal = function(_, tag) return signal(tag, "+") end,
	GetInstanceRemovedSignal = function(_, tag) return signal(tag, "-") end,
}
place.IsLoaded = true
local services = { AssetService = assets, CollectionService = CollectionService, Workspace = world, ReplicatedStorage = { WaitForChild = finder } }
game = setmetatable({ GetService = function(_, n) return services[n] end }, { __eq = function() return true end })

-- A gun of `n` parts in a camo, before any of this looks.
local function gun(parent, camo, n, far)
	local m, list = make("Model", parent), {}
	for _ = 1, n do
		local part = make("MeshPart", m, { Position = Vector3.new(far or 0, 0, 0) })
		if camos[camo].texture or camos[camo].streaks or camos[camo].drawn then
			for _ = 1, 6 do
				local t = make("Texture", part, { Color3 = camos[camo].streaks and camos[camo].color or WHITE, Texture = camos[camo].texture or "" })
				t:SetAttribute("Camo", camo)
				tagged.tex = tagged.tex or {}
				table.insert(tagged.tex, t)
				list[#list + 1] = t
			end
		else
			part:SetAttribute("Camo", camo)
			if camos[camo].frames then part:SetAttribute("CamoMesh", true) else part:SetAttribute("CamoColor", part.Color) end
			tagged.part = tagged.part or {}
			table.insert(tagged.part, part)
			list[#list + 1] = part
		end
	end
	return list
end
local function load()
	stubs = { Config = Config, Gunsmith = Gunsmith, LivePictures = assert(loadfile(LIVE))(), CamoStreaks = Streaks, CamoArt = Art,
		-- (What is on the screen: all but what is `behind` you.)
		InView = { Look = function() end, Of = function(at) return not behind, at.Magnitude end } }
	-- (`gun:IsDescendantOf(game)`: the stand-in place is not that table.)
	local motion = assert(loadfile(root .. "/src/ServerScriptService/Glacier1/Player/CamoMotion.luau"))
	setfenv(motion, setmetatable({ game = setmetatable({ GetService = game.GetService }, { __index = place }) }, { __index = _G }))
	return motion()
end
local realDesc = M.IsDescendantOf
function M:IsDescendantOf(x) if type(rawget(x, "p")) ~= "table" then return realDesc(self, place) end return realDesc(self, x) end
local Motion
local most = 0             -- live pictures drawn in one frame
local function run(sec) for _ = 1, math.floor(sec * 60 + 0.5) do local was = wrote clock = clock + 1 / 60
	for i = #later, 1, -1 do if clock >= later[i].at then table.remove(later, i).f() end end
	Motion.Update() stubs.LivePictures.Update() most = math.max(most, wrote - was) end end

local vm = make("Model", cam)
local mine, theirs = gun(vm, "Hex", 20), gun(world, "Hex", 5, 30)
local film, prism = gun(world, "Film", 1), gun(vm, "Prism", 3)
local lost = gun(world, "Lost", 1)
Motion = load()
run(0.5)
check(mine[1].ColorMapContent and mine[1].ColorMapContent.object, "a live picture on a moving camo")
local image = mine[1].ColorMapContent.object
check(theirs[1].ColorMapContent.object == image, "the same one on every gun in it")
check(mine[1].Color3 == WHITE, "its tint is in the picture")
check(film[1].TextureContent and film[1].TextureContent.object ~= image, "a mesh's flipbook, on its own texture")
check(lost[1].ColorMapContent == nil and Motion.Info():find("Lost: failed"), "one that can't be read stays as it is, and is told of")

touched, wrote, most = 0, 0, 0
local colour = prism[1].Color
run(2)
check(touched == 0, "moving sets nothing on a gun (" .. touched .. ")")
check(wrote >= 100 and wrote <= 130, "two pictures drawn 30 times a second, whatever the guns (" .. wrote .. ")")
check(most == 1, "one a frame: Roblox shows no more")
Config.cl_camo_rate = 60
local hexed, filmed = 0, 0
local real = image.WritePixelsBuffer
image.WritePixelsBuffer = function(...) hexed = hexed + 1 return real(...) end
wrote = 0
run(2)
filmed = wrote - hexed
check(math.abs(hexed - filmed) <= 2 and hexed >= 58, "asked for more than that they take turns (" .. hexed .. ", " .. filmed .. ")")
Config.cl_camo_rate = 30
check(not (prism[1].Color == colour), "a rainbow gun's own colour turns")
-- Off the side of the screen another's is not drawn; yours is.
behind = true
run(0.5)
wrote, hexed = 0, 0
run(1)
check(hexed >= 28 and wrote == hexed, "nobody else's is drawn while they are off the screen (" .. hexed .. ", " .. wrote - hexed .. ")")
behind = false
run(0.5)
wrote, hexed = 0, 0
run(1)
check(wrote - hexed >= 28, "and is again once they are back on it (" .. wrote - hexed .. ")")
local v = Motion.At(camos.Hex, 1)
check(math.abs(v.u - 0.5) < 1e-9 and v.v == 0 and v.strong <= 0.8 and v.strong >= 0.4, "how far on and how strong, by the clock")
check(Motion.At(camos.Film, 0.05).frame == 1 and Motion.At(camos.Film, 0.15).frame == 2, "a flipbook by the clock")

-- Out of sight: not drawn.
for _, t in ipairs(mine) do t.Parent.p.LocalTransparencyModifier = 1 end
for _, t in ipairs(theirs) do t.Parent.p.Position = Vector3.new(500, 0, 0) end
film[1].p.Position = Vector3.new(500, 0, 0)
run(0.5)
wrote = 0
run(1)
check(wrote == 0, "nobody to see it: not drawn (" .. wrote .. ")")
for _, t in ipairs(mine) do t.Parent.p.LocalTransparencyModifier = 0 end

-- A gun taken out later.
local late = gun(vm, "Hex", 1)
for _, t in ipairs(late) do signals["tex+"](t) end
check(late[1].ColorMapContent and late[1].ColorMapContent.object == image, "a gun just taken out has it at once")

-- Yours only; then still.
Config.cl_camo_motion = 1
run(0.5)
check(mine[1].ColorMapContent.object == image and theirs[1].Texture == "hex" and theirs[1]:GetAttribute("CamoLive") == nil, "yours only: the others' own picture back")
check(theirs[1].Color3 == camos.Hex.color, "and tint")
Config.cl_camo_motion = 0
run(0.5)
check(mine[1]:GetAttribute("CamoLive") == nil and mine[1].Color3 == camos.Hex.color, "still: all of them back")
touched, wrote = 0, 0
colour = prism[1].Color
run(1)
check(touched == 0 and wrote == 0 and prism[1].Color == colour, "and nothing moves")

-- Streaks: one picture for every colour of them, there even when still.
tagged, signals = {}, {}
local red, bluish = gun(vm, "Glass_Red", 2), gun(world, "Glass_Blue", 2, 30)
local old = gun(vm, "Glass_Red", 1)
make("SpecialMesh", old[1].Parent)
Motion = load()
run(0.1)
check(red[1]:GetAttribute("CamoLive") and red[1].Parent.Material ~= "Neon", "on, and the gun under it still dark")
run(0.4)
image = red[1].ColorMapContent and red[1].ColorMapContent.object
check(image and image.pixels.n == 256 * 256 * 4, "still: streaks have their picture all the same")
check(bluish[1].ColorMapContent.object == image, "one for all their colours")
for _, one in ipairs({ { red, "Red" }, { bluish, "Blue" } }) do
	local part = one[1][7].Parent
	check(one[1][7].Color3 == WHITE and part.Material == "Neon" and part.Color == camos["Glass_" .. one[2]].color and part:GetAttribute("CamoGlow"), one[2] .. ": the gun under it lit up, in its colour")
end
r, g, b, a = 0, 0, 0, 255
for i = 3, image.pixels.n - 1, 4 do a = math.min(a, image.pixels[i]) r = math.max(r, image.pixels[i]) end
check(a < 70 and r == 255, "through the streaks, the glass solid (" .. a .. " to " .. r .. ")")
local plain = old[1].ColorMapContent.object
check(plain ~= image and old[1].Parent.Material ~= "Neon" and old[1].Color3 == camos.Glass_Red.color and old[1].EmissiveMaskContent.object == plain,
	"not on a SpecialMesh: the streaks themselves, in their colour")
check(Motion.Info():find("Glass, glowing: ready"), "camo_info says it glows")
-- A camo taken off a part that stays.
local taken = gun(vm, "Glass_Red", 1)
for _, t in ipairs(taken) do signals["tex+"](t) end
run(0.5)
local bare = taken[1].Parent
check(bare.Material == "Neon", "a gun just drawn lights up too")
for _, t in ipairs(taken) do signals["tex-"](t) end
check(bare.Material ~= "Neon" and bare.Color == Color3.new(1, 0, 0) and not bare:GetAttribute("CamoGlow"), "its camo off: no light left under it")
wrote, touched = 0, 0
run(1)
check(wrote == 0, "and it doesn't move")
Config.cl_camo_motion = 2
run(2)
check(wrote >= 50 and touched == 0, "light runs along them, the guns not touched (" .. wrote .. ")")
Config.cl_camo_motion = 0

-- Pictures the game paints (CamoArt): a still one once, a moving one no more
-- often than it needs; in a menu while it is open.
tagged, signals = {}, {}
local steel, sea, odd = gun(vm, "Steel", 2), gun(vm, "Sea", 2), gun(vm, "Odd", 1)
Motion = load()
Config.cl_camo_motion = 2
run(0.2)
image = steel[1].ColorMapContent and steel[1].ColorMapContent.object
check(image and image.pixels.n == 256 * 256 * 4 and steel[12].ColorMapContent.object == image, "a still one: painted, on every side")
check(sea[1].ColorMapContent and sea[1].ColorMapContent.object ~= image, "a moving one its own")
check(odd[1].ColorMapContent == nil, "one of no kind there is: left alone")
wrote, touched = 0, 0
run(2)
check(wrote >= 30 and wrote <= 42 and touched == 0, "only the moving one painted again, 20 a second (" .. wrote .. ")")
check(string.find(Motion.Info(), "Steel: ready, still") and string.find(Motion.Info(), "Sea: ready, moving"), "camo_info says which")
tagged, signals = {}, {}
local screen = make("LayerCollector", place, { Enabled = true })
sea = gun(make("ViewportFrame", screen), "Sea", 1)
Motion = load()
run(0.5)
wrote = 0
run(1)
check(wrote >= 14, "it moves in an open menu (" .. wrote .. ")")
screen.p.Enabled = false
run(0.5)
wrote = 0
run(1)
check(wrote == 0, "not in a closed one")
Config.cl_camo_motion = 0

-- PUT AWAY AND DRAWN AGAIN: Roblox may show a picture that has come off
-- something blank for good, wherever it is put on next. So it never is.
local function off(list)
	for _, t in ipairs(list) do
		local im = t.ColorMapContent and t.ColorMapContent.object
		if im then im.wasOff = true end
		t.Parent.Parent.p.Parent = nil
		signals["tex-"](t)
	end
end
local function on(list) for _, t in ipairs(list) do signals["tex+"](t) end return list end
local function image1(list) return list[1].ColorMapContent and list[1].ColorMapContent.object end
tagged, signals = {}, {}
Motion = load()
Config.cl_camo_motion = 2
run(0.1)
local one_ = on(gun(vm, "Glass_Red", 2))
run(0.5)
local first = image1(one_)
check(first and one_[1].Parent.Material == "Neon", "a gun drawn: its camo on, lit up")
off(one_)
check(first.gone, "put away: its picture let go")
local again = on(gun(vm, "Glass_Red", 2))
check(image1(again) and image1(again) ~= first and not image1(again).wasOff and image1(again).pixels, "drawn again: a new one, with the camo on it already")
check(image1(again) == again[12].ColorMapContent.object, "one for all of the gun")
check(again[1].Parent.Material ~= "Neon", "dark until it has had time to show")
run(0.5)
check(again[1].Parent.Material == "Neon", "then lit up")
-- Somebody else still wears it: theirs stays, yours is new all the same.
local bot, bot2 = on(gun(world, "Glass_Blue", 1, 30)), on(gun(world, "Glass_Blue", 1, 40))
check(image1(bot) == image1(again) and image1(bot2) == image1(bot), "shared while nobody has put theirs away")
local shared = image1(bot)
off(again)
check(not shared.gone, "still worn: not let go")
again = on(gun(vm, "Glass_Red", 1))
check(image1(again) ~= shared, "but on nothing new")
wrote = 0
local seenMine, seenTheirs = 0, 0
local a1, a2 = image1(again).WritePixelsBuffer, shared.WritePixelsBuffer
image1(again).WritePixelsBuffer = function(...) seenMine = seenMine + 1 return a1(...) end
shared.WritePixelsBuffer = function(...) seenTheirs = seenTheirs + 1 return a2(...) end
run(2)
check(seenMine >= 50 and seenTheirs >= 50, ("both go on moving (%d, %d)"):format(seenMine, seenTheirs))
-- Fifty deaths: no more pictures than guns that wear them.
imagesMade, most = 0, 0
for i = 1, 50 do
	off(bot)
	bot = on(gun(world, "Glass_Blue", 1, 30))
	run(0.1)
	check(image1(bot) and not image1(bot).gone, "each has one that is there")
end
check(imagesMade <= 50 and #tostring(Motion.Info():match("(%d+) pictures of it") or "1") == 1 and tonumber(Motion.Info():match("(%d+) pictures of it") or 1) <= 4, "never more of them than are worn: " .. imagesMade .. " " .. Motion.Info())
check(most <= 1, "one a frame all the while (" .. most .. ")")
-- A crowd: so many, and then they share.
local crowd = {}
for i = 1, 12 do crowd[i] = on(gun(world, "Glass_Blue", 1, 30)) off(bot) bot = on(gun(world, "Glass_Blue", 1, 30)) end
check(tonumber(Motion.Info():match("(%d+) pictures of it") or 1) <= 7, "a crowd has six at most, and yours")
check(image1(crowd[12]) and not image1(crowd[12]).gone, "and wears one all the same")
-- No memory left for another: one that somebody still wears.
room = 0
off(bot)
bot = on(gun(world, "Glass_Blue", 1, 30))
check(image1(bot) and not image1(bot).gone, "no room for another: one that is on somebody")
room = nil
-- A copy of a gun that is lit (its magazine dropping): dark until its own is on.
local copy = gun(world, "Glass_Red", 1, 5)
local cp = copy[1].Parent
cp.p.Material, cp.p.Color = "Neon", camos.Glass_Red.color
cp:SetAttribute("CamoGlow", true)
for _, t in ipairs(copy) do t.p.ColorMapContent = { object = shared } t:SetAttribute("CamoLive", true) end
on(copy)
check(cp.Material ~= "Neon" and not cp:GetAttribute("CamoGlow") and image1(copy) ~= shared, "a copy of a lit gun: no bare light, its own picture")
run(0.5)
check(cp.Material == "Neon" and cp:GetAttribute("CamoGlow"), "then lit too")
-- The model guns are copied from: nothing on it, until it is put in the world.
local store = make("Folder", place)
local kept = on(gun(store, "Glass_Red", 1))
run(0.5)
check(kept[1].ColorMapContent == nil and kept[1].Parent.Material ~= "Neon", "what guns are copied from has none")
kept[1].Parent.p.Parent.p.Parent = world
run(0.5)
check(image1(kept) and kept[1].Parent.Material == "Neon", "until it is where it can be seen")
Config.cl_camo_motion = 0
run(0.1)

-- A game that doesn't allow them: still, colours turn all the same.
allowed, tagged, signals = false, {}, {}
Config.cl_camo_motion = 2
mine, prism = gun(vm, "Hex", 2), gun(vm, "Prism", 1)
Motion = load()
touched, colour = 0, prism[1].Color
run(1)
check(touched == 0 and mine[1].ColorMapContent == nil, "not allowed: a camo with a picture stays still")
check(not (prism[1].Color == colour), "and one that is only colour moves")
check(Motion.Info():find("Allow Mesh"), "camo_info says what to turn on")

-- A Roblox whose textures won't have one: as it was, not blank.
allowed, noContent, tagged, signals = true, true, {}, {}
mine = gun(vm, "Hex", 1)
Motion = load()
run(1)
check(mine[1].Texture == "hex" and mine[1].Color3 == WHITE and mine[1]:GetAttribute("CamoLive") == nil, "a texture that won't have one is left alone")

print(fails == 0 and "camo motion: ok" or (fails .. " failed"))
os.exit(fails == 0 and 0 or 1)
