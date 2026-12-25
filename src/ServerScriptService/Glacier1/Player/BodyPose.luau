-- ModuleScript: BodyPose
-- Parent: Player
--
-- LYING DOWN, until there are animations for it: the limbs of a body that
-- is PRONE (face down, arms out ahead with the gun, legs straight back;
-- crawling, the arms and legs working in turn) or DOWNED (on its back,
-- propped up, legs out in front; shuffling, the legs pushing) -- bent here,
-- joint by joint, over whatever the Animator is playing.
--
-- AnimDefs.PUPPET's Prone, ProneMove, Downed and DownedMove: give one an id
-- and that animation plays instead -- this leaves that state alone.
--
-- Every body: your own (Visuals) and everyone else's (the remote loop),
-- from the state each sends (Visuals.ApplyRemoteState). The body's root is
-- tipped over by Visuals (face down for prone, back for downed); this does
-- the limbs, in the torso's own space, the way LookPose aims the arms --
-- and runs before it, so the aim is laid on top.
--
-- ACTS, the same way: a short piece of business asked of a body by its
-- attributes, bent over whatever it plays, the torso leaning with it --
--   PoseAct "Tear"   clawing at a barricade's boards, arms by turns (Zombies);
--                    PoseActBeat (a time, below) starts a PULL -- both
--                    hands in, then the board yanked back -- and
--                    PoseActSwipe a SWIPE through the gap.
--   PoseAct "Rise"   clawing up out of the ground (NPCServer's Rise),
--                    over PoseActLength seconds.
--   PoseAct "Climb"  over a sill (NPCServer's Vault sets it): leaning over,
--                    hands on it, a knee up, legs over, dropping down the
--                    far side, over PoseActLength seconds from
--                    PoseActStart; as big a climb as PoseActHeight (studs).
--   PoseAct "Card"   a card burning in the left hand, over PoseActLength
--                    (CardServer; Player/CardHand draws the card).
-- Times are the shared game time (GameClock.Shared()), so every screen sees
-- the same moment, and slow motion and a pause slow and hold it.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GameClock = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("GameClock"))
local AnimDefs = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("AnimDefs"))
local LookPose = require(script.Parent.LookPose)

local BodyPose = {}

local LIMBS = {
	["Right Arm"] = "armR", ["Left Arm"] = "armL",
	["Right Leg"] = "legR", ["Left Leg"] = "legL",
	Head = "head",
}

-- How far a full crawl cycle carries you, in studs.
local STRIDE = { ProneMove = 2.4, DownedMove = 1.6 }

-- Each pose: per limb, { pitch, roll } in radians, in the torso's space.
-- Pitch swings a limb forward (an arm up past the head at ~pi); for the
-- head, looks up. Roll spreads a limb out to its side (the right one to
-- the right). `s` is the crawl's swing, -1..1; `holding` a gun in hand.
local POSES = {
	Prone = function(_s, _holding)
		return {
			armR = { 2.75, 0.14 }, armL = { 2.75, -0.14 },
			legR = { 0, 0.08 }, legL = { 0, -0.08 },
			head = { 1.15, 0 },
		}
	end,
	ProneMove = function(s, _holding)
		return {
			armR = { 2.7 + 0.32 * s, 0.16 }, armL = { 2.7 - 0.32 * s, -0.16 },
			-- A knee drawn up to the side, the other leg pushing.
			legR = { -0.1 * s, 0.08 + 0.22 * math.max(-s, 0) },
			legL = { 0.1 * s, -(0.08 + 0.22 * math.max(s, 0)) },
			head = { 1.15, 0 },
		}
	end,
	Downed = function(_s, holding)
		return {
			-- The gun hand out in front (LookPose aims it); the other propping.
			armR = holding and { 0.6, 0.05 } or { -0.45, 0.3 },
			armL = { -0.5, -0.3 },
			legR = { 0.6, 0.07 }, legL = { 0.6, -0.07 },
			head = { -0.9, 0 },
		}
	end,
	DownedMove = function(s, holding)
		return {
			armR = holding and { 0.6, 0.05 } or { -0.45 - 0.2 * s, 0.3 },
			armL = { -0.5 + 0.22 * s, -0.3 },
			legR = { 0.6 + 0.18 * s, 0.07 }, legL = { 0.6 - 0.18 * s, -0.07 },
			head = { -0.9, 0 },
		}
	end,
}

