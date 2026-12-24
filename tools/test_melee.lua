-- The quick melee: the same in every mode, whatever is in your hands
-- (Player/Knife, MeleeServer). Run: lua5.1 tools/test_melee.lua .
local root = arg[1] or "."
local bad, n = 0, 0
local function check(ok, what)
	n = n + 1
	if not ok then bad = bad + 1 print("FAIL: " .. what) end
end
local function read(p) local f = assert(io.open(root .. "/" .. p)) local s = f:read("*a") f:close() return s end

local SRC = "src/ServerScriptService/Glacier1/"
local knife, server = read(SRC .. "Player/Knife.luau"), read(SRC .. "MeleeServer.server.luau")
local registry = read("src/ReplicatedStorage/GlacierModules/ItemRegistry.luau")
local config = read("src/ReplicatedStorage/GlacierModules/Config.luau")

-- NO PACK HAS NUMBERS OF ITS OWN FOR IT.
local list = io.popen('grep -rlE "^[^-]*sv_melee_(damage|range|cooldown|lunge|lunge_speed|knife) *=" "' .. root .. '/src/ServerStorage/Packs" "' .. root .. '/src/ReplicatedStorage/GlacierContent" 2>/dev/null')
local found = list:read("*a") list:close()
check(found == "", "a pack sets the quick melee for itself: " .. found)
check(config:find('Define("sv_melee_damage", 150,', 1, true), "a blow does 150 everywhere")

-- One function of a file, run with stand-ins.
local function lift(src, head, env, name)
	local a = assert(src:find(head, 1, true), head .. " not found")
	local b = assert(src:find("\nend\n", a, true))
	local chunk = assert(loadstring(src:sub(a, b + 4) .. "\nreturn " .. name))
	setfenv(chunk, setmetatable(env, { __index = _G }))
	return chunk()
end

-- WHOSE KNIFE COMES OUT: the client's and the server's say, for everything that
-- can be in your hands.
local ITEMS = {
	Bayonet = { slot = "melee" }, Knife = { slot = "melee" }, PipeClub = { slot = "melee" },
	Non = { slot = "melee", hidden = true }, Ghost = { slot = "melee", modelless = true },
	Stars = { slot = "melee", throwable = {} }, ak47 = { slot = "primary" }, Bowie = { slot = "melee", meleeDamage = 1000 },
}
local Reg = {
	Resolve = function(name) if name and ITEMS[name] then return name, ITEMS[name] end end,
	Class = function(name) return ITEMS[name] and name or nil end,
	Hidden = function(name) return ITEMS[name].hidden == true end,
	HeldModel = function(name) return not ITEMS[name].modelless and {} or nil end,
	Stats = function(name) return ITEMS[name] end,
}
Reg.KnifeClass = lift(registry, "function ItemRegistry.KnifeClass(name)", { ItemRegistry = Reg }, "ItemRegistry.KnifeClass")
Reg.BladeOf = lift(registry, "function ItemRegistry.BladeOf(name)", { ItemRegistry = Reg }, "ItemRegistry.BladeOf")
for name, want in pairs({ Bayonet = true, PipeClub = true, Bowie = true, ak47 = false, Non = false, Ghost = false, Stars = false }) do
	check((Reg.BladeOf(name) == name) == want, name .. (want and " is a blade" or " is not a blade"))
end
check(Reg.BladeOf(nil) == nil, "nothing is not a blade")

local own, held
local plr = { GetAttribute = function() return own end }
local cv = { sv_melee_knife = "Bayonet" }
local mine = lift(knife, "local function knifeClass(held)", { plr = plr, ItemRegistry = Reg, Config = cv }, "knifeClass")
local theirs = lift(server, "local function knifeOf(plr)", { ItemRegistry = Reg, Config = { Values = cv }, Glacier = { HeldClass = function() return held end } }, "knifeOf")
local function both(h, o, want, inHand, what)
	held, own = h, o
	local class, stats, holding = theirs(plr)
	check(mine(h) == want, what .. ": out comes " .. tostring(mine(h)))
	check(class == want and (want == nil or stats == ITEMS[want]), what .. ": the server says " .. tostring(class))
	check(holding == inHand, what .. ": in the hand or not")
end
both(nil, nil, "Bayonet", false, "empty hands")
both("ak47", nil, "Bayonet", false, "a gun")
both("ak47", "Bowie", "Bowie", false, "a gun, and a knife off the wall")
both("Knife", nil, "Knife", true, "a knife in hand")
both("PipeClub", "Bowie", "PipeClub", true, "a club in hand")
both("Non", nil, "Bayonet", false, "bare hands")
ITEMS.Bayonet = nil
held, own = nil, nil
both(nil, nil, "Knife", false, "that one not installed")
ITEMS.Knife = nil
both(nil, nil, nil, false, "no pack at all: the built-in one")

-- A KNIFE COMES OUT FOR ANYTHING but a weapon with a swing of its own.
check(knife:find("local pull = not own\n", 1, true), "only a Melee animation of its own is swung instead")

-- YOUR BODY'S ARMS ARE AWAY while it is out, and until the body's own swing ends.
local State = {}
local hides = lift(knife, "function Knife.HidesArms()", { Knife = {}, State = State }, "Knife.HidesArms")
local act
State.playerPuppet = { GetAttribute = function() return act end }
check(not hides(), "arms there with no knife out")
State.knife = { pull = true }
check(hides(), "away while it is out")
State.knife = nil
act = "Swipe" check(hides(), "and while the body still swings")
act = "Stab" check(hides(), "or stabs")
act = "Climb" check(not hides(), "not for anything else")
act = nil check(not hides(), "back after")
State.knife = { pull = false } check(not hides(), "a gun's own swing hides nothing")
State.playerPuppet, State.knife = nil, nil
check(not hides(), "and with no body, no error")
check(read(SRC .. "Player/Character.luau"):find("if Knife.HidesArms() then showArms = false end", 1, true), "Character asks")

print(("quick melee: %d checks, %d failed"):format(n, bad))
os.exit(bad == 0 and 0 or 1)
