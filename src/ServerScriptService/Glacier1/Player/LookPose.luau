-- ModuleScript: LookPose
-- Parent: Player
--
-- WHERE A PLAYER IS LOOKING, shown on their body: the arms (and the weapon
-- in them) aim up and down with the view, and the head follows it. Used for
-- every puppet -- your own, seen in third person, and everyone else's, from
-- the pitch PuppetSync carries.
--
-- LAYERED ON THE ANIMATION: each joint's Transform -- the part an animation
-- drives -- gets the aim turned on top of what the Animator set, written
-- after the animations each frame (Stepped, below), where it holds until
-- the body is drawn. Poses held by BodyPose go on first, the aim on top.

-- Arms aim only while something is held -- empty hands swing as the walk
-- has them. The head always follows, at a share of the pitch.
--
-- AND THE WEAPON'S BODY OFFSETS (its module's bodyOffset, bodyOffsetRight,
-- bodyOffsetLeft, which the server puts on the held model as BodyOffsetRight
-- and BodyOffsetLeft): each arm -- and so the weapon in the right hand --
-- moved in the torso's space, for a weapon whose first-person animations
-- hold it where a body's arms should not be. Written into the shoulder's C0
-- (here, on this client only), not its Transform: the Animator never touches
-- C0, so the move holds through every frame of every animation whenever the
-- body is drawn -- a Transform write shows only if the body is re-solved
-- before the frame, which a body standing still is not.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Config = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("Config"))
local R15Skin = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("R15Skin"))

local LookPose = {}

-- WRITTEN AFTER THE ANIMATIONS. The Animator sets every joint's Transform
-- each frame, after the render step -- so a turn written there was gone
-- before the body was drawn, and the aim never showed. Here, once a frame
-- on Stepped (after the animations have been stepped), every joint someone
-- has asked about is written: first a pose HELD on it (BodyPose's prone,
-- downed and acts: LookPose.Hold), then the aim's turn (Apply) on top.
-- What was written is remembered, so a joint no animation drives is not
-- turned again on top of its own last turn, and is put back when let go.
local holds = setmetatable({}, { __mode = "k" })   -- [joint] = { target, w, at }
local turns = setmetatable({}, { __mode = "k" })   -- [joint] = { turn, at }
local wrote = setmetatable({}, { __mode = "k" })   -- [joint] = { written, base }
local LET_GO = 0.25    -- seconds unasked before a joint is let go

-- A pose held on a joint this frame: its Transform taken `w` of the way to
-- `target` (BodyPose).
function LookPose.Hold(joint, target, w)
	local h = holds[joint]
	if h then
		h.target, h.w, h.at = target, w, os.clock()
	else
		holds[joint] = { target = target, w = w, at = os.clock() }
	end
end

local function writeJoint(joint, now)
	if not joint.Parent then
		holds[joint], turns[joint], wrote[joint] = nil, nil, nil
		return
	end
	local h, t = holds[joint], turns[joint]
	if h and now - h.at > LET_GO then holds[joint], h = nil, nil end
	if t and now - t.at > LET_GO then turns[joint], t = nil, nil end
	local last = wrote[joint]
	if not h and not t then
		-- Let go: back to what it was, if nothing has written it since.
		if last and joint.Transform == last.written then joint.Transform = last.base end
		wrote[joint] = nil
		return
	end
	local current = joint.Transform
	if last and current == last.written then current = last.base end
	local base = current
	if h then current = (h.w >= 0.999) and h.target or current:Lerp(h.target, h.w) end
	if t then current = t.turn * current end
	if last then
		last.written, last.base = current, base
	else
		wrote[joint] = { written = current, base = base }
	end
	joint.Transform = current
end

local done = {}

-- Called once every joint is written, each frame, with the seconds since the last:
-- what follows the finished pose (Player/R15Drive).
LookPose.After = nil

RunService.Stepped:Connect(function(_, dt)
	local now = os.clock()
	table.clear(done)
	for joint in pairs(holds) do
		done[joint] = true
		writeJoint(joint, now)
	end
	for joint in pairs(turns) do
		if not done[joint] then writeJoint(joint, now) end
	end
	for joint in pairs(wrote) do
		if not done[joint] and not turns[joint] then writeJoint(joint, now) end
	end
	if LookPose.After then LookPose.After(tonumber(dt) or 1 / 60) end
end)

-- The joints that aim, found by the part they move. R6 names, and R15's
-- upper arms for a rig that has them.
local ARM_PARTS = {
	["Right Arm"] = true, ["Left Arm"] = true,
	RightUpperArm = true, LeftUpperArm = true,
}

local HEAD_SHARE = 0.7      -- of the view's pitch, so the head nods rather than snaps
local MAX_PITCH = 80        -- degrees, either way
local RATE = 18             -- easing, per second

