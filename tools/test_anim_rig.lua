-- tools/test_anim_rig.lua: the Weapons tab's "Make it animatable" rules
-- (plugin/AnimRig), outside Studio, on stand-ins for the few Roblox objects
-- they read. Run by tools/check_place.py; prints FAIL: lines.
--
--   lua5.1 tools/test_anim_rig.lua <repo root>

local root = arg[1] or "."
local function V(x, y, z) return { X = x, Y = y, Z = z } end
Vector3 = { new = V }
CFrame = { new = function() return {} end, identity = {} }
Enum = {}
game = { GetService = function() return {} end }
script = { Parent = { History = {}, WeaponPreview = {} } }
local realRequire = require
require = function(m) if type(m) == "table" then return {} end return realRequire(m) end

local Inst = {}
Inst.__index = Inst
local function new(class, name, parent, size)
	local o = setmetatable({ ClassName = class, Name = name, children = {}, attrs = {}, Size = size or V(1, 1, 1) }, Inst)
	if parent then o.Parent = parent; table.insert(parent.children, o) end
	return o
end
function Inst:IsA(c)
	if c == "BasePart" then return self.ClassName == "Part" or self.ClassName == "UnionOperation" end
	if c == "JointInstance" then return self.ClassName == "Motor6D" or self.ClassName == "Weld" end
	return self.ClassName == c
end
function Inst:GetChildren() return self.children end
function Inst:GetDescendants()
	local out = {}
	local function walk(o) for _, c in ipairs(o.children) do table.insert(out, c); walk(c) end end
	walk(self)
	return out
end
function Inst:IsDescendantOf(a) local n = self.Parent while n do if n == a then return true end n = n.Parent end return false end
function Inst:GetAttribute(k) return self.attrs[k] end

local AnimRig = dofile(root .. "/plugin/AnimRig.luau")
local fails = 0
local function check(ok, what)
	if not ok then
		fails = fails + 1
		print("FAIL: " .. what)
	end
end

-- Names that suggest a moving part.
local names = {
	{ "Magazine", "MagJoint" }, { "magazine", "MagJoint" }, { "TopMag", "MagJoint" },
	{ "USP - Slide Release", "ReleaseJoint" }, { "Slide", "SlideJoint" }, { "Mag Release", "ReleaseJoint" },
	{ "Damage", nil }, { "Image", nil }, { "Charging Handle", "ChargingHandleJoint" },
	{ "Bolt Carrier", "BoltJoint" }, { "Thunderbolt", nil }, { "Receiver", nil }, { "Trigger", "TriggerJoint" },
}
for _, c in ipairs(names) do
	local got = AnimRig.Suggest(c[1])
	check(got == c[2], ("Suggest(%q) = %s, want %s"):format(c[1], tostring(got), tostring(c[2])))
end

-- A weapon like a user's railgun: parts Bolt, Iron, Mag, and a Body Model
-- of nine unions. Held is the body, Bolt and Mag move, Iron is fixed --
-- also when an earlier version had made Bolt the root.
local function railgun(rigged)
	local gun = new("Model", "RAILGUN")
	local bolt = new("UnionOperation", "Bolt", gun, V(0.5, 0.5, 3))
	new("UnionOperation", "Iron", gun, V(0.2, 0.4, 0.3))
	new("UnionOperation", "Mag", gun, V(0.6, 2, 1))
	local body = new("Model", "Body", gun)
	for _, n in ipairs({ "Union1", "Union2", "Union3", "Union4", "Union", "Union", "Union", "Union", "Union" }) do
		new("UnionOperation", n, body, V(1, 1, 4))
	end
	gun.PrimaryPart = bolt
	if rigged then
		local w = new("WeldConstraint", "WeldTo_Bolt", bolt)
		w.attrs.GlacierRigged = true
		local m = new("Motor6D", "BodyJoint", bolt)
		m.Part1 = body.children[1]
		m.attrs.GlacierRigged = true
	end
	return gun
end
for _, rigged in ipairs({ false, true }) do
	local gun = railgun(rigged)
	local pieces = AnimRig.Pieces(gun)
	check(#pieces == 4, ("railgun%s: %d pieces, want 4 (Body as one)"):format(rigged and " (rigged)" or "", #pieces))
	local roles = AnimRig.Roles(gun, pieces)
	local want = { Bolt = "moves", Iron = "fixed", Mag = "moves", Body = "held" }
	for _, p in ipairs(pieces) do
		check(roles[p.key] == want[p.name], ("railgun%s: %s is %s, want %s"):format(rigged and " (rigged)" or "",
			p.name, tostring(roles[p.key]), tostring(want[p.name])))
	end
end

print(("anim rig rules: %d names, 2 weapons -- %d failures"):format(#names, fails))
