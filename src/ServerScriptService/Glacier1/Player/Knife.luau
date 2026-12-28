-- ModuleScript: Knife
-- Parent: Player
--
-- THE KNIFE, for the quick melee (+melee; Player/Weapons starts it): the gun
-- goes down out of view, a knife comes up in your right hand, slashes
-- across, and goes away again.
--
--   * sv_melee_knife names the knife: a weapon (Base's "Bayonet") whose
--     model is held and whose Melee animation -- else its Fire -- plays on a
--     second pair of arms (the `viewmodel` rig, dressed as yours are). A
--     player's MeleeKnife attribute (a game mode's) is theirs instead, and
--     the knife's `meleeDamage` is what it does (MeleeServer).
--   * No animation on it: its own model, swung by the slash done here
--     (a SWIPE, or a STAB when you lunge; below). Not installed at all: a knife built
--     here, of boxes, and the same slash. Nothing to set up either way.
--   * THE SAME WHATEVER IS IN YOUR HANDS, in every mode and with none: a gun,
--     nothing, or a melee weapon -- that one goes down with the rest and is
--     the blade that comes up. Only a weapon with a Melee animation of its own
--     swings that instead (a rifle butt, say).
--   * Empty-handed, the arms you see are your body's (Character): out of sight
--     while the knife is out (Knife.HidesArms).
--
-- THE LUNGE, as Call of Duty has it: something to hit in front of you, in
-- sight, past arm's reach but within sv_melee_lunge studs -- you are carried
-- at it (State.lunge; Player/Physics) at sv_melee_lunge_speed, the view
-- drawn onto it, and the blade lands when you get there, or when the lunge
-- runs out. The server is told it was a lunge and allows that reach
-- (MeleeServer).
--
-- Others see the swing as a stab of the right arm (BodyPose's Stab act,
-- set by MeleeServer) with a knife in the hand.

local Knife = {}

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Content = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("Content"))   -- GlacierAssets / GlacierContent
local CollectionService = game:GetService("CollectionService")

local Config = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("Config"))
local ItemRegistry = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("ItemRegistry"))
local AssetId = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("AssetId"))
local HandHeld = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("HandHeld"))
local KnifeTrail = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("KnifeTrail"))
local Glacier = require(ReplicatedStorage:WaitForChild("Glacier"))
local State = require(script.Parent:WaitForChild("State"))
local FreeLook = require(script.Parent:WaitForChild("FreeLook"))

local plr = Players.LocalPlayer
local GRIP_ATT = "RightGripAttachment"
local TAGS = { "TrainingDummy", "AimAssistTarget" }

-- THE SWING, in seconds: the knife comes up (DRAW), and once it lands the
-- slash goes through (SLASH) and the knife goes away (AWAY).
local DRAW, SLASH, AWAY = 0.09, 0.14, 0.2
-- How long the hit waits with no lunge: the blade on its way.
local HIT_AFTER = 0.1
-- The longest a lunge carries you, and how near it stops (studs, eye to chest).
local LUNGE_MAX = 0.28
local LUNGE_CONE = math.cos(math.rad(25))

-- THE BUILT-IN MOTION. `arms`: where the arms are, in the view's own space
-- (x right, y up, z back). `point` and `edge`: where the BLADE points and
-- which way its cutting edge faces, in the view's space too -- the knife is
-- turned at the hand to match, whatever its model (its trail's tip and base
-- say where it points; its thinnest side, its flat; KnifeEdgeFlip on its
-- model, which side is the edge). `wrist`: the turn at the hand used when a
-- knife has no tip and base to aim by (the arm's own space: -Y along it, X
-- to the right, Z down).
local REST = { arms = CFrame.new(0.3, -1.4, 0.4) * CFrame.Angles(math.rad(-50), math.rad(10), 0),
	wrist = CFrame.identity }
-- THE SWIPE (no lunge): from the right, across to the left and a little
-- down, the blade pointing at what it cuts and its EDGE LEADING the cut.
local SWIPE_EDGE = Vector3.new(-1, -0.3, 0.1)
local SWIPE_FROM = { arms = CFrame.new(0.35, 0.2, 0.05) * CFrame.Angles(math.rad(6), math.rad(-22), math.rad(-12)),
	wrist = CFrame.Angles(math.rad(10), 0, math.rad(35)),
	point = Vector3.new(0.55, 0.15, -1), edge = SWIPE_EDGE }
