-- tools/test_press.lua: ONE PRESS DOES ONE THING (GlacierModules/Press): a menu that closes
-- on B, the menu under it, and the game's own keys, all listening to the same press; A on its
-- way up; the left stick. The real code, outside Roblox. Run by tools/check_place.py; prints
-- FAIL: lines.   lua5.1 tools/test_press.lua <repo root>

local root = arg[1] or "."
local packAt = dofile((arg[1] or ".") .. "/tools/pack_there.lua")
local bad, n = 0, 0
local function check(ok, what) n = n + 1 if not ok then bad = bad + 1 print("FAIL: " .. what) end end
local function read(p) local f = assert(io.open(root .. "/src/" .. p)) local s = f:read("*a") f:close() return s end
local function cut(s, from, to, keep)
	local a, a2 = s:find(from, 1, true) assert(a, from)
	local b, b2 = s:find(to, a2, true) assert(b, to)
	return s:sub(keep and a or a2 + 1, keep and b2 or b - 1)
end
local function run(code, env) return setfenv(assert(loadstring((code:gsub("([%w_%.]+) %+= ([^\n]+)", "%1 = %1 + (%2)")), "=test")), setmetatable(env or {}, { __index = _G }))() end

-- ---- Roblox, as far as this needs it
local clock, later = 100, {}
os.clock = function() return clock end
local function signal() local s = { list = {} } function s:Connect(f) table.insert(self.list, f) return { Disconnect = function() for i, g in ipairs(self.list) do if g == f then table.remove(self.list, i) return end end end } end
	function s:Fire(...) for _, f in ipairs({ unpack(self.list) }) do f(...) end end return s end
local function enum(kind) return setmetatable({}, { __index = function(t, k) local v = { Name = k, kind = kind } rawset(t, k, v) return v end }) end
Enum = { KeyCode = enum("KeyCode"), UserInputType = enum("UserInputType") }
local K, T = Enum.KeyCode, Enum.UserInputType
local waits = {}
task = {
	delay = function(s, f) table.insert(later, { clock + s, f }) end,
	spawn = function(f) local co = coroutine.create(f) assert(coroutine.resume(co)) if coroutine.status(co) ~= "dead" then table.insert(waits, co) end end,
	wait = function() coroutine.yield() end,
}
local down = {}
local uis = { InputBegan = signal(), InputEnded = signal(), InputChanged = signal(),
	IsGamepadButtonDown = function(_, _, kc) return down[kc] == true end, IsKeyDown = function(_, kc) return down[kc] == true end }
game = { GetService = function() return uis end }
local Press = run(read("ReplicatedStorage/GlacierModules/Press.luau"))
local function frame(dt)
	clock = clock + (dt or 1 / 60)
	local due = later later = {}
	for _, d in ipairs(due) do if d[1] <= clock then d[2]() else table.insert(later, d) end end
	local cos = waits waits = {}
	for _, co in ipairs(cos) do assert(coroutine.resume(co)) if coroutine.status(co) ~= "dead" then table.insert(waits, co) end end
end
local function frames(k) for _ = 1, k do frame() end end
local function pad(k) return { KeyCode = K[k], UserInputType = T.Gamepad1 } end
local function hit(k) down[K[k]] = true uis.InputBegan:Fire(pad(k)) end
local function letGo(k) down[K[k]] = nil uis.InputEnded:Fire(pad(k)) end

-- ---- the rule
hit("ButtonB")
check(Press.Take(pad("ButtonB")) and not Press.Take(pad("ButtonB")) and Press.Used(pad("ButtonB")), "the first has it, nobody after")
check(Press.Take(pad("ButtonA")) and not Press.Used(pad("ButtonX")), "that button only")
frames(20) check(Press.Used(pad("ButtonB")), "for as long as it is down")
letGo("ButtonB") check(not Press.Used(pad("ButtonB")) and Press.UsedKey(K.ButtonB), "let go, the next press is a new one; its action may still come, late")
check(Press.Take(pad("ButtonB")), "pressed again: again") letGo("ButtonB") frames(6)
check(not Press.UsedKey(K.ButtonB), "and that is over too")
Press.Take(pad("ButtonB")) clock = clock + 2 check(Press.Take(pad("ButtonB")), "a release that never came does not kill the button")
letGo("ButtonB") letGo("ButtonA") frames(10)
local click = { KeyCode = K.Unknown, UserInputType = T.MouseButton1 }
check(Press.Take(click) and Press.Used(click) and not Press.Used({ KeyCode = K.Unknown, UserInputType = T.MouseButton2 }), "a mouse button is its own")
uis.InputEnded:Fire(click) frames(10)

-- ---- A on its way up
local ran = 0
Press.WhenUp(function() ran = ran + 1 end) check(ran == 1, "nothing held: at once")
down[K.ButtonA] = true Press.WhenUp(function() ran = ran + 1 end) frames(30) check(ran == 1, "A held: not yet")
down[K.ButtonA] = nil frames(3) check(ran == 2, "up: now, once")

