--[[
	NPCRig: a body model of an NPC kind's own -- what it needs, and putting
	it right (docs/NPC.md, "A body of its own").

	Every body is drawn, animated, aimed, hit, cut up and ragdolled the same
	way, so a kind's own model is shaped like the players' R6 body: these
	seven parts, by these names, joined by these six Motor6Ds, with a
	Humanoid. What they look like is up to you -- any size, meshes, colours,
	clothes, anything welded on.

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

-- Whether Check found nothing that stops it working (fixable ones aside).
function NPCRig.Ready(model)
	for _, problem in ipairs(NPCRig.Check(model)) do
		if not problem.fixable then return false end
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

return NPCRig
