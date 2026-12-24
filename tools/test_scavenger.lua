-- tools/test_scavenger.lua: the rounds of a gun you walk over
-- (Inventory.TakeRounds and Gained, WeaponDropServer: the real code), outside
-- Roblox. Run by tools/check_place.py; prints FAIL: lines.
--
--   lua5.1 tools/test_scavenger.lua <repo root>

local root = arg[1] or "."
local bad, n = 0, 0
local function check(ok, what) n = n + 1 if not ok then bad = bad + 1 print("FAIL: " .. what) end end
local function read(p) local f = assert(io.open(root .. "/" .. p)) local s = f:read("*a") f:close() return s end
math.clamp = math.clamp or function(v, a, b) return math.max(a, math.min(b, v)) end
table.find = table.find or function(t, want) for i, v in ipairs(t) do if v == want then return i end end end

-- The guns there are, and the ammo classes.
local STATS = {
	ak47 = { name = "AK-47", magSize = 30, maxReserve = 120 },
	["ak47+RedDot"] = { name = "AK-47", magSize = 30, maxReserve = 120, base = "ak47" },
	Upgraded_ak47 = { name = "Frostbite", magSize = 60, maxReserve = 240, base = "ak47" },
	USP = { name = "USP", magSize = 12, maxReserve = 72 },
	M4 = { name = "M4", magSize = 30, maxReserve = 120, ammoType = "ar" },
	Galil = { name = "Galil", magSize = 35, maxReserve = 105, ammoType = "ar" },
	Knife = { name = "Knife" }, Laser = { name = "Laser", magSize = math.huge, maxReserve = math.huge },
	Belt = { name = "Belt", magSize = 100, maxReserve = math.huge },
}
local Registry = {
	Stats = function(c) return STATS[c] end, Resolve = function(c) return STATS[c] and c, STATS[c] end,
	BaseOf = function(c) return STATS[c] and (STATS[c].base or c) end,
}
local CARRY = { ar = 210 }
local AmmoTypes = {
	Of = function(s) return s and s.ammoType end, Def = function(k) return CARRY[k] and {} end, Carry = function(k) return CARRY[k] or 0 end,
}
-- Inventory, its own code: the pieces this needs, with the rest left out.
local src = read("src/ReplicatedStorage/GlacierModules/Inventory.luau")
local env = setmetatable({ WeaponRegistry = Registry, ItemRegistry = Registry, AmmoTypes = AmmoTypes }, { __index = _G })
local code = { "local Inventory = { SLOT_COUNT = 10 }\nfunction Inventory.Get(state, i) return state.slots[i] end\nfunction Inventory.Active(state) return state.slots[state.activeSlot] end\n" }
for _, name in ipairs({ "Stats", "AmmoType", "Pool", "AmmoOf", "AddAmmo", "TakeRounds", "Gained", "Reserve" }) do
	local a = assert(src:find("function Inventory." .. name .. "(", 1, true), name)
	local _, b = assert(src:find("\nend\n", a, true))
	table.insert(code, src:sub(a, b))
end
table.insert(code, "return Inventory")
local Inventory = setfenv(assert(loadstring(table.concat(code, "\n"))), env)()

local function item(class, ammo, reserve) return { class = class, usesAmmo = type(STATS[class].magSize) == "number", ammo = ammo, reserve = reserve } end
local function carrying(active, ...) return { slots = { ... }, activeSlot = active, ammoPool = {} } end

