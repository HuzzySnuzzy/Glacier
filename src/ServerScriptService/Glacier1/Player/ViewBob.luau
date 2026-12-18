-- ModuleScript: ViewBob
--
-- TWO STYLES (cl_bobStyle):
--   1  MODERN (default) -- what current shooters do: the weapon bobs in a
--      figure eight that dips on each footfall, stronger and quicker the
--      faster you go, and plainly different sprinting, when the gun also
--      tucks down and turns aside (the sprint pose); it leans into strafes
--      and breathes when you stand still. The CAMERA bobs too, gently -- a
--      dip on each step and a little roll, more sprinting -- and drops on a
--      landing and springs back. Fades out in the air, smaller crouched.
--      Tuned by cl_bob_amount, cl_bob_camera_amount (cl_bobCamera on/off),
--      cl_bob_sprintpose, cl_bob_tilt, cl_bob_idle, cl_bob_rate.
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

local Config = require(game:GetService("ReplicatedStorage"):WaitForChild("GlacierModules"):WaitForChild("Config"))
local State  = require(script.Parent.State)

local ViewBob = {}

ViewBob.camOffset = CFrame.identity
ViewBob.vmOffset  = CFrame.identity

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
-- Everything eased (nothing steps when speed or stance does), and in real
-- units: studs of travel and degrees of turn, at run speed, before the
-- cl_bob_* scales.

local M = {
	phase = 0, idle = 0,
	move = 0, sprint = 0, tilt = 0, push = 0, freq = 0,
	dropPos = 0, dropVel = 0,        -- the camera's landing drop (a spring)
}

local function ease(current, target, rate, dt)
	return current + (target - current) * (1 - math.exp(-rate * dt))
end

local function cfg(name, default)
	local v = tonumber(Config[name])
	if v == nil then return default end
	return v
end

-- THE BODY'S STRIDE: cycles a second of the walk or run animation playing
-- on your own body (its speed over its length; one loop is two steps), so
-- the bob steps when the legs do. nil when neither is playing or it has not
-- loaded, or with cl_bob_sync 0.
local function animStride()
	if Config.cl_bob_sync == false then return nil end
	local state, track = State.cycleState, State.currentTrack
	if not track or (state ~= "Walk" and state ~= "Sprint") then return nil end
	local ok, length = pcall(function() return track.Length end)
	if not ok or type(length) ~= "number" or length < 0.25 then return nil end
	return math.clamp((tonumber(State.cycleRate) or 1) / length, 0.4, 2.2)
end

