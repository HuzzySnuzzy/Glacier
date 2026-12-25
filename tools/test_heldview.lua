-- tools/test_heldview.lua: the Weapons tab's live picture (plugin/HeldView,
-- WeaponPreview, ScenePreview) outside Studio, on stand-ins for the Roblox
-- objects they use: that a nudge of an offset is seen in the corner of the
-- 3D view, as it is made, and where the game would put it. Run by
-- tools/check_place.py; prints FAIL: lines.
--
--   lua5.1 tools/test_heldview.lua <repo root>

local root = arg[1] or "."
local fails, checks = 0, 0
local function check(ok, what)
	checks = checks + 1
	if not ok then fails = fails + 1 print("FAIL: " .. what) end
end

-- ---- numbers ----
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
typeof = function(x)
	local m = getmetatable(x)
	return m == V and "Vector3" or m == C and "CFrame" or type(x) == "table" and x.ClassName and "Instance" or type(x)
end

-- ---- objects ----
local function signal()
	local s = { fns = {} }
	function s:Connect(f)
		table.insert(s.fns, f)
		return { Disconnect = function() local i = table.find(s.fns, f) if i then table.remove(s.fns, i) end end }
	end
	function s:Fire(...) for _, f in ipairs({ unpack(s.fns) }) do f(...) end end
	return s
end
local IS = { BasePart = { Part = true, UnionOperation = true }, PVInstance = { Part = true, Model = true },
	JointInstance = { Motor6D = true, Weld = true } }
local SIGNALS = { InputBegan = true, InputChanged = true, InputEnded = true, MouseLeave = true, MouseButton1Click = true, Destroying = true }
local I = {}
local make
local meta = {
	__index = function(o, k)
		if I[k] then return I[k] end
		if SIGNALS[k] then o._p[k] = o._p[k] or signal() end
		return o._p[k]
	end,
	__newindex = function(o, k, v)
		if k == "Parent" then
			local was = o._p.Parent
			if was then table.remove(was._kids, table.find(was._kids, o)) end
			if v then table.insert(v._kids, o) end
		end
		o._p[k] = v
	end,
}
function make(class, name, parent)
	local o = setmetatable({ _p = { ClassName = class, Name = name or class }, _kids = {} }, meta)
	if class == "Part" then
		o.CFrame, o.Size, o.Transparency = CFrame.new(), v3(1, 1, 1), 0
	elseif class:find("^Text") or class == "Frame" or class == "ViewportFrame" then
		o.Visible = true
	end
	if parent then o.Parent = parent end
	return o
end
Instance = { new = function(class) return make(class) end }
function I:IsA(c) return self.ClassName == c or (IS[c] and IS[c][self.ClassName]) or false end
function I:GetChildren() return { unpack(self._kids) } end
function I:GetDescendants()
	local out = {}
	local function walk(o) for _, k in ipairs(o._kids) do table.insert(out, k) walk(k) end end
	walk(self)
	return out
end
function I:FindFirstChild(n, deep)
	for _, k in ipairs(deep and self:GetDescendants() or self._kids) do if k.Name == n then return k end end
end
function I:FindFirstChildWhichIsA(c, deep)
	for _, k in ipairs(deep and self:GetDescendants() or self._kids) do if k:IsA(c) then return k end end
end
function I:FindFirstAncestorOfClass(c) local n = self.Parent while n do if n.ClassName == c then return n end n = n.Parent end end
function I:IsDescendantOf(a) local n = self.Parent while n do if n == a then return true end n = n.Parent end return false end
function I:Destroy()
	for _, k in ipairs(self:GetChildren()) do k:Destroy() end
	if self._p.Destroying then self._p.Destroying:Fire() end
	self.Parent = nil
end
function I:ClearAllChildren() for _, k in ipairs(self:GetChildren()) do k:Destroy() end end
function I:GetAttribute() return nil end
function I:Clone()
	local map = {}
	local function copy(o, parent)
		local c = make(o.ClassName, o.Name)
		map[o] = c
		for k, v in pairs(o._p) do if k ~= "Parent" and not SIGNALS[k] then c._p[k] = v end end
		for _, k in ipairs(o._kids) do copy(k, c) end
		if parent then c.Parent = parent end
		return c
	end
	local out = copy(self)
	for _, c in pairs(map) do for k, v in pairs(c._p) do if map[v] and k ~= "Parent" then c._p[k] = map[v] end end end
	return out
