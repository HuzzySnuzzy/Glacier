-- tools/test_weapon_balance.lua: Zombies' weapon numbers as a game has them
-- -- the pack's Balance, Loot and Upgrader over the engine's ItemRegistry,
-- WeaponTuning, WeaponTuneServer (its balance half) and BulletPath --
-- outside Roblox, on stand-in guns. Run by tools/check_place.py; prints
-- FAIL: lines.
--
--   lua5.1 tools/test_weapon_balance.lua <repo root>

local root = arg[1] or "."
local packAt = dofile((arg[1] or ".") .. "/tools/pack_there.lua")
local ZOMBIES = root .. "/" .. (packAt("Zombies") or "src/ServerStorage/Packs/Zombies") .. "/Gamemodes/Zombies/"
local MODULES = root .. "/src/ReplicatedStorage/GlacierModules/"

local fails = 0
local function check(cond, what)
	if not cond then
		fails = fails + 1
		print("FAIL: " .. what)
	end
end

--=====================================================================
-- STAND-INS
--=====================================================================

-- Luau's compound assignment, for Lua 5.1.
local function luau(src)
	src = src:gsub("([%a_][%w_%.]*)%s*([%+%-%*/])=%s*([^\n]*)", function(lhs, op, rest)
		local body, tail = rest:match("^(.-)(%s+end%s*)$")
		if not body then body, tail = rest, "" end
		return lhs .. " = " .. lhs .. " " .. op .. " (" .. body .. ")" .. tail
	end)
	return src
end

local function read(path)
	local f = assert(io.open(path))
	local src = f:read("*a")
	f:close()
	return src
end

local function deep(t)
	if type(t) ~= "table" then return t end
	local out = {}
	for k, v in pairs(t) do out[k] = deep(v) end
	return out
end

math.clamp = math.clamp or function(x, lo, hi) return math.max(lo, math.min(hi, x)) end
table.clone = table.clone or function(t)
	local out = {}
	for k, v in pairs(t) do out[k] = v end
	return out
end
table.find = table.find or function(t, want)
	for i, v in ipairs(t) do if v == want then return i end end
	return nil
end
string.split = string.split or function(s, sep)
	local out = {}
	for part in (s .. sep):gmatch("(.-)%" .. sep) do table.insert(out, part) end
	return out
end
warn = function(text) print("FAIL: warned: " .. tostring(text)); fails = fails + 1 end
task = { spawn = function(fn, ...) return fn(...) end, wait = function() end }

-- An Instance: a class, a name, attributes, children. A ModuleScript's
-- `make` is its source: each copy loads a table of its own.
local function instance(class, name, make)
	local inst = { ClassName = class, Name = name, make = make, attributes = {}, children = {}, isInstance = true }
	inst.ChildAdded = { Connect = function() end }
	function inst:IsA(c) return c == class end
	function inst:GetAttribute(k) return self.attributes[k] end
	function inst:SetAttribute(k, v) self.attributes[k] = v end
	function inst:GetChildren() return self.children end
	function inst:Clone()
		local copy = instance(class, name, make)
		for k, v in pairs(self.attributes) do copy.attributes[k] = v end
		return copy
	end
	return inst
end
typeof = function(v) return type(v) == "table" and v.isInstance and "Instance" or type(v) end

local weapons = instance("Folder", "Weapons")
local function gun(name, stats)
	local mod = instance("ModuleScript", name, function() return deep(stats) end)
	mod.Parent = weapons
	table.insert(weapons.children, mod)
end

