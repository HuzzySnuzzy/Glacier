-- ModuleScript: Visuals  (R6)
-- Third-person puppet, camera, first-person viewmodel, and remote puppets.
--
-- Animation replication is STATE-based, not event-based: the current
-- locomotion state rides along in the PuppetSync packet that already fires
-- every frame. A dropped packet then costs one frame instead of leaving a
-- puppet stuck in the wrong animation until its next state change.
-- AnimationSync carries only genuine one-shots (Jump, Fire, Reload).
--
-- RECOIL: Visuals is a pure CONSUMER. It reads State.recoilViewPunch, which
-- Weapons.PreRender publishes earlier in the same frame, and never computes,
-- scales, or writes recoil itself. It also never reads the recoil cvars --
-- view_ratio and view_punch_extra are already folded in upstream, and applying
-- them a second time here would square the scaling.
--
-- FRAME ORDER (set in Player):
--   Weapons.PreRender(dt)   -- publishes State.recoilViewPunch
--   Visuals.Update(dt)      -- builds the camera from it
--   Weapons.Update(dt)      -- fire/reload state machine

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Content = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("Content"))   -- GlacierAssets / GlacierContent
local KeyframeSequenceProvider = game:GetService("KeyframeSequenceProvider")

local Config   = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("Config"))
local AnimDefs = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("AnimDefs"))
local R15Skin = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("R15Skin"))
local HandHeld = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("HandHeld"))
local AssetId = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("AssetId"))
local State    = require(script.Parent.State)
local Sounds   = require(script.Parent.Sounds)
local Water    = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("Water"))
local ViewBob  = require(script.Parent.ViewBob)
local ViewSway = require(script.Parent.ViewSway)
local Flinch   = require(script.Parent.Flinch)
local Suppression = require(script.Parent.Suppression)
local SlowMotionFX = require(script.Parent:WaitForChild("SlowMotionFX"))
local ExplosionFX = require(script.Parent.Explosions)
local Inventory = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("Inventory"))
local WeaponRegistry = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("WeaponRegistry"))
local Shells = require(script.Parent:WaitForChild("Shells"))
local LazyTracks = require(script.Parent:WaitForChild("LazyTracks"))
local ItemRegistry = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("ItemRegistry"))
local LookPose = require(script.Parent.LookPose)
local BodyPose = require(script.Parent.BodyPose)
local Knife = require(script.Parent.Knife)
local CardHand = require(script.Parent.CardHand)
-- Held in view by its module's say, not in the hand (a shield): Player/ViewHold.
local ViewHold = require(script.Parent.ViewHold)
local LocalHide = require(script.Parent.LocalHide)
local WallPush = require(ReplicatedStorage.GlacierModules:WaitForChild("WallPush"))
local ArmsClear = require(script.Parent:WaitForChild("ArmsClear"))
local EyeHeight = require(script.Parent.EyeHeight)
local Lying = require(script.Parent.Lying)
local Flip = require(script.Parent:WaitForChild("Flip"))
local FootGround = require(script.Parent:WaitForChild("FootGround"))
local ZoomCam = require(script.Parent:WaitForChild("ZoomCam"))

local cam = workspace.CurrentCamera

local AnimationSync    = (ReplicatedStorage:FindFirstChild("GlacierRemotes") or ReplicatedStorage):WaitForChild("AnimationSync", 10)
local EquipWeaponEvent = (ReplicatedStorage:FindFirstChild("GlacierRemotes") or ReplicatedStorage):WaitForChild("EquipWeaponEvent", 10)

if not AnimationSync then
	warn("[Visuals] AnimationSync missing -- one-shots will not replicate.")
end

local Visuals = {}

--=====================================================================
-- CONSTANTS
--=====================================================================

local GRIP_PART   = "Right Arm"
local GRIP_ATT    = "RightGripAttachment"
local GRIP_OFFSET = Vector3.new(0, -1, 0)

local vmParts = {}
local vmConnections = {}
local puppetOneShot = nil

local function cacheViewmodelParts(vm)
	for _, c in ipairs(vmConnections) do c:Disconnect() end
	table.clear(vmConnections)
	table.clear(vmParts)

	for _, d in ipairs(vm:GetDescendants()) do
		if d:IsA("BasePart") then
			d.CanCollide = false
			table.insert(vmParts, d)
			table.insert(vmConnections,
				d:GetPropertyChangedSignal("CanCollide"):Connect(function()
					if d.CanCollide then d.CanCollide = false end
				end))
		end
	end
end

local function renderPosition(body)
	local cur, prev = State.curBodyPos, State.prevBodyPos
	if not (cur and prev) or State.snapRender then
		State.snapRender = false
		return body.Position
	end
	return prev:Lerp(cur, State.tickAlpha)
end

