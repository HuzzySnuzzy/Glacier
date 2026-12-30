-- ModuleScript: Player/FreeLook -- the camera loose, scrolled out (GlacierModules/CameraZoom).
--
-- Where the camera zooms (sv_camera_zoom), scrolled out of your eyes it goes round you
-- as Roblox's own does, and you go your own way under it:
--
--   * hold the right mouse button and it turns about you; the cursor is there otherwise.
--     A controller's right stick and a finger turn it as they always did
--   * you walk by where it looks, and turn the way you are really going: gliding, hopping
--     or sliding one way while you press another, it is that way you face (CameraZoom.Way;
--     avi_facevelocity 0: the way you press). Stand still, and you go on facing where you
--     faced
--   * what you do goes to where the cursor is (a gun). You stay facing your own way, or
--     with cl_camera_turn 1 turn to it as you do it.
--     Something you swing goes to what the cursor is on if that is near, else straight
--     ahead of you. By stick or finger a gun goes where the camera looks, a swing ahead
--   * CTRL LOCKS IT behind your shoulder and lets it go again (the command camlock), like
--     Roblox's shift lock: you face where it looks, and the mouse aims
--
-- In your own eyes it is always locked. sv_camera_zoom_free 0 (a mode's) or
-- cl_camera_free 0 (a player's): it is locked scrolled out as well.
--
-- State has what the rest goes by, nil whenever it is the camera's own look:
--   faceX, faceY   which way you are turned, and how far your head is tipped (degrees)
--   goX            which way your keys have you turned: how you MOVE goes by this one
--                  (Physics), so that is the same however your body is drawn
--   aimX, aimY     where what you do goes, from your eyes

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService  = game:GetService("UserInputService")
local TweenService      = game:GetService("TweenService")
local Players           = game:GetService("Players")

local Modules      = ReplicatedStorage:WaitForChild("GlacierModules")
local Config       = require(Modules:WaitForChild("Config"))
local CameraZoom   = require(Modules:WaitForChild("CameraZoom"))
local CrosshairFor = require(Modules:WaitForChild("CrosshairFor"))
local HudKit       = require(Modules:WaitForChild("HudKit"))
local State   = require(script.Parent:WaitForChild("State"))
local ZoomCam = require(script.Parent:WaitForChild("ZoomCam"))
local Gamepad = require(script.Parent:WaitForChild("Gamepad"))
local Touch   = require(script.Parent:WaitForChild("Touch"))
local Flip    = require(script.Parent:WaitForChild("Flip"))

local FreeLook = {}

local REACH = 1000          -- studs the cursor reaches
local SWING = 16            -- how near what is under it has to be to be swung at

local facing = {}           -- CameraZoom.Facing's, as you are drawn
local going = {}            -- ...and by the keys
local locked = false        -- by the key
local turning = false       -- the right button is down, on the view
local body = nil            -- whose way it is

-- Is there such a thing here?
function FreeLook.Allowed()
	return ZoomCam.On() and Config.sv_camera_zoom_free ~= false and Config.cl_camera_free ~= false
end

-- Scrolled out, on your own feet.
local function out()
	return State.isThirdPerson == true and State.playerBody ~= nil and not State.dead and State.inVehicle ~= true
		and State.menuShot ~= true and not State.scopeFov
end

-- Is the camera loose now?
function FreeLook.On() return not locked and FreeLook.Allowed() and out() end
function FreeLook.Locked() return locked end

-- Is the cursor on the screen now, for aiming with? (The hotbar's wheel picks with the
-- mouse held, as it does in your own eyes.)
function FreeLook.Cursor()
	return FreeLook.On() and not State.wheelOpen and not Gamepad.UsingPad() and not Touch.InUse()
end
function FreeLook.Turning() return turning and FreeLook.Cursor() end

-- THE KEY: false where there is nothing to lock (in your own eyes, or no such camera).
function FreeLook.Toggle()
	if not (FreeLook.Allowed() and out()) then return false end
	locked = not locked
	FreeLook.Say(locked)
	return true
end

-- What the cursor is on, if it is something to press: that press is the button's.
local function overButton()
	local gui = Players.LocalPlayer:FindFirstChildOfClass("PlayerGui")
	if not gui then return false end
	local m = UserInputService:GetMouseLocation()
	local top = game:GetService("GuiService"):GetGuiInset()
	for _, on in ipairs(gui:GetGuiObjectsAtPosition(m.X - top.X, m.Y - top.Y)) do
		if on:IsA("GuiButton") and on.Active then return true end
	end
	return false
end

-- A press of a command that is not to be done after all: a click on a button, or the
-- right mouse button, which turns the camera (`right`: what it is bound to).
function FreeLook.Takes(command, right)
	if not FreeLook.Cursor() then return false end
	if command == right and UserInputService:IsMouseButtonPressed(Enum.UserInputType.MouseButton2) then return true end
	return command == "+attack" and overButton()
end

UserInputService.InputBegan:Connect(function(input, used)
	if input.UserInputType == Enum.UserInputType.MouseButton2 then turning = not used and FreeLook.Cursor() end
end)
UserInputService.InputEnded:Connect(function(input)
	if input.UserInputType == Enum.UserInputType.MouseButton2 then turning = false end
end)

--=====================================================================
-- WHERE THE CURSOR IS
--=====================================================================

-- What a shot goes through is what this does (Crosshair's aim, Bullets.Fire).
local params = RaycastParams.new()
params.FilterType = Enum.RaycastFilterType.Exclude
local filtered = -math.huge

local function filter()
	if os.clock() - filtered < 0.5 then return params end
	filtered = os.clock()
	local ignore = {}
	local list = table.pack(State.playerBody, State.playerPuppet, State.viewmodel, workspace.CurrentCamera, workspace:FindFirstChild("BulletFX"))
	for i = 1, list.n do if list[i] then table.insert(ignore, list[i]) end end
	params.FilterDescendantsInstances = ignore
	return params
end

local function eyes()
	local now = (State.curBodyPos and State.prevBodyPos) and State.prevBodyPos:Lerp(State.curBodyPos, State.tickAlpha or 1) or State.playerBody.Position
	return now + Flip.Eyes()
end

-- The angles from your eyes to what the cursor is on, and how far off that is.
local function toCursor()
	local camera = workspace.CurrentCamera
	local m = UserInputService:GetMouseLocation()
	local ray = camera:ViewportPointToRay(m.X, m.Y)
	local hit = workspace:Raycast(ray.Origin, ray.Direction * REACH, filter())
	local to = (hit and hit.Position or ray.Origin + ray.Direction * REACH) - eyes()
	local far = to.Magnitude
	if far < 0.5 then return nil end
	local x, y = Flip.AnglesTo(to)
	return x, y, far
end

--=====================================================================
-- EACH FRAME
--=====================================================================

-- Turned over (Player/Flip): turned the same way as before, seen from there.
Flip.OnTurn(function()
	if facing.x then facing.x = 180 - facing.x end
	if going.x then going.x = 180 - going.x end
end)

-- Doing something that goes somewhere: a trigger down, a throw, the knife.
local function acting()
	return State.triggerDown == true or State.trigger2Down == true or State.throwBusy == true or State.charge ~= nil
		or State.meleeRequested == true or (State.meleeUntil or 0) > (State.gameTime or 0)
end

-- Before anything reads which way you look.
function FreeLook.Step(dt)
	if State.playerBody ~= body then
		body = State.playerBody
		facing, going = {}, {}
	end
	local on = FreeLook.On()
	if turning and not (FreeLook.Cursor() and UserInputService:IsMouseButtonPressed(Enum.UserInputType.MouseButton2)) then turning = false end
	-- (Turned with what you stand on: Physics.)
	if State.turned then
		if facing.x then facing.x += State.turned end
		if going.x then going.x += State.turned end
		State.turned = nil
	end
	local camX, camY = State.cameraX or 0, State.cameraY or 0
	local aimX, aimY = nil, nil
	if on then
		-- A thing you aim, or one you swing (and empty hands).
		local aims = CrosshairFor.Held(State.currentWeaponStats, State.throwBusy)
		if FreeLook.Cursor() then
			local x, y, far = toCursor()
			if x and (aims or far <= SWING) then aimX, aimY = x, y end
		elseif aims then
			aimX, aimY = camX, camY
		end
	end
	local wish = State.wishDir
	local way = wish and wish.Magnitude > 0.1 and math.deg(math.atan2(-wish.X, -wish.Z)) or nil
	local c = {
		loose = on, eyes = not out(), camX = camX, camY = camY, way = way,
		acting = aimX ~= nil and Config.cl_camera_turn == true and acting(), aimX = aimX, aimY = aimY, now = os.clock(),
	}
	State.goX = CameraZoom.Facing(going, dt, c)
	-- (Carried by a belt, your speed is over the belt: there, and up a ladder, the keys'.)
	if on and Config.avi_facevelocity ~= false and not State.beltVel and not State.onLadder then
		local v = State.velocity or Vector3.zero
		c.way, c.rate = CameraZoom.Way(v.X, v.Z, wish and wish.X or 0, wish and wish.Z or 0)
	end
	State.faceX, State.faceY = CameraZoom.Facing(facing, dt, c)
	-- (With nothing to aim at, what you do goes straight ahead of you.)
	State.aimX, State.aimY = aimX or on and State.faceX or nil, aimY or on and 0 or nil
	CameraZoom.Loosen(ZoomCam.zoom, dt, on)
end

local function look(x, y)
	return Flip.Turn((CFrame.Angles(0, math.rad(x), 0) * CFrame.Angles(math.rad(y), 0, 0)).LookVector)
end

-- Which way what you do goes, from your eyes: the camera's own, while it is not loose.
function FreeLook.Look()
	if State.aimX then return look(State.aimX, State.aimY) end
	return workspace.CurrentCamera.CFrame.LookVector
end

-- For what is used rather than aimed at: ahead of you and a little down. Nil, not loose.
function FreeLook.Ahead()
	return FreeLook.On() and State.faceX and look(State.faceX, -25) or nil
end

--=====================================================================
-- THE SIGN: locked, or loose, for a moment as you press the key
--=====================================================================

local STAYS, FADES = 1.1, 0.35      -- seconds it is up, and it takes to go
local gui, sign, icon, words, shown, fade = nil, nil, nil, nil, 0, nil

local function build()
	gui = Instance.new("ScreenGui")
	gui.Name = "GlacierCameraLock"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.DisplayOrder = 20
	-- (A CanvasGroup only fades in a gui like this. One made by a script is Global.)
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	sign = Instance.new("CanvasGroup")
	sign.BackgroundTransparency = 1
	sign.AnchorPoint = Vector2.new(0.5, 0.5)
	sign.Position = UDim2.fromScale(0.5, 0.66)
	sign.Size = UDim2.fromOffset(260, 40)
	sign.GroupTransparency = 1
	sign.Parent = gui
	HudKit.Plate(sign, "panel", { Size = UDim2.fromScale(1, 1) })
	icon = Instance.new("ImageLabel")
	icon.BackgroundTransparency = 1
	icon.Position = UDim2.fromOffset(12, 8)
	icon.Size = UDim2.fromOffset(24, 24)
	icon.ZIndex = 3
	icon.Parent = sign
	words = Instance.new("TextLabel")
	words.BackgroundTransparency = 1
	words.Position = UDim2.fromOffset(42, 0)
	words.Size = UDim2.new(1, -54, 1, 0)
	words.Font = Enum.Font.GothamBold
	words.TextSize = 16
	words.TextColor3 = Color3.fromRGB(236, 242, 248)
	words.ZIndex = 3
	words.Parent = sign
	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
end

function FreeLook.Say(on)
	if not gui then build() end
	local drawn = on and HudKit.Icon(icon, "lock", Color3.new(1, 1, 1))
	icon.Visible = drawn and true or false
	words.Position = UDim2.fromOffset(drawn and 42 or 14, 0)
	words.Size = UDim2.new(1, drawn and -54 or -28, 1, 0)
	words.Text = on and "CAMERA LOCKED" or "CAMERA FREE"
	shown += 1
	local mine = shown
	if fade then fade:Cancel() end
	sign.Visible, sign.GroupTransparency = true, 0
	task.delay(STAYS, function()
		if mine ~= shown then return end
		fade = TweenService:Create(sign, TweenInfo.new(FADES), { GroupTransparency = 1 })
		fade:Play()
	end)
	-- Gone for good, however the fade went.
	task.delay(STAYS + FADES + 0.05, function()
		if mine == shown then sign.Visible = false end
	end)
end

return FreeLook
