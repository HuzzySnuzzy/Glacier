-- ModuleScript: Player/ZoomCam -- the camera's zoom (GlacierModules/CameraZoom), yours.
--
-- On where the server says so (sv_camera_zoom, which a mode sets while it runs): the
-- wheel then zooms in place of changing weapon, a pinch does on a touch screen, and on a
-- controller the right stick pressed in goes round Roblox's zoom levels (in place of the
-- quick melee: Input lays it over that) and the third-person button out a stop at a time. Off, third person
-- is as it always was. State.isThirdPerson still says which you are in, for all
-- that asks: this sets it as the camera leaves your eyes and comes back into them.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService  = game:GetService("UserInputService")

local Modules = ReplicatedStorage:WaitForChild("GlacierModules")
local Config = require(Modules:WaitForChild("Config"))
local CameraZoom = require(Modules:WaitForChild("CameraZoom"))
local State = require(script.Parent:WaitForChild("State"))

local ZoomCam = {}

local z = CameraZoom.New()
ZoomCam.zoom = z

local function limit() return Config.sv_camera_zoom_max end

function ZoomCam.On() return Config.sv_camera_zoom == true end

-- Is it yours to move now? Not in a car, dead, or with an eye to a scope.
local function free()
	return ZoomCam.On() and State.playerBody ~= nil and not State.dead and State.inVehicle ~= true and State.menuShot ~= true
end

-- What third person was last set to from outside (the button, a mode, the mod menu).
local known = false
local function follow()
	local on = State.isThirdPerson == true
	if on == known then return end
	known = on
	if on and z.want <= 0 then CameraZoom.To(z, z.last, limit()) elseif not on then z.want = 0 end
end

function ZoomCam.Notch(out, much)
	if not free() then return false end
	if State.scopeFov then return true end     -- (aiming: it is taken, and does nothing)
	follow()
	CameraZoom.Notch(z, out, os.clock(), Config.cl_camera_zoom_speed, limit(), much)
	return true
end

-- THE WHEEL, before what is bound to it: true, and that is not run. Only in place
-- of the weapons: somebody who jumps on the wheel goes on jumping.
function ZoomCam.Wheel(out, command)
	if Config.cl_camera_zoom_wheel == false then return false end
	if command and command ~= "invnext" and command ~= "invprev" then return false end
	return ZoomCam.Notch(out)
end

-- The third-person button: false, and it goes in and out as it always did.
function ZoomCam.Button(pad)
	if not pad or not free() then return false end
	follow()
	CameraZoom.Next(z, limit())
	return true
end

-- The right stick pressed in: the next of Roblox's own levels.
function ZoomCam.Stick()
	if not free() or State.scopeFov then return false end
	follow()
	CameraZoom.Cycle(z, limit())
	return true
end

-- Out to so many studs (a mode, starting).
function ZoomCam.To(studs)
	CameraZoom.To(z, studs, limit())
	known = z.want > 0
	State.isThirdPerson = known
end

-- Each frame, before the view is set. True while the zoom has the camera.
function ZoomCam.Step(dt)
	if not ZoomCam.On() then
		-- (Turned on while you are in third person, it takes over from there.)
		if z.want ~= 0 or z.shown ~= 0 then
			z.want = 0
			CameraZoom.Drop(z)
		end
		known = false
		return false
	end
	-- (Through a scope you look from your eye, and Scope puts third person back.)
	if State.scopeFov and not State.isThirdPerson then
		CameraZoom.Drop(z)
		return true
	end
	if State.inVehicle == true then return true end
	follow()
	known = CameraZoom.Step(z, dt, limit())
	State.isThirdPerson = known
	return true
end

function ZoomCam.Offset()
	local x, y, back = CameraZoom.Offset(z)
	return Vector3.new(x, y, back)
end

-- Degrees the view opens (or closes) while it flies.
function ZoomCam.Push()
	if not ZoomCam.On() or Config.cl_camera_zoom_rush == false then return 0 end
	return CameraZoom.Push(z)
end

-- A PINCH, two fingers on the half you look with: apart is in. (One on the stick and
-- one looking round is no pinch.)
local pinched = nil
UserInputService.TouchPinch:Connect(function(points, scale, _, state, processed)
	if state == Enum.UserInputState.Begin then
		pinched = nil
		local camera = workspace.CurrentCamera
		local wide = camera and camera.ViewportSize.X or 0
		if processed or #points < 2 then return end
		for _, p in ipairs(points) do if p.X < wide * 0.4 then return end end
		pinched = scale
	elseif state == Enum.UserInputState.Change and pinched and scale > 0 then
		local by = scale / pinched
		if math.abs(by - 1) < 0.04 then return end
		pinched = scale
		ZoomCam.Notch(by < 1, math.clamp(math.abs(math.log(by)) / math.log(CameraZoom.STEP), 0.1, 3))
	elseif state ~= Enum.UserInputState.Change then
		pinched = nil
	end
end)

return ZoomCam