--=====================================================================
-- STAIR SMOOTHING  (Source: C_BasePlayer::SmoothViewOnStairs)
--=====================================================================
-- A step is climbed in ONE physics tick: the hull is lifted by up to
-- sv_stepsize, and on the way down ground-stick drops it the same way. Right
-- for the hull, wrong for the eye -- a 1.6-stud jolt per stair, up and down,
-- is the bounce. So the camera alone trails it: on the ground, a change in
-- height goes into stairLag instead of the view, and the lag is paid back at
-- no less than cl_smoothstairs_speed (Source's 150 units/s), faster the
-- further behind it is. A gentle ramp rises slower than that and is followed
-- exactly. Jumps, landings, ladders, noclip and crouching add nothing; a lag
-- already running when one starts is finished, not dropped.
--
-- View only, as in Source: shots and use traces still start at the true eye.
local stairLag = 0          -- studs the eye trails the body (negative: below)
local stairLastY = nil
local stairWasEligible = false

Flip.OnTurn(function() stairLastY = nil end)

local function smoothStairs(y, dt, bodyScale, snapped)
	if Config.cl_smoothstairs == false or snapped or not stairLastY then
		stairLag, stairLastY, stairWasEligible = 0, y, false
		return 0
	end

	local dy = y - stairLastY
	stairLastY = y

	local step = (Config.sv_stepsize or 1.63) * bodyScale
	local eligible = State.isGrounded and not State.onLadder and not State.noclip
		and not State.isInStanceTransition
	-- Grounded this frame and the last, and no more than a step or two: one
	-- slow frame can span two ticks, but anything bigger is a teleport.
	if eligible and stairWasEligible and math.abs(dy) <= step * 2 then
		stairLag -= dy
	end
	stairWasEligible = eligible

	-- A long, fast staircase settles where catching up matches the climb
	-- (about a step behind at full run); the clamp is only a backstop.
	local maxLag = step * 1.5
	stairLag = math.clamp(stairLag, -maxLag, maxLag)

	local mag = math.abs(stairLag)
	if mag > 0 then
		local speed = math.max(Config.cl_smoothstairs_speed or 13.6,
			(Config.cl_smoothstairs_rate or 16) * mag)
		mag = math.max(mag - speed * dt, 0)
		stairLag = (stairLag < 0) and -mag or mag
	end
	return stairLag
end
--=====================================================================
-- PUBLIC STATE
--=====================================================================

Visuals.currentPuppet      = nil
Visuals.renderedPuppetSlot = -1
Visuals.renderedVmSlot     = -1
Visuals.renderedPuppetRev  = -1 
Visuals.renderedVmRev      = -1
Visuals.puppetGripAtt      = nil

-- Hysteresis band. Without the gap, Walk/Idle flaps during friction decay.
Visuals.moveThreshold      = 0.5   -- stop moving below this
Visuals.moveThresholdHigh  = 1.5   -- start moving above this
Visuals.lastMoving         = false

-- STUDS PER SECOND, not per frame. Weapons feeds this straight into
-- Recoil.inaccuracy against weapon.accuracy.maxSpeed, so the unit matters:
-- per-frame values would make the movement penalty round to nothing.
Visuals.lastSpeed          = 0
Visuals.lastSpeedSource    = "none"

-- Read by CustomController and sent in the PuppetSync packet.
Visuals.lastTargetState    = "Idle"
Visuals.lastAnimSpeed      = 1

-- Set by Player to Weapons.OnEquipped. A direct require would be circular
-- (Weapons already requires Visuals), and without this the recoil index and
-- ammo state survive a weapon switch.
Visuals.onWeaponEquipped   = nil


--=====================================================================
-- HELPERS
--=====================================================================

local function statsFor(name)
	return WeaponRegistry.Stats(name)
end

local warned = {}
local function warnOnce(key, msg, ...)
	if warned[key] then return end
	warned[key] = true
	warn("[Visuals] " .. msg:format(...))
end

function Visuals.ResetWarnings()
	warned = {}
end

local function getAnimator(model)
	if not model then return nil end
	local holder = model:FindFirstChildOfClass("Humanoid")
		or model:FindFirstChildOfClass("AnimationController")
	if not holder then return nil end

	local animator = holder:FindFirstChildOfClass("Animator")
	if not animator then
		animator = Instance.new("Animator")
		animator.Parent = holder
	end
	return animator
end

local function trackAlive(track)
	return track ~= nil and typeof(track) == "Instance" and track:IsA("AnimationTrack")
end

-- Base (unscaled) speed per track, so a timescale change can re-derive the
-- correct rate without the caller re-supplying it.
local baseSpeed = {}
-- An animation's own playback rate, from its def (`speed` in AnimDefs):
-- every rate set on the track is multiplied by it, so a run authored fast
-- can be slowed in one place for every body that plays it.
local playRate = setmetatable({}, { __mode = "k" })
local cameIn = {}          -- [asset id] = true: seen to load

local function safePlay(track, fade, key)
	if not trackAlive(track) then return false end
	local ok, err = pcall(track.Play, track, fade or 0.15)
	if not ok then
		warnOnce("play_" .. tostring(key), "Play failed on %s: %s", tostring(key), tostring(err))
		return false
	end
	-- One-shots (Fire, Reload, Equip) never call safeSpeed, so they'd play at
	-- real time. Cycle tracks get overwritten by the safeSpeed call that
	-- follows, so this is harmless there.
	baseSpeed[track] = baseSpeed[track] or (playRate[track] or 1)
	pcall(track.AdjustSpeed, track, baseSpeed[track] * (State.timeScale or 1))
	return true
end

local function safeStop(track, fade)
	if not trackAlive(track) then return end
	pcall(track.Stop, track, fade or 0.15)
end

local function safeSpeed(track, speed)
	if not trackAlive(track) then return end
	local base = (speed or 1) * (playRate[track] or 1)
	baseSpeed[track] = base
	pcall(track.AdjustSpeed, track, base * (State.timeScale or 1))
end

-- One animation's track, or nil: none given, or one that will not load.
local function loadTrack(animator, name, def, defaultPriority)
	-- NORMALISED, not merely validated. A bare number is what the Toolbox
	-- and the URL bar give you, so it is what people write; rejecting it
	-- as malformed was technically true and no help at all.
	-- `content` is a copy made here at runtime (armsOnly, below), whose
	-- rbxtemp:// id is not an asset id and is used as it is.
	local assetId = def.content or AssetId.Resolve(def.id)

	-- Deliberate stub; skip silently.
	if def.content == nil and AssetId.IsBlank(def.id) then return nil end
	if not assetId then
		warnOnce("malformed_" .. name,
			"Unusable AnimationId for '%s': %s -- expected an asset id, " ..
			"a number, or a roblox.com link", name, tostring(def.id))
		return nil
	end
	local anim = Instance.new("Animation")
	anim.AnimationId = assetId
	local ok, track = pcall(animator.LoadAnimation, animator, anim)
	if not (ok and track) then
		warnOnce("load_" .. name, "LoadAnimation failed for '%s' (%s): %s",
			name, assetId, tostring(track))
		return nil
	end
	if def.looped ~= nil then track.Looped = def.looped end
	pcall(function() track.Priority = def.priority or defaultPriority end)
	if tonumber(def.speed) then playRate[track] = math.max(tonumber(def.speed), 0) end

	if not cameIn[assetId] then
		task.delay(5, function()
			if not trackAlive(track) then return end
			if track.Length == 0 then
				warnOnce("badasset_" .. name,
					"'%s' (%s) never loaded -- wrong owner, deleted asset, or restricted.",
					name, assetId)
			else
				cameIn[assetId] = true
			end
		end)
	end
	return track
end

local function loadTrackSet(animator, defs, defaultPriority)
	local out = {}
	if not (animator and defs) then return out end
	for name, def in pairs(defs) do out[name] = loadTrack(animator, name, def, defaultPriority) end
	return out
end

-- Another body's: each loaded when it first plays (Player/LazyTracks).
local function lazyTrackSet(animator, defs, defaultPriority, loaded)
	local ids = {}
	for _, def in pairs(defs) do
		-- (A copy made here, armsOnly's, is here already.)
		local id = not (def.content or AssetId.IsBlank(def.id)) and AssetId.Resolve(def.id)
		if id then table.insert(ids, id) end
	end
	LazyTracks.Warm(ids)
	return LazyTracks.New(defs, function(name, def) return loadTrack(animator, name, def, defaultPriority) end, loaded)
end

-- THE IDLE, HELD ON ITS FIRST FRAME (IdleHeld): what the arms do while you
-- aim. Aiming only brings the gun to the middle; it is turned as the arms
-- hold it, so an idle that goes on breathing and swaying turned it off the
-- line. A second track of the same animation, stopped at its start, so that
-- going to it and back is a fade like any other.
local function holdIdle(animator, set)
	local idle = set and set.Idle
	if not (animator and trackAlive(idle) and idle.Animation) then return end
	local ok, held = pcall(animator.LoadAnimation, animator, idle.Animation)
	if not (ok and held) then return end
	held.Looped = true
	held.Priority = idle.Priority
	baseSpeed[held] = 0   -- (kept at every play and timescale)
	set.IdleHeld = held
end

--=====================================================================
-- THE WEAPON LAYER DRIVES THE ARMS, AND ONLY THE ARMS
--=====================================================================
-- The third-person rig plays its weapon's poses (by default the first-person
-- ones, avi_weaponanims) on top of the stance underneath. Those poses
-- key the TORSO -- a viewmodel moves its whole arm rig by the root -- and at
-- Action2 they beat the stance. Holding anything therefore stood the torso
-- back up while a crouch still bent the legs: no visible crouch, and the
-- feet a stud off the floor. With empty hands there is no weapon layer,
-- which is why crouching only ever worked with nothing in them.
--
-- So each weapon pose is copied once, at runtime, with everything that
-- belongs to the stance taken out: the root, the torso, the head and the
-- legs. What is left is the arms and whatever hangs off them (the gun's grip
-- joint). A pose that is only there to hold an arm under it stays, at weight
-- 0, which is how an animation says "not keyed". avi_armsonly 0 plays
-- the poses whole, as before.
local masked = {}     -- [asset id] = masked content id | false (could not be copied)
local maskReason = {} -- [asset id] = why the copy failed
local maskWaiters = {} -- [asset id] = { callback, ... } while a copy is being made
-- Making a copy is Studio's alone (RegisterKeyframeSequence): in a live
-- game, or a test session Roblox does not count as Studio, it fails for
-- every pose. The first such failure is said once and sets this; after it
-- no copy is tried and nothing more is said -- the poses play whole.
local masksUnavailable = nil

local function isStancePose(name)
	return name == "HumanoidRootPart" or name == "Torso" or name == "UpperTorso"
		or name == "LowerTorso" or name == "Head"
		or name:find("Leg") ~= nil or name:find("Foot") ~= nil
end

-- True when this pose, or something under it, is kept.
local function maskPose(pose)
	local keptChild = false
	for _, child in ipairs(pose:GetChildren()) do
		if child:IsA("Pose") and maskPose(child) then keptChild = true end
	end
	if not isStancePose(pose.Name) then return true end
	if keptChild then
		pose.Weight = 0
		return true
	end
	pose:Destroy()
	return false
end

local function requestMask(assetId, callback)
	local waiting = maskWaiters[assetId]
	if waiting then
		table.insert(waiting, callback)
		return
	end
	maskWaiters[assetId] = { callback }
	task.spawn(function()
		local result, why = false, nil
		-- Every step can fail -- an animation this place cannot read, a
		-- copy that will not register -- and any failure must still answer
		-- the callbacks, or the layer waits for it forever.
		local ok, err = pcall(function()
			if masksUnavailable then
				why = masksUnavailable
				return
			end
			local sequence = KeyframeSequenceProvider:GetKeyframeSequenceAsync(assetId)
			local armsKept = 0
			for _, keyframe in ipairs(sequence:GetKeyframes()) do
				for _, pose in ipairs(keyframe:GetChildren()) do
					if pose:IsA("Pose") then maskPose(pose) end
				end
				for _, d in ipairs(keyframe:GetDescendants()) do
					if d:IsA("Pose") and not isStancePose(d.Name) then armsKept += 1 end
				end
			end
			-- Nothing left to animate (an animation of only the torso, or
			-- one keyed to parts this body does not have): the copy would
			-- do nothing at all, so it is not one.
			if armsKept == 0 then
				why = "no arm keys in it"
				return
			end
			result = KeyframeSequenceProvider:RegisterKeyframeSequence(sequence)
		end)
		if not ok then
			why = tostring(err)
			if why:find("only be called in Studio", 1, true) then
				masksUnavailable = "arms-only copies can only be made in Studio"
				why = masksUnavailable
				warnOnce("mask_studio", "Arms-only weapon poses can only be made in Studio -- " ..
					"here the third-person body plays them whole (avi_armsonly).")
			end
		end
		if type(result) ~= "string" then
			result = false
			if why ~= masksUnavailable then
				warnOnce("mask_" .. assetId, "Could not make an arms-only copy of %s (%s) -- " ..
					"the third-person body plays it whole instead.", assetId, why or "no copy")
			end
		end
		maskReason[assetId] = why
		masked[assetId] = result
		local callbacks = maskWaiters[assetId]
		maskWaiters[assetId] = nil
		for _, cb in ipairs(callbacks) do task.spawn(cb) end
	end)
end

-- The defs with every pose swapped for its arms-only copy. A pose whose copy
-- is not made yet -- or could not be made -- plays WHOLE: a weapon held in
-- the wrong stance for a moment is far better than no weapon pose at all,
-- which is what leaving it out looked like. `onReady` runs once every
-- pending copy has answered, for the caller to load the set again.
local function armsOnly(defs, onReady)
	if Config.avi_armsonly == false or masksUnavailable then return defs end
	local out, waiting = {}, 0
	local function arrived()
		waiting -= 1
		if waiting == 0 and onReady then onReady() end
	end
	for name, def in pairs(defs or {}) do
		local id = type(def) == "table" and AssetId.Resolve(def.id)
		if id then
			local content = masked[id]
			if content then
				out[name] = { id = def.id, content = content, looped = def.looped, priority = def.priority, speed = def.speed }
			else
				out[name] = def
				if content == nil then
					waiting += 1
					requestMask(id, arrived)
				end
			end
		end
	end
	return out
end

-- puppet_anims: what the third-person weapon layer on our own body is doing,
-- pose by pose -- whether it plays its arms-only copy, plays whole (and why),
-- or is waiting for its copy -- and which pose is on the body now.
Config.Command("puppet_anims", {
	args = {},
	help = "show the third-person weapon poses on your own body and how each is playing",
	run = function(ctx)
		local s = State.currentWeaponStats
		local lines = { ("holding: %s   avi_weaponanims %s   avi_armsonly %s"):format(
			s and tostring(s.name) or "nothing", tostring(Config.avi_weaponanims),
			tostring(Config.avi_armsonly)) }
		local defs = AnimDefs.WeaponSet(s, Config.avi_weaponanims)
		local names = {}
		for name in pairs(defs) do table.insert(names, name) end
		table.sort(names)
		if #names == 0 then
			table.insert(lines, "  no weapon poses for this (none in viewmodelAnims or puppetAnims)")
		end
		for _, name in ipairs(names) do
			local id = AssetId.Resolve(defs[name].id)
			local state = not id and "bad id"
				or masked[id] and "arms-only"
				or masked[id] == false and ("whole (" .. tostring(maskReason[id] or "copy failed") .. ")")
				or (maskWaiters[id] and "whole, copy pending") or "not requested"
			local track = State.puppetWeaponTracks and State.puppetWeaponTracks[name]
			local loaded = track and (track.Length > 0 and ("loaded %.2fs"):format(track.Length) or "loading")
				or "NOT LOADED"
			table.insert(lines, ("  %-12s %-14s %s%s"):format(name, loaded, state,
				track and track.IsPlaying and "   PLAYING" or ""))
		end
		local reply = ctx and ctx.reply or print
		reply(table.concat(lines, "\n"))
		return true
	end,
})

local function playPuppetOneShot(track, fade)
	if not trackAlive(track) then return false end

	if puppetOneShot ~= track then
		safeStop(puppetOneShot, 0.05)
	end

	pcall(function() track.TimePosition = 0 end)
	if safePlay(track, fade or 0.05, "puppetOneShot") then
		puppetOneShot = track
		return true
	end
	return false
end

local function stripPhysics(model)
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("BasePart") then
			d.CanCollide = false
			d.CanQuery   = false
			d.CanTouch   = false
			d.CastShadow = false
			d.Massless   = true
		end
	end
end

local function weaponNameForSlot(slot)
	local item = Inventory.Get(State, slot)
	return item and item.class or nil
end

-- The viewmodel animations for what is in your hand. An item with none of
-- its own is held like another (ItemRegistry.HoldLike, cl_holdlike) and
-- plays that one's: in the plain idle the arms hang at your sides, and the
-- item with them, below the screen.
local function vmWeaponSet()
	local set = AnimDefs.ViewmodelSet(State.currentWeaponStats)
	if next(set) == nil then
		local ref = ItemRegistry.HoldLike(weaponNameForSlot(State.activeSlot), Config.cl_holdlike)
		if ref then set = AnimDefs.ViewmodelSet(ItemRegistry.Stats(ref)) end
	end
	return set
end


local lastAppliedScale = 1

local function rescaleSet(set)
	if type(set) ~= "table" then return end
	for _, t in pairs(set) do
		if trackAlive(t) then
			pcall(t.AdjustSpeed, t, (baseSpeed[t] or 1) * (State.timeScale or 1))
		end
	end
end

--=====================================================================
-- RIG PREP
--=====================================================================

-- The part a body is held by: its HumanoidRootPart, made its PrimaryPart
-- if the rig said otherwise. An R6Rig saved with the Head as PrimaryPart was
-- placed by its head, anchored at its head, and swung round its head
-- whenever a joint turned.
local function rootOf(puppet)
	local root = puppet:FindFirstChild("HumanoidRootPart")
	if root and root:IsA("BasePart") then
		if puppet.PrimaryPart ~= root then puppet.PrimaryPart = root end
		return root
	end
	return puppet.PrimaryPart
end

local function prepareR6Rig(puppet)
	local root = rootOf(puppet)

	for _, d in ipairs(puppet:GetDescendants()) do
		if d:IsA("BasePart") then
			d.Anchored   = (d == root)
			d.CanCollide = false
			d.CanQuery   = false
			d.CanTouch   = false
			d.Massless   = (d ~= root)
		end
	end

	local humanoid = puppet:FindFirstChildOfClass("Humanoid")
	if humanoid then
		humanoid.RequiresNeck = false
		humanoid.BreakJointsOnDeath = false
		humanoid.EvaluateStateMachine = false
		humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	end

	local motorCount = 0
	for _, d in ipairs(puppet:GetDescendants()) do
		if d:IsA("Motor6D") then motorCount += 1 end
	end
	if motorCount < 6 then
		warnOnce("motors", "Only %d Motor6D(s) on the puppet -- R6 needs 6. Limbs will not animate.", motorCount)
	end
end

local function ensureGripAttachment(puppet)
	local limb = puppet:FindFirstChild(GRIP_PART)
	if not limb then return nil end

	local att = limb:FindFirstChild(GRIP_ATT)
	if not att then
		att = Instance.new("Attachment")
		att.Name = GRIP_ATT
		att.Position = GRIP_OFFSET
		att.Parent = limb
	end
	return att
end

--=====================================================================
-- SETUP
--=====================================================================

function Visuals.SetupPuppet(puppet)
	Visuals.currentPuppet = puppet

	if not puppet:IsDescendantOf(workspace) then
		while not puppet:IsDescendantOf(workspace) do task.wait() end
	end

	local animate = puppet:FindFirstChild("Animate")
	if animate then animate:Destroy() end

	local animator = getAnimator(puppet)
	if not animator then
		warnOnce("no_animator", "Puppet has no Humanoid or AnimationController.")
		State.tracks = {}
		State.currentTrack = nil
		return
	end

	pcall(prepareR6Rig, puppet)

	safeStop(State.currentTrack, 0)
	safeStop(State.currentPuppetOverlay, 0)
	safeStop(puppetOneShot, 0)   
	puppetOneShot = nil          
	
	State.tracks = loadTrackSet(animator, AnimDefs.PUPPET, Enum.AnimationPriority.Movement)
	State.puppetWeaponTracks = loadTrackSet(animator,
		AnimDefs.WeaponSet(State.currentWeaponStats, Config.avi_weaponanims),
		Enum.AnimationPriority.Action2)
	Shells.Hook(State.puppetWeaponTracks, State.currentWeaponStats, "self")

	State.currentTrack = nil
	State.currentPuppetOverlay = nil

	local _, grip = pcall(ensureGripAttachment, puppet)
	Visuals.puppetGripAtt = grip
	Visuals.renderedPuppetSlot = -1
end

local clothingApplied = false
local clothingCheck = 0
local vmHiddenFor, vmHidden = nil, false   -- the viewmodel hidden behind a scope

local function applyViewmodelClothing(viewmodel)
	local src = Visuals.currentPuppet
	if not (src and viewmodel) then return false end

	local shirt = src:FindFirstChildWhichIsA("Shirt")
	local pants = src:FindFirstChildWhichIsA("Pants")
	local colors = src:FindFirstChild("Body Colors")

	-- Clothing arrives asynchronously via ApplyDescription, so the viewmodel
	-- can be built before it exists. Retry until something shows up.
	if not (shirt or pants or colors) then return false end

	-- Replaced when the body's changes: worn gear (GearServer) can put a
	-- different shirt on, and the arms should wear it too.
	local hasShirt = viewmodel:FindFirstChildWhichIsA("Shirt")
	if shirt and not (hasShirt and hasShirt.ShirtTemplate == shirt.ShirtTemplate) then
		if hasShirt then hasShirt:Destroy() end
		shirt:Clone().Parent = viewmodel
	end
	local hasPants = viewmodel:FindFirstChildWhichIsA("Pants")
	if pants and not (hasPants and hasPants.PantsTemplate == pants.PantsTemplate) then
		if hasPants then hasPants:Destroy() end
		pants:Clone().Parent = viewmodel
	end
	-- Only when they differ: replaced every second, the arms blinked.
	if colors then
		local existing = viewmodel:FindFirstChild("Body Colors")
		local same = existing ~= nil
		if existing then
			for _, prop in ipairs({ "HeadColor3", "TorsoColor3", "LeftArmColor3", "RightArmColor3",
				"LeftLegColor3", "RightLegColor3" }) do
				if existing[prop] ~= colors[prop] then same = false break end
			end
		end
		if not same then
			if existing then existing:Destroy() end
			colors:Clone().Parent = viewmodel
		end
	end

	return true
end

function Visuals.SetupViewmodel(viewmodel)
	local animator = getAnimator(viewmodel)
	if not animator then return end

	-- Match the player's own appearance so the arms look like their character.
	local src = Visuals.currentPuppet
	if src then
		clothingApplied = applyViewmodelClothing(viewmodel)

		local colors = src:FindFirstChild("Body Colors")
		if colors then
			local existing = viewmodel:FindFirstChild("Body Colors")
			if existing then existing:Destroy() end
			colors:Clone().Parent = viewmodel
		end
	end

	State.vmTracks = loadTrackSet(animator, AnimDefs.VIEWMODEL, Enum.AnimationPriority.Movement)
	State.vmWeaponTracks = loadTrackSet(animator, vmWeaponSet(), Enum.AnimationPriority.Action2)
	Shells.Hook(State.vmWeaponTracks, State.currentWeaponStats, "viewmodel")   -- its shell events
	holdIdle(animator, State.vmTracks)
	holdIdle(animator, State.vmWeaponTracks)

	local idle = State.vmTracks.Idle
	if idle then
		State.currentVmTrack = idle
		safePlay(idle, 0, "Idle")
	end
	
	ViewSway.Reset()
end

--=====================================================================
-- TRACK SWITCHING
--=====================================================================

local vmOneShot = nil

-- AIMED DOWN THE SIGHTS the arms are still, but for what was made for it.
-- What a gun brings of its own to aim with: AimWalk while walking, else
-- AimIdle (or ScopeIdle, given to a gun that aims), looped. nil: none, held
-- still (IdleHeld).
local function aimedPose(wt, walking)
	return wt and ((walking and wt.AimWalk) or wt.AimIdle or wt.ScopeIdle) or nil
end

-- What is played from the hip and never over the sights: cut short as you
-- aim, and not started while you do. A shot already fired plays out (its
-- shell may leave on it), and so does a draw; a reload takes you out of the
-- aim by itself.
local HIP_ONLY = { Jump = true, Inspect = true }
local function aimedNow()
	return State.adsSpec ~= nil and State.scoped == true
end
local function stopHipShots()
	if not (trackAlive(vmOneShot) and vmOneShot.IsPlaying) then return end
	for name in pairs(HIP_ONLY) do
		if (State.vmWeaponTracks and State.vmWeaponTracks[name] == vmOneShot)
			or (State.vmTracks and State.vmTracks[name] == vmOneShot) then
			safeStop(vmOneShot, 0.15)
			vmOneShot = nil
			return
		end
	end
end

local function playVmOneShot(track, fade)
	if not trackAlive(track) then return false end
	safeStop(vmOneShot, 0.05)
	pcall(function() track.TimePosition = 0 end)
	if safePlay(track, fade or 0.05, "oneshot") then
		vmOneShot = track
		return true
	end
	return false
end

function Visuals.PlayVmOneShot(name, fade)
	local track = State.vmWeaponTracks and State.vmWeaponTracks[name]
	if not track then return false end
	return playVmOneShot(track, fade)
end

local function switchTrack(nextTrack, fade)
	if not trackAlive(nextTrack) then return false end
	if State.currentTrack == nextTrack then return false end

	safeStop(State.currentTrack, fade)
	if safePlay(nextTrack, fade, "puppet") then
		State.currentTrack = nextTrack
		return true
	end
	State.currentTrack = nil
	return false
end

local function switchVmTrack(nextTrack, fade)
	if not trackAlive(nextTrack) then return false end
	if State.currentVmTrack == nextTrack then return false end

	safeStop(State.currentVmTrack, fade)
	if safePlay(nextTrack, fade, "vm") then
		State.currentVmTrack = nextTrack
		return true
	end
	State.currentVmTrack = nil
	return false
end

local function setVmOverlay(track, fade)
	if State.currentVmOverlay == track then return end
	safeStop(State.currentVmOverlay, fade or 0.15)
	State.currentVmOverlay = nil
	if safePlay(track, fade or 0.15, "vmOverlay") then
		State.currentVmOverlay = track
	end
end

local function setPuppetOverlay(track, fade)
	if State.currentPuppetOverlay == track then return end
	safeStop(State.currentPuppetOverlay, fade or 0.15)
	State.currentPuppetOverlay = nil
	if safePlay(track, fade or 0.15, "puppetOverlay") then
		State.currentPuppetOverlay = track
	end
end

-- One-shots only. Continuous state rides in the PuppetSync packet.
local function syncOneShot(trackName)
	if not (AnimationSync and trackName) then return end
	AnimationSync:FireServer({
		track = trackName,
		weapon = State.currentWeaponStats and State.currentWeaponStats.name or nil,
	})
end

--=====================================================================
-- LOCOMOTION
--=====================================================================

local function walkRatio(speed)
	return math.clamp(speed / math.max(Config.sv_maxspeed or 16, 0.01), 0.1, 2)
end

-- HOW FAST A CYCLE PLAYS: the speed you move at, over the speed its
-- animation is FOR. The run is for a sprint (sv_sprintspeed), the walk for
-- the normal top speed (sv_maxspeed) -- so each plays at its own authored
-- pace at full speed, and slower below it. Measuring the run against the
-- walk's speed played it about 1.3 times too fast.
local function cycleRatio(state, speed)
	-- Lying down: 1 at full crawl.
	if state == "ProneMove" or state == "DownedMove" then
		local full = state == "ProneMove" and (tonumber(Config.mv_proneSpeed) or 9) or (tonumber(Config.mv_downedSpeed) or 3.2)
		return math.clamp(speed / math.max(full, 0.01), 0.1, 2)
	end
	if state == "Sprint" then
		local sprint = math.max(tonumber(Config.sv_sprintspeed) or 29.1, Config.sv_maxspeed or 16)
		return math.clamp(speed / math.max(sprint, 0.01), 0.1, 2)
	end
	return walkRatio(speed)
end

-- Lying down (prone, downed): the weapon's standing pose stays off the arms.
local LYING_STATES = { Prone = true, ProneMove = true, Downed = true, DownedMove = true }

-- AN ANIMATION THAT LAYS THE BODY DOWN ITSELF -- its root joint turned more
-- than 45 degrees, as a prone one made in the editor is -- needs no tipping
-- over by the engine: the joint, or nil. (Another's body, as its owner or the
-- server sends it; your own: Lying.Step.)
local function animationLies(puppet)
	local joint = Lying.Joint(puppet)
	if not joint then return nil end
	local _, angle = joint.Transform:ToAxisAngle()
	if math.abs(angle) < math.rad(45) then return nil end
	return joint
end

local function isCycleState(name)
	return name == "Walk" or name == "Sprint" or name == "CrouchWalk" or name == "Climb" or name == "Swim"
		or name == "ProneMove" or name == "DownedMove"
end

-- YOUR VIEW UNDER WATER (cl_underwater_fx): the world tinted blue-green,
-- softened, and every sound muffled (Sounds.SetUnderwater) -- for as long
-- as the camera itself is in water, so it ends the moment your eyes are out.
local underFx = nil
local wasUnder = false
local function updateUnderwater(cam)
	local under = Config.cl_underwater_fx ~= false and Water.Contains(cam.CFrame.Position)
	if under == wasUnder then return end
	wasUnder = under
	if underFx then
		for _, effect in ipairs(underFx) do effect:Destroy() end
		underFx = nil
	end
	if under then
		local tint = Instance.new("ColorCorrectionEffect")
		tint.Name = "GlacierUnderwater"
		tint.TintColor = Color3.fromRGB(120, 190, 210)
		tint.Saturation = -0.15
		tint.Contrast = -0.1
		tint.Parent = cam
		local blur = Instance.new("BlurEffect")
		blur.Name = "GlacierUnderwaterBlur"
		blur.Size = 6
		blur.Parent = cam
		underFx = { tint, blur }
	end
	Sounds.SetUnderwater(under)
end

-- HOW FAST THE SWIM PLAYS: your speed through the water over swim speed,
-- never quite still (treading water).
local function swimRatio()
	local ref = math.max((Config.sv_maxspeed or 22.7) * (tonumber(Config.sv_swimspeed) or 0.8), 0.01)
	return math.clamp((State.velocity or Vector3.zero).Magnitude / ref, 0.35, 1.5)
end

-- HOW FAST THE CLIMB PLAYS: your speed along the ladder over CLIMB_REF, as
-- Roblox's Animate plays its climb (speed / 12) -- backwards going down, and
-- stopped on its frame while you hang still.
local CLIMB_REF = 12
local function climbRatio()
	local v = State.velocity or Vector3.zero
	local along = v.Magnitude
	if along < 0.5 then return 0 end
	return math.clamp(((v.Y < -0.5) and -along or along) / CLIMB_REF, -2, 2)
end

-- ROBLOX'S DEFAULT JUMP, timed as its Animate script times it: the jump
-- pose for jumpAnimDuration (0.31 s) after a jump, faded in over 0.1 s, then
-- the fall over 0.3 s. Walking off a ledge is not a jump and goes straight
-- to the fall, as it does there.
local JUMP_POSE_TIME = 0.31
local FADE_FOR = { Jump = 0.1, Fall = 0.3 }

-- THE TAKE-OFF, played once per jump over the fall pose (AnimDefs: Jump).
-- Keyed to the jump's start time, so it starts once however many frames
-- the window lasts, again for the next jump, and is cut on landing.
local takeoffFor = nil
local function takeoff(track, airborne)
	if not trackAlive(track) then return end
	local jumpAt = State.jumpStartTime
	local since = (State.gameTime or 0) - (jumpAt or -math.huge)
	if airborne and jumpAt and jumpAt ~= takeoffFor and since >= 0 and since < JUMP_POSE_TIME then
		takeoffFor = jumpAt
		pcall(track.Stop, track, 0)
		safePlay(track, 0.08, "takeoff")
	elseif not airborne and track.IsPlaying then
		safeStop(track, 0.12)
	end
end

-- CROUCHED IN THE AIR (a duck-jump, a crouch off a ledge): the crouch, not
-- the fall -- and moving, its walk at this fraction of the pace it would
-- have on the ground, so the legs stay tucked and still move a little. A
-- crouch-jump plays the jump first (its JUMP_POSE_TIME), then tucks.
local AIR_CROUCH_RATE = 0.35

local function updateLocomotion(speed, isMoving)
	local tracks = State.tracks
	if not tracks or not tracks.Idle then return end

	local isGrounded = State.isGrounded
	if isGrounded == nil then
		isGrounded = math.abs((State.velocity or Vector3.zero).Y) < 1.0
	end

	-- ---- decide the state ----
	local targetState = "Idle"
	local airCrouch = false

	-- DOWNED (a last stand) and PRONE: lying down. With no animation of
	-- their own (AnimDefs), BodyPose bends the limbs.
	if State.isDowned then
		targetState = isMoving and "DownedMove" or "Downed"
	elseif State.isDiving then
		-- Flat out through the air: Prone, so other players see it lie too.
		targetState = "Prone"
	elseif State.onLadder and tracks.Climb then
		targetState = "Climb"
	elseif (State.waterLevel or 0) >= 2 and not isGrounded and not State.waterJumpUntil and tracks.Swim then
		targetState = "Swim"
	elseif not isGrounded and State.isCrouching and not State.isProne and (tracks.CrouchWalk or tracks.CrouchIdle)
		and not (tracks.Jump and (State.gameTime or 0) - (State.jumpStartTime or -math.huge) >= 0
			and (State.gameTime or 0) - (State.jumpStartTime or -math.huge) < JUMP_POSE_TIME) then
		airCrouch = true
		if (isMoving and tracks.CrouchWalk) or not tracks.CrouchIdle then
			targetState = "CrouchWalk"
		else
			targetState = "CrouchIdle"
		end
	elseif not isGrounded then
		local since = (State.gameTime or 0) - (State.jumpStartTime or -math.huge)
		targetState = (tracks.Jump and since >= 0 and since < JUMP_POSE_TIME) and "Jump" or "Fall"
	elseif State.isProne then
		targetState = (isMoving and not State.sliding) and "ProneMove" or "Prone"   -- (on a slide it lies still)
	elseif State.isCrouching then
		targetState = isMoving and "CrouchWalk" or "CrouchIdle"
	elseif isMoving then
		targetState = (State.isWalking and tracks.Walk) and "Walk"
			or (State.isSprinting and tracks.Sprint) and "Sprint"
			or "Walk"
	end

	local ratio = (targetState == "Climb" and climbRatio())
		or (targetState == "Swim" and swimRatio())
		or (isCycleState(targetState) and cycleRatio(targetState, speed)) or 1
	if airCrouch and targetState == "CrouchWalk" then
		ratio = math.clamp(ratio * AIR_CROUCH_RATE, 0.12, 0.5)
	end

	-- Published for the PuppetSync packet.
	Visuals.lastTargetState = targetState
	Visuals.lastAnimSpeed = ratio

	-- ---- puppet base layer ----
	-- In the air the base is the fall pose, take-off or not; the take-off
	-- plays once over it (takeoff, below).
	local baseState = (targetState == "Jump" and tracks.Fall) and "Fall" or targetState
	BodyPose.SetState(State.playerPuppet, targetState)
	local nextTrack = tracks[baseState]
	if not nextTrack then
		-- Lying down with no animation for it is expected: BodyPose poses it.
		if not BodyPose.Posed(baseState) then
			warnOnce("missing_" .. baseState, "No '%s' track -- falling back to Idle.", baseState)
		end
		nextTrack, baseState = tracks.Idle, "Idle"
	end

	switchTrack(nextTrack, FADE_FOR[baseState] or 0.15)
	if isCycleState(baseState) then
		safeSpeed(nextTrack, ratio)
	end
	-- No take-off over a crouch in the air: the jump pose would undo it.
	if baseState ~= "Jump" then takeoff(tracks.Jump, not isGrounded and not airCrouch) end

	-- ---- puppet weapon layer ----
	-- Same state name at higher priority. It keys only the right shoulder and
	-- the grip, so joints it omits fall through to the base track underneath.
	local pwt = State.puppetWeaponTracks
	if pwt and targetState == "Climb" then
		-- Both hands on the rungs: no weapon pose over the climb.
		setPuppetOverlay(nil, 0.15)
	elseif pwt and LYING_STATES[targetState] then
		-- Lying down, the lying animation has the arms -- unless the weapon
		-- has a pose of its own for it.
		setPuppetOverlay(pwt[targetState], 0.15)
	elseif pwt then
		local track = pwt[targetState] or pwt.Idle
		if track then
			setPuppetOverlay(track, 0.15)
			if isCycleState(targetState) then safeSpeed(track, ratio) end
		end
	end

	-- ---- viewmodel base layer ----
	local vmTracks = State.vmTracks
	if vmTracks and vmTracks.Idle then
		-- The arms in view do what they do in any air: a crouch is legs.
		local vmTarget = airCrouch and "Fall" or targetState
		if not vmTracks[vmTarget] then
			vmTarget = (vmTarget == "Sprint" or vmTarget == "CrouchWalk") and "Walk" or "Idle"
			if not vmTracks[vmTarget] then vmTarget = "Idle" end
		end
		-- Aimed down the sights: still, walking or not (holdIdle). What moves
		-- the gun then is the bob and the sway, turned down -- and what the
		-- gun has of its own for it (aimedPose).
		local aimed = State.adsSpec ~= nil and State.scoped == true and vmTracks.IdleHeld ~= nil
		if aimed then
			vmTarget = "IdleHeld"
			stopHipShots()
		end

		local nextVm = vmTracks[vmTarget]
		switchVmTrack(nextVm, 0.15)
		if isCycleState(vmTarget) then safeSpeed(nextVm, ratio) end

		-- ---- viewmodel weapon layer ----
		local wt = State.vmWeaponTracks
		if wt then
			-- A one-shot (equip, reload, fire) owns the arms while it plays.
			local busy = trackAlive(vmOneShot) and vmOneShot.IsPlaying
			if not busy then
				local walking = isCycleState(targetState)
				local weaponTrack = aimed and aimedPose(wt, walking) or nil
				local paced = weaponTrack and weaponTrack == wt.AimWalk or isCycleState(vmTarget)
				weaponTrack = weaponTrack or wt[vmTarget] or wt.Idle
				if weaponTrack then
					setVmOverlay(weaponTrack, 0.15)
					if paced then safeSpeed(weaponTrack, walking and ratio or 1) end
				elseif aimed then
					setVmOverlay(nil, 0.15)   -- (a gun with a walk of its own and no idle)
				end
			end
		end
	end
end

--=====================================================================
-- REMOTE PUPPETS
--=====================================================================

local remoteState = {}

local function applyTimescaleToTracks()
	local ts = State.timeScale or 1
	if ts == lastAppliedScale then return end
	lastAppliedScale = ts

	rescaleSet(State.tracks)
	rescaleSet(State.puppetWeaponTracks)
	rescaleSet(State.vmTracks)
	rescaleSet(State.vmWeaponTracks)
	for _, entry in pairs(remoteState) do
		rescaleSet(entry.base)
		rescaleSet(entry.weaponTracks)
	end
end

-- Tracks are not garbage-collected promptly and the Animator caps at 64, so
-- a set must be explicitly torn down before its replacement is loaded.
local function destroyTrackSet(set)
	if type(set) ~= "table" then return end
	for _, t in pairs(set) do
		if trackAlive(t) then
			pcall(t.Stop, t, 0)
			pcall(t.Destroy, t)
		end
		baseSpeed[t] = nil
	end
end

-- Weak keys let the GC drop entries whose puppet is still alive, which
-- silently reloads every track set. Clean up on death instead.
local function forgetRemote(puppet)
	local entry = remoteState[puppet]
	if not entry then return end
	if entry.conn then entry.conn:Disconnect() end
	destroyTrackSet(entry.base)
	destroyTrackSet(entry.weaponTracks)
	remoteState[puppet] = nil
end

-- Dead, and a ragdoll lies there for it: nothing of its own to play any more.
Visuals.ForgetRemote = forgetRemote

-- A BODY'S OWN ANIMATIONS: the players' set, with any the body carries as
-- attributes (Anim_<Name> = an asset id) in place of -- or beside -- them.
-- How an NPC kind swaps its walk for a shamble or brings a melee swing; a
-- player's body carries none and gets exactly AnimDefs.PUPPET.
-- A BODY OF ANY SHAPE (an NPC kind's own model: GlacierModules.NPCRig,
-- FreeBody on it): its own animations and nothing of the players' -- their
-- walk would wrench a dog's joints about. The Animation objects and
-- KeyframeSequences in its Animations folder, by name, and any Anim_<Name>
-- attributes. A KeyframeSequence straight from the Animation Editor is
-- registered on this screen as it is (for testing: publish it for a live
-- game). A state it has nothing for borrows the nearest it has.
local NPCRig = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("NPCRig"))
local registeredSeqs = setmetatable({}, { __mode = "k" })   -- [KeyframeSequence] = its temporary id
local FREE_BORROW = {
	Sprint = { "Run", "Walk" }, Run = { "Sprint", "Walk" }, Walk = { "Run", "Sprint" },
	Fall = { "Jump" }, Swim = { "Walk", "Run" }, Melee = { "Attack" }, Attack = { "Melee" },
	IdleConfused = { "Idle" }, Crouch = { "Idle" }, CrouchWalk = { "Walk" },
	Prone = { "Idle" }, ProneMove = { "Walk" }, Climb = { "Walk" },
}

