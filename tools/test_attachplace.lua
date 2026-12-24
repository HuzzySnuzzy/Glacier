-- tools/test_attachplace.lua: where an attachment goes on a gun -- on every
-- gun by its Mount, on one gun by a place of its own -- as Dev Tools writes it
-- (plugin/GunsmithPlace, GunsmithPoints) and as the game builds the gun from
-- that (GlacierModules/Gunsmith), outside Roblox, on stand-ins. Run by
-- tools/check_place.py; prints FAIL: lines.
--
--   lua5.1 tools/test_attachplace.lua <repo root>

local root = arg[1] or "."
local bad, n = 0, 0
local function check(ok, what) n = n + 1 if not ok then bad = bad + 1 print("FAIL: " .. what) end end

--=====================================================================
-- STAND-INS: Vector3, CFrame, Instances
--=====================================================================
math.clamp = math.clamp or function(v, a, b) return math.max(a, math.min(b, v)) end
table.find = table.find or function(t, want) for i, v in ipairs(t) do if v == want then return i end end end
local V = {}
Vector3 = { new = function(x, y, z) return setmetatable({ X = x or 0, Y = y or 0, Z = z or 0 }, V) end }
V.__index = function(v, k)
	if k == "Magnitude" then return math.sqrt(v.X ^ 2 + v.Y ^ 2 + v.Z ^ 2) end
	if k == "Unit" then return v / v.Magnitude end
	return V[k]
end
V.__add = function(a, b) return Vector3.new(a.X + b.X, a.Y + b.Y, a.Z + b.Z) end
V.__sub = function(a, b) return Vector3.new(a.X - b.X, a.Y - b.Y, a.Z - b.Z) end
V.__mul = function(a, k) return Vector3.new(a.X * k, a.Y * k, a.Z * k) end
V.__div = function(a, k) return a * (1 / k) end
function V.Dot(a, b) return a.X * b.X + a.Y * b.Y + a.Z * b.Z end
function V.Cross(a, b) return Vector3.new(a.Y * b.Z - a.Z * b.Y, a.Z * b.X - a.X * b.Z, a.X * b.Y - a.Y * b.X) end
local C = {}
local function cf(p, r, u, b) return setmetatable({ Position = p, r = r, UpVector = u, b = b }, C) end
C.__index = function(c, k) if k == "LookVector" then return c.b * -1 end return C[k] end
local function turn(c, v) return c.r * v.X + c.UpVector * v.Y + c.b * v.Z end
C.__mul = function(a, o)
	if getmetatable(o) == V then return a.Position + turn(a, o) end
	return cf(a.Position + turn(a, o.Position), turn(a, o.r), turn(a, o.UpVector), turn(a, o.b))
end
function C.Inverse(c)
	local r, u, b, p = c.r, c.UpVector, c.b, c.Position
	return cf(Vector3.new(-r:Dot(p), -u:Dot(p), -b:Dot(p)), Vector3.new(r.X, u.X, b.X), Vector3.new(r.Y, u.Y, b.Y), Vector3.new(r.Z, u.Z, b.Z))
end
function C.ToObjectSpace(a, b) return a:Inverse() * b end
local X, Y, Z = Vector3.new(1, 0, 0), Vector3.new(0, 1, 0), Vector3.new(0, 0, 1)
CFrame = { new = function(x, y, z) return cf(type(x) == "table" and x or Vector3.new(x, y, z), X, Y, Z) end }
local function angles(x, y, z)
	local function about(i, a)
		local c, s = math.cos(a), math.sin(a)
		if i == 1 then return cf(Vector3.new(), X, Vector3.new(0, c, s), Vector3.new(0, -s, c)) end
		if i == 2 then return cf(Vector3.new(), Vector3.new(c, 0, -s), Y, Vector3.new(s, 0, c)) end
		return cf(Vector3.new(), Vector3.new(c, s, 0), Vector3.new(-s, c, 0), Z)
	end
	return about(1, x) * about(2, y) * about(3, z)
end
local function near(a, b)
	return (a.Position - b.Position).Magnitude < 1e-6 and (a.r - b.r).Magnitude < 1e-6 and (a.UpVector - b.UpVector).Magnitude < 1e-6
end

local M, I = {}, {}
local function make(class, name, parent, props)
	local o = setmetatable({}, I)
	rawset(o, "p", { ClassName = class, Name = name or class, Transparency = 0 })
	rawset(o, "kids", {})
	for k, v in pairs(props or {}) do o.p[k] = v end
	if parent then o.Parent = parent end
	return o
