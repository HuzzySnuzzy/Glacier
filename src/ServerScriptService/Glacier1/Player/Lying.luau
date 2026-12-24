-- ModuleScript: Lying
-- Parent: Player
--
-- YOUR BODY GOING DOWN AND GETTING UP: prone, a dive, a last stand. How far
-- the engine tips the root over, and how high it stands off the floor.
--
-- TWO WAYS TO LIE DOWN. With no animation for it the engine tips the whole
-- body over and BodyPose bends the limbs. An animation made in the editor
-- lays the body down itself, by its root joint. Both at once and the body is
-- on its head -- so the root is tipped only by what the animation, as it is
-- blended this moment, has not done: all of it with none, none of it once
-- the animation is flat, the rest of the way in between.
--
-- Works on numbers and one joint, so it is tested outside Roblox
-- (tools/test_lying.lua).

local Lying = {}

Lying.PRONE = math.rad(-80)     -- the root's tilt face down, all of it the engine's
Lying.DOWNED = math.rad(55)     -- on its back, propped up

-- How far over the animation has the torso before it counts, and from where
-- it is lying down by itself.
local STARTS, WHOLE = math.rad(10), math.rad(55)
-- The torso's height off the floor: tipped by the engine, by an animation.
local TIPPED = { prone = 0.8, downed = 1.15 }
local ANIMATED = { prone = 0.55, downed = 1.0 }
local RATE = 10        -- going down and getting up, per second
local LIFT_RATE = 4    -- the height, slower: the crawl's own rise and fall shows
local LIFT_SLACK = 0.4 -- but never this far out (studs), or it sinks in the floor

-- The joint the torso hangs from the root by, or nil.
function Lying.Joint(puppet)
	local root = puppet.PrimaryPart
	if not root then return nil end
	for _, j in ipairs(root:GetChildren()) do
		if j:IsA("Motor6D") and j.Part1 and j.Part1.Name == "Torso" then return j end
	end
	return nil
end

-- How much of the lying down the animation does now (0..1), and where it has
-- the torso from the root.
function Lying.Share(joint)
	if not joint then return 0, nil end
	local back = joint.C1:Inverse()
	local now = joint.C0 * joint.Transform * back
	local rest = joint.C0 * back
	local over = math.acos(math.clamp(now.UpVector:Dot(rest.UpVector), -1, 1))
	return math.clamp((over - STARTS) / (WHOLE - STARTS), 0, 1), now
end

function Lying.New()
	return { pitch = 0, over = 0, lift = nil }
end

-- One frame. lying: prone, diving or down; downed: a last stand. stand: how
-- high the root is over the feet standing. Gives the root's tilt (radians),
-- and its height off the floor while lying (nil: the caller stands it).
function Lying.Step(s, dt, lying, downed, joint, scale, stand)
	local ease = 1 - math.exp(-RATE * dt)
	local want = lying and (downed and Lying.DOWNED or Lying.PRONE) or 0
	s.pitch = s.pitch + (want - s.pitch) * ease
	s.over = s.over + ((lying and 1 or 0) - s.over) * ease

	local share, torso = Lying.Share(joint)
	local pitch = s.pitch * (1 - share)
	if not lying then
		s.lift = nil
		return pitch, nil
	end

	local how = downed and "downed" or "prone"
	local rest = (TIPPED[how] + (ANIMATED[how] - TIPPED[how]) * share) * scale
	local below = torso and (CFrame.Angles(pitch, 0, 0) * torso.Position).Y or 0
	local lift = rest - below
	local was = s.lift or lift
	s.lift = math.clamp(was + (lift - was) * (1 - math.exp(-LIFT_RATE * dt)), lift - LIFT_SLACK * scale, lift + LIFT_SLACK * scale)
	return pitch, stand + (s.lift - stand) * s.over
end

return Lying
