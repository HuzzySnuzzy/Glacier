-- ModuleScript: LookPose
-- Parent: Player
--
-- WHERE A PLAYER IS LOOKING, shown on their body: the arms (and the weapon
-- in them) aim up and down with the view, and the head follows it. Used for
-- every puppet -- your own, seen in third person, and everyone else's, from
-- the pitch PuppetSync carries.
--
-- LAYERED ON THE ANIMATION, NOT ON THE RIG. Each joint's Transform -- the
-- part an animation drives -- gets the aim added right after the Animator has
-- written it (PreSimulation), the standard way to put a procedural turn on
-- top of whatever is playing. The first version turned the joints' C0
-- instead, and Roblox re-placed the whole body around the changed joints: a
-- player looking up leaned back from the hips, legs and all. The one before
-- that bent the RootJoint and tipped the whole rig on purpose. Transform is
-- what animations already move limbs with, and they have never dragged the
-- body along.
--
-- Arms aim only while something is held -- empty hands swing as the walk
-- has them. The head always follows, at a share of the pitch.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Config = require(ReplicatedStorage:WaitForChild("Config"))

local LookPose = {}

-- The joints that aim, found by the part they move. R6 names, and R15's
-- upper arms for a rig that has them.
local ARM_PARTS = {
	["Right Arm"] = true, ["Left Arm"] = true,
	RightUpperArm = true, LeftUpperArm = true,
}

local HEAD_SHARE = 0.7      -- of the view's pitch, so the head nods rather than snaps
local MAX_PITCH = 80        -- degrees, either way
local RATE = 18             -- easing, per second
local STALE = 1             -- seconds without an Apply before a rig is left alone

local rigs = setmetatable({}, { __mode = "k" })   -- [puppet] = rig

local function rigOf(puppet)
	local rig = rigs[puppet]
	if rig and #rig.joints > 0 then return rig end

	rig = { joints = {}, arm = 0, head = 0, at = 0 }
	for _, joint in ipairs(puppet:GetDescendants()) do
		if joint:IsA("Motor6D") and joint.Part1 and joint.Name ~= "WeaponGrip" then
			local name = joint.Part1.Name
			local kind = (name == "Head" and "head") or (ARM_PARTS[name] and "arm") or nil
			if kind then
				-- Only C0's rotation is needed: it is what turns "about the
				-- torso's side-to-side axis" into the joint's own frame.
				table.insert(rig.joints, { joint = joint, kind = kind, rot = joint.C0.Rotation })
			end
		end
	end
	rigs[puppet] = rig
	return rig
end

-- pitchDeg: the view's pitch, up positive. holding: whether the arms aim.
-- dt: seconds since the last call, for the easing; nil snaps. Called from the
-- render loops; the joints are written in PreSimulation, below.
function LookPose.Apply(puppet, pitchDeg, holding, dt)
	if not puppet then return end
	local rig = rigOf(puppet)
	if #rig.joints == 0 then return end

	local pitch = 0
	if Config.cl_lookPose ~= false then
		pitch = math.rad(math.clamp(tonumber(pitchDeg) or 0, -MAX_PITCH, MAX_PITCH))
	end
	local ease = dt and (1 - math.exp(-RATE * dt)) or 1
	rig.arm += ((holding and pitch or 0) - rig.arm) * ease
	rig.head += (pitch * HEAD_SHARE - rig.head) * ease
	rig.at = os.clock()
end

-- After the Animator, before physics: the aim goes on top of this frame's
-- animated Transform. A joint no animation is driving keeps whatever was
-- last written to it, so what WE wrote is remembered and recognised, or the
-- turn would be added to itself every frame and spin the limb round.
RunService.PreSimulation:Connect(function()
	local now = os.clock()
	for puppet, rig in pairs(rigs) do
		if puppet.Parent and now - rig.at < STALE then
			for _, entry in ipairs(rig.joints) do
				local joint = entry.joint
				if joint.Parent then
					local current = joint.Transform
					if entry.written and current == entry.written then
						current = entry.base   -- untouched since our write: the animation's own value
					end
					local angle = entry.kind == "arm" and rig.arm or rig.head
					local turn = entry.rot:Inverse() * CFrame.Angles(angle, 0, 0) * entry.rot
					entry.base = current
					entry.written = turn * current
					joint.Transform = entry.written
				end
			end
		end
	end
end)

return LookPose