end
I.__index = function(o, k)
	if k == "WorldCFrame" then return o.p.Parent.CFrame * o.p.CFrame end
	if k == "Position" and o.p.CFrame then return o.p.CFrame.Position end
	return M[k] or o.p[k]
end
I.__newindex = function(o, k, v)
	if k == "Parent" then
		local was = o.p.Parent
		if was then for i, x in ipairs(was.kids) do if x == o then table.remove(was.kids, i) break end end end
		if v then table.insert(v.kids, o) end
	end
	o.p[k] = v
end
function M:IsA(c) return self.p.ClassName == c or (c == "BasePart" and self.p.ClassName == "Part") end
function M:GetChildren() local l = {} for i, k in ipairs(self.kids) do l[i] = k end return l end
function M:GetDescendants()
	local out = {}
	local function walk(o) for _, k in ipairs(o.kids) do table.insert(out, k) walk(k) end end
	walk(self)
	return out
end
function M:FindFirstChild(name, deep)
	for _, k in ipairs(self.kids) do if k.Name == name then return k end end
	if deep then for _, k in ipairs(self.kids) do local x = k:FindFirstChild(name, true) if x then return x end end end
end
function M:FindFirstChildWhichIsA(c, deep)
	for _, d in ipairs(deep and self:GetDescendants() or self.kids) do if d:IsA(c) then return d end end
end
function M:FindFirstAncestorWhichIsA(c) local x = self.p.Parent while x do if x:IsA(c) then return x end x = x.p.Parent end end
function M:IsDescendantOf(a) local x = self.p.Parent while x do if x == a then return true end x = x.p.Parent end return false end
function M:Destroy() self.Parent = nil end
function M:Clone()
	local o = make(self.p.ClassName, self.p.Name)
	for k, v in pairs(self.p) do if k ~= "Parent" then o.p[k] = v end end
	for _, k in ipairs(self.kids) do k:Clone().Parent = o end
	return o
end
-- (A model's pivot is its first part's: its PrimaryPart.)
function M:GetPivot() return self:FindFirstChildWhichIsA("BasePart", true).CFrame end
function M:PivotTo(to)
	local move = to * self:GetPivot():Inverse()
	for _, d in ipairs(self:GetDescendants()) do if d:IsA("BasePart") then d.CFrame = move * d.CFrame end end
end
Instance = { new = function(c) return make(c, c) end }
typeof = function(v) return type(v) end

--=====================================================================
-- WHAT IS LOADED: the game's Gunsmith, the plugin's two modules
--=====================================================================
local function read(path) local f = assert(io.open(root .. "/" .. path)) local s = f:read("*a") f:close() return s end
local content = make("Folder", "GlacierContent")
local attachments = make("Folder", "Attachments", content)
local RS = make("Folder", "ReplicatedStorage")
content.Parent = RS
RS.WaitForChild = function(_, name) return { WaitForChild = function(_, k) return k end } end
local DEFS, HELD, STATS = {}, {}, {}
local recorded, mods = {}, {}
Enum = setmetatable({}, { __index = function() return { GetEnumItems = function() return {} end } end })
Color3 = { fromRGB = function() return {} end, new = function() return {} end }
game = { GetService = function(_, name) return name == "ReplicatedStorage" and RS or {} end }
mods.ItemRegistry = {
	HeldModel = function(c) return HELD[c] end, Stats = function(c) return STATS[c] end,
	Resolve = function(c) return STATS[c] and c, STATS[c] end, BaseOf = function(c) return c end, Class = function(c) return STATS[c] and c end,
}
mods.History = { Record = function(what, fn) table.insert(recorded, what) fn() return true end }
mods.UI, mods.ShotTest, mods.Backdrop = {}, {}, {}
script = { Parent = setmetatable({}, { __index = function(_, k) return k end }) }
require = function(what) return DEFS[what] or assert(mods[what], "no stand-in for " .. tostring(what)) end
local function load(path) return assert(loadstring(read(path), "@" .. path))() end
local Gunsmith = load("src/ReplicatedStorage/GlacierModules/Gunsmith.luau")
mods.GunsmithPoints = load("plugin/GunsmithPoints.luau")
local Points, Place = mods.GunsmithPoints, load("plugin/GunsmithPlace.luau")

