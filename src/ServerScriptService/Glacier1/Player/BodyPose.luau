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

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local AnimDefs = require(ReplicatedStorage:WaitForChild("AnimDefs"))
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
	if puppet then stateOf[puppet] = state end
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
	rig = { list = {}, weight = rig and rig.weight or 0, phase = rig and rig.phase or 0 }
	local torso = puppet:FindFirstChild("Torso")
	if torso then
		for _, joint in ipairs(torso:GetChildren()) do
			local limb = joint:IsA("Motor6D") and joint.Part1 and LIMBS[joint.Part1.Name]
			if limb then table.insert(rig.list, { joint = joint, limb = limb }) end
		end
	end
	rigs[puppet] = rig
	return rig
end

-- Each frame, before LookPose.Apply. holding: a weapon in hand. dt: seconds
-- since the last call (nil snaps).
function BodyPose.Apply(puppet, holding, dt)
	if not puppet then return end
	local state = stateOf[puppet]
	local active = posed(state)
	local rig = rigs[puppet]
	if not active and not (rig and rig.weight > 0.001) then return end
	rig = rigOf(puppet)
	if #rig.list == 0 then return end

	local step = dt or 1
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
			joint.Transform = (w >= 0.999) and target or joint.Transform:Lerp(target, w)
		end
	end
end

return BodyPose
