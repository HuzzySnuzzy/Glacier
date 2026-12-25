-- One round at a time (Reload.IsShell): what plays, when, and that the server
-- loads in step. The real functions of Player/Weapons and WeaponServer.
-- Run: lua5.1 tools/test_shellreload.lua .
local root = arg[1] or "."
local bad, n = 0, 0
local function check(ok, what)
	n = n + 1
	if not ok then bad = bad + 1 print("FAIL: " .. what) end
end
local function read(p) local f = assert(io.open(root .. "/" .. p)) local s = f:read("*a") f:close() return s end
local function lift(src, name, env)
	local a = assert(src:find("local function " .. name .. "(", 1, true), name)
	local b = assert(src:find("\nend\n", a, true))
	local body = src:sub(a, b + 4):gsub("([%w%.]+) %+= ([^\n]+)", "%1 = %1 + %2")
	local fn = assert(loadstring(body .. "\nreturn " .. name))
	return setfenv(fn, setmetatable(env, { __index = _G }))()
end
typeof = function(v) return type(v) end
math.clamp = math.clamp or function(v, a, b) return math.max(a, math.min(b, v)) end
local Reload = assert(loadstring(read("src/ReplicatedStorage/GlacierModules/Reload.luau")))()
local client, server = read("src/ServerScriptService/Glacier1/Player/Weapons.luau"), read("src/ServerScriptService/Glacier1/WeaponServer.server.luau")

local GUN = { name = "Trench", magSize = 7, reloadStyle = "shell", reloadStartTime = 0.4, shellTime = 0.5, reloadFinishTime = 0.35 }
local ANIMS = { ReloadStart = true, ReloadShell = true, ReloadEnd = true }
local TICK = 1 / 60

-- The client's reload from `ammo` with `reserve` left, the trigger pulled at
-- `pull`: { { what, when } }, and how it ended.
local function reload(ammo, reserve, pull)
	local played, told = {}, nil
	local State = { gameTime = 0, currentAmmo = ammo, reserveAmmo = reserve, activeSlot = 1, isReloading = true, reloadCap = Reload.Cap(GUN, ammo) }
	local start, each = Reload.ShellTimes(GUN)
	State.shellReload = { nextAt = start, each = each, loaded = 0 }
	table.insert(played, { "ReloadStart", 0 })
	local env = { State = State, Reload = Reload, Players = {}, Inventory = { Active = function() return {} end, Push = function() end, Pull = function() end },
		Visuals = { PlayAnim = function(name) table.insert(played, { name, State.gameTime }) return 1 end },
		Sounds = { Push = function() end }, hasAnim = function(_, name) return ANIMS[name] end, resetRecoil = function() end,
		ReloadWeapon = { FireServer = function(_, _, _, what, count) told = { what, count } end },
		takeReserve = function(_, need) local t = math.min(need, State.reserveAmmo) State.reserveAmmo = State.reserveAmmo - t return t end }
	env.endShellReload = lift(client, "endShellReload", env)
	local step = lift(client, "stepShellReload", env)
	for _ = 1, 60 * 12 do
		State.gameTime = State.gameTime + TICK
		if not State.isReloading then break end
		step(GUN, pull ~= nil and State.gameTime >= pull)
	end
	return played, State, told
end
local function names(played) local t = {} for _, p in ipairs(played) do t[#t + 1] = (p[1]:gsub("Reload", "")) end return table.concat(t, " ") end
-- How long each animation had before the next began.
local function held(played, i) return played[i + 1][2] - played[i][2] end

for short = 1, 7 do
	local played, State = reload(7 - short, 28)
	check(names(played) == "Start" .. (" Shell"):rep(short) .. " End", short .. " to load plays " .. names(played))
	for i = 2, #played - 1 do
		check(math.abs(held(played, i) - 0.5) < 0.04, ("%d to load: shell %d had %.2f s"):format(short, i - 1, held(played, i)))
	end
	check(State.currentAmmo == 7 and State.reserveAmmo == 28 - short, short .. " to load: all of them in, and no more")
	check(not State.isReloading and State.shellReload == nil, short .. " to load: over")
	check(math.abs(played[#played][2] - (0.4 + 0.5 * short)) < 0.05, short .. " to load takes as long as the balance sheet says")
end
local played, State = reload(3, 2)
check(names(played) == "Start Shell Shell End" and State.currentAmmo == 5, "out of rounds: the last of those has its time too")
check(math.abs(held(played, 3) - 0.5) < 0.04, "and it is the same time")
GUN.chamber = true
played, State = reload(7, 28)
check(names(played) == "Start Shell End" and State.currentAmmo == 8, "one more, with a round chambered")
GUN.chamber = nil
-- The trigger still stops it at once, the last round's time too.
local told
played, State, told = reload(6, 28, 0.6)
check(names(played) == "Start Shell End" and played[3][2] < 0.65, "a pull as the last goes in does not wait for it")
check(told and told[1] == "stop" and told[2] == 1 and State.currentAmmo == 7, "the server is told, and the round is in")
check(State.nextFireTime < 0.6 + 0.35 + 0.05, "and it can fire as soon after as from any other")

-- THE SERVER, by the same clock.
local function serve(ammo, reserve)
	local at, session, item, ended = 0, {}, { ammo = ammo }, nil
	local env = { Reload = Reload, Registry = {}, Inventory = { SlotIndex = function() end },
		GameClock = { Wait = function(t) at = at + t end }, task = { spawn = function(f) f() end },
		reloadItem = function() return item, nil, true end,
		loadOne = function() if reserve <= 0 then return false end reserve = reserve - 1 item.ammo = item.ammo + 1 return true end,
		endShell = function() ended = at session.shellReload = nil end }
	lift(server, "startShell", env)(1, session, GUN, "Trench", 1, Reload.Cap(GUN, ammo))
	return item.ammo, ended
end
for short = 1, 7 do
	local ammo, ended = serve(7 - short, 28)
	local mine = reload(7 - short, 28)
	check(ammo == 7 and math.abs(ended - mine[#mine][2]) < 0.05, ("%d to load: the server is done at %.2f, you at %.2f"):format(short, ended, mine[#mine][2]))
end
local ammo, ended = serve(3, 2)
check(ammo == 5 and math.abs(ended - 1.4) < 0.01, "and out of rounds")

print(("shell reload: %d checks, %d failed"):format(n, bad))
os.exit(bad == 0 and 0 or 1)
