-- ModuleScript: ViewBob
--
-- TWO STYLES (cl_bobStyle):
--   1  MODERN (default) -- a head on a body that walks (GlacierModules/HeadBob has
--      the sums): the view goes down and up with each foot your own body puts
--      down, and over whichever leg it stands on, eyes on what is ahead; a walk
--      and a run are not alike, nor are two steps. The weapon swings loosely after
--      it in a wide, flat figure eight, and is carried lower and closer in the faster
--      you go, as in the first Modern Warfare. Breath, deeper after a sprint. On top,
--      here: sprinting the gun tucks down and turns aside (the sprint pose), it
--      leans into strafes, and the camera drops on a landing and springs back.
--      Fades out in the air, smaller crouched, and the view's mostly gone aiming.
--      Tuned by cl_bob_amount, cl_bob_camera_amount (cl_bobCamera on/off),
--      cl_bob_movepose, cl_bob_sprintpose, cl_bob_tilt, cl_bob_idle, cl_bob_rate.
--   0  SOURCE -- the HL2 / CS:GO viewmodel bob, below, unchanged in shape
--      (cl_bob*, cl_bobamt_*); the camera only takes punch.
--
-- Source-lineage view motion: CalcViewmodelBob / AddViewmodelBob (HL2, CS:GO)
-- plus DecayPunchAngle. This is NOT GoldSrc V_CalcBob -- differences are
-- called out inline where they matter.
--
-- Produces two offsets each frame:
--   ViewBob.camOffset -- punch only. Source's punchangle is a VIEW angle.
--   ViewBob.vmOffset  -- bob only. Source bobs the viewmodel, never the view.
--   ViewBob.aimOffset -- instead of it, down the sights: the gun turned about the EYE by
--                        next to nothing, so the sights stay on what is shot at.
--   ViewBob.steps     -- of camOffset, what is the steps' and the breath's alone: what
--                        hangs in front of the camera leaves it out (HudMotion).
--
-- The split is load-bearing. Visuals sets cam.CFrame from camOffset and THEN
-- builds the viewmodel from cam.CFrame, so the gun already inherits
-- everything camOffset contains. Anything in both lands twice.
--
-- Not handled here, deliberately:
--   velocity roll -- Physics publishes State.cameraRoll, Visuals applies it
--   mouse/movement sway -- ViewSway owns the vm_lag* / vm_move* cvars
--
-- AMPLITUDE: Source's numbers are transcribed exactly, then scaled by
-- cl_bobamt_vert/Lat and cl_bobTrans on the way out. Faithful Source bob is
-- angle-dominant and very small -- 0.9 degrees of roll and under a fiftieth
-- of a stud of travel at run speed. Readable on a 90-degree HL2 view; not
-- readable here. Scaling on OUTPUT keeps the shape and dodges the (-7,+4)
-- unit clamp, which would otherwise flatten the top of the sine.

local Modules = game:GetService("ReplicatedStorage"):WaitForChild("GlacierModules")
local Config  = require(Modules:WaitForChild("Config"))
local HeadBob = require(Modules:WaitForChild("HeadBob"))
local State  = require(script.Parent.State)

local ViewBob = {}

ViewBob.camOffset = CFrame.identity
ViewBob.vmOffset  = CFrame.identity
ViewBob.aimOffset = CFrame.identity
ViewBob.steps     = CFrame.identity

-- Published for the debug HUD.
ViewBob.verticalBob = 0
ViewBob.lateralBob  = 0
ViewBob.bobSpeed    = 0

--=====================================================================
-- UNITS
--=====================================================================

-- The project's conversion, consistent with Config (sv_maxspeed 22.7 = 250).
local UNITS_PER_STUD = 11

-- Source clamps the vertical bob to (-7, +4) units. Applied to the RAW bob,
-- before the output multipliers, exactly where Source applies it.
local BOB_CLAMP_MIN = -7 / UNITS_PER_STUD
local BOB_CLAMP_MAX =  4 / UNITS_PER_STUD

-- Source's angle coefficients are degrees PER SOURCE UNIT of bob, so unlike
-- the translation terms they do not survive the unit change untouched --
-- each picks up a factor of UNITS_PER_STUD. Values are the AddViewmodelBob
-- constants (0.5 roll, 0.4 pitch, 0.3 yaw) pre-multiplied.
local ROLL_PER_STUD  = 0.5 * UNITS_PER_STUD   -- 5.5 deg
local PITCH_PER_STUD = 0.4 * UNITS_PER_STUD   -- 4.4 deg
local YAW_PER_STUD   = 0.3 * UNITS_PER_STUD   -- 3.3 deg

