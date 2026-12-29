	-- ModuleScript: Character
	local State = require(script.Parent.State)
	local LocalHide = require(script.Parent.LocalHide)
	local Knife = require(script.Parent.Knife)
	local CardHand = require(script.Parent.CardHand)
	local ArmsClear = require(script.Parent.ArmsClear)
	local Config = require(game:GetService("ReplicatedStorage"):WaitForChild("GlacierModules"):WaitForChild("Config"))
	local R15Skin = require(game:GetService("ReplicatedStorage"):WaitForChild("GlacierModules"):WaitForChild("R15Skin"))
	local Character = {}
	local Inventory = require(game.ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("Inventory"))
	local plr = game.Players.LocalPlayer
	-- Input.lua, module scope


	-- Everything Spawn does locally, MINUS the CreateBody/CreatePuppet requests.
	-- The server-driven path (Lifecycle ADOPT) builds the rig itself and then
	-- calls this; the client-driven path (Character.Spawn) requests the rig first
	-- and then calls the same function. Previously ADOPT inlined a partial copy of
	-- this, which is why a server-spawned player got a body but no weapons.
	function Character.Adopt(body, puppet)
		if not body then return false end
		puppet = puppet or body:WaitForChild("Puppet", 5)
		if not puppet then
			warn("[Character] Adopt: no Puppet under " .. body.Name)
			return false
		end

		body.CanCollide = false
		body.Anchored   = true

		local hum = puppet:FindFirstChild("Humanoid")
		if hum then
			hum:ChangeState(Enum.HumanoidStateType.Physics)
			hum:SetStateEnabled(Enum.HumanoidStateType.GettingUp, false)
			hum:SetStateEnabled(Enum.HumanoidStateType.Running, false)
			hum:SetStateEnabled(Enum.HumanoidStateType.RunningNoPhysics, false)
			hum:SetStateEnabled(Enum.HumanoidStateType.Freefall, false)
			hum:SetStateEnabled(Enum.HumanoidStateType.Jumping, false)
		end

		-- The hand-rolled animator/track block that used to live here is gone.
		-- Visuals.SetupPuppet loads State.tracks from AnimDefs the moment it sees
		-- a new puppet, so building a second set here only burned Animator slots
		-- against the 64-track cap and left orphaned tracks playing underneath.

		State.playerBody   = body
		State.playerPuppet = puppet
		-- A new body: alive again, so the viewmodel comes back. Here, not
		-- only in Spawn: a body the SERVER builds (a respawn, Entropy's) is
		-- adopted without going through Spawn.
		State.dead = false
		State.activeSlot   = State.activeSlot or Inventory.SLOT_PRIMARY

		if State.baseSize then body.Size = State.baseSize end
		if State.velocity then State.velocity = Vector3.zero end
		-- (A death mid-dive must not land the new body prone.)
		State.isDiving, State.diveHeld, State.diveRequested, State.padDuckDive, State.airDuck = false, false, false, false, false
		State.standJumpUntil = nil
		State.proneOnLanding, State.wasProne, State.fallHeld = false, false, false
		State.landFlat, State.hopGain = nil, 0
		-- (Nor crouched, on a ladder, off a jump pad or at the end of a knife's
		-- lunge; and where the last body was drawn is not where this one is.)
		State.isCrouching, State.isProne, State.isDucked, State.isProneStance = false, false, false, false
		State.duckFraction, State.duckLift, State.prevCrouchStance, State.isInStanceTransition = 0, 0, false, false
		State.onLadder, State.padFlight, State.lunge, State.isJumping, State.wantsStand = false, nil, nil, false, nil
		State.puppetRootCFrame, State.puppetBox = nil, nil

		workspace.CurrentCamera.CameraType = Enum.CameraType.Scriptable
		Character.UpdateVisibility()

		-- CLIENT-SIDE PREDICTION. A player with an executor can call this and
		-- issue themselves an AWP; WeaponServer still takes packet.weapon on
		-- trust. Move to a server InventorySync push before shipping.
		-- Inventory.ApplyLoadout(State, DEFAULT_LOADOUT)

		return true
	end

	-- Which parts are arms and which are legs, R6 and R15 alike.
	local ARM_PARTS = {
		["Left Arm"] = true, ["Right Arm"] = true,
		LeftUpperArm = true, LeftLowerArm = true, LeftHand = true,
		RightUpperArm = true, RightLowerArm = true, RightHand = true,
	}
	local LEG_PARTS = {
		["Left Leg"] = true, ["Right Leg"] = true,
		LeftUpperLeg = true, LeftLowerLeg = true, LeftFoot = true,
		RightUpperLeg = true, RightLowerLeg = true, RightFoot = true,
	}

	-- The thing in the body's hands (the server's equipped model on it).
	local function heldByPuppet(part, puppet)
		local node = part.Parent
		while node and node ~= puppet do
			if node:GetAttribute("IsEquippedWeapon") then return true end
			node = node.Parent
		end
		return false
	end

	-- Gear on the body (BodyGearServer): on a leg it is shown with the legs
	-- (a pistol on the thigh), anywhere else with the torso.
	local function gearOnLeg(part, puppet)
		local node = part.Parent
		while node and node ~= puppet do
			local on = node:GetAttribute("BodyGearOn")
			if on then return LEG_PARTS[on] == true end
			node = node.Parent
		end
		return false
	end

	-- WHAT YOU SEE OF YOURSELF. Third person, or sitting in a car (whose
	-- camera is always outside it): all of it. First person: what
	-- cl_firstPersonBody asks for -- legs, legs and arms, arms or nothing --
	-- with what is worn on those (a sword in the hand, a bracelet, a boot), and
	-- never the head or torso or anything on them, which the camera sits inside.
	-- The viewmodel is only drawn while something is held (Visuals), so with
	-- empty hands these ARE your arms, animated as the body is -- crouch
	-- included. While a viewmodel is on screen they give way to its hands;
	-- with the viewmodel set to "World only", the body holds the weapon in
	-- view instead.
	-- What each part of the body is, worked out when the body changes (a
	-- gun put in its hands, a hat on) rather than every frame: a camo puts
	-- up to six textures on every part of a gun, and walking all of them --
	-- and up each one's ancestors -- every frame was most of a frame's work.
	-- Only what it shows or hides marks it to be looked over again (a sound
	-- or a weld coming and going does not), and a gun in its hands being
	-- marked held after it arrived is noticed by its mark alone -- no
	-- looking the whole body over on a timer, which was a stutter. It is
	-- only written when what is shown changes.
	local seenBody = { puppet = nil, dirty = true, conns = {}, list = nil, effects = nil, key = nil, held = nil, limbs = {} }

	local function matters(d)
		-- (An accessory's joint: which limb it is on.)
		if d:IsA("JointInstance") or d:IsA("RigidConstraint") then
			local on = d.Parent and d.Parent.Parent
			return on ~= nil and on:IsA("Accessory")
		end
		return d:IsA("BasePart") or d:IsA("Decal") or d:IsA("Model") or LocalHide.IsEffect(d)
	end
	local function watchBody(puppet)
		for _, c in ipairs(seenBody.conns) do c:Disconnect() end
		seenBody.conns = {
			puppet.DescendantAdded:Connect(function(d) if matters(d) then seenBody.dirty = true end end),
			puppet.DescendantRemoving:Connect(function(d) if matters(d) then seenBody.dirty = true end end),
		}
		seenBody.puppet = puppet
		seenBody.dirty = true
	end

	local function lookOver(puppet)
		local list, effects = {}, {}
		for _, child in ipairs(puppet:GetDescendants()) do
			if child:IsA("BasePart") and child.Name ~= "HumanoidRootPart" then
				local role, on
				if child:FindFirstAncestorOfClass("Accessory") then
					on = R15Skin.WornOn(child)
					role = on and (ARM_PARTS[on.Name] and "arm" or LEG_PARTS[on.Name] and "leg") or "hat"
				elseif heldByPuppet(child, puppet) or ARM_PARTS[child.Name] then
					role = "arm"
				elseif LEG_PARTS[child.Name] or gearOnLeg(child, puppet) then
					role = "leg"
				else
					role = "core"   -- head, torso
				end
				table.insert(list, { child, role, limb = ARM_PARTS[child.Name] == true and role == "arm", worn = on ~= nil and role == "arm" })
			elseif child:IsA("Decal") and child.Name == "face" then
				table.insert(list, { child, "face" })
			elseif child:IsA("Decal") then
				-- A decal or texture (a camo's on the gun in its hands, a
				-- shirt's logo) is hidden with its part: it has its own
				-- modifier, and stays drawn when only the part's is set. Its
				-- part comes before it in the list, so is already set.
				table.insert(list, { child, "decal" })
			elseif LocalHide.IsEffect(child) then
				table.insert(effects, child)
			end
		end
		seenBody.list, seenBody.effects = list, effects
	end

	function Character.UpdateVisibility()
		local puppet = State.playerPuppet
		if not puppet then return end

		local mode = math.floor(tonumber(Config.cl_firstPersonBody) or 0)
		local showLegs = mode == 1 or mode == 2
		local showArms = mode == 2 or mode == 3
		local holding = State.currentWeaponStats ~= nil
		local vmMode = tonumber(Config.cl_showViewmodelMode) or 0
		if holding and vmMode == 0 then
			showArms = false          -- the viewmodel's hands
		elseif holding and vmMode == 2 then
			showArms = true           -- world only: the body holds it in view
		end
		-- The knife out, on arms of its own (Player/Knife): not these as well.
		if Knife.HidesArms() then showArms = false end
		-- (Nor a card's: Player/CardHand.)
		if CardHand.Out() then showArms = false end

		-- The menu's shot (MenuCam) circles you from outside: all of you, solid.
		local whole = State.isThirdPerson or State.inVehicle == true or State.menuShot == true
		-- See-through while it is in the way in third person (Visuals,
		-- updateSelfFade): this much, on everything drawn.
		local fade = (State.isThirdPerson and State.inVehicle ~= true and State.menuShot ~= true)
			and (tonumber(State.selfFade) or 0) or 0
		fade = math.floor(fade * 50 + 0.5) / 50   -- in steps too small to see

		if seenBody.puppet ~= puppet then watchBody(puppet) end
		-- What its hands hold, and whether that is marked held yet.
		local holdingNow = puppet:FindFirstChild("Holding")
		local held = holdingNow and (holdingNow:GetAttribute("IsEquippedWeapon") and "held" or "not") or "none"
		local relook = seenBody.dirty or not seenBody.list or held ~= seenBody.held
		if relook then
			seenBody.dirty = false
			seenBody.held = held
			lookOver(puppet)
		end
		-- Your own arms right at your eyes, in first person: not drawn (ArmsClear).
		local now = os.clock()
		local dt = math.min(now - (seenBody.at or now), 0.1)
		seenBody.at = now
		local limbs = seenBody.limbs
		table.clear(limbs)
		if showArms and not whole then
			for _, e in ipairs(seenBody.list) do
				if e.limb and e[1].Transparency < 1 then table.insert(limbs, e[1]) end
			end
		end
		local came = seenBody.whole ~= whole
		local clear = ArmsClear.Body(limbs, dt, came)
		seenBody.whole = whole
		local key = (whole and "w" or "-") .. (showArms and "a" or "-") .. (showLegs and "l" or "-") .. fade .. "/" .. clear
		-- (And what is on them: gone with them, or by itself.)
		if showArms and not whole then
			for _, e in ipairs(seenBody.list) do
				if e.worn then
					e.clear = math.max(clear, e[1].Transparency < 1 and ArmsClear.Worn(e[1], e, dt, came or e.clear == nil) or 0)
					key = key .. "/" .. e.clear
				end
			end
		end
		if relook or key ~= seenBody.key then
			seenBody.key = key
			local shown = whole and fade or 0
			local show = { hat = whole, arm = whole or showArms, leg = whole or showLegs, core = whole }
			for _, e in ipairs(seenBody.list) do
				local inst, role = e[1], e[2]
				if role == "face" then
					e.seen = whole and fade or 1
					inst.LocalTransparencyModifier = e.seen
				elseif role == "decal" then
					local part = inst.Parent
					if part and part:IsA("BasePart") then
						e.seen = part.LocalTransparencyModifier
						inst.LocalTransparencyModifier = e.seen
					end
				else
					e.base = show[role] and (whole and shown or e.limb and clear or e.worn and e.clear or 0) or 1
					e.seen = e.base
					inst.LocalTransparencyModifier = e.base
				end
			end
		end
		-- From outside, whatever of you is right at the camera -- an arm swung past it, a
		-- hat -- by itself, however see-through the rest is.
		local eye = workspace.CurrentCamera.CFrame.Position
		local root = puppet.PrimaryPart
		local near = State.isThirdPerson and State.inVehicle ~= true and State.menuShot ~= true
			and Config.cl_nearview == true and root ~= nil and (root.Position - eye).Magnitude < 6 + (tonumber(Config.avi_fadeoutdist_third) or 0)
		if near or seenBody.near then
			seenBody.near = near
			for _, e in ipairs(seenBody.list) do
				local inst, role = e[1], e[2]
				if role == "face" or role == "decal" then
					local part = inst.Parent
					if part and part:IsA("BasePart") and e.seen ~= part.LocalTransparencyModifier then
						e.seen = part.LocalTransparencyModifier
						inst.LocalTransparencyModifier = e.seen
					end
				else
					local want = math.max(e.base or 0, near and ArmsClear.Part(inst, eye) or 0)
					if want ~= e.seen then
						e.seen = want
						inst.LocalTransparencyModifier = want
					end
				end
			end
		end
		-- A trail, particles, a beam, a GUI, fire: hidden with the part it
		-- hangs from (Player/LocalHide) -- the knife's trail and a gun's own
		-- effects were drawn off your hidden body too. Every frame: few, and
		-- the server may turn one back on.
		for _, effect in ipairs(seenBody.effects) do
			LocalHide.WithPart(effect)
		end
	end

	function Character.Spawn()
		game.ReplicatedStorage.GlacierRemotes.CreateBody:FireServer()
		local body = workspace:WaitForChild(plr.UserId..'RawBody')
		body.Parent = workspace
		--body.CustomPhysicalProperties = PhysicalProperties.new(0, 0, 0, 0, 0)
		body.CanCollide = false
		body.Anchored = true

		game.ReplicatedStorage.GlacierRemotes.CreatePuppet:FireServer()
		local puppet = workspace:WaitForChild(plr.UserId..'RawBody'):WaitForChild("Puppet")
		puppet.Parent = body

		local attachment = Instance.new("Attachment", body)
		

		local hum = puppet:FindFirstChild("Humanoid")
		if hum then
			hum:ChangeState(Enum.HumanoidStateType.Physics)
			hum:SetStateEnabled(Enum.HumanoidStateType.GettingUp, false)
			hum:SetStateEnabled(Enum.HumanoidStateType.Running, false)
			hum:SetStateEnabled(Enum.HumanoidStateType.RunningNoPhysics, false)
			hum:SetStateEnabled(Enum.HumanoidStateType.Freefall, false)
			hum:SetStateEnabled(Enum.HumanoidStateType.Jumping, false)

			local animator = hum:FindFirstChildOfClass("Animator") or Instance.new("Animator", hum)
			local anims = {
				Idle = Instance.new("Animation"), Walk = Instance.new("Animation"),
				Sprint = Instance.new("Animation"), CrouchIdle = Instance.new("Animation"),
				CrouchWalk = Instance.new("Animation"),
			}

			-- The same poses every body uses (AnimDefs.PUPPET): one place to
			-- change an animation, not two that drift apart.
			local AnimDefs = require(game:GetService("ReplicatedStorage"):WaitForChild("GlacierModules"):WaitForChild("AnimDefs"))
			for name, anim in pairs(anims) do
				local def = AnimDefs.PUPPET[name]
				anim.AnimationId = def and tostring(def.id) or ""
			end

			State.tracks = {
				Idle = animator:LoadAnimation(anims.Idle), Walk = animator:LoadAnimation(anims.Walk),
				Sprint = animator:LoadAnimation(anims.Sprint), CrouchIdle = animator:LoadAnimation(anims.CrouchIdle),
				CrouchWalk = animator:LoadAnimation(anims.CrouchWalk),
			}

			State.currentTrack = State.tracks.Idle
			State.currentTrack:Play()
		end

		State.playerBody = body
		State.playerPuppet = puppet
		body.Size = State.baseSize
		workspace.CurrentCamera.CameraType = Enum.CameraType.Scriptable
		print("baseSize:", State.baseSize, "-> probeRadius:", math.max(math.min(State.baseSize.X, State.baseSize.Z)/2 - 0.05, 0.05))
	Character.UpdateVisibility()
	
	
		
		warn("SPAWNED!")
		return Character.Adopt(body, puppet)
	end

	return Character