local function freeAnimDefs(puppet)
	local found = {}
	local folder = puppet:FindFirstChild(NPCRig.ANIMS)
	for _, a in ipairs(folder and folder:GetChildren() or {}) do
		if a:IsA("Animation") and a.AnimationId ~= "" then
			found[a.Name] = { content = a.AnimationId }
		elseif a:IsA("KeyframeSequence") then
			local id = registeredSeqs[a]
			if not id then
				local ok, made = pcall(function()
					return game:GetService("KeyframeSequenceProvider"):RegisterKeyframeSequence(a)
				end)
				if ok and type(made) == "string" then
					id = made
					registeredSeqs[a] = id
				else
					warnOnce("kfs_" .. a.Name, "Could not play %s's animation %s from the editor: %s -- publish it and use its id",
						puppet.Name, a.Name, tostring(made))
				end
			end
			if id then found[a.Name] = { content = id } end
		end
	end
	for key, value in pairs(puppet:GetAttributes()) do
		local name = type(key) == "string" and key:match("^Anim_(.+)$")
		if name and (type(value) == "string" or type(value) == "number") and tostring(value) ~= "" then
			found[name] = { id = tostring(value) }
		end
	end
	for state, alts in pairs(FREE_BORROW) do
		if not found[state] then
			for _, alt in ipairs(alts) do
				if found[alt] then found[state] = found[alt] break end
			end
		end
	end
	local out = {}
	for name, f in pairs(found) do
		local looped = NPCRig.LOOPED[name] == true
		out[name] = {
			content = f.content,
			id = f.id,
			looped = looped,
			-- Anything not a cycle (Attack, Death, a roar) plays over the top.
			priority = (not looped) and Enum.AnimationPriority.Action3 or nil,
		}
	end
	return out
end

-- With no Death animation, a body of any shape tips onto its side, all of
-- a piece, about the edge it falls over.
local function tipOver(puppet)
	local root = puppet.PrimaryPart
	if not root then return end
	local start = root.CFrame
	local ok, ext = pcall(puppet.GetExtentsSize, puppet)
	local width = (ok and typeof(ext) == "Vector3") and ext.X or 2
	local hip = NPCRig.Hip(puppet) or 2
	local edge = start.Position - Vector3.new(0, hip, 0) + start.RightVector * (width / 2)
	local pivot = CFrame.new(edge) * start.Rotation
	local rel = pivot:Inverse() * start
	local began = os.clock()
	local conn
	conn = game:GetService("RunService").Heartbeat:Connect(function()
		if not (puppet.Parent and root.Parent) then conn:Disconnect() return end
		local t = math.min((os.clock() - began) / 0.45, 1)
		root.CFrame = pivot * CFrame.Angles(0, 0, -math.rad(90) * t * t) * rel
		if t >= 1 then conn:Disconnect() end
	end)
end

local function puppetAnimDefs(puppet)
	if puppet:GetAttribute("FreeBody") == true then return freeAnimDefs(puppet) end
	local defs = AnimDefs.PUPPET
	local out = nil
	for key, value in pairs(puppet:GetAttributes()) do
		local name = type(key) == "string" and key:match("^Anim_(.+)$")
		if name and (type(value) == "string" or type(value) == "number") and tostring(value) ~= "" then
			out = out or table.clone(defs)
			local base = defs[name]
			local held = AnimDefs.EXTRA_LOOPED and AnimDefs.EXTRA_LOOPED[name] == true
			out[name] = {
				id = tostring(value),
				-- A held pose stays held (IdleConfused is one too); anything
				-- new (Melee, Death) is a one-shot over the top.
				looped = (base and base.looped) or held or false,
				priority = (not base and not held) and Enum.AnimationPriority.Action3 or nil,
			}
		end
	end
	return out or defs
end

