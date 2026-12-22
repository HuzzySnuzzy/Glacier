-- ModuleScript: Gamepad
-- Parent: Player
--
-- A CONTROLLER: the two sticks, the triggers' travel, rumble, and pointing a
-- menu at its first button. The buttons themselves are ordinary binds
-- (Input: `bind buttona +jump`), so everything here is the analog part a key
-- table cannot express.
--
--   left stick    moves; part of the way over is part of full speed
--                 (Input.UpdateWishDir reads Gamepad.Move, Physics scales by
--                 State.wishScale)
--   right stick   looks: a response curve, then a turn boost once the stick
--                 has sat at the edge for a moment, so a 180 does not take a
--                 second and fine aim is still fine (joy_* cvars)
--   triggers      fire and aim as buttons; their travel also drives a car
--
-- WHO IS ON THE PAD. Whichever was touched last, keyboard and mouse or pad,
-- and only a real touch: a stick resting a hair off centre is not a reason
-- to hand the aim assist to someone holding a mouse. UsingPad() is what the
-- aim assist, the sprint toggle and the menu selection all ask.

local UserInputService = game:GetService("UserInputService")
local HapticService = game:GetService("HapticService")
local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("Config"))
local State = require(script.Parent.State)

local Gamepad = {}

local PAD = Enum.UserInputType.Gamepad1
local WAKE = 0.35        -- stick/trigger travel that counts as picking the pad up

local PAD_TYPES = {}
for i = 1, 8 do
	local ok, t = pcall(function() return Enum.UserInputType["Gamepad" .. i] end)
	if ok and t then PAD_TYPES[t] = true end
end

local usingPad = false
local stickL, stickR = Vector2.zero, Vector2.zero
local triggerL, triggerR = 0, 0
local edgeTime = 0       -- how long the look stick has sat at the edge

function Gamepad.UsingPad()
	return usingPad and Config.joy_enable ~= false
end

function Gamepad.Connected()
	local ok, yes = pcall(UserInputService.GetGamepadConnected, UserInputService, PAD)
	return ok and yes == true
end

--=====================================================================
-- STICKS
--=====================================================================

-- A RADIAL deadzone, rescaled: inside `dead` is nothing, and travel past it
-- starts again from zero rather than jumping to `dead` -- so the slowest
-- crawl is actually reachable. `outer` is the rim that already counts as
-- full, because no stick reaches exactly 1 on every diagonal.
local function shape(v, dead, outer)
	local m = v.Magnitude
	if m <= dead then return Vector2.zero, 0 end
	local t = math.clamp((m - dead) / math.max(1 - dead - outer, 0.01), 0, 1)
	return v.Unit * t, t
end

-- Called once a frame, before anything reads a stick.
function Gamepad.Poll()
	stickL, stickR, triggerL, triggerR = Vector2.zero, Vector2.zero, 0, 0
	if Config.joy_enable == false or not Gamepad.Connected() then return end
	local ok, objects = pcall(UserInputService.GetGamepadState, UserInputService, PAD)
	if not ok or type(objects) ~= "table" then return end
	for _, obj in ipairs(objects) do
		local kc = obj.KeyCode
		if kc == Enum.KeyCode.Thumbstick1 then
			stickL = Vector2.new(obj.Position.X, obj.Position.Y)
		elseif kc == Enum.KeyCode.Thumbstick2 then
			stickR = Vector2.new(obj.Position.X, obj.Position.Y)
		elseif kc == Enum.KeyCode.ButtonL2 then
			triggerL = math.clamp(obj.Position.Z, 0, 1)
		elseif kc == Enum.KeyCode.ButtonR2 then
			triggerR = math.clamp(obj.Position.Z, 0, 1)
		end
	end
end

-- The move stick after its deadzone: X right, Y forward, and how far over
-- it is (0..1). Zero unless the pad is the thing in use.
function Gamepad.Move()
	if not Gamepad.UsingPad() then return Vector2.zero, 0 end
	return shape(stickL, math.clamp(tonumber(Config.joy_deadzone_move) or 0.15, 0, 0.9), 0.08)
end

-- How far over the look stick is, 0..1 (the aim assist only helps someone
-- who is actually aiming).
function Gamepad.LookAmount()
	if not Gamepad.UsingPad() then return 0 end
	local _, t = shape(stickR, math.clamp(tonumber(Config.joy_deadzone_look) or 0.12, 0, 0.9), 0.04)
	return t
end

-- Trigger travel, 0..1: L2, R2.
function Gamepad.Triggers()
	if not Gamepad.UsingPad() then return 0, 0 end
	return triggerL, triggerR
