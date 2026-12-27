-- ModuleScript: R15Drive
-- Parent: Player
--
-- THE R15 BODIES YOU SEE, POSED (roblox_r15 1, docs/R15.md). The server puts an R15
-- body over each R6 one (Glacier1/Skins); here, every frame, once the R6 body's own
-- pose is finished -- its animations, how it lies, where it aims (LookPose.After) --
-- the R15 one is laid over it (GlacierModules/R15Skin, which has the sums).
--
-- A STEP LOOKS LIKE ONE: an R6 leg swings through straight, so an R15 foot is picked up
-- as its leg comes forward, the faster the higher.
--
-- THE PLAYER'S OWN ANIMATIONS (roblox_avataranims 1): standing, walking, running, a
-- jump, a fall, a ladder, swimming -- as their avatar does it anywhere on Roblox. With
-- something in their hands, or their hands busy, only the legs: the rest is the
-- engine's, or a gun would point wherever an idle has the arm. What Roblox has no
-- animation for (crouched, lying, downed, sitting) is the engine's as well.
--
-- Those off the screen are left as they are, and far ones done less often (BodyDetail).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local CollectionService = game:GetService("CollectionService")

local Modules    = ReplicatedStorage:WaitForChild("GlacierModules")
local Config     = require(Modules:WaitForChild("Config"))
local R15Skin    = require(Modules:WaitForChild("R15Skin"))
local BodyDetail = require(Modules:WaitForChild("BodyDetail"))
local GameClock  = require(Modules:WaitForChild("GameClock"))
local InView     = require(script.Parent:WaitForChild("InView"))
local LookPose   = require(script.Parent:WaitForChild("LookPose"))
local BodyPose   = require(script.Parent:WaitForChild("BodyPose"))

local R15Drive = {}

local bodies = {}            -- [skin] = its record
local EASE = 9               -- how quickly one way of moving gives over to another, per second
local LIFT_MOST = 0.6        -- studs a foot is picked up at most
local LIFT_PER = 0.075       -- ...for each radian a second its leg comes forward
local STEPS = { Walk = true, Sprint = true, CrouchWalk = true }

local function toward(from, to, dt, rate)
	local out = from + (to - from) * (1 - math.exp(-(rate or EASE) * dt))
	return math.abs(out - to) < 0.004 and to or out
end

--=====================================================================
-- THE AVATAR'S OWN
--=====================================================================

-- What it does, from what the engine has the body doing (BodyPose.StateOf): the one
-- animation, or "Go" (walk and run, by speed). nil: the engine's own pose.
local DOES = { Idle = "Idle", Walk = "Go", Sprint = "Go", Jump = "Jump", Fall = "Fall", Climb = "Climb", Swim = "Swim" }
local LOOPS = { Idle = true, Walk = true, Run = true, Fall = true, Climb = true, Swim = true, SwimIdle = true }

local function trackOf(rec, name)
	local t = rec.tracks[name]
	if t ~= nil then return t or nil end
	rec.tracks[name] = false
	local folder = rec.skin:FindFirstChild(R15Skin.ANIMS)
	local anim = folder and folder:FindFirstChild(name)
	local hum = rec.skin:FindFirstChildOfClass("Humanoid")
	if not (anim and hum) then return nil end
	local animator = hum:FindFirstChildOfClass("Animator")
	if not animator then
		animator = Instance.new("Animator")
		animator.Parent = hum
	end
	local ok, track = pcall(animator.LoadAnimation, animator, anim)
	if not (ok and track) then return nil end
	track.Priority = Enum.AnimationPriority.Core
	track.Looped = LOOPS[name] == true
	rec.tracks[name] = track
	return track
end

local function silence(rec, but)
	for name, t in pairs(rec.tracks) do
		if t and t.IsPlaying and not (but and but[name]) then t:Stop(0.15) end
	end
end