local function remoteSetFor(puppet, weaponName)
	-- Empty hands arrive as "" from PuppetSync and as nil from a one-shot;
	-- one spelling, or every one-shot would tear the set down and rebuild it.
	if type(weaponName) ~= "string" then weaponName = "" end
	-- By its class, however it was named ("AK-47", "ak47"): two spellings of
	-- one gun, turn about -- the state's and the shot's -- threw its whole
	-- set of animations away and loaded it again at every shot, so the fire
	-- animation never got to play out.
	if weaponName ~= "" then weaponName = WeaponRegistry.Class(weaponName) or weaponName end
	local entry = remoteState[puppet]
	local animator = getAnimator(puppet)
	if not animator then return nil end

	if not entry then
		-- ROOTED AT THE HUMANOIDROOTPART on this client, whatever the rig
		-- the server built it from: that part anchored and everything else
		-- hanging off it, massless. Roblox keeps an assembly's root still
		-- and moves the rest when a joint turns, and a rig with other ideas
		-- (an authored R6Rig with nothing anchored, say) swung the whole body
		-- round the head whenever the neck or shoulders moved. Local
		-- properties only; the server's copy is untouched.
		local root = rootOf(puppet)
		for _, d in ipairs(puppet:GetDescendants()) do
			if d:IsA("BasePart") and (d.Anchored ~= (d == root) or not (d.Massless or d == root)) and not d:FindFirstAncestorOfClass("Accessory") then
				d.Anchored = (d == root)
				if d ~= root then d.Massless = true end
			end
		end

		entry = {
			weapon = "\0",   -- sentinel: never equal to a real name or nil
			base = lazyTrackSet(animator, puppetAnimDefs(puppet), Enum.AnimationPriority.Movement),
			weaponTracks = {},
			currentBase = nil,
			currentOverlay = nil,
		}
		remoteState[puppet] = entry

		-- Connected ONCE, at creation. This used to be connected on every
		-- call, so a 60Hz PuppetSync stream leaked 60 connections a second
		-- per remote player and fired forgetRemote hundreds of times on death.
		entry.conn = puppet.AncestryChanged:Connect(function(_, parent)
			if not parent then forgetRemote(puppet) end
		end)
	end

	if entry.weapon ~= weaponName then
		entry.weapon = weaponName
		local function loadWeaponTracks()
			-- Still this player, still this weapon: the copies may arrive
			-- after either has changed.
			if remoteState[puppet] ~= entry or entry.weapon ~= weaponName then return end
			safeStop(entry.currentOverlay, 0.1)
			entry.currentOverlay = nil
			destroyTrackSet(entry.weaponTracks)
			-- Any shape: no hands, no weapon poses.
			if puppet:GetAttribute("FreeBody") == true then
				entry.weaponTracks = {}
				return
			end
			entry.weaponTracks = lazyTrackSet(animator,
				armsOnly(AnimDefs.WeaponSet(statsFor(weaponName), Config.avi_weaponanims), loadWeaponTracks),
				Enum.AnimationPriority.Action2, function(name, track)
					Shells.Hook({ [name] = track }, statsFor(weaponName), "remote", puppet)
				end)
		end
		loadWeaponTracks()
	end

	return entry
end

-- Called every PuppetSync packet. Idempotent: re-sending the same state does
-- nothing, so a dropped packet self-corrects on the next one.
function Visuals.ApplyRemoteState(puppet, stateName, animSpeed, weaponName)
	if not (puppet and stateName) then return end
	-- Dead stays dead: a late packet must not stand the body back up.
	if puppet:GetAttribute("Dead") == true then return end

	local entry = remoteSetFor(puppet, weaponName)
	if not entry or entry.dead then return end
	-- On a ladder: no aim and no weapon body offsets on the arms (LookPose).
	LookPose.SetClimbing(puppet, stateName == "Climb")
	-- Lying down: the limbs posed (BodyPose), if no animation does it.
	BodyPose.SetState(puppet, stateName)

	-- SITTING IN A CAR: the sit pose alone, no weapon pose over it -- the
	-- arms rest, whatever is in the hands.
	if stateName == "Sit" then
		local sit = entry.base.Sit or entry.base.Idle
		if sit and entry.currentBase ~= sit then
			safeStop(entry.currentBase, 0.2)
			if safePlay(sit, 0.2, "remoteBase") then entry.currentBase = sit end
		end
		if entry.currentOverlay then
			safeStop(entry.currentOverlay, 0.2)
			entry.currentOverlay = nil
		end
		return
	end

	-- THE TAKE-OFF: once, on the first Jump of a jump, over the fall pose --
	-- as the owner's own client plays it. The packets after it keep saying
	-- Jump for the rest of the window and must not start it again.
	-- (rawget: one it has never played is not loaded to be stopped.)
	local jumpTrack = stateName == "Jump" and entry.base.Jump or rawget(entry.base, "Jump")
	if stateName == "Jump" and entry.base.Fall then
		if entry.lastState ~= "Jump" and jumpTrack then
			pcall(jumpTrack.Stop, jumpTrack, 0)
			safePlay(jumpTrack, 0.08, "remoteTakeoff")
		end
		entry.lastState = stateName
		stateName = "Fall"
	else
		if stateName ~= "Fall" and jumpTrack and jumpTrack.IsPlaying then
			safeStop(jumpTrack, 0.12)   -- landed
		end
		entry.lastState = stateName
	end

	local base = entry.base[stateName] or entry.base.Idle
	if base and entry.currentBase ~= base then
		safeStop(entry.currentBase, 0.15)
		if safePlay(base, 0.15, "remoteBase") then
			entry.currentBase = base
		end
	end
	if base and isCycleState(stateName) then
		safeSpeed(base, animSpeed or 1)
	end

	-- Climbing: both hands on the rungs, no weapon pose over it.
	local overlay = nil
	if LYING_STATES[stateName] then
		overlay = entry.weaponTracks[stateName]   -- the lying animation has the arms
	elseif stateName ~= "Climb" then
		overlay = entry.weaponTracks[stateName] or entry.weaponTracks.Idle
	end
	if not overlay and entry.currentOverlay then
		safeStop(entry.currentOverlay, 0.15)
		entry.currentOverlay = nil
	end
	if overlay and entry.currentOverlay ~= overlay then
		safeStop(entry.currentOverlay, 0.15)
		if safePlay(overlay, 0.15, "remoteOverlay") then
			entry.currentOverlay = overlay
		end
	end
	if overlay and isCycleState(stateName) then
		safeSpeed(overlay, animSpeed or 1)
	end
end

-- SEATED IN A CAR. Visuals.Update does not run while seated -- Vehicle owns
-- the frame and places the body -- so the client loop calls this instead:
-- the sit pose on the body, no weapon pose over it, and "Sit" published for
-- PuppetSync so everyone else sees it too. Stepping out hands straight back
-- to updateLocomotion, which picks the right state on its next frame.
function Visuals.UpdateSeated()
	local tracks = State.tracks
	if not tracks then return end
	local sit = tracks.Sit or tracks.Idle
	if not sit then return end
	switchTrack(sit, 0.2)
	setPuppetOverlay(nil, 0.2)
	Visuals.lastTargetState = tracks.Sit and "Sit" or "Idle"
	Visuals.lastAnimSpeed = 1
end

-- A BODY THAT HAS DIED: its Death animation (AnimDefs.PUPPET.Death, or an
-- NPC kind's Anim_Death), held on its last frame; with none, still, arms down.
function Visuals.PlayRemoteDeath(puppet, weaponName)
	if not puppet then return end
	local entry = remoteSetFor(puppet, weaponName)
	if not entry then return end
	safeStop(entry.currentOverlay, 0.2)
	entry.currentOverlay = nil
	local death = entry.base.Death
	if trackAlive(death) then
		safeStop(entry.currentBase, 0.1)
		entry.currentBase = death
		if safePlay(death, 0.1, "remoteDeath") then
			-- HELD ON ITS LAST FRAME, so the body stays down. Watched rather
			-- than timed: an animation's Length reads 0 until it has loaded,
			-- and a timer set from that froze the corpse on its first frame.
			task.spawn(function()
				local started = os.clock()
				while trackAlive(death) and death.IsPlaying and os.clock() - started < 10 do
					local length = death.Length
					if length > 0 and death.TimePosition >= length - 0.06 then
						pcall(death.AdjustSpeed, death, 0)
						return
					end
					task.wait()
				end
			end)
		end
	elseif puppet:GetAttribute("FreeBody") == true then
		safeStop(entry.currentBase, 0.2)
		entry.currentBase = nil
		tipOver(puppet)
	else
		local idle = entry.base.Idle
		if idle and entry.currentBase ~= idle then
			safeStop(entry.currentBase, 0.2)
			if safePlay(idle, 0.2, "remoteBase") then entry.currentBase = idle end
		end
	end
	entry.dead = true
end

-- One-shots from AnimationSync. These interrupt, then hand back to state.
function Visuals.PlayRemoteOneShot(puppet, name, weaponName)
	if not (puppet and name) then return end
	local entry = remoteSetFor(puppet, weaponName)
	-- Their shells, now, unless an event of their body's animation throws them.
	if name == "Fire" or name == "Reload" then
		local track = entry and entry.weaponTracks[name]
		Shells.Remote(puppet, statsFor(weaponName), name, trackAlive(track) and track or nil)
	end
	if not entry then return end

	-- A looped BASE pose (the jump) is a state, which PuppetSync already
	-- carries and ApplyRemoteState stops again. Started here as a one-shot it
	-- would be nobody's to stop, and the player would jump forever.
	local track = entry.weaponTracks[name]
	if not trackAlive(track) then
		track = entry.base[name]
		if trackAlive(track) and track.Looped then return end
	end
	if not trackAlive(track) then return end

	safeStop(entry.currentOneShot, 0.05)
	pcall(function() track.TimePosition = 0 end)
	if safePlay(track, 0.05, "remoteOneShot") then
		entry.currentOneShot = track
	end
end

--=====================================================================
-- SPEED SOURCING
--=====================================================================

local lastBodyPos = nil
local measuredSpeed = 0

-- Returns studs per second. Weapons uses this for movement inaccuracy, so the
-- unit contract matters more than it does for animation playback rates.
local function getHorizontalSpeed(body, deltaTime)
	local stateVel = State.velocity
	if typeof(stateVel) == "Vector3" then
		local flat = Vector3.new(stateVel.X, 0, stateVel.Z).Magnitude
		if flat > 0.01 then
			lastBodyPos = body.Position
			return flat, "State.velocity"
		end
	end

	local pos = body.Position
	if lastBodyPos and deltaTime > 0 then
		local delta = Vector3.new(pos.X - lastBodyPos.X, 0, pos.Z - lastBodyPos.Z)
		local raw = delta.Magnitude / deltaTime
		measuredSpeed = measuredSpeed + (raw - measuredSpeed) * math.min(deltaTime * 15, 1)
	end
	lastBodyPos = pos

	return measuredSpeed, "positionDelta"
end

--=====================================================================
-- WEAPONS
--=====================================================================


-- Was: reset currentAmmo to s.magSize on every equip. That is the ammo-reset
-- bug -- it treated a full magazine as a property of the weapon CLASS rather
-- than of the instance the player is carrying.
local function loadActiveWeapon()
	local item = Inventory.Active(State)

	if not item then
		State.currentWeaponStats = nil
		State.currentAmmo, State.reserveAmmo = 0, 0
		return
	end

	State.currentWeaponStats = Inventory.Stats(item)
	Inventory.Pull(State)   -- ammo comes FROM the item, not from magSize

	-- (A reload under way is Weapons.OnEquipped's to end, just after this: it
	-- has to know there was one, to tell the server. Cleared here, as it
	-- was, the server never heard, and loaded the gun you had put away.)
end

-- The held thing's poses on our own body, arms only. Loaded again, once,
-- when the arms-only copies arrive -- if it is still the same thing.
local function loadPuppetWeaponSet()
	local animator = getAnimator(State.playerPuppet)
	if not animator then return end
	local stats = State.currentWeaponStats
	safeStop(State.currentPuppetOverlay, 0.1)
	State.currentPuppetOverlay = nil
	safeStop(puppetOneShot, 0.1)
	puppetOneShot = nil
	destroyTrackSet(State.puppetWeaponTracks)
	State.puppetWeaponTracks = loadTrackSet(animator,
		armsOnly(AnimDefs.WeaponSet(stats, Config.avi_weaponanims), function()
			if State.currentWeaponStats == stats and getAnimator(State.playerPuppet) == animator then
				loadPuppetWeaponSet()
			end
		end),
		Enum.AnimationPriority.Action2)
	Shells.Hook(State.puppetWeaponTracks, stats, "self")
end

local function updatePuppetWeapon()
	local rev = State.inventoryRev or 0
	if Visuals.renderedPuppetSlot == State.activeSlot
		and Visuals.renderedPuppetRev == rev then
		return
	end

	-- NO FLUSH OF THE OUTGOING WEAPON. There used to be one: it pointed
	-- activeSlot back at the slot NUMBER last rendered and wrote the live
	-- ammo into whatever was there. Once items could move between slots
	-- (a swap, the hotbar drag), that slot held something else by then --
	-- and State.currentAmmo had already been pulled from the NEW weapon --
	-- so a rifle's 30 / 90 landed on the pistol that took its place. The
	-- client then fired rounds the server knew it did not have, which read
	-- as infinite ammo until some unrelated push overwrote it. Every change
	-- to the live ammo already writes through to its item at the moment it
	-- happens (Weapons: the shot, finishReload), so there is nothing left to
	-- flush.

	Visuals.renderedPuppetSlot = State.activeSlot
	Visuals.renderedPuppetRev  = rev

	loadActiveWeapon()

	-- Hand off to Weapons so the recoil index, reload flag and next-fire gate
	-- reset with the slot.
	if type(Visuals.onWeaponEquipped) == "function" then
		pcall(Visuals.onWeaponEquipped, State.currentWeaponStats)
	end

	if EquipWeaponEvent then
		EquipWeaponEvent:FireServer(weaponNameForSlot(State.activeSlot) or "")
	end

	loadPuppetWeaponSet()
end

-- The arms' poses for whatever is held now -- the weapon's, or none. Run on
-- EVERY switch: switching to an empty slot used to return before this, so
-- the arms kept the last weapon's held pose (and whatever one-shot it was
-- in the middle of) over hands with nothing in them.
local function rebuildVmTracks(viewmodel)
	local animator = getAnimator(viewmodel)
	if not animator then return end
	safeStop(State.currentVmTrack, 0.1)
	safeStop(State.currentVmOverlay, 0.1)
	State.currentVmTrack = nil
	State.currentVmOverlay = nil
	vmOneShot = nil
	destroyTrackSet(State.vmTracks)
	destroyTrackSet(State.vmWeaponTracks)
	State.vmTracks = loadTrackSet(animator, AnimDefs.VIEWMODEL, Enum.AnimationPriority.Movement)
	State.vmWeaponTracks = loadTrackSet(animator, vmWeaponSet(), Enum.AnimationPriority.Action2)
	Shells.Hook(State.vmWeaponTracks, State.currentWeaponStats, "viewmodel")   -- its shell events
	holdIdle(animator, State.vmTracks)
	holdIdle(animator, State.vmWeaponTracks)

	local idle = State.vmTracks.Idle
	if idle then
		State.currentVmTrack = idle
		safePlay(idle, 0.1, "Idle")
	end
end

-- THE SAME GUN, REFITTED: an attachment or camo changed (the gunsmith,
-- a preset) and the server handed back the same item -- same id, same
-- slot -- as a different class. Its model is rebuilt in hand; it is not
-- drawn again (no Equip animation, sound or equip delay). Also when the slot
-- went empty for a moment in between (the swap is take, then give).
local heldItem = { id = nil, slot = nil, leftAt = nil }
local function refitted()
	local item = Inventory.Get(State, State.activeSlot)
	local id = item and item.id or nil
	local now = State.gameTime or 0
	local same = id ~= nil and heldItem.id == id and heldItem.slot == State.activeSlot
		and (heldItem.leftAt == nil or now - heldItem.leftAt < 2)
	if id ~= nil then
		heldItem.id, heldItem.slot, heldItem.leftAt = id, State.activeSlot, nil
	elseif heldItem.id ~= nil and heldItem.leftAt == nil then
		heldItem.leftAt = now
	end
	return same
end

