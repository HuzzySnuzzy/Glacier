--[[
	NPCRig: a body model of an NPC kind's own -- what it needs, and putting
	it right (docs/NPC.md, "A body of its own").

	Every body is drawn, animated, aimed, hit, cut up and ragdolled the same
	way, so a kind's own model is shaped like the players' R6 body: these
	seven parts, by these names, joined by these six Motor6Ds, with a
	Humanoid. What they look like is up to you -- any size, meshes, colours,
	clothes, anything welded on.

	OR ANY SHAPE (BodyShape = "Free" on the model: a dog, a spider, a
	monster): no set parts at all. Then it needs a HumanoidRootPart (its
	middle, facing its front), every other part hanging off that root --
	Motor6Ds for the parts that move (what its animations turn), welds for
	the rest -- and a Humanoid. Its animations are all its own: an
	`Animations` folder in it of Animation objects (published ids) or
	KeyframeSequences (the Animation Editor's saves), named for what they
	are: Idle, Walk, Run, Jump, Fall, Swim, Attack, Death, Hurt, and any
	others a behaviour plays (ai:Play("Roar")). Where it can be hit is said
	part by part (HitGroup: head, chest, leg, or none).

	The engine (NPCServer) finds a kind's model by its `rig` (a name in
	ServerStorage.NPCRigs, where a pack's NPCs/Rigs folder is installed).
	Glacier Dev Tools' NPCs tab checks a model with Check and puts it right
	with Fix ("Make a kind from a model").
]]

local NPCRig = {}

NPCRig.FOLDER = "NPCRigs"   -- ServerStorage.<this>: the models kinds are built from
NPCRig.PACK_FOLDER = "Rigs" -- <Pack>.NPCs.<this>: a pack's, installed into the above

NPCRig.ROOT = "HumanoidRootPart"
NPCRig.PARTS = { "HumanoidRootPart", "Torso", "Head", "Left Arm", "Right Arm", "Left Leg", "Right Leg" }

-- Each joint: its name, the part it lives in (and turns from), the part it
-- turns, and where it sits on the first -- worked out from that part's size,
-- as the stock body's are (a 2 x 2 x 1 torso: the neck 1 up, a shoulder 1
-- out and 0.5 up, a hip 1 out and 1 down).
local function rot(x, y, z, r00, r01, r02, r10, r11, r12, r20, r21, r22)
	return CFrame.new(x, y, z, r00, r01, r02, r10, r11, r12, r20, r21, r22)
end

NPCRig.JOINTS = {
	{ name = "RootJoint", part0 = "HumanoidRootPart", part1 = "Torso",
		at = function() return rot(0, 0, 0, -1, 0, 0, 0, 0, 1, 0, 1, 0) end },
	{ name = "Neck", part0 = "Torso", part1 = "Head",
		at = function(s) return rot(0, s.Y / 2, 0, -1, 0, 0, 0, 0, 1, 0, 1, 0) end },
	{ name = "Right Shoulder", part0 = "Torso", part1 = "Right Arm",
		at = function(s) return rot(s.X / 2, s.Y / 4, 0, 0, 0, 1, 0, 1, 0, -1, 0, 0) end },
	{ name = "Left Shoulder", part0 = "Torso", part1 = "Left Arm",
		at = function(s) return rot(-s.X / 2, s.Y / 4, 0, 0, 0, -1, 0, 1, 0, 1, 0, 0) end },
	{ name = "Right Hip", part0 = "Torso", part1 = "Right Leg",
		at = function(s) return rot(s.X / 2, -s.Y / 2, 0, 0, 0, 1, 0, 1, 0, -1, 0, 0) end },
	{ name = "Left Hip", part0 = "Torso", part1 = "Left Leg",
		at = function(s) return rot(-s.X / 2, -s.Y / 2, 0, 0, 0, -1, 0, 1, 0, 1, 0, 0) end },
}

local IS_LIMB = {}
for _, name in ipairs(NPCRig.PARTS) do IS_LIMB[name] = true end
NPCRig.IS_PART = IS_LIMB

local function part(model, name)
	local p = model:FindFirstChild(name)
	if p and p:IsA("BasePart") then return p end
	return nil
end

