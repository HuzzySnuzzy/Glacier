-- tools/test_barrelglow.lua: a hot barrel's glow (Player/BarrelGlow): which
-- pieces of a gun it is on, that it shines by itself and hottest at the muzzle,
-- that nothing of the gun is touched as it heats, and the gun as it was after.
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

local steel = {}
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
function I.IsA(o, c) return o.ClassName == c or c == "BasePart" and (o.ClassName == "Part" or o.ClassName == "MeshPart") or c == "DataModelMesh" and o.ClassName == "SpecialMesh" end
function I.GetDescendants(o) local t = {} local function go(x) for _, c in ipairs(x.kids) do t[#t + 1] = c go(c) end end go(o) return t end
function I.FindFirstChildWhichIsA(o, c) for _, k in ipairs(o.kids) do if k.ClassName == c or c == "DataModelMesh" and k.ClassName == "SpecialMesh" then return k end end end
function I.GetChildren(o) local t = {} for i, c in ipairs(o.kids) do t[i] = c end return t end
function I.GetAttributes(o) local t = {} for k, v in pairs(o.attrs) do t[k] = v end return t end
function I.SetAttribute(o, k, v) o.attrs[k] = v end
function I.GetAttribute(o, k) return o.attrs[k] end
function I.Destroy(o) o.Parent = nil o.dead = true end
Instance = { new = function(class) return make(class, { LocalTransparencyModifier = 0 }) end }

local tagged = {}
function I.Clone(o)
	local c = make(o.p.ClassName, {})
	for k, v in pairs(o.p) do if k ~= "Parent" then c.p[k] = v end end
	for k, v in pairs(o.attrs) do c.attrs[k] = v end
	if tagged[o] then tagged[c] = tagged[o] end
	for _, kid in ipairs(o.kids) do kid:Clone().Parent = c end
	return c
end
local cam = make("Camera", { CFrame = frame(vec(5, 2.5, 0)) })
local world_ = { CurrentCamera = cam }
game = { GetService = function(_, n)
	if n == "Workspace" then return world_ end
	if n == "CollectionService" then return {
		AddTag = function(_, o) tagged[o] = "GlacierHeat" end,
		GetTags = function(_, o) return { tagged[o] } end,
		RemoveTag = function(_, o) tagged[o] = nil end,
		GetTagged = function() local t = {} for o, tag in pairs(tagged) do if tag == "GlacierHeat" and not o.dead then t[#t + 1] = o end end return t end } end
	return { WaitForChild = function() return { WaitForChild = function(_, k) return k end } end }
end }
script = { Parent = { WaitForChild = function(_, k) return k end } }
Vector3.xAxis, Vector3.yAxis, Vector3.zAxis = vec(1, 0, 0), vec(0, 1, 0), vec(0, 0, 1)
V.__unm = function(a) return a * -1 end
local Axis = assert(loadfile(root .. "/src/ReplicatedStorage/GlacierModules/ModelAxis.luau"))()
local function load_()
	-- (GlacierModules/ModelAxis: which way the barrel points.)
	require = function(k) return k == "ModelAxis" and Axis or { glow = 5 } end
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
-- What the barrel runs through is not it, however slim.
parts.guard.p.Size, parts.barrel.p.Size = vec(0.13, 0.13, 1), vec(1.4, 0.07, 0.07)
parts.barrel.p.Position = vec(5, 2, -2.2) parts.barrel.p.CFrame.Position = vec(5, 2, -2.2)
check(#Glow.Pieces(g, att, nil) == 2, "not a slim guard round it")
parts.guard.p.Size, parts.barrel.p.Size = vec(0.2, 0.2, 1), vec(0.8, 0.07, 0.07)
parts.barrel.p.Position = vec(5, 2, -2.5) parts.barrel.p.CFrame.Position = vec(5, 2, -2.5)
parts.brake.p.Material = "Wood"
check(#Glow.Pieces(g, att, nil) == 1, "nor wood")
parts.brake.p.Material = "Metal"
-- All one mesh.
local whole = make("Model")
local mesh = make("MeshPart", { Name = "Gun", Size = vec(0.4, 1, 4), Transparency = 0, LocalTransparencyModifier = 0, CFrame = frame(vec(0, 0, 0)), Position = vec(0, 0, 0) })
mesh.Parent = whole
local tip = make("Attachment", { WorldPosition = vec(0, 0.3, -2), WorldCFrame = frame(vec(0, 0.3, -2)) })
tip.Parent = mesh
local one, long = Glow.Pieces(whole, tip, nil)
check(#one == 1 and long < 2.4, "a gun of one mesh is one piece, glowing part of the way (" .. long .. ")")

-- HEATED AND COOLED -----------------------------------------------------------------
-- A camo's Texture, its tag and a weld on the barrel: none of it on the copy.
local camo = make("Texture", { Name = "GunsmithCamo" }) camo.Parent = parts.barrel
make("SpecialMesh", { Scale = vec(1, 1, 1), TextureId = "a" }).Parent = parts.brake
parts.barrel.attrs.Camo = "Magma"
tagged[parts.barrel] = "GlacierCamoPart"
local function hot() return cam.kids[1] and cam.kids[1].kids or {} end
local rec = {}
Glow.Set(rec, g, att, nil, 0)
check(rec.glow == nil and #hot() == 0, "nothing on a cold gun")
Glow.Set(rec, g, att, nil, 0.05)
check(#hot() == 2 and #parts.barrel.kids == 1 and #parts.guard.kids == 0, "a copy of each piece, none of it in the gun")
local brake, barrel = hot()[1], hot()[2]
check(barrel.Material == "Neon" and barrel.Weld == nil and barrel.kids[1].ClassName == "Weld" and barrel.kids[1].Part0 == parts.barrel and barrel.kids[1].Part1 == barrel, "Neon, welded to it")
check(#barrel.kids == 1 and barrel.attrs.Camo == nil and tagged[barrel] == "GlacierHeat", "with nothing of the camo on it")
check(brake.kids[1].TextureId == "" and brake.kids[1].Scale.X > 1, "one shaped by a mesh keeps its shape, not its picture")
check(barrel.Size.Y > parts.barrel.Size.Y and barrel.Size.Y < parts.barrel.Size.Y + 0.02, "a hair bigger")
check(not barrel.CanCollide and not barrel.CanQuery and not barrel.CanTouch and barrel.Massless and not barrel.CastShadow and not barrel.Anchored, "and in nobody's way")
check(rec.glow.beam.Enabled and rec.glow.beam.LightEmission == 1 and rec.glow.beam.LightInfluence == 0 and rec.glow.light.Enabled, "and its own light")
-- Down your own gun you look some 15 degrees off it: the strip has to clear the metal.
check(rec.glow.beam.ZOffset * math.sin(math.rad(15)) > parts.barrel.Size.Y / 2, "the strip is drawn over the barrel, not in it")
local lamp = rec.glow.light.Parent.WorldPosition
check(lamp.Y > 2.2 and lamp.Z > -3.1, "the light is over it, on the side you see")
set = {}
local before, seen, solids = -1, 0, 0
for t = 0.05, 1, 0.01 do
	Glow.Set(rec, g, att, nil, t)
	local r = barrel.Transparency < 1 and barrel.Color[1] or 0
	check(r >= before, "hotter and hotter") before = r
end
check(barrel.Transparency < 0.35 and brake.Transparency <= barrel.Transparency, "hot, it hides the metal (" .. barrel.Transparency .. ")")
check(barrel.Color[1] > 150 and brake.Color[2] > barrel.Color[2] + 60, "redder back from the muzzle, whiter at it")
for t = 1, 0, -0.01 do Glow.Set(rec, g, att, nil, t) end
check(barrel.Transparency == 1 and brake.Transparency == 1 and not rec.glow.beam.Enabled, "cold: nothing to see")
local touched = 0
for inst in pairs(set) do
	for _, part in pairs(parts) do if inst == part then touched = touched + 1 end end
	if inst == camo then touched = touched + 1 end
end
check(touched == 0 and parts.barrel.Color == steel and parts.barrel.Material == "Metal", "nothing of the gun is set as it heats and cools (" .. touched .. ")")
check(set[barrel] < 120, "nor its copies too often (" .. set[barrel] .. ")")
Glow.Set(rec, g, att, nil, 0.6)
parts.brake.p.LocalTransparencyModifier = 1
Glow.Set(rec, g, att, nil, 0.6)
check(not rec.glow.beam.Enabled and barrel.LocalTransparencyModifier == 1, "no glow of a gun put out of sight")
parts.brake.p.LocalTransparencyModifier = 0
Glow.Set(rec, g, att, nil, 0.6)
check(rec.glow.beam.Enabled and barrel.LocalTransparencyModifier == 0, "and there again with it")
-- A copy of the gun (a corpse's) is made with its light on: swept.
local copy = make("Beam")
tagged[copy] = "GlacierHeat"
Glow.Sweep()
check(copy.dead and not barrel.dead, "a copy's is taken off, its own is not")
Glow.Drop(rec)
check(rec.glow == nil and #hot() == 0 and #parts.brake.kids == 2 and #parts.barrel.kids == 1, "all of it off")
-- One mesh: the strip and the light, no copy of the whole gun.
rec = {}
Glow.Set(rec, whole, tip, nil, 0.9)
check(#hot() == 0 and rec.glow.beam.Enabled and rec.glow.beam.Width1 < 0.6, "a gun of one mesh has the strip alone")
Glow.Drop(rec)
-- The camera replaced: a new place for them.
world_.CurrentCamera = make("Camera", { CFrame = frame(vec(5, 2.5, 0)) })
cam.kids[1].Parent = nil
Glow.Set(rec, g, att, nil, 0.5)
check(world_.CurrentCamera.kids[1] and #world_.CurrentCamera.kids[1].kids == 2, "and by a new camera")
Glow.Drop(rec)

print(fails == 0 and "barrel glow: ok" or ("barrel glow: %d failed"):format(fails))
os.exit(fails == 0 and 0 or 1)