-- The base pack's guns are not in the repo: these are their numbers as the
-- Balance sheet lists them, those that matter here.
gun("ak47", { slot = "primary", range = 500, damage = 36, magSize = 30, maxReserve = 120 })
gun("Bayonet", { slot = "melee", range = 5.5, damage = 55 })
gun("flintlock", { slot = "secondary", range = 300, damage = 150, magSize = 1, maxReserve = 30 })
gun("glock", { slot = "secondary", range = 500, damage = 30, magSize = 20, maxReserve = 120 })
gun("hellock", { slot = "secondary", range = 400, damage = 75, magSize = 3, maxReserve = 36 })
gun("M-14", { slot = "primary", range = 800, damage = 52, magSize = 10, maxReserve = 60 })
gun("M1897_Trench_Gun", { slot = "primary", range = 120, damage = 15, pellets = 8, reloadStyle = "shell", shellTime = 0.5, magSize = 7, maxReserve = 28 })
gun("M1911", { slot = "secondary", range = 400, damage = 40, magSize = 8, maxReserve = 40 })
gun("M4A1", { slot = "primary", range = 500, damage = 33, fireRate = 666, magSize = 30, maxReserve = 120 })
gun("mp40", { slot = "primary", range = 250, damage = 34, fireRate = 550, magSize = 32, maxReserve = 128, reloadTime = 2, ammoType = "smg" })
gun("negev", { slot = "primary", range = 500, damage = 30, magSize = 150, maxReserve = 300 })
gun("Railgun", { slot = "primary", range = 100000, damage = 550, fireMode = "charge", charge = { time = 1.2, minimum = 0.6 }, penetration = 25, reloadTime = 2, magSize = 1, maxReserve = 6 })
gun("RPG-7", { slot = "primary", range = 1000, damage = 30, magSize = 1, maxReserve = 3,
	projectile = { speed = 1071, explode = { grade = "large", radius = 32, damage = 170, selfDamage = 0.5 } } })
gun("USP", { slot = "secondary", range = 500, damage = 35, fireRate = 352, magSize = 12, maxReserve = 48 })
-- Launchers whose blast names no damage: a grade's, and a plain `true`.
gun("graded", { slot = "primary", range = 500, damage = 30, projectile = { explode = { grade = "large", radius = 24 } } })
gun("plain", { slot = "primary", range = 500, damage = 30, projectile = { explode = true } })

local Config = { Values = { sv_penetration = true, sv_penetration_scale = 1, sv_penetration_body = 2.5, sv_collateral_max = 5 } }
local registryModule = {}   -- Glacier1/Registry
local jsons = {}
local services = {
	HttpService = {
		JSONEncode = function(_, t) table.insert(jsons, deep(t)); return "json" .. #jsons end,
		JSONDecode = function(_, s) return deep(jsons[tonumber(s:match("^json(%d+)$"))]) end,
	},
	RunService = { IsClient = function() return false end, IsStudio = function() return true end },
	Players = {},
}
local remote = setmetatable({}, { __index = function() return function() end end })
local loaded = {
	Config = Config,
	HandlePart = assert(loadfile(root .. "/src/ReplicatedStorage/GlacierModules/HandlePart.luau"))(),
	Content = { FOLDER = "GlacierContent", Root = function() return weapons end,
		Folders = function(name) return name == "Weapons" and { weapons } or {} end },
	Glacier = { EnsureRemote = function() return remote end },
	Registry = registryModule,
	SoundKeys = { Defs = {} },
	GameClock = {},
	Gunsmith = {},   -- (what it looks like: not its numbers)
}
local tree
tree = { WaitForChild = function(_, name) return name == "GlacierModules" and tree or name end,
	ChildAdded = { Connect = function() end } }
services.ReplicatedStorage = tree
game = { GetService = function(_, name) return services[name] end }
script = { Parent = tree }
require = function(m)
	if type(m) == "table" and m.make then
		m.loaded = m.loaded or m.make()
		return m.loaded
	end
	return assert(loaded[m], "no stand-in for " .. tostring(m))
end
Enum = { Material = setmetatable({}, { __index = function(_, k) return k end }) }
Color3 = { fromRGB = function() return {} end }
-- Places and directions: made as the modules load, never looked at here.
local anything = {}
local function blank() return setmetatable({}, anything) end
anything.__index, anything.__call = blank, blank
anything.__add, anything.__sub, anything.__mul, anything.__div, anything.__unm = blank, blank, blank, blank, blank
Vector3, CFrame, Random = blank(), blank(), blank()

local function load(name, path, upTo)
	local src = read(path)
	if upTo then src = src:sub(1, assert(src:find(upTo, 1, true), name .. " has " .. upTo) - 1) end
	local got = assert(loadstring(luau(src), name))()
	loaded[name] = got
	return got
end