local function jointOf(model, j)
	local p0 = part(model, j.part0)
	if not p0 then return nil end
	local joint = p0:FindFirstChild(j.name)
	if joint and joint:IsA("Motor6D") then return joint end
	return nil
end

-- Parts that are not one of the seven and hang off nothing: welded on by Fix.
local function joined(p)
	for _, d in ipairs(p:GetJoints()) do
		if d:IsA("JointInstance") or d:IsA("WeldConstraint") or d:IsA("RigidConstraint") then return true end
	end
	return false
end

function NPCRig.Loose(model)
	local out = {}
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("BasePart") and not IS_LIMB[d.Name] and not d:FindFirstAncestorOfClass("Accessory")
			and not d:FindFirstAncestorOfClass("Tool") and not joined(d) then
			table.insert(out, d)
		end
	end
	return out
end

-- What is wrong with it, as a list of { text, fixable } -- empty: it is
-- ready. Plain words, for Dev Tools to show.
function NPCRig.Check(model)
	if NPCRig.IsFree(model) then return NPCRig.CheckFree(model) end
	local out = {}
	local function say(text, fixable) table.insert(out, { text = text, fixable = fixable == true }) end
	if typeof(model) ~= "Instance" or not model:IsA("Model") then
		say("Not a Model: select the character model itself.", false)
		return out
	end
	if model:FindFirstChild("UpperTorso") or model:FindFirstChild("LowerTorso") then
		say("This is an R15 body (it has an UpperTorso). Bodies are R6-shaped: one Torso, two arms, two legs, a head.", false)
	end
	for _, name in ipairs(NPCRig.PARTS) do
		if not part(model, name) then
			if name == NPCRig.ROOT and part(model, "Torso") then
				say("No HumanoidRootPart: one is made, invisible, where the Torso is.", true)
			else
				say(("No part named \"%s\": pick one and press Name it."):format(name), false)
			end
		end
	end
	if not model:FindFirstChildOfClass("Humanoid") then say("No Humanoid: one is put in.", true) end
	for _, j in ipairs(NPCRig.JOINTS) do
		if part(model, j.part0) and part(model, j.part1) then
			local joint = jointOf(model, j)
			if not joint then
				say(("No %s joint: one is made where the parts are now."):format(j.name), true)
			elseif joint.Part0 ~= part(model, j.part0) or joint.Part1 ~= part(model, j.part1) then
				say(("The %s joint joins the wrong parts: it is made again."):format(j.name), true)
			end
		end
	end
	local arm = part(model, "Right Arm")
	if arm and not arm:FindFirstChild("RightGripAttachment") then
		say("No RightGripAttachment in the Right Arm (where a gun is held): one is put at the hand.", true)
	end
	local loose = #NPCRig.Loose(model)
	if loose > 0 then
		say(("%d other part%s attached to nothing: each is welded to the body part nearest it."):format(loose, loose == 1 and " is" or "s are"), true)
	end
	return out
end

-- Whether Check found nothing that stops it working (fixable ones and
-- notes aside).
function NPCRig.Ready(model)
	for _, problem in ipairs(NPCRig.Check(model)) do
		if not problem.fixable and not problem.note then return false end
	end
	return true
end

-- The nearest of the seven to a point (for welding a loose part on).
local function nearestLimb(model, at)
	local best, bestD = nil, math.huge
	for _, name in ipairs(NPCRig.PARTS) do
		local p = part(model, name)
		if p and name ~= NPCRig.ROOT then
			local d = (p.Position - at).Magnitude
			if d < bestD then best, bestD = p, d end
		end
	end
	return best or part(model, NPCRig.ROOT)
end