-- AddViewmodelBob's translation weights. Dimensionless ratios of bob to
-- offset, so the stud conversion cancels out of these entirely.
local TRANS_VERT = 0.1
local TRANS_LAT  = 0.8

-- DecayPunchAngle's own clamps and deadzone.
local PUNCH_CLAMP      = 89
local PUNCH_DEADZONE   = 0.001
local PUNCH_SPRING_MAX = 2   -- springForceMagnitude is clamped to 2 in Source

--=====================================================================
-- INTERNAL
--=====================================================================

local bobTime   = 0
local lastSpeed = 0
local idleTime  = 0

local verticalBob, lateralBob = 0, 0
local lowerAmt = 0   -- smoothed, so it can't step when speed jumps

-- Punch decays as a torsional spring, not a linear fade -- the overshoot on
-- the way back is what reads as an impact rather than a slide.
local punchPitch, punchRoll = 0, 0
local punchPitchVel, punchRollVel = 0, 0

--=====================================================================
-- CalcViewmodelBob
--=====================================================================

-- Splits the cycle at cl_bobup so the up-stroke is faster than the down.
-- Unchanged from GoldSrc; this part Source inherited verbatim.
local function shapeCycle(t, period, bobUp)
	local cycle = t - math.floor(t / period) * period
	cycle = cycle / period

	if cycle < bobUp then
		return math.pi * cycle / bobUp
	end
	return math.pi + math.pi * (cycle - bobUp) / (1 - bobUp)
end

-- 30% constant + 70% sine, so the gun is never perfectly still while moving.
local function shapeAmplitude(speed, cycle)
	local bob = speed * (Config.cl_bob or 0.005)
	bob = bob * 0.3 + bob * 0.7 * math.sin(cycle)
	return math.clamp(bob, BOB_CLAMP_MIN, BOB_CLAMP_MAX)
end

local function calcBob(deltaTime, speed)
	-- Defaults to walk speed rather than Source's 320 units. Leaving it at
	-- 320 parks a running player at a 0.78 speed ratio, which stretches every
	-- cycle by 28% and is most of what reads as floatiness.
	local maxSpeed = math.max(Config.cl_bobMaxSpeed or 22.7, 0.01)

	-- CS:GO's speed slew limiter. Without it, stopping dead collapses the
	-- amplitude in one frame and the gun snaps. Source uses 320 u/s^2, which
	-- takes most of a second to spin up -- raise it if the ease-in drags.
	local slew = Config.cl_bobSpeedSlew or 0
	if slew > 0 then
		local maxDelta = slew * deltaTime
		speed = math.clamp(speed, lastSpeed - maxDelta, lastSpeed + maxDelta)
	end
	-- Up to SPRINT speed, not run speed: clamped at run, sprinting bobbed
	-- exactly as running did.
	local sprintMax = math.max(tonumber(Config.sv_sprintspeed) or maxSpeed, maxSpeed)
	speed = math.clamp(speed, 0, sprintMax)
	lastSpeed = speed

	local ratio = speed / maxSpeed
	ViewBob.bobSpeed = speed

	if Config.cl_bobInAir == false and not State.isGrounded then
		-- Freezing is a departure. Source lets the cycle run airborne
		-- specifically because stopping it snaps the gun on takeoff.
		return verticalBob, lateralBob, ratio
	end

	-- Source scales the advance of bobtime by the speed ratio, where GoldSrc
	-- advanced it with raw time and scaled only the amplitude. Walking slowly
	-- now slows the CYCLE instead of producing a fast wobble at low
	-- amplitude -- but it also means cl_bobcycle is a floor, not the period.
	bobTime = bobTime + deltaTime * ratio

	local bobCycle = math.max(Config.cl_bobcycle or 0.6, 0.01)
	local bobUp    = math.clamp(Config.cl_bobup or 0.5, 0.01, 0.99)

	verticalBob = shapeAmplitude(speed, shapeCycle(bobTime, bobCycle, bobUp))

	-- Lateral runs at HALF the frequency. Beating the two against each other
	-- traces the figure-eight the HL2 viewmodel makes; GoldSrc had no lateral
	-- term at all and moved on a single vertical line.
	lateralBob = shapeAmplitude(speed, shapeCycle(bobTime, bobCycle * 2, bobUp))

	return verticalBob, lateralBob, ratio
end

--=====================================================================
-- DecayPunchAngle
--=====================================================================