local function modernUpdate(dt, speed)
	local run = math.max(cfg("sv_maxspeed", 22.7), 0.1)
	local sprintSpeed = math.max(cfg("sv_sprintspeed", 29.1), run + 0.01)
	local grounded = State.isGrounded == true and not State.onLadder
	local frac = math.min(speed / run, sprintSpeed / run)

	-- How much of the walk is in it: nothing in the air or on a ladder,
	-- less crouched or swimming.
	local target = grounded and frac or 0
	if State.isCrouching then target = target * 0.6 end
	if State.waterLevel and (tonumber(State.waterLevel) or 0) >= 2 then target = frac * 0.35 end
	M.move = ease(M.move, target, target > M.move and 7 or 5, dt)

	local sprinting = State.isSprinting == true and grounded and speed > run + 0.5
	local sprintTarget = sprinting and math.clamp((speed - run) / (sprintSpeed - run), 0, 1) or 0
	M.sprint = ease(M.sprint, sprintTarget, 6, dt)

	-- The stride: the body's own (animStride) when its walk or run plays;
	-- otherwise about 1.65 cycles a second at a run (a cycle is two steps),
	-- 1.3 walking, a little more sprinting -- a sprint is longer strides,
	-- not much quicker ones. Eased, so changing walk for run does not jolt.
	local freq = 0
	if speed > 0.5 and grounded then
		freq = animStride() or ((0.85 + 0.8 * math.min(frac, 1)) + 0.15 * M.sprint)
	end
	M.freq = ease(M.freq, freq, 5, dt)
	M.phase = (M.phase + math.pi * 2 * M.freq * cfg("cl_bob_rate", 1) * dt) % (math.pi * 4)
	M.idle = M.idle + dt

	local ph = M.phase
	local stepDip = (math.cos(2 * ph) - 1) * 0.5        -- 0 .. -1, twice a cycle: each footfall
	local sway = math.sin(ph)                            -- -1 .. 1, once a cycle: side to side
	local amount = math.max(cfg("cl_bob_amount", 1), 0)
	local strength = (M.move ^ 1.1) * (1 + 0.25 * M.sprint) * amount

	-- Leaning into a strafe, and the gun pulled back a touch going forward,
	-- from the velocity in view space.
	local vel = State.velocity or Vector3.zero
	local yaw = CFrame.Angles(0, math.rad(State.cameraX or 0), 0)
	local localVel = yaw:VectorToObjectSpace(Vector3.new(vel.X, 0, vel.Z))
	M.tilt = ease(M.tilt, math.clamp(-localVel.X / run, -1.3, 1.3) * (grounded and 1 or 0.5), 8, dt)
	M.push = ease(M.push, math.clamp(-localVel.Z / run, -1, 1.3), 6, dt)
	local tilt = cfg("cl_bob_tilt", 1)

	-- Breathing, standing still.
	local still = math.max(1 - M.move * 1.5, 0) * cfg("cl_bob_idle", 1)
	local breath = math.sin(M.idle * 1.6)

	-- THE WEAPON.
	local pose = M.sprint * math.max(cfg("cl_bob_sprintpose", 1), 0)
	local vmX = sway * 0.05 * strength
	local vmY = stepDip * 0.04 * strength + breath * 0.008 * still - 0.12 * pose
	local vmZ = M.push * 0.035 * amount + 0.05 * pose
	local vmPitch = math.cos(2 * ph) * 0.7 * strength + breath * 0.3 * still - 7 * pose
	local vmYaw = sway * 0.9 * strength + 16 * pose
	local vmRoll = sway * 1.6 * strength + M.tilt * 3.5 * tilt + math.sin(M.idle * 0.8) * 0.2 * still - 9 * pose
	ViewBob.vmOffset = CFrame.new(vmX + 0.07 * pose, vmY, vmZ)
		* CFrame.Angles(math.rad(vmPitch), math.rad(vmYaw), math.rad(vmRoll))

	-- THE CAMERA: gentle, and off with cl_bobCamera 0.
	local camX, camY, camPitch, camRoll = 0, 0, 0, 0
	if Config.cl_bobCamera ~= false then
		local camAmount = math.max(cfg("cl_bob_camera_amount", 1), 0)
		local camStrength = (M.move ^ 1.2) * (1 + 0.15 * M.sprint) * camAmount
		camY = stepDip * 0.075 * camStrength
		camX = sway * 0.025 * camStrength
		camPitch = math.cos(2 * ph) * 0.18 * camStrength
		camRoll = sway * 0.4 * camStrength
	end
	-- The landing drop: a spring, in small steps so a slow frame cannot
	-- throw it.
	local left = dt
	while left > 0 do
		local h = math.min(left, 1 / 120)
		M.dropVel = M.dropVel + (-140 * M.dropPos - 17 * M.dropVel) * h
		M.dropPos = M.dropPos + M.dropVel * h
		left = left - h
	end
	camY = camY + M.dropPos

	return camX, camY, camPitch, camRoll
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
	M.phase, M.move, M.sprint, M.tilt, M.push, M.dropPos, M.dropVel = 0, 0, 0, 0, 0, 0, 0
	ViewBob.verticalBob, ViewBob.lateralBob, ViewBob.bobSpeed = 0, 0, 0
	ViewBob.camOffset = CFrame.identity
	ViewBob.vmOffset  = CFrame.identity
end

function ViewBob.Update(deltaTime, speed)
	if Config.cl_bobEnabled == false then
		ViewBob.camOffset = CFrame.identity
		ViewBob.vmOffset  = CFrame.identity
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
		local camX, camY, camPitch, camRoll = modernUpdate(deltaTime, speed or 0)
		ViewBob.verticalBob, ViewBob.lateralBob, ViewBob.bobSpeed = M.move, M.sprint, speed or 0
		ViewBob.camOffset = CFrame.new(camX, camY, 0)
			* CFrame.Angles(math.rad(punchPitch + camPitch), 0, math.rad(punchRoll + camRoll))
		return
	end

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
	-- No punch term. The viewmodel is built from cam.CFrame downstream, so it
	-- has already inherited every punch degree from camOffset above.
end

return ViewBob