local SWIPE_TO = { arms = CFrame.new(-0.45, -0.15, -0.3) * CFrame.Angles(math.rad(-6), math.rad(70), math.rad(18)),
	wrist = CFrame.Angles(math.rad(-5), math.rad(20), math.rad(-30)),
	point = Vector3.new(-0.7, -0.2, -1), edge = SWIPE_EDGE }
-- THE STAB (a lunge): drawn well back in the middle, held there while you
-- are carried in, then driven DEEP straight ahead, edge down, held a
-- moment, and away.
local STAB_FROM = { arms = CFrame.new(0.05, -0.1, 0.75) * CFrame.Angles(math.rad(4), math.rad(32), 0),
	wrist = CFrame.Angles(math.rad(6), 0, 0),
	point = Vector3.new(0.05, 0.05, -1), edge = Vector3.new(0, -1, 0) }
local STAB_TO = { arms = CFrame.new(-0.05, -0.05, -1.7) * CFrame.Angles(math.rad(2), math.rad(36), 0),
	wrist = CFrame.identity,
	point = Vector3.new(0, -0.06, -1), edge = Vector3.new(0, -1, 0) }
local STAB_IN, STAB_HOLD = 0.1, 0.12

local function blend(a, b, k)
	local out = { arms = a.arms:Lerp(b.arms, k), wrist = a.wrist:Lerp(b.wrist, k) }
	-- Where it points: between the two; with one (to and from rest), that one.
	if a.point and b.point then
		out.point, out.edge = a.point:Lerp(b.point, k), a.edge:Lerp(b.edge, k)
	else
		out.point, out.edge = b.point or a.point, b.edge or a.edge
	end
	return out
end

local arms = nil       -- the second pair of arms, made once per knife
local armsFor = nil    -- the knife they were made for ("built": the boxes)
local track = nil      -- the knife's own animation on them, when it has one
local wrist = nil      -- how the built-in motion turns the knife at the hand
local trail = nil      -- the streak off its blade (ReplicatedStorage.GlacierModules.KnifeTrail)
local aim = nil        -- how to point its blade: { hand, K0, L } (aimFor)

local function smooth(x)
	x = math.clamp(x, 0, 1)
	return x * x * (3 - 2 * x)
end

