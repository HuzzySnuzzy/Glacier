-- tools/test_attachplace.lua: which guns an attachment goes on (the ones with
-- a place for it, and no other), and where on each -- as Dev Tools writes it
-- (plugin/GunsmithPlace, GunsmithPoints, the Gunsmith tab's own buttons) and
-- as the game takes it (GlacierModules/Gunsmith: what fits, the gun built),
-- outside Roblox, on stand-ins. Run by tools/check_place.py; prints FAIL: lines.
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
function C.PointToWorldSpace(c, v) return c * v end
function C.PointToObjectSpace(c, v) return c:Inverse() * v end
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
require = function(what)
	return DEFS[what] or type(what) == "table" and DEFS[what.Name] or assert(mods[what], "no stand-in for " .. tostring(what))
end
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
	HELD[name], STATS[name] = m, { name = name, fireRate = 600, slot = "primary" }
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

-- What the game lets a gun have: "RedDot Holo", in the menu's order.
local function takes(class)
	local out = {}
	for _, slot in ipairs(Gunsmith.SLOTS) do
		for _, a in ipairs(Gunsmith.OptionsFor(class)[slot] or {}) do
			table.insert(out, a.name)
			check(Gunsmith.Fits(class, a.name), a.name .. " offered for the " .. class .. " fits it")
			check(Gunsmith.SlotsFor(class)[slot] == true, "and its slot is one the " .. class .. " has")
		end
	end
	return table.concat(out, " ")
end

--=====================================================================
-- NOWHERE until it is put on a gun
--=====================================================================
check(takes("ak47") == "" and takes("mp40") == "" and next(Gunsmith.SlotsFor("ak47")) == nil,
	"a gun with an Optic point takes no sight that was not put on it")
local ok, why = Gunsmith.Fits("ak47", "RedDot")
check(ok == false and why == "the RedDot doesn't go on the ak47", "and says so: " .. tostring(why))
check(next(Gunsmith.Known({ optic = "RedDot" }, "ak47")) == nil and Gunsmith.Known({ optic = "RedDot" }).optic == "RedDot",
	"one saved on that gun before is left off it")

--=====================================================================
-- PLACED BY HAND ON ONE GUN: that gun can have it
--=====================================================================
local p, seen = room(ak, CFrame.new(0.02, 0.15, -0.1) * angles(0, 0.1, 0))
local out = assert(Place.Save(p, false, all))
check(source:FindFirstChild("Mount", true) ~= nil, "placed for the first time: its Mount is made")
check(Place.Own(ak, "Optic", "RedDot").Name == "Optic_RedDot" and #Place.Guns(all, "Optic", "RedDot") == 1, "and its place on that gun: " .. table.concat(out.wrote, ", "))
check(near(onBuilt("ak47"), seen), "it sits on the AK in the game as it did in the room")
check(takes("ak47") == "RedDot" and takes("mp40") == "" and takes("M4A1") == "", "the AK can have it, no other gun")
check(Gunsmith.Known({ optic = "RedDot" }, "ak47").optic == "RedDot" and next(Gunsmith.Known({ optic = "RedDot" }, "mp40")) == nil, "a saved one too")

p, seen = room(mp, CFrame.new(0, 0.3, 0.25) * angles(0.05, 0, 0.02))
local mountWas, akFirst = source:FindFirstChild("Mount", true).CFrame, onBuilt("ak47")
out = assert(Place.Save(p, false, all))
check(near(onBuilt("mp40"), seen) and takes("mp40") == "RedDot", "then on the MP40: as it was in the room")
check(near(source:FindFirstChild("Mount", true).CFrame, mountWas) and near(onBuilt("ak47"), akFirst), "its Mount is not touched, nor the AK's")
p, seen = room(ak, CFrame.new(-0.05, 0, 0.4))
assert(Place.Save(p, false, all))
local mpOwn = onBuilt("mp40")
check(near(onBuilt("ak47"), seen) and not near(onBuilt("ak47"), akFirst), "moved on the AK alone")
-- Placed again, it starts from where it was left.
p, seen = room(ak)
check(near(seen, (onBuilt("ak47"))), "placed again: it starts from its place")
assert(Place.Save(p, false, all))
check(near(onBuilt("ak47"), seen), "and saved unmoved it stays")
-- Left where the gun's point has it, it is still placed.
p, seen = room(m4)
out = assert(Place.Save(p, false, all))
check(Place.Own(m4, "Optic", "RedDot") ~= nil and takes("M4A1") == "RedDot" and near(onBuilt("M4A1"), seen), "saved unmoved on the M4A1: it can have it too")

--=====================================================================
-- MOVED THE SAME ON EVERY GUN IT GOES ON
--=====================================================================
local nudge = CFrame.new(0.4, 0.1, 0.2) * angles(0, 0.6, 0.3)
local before = { ak = onBuilt("ak47"), mp = onBuilt("mp40"), m4 = onBuilt("M4A1") }
p, seen = room(m4, nudge)
out = assert(Place.Save(p, true, all))
check(near(onBuilt("M4A1"), seen), "for every gun, from the M4A1: as it was in the room")
check(near(onBuilt("ak47"), before.ak * nudge) and near(onBuilt("mp40"), before.mp * nudge), "the AK's and the MP40's moved the same way from where they were")
check(#out.moved == 2, "and it says which")
p = room(m4, nudge:Inverse())
assert(Place.Save(p, true, all))
check(near(onBuilt("ak47"), before.ak) and near(onBuilt("M4A1"), before.m4), "and back")

--=====================================================================
-- PUT ON AND TAKEN OFF, without the room
--=====================================================================
check(Place.TakeOff(ak, "Optic", "RedDot") and Place.Own(ak, "Optic", "RedDot") == nil, "taken off the AK")
check(takes("ak47") == "" and takes("mp40") == "RedDot" and not Place.TakeOff(ak, "Optic", "RedDot"), "which can't have it any more")
p, seen = room(ak)
check(Place.PutOn(ak, "Optic", "RedDot") and takes("ak47") == "RedDot", "put on: it can")
check(near(onBuilt("ak47"), seen), "where the gun's own point has it")
check(not Place.PutOn(ak, "Optic", "RedDot"), "once")
check(near(onBuilt("mp40"), mpOwn), "the MP40's stays where it was put")

--=====================================================================
-- THE GUN'S OWN POINT MOVED, the sight line, another attachment
--=====================================================================
local opticWas = Points.PointOf(ak, "Optic").CFrame
Place.TakeOff(ak, "Optic", "RedDot")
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
check(table.concat(Place.On(m4, "Optic"), ",") == "Holo,RedDot" and takes("M4A1") == "Holo RedDot" and takes("ak47") == "RedDot",
	"the M4A1 takes both, the AK the one: " .. table.concat(Place.On(m4, "Optic"), ","))
local _, built = onBuilt("M4A1", "Holo")
local n0 = 0
for _, d in ipairs(built:GetDescendants()) do if d.Name == "AimPoint" then n0 = n0 + 1 end end
check(n0 == 1 and Points.PointOf(built, "Optic") ~= nil, "built, the gun has its one sight and its Optic point (its axes, aimed)")
-- A new model for it, with no Mount: placed on one gun, it is right on the
-- others as far as it was before.
local dotAt = Place.Own(mp, "Optic", "RedDot").CFrame
source:FindFirstChild("Mount", true):Destroy()
p, seen = room(ak, CFrame.new(0.1, 0, 0))
assert(Place.Save(p, false, all))
check(near(onBuilt("ak47"), seen) and near(Place.Own(mp, "Optic", "RedDot").CFrame, dotAt), "a new model placed on the AK: right there, the MP40's place kept")
-- Its model changed under the room.
p = room(ak)
make("Part", "Extra", source, { CFrame = CFrame.new(0, 0, 0), Size = Vector3.new(1, 1, 1) })
local none, whyNot = Place.Save(p, false, all)
check(none == nil and tostring(whyNot):find("place it again") ~= nil, "a model changed meanwhile is not written to: " .. tostring(whyNot))
source:FindFirstChild("Extra"):Destroy()

--=====================================================================
-- A MAGAZINE: on the gun's own, which goes out of sight
--=====================================================================
local drum = make("Model", "Drum")
local body = make("Part", "Body", drum, { CFrame = CFrame.new(7, 7, 7), Size = Vector3.new(0.4, 0.4, 0.4) })
make("Attachment", "Mount", body, { CFrame = CFrame.new(0, 0.2, 0) })
attachment("Drum", "mag", drum)
local clip = make("Part", "Magazine", ak, { CFrame = ak:GetPivot() * CFrame.new(0, -0.6, -0.4), Size = Vector3.new(0.1, 0.6, 0.2) })
make("Part", "Magazine", m4, { CFrame = m4:GetPivot() * CFrame.new(0, -0.6, -0.4), Size = Vector3.new(0.1, 0.6, 0.2) })
check(takes("ak47") == "RedDot" and not Gunsmith.Fits("M4A1", "Drum"), "a gun with a magazine takes no drum by that alone")
check(Place.PutOn(ak, "Mag", "Drum") and takes("ak47") == "RedDot Drum" and takes("M4A1") == "Holo RedDot", "put on the AK: the AK's, not the M4A1's")
local at, gunBuilt, piece = onBuilt("ak47", "Drum", "mag")
check(piece.Parent.Name == "Magazine" and piece.Parent.Transparency == 1 and clip.Transparency == 0, "on the magazine, which is hidden")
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
check(near(at, seen), "moved by hand on that gun")
check(piece.Parent.Name == "Magazine" and piece.Parent.Transparency == 1, "still on the gun's magazine, still in its place: a dropped mag is it")
check(Points.PointOf(ak, "Mag") == nil, "and no Mag point is needed for that")

--=====================================================================
-- THE GUN'S MODULE CAN STILL SAY NO; keychains; what is gone from the game
--=====================================================================
STATS.ak47.attachments = { optic = false }
check(takes("ak47") == "Drum" and select(2, Gunsmith.Fits("ak47", "RedDot")) == "the ak47 doesn't take the RedDot", "optic = false: no sight, whatever was put on")
STATS.ak47.attachments = false
check(takes("ak47") == "", "attachments = false: nothing")
STATS.ak47.attachments = nil
STATS.M4A1.attachments = { optic = { "Holo" } }
check(Gunsmith.SlotsFor("M4A1").optic[1] == "Holo" and Gunsmith.Fits("M4A1", "Holo") and not Gunsmith.Fits("M4A1", "RedDot"), "only the ones it names")
STATS.M4A1.attachments = nil
attachment("Skull", "charm")
check(not Gunsmith.Fits("ak47", "Skull") and select(2, Gunsmith.Fits("ak47", "Skull")) == "the ak47 has nowhere for a keychain", "a keychain needs the gun's Charm point")
for _, m in ipairs({ ak, mp }) do make("Attachment", "Charm", m:FindFirstChild("Handle"), { CFrame = CFrame.new(0, 0, 0) }) end
check(takes("ak47") == "RedDot Drum Skull" and takes("mp40") == "RedDot Skull", "and goes on every gun with one, with nothing to place")
DEFS[attachments:FindFirstChild("Skull")].fits = { "MP40" }
check(takes("ak47") == "RedDot Drum" and takes("mp40") == "RedDot Skull", "or only on those it names")
DEFS[attachments:FindFirstChild("RedDot")].fits = { "M4A1" }
check(takes("ak47") == "RedDot Drum", "(another kind's `fits` says nothing: where it was put does)")
check(Gunsmith.PointOf(ak, "optic", "Nothing").Name == "Optic", "one a mode puts on all the same: on the gun's point")
Points.PointOf(mp, "Optic"):Destroy()
check(Gunsmith.PointOf(mp, "optic", "RedDot").Name == "Optic_RedDot" and takes("mp40") == "RedDot Skull", "without the gun's own point, what was put on it still goes")
local known = Gunsmith.Known({ optic = "RedDot", mag = "ExtendedMag", grip = "Drum", rail = 4 })
check(known.optic == "RedDot" and known.mag == nil and known.grip == nil and known.rail == nil, "a saved gun keeps only what there is, in its slot")
known = Gunsmith.Known({ optic = "Holo", mag = "Drum" }, "ak47")
check(known.optic == nil and known.mag == "Drum" and next(Gunsmith.Known({ mag = "Drum" }, "gone")) == nil, "and what goes on it")
check(next(Gunsmith.Known(nil)) == nil and next(Gunsmith.Known("x")) == nil, "nothing on it")
check(Gunsmith.Fits("gone", "RedDot") == false and next(Gunsmith.OptionsFor("gone")) == nil and next(Gunsmith.SlotsFor("gone")) == nil, "no such gun")
STATS.sword = { name = "sword", fireRate = 90, slot = "melee" }
check(Gunsmith.Fits("sword", "RedDot") == false, "nor a blade")
check(#recorded > 10, "every save is one Ctrl+Z")

--=====================================================================
-- THE GUNSMITH TAB: its own buttons, pressed
--=====================================================================
-- (The packs' folder: the three guns, module and model side by side.)
local packs = make("Folder", "Packs")
local weapons = make("Folder", "Weapons", make("Folder", "Base", packs))
for _, m in ipairs(all) do
	make("ModuleScript", m.Name, weapons)
	m.Parent = weapons
	DEFS[m.Name] = STATS[m.Name]
end
for _, m in ipairs(attachments:GetChildren()) do DEFS[m.Name] = DEFS[m] end
local pressed, texts, status, selected = {}, {}, nil, {}
local function widget() return make("Frame", "Widget", nil, { FocusLost = { Connect = function() end }, Text = "" }) end
mods.UI = {
	Section = function(_, title) table.insert(texts, title) return widget() end, Row = widget, Grid = widget,
	Label = function(_, text) table.insert(texts, text) return widget() end,
	Button = function(_, text, press, opts) pressed[text] = { press = press, active = opts and opts.active } return widget() end,
	Item = function(_, text, _, press) pressed[text] = { press = press } return widget() end,
	TextBox = widget, Color = function() return nil end,
}
mods.PackTree = dofile((arg[1] or ".") .. "/plugin/PackTree.luau")
mods.Registry = { PacksFolder = function() return packs end, Packs = function() return mods.PackTree.Roots(packs) end }
local shown
mods.ScenePreview = { Show = function(_, model) shown = model and model:Clone() or nil end, Hide = function() end, Owner = function() return "gunsmith" end, Copy = function() return shown end }
mods.ShotTest = { Held = function() return CFrame.new(0, 0, 0) end }
mods.Backdrop = { Around = function() end }
mods.Balance = { FIELDS = {} }
mods.GunsmithPlace = Place
Points.Guess = function(model) return { Optic = model:GetPivot() * CFrame.new(0, 1, 0), Mag = model:GetPivot(), Grip = model:GetPivot() } end
Points.Marker = function() return make("Folder", "Marker"), {} end
Points.StopEdit = function() end
M.GetBoundingBox = function(self) return self:GetPivot(), Vector3.new(1, 1, 1) end
M.GetAttribute = function() return nil end
CFrame.lookAt = function(a) return CFrame.new(a) end
UDim = { new = function() return {} end }
UDim2 = { fromOffset = UDim.new, new = UDim.new, fromScale = UDim.new }
workspace = make("Folder", "Workspace")
workspace.CurrentCamera = { CFrame = CFrame.new(0, 0, 0), Focus = CFrame.new(0, 0, 0) }
local services = {
	Selection = { Get = function() return selected end, Set = function(_, l) selected = l end },
	RunService = { Heartbeat = { Connect = function() return { Disconnect = function() end } end } },
	CollectionService = { HasTag = function() return false end },
	CoreGui = make("Folder", "CoreGui"), AssetService = {},
}
game.GetService = function(_, name) return name == "ReplicatedStorage" and RS or services[name] or {} end
local Tab = load("plugin/GunsmithTab.luau")
local ctx = {}
function ctx.setStatus(text) status = text end
function ctx.rebuild() pressed, texts = {}, {} Tab.Render(make("Frame", "Body"), ctx) end
local function press(text) assert(pressed[text], "no button " .. text).press() end
local function said(part) for _, t in ipairs(texts) do if string.find(t, part, 1, true) then return true end end return false end
local HAS = "✓ "
ctx.rebuild()
press("Holo  (Optic, engine)")
check(said("On 1 of 3 guns") and pressed[HAS .. "M4A1"] and pressed["ak47"] and pressed["mp40"], "the tab: the Holo goes on the M4A1 alone, and is marked there")
check(pressed["Put it on ak47"] and not pressed["Take it off ak47"] and said("ak47 can't have it yet"), "the first gun picked can't have it yet")
check(shown and shown:FindFirstChild("Gunsmith_optic", true) ~= nil, "the preview shows it there all the same")
press("Put it on ak47")
check(Gunsmith.Fits("ak47", "Holo") and pressed[HAS .. "ak47"] and said("On 2 of 3 guns"), "Put it on: the game lets the AK have it; " .. tostring(status))
press("Take it off ak47")
check(not Gunsmith.Fits("ak47", "Holo") and pressed["ak47"] ~= nil, "Take it off: it can't; " .. tostring(status))
press("mp40")
press("Place it by hand")
check(pressed["Save on mp40"] and pressed["Cancel"] and pressed["Gun's Optic"] and said("a guess"), "by hand on the MP40, which has no Optic point now: a guess")
check(pressed["Save, and move it the same on the other 1"] ~= nil, "or moved the same on the M4A1 with it")
check(selected[1] and selected[1].Name == "Holo", "it is what is selected, to move")
selected[1]:PivotTo(selected[1]:GetPivot() * CFrame.new(0, 0.25, 0))
seen = selected[1].Parent:FindFirstChild("mp40"):GetPivot():ToObjectSpace(selected[1]:GetPivot())
press("Save on mp40")
check(Gunsmith.Fits("mp40", "Holo") and near(onBuilt("mp40", "Holo"), seen), "saved: the MP40 can have it, where it was put; " .. tostring(status))
check(Points.PointOf(mp, "Optic") ~= nil and not pressed["Save on mp40"] and workspace:FindFirstChild("GlacierPlaceAttachment") == nil, "its Optic point is kept, the room is gone")
press("Move it by hand")
press("Cancel")
check(near(onBuilt("mp40", "Holo"), seen), "cancelled: nothing changed")
STATS.mp40.attachments = { optic = false }
ctx.rebuild()
check(said("mp40's module says it doesn't take it"), "a gun whose module says no: the tab says so")
STATS.mp40.attachments = nil
press("Skull  (Keychain, engine)")
check(said("a keychain hangs from the gun's Charm point") and pressed[HAS .. "ak47"] and not pressed["Take it off ak47"] and not pressed["Place it by hand"],
	"a keychain: the guns with the point, nothing to place")

print(("attachment places: %d checks, %d bad"):format(n, bad))
os.exit(bad == 0 and 0 or 1)
