-- ModuleScript: Player/Flashlight
-- A FLASHLIGHT, on the `flashlight` command (middle mouse by default).
--
-- Built to look like a real one under Future lighting:
--   * two lights from one lens: a narrow bright HOTSPOT that casts shadows,
--     and a wide dim SPILL round it (no shadows: one is enough, and cheaper)
--   * a warm-white LED colour, a falloff to its range, and a quick ramp as it
--     comes on rather than a pop
--   * held at the chest, a little right of and below the eyes -- so what it
--     lights casts shadows you can see, instead of hiding them behind itself
--   * it LAGS a touch as you turn: a hand catching up with the eyes
--   * in third person, in the menu's shot and for everyone else, it comes
--     from the head, aimed where you aim
--
-- Everyone sees yours: the server marks your puppet (`Flashlight`) and each
-- client lights a beam from that head. The click is heard nearby.
--
-- A GUN WITH A LIGHT ON IT (a rail attachment with a flashlight: Gunsmith)
-- shines from the gun instead -- out of its Emitter, the way it points, at
-- the attachment's own range, angle, brightness and colour -- yours and
-- everyone's, on the same key.
--
-- cl_flashlight_shadows 0: your beam casts no shadows (cheaper).
-- cl_flashlight_others 0: other players' beams are not drawn.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("Config"))
local Recoil = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("Recoil"))
local ItemRegistry = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("ItemRegistry"))
local State = require(script.Parent.State)
local Flip = require(script.Parent:WaitForChild("Flip"))
local Sounds = require(script.Parent.Sounds)
local WeaponGear = require(script.Parent.WeaponGear)

local Flashlight = {}

local ATTR = "Flashlight"
local REMOTE = "FlashlightToggle"

local COLOR = Color3.fromRGB(255, 240, 218)   -- a warm white LED
local HOT = { angle = 24, range = 80, brightness = 2.4 }
local SPILL = { angle = 64, range = 48, brightness = 0.9 }
local RAMP = 0.08          -- seconds to full brightness as it comes on
local FOLLOW = 15          -- how fast the beam catches up as you turn (per second)
-- Where it is held, from the eyes (camera space: right, up, back).
local HELD = CFrame.new(0.45, -0.55, -0.55)
-- From a head, the same idea (head space).
local FROM_HEAD = CFrame.new(0.35, -0.45, -0.6)

local plr = Players.LocalPlayer
local on = false
local onAt = 0
local own = nil        -- { att, hot, spill, rot }
local others = {}      -- [puppet] = { att, hot, spill }
local remote = nil

local function makeBeam(parent, name)
	local att = Instance.new("Attachment")
	att.Name = name
	local hot = Instance.new("SpotLight")
	hot.Name = "Hotspot"
	hot.Face = Enum.NormalId.Front
	hot.Color = COLOR
	hot.Angle = HOT.angle
	hot.Range = HOT.range
	hot.Brightness = 0
	hot.Shadows = true
	hot.Parent = att
	local spill = Instance.new("SpotLight")
	spill.Name = "Spill"
	spill.Face = Enum.NormalId.Front
	spill.Color = COLOR
	spill.Angle = SPILL.angle
	spill.Range = SPILL.range
	spill.Brightness = 0
	spill.Shadows = false
	spill.Parent = att
	att.Parent = parent
	return { att = att, hot = hot, spill = spill }
end