-- Ported from CBasePlayer::DecayPunchAngle rather than kept as an explicit
-- spring: the multiplicative damping stays stable at large dt where the
-- explicit form diverges, and the deadzone stops the micro-ringing that
-- leaves the view a hundredth of a degree off true forever.
local function decayPunch(deltaTime, stiffness, damping)
	if math.abs(punchPitch) < PUNCH_DEADZONE
		and math.abs(punchRoll) < PUNCH_DEADZONE
		and math.abs(punchPitchVel) < PUNCH_DEADZONE
		and math.abs(punchRollVel) < PUNCH_DEADZONE then
		punchPitch, punchRoll = 0, 0
		punchPitchVel, punchRollVel = 0, 0
		return
	end

	punchPitch = punchPitch + punchPitchVel * deltaTime
	punchRoll  = punchRoll  + punchRollVel  * deltaTime

	local decay = math.max(1 - damping * deltaTime, 0)
	punchPitchVel = punchPitchVel * decay
	punchRollVel  = punchRollVel  * decay

	local spring = math.clamp(stiffness * deltaTime, 0, PUNCH_SPRING_MAX)
	punchPitchVel = punchPitchVel - punchPitch * spring
	punchRollVel  = punchRollVel  - punchRoll  * spring

	punchPitch = math.clamp(punchPitch, -PUNCH_CLAMP, PUNCH_CLAMP)
	punchRoll  = math.clamp(punchRoll,  -PUNCH_CLAMP, PUNCH_CLAMP)
end

--=====================================================================
-- MODERN
--=====================================================================
-- The steps, the weight and the breath are HeadBob's; here is what is asked of it, and
-- what goes on top. Everything eased (nothing jumps when speed or stance does).

local M = {
	bob = HeadBob.New(), see = {},
	sprint = 0, tilt = 0, push = 0,
	dropPos = 0, dropVel = 0,        -- the camera's landing drop (a spring)
}
-- Where a gun is carried at a run, off where it is standing: studs, and degrees.
local CARRY = { x = -0.035, y = -0.085, z = 0, pitch = -1.2, yaw = 0.8, roll = -2 }
local AIMING = 0.6                   -- of the view's bob is gone down the sights
-- Where a gun is held, from the arms' own root: it swings about there, not about your waist.
local GRIP = CFrame.new(1.2, 0.95, -1.6)
local UNGRIP = GRIP:Inverse()

local function ease(current, target, rate, dt)
	return current + (target - current) * (1 - math.exp(-rate * dt))
end

local function cfg(name, default)
	local v = tonumber(Config[name])
	if v == nil then return default end
	return v
end

-- HOW FAR THE RIGHT FOOT IS AHEAD OF THE LEFT on your own body, in studs, as you see it:
-- an R15 one's as its own animation has it (R15Drive says), an R6 one's here. nil when
-- there are no such legs, or with cl_bob_sync 0.
local function swing()
	if Config.cl_bob_sync == false then return nil end
	if State.legSwing and os.clock() - (State.legSwingAt or -1) < 0.1 then return State.legSwing end
	local puppet = State.playerPuppet
	local root = puppet and puppet.PrimaryPart
	local left, right = root and puppet:FindFirstChild("Left Leg"), root and puppet:FindFirstChild("Right Leg")
	if not (left and right) then return nil end
	local function ahead(leg)
		return -root.CFrame:PointToObjectSpace(leg.CFrame:PointToWorldSpace(Vector3.new(0, -leg.Size.Y / 2, 0))).Z
	end
	return ahead(right) - ahead(left)
end