-- ---- the stick
local function push(x, y, ...) return Press.Stick({ Position = { X = x, Y = y } }, ...) end
check(select(2, push(-1, 0, true)) == "left" and select(2, push(-0.9, 0, true)) == nil, "one step a push")
check(select(2, push(-0.8, 0, true)) == nil, "the menu under it: the same push, no step") push(0, 0, true)
check(push(0, 1, true) == "up" and push(0, -1, true) == "down") push(0, 0, true)
push(0, 1, false) check(push(0, 0.95, true) == nil, "walking forward as a menu opens moves no cursor") push(0, 0, true)
Press.Own() push(0, 1, false) check(push(0, 1, true) == "up", "a menu that is not on top does not eat the push of the one that is") push(0, 0, true) frames(10)

-- =====================================================================
-- THREE THAT LISTEN: a settings panel, a menu under it, the game
-- =====================================================================
local src = read("ServerScriptService/Glacier1/Player/Input.luau")
local screens = read("ReplicatedStorage/GlacierModules/MenuScreen.luau")
local env = { UserInputService = uis, Press = Press, Typing = { Now = function() return false end }, table = setmetatable({ clear = function(t) for k in pairs(t) do t[k] = nil end end }, { __index = table }) }
local log = {}
local function said() local s = table.concat(log, " ") log = {} return s end
env.log = log
env.say = function(w) table.insert(log, w) end
local Input = run([[
	local conns, claims, rawPadHeld, buttonSources, buttonDown, scrollPulse, actionBindings, actions = {}, {}, {}, {}, {}, {}, {}, {}
	local modalActive, pressedBy = false, nil
	local COMMANDS = { ["+duck"] = { button = true }, togglemenu = { modalPassthrough = true }, smith = { exec = true, modalPassthrough = true }, ["+jump"] = { button = true }, nextgun = {} }
	local BINDS = { buttonb = "+duck", buttonselect = "togglemenu", buttona = "+jump", n = "smith", buttony = "nextgun" }
	local Input = { ActionPressed = { Fire = function() end } }
	local Config = { Commands = { smith = true }, Exec = function() Input.smith() return true end }
	local context = {}
	local function replyTo() end local function execLine() end
	local function rawOnly() return false end
	local function keyCodeFor(input) return input.KeyCode end
	local function keyNameFor(kc) return string.lower(kc.Name) end
	local function commandFor(k) return BINDS[k] end
	local function applyPress(c) if Input.on[c] then Input.on[c]() else say(c) end end
	local function applyRelease(c) say("-" .. string.gsub(c, "^%+", "")) end
	local Instance = { new = function() local function sig() return { Connect = function(s, f) s.f = f end } end return { Pressed = sig(), Released = sig() } end }
	local Enum = setmetatable({ InputActionType = { Bool = 1 } }, { __index = Enum })
	Input.on = {}
]] .. cut(src, "local function buttonPress(cmd, source)", "\n--=====================================================================", true)
	.. "\n" .. cut(src, "local lastFired = {}", "\nend\n\n-- A bound key going down", true):gsub("%-%- A bound key going down$", "")
	.. "\n" .. cut(src, "local function dispatchDown(cmd, source)", "\nend\n", true) .. "\n" .. cut(src, "local function dispatchUp(cmd, source)", "\nend\n", true)
	.. "\nlocal " .. cut(src, "function makeAction(cmd, def)", "\nend\n", true)
	.. "\n" .. cut(src, "local function bindRawDispatch()", "\nend\n", true) .. "\n" .. cut(src, "local function bindModalPassthrough()", "\nend\n", true) .. [[

	for cmd, def in pairs(COMMANDS) do makeAction(cmd, def) end
	for key, cmd in pairs(BINDS) do for _, kc in ipairs({ "ButtonB", "ButtonSelect", "ButtonA", "N", "ButtonY" }) do
		if string.lower(kc) == key then table.insert(actionBindings[cmd], { KeyCode = Enum.KeyCode[kc] }) end end end
	bindModalPassthrough() bindRawDispatch()
	Input.modal = function(on) modalActive = on end
	Input.isModal = function() return modalActive end
	Input.action = function(cmd, up) local a = actions[cmd] if up then a.Released.f() else a.Pressed.f() end end
	return Input
]], env)

-- A menu as MenuScreen listens (its own function), and a panel over it as the settings do.
local KEYS = cut(screens, "local KEYS = {", "\n}\n", true)
local Screen = run("local RunService = { RenderStepped = { Connect = function() return { Disconnect = function() end } end } }\nlocal MenuScreen = {}\n" .. KEYS .. "\n" .. cut(screens, "function MenuScreen:listen()", "\nend\n", true) .. "\nreturn MenuScreen", env)
local under = setmetatable({ conns = {}, showing = false }, { __index = Screen })
local panel = { open = false }
function under:Live() return self.showing and not panel.open end
function under:act(what) table.insert(log, "menu:" .. what) if what == "back" then self.showing = false Input.modal(false) end end
local function listenPanel(first)
	local c c = uis.InputBegan:Connect(function(input)
		if not panel.open or input.KeyCode ~= K.ButtonB or not Press.Take(input) then return end
		panel.open = false table.insert(log, "panel:back")
	end)
	if first then table.insert(uis.InputBegan.list, 1, table.remove(uis.InputBegan.list)) end
	return c
