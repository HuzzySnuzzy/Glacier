-- ModuleScript: Player/Ragdoll
--
-- BODIES FALL AS BODIES. When anything with a body dies -- a player, an NPC,
-- a dummy -- every client lays its own copy down as a ragdoll, the way
-- Source does it: the server only says what killed it (the BodyDied remote,
-- Health.RagdollInfo), and each client builds the ragdoll from the pose it
-- was drawing at that moment, so it starts exactly where the body was --
-- mid-stride, mid-reload -- and goes on from there.
--
-- AS A BODY WOULD:
--   joints      each limb on a ball-and-socket joint at the shoulder, hip or
--               neck, aimed along the limb with a human range -- an arm
--               swings forward and out but not back through the chest, a
--               leg forward far more than back, the head nods and turns --
--               and twists only so far. R15 elbows and knees are hinges
--               that bend one way.
--   weight      spread as a body's is (head 8%, trunk 50%, each arm 5%,
--               each leg 16%), not by the size of each box: the trunk
--               carries the fall and the arms follow it.
--   momentum    it carries on at the speed the body was moving.
--   the hit     the round that killed it pushes the part it struck, at the
--               point it struck, harder for more damage; a blast throws the
--               whole body away from it. Shots after that push it too.
--   no bounce   elasticity nothing, friction like cloth on the floor, and
--               only a touch of friction in the joints: enough to stop a
--               twitch, never enough to hold a pose (stiff joints are what
--               leave a body sitting upright where it died).
--   it falls    the legs give: every body tips over -- the way the blow
--               sent it, or (nothing said) backward, more or less -- rather
--               than folding straight down onto itself.
--   no clipping its own limbs do not collide where they join (or the legs
--               with each other); everything else does, the world included.
--   gravity     the GAME's (sv_gravity, at host_timescale), not Roblox's
--               2.7 times stronger one: a body falls as a player falls.
--   a head      round, the size of the head you see -- not the R6 head's
--               two-stud box, which propped bodies up off the floor.
--
--   for fun     an NPC's may be thrown many times as hard, float away, or
--               light up: GlacierModules/BodyFun.
--
-- The real body is hidden while its ragdoll lies there (and taken out of
-- this client's shots, which the server never sees the ragdoll in either).
-- SEVERAL AT ONCE (a blast, a round's last seconds): one is built a frame, the
-- rest stand as they were drawn for the frame or two until their turn (Soon).
--
-- A ragdoll fades after avi_ragdoll_time seconds, the oldest first past
-- avi_ragdoll_max, and goes at once if its body comes back to life where it
-- fell (a dummy). avi_ragdolls 0: the old Death animation instead.
--
-- Client only: each client's ragdolls are its own, simulated here.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("Config"))
local LookPose = require(script.Parent.LookPose)
local GameClock = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("GameClock"))
local BodyFun = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("BodyFun"))
local R15Skin = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("R15Skin"))
local Gore = require(script.Parent.Gore)
local LocalHide = require(script.Parent.LocalHide)
local UpsideDown = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("UpsideDown"))
local TweenService = game:GetService("TweenService")

local Ragdoll = {}

local FADE_TIME = 1
local FADE_STEPS = 10       -- (each has Roblox build all of it again)
local REHIDE_EVERY = 0.25   -- the hidden body looked at: shown again, or something new on it?
local REHIDE_ALL = 2        -- and gone over whole, come what may
local FLOAT_UP = 5          -- studs a second a floating one rises
local FLOAT_FOR = 9         -- and for how long

local folder = nil
local records = {}          -- [original model] = rec
local order = {}            -- recs, oldest first
local partOwner = setmetatable({}, { __mode = "k" })   -- [ragdoll part] = rec
local originals = setmetatable({}, { __mode = "k" })   -- [ragdoll model] = original model

local function now() return os.clock() end

-- What Roblox moves has no time scale: a speed given to it is given at the
-- game's (a body thrown in slow motion is thrown as far, slower).
local function pace() return GameClock.Scale() end

function Ragdoll.Folder()
	if folder and folder.Parent then return folder end
	folder = Instance.new("Folder")
	folder.Name = "Ragdolls"
	folder.Parent = workspace
	return folder
end

--=====================================================================
-- THE JOINTS
--=====================================================================
-- By the part a joint moves (Part1). axis: the middle of the limb's range,
-- in Part0's space (x right, y up, -z forward) -- where the limb may point
-- is within `cone` degrees of it, wherever the limb hung at rest. limb: the
-- way the limb runs from the joint, in its own space (down, (0, -1, 0),
-- when left out: an arm, a leg). up: a second direction for the twist to
-- count from; twist: degrees either way about the limb. pivot: where in
-- Part1 the joint is, in Part1's space (the motor's own point when left
-- out). hinge: an R15 elbow or knee -- bends about x from `low` to `high`
-- degrees from straight.

local function v(x, y, z) return Vector3.new(x, y, z).Unit end

local JOINTS = {
	-- R6
	Head          = { axis = v(0, 1, -0.15), limb = Vector3.yAxis, up = v(0, 0, -1), cone = 35, twist = 55 },
	-- Arms: `arm` -- they go limp at death (RELAX, below) and swing on a
	-- quarter of the joint friction.
	["Right Arm"] = { axis = v(0.35, -0.6, -0.5), up = v(0, 0, -1), cone = 85, twist = 70, arm = true },
	["Left Arm"]  = { axis = v(-0.35, -0.6, -0.5), up = v(0, 0, -1), cone = 85, twist = 70, arm = true },
	-- Hips: about 80 degrees forward at most, 30 back, 55 out -- loose
	-- enough to fold, short of the 90 a box for a pelvis would sit upright
	-- on.
	["Right Leg"] = { axis = v(0.1, -1, -0.5), up = v(0, 0, -1), cone = 55, twist = 30, pivot = Vector3.new(0, 0.85, 0) },
	["Left Leg"]  = { axis = v(-0.1, -1, -0.5), up = v(0, 0, -1), cone = 55, twist = 30, pivot = Vector3.new(0, 0.85, 0) },
	-- R15
	UpperTorso    = { axis = v(0, 1, -0.1), limb = Vector3.yAxis, up = v(0, 0, -1), cone = 20, twist = 30 },
	RightUpperArm = { axis = v(0.35, -0.6, -0.5), up = v(0, 0, -1), cone = 85, twist = 70, arm = true },
	LeftUpperArm  = { axis = v(-0.35, -0.6, -0.5), up = v(0, 0, -1), cone = 85, twist = 70, arm = true },
	RightLowerArm = { hinge = true, low = -5, high = 140 },
	LeftLowerArm  = { hinge = true, low = -5, high = 140 },
	RightHand     = { axis = v(0, -1, 0), up = v(0, 0, -1), cone = 40, twist = 30 },
	LeftHand      = { axis = v(0, -1, 0), up = v(0, 0, -1), cone = 40, twist = 30 },
	RightUpperLeg = { axis = v(0.1, -1, -0.35), up = v(0, 0, -1), cone = 45, twist = 25 },
	LeftUpperLeg  = { axis = v(-0.1, -1, -0.35), up = v(0, 0, -1), cone = 45, twist = 25 },
	RightLowerLeg = { hinge = true, low = -140, high = 5 },
	LeftLowerLeg  = { hinge = true, low = -140, high = 5 },
	RightFoot     = { axis = v(0, -1, 0), up = v(0, 0, -1), cone = 25, twist = 15 },
	LeftFoot      = { axis = v(0, -1, 0), up = v(0, 0, -1), cone = 25, twist = 15 },
}

-- Shares of the body's weight (Dempster's figures, rounded).
local SHARE = {
	Head = 0.081, Torso = 0.497,
	["Right Arm"] = 0.05, ["Left Arm"] = 0.05, ["Right Leg"] = 0.161, ["Left Leg"] = 0.161,
	UpperTorso = 0.30, LowerTorso = 0.197,
	RightUpperArm = 0.028, LeftUpperArm = 0.028, RightLowerArm = 0.016, LeftLowerArm = 0.016,
	RightHand = 0.006, LeftHand = 0.006,
	RightUpperLeg = 0.10, LeftUpperLeg = 0.10, RightLowerLeg = 0.0465, LeftLowerLeg = 0.0465,
	RightFoot = 0.0145, LeftFoot = 0.0145,
}

