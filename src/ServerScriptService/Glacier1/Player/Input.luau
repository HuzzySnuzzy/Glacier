-- ModuleScript: Input
-- Source-style binding: a key maps to a COMMAND STRING, not to a named action.
-- `bind mwheeldown +duck` is the same mechanism as `bind x noclip`.
--
-- BUTTON COMMANDS carry a + prefix and come in pairs: +jump presses, -jump
-- releases. A button is held while ANY source holds it -- keyboard, wheel, or
-- the console -- so binding two keys to +duck, or holding C while the wheel
-- pulses, behaves the way you'd expect instead of the last release winning.
--
-- TWO DISPATCH PATHS, split by whether the command is one of ours:
--   known commands  -> InputAction/InputBinding. The sinking InputContext is
--                      what stops Roblox's own controller eating WASD.
--   everything else -> raw InputBegan into Config.Exec.
-- A key bound to an arbitrary command gets no InputBinding, so nothing can
-- fire down both paths.
--
-- Input only translates hardware into intent. Anything timed or stateful
-- belongs in Physics or Weapons.

local UserInputService = game:GetService("UserInputService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local GuiService = game:GetService("GuiService")

local Config = require(game:GetService("ReplicatedStorage"):WaitForChild("GlacierModules"):WaitForChild("Config"))
local State  = require(script.Parent.State)
local Inventory = require(game:GetService("ReplicatedStorage"):WaitForChild("GlacierModules"):WaitForChild("Inventory"))
local ButtonIcons = require(game:GetService("ReplicatedStorage"):WaitForChild("GlacierModules"):WaitForChild("ButtonIcons"))
local Typing = require(game:GetService("ReplicatedStorage"):WaitForChild("GlacierModules"):WaitForChild("Typing"))
local Press = require(game:GetService("ReplicatedStorage"):WaitForChild("GlacierModules"):WaitForChild("Press"))
local Gamepad = require(script.Parent.Gamepad)
local Touch = require(script.Parent.Touch)
local ZoomCam = require(script.Parent:WaitForChild("ZoomCam"))
local FreeLook = require(script.Parent:WaitForChild("FreeLook"))

local plr = Players.LocalPlayer
local cam = workspace.CurrentCamera

local MODAL_GUIS = { "Console", "menu" }

local Input = {}

-- Set by the console module so bound commands can answer into it. Without
-- this, output from a bind lands in the log rather than the console.
Input.Reply = nil

-- Same idea, for the other direction. Set by the console to its own dispatcher
-- so a bound line takes the same local/remote split a typed line does. Without
-- it, execLine below resolves in this VM only, and `bind f "give ak47"` dies as
-- an unknown command because give is registered on the SERVER -- the console
-- would have forwarded it.
Input.Exec = nil

local MOUSE_TYPE_TO_KEYCODE = {
	[Enum.UserInputType.MouseButton1] = Enum.KeyCode.MouseLeftButton,
	[Enum.UserInputType.MouseButton2] = Enum.KeyCode.MouseRightButton,
	[Enum.UserInputType.MouseButton3] = Enum.KeyCode.MouseMiddleButton,
}

-- A MOUSE'S SIDE BUTTONS (mouse4, mouse5), by whichever names this engine
-- version has for them -- looked up, not assumed, as indexing an enum item
-- that does not exist is an error.
local function enumItem(enum, names)
	for _, name in ipairs(names) do
		local ok, item = pcall(function() return enum[name] end)
		if ok and item then return item end
	end
	return nil
end
local SIDE_KEYS = {
	mouse4 = { "MouseX1", "MouseBackButton", "MouseButton4" },
	mouse5 = { "MouseX2", "MouseForwardButton", "MouseButton5" },
}
for name, keyNames in pairs(SIDE_KEYS) do
	local inputType = enumItem(Enum.UserInputType, { name == "mouse4" and "MouseButton4" or "MouseButton5" })
	local kc = enumItem(Enum.KeyCode, keyNames)
	if inputType and kc then MOUSE_TYPE_TO_KEYCODE[inputType] = kc end
end

-- Keys the InputAction system may not fire for: a mouse's own buttons past
-- the three it always knew (side buttons, by whatever name). Bound commands
-- on these are dispatched from the raw input instead (bindRawDispatch), and
-- get no InputBinding, so they never fire twice.
local function rawOnly(kc)
	if kc == Enum.KeyCode.MouseLeftButton or kc == Enum.KeyCode.MouseRightButton
		or kc == Enum.KeyCode.MouseMiddleButton then
		return false
	end
	return kc.Name:sub(1, 5) == "Mouse"
end

--=====================================================================
-- KEY NAMES
--=====================================================================
-- Source key names, so muscle memory and pasted configs work. Built from the
-- enum so every key is nameable, then overlaid with the short aliases.

local NAME_TO_KEY = {}   -- "mouse1" -> Enum.KeyCode
local KEY_TO_NAME = {}   -- Enum.KeyCode -> "mouse1"  (preferred spelling)

-- Wheel directions are not KeyCodes -- the engine reports the wheel as
-- UserInputType.MouseWheel with the direction in Position.Z -- so they live
-- alongside as pseudo-keys and are dispatched by the scroll layer.
local SCROLL_KEYS = { mwheelup = "Up", mwheeldown = "Down" }

-- Written as enum NAMES rather than values: not every KeyCode below exists on
-- every engine version, and indexing a missing one would error at require.
local ALIASES = {
	mouse1 = "MouseLeftButton", mouse2 = "MouseRightButton",
	mouse3 = "MouseMiddleButton",
	-- (mouse4, mouse5: SIDE_KEYS above, whichever name the engine has.)

	ctrl = "LeftControl", lctrl = "LeftControl", rctrl = "RightControl",
	shift = "LeftShift", lshift = "LeftShift", rshift = "RightShift",
	alt = "LeftAlt", lalt = "LeftAlt", ralt = "RightAlt",

	enter = "Return", escape = "Escape", space = "Space",
	backspace = "Backspace", tab = "Tab", capslock = "CapsLock",

	uparrow = "Up", downarrow = "Down", leftarrow = "Left", rightarrow = "Right",
	ins = "Insert", del = "Delete", pgup = "PageUp", pgdn = "PageDown",
	home = "Home", ["end"] = "End",

	semicolon = "Semicolon", comma = "Comma", period = "Period",
	slash = "Slash", backslash = "BackSlash", minus = "Minus", equal = "Equals",
	["["] = "LeftBracket", ["]"] = "RightBracket", ["'"] = "Quote",
	-- All four spell the console key. Roblox calls it Backquote; players call
	-- it tilde and type either glyph, and `bind ~ toggleconsole` should work.
	["`"] = "Backquote", ["~"] = "Backquote",
	backquote = "Backquote", tilde = "Backquote",

	["0"] = "Zero", ["1"] = "One", ["2"] = "Two", ["3"] = "Three",
	["4"] = "Four", ["5"] = "Five", ["6"] = "Six", ["7"] = "Seven",
	["8"] = "Eight", ["9"] = "Nine",

	-- A CONTROLLER, by the names printed on one. The canonical spelling is
	-- still Roblox's (buttonr2), which is what bindlist writes back.
	lt = "ButtonL2", rt = "ButtonR2", lb = "ButtonL1", rb = "ButtonR1",
	l2 = "ButtonL2", r2 = "ButtonR2", l1 = "ButtonL1", r1 = "ButtonR1",
	l3 = "ButtonL3", r3 = "ButtonR3",
	pad_a = "ButtonA", pad_b = "ButtonB", pad_x = "ButtonX", pad_y = "ButtonY",
	start = "ButtonStart", select = "ButtonSelect",
}

-- Which alias wins when several point at one key, and therefore what
-- bindlist and a settings menu display.
local PREFERRED = {
	MouseLeftButton = "mouse1", MouseRightButton = "mouse2",
	MouseMiddleButton = "mouse3", MouseX1 = "mouse4", MouseX2 = "mouse5",
	MouseBackButton = "mouse4", MouseForwardButton = "mouse5",
	MouseButton4 = "mouse4", MouseButton5 = "mouse5",
	LeftControl = "ctrl", LeftShift = "shift", LeftAlt = "alt",
	RightControl = "rctrl", RightShift = "rshift", RightAlt = "ralt",
	Return = "enter", Up = "uparrow", Down = "downarrow",
	Left = "leftarrow", Right = "rightarrow",
	Zero = "0", One = "1", Two = "2", Three = "3", Four = "4",
	Five = "5", Six = "6", Seven = "7", Eight = "8", Nine = "9",
}

do
	for _, item in ipairs(Enum.KeyCode:GetEnumItems()) do
		if item ~= Enum.KeyCode.Unknown then
			local lower = item.Name:lower()
			NAME_TO_KEY[lower] = item
			KEY_TO_NAME[item] = PREFERRED[item.Name] or lower
		end
	end

	for alias, enumName in pairs(ALIASES) do
		local ok, kc = pcall(function() return Enum.KeyCode[enumName] end)
		if ok and kc then NAME_TO_KEY[alias] = kc end
	end
	for alias, keyNames in pairs(SIDE_KEYS) do
		local kc = enumItem(Enum.KeyCode, keyNames)
		if kc then
			NAME_TO_KEY[alias] = kc
			KEY_TO_NAME[kc] = alias
		end
	end
end

-- Returns the canonical name, or nil if this isn't a bindable key.
local function normalizeKey(name)
	if type(name) ~= "string" then return nil end
	local lower = name:lower()
	if SCROLL_KEYS[lower] then return lower end
	local kc = NAME_TO_KEY[lower]
	return kc and KEY_TO_NAME[kc] or nil
end

local function keyNameFor(keyCode)
	return KEY_TO_NAME[keyCode]
end

Input.NormalizeKey = normalizeKey

--=====================================================================
-- COMMAND DEFINITIONS
--=====================================================================

-- button = true : a +/- pair. Held state, released when every source lets go.
-- button = false: fires once on press. No - variant.
--
-- Names follow Source/CS where the semantics match, so a pasted cfg lands
-- on the right thing.
local COMMANDS = {
	["+forward"]   = { order = 1,  label = "Move Forward", button = true },
	["+back"]      = { order = 2,  label = "Move Back",    button = true },
	["+moveleft"]  = { order = 3,  label = "Move Left",    button = true },
	["+moveright"] = { order = 4,  label = "Move Right",   button = true },

	["+jump"]  = { order = 5, label = "Jump",  button = true },
	-- keepOnModal: releasing these on modal enter would flip them in toggle
	-- mode, so the source set is dropped without running the release handler.
	["+duck"]  = { order = 6, label = "Crouch (tap) / Prone (hold)",  button = true, keepOnModal = true },
	-- Not keepOnModal, though they toggle too: their release handlers do
	-- nothing in toggle mode, so letting go on a menu opening is safe -- and
	-- in hold mode it is NEEDED, or a walk held while the menu opened stays
	-- on after it closes, with no key down.
	["+speed"]  = { order = 7, label = "Slow walk", button = true },
	-- Half-Life 2's sprint, under its own name: CS (and this engine) already
	-- call the walk key +speed, and a pasted CS cfg must still land on walk.
	["+sprint"] = { order = 7.5, label = "Sprint", button = true },

	["prone"] = { order = 8, label = "Prone", button = false },
	["dive"]  = { order = 9, label = "Dive",  button = false },

	["+attack"]  = { order = 10, label = "Fire",      button = true },
	["+attack2"] = { order = 11, label = "Alt Fire",  button = true },
	["+reload"]  = { order = 12, label = "Reload",    button = true },
	-- A quick swing with whatever is in your hands, as Call of Duty's knife
	-- (Player/Weapons starts it; MeleeServer finds what it hit).
	["+melee"]   = { order = 12.5, label = "Melee",   button = true },

	["thirdperson"] = { order = 16, label = "Third Person", button = false },
	-- Must survive modal or the console can be opened and never closed.
	["toggleconsole"] = { order = 17, label = "Console", button = false, modalPassthrough = true },
	-- (On no key of its own: the reload key does it when there is nothing to
	-- reload -- Player/Weapons. Still a command, for whoever wants it on one.)
	["+lookatweapon"] = { order = 18, label = "Inspect", button = true },
	["flashlight"]    = { order = 18.5, label = "Flashlight", button = false },

	-- HELD: what you look at is used once the key has been held a moment
	-- (cl_use_hold; a thing's UseHold), with a bar filling under the prompt
	-- (Player/Interact). Let go early and nothing happens.
	["+use"]  = { order = 19, label = "Use / Pick Up (hold)",  button = true },
	-- A CONTROLLER'S SQUARE (X): a tap reloads, a hold uses what you look at
	-- -- one button for both, as console shooters do it. With nothing to use
	-- in front of you it reloads at once.
	["+usereload"] = { order = 19.2, label = "Reload (tap) / Use (hold)", button = true },
	["drop"]  = { order = 20, label = "Drop Weapon",    button = false },
	-- Held: the pin comes out on the press, the grenade goes on the release
	-- (Player/Throwables). From whatever is in your hands, a grenade from
	-- your slots is swapped in and out again.
	["+grenade"] = { order = 20.5, label = "Throw Grenade", button = true },
	-- Held: a wheel of your hotbar; the look stick picks, letting go
	-- equips (Player/HotbarWheel). A controller's way to reach slot 7.
	["+hotbarwheel"] = { order = 20.6, label = "Hotbar Wheel", button = true },

	-- Same reasoning as toggleconsole: the menu makes the game modal, so
	-- without passthrough the key that opened it could not close it.
	["togglemenu"] = { order = 21, label = "Menu", button = false, modalPassthrough = true },

	-- DRIVING, ON ITS OWN SET OF KEYS.
	--
	-- `set = "vehicle"` is the whole mechanism: a key in the vehicle set only
	-- means anything while you are in a car, and while you are in one it BEATS
	-- whatever that key does on foot. So W is forward when you are walking and
	-- the throttle when you are driving, both of them rebindable, neither
	-- aware of the other.
	--
	-- It has to work this way round because a key holds exactly one command.
	-- Driving used to borrow the walking axes outright, which meant "vehicle
	-- controls" were not a thing you could bind at all: moving strafe-left to
	-- Q moved the car's steering with it, and there was no way to say that a
	-- car should brake on a key that does something else on foot.
	--
	-- Only the keys the car actually wants are in the set. Everything else --
	-- the console, the menu, third person -- falls through to the on-foot
	-- binds, so driving does not cost you the rest of the keyboard.
	["+vthrottle"] = { order = 22, label = "Accelerate", button = true, set = "vehicle" },
	["+vbrake"]    = { order = 23, label = "Brake / Reverse", button = true, set = "vehicle" },
	["+vleft"]     = { order = 24, label = "Steer Left",  button = true, set = "vehicle" },
	["+vright"]    = { order = 25, label = "Steer Right", button = true, set = "vehicle" },
	["+handbrake"] = { order = 26, label = "Handbrake",   button = true, set = "vehicle" },
	["vexit"]      = { order = 27, label = "Exit Vehicle", button = false, set = "vehicle" },
}

-- SLOT COMMANDS, generated from Inventory.SLOTS so adding a slot there gets
-- it a command, a label and a place in the bind list without this file
-- changing. There are four now -- primary, secondary, melee and the utility
-- slot a torch or an apple goes in -- and there is no reason for this file to
-- be the thing that has to know.
--
-- The orders sit BETWEEN 13 and 16 rather than continuing past them: the
-- settings menu starts its Weapons section at exactly 13 and its Interface
-- section at exactly 16, so a fourth slot taking order 16 would drag the
-- Interface heading onto it.
for index, slot in ipairs(Inventory.SLOTS) do
	COMMANDS["slot" .. index] = {
		order = 13 + (index - 1) / Inventory.SLOT_COUNT,
		label = slot.key:sub(1, 1):upper() .. slot.key:sub(2),
		button = false,
	}
end

-- Cycling and swapping, the way every shooter has them. Ordered after the
-- slots and before 16, where the menu starts its Interface section.
COMMANDS["nextgun"] = { order = 15.05, label = "Switch weapon", button = false }
COMMANDS["invnext"] = { order = 15.1, label = "Next slot", button = false }
COMMANDS["invprev"] = { order = 15.2, label = "Previous slot", button = false }
COMMANDS["lastinv"] = { order = 15.3, label = "Last slot", button = false }
-- The camera's zoom, for a key (the wheel has it by itself, where a mode turns it on).
COMMANDS["zoomin"] = { order = 17.2, label = "Zoom in", button = false }
COMMANDS["zoomout"] = { order = 17.3, label = "Zoom out", button = false }
-- (`raw`: pressed from raw input too, should its action miss it: a stick's press.)
COMMANDS["zoomlevel"] = { order = 17.4, label = "Next zoom level", button = false, raw = true }
-- (Player/FreeLook: scrolled out, whether the camera goes round you or stays behind.)
COMMANDS["camlock"] = { order = 17.5, label = "Lock the camera (zoomed out)", button = false }
-- The leaderboard (Player/Leaderboard), held on Tab as Source holds its
-- scoreboard. Let go, like every held key, when a menu opens.
COMMANDS["+showscores"] = { order = 16.5, label = "Scoreboard", button = true }

-- Ordered so bind_defaults and a fresh config write out predictably.
local DEFAULT_BINDS = {
	{ "w", "+forward" }, { "s", "+back" }, { "a", "+moveleft" }, { "d", "+moveright" },
	-- SHIFT SPRINTS AND ALT WALKS SLOWLY as shipped: these two are CS's way
	-- round, and cl_shiftsprint (on) trades them (shiftSwapped).
	-- C IS THE STANCE KEY, as Circle is: a tap crouches, held it goes prone (applyPressInner,
	-- mv_crouchStance). Prone has no key of its own any more: X is free.
	{ "space", "+jump" }, { "c", "+duck" }, { "shift", "+speed" }, { "alt", "+sprint" },
	{ "ctrl", "dive" },
	{ "mouse1", "+attack" }, { "mouse2", "+attack2" }, { "r", "+reload" },
	-- Tilde is the console key everyone reaches for; F3 stays as a second one
	-- for keyboards that make the backquote awkward.
	{ "`", "toggleconsole" }, { "f3", "toggleconsole" },
	-- V MELEES, as in Call of Duty; third person has no key of its own
	-- (the d-pad's right on a controller, or bind one in Options).
	{ "v", "+melee" }, { "mouse3", "flashlight" },
	{ "e", "+use" }, { "g", "+grenade" }, { "h", "drop" },
	{ "mwheeldown", "invnext" }, { "mwheelup", "invprev" }, { "q", "lastinv" },
	{ "tab", "+showscores" },
	-- F1 and M: Studio takes F1 for its Help page even during a play test, so
	-- F1 alone was no menu key at all in Studio. M is CS's team menu key.
	{ "f1", "togglemenu" }, { "m", "togglemenu" },

	-- THE SAME KEYS AS WALKING, on purpose. Nothing about how a car drives
	-- changes on the day this shipped; what changes is that these are now
	-- separate rows in the settings menu, so moving one moves only that one.
	{ "w", "+vthrottle" }, { "s", "+vbrake" },
	{ "a", "+vleft" }, { "d", "+vright" },
	{ "space", "+handbrake" }, { "e", "vexit" },
}

-- The number row, in slot order, inserted where the hand-written 1/2/3 used
-- to be so a fresh config still writes out in the same shape: 1 to 9, then
-- 0 for the tenth slot. Slots past mp_slots ignore their key.
do
	local at = 1
	for i, entry in ipairs(DEFAULT_BINDS) do
		if entry[2] == "+reload" then at = i + 1 break end
	end
	-- 1 to 9, then 0 for the tenth, the way a number row reads.
	for index = math.min(Inventory.SLOT_COUNT, 10), 1, -1 do
		table.insert(DEFAULT_BINDS, at, { index == 10 and "0" or tostring(index), "slot" .. index })
	end
end

-- A CONTROLLER, laid out the way console shooters are. The sticks move and
-- look (Gamepad); everything else is an ordinary bind, rebindable in the
-- Controls menu or with `bind buttony +use`. Start is left to Roblox, which
-- keeps it for its own menu; the View/Back button opens ours.
--
-- Not swapped by cl_shiftsprint: the stick already walks when it is only
-- partly over, so the stick click is always sprint.
local GAMEPAD_DEFAULTS = {
	{ "buttona", "+jump" }, { "buttonb", "+duck" },
	{ "buttonx", "+usereload" }, { "buttony", "nextgun" },
	{ "buttonr2", "+attack" }, { "buttonl2", "+attack2" },
	{ "buttonr1", "+grenade" }, { "buttonl1", "+hotbarwheel" },
	-- R3 MELEES; prone is B held (Physics: hold crouch to go prone).
	{ "buttonl3", "+sprint" }, { "buttonr3", "+melee" },
	{ "dpadup", "+showscores" }, { "dpaddown", "drop" },
	{ "dpadright", "thirdperson" }, { "dpadleft", "flashlight" },
	{ "buttonselect", "togglemenu" },

	-- Driving: the triggers are throttle and brake (their travel too -- see
	-- UpdateWishDir), A the handbrake, Y out of the car the way it got in.
	{ "buttonr2", "+vthrottle" }, { "buttonl2", "+vbrake" },
	{ "buttona", "+handbrake" }, { "buttony", "vexit" }, { "buttonx", "vexit" },
}

-- A controller's key, by its canonical name: buttona, dpadup, thumbstick1.
local function isPadKey(keyName)
	return type(keyName) == "string"
		and (keyName:sub(1, 6) == "button" or keyName:sub(1, 4) == "dpad"
			or keyName:sub(1, 10) == "thumbstick")
end

--=====================================================================
-- INTERNAL
--=====================================================================

local context
local makeAction           -- defined with the binding API below; used by buildContext
local actions = {}         -- [command] = InputAction
local actionBindings = {}  -- [command] = { InputBinding, ... }
-- TWO BIND TABLES, one per context, and which one a command lives in is a
-- property of the COMMAND rather than something a caller passes around. A
-- key holds one command, so "the same key means something else while
-- driving" cannot be expressed in one table -- and that is the whole of why
-- vehicle controls were not bindable before.
--
-- The vehicle set OVERRIDES the player set while you are in a car, and falls
-- through to it for every key it does not claim. Driving therefore costs you
-- the four movement keys and nothing else: the console, the menu and third
-- person all still work, without the vehicle set having to list them.
local binds = {}           -- [keyName] = commandString   (on foot; authoritative)
local vehicleBinds = {}    -- [keyName] = commandString   (while driving; wins)

local BIND_SETS = { player = binds, vehicle = vehicleBinds }
local activeSet = "player"

-- Which table a command belongs in. Derived, so nothing that binds, unbinds,
-- resets or lists a command has to be told -- and so a command cannot end up
-- in the wrong table by being touched through a path that forgot to say.
local function setOf(command)
	local def = COMMANDS[command]
	return (def and def.set) or "player"
end

local function tableFor(command)
	return BIND_SETS[setOf(command)] or binds
end

-- A GAME MODE'S OWN BUTTONS (Input.Overlay): what some of a controller's
-- buttons do while it runs -- Zombies' d-pad. Over what the engine ships them
-- doing, never over a button you chose for something, nor for a command you
-- have on another; and your binds are not touched, so the next game has them
-- as they were.
local overlay = nil       -- { [keyName] = command }: what was asked
-- THE ENGINE'S OWN, under a mode's: where the camera zooms (sv_camera_zoom), the right
-- stick pressed in goes round its levels, as it does in Roblox, in place of the quick melee;
-- and where it comes loose (Player/FreeLook) Ctrl locks it, as Roblox's shift lock does. In
-- your own eyes there is nothing to lock, and Ctrl still dives (applyPressInner).
local overlaid = {}       -- and what of it holds, over your binds as they are

-- Is it on another key of yours, on the same thing: a controller's button, or not one?
local function ownKey(command, pad)
	for keyName, cmd in pairs(binds) do
		if cmd == command and isPadKey(keyName) == pad then return true end
	end
	return false
end

local function layOver()
	table.clear(overlaid)
	local asked = {}
	if ZoomCam.On() and Config.cl_camera_zoom_stick ~= false then asked.buttonr3 = "zoomlevel" end
	if FreeLook.Allowed() then asked.ctrl = "camlock" end
	for keyName, command in pairs(overlay or {}) do asked[keyName] = command end
	for keyName, command in pairs(asked) do
		local now, shipped = binds[keyName], binds[keyName] == nil
		local pad = isPadKey(keyName)
		for _, pair in ipairs(pad and GAMEPAD_DEFAULTS or DEFAULT_BINDS) do
			if pair[1] == keyName and pair[2] == now then shipped = true end
		end
		if shipped and now ~= command and not ownKey(command, pad) then overlaid[keyName] = command end
	end
end

-- WHAT THIS KEY DOES RIGHT NOW. The one lookup every dispatch path uses, so
-- there is exactly one place that knows about the fallthrough.
local function commandFor(keyName)
	if activeSet ~= "player" then
		local override = BIND_SETS[activeSet]
		if override and override[keyName] then return override[keyName] end
	end
	return overlaid[keyName] or binds[keyName]
end

-- For showing it (Player/CoreDial): the command on a key, and the picture it was
-- defined with, if it was given one, and what it is called. Your binds as they are, a mode's over them.
function Input.CommandOn(keyName)
	local command = commandFor(keyName)
	local def = command and COMMANDS[command]
	return command, def and def.icon or nil, def and def.label or nil
end

local buttonSources = {}   -- [command] = { [source] = true }
local buttonDown = {}      -- [command] = bool
local scrollPulse = {}     -- [command] = gameTime expiry

local conns = {}
local releaseHardwareButtons   -- (MODALS, below)
local modalCount = 0
local modalActive = false

Input.BindingChanged = Instance.new("BindableEvent")
Input.ActionPressed = Instance.new("BindableEvent")

local function isDown(name)
	return buttonDown[name] == true
end

Input.IsDown = isDown

local function replyTo(msg)
	if type(Input.Reply) == "function" then
		Input.Reply(msg)
	else
		warn("[Input] " .. msg)
	end
end

--=====================================================================
-- STATE APPLICATION
--=====================================================================

-- NOT HELD: a grenade -- anything with `throwable` -- is thrown with the
-- grenade key from whatever is in your hands (Throwables), never taken out
-- and held, as Call of Duty has it. sv_hold_throwables 1 lets them be held
-- (CS). An empty slot (hands down) is always fine.
local function holdable(index)
	local item = index and index > 0 and Inventory.Get(State, index)
	-- Empty hands ruled out (sv_select_empty 0: Zombies).
	if not item and Config.sv_select_empty == false then return false end
	if Config.sv_hold_throwables == true then return true end
	local stats = item and Inventory.Stats(item)
	return not (type(stats) == "table" and type(stats.throwable) == "table")
end
Input.Holdable = holdable

-- The slot in hand, however it came to be: yours (selectSlot), or the server's
-- (a gun off the wall goes straight into your hands). What was held before is
-- kept, for the keys that go back to it -- and the last GUN by itself, for
-- after a knife or a shield.
function Input.HoldSlot(index)
	local was = State.activeSlot
	if index == was then return end
	State.lastSlot = was
	if was and Inventory.IsGun(Inventory.Get(State, was)) then State.lastGun = was end
	State.activeSlot = index
end

-- Every way the held slot changes goes through here, so "last slot" always
-- means the one you were holding before this one. False when it can't be
-- held (a grenade).
-- `force`: even a slot that can't be held (a grenade, for the moment a throw
-- takes: Throwables' quick throw).
local function selectSlot(index, force)
	if not force and not holdable(index) then return false end
	Input.HoldSlot(index)
	return true
end
-- For what switches the hands itself (Throwables' quick throw).
Input.SelectSlot = selectSlot

-- A DIVE CAN START: on, sprinting along the ground, not already down.
-- (Physics makes it, off State.diveRequested; Config sv_dive.)
local function diveReady()
	return Config.sv_dive ~= false and State.isSprinting == true and State.isGrounded == true
		and not State.isDiving and not State.isProne and not State.isDowned and not State.onLadder
end

-- Who pressed the held command going down now: "action" (a key), "touch", "console",
-- "scroll:Up" (buttonPress).
local pressedBy = nil

-- THE STANCE KEY: a keyboard's crouch key works as a controller's B / Circle does
-- (mv_crouchStance). With your feet on the ground, that is: in the air, in water, on a
-- ladder or flying, crouch is held -- the crouch-jump, sinking, going down. Not the
-- wheel's crouch (a notch is a short press, for ground strafing) nor +duck typed in the
-- console: those stay what they say.
local function stanceKey()
	return Config.mv_crouchStance ~= false and pressedBy ~= "console"
		and not string.find(tostring(pressedBy), "^scroll")
end
local function onFeet()
	return State.isGrounded == true and not State.onLadder and not State.noclip and not State.ufoFlying
end

local function applyPressInner(name)
	if name == "+jump" then
		State.spaceHeld = true
		State.jumpBufferTimer = Config.mv_jumpBuffer or 0

	elseif name == "+duck" then
		if State.isDiving then return end
		local dive = diveReady()
		-- A CONTROLLER'S CROUCH (B / Circle), as console shooters have it: a
		-- tap crouches (or stands, or from prone, crouches), held a moment
		-- it goes prone (Physics, mv_proneHoldTime) -- or, sprinting, dives
		-- (mv_diveHoldTime).
		-- (And a touch screen's CROUCH button, the same way.)
		-- (And a keyboard's crouch key: stanceKey.)
		local pad = string.find(tostring(UserInputService:GetLastInputType()), "Gamepad", 1, true) ~= nil or Touch.InUse()
		local stance = not pad and stanceKey()
		if pad or (stance and onFeet()) then
			State.padDuckHeld = true
			State.padDuckKey = not pad
			State.padDuckAt = State.gameTime or 0
			State.padDuckProned = false
			State.padDuckDive = dive
			return
		end
		-- SPRINTING, the crouch waits: held mv_diveHoldTime it dives, let go
		-- sooner it is an ordinary crouch tap (Physics, and the release below).
		if dive then
			State.diveHeld = true
			State.diveHeldAt = State.gameTime or 0
			return
		end
		State.cIsHeld = true
		State.wantsStand = false
		-- Virtual clock, not os.clock(): every other gameplay timestamp in
		-- the project is gameTime, and mixing the two makes a host_timescale
		-- session impossible to reason about.
		State.cPressTime = State.gameTime or 0
		State.airDuck, State.airDuckWas = stance, State.isCrouching
		if Config.mv_crouchHold or stance then
			State.isCrouching = true
			State.isProne = false
		end

	elseif name == "+speed" then
		if not Config.mv_canWalk then return end
		if Config.mv_walkKeyToggle then
			State.isWalking = not State.isWalking
		else
			State.isWalking = true
		end

	elseif name == "+sprint" then
		-- On a controller a click of the stick sprints until you stop
		-- (joy_sprintToggle): holding a stick in while steering it is a
		-- cramp, not a control.
		local toggle = Config.mv_sprintKeyToggle
			or (Config.joy_sprintToggle ~= false and Gamepad.UsingPad())
			or Touch.InUse()   -- (the touch stick pushed on past its ring)
		State.sprintToggle = toggle and true or false
		if toggle then
			State.wantsSprint = not State.wantsSprint
		else
			State.wantsSprint = true
		end
		-- SPRINTING FROM PRONE OR A CROUCH gets you up first (Physics
		-- stands you the moment there is room), and you run on from there.
		-- (A crouch stays one with crouch sprinting on: mv_crouchSprint.)
		if State.wantsSprint and not State.isDowned
			and (State.isProne or (State.isCrouching and Config.mv_crouchSprint ~= true)) then
			State.wantsStand = true
			State.padDuckProned = false
		end

	elseif name == "prone" then
		if not Config.mv_canProne then return end
		-- Prone while sprinting is a dive, as Call of Duty has it.
		if diveReady() then
			State.diveRequested = true
			return
		end
		State.isProne = not State.isProne
		if State.isProne then State.isCrouching = false end

	elseif name == "dive" then
		-- Its own key, for those who want one: any time you are on your feet
		-- on the ground (Physics checks again, and makes it).
		if Config.sv_dive == false or State.isDiving or not State.isGrounded or State.isProne or State.isDowned then return end
		State.diveRequested = true

	elseif name == "+attack" then
		State.triggerDown = true
	elseif name == "+attack2" then
		State.trigger2Down = true
	elseif name == "+reload" then
		State.reloadRequested = true

	elseif string.match(name, "^slot%d+$") then
		-- Only the slots shown (mp_slots, mp_slots_shown): a CS mode's 7 key
		-- does nothing, nor Zombies' 5 (its grenade pocket).
		local index = tonumber(string.match(name, "%d+"))
		if index and index >= 1 and index <= Inventory.ShownCount() then
			-- (mp_slots_toggle: its own key again puts it away. An empty slot is none.)
			if Config.mp_slots_toggle == true and index == State.activeSlot then index = 0 end
			selectSlot(index)
		end

	elseif name == "invnext" or name == "invprev" then
		-- The next slot, empty or not, wrapping round: an empty slot is how
		-- you put your hands down, so the wheel stops on those too.
		-- Past a grenade (holdable), to the next that can be held.
		local step = name == "invnext" and 1 or -1
		local count = Inventory.ShownCount()
		local at = math.clamp(State.activeSlot or 1, 1, count)
		for _ = 1, count do
			at = (at - 1 + step) % count + 1
			if selectSlot(at) then break end
		end

	elseif name == "nextgun" then
		-- Q and Triangle: round the guns you carry, in order. With no other
		-- one, the slot you had before (a knife, the one gun back from it).
		local to = Inventory.NextGun(State, State.lastGun, State.throwBusy == true)
		if to then
			selectSlot(to)
		elseif Inventory.Get(State, State.lastSlot or 0) then
			applyPressInner("lastinv")
		end

	elseif name == "lastinv" then
		local last = State.lastSlot
		if last and last ~= State.activeSlot and last <= Inventory.ShownCount() then
			selectSlot(last)
		end

	elseif name == "+use" or name == "+usereload" then
		-- THE HOLD starts here; Interact times it, and sets useRequested
		-- (which Weapons and Vehicle act on) once it has been held long
		-- enough -- or, for +usereload let go quickly, asks for a reload.
		State.useHeld = true
		State.useHoldReload = name == "+usereload"
	elseif name == "vexit" then
		-- Its own request rather than a second meaning for +use, because it is
		-- a different key on a different keyboard the moment anybody moves it.
		State.vehicleExitRequested = true
	elseif name == "drop" then
		State.dropRequested = true

	elseif name == "thirdperson" then
		-- (On a controller, where a mode has the zoom: out a stop at a time.)
		if not ZoomCam.Button(Gamepad.UsingPad()) then State.isThirdPerson = not State.isThirdPerson end
	elseif name == "zoomin" or name == "zoomout" then
		ZoomCam.Notch(name == "zoomout")
	elseif name == "zoomlevel" then
		ZoomCam.Stick()
	elseif name == "camlock" then
		if FreeLook.Toggle() then
			Input.Refresh()
		elseif overlaid.ctrl == name and binds.ctrl then
			applyPressInner(binds.ctrl)   -- (what Ctrl does by itself: dive)
		end
	elseif name == "flashlight" then
		State.flashlightRequested = true   -- Player/Flashlight, this frame
	elseif name == "+melee" then
		State.meleeRequested = true   -- Player/Weapons, this frame
	elseif name == "+lookatweapon" then
		-- One-shot today. The held state is tracked regardless, so
		-- hold-to-inspect only needs Weapons to read Input.IsDown.
		State.inspectRequested = true
	end
end

-- Wrapped rather than firing inside the body because several branches return
-- early (duck while diving, walk with mv_canWalk off) and listeners still
-- need to see the press -- a UI toggle shouldn't be conditional on a movement
-- cvar.
-- CLAIMS: a command lent to something else for a while. Build mode takes
-- +attack to mean "place this" -- and while it holds it, a click must not
-- also fire the gun in your hands. See Input.Claim.
local claims = {}   -- [command] = { press = fn, release = fn }

local function applyPress(name)
	-- (The camera loose: a click on a button is the button's, and the right mouse
	-- button turns the camera.)
	if FreeLook.Takes(name, binds.mouse2) then return end
	local claim = claims[name]
	local def = COMMANDS[name]
	if claim then
		if claim.press then task.spawn(claim.press) end
	elseif def and def.onPress then
		task.spawn(def.onPress)   -- a pack's own held command (DefineCommand)
	else
		applyPressInner(name)
	end
	Input.ActionPressed:Fire(name)
end

local function applyRelease(name)
	local claim = claims[name]
	if claim then
		if claim.release then task.spawn(claim.release) end
		return
	end
	local def = COMMANDS[name]
	if def and def.onPress then
		if def.onRelease then task.spawn(def.onRelease) end
		return
	end

	if name == "+jump" then
		State.spaceHeld = false

	elseif name == "+duck" then
		-- Let go before the dive: the crouch tap it would have been. Held,
		-- it crouches until let go; toggled, it toggles.
		if State.diveHeld then
			State.diveHeld = false
			if not Config.mv_crouchHold then
				State.isCrouching = not State.isCrouching
				if State.isCrouching then State.isProne = false end
			end
			return
		end
		if State.diveSwallow then
			State.diveSwallow = false
			return
		end
		if State.padDuckHeld then
			State.padDuckHeld = false
			if not State.padDuckProned then
				if State.isProne then
					State.isProne = false
					State.isCrouching = true
					State.wantsStand = false
				elseif State.isCrouching then
					State.wantsStand = true
				else
					State.isCrouching = true
					State.wantsStand = false
				end
			end
			return
		end
		State.cIsHeld = false
		if State.airDuck then
			-- The stance key in the air: held, crouched for as long as it is; a tap
			-- changes stance there too, and you land in it.
			State.airDuck = false
			if State.airDuckWas or (State.gameTime or 0) - (State.cPressTime or 0) > 0.2 then
				State.wantsStand = true
				State.landLockWasCrouching = false
			end
			return
		end
		if Config.mv_crouchHold then
			State.landLockWasCrouching = false   -- (let go while a hard landing holds you down)
			-- Physics owns standing up: it must check headroom, and keep
			-- trying if there isn't any.
			State.wantsStand = true
		else
			State.isCrouching = not State.isCrouching
			if State.isCrouching then State.isProne = false end
		end

	elseif name == "+speed" then
		if not Config.mv_walkKeyToggle then
			State.isWalking = false
		end

	elseif name == "+sprint" then
		if not (Config.mv_sprintKeyToggle or State.sprintToggle) then
			State.wantsSprint = false
		end

	elseif name == "+attack" then
		State.triggerDown = false
	elseif name == "+attack2" then
		State.trigger2Down = false
	elseif name == "+use" or name == "+usereload" then
		State.useHeld = false
	end
end

--=====================================================================
-- BUTTON HOLD COUNTING
--=====================================================================

-- Source's kbutton, generalised past its two key slots. Sources are "action"
-- (any InputBinding on the InputAction), "scroll:Up"/"scroll:Down", and
-- "console". The button is down while any of them holds it, which is what
-- makes two keys on +duck -- or a wheel pulse overlapping a held C -- behave
-- correctly instead of the first release winning.
local function buttonPress(cmd, source)
	local set = buttonSources[cmd]
	if not set then set = {} buttonSources[cmd] = set end
	if set[source] then return end

	local wasEmpty = next(set) == nil
	set[source] = true
	if wasEmpty then
		buttonDown[cmd] = true
		pressedBy = source
		applyPress(cmd)
	end
end

local function buttonRelease(cmd, source, silent)
	local set = buttonSources[cmd]
	if not (set and set[source]) then return end

	set[source] = nil
	if next(set) == nil then
		buttonDown[cmd] = false
		if not silent then applyRelease(cmd) end
	end
end

--=====================================================================
-- COMMAND DISPATCH
--=====================================================================

local function execLine(line)
	-- Semicolons separate commands inside one bind, as in Source. Config.Exec
	-- has no notion of them, so the split happens here.
	for chunk in string.gmatch(line, "[^;]+") do
		local trimmed = chunk:match("^%s*(.-)%s*$")
		if trimmed ~= "" then
			if type(Input.Exec) == "function" then
				Input.Exec(trimmed)
			else
				Config.Exec(trimmed, { source = "bind", reply = replyTo })
			end
		end
	end
end

-- A KNOWN one-shot command's key went down. The engine's own (togglemenu,
-- toggleconsole) are announced on ActionPressed and handled by whoever owns
-- them; one a pack defined has no such listener, so it is run as a console
-- line -- which is what its Config.Command is for. Announced either way.
local lastFired = {}   -- [command] = os.clock() it last ran from a key (see the BACKUP in bindRawDispatch)
local actionPressedAt = {}   -- [held command] = os.clock() its InputAction last pressed it
local keyUpAt = {}   -- [key code] = os.clock() it was last let go

local function padButtonDown(kc)
	local ok, down = pcall(UserInputService.IsGamepadButtonDown, UserInputService,
		Enum.UserInputType.Gamepad1, kc)
	return ok and down == true
end

-- A PRESS A MENU ACTED ON IS NOT THE GAME'S AS WELL (GlacierModules/Press). B closed a
-- menu; with it gone the game's keys were back, and heard the same B: you crouched.
-- An action says only that one of its keys went down, so: any of them, still taken.
local function pressTaken(cmd)
	for _, b in ipairs(actionBindings[cmd] or {}) do
		if Press.UsedKey(b.KeyCode) then return true end
	end
	return false
end

-- The other way round: the press that opened a menu is not the menu's first.
local function takePress(cmd)
	for _, b in ipairs(actionBindings[cmd] or {}) do
		local kc = b.KeyCode
		local ok, down = pcall(function() return UserInputService:IsKeyDown(kc) end)
		if (ok and down) or padButtonDown(kc) then Press.TakeKey(kc) end
	end
end
local rawPadHeld = {}        -- [KeyCode] = the held command a pad button pressed from raw input

local function pressCommand(cmd, def)
	if def and (def.exec or def.raw) then lastFired[cmd] = os.clock() end
	if def and def.exec then
		-- A pack's command (an inventory key) can be claimed like any other:
		-- the mod menu borrows the d-pad, whatever a pack put on it.
		local claim = claims[cmd]
		if claim then
			if claim.press then task.spawn(claim.press) end
		elseif Config.Commands[cmd] then
			-- Defined on this screen (chat's messagemode, a pack's inventory):
			-- run here and now, not handed to the console as a typed line --
			-- one less thing between the key and what it does.
			local ok, why = Config.Exec(cmd, { source = "bind", reply = replyTo })
			if not ok and why then replyTo(why) end
		else
			execLine(cmd)
		end
		Input.ActionPressed:Fire(cmd)
	else
		applyPress(cmd)
	end
end

-- A bound key going down. `source` identifies the holder for button counting.
local function dispatchDown(cmd, source)
	local def = COMMANDS[cmd]
	if def then
		if def.button then
			buttonPress(cmd, source)
		else
			pressCommand(cmd, def)
		end
		return
	end
	-- A bind to a console line, claimed: the line waits.
	local claim = claims[cmd]
	if claim then
		if claim.press then task.spawn(claim.press) end
		return
	end
	execLine(cmd)
end

local function dispatchUp(cmd, source)
	local def = COMMANDS[cmd]
	if def then
		if def.button then buttonRelease(cmd, source) end
		return
	end
	-- An arbitrary +command bound to a key still gets its - counterpart, so
	-- console commands written as a pair work without being declared here.
	local minus = cmd:match("^%+(.+)$")
	if minus then execLine("-" .. minus) end
end

--=====================================================================
-- BINDING
--=====================================================================

local function clearActionBindings(cmd)
	local list = actionBindings[cmd]
	if not list then return end
	for _, b in ipairs(list) do
		if b.Parent then b:Destroy() end
	end
	table.clear(list)
end

-- InputBindings are derived state, rebuilt wholesale from the bind table.
-- Binds change only when someone types `bind`, so the churn is irrelevant and
-- a single source of truth is worth far more than incremental updates.
local function syncActionBindings()
	layOver()
	if not context then return end

	for cmd in pairs(actions) do
		clearActionBindings(cmd)
	end

	-- The EFFECTIVE map for the context we are in: the vehicle set on top of
	-- the player set while driving, the player set alone otherwise. Built here
	-- rather than at every dispatch, because these objects ARE the dispatch --
	-- an InputBinding that exists is a key that fires.
	local effective = {}
	for keyName, cmd in pairs(binds) do effective[keyName] = cmd end
	for keyName, cmd in pairs(overlaid) do effective[keyName] = cmd end
	if activeSet ~= "player" then
		for keyName, cmd in pairs(BIND_SETS[activeSet] or {}) do
			effective[keyName] = cmd
		end
	end

	for keyName, cmd in pairs(effective) do
		local action = actions[cmd]
		local kc = NAME_TO_KEY[keyName]
		if action and kc and not rawOnly(kc) then
			local b = Instance.new("InputBinding")
			b.Name = keyName
			b.KeyCode = kc
			b.Parent = action

			local list = actionBindings[cmd]
			if not list then list = {} actionBindings[cmd] = list end
			table.insert(list, b)
		end
	end
end

-- command = nil unbinds. Returns ok, reason.
function Input.Bind(key, command)
	local keyName = normalizeKey(key)
	if not keyName then
		return false, ("unknown key '%s'"):format(tostring(key))
	end
	-- The sticks move and look (Gamepad); as a key one would never fire.
	if command ~= nil and keyName:sub(1, 10) == "thumbstick" then
		return false, ("'%s' is a stick, not a button"):format(keyName)
	end

	if command == nil or command == "" then
		return Input.Unbind(keyName)
	end

	command = command:match("^%s*(.-)%s*$")
	-- Exec's tokenizer has no quote handling, so a quoted command arrives with
	-- its quotes attached. Strip them rather than binding to a literal quote.
	command = command:match('^"(.*)"$') or command:match("^'(.*)'$") or command

	-- INTO THE SET THE COMMAND BELONGS TO. Binding W to +vthrottle writes the
	-- vehicle table and leaves walking alone, which is the entire point of
	-- there being two.
	local into = tableFor(command)
	local previous = into[keyName]
	into[keyName] = command

	-- A key that moved off a button must release it, or the button stays
	-- latched forever with no key able to clear it.
	if previous and previous ~= command then
		local def = COMMANDS[previous]
		if def and def.button then
			buttonRelease(previous, "action")
			buttonRelease(previous, "scroll:" .. (SCROLL_KEYS[keyName] or ""))
		end
	end

	syncActionBindings()
	Input.BindingChanged:Fire(keyName, command)
	return true
end

-- `set` names which table to clear -- "player" (the default) or "vehicle".
-- A key can be bound in both, and unbinding W would otherwise silently take
-- the throttle with it, or not, depending on which table was written first.
function Input.Unbind(key, set)
	local keyName = normalizeKey(key)
	if not keyName then
		return false, ("unknown key '%s'"):format(tostring(key))
	end

	local from = BIND_SETS[set or "player"] or binds
	local previous = from[keyName]
	from[keyName] = nil

	if previous then
		local def = COMMANDS[previous]
		if def and def.button then
			buttonRelease(previous, "action")
			buttonRelease(previous, "scroll:" .. (SCROLL_KEYS[keyName] or ""))
		end
	end

	syncActionBindings()
	Input.BindingChanged:Fire(keyName, nil)
	return true
end

function Input.UnbindAll()
	for _, set in pairs(BIND_SETS) do
		for keyName in pairs(set) do
			set[keyName] = nil
			Input.BindingChanged:Fire(keyName, nil)
		end
	end
	for cmd, set in pairs(buttonSources) do
		table.clear(set)
		buttonDown[cmd] = false
	end
	table.clear(scrollPulse)
	syncActionBindings()
end

-- Lend a command to `onPress` / `onRelease` until the returned function is
-- called. The command's own effect is suspended meanwhile -- +attack stops
-- firing, +reload stops reloading -- and whatever it had latched is let go
-- first, so a trigger held when the claim began is not left held. The last
-- claim on a command wins; releasing an older one is a no-op.
function Input.Claim(command, onPress, onRelease)
	local claim = { press = onPress, release = onRelease }
	if buttonDown[command] then applyRelease(command) end
	claims[command] = claim

	local released = false
	return function()
		if released then return end
		released = true
		if claims[command] == claim then claims[command] = nil end
	end
end

-- A known command's InputAction: the object a bound key fires through. Made
-- for every command when the context is built, and for a command defined
-- after that (Input.DefineCommand) at the moment it is defined -- a known
-- command with no action is skipped by BOTH dispatch paths, so its key would
-- do nothing at all.
function makeAction(cmd, def)
	if not context or actions[cmd] then return end
	local action = Instance.new("InputAction")
	action.Name = cmd
	action.Type = Enum.InputActionType.Bool
	action.Parent = context

	actions[cmd] = action
	actionBindings[cmd] = {}

	action.Pressed:Connect(function()
		if modalActive or pressTaken(cmd) then return end
		if def.button then
			actionPressedAt[cmd] = os.clock()
			-- One source for every InputBinding on this action: the action
			-- already collapses multiple keys into one Pressed/Released
			-- pair, so counting them individually would double-count.
			buttonPress(cmd, "action")
		else
			pressCommand(cmd, def)
		end
		if modalActive then takePress(cmd) end
	end)

	action.Released:Connect(function()
		if def.button then buttonRelease(cmd, "action") end
	end)
end

-- A COMMAND FROM OUTSIDE THE ENGINE -- a pack's "inventory" key, say.
--
--   label, order       how the Controls menu lists it (it lists COMMANDS)
--   modalPassthrough   keep working while a menu is open, so the key that
--                      opened a panel can also close it
--   onPress, onRelease one that is HELD, run here rather than as a console
--                      line (Zombies' card: tapped, or held). Let go for you
--                      when a menu opens.
--
-- `defaultKey` is what it ships on, and it is only ever taken if FREE: a
-- player who already put something on that key keeps it, and one who has
-- bound the command elsewhere keeps that too. Saved binds loaded later get
-- the same treatment (see LoadBindings).
local extraDefaults = {   -- { key, command }, in definition order
	-- Engine commands added after profiles were already being saved.
	{ "mwheeldown", "invnext" }, { "mwheelup", "invprev" }, { "q", "nextgun" },
	{ "5", "slot5" }, { "6", "slot6" }, { "7", "slot7" },
	{ "8", "slot8" }, { "9", "slot9" }, { "0", "slot10" },
	{ "alt", "+sprint" }, { "tab", "+showscores" },
	{ "mouse3", "flashlight" },
}

-- SHIFT: SPRINT OR WALK (cl_shiftsprint, on by default). Walk and sprint trade keys, so
-- every default that names one of them names the other while it is on --
-- bind_defaults, a row's Reset and a newly added default all agree with it.
local SHIFT_PAIR = { ["+speed"] = "+sprint", ["+sprint"] = "+speed" }

-- Whether Shift sprints: the player's choice, unless the game mode running
-- has a say (mp_shiftsprint: 1 sprints, 0 walks, -1 the player's).
local function shiftSprints()
	local forced = tonumber(Config.Values.mp_shiftsprint) or -1
	if forced == 1 then return true end
	if forced == 0 then return false end
	return Config.cl_shiftsprint == true
end

local function shiftSwapped(command)
	if shiftSprints() and SHIFT_PAIR[command] then return SHIFT_PAIR[command] end
	return command
end

local function applyExtraDefault(key, command)
	command = shiftSwapped(command)
	if #Input.GetKeysFor(command, true) == 0 and not Input.GetBind(key) then
		Input.Bind(key, command)
	end
end

-- padKey: a controller button for it as well. Taken if free, or if it still
-- does what the engine shipped it doing (a pack may claim d-pad up from the
-- scoreboard, say) -- never from a button the player chose.
function Input.DefineCommand(command, def, defaultKey, padKey)
	if type(command) ~= "string" or COMMANDS[command] then return false end
	def = def or {}
	COMMANDS[command] = {
		order = def.order or 40,
		label = def.label or command,
		button = false,
		modalPassthrough = def.modalPassthrough == true,
		icon = def.icon ~= nil and tostring(def.icon) or nil,   -- (on the dial: CommandOn)
		exec = true,
	}
	if type(def.onPress) == "function" then
		local made = COMMANDS[command]
		made.button, made.exec = true, nil
		made.onPress, made.onRelease = def.onPress, def.onRelease
	end
	-- A button for it on a touch screen's top row: def.touch = its label
	-- (or true, for its own).
	if def.touch then
		Touch.AddButton(command, type(def.touch) == "string" and def.touch or def.label or command, command, "tap")
	end
	makeAction(command, COMMANDS[command])
	syncActionBindings()
	if defaultKey then
		table.insert(DEFAULT_BINDS, { defaultKey, command })
		table.insert(extraDefaults, { defaultKey, command })
		applyExtraDefault(defaultKey, command)
	end
	local padName = padKey and normalizeKey(padKey)
	if padName and isPadKey(padName) then
		local shipped = nil
		for _, pair in ipairs(GAMEPAD_DEFAULTS) do
			if pair[1] == padName and setOf(pair[2]) == "player" then shipped = pair[2] end
		end
		table.insert(GAMEPAD_DEFAULTS, { padName, command })
		local current = binds[padName]
		if not ownKey(command, true) and (current == nil or current == shipped) then
			Input.Bind(padName, command)
		end
	end
	return true
end

-- A game mode's own buttons, { dpadup = "+zombies_card", ... }, until nil
-- (AN OVERLAY, above). What was held is let go first.
function Input.Overlay(map)
	releaseHardwareButtons()
	overlay = nil
	if type(map) == "table" then
		overlay = {}
		for key, command in pairs(map) do
			local keyName = normalizeKey(key)
			if keyName and isPadKey(keyName) and type(command) == "string" then overlay[keyName] = command end
		end
	end
	syncActionBindings()
end

function Input.BindDefaults()
	for _, pair in ipairs(DEFAULT_BINDS) do
		Input.Bind(pair[1], shiftSwapped(pair[2]))
	end
	for _, pair in ipairs(GAMEPAD_DEFAULTS) do
		Input.Bind(pair[1], pair[2])
	end
	-- Ground strafing needs duck on the wheel; this is the cvar's whole
	-- meaning, now expressed as an ordinary pair of binds.
	if Config.cl_defaultScrollCrouch then
		Input.Bind("mwheelup", "+duck")
		Input.Bind("mwheeldown", "+duck")
	end
end

function Input.GetBind(key, set)
	local keyName = normalizeKey(key)
	if not keyName then return nil end
	return (BIND_SETS[set or "player"] or binds)[keyName]
end

-- Every key bound to a command. A command can have several -- that is the
-- point of a bind table -- so this returns a list, not a single key. Now:
-- with a game mode's own buttons over them (Input.Overlay). `own`: your binds
-- alone, whatever is running.
function Input.GetKeysFor(command, own)
	local out = {}
	local set = tableFor(command)
	local over = not own and set == binds
	for keyName, cmd in pairs(set) do
		if cmd == command and not (over and overlaid[keyName]) then table.insert(out, keyName) end
	end
	if over then
		for keyName, cmd in pairs(overlaid) do
			if cmd == command then table.insert(out, keyName) end
		end
	end
	table.sort(out)
	return out
end

-- For a settings menu. Only known commands appear; arbitrary binds are listed
-- by `bindlist` instead.
function Input.GetBindingList()
	local out = {}
	for cmd, def in pairs(COMMANDS) do
		table.insert(out, {
			command = cmd,
			label = def.label,
			order = def.order,
			button = def.button or false,
			-- Carried so a menu can say WHICH keyboard this row is on. Without
			-- it the vehicle rows read as duplicates of the movement ones.
			set = setOf(cmd),
			keys = Input.GetKeysFor(cmd, true),
		})
	end
	table.sort(out, function(a, b) return a.order < b.order end)
	return out
end

-- The keys this command ships with. For a settings menu's per-bind Reset,
-- which needs to restore ONE action rather than throw the whole table away --
-- bind_defaults is the wrong tool when a player has customised nine keys and
-- wants the tenth back.
function Input.DefaultKeysFor(command)
	local out = {}
	for _, pair in ipairs(DEFAULT_BINDS) do
		if shiftSwapped(pair[2]) == command then table.insert(out, pair[1]) end
	end
	for _, pair in ipairs(GAMEPAD_DEFAULTS) do
		if pair[2] == command then table.insert(out, pair[1]) end
	end
	return out
end

-- Turning cl_shiftsprint on or off: if Shift is on the other one of the
-- pair, every key on walk moves to sprint and every key on sprint to walk
-- (Alt follows Shift, and so does a gamepad's stick click). Judged by what
-- Shift does NOW, so setting it twice, or at load over binds that already
-- agree, changes nothing. Shift bound to something else entirely is left
-- alone and said so.
local function applyShiftSprint(quiet)
	local want = shiftSprints() and "+sprint" or "+speed"
	local onShift = Input.GetBind("shift")
	if onShift == want then return end
	if onShift ~= SHIFT_PAIR[want] then
		if not quiet then
			replyTo(("cl_shiftsprint: Shift is bound to %s, so walk and sprint were left where they are")
				:format(tostring(onShift or "nothing")))
		end
		return
	end
	local walkKeys, sprintKeys = Input.GetKeysFor("+speed", true), Input.GetKeysFor("+sprint", true)
	-- Not the controller's: its stick click is sprint either way.
	for _, keyName in ipairs(walkKeys) do
		if not isPadKey(keyName) then Input.Bind(keyName, "+sprint") end
	end
	for _, keyName in ipairs(sprintKeys) do
		if not isPadKey(keyName) then Input.Bind(keyName, "+speed") end
	end
end
Config.OnChange("cl_shiftsprint", function() applyShiftSprint() end)
-- A game mode taking it over, or handing it back (Zombies: Shift sprints).
Config.OnChange("mp_shiftsprint", function() applyShiftSprint(true) end)
Input.ApplyShiftSprint = applyShiftSprint

-- A KEY THE PLAYER SET BY HAND (the Keys page, `bind`): put on walk or
-- sprint, Shift is their choice of cl_shiftsprint too, or the next join would
-- trade the two back. Not while a game mode has the say.
function Input.BindByHand(key, command)
	local ok, reason = Input.Bind(key, command)
	if ok ~= false and normalizeKey(key) == "shift" and (tonumber(Config.Values.mp_shiftsprint) or -1) == -1 then
		local now = Input.GetBind("shift")
		if SHIFT_PAIR[now] and (now == "+sprint") ~= (Config.cl_shiftsprint == true) then
			Config.Set("cl_shiftsprint", now == "+sprint")
		end
	end
	return ok, reason
end

-- Put one command back to its shipped keys. Returns the keys it now has.
--
-- The command's CURRENT keys are cleared first, or a rebound action ends up
-- answering to both the new key and the old one -- which is not "reset", it
-- is "reset plus whatever you had".
--
-- A default key that some OTHER command has taken is claimed back, because
-- that is what resetting this row means. The displaced command is left with
-- its remaining keys, or none, which the menu shows honestly rather than
-- quietly restoring in turn.
function Input.ResetBind(command)
	local set = setOf(command)
	for _, keyName in ipairs(Input.GetKeysFor(command, true)) do
		Input.Unbind(keyName, set)
	end
	for _, keyName in ipairs(Input.DefaultKeysFor(command)) do
		Input.Bind(keyName, command)
	end
	return Input.GetKeysFor(command)
end

-- Clear every key on one command.
function Input.ClearBind(command)
	local set = setOf(command)
	for _, keyName in ipairs(Input.GetKeysFor(command, true)) do
		Input.Unbind(keyName, set)
	end
end

-- Both tables, under their set names.
-- `v` counts the times a default key was given another command: a profile
-- from before is moved over once (LoadBindings), and one that has been may
-- have the old command on that key again, if its owner puts it there.
local BINDS_VERSION = 5   -- 5: C is crouch and prone, X is free; 4: inspect is on the reload key, F and d-pad left are free; 2: Q and Triangle switch guns (they were "last slot"); 3: d-pad up is the scoreboard's outside Zombies

function Input.SaveBindings()
	return { v = BINDS_VERSION, player = table.clone(binds), vehicle = table.clone(vehicleBinds) }
end

-- READS THE OLD SHAPE TOO. A saved config from before the vehicle set existed
-- is a flat [key] = command table, and there are players holding one: loading
-- it as though the keys were set names would throw every binding they have
-- away and hand them the defaults, which is a worse first impression than the
-- feature is worth.
--
-- Told apart by their contents rather than by a version number, because the
-- old files do not have one: a table whose values are tables is the new
-- shape, and a table whose values are strings is the old one.
function Input.LoadBindings(data)
	if type(data) ~= "table" then return end
	Input.UnbindAll()

	local nested = false
	for _, value in pairs(data) do
		if type(value) == "table" then nested = true break end
	end

	if not nested then
		-- The old flat table. Every command in it predates the vehicle set,
		-- and Bind routes by command anyway, so this needs no translation.
		for keyName, cmd in pairs(data) do
			if type(cmd) == "string" then Input.Bind(keyName, cmd) end
		end
		if binds["q"] == "lastinv" then Input.Bind("q", "nextgun") end
		if binds["f"] == "+lookatweapon" then Input.Unbind("f") end
		if binds["x"] == "prone" and binds["c"] == "+duck" then Input.Unbind("x") end
		-- The vehicle keys have never been set on this profile, so they get
		-- what they ship with rather than nothing at all.
		for _, pair in ipairs(DEFAULT_BINDS) do
			if setOf(pair[2]) == "vehicle" then Input.Bind(pair[1], pair[2]) end
		end
		return
	end

	for _, name in ipairs({ "player", "vehicle" }) do
		local set = data[name]
		if type(set) == "table" then
			for keyName, cmd in pairs(set) do
				if type(cmd) == "string" then Input.Bind(keyName, cmd) end
			end
		end
	end

	-- G WAS DROP until grenades got their own key. A profile that still has
	-- the old default -- G on drop, nothing on +grenade -- moves to the new
	-- one: G throws, drop goes to H (if H is free), and the d-pad's down
	-- does the same. A G the player chose for something else is left alone.
	if binds["g"] == "drop" and #Input.GetKeysFor("+grenade", true) <= (binds["dpaddown"] == "+grenade" and 1 or 0) then
		Input.Bind("g", "+grenade")
		if Input.GetBind("h") == nil then Input.Bind("h", "drop") end
	end
	-- THE CONTROLLER'S SHOULDERS were weapon next / previous; now R1 throws
	-- a grenade and L1 holds the hotbar wheel, and drop is back on the
	-- d-pad's down. Only a profile still on the old layout is moved.
	if binds["buttonr1"] == "invnext" and binds["buttonl1"] == "invprev" then
		Input.Bind("buttonr1", "+grenade")
		Input.Bind("buttonl1", "+hotbarwheel")
	end
	if binds["dpaddown"] == "+grenade" then Input.Bind("dpaddown", "drop") end
	-- USE MOVED TO SQUARE (X), shared with reload: tap reloads, hold uses.
	-- A profile still on the old pair (X reload, Y use) moves; Y becomes
	-- the next weapon.
	if binds["buttonx"] == "+reload" and binds["buttony"] == "+use" then
		Input.Bind("buttonx", "+usereload")
		Input.Bind("buttony", "nextgun")
	end
	-- Q AND TRIANGLE went back to the last slot; they go round your guns now.
	if (tonumber(data.v) or 1) < 2 then
		for _, key in ipairs({ "q", "buttony" }) do
			if binds[key] == "lastinv" then Input.Bind(key, "nextgun") end
		end
	end
	-- D-PAD UP was taken for Zombies' shield, in every game. Zombies lays its
	-- own d-pad over these now (Input.Overlay): the scoreboard has it back.
	if (tonumber(data.v) or 1) < 3 and binds["dpadup"] == "zombies_shield" then Input.Bind("dpadup", "+showscores") end
	-- INSPECT is what the reload key does with nothing to reload: the two it had
	-- are free, unless you put it there yourself since.
	if (tonumber(data.v) or 1) < 4 then
		for _, key in ipairs({ "f", "dpadleft" }) do
			if binds[key] == "+lookatweapon" then Input.Unbind(key) end
		end
	end

	-- C GOES PRONE TOO, held, as Circle does: X, which did, is free (unless C is not your
	-- crouch key, or you put prone back on X yourself since).
	if (tonumber(data.v) or 1) < 5 and binds["x"] == "prone" and binds["c"] == "+duck" then Input.Unbind("x") end

	-- MELEE is V and R3 now. A profile from before: V off third person
	-- (still on the d-pad's right) and onto melee, R3 off prone (B held
	-- goes prone) and onto melee, and the Z melee of the first try gone.
	if binds["v"] == "thirdperson" or (binds["v"] == nil and #Input.GetKeysFor("+melee", true) == 0) then
		Input.Bind("v", "+melee")
	end
	if binds["z"] == "+melee" and binds["v"] == "+melee" then Input.Unbind("z") end
	if binds["buttonr3"] == "prone" or binds["buttonr3"] == nil then Input.Bind("buttonr3", "+melee") end

	-- Commands a pack defined: a profile saved before the pack existed has
	-- never heard of them, so they get their default key if it is free.
	for _, pair in ipairs(extraDefaults) do
		applyExtraDefault(pair[1], pair[2])
	end

	Input.ApplyPadDefaults()

	-- Shift as it should be NOW: a profile saved while a game mode had
	-- Shift sprinting (mp_shiftsprint) comes back with your own choice,
	-- and one joining such a mode gets the mode's.
	if Input.ApplyShiftSprint then Input.ApplyShiftSprint(true) end
end

-- THE CONTROLLER LAYOUT on a profile saved before it existed: each default
-- pad button goes on if that button is free and the command has no pad
-- button yet. A pad button someone chose is never moved. The one exception
-- is the stick click the old layout put on walk, which nobody chose --
-- there was no stick to walk with.
function Input.ApplyPadDefaults()
	if binds["buttonl3"] == "+speed" then Input.Unbind("buttonl3") end
	for _, pair in ipairs(GAMEPAD_DEFAULTS) do
		local key, command = pair[1], pair[2]
		local set = tableFor(command)
		if set[key] == nil then
			local hasPad = false
			for _, k in ipairs(Input.GetKeysFor(command, true)) do
				if isPadKey(k) then hasPad = true break end
			end
			if not hasPad then Input.Bind(key, command) end
		end
	end
end

-- A key's name as a person reads it, for the Controls menu, where keyboard
-- and pad sit side by side: "Pad A" (or "Pad Cross"), "D-pad Up".
function Input.DisplayKey(keyName)
	if not isPadKey(keyName) then return keyName end
	local name = Gamepad.ButtonName(keyName)
	if name:sub(1, 5) == "D-pad" then return name end
	return "Pad " .. name
end
Input.IsPadKey = isPadKey

--=====================================================================
-- KEY PROMPTS
--=====================================================================
-- "[E] Pick up AK-47" on a keyboard and "[Y] Pick up AK-47" on a pad: every
-- prompt that names a key asks here, so it names the key for whatever was
-- touched last, as it is bound now, by the name printed on it.

-- Whether the pad is what was touched last.
function Input.UsingPad() return Gamepad.UsingPad() end
-- Whether the touch controls are how you are playing (Player/Touch).
function Input.UsingTouch() return Touch.InUse() end

-- A TOUCH BUTTON, pressed and let go (Player/Touch): as a key would be, held
-- by its own source so a key on the same command does not let it go. Not
-- while a menu is open, unless the command works there (togglemenu).
function Input.TouchDown(command, source)
	if type(command) ~= "string" then return end
	local def = COMMANDS[command]
	if modalActive and not (def and def.modalPassthrough) then return end
	dispatchDown(command, source or "touch")
end

function Input.TouchUp(command, source)
	if type(command) ~= "string" then return end
	dispatchUp(command, source or "touch")
end

-- Fires (with UsingPad) when that changes, or when the pad's button names do
-- -- for a prompt that is drawn once rather than every frame.
Input.DeviceChanged = Gamepad.Changed.Event

-- One key's name for a prompt: "E", "SPACE", "MOUSE1", "A", "Cross".
function Input.KeyName(keyName)
	if isPadKey(keyName) then return Gamepad.ButtonName(keyName) end
	return string.upper(tostring(keyName))
end

-- The same for a prompt written with ButtonIcons.Write: a controller's button
-- as a picture of it.
local function keyMark(keyName)
	if isPadKey(keyName) then return ButtonIcons.Mark(keyName) end
	return string.upper(tostring(keyName))
end

-- The key to show for a command, or nil when it has none. The device in use
-- first; failing that any key it has, unless `strict` -- for a prompt that
-- would rather show nothing than a keyboard key to someone on a pad.
-- KeyLabel is the key's name, for plain text; KeyMark is for ButtonIcons.Write.
local function keyOf(command, strict, say)
	-- On a touch screen: the button it is on.
	if Touch.InUse() then
		local onScreen = Touch.LabelFor(command)
		if onScreen or strict then return onScreen end
	end
	local keys = Input.GetKeysFor(command)
	local pad = Gamepad.UsingPad()
	for _, keyName in ipairs(keys) do
		if isPadKey(keyName) == pad then return say(keyName) end
	end
	if strict or #keys == 0 then return nil end
	return say(keys[1])
end
function Input.KeyLabel(command, strict) return keyOf(command, strict, Input.KeyName) end
function Input.KeyMark(command, strict) return keyOf(command, strict, keyMark) end

-- Bind syntax, so the output pastes straight back into the console or a cfg.
--
-- Both sets, in one list and with no marker between them: `bind` routes by
-- the command, so `bind w "+vthrottle"` lands in the vehicle table wherever
-- it is typed. A file that had to say which keyboard each line was for would
-- be a second thing to get wrong.
function Input.WriteBinds()
	local lines = {}
	for _, name in ipairs({ "player", "vehicle" }) do
		local set = BIND_SETS[name]
		local keys = {}
		for keyName in pairs(set) do table.insert(keys, keyName) end
		table.sort(keys)
		for _, keyName in ipairs(keys) do
			table.insert(lines, ('bind %s "%s"'):format(keyName, set[keyName]))
		end
	end
	return lines
end

--=====================================================================
-- BUILD
--=====================================================================

local function buildContext()
	context = Instance.new("InputContext")
	context.Name = "GlacierGameplay"
	-- High priority with Sink so our bindings consume input before the default
	-- PlayerScripts contexts see it -- otherwise Roblox's own character
	-- controller competes for the movement keys. ContextActionService's
	-- High (3000): at 2000 it tied with Roblox's controls, and a tie goes to
	-- whichever was bound LAST -- see disableDefaultControls.
	context.Priority = Enum.ContextActionPriority.High.Value
	context.Sink = true
	context.Parent = plr

	for cmd, def in pairs(COMMANDS) do
		makeAction(cmd, def)
	end
end

-- ROBLOX'S OWN CHARACTER CONTROLS, OFF. There is no Roblox character to
-- move, but the PlayerModule still switches to its gamepad controller the
-- moment a pad is touched, and that binds A to its own jump and swallows
-- it. Bound after our context, it won the tie, so A never reached +jump
-- (Space was fine only because the keyboard controller is set up before
-- this script runs). Turned off once rather than out-prioritised forever.
local function disableDefaultControls()
	local scripts = plr:WaitForChild("PlayerScripts", 10)
	local module = scripts and scripts:WaitForChild("PlayerModule", 10)
	if not module then return end
	local ok, err = pcall(function()
		require(module):GetControls():Disable()
	end)
	if not ok then
		warn("[Input] could not turn off Roblox's default controls: " .. tostring(err))
	end
end

--=====================================================================
-- SCROLL LAYER
--=====================================================================

local function bindScroll()
	table.insert(conns, UserInputService.InputChanged:Connect(function(input, processed)
		if processed or modalActive then return end
		if input.UserInputType ~= Enum.UserInputType.MouseWheel then return end

		local keyName = input.Position.Z > 0 and "mwheelup" or "mwheeldown"
		local cmd = commandFor(keyName)
		-- THE ZOOM, where a mode has it on, in place of the weapons.
		if ZoomCam.Wheel(keyName == "mwheeldown", cmd) then return end
		if not cmd then return end

		local def = COMMANDS[cmd]
		if def and def.button then
			-- The wheel has no held state, so an expiry timestamp stands in for
			-- one. This is how CS players bind duck to the wheel for ground
			-- strafing: each notch is a brief press.
			--
			-- GAME time, not os.clock(): the pulse has to span a consistent
			-- number of physics ticks, and under host_timescale 0.25 a wall
			-- clock pulse would cover a quarter as many.
			scrollPulse[cmd] = (State.gameTime or 0) + (Config.cl_scrollPulseTime or 0.14)
			buttonPress(cmd, "scroll:" .. SCROLL_KEYS[keyName])
		else
			dispatchDown(cmd, "scroll:" .. SCROLL_KEYS[keyName])
		end
	end))
end

-- Decays pulses. Called from UpdateWishDir, which runs once per physics frame.
local function tickScroll()
	local now = State.gameTime or 0
	for cmd, expiry in pairs(scrollPulse) do
		if now >= expiry then
			scrollPulse[cmd] = nil
			buttonRelease(cmd, "scroll:Up")
			buttonRelease(cmd, "scroll:Down")
		end
	end
end

--=====================================================================
-- RAW DISPATCH  (arbitrary bound commands)
--=====================================================================

-- Returns the KeyCode this input represents, or nil if it isn't a discrete
-- press. Filtering on UserInputType rather than testing the KeyCode against
-- Unknown: Unknown is deprecated, and the type is the authoritative answer to
-- "is there a bindable key here" anyway.
-- A stick is an axis, not a press: moving one raises InputBegan like a button
-- would, and treating that as a key is how a rebind prompt "captured" a
-- stick nudged on the way to pressing something.
local STICKS = { [Enum.KeyCode.Thumbstick1] = true, [Enum.KeyCode.Thumbstick2] = true }

local NOT_BUTTONS = {
	[Enum.UserInputType.MouseMovement] = true, [Enum.UserInputType.MouseWheel] = true,
	[Enum.UserInputType.Touch] = true, [Enum.UserInputType.TextInput] = true,
}

local function keyCodeFor(input)
	local t = input.UserInputType
	if t == Enum.UserInputType.Keyboard or t == Enum.UserInputType.Gamepad1 then
		if STICKS[input.KeyCode] then return nil end
		return input.KeyCode
	end
	local mapped = MOUSE_TYPE_TO_KEYCODE[t]
	if mapped then return mapped end
	-- ANY OTHER BUTTON the engine reports with a key code -- a mouse's side
	-- buttons, where Roblox passes them on -- binds as that key.
	if not NOT_BUTTONS[t] and not t.Name:match("^Gamepad") then
		local kc = input.KeyCode
		if kc and kc ~= Enum.KeyCode.Unknown and not STICKS[kc] then return kc end
	end
	return nil
end

-- Every button a pad has, for asking which are held.
local PAD_BUTTONS = {}
for _, name in ipairs({ "ButtonA", "ButtonB", "ButtonX", "ButtonY", "ButtonL1", "ButtonR1",
	"ButtonL2", "ButtonR2", "ButtonL3", "ButtonR3", "ButtonStart", "ButtonSelect",
	"DPadUp", "DPadDown", "DPadLeft", "DPadRight" }) do
	local ok, kc = pcall(function() return Enum.KeyCode[name] end)
	if ok and kc then table.insert(PAD_BUTTONS, kc) end
end

-- Only for commands with no InputAction. Those DO have one and are dispatched
-- by the context, so handling them here as well would fire everything twice.
local function bindRawDispatch()
	table.insert(conns, UserInputService.InputBegan:Connect(function(input)
		-- (Used: a menu's press, and the menu has gone with it.)
		if modalActive or Press.Used(input) then return end
		local kc = keyCodeFor(input)
		if not kc then return end

		local cmd = commandFor(keyNameFor(kc))
		if not cmd then return end
		local def = COMMANDS[cmd]
		-- A mouse's side button: no InputBinding fires it (rawOnly), so it
		-- is pressed from here, whatever it is bound to.
		if def and rawOnly(kc) then
			if not Typing.Now() then dispatchDown(cmd, "rawkey") end
			return
		end
		-- A PAD BUTTON'S BACKUP for a held command (+melee on R3, +sprint on
		-- L3): its InputAction should press it; a moment later, if it has
		-- not, it is pressed from here -- and let go with the button. Some
		-- buttons (the stick presses) don't always reach the action.
		-- (Pressed since the button was last let go: that was this press. Not "in the last
		-- moment": on a slow frame the action may have run well before this.)
		local since = keyUpAt[kc] or 0
		if def and def.button and input.UserInputType == Enum.UserInputType.Gamepad1 then
			task.delay(0.08, function()
				if modalActive or (actionPressedAt[cmd] or 0) > since then return end
				buttonPress(cmd, "rawpad")
				rawPadHeld[kc] = cmd
				-- Let go already (a tap): a press and a release, so it registers.
				if not padButtonDown(kc) then
					rawPadHeld[kc] = nil
					buttonRelease(cmd, "rawpad")
				end
			end)
			return
		end
		if def then
			-- THE BACKUP for a one-shot command defined at runtime (chat's T,
			-- a pack's backpack key): its InputAction should have fired; if a
			-- moment later it has not, it runs from here. Never twice: the
			-- action's own press is what this waits to see.
			if (def.exec or def.raw) and not Typing.Now() then
				task.delay(0.08, function()
					if (lastFired[cmd] or 0) <= since and not modalActive then
						lastFired[cmd] = os.clock()
						pressCommand(cmd, def)
					end
				end)
			end
			return
		end
		dispatchDown(cmd, "action")
	end))

	table.insert(conns, UserInputService.InputEnded:Connect(function(input)
		local kc = keyCodeFor(input)
		if not kc then return end
		keyUpAt[kc] = os.clock()

		local held = rawPadHeld[kc]
		if held then
			rawPadHeld[kc] = nil
			buttonRelease(held, "rawpad")
		end
		local cmd = commandFor(keyNameFor(kc))
		if not cmd then return end
		if COMMANDS[cmd] then
			if rawOnly(kc) then dispatchUp(cmd, "rawkey") end
			return
		end
		dispatchUp(cmd, "action")
	end))
end

--=====================================================================
-- MODAL PASSTHROUGH
--=====================================================================

-- Commands flagged modalPassthrough have to keep working while input is
-- suppressed, or the console can be opened and never closed: Refresh disables
-- the InputContext, and a disabled context delivers no Pressed events.
--
-- gameProcessed is deliberately ignored. The console focuses a TextBox, which
-- marks every subsequent keypress as processed; honouring it would make the
-- close key dead exactly when it's needed.
local function bindModalPassthrough()
	table.insert(conns, UserInputService.InputBegan:Connect(function(input)
		if not modalActive then return end

		local kc = keyCodeFor(input)
		if not kc then return end

		local keyName = keyNameFor(kc)
		local cmd = commandFor(keyName)
		local def = cmd and COMMANDS[cmd]

		-- TYPING IS NOT A KEYPRESS. With the console or the chat box focused,
		-- a key that types a character is text, not a bind: an M in a chat
		-- message must not open the menu, nor an I the backpack. Keys that
		-- type nothing (F1, Escape) still pass, and so does the console's own
		-- key, which is how a focused console gets closed.
		if def and Typing.Now()
			and cmd ~= "toggleconsole"
			and (keyName == "space" or (keyName and #keyName == 1)) then
			return
		end

		if def and def.modalPassthrough and Press.Take(input) then
			-- Press only. A held command here would need release tracking the
			-- disabled context can't provide.
			pressCommand(cmd, def)
		end
	end))
end

--=====================================================================
-- CAPTURE (for a "press an input" rebind prompt)
--=====================================================================

-- Disables gameplay input, waits for one input, restores.
-- Returns a canonical key name ("mouse1", "mwheeldown", "w"), or nil if the
-- player pressed Escape or it timed out.
function Input.CaptureNextInput(timeout)
	local release = Input.PushModal()

	local result, done = nil, false
	local capturedPad = nil
	local local_conns = {}

	-- A CONTROLLER'S PRESS THAT OPENED THE PROMPT IS NOT THE ANSWER TO IT.
	-- A held at the moment the prompt opens is ignored until it is let go,
	-- and nothing counts for the first instant -- or the very press that
	-- started the capture would be what it captured.
	local opened = os.clock()
	local held = {}
	for _, kc in ipairs(PAD_BUTTONS) do
		if padButtonDown(kc) then held[kc] = true end
	end

	-- Roblox's own menu navigation is off while waiting: otherwise the d-pad
	-- moves the selection, B drops it and A presses the selected row again,
	-- all while being bound.
	local navWas = GuiService.GuiNavigationEnabled
	pcall(function() GuiService.GuiNavigationEnabled = false end)

	table.insert(local_conns, UserInputService.InputBegan:Connect(function(input)
		local t = input.UserInputType
		if t == Enum.UserInputType.Keyboard and input.KeyCode == Enum.KeyCode.Escape then
			done = true
			return
		end
		if os.clock() - opened < 0.2 then return end
		local kc = keyCodeFor(input)
		if not kc or held[kc] then return end
		result = keyNameFor(kc)
		if t == Enum.UserInputType.Gamepad1 then capturedPad = kc end
		done = true
	end))

	table.insert(local_conns, UserInputService.InputEnded:Connect(function(input)
		held[input.KeyCode] = nil
	end))

	table.insert(local_conns, UserInputService.InputChanged:Connect(function(input)
		if input.UserInputType ~= Enum.UserInputType.MouseWheel then return end
		result = input.Position.Z > 0 and "mwheelup" or "mwheeldown"
		done = true
	end))

	-- Real clock: this is a UI timeout, not gameplay timing.
	local start = os.clock()
	while not done and (not timeout or os.clock() - start < timeout) do
		task.wait()
	end

	-- A PAD BUTTON IS ANSWERED ON ITS WAY DOWN, and letting it go would press
	-- whatever is selected -- the row that asked, which would ask again, for
	-- ever. So the prompt stays open until the button is back up.
	if capturedPad then
		local deadline = os.clock() + 3
		while padButtonDown(capturedPad) and os.clock() < deadline do
			task.wait()
		end
		task.wait(0.05)
	end

	for _, c in ipairs(local_conns) do c:Disconnect() end
	pcall(function() GuiService.GuiNavigationEnabled = navWas end)
	release()
	return result
end

--=====================================================================
-- MODAL
--=====================================================================

-- Modal state has three independent sources, OR'd together:
--   1. MODAL_GUIS -- polled once per frame
--   2. PushModal/PopModal or SetModal -- for anything without a GUI to watch
--   3. A focused TextBox
local modalOwners = {}
local playerGui
local guiCache = {}
local nextGuiScan = 0
local initClock = 0
local guiWarned = {}

local function resolveGui(name)
	local cached = guiCache[name]
	if cached and cached.Parent and cached:IsDescendantOf(playerGui) then
		return cached
	end
	guiCache[name] = nil
	return nil
end

-- A recursive FindFirstChild per missing name per frame is wasteful when the
-- list contains GUIs that don't exist yet (or at all), so misses are rescanned
-- on a timer instead. A quarter second is far below the time it takes anyone
-- to notice a cursor.
local function scanForMissingGuis()
	if not playerGui then return end
	local now = os.clock()
	if now < nextGuiScan then return end
	nextGuiScan = now + 0.25

	for _, name in ipairs(MODAL_GUIS) do
		if not guiCache[name] then
			local found = playerGui:FindFirstChild(name, true)
			if found then
				guiCache[name] = found
				guiWarned[name] = nil
			elseif not guiWarned[name] and os.clock() - initClock > 5 then
				-- Five seconds of grace: GUIs are cloned into PlayerGui by other
				-- scripts on their own schedule, so a miss during the first
				-- moments after Init is expected and not worth a warning.
				guiWarned[name] = true
				warn(("[Input] MODAL_GUIS entry %q still not found under PlayerGui " ..
					"after 5s -- run Input.DumpGuis() with it open"):format(name))
			end
		end
	end
end

local function anyModalGuiOpen()
	if not playerGui then return false end
	scanForMissingGuis()

	for _, name in ipairs(MODAL_GUIS) do
		local gui = resolveGui(name)
		if gui then
			-- ScreenGui and friends use Enabled; Frames and other GuiObjects use
			-- Visible. Anything that is neither is a name collision -- a Folder or
			-- a layout object caught by the recursive search -- and defaulting it
			-- to "open" would pin the cursor free forever with no visible cause.
			if gui:IsA("LayerCollector") then
				if gui.Enabled then return true end
			elseif gui:IsA("GuiObject") then
				if gui.Visible then return true end
			else
				warn(("[Input] MODAL_GUIS entry %q resolved to a %s, which has no " ..
					"Enabled or Visible property -- ignoring"):format(name, gui.ClassName))
				guiCache[name] = nil
			end
		end
	end
	return false
end

function Input.PushModal()
	modalCount += 1
	Input.Refresh()

	-- Returned so a caller can do `local release = Input.PushModal()` and call
	-- release() from a single cleanup path. Calling it twice is a no-op, so a
	-- double-close can't underflow the count.
	local released = false
	return function()
		if released then return end
		released = true
		Input.PopModal()
	end
end

function Input.PopModal()
	modalCount = math.max(modalCount - 1, 0)
	Input.Refresh()
end

-- owner: any unique key (a string, or the instance itself). Idempotent, so
-- calling it with the same value twice can't skew the count.
function Input.SetModal(owner, active)
	if active then
		if modalOwners[owner] then return end
		modalOwners[owner] = true
		Input.PushModal()
	else
		if not modalOwners[owner] then return end
		modalOwners[owner] = nil
		Input.PopModal()
	end
end

function Input.IsModal()
	return modalActive
end

-- A held button can't deliver its release once the context is disabled, so
-- every hardware source is dropped by hand. The console source is left alone:
-- a +jump typed into the console is meant to latch until -jump.
function releaseHardwareButtons()
	for cmd, def in pairs(COMMANDS) do
		if def.button then
			local silent = def.keepOnModal or false
			buttonRelease(cmd, "action", silent)
			buttonRelease(cmd, "scroll:Up", silent)
			buttonRelease(cmd, "scroll:Down", silent)
		end
	end
	table.clear(scrollPulse)
end

--=====================================================================
-- CONTEXT
--=====================================================================

-- WHICH KEYBOARD IS LIVE. "player" on foot, "vehicle" while driving -- see
-- the note on the two bind tables above.
--
-- Two things have to happen on a switch and both of them are the kind that
-- get forgotten:
--
--   RELEASE WHAT WAS HELD. Getting into a car with W down would otherwise
--   leave +forward latched with no key able to clear it, and the player walks
--   for the rest of the round after they get out.
--
--   RE-PRESS WHAT IS STILL HELD, under the new command. Running at a car
--   holding W and pressing E should drive away, not sit there until you let
--   go of W and take hold of it again. Roblox fires Pressed when a binding
--   is CREATED for a key that is already down on no version of this, so the
--   keys actually down are read back and dispatched by hand.
function Input.SetContext(name)
	name = BIND_SETS[name] and name or "player"
	if name == activeSet then return end

	releaseHardwareButtons()
	activeSet = name
	syncActionBindings()

	-- What the hands are actually doing, right now.
	for _, input in ipairs(UserInputService:GetKeysPressed()) do
		local cmd = commandFor(keyNameFor(input.KeyCode))
		local def = cmd and COMMANDS[cmd]
		-- BUTTONS ONLY. A one-shot -- exit the car, toggle the menu -- is an
		-- edge, and re-firing it here would exit the car on the very frame
		-- you got into it.
		if def and def.button then buttonPress(cmd, "action") end
	end
end

function Input.Context()
	return activeSet
end

-- Recomputes modal state and applies it. Safe and cheap to call every frame;
-- everything below writes only on an actual change.
function Input.Refresh()
	-- Each source is evaluated into its own local rather than chained with `or`.
	-- Short-circuiting would skip anyModalGuiOpen(), which is what drives the
	-- GUI rescan -- so a focused TextBox or any Push/SetModal would freeze the
	-- cache and the names would never resolve after a startup miss.
	local textFocused = Typing.Now()
	local guiOpen = anyModalGuiOpen()
	local active = modalCount > 0 or textFocused or guiOpen

	if active ~= modalActive then
		modalActive = active
		if context then context.Enabled = not active end
		if active then releaseHardwareButtons() end
	end

	-- Compared against the live properties rather than a cached copy on purpose:
	-- the engine resets MouseBehavior to Default on window focus loss or when a
	-- Modal GuiButton appears, and a cache would never see it.
	-- (Nor is there a mouse to lock, by touch.)
	-- THE CAMERA LOOSE (Player/FreeLook): the cursor is yours, and stays where it is
	-- while the right button turns the view.
	local cursor = not active and FreeLook.Cursor()
	local behavior = (active or Touch.InUse()) and Enum.MouseBehavior.Default
		or cursor and (FreeLook.Turning() and Enum.MouseBehavior.LockCurrentPosition or Enum.MouseBehavior.Default)
		or Enum.MouseBehavior.LockCenter
	if UserInputService.MouseBehavior ~= behavior then
		UserInputService.MouseBehavior = behavior
	end
	local icon = active or cursor
	if UserInputService.MouseIconEnabled ~= icon then
		UserInputService.MouseIconEnabled = icon
	end
end

Input.UpdateMouse = Input.Refresh

function Input.DebugModal()
	local out = {
		"=== Input modal state ===",
		("  modalActive   : %s"):format(tostring(modalActive)),
		("  modalCount    : %d"):format(modalCount),
		("  textFocused   : %s"):format(tostring(Typing.Now())),
		("  contextEnabled: %s"):format(context and tostring(context.Enabled) or "<no context>"),
		("  playerGui     : %s"):format(playerGui and playerGui:GetFullName() or "<nil -- Init not run>"),
	}

	local owners = {}
	for owner in pairs(modalOwners) do table.insert(owners, tostring(owner)) end
	table.insert(out, ("  setModal      : %s"):format(#owners > 0 and table.concat(owners, ", ") or "<none>"))

	table.insert(out, "  MODAL_GUIS:")
	for _, name in ipairs(MODAL_GUIS) do
		local gui = playerGui and playerGui:FindFirstChild(name, true)
		if not gui then
			table.insert(out, ("    %-16s NOT FOUND"):format(name))
		elseif gui:IsA("LayerCollector") then
			table.insert(out, ("    %-16s %s  Enabled=%s"):format(name, gui.ClassName, tostring(gui.Enabled)))
		elseif gui:IsA("GuiObject") then
			table.insert(out, ("    %-16s %s  Visible=%s"):format(name, gui.ClassName, tostring(gui.Visible)))
		else
			table.insert(out, ("    %-16s %s  <no Enabled/Visible>"):format(name, gui.ClassName))
		end
	end

	table.insert(out, ("  MouseBehavior   : %s"):format(UserInputService.MouseBehavior.Name))
	table.insert(out, ("  MouseIconEnabled: %s"):format(tostring(UserInputService.MouseIconEnabled)))

	local held = {}
	for cmd, down in pairs(buttonDown) do
		if down then
			local srcs = {}
			for s in pairs(buttonSources[cmd] or {}) do table.insert(srcs, s) end
			table.insert(held, ("%s [%s]"):format(cmd, table.concat(srcs, ",")))
		end
	end
	table.insert(out, ("  held buttons    : %s"):format(#held > 0 and table.concat(held, ", ") or "<none>"))

	return table.concat(out, "\n")
end

--=====================================================================
-- WISH DIRECTION
--=====================================================================

function Input.UpdateWishDir()
	Input.Refresh()
	Gamepad.Poll()
	State.dbgWishCalls = (State.dbgWishCalls or 0) + 1
	tickScroll()

	-- Two freeze mechanisms exist: the per-player attribute and the mp_frozen
	-- cvar the gamemode replicates. Honour both -- checking only one meant a
	-- freezetime set through the other did nothing.
	local frozen = plr:GetAttribute("Frozen") or Config.mp_frozen

	-- (State.menuFreeze: the mod menu open with Freeze Controls When Open.)
	if frozen or modalActive or State.isDiving or State.menuFreeze then
		State.wishDir = Vector3.zero
		-- Was omitted on the frozen path, so a freezetime jump fed ABH the
		-- last held direction.
		State.forwardMoveAxis = 0
		State.sideMoveAxis = 0
		-- And the car, for the same reason: a freezetime with the throttle
		-- held would otherwise pull away the instant the freeze lifted.
		State.vehicleThrottleAxis = 0
		State.vehicleSteerAxis = 0
		State.vehicleHandbrake = false
		return
	end

	local fwd, side = 0, 0
	if isDown("+forward")   then fwd += 1 end
	if isDown("+back")      then fwd -= 1 end
	if isDown("+moveright") then side += 1 end
	if isDown("+moveleft")  then side -= 1 end

	-- THE LEFT STICK, when no movement key is held: its direction, and how
	-- far over it is as a share of full speed (Physics reads wishScale).
	State.wishScale = 1
	local stick, travel = Gamepad.Move()
	if travel > 0 and fwd == 0 and side == 0 then
		fwd, side = stick.Y, stick.X
		State.wishScale = travel
	end
	-- THE TOUCH STICK, the same way.
	local tStick, tTravel = Touch.Move()
	if tTravel > 0 and fwd == 0 and side == 0 then
		fwd, side = tStick.Y, tStick.X
		State.wishScale = tTravel
	end

	-- The signed forward axis survives separately: wishDir is normalised and
	-- rotated, so ABH can't recover the sign from it.
	State.forwardMoveAxis = fwd

	-- And the side axis, for the same reason plus one more: a car steers with
	-- the WHEELS, so it needs A and D raw. Deriving them back out of wishDir
	-- would mean the camera decides which way the front wheels point, and
	-- looking out of the side window would turn the car.
	State.sideMoveAxis = side

	-- THE CAR'S OWN AXES, off the car's own keys.
	--
	-- Separate from the walking pair rather than derived from them, which is
	-- the whole of the vehicle bind set being real: with these derived, moving
	-- strafe-left to Q would move the steering with it and there would be no
	-- way to say a car brakes on a key that does something else on foot.
	--
	-- Published unconditionally, not only while seated. Input has no idea
	-- whether you are in a car -- Vehicle does -- and a pair of axes that only
	-- existed some of the time would be a nil for whoever read them first.
	local drive, steer = 0, 0
	if isDown("+vthrottle") then drive += 1 end
	if isDown("+vbrake")    then drive -= 1 end
	if isDown("+vright")    then steer += 1 end
	if isDown("+vleft")     then steer -= 1 end

	-- A controller drives by travel: the triggers' for throttle and brake,
	-- the stick's for steering -- whichever says more, it or the keys.
	if Gamepad.UsingPad() then
		local l2, r2 = Gamepad.Triggers()
		local padDrive = r2 - l2
		if math.abs(padDrive) > math.abs(drive) then drive = padDrive end
		if math.abs(stick.X) > math.abs(steer) then steer = stick.X end
	end

	-- The touch stick drives too: up and down for the pedals, across to steer.
	if tTravel > 0 then
		if math.abs(tStick.Y) > math.abs(drive) then drive = tStick.Y end
		if math.abs(tStick.X) > math.abs(steer) then steer = tStick.X end
	end

	State.vehicleThrottleAxis = drive
	State.vehicleSteerAxis = steer
	State.vehicleHandbrake = isDown("+handbrake")

	local inputVector = Vector3.new(side, 0, -fwd)
	if inputVector.Magnitude > 0 then
		local flatCam = CFrame.new(cam.CFrame.Position)
			* CFrame.Angles(0, math.rad(State.cameraX or 0), 0)
		State.wishDir = flatCam:VectorToWorldSpace(inputVector.Unit)
	else
		State.wishDir = Vector3.zero
	end
end

--=====================================================================
-- MOUSE LOOK
--=====================================================================

-- Mouse delta stays on UserInputService: the action system handles discrete
-- actions and axes, not raw relative motion.
local lastMouseDelta = Vector3.zero

local function bindMouseLook()
	table.insert(conns, UserInputService.InputChanged:Connect(function(input)
		if modalActive then return end
		if Typing.Now() then return end
		if input.UserInputType ~= Enum.UserInputType.MouseMovement then return end
		-- The hotbar wheel is picking with the mouse: the view holds still.
		if State.wheelOpen then return end
		-- The camera loose: only while the right button turns it.
		if FreeLook.Cursor() and not FreeLook.Turning() then return end

		local sens = Config.sensitivity or 0.2
		local dx, dy = input.Delta.X, input.Delta.Y

		-- HL's mouse filter: this sample averaged with the last one. Held
		-- whether the filter is on or not, so switching it on mid-game
		-- averages against a real previous delta rather than against zero --
		-- which would otherwise halve the first frame's movement.
		if Config.m_filter then
			dx = (dx + lastMouseDelta.X) * 0.5
			dy = (dy + lastMouseDelta.Y) * 0.5
		end
		lastMouseDelta = input.Delta

		local pitch = (Config.m_pitch or 1)
		if Config.m_invert then pitch = -pitch end

		-- A CHASE CAMERA sweeps a far wider arc for the same wrist movement
		-- than an over-the-shoulder aim does, so the sensitivity that suits
		-- shooting is usually too fast in a car. A multiplier rather than a
		-- second sensitivity cvar, so raising the main one still raises both.
		if State.inVehicle then
			local vehicleScale = tonumber(Config.cl_vehicle_sensitivity)
			sens = sens * ((vehicleScale and vehicleScale > 0) and vehicleScale or 1)
		end

		-- Slower through a scope (its sensitivity), eased with the zoom.
		sens = sens * (State.scopeSensitivity or 1)

		State.cameraX = (State.cameraX or 0) - dx * sens * (Config.m_yaw or 1)
		State.cameraY = math.clamp((State.cameraY or 0) - dy * sens * pitch, -89, 89)

		-- WHEN the mouse last moved, for the vehicle camera's auto-centre.
		-- Recorded here rather than measured there because this is the only
		-- place that knows a real movement happened: the camera runs every
		-- frame whether or not anything was touched.
		--
		-- After the deltas are applied, and only for a delta that did
		-- something -- a MouseMovement event with a zero delta arrives on
		-- some setups every frame, and treating those as input would mean the
		-- camera never re-centred at all.
		if dx ~= 0 or dy ~= 0 then
			State.lastLookAt = State.gameTime or os.clock()
		end
	end))
end

--=====================================================================
-- INIT
--=====================================================================

function Input.Init()
	if context then return end
	playerGui = plr:WaitForChild("PlayerGui")
	initClock = os.clock()

	buildContext()
	task.spawn(disableDefaultControls)
	bindScroll()
	bindMouseLook()
	bindRawDispatch()
	bindModalPassthrough()

	Input.BindDefaults()
	Input.Refresh()
	-- A mode with the camera's zoom starting or stopping: what the right stick's press does.
	-- (What was held is let go first, as for a mode's own buttons.)
	for _, key in ipairs({ "sv_camera_zoom", "cl_camera_zoom_stick", "sv_camera_zoom_free", "cl_camera_free" }) do
		table.insert(conns, { Disconnect = Config.OnChange(key, function()
			releaseHardwareButtons()
			syncActionBindings()
		end) })
	end

	-- POLLED HERE, by Input, every frame.
	--
	-- Refresh was called from the client's render loop, below a
	-- `if not State.playerBody then return end` guard -- so while the player
	-- was on the join screen, not yet spawned, it never ran at all. Modal
	-- state was then frozen at whatever the single Init-time call had seen,
	-- and whether that was right came down to a race: if the menu ScreenGui
	-- had replicated into PlayerGui AND been enabled before Init, the cursor
	-- appeared and Resume was clickable; if Init won, MouseBehavior stayed
	-- LockCenter, the cursor stayed hidden, and the button could not be
	-- clicked at all. About half the time, with a restart as the only cure.
	--
	-- Owning the poll here is the fix rather than moving that one call above
	-- that one guard, because the failure was never really about the guard:
	-- it was that whether the cursor works depended on a caller in another
	-- module remembering to call this unconditionally. It does not any more.
	--
	-- Heartbeat rather than RenderStepped: nothing here draws, and the writes
	-- below are all no-ops unless something actually changed.
	table.insert(conns, RunService.Heartbeat:Connect(function()
		Input.Refresh()
		-- Rumble timers, and a menu opened from the pad getting its first
		-- button selected.
		Gamepad.Update(modalActive)
	end))
end

function Input.Destroy()
	-- These were never stored, so Destroy left three UserInputService
	-- connections live: a Destroy/Init cycle doubled mouse sensitivity and
	-- fired every scroll bind twice.
	for _, c in ipairs(conns) do c:Disconnect() end
	table.clear(conns)

	if context then
		context:Destroy()
		context = nil
	end

	playerGui = nil
	nextGuiScan = 0
	initClock = 0
	table.clear(actions)
	table.clear(actionBindings)
	table.clear(buttonSources)
	table.clear(buttonDown)
	table.clear(scrollPulse)
	table.clear(guiCache)
	table.clear(guiWarned)
	modalActive = false
end

--=====================================================================
-- CONSOLE COMMANDS
--=====================================================================

Config.Command("bind", {
	args = { "string", "rest?" },
	help = "bind a key to a command, or show what it's bound to",
	run = function(ctx, key, command)
		local keyName = normalizeKey(key)
		if not keyName then
			return false, ("unknown key '%s'"):format(key)
		end

		if command == nil then
			-- BOTH SETS. A key means one thing on foot and can mean another
			-- while driving, and reporting only the first would make the
			-- second look unbound to anyone trying to find out why W does
			-- something unexpected in a car.
			local said = false
			for _, name in ipairs({ "player", "vehicle" }) do
				local cur = BIND_SETS[name][keyName]
				if cur then
					said = true
					ctx.reply(name == "player"
						and ('bind %s "%s"'):format(keyName, cur)
						or ('bind %s "%s"   (while driving)'):format(keyName, cur))
				end
			end
			if not said then ctx.reply(("%s is not bound"):format(keyName)) end
			return
		end

		local ok, reason = Input.BindByHand(keyName, command)
		if not ok then return false, reason end
		ctx.reply(('bind %s "%s"'):format(keyName, command))
	end,
})

Config.Command("unbind", {
	args = { "string", "string?" },
	help = "clear a key's binding; add 'vehicle' to clear the driving one",
	run = function(ctx, key, set)
		set = set and string.lower(set) or "player"
		if not BIND_SETS[set] then
			return false, ("unknown bind set '%s' -- player or vehicle"):format(set)
		end
		local ok, reason = Input.Unbind(key, set)
		if not ok then return false, reason end
		ctx.reply(("unbound %s%s"):format(normalizeKey(key),
			set == "vehicle" and " (while driving)" or ""))
	end,
})

Config.Command("unbindall", {
	args = {},
	help = "clear every binding",
	run = function(ctx)
		Input.UnbindAll()
		ctx.reply("all keys unbound -- run bind_defaults to restore")
	end,
})

Config.Command("bind_defaults", {
	args = {},
	help = "restore the default bindings",
	run = function(ctx)
		Input.BindDefaults()
		ctx.reply("default bindings restored")
	end,
})

Config.Command("bindlist", {
	args = {},
	help = "list every binding, in bind syntax",
	run = function(ctx)
		local lines = Input.WriteBinds()
		ctx.reply(#lines > 0 and table.concat(lines, "\n") or "nothing bound")
	end,
})

Config.Command("bind_commands", {
	args = {},
	help = "list the commands a key can be bound to",
	run = function(ctx)
		local list = Input.GetBindingList()
		local lines = {}
		for _, entry in ipairs(list) do
			table.insert(lines, ("%-16s %-14s %s")
				:format(entry.command, entry.label,
					#entry.keys > 0 and table.concat(entry.keys, ", ") or "-"))
		end
		ctx.reply(table.concat(lines, "\n"))
	end,
})

-- WHY A KEY DOES NOTHING: everything between it and its command.
Config.Command("input_why", {
	args = { "string" },
	help = "input_why <key> -- what that key is bound to, and why it would or would not fire (t, i, mouse1...)",
	run = function(ctx, key)
		local keyName = normalizeKey(key)
		if not keyName then return false, ("unknown key '%s'"):format(tostring(key)) end
		local cmd = commandFor(keyName)
		local def = cmd and COMMANDS[cmd]
		local list = cmd and actionBindings[cmd] or {}
		local live = 0
		for _, b in ipairs(list) do
			if b.Parent and b.Name == keyName then live += 1 end
		end
		local lines = {
			("=== %s ==="):format(keyName),
			("  bound to      : %s%s"):format(tostring(cmd or "<nothing>"),
				cmd and (" (" .. (def and (def.exec and "pack/runtime command" or (def.button and "held button" or "command"))
					or "console line") .. ")") or ""),
			("  in this set   : %s"):format(activeSet),
			("  action        : %s"):format(cmd and (actions[cmd] and actions[cmd]:GetFullName() or "<none>") or "-"),
			("  key binding   : %s"):format(cmd and ((NAME_TO_KEY[keyName] and rawOnly(NAME_TO_KEY[keyName]))
				and "fired from raw input (a mouse side button: input_watch shows what it sends)"
				or (live > 0 and "yes" or "NO -- this key has no InputBinding")) or "-"),
			("  defined here  : %s"):format(cmd and tostring(Config.Commands[cmd] ~= nil) or "-"),
			("  claimed       : %s"):format(cmd and tostring(claims[cmd] ~= nil) or "-"),
			("  modal         : %s (passthrough %s)"):format(tostring(modalActive), tostring(def and def.modalPassthrough or false)),
			("  context on    : %s"):format(context and tostring(context.Enabled) or "<no context>"),
			("  text box      : %s"):format(UserInputService:GetFocusedTextBox()
				and UserInputService:GetFocusedTextBox():GetFullName() or "none focused"),
			("  last fired    : %s"):format(cmd and lastFired[cmd] and (("%.1f s ago"):format(os.clock() - lastFired[cmd])) or "never"),
		}
		ctx.reply(table.concat(lines, "\n"))
		return true
	end,
})

-- WHAT A BUTTON SENDS: every press for a while, as Roblox reports it and
-- the name it binds as -- for a mouse's side buttons, an odd keyboard key, a
-- pad. A press that never shows up here never reaches the game at all.
Config.Command("input_watch", {
	args = { "number?" },
	help = "input_watch [seconds] -- show every button press for a while (10 s): what Roblox reports, and the name to bind it with",
	run = function(ctx, seconds)
		seconds = math.clamp(tonumber(seconds) or 10, 1, 60)
		local conn = UserInputService.InputBegan:Connect(function(input)
			local t = input.UserInputType
			if t == Enum.UserInputType.MouseMovement then return end
			local kc = keyCodeFor(input)
			local name = kc and keyNameFor(kc)
			if t == Enum.UserInputType.MouseWheel then name = nil end
			ctx.reply(("%s  %s  ->  %s"):format(t.Name, input.KeyCode.Name,
				name and ("bind " .. name) or "can't be bound"))
		end)
		task.delay(seconds, function()
			conn:Disconnect()
			ctx.reply("input_watch: done. A button that printed nothing isn't passed to Roblox at all -- map it to a key in the mouse's own software.")
		end)
		return true, ("input_watch: press the buttons (%d s)"):format(seconds)
	end,
})

Config.Command("input_debug", {
	args = {},
	help = "dump modal state and held buttons",
	run = function(ctx)
		ctx.reply(Input.DebugModal())
	end,
})

-- The +/- pairs, registered so they work typed into the console and so
-- autocomplete lists them. Source latches a console-pressed button until its
-- - counterpart runs; that is faithful and useful for testing, so the console
-- source is deliberately not cleared on modal.
for cmd, def in pairs(COMMANDS) do
	if def.button then
		local base = cmd:sub(2)

		Config.Command(cmd, {
			args = {},
			help = ("hold %s"):format(def.label:lower()),
			run = function() buttonPress(cmd, "console") end,
		})

		Config.Command("-" .. base, {
			args = {},
			help = ("release %s"):format(def.label:lower()),
			run = function() buttonRelease(cmd, "console") end,
		})
	else
		Config.Command(cmd, {
			args = {},
			help = def.label,
			run = function() applyPress(cmd) end,
		})
	end
end

Config.Command("noclip", {
	flag = Config.FCVAR.CHEAT,
	help = "toggle collision-free movement",
	run = function(ctx)
		State.noclip = not State.noclip
		ctx.reply(State.noclip and "noclip ON" or "noclip OFF")
	end,
})

return Input