-- Two guns, each turned its own way in storage, with an Optic point on a part
-- that is not the first; and a sight whose Mount is off its middle.
local function gun(name, at, opticAt)
	local m = make("Model", name)
	make("Part", "Handle", m, { CFrame = at, Size = Vector3.new(0.3, 0.6, 2) })
	local top = make("Part", "Receiver", m, { CFrame = at * CFrame.new(0, 0.4, -0.5) * angles(0, 0.3, 0), Size = Vector3.new(0.2, 0.2, 1) })
	make("Attachment", "Optic", top, { CFrame = opticAt })
	HELD[name], STATS[name] = m, { name = name, fireRate = 600 }
	return m
end
local ak = gun("ak47", CFrame.new(3, 8, -2) * angles(0.2, 1.1, -0.4), CFrame.new(0, 0.1, 0) * angles(0, -0.3, 0))
local mp = gun("mp40", CFrame.new(-9, 1, 4) * angles(-0.7, 0.2, 0.9), CFrame.new(0, 0.12, 0.2) * angles(0, -0.3, 0))
local m4 = gun("M4A1", CFrame.new(0, 0, 0), CFrame.new(0, 0.1, -0.1) * angles(0, -0.3, 0))
local all = { ak, mp, m4 }
local function attachment(name, slot, model)
	local mod = make("ModuleScript", name, attachments)
	DEFS[mod] = { name = name, slot = slot }
	if model then model.Parent = mod end
	return mod
end
local function sightModel()
	local m = make("Model", "RedDot")
	make("Part", "Base", m, { CFrame = CFrame.new(50, 0, 0) * angles(0, 0.8, 0), Size = Vector3.new(0.2, 0.1, 0.3) })
	local glass = make("Part", "Glass", m, { CFrame = CFrame.new(50, 0.2, 0) * angles(0, 0.8, 0), Size = Vector3.new(0.2, 0.2, 0.02) })
	make("Attachment", "AimPoint", glass, { CFrame = CFrame.new(0, 0, 0) })
	return m, glass
end
local source = sightModel()
attachment("RedDot", "optic", source)

-- Where it sits on a gun the game builds: from the gun's handle.
local function onBuilt(class, name, slot)
	local built = assert(Gunsmith.Build(class, { [slot or "optic"] = name or "RedDot" }, nil))
	local piece = assert(built:FindFirstChild("Gunsmith_" .. (slot or "optic"), true), "nothing put on " .. class)
	return built:GetPivot():ToObjectSpace(piece:GetPivot()), built, piece
end

-- The placing room: a copy of the gun, a copy of the sight on it, moved by
-- `nudge` in its own space. What GunsmithTab's startPlace hands to Save.
local ROOM = CFrame.new(0, 2100, -520)
local function room(gunModel, nudge, opts)
	opts = opts or {}
	local copy = gunModel:Clone()
	copy:PivotTo(ROOM * angles(0, 0.5, 0))
	local src = opts.source or source
	local name, pointName = opts.name or "RedDot", opts.point or "Optic"
	local piece, point = src:Clone(), Points.PointOf(copy, pointName)
	if opts.movePoint then point.CFrame = point.CFrame * opts.movePoint end
	local from = opts.movePoint and point.WorldCFrame * opts.movePoint:Inverse() or point.WorldCFrame
	local mount = piece:FindFirstChild("Mount", true)
	local own = mount and Place.Own(copy, pointName, name)
	local target = own and own.WorldCFrame or from
	piece:PivotTo(mount and target * mount.WorldCFrame:ToObjectSpace(piece:GetPivot()) or target)
	piece:PivotTo(piece:GetPivot() * (nudge or CFrame.new(0, 0, 0)))
	return { name = name, source = src, piece = piece, gunModel = gunModel, gun = copy, pointName = pointName, point = point,
		from = from, guessed = false, onMag = false, biggest = piece:FindFirstChildWhichIsA("BasePart", true) },
		copy:GetPivot():ToObjectSpace(piece:GetPivot())
end

