-- tools/test_stance.lua: THE STANCE KEY: C on a keyboard as Circle on a controller -- a tap
-- crouches or stands, held it goes prone, sprinting it dives, in the air it is the
-- crouch-jump (Player/Input's key, Player/Physics's rules); and X given back. The real code,
-- outside Roblox. Run by tools/check_place.py; prints FAIL: lines.
--   lua5.1 tools/test_stance.lua <repo root>

local root = arg[1] or "."
local bad, n = 0, 0
local function check(ok, what) n = n + 1 if not ok then bad = bad + 1 print("FAIL: " .. what) end end
local function read(p) local f = assert(io.open(root .. "/src/" .. p)) local s = f:read("*a") f:close() return s end
local function cut(s, from, to, keep)
	local a, a2 = s:find(from, 1, true) assert(a, from)
	local b, b2 = s:find(to, a2, true) assert(b, to)
	return s:sub(keep and a or a2 + 1, keep and b2 or b - 1)
end
local src = read("ServerScriptService/Glacier1/Player/Input.luau")
local phys = read("ServerScriptService/Glacier1/Player/Physics.luau")

local LAST, TOUCH = "Keyboard", false
local function world(values)
	local State = { gameTime = 10, isGrounded = true, isSprinting = false }
	local Config = setmetatable(values or {}, { __index = { mv_crouchHold = true, mv_crouchStance = true, mv_canProne = true, mv_proneHoldTime = 0.4, mv_diveHoldTime = 0.12 } })
	local env = setmetatable({ State = State, Config = Config, Touch = { InUse = function() return TOUCH end },
		UserInputService = { GetLastInputType = function() return "Enum.UserInputType." .. LAST end } }, { __index = _G })
	local keys = setfenv(assert(loadstring([[
		local buttonSources, buttonDown = {}, {}
		local applyPressInner
	]] .. cut(src, "local function diveReady()", "\nend\n", true) .. "\n" .. cut(src, "local pressedBy = nil", "local function applyPressInner(name)", true):gsub("local function applyPressInner%(name%)$", "") .. [[
		function applyPressInner(name)
			if name == "+duck" then]] .. cut(src, '	elseif name == "+duck" then', '	elseif name == "+speed" then') .. [[
			end
		end
		local function applyRelease(name)
			if name == "+duck" then]] .. cut(src:sub((src:find("local function applyRelease(name)", 1, true))), '	elseif name == "+duck" then', '	elseif name == "+speed" then') .. [[
			end
		end
		local function applyPress(name) applyPressInner(name) end
	]] .. cut(src, "local function buttonPress(cmd, source)", "\nend\n", true) .. cut(src, "local function buttonRelease(cmd, source, silent)", "\nend\n", true) .. [[
		return { down = function(by) buttonPress("+duck", by or "action") end, up = function(by) buttonRelease("+duck", by or "action") end }
	]], "=input")), env)()
	-- Physics's own rules for it, a tick at a time; then what it makes of wantsStand.
	local tick = setfenv(assert(loadstring("local downed = false\nreturn function()\n"
		.. cut(phys, "	local diveHold = tonumber(Config.mv_diveHoldTime) or 0.12", "\n	-- PRONE NEEDS THE GROUND.", true):gsub("%-%- PRONE NEEDS THE GROUND%.$", "")
		.. "\nif State.wantsStand then State.isCrouching, State.isProne, State.wantsStand = false, false, false end\nend", "=physics")), env)()
	local w = { State = State, down = keys.down, up = keys.up }
	function w.go(s) for _ = 1, math.max(1, math.floor(s * 60 + 0.5)) do State.gameTime = State.gameTime + 1 / 60 tick() if State.diveRequested then State.dived, State.diveRequested = true, false end end end
	function w.how() return State.isProne and "prone" or State.isCrouching and "crouched" or "standing" end
	function w.tap(s, by) keys.down(by) w.go(s or 0.1) keys.up(by) w.go(0.05) return w.how() end
	return w
end

for _, device in ipairs({ "Keyboard", "Gamepad1", "Touch" }) do
	LAST, TOUCH = device, device == "Touch"
	local w = world()
	local tag = " (" .. device .. ")"
	check(w.tap() == "crouched", "a tap crouches" .. tag) w.go(3) check(w.how() == "crouched", "and it stays" .. tag)
	check(w.tap() == "standing", "another stands" .. tag)
	w.down() w.go(0.3) check(w.how() == "standing", "held, not yet" .. tag) w.go(0.2) check(w.how() == "prone", "held 0.4 s: prone" .. tag)
	w.go(1) w.up() w.go(0.5) check(w.how() == "prone", "let go, still prone" .. tag)
	check(w.tap() == "crouched", "from prone a tap crouches" .. tag)
	w.down() w.go(0.6) w.up() w.go(0.1) check(w.how() == "prone", "crouched, held: prone" .. tag)
	check(w.tap() == "crouched" and w.tap() == "standing", "and all the way up again" .. tag)
	w.State.isSprinting = true
	w.down() w.go(0.05) w.up() w.go(0.05) check(w.how() == "crouched" and not w.State.dived, "sprinting, a tap is still a crouch" .. tag)
	w.tap() w.down() w.go(0.2) check(w.State.dived == true, "held: a dive" .. tag) w.go(0.6) w.up() w.go(0.1)
	check(w.how() == "standing", "whose release changes nothing here" .. tag)
	w = world({ mv_canProne = false }) w.down() w.go(1) check(w.how() == "standing") w.up() w.go(0.1) check(w.how() == "crouched", "no prone in this game: it crouches" .. tag)