local function updateViewmodelWeapon(viewmodel)
	local rev = State.inventoryRev or 0
	if Visuals.renderedVmSlot == State.activeSlot
		and Visuals.renderedVmRev == rev then
		return
	end

	local vmHand = viewmodel:FindFirstChild("Right Arm")
	if not vmHand then return end

	Visuals.renderedVmSlot = State.activeSlot
	Visuals.renderedVmRev  = rev
	local refit = refitted()

	local old = viewmodel:FindFirstChild("LocalWeapon")
	if old then old:Destroy() end
	-- Its grip joint too: it hangs off the arm, not the weapon, so it outlived
	-- every swap -- and an animation keyed on "Handle" could drive a stale
	-- one still naming the last gun's Handle instead of this one.
	for _, joint in ipairs(vmHand:GetChildren()) do
		if joint.Name == "WeaponGrip" and joint:IsA("JointInstance") then joint:Destroy() end
	end

	local targetWeapon = weaponNameForSlot(State.activeSlot)
	if not targetWeapon or targetWeapon == "" then
		rebuildVmTracks(viewmodel)
		return
	end

	-- Registry, not a raw FindFirstChild: targetWeapon is now guaranteed to be
	-- the canonical class, but routing through Model() keeps the one lookup
	-- rule in one place when pickups start naming things.
	local template = WeaponRegistry.HeldModel(targetWeapon)
	if not template then
		rebuildVmTracks(viewmodel)
		return
	end

	local weapon = template:Clone()
	weapon.Name = "LocalWeapon"
	weapon.Parent = viewmodel
	stripPhysics(weapon)
	cacheViewmodelParts(viewmodel)   -- re-cache: the weapon's parts are new

	-- A placeholder model -- one box, no PrimaryPart, no grip -- is held by
	-- that part at its centre (as the server holds it on the puppet), so
	-- content can ship as boxes and be replaced by real art later.
	local handle = ItemRegistry.HandleOf(weapon)
	if not handle then
		warnOnce("no_primary_" .. targetWeapon, "'%s' has no parts to hold.", targetWeapon)
		rebuildVmTracks(viewmodel)
		return
	end
	-- Unanchored, or the grip below cannot move it: a world model is saved
	-- anchored (every placeholder box is), and an anchored part stays put
	-- while the hand moves on without it. The puppet always did this.
	ItemRegistry.HoldTogether(weapon, handle)

	local armGrip = vmHand:FindFirstChild(GRIP_ATT)
	if not armGrip then
		rebuildVmTracks(viewmodel)
		return
	end
	-- Motor6D, not RigidConstraint: only Motor6Ds are animatable, and the
	-- joint name is what the Animation Editor keys against. Where it is
	-- held: its GripAttachment, the item's `grip`, or -- a placeholder box --
	-- as the weapon it is held like is held, its handle renamed to match so
	-- that weapon's animations move it (ItemRegistry.GripFor).
	local c1, handleName = ItemRegistry.GripFor(targetWeapon, handle, armGrip.CFrame, "viewmodel", Config.cl_holdlike)
	if handleName and not weapon:FindFirstChild(handleName, true) then handle.Name = handleName end
	local grip = Instance.new("Motor6D")
	grip.Name  = "WeaponGrip"
	grip.Part0 = vmHand
	grip.Part1 = handle
	grip.C0 = armGrip.CFrame
	grip.C1 = c1
	grip.Parent = vmHand

	-- Weapon poses live on the weapon module, so the set is rebuilt per swap.
	rebuildVmTracks(viewmodel)

	-- (Refitted: still in your hands, not drawn again.)
	if not refit and State.vmWeaponTracks and State.vmWeaponTracks.Equip then
		Sounds.Push("weapon", "Equip")
		Visuals.PlayAnim("Equip", 0)
	end

	-- Gate firing on a config value rather than the animation length: a draw
	-- animation usually runs longer than the point you can realistically
	-- shoot from, and CS sets deploy time independently for the same reason.
	local s = State.currentWeaponStats
	if not refit then State.equipEndTime = State.gameTime + ((s and s.equipTime) or 0) end

	-- THE ITEM'S OWN DRESSING, last, on the model that now exists.
	--
	-- A torch has to put a light on the thing in your hand, and only the item
	-- knows that. Given the model rather than left to find it, because "find
	-- the viewmodel" is a different answer on the puppet and on a dropped
	-- pickup -- and the same hook is meant to serve all three as those learn
	-- to call it.
	local render = ItemRegistry.ClientHook(s, "OnRender")
	if render then
		local ok, err = pcall(render, weapon, Inventory.Active(State), "viewmodel")
		if not ok then
			warnOnce("render_" .. targetWeapon,
				"OnRender error on '%s': " .. tostring(err), targetWeapon)
		end
	end
end

--=====================================================================
-- VIEWMODEL
--=====================================================================

--=====================================================================
-- WALL PUSHBACK
--=====================================================================
-- Source keeps the viewmodel out of geometry by giving it its own depth
-- range. Roblox has no such thing, so the gun is retracted along the
-- camera's forward axis instead until the muzzle clears the obstruction.
--
-- Measurement point is MuzzleAttachment on the barrel. Models without one
-- (knives) fall back to the most-forward corner of the weapon's bounding
-- box, so the attachment is an accuracy upgrade, not a requirement.
--
-- The viewmodel lives under Camera, not workspace, so it can never be hit
-- by the cast. Only the local body and puppet need excluding.

local MUZZLE_ATT = "MuzzleAttachment"

local vmPushback     = 0     -- smoothed, studs
local vmMuzzleWeapon = nil   -- LocalWeapon instance the cache was built from
local vmMuzzleAtt    = nil
local vmMuzzleLocal  = nil   -- fallback offset, relative to the vm pivot

local pushParams = RaycastParams.new()
pushParams.FilterType       = Enum.RaycastFilterType.Exclude
pushParams.IgnoreWater      = true
pushParams.RespectCanCollide = true

-- THE WORLD ONLY. pushParams has RespectCanCollide set, and plenty that
-- collides is no wall: a zombie on your muzzle, a corpse or ragdoll at your
-- feet, a team-mate, a training dummy, a shell case, a gun on the floor.
-- Any of them would lower the gun as if against a wall -- and, pushed far
-- enough (wp_wallBlock), stop it firing at the very thing in front of it.
-- Their folders and bodies are left out, rebuilt twice a second (the server
-- owns most of them, and a map reload replaces them); anything else with a
-- body that the cast still meets is left out from then on (pushExtra).
-- So is anything you can't see (pushClear): a clip brush, a trigger, a
-- barricade's window, an invisible wall -- no gun bumps into thin air.
local CollectionService = game:GetService("CollectionService")
local PlayersService = game:GetService("Players")

local PUSH_IGNORE_FOLDERS = { "WeaponDrops", "BulletFX", "NPCs", "Ragdolls" }
local pushFilterAt = -math.huge
local pushFilterBody = nil
local pushExtra = {}   -- [Model] = true: a body the cast met
local pushClear = {}   -- [BasePart] = true: an invisible part the cast met

-- Bodies and loose things, everyone's and yours: for the gun's cast here and
-- the camera's (ceilingFilter), so neither meets what the other passes.
local function addBodies(add)
	add(State.playerBody)
	add(State.playerPuppet)
	for _, name in ipairs(PUSH_IGNORE_FOLDERS) do add(workspace:FindFirstChild(name)) end
	for _, f in ipairs(workspace:GetChildren()) do
		if f:GetAttribute("GlacierLoose") == true then add(f) end
	end
	-- Everyone's hull, with their puppet inside it.
	for _, plr in ipairs(PlayersService:GetPlayers()) do
		add(workspace:FindFirstChild(plr.UserId .. "RawBody"))
	end
	for _, model in ipairs(CollectionService:GetTagged("TrainingDummy")) do add(model) end
	local kept = 0
	for model in pairs(pushExtra) do
		if model.Parent and kept < 48 then
			add(model)
			kept += 1
		else
			pushExtra[model] = nil
		end
	end
end

local function refreshPushFilter(force)
	local t = os.clock()
	if not force and State.playerBody == pushFilterBody and t - pushFilterAt < 0.5 then return end
	pushFilterAt, pushFilterBody = t, State.playerBody

	local list = {}
	local function add(inst) if inst then table.insert(list, inst) end end
	addBodies(add)
	-- (One made visible since counts again.)
	local kept = 0
	for part in pairs(pushClear) do
		if part.Parent and part.Transparency >= 0.95 and kept < 96 then
			add(part)
			kept += 1
		else
			pushClear[part] = nil
		end
	end
	pushParams.FilterDescendantsInstances = list
end

-- A part you can't see: (nearly) fully transparent, with no decal,
-- texture or surface GUI on it showing something.
local function unseen(inst)
	if not inst:IsA("BasePart") or inst == workspace.Terrain then return false end
	if inst.Transparency < 0.95 then return false end
	for _, c in ipairs(inst:GetChildren()) do
		if (c:IsA("Decal") and c.Transparency < 0.95) or (c:IsA("SurfaceGui") and c.Enabled) then return false end
	end
	return true
end

-- The body a part belongs to, if it belongs to one: a model with a
-- Humanoid, a training dummy, or anything that has died (a corpse).
local function bodyOfPart(inst)
	local model = inst:FindFirstAncestorOfClass("Model")
	while model do
		if model:FindFirstChildOfClass("Humanoid") or model:GetAttribute("Dead") ~= nil
			or CollectionService:HasTag(model, "TrainingDummy") then
			return model
		end
		model = model:FindFirstAncestorOfClass("Model")
	end
	return nil
end

-- Most-forward corner of the model, in pivot space. -Z is forward.
local function measureFallbackOffset(vm, weapon)
	local ok, cf, size = pcall(weapon.GetBoundingBox, weapon)
	if not ok or not cf then return CFrame.new(0, 0, -2) end

	local pivot = vm:GetPivot()
	local best, bestZ = nil, math.huge
	for x = -1, 1, 2 do
		for y = -1, 1, 2 do
			for z = -1, 1, 2 do
				local world = cf:PointToWorldSpace(size * Vector3.new(x, y, z) * 0.5)
				local lp = pivot:PointToObjectSpace(world)
				if lp.Z < bestZ then bestZ, best = lp.Z, lp end
			end
		end
	end
	return CFrame.new(best or Vector3.new(0, 0, -2))
end

-- Returns studs to retract. desiredPivot is the UNPUSHED pose: measuring
-- against the pushed one would feed the result back into its own input and
-- oscillate.
local function pushbackOffset(vm, desiredPivot, deltaTime)
	if Config.vm_pushback == false then
		vmPushback = 0
		return 0
	end

	local weapon = vm:FindFirstChild("LocalWeapon")
	if weapon ~= vmMuzzleWeapon then
		vmMuzzleWeapon, vmMuzzleAtt, vmMuzzleLocal = weapon, nil, nil
		if weapon then
			local att = weapon:FindFirstChild(MUZZLE_ATT, true)
			if att and att:IsA("Attachment") then
				vmMuzzleAtt = att
			else
				vmMuzzleLocal = measureFallbackOffset(vm, weapon)
			end
		end
	end

	local muzzleWorld
	if vmMuzzleAtt and vmMuzzleAtt.Parent then
		-- Relative to the CURRENT pivot, which already contains last frame's
		-- pushback -- so the offset itself comes out pushback-free, and it
		-- tracks the reload/fire animations for free.
		local rel = vm:GetPivot():ToObjectSpace(vmMuzzleAtt.WorldCFrame)
		muzzleWorld = (desiredPivot * rel).Position
	elseif vmMuzzleLocal then
		muzzleWorld = (desiredPivot * vmMuzzleLocal).Position
	else
		vmPushback = 0
		return 0
	end

	local camCF   = cam.CFrame
	local reach   = -camCF:PointToObjectSpace(muzzleWorld).Z
	local castLen = math.max(reach + (Config.vm_pushbackMargin or 0.25), 0.05)

	refreshPushFilter()

	local radius = math.max(Config.vm_pushbackRadius or 0.3, 0.05)
	local ok, hit = pcall(workspace.Spherecast, workspace,
		camCF.Position, radius, camCF.LookVector * castLen, pushParams)
	-- A body is no wall, nor is a part you can't see: leave it out and
	-- look again.
	for _ = 1, 4 do
		if not (ok and hit) then break end
		local body = bodyOfPart(hit.Instance)
		if body then
			pushExtra[body] = true
		elseif unseen(hit.Instance) then
			pushClear[hit.Instance] = true
		else
			break
		end
		refreshPushFilter(true)
		ok, hit = pcall(workspace.Spherecast, workspace,
			camCF.Position, radius, camCF.LookVector * castLen, pushParams)
	end

	local target = 0
	if ok and hit then
		target = math.clamp(castLen - hit.Distance, 0, Config.vm_pushbackMax or 1.5)
	end
	
	-- Retract fast, return slow.
	local rate = (target > vmPushback)
		and (Config.vm_pushbackInSpeed or 30)
		or  (Config.vm_pushbackOutSpeed or 12)

	local dt = math.max(deltaTime or 0, 0) * (State.timeScale or 1)
	vmPushback += (target - vmPushback) * (1 - math.exp(-rate * dt))
	if vmPushback < 0.001 then vmPushback = 0 end

	return vmPushback
end

local function buildViewmodel()
	local template = Content.Find("viewmodel")
	if not template then
		warnOnce("no_vm", "No 'viewmodel' model in ReplicatedStorage.GlacierAssets (or ReplicatedStorage).")
		return nil
	end

	local vm = template:Clone()
	HandHeld.Strip(vm)      -- (arms made from an avatar with a sword in its hand)
	if not vm.PrimaryPart then
		vm.PrimaryPart = vm:FindFirstChild("Torso")
		if not vm.PrimaryPart then
			warnOnce("no_vm_root", "Viewmodel has no Torso to use as PrimaryPart.")
		end
	end

	local animate = vm:FindFirstChild("Animate")
	if animate then animate:Destroy() end

	-- Keep the Humanoid: Shirt, Pants and Body Colors are applied by it.
	-- An AnimationController can play animations but won't render clothing.
	-- Disable the state machine instead, so it doesn't fight hand-authored
	-- animations or try to ragdoll.
	local hum = vm:FindFirstChildOfClass("Humanoid")
	if hum then
		hum.EvaluateStateMachine = false
		hum.RequiresNeck = false
		hum.BreakJointsOnDeath = false
		hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
		hum.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
		if not hum:FindFirstChildOfClass("Animator") then
			Instance.new("Animator").Parent = hum
		end
	end

	vm.Parent = cam

	for _, d in ipairs(vm:GetDescendants()) do
		if d:IsA("BasePart") then d.Anchored = false end
	end

	if vm.PrimaryPart then
		vm.PrimaryPart.Anchored = true
	end
	stripPhysics(vm)
	cacheViewmodelParts(vm)

	Visuals.SetupViewmodel(vm)
	return vm
end

local function destroyViewmodel()
	if not State.viewmodel then return end
	for _, c in ipairs(vmConnections) do c:Disconnect() end
	table.clear(vmParts)
	table.clear(vmConnections)
	destroyTrackSet(State.vmTracks)
	destroyTrackSet(State.vmWeaponTracks)
	State.viewmodel:Destroy()
	State.viewmodel = nil
	State.vmTracks = nil
	State.vmWeaponTracks = nil
	State.currentVmTrack = nil
	State.currentVmOverlay = nil
	
	
	vmOneShot = nil
	vmPushback     = 0
	vmMuzzleWeapon = nil
	vmMuzzleAtt    = nil
	vmMuzzleLocal  = nil
	Visuals.renderedVmSlot = -1
	-- The next viewmodel is a new model and needs dressing too. Left set, a
	-- rebuilt viewmodel (back from third person, or a weapon drawn from
	-- empty hands) came back in bare arms.
	clothingApplied = false
end

-- AIMING DOWN THE SIGHTS with no Aim animation of its own (Player/Scope,
-- State.adsAmount): the gun brought to the middle of the view, its sight on
-- the line of fire. The sight is the weapon's `ads.sight`, else an
-- AimAttachment / SightAttachment / Sight / AimPoint on the model; turned
-- so the line from it to the muzzle points straight ahead. With no sight,
-- the muzzle goes to the middle across, and the top of the gun just under
-- the middle: you look along it, over the top, as down iron sights. Measured
-- from where the gun was last frame, relative to the arms, so it doesn't
-- chase itself. A weapon's `ads.offset` places it by hand instead.
local SIGHT_NAMES = { "AimAttachment", "SightAttachment", "Sight", "AimPoint" }

local function pointOf(inst)
	if inst:IsA("Attachment") then return inst.WorldPosition end
	if inst:IsA("BasePart") then return inst.Position end
	return nil
end

-- What aiming looks for on a gun -- its sight, muzzle and own Optic point --
-- found once per gun model rather than searched for through every part
-- (and every camo texture) each frame you aim. [weapon] = { [what] = inst | false }
local adsFound = setmetatable({}, { __mode = "k" })
local function adsLookup(weapon, what, find)
	local got = adsFound[weapon]
	if not got then
		got = {}
		adsFound[weapon] = got
	end
	local v = got[what]
	if v == nil or (v and not v.Parent) then
		v = find() or false
		got[what] = v
	end
	return v or nil
end

-- The gun's own axes, from its Optic point (down the barrel, top up), not
-- one inside an attachment's piece.
local function gunOptic(weapon)
	for _, d in ipairs(weapon:GetDescendants()) do
		if d:IsA("Attachment") and d.Name == "Optic" then
			local inside = false
			local node = d.Parent
			while node and node ~= weapon do
				if string.sub(node.Name, 1, 9) == "Gunsmith_" then inside = true break end
				node = node.Parent
			end
			if not inside then return d end
		end
	end
	return nil
end
local function gunAxes(weapon)
	local optic = adsLookup(weapon, "optic", function() return gunOptic(weapon) end)
	return optic and optic.WorldCFrame or nil
end