-- Pairs that touch at rest and must not push each other apart.
local APART = {
	{ "Right Leg", "Left Leg" },
	{ "RightUpperLeg", "LeftUpperLeg" }, { "RightLowerLeg", "LeftLowerLeg" }, { "RightFoot", "LeftFoot" },
	{ "Head", "UpperTorso" }, { "LowerTorso", "RightUpperArm" }, { "LowerTorso", "LeftUpperArm" },
}

-- Whether two boxes overlap (separating axes), each shrunk by `margin`
-- on every side so boxes that only touch do not count.
local function boxesOverlap(a, sizeA, b, sizeB, margin)
	local ha = (sizeA - Vector3.one * margin * 2):Max(Vector3.one * 0.05) * 0.5
	local hb = (sizeB - Vector3.one * margin * 2):Max(Vector3.one * 0.05) * 0.5
	local A = { a.RightVector, a.UpVector, a.LookVector }
	local B = { b.RightVector, b.UpVector, b.LookVector }
	local t = b.Position - a.Position
	local function apartOn(L)
		if L.Magnitude < 1e-6 then return false end
		L = L.Unit
		local ra = math.abs(A[1]:Dot(L)) * ha.X + math.abs(A[2]:Dot(L)) * ha.Y + math.abs(A[3]:Dot(L)) * ha.Z
		local rb = math.abs(B[1]:Dot(L)) * hb.X + math.abs(B[2]:Dot(L)) * hb.Y + math.abs(B[3]:Dot(L)) * hb.Z
		return math.abs(t:Dot(L)) > ra + rb
	end
	for i = 1, 3 do
		if apartOn(A[i]) or apartOn(B[i]) then return false end
	end
	for i = 1, 3 do
		for j = 1, 3 do
			if apartOn(A[i]:Cross(B[j])) then return false end
		end
	end
	return true
end

local function frame(pos, x, up)
	local y = up - x * up:Dot(x)
	if y.Magnitude < 1e-3 then
		y = (math.abs(x.Y) < 0.9) and Vector3.yAxis or Vector3.zAxis
		y = y - x * y:Dot(x)
	end
	y = y.Unit
	local z = x:Cross(y)
	return CFrame.fromMatrix(pos, x, y, z)
end

-- A motor's two parts joined as the joint table says, at the pose they are
-- in now. Returns true when it made a joint (false: left rigid).
local function joinLimb(m, friction)
	local spec = JOINTS[m.Part1.Name]
	local p0, p1 = m.Part0, m.Part1
	local rest = m.C0 * m.C1:Inverse()        -- Part1 in Part0's space, at rest
	local pivot1 = (spec and spec.pivot) or m.C1.Position
	local pivot0 = rest:PointToWorldSpace(pivot1)
	if not spec then
		-- A limb nobody listed: a modest ball joint, aimed at the limb.
		local toward = rest.Position - pivot0
		spec = { axis = toward.Magnitude > 1e-3 and toward.Unit or Vector3.new(0, -1, 0), up = Vector3.new(0, 0, -1), cone = 30, twist = 20 }
	end
	local a0 = Instance.new("Attachment")
	a0.Name = "RagdollJoint0"
	local a1 = Instance.new("Attachment")
	a1.Name = "RagdollJoint1"
	if spec.hinge then
		-- A hinge: both on its pin, together when the limb is straight, so
		-- the bend is counted from straight.
		a0.CFrame = frame(pivot0, Vector3.xAxis, Vector3.yAxis)
		a1.CFrame = rest:Inverse() * a0.CFrame
	else
		-- The socket (on Part0) points at the middle of the range; the ball
		-- (on Part1) points along the limb, turned there from the socket by
		-- the shortest swing and no twist. The cone then holds where the
		-- LIMB points -- an arm hanging at rest is already partway round,
		-- with more room forward and out than back -- and twist counts
		-- from the rest pose.
		local f0 = frame(pivot0, spec.axis, spec.up)
		local limbDir = rest:VectorToWorldSpace(spec.limb or Vector3.new(0, -1, 0)).Unit
		local cross = spec.axis:Cross(limbDir)
		local dot = math.clamp(spec.axis:Dot(limbDir), -1, 1)
		local swing = CFrame.identity
		if cross.Magnitude > 1e-4 then
			swing = CFrame.fromAxisAngle(cross.Unit, math.acos(dot))
		elseif dot < 0 then
			swing = CFrame.fromAxisAngle(f0.UpVector, math.pi)
		end
		a0.CFrame = f0
		a1.CFrame = rest:Inverse() * (CFrame.new(pivot0) * swing * f0.Rotation)
	end
	a0.Parent = p0
	a1.Parent = p1

	local joint
	if spec.hinge then
		joint = Instance.new("HingeConstraint")
		joint.LimitsEnabled = true
		joint.LowerAngle = spec.low
		joint.UpperAngle = spec.high
		joint.Restitution = 0
	else
		joint = Instance.new("BallSocketConstraint")
		joint.LimitsEnabled = true
		joint.UpperAngle = spec.cone
		joint.TwistLimitsEnabled = true
		joint.TwistLowerAngle = -spec.twist
		joint.TwistUpperAngle = spec.twist
		joint.Restitution = 0
		joint.MaxFrictionTorque = friction * p1:GetMass() * (spec.arm and 0.25 or 1)
	end
	joint.Name = "Ragdoll_" .. m.Name
	joint.Attachment0 = a0
	joint.Attachment1 = a1
	joint.Parent = p1
	return true
end

-- The standard R6 joints, for a body built without any (a training dummy:
-- anchored boxes and nothing between them) -- or missing one.
local function r6(...) return CFrame.new(...) end
local R6_JOINTS = {
	{ "Neck", "Torso", "Head", r6(0, 1, 0, -1, 0, 0, 0, 0, 1, 0, 1, 0), r6(0, -0.5, 0, -1, 0, 0, 0, 0, 1, 0, 1, 0) },
	{ "Right Shoulder", "Torso", "Right Arm", r6(1, 0.5, 0, 0, 0, 1, 0, 1, 0, -1, 0, 0), r6(-0.5, 0.5, 0, 0, 0, 1, 0, 1, 0, -1, 0, 0) },
	{ "Left Shoulder", "Torso", "Left Arm", r6(-1, 0.5, 0, 0, 0, -1, 0, 1, 0, 1, 0, 0), r6(0.5, 0.5, 0, 0, 0, -1, 0, 1, 0, 1, 0, 0) },
	{ "Right Hip", "Torso", "Right Leg", r6(1, -1, 0, 0, 0, 1, 0, 1, 0, -1, 0, 0), r6(0.5, 1, 0, 0, 0, 1, 0, 1, 0, -1, 0, 0) },
	{ "Left Hip", "Torso", "Left Leg", r6(-1, -1, 0, 0, 0, -1, 0, 1, 0, 1, 0, 0), r6(-0.5, 1, 0, 0, 0, -1, 0, 1, 0, 1, 0, 0) },
}

-- COLLISION: the world, and nothing else: no other body, falling or settled,
-- nor its own limbs, players' hulls, dropped weapons or vehicles -- nor a
-- window's unseen barrier (GlacierWindow), which would hold a body up in the
-- empty gap. Whoever has only gone limp is still stopped by that one: it is no
-- way out. PlayerLifecycleServer registers all three, server side.
local DEAD, LIMP = "GlacierRagdoll", "GlacierRagdollLimp"

-- SETTLING: a body whose every limb has been slower than these (studs/s,
-- radians/s) for SETTLE_TIME seconds is anchored where it lies -- it costs
-- nothing from then on, and what falls on it rests there instead of
-- shoving it. Any body is anchored SETTLE_MAX seconds after it fell, still
-- or not (one twitching on an edge would otherwise twitch for good). Game
-- seconds, and speeds in game time: slow motion does not freeze one in
-- mid-air.
local SETTLE_SPEED, SETTLE_SPIN = 0.8, 1.2
local SETTLE_TIME, SETTLE_MAX = 0.6, 15
local UPRIGHT_PUSHES = 6   -- tries at pushing over a body left standing

--=====================================================================
-- MAKING ONE
--=====================================================================