end

--=====================================================================
-- LOOK
--=====================================================================

-- How far the look stick turns the view this frame, in the view angles'
-- own convention: add the first to the yaw (cameraX) and the second to the
-- pitch (cameraY). Zero unless the pad is in use. slow: the aim assist's
-- slowdown, as a multiplier (1 = none).
function Gamepad.LookDelta(dt, slow)
	if not Gamepad.UsingPad() then edgeTime = 0 return 0, 0 end
	local dead = math.clamp(tonumber(Config.joy_deadzone_look) or 0.12, 0, 0.9)
	local v, t = shape(stickR, dead, 0.04)
	if t <= 0 then edgeTime = 0 return 0, 0 end

	-- THE CURVE: travel to the power of joy_response_look. 1 is linear; 2
	-- leaves the first half of the stick for small corrections.
	local power = math.clamp(tonumber(Config.joy_response_look) or 2, 1, 4)
	local amount = t ^ power

	-- THE TURN BOOST: held at the rim past a moment's hesitation, turning
	-- ramps up to (1 + joy_lookaccel) times as fast. Sideways only -- the
	-- pitch has 89 degrees to cover, not 360.
	if t > 0.9 then edgeTime += dt else edgeTime = 0 end
	local ramp = math.clamp((edgeTime - 0.18) / 0.4, 0, 1)
	local boost = 1 + math.max(tonumber(Config.joy_lookaccel) or 0, 0) * ramp * math.abs(v.Unit.X)

	local speed = math.max(tonumber(Config.joy_lookspeed) or 260, 0)
	-- Through a scope the same throw turns as far ON SCREEN as it would
	-- unzoomed, the way zoom_sensitivity_ratio 1 behaves. Never faster than
	-- unzoomed: the sprint's wider view is not a reason to turn quicker.
	local fovNow = workspace.CurrentCamera and workspace.CurrentCamera.FieldOfView or 70
	local fovBase = math.max(tonumber(Config.fov) or 70, 1)
	local zoom = math.clamp(fovNow / fovBase, 0.1, 1)
	if State.inVehicle then
		local scale = tonumber(Config.cl_vehicle_sensitivity)
		zoom = zoom * ((scale and scale > 0) and scale or 1)
	end
	slow = math.clamp(slow or 1, 0, 1)

	local dir = v.Unit
	local yaw = dir.X * amount * speed * boost * zoom * slow
	local pitch = dir.Y * amount * speed * math.max(tonumber(Config.joy_pitchscale) or 0.7, 0) * zoom * slow
	if Config.joy_invert then pitch = -pitch end

	return -yaw * dt, pitch * dt
end

-- The look stick as it lies, -1..1 each way (Y up), whatever it is used for:
-- the hotbar wheel reads it to pick a slot.
function Gamepad.RightStick()
	if not Gamepad.UsingPad() then return Vector2.zero end
	return stickR
end

-- The look stick, applied to the view you play with. Not while the hotbar
-- wheel has it.
function Gamepad.Look(dt, slow)
	if State.wheelOpen then return end
	local dx, dy = Gamepad.LookDelta(dt, slow)
	if dx == 0 and dy == 0 then return end
	State.cameraX = (State.cameraX or 0) + dx
	State.cameraY = math.clamp((State.cameraY or 0) + dy, -89, 89)
	State.lastLookAt = State.gameTime or os.clock()
end

--=====================================================================
-- BUTTON NAMES
--=====================================================================
-- What a button is called ON THE CONTROLLER IN YOUR HANDS: A on an Xbox pad,
-- Cross on a PlayStation one. Roblox does not say which pad is connected,
-- but the glyph it would draw for A does -- its image path names the family.
-- joy_glyphs forces one (1 Xbox, 2 PlayStation) for when the guess is wrong.

local XBOX = {
	buttona = "A", buttonb = "B", buttonx = "X", buttony = "Y",
	buttonl1 = "LB", buttonr1 = "RB", buttonl2 = "LT", buttonr2 = "RT",
	buttonl3 = "LS", buttonr3 = "RS", buttonstart = "Menu", buttonselect = "View",
	dpadup = "D-pad Up", dpaddown = "D-pad Down", dpadleft = "D-pad Left", dpadright = "D-pad Right",
}
local PLAYSTATION = {
	buttona = "Cross", buttonb = "Circle", buttonx = "Square", buttony = "Triangle",
	buttonl1 = "L1", buttonr1 = "R1", buttonl2 = "L2", buttonr2 = "R2",
	buttonl3 = "L3", buttonr3 = "R3", buttonstart = "Options", buttonselect = "Create",
	dpadup = "D-pad Up", dpaddown = "D-pad Down", dpadleft = "D-pad Left", dpadright = "D-pad Right",
}