local rigs = setmetatable({}, { __mode = "k" })   -- [puppet] = rig
-- [joint] = its C0 as built, before any body offset: what the offset is
-- laid on, and what the aim turns about, however often the rig is rebuilt.
local baseC0 = setmetatable({}, { __mode = "k" })
-- [puppet] = true while it climbs (a ladder). Kept apart from the rig, which
-- is rebuilt whenever the body is dressed.
local climbing = setmetatable({}, { __mode = "k" })

-- Still this body's joints? Dressing a body, or anything else that rebuilds
-- its limbs, leaves the old joints detached -- and writing those does
-- nothing on screen.
local function stillAttached(rig, puppet)
	if #rig.joints == 0 then return false end
	for _, entry in ipairs(rig.joints) do
		local joint = entry.joint
		if not joint.Parent or not joint.Part1 or not joint:IsDescendantOf(puppet) then return false end
	end
	return true
end

local function rigOf(puppet)
	local rig = rigs[puppet]
	if rig and stillAttached(rig, puppet) then return rig end

	rig = { joints = {}, arm = 0, head = 0 }
	for _, joint in ipairs(puppet:GetDescendants()) do
		if joint:IsA("Motor6D") and joint.Part1 and joint.Name ~= "WeaponGrip" and not R15Skin.Inside(joint) then
			local name = joint.Part1.Name
			local kind = (name == "Head" and "head") or (ARM_PARTS[name] and "arm") or nil
			if kind then
				-- Only C0's rotation is needed: it is what turns "about the
				-- torso's side-to-side axis" into the joint's own frame.
				local side = string.find(name, "Left", 1, true) and "left" or "right"
				baseC0[joint] = baseC0[joint] or joint.C0
				table.insert(rig.joints, { joint = joint, kind = kind, side = side, rot = baseC0[joint].Rotation })
			end
		end
	end
	rigs[puppet] = rig
	return rig
end

-- pitchDeg: the view's pitch, up positive. holding: whether the arms aim.
-- dt: seconds since the last call, for the easing; nil snaps.
--
-- Works out the turns now, in the render step, and they are written after
-- the next animation step (Stepped, above): the Animator sets every
-- joint's Transform after the render step, so a turn written here was gone
-- before the body was drawn. The body offsets go in C0, which no animation
-- touches, so those are set here.
-- CLIMBING: both hands on the rungs. The arms neither aim nor take the held
-- weapon's body offsets (bodyOffset / Left / Right) -- those place them on a
-- weapon pose, and the climb plays none -- easing out as you get on and back
-- in as you get off. Visuals says so for our own body (State.onLadder) and
-- for every other body (its "Climb" state).
function LookPose.SetClimbing(puppet, on)
	if puppet then climbing[puppet] = on and true or nil end
end