local function modernUpdate(dt, speed)
	local run = math.max(cfg("sv_maxspeed", 22.7), 0.1)
	local sprintSpeed = math.max(cfg("sv_sprintspeed", 29.1), run + 0.01)
	local grounded = State.isGrounded == true and not State.onLadder
	local swims = (tonumber(State.waterLevel) or 0) >= 2
	local sprinting = State.isSprinting == true and grounded and speed > run + 0.5
	local vel = State.velocity or Vector3.zero

	-- No steps in the air, on a ladder, swimming or sliding; small ones crouched.
	local see = M.see
	see.speed, see.run, see.sprintSpeed, see.sprinting = speed, run, sprintSpeed, sprinting
	see.steps = grounded and not swims and State.sliding ~= true
	see.adrift = swims and 0.35 or nil
	see.low = State.isCrouching == true or State.isProne == true
	see.little = see.low and 0.6 or 1
	see.swing, see.rate = swing(), cfg("cl_bob_rate", 1)
	see.vx, see.vz, see.yaw = vel.X, vel.Z, math.rad(State.cameraX or 0)
	see.breathe = cfg("cl_bob_idle", 1)
	local head, hands, aim = HeadBob.Step(M.bob, dt, see)
	M.sprint = M.bob.sprint

	-- Leaning into a strafe, and the gun pulled back a touch going forward,
	-- from the velocity in view space.
	local yaw = CFrame.Angles(0, see.yaw, 0)
	local localVel = yaw:VectorToObjectSpace(Vector3.new(vel.X, 0, vel.Z))
	M.tilt = ease(M.tilt, math.clamp(-localVel.X / run, -1.3, 1.3) * (grounded and 1 or 0.5), 8, dt)
	M.push = ease(M.push, math.clamp(-localVel.Z / run, -1, 1.3), 6, dt)

	-- THE WEAPON.
	local amount = math.max(cfg("cl_bob_amount", 1), 0)
	local pose = M.sprint * math.max(cfg("cl_bob_sprintpose", 1), 0)
	local carry = hands.carry * math.max(cfg("cl_bob_movepose", 1), 0)
	local lean = M.tilt * cfg("cl_bob_tilt", 1)
	ViewBob.vmOffset = CFrame.new(
			hands.x * amount + 0.07 * pose + CARRY.x * carry,
			hands.y * amount - 0.12 * pose + CARRY.y * carry,
			(hands.z + M.push * 0.035) * amount + 0.05 * pose + CARRY.z * carry)
		* CFrame.Angles(
			math.rad(-7 * pose + CARRY.pitch * carry),
			math.rad(16 * pose + CARRY.yaw * carry),
			math.rad(3.5 * lean - 9 * pose + CARRY.roll * carry))
		* GRIP * CFrame.Angles(math.rad(hands.pitch * amount), math.rad(hands.yaw * amount), math.rad(hands.roll * amount)) * UNGRIP
	ViewBob.aimOffset = CFrame.Angles(math.rad(aim.pitch * amount), math.rad(aim.yaw * amount), math.rad(aim.roll * amount + 0.6 * lean))

	-- THE CAMERA: off with cl_bobCamera 0, and held steadier aiming.
	local k = Config.cl_bobCamera ~= false and math.max(cfg("cl_bob_camera_amount", 1), 0) or 0
	k = k * (1 - AIMING * math.clamp(tonumber(State.aimAmount) or 0, 0, 1))
	ViewBob.steps = CFrame.new(head.x * k, head.y * k, head.z * k)
		* CFrame.Angles(math.rad(head.pitch * k), math.rad(head.yaw * k), math.rad(head.roll * k))

	-- The landing drop: a spring, in small steps so a slow frame cannot
	-- throw it.
	local left = dt
	while left > 0 do
		local h = math.min(left, 1 / 120)
		M.dropVel = M.dropVel + (-140 * M.dropPos - 17 * M.dropVel) * h
		M.dropPos = M.dropPos + M.dropVel * h
		left = left - h
	end
end

-- A landing, from Physics: how fast you came down (studs/s). The camera
-- drops with it and springs back (modern style).
function ViewBob.Land(impact)
	impact = math.clamp(tonumber(impact) or 0, 0, 120)
	if impact < 6 then return end
	local scale = math.max(cfg("cl_bob_camera_amount", 1), 0)
	if Config.cl_bobCamera == false then scale = scale * 0.5 end
	M.dropVel = M.dropVel - impact * 0.045 * scale
end

--=====================================================================
-- PUBLIC
--=====================================================================

-- Kick the view. Positive pitch looks up (recoil), negative dips (landing).
-- Accumulates into VELOCITY, not position -- two kicks in one frame add.
function ViewBob.Punch(pitch, roll)
	punchPitchVel = punchPitchVel + (pitch or 0)
	punchRollVel  = punchRollVel  + (roll or 0)
end

function ViewBob.Reset()
	bobTime, idleTime, lastSpeed = 0, 0, 0
	verticalBob, lateralBob = 0, 0
	lowerAmt = 0
	punchPitch, punchRoll = 0, 0
	punchPitchVel, punchRollVel = 0, 0
	M.bob = HeadBob.New()
	M.sprint, M.tilt, M.push, M.dropPos, M.dropVel = 0, 0, 0, 0, 0
	ViewBob.verticalBob, ViewBob.lateralBob, ViewBob.bobSpeed = 0, 0, 0
	ViewBob.camOffset = CFrame.identity
	ViewBob.vmOffset  = CFrame.identity
	ViewBob.aimOffset = CFrame.identity
	ViewBob.steps     = CFrame.identity
end

