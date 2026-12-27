-- tools/test_weapongear.lua: whose lasers are drawn (Player/WeaponGear), outside
-- Roblox, on stand-ins. Run by tools/check_place.py; prints FAIL: lines.
--
--   lua5.1 tools/test_weapongear.lua <repo root>

local root = arg[1] or "."
local fails = 0
local function check(cond, what) if not cond then fails = fails + 1 print("FAIL: " .. what) end end

math.clamp = function(v, a, b) return math.max(a, math.min(b, v)) end
table.clone = function(t) local o = {} for k, v in pairs(t) do o[k] = v end return o end
local V = {}
V.__index = function(v, k) if k == "Magnitude" then return math.sqrt(v.X ^ 2 + v.Y ^ 2 + v.Z ^ 2) end end
V.__add = function(a, b) return Vector3.new(a.X + b.X, a.Y + b.Y, a.Z + b.Z) end
V.__sub = function(a, b) return Vector3.new(a.X - b.X, a.Y - b.Y, a.Z - b.Z) end
V.__mul = function(a, k) return Vector3.new(a.X * k, a.Y * k, a.Z * k) end
Vector3 = { new = function(x, y, z) return setmetatable({ X = x or 0, Y = y or 0, Z = z or 0 }, V) end }
Vector3.zero = Vector3.new()
Color3 = { fromRGB = function() return {} end, new = function() return {} end }
ColorSequence, NumberSequence, NumberSequenceKeypoint = Color3, Color3, Color3
RaycastParams = { new = function() return {} end }
local any = setmetatable({}, { __index = function(_, k) return k end })
Enum = setmetatable({}, { __index = function() return any end })
local clock = 10
os.clock = function() return clock end

local IS = { Part = "BasePart", MeshPart = "BasePart" }
local M, I = {}, {}
local function make(class, name, parent, props)
	local o = setmetatable({}, I)
	rawset(o, "p", { ClassName = class, Name = name or class, LocalTransparencyModifier = 0 })
	rawset(o, "kids", {})
	rawset(o, "attrs", {})
	for k, v in pairs(props or {}) do o.p[k] = v end
	if parent then o.Parent = parent end
	return o
end
I.__index = function(o, k) return M[k] or o.p[k] end
I.__newindex = function(o, k, v)
	if k == "Parent" then
		local was = o.p.Parent
		if was then for i, x in ipairs(was.kids) do if x == o then table.remove(was.kids, i) break end end end
		if v then table.insert(v.kids, o) end
	end
	o.p[k] = v
end
function M:IsA(c) return self.p.ClassName == c or IS[self.p.ClassName] == c end
function M:GetChildren() local l = {} for i, k in ipairs(self.kids) do l[i] = k end return l end
function M:FindFirstChild(n, deep)
	for _, k in ipairs(self.kids) do if k.Name == n then return k end end
	if deep then for _, k in ipairs(self.kids) do local x = k:FindFirstChild(n, true) if x then return x end end end
end
function M:FindFirstChildWhichIsA(c, deep)
	for _, k in ipairs(self.kids) do
		if k:IsA(c) then return k end
		local x = deep and k:FindFirstChildWhichIsA(c, true)
		if x then return x end
	end
end
function M:GetAttribute(k) return self.attrs[k] end
function M:SetAttribute(k, v) self.attrs[k] = v end
function M:Destroy() self.Parent = nil for _, k in ipairs(self:GetChildren()) do k:Destroy() end end
Instance = { new = function(c, parent) return make(c, c, parent) end }

local world = make("Workspace", "Workspace")
world.p.Terrain = make("Terrain", "Terrain", world)
world.p.CurrentCamera = make("Camera", "Camera", world, { CFrame = { Position = Vector3.zero } })
M.Raycast = function() return { Position = Vector3.new(0, 0, -50) } end
local npcs = make("Folder", "NPCs", world)
local me, them = make("Player", "Me", nil, { UserId = 1 }), make("Player", "Them", nil, { UserId = 2 })