local family, familyAt = nil, -math.huge

function Gamepad.Family()
	local forced = math.floor(tonumber(Config.joy_glyphs) or 0)
	if forced == 1 then return "xbox" end
	if forced == 2 then return "playstation" end
	if family and os.clock() - familyAt < 3 then return family end
	familyAt = os.clock()
	local ok, image = pcall(UserInputService.GetImageForKeyCode, UserInputService, Enum.KeyCode.ButtonA)
	local path = (ok and type(image) == "string") and image:lower() or ""
	local ps = path:find("playstation") or path:find("ps4") or path:find("ps5")
		or path:find("dualshock") or path:find("dualsense") or path:find("cross")
	family = ps and "playstation" or "xbox"
	return family
end

-- keyName: Input's canonical name (buttona, dpadup).
function Gamepad.ButtonName(keyName)
	local names = Gamepad.Family() == "playstation" and PLAYSTATION or XBOX
	return names[keyName] or keyName
end

--=====================================================================
-- RUMBLE
--=====================================================================

local MOTORS = { Enum.VibrationMotor.Large, Enum.VibrationMotor.Small }
local motorLevel = {}    -- [motor] = level
local motorUntil = {}    -- [motor] = os.clock() it ends
local supported = nil

local function canRumble()
	if supported == nil then
		local ok, yes = pcall(HapticService.IsVibrationSupported, HapticService, PAD)
		supported = ok and yes == true
	end
	return supported
end

local function setMotor(motor, level)
	if (motorLevel[motor] or 0) == level then return end
	motorLevel[motor] = level
	pcall(HapticService.SetMotor, HapticService, PAD, motor, level)
end

-- strength 0..1, scaled by joy_vibration. heavy: the big motor (a hit, a
-- landing) rather than the small one (a shot).
function Gamepad.Rumble(strength, duration, heavy)
	if not Gamepad.UsingPad() then return end
	local scale = math.clamp(tonumber(Config.joy_vibration) or 0, 0, 1)
	if scale <= 0 or not canRumble() then return end
	local motor = heavy and Enum.VibrationMotor.Large or Enum.VibrationMotor.Small
	local level = math.clamp(strength * scale, 0, 1)
	local now = os.clock()
	if (motorUntil[motor] or 0) > now and (motorLevel[motor] or 0) > level then
		motorUntil[motor] = math.max(motorUntil[motor], now + duration)
		return
	end
	motorUntil[motor] = now + duration
	setMotor(motor, level)
end

local lastHealth = nil

local function updateRumble()
	local now = os.clock()
	for _, motor in ipairs(MOTORS) do
		if (motorLevel[motor] or 0) > 0 and now >= (motorUntil[motor] or 0) then
			setMotor(motor, 0)
		end
	end

	-- Getting hit: a thump on the big motor, harder the more it took.
	local puppet = State.playerPuppet
	local hp = puppet and puppet.Parent and tonumber(puppet:GetAttribute("Health")) or nil
	if hp and lastHealth and hp < lastHealth then
		local lost = lastHealth - hp
		Gamepad.Rumble(math.clamp(0.25 + lost / 60, 0, 1), math.clamp(0.08 + lost / 200, 0.08, 0.35), true)
	end
	lastHealth = hp
end

--=====================================================================
-- MENUS
--=====================================================================
-- A menu opened from the pad starts with its first button selected, so the
-- d-pad and A work at once; closing it lets go. Roblox does the moving and
-- the pressing -- this only gives it somewhere to start.

local wasModal = false
local selectAt = nil

local function visibleChain(gui)
	local node = gui
	while node and not node:IsA("ScreenGui") do
		if node:IsA("GuiObject") and not node.Visible then return false end
		node = node.Parent
	end
	return node ~= nil and node.Enabled
end

local function firstButton(root)
	local best, bestY = nil, math.huge
	for _, d in ipairs(root:GetDescendants()) do
		if d:IsA("GuiButton") and d.Selectable and d.AbsoluteSize.X > 0
			and visibleChain(d) then
			-- Top-most, then left-most: the order a menu reads in.
			local y = d.AbsolutePosition.Y + d.AbsolutePosition.X * 0.001
			if y < bestY then best, bestY = d, y end
		end
	end
	return best
end

