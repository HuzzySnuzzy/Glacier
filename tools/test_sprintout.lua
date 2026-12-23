-- tools/test_sprintout.lua: Multiplayer's sprint, trigger and pace -- the
-- client's Weapons.Update run frame by frame with Physics' own sprint lines
-- before it, and Physics' PaceFor -- outside Roblox. Run by
-- tools/check_place.py; prints FAIL: lines.
--
--   lua5.1 tools/test_sprintout.lua <repo root>

local root = arg[1] or "."
local PLAYER = root .. "/src/ServerScriptService/Glacier1/Player/"

local checks, fails = 0, 0
local function check(cond, what)
	checks = checks + 1
	if not cond then
		fails = fails + 1
		print("FAIL: " .. what)
	end
end

local function read(path)
	local f = assert(io.open(path))
	local src = f:read("*a")
	f:close()
	return src
end
-- Luau's compound assignment, for Lua 5.1.
local function luau(src)
	return (src:gsub("([%a_][%w_%.]*)%s*([%+%-%*/])=%s*([^\n]*)", function(lhs, op, rest)
		return lhs .. " = " .. lhs .. " " .. op .. " (" .. rest .. ")"
	end))
end

math.clamp = math.clamp or function(x, lo, hi) return math.max(lo, math.min(hi, x)) end

--=====================================================================
-- STAND-INS
--=====================================================================

-- Anything not named below: called or looked into, it gives another.
local any = {}
local function blank() return setmetatable({}, any) end
any.__index = function() return blank() end
any.__call = blank
any.__add, any.__sub, any.__mul, any.__div, any.__unm = blank, blank, blank, blank, blank

local function no() return false end
local function quiet() end

local Config = {}
local State = { gameTime = 0, recoilSalt = 1, currentAmmo = 30, reserveAmmo = 90, activeSlot = 1, isGrounded = true, cameraX = 0, cameraY = 0 }
State.currentWeaponStats = nil

local shots = {}
local item = { class = "gun", usesAmmo = true }
local modules = {
	Config = Config,
	State = State,
	PlayerMods = { On = no, Scale = function() return 1 end },
	RapidFire = { Forced = no, Stuck = no, SkipsCharge = no, Interval = function(_, t) return t end },
	Water = { GunsBlocked = no, IsGun = no },
	Inventory = { Get = function() return item end, Active = function() return item end, ActiveCount = function() return 1 end, Push = quiet },
	Input = { Holdable = function() return true end, SelectSlot = no },
	ItemRegistry = { Action = function() return "fire" end },
	Knife = { Update = quiet },
	Sounds = setmetatable({}, { __index = function() return quiet end }),
	Visuals = setmetatable({}, { __index = function() return quiet end }),
	Classes = setmetatable({}, { __index = function() return function() return 1 end end }),
}
modules.WeaponCharge = {
	Is = function(s) return s.fireMode == "charge" end,
	Config = function() return 0.5, 0.2, 1, 0 end,
}
local localPlayer = { GetAttribute = function() return nil end }
local function named(name) return setmetatable({ module = name }, any) end
local folder = setmetatable({}, { __index = function(_, key)
	if key == "WaitForChild" or key == "FindFirstChild" then return function(_, name) return { module = name, OnClientEvent = blank(), FireServer = quiet, WaitForChild = function(_, n) return named(n) end } end end
	return named(key)
end })
local replicated = { WaitForChild = function(_, name)
	if name == "Glacier" then return named(name) end
	return folder
end, FindFirstChild = function() return folder end }
game = { GetService = function(_, name)
	if name == "Players" then return { LocalPlayer = localPlayer } end
	if name == "ReplicatedStorage" then return replicated end
	return blank()
end }
script = { Parent = folder }
task = { spawn = quiet, wait = quiet, delay = quiet, defer = quiet }
typeof = type
warn = function(text) print("FAIL: warned: " .. tostring(text)); fails = fails + 1 end
Vector2 = { new = function(x, y) return { X = x, Y = y } end, zero = { X = 0, Y = 0 } }
Vector3 = { new = function() return blank() end }
CFrame, Enum = blank(), blank()
require = function(m)
	local name = rawget(m, "module")
	if name and modules[name] then return modules[name] end
	return blank()
end