end

LAST, TOUCH = "Keyboard", false
-- ---- the crouch-jump, on a keyboard
local w = world()
w.State.isGrounded, w.State.isJumping = false, true
w.down() w.go(0.02) check(w.how() == "crouched" and w.State.cIsHeld, "in the air: tucked at once") w.go(0.6) check(w.how() == "crouched" and not w.State.isProne, "for as long as it is held")
w.State.isGrounded, w.State.isJumping = true, false w.go(0.2) check(w.how() == "crouched", "landed, still held") w.up() w.go(0.05) check(w.how() == "standing" and not w.State.cIsHeld, "let go: up")
w.State.isGrounded = false w.down() w.go(0.1) w.up() w.go(0.05) check(w.how() == "crouched", "a quick tap in the air: you land crouched") w.State.isGrounded = true
check(w.tap() == "standing", "and the next stands you up")
w.down() w.go(0.05) w.State.isGrounded, w.State.isJumping = false, true w.go(0.5)
check(w.how() == "crouched" and w.State.cIsHeld and not w.State.isProne, "pressed with the jump: tucked, never prone") w.up() w.go(0.05) check(w.how() == "standing")
w = world() w.State.isGrounded = false w.down() w.go(0.3) w.State.landLockUntil, w.State.landLockWasCrouching = 1, true w.up()
check(w.State.landLockWasCrouching == false, "let go while a hard landing holds you: not down for good")
for _, where in ipairs({ "noclip", "ufoFlying", "onLadder" }) do
	w = world() w.State[where] = true w.down() w.go(1) check(w.State.cIsHeld == true and not w.State.isProne, where .. ": held, going down") w.up() check(w.State.cIsHeld == false)
end

-- ---- the wheel and the console say crouch, and mean it
for _, by in ipairs({ "scroll:Down", "console" }) do
	w = world() w.down(by) w.go(1) check(w.how() == "crouched", by .. ": crouched while it lasts") w.up(by) w.go(0.05) check(w.how() == "standing", by .. ": and up")
end

-- ---- turned off: as it was
w = world({ mv_crouchStance = false }) w.down() w.go(1) check(w.how() == "crouched", "off: held to crouch") w.up() w.go(0.05) check(w.how() == "standing")
w = world({ mv_crouchStance = false, mv_crouchHold = false }) check(w.tap(1) == "crouched" and w.tap(1) == "standing", "off: or toggled")

-- ---- X is free, for new players and for saved keys
local defaults = cut(src, "local DEFAULT_BINDS = {", "\n}\n")
check(defaults:find('{ "c", "+duck" }', 1, true) and not defaults:find('"x"', 1, true) and not defaults:find('"prone"', 1, true), "C is stance; nothing on X, no key only for prone")
local function load(saved)
	local binds = {}
	local I = { UnbindAll = function() end, Bind = function(k, c) binds[k] = c end, Unbind = function(k) binds[k] = nil end, GetBind = function(k) return binds[k] end, GetKeysFor = function() return { "k" } end, ApplyPadDefaults = function() end }
	setfenv(assert(loadstring(cut(src, "function Input.LoadBindings(data)", "\nend\n", true))), setmetatable({ Input = I, binds = binds, extraDefaults = {}, applyExtraDefault = function() end, DEFAULT_BINDS = {}, GAMEPAD_DEFAULTS = {}, setOf = function() return "player" end }, { __index = _G }))()
	I.LoadBindings(saved) return binds
end
check(load({ v = 4, player = { c = "+duck", x = "prone" } }).x == nil, "a profile from before: X is freed")
check(load({ c = "+duck", x = "prone" }).x == nil, "the oldest kind too")
check(load({ v = 4, player = { c = "+attack", x = "prone" } }).x == "prone", "not if C is not your crouch key")
check(load({ v = 4, player = { c = "+duck", x = "noclip" } }).x == "noclip", "nor what you put there yourself")
check(load({ v = 5, player = { c = "+duck", x = "prone" } }).x == "prone", "nor prone, put back since")
check(src:find("local BINDS_VERSION = 5", 1, true), "once")
print(("stance: %d ok, %d bad"):format(n - bad, bad))
if bad > 0 then os.exit(1) end