-- Puts right everything Check calls fixable, keeping every part exactly
-- where it is now (the joints are fitted to the pose it stands in). Returns
-- what it did, as a list of plain lines.
function NPCRig.Fix(model)
	if NPCRig.IsFree(model) then return NPCRig.FixFree(model) end
	local did = {}
	local torso = part(model, "Torso")

	local hum = model:FindFirstChildOfClass("Humanoid")
	if not hum then
		hum = Instance.new("Humanoid")
		hum.Parent = model
		table.insert(did, "put in a Humanoid")
	end
	pcall(function() hum.RigType = Enum.HumanoidRigType.R6 end)
	hum.RequiresNeck = false

	local root = part(model, NPCRig.ROOT)
	if not root and torso then
		root = Instance.new("Part")
		root.Name = NPCRig.ROOT
		root.Size = Vector3.new(torso.Size.X, torso.Size.Y, math.max(torso.Size.Z, 1))
		root.CFrame = torso.CFrame
		root.Transparency = 1
		root.CanCollide = false
		root.Anchored = true
		root.Parent = model
		table.insert(did, "made a HumanoidRootPart where the Torso is")
	end
	if root then
		root.Transparency = 1
		model.PrimaryPart = root
	end

	for _, j in ipairs(NPCRig.JOINTS) do
		local p0, p1 = part(model, j.part0), part(model, j.part1)
		if p0 and p1 then
			local joint = jointOf(model, j)
			if not joint or joint.Part0 ~= p0 or joint.Part1 ~= p1 then
				if joint then joint:Destroy() end
				local c0 = j.at(p0.Size)
				joint = Instance.new("Motor6D")
				joint.Name = j.name
				joint.Part0 = p0
				joint.Part1 = p1
				joint.C0 = c0
				joint.C1 = p1.CFrame:Inverse() * p0.CFrame * c0
				joint.Parent = p0
				table.insert(did, "made the " .. j.name .. " joint")
			end
		end
	end

	local arm = part(model, "Right Arm")
	if arm and not arm:FindFirstChild("RightGripAttachment") then
		local grip = Instance.new("Attachment")
		grip.Name = "RightGripAttachment"
		grip.CFrame = CFrame.new(0, -arm.Size.Y / 2, 0) * CFrame.Angles(-math.pi / 2, 0, 0)
		grip.Parent = arm
		table.insert(did, "put a RightGripAttachment at the hand")
	end

	local loose = NPCRig.Loose(model)
	for _, p in ipairs(loose) do
		local to = nearestLimb(model, p.Position)
		if to then
			local weld = Instance.new("Weld")
			weld.Name = "RigWeld"
			weld.Part0 = to
			weld.Part1 = p
			weld.C0 = to.CFrame:Inverse() * p.CFrame
			weld.Parent = p
			p.CanCollide = false
			p.Massless = true
		end
	end
	if #loose > 0 then table.insert(did, ("welded %d loose part%s on"):format(#loose, #loose == 1 and "" or "s")) end

	-- As every body is: nothing collides, the root holds it up.
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("BasePart") then
			d.CanCollide = false
			d.Anchored = (d == root)
		end
	end
	local animate = model:FindFirstChild("Animate")
	if animate then animate:Destroy() table.insert(did, "took out its Animate script (the engine animates it)") end
	return did
end

-- How tall it stands (feet to the top of the head) and how wide its torso is:
-- what the engine sizes its hull by.
function NPCRig.Size(model)
	if NPCRig.IsFree(model) then
		-- Any shape: its box, the way its root faces. Turned about as it
		-- moves, so its hull is about its average width.
		local ok, ext = pcall(model.GetExtentsSize, model)
		if not ok or typeof(ext) ~= "Vector3" then return nil end
		return ext.Y, (ext.X + ext.Z) / 2 * 0.75
	end
	local top, bottom = -math.huge, math.huge
	for _, name in ipairs({ "Head", "Left Leg", "Right Leg", "Torso" }) do
		local p = part(model, name)
		if p then
			top = math.max(top, p.Position.Y + p.Size.Y / 2)
			bottom = math.min(bottom, p.Position.Y - p.Size.Y / 2)
		end
	end
	local torso = part(model, "Torso")
	if top == -math.huge then return nil end
	return top - bottom, torso and torso.Size.X or 2
end

--=====================================================================
-- ANY SHAPE (BodyShape = "Free")
--=====================================================================

