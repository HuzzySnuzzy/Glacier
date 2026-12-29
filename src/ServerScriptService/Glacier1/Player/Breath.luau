-- ModuleScript: Breath
-- Parent: Player
--
-- BREATH IN THE COLD: a small cloud out of the mouth of everybody near -- players, bots,
-- NPCs, you in your own eyes -- each time they breathe out somewhere cold enough
-- (Temperature.Breath: a region of 10 degrees and under, or a freezing weather). Slow
-- standing about, fast after a run (GlacierModules/Breathing). It goes with whoever let it
-- out for a moment, is left behind, rises and thins, and the wind takes it.
--
-- avi_breath: how much of it (0 none).
--
-- None from the dead (NPCs of the zombie faction, unless their kind says `breath = true`),
-- under water, where a region has no air, or from a body with the attribute Breath false.
--
-- On this screen alone, and only what is on it: puffs are made as they are breathed out,
-- by an emitter each for the nearest few, kept and used again.

local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Modules     = ReplicatedStorage:WaitForChild("GlacierModules")
local Config      = require(Modules:WaitForChild("Config"))
local Breathing   = require(Modules:WaitForChild("Breathing"))
local Temperature = require(Modules:WaitForChild("Temperature"))
local Regions     = require(Modules:WaitForChild("Regions"))
local Water       = require(Modules:WaitForChild("Water"))
local GameClock   = require(Modules:WaitForChild("GameClock"))
local R15Skin     = require(Modules:WaitForChild("R15Skin"))
local WeaponFX    = require(Modules:WaitForChild("WeaponFX"))
local BodyPose    = require(script.Parent:WaitForChild("BodyPose"))
local InView      = require(script.Parent:WaitForChild("InView"))
local Ragdoll     = require(script.Parent:WaitForChild("Ragdoll"))
local Rain        = require(script.Parent:WaitForChild("Rain"))
local State       = require(script.Parent:WaitForChild("State"))
local Wind        = require(script.Parent:WaitForChild("Wind"))

local Breath = {}

local RANGE = 70             -- studs from the camera
local MOST = 14              -- people at once, the nearest
local LOOKS = 0.4            -- seconds between looks at who is about
local PUFFS = 11             -- in one breath, standing
local MORE = 0.09            -- times that many more for each stud a second: one cloud, not a string of them
local THICK = 0.42           -- how solid one of them is, where it is coldest
local INDOORS = 0.55         -- of a weather's cold under a roof (as Player/Wetness)
local BLOW = 2.6             -- studs a second it is breathed out at, and
local HARD = 1.8             -- ...that much more out of breath
local WITH, OWN_WITH = 0.95, 1.22   -- of the body's own speed it has as it comes out; yours, to be seen before you run through it
local DRAG = 3
local LEAP = 6               -- studs in a frame: put somewhere else, not run there
local EYES = 1.5             -- the camera this near a head is in it
local OWN, AIMING = 0.6, 0.15 -- of it, in front of your own eyes; and down the sights
local COLOUR = Color3.fromRGB(232, 240, 248)

local people = {}            -- [puppet] = { lungs, rig, at, vel, thick, owed, seen }
local spare = {}             -- emitters nobody has
local lookAt = -math.huge

--=====================================================================
-- THE CLOUD
--=====================================================================

local function keys(...)
	local list = {}
	for i, k in ipairs({ ... }) do list[i] = NumberSequenceKeypoint.new(k[1], k[2], k[3] or 0) end
	return NumberSequence.new(list)
end

local function newRig()
	local at = Instance.new("Attachment")
	at.Name = "GlacierBreath"
	local e = Instance.new("ParticleEmitter")
	e.Name = "Breath"
	e.Rate = 0
	e.Color = ColorSequence.new(COLOUR)
	e.LightEmission = 0
	e.LightInfluence = 1
	e.LockedToPart = false
	e.EmissionDirection = Enum.NormalId.Front
	e.Lifetime = NumberRange.new(0.9, 1.5)
	e.Drag = DRAG
	e.Acceleration = Vector3.new(0, 1.3, 0)        -- (warm: it rises)
	e.Rotation = NumberRange.new(0, 360)
	e.RotSpeed = NumberRange.new(-30, 30)
	-- (The picture swells and thins by itself: small in the first of its sixteen.)
	e.Size = keys({ 0, 0.55, 0.1 }, { 0.3, 1.1, 0.2 }, { 1, 1.7, 0.3 })
	WeaponFX.Dress(e, "puff")
	e.Parent = at
	at.Parent = Workspace.Terrain
	return { at = at, e = e, thick = -1 }
end

local function drop(puppet, rec)
	people[puppet] = nil
	if rec.rig then table.insert(spare, rec.rig) end       -- (what it let out goes on)
end

-- `n` of them out of the mouth at `from`, going `vel`; `thick`: how solid, 0..1.
local function puff(rec, n, from, vel, thick)
	local rig = rec.rig
	if not (rig and rig.at.Parent and rig.e.Parent) then
		rig = table.remove(spare)
		if not (rig and rig.at.Parent and rig.e.Parent) then rig = newRig() end
		rec.rig = rig
	end
	local e, speed = rig.e, vel.Magnitude
	-- Spread by how far it strays aside, however fast it is carried along.
	local loose = 0.5
	local aside = math.deg(math.atan(loose / math.max(speed, 0.5)))
	rig.at.WorldCFrame = CFrame.lookAt(from, from + vel, math.abs(vel.Unit.Y) < 0.98 and Vector3.yAxis or Vector3.xAxis)
	e.Speed = NumberRange.new(math.max(speed - loose, 0.1), speed + loose)
	e.SpreadAngle = Vector2.new(aside, aside)
	thick = math.floor(thick * 50 + 0.5) / 50
	if thick ~= rig.thick then
		rig.thick = thick
		e.Transparency = keys({ 0, 1 }, { 0.1, 1 - thick }, { 0.55, 1 - thick * 0.7 }, { 1, 1 })
	end
	Wind.Blow(e, from, 2.2)
	e:Emit(n)
