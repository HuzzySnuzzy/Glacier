-- ModuleScript: AnimRig
--
-- A RIG TO ANIMATE A WEAPON ON, as the game holds it. The Weapons tab's
-- Animate section:
--
--   Build      the game's first-person arms (ReplicatedStorage.viewmodel;
--              else R6Rig; else a box body) with a copy of the weapon in
--              the right hand, in the workspace in front of the camera,
--              ready for the Animation Editor.
--   LockGrip   where you put the weapon becomes where the hand holds it: a
--              GripAttachment on its handle -- on the copy and on the
--              weapon's own model, so the game holds it there too -- and the
--              WeaponGrip joint the game builds (C0 the arm's
--              RightGripAttachment, C1 the GripAttachment). What you animate
--              against is what you get in game.
--   Unlock     the weapon loose again, to be moved.
--   Eyes       the Studio camera where the game's camera is for these arms.
--   Rig        which of the weapon's parts the Animation Editor can move:
--              Motor6Ds from its root where they sit, welds for the rest,
--              on the weapon's own model (MOVING PARTS, below).
--
-- The game's own rules, mirrored: the handle is the model's PrimaryPart (or
-- its first part); the arm's grip point is its RightGripAttachment, made at
-- (0, -1, 0) where it has none; parts the model leaves anchored are welded
-- to the handle (ItemRegistry.HoldTogether); the arms sit at the camera
-- times (0, -1.62, 0) times the module's viewmodelOffset (Visuals).
--
-- Written in the Lua 5.1 subset of Luau, as the rest of the plugin.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Selection = game:GetService("Selection")

local History = require(script.Parent.History)
local WeaponPreview = require(script.Parent.WeaponPreview)

local AnimRig = {}

local TAG = "GlacierAnimRig"          -- attribute on the rig: the weapon's name
local ARM = "Right Arm"
local ARM_GRIP = "RightGripAttachment"
local ARM_GRIP_AT = Vector3.new(0, -1, 0)
local WEAPON_GRIP = "GripAttachment"
local JOINT = "WeaponGrip"
local OUR_WELD = "AnimRigWeld"
local WAS_ANCHORED = "AnimRigAnchored"   -- on each copied part: anchored in the weapon's own model
local VM_OFFSET = CFrame.new(0, -1.62, 0)   -- viewmodel_offset_* at their defaults

local function handleOf(model)
	if not model then return nil end
	return model.PrimaryPart or model:FindFirstChildWhichIsA("BasePart", true)
end

local function asCFrame(v)
	if typeof(v) == "CFrame" then return v end
	if typeof(v) == "Vector3" then return CFrame.new(v) end
	return nil
end

-- The rig built for `name`, if there is one in the workspace.
function AnimRig.Find(name)
	for _, c in ipairs(workspace:GetChildren()) do
		if c:IsA("Model") and c:GetAttribute(TAG) == name then return c end
	end
	return nil
end

-- The rig a selection is in (any part of one), or nil.
function AnimRig.FromSelection()
	for _, inst in ipairs(Selection:Get()) do
		local node = inst
		while node and node ~= workspace do
			if node:IsA("Model") and node:GetAttribute(TAG) then return node end
			node = node.Parent
		end
	end
	return nil
end

local function weaponIn(rig)
	local v = rig:FindFirstChild("Weapon")
	local w = v and v:IsA("ObjectValue") and v.Value
	if w and w.Parent == rig then return w end
	return nil
end

local function sourceOf(rig)
	local v = rig:FindFirstChild("Source")
	return v and v:IsA("ObjectValue") and v.Value or nil
end

local function armGrip(rig)
	local arm = rig:FindFirstChild(ARM)
	if not (arm and arm:IsA("BasePart")) then return nil, nil end
	local att = arm:FindFirstChild(ARM_GRIP)
	if not (att and att:IsA("Attachment")) then
		att = Instance.new("Attachment")
		att.Name = ARM_GRIP
		att.Position = ARM_GRIP_AT
		att.Parent = arm
	end
	return arm, att
end