NPCRig.SHAPE_ATTR = "BodyShape"
NPCRig.FREE = "Free"
NPCRig.ANIMS = "Animations"      -- the folder of its animations, in it
NPCRig.HIT_ATTR = "HitGroup"     -- on a part: "head", "chest", "leg", "none"
-- What each says: how hard a hit there counts (Health's hit groups), and
-- the stock part a weapon's limb-by-limb damage reads it as.
NPCRig.HIT_GROUPS = {
	head = { label = "Head", part = "Head" },
	chest = { label = "Body", part = "Torso" },
	leg = { label = "Limb", part = "Left Leg" },
	none = { label = "Not hit" },
}
-- The animations the engine plays by itself, and what each is for. Any
-- other name is one a behaviour plays (ai:Play).
NPCRig.STATES = {
	{ name = "Idle", help = "standing about (looped)" },
	{ name = "Walk", help = "walking (looped); Run too, if it has no Run" },
	{ name = "Run", help = "chasing (looped)" },
	{ name = "Jump", help = "taking off" },
	{ name = "Fall", help = "in the air (looped)" },
	{ name = "Swim", help = "in deep water (looped); else Walk" },
	{ name = "Attack", help = "each blow it strikes" },
	{ name = "Hurt", help = "a flinch, when a behaviour plays it" },
	{ name = "Death", help = "dying; held on its last frame. None: it tips over" },
}
-- Played looped whatever the animation says.
NPCRig.LOOPED = { Idle = true, Walk = true, Run = true, Sprint = true, Fall = true, Swim = true,
	IdleConfused = true, Crouch = true, CrouchWalk = true, Prone = true, ProneMove = true, Climb = true }

function NPCRig.IsFree(model)
	return typeof(model) == "Instance" and model:GetAttribute(NPCRig.SHAPE_ATTR) == NPCRig.FREE
end

local function bodyParts(model)
	local out = {}
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("BasePart") and not d:FindFirstAncestorOfClass("Accessory") and not d:FindFirstAncestorOfClass("Tool") then
			table.insert(out, d)
		end
	end
	return out
end
NPCRig.Parts = bodyParts

-- The other end of a joint or constraint from `p`, or nil.
local function otherEnd(j, p)
	if j:IsA("JointInstance") or j:IsA("WeldConstraint") then
		if j.Part0 == p then return j.Part1 end
		if j.Part1 == p then return j.Part0 end
	elseif j:IsA("Constraint") then
		local a, b = j.Attachment0, j.Attachment1
		local pa, pb = a and a.Parent, b and b.Parent
		if pa == p then return pb end
		if pb == p then return pa end
	end
	return nil
end

-- Every part that hangs off the root, through any joint or weld.
function NPCRig.Attached(model)
	local root = part(model, NPCRig.ROOT)
	local seen = {}
	if not root then return seen end
	seen[root] = true
	local queue = { root }
	while #queue > 0 do
		local p = table.remove(queue)
		for _, j in ipairs(p:GetJoints()) do
			local o = otherEnd(j, p)
			if o and o:IsA("BasePart") and not seen[o] and o:IsDescendantOf(model) then
				seen[o] = true
				table.insert(queue, o)
			end
		end
	end
	return seen
end

local function motorsIn(model)
	local n = 0
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("Motor6D") or d:IsA("Bone") then n = n + 1 end
	end
	return n
end

-- Its animations: { [name] = Animation | KeyframeSequence }.
function NPCRig.AnimationsOf(model)
	local out = {}
	local folder = model:FindFirstChild(NPCRig.ANIMS)
	for _, a in ipairs(folder and folder:GetChildren() or {}) do
		if a:IsA("Animation") or a:IsA("KeyframeSequence") then out[a.Name] = a end
	end
	return out
end

function NPCRig.CheckFree(model)
	local out = {}
	local function say(text, fixable, note)
		table.insert(out, { text = text, fixable = fixable == true, note = note == true })
	end
	if typeof(model) ~= "Instance" or not model:IsA("Model") then
		say("Not a Model: select the model itself.", false)
		return out
	end
	local parts = bodyParts(model)
	if #parts == 0 then
		say("There are no parts in it.", false)
		return out
	end
	local root = part(model, NPCRig.ROOT)
	if not root then
		say("No HumanoidRootPart: one is made in its middle, facing the way the model does (Turn it, if that is not its front).", true)
	end
	if not model:FindFirstChildOfClass("Humanoid") then say("No Humanoid: one is put in (it plays the animations).", true) end
	if root then
		local attached = NPCRig.Attached(model)
		local loose = 0
		for _, p in ipairs(parts) do
			if not attached[p] then loose = loose + 1 end
		end
		if loose > 0 then
			say(("%d part%s hang%s off nothing: each is welded to the nearest part that does. Join the ones that should move first.")
				:format(loose, loose == 1 and "" or "s", loose == 1 and "s" or ""), true)
		end
	end
	if motorsIn(model) == 0 then
		say("No joints yet: nothing in it can move, so its animations have nothing to turn. Join the parts that move (Join).", false, true)
	end
	local anims = NPCRig.AnimationsOf(model)
	if not (anims.Idle or anims.Walk or anims.Run) then
		say("No Idle, Walk or Run animation: it slides about standing still. Make them in the Animation Editor, then Take its saves.", false, true)
	end
	return out
end

-- Where a moving part turns on the part it hangs from: its face nearest
-- that part (a leg at its top, a tail at its base, a head at its neck),
-- turned as it is.
local function pivotOf(child, parent)
	local cf, s = child.CFrame, child.Size / 2
	local faces = {
		Vector3.new(s.X, 0, 0), Vector3.new(-s.X, 0, 0),
		Vector3.new(0, s.Y, 0), Vector3.new(0, -s.Y, 0),
		Vector3.new(0, 0, s.Z), Vector3.new(0, 0, -s.Z),
	}
	local best, bestD = cf.Position, math.huge
	for _, f in ipairs(faces) do
		local at = cf:PointToWorldSpace(f)
		local d = (at - parent.Position).Magnitude
		if d < bestD then best, bestD = at, d end
	end
	return CFrame.new(best) * cf.Rotation
end

-- Whether `part` is `child` or hangs below it (joining child to it would
-- make a loop).
local function below(model, child, p)
	local at, guard = p, 0
	while at and guard < 200 do
		if at == child then return true end
		local up = nil
		for _, j in ipairs(at:GetJoints()) do
			if j:IsA("Motor6D") and j.Part1 == at and j.Part0 and j.Part0:IsDescendantOf(model) then up = j.Part0 break end
		end
		at, guard = up, guard + 1
	end
	return false
end

-- JOIN: `child` turns on `parent` from now on -- a Motor6D (named after the
-- child) at the child's face nearest the parent, fitted to where both are,
-- so nothing moves. A weld Fix put on it goes. Returns the joint, or nil
-- and why.
function NPCRig.Join(model, child, parent)
	if not (child and parent and child:IsA("BasePart") and parent:IsA("BasePart")) then return nil, "pick two parts" end
	if child == parent then return nil, "pick two different parts" end
	if child.Name == NPCRig.ROOT then return nil, "the root hangs off nothing: join other parts to it" end
	if below(model, child, parent) then return nil, parent.Name .. " already hangs off " .. child.Name .. ": that would make a loop" end
	for _, j in ipairs(child:GetJoints()) do
		if (j:IsA("Weld") and j.Name == "RigWeld") or (j:IsA("Motor6D") and j.Part1 == child) then j:Destroy() end
	end
	local pivot = pivotOf(child, parent)
	local m = Instance.new("Motor6D")
	m.Name = child.Name
	m.Part0 = parent
	m.Part1 = child
	m.C0 = parent.CFrame:Inverse() * pivot
	m.C1 = child.CFrame:Inverse() * pivot
	m.Parent = parent
	return m
end

-- TURN: its root a quarter turn (or `degrees`) about the up axis, the rest
-- where it is -- so its front (the root's) is where its face is.
function NPCRig.Turn(model, degrees)
	local root = part(model, NPCRig.ROOT)
	if not root then return false, "it has no root yet: Put it right first" end
	local old = root.CFrame
	local new = old * CFrame.Angles(0, math.rad(degrees or 90), 0)
	local touching = {}
	for _, j in ipairs(root:GetJoints()) do
		if j:IsA("JointInstance") or j:IsA("WeldConstraint") then
			table.insert(touching, j)
			j.Enabled = false
		end
	end
	root.CFrame = new
	for _, j in ipairs(touching) do
		if j:IsA("JointInstance") then
			if j.Part0 == root then j.C0 = new:Inverse() * old * j.C0 end
			if j.Part1 == root then j.C1 = new:Inverse() * old * j.C1 end
		end
		j.Enabled = true
	end
	return true
end

-- WHERE IT CAN BE HIT: `group` (a key of HIT_GROUPS) on each part given.
function NPCRig.SetHit(parts, group)
	if not NPCRig.HIT_GROUPS[group] then return false, "no hit area called " .. tostring(group) end
	for _, p in ipairs(parts) do
		if p:IsA("BasePart") then p:SetAttribute(NPCRig.HIT_ATTR, group ~= "chest" and group or nil) end
	end
	return true
end

-- The hit group a part of a free body is: "head", "chest", "leg" or "none".
function NPCRig.HitOf(p)
	local g = p and p:GetAttribute(NPCRig.HIT_ATTR)
	if type(g) == "string" and NPCRig.HIT_GROUPS[g] then return g end
	return "chest"
end

-- How far its lowest point is below its root, as it stands.
function NPCRig.Hip(model)
	local root = part(model, NPCRig.ROOT) or model.PrimaryPart
	if not root then return nil end
	local lowest = nil
	for _, p in ipairs(bodyParts(model)) do
		if p ~= root then
			local cf, s = p.CFrame, p.Size
			local half = 0.5 * (math.abs(cf.RightVector.Y) * s.X + math.abs(cf.UpVector.Y) * s.Y + math.abs(cf.LookVector.Y) * s.Z)
			local bottom = cf.Position.Y - half
			if not lowest or bottom < lowest then lowest = bottom end
		end
	end
	if not lowest then return nil end
	return root.Position.Y - lowest
end

function NPCRig.FixFree(model)
	local did = {}
	local hum = model:FindFirstChildOfClass("Humanoid")
	if not hum then
		hum = Instance.new("Humanoid")
		hum.Parent = model
		table.insert(did, "put in a Humanoid")
	end
	hum.RequiresNeck = false
	pcall(function() hum.BreakJointsOnDeath = false end)
	if not hum:FindFirstChildOfClass("Animator") then Instance.new("Animator").Parent = hum end

	local root = part(model, NPCRig.ROOT)
	if not root then
		local ok, box, size = pcall(model.GetBoundingBox, model)
		if not ok then box, size = model:GetPivot(), Vector3.new(2, 2, 2) end
		local look = model:GetPivot().LookVector
		local flat = Vector3.new(look.X, 0, look.Z)
		if flat.Magnitude < 0.01 then flat = Vector3.new(0, 0, -1) end
		root = Instance.new("Part")
		root.Name = NPCRig.ROOT
		root.Size = Vector3.new(1, 1, 1)
		root.CFrame = CFrame.lookAt(box.Position, box.Position + flat.Unit)
		root.Transparency = 1
		root.CanCollide = false
		root.Anchored = true
		root.Parent = model
		table.insert(did, "made a HumanoidRootPart in its middle (Turn it if its front is wrong)")
	end
	model.PrimaryPart = root

	-- Loose parts onto the nearest part already hanging off the root.
	local attached = NPCRig.Attached(model)
	local loose = {}
	for _, p in ipairs(bodyParts(model)) do
		if not attached[p] then table.insert(loose, p) end
	end
	local welded = 0
	while #loose > 0 do
		local bestI, bestTo, bestD = nil, nil, math.huge
		for i, p in ipairs(loose) do
			for other in pairs(attached) do
				local d = (other.Position - p.Position).Magnitude
				if d < bestD then bestI, bestTo, bestD = i, other, d end
			end
		end
		if not bestI then break end
		local p = table.remove(loose, bestI)
		local weld = Instance.new("Weld")
		weld.Name = "RigWeld"
		weld.Part0 = bestTo
		weld.Part1 = p
		weld.C0 = bestTo.CFrame:Inverse() * p.CFrame
		weld.Parent = p
		attached[p] = true
		welded = welded + 1
	end
	if welded > 0 then table.insert(did, ("welded %d loose part%s on"):format(welded, welded == 1 and "" or "s")) end

	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("BasePart") then
			d.CanCollide = false
			d.Anchored = (d == root)
			if d ~= root then d.Massless = true end
		end
	end
	local animate = model:FindFirstChild("Animate")
	if animate then animate:Destroy() table.insert(did, "took out its Animate script (the engine animates it)") end
	return did
end

return NPCRig
