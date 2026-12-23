-- tools/test_barrelglow.lua: a hot barrel's fade (Player/BarrelGlow): which
-- pieces of a gun it is on, that every side of one fades back from the muzzle,
-- that nothing but pictures is touched as it heats, and the gun as it was after.
--   lua5.1 tools/test_barrelglow.lua .

local root = arg[1] or "."
local fails = 0
local function check(ok, what) if not ok then fails = fails + 1 print("FAIL: " .. what) end end

function math.clamp(v, a, b) return math.max(a, math.min(b, v)) end
local V = {}
local function vec(x, y, z) return setmetatable({ X = x, Y = y, Z = z }, V) end
V.__index = function(a, k)
	if k == "Magnitude" then return math.sqrt(a.X ^ 2 + a.Y ^ 2 + a.Z ^ 2) end
	if k == "Unit" then return a * (1 / a.Magnitude) end
	return rawget(V, k)
end
function V.Dot(a, b) return a.X * b.X + a.Y * b.Y + a.Z * b.Z end
V.__add = function(a, b) return vec(a.X + b.X, a.Y + b.Y, a.Z + b.Z) end
V.__sub = function(a, b) return vec(a.X - b.X, a.Y - b.Y, a.Z - b.Z) end
V.__mul = function(a, k) return vec(a.X * k, a.Y * k, a.Z * k) end
Vector3 = { new = vec, zero = vec(0, 0, 0) }
-- A place and three ways: right, up, back.
local CF = {}
CF.__index = function(c, k)
	if k == "LookVector" then return c.b * -1 elseif k == "RightVector" then return c.r elseif k == "UpVector" then return c.u end
	return rawget(CF, k)
end
local function frame(p, r, u, b) return setmetatable({ Position = p, r = r or vec(1, 0, 0), u = u or vec(0, 1, 0), b = b or vec(0, 0, 1) }, CF) end
function CF.VectorToObjectSpace(c, v) return vec(v:Dot(c.r), v:Dot(c.u), v:Dot(c.b)) end
function CF.PointToObjectSpace(c, p) return c:VectorToObjectSpace(p - c.Position) end
local function world(c, v) return c.Position + c.r * v.X + c.u * v.Y + c.b * v.Z end
Color3 = { fromRGB = function(r, g, b) return { r, g, b, Lerp = function(a) return a end } end }
ColorSequence = { new = function(t) return t end }
NumberSequence, ColorSequenceKeypoint, NumberSequenceKeypoint = ColorSequence, { new = function(...) return { ... } end }, { new = function(...) return { ... } end }
Enum = setmetatable({}, { __index = function(t, k) local e = setmetatable({}, { __index = function(_, n) return n end }) rawset(t, k, e) return e end })
buffer = { create = function() return {} end, writeu32 = function(b, at, v) b[at / 4] = v end }
table.clear = table.clear or function(t) for k in pairs(t) do t[k] = nil end end

local steel = { Lerp = function() return "hot" end }
local set = {}              -- [instance] = how many times a property of it was set
local I = {}
local function make(class, props)
	local o = setmetatable({ p = props or {}, kids = {}, attrs = {}, tags = {} }, I)
	o.p.ClassName = class
	return o
end
I.__index = function(o, k)
	if k == "WorldPosition" and o.p.ClassName == "Attachment" then return o.p.WorldPosition end
	if k == "WorldCFrame" then return o.p.WorldCFrame or frame(o.p.WorldPosition) end
	if o.p[k] ~= nil then return o.p[k] end
	return rawget(I, k)
end
I.__newindex = function(o, k, v)
	set[o] = (set[o] or 0) + 1
	if k == "Parent" then
		if o.p.Parent then for i, c in ipairs(o.p.Parent.kids) do if c == o then table.remove(o.p.Parent.kids, i) break end end end
		if v then table.insert(v.kids, o) end
	end
	o.p[k] = v