-- Nothing to bump into, and KEPT that way: a Humanoid makes its rig's Torso
-- and Head solid again, and solid parts in your own head would push you out
-- through walls (Player/Physics also ignores the camera's children now).
local function strip(model)
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("BasePart") then
			d.CanCollide, d.CanQuery, d.CanTouch = false, false, false
			d.CastShadow, d.Massless = false, true
			d:GetPropertyChangedSignal("CanCollide"):Connect(function()
				if d.CanCollide then d.CanCollide = false end
			end)
			d:GetPropertyChangedSignal("CanQuery"):Connect(function()
				if d.CanQuery then d.CanQuery = false end
			end)
		end
	end
end

-- The knife weapon, if there is one installed.
-- The melee weapon in your hands (`held`), else yours (the MeleeKnife
-- attribute a game mode gives you: Zombies' map knife, a knife off a wall),
-- else everyone's (sv_melee_knife). The server's say is the same: knifeOf in
-- MeleeServer.
local function knifeClass(held)
	held = ItemRegistry.BladeOf(held)
	if held then return held end
	local own = plr:GetAttribute("MeleeKnife")
	return ItemRegistry.KnifeClass((type(own) == "string" and own ~= "") and own or Config.sv_melee_knife)
end

-- Its swing: Melee, else Fire (a knife's fire is its slash).
local function animOf(class)
	local ok, s = pcall(ItemRegistry.Stats, class)
	local anims = ok and type(s) == "table" and s.viewmodelAnims
	local def = type(anims) == "table" and (anims.Melee or anims.Fire)
	if type(def) == "table" and not AssetId.IsBlank(def.id) then return def end
	if (type(def) == "string" or type(def) == "number") and not AssetId.IsBlank(def) then return { id = def } end
	return nil
end

-- THE BUILT-IN KNIFE: a handle in the fist and a blade on along the arm --
-- boxes, to be replaced by a real knife (sv_melee_knife) when there is one.
local function buildBlade(hand, parent)
	local function piece(name, size, offset, colour, material)
		local p = Instance.new("Part")
		p.Name = name
		p.Size = size
		p.Color = colour
		p.Material = material
		p.CFrame = hand.CFrame * offset
		local weld = Instance.new("Weld")
		weld.Part0, weld.Part1, weld.C0 = hand, p, offset
		weld.Parent = p
		p.Parent = parent
		return p, weld
	end
	local welds = {}
	for _, spec in ipairs({
		{ "KnifeHandle", Vector3.new(0.2, 0.5, 0.24), CFrame.new(0, -1.15, -0.05), Color3.fromRGB(35, 32, 30), Enum.Material.SmoothPlastic },
		{ "KnifeGuard", Vector3.new(0.12, 0.07, 0.42), CFrame.new(0, -1.42, -0.05), Color3.fromRGB(70, 70, 74), Enum.Material.Metal },
		{ "KnifeBlade", Vector3.new(0.04, 1, 0.2), CFrame.new(0, -1.95, 0), Color3.fromRGB(185, 190, 196), Enum.Material.Metal },
	}) do
		local p, weld = piece(spec[1], spec[2], spec[3], spec[4], spec[5])
		table.insert(welds, { weld = weld, base = spec[3] })
		if spec[1] == "KnifeBlade" then
			-- Its trail's two points: the tip and a third of the way back.
			local tip = Instance.new("Attachment")
			tip.Name = KnifeTrail.TIP
			tip.Position = Vector3.new(0, -0.5, 0)
			tip.Parent = p
			local base = Instance.new("Attachment")
			base.Name = KnifeTrail.BASE
			base.Position = Vector3.new(0, -0.15, 0)
			base.Parent = p
		end
	end
	return welds
end

-- HOW TO POINT A KNIFE'S BLADE, worked out once: its blade (base to tip)
-- and its edge, in its held part's own space (`ref`), and how that part sits
-- on the hand with no turn (`K0`). Place then turns it so the blade points
-- and the edge faces where the motion says. nil: no tip and base to go by.
local function aimFor(model, ref, hand, K0)
	local tip, base = KnifeTrail.Find(model)
	if not (tip and base and ref) then return nil end
	local along = tip.WorldPosition - base.WorldPosition
	if along.Magnitude < 1e-3 then return nil end
	local a = ref.CFrame:VectorToObjectSpace(along.Unit)
	-- Its flat: the thinnest side of the part the tip is on.
	local blade = tip.Parent
	local flat = Vector3.new(1, 0, 0)
	if blade and blade:IsA("BasePart") then
		local s = blade.Size
		local world = blade.CFrame.RightVector
		if s.Y < s.X and s.Y <= s.Z then world = blade.CFrame.UpVector
		elseif s.Z < s.X and s.Z < s.Y then world = blade.CFrame.LookVector end
		flat = ref.CFrame:VectorToObjectSpace(world)
	end
	local n = flat - a * flat:Dot(a)
	if n.Magnitude < 1e-3 then return nil end
	n = n.Unit
	-- The edge: across the blade, in its flat -- the side that faces down as
	-- the model lies (a knife is kept edge down), unless KnifeEdgeFlip.
	local e = n:Cross(a).Unit
	if ref.CFrame:VectorToWorldSpace(e).Y > 0 then e = -e end
	if model:GetAttribute("KnifeEdgeFlip") == true then e = -e end
	return { hand = hand, K0 = K0, L = CFrame.fromMatrix(Vector3.zero, a, e) }
end

-- A PAIR OF ARMS of its own, from the same rig as yours, ready to be placed
-- by its torso: the knife's, and the card's (Player/CardHand). nil: no rig.
local function bareRig(name)
	local template = Content.Find("viewmodel")
	if not template then return nil end
	local rig = template:Clone()
	HandHeld.Strip(rig)
	rig.Name = name
	local animate = rig:FindFirstChild("Animate")
	if animate then animate:Destroy() end
	rig.PrimaryPart = rig.PrimaryPart or rig:FindFirstChild("Torso")
	if not rig.PrimaryPart then
		rig:Destroy()
		return nil
	end
	local hum = rig:FindFirstChildOfClass("Humanoid")
	if hum then
		hum.EvaluateStateMachine = false
		hum.RequiresNeck = false
		hum.BreakJointsOnDeath = false
		hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
		hum.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
		if not hum:FindFirstChildOfClass("Animator") then Instance.new("Animator").Parent = hum end
	end
	for _, d in ipairs(rig:GetDescendants()) do
		if d:IsA("BasePart") then d.Anchored = false end
	end
	rig.PrimaryPart.Anchored = true
	return rig
end
Knife.Rig, Knife.Strip = bareRig, strip

-- THE ARMS, from the same rig as yours: holding the knife weapon (and ready
-- to play its swing), or holding the built-in one with the arm straight out.
local function build(class, def)
	local key = (class or "built") .. (def and "+anim" or "")
	if arms and armsFor == key and arms.PrimaryPart then return arms end
	if arms then arms:Destroy() end
	arms, armsFor, track, wrist, trail = nil, nil, nil, nil, nil
	aim = nil

	local rig = bareRig("KnifeArms")
	if not rig then return nil end
	local torso, hand = rig.PrimaryPart, rig:FindFirstChild("Right Arm")
	if not hand then
		rig:Destroy()
		return nil
	end
	local hum = rig:FindFirstChildOfClass("Humanoid")

	-- The knife weapon's own model, held as it holds it -- with its own
	-- animation, or (none) the built-in slash: held as a weapon is, it lies
	-- along the arm, so with the arm out ahead it points ahead.
	local held = false
	if class then
		local model = ItemRegistry.HeldModel(class)
		local armGrip = hand:FindFirstChild(GRIP_ATT)
		if model and armGrip then
			local blade = model:Clone()
			blade.Name = "Knife"
			blade.Parent = rig
			local handle = ItemRegistry.HandleOf(blade)
			if handle then
				ItemRegistry.HoldTogether(blade, handle)
				local c1, handleName = ItemRegistry.GripFor(class, handle, armGrip.CFrame, "viewmodel", Config.cl_holdlike)
				if handleName and not blade:FindFirstChild(handleName, true) then handle.Name = handleName end
				local grip = Instance.new("Motor6D")
				grip.Name = "WeaponGrip"
				grip.Part0, grip.Part1 = hand, handle
				grip.C0, grip.C1 = armGrip.CFrame, c1
				grip.Parent = hand
				held = true
				-- The built-in motion turns it here, at the hand: the whole
				-- knife, whatever hangs off its held part.
				wrist = { joint = grip }
				-- (Where the hand holds it, in the knife's own place as it
				-- lies now: the joint has not moved it to the hand yet.)
				trail = KnifeTrail.Make(blade, (handle.CFrame * c1).Position)
				aim = aimFor(blade, handle, hand, (grip.C0 * grip.C1:Inverse()).Rotation)
			else
				blade:Destroy()
			end
		end
	end
	if held and def then
		local animator = hum and hum:FindFirstChildOfClass("Animator")
		local id = AssetId.Resolve(def.id)
		if animator and id then
			local anim = Instance.new("Animation")
			anim.AnimationId = id
			local ok, t = pcall(animator.LoadAnimation, animator, anim)
			if ok and t then
				t.Looped = false
				pcall(function() t.Priority = Enum.AnimationPriority.Action4 end)
				track = t
			end
		end
	end
	if not track then
		-- THE BUILT-IN SLASH: the knife's own model if it has one to hold,
		-- else the box knife; the arm straight out ahead and only it shown.
		if not held then
			wrist = { welds = buildBlade(hand, rig), pivot = Vector3.new(0, -1, 0) }
			trail = KnifeTrail.Make(rig, hand.CFrame.Position)
			local bladePart = rig:FindFirstChild("KnifeBlade")
			if bladePart then aim = aimFor(rig, bladePart, hand, CFrame.identity) end
		end
		local shoulder = torso:FindFirstChild("Right Shoulder")
		if shoulder and shoulder:IsA("JointInstance") then
			shoulder.C0 = shoulder.C0 * CFrame.Angles(0, 0, math.rad(90))
		end
		for _, name in ipairs({ "Head", "Torso", "Left Arm", "Left Leg", "Right Leg" }) do
			local part = rig:FindFirstChild(name)
			if part and part:IsA("BasePart") then part.LocalTransparencyModifier = 1 end
		end
		for _, d in ipairs(rig:GetDescendants()) do
			if d:IsA("Decal") and d.Parent and d.Parent.Name == "Head" then d.Transparency = 1 end
		end
	end
	strip(rig)
	arms, armsFor = rig, key
	return rig
end

-- Dressed as your own arms are (the viewmodel's shirt and colours).
local function dress(rig)
	local from = State.viewmodel
	if not from then return end
	for _, className in ipairs({ "Shirt", "Pants", "BodyColors" }) do
		local src = from:FindFirstChildWhichIsA(className)
		local have = rig:FindFirstChildWhichIsA(className)
		if have then have:Destroy() end
		if src then src:Clone().Parent = rig end
	end
end
Knife.Dress = dress

--=====================================================================
-- THE LUNGE
--=====================================================================

local sight = RaycastParams.new()
sight.FilterType = Enum.RaycastFilterType.Exclude

-- The nearest thing to hit in front of you, in sight, within lunge reach.
local function lungeTarget(eye, look)
	local reach = tonumber(Config.sv_melee_lunge) or 0
	if reach <= (tonumber(Config.sv_melee_range) or 5) then return nil end
	local ignore = {}
	local list = table.pack(State.playerBody, State.playerPuppet, State.viewmodel, arms,
		workspace.CurrentCamera, workspace:FindFirstChild("BulletFX"))
	for i = 1, list.n do
		if list[i] then table.insert(ignore, list[i]) end
	end
	sight.FilterDescendantsInstances = ignore

	local best, bestDist = nil, math.huge
	local function consider(model, root)
		if model:GetAttribute("Dead") == true or model:GetAttribute("Downed") == true then return end
		local chest = model:FindFirstChild("Torso") or model.PrimaryPart or root
		if not (chest and chest:IsA("BasePart")) then return end
		local to = chest.Position - eye
		local dist = to.Magnitude
		if dist < 0.5 or dist > reach + 1 or dist >= bestDist then return end
		if math.abs(to.Y) > 4 then return end   -- not one on the floor above or below
		if to.Unit:Dot(look) < LUNGE_CONE then return end
		local hit = workspace:Raycast(eye, to, sight)
		if hit and not (hit.Instance:IsDescendantOf(model) or (root and (hit.Instance == root
			or hit.Instance:IsDescendantOf(root)))) then
			return
		end
		best, bestDist = { model = model, chest = chest }, dist
	end
	for _, other in ipairs(Players:GetPlayers()) do
		if other ~= plr and not Glacier.SameSide(plr, other) then
			local body = workspace:FindFirstChild(other.UserId .. "RawBody")
			local puppet = body and body:FindFirstChild("Puppet")
			if puppet then consider(puppet, body) end
		end
	end
	for _, tag in ipairs(TAGS) do
		for _, model in ipairs(CollectionService:GetTagged(tag)) do
			if model:IsA("Model") and model:IsDescendantOf(workspace) then
				-- Not a friend (a companion soldier; one on your team).
				local friend = model:GetAttribute("NPCPeaceful") == true or Glacier.SameSide(plr, model)
				-- An NPC's puppet hangs off its hull: a hit on that is a hit on it.
				local hull = model.Parent
				if not friend then consider(model, (hull and hull:IsA("BasePart")) and hull or nil) end
			end
		end
	end
	return best, bestDist
end

--=====================================================================
-- THE SWING
--=====================================================================

-- A swing starts: `s` the held weapon's stats and `held` its class (nil:
-- empty hands), `land(lunged)` what to do when the blade lands
-- (Player/Weapons sends it to the server).
function Knife.Start(s, land, held)
	local now = State.gameTime or 0
	local cam = workspace.CurrentCamera
	local own = s and s.viewmodelAnims and s.viewmodelAnims.Melee
	local pull = not own
	local swing = { start = now, pull = pull, land = land }

	if pull then
		local class = knifeClass(held)
		local def = class and animOf(class)
		local rig = build(class, def)
		if rig then
			dress(rig)
			if track then
				pcall(track.Stop, track, 0)
				pcall(track.Play, track, 0.05)
				swing.animLength = (track.Length and track.Length > 0) and track.Length or 0.6
			end
		else
			swing.pull = false
		end
	end

	-- A lunge, if there is something to lunge at -- measured from your own
	-- eyes, not the camera (in third person it is well behind you).
	local body = State.playerBody
	local eye = body and body.Position + Vector3.new(0, State.eyeHeight or State.currentCamHeight or 1.5, 0)
	local look = State.aimX and FreeLook.Look() or cam and cam.CFrame.LookVector
	local target, dist = nil, nil
	if eye and look and not State.isDowned and not State.isProne and not State.noclip then
		target, dist = lungeTarget(eye, look)
	end
	local range = tonumber(Config.sv_melee_range) or 5
	if target and dist > range * 0.8 then
		local speed = math.max(tonumber(Config.sv_melee_lunge_speed) or 40, 5)
		local flat = Vector3.new(target.chest.Position.X - eye.X, 0, target.chest.Position.Z - eye.Z)
		if flat.Magnitude > 0.1 then
			swing.target = target
			swing.lungeUntil = now + math.min(LUNGE_MAX, (dist - range * 0.6) / speed + 0.05)
			State.lunge = { vel = flat.Unit * speed, untilTime = swing.lungeUntil }
		end
	end
	if not swing.target then swing.hitAt = now + HIT_AFTER end
	State.knife = swing
	-- The gun waits until the knife is away.
	State.meleeUntil = (swing.lungeUntil or swing.hitAt) + SLASH + AWAY * 0.5
	return swing
end

local function landNow(swing, now)
	if swing.landedAt then return end
	swing.landedAt = now
	-- Stopped where it got you, not sliding on past.
	if State.lunge then
		local v = State.velocity
		if v then State.velocity = Vector3.new(v.X * 0.25, v.Y, v.Z * 0.25) end
	end
	State.lunge = nil
	State.meleeUntil = math.max(State.meleeUntil or 0, now + SLASH + AWAY * 0.5)
	if swing.land then task.spawn(swing.land, swing.target ~= nil, swing.pull) end
end

local lastClock = nil

-- Every frame (Player/Weapons): the lunge carried on or ended, the blade
-- landed when it is time, the view drawn onto what you lunge at.
function Knife.Update(dt)
	local clock = os.clock()
	dt = dt or (lastClock and clock - lastClock) or 0
	lastClock = clock
	-- Your own body's knife (MeleeServer puts one in its hand for everyone
	-- else) is not seen from behind your own eyes.
	local puppet = State.playerPuppet
	-- In its right hand (MeleeServer): looked for there, not through the
	-- whole body and the camo'd gun it holds, every frame.
	local rightArm = puppet and puppet:FindFirstChild("Right Arm")
	local own = rightArm and rightArm:FindFirstChild("GlacierKnife")
	if own then
		local hide = State.isThirdPerson and 0 or 1
		for _, d in ipairs(own:GetDescendants()) do
			if d:IsA("BasePart") or d:IsA("Decal") then d.LocalTransparencyModifier = hide end
		end
		if own:IsA("BasePart") then own.LocalTransparencyModifier = hide end
	end
	local swing = State.knife
	if swing and (not State.playerBody or State.dead) then
		Knife.Cancel()
		return
	end
	if not swing then
		if arms and arms.Parent then arms.Parent = nil end
		return
	end
	local now = State.gameTime or 0
	if not swing.landedAt then
		if swing.target then
			local chest = swing.target.chest
			local body = State.playerBody
			local eye = body and body.Position + Vector3.new(0, State.eyeHeight or State.currentCamHeight or 1.5, 0)
			local range = tonumber(Config.sv_melee_range) or 5
			local gone = not (chest and chest.Parent) or swing.target.model:GetAttribute("Dead") == true
			if gone or not eye or now >= (swing.lungeUntil or 0) or (chest.Position - eye).Magnitude <= range * 0.6 then
				landNow(swing, now)
			elseif State.faceX then
				-- (The camera loose: you turn to it, the view does not.)
				local to = chest.Position - eye
				local lunge = State.lunge
				local flat = math.sqrt(to.X * to.X + to.Z * to.Z)
				if lunge and flat > 0.1 then lunge.vel = Vector3.new(to.X / flat, 0, to.Z / flat) * lunge.vel.Magnitude end
			elseif dt and dt > 0 then
				-- The view drawn onto it, quickly: a lunge you can't miss by
				-- looking a little off.
				local to = chest.Position - eye
				local flat = math.sqrt(to.X * to.X + to.Z * to.Z)
				local yaw = math.deg(math.atan2(-to.X, -to.Z))
				local pitch = math.deg(math.atan2(to.Y, flat))
				local k = 1 - math.exp(-14 * dt)
				local dy = (yaw - (State.cameraX or 0) + 180) % 360 - 180
				State.cameraX = (State.cameraX or 0) + dy * k
				State.cameraY = (State.cameraY or 0) + (pitch - (State.cameraY or 0)) * k
				-- Keep it going the way it is now.
				local lunge = State.lunge
				if lunge and flat > 0.1 then
					lunge.vel = Vector3.new(to.X / flat, 0, to.Z / flat) * lunge.vel.Magnitude
				end
			end
		elseif now >= (swing.hitAt or now) then
			landNow(swing, now)
		end
	end
	-- Done with: away, and nothing left to show.
	local over = swing.landedAt and now >= swing.landedAt + SLASH + AWAY
	if over and (not swing.animLength or now >= swing.start + swing.animLength) then
		State.knife = nil
	end
end

-- YOUR BODY'S OWN ARMS in first person (what you see of yourself with empty
-- hands): away while the knife's are out, and until the body's own swing is
-- over -- it stabs along for everyone else (MeleeServer), and would be seen
-- at it as the knife went.
function Knife.HidesArms()
	if State.knife and State.knife.pull then return true end
	local puppet = State.playerPuppet
	local act = puppet and puppet:GetAttribute("PoseAct")
	return act == "Swipe" or act == "Stab"
end

-- Cancelled (a death, a vehicle): no lunge, nothing shown.
function Knife.Cancel()
	State.knife = nil
	State.lunge = nil
	if arms then arms.Parent = nil end
end

-- WHERE THE ARMS ARE THIS FRAME (Visuals, with the view's own place:
-- camera and viewmodel offset). Returns how far down the gun goes (0..1).
function Knife.Place(base)
	local swing = State.knife
	local cam = workspace.CurrentCamera
	if not (base and swing and swing.pull and arms and arms.PrimaryPart and cam) then
		if arms and arms.Parent then arms.Parent = nil end
		return 0
	end
	local now = State.gameTime or 0
	local t = now - swing.start
	-- The gun: down out of the way at once, back up as the knife goes.
	local dip = smooth(t / 0.08)
	local landed = swing.landedAt
	if landed then
		dip = dip * (1 - smooth((now - landed - SLASH - AWAY * 0.4) / 0.15))
	end

	-- WHERE IT IS: its own animation does the moving; else the built-in --
	-- a swipe, or a stab when you lunged -- up while it waits to land,
	-- through when it does, then away.
	local pose = nil
	local cutting = false
	if not track then
		local stab = swing.target ~= nil
		local from, to = stab and STAB_FROM or SWIPE_FROM, stab and STAB_TO or SWIPE_TO
		if not landed then
			pose = blend(REST, from, smooth(t / DRAW))
		else
			local u = now - landed
			if stab then
				if u < STAB_IN then
					pose, cutting = blend(from, to, smooth(u / STAB_IN)), true
				elseif u < STAB_IN + STAB_HOLD then
					pose, cutting = to, true
				else
					pose = blend(to, REST, smooth((u - STAB_IN - STAB_HOLD) / AWAY))
				end
			elseif u < SLASH then
				pose, cutting = blend(from, to, smooth(u / SLASH)), true
			else
				pose = blend(to, REST, smooth((u - SLASH) / AWAY))
			end
		end
	else
		-- (Its trail through the middle of its animation.)
		local length = swing.animLength or 0.6
		cutting = t > length * 0.2 and t < length * 0.6
	end
	local rel = pose and pose.arms or CFrame.identity
	-- The arms first, so the hand is where it is this frame.
	if arms.Parent ~= cam then arms.Parent = cam end
	arms:PivotTo(base * rel)
	if pose and wrist then
		local R = pose.wrist
		-- POINTED: the blade where the motion says, its edge leading.
		if aim and pose.point and aim.hand.Parent then
			local A = base:VectorToWorldSpace(pose.point.Unit)
			local E = base:VectorToWorldSpace(pose.edge)
			E = E - A * E:Dot(A)
			if E.Magnitude > 1e-3 then
				local W = CFrame.fromMatrix(Vector3.zero, A, E.Unit) * aim.L:Inverse()
				R = aim.hand.CFrame.Rotation:Inverse() * W * aim.K0:Inverse()
			end
		end
		if wrist.joint and wrist.joint.Parent then
			-- About the hand, in the arm's own axes: the grip's C0 is there.
			local rg = wrist.joint.C0.Rotation
			wrist.joint.Transform = rg:Inverse() * R * rg
		elseif wrist.welds then
			local about = CFrame.new(wrist.pivot) * R * CFrame.new(-wrist.pivot)
			for _, w in ipairs(wrist.welds) do
				if w.weld.Parent then w.weld.C0 = about * w.base end
			end
		end
	end
	if trail and trail.Parent then trail.Enabled = cutting end
	return dip
end

return Knife