-- Whether the weapon is held (a WeaponGrip joins it to the hand).
function AnimRig.Locked(rig)
	local arm = rig and rig:FindFirstChild(ARM)
	local joint = arm and arm:FindFirstChild(JOINT)
	return joint ~= nil and joint:IsA("Motor6D") and joint.Part1 ~= nil
end

-- The weapon as the game holds it: parts its own model leaves anchored
-- welded to the handle (not ones it joins with a Motor6D, which stay free
-- to animate), everything loose, the grip joint from the arm.
local function hold(rig, weapon, handle, c1)
	local arm, att = armGrip(rig)
	if not arm then return false, "the rig has no " .. ARM end
	local old = arm:FindFirstChild(JOINT)
	if old then old:Destroy() end
	for _, d in ipairs(weapon:GetDescendants()) do
		if d:IsA("BasePart") then
			if d:GetAttribute(WAS_ANCHORED) ~= false and d ~= handle then
				local weld = Instance.new("WeldConstraint")
				weld.Name = OUR_WELD
				weld.Part0 = handle
				weld.Part1 = d
				weld.Parent = handle
			end
			d.Anchored = false
			d.CanCollide = false
		end
	end
	local joint = Instance.new("Motor6D")
	joint.Name = JOINT
	joint.Part0 = arm
	joint.Part1 = handle
	joint.C0 = att.CFrame
	joint.C1 = c1
	joint.Parent = arm
	return true
end

-- Loose: anchored where it is, to be moved; the welds this added gone.
local function loosen(rig, weapon)
	local arm = rig:FindFirstChild(ARM)
	local joint = arm and arm:FindFirstChild(JOINT)
	for _, d in ipairs(weapon:GetDescendants()) do
		if d:IsA("BasePart") then d.Anchored = true end
	end
	if joint then joint:Destroy() end
	for _, d in ipairs(weapon:GetDescendants()) do
		if d:IsA("WeldConstraint") and d.Name == OUR_WELD then d:Destroy() end
	end
end

-- Where the game's camera is for this rig: from the arms back through the
-- viewmodel offset; a body (no viewmodel in the place) from its torso.
function AnimRig.EyeCFrame(rig)
	local kind = rig:GetAttribute("RigKind")
	if kind == "viewmodel" then
		local own = asCFrame(rig:GetAttribute("ViewmodelOffset")) or CFrame.identity
		return rig:GetPivot() * (VM_OFFSET * own):Inverse()
	end
	local torso = rig:FindFirstChild("Torso")
	if torso and torso:IsA("BasePart") then return torso.CFrame * CFrame.new(0, 1.5, -0.5) end
	return rig:GetPivot()
end

function AnimRig.Eyes(rig)
	local cam = workspace.CurrentCamera
	if not (rig and cam) then return false end
	cam.CameraType = Enum.CameraType.Custom
	cam.CFrame = AnimRig.EyeCFrame(rig)
	cam.Focus = cam.CFrame * CFrame.new(0, 0, -4)
	return true
end