-- The tracks for `does`, playing; whether there is anything to show.
local function play(rec, does, scale)
	local want, rate = {}, 1
	if does == "Go" then
		local walk, run, pace = R15Skin.Cycle(rec.speed)
		local w, r = trackOf(rec, "Walk"), trackOf(rec, "Run")
		if not w then run = 1 elseif not r then run = 0 end
		walk = 1 - run
		if w and walk > 0 then want.Walk = walk end
		if r and run > 0 then want.Run = run end
		rate = math.max(pace, 0.2) * rec.way
		-- (Its speed is the world's: a slowed game is slow already.)
	elseif does == "Swim" then
		local name = rec.speed > 1.5 and "Swim" or "SwimIdle"
		if not trackOf(rec, name) then name = "Swim" end
		if trackOf(rec, name) then want[name] = 1 end
		rate = name == "Swim" and math.max(rec.speed / 10, 0.4) or scale
	elseif does == "Climb" then
		if trackOf(rec, "Climb") then want.Climb = 1 end
		rate = rec.rise / 5
	else
		if trackOf(rec, does) then want[does] = 1 end
		rate = scale
	end
	if next(want) == nil then return false end
	silence(rec, want)
	for name, weight in pairs(want) do
		local t = rec.tracks[name]
		if not t.IsPlaying and not (rec.was == does and not t.Looped) then t:Play(0.15, weight, rate) end
		if t.IsPlaying then
			t:AdjustWeight(math.max(weight, 0.001), 0.1)
			t:AdjustSpeed(rate)
		end
	end
	-- (A jump once over: its last moment, until it falls.)
	rec.was = does
	return true
end

--=====================================================================
-- ONE BODY, ONE FRAME
--=====================================================================

local function seenOne(rec)
	-- Hidden from you: your own in first person, one that lies there as a ragdoll.
	for _, part in ipairs(rec.show) do
		if part.LocalTransparencyModifier < 1 then return true end
	end
	return false
end

-- How it moves, by where its root was.
local function motion(rec, root, dt)
	local at = root.Position
	if rec.at and dt > 0 then
		local v = (at - rec.at) / dt
		if v.Magnitude < 250 then      -- (else put somewhere else)
			local here = root.CFrame:VectorToObjectSpace(v)
			local k = 1 - math.exp(-14 * dt)
			rec.vx = rec.vx + (here.X - rec.vx) * k
			rec.vz = rec.vz + (here.Z - rec.vz) * k
			rec.rise = rec.rise + (v.Y - rec.rise) * k
		end
	end
	rec.at = at
	rec.speed = math.sqrt(rec.vx * rec.vx + rec.vz * rec.vz)
end

local function step(rec, dt)
	local puppet, skin = rec.puppet, rec.skin
	local rig = rec.rig
	if not rig or not R15Skin.Sound(rig) then
		rig = R15Skin.Rig(puppet, skin)
		rec.rig = rig
		if not rig then return end
		rec.show = { rig.j15.UpperTorso.Part1, rig.j15.LeftLowerArm.Part1, rig.j15.LeftLowerLeg.Part1 }
	end
	local root = puppet.PrimaryPart
	if not root then return end
	local on, distance, looks = InView.Of(root.Position, 5)
	local due, since = BodyDetail.Due(rec.owed, dt, on, looks or distance)
	if not due then return end
	motion(rec, root, since)
	if not on or not seenOne(rec) then return end

	local state = BodyPose.StateOf(puppet) or "Idle"
	local dead = puppet:GetAttribute("Dead") == true
	local holding = puppet:FindFirstChild("Holding") ~= nil
	local scale = GameClock.Scale()
	local ease = since * math.max(scale, 0.05)

	-- The avatar's own animation, as far as it goes.
	local does = not dead and Config.Values.roblox_avataranims == true and not rec.npc and DOES[state] or nil
	if does and not (puppet:GetAttribute("Crawling") or puppet:GetAttribute("PoseAct")) then
		local angle, way = R15Skin.Way(rec.vx, rec.vz)
		rec.way = does == "Go" and way or 1
		rec.turn = toward(rec.turn, does == "Go" and angle or 0, ease)
		if not play(rec, does, scale) then does = nil end
	else
		does = nil
	end
	if not does and rec.was then
		silence(rec)
		rec.was = nil
	end
	local whole = does ~= nil and not holding and not BodyPose.Busy(puppet)
	-- (A ladder is climbed with the hands, whatever hangs from them.)
	if does == "Climb" then whole = true end
	rec.legs = toward(rec.legs, does and 1 or 0, ease)
	rec.arms = toward(rec.arms, whole and 1 or 0, ease)
	rec.grip = toward(rec.grip, holding and 1 or 0, ease)

	-- A leg coming forward is picked up. (Going backward, one coming back.)
	local lift = rec.lift
	for _, side in ipairs({ "Left", "Right" }) do
		local j = rig.j6[side .. " Leg"]
		local ahead = -(j.C0 * j.Transform * j.C1:Inverse()).UpVector.Z      -- (how far ahead its foot is)
		local want = 0
		if STEPS[state] and not dead and rec.speed > 1 and rec.legs < 1 and since > 0 then
			local swing = (ahead - (rec.ahead[side] or ahead)) / since
			if rec.vz > 1 then swing = -swing end
			want = math.max(0, math.min(LIFT_MOST, swing * LIFT_PER * (state == "CrouchWalk" and 0.5 or 1)))
		end
		rec.ahead[side] = ahead
		lift[side] = toward(lift[side], want, since, 16)
	end

	local opts, own = rec.opts, rec.own
	own.legs, own.waist, own.arms = rec.legs, rec.arms, rec.arms
	opts.grip, opts.turn = rec.grip, rec.turn
	opts.own = (rec.legs > 0 or rec.arms > 0) and own or nil
	R15Skin.Pose(rig, opts)
end

--=====================================================================
-- ALL OF THEM
--=====================================================================

local function add(skin)
	if bodies[skin] or not skin:IsDescendantOf(workspace) then return end
	local puppet = skin.Parent
	if not (puppet and puppet:IsA("Model")) then return end
	local body = puppet.Parent
	bodies[skin] = {
		skin = skin, puppet = puppet, npc = not (body and string.match(body.Name, "^%-?%d+RawBody$")),
		owed = {}, tracks = {}, lift = { Left = 0, Right = 0 }, ahead = {}, own = {}, opts = {}, show = {},
		vx = 0, vz = 0, rise = 0, speed = 0, way = 1, turn = 0, legs = 0, arms = 0, grip = 0,
	}
	bodies[skin].opts.lift = bodies[skin].lift
end

local warned = false
local function every(dt)
	if next(bodies) == nil then return end
	InView.Look()
	for skin, rec in pairs(bodies) do
		if not (skin.Parent and rec.puppet.Parent) then
			bodies[skin] = nil
		else
			local ok, err = pcall(step, rec, dt)
			if not ok and not warned then
				warned = true
				warn("[R15] posing a body: " .. tostring(err))
			end
		end
	end
end

function R15Drive.Start()
	CollectionService:GetInstanceAddedSignal(R15Skin.TAG):Connect(add)
	CollectionService:GetInstanceRemovedSignal(R15Skin.TAG):Connect(function(skin) bodies[skin] = nil end)
	for _, skin in ipairs(CollectionService:GetTagged(R15Skin.TAG)) do add(skin) end
	LookPose.After = every
end

return R15Drive