--=====================================================================
-- THE FIRST PLACING: its Mount, on every gun
--=====================================================================
local p, seen = room(ak, CFrame.new(0.02, 0.15, -0.1) * angles(0, 0.1, 0))
local out = assert(Place.Save(p, false, all))
check(source:FindFirstChild("Mount", true) ~= nil and out.own == false, "placed for the first time: its Mount is made")
check(#Place.Guns(all, "Optic", "RedDot") == 0, "and no gun has a place of its own")
check(near(onBuilt("ak47"), seen), "it sits on the AK in the game as it did in the room")
local mpFirst, m4First = onBuilt("mp40"), onBuilt("M4A1")

--=====================================================================
-- ONE GUN ALONE
--=====================================================================
p, seen = room(mp, CFrame.new(0, 0.3, 0.25) * angles(0.05, 0, 0.02))
local mountWas = source:FindFirstChild("Mount", true).CFrame
out = assert(Place.Save(p, false, all))
check(out.own and Place.Own(mp, "Optic", "RedDot").Name == "Optic_RedDot", "saved on the MP40: a place of its own, " .. table.concat(out.wrote, ", "))
check(near(onBuilt("mp40"), seen), "it sits on the MP40 as it did in the room")
check(near(source:FindFirstChild("Mount", true).CFrame, mountWas), "its Mount is not touched")
local akFirst = onBuilt("ak47")
check(near(onBuilt("M4A1"), m4First), "nor the M4A1")
p, seen = room(ak, CFrame.new(-0.05, 0, 0.4))
assert(Place.Save(p, false, all))
local mpOwn = onBuilt("mp40")
check(near(onBuilt("ak47"), seen) and not near(onBuilt("ak47"), akFirst), "then the AK gets its own")
check(#Place.Guns(all, "Optic", "RedDot") == 2, "two guns, each with its own")
-- Placed again, it starts from where it was left.
p, seen = room(ak)
check(near(seen, (onBuilt("ak47"))), "placed again: it starts from its own place")
assert(Place.Save(p, false, all))
check(near(onBuilt("ak47"), seen), "and saved unmoved it stays")

--=====================================================================
-- EVERY GUN, but those with their own
--=====================================================================
p, seen = room(m4, CFrame.new(0.4, 0.1, 0.2) * angles(0, 0.6, 0.3))
local akOwn = onBuilt("ak47")
out = assert(Place.Save(p, true, all))
check(near(onBuilt("M4A1"), seen), "for every gun, from the M4A1: as it was in the room")
check(Place.Own(m4, "Optic", "RedDot") == nil, "which needs no place of its own")
check(near(onBuilt("ak47"), akOwn) and near(onBuilt("mp40"), mpOwn), "the AK's and the MP40's stay where they were put")
check(#out.kept == 2, "and it says so")
-- Every gun, from one with its own: that one's goes.
p, seen = room(mp, CFrame.new(0, 0.05, 0))
assert(Place.Save(p, true, all))
check(Place.Own(mp, "Optic", "RedDot") == nil and near(onBuilt("mp40"), seen), "for every gun, from the MP40: it has the common place now")
check(near(onBuilt("ak47"), akOwn), "the AK's still stays")
-- Put back where it goes on any gun, by hand or by the button.
check(Place.Clear(ak, "Optic", "RedDot") and Place.Own(ak, "Optic", "RedDot") == nil, "taken away")
check(not near(onBuilt("ak47"), akOwn) and not Place.Clear(ak, "Optic", "RedDot"), "as on any gun again")
p = room(ak)
out = assert(Place.Save(p, false, all))
check(not out.own and Place.Own(ak, "Optic", "RedDot") == nil, "saved unmoved: no point is made for it")

--=====================================================================
-- THE GUN'S OWN POINT MOVED, the sight line, another attachment
--=====================================================================
local opticWas = Points.PointOf(ak, "Optic").CFrame
p, seen = room(ak, nil, { movePoint = CFrame.new(0, 0, 0.3) })
assert(Place.Save(p, false, all))
check(not near(Points.PointOf(ak, "Optic").CFrame, opticWas) and near(onBuilt("ak47"), seen), "the gun's point moved under it: saved, and it stays where it was seen")
local holo = sightModel()
holo.Name = "Holo"
attachment("Holo", "optic", holo)
p = room(m4, nil, { source = holo, name = "Holo" })
assert(Place.Save(p, false, all))
p, seen = room(m4, CFrame.new(0, 0.2, 0), { source = holo, name = "Holo" })
local dot = onBuilt("M4A1")
p.piece:FindFirstChild("AimPoint", true).CFrame = CFrame.new(0, 0.05, 0)
out = assert(Place.Save(p, false, all))
check(near(onBuilt("M4A1", "Holo"), seen) and near(onBuilt("M4A1"), dot), "two sights on one gun, each in its own place")
check(holo:FindFirstChild("AimPoint", true).CFrame.Position.Y == 0.05 and source:FindFirstChild("AimPoint", true).CFrame.Position.Y == 0,
	"a sight line moved is that sight's")
check(table.concat(Place.On(m4, "Optic"), ",") == "Holo", "the gun lists what has a place of its own on it: " .. table.concat(Place.On(m4, "Optic"), ","))
local _, built = onBuilt("M4A1", "Holo")
local n0 = 0
for _, d in ipairs(built:GetDescendants()) do if d.Name == "AimPoint" then n0 = n0 + 1 end end
check(n0 == 1 and Points.PointOf(built, "Optic") ~= nil, "built, the gun has its one sight and its Optic point (its axes, aimed)")
-- Its model changed under the room.
p = room(ak)
make("Part", "Extra", source, { CFrame = CFrame.new(0, 0, 0), Size = Vector3.new(1, 1, 1) })
local none, why = Place.Save(p, false, all)
check(none == nil and tostring(why):find("place it again") ~= nil, "a model changed meanwhile is not written to: " .. tostring(why))
source:FindFirstChild("Extra"):Destroy()

--=====================================================================
-- A MAGAZINE: on the gun's own, which goes out of sight
--=====================================================================
local drum = make("Model", "Drum")
local body = make("Part", "Body", drum, { CFrame = CFrame.new(7, 7, 7), Size = Vector3.new(0.4, 0.4, 0.4) })
make("Attachment", "Mount", body, { CFrame = CFrame.new(0, 0.2, 0) })
attachment("Drum", "mag", drum)
local clip = make("Part", "Magazine", ak, { CFrame = ak:GetPivot() * CFrame.new(0, -0.6, -0.4), Size = Vector3.new(0.1, 0.6, 0.2) })
local at, gunBuilt, piece = onBuilt("ak47", "Drum", "mag")
check(piece.Parent.Name == "Magazine" and piece.Parent.Transparency == 1 and clip.Transparency == 0, "with no Mag point: on the magazine, which is hidden")
local copy = ak:Clone()
copy:PivotTo(ROOM)
local magPart = Points.MagPart(copy)
local point = make("Attachment", "Mag", magPart, { CFrame = CFrame.new(0, 0, 0) })
piece = drum:Clone()
piece:PivotTo(point.WorldCFrame * CFrame.new(0, -0.5, 0.1))
seen = copy:GetPivot():ToObjectSpace(piece:GetPivot())
out = assert(Place.Save({ name = "Drum", source = drum, piece = piece, gunModel = ak, gun = copy, pointName = "Mag", point = point,
	from = point.WorldCFrame, guessed = false, onMag = true, biggest = piece:FindFirstChildWhichIsA("BasePart", true) }, false, all))
at, gunBuilt, piece = onBuilt("ak47", "Drum", "mag")
check(out.own and near(at, seen), "a mag's own place on one gun")
check(piece.Parent.Name == "Magazine" and piece.Parent.Transparency == 1, "still on the gun's magazine, still in its place: a dropped mag is it")
check(Points.PointOf(ak, "Mag") == nil, "and no Mag point is needed for that")

--=====================================================================
-- WHAT A GUN TAKES; one that is no longer in the game
--=====================================================================
check(Gunsmith.PointOf(ak, "optic", "Nothing").Name == "Optic", "one with no place of its own: the gun's point")
Points.PointOf(mp, "Optic"):Destroy()
make("Attachment", "Optic_RedDot", mp:FindFirstChild("Receiver"), { CFrame = CFrame.new(0, 0, 0) })
check(Gunsmith.PointOf(mp, "optic", "RedDot") == nil and next(Gunsmith.SlotsFor("mp40")) == nil, "a gun with no Optic point takes no optic")
local known = Gunsmith.Known({ optic = "RedDot", mag = "ExtendedMag", grip = "Drum", rail = 4 })
check(known.optic == "RedDot" and known.mag == nil and known.grip == nil and known.rail == nil, "a saved gun keeps only what there is, in its slot")
check(next(Gunsmith.Known(nil)) == nil and next(Gunsmith.Known("x")) == nil, "nothing on it")
check(#recorded > 10, "every save is one Ctrl+Z")

print(("attachment places: %d checks, %d bad"):format(n, bad))
os.exit(bad == 0 and 0 or 1)
