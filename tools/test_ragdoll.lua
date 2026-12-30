-- tools/test_ragdoll.lua: the dead lying down (Player/Ragdoll), on stand-ins for
-- what it uses of Roblox: each copy where its own was drawn, joints right, what
-- was in the hand not copied; several at once a frame apart; gone when their
-- time is up. And another body's animations loaded as they play
-- (Player/LazyTracks). Run by tools/check_place.py; prints FAIL: lines.
--   lua5.1 tools/test_ragdoll.lua <repo root>

local root = arg[1] or "."
local fails, checks = 0, 0
local function check(ok, what) checks = checks + 1 if not ok then fails = fails + 1 print("FAIL: " .. what) end end

-- ---- the maths ----
local V = {}
V.__index = function(v, k)
	if k == "Magnitude" then return math.sqrt(v.X * v.X + v.Y * v.Y + v.Z * v.Z) end
	if k == "Unit" then local m = v.Magnitude return Vector3.new(v.X / m, v.Y / m, v.Z / m) end
	return V[k]
end
local function v3(x, y, z) return setmetatable({ X = x or 0, Y = y or 0, Z = z or 0 }, V) end
V.__add = function(a, b) return v3(a.X + b.X, a.Y + b.Y, a.Z + b.Z) end
V.__sub = function(a, b) return v3(a.X - b.X, a.Y - b.Y, a.Z - b.Z) end
V.__unm = function(a) return v3(-a.X, -a.Y, -a.Z) end
V.__mul = function(a, b) if type(a) == "number" then a, b = b, a end return v3(a.X * b, a.Y * b, a.Z * b) end
function V:Dot(b) return self.X * b.X + self.Y * b.Y + self.Z * b.Z end
function V:Cross(b) return v3(self.Y * b.Z - self.Z * b.Y, self.Z * b.X - self.X * b.Z, self.X * b.Y - self.Y * b.X) end
Vector3 = { new = v3, zero = v3(), one = v3(1, 1, 1), xAxis = v3(1, 0, 0), yAxis = v3(0, 1, 0), zAxis = v3(0, 0, 1) }
Vector2 = { new = function(x, y) return { X = x or 0, Y = y or 0 } end }
local C = {}
local function cf(p, r) return setmetatable({ p = p, r = r }, C) end
local ONE = { 1, 0, 0, 0, 1, 0, 0, 0, 1 }
local function turn(r, v) return v3(r[1] * v.X + r[2] * v.Y + r[3] * v.Z, r[4] * v.X + r[5] * v.Y + r[6] * v.Z, r[7] * v.X + r[8] * v.Y + r[9] * v.Z) end
C.__index = function(c, k)
	if k == "Position" then return c.p end
	if k == "Rotation" then return cf(v3(), c.r) end
	if k == "LookVector" then return v3(-c.r[3], -c.r[6], -c.r[9]) end
	return C[k]
end
C.__mul = function(a, b)
	if getmetatable(b) == V then return a.p + turn(a.r, b) end
	local r = {}
	for i = 0, 2 do for j = 1, 3 do r[i * 3 + j] = a.r[i * 3 + 1] * b.r[j] + a.r[i * 3 + 2] * b.r[3 + j] + a.r[i * 3 + 3] * b.r[6 + j] end end
	return cf(a.p + turn(a.r, b.p), r)
end
function C:Inverse()
	local r = self.r
	local t = { r[1], r[4], r[7], r[2], r[5], r[8], r[3], r[6], r[9] }
	return cf(-turn(t, self.p), t)
end
function C:ToObjectSpace(o) return self:Inverse() * o end
function C:VectorToObjectSpace(v) return turn(self:Inverse().r, v) end
function C:VectorToWorldSpace(v) return turn(self.r, v) end
function C:PointToObjectSpace(v) return self:Inverse() * v end
local function angles(x, y, z)
	local cx, sx, cy, sy, cz, sz = math.cos(x), math.sin(x), math.cos(y), math.sin(y), math.cos(z), math.sin(z)
	return cf(v3(), { 1, 0, 0, 0, cx, -sx, 0, sx, cx }) * cf(v3(), { cy, 0, sy, 0, 1, 0, -sy, 0, cy }) * cf(v3(), { cz, -sz, 0, sz, cz, 0, 0, 0, 1 })
