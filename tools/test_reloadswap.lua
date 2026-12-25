-- A reload you swap out of is over: nothing goes in the gun you put away, and
-- nothing puts you back on it. The real code of Player/Weapons, Player/Visuals and
-- WeaponServer.
-- Run: lua5.1 tools/test_reloadswap.lua .
local root = arg[1] or "."
local bad, n = 0, 0
local function check(ok, what)
	n = n + 1
	if not ok then bad = bad + 1 print("FAIL: " .. what) end
end
local function read(p) local f = assert(io.open(root .. "/" .. p)) local s = f:read("*a") f:close() return s end
local function plain(s) return (s:gsub("([%w%.]+) %+= ([^\n]+)", "%1 = %1 + %2"):gsub("([%w%.]+) %-= ([^\n]+)", "%1 = %1 - %2")) end
local function run(src, env, ret) return setfenv(assert(loadstring(plain(src) .. "\nreturn " .. (ret or "nil"))), setmetatable(env, { __index = _G }))() end
local function piece(src, from, to) local a = assert(src:find(from, 1, true), from) local b = assert(src:find(to, a, true), to) return src:sub(a, b + #to - 1) end
typeof = function(v) return type(v) end
math.clamp = math.clamp or function(v, a, b) return math.max(a, math.min(b, v)) end
local Reload = assert(loadstring(read("src/ReplicatedStorage/GlacierModules/Reload.luau")))()
local P = "src/ServerScriptService/Glacier1/"
local client, visuals, server = read(P .. "Player/Weapons.luau"), read(P .. "Player/Visuals.luau"), read(P .. "WeaponServer.server.luau")

local GUNS = {
	rifle = { name = "rifle", magSize = 30, reloadTime = 2 },
	pistol = { name = "pistol", magSize = 12, reloadTime = 1.5 },
	trench = { name = "trench", magSize = 7, reloadStyle = "shell", reloadStartTime = 0.4, shellTime = 0.5, reloadFinishTime = 0.35 },
}

-- ---- the server ----
local function game_(first)
	local G = { at = 0, due = {}, pushes = 0 }
	local inv = { activeSlot = 1, slots = {
		{ id = "a", class = first, ammo = 3, reserve = 90, usesAmmo = true }, { id = "b", class = "pistol", ammo = 2, reserve = 48, usesAmmo = true } } }
	local session = { ammo = {}, reloadEnd = -1e9 }
	local fire
	local later = function(t, f) table.insert(G.due, { at = G.at + t, f = f }) end
	local function resume(co) local ok, t = coroutine.resume(co) assert(ok, t) if coroutine.status(co) ~= "dead" then later(t, function() resume(co) end) end end
	local env = {
		Reload = Reload, sessions = { p = session }, Registry = { Lifecycle = { GetInventory = function() return inv end, ActiveSlot = function() return inv.activeSlot end } },
		Inventory = { SlotIndex = function(s) return tonumber(s) end, Get = function(i, s) return i.slots[s] end,
			TakeReserve = function(_, item, k) local t = math.min(k, item.reserve) item.reserve = item.reserve - t return t end },
		namesItem = function(a, b) return a == b end,
		-- As the real one: a slot the client names is the one it holds.
		heldStats = function(_, name, slot) local it = inv.slots[slot] if it and it.class == name then inv.activeSlot = slot end return it, GUNS[name] end,
		GameClock = { Now = function() return G.at end, Delay = later, Wait = function(t) coroutine.yield(t) end },
		task = { spawn = function(f) resume(coroutine.create(f)) end },
		Recoil = { reset = function() end }, syncRecoil = function() end, syncRound = function() end, pushInventory = function() G.pushes = G.pushes + 1 end,
		ReloadWeapon = { OnServerEvent = { Connect = function(_, f) fire = f end } },
	}
	run(piece(server, "-- THE GUN BEING RELOADED", "-- REGISTRY API"), env)
	G.inv, G.session = inv, session
	function G.send(...) fire({ GetAttribute = function() end } and "p", ...) end
	function G.run(seconds)
		local stop = G.at + seconds
		while true do
			local best
			for i, d in ipairs(G.due) do if d.at <= stop and (not best or d.at < G.due[best].at) then best = i end end
			if not best then G.at = stop return end
			local d = table.remove(G.due, best)
			G.at = math.max(G.at, d.at)
			d.f()
		end
	end
	return G
end
-- (A player is only asked for its attributes.)
debug.setmetatable("", { __index = function(s, k) if k == "GetAttribute" then return function() end end return string[k] end })

local g = game_("rifle")
g.send("rifle", 1) g.run(3)
check(g.inv.slots[1].ammo == 30 and g.inv.slots[1].reserve == 63, "a reload seen through fills it")

g = game_("rifle")
g.send("rifle", 1) g.run(1)
g.inv.activeSlot = 2 g.send("rifle", 1, "cancel")
check(g.inv.activeSlot == 2, "a cancelled reload does not put them back on the gun they left")
g.run(3)
check(g.inv.slots[1].ammo == 3 and g.inv.slots[1].reserve == 90, "nothing goes in the gun put away")
check(g.inv.slots[2].ammo == 2, "nor in the one in hand")

g = game_("rifle")
g.send("rifle", 1) g.run(1) g.inv.activeSlot = 2 g.run(3)
check(g.inv.slots[1].ammo == 3 and g.inv.activeSlot == 2, "nor when the server only hears of the swap")

g = game_("rifle")
g.send("rifle", 1) g.run(1) g.inv.activeSlot = 2 g.send("rifle", 1, "cancel") g.send("pistol", 2) g.run(1.6)
check(g.inv.slots[2].ammo == 12 and g.inv.slots[1].ammo == 3, "the next gun's reload is its own")

g = game_("rifle")
g.send("rifle", 1) g.run(1.5) g.inv.activeSlot = 2 g.send("rifle", 1, "cancel") g.run(0.1) g.inv.activeSlot = 1 g.run(1)
check(g.inv.slots[1].ammo == 3, "there and back again does not finish the old one")
g.send("rifle", 1) g.run(1.9)
check(g.inv.slots[1].ammo == 3, "a new one takes its whole time")
g.run(0.2)
check(g.inv.slots[1].ammo == 30, "and fills it")

g = game_("rifle")
g.send("rifle", 1) g.run(1) g.inv.slots[1] = { id = "c", class = "rifle", ammo = 5, reserve = 10, usesAmmo = true } g.run(2)
check(g.inv.slots[1].ammo == 5, "another of the same kind picked up meanwhile is not the one that was reloading")

g = game_("trench")
g.send("trench", 1) g.run(1)   -- 0.4 and 0.9: two in
local had = g.inv.slots[1].ammo
check(had == 5, "shell by shell: two in after a second, not " .. had)
g.inv.activeSlot = 2 g.run(5)
check(g.inv.slots[1].ammo == had and g.inv.activeSlot == 2, "put away, no more go in, and they keep the gun they took")

-- ---- you ----
local function you()
	local U = { sent = {}, stopped = 0, quiet = 0 }
	local State = { activeSlot = 1, gameTime = 5, slots = { { id = "a", class = "rifle" }, { id = "b", class = "pistol" } }, reserveAmmo = 90, currentAmmo = 3 }
	local Inventory = { Active = function(s) return s.slots[s.activeSlot] end, Stats = function(i) return GUNS[i.class] end, Pull = function() end }
	local W = {}
	local env = { State = State, Inventory = Inventory, Weapons = W, Reload = Reload, Players = {}, burstLeft = 0,
		ReloadWeapon = { FireServer = function(_, ...) table.insert(U.sent, { ... }) end },
		Visuals = { StopAnim = function() U.stopped = U.stopped + 1 end, PlayAnim = function() return 1 end },
		Sounds = { StopReload = function() U.quiet = U.quiet + 1 end, Push = function() end }, Shells = { Reloaded = function() end }, Scope = { Out = function() end },
		RoundView = { ReloadStarted = function() end }, PlayerMods = { On = function() return false end }, endCharge = function() end, resetRecoil = function() end, hasAnim = function() return false end }
	local begin, can = run(piece(client, "local function reloadable(s)", "\nlocal function beginReload(s)") .. piece(client, "local function beginReload(s)", "\nend\n"):sub(#"local function beginReload(s)" + 1), env, "beginReload, reloadable")
	run(piece(client, "function Weapons.OnEquipped(s)", "\nend\n"), env)
	run(piece(client, "function Weapons.CancelReload()", "\nend\n"), env)
	local load_ = run(piece(visuals, "local function loadActiveWeapon()", "\nend\n"), env, "loadActiveWeapon")
	-- What Visuals does when the slot or what is carried has changed.
	function U.changed() load_() W.OnEquipped(State.currentWeaponStats) end
	U.State, U.begin = State, function() begin(GUNS[Inventory.Active(State).class]) end
	-- A press on the reload key, the real code: what it asks for.
	local press = piece(client, "\tif State.reloadRequested then", "\n\tend\n")
	env.beginReload, env.reloadable, env.busy = begin, can, function()
		if State.gameTime < (State.equipEndTime or 0) then return true, "equipping" end
		return State.isReloading == true, State.isReloading and "reloading" or nil
	end
	function U.press(s)
		State.reloadRequested, State.inspectRequested = true, false
		env.s = s
		run("local isBusy, busyWhy = busy()\n" .. press, env)
		return State.isReloading and "reload" or (State.inspectRequested and "inspect" or "nothing")
	end
	return U
end
local u = you()
u.changed() u.begin()
check(u.State.isReloading and u.sent[1][1] == "rifle" and u.sent[1][2] == 1, "a reload begins")
u.State.activeSlot = 2 u.changed()
check(not u.State.isReloading, "swapped: it is over")
check(#u.sent == 2 and u.sent[2][1] == "rifle" and u.sent[2][2] == 1 and u.sent[2][3] == "cancel", "and the server is told which")
check(u.stopped == 5 and u.quiet == 1, "its animations stop, and its sound")
u.State.activeSlot = 1 u.changed()
check(#u.sent == 2 and not u.State.isReloading, "back again: no reload, and nothing more to say")
u = you()
u.changed() u.begin() u.State.slots[2] = nil u.changed()
check(u.State.isReloading and #u.sent == 1, "something else you carry changes: the reload goes on")
u.State.slots[1] = nil u.changed()
check(not u.State.isReloading and u.sent[2] and u.sent[2][3] == "cancel", "the gun dropped: over")

-- ---- the reload key, with nothing to reload: a look at it ----
local function press(ammo, reserve, class, more)
	local w = you()
	w.State.slots[1].class = class or "rifle"
	w.changed()
	w.State.currentAmmo, w.State.reserveAmmo = ammo, reserve
	for k, v in pairs(more or {}) do w.State[k] = v end
	return w.press(GUNS[class or "rifle"]), w
end
GUNS.knife = { name = "knife", magSize = math.huge }
GUNS.stick = { name = "stick" }
check(press(3, 90) == "reload", "rounds gone and some left: it reloads")
check(press(30, 90) == "inspect", "a full magazine: you look at it")
check(press(12, 0) == "inspect" and press(0, 0) == "inspect", "no rounds left to put in: the same")
check(press(math.huge, 0, "knife") == "inspect" and press(0, 0, "stick") == "inspect", "a knife, a thing that takes none")
check(press(30, 90, nil, { equipEndTime = 9 }) == "inspect", "still coming out: kept until it is")
check(press(3, 90, nil, { equipEndTime = 9 }) == "nothing", "but a reload is not")
local _, w = press(3, 90)
check(w.press(GUNS.rifle) == "reload" and not w.State.inspectRequested and #w.sent == 1, "again while it reloads: nothing more")

print(("reload and swap: %d checks, %d failed"):format(n, bad))
os.exit(bad == 0 and 0 or 1)