local function smooth(x)
	x = math.clamp(x, 0, 1)
	return x * x * (3 - 2 * x)
end
local function mix(a, b, t) return a + (b - a) * t end

-- An act's pose: per limb { pitch, roll } as above, and `lean`, the torso
-- tipped forward (radians).
local ACTS = {}

-- TEAR: `t` seconds into it, `beat` seconds since the last pull, `swipe`
-- since the last swipe (nil: none lately).
function ACTS.Tear(t, beat, swipe)
	local s = math.sin(t * 5.5)
	local armR, armL = { 1.75 + 0.4 * s, -0.12 }, { 1.75 - 0.4 * s, 0.12 }
	local lean = 0.22 + 0.05 * math.sin(t * 2.3)
	local head = { -0.15, 0 }
	-- The pull: reach in with both hands, then yank the board back.
	if beat and beat < 0.9 then
		local k, p, r, l
		if beat < 0.3 then
			k, p, r, l = smooth(beat / 0.3), 2.1, 0.25, 0.45
		elseif beat < 0.55 then
			local y = smooth((beat - 0.3) / 0.25)
			k, p, r, l = 1, mix(2.1, 0.7, y), mix(0.25, -0.35, y), mix(0.45, -0.1, y)
		else
			k, p, r, l = 1 - smooth((beat - 0.55) / 0.35), 0.7, -0.35, -0.1
		end
		armR = { mix(armR[1], p, k), mix(armR[2], -r, k) }
		armL = { mix(armL[1], p, k), mix(armL[2], r, k) }
		lean = mix(lean, l, k)
	end
	-- The swipe: the right arm up high, then down and across.
	if swipe and swipe < 0.6 then
		local k, p, r
		if swipe < 0.15 then
			k, p, r = smooth(swipe / 0.15), 2.6, 0.1
		elseif swipe < 0.35 then
			local y = smooth((swipe - 0.15) / 0.2)
			k, p, r = 1, mix(2.6, 0.9, y), mix(0.1, -0.5, y)
		else
			k, p, r = 1 - smooth((swipe - 0.35) / 0.25), 0.9, -0.5
		end
		armR = { mix(armR[1], p, k), mix(armR[2], r, k) }
		lean = lean + 0.15 * k
	end
	return { armR = armR, armL = armL, legR = { 0.15, 0.04 }, legL = { -0.1, -0.04 }, head = head, lean = lean }
end

