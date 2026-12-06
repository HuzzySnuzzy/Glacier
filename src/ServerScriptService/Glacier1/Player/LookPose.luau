-- ModuleScript: LookPose
-- Parent: Player
--
-- WHERE A PLAYER IS LOOKING, shown on their body: the arms (and the weapon
-- in them) aim up and down with the view, and the head follows it. Used for
-- every puppet -- your own, seen in third person, and everyone else's, from
-- the pitch PuppetSync carries.
--
-- REPLACES a bend of the whole rig at the RootJoint. That tipped the torso
-- AND everything hanging off it, legs included, so a player looking down
-- leaned over like a plank -- and with no easing, every packet's pitch was a
-- jolt up or down. This turns only the shoulders and the neck, from their
-- REST C0 every frame (so nothing accumulates), eased toward the target.
--
-- The joints keep animating as before: C0 is where a joint sits, Transform
-- is what the animation adds on top, and only C0 is touched here. Arms aim
-- only while something is held -- empty hands swing as the walk has them.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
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

local rigs = setmetatable({}, { __mode = "k" })   -- [puppet] = { joints, arm, head }

local function rigOf(puppet)
	local rig = rigs[puppet]
	if rig and #rig.joints > 0 then return rig end

	rig = { joints = {}, arm = 0, head = 0 }
	for _, joint in ipairs(puppet:GetDescendants()) do
		if joint:IsA("Motor6D") and joint.Part1 and joint.Name ~= "WeaponGrip" then
			local name = joint.Part1.Name
			local kind = (name == "Head" and "head") or (ARM_PARTS[name] and "arm") or nil
			if kind then
				table.insert(rig.joints, { joint = joint, rest = joint.C0, kind = kind })
			end
		end
	end
	rigs[puppet] = rig
	return rig
end

-- pitchDeg: the view's pitch, up positive. holding: whether the arms aim.
-- dt: seconds since the last call, for the easing; nil snaps.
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

	for _, entry in ipairs(rig.joints) do
		local joint = entry.joint
		if joint.Parent then
			local angle = entry.kind == "arm" and rig.arm or rig.head
			-- Turned about the TORSO's own side-to-side axis, through the
			-- joint: forward tips up when the view does.
			joint.C0 = CFrame.new(entry.rest.Position) * CFrame.Angles(angle, 0, 0) * entry.rest.Rotation
		end
	end
end

return LookPose
