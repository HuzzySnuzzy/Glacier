-- tools/test_padoverlay.lua: a game mode's own d-pad over yours (Player/Input,
-- AN OVERLAY; Zombies' Pad): the real code, outside Roblox. Run by
-- tools/check_place.py; prints FAIL: lines.
--   lua5.1 tools/test_padoverlay.lua <repo root>
local root = arg[1] or "."
local packAt = dofile((arg[1] or ".") .. "/tools/pack_there.lua")
local bad, n = 0, 0
local function check(ok, what) n = n + 1 if not ok then bad = bad + 1 print("FAIL: " .. what) end end
local function read(p) local f = assert(io.open(root .. "/src/" .. p)) local s = f:read("*a") f:close() return s end
local function cut(s, from, to)
	local a = s:find(from, 1, true) assert(a, from)
	local _, b = s:find(to, a, true) assert(b, to)
	return s:sub(a, b)
end
table.clear = function(t) for k in pairs(t) do t[k] = nil end end
local src = read("ServerScriptService/Glacier1/Player/Input.luau")
local code = table.concat({
	"local Input, COMMANDS, SYNCED, RELEASED = {}, {}, 0, 0",
	"local Config, ZOOM, LOOSE = {}, false, true local ZoomCam = { On = function() return ZOOM end } local FreeLook = { Allowed = function() return ZOOM and LOOSE end }",
	cut(src, "local DEFAULT_BINDS = {", "\n}\n"),
	"local normalizeKey = function(k) return string.lower(k) end",
	cut(src, "local GAMEPAD_DEFAULTS = {", "\n}\n"),
	cut(src, "local function isPadKey(keyName)", "\nend\n"),
	"local binds, vehicleBinds = {}, {}",
	"local BIND_SETS, activeSet = { player = binds, vehicle = vehicleBinds }, 'player'",
	"local function tableFor(c) return c:sub(1, 2) == '+v' and vehicleBinds or binds end",
	cut(src, "local overlay = nil", "return overlaid[keyName] or binds[keyName]\nend\n"),
	"local function syncActionBindings() layOver() SYNCED = SYNCED + 1 end",
	"local function releaseHardwareButtons() RELEASED = RELEASED + 1 end",
	cut(src, "function Input.Overlay(map)", "\nend\n"),
	cut(src, "function Input.GetKeysFor(command, own)", "\nend\n"),
	"return { Input = Input, binds = binds, vehicle = vehicleBinds, commandFor = commandFor, sync = syncActionBindings,",
	"	loose = function(on) LOOSE = on end, zoom = function(on, stick) ZOOM = on Config.cl_camera_zoom_stick = stick end, context = function(c) activeSet = c end, counts = function() return SYNCED, RELEASED end }",
}, "\n")
local t = assert(loadstring(code, "=overlay"))()
-- (Zombies' own where the pack is there; as it was when it moved out, where it is not.)
local pad = packAt("Zombies") and read(packAt("Zombies"):sub(5) .. "/Systems/Zombies/Pad.luau"):match("Pad%.OVERLAY = (%b{})")
	or [[ { dpadup = "+zombies_card", dpaddown = "zombies_shield", dpadright = "zombies_gear", dpadleft = "zombies_item" } ]]
local OVERLAY = assert(loadstring("return " .. pad))()
local b, Input, go = t.binds, t.Input, t.commandFor
local function ship() table.clear(b) for k, v in pairs({ dpadup = "+showscores", dpaddown = "drop", dpadright = "thirdperson", z = "+zombies_card", tab = "+showscores" }) do b[k] = v end t.sync() end

ship()
check(go("dpadup") == "+showscores", "the engine's own first")
Input.Overlay(OVERLAY)
local _, let = t.counts()
check(let == 1, "what was held is let go")
check(go("dpadup") == "+zombies_card" and go("dpaddown") == "zombies_shield" and go("dpadright") == "zombies_gear" and go("dpadleft") == "zombies_item", "all four are the mode's")
check(b.dpadup == "+showscores" and b.dpaddown == "drop", "your binds are not touched")
check(table.concat(Input.GetKeysFor("+zombies_card"), " ") == "dpadup z", "a prompt names it")
check(table.concat(Input.GetKeysFor("+showscores"), " ") == "tab", "and not the one under it")
check(table.concat(Input.GetKeysFor("+showscores", true), " ") == "dpadup tab" and table.concat(Input.GetKeysFor("+zombies_card", true), " ") == "z", "your own, for the Controls menu")
check(go("z") == "+zombies_card" and go("tab") == "+showscores", "keys as they were")
b.dpadup = "buy ammo" t.sync()
check(go("dpadup") == "buy ammo", "a button you chose for something stays yours")
ship() b.buttonl1 = "+zombies_card" t.sync()
check(go("dpadup") == "+showscores" and go("buttonl1") == "+zombies_card" and go("dpaddown") == "zombies_shield", "and one on another button leaves its own")
ship()
check(go("dpadleft") == "zombies_item", "one with nothing on it")
t.vehicle.dpadup = "+vthrottle" t.context("vehicle")
check(go("dpadup") == "+vthrottle", "driving comes first") t.context("player")
Input.Overlay(nil)
check(go("dpadup") == "+showscores" and go("dpaddown") == "drop" and #Input.GetKeysFor("zombies_gear") == 0, "the mode over: as they were")
Input.Overlay({ q = "x", dpadup = 5 })
check(go("q") == nil and go("dpadup") == "+showscores", "a controller's buttons only")
-- THE CAMERA'S ZOOM on the right stick pressed in, where a mode has it on, over the melee.
ship() b.buttonr3, b.v = "+melee", "+melee" t.sync()
check(go("buttonr3") == "+melee", "no zoom: the melee")
t.zoom(true) t.sync()
check(go("buttonr3") == "zoomlevel" and go("v") == "+melee" and b.buttonr3 == "+melee", "zoom: R3 is the camera's, V the melee's")
Input.Overlay(OVERLAY)
check(go("buttonr3") == "zoomlevel" and go("dpadup") == "+zombies_card", "with a mode's own d-pad as well")
Input.Overlay({ buttonr3 = "mine" }) check(go("buttonr3") == "mine", "unless the mode wants it") Input.Overlay(nil)
t.zoom(true, false) t.sync() check(go("buttonr3") == "+melee", "turned off: the melee")
t.zoom(true) b.buttonr3 = "+duck" t.sync() check(go("buttonr3") == "+duck", "yours, if you put something on it")
ship() b.buttonr3, b.buttonl1 = "+melee", "zoomlevel" t.sync() check(go("buttonr3") == "+melee", "or the zoom somewhere else")
-- CTRL LOCKS THE CAMERA where it comes loose, over what Ctrl does as shipped: the dive.
ship() b.ctrl = "dive" t.zoom(true) t.sync()
check(go("ctrl") == "camlock" and b.ctrl == "dive", "zoom: Ctrl is the camera's lock")
check(table.concat(Input.GetKeysFor("camlock"), " ") == "ctrl", "a prompt names it")
t.loose(false) t.sync() check(go("ctrl") == "dive", "always locked: the dive")
t.loose(true) b.ctrl = "+duck" t.sync() check(go("ctrl") == "+duck", "yours, if you put something on it")
b.ctrl, b.x = "dive", "camlock" t.sync() check(go("ctrl") == "dive" and go("x") == "camlock", "or the lock somewhere else")
b.x, b.buttonl1 = nil, "camlock" t.sync() check(go("ctrl") == "camlock" and go("buttonl1") == "camlock", "on a controller's button as well as Ctrl")
t.zoom(false) t.sync() check(go("ctrl") == "dive", "no zoom: the dive") ship() t.sync()
-- A PROFILE FROM BEFORE inspect went onto the reload key: F and d-pad left are free.
do
	local k = {}
	local I = {
		UnbindAll = function() table.clear(k) end, ApplyPadDefaults = function() end, Bind = function(key, c) k[key] = c end, Unbind = function(key) k[key] = nil end, GetBind = function(key) return k[key] end,
		GetKeysFor = function(c) local l = {} for key, v in pairs(k) do if v == c then l[#l + 1] = key end end return l end,
	}
	local body = cut(src, "function Input.LoadBindings(data)", "\nend\n")
	setfenv(assert(loadstring(body)), setmetatable({ Input = I, binds = k, extraDefaults = {}, applyExtraDefault = function() end, DEFAULT_BINDS = {}, GAMEPAD_DEFAULTS = {},
		setOf = function() return "player" end, isPadKey = function(key) return key:find("button") ~= nil or key:find("dpad") ~= nil end, activeSet = "player" }, { __index = _G }))()
	local function load_(v, player) I.LoadBindings({ v = v, player = player, vehicle = {} }) return k end
	load_(3, { f = "+lookatweapon", dpadleft = "+lookatweapon", r = "+reload", v = "+melee", buttonr3 = "+melee" })
	check(k.f == nil and k.dpadleft == nil and k.r == "+reload", "an old profile: both freed, reload where it was")
	load_(3, { f = "flashlight", i = "+lookatweapon", v = "+melee", buttonr3 = "+melee" })
	check(k.f == "flashlight" and k.i == "+lookatweapon", "a key you chose for it, or gave another command, is left alone")
	load_(4, { f = "+lookatweapon", v = "+melee", buttonr3 = "+melee" })
	check(k.f == "+lookatweapon", "put back on F since: stays")
end

print(("pad overlay: %d checks, %d failed"):format(n, bad))
os.exit(bad == 0 and 0 or 1)