-- What a thing is, here, by its class (asked of each class once: a body has
-- hundreds of things on it).
local kinds = {}
local function kindOf(inst)
	local class = inst.ClassName
	local kind = kinds[class]
	if kind == nil then
		kind = inst:IsA("BasePart") and "part" or inst:IsA("Decal") and "decal"
			or class == "Motor6D" and "motor" or inst:IsA("JointInstance") and "joint" or class == "WeldConstraint" and "weld"
			or class == "RigidConstraint" and "rigid"
			or (inst:IsA("LuaSourceContainer") or inst:IsA("Animator") or class == "AnimationController" or class == "Highlight") and "out"
			or LocalHide.IsEffect(inst) and "effect" or false
		kinds[class] = kind
	end
	return kind
end

local function pathOf(inst, root)
	local names = {}
	local x = inst
	while x and x ~= root do
		table.insert(names, 1, x.Name)
		x = x.Parent
	end
	return table.concat(names, "\0")
end

local function isLimb(part)
	return SHARE[part.Name] ~= nil
end

-- (Again now and then: something new on it, or something that showed it.)
local function hide(rec)
	for _, d in ipairs(rec.original:GetDescendants()) do
		local kind = kindOf(d)
		if kind == "part" or kind == "decal" then
			-- Out of sight, out of this client's shots, and out of the way:
			-- a body that still collides (a dummy is solid boxes) would shove
			-- its own ragdoll, which starts exactly where it stands.
			local new, seen = rec.hidden[d] == nil, d.LocalTransparencyModifier
			if new then rec.hidden[d] = kind == "part" and { seen, d.CanQuery, d.CanCollide } or { seen } end
			if seen ~= 1 then d.LocalTransparencyModifier = 1 end
			if kind == "part" then
				if d.CanQuery then d.CanQuery = false end
				if d.CanCollide then d.CanCollide = false end
			end
		elseif kind == "effect" then
			-- Its trail, particles, fire, GUIs: off the hidden body too
			-- (Player/LocalHide); the ragdoll carries its own copies.
			if rec.hidden[d] == nil then rec.hidden[d] = { effect = true } end
			LocalHide.Set(d, true)
		end
	end
	rec.hiddenAt = now()
	rec.things = #rec.original:GetDescendants()
end

-- Whether something has shown it again, by its limbs, or put more on it.
local function shown(rec)
	for _, d in ipairs(rec.original:GetChildren()) do
		if kindOf(d) == "part" and d.LocalTransparencyModifier ~= 1 then return true end
	end
	return #rec.original:GetDescendants() ~= rec.things
end

local function unhide(rec)
	for inst, was in pairs(rec.hidden) do
		if inst.Parent then
			pcall(function()
				if was.effect then
					LocalHide.Set(inst, false)
					return
				end
				inst.LocalTransparencyModifier = was[1] or 0
				if was[2] ~= nil then inst.CanQuery = was[2] end
				if was[3] ~= nil then inst.CanCollide = was[3] end
			end)
		end
	end
	rec.hidden = {}
end

local function forget(rec)
	if records[rec.original] == rec then records[rec.original] = nil end
	for i, r in ipairs(order) do
		if r == rec then
			table.remove(order, i)
			break
		end
	end
	for _, c in ipairs(rec.conns) do c:Disconnect() end
	rec.conns = {}
end

local function groupReady(name)
	local ok, there = pcall(function() return game:GetService("PhysicsService"):IsCollisionGroupRegistered(name) end)
	return ok and there
end

-- Every part of a body into a group (nil: the server has not made them;
-- Default it is).
local function setGroup(rec, name)
	if not (name and groupReady(name)) then return end
	rec.group = name
	for _, d in ipairs(rec.model:GetDescendants()) do
		if d:IsA("BasePart") then pcall(function() d.CollisionGroup = name end) end
	end
end

-- Anchored where it lies: settled.
local function settle(rec)
	if rec.frozen or not rec.model.Parent then return end
	for _, d in ipairs(rec.model:GetDescendants()) do
		if d:IsA("BasePart") then d.Anchored = true end
	end
	rec.frozen = true
end

-- Moving again (shot).
local function wake(rec)
	if not rec.frozen or not rec.model.Parent then return end
	rec.frozen = false
	rec.stillFor = 0
	rec.wokeAge = rec.age or 0
	for _, d in ipairs(rec.model:GetDescendants()) do
		if d:IsA("BasePart") then d.Anchored = false end
	end
end

-- Defined below (THE LEGS GIVE), used in Become: declared here so Become
-- sees it. As a plain `local function` after Become it was a global nil
-- there -- every ragdoll stopped at it, unpushed, standing up.
local buckle
local dismember
local funny