-- A gun's light's settings on a beam (spec: the attachment's flashlight), or
-- the flashlight's own (nil).
local function shape(beam, spec)
	local colour = COLOR
	if type(spec) == "table" and type(spec.color) == "table" then
		colour = Color3.fromRGB(tonumber(spec.color[1]) or 255, tonumber(spec.color[2]) or 240, tonumber(spec.color[3]) or 218)
	end
	local range = type(spec) == "table" and tonumber(spec.range) or nil
	local angle = type(spec) == "table" and tonumber(spec.angle) or nil
	beam.hot.Color, beam.spill.Color = colour, colour
	beam.hot.Range = math.clamp(range or HOT.range, 4, 60 * 2)
	beam.spill.Range = math.clamp((range or HOT.range) * (SPILL.range / HOT.range), 4, 60 * 2)
	beam.hot.Angle = math.clamp(angle or HOT.angle, 5, 90)
	beam.spill.Angle = math.clamp((angle or HOT.angle) * (SPILL.angle / HOT.angle), 5, 120)
	beam.scale = (type(spec) == "table" and tonumber(spec.brightness)) and (spec.brightness / HOT.brightness) or 1
end

-- The gun light on a body's held gun: its Emitter and settings, or nil.
local function bodyGunLight(puppet)
	local holding = puppet and puppet:FindFirstChild("Holding")
	if not holding then return nil end
	local class = holding:GetAttribute("WeaponClass")
	local stats = type(class) == "string" and ItemRegistry.Stats(class) or nil
	return WeaponGear.LightOf(holding, stats)
end

local function dropOwn()
	if own then own.att:Destroy() end
	own = nil
end

local function tellServer(state)
	remote = remote or (ReplicatedStorage:FindFirstChild("GlacierRemotes") or ReplicatedStorage):FindFirstChild(REMOTE)
	if remote then remote:FireServer(state) end
end

local function headOf(puppet)
	return puppet and (puppet:FindFirstChild("Head") or puppet:FindFirstChild("HumanoidRootPart"))
end

local function alive()
	local puppet = State.playerPuppet
	return State.playerBody ~= nil and not State.dead and puppet ~= nil and puppet.Parent ~= nil
end

local function setOn(state, quiet)
	if state == on then return end
	on = state
	onAt = os.clock()
	if not quiet then
		local head = headOf(State.playerPuppet)
		local at = head and head.Position or Workspace.CurrentCamera.CFrame.Position
		pcall(Sounds.PlayAt, "flashlight", at, state and 1.05 or 0.95)
	end
	tellServer(state)
	if not state then dropOwn() end
end

function Flashlight.Toggle()
	if not on and not alive() then return end
	setOn(not on)
end

function Flashlight.IsOn() return on end

-- Where your own beam comes from and points this frame -- and, from a
-- gun's light, that light's settings (it is the gun: no lag).
local function ownTarget(cam)
	local firstPerson = not State.isThirdPerson and not State.menuShot
	if firstPerson then
		local vm = State.viewmodel
		local emitter, spec = WeaponGear.LightOf(vm and vm:FindFirstChild("LocalWeapon"), State.currentWeaponStats)
		if emitter then return emitter.WorldCFrame, spec end
		return cam.CFrame * HELD
	end
	local emitter, spec = bodyGunLight(State.playerPuppet)
	if emitter then return emitter.WorldCFrame, spec end
	local head = headOf(State.playerPuppet)
	if not head then return cam.CFrame * HELD end
	local aim = Recoil.aimCFrame(head.Position, State.faceX or State.cameraX or 0, State.faceY or State.cameraY or 0, Vector2.zero, State.upsideDown)
	return aim * FROM_HEAD
end

local function updateOwn(dt)
	if State.flashlightRequested then
		State.flashlightRequested = nil
		Flashlight.Toggle()
	end
	-- Dying, or a new body: it goes out (and comes back off).
	if on and not alive() then setOn(false, true) end
	if not on then return end

	local cam = Workspace.CurrentCamera
	if not cam then return end
	if not (own and own.att.Parent) then
		own = makeBeam(Workspace.Terrain, "OwnFlashlight")
		own.rot = nil
	end
	local target, gunSpec = ownTarget(cam)
	if gunSpec then
		own.rot = target.Rotation
	else
		local k = 1 - math.exp(-FOLLOW * math.max(dt, 0))
		own.rot = own.rot and own.rot:Lerp(target.Rotation, k) or target.Rotation
	end
	own.att.WorldCFrame = CFrame.new(target.Position) * own.rot
	if own.spec ~= gunSpec then
		own.spec = gunSpec
		shape(own, gunSpec)
	end

	local ramp = math.clamp((os.clock() - onAt) / RAMP, 0, 1)
	own.hot.Brightness = HOT.brightness * ramp * (own.scale or 1)
	own.spill.Brightness = SPILL.brightness * ramp * (own.scale or 1)
	own.hot.Shadows = Config.cl_flashlight_shadows ~= false
end

-- Everyone else's: a beam from the head of each puppet marked as lit.
local function updateOthers()
	local seen = {}
	if Config.cl_flashlight_others ~= false then
		for _, other in ipairs(Players:GetPlayers()) do
			if other ~= plr then
				local body = Workspace:FindFirstChild(other.UserId .. "RawBody")
				local puppet = body and body:FindFirstChild("Puppet")
				local head = headOf(puppet)
				if head and puppet:GetAttribute(ATTR) == true and puppet:GetAttribute("Dead") ~= true then
					seen[puppet] = true
					local beam = others[puppet]
					-- From their gun's light, when it has one; else the head.
					local emitter, spec = bodyGunLight(puppet)
					local parent = emitter and emitter.Parent or head
					if not (beam and beam.att.Parent == parent and beam.spec == spec) then
						if beam then beam.att:Destroy() end
						beam = makeBeam(parent, "Flashlight")
						beam.att.CFrame = emitter and emitter.CFrame or FROM_HEAD
						beam.spec = spec
						shape(beam, spec)
						beam.hot.Brightness = HOT.brightness * (beam.scale or 1)
						beam.spill.Brightness = SPILL.brightness * (beam.scale or 1)
						others[puppet] = beam
					end
				end
			end
		end
	end
	for puppet, beam in pairs(others) do
		if not seen[puppet] then
			beam.att:Destroy()
			others[puppet] = nil
		end
	end
end

-- Last in the frame, once the camera is where it ends up.
function Flashlight.Update(dt)
	updateOwn(dt)
	updateOthers()
end

return Flashlight