end

--=====================================================================
-- WHO
--=====================================================================

-- The head there is to see: the R15 one, over an R6 body.
local function headOf(puppet)
	local skin = R15Skin.Of(puppet)
	local head = skin and skin:FindFirstChild("Head") or puppet:FindFirstChild("Head")
	return head and head:IsA("BasePart") and head or nil
end

local function who(eye)
	local list = {}
	local function add(puppet)
		if not (puppet and puppet:IsA("Model")) or puppet:GetAttribute("Breath") == false then return end
		local down = Ragdoll.Of(puppet)
		if down and not down.limp then return end
		local head = headOf(puppet)
		local d = head and (head.Position - eye).Magnitude
		if d and d < RANGE then table.insert(list, { puppet = puppet, d = d }) end
	end
	for _, p in ipairs(Players:GetPlayers()) do
		local body = Workspace:FindFirstChild(p.UserId .. "RawBody")
		add(body and body:FindFirstChild("Puppet"))
	end
	local npcs = Workspace:FindFirstChild("NPCs")
	if npcs then
		for _, body in ipairs(npcs:GetChildren()) do add(body:FindFirstChild("Puppet")) end
	end
	table.sort(list, function(a, b) return a.d < b.d end)
	local still = {}
	for i = 1, math.min(#list, MOST) do
		local puppet = list[i].puppet
		still[puppet] = true
		if not people[puppet] then
			people[puppet] = { lungs = Breathing.New(math.random()), vel = Vector3.zero, thick = 0, owed = 0 }
		end
	end
	for puppet, rec in pairs(people) do
		if not still[puppet] then drop(puppet, rec) end
	end
end

-- How much of a breath let out at `at` shows, 0..1. cold: the weather's.
local function showing(at, cold)
	if cold > 0 and not Rain.Open(at) then cold = cold * INDOORS end
	local much = Temperature.Breath(Regions.TemperatureAt(at), cold)
	if much <= 0 or Water.Contains(at) or not Regions.OxygenAt(at) then return 0 end
	return much
end

--=====================================================================
-- EVERY FRAME, once the camera and the bodies are where they will be drawn
--=====================================================================

-- cold: the weather's frost, 0..1 (Weather.Cold).
function Breath.Update(realDt, cold)
	local much = math.clamp(tonumber(Config.avi_breath) or 1, 0, 2)
	local cam = Workspace.CurrentCamera
	if much <= 0 or not cam then
		for puppet, rec in pairs(people) do drop(puppet, rec) end
		return
	end
	local view = cam.CFrame
	local now = os.clock()
	if now - lookAt >= LOOKS then
		lookAt = now
		who(view.Position)
	end
	local dt = realDt * GameClock.Scale()
	if dt <= 0 or next(people) == nil then return end
	InView.Look()
	local sprint = tonumber(Config.sv_sprintspeed) or 29.1
	for puppet, rec in pairs(people) do
		local head = puppet.Parent and headOf(puppet)
		if not head then
			drop(puppet, rec)
			continue
		end
		-- In your own eyes (or those of whoever you are watching) it comes from under them.
		local own = (head.Position - view.Position).Magnitude < EYES
		local from, way
		if own then
			from = view * Vector3.new(0, -0.5, -0.55)
			way = view:VectorToWorldSpace(Vector3.new(0, -0.3, -0.95))
		else
			local look = head.CFrame
			from = look * Vector3.new(0, -0.22 * head.Size.Y, -(math.min(head.Size.Z, 1.3) / 2 + 0.05))
			way = look:VectorToWorldSpace(Vector3.new(0, -0.25, -0.97))
		end
		-- How fast it is going.
		local step = rec.at and rec.own == own and from - rec.at or Vector3.zero
		if step.Magnitude > LEAP then step = Vector3.zero end
		rec.at, rec.own = from, own
		rec.vel = rec.vel:Lerp(step / dt, 1 - math.exp(-14 * dt))
		local flat = Vector3.new(rec.vel.X, 0, rec.vel.Z).Magnitude
		local seated = BodyPose.StateOf(puppet) == "Sit" or (puppet == State.playerPuppet and State.inVehicle)
		local share, first = Breathing.Step(rec.lungs, dt, seated and 0 or Breathing.Effort(flat, sprint))
		if first then
			rec.owed = math.random()
			rec.thick = showing(from, cold)
		end
		if share > 0 and rec.thick > 0 then
			rec.owed += share * PUFFS * (1 + MORE * math.min(flat, 40))
			local n = math.floor(rec.owed)
			if n > 0 then
				rec.owed -= n
				local seen, far = InView.Of(from, 3)
				if seen and far < RANGE and (own or head.Transparency < 1 and head.LocalTransparencyModifier < 1) then
					local thick = THICK * rec.thick * much
					if own then
						local aimed = math.clamp(tonumber(State.adsAmount) or 0, 0, 1)
						thick *= OWN + (AIMING - OWN) * aimed
					end
					puff(rec, n, from, rec.vel * (own and OWN_WITH or WITH) + way * (BLOW + HARD * rec.lungs.tired), math.min(thick, 0.85))
				end
			end
		end
	end
end

return Breath