--=====================================================================
-- HOW MANY
--=====================================================================
local ak, lying = item("ak47", 10, 60), item("ak47", 17, 30)
local inv = carrying(1, ak)
local took, key = Inventory.TakeRounds(inv, ak, lying)
check(took == 47 and key == nil and ak.reserve == 107 and ak.ammo == 10, "what was in it and what it had spare, to the reserve")
check(lying.ammo == 0 and lying.reserve == 0, "and it has none")
check(Inventory.TakeRounds(inv, ak, lying) == 0 and ak.reserve == 107, "nothing twice")
lying = item("ak47", 17, 30)
took = Inventory.TakeRounds(inv, ak, lying)
check(took == 13 and ak.reserve == 120 and lying.reserve == 17 and lying.ammo == 17, "no more than fits; the rest stays in it, the loose ones gone first")
check(Inventory.TakeRounds(inv, ak, lying) == 0 and lying.reserve == 17, "full: it keeps them")
local m4 = item("M4", 30, 0)
inv = carrying(1, m4)
inv.ammoPool.ar = 200
lying = item("M4", 12, 30)
took, key = Inventory.TakeRounds(inv, m4, lying)
check(took == 10 and key == "ar" and inv.ammoPool.ar == 210 and m4.reserve == 0 and lying.reserve == 20, "a gun of an ammo class: to the pool, as much as can be carried")
check(Inventory.TakeRounds(inv, item("Knife", 0, 0), item("Knife", 0, 0)) == 0, "a knife has none")
check(Inventory.TakeRounds(inv, item("Laser", math.huge, math.huge), item("Laser", math.huge, 0)) == 0, "a gun that never runs out wants none")
local belt = item("Belt", 5, math.huge)
check(Inventory.TakeRounds(inv, belt, item("Belt", 50, 50)) == 0 and belt.reserve == math.huge, "nor one with no end of them")
belt.reserve = 5
lying = item("Belt", 50, math.huge)
STATS.Belt.maxReserve = 300
check(Inventory.TakeRounds(inv, belt, lying) == 295 and belt.reserve == 300 and lying.reserve == math.huge, "one lying there with no end of them")

--=====================================================================
-- ON THE CLIENT: added, never counted over
--=====================================================================
local State = carrying(1, item("ak47", 30, 60), item("USP", 12, 24))
State.currentAmmo, State.reserveAmmo = 26, 60        -- (four shots the server has not heard of)
local got = Inventory.Gained(State, 1, nil, 47)
check(got.class == "ak47" and got.reserve == 107 and State.reserveAmmo == 107 and State.currentAmmo == 26, "the held gun's reserve goes up, and what is in it is left alone")
Inventory.Gained(State, 2, nil, 12)
check(State.slots[2].reserve == 36 and State.reserveAmmo == 107, "the other gun's: not the held one's count")
State = carrying(2, item("M4", 30, 0), item("Galil", 35, 0))
State.ammoPool.ar, State.reserveAmmo = 100, 100
Inventory.Gained(State, 1, "ar", 10)
check(State.ammoPool.ar == 110 and State.reserveAmmo == 110, "a class both use: the held gun's count too")
check(Inventory.Gained(State, 7, nil, 5) == nil and State.reserveAmmo == 110, "a slot that has emptied since")