-- The rig for weapon `model` (its module's `stats` for grip and
-- viewmodelOffset). Returns rig, how it holds the weapon ("attachment",
-- "module", "placed": not held yet -- move it, then LockGrip), or nil, why.
function AnimRig.Build(model, stats)
	if not (model and model:IsA("Model")) then return nil, "pick a weapon with a model, or select one" end
	if not handleOf(model) then return nil, model.Name .. " has no parts" end
	stats = type(stats) == "table" and stats or {}
	local existing = AnimRig.Find(model.Name)
	if existing then return nil, "there is already a rig for " .. model.Name .. " -- " .. existing:GetFullName() end

	local result, how
	local ok, err = History.Record("Glacier: animation rig for " .. model.Name, function()
		local rig, kind
		local vm = ReplicatedStorage:FindFirstChild("viewmodel")
		local r6 = ReplicatedStorage:FindFirstChild("R6Rig")
		if vm and vm:IsA("Model") then
			rig, kind = vm:Clone(), "viewmodel"
		elseif r6 and r6:IsA("Model") then
			rig, kind = r6:Clone(), "body"
		else
			rig, kind = WeaponPreview.BoxRig(), "body"
		end
		rig.Name = model.Name .. "Anim"
		rig:SetAttribute(TAG, model.Name)
		rig:SetAttribute("RigKind", kind)
		local own = asCFrame(stats.viewmodelOffset)
		if own then rig:SetAttribute("ViewmodelOffset", own) end
		for _, d in ipairs(rig:GetDescendants()) do
			if d:IsA("Script") or d:IsA("LocalScript") then d:Destroy() end
		end

		-- The Animation Editor wants a Humanoid or an AnimationController,
		-- with an Animator, and one anchored root.
		local hum = rig:FindFirstChildOfClass("Humanoid")
		local controller = rig:FindFirstChildOfClass("AnimationController")
		if not hum and not controller then
			controller = Instance.new("AnimationController")
			controller.Parent = rig
		end
		local host = hum or controller
		if not host:FindFirstChildOfClass("Animator") then Instance.new("Animator").Parent = host end
		local root = rig.PrimaryPart or rig:FindFirstChild("HumanoidRootPart") or rig:FindFirstChild("Torso")
			or rig:FindFirstChildWhichIsA("BasePart", true)
		if not root then error("the rig has no parts", 0) end
		rig.PrimaryPart = root
		for _, d in ipairs(rig:GetDescendants()) do
			if d:IsA("BasePart") then
				d.Anchored = (d == root)
				d.CanCollide = false
			end
		end

		-- In front of the camera, facing the way it looks.
		local cam = workspace.CurrentCamera
		local at = CFrame.new(0, 5, 0)
		if cam then
			local look = cam.CFrame.LookVector
			local flat = Vector3.new(look.X, 0, look.Z)
			if flat.Magnitude < 1e-3 then flat = Vector3.new(0, 0, -1) end
			flat = flat.Unit
			at = CFrame.lookAt(cam.CFrame.Position + flat * 10, cam.CFrame.Position + flat * 11)
		end
		rig:PivotTo(at)
		rig.Parent = workspace

		-- The weapon, a copy, in the hand.
		local weapon = model:Clone()
		for _, d in ipairs(weapon:GetDescendants()) do
			if d:IsA("Script") or d:IsA("LocalScript") then d:Destroy() end
			if d:IsA("BasePart") then
				d:SetAttribute(WAS_ANCHORED, d.Anchored)
				d.Anchored = true
				d.CanCollide = false
			end
		end
		weapon.Parent = rig
		local handle = handleOf(weapon)
		local weaponRef = Instance.new("ObjectValue")
		weaponRef.Name = "Weapon"
		weaponRef.Value = weapon
		weaponRef.Parent = rig
		local sourceRef = Instance.new("ObjectValue")
		sourceRef.Name = "Source"
		sourceRef.Value = model
		sourceRef.Parent = rig

		local arm, armAtt = armGrip(rig)
		if not arm then error("the rig has no " .. ARM, 0) end
		local gripAtt = handle:FindFirstChild(WEAPON_GRIP)
		local c1
		if gripAtt and gripAtt:IsA("Attachment") then
			c1, how = gripAtt.CFrame, "attachment"
		elseif typeof(stats.grip) == "CFrame" then
			c1, how = stats.grip, "module"
		end
		if c1 then
			local okHold, holdWhy = hold(rig, weapon, handle, c1)
			if not okHold then error(holdWhy, 0) end
		else
			-- Not held anywhere yet: where the game would put a weapon it
			-- has no grip for, anchored, to be moved into the hand.
			how = "placed"
			local guess = WeaponPreview.GripC1(nil, handle, armAtt.CFrame, true)
			local handleCF = arm.CFrame * armAtt.CFrame * guess:Inverse()
			weapon:PivotTo(handleCF * handle.CFrame:ToObjectSpace(weapon:GetPivot()))
		end
		result = rig
	end)
	if not ok then return nil, err end
	if result then
		AnimRig.Eyes(result)
		Selection:Set({ how == "placed" and weaponIn(result) or result })
	end
	return result, how
