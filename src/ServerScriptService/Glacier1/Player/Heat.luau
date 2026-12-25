-- ModuleScript: Heat
-- Parent: Player
--
-- A HOT PLACE, on this screen: where your view is in a region whose
-- World_Temperature is over 30 (all the way at 50: GlacierModules/Temperature),
-- the light goes warm and bright, and hot air drifts up off the floor round you.
-- Eased in and out as you come and go. (A cold one is Player/Wetness'.)
--
-- cl_weather_heat: how much of it, 0..2 (0 none).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("Config"))
local Temperature = require(ReplicatedStorage.GlacierModules:WaitForChild("Temperature"))
local State = require(script.Parent.State)
local Weather = require(script.Parent:WaitForChild("Weather"))
local Wind = require(script.Parent:WaitForChild("Wind"))

local Heat = {}

local EASE = 1.4                               -- how fast it comes on, a second
local TINT = Color3.fromRGB(255, 226, 184)     -- the light at its hottest
local RATE = 9                                 -- wisps a second, at its hottest
local AREA = Vector3.new(60, 1, 60)

local level = 0
local cc, air = nil, nil     -- the light; { part, emitter }

local function makeAir()
	local part = Instance.new("Part")
	part.Name = "GlacierHotAir"
	part.Anchored = true
	part.CanCollide, part.CanQuery, part.CanTouch, part.CastShadow = false, false, false, false
	part.Transparency = 1
	part.Size = AREA
	local e = Instance.new("ParticleEmitter")
	e.Name = "Air"
	e.Texture = "rbxasset://textures/particles/smoke_main.dds"
	e.Color = ColorSequence.new(Color3.fromRGB(255, 226, 190))
	e.LightInfluence = 1
	e.LightEmission = 0.25
	e.Lifetime = NumberRange.new(2.5, 4)
	e.Speed = NumberRange.new(1, 2.2)
	e.EmissionDirection = Enum.NormalId.Top
	e.SpreadAngle = Vector2.new(12, 12)
	e.Acceleration = Vector3.new(0, 0.8, 0)
	e.Rotation = NumberRange.new(0, 360)
	e.RotSpeed = NumberRange.new(-20, 20)
	e.Size = NumberSequence.new(2, 6)
	e.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.3, 0.93),
		NumberSequenceKeypoint.new(1, 1),
	})
	e.Rate = 0
	e.Parent = part
	part.Parent = Workspace.CurrentCamera or Workspace
	air = { part = part, emitter = e }
end

local function clear()
	if cc then cc:Destroy() end
	if air then air.part:Destroy() end
	cc, air = nil, nil
end

-- Every frame, after the region's.
function Heat.Update(dt)
	local much = math.clamp(tonumber(Config.cl_weather_heat) or 1, 0, 2)
	local want = Temperature.Heat(State.regionTemperature or Temperature.COMFORTABLE) * much
	if want <= 0 and level <= 0 then return end
	level = level + (want - level) * (1 - math.exp(-EASE * dt))
	if math.abs(want - level) < 0.004 then level = want end
	local cam = Workspace.CurrentCamera
	if level <= 0 or not cam then clear() return end
	if not (cc and cc.Parent == cam) then
		if cc then cc:Destroy() end
		cc = Instance.new("ColorCorrectionEffect")
		cc.Name = "GlacierHeat"
		cc.Parent = cam
	end
	cc.TintColor = Color3.new(1, 1, 1):Lerp(TINT, math.min(level, 1.5) / 1.5)
	cc.Brightness = 0.025 * level
	cc.Contrast = 0.05 * level
	if not (air and air.part.Parent) then makeAir() end
	local at = cam.CFrame.Position
	air.part.CFrame = CFrame.new(at.X, Weather.FloorUnder(at) + 0.6, at.Z)
	air.emitter.Rate = RATE * level
	Wind.Blow(air.emitter, at, 0.3)
end

return Heat
