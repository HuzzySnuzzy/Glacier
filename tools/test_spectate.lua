-- tools/test_spectate.lua: what the dead see (Player/Spectate, the real
-- module), outside Roblox: the eyes of whoever got you, player or bot, where a
-- mode asks for it; otherwise your own side. Run by tools/check_place.py;
-- prints FAIL: lines.
--
--   lua5.1 tools/test_spectate.lua <repo root>

local root = arg[1] or "."
local bad, n = 0, 0
local function check(ok, what) n = n + 1 if not ok then bad = bad + 1 print("FAIL: " .. what) end end
math.clamp = math.clamp or function(v, a, b) return math.max(a, math.min(b, v)) end
table.clear = table.clear or function(t) for k in pairs(t) do t[k] = nil end end

-- Vectors, and a CFrame of a place, a turn and a tilt: all the camera has.
local V = {}
Vector3 = { new = function(x, y, z) return setmetatable({ X = x or 0, Y = y or 0, Z = z or 0 }, V) end }
V.__index = function(v, k)
	if k == "Magnitude" then return math.sqrt(v.X ^ 2 + v.Y ^ 2 + v.Z ^ 2) end
	if k == "Unit" then return v * (1 / v.Magnitude) end
	if k == "Lerp" then return function(a, b, t) return a + (b - a) * t end end
end
V.__add = function(a, b) return Vector3.new(a.X + b.X, a.Y + b.Y, a.Z + b.Z) end
V.__sub = function(a, b) return Vector3.new(a.X - b.X, a.Y - b.Y, a.Z - b.Z) end
V.__mul = function(a, k) return Vector3.new(a.X * k, a.Y * k, a.Z * k) end
V.__unm = function(a) return a * -1 end
Vector3.zero, Vector3.yAxis = Vector3.new(), Vector3.new(0, 1, 0)
Vector2 = { new = function(x, y) return { X = x, Y = y } end }
local C = {}
local function frame(at, yaw, pitch) return setmetatable({ Position = at, yaw = yaw or 0, pitch = pitch or 0 }, C) end
C.__index = function(c, k)
	if k == "LookVector" then return Vector3.new(-math.sin(c.yaw) * math.cos(c.pitch), math.sin(c.pitch), -math.cos(c.yaw) * math.cos(c.pitch)) end
	if k == "RightVector" then return Vector3.new(math.cos(c.yaw), 0, -math.sin(c.yaw)) end
	if k == "ToEulerAnglesYXZ" then return function() return c.pitch, c.yaw, 0 end end
	if k == "Lerp" then return function(a, b, t) return frame(a.Position:Lerp(b.Position, t), a.yaw + (b.yaw - a.yaw) * t, a.pitch + (b.pitch - a.pitch) * t) end end
end
C.__mul = function(a, b) return frame(a.Position + b.Position, a.yaw + b.yaw, a.pitch + b.pitch) end
CFrame = { new = function(p) return frame(p) end, fromEulerAnglesYXZ = function(x, y) return frame(Vector3.new(), y, x) end,
	lookAt = function(p, at) local d = (at - p).Unit return frame(p, math.atan2(-d.X, -d.Z), math.asin(d.Y)) end }
UDim2 = { new = function() return {} end }
Color3 = { fromRGB = function() return {} end }
Enum = setmetatable({}, { __index = function() return setmetatable({}, { __index = function(_, k) return k end }) end })
RaycastParams = { new = function() return {} end }
local function signal() local s = { fns = {} } function s:Connect(f) table.insert(self.fns, f) end function s:Fire(...) for _, f in ipairs(self.fns) do f(...) end end return s end