function ViewBob.Update(deltaTime, speed)
	if Config.cl_bobEnabled == false then
		ViewBob.camOffset = CFrame.identity
		ViewBob.vmOffset  = CFrame.identity
		ViewBob.aimOffset = CFrame.identity
		ViewBob.steps     = CFrame.identity
		return
	end

	-- A frame spike shouldn't lurch the view, and the timescale factor keeps
	-- bob in step with animations and viewmodel pushback, which already scale.
	deltaTime = math.min(math.max(deltaTime, 0), 1 / 15) * (State.timeScale or 1)
	if deltaTime <= 0 then return end

	decayPunch(deltaTime,
		Config.cl_punchStiffness or 65,
		Config.cl_punchDamping or 9)

	-- MODERN (the default): its own weapon and camera bob; punch on top.
	if (tonumber(Config.cl_bobStyle) or 1) >= 1 then
		modernUpdate(deltaTime, speed or 0)
		ViewBob.verticalBob, ViewBob.lateralBob, ViewBob.bobSpeed = M.bob.move, M.sprint, speed or 0
		ViewBob.camOffset = CFrame.new(0, M.dropPos, 0) * ViewBob.steps
			* CFrame.Angles(math.rad(punchPitch), 0, math.rad(punchRoll))
		return
	end
	ViewBob.steps = CFrame.identity

	local vBob, lBob, speedRatio = calcBob(deltaTime, speed or 0)

	-- Output scaling, after the Source clamp. cl_bobAmt* is the master and
	-- moves translation and angle together, preserving the angle-dominant
	-- character; cl_bobTrans then lifts translation alone, because Source's
	-- 0.1 weight is invisible at this scale.
	vBob = vBob * (Config.cl_bobamt_vert or 1)
	lBob = lBob * (Config.cl_bobamt_lat or 1)
	local trans = Config.cl_bobTrans or 1

	ViewBob.verticalBob, ViewBob.lateralBob = vBob, lBob

	--------------------------------------------------------------
	-- CAMERA  (punch only)
	--------------------------------------------------------------
	-- No bob translation and no roll here. Velocity roll is Physics' via
	-- State.cameraRoll; bob is Source-viewmodel-only. Either one placed here
	-- reaches the gun a second time through cam.CFrame inheritance.
	local idleScale = Config.cl_idleScale or 0
	local idlePitch, idleYaw, idleRoll = 0, 0, 0
	if idleScale > 0 then
		-- Retained for scripted shake, off by default. Source's v_idlescale
		-- drives damage and scripted effects, never an ambient drift.
		idleTime = idleTime + deltaTime
		idlePitch = math.sin(idleTime * 1.0) * 0.03 * idleScale
		idleYaw   = math.sin(idleTime * 0.7) * 0.04 * idleScale
		idleRoll  = math.sin(idleTime * 0.5) * 0.05 * idleScale
	end

	local camBobY = (Config.cl_bobCamera and vBob * TRANS_VERT * trans * 5) or 0

	ViewBob.camOffset = CFrame.new(0, camBobY, 0)
		* CFrame.Angles(
			math.rad(punchPitch + idlePitch),
			math.rad(idleYaw),
			math.rad(punchRoll + idleRoll)
		)

	--------------------------------------------------------------
	-- VIEWMODEL  (AddViewmodelBob)
	--------------------------------------------------------------
	-- Local space: +X right, +Y up, -Z forward. Source pushes the gun along
	-- forward and right by the bob, which is why the motion tilts with the
	-- weapon rather than sliding on screen axes.

	-- Settle at speed. Smoothed rather than driven straight off speedRatio:
	-- as a raw term it steps whenever speed does, and at anything above a
	-- couple of hundredths it becomes a static droop larger than the
	-- oscillation riding on it -- which reads as the bob having died.
	local targetLower = (Config.cl_bob_lower_amt or 0) * speedRatio
	lowerAmt = lowerAmt + (targetLower - lowerAmt) * (1 - math.exp(-8 * deltaTime))

	local ox = lBob * TRANS_LAT  * trans
	local oy = vBob * TRANS_VERT * trans - lowerAmt
	local oz = -vBob * TRANS_VERT * trans + lowerAmt * 0.5   -- +Z is back toward the player

	ViewBob.vmOffset = CFrame.new(ox, oy, oz)
		* CFrame.Angles(
			math.rad(-vBob * PITCH_PER_STUD),
			math.rad(-lBob * YAW_PER_STUD),
			math.rad(vBob * ROLL_PER_STUD)
		)
	ViewBob.aimOffset = CFrame.Angles(math.rad(-vBob * 0.15), math.rad(-lBob * 0.15), math.rad(vBob * ROLL_PER_STUD * 0.3))
	-- No punch term. The viewmodel is built from cam.CFrame downstream, so it
	-- has already inherited every punch degree from camOffset above.
end

return ViewBob