--=====================================================================
-- WALKED OVER, on the server
--=====================================================================
local V = {}
V.__index = V
V.__sub = function(a, b) return setmetatable({ X = a.X - b.X, Y = a.Y - b.Y, Z = a.Z - b.Z }, V) end
local function at(x, y, z) return setmetatable({ X = x, Y = y, Z = z }, V) end
local drops = read("src/ServerScriptService/Glacier1/WeaponDropServer.server.luau")
local a = assert(drops:find("local ItemRegistry = require", 1, true))
local b = assert(drops:find("-- COMMANDS", a, true))
local cvars, sent, sounds, gone = { sv_pickupAmmo = "scavenger", sv_pickupAutoRange = 4, sv_pickupOwnerDelay = 1 }, {}, 0, {}
local plr = { Name = "Voss", at = at(0, 3, 0), attrs = {}, alive = true }
function plr:GetAttribute(k) return self.attrs[k] end
local pickups, now, inventory = {}, 100, nil
local loop
local world = setmetatable({
	require = function() return Registry end, ReplicatedStorage = { WaitForChild = function(s) return s end },
	ensureRemote = function() return { FireClient = function(_, _, packet) table.insert(sent, packet.gained) end } end,
	Config = { Get = function(k) return cvars[k] end }, Registry = { Lifecycle = { GetInventory = function() return inventory end } },
	Inventory = Inventory, pickups = pickups, GameClock = { Now = function() return now end },
	Glacier = { PositionOf = function(p) return p.at end, IsAlive = function(p) return p.alive end, SoundKeyAt = function(k) if k == "ammo_pickup" then sounds = sounds + 1 end end },
	positionOf = function(o) return o.at end, destroyPickup = function(o) pickups[o] = nil o.Parent = nil gone[o] = true end,
	Players = { GetPlayers = function() return { plr } end },
	task = { spawn = function(fn) loop = coroutine.create(fn) end, wait = coroutine.yield }, warn = function(m) check(false, m) end,
}, { __index = _G })
setfenv(assert(loadstring(drops:sub(a, b - 1))), world)()
local function step() now = now + 0.15 assert(coroutine.resume(loop)) end
step()
local function lay(class, ammo, reserve, where, owner)
	local o = { at = where, Parent = true, attrs = {} }
	function o:SetAttribute(k, v) self.attrs[k] = v end
	pickups[o] = { item = item(class, ammo, reserve), class = class, owner = owner, time = now }
	return o
end
inventory = carrying(1, item("ak47", 10, 60), item("USP", 12, 24))
local gun = lay("ak47+RedDot", 17, 30, at(2, 0.3, 2))
step()
check(#sent == 0 and not gone[gun], "without the ability: nothing")
plr.attrs.Scavenger = true
step()
check(#sent == 1 and sent[1].slot == 1 and sent[1].n == 47 and gone[gun] and sounds == 1, "with it: its rounds, whatever is fitted to it, a sound, and the gun is gone")
gun = lay("Upgraded_ak47", 60, 0, at(0, 0.3, 0))
step()
check(sent[2].n == 13 and not gone[gun] and gun.attrs.Ammo == 47 and gun.attrs.Reserve == 0, "one with more than fits stays, and says what is left")
for _ = 1, 5 do step() end
check(#sent == 2, "full: nothing more, however long you stand on it")
inventory.slots[1].reserve = 0
plr.at = at(5, 3, 0)
step()
check(#sent == 2, "too far")
plr.at = at(0, 14, 0)
step()
check(#sent == 2, "the floor above")
plr.at = at(3, 3, 0)
plr.attrs.Downed = true
step()
check(#sent == 2, "down: not for you")
plr.attrs.Downed, plr.alive = nil, false
step()
check(#sent == 2, "nor dead")
plr.alive = true
step()
check(#sent == 3 and sent[3].n == 47 and gone[gun], "up again")
gun = lay("USP", 5, 0, at(3, 0.3, 0), plr)
step()
check(#sent == 3, "your own, just thrown down: not at once")
for _ = 1, 8 do step() end
check(#sent == 4 and sent[4].slot == 2 and sent[4].n == 5, "a moment later, for the gun you are not holding")
gun = lay("M4", 30, 90, at(3, 0.3, 0))
local empty = lay("ak47", 0, 0, at(3, 0.3, 0))
step()
check(#sent == 4 and not gone[gun] and not gone[empty], "a gun you do not carry, and an empty one, are left")
cvars.sv_pickupAmmo = "off"
gun = lay("USP", 5, 0, at(3, 0.3, 0))
step()
check(#sent == 4, "off: nobody")
cvars.sv_pickupAmmo = "all"
plr.attrs.Scavenger = nil
step()
check(#sent == 5, "all: everybody")
inventory = nil
lay("USP", 5, 0, at(3, 0.3, 0))
step()
check(#sent == 5, "with nothing to put them in: nothing, and no error")

print(("scavenger: %d checks, %d bad"):format(n, bad))
os.exit(bad == 0 and 0 or 1)