end
function I:GetPivot()
	if self.ClassName == "Part" then return self.CFrame end
	local p = self.PrimaryPart or self:FindFirstChildWhichIsA("BasePart", true)
	return p and p.CFrame or CFrame.new()
end
function I:PivotTo(at)
	local from = self:GetPivot():Inverse()
	local all = self:GetDescendants()
	table.insert(all, self)
	for _, d in ipairs(all) do if d.ClassName == "Part" then d.CFrame = at * (from * d.CFrame) end end
end
function I:GetBoundingBox() return self:GetPivot(), v3(1, 1, 4) end

Enum = setmetatable({}, { __index = function(t, k)
	local e = setmetatable({}, { __index = function(q, n) q[n] = { Name = n } return q[n] end })
	rawset(t, k, e)
	return e
end })
Color3 = { fromRGB = function(r, g, b) return { r, g, b } end, new = function(r, g, b) return { r, g, b } end }
UDim = { new = function(s, o) return { Scale = s, Offset = o } end }
UDim2 = { new = function(a, b, c, d) return { X = UDim.new(a, b), Y = UDim.new(c, d) } end,
	fromOffset = function(x, y) return UDim2.new(0, x, 0, y) end, fromScale = function(x, y) return UDim2.new(x, 0, y, 0) end }
task = { spawn = function(f, ...) f(...) end }
local beat = signal()
local core, storage = make("Folder", "CoreGui"), make("Folder", "ReplicatedStorage")
local services = { RunService = { Heartbeat = beat }, CoreGui = core, ReplicatedStorage = storage }
game = { GetService = function(_, n) return services[n] end }
workspace = { CurrentCamera = { ViewportSize = Vector2.new(1400, 800) } }

-- The engine's own Config, as it is written.
local function read(p) local f = assert(io.open(p)) local t = f:read("*a") f:close() return t end
local config = make("ModuleScript", "Config", make("Folder", "GlacierModules", storage))
config.Source = read(root .. "/src/ReplicatedStorage/GlacierModules/Config.luau")

-- The plugin's modules.
local loaded = {}
script = { Parent = setmetatable({}, { __index = function(_, name) return { module = name } end }) }
local realRequire = require
function require(m)
	if type(m) ~= "table" then return realRequire(m) end
	if loaded[m.module] == nil then loaded[m.module] = dofile(root .. "/plugin/" .. m.module .. ".luau") end
	return loaded[m.module]
end
local ScenePreview = require(script.Parent.ScenePreview)
local HeldView = require(script.Parent.HeldView)

-- ---- a gun ----
local gun = make("Model", "Gun")
local handle = make("Part", "Handle", gun)
handle.Size = v3(0.4, 0.5, 4)
gun.PrimaryPart = handle
local stats = { fireRate = 600, slot = "primary", grip = CFrame.new(0, 0, 1) }

local function near(a, b) return (a - b).Magnitude < 1e-6 end
local function corner() return core:FindFirstChild("GlacierScenePreview") end
local function stage() return corner() and corner():FindFirstChild("Stage", true) end
-- The gun as the held view shows it: in the viewmodel's hand, or the body's.
local function shown()
	for _, d in ipairs(stage():GetDescendants()) do
		if d.Name == "Handle" and d.Transparency < 0.5 then return d.CFrame end
	end
end
local function eye()
	local cam = stage():FindFirstChildWhichIsA("Camera", true)
	return cam.CFrame, cam.FieldOfView
end

ScenePreview.Show("weapons", gun, "weapon", { sway = 0.8 })
check(corner() and not stage(), "a gun picked: by itself in the corner")