end
CFrame = { identity = cf(v3(), ONE), Angles = angles,
	new = function(x, y, z, ...)
		if x == nil then return cf(v3(), ONE) end
		if type(x) == "table" then return cf(x, ONE) end
		local r = { ... }
		return cf(v3(x, y, z), #r == 9 and r or ONE)
	end,
	lookAt = function(at) return cf(at, ONE) end,
	fromMatrix = function(p, x, y, z)
		z = z or x:Cross(y)
		return cf(p, { x.X, y.X, z.X, x.Y, y.Y, z.Y, x.Z, y.Z, z.Z })
	end }

function math.clamp(x, a, b) return math.max(a, math.min(b, x)) end
table.find = table.find or function(t, x) for i, v in ipairs(t) do if v == x then return i end end end
table.clone = table.clone or function(t) local o = {} for k, v in pairs(t) do o[k] = v end return o end
V.__unm = function(a) return a * -1 end
V.__eq = function(a, b) return a.X == b.X and a.Y == b.Y and a.Z == b.Z end
function V:Max(b) return v3(math.max(self.X, b.X), math.max(self.Y, b.Y), math.max(self.Z, b.Z)) end
function C:PointToWorldSpace(v) return self * v end
C.__eq = function(a, b)
	for i = 1, 9 do if a.r[i] ~= b.r[i] then return false end end
	return a.p == b.p
end
function C:Lerp(b, k) return k < 0.5 and self or b end
CFrame.fromAxisAngle = function(axis, a)
	local x, y, z, c, s = axis.X, axis.Y, axis.Z, math.cos(a), math.sin(a)
	local t = 1 - c
	return CFrame.new(0, 0, 0, t * x * x + c, t * x * y - s * z, t * x * z + s * y, t * x * y + s * z, t * y * y + c, t * y * z - s * x,
		t * x * z - s * y, t * y * z + s * x, t * z * z + c)
end
do
	local was = C.__index
	C.__index = function(c, k)
		if k == "RightVector" then return v3(c.r[1], c.r[4], c.r[7]) end
		if k == "UpVector" then return v3(c.r[2], c.r[5], c.r[8]) end
		return was(c, k)
	end
end
PhysicalProperties = { new = function(...) return { ... } end }
NumberSequence = { new = function(...) return { ... } end }
NumberSequenceKeypoint, NumberRange, ColorSequence, TweenInfo = NumberSequence, NumberSequence, NumberSequence, NumberSequence
local shade = { Lerp = function(a) return a end }
Color3 = { fromRGB = function() return shade end, fromHSV = function() return shade end }
RaycastParams = NumberSequence
Enum = setmetatable({}, { __index = function(t, k)
	local e = setmetatable({}, { __index = function(_, n) return k .. "." .. n end })
	rawset(t, k, e)
	return e
end })

-- ---- the things ----
calls = 0
local PART = { CFrame = CFrame.new(), Size = v3(1, 1, 1), Transparency = 0, LocalTransparencyModifier = 0, Anchored = false, CanCollide = true,
	CanQuery = true, CanTouch = true, Massless = false, CastShadow = true, CollisionGroup = "Default", CustomPhysicalProperties = false, Color = false,
	Material = false, Shape = "Block", AssemblyLinearVelocity = v3(), AssemblyAngularVelocity = v3(), AssemblyMass = 5 }
local JOINT = { Part0 = false, Part1 = false, C0 = CFrame.new(), C1 = CFrame.new(), Enabled = true }
local PROPS = {
	Part = PART, Model = { PrimaryPart = false }, Folder = {}, Accessory = {}, Motor6D = JOINT, Weld = JOINT, WeldConstraint = { Part0 = false, Part1 = false },
	Attachment = { CFrame = CFrame.new(), Position = v3(), Axis = v3() }, Decal = { Transparency = 0, LocalTransparencyModifier = 0 },
	Humanoid = { EvaluateStateMachine = true, PlatformStand = false, RequiresNeck = true, BreakJointsOnDeath = true, DisplayDistanceType = 0, HealthDisplayType = 0 },
	Animator = {}, Script = {}, Highlight = {}, Beam = { Enabled = true, Transparency = 0 }, ParticleEmitter = { Enabled = true, Transparency = 0, Color = 0, LightEmission = 0, LightInfluence = 0, Size = 0, Lifetime = 0, Speed = 0, SpreadAngle = 0,
		Acceleration = 0, Drag = 0, EmissionDirection = 0, Rate = 0, Texture = "" },
	SpecialMesh = { MeshType = "MeshType.Head", Scale = v3(1.25, 1.25, 1.25) }, Animation = { AnimationId = "" },
	HingeConstraint = { LimitsEnabled = false, LowerAngle = 0, UpperAngle = 0, Restitution = 0, Attachment0 = false, Attachment1 = false },
	BallSocketConstraint = { LimitsEnabled = false, UpperAngle = 0, TwistLimitsEnabled = false, TwistLowerAngle = 0, TwistUpperAngle = 0, Restitution = 0,
		MaxFrictionTorque = 0, Attachment0 = false, Attachment1 = false },
	RigidConstraint = { Attachment0 = false, Attachment1 = false, Enabled = true },
	NoCollisionConstraint = { Part0 = false, Part1 = false }, VectorForce = { Attachment0 = false, Attachment1 = false, RelativeTo = 0, ApplyAtCenterOfMass = false, Force = v3() },
}
local IS = { Part = { BasePart = 1 }, Motor6D = { JointInstance = 1 }, Weld = { JointInstance = 1 }, Script = { LuaSourceContainer = 1 },
	HingeConstraint = { Constraint = 1 }, BallSocketConstraint = { Constraint = 1 }, RigidConstraint = { Constraint = 1 }, NoCollisionConstraint = { Constraint = 1 }, VectorForce = { Constraint = 1 } }
local I, meta = {}, {}
local function signal()
	local s = { fns = {} }
	function s:Connect(f) table.insert(s.fns, f) return { Disconnect = function() local i = table.find(s.fns, f) if i then table.remove(s.fns, i) end end } end
	function s:Once(f) local c c = s:Connect(function() c.Disconnect() f() end) return c end
	function s:Fire() for _, f in ipairs({ unpack(s.fns) }) do f() end end
	return s
end
local function make(class, name, parent, props)
	assert(PROPS[class], class)
	local o = setmetatable({ p = { ClassName = class, Name = name or class, Archivable = true }, kids = {}, attrs = {}, told = {} }, meta)
	for k, v in pairs(PROPS[class]) do o.p[k] = v end
	for k, v in pairs(props or {}) do o[k] = v end
	if parent then o.Parent = parent end
	return o
end
Instance = { new = function(class) calls = calls + 1 return make(class) end }
meta.__index = function(o, k)
	calls = calls + 1
	if I[k] then return I[k] end
	local v = o.p[k]
	if v == nil then
		if k == "Position" and o.p.CFrame then return o.p.CFrame.Position end
		if k == "Parent" then return nil end
		error(k .. " is not a member of " .. o.p.ClassName, 2)
	end
	if v == false and (k == "Part0" or k == "Part1" or k == "PrimaryPart" or k:find("^Attachment")) then return nil end
	return v
end
meta.__newindex = function(o, k, v)
	calls = calls + 1
	if k == "Parent" then
		local was = o.p.Parent
		if was then table.remove(was.kids, table.find(was.kids, o)) end
		if v then table.insert(v.kids, o) end
	elseif o.p[k] == nil then
		error(k .. " is not a member of " .. o.p.ClassName, 2)
	end
	if v == nil and k ~= "Parent" then v = false end
	o.p[k] = v
end
function I:IsA(c) local k = self.p.ClassName return k == c or IS[k] ~= nil and IS[k][c] ~= nil end
function I:GetChildren() return { unpack(self.kids) } end
function I:GetDescendants()
	local out = {}
	local function walk(o) for _, k in ipairs(o.kids) do out[#out + 1] = k walk(k) end end
	walk(self)
	return out
end
function I:FindFirstChild(n) for _, k in ipairs(self.kids) do if k.p.Name == n then return k end end end
function I:FindFirstChildOfClass(n) for _, k in ipairs(self.kids) do if k.p.ClassName == n then return k end end end
function I:IsDescendantOf(a) local n = self.p.Parent while n do if n == a then return true end n = n.p.Parent end return false end
function I:GetAttribute(k) return self.attrs[k] end
function I:SetAttribute(k, v) self.attrs[k] = v if self.told[k] then self.told[k]:Fire() end end
function I:GetAttributeChangedSignal(k) self.told[k] = self.told[k] or signal() return self.told[k] end
function I:Destroy() for _, k in ipairs(self:GetChildren()) do k:Destroy() end self.Parent = nil end
function I:GetMass() return 2 end
function I:ApplyImpulse() end
function I:Emit() end
I.ApplyImpulseAtPosition = I.ApplyImpulse
function I:Clone()       -- (what it points at: the copy of it, or, not copied, the thing itself)
	local twin = {}
	local function copy(o)
		if not o.p.Archivable then return nil end
		local c = make(o.p.ClassName, o.p.Name)
		twin[o] = c
		for k, v in pairs(o.p) do if k ~= "Parent" then c.p[k] = v end end
		for k, v in pairs(o.attrs) do c.attrs[k] = v end
		for _, k in ipairs(o.kids) do local d = copy(k) if d then c.kids[#c.kids + 1] = d d.p.Parent = c end end
		return c
	end
	local out = copy(self)
	for _, c in pairs(twin) do for _, k in ipairs({ "Part0", "Part1", "PrimaryPart", "Attachment0", "Attachment1" }) do if twin[c.p[k]] then c.p[k] = twin[c.p[k]] end end end
	return out
end
typeof = function(x)
	local m = getmetatable(x)
	return m == V and "Vector3" or m == C and "CFrame" or m == meta and "Instance" or type(x)
end

-- ---- the game round it ----
local clock = 0
os.clock = function() return clock end
workspace = make("Folder", "Workspace")
rawset(workspace, "Gravity", 196)
local Config = { Values = {} }
local built = {}           -- [motor] = where the rig has it (LookPose)
local mods = {
	Config = Config, GameClock = { Scale = function() return 1 end, Paused = function() return false end }, BodyFun = { For = function() end },
	LookPose = { BaseC0 = function(m) return built[m] end }, Gore = { On = function() return true end, ColourOf = function() return shade end, Image = function() end, BodyHit = function() end },
	LocalHide = { IsEffect = function(d) local c = d.ClassName return c == "Beam" or c == "ParticleEmitter" end, Set = function(d, on) d.Enabled = not on end },
}
local onHead = false             -- whose ragdoll it is was upside down
mods.UpsideDown = { OfBody = function() return onHead end }
local later, asked = {}, {}
task = { delay = function() end, spawn = function(f, ...) f(...) end }
local services = {
	PhysicsService = { IsCollisionGroupRegistered = function() return true end }, Players = {}, TweenService = {},
	ContentProvider = { PreloadAsync = function(_, list) for _, a in ipairs(list) do table.insert(asked, a.AnimationId) end end },
}
local any
any = setmetatable({}, { __index = function(_, k) if k == "WaitForChild" then return function(_, n) return n == "GlacierModules" and any or n end end return k end })
game = { GetService = function(_, n) return services[n] or any end }
script = { Parent = any }
require = function(n) return assert(mods[n], n) end
local function load(name, path)
	local f = assert(io.open(root .. "/src/ServerScriptService/Glacier1/Player/" .. name .. ".luau"))
	local s = f:read("*a")
	f:close()
	s = s:gsub("\n(%s*)([%w_%.]+) ([%+%-%*/])= ([^\n]*)", "\n%1%2 = %2 %3 (%4)"):gsub("([%w_%.]+) ([%+%-%*/])= ", "%1 = %1 %2 ")
	return assert(loadstring(s, "@" .. name))()
end
local R15Skin = dofile(root .. "/src/ReplicatedStorage/GlacierModules/R15Skin.luau")
mods.R15Skin = R15Skin
local Ragdoll = load("Ragdoll")

-- ---- a body: six limbs, a hat, two things on its belt, a gun in its hand ----
local LIMBS = { { "Torso", 0, 0, 2, 2 }, { "Head", 0, 1.5, 2, 1 }, { "Left Arm", -1.5, 0, 1, 2 }, { "Right Arm", 1.5, 0, 1, 2 }, { "Left Leg", -0.5, -2, 1, 2 }, { "Right Leg", 0.5, -2, 1, 2 } }
local function body(x)
	local raw = make("Folder", "NPC1", workspace)
	local m = make("Model", "Puppet", raw)
	make("Animator", nil, make("Humanoid", nil, m))
	local at = CFrame.new(x, 10, 0) * CFrame.Angles(0, 0.7, 0)
	local hrp = make("Part", "HumanoidRootPart", m, { CFrame = at, Size = v3(2, 2, 1) })
	m.PrimaryPart = hrp
	local parts = {}
	for _, l in ipairs(LIMBS) do parts[l[1]] = make("Part", l[1], m, { CFrame = at * CFrame.new(l[2], l[3], 0), Size = v3(l[4], l[5], 1) }) end
	make("Motor6D", "RootJoint", hrp, { Part0 = hrp, Part1 = parts.Torso })
	for i = 2, 6 do
		local l = LIMBS[i]
		local j = make("Motor6D", l[1] .. " Joint", parts.Torso, { Part0 = parts.Torso, Part1 = parts[l[1]], C0 = CFrame.new(l[2], l[3] / 2, 0), C1 = CFrame.new(0, -l[3] / 2, 0) })
		if l[1] == "Head" then j.C1 = CFrame.new(0, -0.5, 0) j.C0 = CFrame.new(0, 1, 0) end
	end
	make("SpecialMesh", nil, parts.Head)
	make("Decal", "face", parts.Head)
	make("Beam", "GlacierEyes", parts.Head)
	make("Highlight", nil, m)
	make("Script", nil, m)
	local hat = make("Accessory", "Hat", m)
	local handle = make("Part", "Handle", hat, { CFrame = parts.Head.CFrame * CFrame.new(0, 0.6, 0) })
	make("Weld", "AccessoryWeld", handle, { Part0 = handle, Part1 = parts.Head, C1 = CFrame.new(0, 0.6, 0) })
	-- Two of a name, in one place in the tree: each its own.
	local kit = make("Model", "Gear_kit", m)
	for i = 1, 2 do
		local p = make("Part", "Pouch", kit, { CFrame = parts.Torso.CFrame * CFrame.new(i - 1.5, -0.8, -0.6), Size = v3(0.4, 0.4, 0.3) })
		make("WeldConstraint", nil, p, { Part0 = parts.Torso, Part1 = p })
	end
	make("ParticleEmitter", "WetDrip", parts.Torso, { Archivable = false })      -- (not copied: Wetness')
	local gun = make("Model", "Holding", m)
	local grip = make("Part", "Handle", gun, { CFrame = parts["Right Arm"].CFrame * CFrame.new(0, -1, 0) })
	make("Weld", "WeaponGrip", parts["Right Arm"], { Part0 = parts["Right Arm"], Part1 = grip })
	return m, parts, kit, handle
end
local function near(a, b) return (a.Position - b.Position).Magnitude < 1e-6 end
local function count(m, class) local n = 0 for _, d in ipairs(m:GetDescendants()) do if d.ClassName == class then n = n + 1 end end return n end

do
	local m, parts, kit, hat = body(0)
	built[parts.Torso:FindFirstChild("Left Arm Joint")] = parts.Torso:FindFirstChild("Left Arm Joint").C0
	calls = 0
	local rec = Ragdoll.Become(m, { vel = v3(3, 0, 0), dir = v3(0, 0, 1), part = "Head", damage = 40 })
	local spent = calls
	check(rec ~= nil, "it falls")
	local r = rec.model
	check(r.Parent == Ragdoll.Folder() and Ragdoll.Of(m) == rec and Ragdoll.Original(r) == m, "and is known by its body")
	check(r:FindFirstChild("Holding") == nil and r:FindFirstChild("HumanoidRootPart") == nil, "without its gun or its root")
	check(m:FindFirstChild("Holding") and m:FindFirstChild("Holding").Archivable and m.Archivable, "its body as it was")
	check(count(r, "Animator") + count(r, "Script") + count(r, "Highlight") + count(r, "Beam") + count(r, "Motor6D") == 0, "nothing that runs or glows")
	for _, name in ipairs({ "Torso", "Head", "Left Leg", "Right Leg" }) do check(near(r:FindFirstChild(name).CFrame, parts[name].CFrame), name .. " where it was drawn") end
	check(near(r:FindFirstChild("Hat"):FindFirstChild("Handle").CFrame, hat.CFrame), "the hat on its head")
	for i = 1, 2 do check(near(r:FindFirstChild("Gear_kit"):GetChildren()[i].CFrame, kit:GetChildren()[i].CFrame), "pouch " .. i .. " where it was, not on the other") end
	local ball, welds = count(r, "BallSocketConstraint"), 0
	check(ball == 5, "five limbs on ball joints: " .. ball)
	for _, d in ipairs(r:GetDescendants()) do
		if d:IsA("JointInstance") or d.ClassName == "WeldConstraint" then
			check(d.Part0 and d.Part1 and d.Part0:IsDescendantOf(r) and d.Part1:IsDescendantOf(r), d.Name .. " joins two parts of it")
			if d:IsA("JointInstance") then check(d.Enabled, d.Name .. " holds") end
			welds = welds + 1
		elseif d:IsA("BasePart") then
			check(not d.Anchored, d.Name .. " let go")
			check(d.CanCollide == (d.Name == "RagdollCollider"), d.Name .. ": its colliders alone meet the world")
			check(d.CollisionGroup == "GlacierRagdoll" or parts[d.Name], d.Name .. " in its group")
			check(d.AssemblyLinearVelocity.X == 3 or d.Name ~= "Torso", "carried on")
		end
	end
	check(welds == 1 + 2 + 6, "hat, pouches and colliders welded: " .. welds)
	for _, d in ipairs(m:GetDescendants()) do
		if d:IsA("BasePart") then check(d.LocalTransparencyModifier == 1 and not d.CanQuery and not d.CanCollide, "its body out of sight: " .. d.Name) end
	end
	-- Shown by something else: hidden again, soon.
	parts.Head.LocalTransparencyModifier = 0
	clock = 0.3
	Ragdoll.Update(0.016)
	check(parts.Head.LocalTransparencyModifier == 1, "shown, and hidden again")
	calls = 0
	clock = 0.6
	Ragdoll.Update(0.016)
	check(calls < 250, "looked at, at little cost: " .. calls)
	-- An arm off: what is worn on the body stays on it.
	Ragdoll.Strike(rec, { dir = v3(0, 0, 1), damage = 30 })
	-- Its time up: faded in steps, then gone; the body stays hidden.
	clock = 10.2
	local shades, last = 0, nil
	for i = 1, 70 do
		clock = clock + 1 / 60
		Ragdoll.Update(1 / 60)
		local head = r:FindFirstChild("Head")
		if r.Parent and head.Transparency ~= last then shades, last = shades + 1, head.Transparency end
	end
	check(r.Parent == nil and Ragdoll.Of(m) == nil, "gone")
	check(shades >= 5 and shades <= 11, "faded in a few steps: " .. shades)
	check(parts.Torso.LocalTransparencyModifier == 1, "its body still hidden")
	print(("ragdoll: %d calls to lay one down"):format(spent))
end

-- WITH AN R15 BODY OVER IT: that one falls, whole, with the gear still on it.
do
	local AT = { LowerTorso = { 0, -0.8, 2, 0.4 }, UpperTorso = { 0, 0.2, 2, 1.6 }, Head = { 0, 1.5, 1.2, 1.2 } }
	local FROM = { LowerTorso = "HumanoidRootPart", UpperTorso = "LowerTorso", Head = "UpperTorso" }
	for _, s in ipairs({ { "Left", -1 }, { "Right", 1 } }) do
		local n, x = s[1], s[2]
		AT[n .. "UpperArm"], AT[n .. "LowerArm"], AT[n .. "Hand"] = { 1.5 * x, 0.4, 1, 1.2 }, { 1.5 * x, -0.3, 1, 1 }, { 1.5 * x, -0.85, 1, 0.3 }
		AT[n .. "UpperLeg"], AT[n .. "LowerLeg"], AT[n .. "Foot"] = { 0.5 * x, -1.6, 1, 1.2 }, { 0.5 * x, -2.3, 1, 1.2 }, { 0.5 * x, -2.85, 1, 0.3 }
		FROM[n .. "UpperArm"], FROM[n .. "LowerArm"], FROM[n .. "Hand"] = "UpperTorso", n .. "UpperArm", n .. "LowerArm"
		FROM[n .. "UpperLeg"], FROM[n .. "LowerLeg"], FROM[n .. "Foot"] = "LowerTorso", n .. "UpperLeg", n .. "LowerLeg"
	end
	local function skinned(x, face)
		local m, parts, kit = body(x)
		local rootCF = m.PrimaryPart.CFrame
		for name, p in pairs(parts) do if not (face and name == "Head") then p.Transparency = 1 p:SetAttribute("SkinHid", 0) end end
		m:FindFirstChild("Hat"):FindFirstChild("Handle").Transparency = 1
		local skin = make("Model", "R15Skin", m)
		make("Animator", nil, make("Humanoid", nil, skin))
		local anims = make("Folder", "AvatarAnims", skin)
		make("Animation", "Idle", anims)
		local limbs = { HumanoidRootPart = make("Part", "HumanoidRootPart", skin, { CFrame = rootCF, Size = v3(2, 2, 1), Transparency = 1 }) }
		skin.PrimaryPart = limbs.HumanoidRootPart
		for _, name in ipairs(R15Skin.PARTS) do
			local a = AT[name]
			limbs[name] = make("Part", name, skin, { CFrame = rootCF * CFrame.new(a[1], a[2], 0), Size = v3(a[3], a[4], 1) })
		end
		for _, name in ipairs(R15Skin.PARTS) do
			local a, b = AT[name], AT[FROM[name]] or { 0, 0 }
			make("Motor6D", name .. "Joint", limbs[name], { Part0 = limbs[FROM[name]], Part1 = limbs[name], C0 = CFrame.new(a[1] - b[1], (a[2] - b[2]) / 2, 0), C1 = CFrame.new(0, -(a[2] - b[2]) / 2, 0) })
		end
		make("Weld", "SkinWeld", limbs.HumanoidRootPart, { Part0 = m.PrimaryPart, Part1 = limbs.HumanoidRootPart })
		local hat = make("Accessory", "Hat", skin)
		local handle = make("Part", "Handle", hat, { CFrame = limbs.Head.CFrame * CFrame.new(0, 0.7, 0) })
		make("Weld", "AccessoryWeld", handle, { Part0 = handle, Part1 = limbs.Head })
		return m, parts, kit, limbs, handle
	end
	-- Every part of it hangs together: how many separate pieces.
	local function pieces(r)
		local of = {}
		local function top(p) while of[p] ~= p do p = of[p] end return p end
		local all = {}
		for _, d in ipairs(r:GetDescendants()) do if d:IsA("BasePart") then of[d] = d all[#all + 1] = d end end
		for _, d in ipairs(r:GetDescendants()) do
			local a, b
			if d:IsA("JointInstance") or d.ClassName == "WeldConstraint" then a, b = d.Part0, d.Part1
			elseif d.ClassName == "BallSocketConstraint" or d.ClassName == "HingeConstraint" or d.ClassName == "RigidConstraint" and d.Enabled then a, b = d.Attachment0 and d.Attachment0.Parent, d.Attachment1 and d.Attachment1.Parent end
			if a and b and of[a] and of[b] then of[top(a)] = top(b) end
		end
		local n = 0
		for _, p in ipairs(all) do if of[p] == p then n = n + 1 end end
		return n, #all
	end
	Config.Values.avi_ragdoll_max = nil
	clock = 50
	local m, parts, kit, limbs, hat = skinned(0)
	local rec = Ragdoll.Become(m, { vel = v3(), dir = v3(0, 0, 1), part = "Left Leg", damage = 40 })
	check(rec ~= nil, "an R15 one falls")
	local r = rec.model
	for _, name in ipairs(R15Skin.R6_PARTS) do
		if name ~= "Head" then check(r:FindFirstChild(name) == nil, "no R6 " .. name .. " in it") end
	end
	check(r:FindFirstChild("R15Skin") == nil and r:FindFirstChild("HumanoidRootPart") == nil, "nor the model it came in, nor a root")
	for _, name in ipairs(R15Skin.PARTS) do
		local part = r:FindFirstChild(name)
		check(part and near(part.CFrame, limbs[name].CFrame) and part.Transparency == 0, name .. " where it was drawn")
	end
	check(near(r:FindFirstChild("Hat"):FindFirstChild("Handle").CFrame, hat.CFrame) and count(r, "Accessory") == 1, "one hat, its own")
	check(count(r, "BallSocketConstraint") == 10 and count(r, "HingeConstraint") == 4, "its fourteen joints: " .. count(r, "BallSocketConstraint") .. ", " .. count(r, "HingeConstraint"))
	check(count(r, "Humanoid") == 1 and count(r, "Animator") + count(r, "Motor6D") == 0, "one Humanoid (its clothes), nothing that animates")
	check(rec.torso == r:FindFirstChild("UpperTorso"), "pushed by its chest")
	local n, all = pieces(r)
	check(n == 1, "all of it one body, gear and all: " .. n .. " pieces of " .. all)
	for i = 1, 2 do check(near(r:FindFirstChild("Gear_kit"):GetChildren()[i].CFrame, kit:GetChildren()[i].CFrame), "its pouch " .. i .. " where it was") end
	-- One that loses an arm and its head as it dies.
	r = Ragdoll.Become(skinned(10), { dir = v3(0, 0, 1), part = "Head", damage = 90, gore = { "Right Arm", "Head" } }).model
	check(r:FindFirstChild("RightUpperArm"):GetAttribute("GoreOff") == true, "an arm shot off goes at the shoulder")
	n = pieces(r)
	check(n >= 2 and r:FindFirstChild("Head") == nil, "and its head")
	do
		local own = 0
		for _, d in ipairs(r:GetDescendants()) do
			if d.ClassName == "HingeConstraint" and d.Attachment0.Parent.Name == "RightUpperArm" and d.Attachment1.Parent.Name == "RightLowerArm" then own = own + 1 end
			if d.ClassName == "BallSocketConstraint" then check(d.Attachment1.Parent.Name ~= "RightUpperArm", "its shoulder gone") end
		end
		check(own == 1, "the arm still whole")
	end

	-- What it wears held by a constraint (Roblox's newer way) instead of a weld: on it
	-- still, on the arm shot off too; and a tail's, off, whose weld holds it, not twice.
	m, parts, kit, limbs, hat = skinned(15)
	local function worn(limb, name, on)
		local acc = make("Accessory", name, limb.Parent)
		local h = make("Part", "Handle", acc, { CFrame = limb.CFrame * CFrame.new(0, 0.3, 0.6) })
		local a0, a1 = make("Attachment", name .. "Attachment", limb), make("Attachment", name .. "Attachment", h)
		make("RigidConstraint", "AccessoryRigidConstraint", h, { Attachment0 = a0, Attachment1 = a1, Enabled = on })
		return h
	end
	local cuff = worn(limbs.RightLowerArm, "Cuff", true)
	local tail = worn(limbs.LowerTorso, "Tail", false)
	make("Weld", "TailWeld", tail, { Part0 = tail, Part1 = limbs.LowerTorso })
	r = Ragdoll.Become(m, { dir = v3(0, 0, 1), part = "Left Leg", damage = 40 }).model
	check(near(r:FindFirstChild("Cuff"):FindFirstChild("Handle").CFrame, cuff.CFrame) and near(r:FindFirstChild("Tail"):FindFirstChild("Handle").CFrame, tail.CFrame), "what it wears, where it was")
	check(pieces(r) == 1 and count(r, "RigidConstraint") == 1, "all one body: " .. pieces(r))
	m, parts, kit, limbs = skinned(17)
	cuff = worn(limbs.RightLowerArm, "Cuff", true)
	r = Ragdoll.Become(m, { dir = v3(0, 0, 1), part = "Right Arm", damage = 90, gore = { "Right Arm" } }).model
	check(count(r, "RigidConstraint") == 1 and r:FindFirstChild("Cuff"):FindFirstChild("Handle"):FindFirstChild("AccessoryRigidConstraint").Enabled, "an arm shot off keeps what is on it")

	-- One with a face of its own, gone limp with a gun in its hands.
	m, parts, kit, limbs = skinned(20, true)
	limbs.Head.Transparency = 1
	rec = Ragdoll.Become(m, {}, { limp = true, keepHeld = true })
	r = rec.model
	check(r:FindFirstChild("Holding") and near(r:FindFirstChild("Holding"):FindFirstChild("Handle").CFrame, m:FindFirstChild("Holding"):FindFirstChild("Handle").CFrame), "its gun still in its hand")
	local faces = 0
	for _, d in ipairs(r:GetChildren()) do
		if d:IsA("BasePart") and d:FindFirstChild("face") then
			faces = faces + 1
			check(d.Transparency == 0 and near(d.CFrame, parts.Head.CFrame), "its own face, where it was")
		end
	end
	check(faces == 1, "one face")
	check(pieces(r) == 1, "and all one body: " .. pieces(r))
	Ragdoll.Clear()
	for _, d in ipairs(Ragdoll.Folder():GetChildren()) do d:Destroy() end      -- (what flew off)
end

-- SEVERAL AT ONCE: the first now, the rest a frame each, in order; your own at once.
do
	clock = 100
	Ragdoll.Update(0.016)
	local down, all = {}, {}
	for i = 1, 5 do
		all[i] = body(i * 5)
		Ragdoll.Soon(all[i], {}, function(rec) table.insert(down, rec and i or -i) end, i == 5)
	end
	check(#down == 2 and down[1] == 1 and down[2] == 5, "one, and yours")
	all[3].Parent:Destroy()        -- (gone before its turn)
	for i = 1, 3 do
		Ragdoll.Update(0.016)
		check(#down == 2 + i, "one more a frame: " .. #down)
	end
	check(down[3] == 2 and down[4] == -3 and down[5] == 4, "in order; none for one that has gone")
	Ragdoll.Update(0.016)
	Ragdoll.Soon(body(50), {}, function() table.insert(down, 6) end)
	Ragdoll.Soon(body(55), {}, function() table.insert(down, 7) end)
	check(#down == 6, "at once again after")
	Ragdoll.Clear()
	check(#down == 7 and #Ragdoll.Folder():GetChildren() == 0, "a clean map: none left, nor any still to come")
end

-- TOO MANY: the oldest goes.
do
	Config.Values.avi_ragdoll_max = 3
	clock = 200
	local all = {}
	for i = 1, 5 do all[i] = body(i * 5) Ragdoll.Become(all[i], {}) end
	clock = 201.5
	Ragdoll.Update(0.016)
	clock = 203
	Ragdoll.Update(0.016)
	check(not Ragdoll.Of(all[1]) and not Ragdoll.Of(all[2]) and Ragdoll.Of(all[3]) and Ragdoll.Of(all[5]), "three at most")
end

-- ---- another body's animations ----
do
	local Lazy = load("LazyTracks")
	local loaded, heard = {}, {}
	local set = Lazy.New({ Idle = { id = 1 }, Fire = { id = 2 }, Broken = { id = 3 } }, function(name)
		table.insert(loaded, name)
		return name ~= "Broken" and { name = name } or nil
	end, function(name, track) heard[name] = track end)
	check(next(set) == nil and #loaded == 0, "none loaded for being there")
	check(rawget(set, "Fire") == nil and set.Nothing == nil and #loaded == 0, "nor for being asked about")
	local fire = set.Fire
	check(fire and set.Fire == fire and #loaded == 1 and heard.Fire == fire, "loaded once, when it plays")
	check(set.Broken == nil and set.Broken == nil and #loaded == 2, "one that will not load asked for once")
	local n = 0
	for name in pairs(set) do n = n + 1 check(name == "Fire", "only what there is") end
	check(n == 1, "gone over")
	Lazy.Warm({ "a", "b", "a" })
	Lazy.Warm({ "b", "c" })
	check(table.concat(asked, " ") == "a b c", "each fetched ahead once: " .. table.concat(asked, " "))
end

-- ---- one that comes back: copied from how it stood, dressed (NPCServer) ----
do
	local f = assert(io.open(root .. "/src/ServerScriptService/Glacier1/NPCServer.server.luau"))
	local s = f:read("*a")
	f:close()
	local a = assert(s:find("function API.Pattern", 1, true))
	local b = select(2, s:find("\nend\n", a, true))
	function I:GetAttributes() local t = {} for k, v in pairs(self.attrs) do t[k] = v end return t end
	local tags = {}
	CollectionService = { GetTags = function(_, o) return tags[o] and { tags[o] } or {} end, RemoveTag = function(_, o) tags[o] = nil end }
	API = {}
	assert(loadstring(s:sub(a, b)))()
	local m, _, kit = body(0)
	kit:SetAttribute("BodyGear", "chest")
	m:SetAttribute("Health", 100)
	local born = m:GetAttributes()
	m:SetAttribute("Health", 40)
	m:SetAttribute("BotPlayer", true)
	local made = API.Pattern(m, born)
	check(made and made ~= m and made:FindFirstChild("Hat") and made:FindFirstChild("Torso"), "its body and what it wears")
	check(not made:FindFirstChild("Holding") and not made:FindFirstChild("Gear_kit") and not made:FindFirstChild("Right Arm"):FindFirstChild("WeaponGrip"), "not its gun or its kit")
	check(made:GetAttribute("Health") and made:GetAttribute("BotPlayer") == nil, "nor what was said of that life")
	check(m:FindFirstChild("Holding") and m:FindFirstChild("Gear_kit") and m:GetAttribute("BotPlayer"), "itself left as it is")
end

print(("ragdoll: %d checks, %d failed"):format(checks, fails))
os.exit(fails == 0 and 0 or 1)