-- CLIMB: `u` 0..1 through it, `h` studs up to the sill.
local CLIMB_KEYS = {
	-- u, lean, arms (pitch, inward roll), right leg, left leg, head
	{ 0.00, 0.20, 1.40, 0.10, 0.00, 0.00, -0.10 },
	{ 0.25, 0.80, 0.90, 0.15, 1.40, -0.20, 0.30 },
	{ 0.55, 1.10, 0.20, 0.05, 1.20, 1.30, 0.50 },
	{ 0.80, 0.60, 1.30, -0.10, 0.50, 0.90, 0.20 },
	{ 1.00, 0.15, 0.40, 0.00, 0.00, 0.00, 0.00 },
}
function ACTS.Climb(u, h)
	u = math.clamp(u, 0, 1)
	local a, b = CLIMB_KEYS[1], CLIMB_KEYS[#CLIMB_KEYS]
	for i = 1, #CLIMB_KEYS - 1 do
		if u >= CLIMB_KEYS[i][1] and u <= CLIMB_KEYS[i + 1][1] then
			a, b = CLIMB_KEYS[i], CLIMB_KEYS[i + 1]
			break
		end
	end
	local t = smooth((u - a[1]) / math.max(b[1] - a[1], 1e-3))
	local v = {}
	for i = 2, 7 do v[i] = mix(a[i], b[i], t) end
	-- A low sill is a step over; a high one, a scramble.
	local k = math.clamp((tonumber(h) or 0) / 3, 0.35, 1)
	return {
		armR = { v[3], -v[4] }, armL = { v[3], v[4] },
		legR = { v[5] * k, 0.05 }, legL = { v[6] * k, -0.05 },
		head = { v[7], 0 },
		lean = v[2] * k,
	}
end

-- RISE: `u` 0..1 out of the ground -- both arms up clawing at the air and
-- the earth by turns, the body pulled up after them, then stepping clear.
function ACTS.Rise(u)
	u = math.clamp(u, 0, 1)
	local t = u * 9
	local claw = math.sin(t * 2.2)
	local out = smooth((u - 0.7) / 0.3)          -- the last part: clear of it
	local reach = 2.7 - 1.5 * out
	return {
		armR = { reach + 0.35 * claw, -0.15 }, armL = { reach - 0.35 * claw, 0.15 },
		legR = { mix(0.5, 0, out), 0.05 }, legL = { mix(-0.2, 0, out), -0.05 },
		head = { mix(0.45, 0, out), 0 },
		lean = mix(-0.15, 0.1, out),
	}
end

-- SWIPE: `u` 0..1 through a knife swing (MeleeServer) -- the right arm up
-- and out, then driven down and across, and back. Nothing else is touched:
-- the legs keep running.
function ACTS.Swipe(u)
	if u >= 1 or u < 0 then return nil end
	local up = smooth(math.min(u / 0.3, 1))
	local across = smooth(math.clamp((u - 0.3) / 0.3, 0, 1))
	local back = smooth(math.clamp((u - 0.65) / 0.35, 0, 1))
	local pitch = mix(mix(0.3, 2.3, up), 1.3, across)
	local roll = mix(mix(0, 0.35, up), -0.45, across)
	return {
		armR = { mix(pitch, 0.3, back), mix(roll, 0, back) },
		lean = 0.12 * across * (1 - back),
	}
end

-- STAB: `u` 0..1 through a lunge's blow -- the arm drawn back low, then
-- driven straight out ahead, the body leaning into it, and back.
function ACTS.Stab(u)
	if u >= 1 or u < 0 then return nil end
	local draw = smooth(math.min(u / 0.3, 1))
	local thrust = smooth(math.clamp((u - 0.3) / 0.15, 0, 1))
	local back = smooth(math.clamp((u - 0.6) / 0.4, 0, 1))
	local pitch = mix(mix(0.3, 0.9, draw), 1.6, thrust)
	local roll = mix(0, -0.2, thrust)
	return {
		armR = { mix(pitch, 0.3, back), mix(roll, 0, back) },
		lean = mix(0, 0.25, thrust) * (1 - back),
	}
end

-- THROW: `u` 0..1 through an overhand throw (an NPC's grenade: NPCTactics)
-- -- the right arm drawn back up behind the head, the body leaning back,
-- then whipped over and forward into the release, and back.
function ACTS.Throw(u)
	if u >= 1 or u < 0 then return nil end
	local draw = smooth(math.min(u / 0.4, 1))
	local whip = smooth(math.clamp((u - 0.4) / 0.2, 0, 1))
	local back = smooth(math.clamp((u - 0.7) / 0.3, 0, 1))
	local pitch = mix(mix(0.3, 2.9, draw), 1.2, whip)
	local roll = mix(mix(0, 0.3, draw), -0.15, whip)
	return {
		armR = { mix(pitch, 0.3, back), mix(roll, 0, back) },
		lean = mix(-0.1 * draw, 0.22, whip) * (1 - back),
	}
end

-- CARD: `u` 0..1 through burning one (CardServer) -- the left arm brought up
-- in front, held there, a glance at it, and down.
function ACTS.Card(u)
	if u >= 1 or u < 0 then return nil end
	local k = smooth(math.min(u / 0.15, 1)) * (1 - smooth((u - 0.86) / 0.14))
	return { armL = { mix(0.3, 1.35, k), mix(0, 0.3, k) }, head = { -0.12 * k, 0 } }
end

-- The act a body is in now, posed for this moment, or nil.
local function actPose(puppet)
	local act = puppet:GetAttribute("PoseAct")
	if type(act) ~= "string" or not ACTS[act] then return nil end
	-- (A crawler has its own pose: lying down.)
	if puppet:GetAttribute("Crawling") == true then return nil end
	local now = GameClock.Shared()
	local start = tonumber(puppet:GetAttribute("PoseActStart")) or now
	if act == "Climb" or act == "Rise" or act == "Stab" or act == "Swipe" or act == "Throw" or act == "Card" then
		local length = math.max(tonumber(puppet:GetAttribute("PoseActLength")) or 1.5, 0.1)
		return ACTS[act]((now - start) / length, puppet:GetAttribute("PoseActHeight"))
	end
	local beat = tonumber(puppet:GetAttribute("PoseActBeat"))
	local swipe = tonumber(puppet:GetAttribute("PoseActSwipe"))
	return ACTS.Tear(now - start, beat and (now - beat) or nil, swipe and (now - swipe) or nil)
end

-- WRITTEN AFTER THE ANIMATIONS, by LookPose: the Animator sets every
-- joint's Transform each frame, after the render step this runs in, so the
-- pose is held there (LookPose.Hold) and written on Stepped, the aim laid
-- on top. (A joint not held for a moment is let go.)
local function write(joint, target, w)
	LookPose.Hold(joint, target, w)
end

local stateOf = setmetatable({}, { __mode = "k" })   -- [puppet] = its locomotion state
local rigs = setmetatable({}, { __mode = "k" })      -- [puppet] = { joints, weight, phase, last }

-- Whether this state is one we pose: one of ours, with no animation set.
local function posed(state)
	if not (state and POSES[state]) then return false end
	local def = AnimDefs.PUPPET and AnimDefs.PUPPET[state]
	return not (def and type(def.id) == "string" and def.id ~= "")
end
BodyPose.Posed = posed

function BodyPose.SetState(puppet, state)
	if puppet and puppet:GetAttribute("FreeBody") ~= true then stateOf[puppet] = state end
end

-- The body's locomotion state as last told (Visuals), or nil.
function BodyPose.StateOf(puppet)
	return puppet and stateOf[puppet] or nil
end

local function rigOf(puppet)
	local rig = rigs[puppet]
	if rig then
		local ok = #rig.list > 0
		for _, e in ipairs(rig.list) do
			if not e.joint.Parent or not e.joint:IsDescendantOf(puppet) then ok = false break end
		end
		if ok then return rig end
	end
	rig = { list = {}, weight = rig and rig.weight or 0, phase = rig and rig.phase or 0,
		actWeight = rig and rig.actWeight or 0 }
	local torso = puppet:FindFirstChild("Torso")
	if torso then
		for _, joint in ipairs(torso:GetChildren()) do
			local limb = joint:IsA("Motor6D") and joint.Part1 and LIMBS[joint.Part1.Name]
			if limb then table.insert(rig.list, { joint = joint, limb = limb }) end
		end
		-- The root's joint to the torso: an act leans the body on it.
		local root = puppet.PrimaryPart
		if root then
			for _, joint in ipairs(root:GetChildren()) do
				if joint:IsA("Motor6D") and joint.Part1 == torso then rig.root = joint break end
			end
		end
	end
	rigs[puppet] = rig
	return rig
end

-- Each frame, before LookPose.Apply. holding: a weapon in hand. dt: seconds
-- since the last call (nil snaps).
-- An act's pose over whatever the body is doing, by `w` (0..1).
local function applyAct(rig, pose, w)
	for _, e in ipairs(rig.list) do
		local want = pose[e.limb]
		if want then
			local joint = e.joint
			local base = (LookPose.BaseC0 and LookPose.BaseC0(joint)) or joint.C0
			local rot = base.Rotation
			local target = rot:Inverse() * CFrame.Angles(want[1], 0, want[2]) * rot
			write(joint, target, w)
		end
	end
	-- The lean, at the root: tipped forward about the torso's own right.
	local root = rig.root
	if root and root.Parent and pose.lean then
		local rot = root.C0.Rotation
		local target = rot:Inverse() * CFrame.Angles(-pose.lean, 0, 0) * rot
		write(root, target, w)
	end
end

function BodyPose.Apply(puppet, holding, dt)
	if not puppet then return end
	-- A body of any shape (an NPC kind's own: NPCRig) has no R6 limbs to pose.
	if puppet:GetAttribute("FreeBody") == true then return end
	local state = stateOf[puppet]
	local active = posed(state)
	local actNow = actPose(puppet)
	local rig = rigs[puppet]
	if not active and not actNow and not (rig and (rig.weight > 0.001 or rig.actWeight > 0.001)) then return end
	rig = rigOf(puppet)
	if #rig.list == 0 then return end

	local step = dt or 1
	-- AN ACT (above) eases in and out over the rest.
	rig.actWeight += ((actNow and 1 or 0) - rig.actWeight) * math.clamp(step * 7, 0, 1)
	if actNow then rig.lastAct = actNow end
	if rig.actWeight <= 0.001 then
		rig.actWeight = 0
	elseif not active and rig.weight <= 0.001 then
		applyAct(rig, actNow or rig.lastAct, rig.actWeight)
		return
	end

	rig.weight += ((active and 1 or 0) - rig.weight) * math.clamp(step * 8, 0, 1)
	if rig.weight <= 0.001 then
		rig.weight = 0
		return
	end
	if active then rig.state = state end
	local pose = POSES[rig.state]
	if not pose then return end

	-- The crawl, timed by how fast the body actually goes.
	local root = puppet.PrimaryPart
	local at = root and root.Position
	if at and rig.last and dt and dt > 0 then
		local moved = Vector3.new(at.X - rig.last.X, 0, at.Z - rig.last.Z).Magnitude
		local speed = math.min(moved / dt, 20)
		rig.speed = (rig.speed or 0) + (speed - (rig.speed or 0)) * math.clamp(dt * 6, 0, 1)
		local stride = STRIDE[rig.state] or 2
		rig.phase = (rig.phase + dt * (rig.speed / stride) * math.pi * 2) % (math.pi * 2)
	end
	rig.last = at
	local limbs = pose(math.sin(rig.phase), holding == true)

	local w = rig.weight
	for _, e in ipairs(rig.list) do
		local joint = e.joint
		local want = limbs[e.limb]
		if want then
			-- The torso's own axes, in the joint's frame (as LookPose does it).
			local base = (LookPose.BaseC0 and LookPose.BaseC0(joint)) or joint.C0
			local rot = base.Rotation
			local target = rot:Inverse() * CFrame.Angles(want[1], 0, want[2]) * rot
			write(joint, target, w)
		end
	end
	if rig.actWeight > 0.001 then applyAct(rig, actNow or rig.lastAct, rig.actWeight) end
end

-- SOMETHING ELSE HAS THE LIMBS: a pose of ours (prone, downed, a crawl) or
-- an act (tearing a board, a vault). Player/HolsterDraw keeps off then.
function BodyPose.Busy(puppet)
	if not puppet then return false end
	return posed(stateOf[puppet]) or actPose(puppet) ~= nil
end

return BodyPose