local picked = nil
local now = { view = "eyes", anim = "Idle", title = "Gun", offsets = { vm = CFrame.new() }, onView = function(v) picked = v end }
HeldView.Show("weapons", stats, gun, now)
check(HeldView.On() and stage() ~= nil, "held: the corner's picture is the weapon held")
local holder = stage().Parent
check(holder.Size.X.Offset > 500 and holder.Size.Y.Offset > 300, "and big enough to see it by")
local picture = stage():FindFirstChildWhichIsA("ViewportFrame", true)
check(picture ~= nil and holder:FindFirstChildWhichIsA("ViewportFrame").Visible == false, "in place of the turning one")

-- Where the game puts it: the eye, then the engine's own viewmodel offsets.
local at, fov = eye()
check(fov == tonumber(config.Source:match('Define%("fov", (%d+)')), "as wide as the game looks: " .. tostring(fov))
local defaults = require(script.Parent.WeaponPreview).Defaults()
for _, k in ipairs({ "viewmodel_offset_x", "viewmodel_offset_y", "viewmodel_offset_z" }) do
	check(defaults[k] == tonumber(config.Source:match('Define%("' .. k .. '", (%-?[%d%.]+)')), k .. " is the engine's: " .. tostring(defaults[k]))
end

-- A nudge moves it, at once, by just that much in front of the eye.
local before = shown()
check(before ~= nil, "the gun is in the picture")
HeldView.Push({ vm = CFrame.new(0.05, 0, 0) })
check(near(shown().Position, before.Position + v3(0.05, 0, 0)), "nudged right, it is seen further right")
HeldView.Push({ vm = CFrame.new(0.05, 0.1, -0.5) })
check(near(shown().Position, before.Position + v3(0.05, 0.1, -0.5)), "up and away too")
local same = stage()

-- The other offsets are seen on the body: the view goes there.
check(HeldView.For("vm", "eyes") == "eyes" and HeldView.For("vm", "side") == "side", "the first person offset: from the eyes, or beside you")
check(HeldView.For("vm", "body") == "eyes" and HeldView.For("vm", "holster") == "eyes", "and back to the eyes from the body")
check(HeldView.For("both", "eyes") == "body" and HeldView.For("left", "side") == "body" and HeldView.For("right", "body") == "body", "the arms' offsets: on the body")
check(HeldView.For("holster", "body") == "holster", "the holster's: on its back")
HeldView.Look("body")
before = shown()
HeldView.Push({ both = CFrame.new(0, 0.2, 0) })
check(near(shown().Position, before.Position + v3(0, 0.2, 0)), "both arms nudged up: the gun on the body goes up with them")
HeldView.Push({ left = CFrame.new(0, 0.2, 0) })
check(near(shown().Position, before.Position + v3(0, 0.2, 0)), "the left arm alone leaves the gun where it is")
HeldView.Look("holster")
before = shown()
HeldView.Push({ holster = CFrame.new(0.1, 0, 0) })
check(before and (shown().Position - before.Position).Magnitude > 0.09, "the holster offset moves it on the back")

-- The panel drawn again (a step picked, a save): the same picture, kept.
now.view, now.offsets = "holster", { holster = CFrame.new() }
HeldView.Show("weapons", stats, gun, now)
check(stage() == same, "the panel redrawn keeps the picture up")
check(near(shown().Position, before.Position), "with the offsets as they are now")

-- Its own buttons.
for _, d in ipairs(stage():GetDescendants()) do
	if d.ClassName == "TextButton" and d.Name == "gun" then d.MouseButton1Click:Fire() end
end
check(picked == "gun", "Gun only is a button on it")
ScenePreview.Show("weapons", gun, "weapon", { sway = 0.8 })
check(not HeldView.On() and not stage(), "the gun by itself again: the held picture is gone")
check(holder.Size.X.Offset == 300 and holder:FindFirstChildWhichIsA("ViewportFrame").Visible, "and the corner as it was")
HeldView.Push({ vm = CFrame.new() })
HeldView.Look("eyes")
HeldView.Show("weapons", stats, gun, now)
check(HeldView.On(), "and back")
ScenePreview.Hide("props")
check(HeldView.On(), "another tab hiding its own leaves it")
ScenePreview.Hide("weapons")
check(not HeldView.On() and corner() == nil and #beat.fns == 0, "the tab left: nothing up, nothing running")

print(("held view: %d checks, %d failures"):format(checks, fails))