function LookPose.Apply(puppet, pitchDeg, holding, dt)
	if not puppet then return end
	-- A body of any shape (an NPC kind's own: NPCRig): its animations are all its pose.
	if puppet:GetAttribute("FreeBody") == true then return end
	local rig = rigOf(puppet)
	rig.appliedAt = os.clock()   -- for bodyoffset_debug
	if #rig.joints == 0 then return end

	local pitch = 0
	if Config.cl_lookPose ~= false then
		pitch = math.rad(math.clamp(tonumber(pitchDeg) or 0, -MAX_PITCH, MAX_PITCH))
	end
	local ease = dt and (1 - math.exp(-RATE * dt)) or 1
	local onLadder = climbing[puppet] == true
	rig.arm += (((holding and not onLadder) and pitch or 0) - rig.arm) * ease
	rig.head += (pitch * HEAD_SHARE - rig.head) * ease
	-- How much of the body offsets is laid on: 1 normally, 0 climbing.
	rig.offsetShare = rig.offsetShare or 1
	rig.offsetShare += ((onLadder and 0 or 1) - rig.offsetShare) * ease
	local share = rig.offsetShare

	local held = puppet:FindFirstChild("Holding")
	local function offsetOf(attr)
		local o = held and held:GetAttribute(attr)
		if typeof(o) == "CFrame" and o ~= CFrame.identity then return o end
		return nil
	end
	local rightOffset, leftOffset = offsetOf("BodyOffsetRight"), offsetOf("BodyOffsetLeft")

	local now = os.clock()
	for _, entry in ipairs(rig.joints) do
		local joint = entry.joint
		if joint.Parent then
			-- THE HEAD'S turn, written after the animations (Stepped, above);
			-- none to write when there is nothing to turn. (The arms' aim is
			-- in their C0, below.)
			if entry.kind == "head" and math.abs(rig.head) > 1e-4 then
				local turn = entry.rot:Inverse() * CFrame.Angles(rig.head, 0, 0) * entry.rot
				local t = turns[joint]
				if t then t.turn, t.at = turn, now else turns[joint] = { turn = turn, at = now } end
			else
				turns[joint] = nil
			end
			-- The arm's body offset, in its C0: Part1 = Part0 * offset * C0 *
			-- (aim, animation) * C1^-1 -- in the torso's space. Back to the
			-- C0 it was built with when there is none.
			if entry.kind == "arm" then
				-- Not `side == "left" and leftOffset or rightOffset`: with no
				-- left offset that falls through to the right arm's.
				local offset
				if entry.side == "left" then offset = leftOffset else offset = rightOffset end
				local base = baseC0[joint] or joint.C0
				local want = base
				if offset and share >= 0.999 then
					want = offset * base
				elseif offset and share > 0.001 then
					want = base:Lerp(offset * base, share)
				end
				-- THE AIM, turned about the SHOULDER itself (where the joint
				-- was built), the offset swung round with it: turned about the
				-- joint's own origin -- moved by the offset, out in front of the
				-- body -- the arms swung away from the shoulders looking down.
				if math.abs(rig.arm) > 1e-4 then
					local shoulder = base.Position
					want = CFrame.new(shoulder) * CFrame.Angles(rig.arm, 0, 0) * CFrame.new(-shoulder) * want
				end
				if joint.C0 ~= want then joint.C0 = want end
			end
		end
	end
end

-- How far a body's head is turned up for where it looks, this frame, as written on
-- its joint (radians): what an R15 one's own animation goes under (Player/R15Drive).
function LookPose.Nod(puppet)
	local rig = puppet and rigs[puppet]
	for _, entry in ipairs(rig and rig.joints or {}) do
		if entry.kind == "head" and turns[entry.joint] then return rig.head end
	end
	return 0
end

-- bodyoffset_debug: what this client sees of your own body's arms and the
-- held weapon's body offsets, and what it has done with them.
Config.Command("bodyoffset_debug", {
	args = {},
	help = "your own body: the held weapon's body offsets, the arm joints found, and their C0 now",
	run = function(ctx)
		local lines = {}
		local function add(text) table.insert(lines, text) end
		local function fmt(cf)
			if typeof(cf) ~= "CFrame" then return tostring(cf) end
			local p = cf.Position
			return ("(%.2f, %.2f, %.2f)"):format(p.X, p.Y, p.Z)
		end
		local State = require(script.Parent:WaitForChild("State"))
		local puppet = State.playerPuppet
		if not puppet then
			add("no body of yours (State.playerPuppet)")
		else
			add("body: " .. puppet:GetFullName())
			local held = puppet:FindFirstChild("Holding")
			if not held then
				add("Holding: none under the body")
			else
				add(("Holding: %s   BodyOffsetRight %s   BodyOffsetLeft %s"):format(
					tostring(held:GetAttribute("WeaponClass")),
					fmt(held:GetAttribute("BodyOffsetRight")), fmt(held:GetAttribute("BodyOffsetLeft"))))
			end
			local rig = rigs[puppet]
			if not rig then
				add("LookPose has never been applied to it")
			else
				add(("last applied %.2f s ago, %d joints, climbing %s, offsets at %d%%"):format(
					os.clock() - (rig.appliedAt or 0), #rig.joints, tostring(climbing[puppet] == true),
					math.floor((rig.offsetShare or 1) * 100 + 0.5)))
				for _, entry in ipairs(rig.joints) do
					local joint = entry.joint
					add(("  %s -> %s  (%s %s)  base C0 %s  C0 now %s%s"):format(
						joint.Name, joint.Part1 and joint.Part1.Name or "?", entry.kind, entry.side or "",
						fmt(baseC0[joint]), fmt(joint.C0), joint.Parent and "" or "  DETACHED"))
				end
			end
			local arm = puppet:FindFirstChild("Right Arm")
			if arm then
				local grips = 0
				for _, j in ipairs(arm:GetChildren()) do
					if j.Name == "WeaponGrip" then grips += 1 end
				end
				add(("WeaponGrip joints on the right arm: %d"):format(grips))
			end
		end
		local text = table.concat(lines, "\n")
		if ctx and type(ctx.reply) == "function" then ctx.reply(text) else print(text) end
		return true
	end,
})

-- A joint's C0 as the rig was built, before any body offset was laid on it
-- (nil when nothing has offset it): what a ragdoll joins the limb at, so a
-- weapon's bodyOffset does not leave a dead body's arms coming out of its
-- chest.
function LookPose.BaseC0(joint)
	return baseC0[joint]
end

return LookPose