local ItemRegistry = load("ItemRegistry", MODULES .. "ItemRegistry.luau")
loaded.WeaponRegistry = ItemRegistry
load("WeaponTuning", MODULES .. "WeaponTuning.luau")
local BulletPath = load("BulletPath", MODULES .. "BulletPath.luau")
load("WeaponTuneServer", root .. "/src/ServerScriptService/Glacier1/WeaponTuneServer.server.luau", "WeaponTune.OnServerEvent")
local WeaponBalance = registryModule.WeaponBalance
if packAt("Zombies") then
local Balance = dofile(ZOMBIES .. "Balance.luau")
local Loot = dofile(ZOMBIES .. "Loot.luau")
local Upgrader = load("Upgrader", ZOMBIES .. "Upgrader.luau")

local GRADE = { small = 55, medium = 98, large = 160 }
local upgrader = Upgrader.new(nil, {
	ItemRegistry = ItemRegistry,
	tagged = function() return {} end,
	G = {
		DeriveWeapon = ItemRegistry.Derive,
		BlastDamage = function(e) return e.damage or GRADE[e.grade or "medium"] end,
	},
}, Loot.upgrade)
local function upgraded(class)
	local made, why = upgrader:TargetOf(class)
	check(made ~= nil, class .. " upgrades (" .. tostring(why) .. ")")
	return ItemRegistry.Stats(made) or {}
end

-- As the mode makes them (crateRules.specials).
local function special(class)
	local def = Loot.specials[class]
	local set = table.clone(def.set)
	set.special = true
	return ItemRegistry.Stats(ItemRegistry.Derive(def.base, class, { set = set, name = def.name }))
end

--=====================================================================
-- TESTS
--=====================================================================