local clock = 100
os.clock = function() return clock end
local function inst(class, name, kids, props)
	local o = { ClassName = class, Name = name, attrs = {}, kids = kids or {}, Parent = true }
	for _, k in ipairs(o.kids) do k.Parent = o end
	for k, v in pairs(props or {}) do o[k] = v end
	function o:IsA(c) return self.ClassName == c or (c == "BasePart" and self.ClassName == "Part") end
	function o:FindFirstChild(k) for _, c in ipairs(self.kids) do if c.Name == k then return c end end end
	function o:WaitForChild(k) return self:FindFirstChild(k) or k end
	function o:GetChildren() local l = {} for i, c in ipairs(self.kids) do l[i] = c end return l end
	function o:GetDescendants() local l = {} for _, c in ipairs(self.kids) do l[#l + 1] = c for _, d in ipairs(c:GetDescendants()) do l[#l + 1] = d end end return l end
	function o:FindFirstAncestorOfClass(c) local p = self.Parent while type(p) == "table" do if p.ClassName == c then return p end p = p.Parent end end
	function o:GetAttribute(k) return self.attrs[k] end
	return o
end
typeof = function(v) return type(v) == "table" and v.ClassName and "Instance" or type(v) end
Instance = { new = function(class) return inst(class, class) end }

local npcs = inst("Folder", "NPCs")
workspace = inst("Workspace", "workspace", { npcs })
workspace.CurrentCamera = { CFrame = frame(Vector3.new(0, 5, 0)), FieldOfView = 80, ViewportSize = { X = 900, Y = 500 } }
function workspace:Raycast() end
local cam = workspace.CurrentCamera

local list, teams = {}, { CT = { Name = "CT" }, T = { Name = "T" } }
local function player(name, id, side) local p = inst("Player", name, nil, { DisplayName = name, UserId = id, Team = teams[side] }) table.insert(list, p) return p end
local me = player("Me", 1, "CT")
me.kids[1] = inst("PlayerGui", "PlayerGui")
local Players = { LocalPlayer = me, PlayerAdded = signal(), PlayerRemoving = signal(), GetPlayers = function() return list end }
function Players:GetPlayerByUserId(id) for _, p in ipairs(list) do if p.UserId == id then return p end end end
local keys = signal()
local Mouse = { InputBegan = keys, InputChanged = signal(), GetMouseDelta = function() return { X = 0, Y = 0 } end, IsKeyDown = function() return false end, GetLastInputType = function() return "Keyboard" end }
local Config = { spec_everyone = false, spec_allowFreecam = false, spec_freeze_time = 1.5, spec_forcemode = 0, spec_mode = 0, avi_spectate_body = false, spec_hud = true,
	spec_fov = 0, fov = 80, spec_lerp = 0, spec_cycleOnTargetLost = true, spec_firstPersonHeight = 0.8, spec_freecamSpeed = 30, cl_deathcam = true, Set = function() end }
local State = { playerBody = {} }

local mods = { Config = Config, State = State, LocalHide = { IsEffect = function() return false end, Set = function() end }, Gamepad = { UsingPad = function() return false end },
	SlowMotionFX = { Push = function() return 0 end }, Emblems = { Name = function(name) return name end, MarkOf = function() end } }
mods.UpsideDown = { OnItsHead = function() return false end, Up = function(n) return Vector3.new(0, n, 0) end, Turn = function(v) return v end }
mods.TouchHud = { Using = function() return false end }
mods.R15Skin = assert(loadfile(root .. "/src/ReplicatedStorage/GlacierModules/R15Skin.luau"))()
mods.Press = { Owned = function() return false end, Used = function() return false end }
mods.ButtonIcons = assert(loadfile(root .. "/src/ReplicatedStorage/GlacierModules/ButtonIcons.luau"))()
mods.ButtonIcons.SHEET = 0
local folder = { WaitForChild = function(_, k) return k end }
game = { GetService = function(_, k) return k == "Players" and Players or k == "UserInputService" and Mouse or folder end }
folder.WaitForChild = function(_, k) return k == "GlacierModules" and { WaitForChild = function(_, m) return m end } or k end
script = { Parent = setmetatable({ WaitForChild = function(_, k) return k end }, { __index = function(_, k) return k end }) }
require = function(k) return assert(mods[k], "no stand-in for " .. tostring(k)) end

-- (Luau's += and the like, as Lua 5.1 writes them.)
local f = assert(io.open(root .. "/src/ServerScriptService/Glacier1/Player/Spectate.luau"))
local out = {}
for line in f:lines() do
	local before, what, op, rest = line:match("^(.-)([%a_][%w_%.]*) ([%+%-%*])= (.+)$")
	if before and not before:find("%-%-") then
		local tail = rest:match("%s+end%s*$") and " end" or ""
		rest = rest:gsub("%s+%-%-.*$", ""):gsub("%s+end%s*$", "")
		line = before .. what .. " = " .. what .. " " .. op .. " (" .. rest .. ")" .. tail
	end
	out[#out + 1] = line
end
f:close()
local Spectate = assert(loadstring(table.concat(out, "\n"), "@Spectate"))()
local tilt = {}
Spectate.PitchOfNPC = function(puppet) return tilt[puppet] or 0 end
Spectate.Init()


--=====================================================================
-- PEOPLE
--=====================================================================
local function rig(x, z, yaw)
	local root = inst("Part", "HumanoidRootPart", nil, { CFrame = frame(Vector3.new(x, 3, z), yaw), Position = Vector3.new(x, 3, z) })
	local parts = { root, inst("Part", "Head", nil, { Position = Vector3.new(x, 4.5, z) }), inst("Part", "Torso", nil, {}), inst("Part", "Right Arm", nil, {}) }
	return inst("Model", "Puppet", parts, { PrimaryPart = root })
end
local function body(p, x, z, yaw)   -- a new one, alive
	for i, b in ipairs(workspace.kids) do if b.Name == p.UserId .. "RawBody" then table.remove(workspace.kids, i) break end end
	p.puppet = rig(x, z, yaw)
	p.puppet.attrs.Health = 100
	local raw = inst("Part", p.UserId .. "RawBody", { p.puppet })
	raw.Parent = workspace
	table.insert(workspace.kids, raw)
	return p.puppet
end
local function bot(name, id, side, x, z, yaw)
	local puppet = rig(x, z, yaw)
	for k, v in pairs({ Health = 100, Spectatable = true, SpectateName = name, SpectateId = id, NPCTeam = side }) do puppet.attrs[k] = v end
	local b = inst("Model", name, { puppet })
	b.Parent = npcs
	table.insert(npcs.kids, b)
	return b, puppet
end
local function fall(puppet) puppet.attrs.Health, puppet.attrs.Dead = 0, true end
local function run(sec) for _ = 1, math.floor(sec * 60 + 0.5) do clock = clock + 1 / 60 Spectate.Update(1 / 60) end end
local function at(x, z) local p = cam.CFrame.Position return math.abs(p.X - x) < 0.01 and math.abs(p.Z - z) < 0.01 and math.abs(p.Y - 4.5) < 0.01 end
local function press(kind) keys:Fire({ UserInputType = kind, KeyCode = "Unknown", Position = Vector2.new(800, 200) }, false) end
local function up() State.playerBody, me.attrs.SpectateOnly = {}, nil run(0.1) end
local function die(only) cam.CFrame = frame(Vector3.new(0, 5, 0)) State.playerBody, me.attrs.SpectateOnly = nil, only run(0.05) Spectate.SetDeathFocus(function() return Vector3.new(0, 1, 0) end) end

--=====================================================================
-- WHOEVER GOT YOU
--=====================================================================
local foe = player("Voss", 7, "T")
local mate = player("Kestrel", 3, "CT")
body(foe, 40, -40, math.rad(90))
body(mate, -40, 40, 0)
Spectate.NoteRemote(foe, { LOOK_PITCH = -20 })

die(7)
run(0.7)
check(Spectate.target == nil and not at(40, -40), "the first second: your own body falling")
run(0.5)
check(Spectate.target == foe and at(40, -40), "then the eyes of whoever got you, on the other side though they are")
check(math.abs(cam.CFrame.yaw - math.rad(90)) < 1e-6 and math.abs(math.deg(cam.CFrame.pitch) + 20) < 1e-6, "looking where they look")
check(foe.puppet:FindFirstChild("Torso").LocalTransparencyModifier == 1 and foe.puppet:FindFirstChild("Right Arm").LocalTransparencyModifier == nil, "their arms and gun, not the inside of their head")
-- What is worn on their arms: with empty hands, as they see it themselves; and not the hat.
do
	local function wear(name, limb)
		local handle = inst("Part", "Handle", nil, { CFrame = CFrame.new(Vector3.new()) })
		local weld = inst("Weld", "AccessoryWeld", nil, { Part0 = handle, Part1 = foe.puppet:FindFirstChild(limb), C0 = { Inverse = function() end }, C1 = setmetatable({}, { __mul = function() return true end }) })
		weld.IsA = function(_, c) return c == "JointInstance" end
		weld.Parent = handle table.insert(handle.kids, weld)
		local acc = inst("Accessory", name, { handle })
		acc.Parent = foe.puppet table.insert(foe.puppet.kids, acc)
		return handle
	end
	local cup, hat = wear("Cup", "Right Arm"), wear("Hat", "Head")
	run(1)
	check(cup.LocalTransparencyModifier ~= 1 and hat.LocalTransparencyModifier == 1, "the cup in their hand, not their hat")
	local gun = inst("Model", "Holding") gun.Parent = foe.puppet table.insert(foe.puppet.kids, gun)
	run(0.1)
	check(cup.LocalTransparencyModifier == 1 and hat.LocalTransparencyModifier == 1, "a gun drawn: the gun alone")
	table.remove(foe.puppet.kids)
	run(0.1)
	check(cup.LocalTransparencyModifier == 0 and hat.LocalTransparencyModifier == 1, "and put away again")
end
press("MouseButton1") press("MouseButton2") press("Touch") run(0.1)
check(Spectate.target == foe, "nobody else, whatever is pressed")
fall(foe.puppet) run(1)
check(Spectate.target == nil and at(40, -40), "they die: the view stays where it was")
check(foe.puppet:FindFirstChild("Torso").LocalTransparencyModifier == 0, "and their body can be seen again")
body(foe, 60, -60, 0) run(0.5)
check(Spectate.target == foe and at(60, -60), "up again before you are: back to them")
up()
check(not Spectate.active and Spectate.target == nil and foe.puppet:FindFirstChild("Torso").LocalTransparencyModifier == 0, "you are up: over")

-- A bot, which has another body each time.
local b, puppet = bot("Halloran", -1004, "T", 20, 10, math.rad(-45))
bot("Marsh", -1005, "T", 90, 90, 0)
tilt[puppet] = 12
die(-1004) run(1.3)
check(Spectate.target == b and at(20, 10), "a bot's eyes the same")
check(math.abs(math.deg(cam.CFrame.pitch) - 12) < 1e-6 and math.abs(math.deg(cam.CFrame.yaw) + 45) < 1e-6, "with its aim, up and down too")
fall(puppet) run(0.5)
check(at(20, 10) and Spectate.target == nil, "it dies: held")
npcs.kids[1].Parent = nil table.remove(npcs.kids, 1)
local b2 = bot("Halloran", -1004, "T", 25, 15, 0)
run(0.5)
check(Spectate.target == b2 and at(25, 15), "and its next body found")
up()

-- Nobody: a fall. And somebody who had died too, or is not there at all.
die(0) run(4)
check(Spectate.target == nil and cam.CFrame.LookVector.Y < 0 and (cam.CFrame.Position - Vector3.new(0, 1, 0)).Magnitude < 12, "nobody got you: your own body, all the while")
up()
fall(foe.puppet) die(7) run(4)
check(Spectate.target == nil and (cam.CFrame.Position - Vector3.new(0, 1, 0)).Magnitude < 12, "dead before you looked: your own body")
body(foe, 60, -60, 0) run(0.5)
check(Spectate.target == foe, "until they are up")
table.remove(list, 2) Players.PlayerRemoving:Fire(foe) run(0.5)
check(Spectate.target == nil and at(60, -60), "gone from the server: held, nobody else picked")
table.insert(list, 2, foe)
up()

--=====================================================================
-- ROUNDS: YOUR OWN SIDE
--=====================================================================
local ally = bot("Osei", -1010, "CT", -10, -10, 0)
die(nil) run(2)
check(Spectate.target == nil, "your body for longer, with a round to wait for")
run(1)
check(Spectate.target == mate and at(-40, 40), "then somebody on your side")
local seen = {}
for _ = 1, 6 do press("MouseButton1") run(0.05) seen[Spectate.target] = true end
check(seen[mate] and seen[ally], "each of them in turn, bots too")
local others = 0 for who in pairs(seen) do if who ~= mate and who ~= ally then others = others + 1 end end
check(others == 0, "and nobody from the other")
Spectate.SetTarget(mate) press("Touch") run(0.05)
check(Spectate.target == ally, "a tap: the next one")
Spectate.SetTarget(mate) fall(mate.puppet) run(0.1)
check(Spectate.target == ally and at(-10, -10), "one dies: on to another")
fall(ally:FindFirstChild("Puppet")) run(0.2)
check(Spectate.target == nil and at(-10, -10), "the last of them: the view stays, the enemy's is never shown")
up()

print(("spectating: %d checks, %d bad"):format(n, bad))
os.exit(bad == 0 and 0 or 1)