end
function I.IsA(o, c) return o.ClassName == c or c == "BasePart" and (o.ClassName == "Part" or o.ClassName == "MeshPart") end
function I.GetDescendants(o) local t = {} local function go(x) for _, c in ipairs(x.kids) do t[#t + 1] = c go(c) end end go(o) return t end
function I.FindFirstChildWhichIsA(o, c) for _, k in ipairs(o.kids) do if k.ClassName == c or c == "DataModelMesh" and k.ClassName == "SpecialMesh" then return k end end end
function I.GetAttribute(o, k) return o.attrs[k] end
function I.Destroy(o) o.Parent = nil o.dead = true end
Instance = { new = function(class) return make(class, { LocalTransparencyModifier = 0 }) end }

local tagged = {}
local pictures, drawn, noLive = 0, 0, false
local Live = {
	New = function() pictures = pictures + 1 return { Destroy = function() end } end,
	Put = function(t, image) if noLive then return false end t.ColorMapContent = image return true end,
	Write = function(image, _, out) image.out = out end,
	Draw = function(image, _, out) image.out = out drawn = drawn + 1 end,
}
local world_ = { CurrentCamera = { CFrame = frame(vec(0, 0, 0)) } }
game = { GetService = function(_, n)
	if n == "Workspace" then return world_ end
	if n == "CollectionService" then return {
		AddTag = function(_, o) tagged[o] = true end,
		GetTagged = function() local t = {} for o in pairs(tagged) do if not o.dead then t[#t + 1] = o end end return t end } end
	return { WaitForChild = function() return { WaitForChild = function(_, k) return k end } end }
end }
script = { Parent = { WaitForChild = function(_, k) return k end } }
local function load_()
	require = function(k) return k == "LivePictures" and Live or { glow = 5 } end
	return assert(loadfile(root .. "/src/ServerScriptService/Glacier1/Player/BarrelGlow.luau"))()
end
local Glow = load_()

-- HOW HOT -----------------------------------------------------------------------
check(Glow.At(0, 0) == 0 and Glow.At(0, 1) == 1 and Glow.At(1, 1) == 0, "all of it at the muzzle, none at the end")
local last = 2
for q = 0, 1, 0.1 do local k = Glow.At(q, 0.8) check(k <= last and k >= 0, "less and less back along it") last = k end
check(Glow.At(0.5, 0.2) < 0.02 and Glow.At(0.5, 1) > 0.3, "hotter is further back")
local r0, _, _, a0 = Glow.Colour(0) local r1, g1, _, a1 = Glow.Colour(1) local _, g5, b5 = Glow.Colour(0.5)
check(a0 == 0 and a1 == 1 and r1 > r0 and g1 > 200 and g5 < 80 and b5 < 30, "clear, red, then nearly white")

-- A GUN -------------------------------------------------------------------------
-- Pointing along -Z of the world: a muzzle brake, a barrel (a cylinder: its
-- length is X), a guard, a receiver, a magazine, a sight.
local function gun(turned)
	local g = make("Model")
	local function part(name, size, at, cf, class)
		local p = make(class or "Part", { Name = name, Size = size, Transparency = 0, LocalTransparencyModifier = 0, Color = steel, Material = "Metal" })
		p.p.CFrame = cf or frame(at)
		p.p.CFrame.Position = at
		p.p.Position = at
		p.Parent = g
		return p
	end
	local parts = {
		brake = part("Tip", vec(0.1, 0.1, 0.2), vec(5, 2, -3.0)),
		barrel = part("Tube", vec(0.8, 0.07, 0.07), vec(5, 2, -2.5), frame(nil, turned and vec(0, 0, 1) or vec(0, 0, -1), vec(0, 1, 0), turned and vec(-1, 0, 0) or vec(1, 0, 0))),
		guard = part("Guard", vec(0.2, 0.2, 1), vec(5, 2, -1.6)),
		receiver = part("Receiver", vec(0.2, 0.3, 1.5), vec(5, 1.95, -0.4)),
		mag = part("Mag", vec(0.12, 0.6, 0.3), vec(5, 1.5, -0.8)),
		sight = part("Sight", vec(0.05, 0.1, 0.05), vec(5, 2.2, -2.9)),
	}
	local att = make("Attachment", { WorldPosition = vec(5, 2, -3.1), WorldCFrame = frame(vec(5, 2, -3.1)) })
	att.Parent = parts.brake
	return g, att, parts
end
local g, att, parts = gun()
local list, length, way = Glow.Pieces(g, att, nil)
check(#list == 2 and list[1].part == parts.brake and list[2].part == parts.barrel, "the brake and the barrel, not the guard, the magazine or the sight (" .. #list .. ")")
check(way.Z < -0.99, "the way it points")
check(math.abs(list[1].from) < 1e-6 and math.abs(list[2].from - 0.2) < 1e-6 and math.abs(list[2].long - 0.8) < 1e-6, "how far back each is")
-- A muzzle turned the wrong way in the model: found from the gun.
att.p.WorldCFrame = frame(vec(5, 2, -3.1), vec(-1, 0, 0), vec(0, 1, 0), vec(0, 0, -1))
local _, _, again = Glow.Pieces(g, att, nil)
check(again.Z < -0.99, "and with its muzzle turned round")
att.p.WorldCFrame = frame(vec(5, 2, -3.1))
local named = Glow.Pieces(g, att, { guard = true })
check(#named == 1 and named[1].part == parts.guard, "only the part named, if one is")
parts.mag.attrs.BarrelGlow = true
check(#Glow.Pieces(g, att, nil) == 3, "and one marked")
parts.mag.attrs.BarrelGlow = nil
-- All one mesh.
local whole = make("Model")
local mesh = make("MeshPart", { Name = "Gun", Size = vec(0.4, 1, 4), Transparency = 0, CFrame = frame(vec(0, 0, 0)), Position = vec(0, 0, 0) })
mesh.Parent = whole
local tip = make("Attachment", { WorldPosition = vec(0, 0.3, -2), WorldCFrame = frame(vec(0, 0.3, -2)) })
tip.Parent = mesh
local one, long = Glow.Pieces(whole, tip, nil)
check(#one == 1 and long < 2.4, "a gun of one mesh is one piece, glowing part of the way (" .. long .. ")")

-- EVERY SIDE FADES BACK FROM THE MUZZLE -------------------------------------------
-- Where a point of a side is on its picture, as Roblox lays one: from the
-- side's top left corner, `u` across and `v` down.
local WAY = { Front = { "X", -1, "Y", -1, "Z", -1 }, Back = { "X", 1, "Y", -1, "Z", 1 }, Right = { "Z", -1, "Y", -1, "X", 1 },
	Left = { "Z", 1, "Y", -1, "X", -1 }, Top = { "Z", -1, "X", 1, "Y", 1 }, Bottom = { "Z", -1, "X", -1, "Y", -1 } }
local function solid(out, u, v)
	local x, y = math.floor(u % 1 * 64), math.floor(v % 1 * 64)
	return math.floor(out[y * 64 + x] / 16777216)
end
for _, turned in ipairs({ false, true }) do
	for _, off in ipairs({ 1, -1 }) do      -- (whichever way Roblox moves a tile by its offset)
		local g2, a2 = gun(turned)
		for _, piece in ipairs((Glow.Pieces(g2, a2, nil))) do
			local out, n = {}, 0
			Glow.Paint(piece, 1.4, 1, out)
			for side, put in pairs(Glow.Sides(piece)) do
				n = n + 1
				local w = WAY[side]
				local half = piece.part.Size * 0.5
				for s = 0.05, 0.95, 0.1 do
					for c = 0.05, 0.95, 0.3 do
						-- s along and c across, or the other way about.
						for _, uv in ipairs({ { s, c }, { c, s } }) do
							local at = { X = 0, Y = 0, Z = 0 }
							at[w[1]] = w[2] * (uv[1] * 2 - 1) * half[w[1]]
							at[w[3]] = w[4] * (uv[2] * 2 - 1) * half[w[3]]
							at[w[5]] = w[6] * half[w[5]]
							local back = world(piece.part.CFrame, vec(at.X, at.Y, at.Z)).Z + 3.1
							local _, _, _, want = Glow.Colour(Glow.At(back / 1.4, 1))
							local got = solid(out, (uv[1] * piece.part.Size[w[1]] + off * put.ou) / put.u, (uv[2] * piece.part.Size[w[3]] + off * put.ov) / put.v) / 255
							check(math.abs(got - want) < 0.06, ("%s, %s: %.2f back is %.2f solid, not %.2f"):format(piece.part.Name, side, back, got, want))
						end
					end
				end
			end
			check(n == 5, "its four sides and its end")
		end
	end
end

-- HEATED AND COOLED -----------------------------------------------------------------
local rec = {}
Glow.Set(rec, g, att, nil, 0)
check(rec.glow == nil and #parts.barrel.kids == 0, "nothing on a cold gun")
Glow.Set(rec, g, att, nil, 0.05)
local tex = parts.barrel.kids[1]
check(#parts.barrel.kids == 5 and tex.ClassName == "Texture" and #parts.guard.kids == 0 and pictures == 2, "a picture on each piece, put on once")
check(rec.glow.beam.Enabled and rec.glow.beam.LightEmission == 1 and rec.glow.light.Enabled, "and its own light")
set = {}
for t = 0.05, 1, 0.01 do Glow.Set(rec, g, att, nil, t) end
for t = 1, 0, -0.01 do Glow.Set(rec, g, att, nil, t) end
local touched = 0
for inst in pairs(set) do if inst.ClassName == "Texture" or inst.ClassName == "Part" then touched = touched + 1 end end
check(touched == 0, "no part or Texture is set as it heats and cools (" .. touched .. ")")
check(drawn > 40 and drawn < 110, "only pictures are drawn, and not too often (" .. drawn .. ")")
check(parts.barrel.Color == steel and parts.barrel.Material == "Metal", "the gun its own colour")
Glow.Set(rec, g, att, nil, 0.6)
parts.brake.p.LocalTransparencyModifier = 1
Glow.Set(rec, g, att, nil, 0.6)
check(not rec.glow.beam.Enabled, "no light of a gun put out of sight")
parts.brake.p.LocalTransparencyModifier = 0
-- A copy of it (a corpse's) is made with its glow on: swept.
local copy = make("Texture")
tagged[copy] = true
Glow.Sweep()
check(copy.dead and #parts.barrel.kids == 5, "a copy's is taken off, its own is not")
Glow.Drop(rec)
check(rec.glow == nil and #parts.barrel.kids == 0 and #parts.brake.kids == 1, "all of it off")
Glow.Set(rec, g, att, nil, 0.5)
check(pictures == 2, "pictures are used again")
Glow.Drop(rec)

-- No live pictures: slim pieces turn colour whole, and back.
noLive = true
Glow = load_()
g, att, parts = gun()
rec = {}
Glow.Set(rec, g, att, nil, 0.9)
check(parts.barrel.Material == "Neon" and parts.guard.Material == "Metal" and #parts.barrel.kids == 0, "without pictures the barrel glows whole")
Glow.Set(rec, g, att, nil, 0)
check(parts.barrel.Material == "Metal" and parts.barrel.Color == steel, "and is as it was")

print(fails == 0 and "barrel glow: ok" or ("barrel glow: %d failed"):format(fails))
os.exit(fails == 0 and 0 or 1)