local _, missing = WeaponBalance.Apply("Zombies", Balance)
check(#missing == 0, "every gun Balance lists is found: " .. table.concat(missing, ", "))

-- 1. A gun set to go through N bodies has the power for all N.
local function through(stats)
	local cost, most = BulletPath.BodyCost(stats)
	return math.min(most, math.floor(BulletPath.Power(stats) / cost))
end
for key, fields in pairs(Balance) do
	if fields.collateral then
		local n = through(ItemRegistry.Stats(key:match("[^/]+$")))
		check(n == fields.collateral, ("%s goes through %d bodies, set to %d"):format(key, n, fields.collateral))
	end
end
check(through(upgraded("M-14")) == 2, "an upgraded M-14 goes through as many as the M-14")

-- 2. A special weapon has the numbers Loot gives it; its upgrade, those
-- times the boost; a plain copy of a gun still follows its gun's.
for class, def in pairs(Loot.specials) do
	local s = special(class)
	for _, path in ipairs({ "damage", "maxReserve", "magSize", "fireRate" }) do
		check(s[path] == def.set[path], ("%s: %s is %s, Loot says %s"):format(class, path, tostring(s[path]), tostring(def.set[path])))
	end
	local up = upgraded(class)
	check(up.damage == def.set.damage * 2 and up.maxReserve == def.set.maxReserve * 2,
		class .. " upgraded: twice its own damage and reserve")
end
local ak = upgraded("ak47")
local akNow = Balance["Glacier1_Base_Pack/ak47"]
check(ak.damage == akNow.damage * 2 and ak.maxReserve == akNow.maxReserve * 2,
	"an upgraded AK: twice Zombies' damage and reserve")
-- The MP40, on round 1 (150 health): a headshot (an SMG's 3 times), or three.
local mp = ItemRegistry.Stats("mp40")
check(mp.damage * 3 >= 150 and math.ceil(150 / mp.damage) == 3, "the MP40: one to the head or three to the body on round 1")
local second = function(s) return s.damage * s.fireRate / 60 end
check(math.abs(second(mp) / (akNow.damage * 600 / 60) - 1) < 0.05, "and what the AK does a second to the body")
local mp2 = upgraded("mp40")
check(mp2.damage == 110 and mp2.magSize == 48 and mp2.maxReserve == 384 and math.abs(mp2.reloadTime - 1.7) < 1e-6, "upgraded: twice as hard, 48 rounds, quicker to load")
check(math.abs(upgraded("M1897_Trench_Gun").shellTime - 0.425) < 1e-6, "an upgraded Trench Gun loads each shell faster")
-- What Loot does not give a special still comes from its gun's Zombies numbers.
ItemRegistry.Derive("M-14", "Test_Special", { set = { special = true, damage = 999 } })
local own = ItemRegistry.Stats("Test_Special")
check(own.damage == 999 and own.maxReserve == Balance["Glacier1_Base_Pack/M-14"].maxReserve,
	"a special's own damage stays, its gun's reserve comes through")

-- 3. An upgraded launcher's blast is twice as strong, and the launcher's
-- own is as it was.
check(upgraded("RPG-7").projectile.explode.damage == 1400, "an upgraded RPG-7's blast does twice the damage")
local boom = ItemRegistry.Stats("RPG-7").projectile.explode
check(boom.damage == 700 and boom.radius == 60 and boom.selfDamage == 0.05, "the RPG-7's blast is Zombies' own")
check(upgraded("RPG-7").projectile.explode.radius == 60, "and as wide upgraded")
check(ItemRegistry.Stats("Railgun").charge.minimum == 0.25 and upgraded("Railgun").charge.minimum == 0.25, "the Railgun's least charge, upgraded too")
local graded = upgraded("graded").projectile.explode
check(graded.damage == 320 and graded.radius == 24 and graded.grade == "large",
	"a blast with only a grade: twice the grade's damage, the rest kept")
check(upgraded("plain").projectile.explode.damage == 196, "explode = true: twice a grenade's")
check(ItemRegistry.Stats("ak47_Upgraded").projectile == nil, "a gun that fires no projectile gets none")

-- 4. Off again: the modules' numbers, and the specials' still their own.
WeaponBalance.Clear("Zombies")
check(ItemRegistry.Stats("flintlock").damage == 150 and ItemRegistry.Stats("flintlock").penetration == nil,
	"the Flintlock is as its module has it once Zombies stops")
check(ItemRegistry.Stats("RPG-7").projectile.explode.damage == 170 and ItemRegistry.Stats("Railgun").charge.minimum == 0.6,
	"the RPG-7 and the Railgun too")
check(ItemRegistry.Stats("Gale_Cannon").damage == Loot.specials.Gale_Cannon.set.damage, "the Gale Cannon keeps its own")
end

-- 5. MULTIPLAYER'S (TeamDeathmatch's Balance): how many hits kill, near and
-- far, as its comment says.
if packAt("Multiplayer") then
local Multiplayer = dofile(root .. "/" .. (packAt("Multiplayer") or "src/ServerStorage/Packs/Multiplayer") .. "/Gamemodes/TeamDeathmatch/Balance.luau")
local _, gone = WeaponBalance.Apply("Multiplayer", Multiplayer)
check(#gone == 1 and gone[1]:match("Knife$") ~= nil, "every gun Multiplayer's lists is found: " .. table.concat(gone, ", "))
local function hits(class, at)
	local s = ItemRegistry.Stats(class)
	local t = math.max(0, math.min(1, (at - s.falloffStart) / (s.falloffEnd - s.falloffStart)))
	return math.ceil(100 / (s.damage * (s.pellets or 1) * (1 + (s.falloffMin - 1) * t)) - 1e-9)
end
for class, want in pairs({ ak47 = { 3, 145, 4 }, M4A1 = { 3, 98, 4 }, ["M-14"] = { 2, 170, 3 }, mp40 = { 3, 80, 5 }, negev = { 4, 160, 4 }, M1897_Trench_Gun = { 1, 25, 2 },
	M1911 = { 3, 65, 5 }, USP = { 3, 45, 4 }, glock = { 4, 65, 5 } }) do
	check(hits(class, 5) == want[1] and hits(class, want[2]) == want[1] and hits(class, 400) == want[3],
		("%s: %d, %d and %d hits"):format(class, hits(class, 5), hits(class, want[2]), hits(class, 400)))
end
check(hits("mp40", 90) == 4 and hits("mp40", 105) == 4 and hits("mp40", 115) == 5, "the MP40 takes four from 80 or so to 105")
local smg = ItemRegistry.Stats("mp40")
check(smg.damage * (1 + smg.limbDamage.Head) >= 100 and smg.maxPlayerSpeed > ItemRegistry.Stats("M4A1").maxPlayerSpeed, "a head and a body kill, and it is quicker on its feet than a rifle")
check(ItemRegistry.Stats("ak47").limbDamage.Head == 1.4 and ItemRegistry.Stats("Bayonet").meleeDamage == 150, "headshots of 1.4, and a knife that kills")
WeaponBalance.Clear("Multiplayer")
check(ItemRegistry.Stats("ak47").damage == 36, "and off again")
end

print(("weapon balance: %d failures"):format(fails))
os.exit(fails == 0 and 0 or 1)