-- WITH AN R15 BODY OVER IT (avi_r15): that is what falls. The copy's R6 limbs go,
-- the R15 body's parts take their place in it, and what hung on an R6 limb -- the gun in
-- its hand, a holster, a vest, a face of its own -- hangs on the part that stands for
-- it. Returns { [what went or moved] = the R15 part }, or nil with none.
local FACE = "OwnFaceHead"         -- an R6 head still the one seen (a zombie's), on the R15 neck
local function outOfR6(clone)
	local skin = R15Skin.Of(clone)
	if not skin or not skin:FindFirstChild("UpperTorso") then return nil end
	local stands = {}
	for r6, name in pairs(R15Skin.CARRIES) do
		local part, to = clone:FindFirstChild(r6), skin:FindFirstChild(name)
		if part and to then stands[part] = to end
	end
	return stands, skin
end

-- The body it stands for, as a ragdoll this client simulates. info (from
-- the server, all optional): dir, at, part, damage, blast, vel. opts: limp
-- (not dead: the `ragdoll` command), keepHeld (what is in the hand stays
-- in it). Returns the record, or nil.
function Ragdoll.Become(original, info, opts)
	info = info or {}
	opts = opts or {}
	if typeof(original) ~= "Instance" or not original:IsA("Model") or not original.Parent then return nil end
	-- A body of any shape (an NPC kind's own: NPCRig): the joints here are an
	-- R6 body's, so it plays its Death animation instead (or tips over).
	if original:GetAttribute("FreeBody") == true then return nil end
	local existing = records[original]
	if existing then
		-- Already down (limp, then killed): it is dead now, and takes the hit.
		existing.limp = opts.limp == true
		setGroup(existing, existing.limp and LIMP or DEAD)
		existing.dieAt = now() + math.max(tonumber(Config.Values.avi_ragdoll_time) or 10, 1)
		Ragdoll.Strike(existing, info)
		return existing
	end

	-- A COPY of it as it is drawn. What is in the hand falls out of it: not
	-- copied at all, then.
	local held = not opts.keepHeld and original:FindFirstChild("Holding") or nil
	local archivable, heldWas = original.Archivable, held and held.Archivable
	original.Archivable = true
	if held then held.Archivable = false end
	local ok, clone = pcall(function() return original:Clone() end)
	-- Whose copy each is: they come in the same order, less what is not
	-- copied. (By their paths, should that ever not be so.)
	local all = ok and clone and clone:GetDescendants() or {}
	local twin = {}
	local lined, n, past = true, 0, 0
	for _, old in ipairs(original:GetDescendants()) do
		if past > 0 then
			past -= 1
		elseif not old.Archivable then
			past = #old:GetDescendants()
		else
			n += 1
			local new = all[n]
			if not new or new.ClassName ~= old.ClassName or new.Name ~= old.Name then
				lined = false
				break
			end
			twin[new] = old
		end
	end
	original.Archivable = archivable
	if held then held.Archivable = heldWas end
	if not ok or not clone then return nil end
	clone.Name = original.Name .. "_Ragdoll"
	if not lined or n ~= #all then
		local at = {}
		twin = {}
		for _, old in ipairs(original:GetDescendants()) do at[pathOf(old, original)] = old end
		for _, new in ipairs(all) do twin[new] = at[pathOf(new, clone)] end
	end

	-- WHAT IS ON IT. No scripts or animators, and no Highlight: a glow on the
	-- living body (Zombies' last zombie, a teammate's outline) is not the
	-- corpse's. Nor are eyes that glow (NPCLook.Eyes): they go out.
	--
	-- EVERY JOINT OUT FIRST, noted: a part placed while still jointed drags
	-- the rest of its assembly with it, so nothing would end up where it
	-- was drawn. The limbs' motors become ball joints below; every other
	-- joint (a held weapon's grip, an accessory's weld) holds again
	-- once each part is where it was.
	-- (One to something not copied -- the arm's grip on the gun -- just goes.)
	local root = clone:FindFirstChild("HumanoidRootPart")
	local stands, skin = outOfR6(clone)
	local skinRoot = skin and skin:FindFirstChild("HumanoidRootPart")
	local face = nil            -- the R6 head, if it is the one seen
	local parts, decals, motors, rigid = {}, {}, {}, {}
	local copied = {}
	for _, d in ipairs(all) do copied[d] = true end
	local function known(p)
		return copied[p] and p ~= skinRoot
	end
	if stands then
		for part in pairs(stands) do
			if part.Name == "Head" and part.Transparency < 1 then face = part end
		end
		-- What the R6 body wears is on the R15 one too.
		for _, d in ipairs(clone:GetChildren()) do
			if d:IsA("Accessory") or d:IsA("Humanoid") or d:IsA("CharacterMesh") or d:IsA("BodyColors") or d:IsA("Clothing") or d:IsA("ShirtGraphic") then
				for _, x in ipairs(d:GetDescendants()) do copied[x] = nil end
				d:Destroy()
			end
		end
	end
	for _, d in ipairs(all) do
		local kind = kindOf(d)
		if not d.Parent then
			-- (went with what it was on)
		elseif stands and stands[d] and d ~= face then
			-- (its joints are looked at below, whoever's they are; then it goes)
		elseif d == skinRoot then
			-- (nor this)
		elseif kind == "out" or d.Name == "GlacierEyes" then
			d:Destroy()
		elseif kind == "part" then
			if d ~= root then table.insert(parts, d) end
		elseif kind == "decal" then
			table.insert(decals, d)
		elseif kind == "motor" or kind == "joint" then
			local p0, p1 = d.Part0, d.Part1
			if not (known(p0) and known(p1)) then p0 = nil end
			if p0 and stands and (stands[p0] or stands[p1]) then
				-- Between two R6 limbs: gone with them. On one: on what stands for it.
				if not (stands[p0] and stands[p1]) and p0 ~= root and p1 ~= root then
					table.insert(rigid, { Part0 = stands[p0] or p0, Part1 = stands[p1] or p1 })
				end
				d:Destroy()
			elseif p0 and kind == "joint" and d.ClassName == "Weld" and p0 ~= root and p1 ~= root then
				-- Rigid as it is: let go of while things are placed, no more.
				d.Enabled = false
				table.insert(rigid, { Part0 = p0, Part1 = p1, weld = d })
			else
				if p0 then
					local entry = { Part0 = p0, Part1 = p1, C0 = d.C0, C1 = d.C1, Name = d.Name }
					if kind == "motor" then
						-- Each joint where the rig was built, not where a weapon's
						-- bodyOffset has moved it (LookPose writes those into the
						-- shoulders' C0): a dead body's arms join it at its shoulders,
						-- not in front of its chest.
						local built = twin[d] and LookPose.BaseC0 and LookPose.BaseC0(twin[d])
						if built and built ~= entry.C0 then entry.C0, entry.drawnC0 = built, entry.C0 end
					end
					if kind == "motor" and isLimb(p0) and isLimb(p1) then
						table.insert(motors, entry)
					elseif p0 ~= root and p1 ~= root then
						table.insert(rigid, entry)
					end
				end
				d:Destroy()
			end
		elseif kind == "weld" then
			local p0, p1 = d.Part0, d.Part1
			if stands and p0 and p1 then
				if stands[p0] and stands[p1] then p0 = nil end
				p0, p1 = stands[p0] or p0, stands[p1] or p1
			end
			if p0 and known(p0) and known(p1) and p0 ~= root and p1 ~= root then table.insert(rigid, { Part0 = p0, Part1 = p1 }) end
			d:Destroy()
		elseif kind == "rigid" then
			-- (What an avatar wears, now: an attachment on it held to one on the limb. One
			-- that is off holds nothing: a tail's, WornSway.)
			local a0, a1 = d.Attachment0, d.Attachment1
			local p0, p1 = a0 and a0.Parent, a1 and a1.Parent
			if not (d.Enabled and p0 and p1 and known(p0) and known(p1)) or p0 == root or p1 == root then
				d:Destroy()
			elseif stands and (stands[p0] or stands[p1]) then
				if not (stands[p0] and stands[p1]) then table.insert(rigid, { Part0 = stands[p0] or p0, Part1 = stands[p1] or p1 }) end
				d:Destroy()
			else
				d.Enabled = false
				table.insert(rigid, { Part0 = p0, Part1 = p1, weld = d })
			end
		end
	end
	if root then root:Destroy() end
	if stands then
		if face then
			face.Name = FACE
			table.insert(rigid, { Part0 = stands[face], Part1 = face })
		end
		if skinRoot then skinRoot:Destroy() end
		for part in pairs(stands) do
			if part ~= face then part:Destroy() end
		end
		for _, d in ipairs(skin:GetChildren()) do d.Parent = clone end
		skin:Destroy()
	end
	-- (What hung under something taken off has gone with it.)
	for i = #parts, 1, -1 do
		if not parts[i].Parent then table.remove(parts, i) end
	end
	if #parts == 0 then
		clone:Destroy()
		return nil
	end

	-- A limb with no joint to the torso (a body built of loose boxes) gets
	-- the standard R6 one, or it would fall away on its own.
	do
		local jointed = {}
		for _, m in ipairs(motors) do jointed[m.Part1] = true end
		-- (A weld between two limbs counts; a hat's weld to the head does not.)
		for _, r in ipairs(rigid) do
			if isLimb(r.Part0) and isLimb(r.Part1) then
				jointed[r.Part1] = true
				jointed[r.Part0] = true
			end
		end
		local torsoPart = clone:FindFirstChild("Torso")
		for _, j in ipairs(R6_JOINTS) do
			local limb = clone:FindFirstChild(j[3])
			if torsoPart and torsoPart:IsA("BasePart") and limb and limb:IsA("BasePart") and not jointed[limb] then
				table.insert(motors, { Part0 = torsoPart, Part1 = limb, C0 = j[4], C1 = j[5], Name = j[1] })
			end
		end
	end

	local totalMass = 0
	for _, d in ipairs(parts) do
		d.Anchored = true
		local as = twin[d]
		if as then d.CFrame = as.CFrame end
		if isLimb(d) then
			local size = d.Size
			totalMass = totalMass + size.X * size.Y * size.Z
		end
	end
	if totalMass <= 0 then totalMass = 14 end

	-- Arms drawn where a bodyOffset put them go back to where their
	-- shoulders really are, with everything hanging off them; their pose
	-- (the animation) is kept.
	do
		local links = {}
		local function link(a, b)
			links[a] = links[a] or {}
			links[b] = links[b] or {}
			table.insert(links[a], b)
			table.insert(links[b], a)
		end
		for _, m in ipairs(motors) do link(m.Part0, m.Part1) end
		for _, r in ipairs(rigid) do link(r.Part0, r.Part1) end
		for _, m in ipairs(motors) do
			if m.drawnC0 then
				local p0cf, p1cf = m.Part0.CFrame, m.Part1.CFrame
				local fixed = p0cf * m.C0 * m.drawnC0:Inverse() * p0cf:Inverse() * p1cf
				local delta = fixed * p1cf:Inverse()
				local seen = { [m.Part0] = true, [m.Part1] = true }
				local queue = { m.Part1 }
				while #queue > 0 do
					local part = table.remove(queue)
					part.CFrame = delta * part.CFrame
					for _, other in ipairs(links[part] or {}) do
						if not seen[other] then
							seen[other] = true
							table.insert(queue, other)
						end
					end
				end
			end
		end

		-- RELAX: the arms go limp the moment it dies. Drawn as they were,
		-- held out to aim, they fell with the body and ended pointing
		-- straight up off a body on its back -- a balance gravity cannot
		-- tip, held there by the joint's friction. They start RELAX of the
		-- way down to hanging, turned about the shoulder, with whatever
		-- hangs off them.
		local RELAX = 0.6
		for _, m in ipairs(motors) do
			local spec = JOINTS[m.Part1.Name]
			if spec and spec.arm and m.Part0.Parent and m.Part1.Parent then
				local p0cf, p1cf = m.Part0.CFrame, m.Part1.CFrame
				local hanging = p0cf * m.C0 * m.C1:Inverse()
				local pivot = p0cf:PointToWorldSpace(m.C0.Position)
				local turned = p1cf.Rotation:Lerp(hanging.Rotation, RELAX)
				local placed = CFrame.new(pivot) * turned * CFrame.new(-m.C1.Position)
				local delta = placed * p1cf:Inverse()
				local seen = { [m.Part0] = true, [m.Part1] = true }
				local queue = { m.Part1 }
				while #queue > 0 do
					local part = table.remove(queue)
					part.CFrame = delta * part.CFrame
					for _, other in ipairs(links[part] or {}) do
						if not seen[other] then
							seen[other] = true
							table.insert(queue, other)
						end
					end
				end
			end
		end
	end

	local torso = clone:FindFirstChild("Torso") or clone:FindFirstChild("UpperTorso")
	if torso then clone.PrimaryPart = torso end

	for _, d in ipairs(parts) do
		d.CanTouch = false
		d.CanQuery = true
		d.LocalTransparencyModifier = 0
		-- Not the part itself: a Humanoid switches its limbs' collision
		-- off. Each limb gets a collider of its own below.
		d.CanCollide = false
		if isLimb(d) then
			d.CastShadow = true
			d.Massless = false
			-- This limb's share of the body's weight, spread through its box.
			local size = d.Size
			local volume = math.max(size.X * size.Y * size.Z, 0.05)
			local density = math.clamp(SHARE[d.Name] * totalMass / volume, 0.05, 50)
			d.CustomPhysicalProperties = PhysicalProperties.new(density, 0.6, 0, 1, 100)
		else
			d.Massless = true
		end
	end
	for _, d in ipairs(decals) do d.LocalTransparencyModifier = 0 end

	-- The joints, at the pose the parts are in: limbs as the table says,
	-- the rest welded where they are.
	local friction = 2 * math.max(tonumber(Config.Values.avi_ragdoll_friction) or 1, 0)
	for _, m in ipairs(motors) do joinLimb(m, friction) end
	for _, r in ipairs(rigid) do
		if r.weld then
			r.weld.Enabled = true
		elseif r.Part0.Parent and r.Part1.Parent then
			local w = Instance.new("WeldConstraint")
			w.Part0, w.Part1 = r.Part0, r.Part1
			w.Parent = r.Part1
		end
	end
	-- A COLLIDER ON EACH LIMB, the limb's own size, invisible and welded to
	-- it: what meets the world. (The limb cannot: its Humanoid turns limbs'
	-- collision off, and leaves arms and legs through the floor.)
	local group = opts.limp == true and LIMP or DEAD
	if not groupReady(group) then group = nil end
	local colliders = {}
	for _, d in ipairs(parts) do
		if isLimb(d) then
			local c = Instance.new("Part")
			c.Name = "RagdollCollider"
			c.Size = d.Size
			-- The head as it looks: a ball the size of its mesh, not its box.
			local mesh = d.Name == "Head" and d:FindFirstChildOfClass("SpecialMesh")
			if mesh and (mesh.MeshType == Enum.MeshType.Head or mesh.MeshType == Enum.MeshType.Sphere) then
				local across = math.clamp(1.2 * mesh.Scale.Y / 1.25, 0.6, 2.4)
				c.Shape = Enum.PartType.Ball
				c.Size = Vector3.new(across, across, across)
			end
			c.CFrame = d.CFrame
			c.Transparency = 1
			c.CastShadow = false
			c.Anchored = true
			c.CanCollide = true
			c.CanQuery = false
			c.CanTouch = false
			c.Massless = true
			c.CustomPhysicalProperties = PhysicalProperties.new(1, 0.6, 0, 1, 100)
			if group then c.CollisionGroup = group end
			c.Parent = d
			local w = Instance.new("WeldConstraint")
			w.Part0, w.Part1 = d, c
			w.Parent = c
			colliders[d] = c
		end
	end
	-- THE GAME'S GRAVITY: each limb held up by the difference between
	-- Roblox's and the game's (kept up to date in Update).
	local lift = {}
	for limb in pairs(colliders) do
		local att = Instance.new("Attachment")
		att.Name = "RagdollLift"
		att.Parent = limb
		local vf = Instance.new("VectorForce")
		vf.Name = "RagdollLift"
		vf.Attachment0 = att
		vf.RelativeTo = Enum.ActuatorRelativeTo.World
		vf.ApplyAtCenterOfMass = true
		vf.Force = Vector3.zero
		vf.Parent = limb
		table.insert(lift, { force = vf, part = limb })
	end

	local function apart(a, b)
		local ca, cb = a and colliders[a], b and colliders[b]
		if ca and cb then
			local c = Instance.new("NoCollisionConstraint")
			c.Part0, c.Part1 = ca, cb
			c.Parent = ca
		end
	end
	-- Joined limbs overlap where they join, and the legs side by side.
	for _, m in ipairs(motors) do apart(m.Part0, m.Part1) end
	for _, pair in ipairs(APART) do
		apart(clone:FindFirstChild(pair[1]), clone:FindFirstChild(pair[2]))
	end
	-- And limbs that start inside each other: a two-handed aim crosses the
	-- arms in front of the chest. Left to collide, they are shoved apart
	-- the moment the body goes limp, then rest on each other, held out in
	-- front like a sleepwalker's.
	do
		local limbs = {}
		for limb in pairs(colliders) do table.insert(limbs, limb) end
		for i = 1, #limbs do
			for j = i + 1, #limbs do
				local a, b = colliders[limbs[i]], colliders[limbs[j]]
				if boxesOverlap(a.CFrame, a.Size, b.CFrame, b.Size, 0.08) then
					apart(limbs[i], limbs[j])
				end
			end
		end
	end
	if group then
		for _, d in ipairs(parts) do
			if not colliders[d] then pcall(function() d.CollisionGroup = group end) end
		end
	end

	-- The Humanoid stays (clothes are drawn through it) but does nothing.
	local hum = clone:FindFirstChildOfClass("Humanoid")
	if hum then
		pcall(function()
			hum.EvaluateStateMachine = false
			hum.PlatformStand = true
			hum.RequiresNeck = false
			hum.BreakJointsOnDeath = false
			hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
			hum.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
		end)
	end

	clone.Parent = Ragdoll.Folder()
	for _, d in ipairs(parts) do d.Anchored = false end
	for _, c in pairs(colliders) do c.Anchored = false end

	local rec = {
		original = original, model = clone, torso = torso, limp = opts.limp == true, group = group,
		lift = lift, liftFor = nil, colliders = {}, frozen = false, stillFor = 0,
		born = now(), dieAt = now() + math.max(tonumber(Config.Values.avi_ragdoll_time) or 10, 1),
		hidden = {}, conns = {}, fading = nil,
		fun = opts.limp ~= true and BodyFun.For(original) or nil,
	}
	if rec.fun then funny(rec) end
	for _, c in pairs(colliders) do table.insert(rec.colliders, c) end
	records[original], originals[clone] = rec, original
	table.insert(order, rec)
	for _, d in ipairs(parts) do partOwner[d] = rec end
	for _, c in pairs(colliders) do partOwner[c] = rec end
	hide(rec)

	Ragdoll.Lift(rec)

	-- Carrying on at the speed it had.
	local vel = (typeof(info.vel) == "Vector3" and info.vel or Vector3.zero) * pace()
	for d in pairs(colliders) do d.AssemblyLinearVelocity = vel end
	-- And a little swing on each arm, either way, so none stays balanced.
	for _, d in ipairs(clone:GetChildren()) do
		local spec = d:IsA("BasePart") and JOINTS[d.Name]
		if spec and spec.arm then
			d.AssemblyAngularVelocity = Vector3.new(math.random() - 0.5, math.random() - 0.5, math.random() - 0.5) * 5 * pace()
		end
	end
	-- The legs give (not under a blast, which throws it whole), then the
	-- blow itself.
	-- (Nor one that floats: it has nothing to fall over with.)
	if not info.blast and not (rec.fun and rec.fun.float) then buckle(rec, info.dir) end
	Ragdoll.Strike(rec, info)
	-- What the killing blow took off (Health.RagdollInfo's gore).
	if type(info.gore) == "table" then dismember(rec, info) end

	-- Alive again where it fell (a dummy's revive): the ragdoll goes at once.
	table.insert(rec.conns, original:GetAttributeChangedSignal("Dead"):Connect(function()
		if original:GetAttribute("Dead") ~= true and not rec.limp then Ragdoll.Remove(original, false) end
	end))

	-- Too many: the oldest fades.
	local max = math.max(math.floor(tonumber(Config.Values.avi_ragdoll_max) or 10), 1)
	local alive = 0
	for i = #order, 1, -1 do
		local r = order[i]
		if not r.fading and not r.limp then
			alive = alive + 1
			if alive > max then r.dieAt = math.min(r.dieAt, now()) end
		end
	end
	return rec
end

-- GORE (Health.RagdollInfo's gore: the parts the killing blow took off,
-- decided on the server so every screen sees the same body; cl_gore 0 shows
-- none of it). A head bursts and is gone, with whatever it wore; an arm or a
-- leg is torn free and thrown. Chunks fly, blood sprays from where it was
-- and splashes what is near.
local GIB_DARK = Color3.fromRGB(80, 8, 8)
local GIB_LIGHT = Color3.fromRGB(150, 40, 32)

local function gibs(at, dir, count, group, colour)
	local folderNow = Ragdoll.Folder()
	for _ = 1, count do
		local p = Instance.new("Part")
		p.Name = "Gib"
		local s = 0.22 + math.random() * 0.38
		p.Size = Vector3.new(s, s * (0.5 + math.random() * 0.7), s * (0.7 + math.random() * 0.5))
		p.Color = (colour or GIB_DARK):Lerp(GIB_LIGHT, math.random() * 0.45)
		p.Material = Enum.Material.SmoothPlastic
		p.CanQuery, p.CanTouch, p.CastShadow = false, false, false
		p.CFrame = CFrame.new(at + Vector3.new(math.random() - 0.5, math.random() - 0.5, math.random() - 0.5) * 0.5)
			* CFrame.Angles(math.random() * 6.3, math.random() * 6.3, math.random() * 6.3)
		if group then pcall(function() p.CollisionGroup = group end) end
		p.Parent = folderNow
		local out = dir + Vector3.new(math.random() - 0.5, 0.3 + math.random() * 0.9, math.random() - 0.5)
		p.AssemblyLinearVelocity = (out.Magnitude > 1e-3 and out.Unit or Vector3.yAxis) * (9 + math.random() * 14) * pace()
		p.AssemblyAngularVelocity = Vector3.new(math.random() - 0.5, math.random() - 0.5, math.random() - 0.5) * 20 * pace()
		task.delay(5 + math.random() * 4, function()
			if not p.Parent then return end
			TweenService:Create(p, TweenInfo.new(FADE_TIME), { Transparency = 1 }):Play()
			task.delay(FADE_TIME, function() p:Destroy() end)
		end)
	end
end

-- A spurt from a stump: a moment of blood thrown out along `dir`.
local function spurt(part, localPos, dir, colour)
	local att = Instance.new("Attachment")
	att.Name = "GoreSpurt"
	att.Position = localPos
	local look = part.CFrame:VectorToObjectSpace(dir)
	if look.Magnitude > 1e-3 then att.Axis = look.Unit end
	att.Parent = part
	local e = Instance.new("ParticleEmitter")
	e.Color = ColorSequence.new(colour or GIB_DARK)
	e.LightEmission = 0
	e.LightInfluence = 1
	e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.35), NumberSequenceKeypoint.new(1, 0.08) })
	e.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(1, 0.6) })
	e.Lifetime = NumberRange.new(0.35, 0.8)
	e.Speed = NumberRange.new(7, 14)
	e.SpreadAngle = Vector2.new(22, 22)
	e.Acceleration = Vector3.new(0, -workspace.Gravity * 0.5, 0)
	e.Drag = 1.5
	e.EmissionDirection = Enum.NormalId.Right   -- along the attachment's Axis
	e.Rate = 70
	local image = Gore.Image()
	if image then e.Texture = image end
	e.Parent = att
	e:Emit(18)
	task.delay(0.7, function() e.Enabled = false end)
	task.delay(2, function() att:Destroy() end)
end

-- What a head wore: an accessory hung on one of its attachments.
local function headWear(model, head)
	local out = {}
	for _, acc in ipairs(model:GetChildren()) do
		if acc:IsA("Accessory") then
			local handle = acc:FindFirstChild("Handle")
			local on = false
			if handle then
				for _, a in ipairs(handle:GetChildren()) do
					if a:IsA("Attachment") and head:FindFirstChild(a.Name) then on = true break end
				end
			end
			if on then table.insert(out, acc) end
		end
	end
	return out
end

dismember = function(rec, info)
	if not Gore.On() then return end
	local model, torso = rec.model, rec.torso
	if not (model and torso and torso.Parent) then return end
	local colour = Gore.ColourOf(rec.original)
	if not colour then return end   -- (a dummy, a turret: nothing to bleed)
	local push = typeof(info.dir) == "Vector3" and info.dir or Vector3.zero
	for _, name in ipairs(info.gore) do
		-- (An R15 arm or leg is three parts: it goes at the shoulder or hip, whole.)
		local part, limb = model:FindFirstChild(name), {}
		if not part and R15Skin.LIMBS[name] then part = model:FindFirstChild(R15Skin.LIMBS[name][1]) end
		if part then limb[part] = true end
		for _, other in ipairs(part and part.Name ~= name and R15Skin.LIMBS[name] or {}) do
			local p = model:FindFirstChild(other)
			if p then limb[p] = true end
		end
		if part and part:IsA("BasePart") and part:GetAttribute("GoreOff") ~= true then
			part:SetAttribute("GoreOff", true)
			if name == "Head" then
				-- Gone in a burst: its wear too, and the neck spurts.
				local at = part.Position
				for _, acc in ipairs(headWear(model, part)) do acc:Destroy() end
				local own = model:FindFirstChild(FACE)
				if own then own:Destroy() end
				part:Destroy()
				gibs(at, push * 0.6 + Vector3.new(0, 0.6, 0), 9, rec.group, colour)
				spurt(torso, Vector3.new(0, torso.Size.Y / 2, 0), torso.CFrame.UpVector, colour)
				Gore.BodyHit(at, push.Magnitude > 1e-3 and push or Vector3.new(0, -1, 0), 160)
				Gore.BodyHit(at, Vector3.new(0, -1, 0), 120)
			else
				-- Torn free: its joint gone, thrown out from the body.
				for _, d in ipairs(model:GetDescendants()) do
					if d:IsA("Constraint") and not d:IsA("NoCollisionConstraint") and not d:IsA("RigidConstraint") then
						local a0, a1 = d.Attachment0, d.Attachment1
						local on0, on1 = a0 and limb[a0.Parent] or false, a1 and limb[a1.Parent] or false
						if on0 ~= on1 then d:Destroy() end
					elseif d:IsA("JointInstance") and (limb[d.Part0] or false) ~= (limb[d.Part1] or false) and isLimb(d.Part0) and isLimb(d.Part1) then
						d:Destroy()       -- (what is worn on it goes with it)
					end
				end
				local out = part.Position - torso.Position
				out = out.Magnitude > 1e-3 and out.Unit or Vector3.yAxis
				local scale = math.max(tonumber(Config.Values.avi_ragdoll_force) or 1, 0.25) * pace()
				part:ApplyImpulse((out + push * 0.7 + Vector3.new(0, 0.6, 0)) * part.AssemblyMass * 22 * scale)
				part.AssemblyAngularVelocity = Vector3.new(math.random() - 0.5, math.random() - 0.5, math.random() - 0.5) * 14 * pace()
				local stump = torso.CFrame:PointToObjectSpace(part.Position)
				stump = Vector3.new(math.clamp(stump.X, -torso.Size.X / 2, torso.Size.X / 2),
					math.clamp(stump.Y, -torso.Size.Y / 2, torso.Size.Y / 2), 0)
				gibs(torso.CFrame:PointToWorldSpace(stump), out, 4, rec.group, colour)
				spurt(torso, stump, out, colour)
				Gore.BodyHit(part.Position, out, 130)
			end
		end
	end
end

-- FOR FUN (GlacierModules/BodyFun): what is on it as it falls.
funny = function(rec)
	if rec.fun.float then rec.dieAt = math.min(rec.dieAt, now() + FLOAT_FOR) end
	if rec.fun.disco then
		rec.glows = {}
		for _, d in ipairs(rec.model:GetDescendants()) do
			if d:IsA("BasePart") and d.Transparency < 0.95 then
				d.Material = Enum.Material.Neon
				if d:IsA("MeshPart") then d.TextureID = "" end
				table.insert(rec.glows, d)
			elseif d:IsA("SurfaceAppearance") or d:IsA("Shirt") or d:IsA("Pants") or d:IsA("ShirtGraphic") then
				d:Destroy()       -- (or it would be that and not the light that shows)
			elseif d:IsA("SpecialMesh") then
				d.TextureId = ""
			end
		end
	end
end

-- THE LEGS GIVE: the trunk is pushed over, high up, and the feet the other
-- way along the floor, so the body tips -- the way the blow sent it, or,
-- with no blow to go by, backward and a little to one side. A body that
-- only lost its joints folds straight down and stays sitting there.
buckle = function(rec, dir, strength)
	local torso = rec.torso
	if not (torso and torso.Parent) then return end
	strength = tonumber(strength) or 1
	local fall
	if typeof(dir) == "Vector3" then fall = Vector3.new(dir.X, 0, dir.Z) end
	if not fall or fall.Magnitude < 1e-3 then
		local back = -torso.CFrame.LookVector
		local side = torso.CFrame.RightVector * (math.random() * 2 - 1) * 0.5
		fall = Vector3.new(back.X + side.X, 0, back.Z + side.Z)
	end
	if fall.Magnitude < 1e-3 then fall = Vector3.new(0, 0, 1) end
	fall = fall.Unit
	local scale = math.max(tonumber(Config.Values.avi_ragdoll_force) or 1, 0.25) * strength * pace()
	local up = torso.CFrame.UpVector * (torso.Size.Y * 0.45)
	torso:ApplyImpulseAtPosition(fall * 6 * scale * torso.AssemblyMass, torso.Position + up)
	for _, name in ipairs({ "Right Leg", "Left Leg", "RightLowerLeg", "LeftLowerLeg" }) do
		local leg = rec.model:FindFirstChild(name)
		if leg and leg:IsA("BasePart") then
			local foot = leg.Position - leg.CFrame.UpVector * (leg.Size.Y * 0.45)
			leg:ApplyImpulseAtPosition(-fall * 3 * scale * leg.AssemblyMass, foot)
		end
	end
end

-- The killing blow (or any later push): the part it struck, at the point
-- it struck, by the damage; a blast throws every part.
function Ragdoll.Strike(rec, info)
	if not (rec and info and rec.model.Parent) then return end
	wake(rec)
	local dir = typeof(info.dir) == "Vector3" and info.dir or nil
	if not dir or dir.Magnitude < 1e-3 then return end
	dir = dir.Unit
	local scale = math.max(tonumber(Config.Values.avi_ragdoll_force) or 1, 0) * pace()
	local damage = math.max(tonumber(info.damage) or 30, 0)
	-- (Thrown for fun: up as well as away, or the floor would have it. A blast
	-- throws hard already.)
	local thrown = rec.fun and tonumber(rec.fun.knockback) or 1
	if thrown > 1 then dir = (dir + Vector3.new(0, 0.4, 0)).Unit end
	scale *= info.blast and math.min(thrown, 3) or thrown
	if info.blast then
		local dv = math.clamp(damage * 0.25, 8, 35) * scale
		local push = (dir + Vector3.new(0, 0.45, 0)).Unit * dv
		for _, d in ipairs(rec.model:GetDescendants()) do
			if d:IsA("BasePart") and not d.Massless then
				d:ApplyImpulse(push * d.AssemblyMass)
				d.AssemblyAngularVelocity = d.AssemblyAngularVelocity + Vector3.new(math.random() - 0.5, math.random() - 0.5, math.random() - 0.5) * 4 * pace()
			end
		end
		return
	end
	local part = (type(info.part) == "string" and (rec.model:FindFirstChild(info.part)
		or R15Skin.STRUCK[info.part] and rec.model:FindFirstChild(R15Skin.STRUCK[info.part]))) or rec.torso
	if not (part and part:IsA("BasePart")) then return end
	-- Where it struck, on this client's copy: the server's point is from
	-- its own rewound boxes, so it is used only if it is on the part.
	local at = typeof(info.at) == "Vector3" and info.at or part.Position
	if (at - part.Position).Magnitude > part.Size.Magnitude then at = part.Position end
	-- A round moves the BODY: its speed change is the whole body's (up to
	-- 4.5 studs/s), not the struck limb's -- a hand or a head given a
	-- torso's push would whip round and throw the body over with it. The
	-- limb takes a share at the point it was hit, never more than 8 studs/s
	-- of its own; the trunk takes the rest.
	if not rec.mass then
		local total = 0
		for _, d in ipairs(rec.model:GetDescendants()) do
			if d:IsA("BasePart") and not d.Massless then total += d:GetMass() end
		end
		rec.mass = math.max(total, 0.1)
	end
	local momentum = rec.mass * math.clamp(damage * 0.06, 0.6, 4.5) * scale
	if part == rec.torso or not rec.torso then
		part:ApplyImpulseAtPosition(dir * momentum, at)
		return
	end
	local onLimb = math.min(momentum * 0.4, part:GetMass() * 8 * scale)
	part:ApplyImpulseAtPosition(dir * onLimb, at)
	rec.torso:ApplyImpulse(dir * (momentum - onLimb))
end

-- A round passing through a ragdoll after death: pushed, a little.
-- GORE ON A CORPSE (sv_gore...): a shot to its head can take it, one to an
-- arm or leg that does enough that limb. Each screen's own -- its ragdolls
-- are its own. Not a living body gone limp, nor a player's unless
-- sv_gore_players.
local LIMB_NAMES = { ["Left Arm"] = true, ["Right Arm"] = true, ["Left Leg"] = true, ["Right Leg"] = true }
local function goreAllowed(rec)
	local V = Config.Values
	if V.sv_gore == false or V.sv_blood == false or V.cl_blood == false or rec.limp or rec.fading then return false end
	local parent = rec.original and rec.original.Parent
	if parent and string.match(parent.Name, "^%d+RawBody$") and V.sv_gore_players ~= true then return false end
	return true
end
local function corpseGore(rec, part, dir, damage)
	if not goreAllowed(rec) or part:GetAttribute("GoreOff") == true then return end
	local V = Config.Values
	local name = R15Skin.R6OF[part.Name] or part.Name
	if name == "Head" then
		if math.random() < math.clamp(tonumber(V.sv_gore_head) or 0.75, 0, 1) then
			dismember(rec, { gore = { "Head" }, dir = dir })
		end
	elseif LIMB_NAMES[name] and (tonumber(damage) or 0) >= (tonumber(V.sv_gore_limb_damage) or 25) then
		if math.random() < math.clamp(tonumber(V.sv_gore_limbs) or 0.5, 0, 1) then
			dismember(rec, { gore = { name }, dir = dir })
		end
	end
end

function Ragdoll.ShotThrough(from, to, damage)
	if not (folder and folder.Parent) or #order == 0 then return nil end
	local delta = to - from
	if delta.Magnitude < 1e-3 then return nil end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { folder }
	local hit = workspace:Raycast(from, delta, params)
	if not hit then return nil end
	local rec = partOwner[hit.Instance]
	if rec then
		Ragdoll.Strike(rec, { dir = delta.Unit, at = hit.Position, part = hit.Instance.Name, damage = (damage or 30) * 0.6 })
		corpseGore(rec, hit.Instance, delta.Unit, damage or 30)
	end
	return hit
end

-- A BLAST near the corpses (Player/Explosions): each within `radius` thrown
-- from it, harder the nearer -- and its limbs (and now and then its head)
-- torn off, likelier the nearer.
function Ragdoll.Blast(at, radius)
	if typeof(at) ~= "Vector3" or #order == 0 then return end
	radius = math.max(tonumber(radius) or 20, 1)
	local chance = math.clamp(tonumber(Config.Values.sv_gore_limbs) or 0.5, 0, 1)
	for _, rec in ipairs(table.clone(order)) do
		local torso = rec.torso
		if torso and torso.Parent and not rec.limp then
			local away = torso.Position - at
			local near = 1 - away.Magnitude / radius
			if near > 0 then
				local dir = away.Magnitude > 1e-3 and away.Unit or Vector3.yAxis
				Ragdoll.Strike(rec, { dir = dir, blast = true, damage = 60 + 140 * near })
				if goreAllowed(rec) then
					local gone = {}
					for name in pairs(LIMB_NAMES) do
						if math.random() < chance * near * 1.5 then table.insert(gone, name) end
					end
					if math.random() < chance * near * 0.6 then table.insert(gone, "Head") end
					if #gone > 0 then dismember(rec, { gore = gone, dir = dir }) end
				end
			end
		end
	end
end

-- One to lie down in its turn: now, or in one of the next few frames if others
-- have just died too (`first`: now, whatever). done(rec): as Become returns it;
-- nil too if it is gone by then.
local queue, frameNo, builtAt = {}, 0, -1
local function build(q)
	builtAt = frameNo
	local ok, rec = pcall(Ragdoll.Become, q.original, q.info)
	if not ok then
		warn("[Ragdoll] " .. tostring(rec))
		rec = nil
	end
	q.done(rec)
end
function Ragdoll.Soon(original, info, done, first)
	local q = { original = original, info = info, done = done }
	if first or #queue == 0 and frameNo ~= builtAt then
		build(q)
	else
		table.insert(queue, q)
	end
end

function Ragdoll.Of(original)
	return records[original]
end

-- The body a ragdoll lies there for, by its model.
function Ragdoll.Original(model)
	return originals[model]
end

function Ragdoll.IsRagdollPart(part)
	return partOwner[part] ~= nil
end

-- Where a ragdoll's trunk is now, or nil.
function Ragdoll.TorsoPosition(original)
	local rec = records[original]
	return rec and rec.torso and rec.torso.Parent and rec.torso.Position or nil
end

-- How fast its trunk is moving (studs/s, real time), and whether it has
-- settled (anchored where it lies: a sudden stop that is no impact).
function Ragdoll.TorsoVelocity(original)
	local rec = records[original]
	if not (rec and rec.torso and rec.torso.Parent) then return nil end
	return rec.torso.AssemblyLinearVelocity, rec.frozen == true
end

-- Gone: at once, or faded (fade true). The body it stood for shows again
-- if it is still there.
function Ragdoll.Remove(original, fade)
	local rec = records[original]
	if not rec then return end
	if fade then
		rec.dieAt = math.min(rec.dieAt, now())
		return
	end
	forget(rec)
	unhide(rec)
	if rec.model then rec.model:Destroy() end
end

-- Holds a ragdoll's limbs up by the gap between Roblox's gravity and the
-- game's, so it falls at sv_gravity (times host_timescale squared, as
-- everything else in the game does). Only rewritten when that gap moves.
function Ragdoll.Lift(rec)
	if not rec.lift then return end
	local scale = GameClock.Scale and GameClock.Scale() or 1
	local want = (tonumber(Config.Values.sv_gravity) or 72.7) * scale * scale
	if rec.fun and rec.fun.float then
		-- Up, at a drift: gravity that eases it to that and keeps it there.
		want = math.clamp((rec.torso.AssemblyLinearVelocity.Y - FLOAT_UP * scale) * 2 * scale, -30, 30)
	end
	if rec.over == nil then rec.over = UpsideDown.OfBody(rec.original) end
	if rec.over then want = -want end      -- (someone upside down falls up: UpsideDown)
	local gap = workspace.Gravity - want
	if rec.liftFor and math.abs(rec.liftFor - gap) < 0.01 then return end
	rec.liftFor = gap
	for _, entry in ipairs(rec.lift) do
		if entry.force.Parent and entry.part.Parent then
			entry.force.Force = Vector3.new(0, entry.part:GetMass() * gap, 0)
		end
	end
end

--=====================================================================
-- EVERY FRAME
--=====================================================================

function Ragdoll.Update(dt)
	local t = now()
	frameNo += 1
	if queue[1] then build(table.remove(queue, 1)) end
	for i = #order, 1, -1 do
		local rec = order[i]
		if not rec.model.Parent or not (rec.torso and rec.torso.Parent) then
			-- Fell out of the world (Roblox removes what falls too far).
			forget(rec)
			unhide(rec)
			if rec.model.Parent then rec.model:Destroy() end
		elseif not rec.limp and t >= rec.dieAt then
			if not rec.fading then
				rec.fading = t
				rec.base = {}
				for _, d in ipairs(rec.model:GetDescendants()) do
					if d:IsA("BasePart") or d:IsA("Decal") then
						local base = d.Transparency
						if base < 1 then rec.base[d] = base end
					end
				end
			end
			if rec.fun and rec.fun.float then Ragdoll.Lift(rec) end
			local a = math.floor(math.clamp((t - rec.fading) / FADE_TIME, 0, 1) * FADE_STEPS) / FADE_STEPS
			if a ~= rec.faded then
				rec.faded = a
				for inst, base in pairs(rec.base) do
					if inst.Parent then inst.Transparency = base + (1 - base) * a end
				end
			end
			if a >= 1 then
				forget(rec)
				-- The body it stood for stays hidden: it is dead and lying
				-- where the server left it.
				rec.model:Destroy()
			end
		else
			if rec.glows then
				-- Round the colours, each part a little behind the last.
				for n, part in ipairs(rec.glows) do
					if part.Parent then part.Color = Color3.fromHSV((t * 0.45 + n * 0.09) % 1, 0.85, 1) end
				end
			end
			if not rec.frozen and not GameClock.Paused() then
				Ragdoll.Lift(rec)
				local scale = math.max(GameClock.Scale and GameClock.Scale() or 1, 0.01)
				local fastest, spin = 0, 0
				for _, c in ipairs(rec.colliders) do
					if c.Parent then
						fastest = math.max(fastest, c.AssemblyLinearVelocity.Magnitude)
						spin = math.max(spin, c.AssemblyAngularVelocity.Magnitude)
					end
				end
				if fastest < SETTLE_SPEED * scale and spin < SETTLE_SPIN * scale then
					rec.stillFor = (rec.stillFor or 0) + dt * scale
				else
					rec.stillFor = 0
				end
				rec.age = (rec.age or 0) + dt * scale
				local since = rec.age - (rec.wokeAge or 0)
				-- STILL, BUT STANDING: a body that died against a wall, a window
				-- or the crowd round it -- its push over blocked -- would be
				-- settled on its feet. It is pushed over again instead, harder
				-- each time and a new way (UPRIGHT_PUSHES at most), and only
				-- settled once it is down.
				local upright = rec.torso.CFrame.UpVector.Y * (rec.over and -1 or 1) > 0.6
				if rec.fun and rec.fun.float then
					rec.stillFor = 0      -- (never at rest, never settled)
				elseif upright and since > 0.35 and rec.stillFor >= 0.2 and (rec.pushes or 0) < UPRIGHT_PUSHES
					and since <= SETTLE_MAX then
					rec.pushes = (rec.pushes or 0) + 1
					rec.stillFor = 0
					local a = math.random() * math.pi * 2
					buckle(rec, Vector3.new(math.cos(a), 0, math.sin(a)), 1.5 + rec.pushes * 0.75)
				elseif since > 1 and (rec.stillFor >= SETTLE_TIME or since > SETTLE_MAX) then
					settle(rec)
				end
			end
			if rec.original.Parent and t - (rec.lookedAt or 0) > REHIDE_EVERY then
				-- Kept hidden: other code may show a body again (a spectator
				-- camera putting a body back as it was).
				rec.lookedAt = t
				if t - (rec.hiddenAt or 0) > REHIDE_ALL or shown(rec) then hide(rec) end
			end
		end
	end
end

-- Every body on the ground gone, and what came off them (Player/MapClean). Not
-- somebody alive who has only gone limp. The body a ragdoll stood for stays
-- hidden for as long as it is dead: it would be standing there.
function Ragdoll.Clear()
	while queue[1] do build(table.remove(queue, 1)) end
	for i = #order, 1, -1 do
		local rec = order[i]
		if not rec.limp then
			forget(rec)
			local original = rec.original
			if original:GetAttribute("Dead") == true then
				original:GetAttributeChangedSignal("Dead"):Once(function() unhide(rec) end)
			else
				unhide(rec)
			end
			if rec.model.Parent then rec.model:Destroy() end
		end
	end
	for _, bit in ipairs(Ragdoll.Folder():GetChildren()) do
		if bit.Name == "Gib" then bit:Destroy() end
	end
end

-- Whose body is this ragdoll part from (a Player, or the model), for
-- anything that asks.
function Ragdoll.OwnerOf(part)
	local rec = partOwner[part]
	if not rec then return nil end
	local raw = rec.original.Parent
	local id = raw and tonumber(string.match(raw.Name, "^(%-?%d+)RawBody$"))
	return (id and Players:GetPlayerByUserId(id)) or rec.original
end

return Ragdoll