local GUN = { fireRate = 600, laser = { color = { 255, 40, 40 } } }
local function gun(parent, name)
	local g = make("Model", name, parent)
	g:SetAttribute("IsEquippedWeapon", true)
	g:SetAttribute("WeaponClass", "gun")
	local handle = make("Part", "Handle", g)
	make("Attachment", "GunsmithEmitter", handle, { WorldCFrame = { Position = Vector3.zero, LookVector = Vector3.new(0, 0, -1) } })
	return g, handle
end
local State = { currentWeaponStats = GUN }
local Config = {}
local stubs = {
	Config = Config, State = State, CamoMotion = { Update = function() end },
	ItemRegistry = { Stats = function(c) return c == "gun" and GUN or nil end, HandleOf = assert(loadfile(root .. "/src/ReplicatedStorage/GlacierModules/HandlePart.luau"))().Of },
	Gunsmith = { EMITTER = "GunsmithEmitter", Colour = function(_, other) return other end },
}
local function finder() return setmetatable({ WaitForChild = function(_, n) return n end }, { __index = function(_, k) return k end }) end
local services = {
	Workspace = world, ReplicatedStorage = { WaitForChild = finder },
	Players = { LocalPlayer = me, GetPlayers = function() return { me, them } end },
}
game = { GetService = function(_, n) return services[n] end }
script = { Parent = finder() }
require = function(n) return assert(stubs[n], "no stand-in for " .. tostring(n)) end
local Gear = assert(loadfile(root .. "/src/ServerScriptService/Glacier1/Player/WeaponGear.luau"))()

local function run(sec) for _ = 1, math.ceil(sec * 60) do clock = clock + 1 / 60 Gear.Update(1 / 60) end end
-- (Its end in the ground and its dot.)
local function lasers()
	local gear, dots, beams = world:FindFirstChild("GlacierGunGear"), 0, 0
	for _, d in ipairs(gear and gear:GetChildren() or {}) do if d.Name == "LaserDot" then dots = dots + 1 end end
	for _, d in ipairs(world.Terrain:GetChildren()) do if d.Name == "LaserEnd" then beams = beams + 1 end end
	check(dots == beams, "a dot to each beam")
	return beams
end

local vm = make("Model", "Viewmodel", world.CurrentCamera)
gun(vm, "LocalWeapon")
State.viewmodel = vm
local body = make("Model", "2RawBody", world)
local puppet = make("Model", "Puppet", body)
local _, theirs = gun(puppet, "Holding")
local bot = make("Model", "Bot", npcs)
local _, bots = gun(bot, "Holding")
run(1)
check(lasers() == 3, "yours, theirs and a bot's (" .. lasers() .. ")")

-- Dead: the body stands there still, hidden or not, its gun in its hands.
bot:SetAttribute("Dead", true)
run(1 / 60)
check(lasers() == 2, "a bot killed: its laser out at once (" .. lasers() .. ")")
run(2)
check(lasers() == 2, "and it stays out")
puppet:SetAttribute("Dead", true)
run(2)
check(lasers() == 1, "a player killed: theirs too")
puppet:SetAttribute("Dead", false)
run(1)
check(lasers() == 2, "back when they are")
-- Hidden without being dead (knocked down, lying as a ragdoll).
theirs.p.LocalTransparencyModifier = 1
run(1 / 60)
check(lasers() == 1, "a body out of sight: no laser from it")
theirs.p.LocalTransparencyModifier = 0
run(1)
check(lasers() == 2, "back in sight")
-- You die: your hands and their gun are gone.
State.viewmodel = nil
vm:Destroy()
run(1 / 60)
check(lasers() == 1, "yours goes with your hands")
body:Destroy()
run(1 / 60)
check(lasers() == 0, "and theirs with their body")
bot:Destroy()
Config.cl_lasers_others = false
bot = make("Model", "Bot", npcs)
gun(bot, "Holding")
run(1)
check(lasers() == 0, "cl_lasers_others 0: only yours")

print(fails == 0 and "weapon gear: ok" or (fails .. " failed"))
os.exit(fails == 0 and 0 or 1)