local function adsPlace(vm, desired, amount, spec)
	if typeof(spec.offset) == "CFrame" then
		return desired:Lerp(desired * spec.offset, amount)
	end
	local weapon = vm:FindFirstChild("LocalWeapon")
	if not weapon then return desired end
	local sight = adsLookup(weapon, "sight:" .. tostring(spec.sight), function()
		for _, name in ipairs(spec.sight and { spec.sight } or SIGHT_NAMES) do
			local found = weapon:FindFirstChild(name, true)
			if found and pointOf(found) then return found end
		end
		return nil
	end)
	local muzzle = adsLookup(weapon, "muzzle", function() return weapon:FindFirstChild("MuzzleAttachment", true) end)
	if not (sight or muzzle) then return desired end
	local pivot = vm:GetPivot()
	local camCF0 = cam.CFrame
	-- AN OPTIC ON THE GUN (the gunsmith's, ads.useSight): turned by the
	-- gun's own axes -- its Optic point, else the sight's -- so the barrel
	-- points straight ahead and the gun sits level, not tipped up along
	-- the line from a raised sight down to the muzzle; and brought to
	-- `ads.distance` in front of the eye (its eye relief), not left as far
	-- off as it was at the hip.
	if sight and spec.useSight and sight:IsA("Attachment") then
		local axes = gunAxes(weapon) or sight.WorldCFrame
		local sp = pivot:ToObjectSpace(CFrame.new(sight.WorldPosition) * axes.Rotation)
		local dist = math.max(tonumber(spec.distance) or 1.1, 0.2)
		local want = CFrame.new(0, 0, -dist) * sp:Inverse()
		return camCF0 * camCF0:ToObjectSpace(desired):Lerp(want, amount)
	end
	if not sight then
		-- No sight: along the top of the gun. Its highest point in view
		-- (the corners of its box, where they'd be) just under the middle,
		-- its muzzle in the middle across.
		local camCF = cam.CFrame
		local rel = camCF:ToObjectSpace(desired)
		local boxCF, size = weapon:GetBoundingBox()
		local half = size / 2
		local top = -math.huge
		for _, sx in ipairs({ -1, 1 }) do
			for _, sy in ipairs({ -1, 1 }) do
				for _, sz in ipairs({ -1, 1 }) do
					local corner = boxCF * Vector3.new(half.X * sx, half.Y * sy, half.Z * sz)
					local p = rel * pivot:PointToObjectSpace(corner)
					if p.Y > top then top = p.Y end
				end
			end
		end
		local m = rel * pivot:PointToObjectSpace(muzzle.WorldPosition)
		local shift = Vector3.new(-m.X, -0.04 - top, 0) * amount
		return camCF * (CFrame.new(shift) * rel)
	end
	local sp = pivot:PointToObjectSpace(pointOf(sight or muzzle))
	local mp = muzzle and pivot:PointToObjectSpace(muzzle.WorldPosition) or nil
	local camCF = cam.CFrame
	local rel = camCF:ToObjectSpace(desired)          -- the arms where they'd be, in camera space
	local s = rel * sp                                -- the sight, in camera space
	local rot = CFrame.identity
	if sight and mp and (mp - sp).Magnitude > 0.2 then
		local f = rel:VectorToWorldSpace(mp - sp).Unit
		local want = Vector3.new(0, 0, -1)
		local axis = f:Cross(want)
		local angle = math.acos(math.clamp(f:Dot(want), -1, 1))
		-- At most a quarter turn's worth of a model's odd lines.
		angle = math.min(angle, math.rad(25))
		if axis.Magnitude > 1e-4 and angle > 1e-3 then
			rot = CFrame.fromAxisAngle(axis.Unit, angle * amount)
		end
	end
	local target = Vector3.new(0, sight and 0 or -0.14, tonumber(spec.distance) and -math.abs(spec.distance) or s.Z)
	return camCF * (CFrame.new(s:Lerp(target, amount)) * rot * CFrame.new(-s) * rel)
end

-- viewPunch is passed in rather than re-read, so the arms and the camera
-- always agree even mid-frame.
local function updateViewmodel(viewPunch, deltaTime)
	if not State.viewmodel then
		State.viewmodel = buildViewmodel()
	end

	local vm = State.viewmodel
	if not (vm and vm.PrimaryPart) then return end

	-- Until it has dressed once, every frame; after, a look a second for
	-- a change of clothes (worn gear).
	clothingCheck -= deltaTime
	if not clothingApplied or clothingCheck <= 0 then
		clothingCheck = 1
		clothingApplied = applyViewmodelClothing(vm)
	end

	local offset = CFrame.new(
		Config.viewmodel_offset_x or -0.8,
		Config.viewmodel_offset_y or -1.5,
		Config.viewmodel_offset_z or 0.25
	) * CFrame.Angles(
		math.rad(Config.vm_pitch or 0),
		math.rad(Config.vm_yaw or 0),
		math.rad(Config.vm_roll or 0)
	)

	local base = cam.CFrame
	if Config.vp_lockPitch then
		-- Camera position, yaw only: the arms stay level while you look up and
		-- down. The yaw punch still has to be folded in by hand here, since
		-- this path rebuilds the rotation from scratch instead of inheriting
		-- it from cam.CFrame.
		base = CFrame.new(cam.CFrame.Position)
			* Flip.Turn(CFrame.Angles(0, math.rad((State.cameraX or 0) - viewPunch.X), 0))
	end

	-- THE WEAPON'S OWN PLACE in view, on top of the player's settings: its
	-- module's viewmodelOffset (a CFrame, or a Vector3 for position only) --
	-- what Dev Tools' Weapons tab moves. Camera space: x right, y up, z back.
	local own = State.currentWeaponStats and State.currentWeaponStats.viewmodelOffset
	if typeof(own) == "Vector3" then own = CFrame.new(own) end
	if typeof(own) == "CFrame" then offset = offset * own end

	-- LYING DOWN (prone, downed): the eye is a stud or two off the floor, and
	-- the arms in their usual place under it would be buried in it -- raised
	-- into view (vm_proneLift), eased in and out.
	local liftWant = (State.isProne or State.isDowned) and (tonumber(Config.vm_proneLift) or 0.9) or 0
	State.vmLift = (State.vmLift or 0) + (liftWant - (State.vmLift or 0)) * (1 - math.exp(-8 * deltaTime))
	if State.vmLift > 0.001 then offset = CFrame.new(0, State.vmLift, 0) * offset end

	-- QUICK MELEE with no Melee animation of its own: the gun shoved forward
	-- and across in a short swipe, and back (Player/Weapons starts it).
	local meleeOffset = CFrame.identity
	-- The knife out (Player/Knife), on its own arms: the gun down out of
	-- the way while it is.
	-- (Or a card in your left hand: Player/CardHand.)
	local dip = math.max(Knife.Place(base * offset), CardHand.Place(cam.CFrame))
	if dip > 0.001 then
		meleeOffset = CFrame.new(0.25 * dip, -1.7 * dip, 0.4 * dip)
			* CFrame.Angles(math.rad(-40 * dip), math.rad(-10 * dip), math.rad(20 * dip))
	elseif State.meleeStart and not State.meleeAnim and not (State.knife and State.knife.pull) then
		local t = ((State.gameTime or 0) - State.meleeStart) / 0.42
		if t >= 0 and t < 1 then
			local k = t < 0.3 and math.sin(t / 0.3 * math.pi / 2) or math.cos((t - 0.3) / 0.7 * math.pi / 2)
			meleeOffset = CFrame.new(-0.35 * k, -0.2 * k, -1.1 * k)
				* CFrame.Angles(math.rad(-8 * k), math.rad(28 * k), math.rad(-40 * k))
		end
	end

	-- Aimed (down the sights, or through a scope the gun is seen with): none of the bob
	-- and sway, which are about the arms' root and would have the sights off the shot.
	-- What there is instead is about your eye, whatever brought the gun up (Aim or ScopeIn
	-- animation, its sight, ads.offset).
	local ads = tonumber(State.adsAmount) or 0
	local aimed = math.clamp(tonumber(State.aimAmount) or 0, 0, 1)
	local bob, sway = ViewBob.vmOffset, ViewSway.offset
	if aimed > 0 then
		bob = CFrame.identity:Lerp(bob, 1 - aimed)
		sway = CFrame.identity:Lerp(sway, 1 - aimed)
	end
	local desired = base * offset * bob * sway
	if ads > 0 and State.adsSpec and not State.adsAnimated then
		desired = adsPlace(vm, desired, ads, State.adsSpec)
	end
	if aimed > 0 then
		desired = cam.CFrame * CFrame.identity:Lerp(ViewBob.aimOffset * ViewSway.aimOffset, aimed) * cam.CFrame:ToObjectSpace(desired)
	end
	-- The melee's push (the knife's dip, the shove) LAST, so aiming -- which
	-- puts the gun back at the sights -- cannot undo it.
	desired = desired * meleeOffset

	-- Retract along the CAMERA's forward axis, not the viewmodel's: the vm
	-- carries pitch/yaw/roll tweaks and bob, and pushing along those would
	-- drift the gun sideways as it retracts.
	--
	-- AGAINST A WALL (WallPush). Past a third of the way back a gun is LOWERED --
	-- tipped muzzle-down and dropped -- the way you hold one you cannot
	-- point; pushed far enough (wp_wallBlock of the way) it will not fire
	-- (State.gunBlocked; Player/Weapons). A blade: hardly back, and it always swings.
	local push, lower, blocked = WallPush.Place(State.currentWeaponStats,
		pushbackOffset(vm, desired, deltaTime), Config.vm_pushbackMax, Config.wp_wallBlock)
	local final = desired - cam.CFrame.LookVector * push
	local rot = tonumber(Config.vm_pushbackRotate) or 0
	if rot ~= 0 and lower > 0 then
		final = final * CFrame.new(0, -0.35 * lower, 0) * CFrame.Angles(math.rad(-rot * lower), 0, 0)
	end
	State.gunBlocked = blocked
	-- An arm swung past your eyes: off from them, and see-through (ArmsClear).
	final = ArmsClear.Place(vm, final, State.currentWeaponStats, ads, deltaTime)

	vm:PivotTo(final)
	updateViewmodelWeapon(vm)
	-- Something held in view rather than in the hand (a shield): placed
	-- from the eye, with the bob and sway (ViewHold).
	ViewHold.Apply(vm, base * bob * sway, State.currentWeaponStats)

	-- Out of sight behind a scope's picture (Player/Scope): hidden, not
	-- moved, so its muzzle is still where rounds are drawn leaving from.
	local hide = State.scopeHideViewmodel == true
	if vmHiddenFor ~= vm or vmHidden ~= hide then
		vmHiddenFor, vmHidden = vm, hide
		for _, d in ipairs(vm:GetDescendants()) do
			if d:IsA("BasePart") or d:IsA("Decal") then
				d.LocalTransparencyModifier = hide and 1 or 0
			elseif LocalHide.IsEffect(d) then
				-- A reticle's GUI, a trail, particles: hidden with it.
				LocalHide.Set(d, hide)
			end
		end
	end
	ArmsClear.Show(vm, hide or ViewHold.Of(State.currentWeaponStats) ~= nil)
end

--=====================================================================
-- MAIN UPDATE
--=====================================================================

local function guard(key, fn, ...)
	local ok, err = pcall(fn, ...)
	if not ok then warnOnce("section_" .. key, "%s error: %s", key, tostring(err)) end
end

-- HOW HIGH A RIG'S ROOT STANDS ABOVE ITS FEET, measured from its joints in
-- their rest pose -- C0 and C1, never the parts' current CFrames, so an
-- animation already playing cannot skew it. Accessories are left out: a tail
-- that hangs to the floor is not a foot. Cached per puppet.
--
-- For the default R6 it is 3: legs 2, half a torso 1. Any rig, scaled or
-- not, R6 or R15, gets its own answer.
local hipHeights = setmetatable({}, { __mode = "k" })
local headHeights = setmetatable({}, { __mode = "k" })   -- the head's centre over the root, at rest

local function hipHeightOf(puppet)
	local cached = hipHeights[puppet]
	if cached ~= nil then return cached or nil end

	local root = puppet.PrimaryPart
	local joints = {}
	for _, joint in ipairs(puppet:GetDescendants()) do
		if joint:IsA("Motor6D") and joint.Part0 and joint.Part1 then
			table.insert(joints, joint)
		end
	end

	-- Every part's rest CFrame relative to the root, found by walking the
	-- joints out from it in whichever direction each one points.
	local rest = { [root] = CFrame.new() }
	local grew = true
	while grew do
		grew = false
		for _, joint in ipairs(joints) do
			local a, b = joint.Part0, joint.Part1
			if rest[a] and not rest[b] then
				rest[b] = rest[a] * joint.C0 * joint.C1:Inverse()
				grew = true
			elseif rest[b] and not rest[a] then
				rest[a] = rest[b] * joint.C1 * joint.C0:Inverse()
				grew = true
			end
		end
	end

	local lowest = math.huge
	for part, cf in pairs(rest) do
		if not part:FindFirstAncestorOfClass("Accessory") then
			local h = part.Size / 2
			for _, x in ipairs({ -h.X, h.X }) do
				for _, y in ipairs({ -h.Y, h.Y }) do
					for _, z in ipairs({ -h.Z, h.Z }) do
						lowest = math.min(lowest, (cf * Vector3.new(x, y, z)).Y)
					end
				end
			end
		end
	end

	local head = puppet:FindFirstChild("Head")
	headHeights[puppet] = head and rest[head] and rest[head].Position.Y or nil
	local hip = lowest < math.huge and -lowest or nil
	hipHeights[puppet] = hip or false
	return hip
end

-- The eye standing, over the hull's centre: the head of the rig at rest, its
-- feet on the floor (or at the offset a hand-tuned rig carries). nil: a rig
-- with no head on its joints.
local function standingEye(puppet, bodyScale)
	local hip = hipHeightOf(puppet)
	local head = headHeights[puppet]
	if not (hip and head) then return nil end
	local fh = puppet:FindFirstChild("forcedheightoffset")
	local root = fh and fh.Value or hip - State.baseSize.Y * bodyScale / 2
	return head + root + (tonumber(Config.mv_camHeadOffset) or 0.1) * bodyScale
end

-- How far the head's centre is over the root in the pose on the body now --
-- where the neck carries it, so a nod (LookPose turns the head with your
-- view, and its centre sinks as it turns) does not count. nil: no head.
local necks = setmetatable({}, { __mode = "k" })

local function headOverRoot(puppet)
	local head = puppet:FindFirstChild("Head")
	if not (head and head:IsA("BasePart")) then return nil end
	local rootY = Flip.Turn(puppet.PrimaryPart.Position).Y
	local neck = necks[puppet]
	if not (neck and neck.Part1 == head and neck:IsDescendantOf(puppet)) then
		neck = nil
		for _, j in ipairs(puppet:GetDescendants()) do
			if j:IsA("Motor6D") and j.Part1 == head and j.Part0 then
				neck = j
				break
			end
		end
		necks[puppet] = neck
	end
	if not (neck and neck.Part0) then return Flip.Turn(head.Position).Y - rootY end
	return Flip.Turn((neck.Part0.CFrame * neck.C0 * neck.C1:Inverse()).Position).Y - rootY
end

local eyeKnown, eyeBody, eyeScale = EyeHeight.New(), nil, nil

local CROUCHES = { CrouchIdle = true, CrouchWalk = true }

-- The body is not in its plain crouch, so its head says nothing about how low
-- one goes: a reload, a shot, a draw or a vault is on it; it is in the air
-- (its feet hang); a weapon's pose is played whole until its arms-only copy
-- comes -- or a scope is up, where every sway shakes the whole view.
local function bodyBusy(puppet)
	return State.scopeFov ~= nil
		or not State.isGrounded
		or Flip.Roll() ~= 0   -- (turning over)
		or not CROUCHES[Visuals.lastTargetState]
		or (trackAlive(puppetOneShot) and puppetOneShot.IsPlaying)
		or next(maskWaiters) ~= nil
		or BodyPose.Busy(puppet)
end

-- HOW FAR BELOW THE ROOT THE FEET ARE IN THE POSE PLAYING NOW -- not at
-- rest. A crouch lowers the torso and folds the legs, and by how much is up
-- to whoever made the animation; the rest-pose hip height assumes it lowers
-- the root by exactly what the legs fold, and a crouch that lowers it less
-- left the feet a stud above the floor. Measured in the root's own space,
-- so where the root is put this frame does not feed back into it. Legs and
-- feet only; nil for a rig without either.
local legParts = setmetatable({}, { __mode = "k" })

local function feetBelowRoot(puppet)
	local root = puppet.PrimaryPart
	local legs = legParts[puppet]
	if not legs then
		legs = {}
		for _, part in ipairs(puppet:GetDescendants()) do
			if part:IsA("BasePart") and part ~= root and not part:FindFirstAncestorOfClass("Accessory")
				and (part.Name:find("Leg") or part.Name:find("Foot")) and not R15Skin.Inside(part) then
				table.insert(legs, part)
			end
		end
		legParts[puppet] = legs
	end
	if #legs == 0 then return nil end

	local inv = root.CFrame:Inverse()
	local lowest = math.huge
	for _, part in ipairs(legs) do
		if part.Parent then
			-- The lowest of its eight corners: how far each half of it reaches
			-- down, whichever way up it is. (For every body, most frames.)
			local cf = inv * part.CFrame
			local h = part.Size / 2
			lowest = math.min(lowest, cf.Position.Y - math.abs(cf.RightVector.Y) * h.X
				- math.abs(cf.UpVector.Y) * h.Y - math.abs(cf.LookVector.Y) * h.Z)
		end
	end
	return lowest < math.huge and -lowest or nil
end

-- LEAN (avi_lean): the body tips a few degrees into where it is going
-- -- forward when running, a little sideways when strafing -- turning about
-- the feet, so they stay where they stand. Eased, and small on purpose:
-- it is there to read as weight, not to be noticed.
local leanPitch, leanRoll = 0, 0

local function leanAboutFeet(body, dt, lying)
	local max = math.rad(math.clamp(tonumber(Config.avi_lean) or 0, 0, 15))
	local targetPitch, targetRoll = 0, 0
	if max > 0 and not lying then
		local v = State.velocity or Vector3.zero
		local yaw = CFrame.Angles(0, select(2, Flip.Turn(body.CFrame):ToEulerAnglesYXZ()), 0)
		local ref = math.max(tonumber(Config.sv_maxspeed) or 22.7, 1)
		local forward = math.clamp(v:Dot(yaw.LookVector) / ref, -1.2, 1.2)
		local side = math.clamp(v:Dot(yaw.RightVector) / ref, -1.2, 1.2)
		targetPitch = -forward * max          -- top of the body toward the run
		targetRoll = -side * max * 0.6        -- and a little into a strafe
	end
	local a = 1 - math.exp(-(tonumber(Config.avi_leanrate) or 6) * dt)
	leanPitch += (targetPitch - leanPitch) * a
	leanRoll += (targetRoll - leanRoll) * a
	local half = body.Size.Y / 2
	return CFrame.new(0, -half, 0) * CFrame.Angles(leanPitch, 0, leanRoll) * CFrame.new(0, half, 0)
end

-- What the camera's own checks -- the ceiling, and the third-person camera's
-- walls -- pass through: every body and loose thing the gun's cast does
-- (addBodies), what you hold in view, and grenades, drones and turrets (a limb
-- flung over your head is no ceiling to duck under). Rebuilt twice a second,
-- and AT ONCE with a new body, puppet or viewmodel: Roblox can make a rig's
-- torso and head solid again whatever they are set to, and until the list knew
-- them your own could be a ceiling, and the view drop under it. A body the cast
-- still meets is left out from then on (EyeHeight.Past), not ducked under.
local ceilingParams = RaycastParams.new()
ceilingParams.FilterType = Enum.RaycastFilterType.Exclude
ceilingParams.RespectCanCollide = true
local ceilingFilterAt = -math.huge
local ceilingFor = {}   -- the body, puppet, viewmodel and camera it was built for
-- The third-person camera's: the same, and water is no wall to it.
local thirdParams = RaycastParams.new()
thirdParams.FilterType = Enum.RaycastFilterType.Exclude
thirdParams.RespectCanCollide = true
thirdParams.IgnoreWater = true

local function ceilingFilter(force)
	local t, c = os.clock(), ceilingFor
	if not force and t - ceilingFilterAt < 0.5
		and c.body == State.playerBody and c.puppet == State.playerPuppet
		and c.viewmodel == State.viewmodel and c.camera == workspace.CurrentCamera then
		return ceilingParams
	end
	ceilingFilterAt = t
	c.body, c.puppet, c.viewmodel, c.camera =
		State.playerBody, State.playerPuppet, State.viewmodel, workspace.CurrentCamera
	local ignore = {}
	local function add(inst) if inst then table.insert(ignore, inst) end end
	addBodies(add)
	add(State.viewmodel)
	add(workspace.CurrentCamera)
	for _, name in ipairs({ "Grenades", "Drones", "Turrets" }) do add(workspace:FindFirstChild(name)) end
	ceilingParams.FilterDescendantsInstances = ignore
	thirdParams.FilterDescendantsInstances = ignore
	return ceilingParams
end

local function leaveOut(body)
	pushExtra[body] = true
	ceilingFilter(true)
end

-- THE THIRD-PERSON CAMERA, over your shoulder and held out of walls: a ball
-- swept from your eyes to where it wants to be stops short of anything solid
-- (bodies, effects, water and whatever you can walk through are no wall).
-- In at once, so a wall is never seen from inside; back out smoothly once
-- the way is clear. cl_thirdperson_collide 0: through everything, as before.
-- With the zoom on (Player/ZoomCam), it is as far out as that says.
local THIRD_RADIUS = 0.5
local thirdShown = nil   -- the part of the full offset in use, 0..1

local function thirdPersonCamera(base, bodyScale, deltaTime)
	local offset = ZoomCam.On() and ZoomCam.Offset() * bodyScale or Vector3.new(2 * bodyScale, 0, 10 * bodyScale)
	local allowed = 1
	if Config.cl_thirdperson_collide ~= false then
		ceilingFilter()
		local origin = base.Position
		local delta = (base * CFrame.new(offset)).Position - origin
		local length = delta.Magnitude
		if length > 1e-3 then
			local hit = EyeHeight.Past(function()
				return workspace:Spherecast(origin, THIRD_RADIUS * bodyScale, delta, thirdParams)
			end, bodyOfPart, leaveOut)
			if hit then allowed = math.clamp(hit.Distance / length, 0, 1) end
		end
	end
	if not thirdShown or allowed < thirdShown then
		thirdShown = allowed
	else
		thirdShown += (allowed - thirdShown) * (1 - math.exp(-8 * deltaTime))
	end
	State.thirdCamDist = (offset * thirdShown).Magnitude
	return base * CFrame.new(offset * thirdShown)
end

-- SEE THROUGH YOURSELF in third person: your body, what it wears and what
-- it holds go see-through while you are in the way of what you look at.
-- Judged by your COLLISION HULL (State.playerBody, "<id>RawBody"), never
-- the drawn body: the body leans when you strafe, swings its arms, legs and
-- tail as you run, and tests against it faded you on every stride and
-- every sidestep. The hull is an upright box that does neither.
--
--   * the camera INSIDE the hull: avi_seethrough_inside, 0.95;
--   * the camera CLOSE to it -- nearer than avi_seethrough_dist (5)
--     studs -- or what you aim at HIDDEN behind it: the line from the
--     camera to the shot's landing point passes through it
--     (State.thirdAimHidden): avi_seethrough_amount, 0.75.
--
-- The hidden test is Crosshair's, made where the landing point is worked
-- out, against the camera of the SAME frame. Made here it met last frame's
-- landing point: turning, the camera swings round you, and the line to
-- where you were aiming a frame ago cut through your hull -- you faded
-- every time you looked left or right.
--
-- Once faded it HOLDS a moment (SELF_FADE_HOLD) before clearing, so a
-- flicker does not show. Character draws it, from State.selfFade;
-- avi_seethrough 1 turns it on: off, only the camera inside you does it (a wall
-- behind you pushed it in there), where you would see nothing but yourself.
local SELF_FADE_HOLD = 0.4
local selfFade, heldWant, heldUntil = 0, 0, 0

-- How far a point is from a part's box: 0 inside it.
local function distToBox(point, part)
	local p = part.CFrame:PointToObjectSpace(point)
	local h = part.Size * 0.5
	local q = Vector3.new(math.clamp(p.X, -h.X, h.X), math.clamp(p.Y, -h.Y, h.Y), math.clamp(p.Z, -h.Z, h.Z))
	return (p - q).Magnitude
end

local function updateSelfFade(cam, _puppet, bodyScale, deltaTime)
	local raw = 0
	local hull = State.playerBody
	if hull and hull.Parent and State.isThirdPerson and State.inVehicle ~= true then
		local camPos = cam.CFrame.Position
		local dist = distToBox(camPos, hull)
		if dist <= 0.15 * bodyScale then
			raw = tonumber(Config.avi_seethrough_inside) or 0.95
		elseif Config.avi_seethrough == true then
			local blocked = dist < (tonumber(Config.avi_seethrough_dist) or 5) * bodyScale
				or State.thirdAimHidden == true
			if blocked then raw = tonumber(Config.avi_seethrough_amount) or 0.75 end
		end
	end
	raw = math.clamp(raw, 0, 1)

	-- Held: up at once, down only once it has stayed down a moment.
	local now = os.clock()
	if raw >= heldWant or now >= heldUntil then heldWant = raw end
	if raw > 0 and raw >= heldWant then heldUntil = now + SELF_FADE_HOLD end

	selfFade += (heldWant - selfFade) * (1 - math.exp(-10 * deltaTime))
	if math.abs(selfFade - heldWant) < 0.005 then selfFade = heldWant end
	State.selfFade = selfFade
end

local rollShown = 0
local sprintFov = 0
local lie = Lying.New()   -- your body, going down and getting up

function Visuals.Update(deltaTime)
	local body   = State.playerBody
	local puppet = State.playerPuppet
	if not body or not puppet or not puppet.PrimaryPart then return end

	if Visuals.currentPuppet ~= puppet then
		State.puppetRootCFrame = nil   -- the last body's; this one is placed below
		lie = Lying.New()
		if not puppet:GetAttribute("VisualsTag") then
			-- Virtual clock, not os.clock(): every other timestamp in the
			-- project is gameTime, and mixing the two makes host_timescale
			-- sessions impossible to reason about.
			puppet:SetAttribute("VisualsTag", State.gameTime or 0)
		end
		Visuals.SetupPuppet(puppet)
	end

	applyTimescaleToTracks()

	local scaleValue = puppet:FindFirstChild("BodyScale")
	local bodyScale = (scaleValue and scaleValue:IsA("NumberValue")) and scaleValue.Value or 1

	--------------------------------------------------------------
	-- 1. PUPPET PLACEMENT
	--------------------------------------------------------------
	local targetHeightOffset, forcedHeight = 0, 0

	local lying = State.isDiving or State.isProne

	-- A rig that carries hand-tuned offsets keeps them, exactly as before.
	-- One that does not -- the default rig a fresh build makes -- stands its
	-- feet on the bottom of the hull, which has to be computed rather than
	-- fixed: crouching shrinks the hull with the feet planted, so its centre
	-- drops while the rig's root does not.
	local fh = puppet:FindFirstChild("forcedheightoffset")
	if fh then
		forcedHeight = fh.Value
		local fch = puppet:FindFirstChild("forcedcrouchedheightoffset")
		if fch and State.isCrouching then forcedHeight += fch.Value end
	elseif not lying then
		local hip = hipHeightOf(puppet)
		if hip then
			-- On the ground, the feet of the pose playing go on the bottom of
			-- the hull (feetBelowRoot); in the air the rest pose does, so a
			-- tucked jump lifts the feet rather than dropping the body -- and
			-- a hull crouched in the air has pulled its feet up by as much as
			-- it is shorter: the body hangs from where its head is, not
			-- stood on those feet at its full height, two studs higher.
			-- Bounded, so a broken animation cannot bury or launch the rig,
			-- and eased, so stepping between poses does not pop.
			local reach = hip
			if not State.isGrounded and State.baseSize then
				reach = hip - math.max(State.baseSize.Y * bodyScale - body.Size.Y, 0)
			end
			if State.isGrounded and Config.avi_plantfeet ~= false then
				local measured = feetBelowRoot(puppet)
				if measured then reach = math.clamp(measured, hip * 0.3, hip * 1.2) end
			end
			local ease = 1 - math.exp(-20 * deltaTime)
			State.puppetFootReach = (State.puppetFootReach or reach)
				+ (reach - (State.puppetFootReach or reach)) * ease
			forcedHeight = State.puppetFootReach - body.Size.Y / 2
		end
	end

	-- LYING DOWN, a dive's flight too (Lying): the root tipped over by what
	-- the animation playing does not do itself, and lowered onto the floor.
	-- (Standing, a hand-tuned rig's root is at the hull's middle.)
	local pitch, lift = Lying.Step(lie, deltaTime, lying, State.isDowned == true, Lying.Joint(puppet), bodyScale,
		not fh and hipHeightOf(puppet) or body.Size.Y / 2)
	State.currentPuppetPitch = pitch
	if lift then targetHeightOffset = lift - body.Size.Y / 2 end

	local lean = leanAboutFeet(body, deltaTime, lying)
	-- What we SEE of our own body: upright in first person. The lean turns
	-- about the feet, so at 12 degrees the shoulders travel a stud forward
	-- and back with every change of pace -- under a camera that does not
	-- move, that is the arms and legs in view sliding to and fro. Everyone
	-- else still sees the lean (PuppetSync sends the leaned root, below),
	-- and the hitboxes follow it.
	local ownLean = State.isThirdPerson and lean or CFrame.identity

	-- Our own arms and head follow the view too: seen in third person, and
	-- measured into the pose the server builds our hitboxes from -- and the
	-- held weapon's body offset moves them. JOINTS FIRST, ROOT LAST, as for
	-- every other body (LookPose.Apply): placing the root is what puts the
	-- limbs where the joints now say before the frame is drawn. The other
	-- way round, a joint written after it showed a frame late or not at all.
	LookPose.SetClimbing(puppet, State.onLadder == true and not State.inVehicle)
	BodyPose.Apply(puppet, State.currentWeaponStats ~= nil, deltaTime)
	LookPose.Apply(puppet, State.faceY or State.cameraY or 0, State.currentWeaponStats ~= nil, deltaTime)

	puppet.PrimaryPart.CFrame = body.CFrame
		* ownLean
		* CFrame.new(0, targetHeightOffset + forcedHeight, 0)
		* CFrame.Angles(State.currentPuppetPitch, 0, 0)

	--------------------------------------------------------------
	-- 2. SPEED + ANIMATION
	--------------------------------------------------------------
	local speed, source = getHorizontalSpeed(body, deltaTime)
	Visuals.lastSpeed = speed
	Visuals.lastSpeedSource = source

	local isMoving = (Visuals.lastMoving and speed > Visuals.moveThreshold)
		or (speed > Visuals.moveThresholdHigh)
	Visuals.lastMoving = isMoving

	guard("animation", updateLocomotion, speed, isMoving)

	--------------------------------------------------------------
	-- 3. CAMERA
	--------------------------------------------------------------
	-- THE EYE'S HEIGHT above the hull's centre. With mv_camAtHead, at the
	-- body's head, so a crouch lowers the view as far as the head goes -- the
	-- fixed crouch height put the eye in the torso. By the STANCE alone
	-- (Player/EyeHeight): a reload, a shot, the weapon's hold or a nod moves
	-- the head too, and none of them may move the view, or where shots start.
	-- Otherwise the fixed heights (cl_*CamHeight), blended through the duck.
	-- Lying down always uses the prone height.
	local standH  = Config.cl_standingCamHeight * bodyScale
	local duckH   = Config.cl_crouchingCamHeight * bodyScale
	local proneH  = Config.cl_proneCamHeight * bodyScale
	if eyeBody ~= puppet or eyeScale ~= bodyScale then
		eyeKnown, eyeBody, eyeScale = EyeHeight.New(), puppet, bodyScale
	end
	local targetCamHeight
	if lying then
		-- Downed sits propped up: a little higher than prone.
		targetCamHeight = State.isDowned and (proneH + 0.7 * bodyScale) or proneH
	elseif Config.mv_camAtHead == false then
		targetCamHeight = standH + (duckH - standH) * (State.duckFraction or 0)
	else
		-- From the root placed above, so it is this frame's pose; the root
		-- sits (offset) above the hull's centre.
		local over = headOverRoot(puppet)
		targetCamHeight = EyeHeight.Target(eyeKnown, {
			stand = standH, duck = duckH,
			range = (tonumber(Config.mv_camHeadRange) or 1) * bodyScale,
			rest = standingEye(puppet, bodyScale),
			head = over and over + targetHeightOffset + forcedHeight
				+ (tonumber(Config.mv_camHeadOffset) or 0.1) * bodyScale or nil,
			fraction = State.duckFraction or 0,
			busy = bodyBusy(puppet),
			now = os.clock(), scale = bodyScale,
		})
	end

	local camAlpha = 1 - math.exp(-12 * deltaTime)
	State.currentCamHeight = (State.currentCamHeight or targetCamHeight)
		+ (targetCamHeight - (State.currentCamHeight or targetCamHeight)) * camAlpha
	
	local snapped = State.snapRender   -- read before renderPosition clears it
	-- (From here on in your own world, up being up, until it is put on the screen: Player/Flip.
	-- Turning over, you roll about your middle: the view about where it looks, the body with it.)
	local renderPos = Flip.Turn(renderPosition(body))
	local roll = Flip.Roll()
	local rolled = roll ~= 0 and CFrame.Angles(0, 0, roll) or CFrame.identity
	local upright = math.cos(roll)   -- how much of your height is up as yet
	local eyeLag = smoothStairs(renderPos.Y, deltaTime * (State.timeScale or 1), bodyScale, snapped)

	-- On a ladder the body faces it (its face normal points back at you),
	-- whichever way you look, so the climb reads as a climb to everyone.
	local bodyYaw = select(2, Flip.Turn(body.CFrame):ToEulerAnglesYXZ())
	local n = State.onLadder and State.ladderNormal
	if typeof(n) == "Vector3" and Vector3.new(n.X, 0, n.Z).Magnitude > 0.1 then
		bodyYaw = math.atan2(n.X, n.Z)
	end
	local yawCF = CFrame.new(renderPos) * CFrame.Angles(0, bodyYaw, 0) * rolled
	local rest = CFrame.new(0, targetHeightOffset + forcedHeight, 0) * CFrame.Angles(State.currentPuppetPitch, 0, 0)
	-- (On a slope the box you move as has air under its middle: an R15 body is seen lower,
	-- on the ground there. Only seen: what is sent is where you are.)
	local middle = Flip.Turn(renderPos)
	local shown = (State.isThirdPerson and not lying and roll == 0) and middle.Y - Flip.Up(body.Size.Y / 2).Y or nil
	local low = FootGround.Lower(puppet, shown, middle, deltaTime * (State.timeScale or 1), Flip.Over())
	puppet.PrimaryPart.CFrame = Flip.Turn(yawCF * ownLean * rest) - Flip.Up(low)
	State.puppetRootCFrame = Flip.Turn(yawCF * lean * rest)   -- what PuppetSync sends: the lean included
	-- Where your eyes are on it, the middle of its head there: its own arms are seen from it (R15Drive).
	State.eyeOnBody = puppet.PrimaryPart.CFrame:PointToObjectSpace(middle
		+ Flip.Up((State.currentCamHeight + eyeLag - (tonumber(Config.mv_camHeadOffset) or 0.1) * bodyScale) * upright))
	State.puppetBox = middle - State.puppetRootCFrame.Position   -- and from there to the middle of the collision box (BodyBoxes)
	-- Recoil view punch. Already scaled by view_ratio and view_punch_extra by
	-- Weapons.PreRender -- do NOT scale it again here, and do NOT substitute
	-- State.recoilPunch (that one is the full punch, for bullets only).
	--
	-- Nothing is folded back into State.cameraX/Y: those stay pure mouse
	-- input, which is exactly what makes the view snap back to true aim when
	-- the trigger is released.
	-- And a hit's flinch (Player/Flinch): the camera's alone, like this.
	-- And being shot at's shake (Player/Suppression).
	-- And a blast's (Player/Explosions).
	local viewPunch = (State.recoilViewPunch or Vector2.zero) + Flinch.ViewOffset() + Suppression.ViewOffset()
		+ ExplosionFX.ViewOffset()
	State.cameraPunchShown = viewPunch   -- what an aimed shot follows (Player/Weapons)

	local camRotation = CFrame.Angles(0, math.rad(State.cameraX - viewPunch.X), 0)
		* CFrame.Angles(math.rad(State.cameraY + viewPunch.Y), 0, 0)
	-- UNDER THE CEILING. The body is taller than the hull it moves as, so in
	-- a vent or under a low beam the head -- and an eye placed at it -- can
	-- sit inside the geometry above, and the view looks over the top. A ray
	-- from the torso (the hull's centre) up to the eye; if it meets anything,
	-- the eye sits a little under where it did (mv_camCeilingClip).
	local eyeY = State.currentCamHeight + eyeLag
	-- Never below the hull's centre: under it is the floor you stand on.
	if not lying then eyeY = math.max(eyeY, 0) end
	State.eyeUnder = nil   -- what holds the eye down now (eye_debug)
	if Config.mv_camCeilingClip ~= false and eyeY > 0 then
		local margin = 0.35 * bodyScale
		local up = Flip.Up(eyeY + margin)
		local hit = EyeHeight.Past(function()
			return workspace:Raycast(middle, up, ceilingFilter())
		end, bodyOfPart, leaveOut)
		if hit then
			State.eyeUnder = hit.Instance
			eyeY = math.max(math.abs(hit.Position.Y - middle.Y) - margin, 0)
		end
	end

	-- Without the stair easing (eyeLag), which is a look and must not move a
	-- bullet: the eye height shots and +use come from (Weapons, Interact).
	State.eyeHeight = math.min(State.currentCamHeight, eyeY) * upright

	local baseCamCFrame = Flip.Turn(CFrame.new(renderPos + Vector3.new(0, eyeY * upright, 0))
		* camRotation * rolled)
	-- Roll pivots around the FINAL view axis, so it goes on after pitch, yaw
	-- and view punch. Physics computes the angle from lateral velocity
	-- (cl_rollangle); eased here, so a change of strafe direction leans the
	-- view over rather than flipping it.
	rollShown += ((State.cameraRoll or 0) - rollShown) * (1 - math.exp(-8 * deltaTime))
	-- THROUGH A SCOPE every turn of the view is magnified by the zoom, so
	-- the motion the view makes on its own -- the strafe roll, the camera
	-- bob -- is scaled down by as much: it moves across the screen as far
	-- zoomed in as out, instead of shaking it.
	local steady = 1
	if State.scopeFov then
		local base = math.rad(math.clamp(tonumber(Config.fov) or 70, 1, 120))
		steady = math.clamp(math.tan(math.rad(State.scopeFov) / 2) / math.tan(base / 2), 0, 1)
	end
	if math.abs(rollShown * steady) > 1e-3 then
		baseCamCFrame = baseCamCFrame * CFrame.Angles(0, 0, -math.rad(rollShown * steady))
	end
	
	-- SPRINTING WIDENS THE VIEW (cl_sprintFov degrees), by how far past run
	-- speed you actually are -- not by the key, so running into a wall does
	-- not zoom, and the hop between landings does not pump it -- eased both
	-- ways.
	local fovTarget = 0
	if State.isSprinting then
		local run = tonumber(Config.sv_maxspeed) or 22.7
		local sprint = math.max(tonumber(Config.sv_sprintspeed) or 29.1, run + 0.01)
		fovTarget = (tonumber(Config.cl_sprintFov) or 0) * math.clamp((speed - run) / (sprint - run), 0, 1)
	end
	sprintFov += (fovTarget - sprintFov) * (1 - math.exp(-6 * deltaTime))
	-- THE ZOOM, where a mode has it on: in or out of your eyes, before all that
	-- asks which (the view here, the body, the viewmodel).
	ZoomCam.Step(deltaTime)
	-- A SCOPE (Player/Scope) narrows the view instead, eased in and out.
	-- (A slowed moment closes it in a little: Player/SlowMotionFX.)
	cam.FieldOfView = State.scopeFov or ((Config.fov or 70) + sprintFov + ZoomCam.Push() - SlowMotionFX.Push())
	ViewBob.Update(deltaTime, speed)
	ViewSway.Update(deltaTime, speed)

	if State.isThirdPerson and not (ZoomCam.On() and State.inVehicle ~= true and ZoomCam.zoom.shown <= 0) then
		cam.CFrame = thirdPersonCamera(baseCamCFrame, bodyScale, deltaTime)
	else
		thirdShown = nil   -- next time, it starts where it may be
		State.thirdCamDist = nil
		local bob = ViewBob.camOffset
		if steady < 1 then bob = CFrame.identity:Lerp(bob, steady) end
		State.stepsSeen = steady < 1 and CFrame.identity:Lerp(ViewBob.steps, steady) or ViewBob.steps   -- (of it, the steps' own: HudMotion)
		cam.CFrame = baseCamCFrame * bob
	end
	updateSelfFade(cam, puppet, bodyScale, deltaTime)
	guard("underwater", updateUnderwater, cam)

	--------------------------------------------------------------
	-- 4. WEAPONS
	--------------------------------------------------------------
	Inventory.MigrateLegacy(State)

	guard("weapon", updatePuppetWeapon) -- replaced???

	--------------------------------------------------------------
	-- 5. VIEWMODEL
	--------------------------------------------------------------
	-- Only while something is held, and only when it is wanted
	-- (cl_showViewmodelMode: 0 shown, 1 hidden, 2 the body holds it instead).
	-- EMPTY HANDS ARE THE BODY'S OWN ARMS (avi_firstperson), which crouch,
	-- crouch-walk, sprint and jump exactly as the body does -- the viewmodel
	-- only ever had an idle and a walk, so crouching with nothing in your
	-- hands showed arms standing up.
	-- Dead: none, from the moment of death (State.dead, set by the death
	-- event; cleared with the next body).
	local wantViewmodel = not State.isThirdPerson
		and not State.dead
		and State.playerBody ~= nil
		and State.currentWeaponStats ~= nil
		and (tonumber(Config.cl_showViewmodelMode) or 0) == 0
	if wantViewmodel then
		Visuals.noVmSlot = nil
		guard("viewmodel", updateViewmodel, viewPunch, deltaTime)
		-- The menu's shot (MenuCam) looks at you from outside: the weapon in
		-- front of your eyes would hang in the air there. Moved out of sight,
		-- not destroyed -- closing the menu must not play its draw again.
		if State.menuShot and State.viewmodel then
			State.viewmodel:PivotTo(CFrame.new(0, -1e4, 0))
		end
	else
		State.gunBlocked = false   -- (measured by the viewmodel; none, nothing in the way)
		guard("viewmodel", destroyViewmodel)
		-- Empty-handed, the knife still comes up in first person; in third
		-- person (or dead) its arms are put away.
		local firstPerson = not State.isThirdPerson and not State.dead and State.playerBody ~= nil
		guard("knife", Knife.Place, firstPerson and cam.CFrame * CFrame.new(
			Config.viewmodel_offset_x or -0.8, Config.viewmodel_offset_y or -1.5, Config.viewmodel_offset_z or 0.25) or nil)
		guard("card", CardHand.Place, firstPerson and cam.CFrame or nil)
		-- The draw delay is set when the viewmodel takes a weapon out. With
		-- no viewmodel to do it, it is set here, or hiding the viewmodel
		-- would be a way to skip it.
		local s = State.currentWeaponStats
		if s and (Visuals.noVmSlot ~= State.activeSlot or Visuals.noVmRev ~= State.inventoryRev) then
			Visuals.noVmSlot, Visuals.noVmRev = State.activeSlot, State.inventoryRev
			if not refitted() then State.equipEndTime = State.gameTime + (s.equipTime or 0) end
		elseif not s then
			Visuals.noVmSlot = nil
		end
	end
end

-- NO BODY (dead, bled out, spectating, between lives): the first-person
-- gun and the knife arms go. The frame loop stops before Visuals.Update
-- once the body is gone, so without this the view's gun was left hanging in
-- front of the camera through the death cam, the spectator and the end
-- screen. Cheap when there is nothing out, so it runs every such frame.
function Visuals.PutAway()
	State.gunBlocked = false
	if State.viewmodel then guard("viewmodel", destroyViewmodel) end
	guard("knife", Knife.Place, nil)
	guard("card", CardHand.Place, nil)
end

--=====================================================================
-- PUBLIC PLAYBACK
--=====================================================================

-- One-shot on both the local puppet and viewmodel, replicated.
-- vmOnly: the first-person viewmodel and nothing else -- not the body, not
-- the other clients.
-- fitSeconds: play each copy -- the view's and your body's -- at whatever
-- pace makes it last that long (a reload fills its reload time). A copy not
-- loaded yet (no length) plays at `speed`.
local function fitSpeed(track, fitSeconds)
	if not (fitSeconds and fitSeconds > 0.05 and trackAlive(track)) then return nil end
	local len = tonumber(track.Length) or 0
	if len <= 0.05 then return nil end
	return math.clamp(len / fitSeconds / (playRate[track] or 1), 0.05, 20)
end

-- Returns the pace it was played at (1 = as authored): what a sound made for
-- it plays at too, to stay in step (a reload fitted to its time).
function Visuals.PlayAnim(name, fadeTime, speed, replicate, vmOnly, fitSeconds)
	fadeTime = fadeTime or 0.15
	-- A shield's bash shoves it forward (ViewHold).
	if name == "Fire" or name == "FireAim" then ViewHold.Jab() end
	local paced = nil

	--------------------------------------------------------------
	-- viewmodel
	--------------------------------------------------------------
	local vmTrack = (State.vmWeaponTracks and State.vmWeaponTracks[name])
		or (State.vmTracks and State.vmTracks[name])
	if vmTrack and not vmTrack.Looped and not (HIP_ONLY[name] and aimedNow()) then
		if playVmOneShot(vmTrack, fadeTime) then
			-- The pace asked for (a perk's faster reload), or to fit.
			local vmSpeed = fitSpeed(vmTrack, fitSeconds) or speed
			if vmSpeed then safeSpeed(vmTrack, vmSpeed) end
			paced = vmSpeed
		end
	end
	if vmOnly then return paced or speed or 1 end

	--------------------------------------------------------------
	-- puppet: weapon layer first, base layer as fallback.
	--------------------------------------------------------------
	-- This used to read State.tracks only. WeaponSet has always handed the
	-- Fire/Reload/Equip poses to State.puppetWeaponTracks, but nothing read
	-- that table for one-shots -- the tracks loaded, counted against the
	-- 64-track Animator cap, and never played.
	local track = State.puppetWeaponTracks and State.puppetWeaponTracks[name]
	local fromWeaponLayer = trackAlive(track)

	if not fromWeaponLayer then
		track = State.tracks and State.tracks[name]
	end

	if trackAlive(track) then
		if not track.Looped then
			local bodySpeed = fitSpeed(track, fitSeconds) or speed
			safeSpeed(track, bodySpeed)
			paced = paced or bodySpeed
			if fromWeaponLayer then
				playPuppetOneShot(track, fadeTime)
			else
				pcall(function() track.TimePosition = 0 end)
				safePlay(track, fadeTime, name)
			end
		else
			switchTrack(track, fadeTime)
			safeSpeed(track, speed)
		end
	end

	if replicate ~= false then
		syncOneShot(name)
	end
	return paced or speed or 1
end

-- A one-shot stopped before its end (a charge let go early): the
-- viewmodel's and your own body's. Others' copies play out.
function Visuals.StopAnim(name, fadeTime)
	fadeTime = fadeTime or 0.15
	local vmTrack = (State.vmWeaponTracks and State.vmWeaponTracks[name])
		or (State.vmTracks and State.vmTracks[name])
	if vmTrack then pcall(function() vmTrack:Stop(fadeTime) end) end
	local track = State.puppetWeaponTracks and State.puppetWeaponTracks[name]
	if track then pcall(function() track:Stop(fadeTime) end) end
end

function Visuals.PlayVmAnim(name, fadeTime, speed)
	local track = State.vmTracks and State.vmTracks[name]
	if not trackAlive(track) then return end
	safeSpeed(track, speed)
	pcall(function() track.TimePosition = 0 end)
	safePlay(track, fadeTime or 0.1, name)
end

--=====================================================================
-- DEBUG
--=====================================================================

function Visuals.Debug()
	print("=== Visuals debug ===")
	print("puppet:", State.playerPuppet)
	print("state:", Visuals.lastTargetState, "animSpeed:", Visuals.lastAnimSpeed)
	print(("speed: %.2f studs/s (%s)"):format(Visuals.lastSpeed, Visuals.lastSpeedSource))

	local p  = State.recoilPunch or Vector2.zero
	local vp = State.recoilViewPunch or Vector2.zero
	print(("recoil: aim(%.2f, %.2f) view(%.2f, %.2f) cone %.2f deg")
		:format(p.X, p.Y, vp.X, vp.Y, State.spreadDegrees or 0))

	if not State.tracks then
		print("State.tracks is nil -- has SetupPuppet run?")
		return
	end

	for name, def in pairs(AnimDefs.PUPPET) do
		local t = State.tracks[name]
		if not t then
			print(("  %-12s -- %s"):format(name,
				def.id == "" and "stub, no id" or "FAILED TO LOAD"))
		else
			print(("  %-12s len=%.2f playing=%-5s %s"):format(
				name, t.Length, tostring(t.IsPlaying),
				t.Length == 0 and "ASSET NOT LOADED" or "ok"))
		end
	end
end

-- eye_debug: how high your eye is and what is holding it down, for a view
-- that sits lower than it should.
Config.Command("eye_debug", {
	args = {},
	help = "your eye: its height, the heights it stands and crouches at, and what is holding it down",
	run = function(ctx)
		local function n(v) return type(v) == "number" and ("%.2f"):format(v) or "--" end
		local puppet = State.playerPuppet
		local rest = puppet and puppet.PrimaryPart and standingEye(puppet, eyeScale or 1)
		local over = puppet and puppet.PrimaryPart and headOverRoot(puppet)
		local under = State.eyeUnder
		local lines = {
			("eye %s over the hull's middle (wants %s)   ducked %d%%"):format(
				n(State.eyeHeight), n(State.currentCamHeight), math.floor((State.duckFraction or 0) * 100 + 0.5)),
			("stands at %s   crouches at %s"):format(n(rest), eyeKnown.crouch and n(eyeKnown.crouch) or "not learnt yet"),
			("the body's head is %s over its root now%s"):format(n(over),
				puppet and bodyBusy(puppet) and " (not a plain crouch: not followed)" or ""),
			"held down by: " .. (under and under:GetFullName() or "nothing"),
		}
		local reply = ctx and ctx.reply or print
		reply(table.concat(lines, "\n"))
		return true
	end,
})

-- For drawing other bodies the way your own is drawn (init.client, NPCs):
-- how far the feet of the pose playing hang below the root, and the rig's
-- rest height.
Visuals.FeetBelowRoot = feetBelowRoot
Visuals.HipHeightOf = hipHeightOf

-- A LYING NPC'S ROOT (a crawler: NPCServer tips it face down, LieTilt
-- degrees, LieHeight off the floor; one down in a last stand, on its back:
-- LieTilt under 0). Where its lying animation lays the
-- body down itself (the root joint turned over), the root is stood back up
-- and lowered so the torso, where the animation puts it, rests just off the
-- floor -- as your own body is (updateLocomotion) -- or it would lie down
-- twice. Otherwise as sent: BodyPose bends the limbs over the tipped root.
function Visuals.RemoteLie(puppet, cf)
	local tilt = tonumber(puppet:GetAttribute("LieTilt"))
	if not tilt then return cf end
	local entry = remoteState[puppet]
	if not (entry and entry.lastState and LYING_STATES[entry.lastState]) then return cf end
	local joint = animationLies(puppet)
	if not joint then return cf end
	local upright = cf * CFrame.Angles(math.rad(tilt), 0, 0)
	local rel = joint.C0 * joint.Transform * joint.C1:Inverse()
	local floorY = cf.Position.Y - (tonumber(puppet:GetAttribute("LieHeight")) or 0.8)
	local p = upright.Position
	local rest = tilt < 0 and 1.0 or 0.55   -- the torso's height: propped up, or flat (as your own)
	return CFrame.new(p.X, floorY + rest - rel.Position.Y, p.Z) * upright.Rotation
end

return Visuals