end

-- Where the weapon sits now becomes its grip. Returns true, a note, or
-- false, why.
function AnimRig.LockGrip(rig)
	local weapon = rig and weaponIn(rig)
	local handle = handleOf(weapon)
	if not (weapon and handle) then return false, "the rig has lost its weapon" end
	local arm, armAtt = armGrip(rig)
	if not arm then return false, "the rig has no " .. ARM end
	local note
	local ok, err = History.Record("Glacier: lock grip of " .. weapon.Name, function()
		loosen(rig, weapon)   -- from scratch, as it sits now
		local c1 = handle.CFrame:ToObjectSpace(armAtt.WorldCFrame)
		local function put(part)
			local att = part:FindFirstChild(WEAPON_GRIP)
			if not (att and att:IsA("Attachment")) then
				att = Instance.new("Attachment")
				att.Name = WEAPON_GRIP
				att.Parent = part
			end
			att.CFrame = c1
		end
		put(handle)
		local source = sourceOf(rig)
		local sourceHandle = handleOf(source)
		if sourceHandle then
			put(sourceHandle)
			note = ("the grip is saved on %s"):format(source:GetFullName())
		else
			note = "the weapon's own model is gone -- the grip is only on the rig's copy"
		end
		local okHold, why = hold(rig, weapon, handle, c1)
		if not okHold then error(why, 0) end
	end)
	if not ok then return false, err end
	return true, note
end

function AnimRig.Unlock(rig)
	local weapon = rig and weaponIn(rig)
	if not weapon then return false, "the rig has lost its weapon" end
	local ok, err = History.Record("Glacier: free the weapon in " .. rig.Name, function()
		loosen(rig, weapon)
	end)
	if not ok then return false, err end
	Selection:Set({ weapon })
	return true
end

function AnimRig.Remove(rig)
	if not rig then return end
	History.Record("Glacier: remove " .. rig.Name, function() rig:Destroy() end)
end

-- The weapon's own model the rig was made from, and the rig's copy of it.
function AnimRig.SourceOf(rig)
	return rig and sourceOf(rig) or nil
end

function AnimRig.WeaponOf(rig)
	return rig and weaponIn(rig) or nil
end

--=====================================================================
-- MOVING PARTS
--=====================================================================
-- Which parts of a weapon the Animation Editor can move: each gets a
-- Motor6D from the weapon's root (its PrimaryPart -- the part the hand
-- holds), placed where it already sits (C0 = root:Inverse() * part, C1
-- identity: Part1 = Part0 * C0 * C1^-1 = the part), and everything else a
-- WeldConstraint. Done on the weapon's OWN model, so the game holds it with
-- the same joints, then the rig's copy is made again from it.
--
-- PIECES: each Model directly in the weapon is one (a magazine of many
-- parts): its PrimaryPart, or its biggest part, takes the joint and the
-- rest are welded to that. Every other part is a piece of its own.
--
-- Joints this made carry RIGGED, and go before it rigs again; so do the
-- WeldMotorize script's. A joint it did not make that holds a moving piece
-- to the rest of the weapon is taken out -- it would hold the piece still.

local RIGGED = "GlacierRigged"
local OTHER_TAGS = { "RiggedByWeldMotorize" }