-- fire() is swapped for one that notes the moment; everything that decides
-- WHEN it is called is the module's own.
local source = luau(read(PLAYER .. "Weapons.luau"))
local from = assert(source:find("local function fire(s, charge)", 1, true), "Weapons has fire()")
local to = assert(source:find("\n%-%-=+\n%-%- RELOAD\n", from), "and RELOAD after it")
source = source:sub(1, from - 1)
	.. "local function fire(s, charge) State.nextFireTime = State.gameTime + 60 / s.fireRate; shotAt(charge); return true end\n"
	.. source:sub(to)
function shotAt(charge) table.insert(shots, { at = State.gameTime, charge = charge }) end
local Weapons = assert(loadstring(source, "Weapons"))()

-- PHYSICS' SPRINT: its own lines, between the two comments that hold them.
local physics = luau(read(PLAYER .. "Physics.luau"))
local a = assert(physics:find("\tif Config.sv_sprint_cancel == true and State.wantsSprint", 1, true), "Physics ends a sprint for the trigger")
local b = assert(physics:find("\tState.isSprinting = sprinting\n", a, true), "and says if you are sprinting")
local sprintStep = assert(loadstring([[
	local Config, State, PlayerMods, Players, deltaTime = ...
	local tryingToMove, proneForSpeed, swimming, duckedForSpeed, crouchSprint = true, false, false, false, false
]] .. physics:sub(a, b + #"\tState.isSprinting = sprinting"), "sprint"))

--=====================================================================
-- THE SPRINT AND THE TRIGGER
--=====================================================================

local RIFLE = { name = "rifle", slot = "primary", fireRate = 600, isAuto = true, magSize = 30 }
local PISTOL = { name = "pistol", slot = "secondary", fireRate = 400, isAuto = false, magSize = 12 }
local RAIL = { name = "rail", slot = "primary", fireRate = 60, isAuto = false, magSize = 1, fireMode = "charge" }
local KNIFE = { name = "knife", slot = "melee", fireRate = 60, isAuto = true }

local FRAME = 1 / 60
local function frames(n)
	for _ = 1, n do
		State.gameTime = State.gameTime + FRAME
		sprintStep(Config, State, modules.PlayerMods, { LocalPlayer = localPlayer }, FRAME)
		Weapons.Update()
	end
end
local function start(gun)
	State.triggerDown, State.trigger2Down, State.wantsSprint = false, false, false
	State.currentWeaponStats, State.nextFireTime = gun, 0
	State.charge = nil
	frames(60)
	shots = {}
end
local function multiplayer()
	Config.sv_sprint, Config.wp_trigger_buffer = true, 0.15
	Config.sv_sprint_cancel, Config.sv_sprint_outtime, Config.sv_sprint_time, Config.sv_sprint_recharge, Config.sv_sprint_min = true, 0.2, 4, 2.5, 1
end

multiplayer()
start(RIFLE)
State.wantsSprint = true
frames(30)
check(State.isSprinting == true and State.weaponPhase == "sprinting" and #shots == 0, "Shift: sprinting, gun down")
local pressed = State.gameTime
State.triggerDown = true
frames(1)
check(State.isSprinting == false and State.weaponPhase == "raising", "the trigger ends it: " .. tostring(State.weaponPhase))
frames(30)
check(#shots >= 2 and shots[1].at - pressed >= 0.2 and shots[1].at - pressed < 0.25,
	("and it fires as the gun is up: %.3f s"):format((shots[1] and shots[1].at or 0) - pressed))
check(State.isSprinting == false and State.wantsSprint == false, "still holding Shift, it does not start again")

for _, gun in ipairs({ PISTOL }) do
	-- A click, let go before the gun is up: one shot, no more, no fewer.
	start(gun)
	State.wantsSprint = true
	frames(30)
	State.triggerDown = true
	frames(3)
	State.triggerDown = false
	frames(60)
	check(#shots == 1, ("a click out of a sprint is one shot: %d"):format(#shots))
	-- Held, a semi-automatic still fires once.
	start(gun)
	State.wantsSprint = true
	frames(30)
	State.triggerDown = true
	frames(60)
	check(#shots == 1, ("held, it is one too: %d"):format(#shots))
	-- Shift let go of, then a click as the gun comes up.
	start(gun)
	State.wantsSprint = true
	frames(30)
	State.wantsSprint = false
	frames(4)
	check(State.weaponPhase == "raising", "let go of Shift, the gun comes up")
	State.triggerDown = true
	frames(2)
	State.triggerDown = false
	frames(60)
	check(#shots == 1, ("a click meanwhile counts: %d"):format(#shots))
	-- No click at all: nothing.
	start(gun)
	State.wantsSprint = true
	frames(30)
	State.wantsSprint = false
	frames(60)
	check(#shots == 0, "and with none, nothing fires")
end

-- With the frame rate low, too.
start(PISTOL)
FRAME = 1 / 12
State.wantsSprint = true
frames(6)
State.triggerDown = true
frames(1)
State.triggerDown = false
frames(8)
check(#shots == 1, ("at 12 frames a second as well: %d"):format(#shots))
FRAME = 1 / 60

-- A pull made in a sprint is not kept through a reload.
start(PISTOL)
State.wantsSprint = true
frames(30)
State.triggerDown = true
frames(2)
State.triggerDown = false
State.isReloading, State.reloadEndTime = true, State.gameTime + 100
frames(30)
State.isReloading = false
frames(30)
check(#shots == 0, ("a reload drops it: %d"):format(#shots))

-- A charge gun: held out of the sprint, it charges once the gun is up.
start(RAIL)
State.wantsSprint = true
frames(30)
State.triggerDown = true
frames(20)
check(State.charge ~= nil, "a charge gun starts charging once it is up")
frames(40)
State.triggerDown = false
frames(3)
check(#shots == 1 and shots[1].charge == 1, "and goes off as it is let go")

-- Aiming ends a sprint; a blade does neither.
start(RIFLE)
State.wantsSprint = true
frames(10)
State.trigger2Down = true
frames(1)
check(State.isSprinting == false, "aiming ends a sprint")
start(KNIFE)
State.wantsSprint = true
frames(10)
State.triggerDown = true
frames(10)
check(State.isSprinting == true, "swinging a blade does not")

-- THE ENGINE'S OWN: nothing fires until the sprint is let go of, and then
-- straight away for an automatic still held.
Config.sv_sprint_cancel, Config.sv_sprint_outtime, Config.sv_sprint_time = false, 0, 0
start(RIFLE)
State.wantsSprint, State.triggerDown = true, true
frames(30)
check(#shots == 0 and State.isSprinting == true, "the engine's: a sprint goes on, and nothing fires")
State.wantsSprint = false
frames(2)
check(#shots == 1, "until Shift is let go of")
start(PISTOL)
State.wantsSprint, State.triggerDown = true, true
frames(3)
State.triggerDown, State.wantsSprint = false, false
frames(30)
check(#shots == 0, "and a click made in a sprint is dropped")

--=====================================================================
-- THE PACE
--=====================================================================

local V = {}
V.__index = function(v, k)
	if k == "Magnitude" then return math.sqrt(v.X * v.X + v.Y * v.Y + v.Z * v.Z) end
	if k == "Unit" then local m = v.Magnitude return V.new(v.X / m, v.Y / m, v.Z / m) end
	return V[k]
end
function V.new(x, y, z) return setmetatable({ X = x, Y = y, Z = z }, V) end
function V:Dot(o) return self.X * o.X + self.Y * o.Y + self.Z * o.Z end
Vector3 = { new = V.new }
CFrame = { Angles = function(_, yaw) return { LookVector = V.new(-math.sin(yaw), 0, -math.cos(yaw)) } end }
local p = assert(physics:find("local function PaceFor(wish)", 1, true), "Physics has PaceFor")
local q = assert(physics:find("\nend\n", p, true))
local PaceFor = assert(loadstring("local Config, State = ...\n" .. physics:sub(p, q + 4) .. "return PaceFor"))(Config, State)
local function pace(degrees)   -- off straight ahead
	local yaw = math.rad(State.cameraX) + math.rad(degrees)
	return PaceFor(V.new(-math.sin(yaw), 0, -math.cos(yaw)))
end
local function near(got, want) return math.abs(got - want) < 1e-6 end
check(near(pace(0), 1) and near(pace(180), 1) and near(pace(90), 1), "unset, every way is as fast")
Config.sv_backspeed, Config.sv_sidespeed = 0.7, 0.8
for _, yaw in ipairs({ 0, 37, -140 }) do
	State.cameraX = yaw
	check(near(pace(0), 1) and near(pace(180), 0.7) and near(pace(90), 0.8) and near(pace(-90), 0.8),
		"forwards all of it, back 0.7, sideways 0.8, facing " .. yaw)
	check(pace(45) > 0.8 and pace(45) < 1 and pace(135) > 0.7 and pace(135) < 0.8, "and between them on a diagonal")
end
check(PaceFor(V.new(0, 0, 0)) == 1, "standing still, nothing")

print(("sprint and pace: %d checks, %d failed"):format(checks, fails))
os.exit(fails == 0 and 0 or 1)