local function pickMenu()
	local playerGui = game:GetService("Players").LocalPlayer:FindFirstChildOfClass("PlayerGui")
	if not playerGui then return nil end
	-- The pause menu (and the Options dialog that opens inside it) first;
	-- otherwise the highest enabled screen with a button on it -- a pack's
	-- panel, say.
	local menu = playerGui:FindFirstChild("menu")
	if menu and menu:IsA("ScreenGui") and menu.Enabled then
		local button = firstButton(menu)
		if button then return button end
	end
	local best, order = nil, -math.huge
	for _, gui in ipairs(playerGui:GetChildren()) do
		if gui:IsA("ScreenGui") and gui.Enabled and gui.Name ~= "Console" then
			local button = firstButton(gui)
			if button and gui.DisplayOrder > order then
				best, order = button, gui.DisplayOrder
			end
		end
	end
	return best
end

local function updateMenus(modal)
	-- IN PLAY, NOTHING ON SCREEN IS SELECTED. A selected button takes A for
	-- itself, so a selection left over from a menu (or one Roblox made on its
	-- own) was A pressing that button instead of jumping.
	if not modal then
		if GuiService.SelectedObject ~= nil then GuiService.SelectedObject = nil end
		wasModal = false
		selectAt = nil
		return
	end

	-- A rebind prompt has navigation off while it waits for a button.
	if not GuiService.GuiNavigationEnabled then return end

	if not wasModal then
		selectAt = os.clock() + 0.12   -- after the menu has built itself
	end
	wasModal = true

	if selectAt and os.clock() >= selectAt then
		selectAt = nil
		if Gamepad.UsingPad() and GuiService.SelectedObject == nil then
			local button = pickMenu()
			if button then GuiService.SelectedObject = button end
		end
	end

	-- Picking the pad up with a menu already open selects too.
	if Gamepad.UsingPad() and GuiService.SelectedObject == nil and not selectAt then
		selectAt = os.clock()
	end
end

--=====================================================================
-- FRAME
--=====================================================================

-- modal: whether a menu holds the input (Input.IsModal()).
function Gamepad.Update(modal)
	updateRumble()
	updateMenus(modal)
end

-- Who touched what last. Buttons and real stick travel are the pad; keys,
-- clicks and mouse movement are not. Changed fires on each switch, with
-- whether it is now the pad, so on-screen key prompts can redraw.
Gamepad.Changed = Instance.new("BindableEvent")

local function markPad()
	if usingPad then return end
	usingPad = true
	Gamepad.Changed:Fire(true)
end
local function markMouse()
	if usingPad then
		usingPad = false
		for _, motor in ipairs(MOTORS) do
			if (motorLevel[motor] or 0) > 0 then setMotor(motor, 0) end
		end
		Gamepad.Changed:Fire(false)
	end
end

UserInputService.InputBegan:Connect(function(input)
	local t = input.UserInputType
	if PAD_TYPES[t] then
		markPad()
	elseif t == Enum.UserInputType.Keyboard or t == Enum.UserInputType.MouseButton1
		or t == Enum.UserInputType.MouseButton2 or t == Enum.UserInputType.Touch then
		markMouse()
	end
end)

UserInputService.InputChanged:Connect(function(input)
	local t = input.UserInputType
	if PAD_TYPES[t] then
		local kc = input.KeyCode
		if kc == Enum.KeyCode.Thumbstick1 or kc == Enum.KeyCode.Thumbstick2 then
			if Vector2.new(input.Position.X, input.Position.Y).Magnitude > WAKE then markPad() end
		elseif kc == Enum.KeyCode.ButtonL2 or kc == Enum.KeyCode.ButtonR2 then
			if input.Position.Z > WAKE then markPad() end
		end
	elseif t == Enum.UserInputType.MouseMovement then
		if input.Delta.Magnitude > 2 then markMouse() end
	elseif t == Enum.UserInputType.MouseWheel then
		markMouse()
	end
end)

-- Prompts redraw when the pad is switched off or its button names change.
Config.OnChange("joy_enable", function() Gamepad.Changed:Fire(Gamepad.UsingPad()) end)
Config.OnChange("joy_glyphs", function() Gamepad.Changed:Fire(Gamepad.UsingPad()) end)

UserInputService.GamepadDisconnected:Connect(function(which)
	if which == PAD then markMouse() end
end)

-- Roblox's View-button toggle of its own selection mode is off: our View
-- opens our menu, and the menu chooses what is selected (updateMenus).
-- Left on, the same press that opened the menu also put Roblox into
-- selection mode, which could outlive the menu and keep A from jumping.
pcall(function() GuiService.AutoSelectGuiEnabled = false end)

return Gamepad