-- A part's name -> its joint's name, longest match first ("Slide Release"
-- is a release, not a slide). The suggestion for a weapon never rigged.
local KEYWORDS = {
	{ "Charging", "ChargingHandleJoint" }, { "Release", "ReleaseJoint" },
	{ "Selector", "SelectorJoint" }, { "Cylinder", "CylinderJoint" },
	{ "Trigger", "TriggerJoint" }, { "Hammer", "HammerJoint" },
	{ "Slide", "SlideJoint" }, { "Cover", "CoverJoint" }, { "Lever", "LeverJoint" },
	{ "Bolt", "BoltJoint" }, { "Pump", "PumpJoint" }, { "Belt", "BeltJoint" },
	{ "Mag", "MagJoint" },
}
table.sort(KEYWORDS, function(a, b) return #a[1] > #b[1] end)

-- Short words ("Mag", "Bolt") only as written or at the start of a word:
-- "TopMag" and "magazine", not "Damage" or "Image".
local function hasWord(name, key)
	local lower, k = string.lower(name), string.lower(key)
	if #key > 4 then return string.find(lower, k, 1, true) ~= nil end
	if string.find(name, key, 1, true) then return true end
	local i = string.find(lower, k, 1, true)
	while i do
		if i == 1 or not string.match(string.sub(lower, i - 1, i - 1), "%a") then return true end
		i = string.find(lower, k, i + 1, true)
	end
	return false
end

function AnimRig.Suggest(name)
	name = name or ""
	for _, k in ipairs(KEYWORDS) do
		if hasWord(name, k[1]) then return k[2] end
	end
	return nil
end

local function jointNameFor(piece)
	local suggested = piece.suggested or AnimRig.Suggest(piece.name)
	if suggested then return suggested end
	local clean = string.gsub(piece.name, "[^%w]", "")
	if clean == "" then clean = "Part" end
	return clean .. "Joint"
end

local function pathIn(model, inst)
	local names = {}
	local node = inst
	while node and node ~= model do
		table.insert(names, 1, node.Name)
		node = node.Parent
	end
	if node ~= model then return nil end
	return table.concat(names, "/")
end

local function biggest(m)
	if m.PrimaryPart then return m.PrimaryPart end
	local best, size = nil, -1
	for _, d in ipairs(m:GetDescendants()) do
		if d:IsA("BasePart") then
			local v = d.Size.X * d.Size.Y * d.Size.Z
			if v > size then best, size = d, v end
		end
	end
	return best
end

local function tagged(j)
	if j:GetAttribute(RIGGED) then return true end
	for _, t in ipairs(OTHER_TAGS) do
		if j:GetAttribute(t) then return true end
	end
	return false
end

-- The weapon in pieces: { key, name, part, parts, joint (its Motor6D's
-- name, when it has one), suggested }, in the order they sit, and the root.
function AnimRig.Pieces(model)
	local root = handleOf(model)
	if not root then return {}, nil end
	local pieces, taken = {}, { [root] = true }
	local motorOf = {}
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("Motor6D") and d.Part1 and d.Part1 ~= root then motorOf[d.Part1] = d.Name end
	end
	local function add(name, part, parts, keyInst)
		table.insert(pieces, {
			key = pathIn(model, keyInst), name = name, part = part, parts = parts,
			joint = motorOf[part], suggested = AnimRig.Suggest(name) or AnimRig.Suggest(part.Name),
		})
	end
	for _, child in ipairs(model:GetChildren()) do
		if child:IsA("Model") and not root:IsDescendantOf(child) then
			local rep = biggest(child)
			if rep then
				local parts = {}
				for _, d in ipairs(child:GetDescendants()) do
					if d:IsA("BasePart") then
						table.insert(parts, d)
						taken[d] = true
					end
				end
				add(child.Name, rep, parts, child)
			end
		end
	end
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("BasePart") and not taken[d] then
			taken[d] = true
			add(d.Name, d, { d }, d)
		end
	end
	return pieces, root
end

-- The piece key an instance (in the weapon's own model or the rig's copy)
-- belongs to, or nil.
function AnimRig.PieceKeyOf(inst, pieces, model)
	local path = pathIn(model, inst)
	if not path then return nil end
	for _, piece in ipairs(pieces) do
		if path == piece.key or string.sub(path, 1, #piece.key + 1) == piece.key .. "/" then return piece.key end
	end
	return nil
end

-- The rig's copy made again from the weapon's own model, held as before.
local function refreshCopy(rig)
	local source = sourceOf(rig)
	local old = weaponIn(rig)
	if not (source and old) then return end
	local arm = rig:FindFirstChild(ARM)
	local joint = arm and arm:FindFirstChild(JOINT)
	local c1 = joint and joint:IsA("Motor6D") and joint.C1 or nil
	local pivot = old:GetPivot()
	if joint then joint:Destroy() end
	old:Destroy()
	local weapon = source:Clone()
	for _, d in ipairs(weapon:GetDescendants()) do
		if d:IsA("Script") or d:IsA("LocalScript") then d:Destroy() end
		if d:IsA("BasePart") then
			d:SetAttribute(WAS_ANCHORED, d.Anchored)
			d.Anchored = true
			d.CanCollide = false
		end
	end
	weapon.Parent = rig
	local ref = rig:FindFirstChild("Weapon")
	if ref then ref.Value = weapon end
	local handle = handleOf(weapon)
	if c1 and handle then
		hold(rig, weapon, handle, c1)
	else
		weapon:PivotTo(pivot)
	end
end

-- Rigs `model`: moving[key] = true for each piece that moves. Returns
-- true and a summary, or false and why.
function AnimRig.Rig(model, moving, rig)
	local pieces, root = AnimRig.Pieces(model)
	if not root then return false, model.Name .. " has no parts" end
	local summary
	local ok, err = History.Record("Glacier: moving parts of " .. model.Name, function()
		-- The root the game holds by, named: what it already holds by.
		if not model.PrimaryPart then model.PrimaryPart = root end
		for _, d in ipairs(model:GetDescendants()) do
			if (d:IsA("JointInstance") or d:IsA("WeldConstraint")) and tagged(d) then d:Destroy() end
		end
		local pieceOf = {}
		for _, piece in ipairs(pieces) do
			for _, part in ipairs(piece.parts) do pieceOf[part] = piece end
		end
		-- Joints not made here that hold a moving piece to anything else.
		local removed = 0
		for _, d in ipairs(model:GetDescendants()) do
			if (d:IsA("JointInstance") or d:IsA("WeldConstraint")) and d.Part0 and d.Part1 then
				local a, b = pieceOf[d.Part0], pieceOf[d.Part1]
				-- ...and old Motor6Ds on a piece now fixed.
				local stale = d:IsA("Motor6D") and b and not moving[b.key] and d.Part1 == b.part and a ~= b
				if stale or (a ~= b and ((a and moving[a.key]) or (b and moving[b.key]))) then
					d:Destroy()
					removed = removed + 1
				end
			end
		end
		for _, d in ipairs(model:GetDescendants()) do
			if d:IsA("BasePart") then d.Anchored = (d == root) end
		end
		local motors, welds = 0, 0
		local function weld(p0, p1)
			local w = Instance.new("WeldConstraint")
			w.Name = "WeldTo_" .. p0.Name
			w.Part0, w.Part1 = p0, p1
			w:SetAttribute(RIGGED, true)
			w.Parent = p1
			welds = welds + 1
		end
		local names = {}
		for _, piece in ipairs(pieces) do
			local rep = piece.part
			if moving[piece.key] then
				local m = Instance.new("Motor6D")
				m.Name = piece.joint or jointNameFor(piece)
				m.Part0 = root
				m.Part1 = rep
				m.C0 = root.CFrame:Inverse() * rep.CFrame
				m.C1 = CFrame.identity
				m:SetAttribute(RIGGED, true)
				m.Parent = root
				motors = motors + 1
				names[rep.Name] = (names[rep.Name] or 0) + 1
			else
				weld(root, rep)
			end
			for _, part in ipairs(piece.parts) do
				if part ~= rep then weld(rep, part) end
			end
		end
		summary = ("%d moving, %d welded"):format(motors, welds)
		if removed > 0 then summary = summary .. (", %d old joints that held moving parts taken out"):format(removed) end
		-- Animations find a joint by the name of the part it moves: two
		-- moving parts of one name cannot both be animated.
		for name, n in pairs(names) do
			if n > 1 then summary = summary .. (" -- %d moving parts are all named %q: rename them, or only one animates"):format(n, name) end
		end
		if rig and rig.Parent then refreshCopy(rig) end
	end)
	if not ok then return false, err end
	return true, summary
end

return AnimRig