end

-- Every order they may hear it in, with the game's action before, after, or late.
for _, order in ipairs({ "panel first", "menu first" }) do
	for _, when in ipairs({ "before", "after", "late", "never" }) do
		local tag = " (" .. order .. ", the action " .. when .. ")"
		local c1 = listenPanel(order == "panel first")
		under.conns = {} under:listen()
		if order == "menu first" then table.insert(uis.InputBegan.list, 1, table.remove(uis.InputBegan.list)) end
		local function press(k, cmd)
			down[K[k]] = true
			if when == "before" then Input.action(cmd) end
			uis.InputBegan:Fire(pad(k))
			if when == "after" then Input.action(cmd) end
			frame()
			if when == "late" then Input.action(cmd) end
			frames(4) letGo(k)
			if when ~= "never" then Input.action(cmd, true) end
			frames(10)
		end
		panel.open, under.showing = true, true Input.modal(true)
		press("ButtonB", "+duck") check(said() == "panel:back", "B leaves the settings, and only them" .. tag)
		press("ButtonB", "+duck") check(said() == "menu:back", "again: the menu, and you do not crouch" .. tag)
		press("ButtonB", "+duck") check(said() == "+duck -duck", "again: now it is crouch, once" .. tag)
		press("ButtonB", "+duck") check(said() == "+duck -duck", "and every time" .. tag)
		c1:Disconnect()
		for _, c in ipairs(under.conns) do c:Disconnect() end
	end
end

-- A key that opens a panel over the game and shuts it: never both.
for _, when in ipairs({ "before", "after", "late", "never" }) do
	for _, slow in ipairs({ 0, 0.05, 0.2 }) do
		local open, turns = false, 0
		Input.smith = function() open = not open turns = turns + 1 Input.modal(open) clock = clock + slow end   -- (slow: it builds itself)
		for i = 1, 4 do
			local kb = { KeyCode = K.N, UserInputType = T.Keyboard }
			down[K.N] = true
			if when == "before" then Input.action("smith") end
			uis.InputBegan:Fire(kb)
			if when == "after" then Input.action("smith") end
			frame() if when == "late" then Input.action("smith") end
			frames(8) down[K.N] = nil uis.InputEnded:Fire(kb) frames(5)
			check(turns == i and open == (i % 2 == 1), ("one press, one turn (%s, %.2f s to build): %d after %d"):format(when, slow, turns, i))
		end
		Input.modal(false)
	end
end

-- ---- Roblox's own selection
local gp = read("ServerScriptService/Glacier1/Player/Gamepad.luau")
local gui = { GuiNavigationEnabled = true }
local Up = run([[local wasModal, selectAt = false, nil
	local function pickMenu() return "first" end
	local Gamepad = { UsingPad = function() return true end }
]] .. cut(gp, "local function updateMenus(modal)", "\nend\n", true) .. "\nreturn updateMenus", { GuiService = gui, Press = Press })
local function menus(k, modal) for _ = 1, k do frame() Up(modal) end end
down[K.ButtonA] = true menus(60, true) check(gui.SelectedObject == nil, "a menu A opened selects nothing while A is still down")
down[K.ButtonA] = nil menus(3, true) check(gui.SelectedObject == "first", "up: its first button")
gui.SelectedObject = nil for _ = 1, 60 do Press.Own() menus(1, true) check(gui.SelectedObject == nil, "never under a menu with its own cursor") end
menus(20, true) check(gui.SelectedObject == "first", "that one covered: selected again") menus(1, false) check(gui.SelectedObject == nil, "in play, nothing")

-- ---- everything that listens and leaves takes its press
for _, p in ipairs({ (packAt("Zombies") or "src/ServerStorage/Packs/Zombies"):sub(5) .. "/Systems/Zombies/Lobby.luau", "ServerScriptService/Glacier1/Player/GunsmithMenu.luau",
	"ServerScriptService/Glacier1/menu/Frame/Settings/menusettings.client.luau", "ReplicatedStorage/GlacierModules/MenuScreen.luau", "ServerScriptService/Glacier1/Player/FriendsMenu.luau" }) do
	if p:find("/Packs/", 1, true) and not packAt("Zombies") then else check(read(p):find("Press.Take(input)", 1, true), p .. " takes the press it acts on") end
end
print(("press: %d ok, %d bad"):format(n - bad, bad))
if bad > 0 then os.exit(1) end
