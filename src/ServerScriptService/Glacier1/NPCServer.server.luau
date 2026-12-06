-- Script: NPCServer
-- Parent: Glacier1
--
-- NPCS: characters the server runs. A pack (or a gamemode) DEFINES a kind --
-- what it looks like, what it carries, how it fights -- and the engine
-- spawns, moves, aims, shoots and buries them.
--
--   Glacier.DefineNPC("soldier", { weapons = { "USP", "M4A1", "Glock" }, ... })
--   Glacier.SpawnNPC("soldier", cframe)          -- or npc_create soldier 3
--
-- WHAT ONE IS. A server-owned R6 Humanoid in workspace.NPCs, walked by
-- Roblox's own Humanoid and PathfindingService, animated on the server (so
-- every client sees the same thing with nothing to sync), with Health on it
-- like any rig: players' shots hit it through the ordinary world trace, by
-- the part they met, headshots and all.
--
-- HOW IT FIGHTS. Its gun is a real weapon from the registry: the weapon's
-- damage, range, falloff and armour rules, its fire rate, magazine and
-- reload, its sound and tracer -- resolved by WeaponServer.ShootFrom against
-- each player's hit boxes, the same boxes players shoot at. What the NPC
-- adds is the aim: an error cone (spread) that is wide when it has just
-- seen you and tightens as it settles, wider when you move, and a reaction
-- delay before the first shot. damageScale keeps a rifle in an NPC's hands
-- from being as lethal as one in yours.
--
-- HOW IT THINKS, a few times a second:
--   idle / wander   nobody known: stand, or stroll near where it spawned
--   chase           someone seen, too far: run at them
--   attack          someone seen, in range: stand (side-stepping now and
--                   then), face them, shoot in bursts
--   search          lost sight: go to where they were last seen, then give up
-- It sees in a cone (fov) out to `sight`, never through walls; it HEARS
-- gunfire within `hearing` and turns to it; and being shot wakes it whatever
-- it was facing.
--
-- Console: npc_create <kind> [count], npc_list, npc_kill [kind], npc_clear.
-- ai_disable 1 freezes every NPC; ai_ignoreplayers 1 makes them blind to
-- players. sv_npc_max caps how many can be alive.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local PathfindingService = game:GetService("PathfindingService")
local PhysicsService = game:GetService("PhysicsService")
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Config"))
local ItemRegistry = require(ReplicatedStorage:WaitForChild("ItemRegistry"))
local AnimDefs = require(ReplicatedStorage:WaitForChild("AnimDefs"))
local SoundKeys = require(ReplicatedStorage:WaitForChild("SoundKeys"))
local Glacier = require(ReplicatedStorage:WaitForChild("Glacier"))
local Health = require(script.Parent:WaitForChild("Health"))
local Registry = require(script.Parent:WaitForChild("Registry"))

local FCVAR = Config.FCVAR
local SERVER_CHEAT = FCVAR.REPLICATED + FCVAR.CHEAT

local NPC_GROUP = "GlacierNPCs"
local BODY_GROUP = "GlacierBodies"   -- players' hulls (PlayerLifecycleServer)
local AIM_TAG = "AimAssistTarget"    -- controller aim assist helps onto these
local HIP = 3                        -- an R6 root's height above its feet

local THINK_EVERY = 0.15
local REPATH_EVERY = 1.0

-- What a definition leaves out. Every field is optional.
local DEFAULTS = {
	health = 100,
	armor = 0,
	helmet = false,
	walkSpeed = 10,       -- strolling and searching
	runSpeed = 16,        -- chasing
	weapons = {},         -- item classes; one picked at random per spawn
	sight = 160,          -- studs
	fov = 150,            -- degrees of the view cone
	hearing = 100,        -- studs at which gunfire is heard
	memory = 10,          -- seconds a lost target is searched for
	engageRange = nil,    -- studs it stops to shoot from; nil: 140 for automatics, 70 otherwise
	reaction = 0.45,      -- seconds from first sight to first shot
	spread = 2.5,         -- degrees of aim error, settled, at a still target
	headshotChance = 0.1, -- how often it aims at the head
	damageScale = 0.6,    -- of the weapon's damage
	burst = { 3, 6 },     -- automatic: rounds per burst
	burstPause = { 0.35, 0.8 },
	pistolPace = { 0.28, 0.55 }, -- semi-automatic: seconds between shots
	wander = 30,          -- studs from its spawn it strolls; 0 stands still
	team = nil,           -- a Team name; players on it are friends
	hostile = true,       -- false: never picks a fight, only fights back
	corpseTime = nil,     -- seconds the body lies; nil: sv_npc_corpsetime
	appearance = nil,     -- { head, torso, arms, legs = Color3 }
	build = nil,          -- function(model, npc): dress it after it is built
	onSpawn = nil,        -- function(npc)
	onDeath = nil,        -- function(npc, killer)
}

local defs = {}    -- [lower name] = def (defaults filled)
local live = {}    -- [model] = npc
local nextId = 0

local folder = workspace:FindFirstChild("NPCs")
if not folder then
	folder = Instance.new("Folder")
	folder.Name = "NPCs"
	folder.Parent = workspace
end

-- Their own collision group: the server's copy of a player's hull stands
-- wherever that player spawned (the client moves its own), and an NPC
-- walking into that would be stopped by a wall nobody can see.
pcall(PhysicsService.RegisterCollisionGroup, PhysicsService, NPC_GROUP)
pcall(PhysicsService.RegisterCollisionGroup, PhysicsService, BODY_GROUP)
pcall(PhysicsService.CollisionGroupSetCollidable, PhysicsService, NPC_GROUP, BODY_GROUP, false)

local function weaponServer() return Registry.WeaponServer end

local function rand(lo, hi) return lo + math.random() * (hi - lo) end
local function pick(range) return rand(range[1], range[2]) end

--=====================================================================
-- DEFINITIONS
--=====================================================================

local API = {}

function API.Define(name, def)
	if type(name) ~= "string" or name == "" or type(def) ~= "table" then
		return false, "Define(name, def)"
	end
	local full = { name = name }
	for k, v in pairs(DEFAULTS) do full[k] = v end
	for k, v in pairs(def) do full[k] = v end
	defs[name:lower()] = full
	return true
end

function API.Defined(name)
	return type(name) == "string" and defs[name:lower()] or nil
end

--=====================================================================
-- THE BODY
--=====================================================================

local function buildRig(def)
	local a = def.appearance or {}
	local rig
	local ok, made = pcall(function()
		local desc = Instance.new("HumanoidDescription")
		desc.HeadColor = a.head or Color3.fromRGB(204, 142, 105)
		desc.TorsoColor = a.torso or Color3.fromRGB(90, 96, 110)
		desc.LeftArmColor = a.arms or desc.TorsoColor
		desc.RightArmColor = a.arms or desc.TorsoColor
		desc.LeftLegColor = a.legs or Color3.fromRGB(60, 64, 72)
		desc.RightLegColor = a.legs or Color3.fromRGB(60, 64, 72)
		return Players:CreateHumanoidModelFromDescription(desc, Enum.HumanoidRigType.R6)
	end)
	if ok and made then
		rig = made
	else
		-- The place's own rig, made walkable again (it is stored set up as a
		-- puppet: anchored root, nothing colliding).
		local template = ReplicatedStorage:FindFirstChild("R6Rig")
		if not template then return nil, "could not build a rig: " .. tostring(made) end
		rig = template:Clone()
		for _, part in ipairs(rig:GetDescendants()) do
			if part:IsA("BasePart") then
				part.CanCollide = part.Name == "Torso" or part.Name == "Head"
			end
		end
	end

	-- No scripts of its own: Roblox's Animate and health regen would fight
	-- the ones here.
	for _, d in ipairs(rig:GetDescendants()) do
		if d:IsA("LuaSourceContainer") then d:Destroy() end
	end

	for _, part in ipairs(rig:GetDescendants()) do
		if part:IsA("BasePart") then
			part.Anchored = false
			part.Massless = false
			part.CollisionGroup = NPC_GROUP
			-- Shots meet the limbs you can see, not the invisible root box
			-- inside the torso.
			part.CanQuery = part.Name ~= "HumanoidRootPart"
		end
	end

	local root = rig:FindFirstChild("HumanoidRootPart")
	if not root then rig:Destroy() return nil, "rig has no HumanoidRootPart" end
	rig.PrimaryPart = root

	local hum = rig:FindFirstChildOfClass("Humanoid")
	if not hum then rig:Destroy() return nil, "rig has no Humanoid" end
	hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	hum.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
	hum.BreakJointsOnDeath = true
	hum.RequiresNeck = true
	return rig
end

-- The gun in its right hand, the way a player's body holds one.
local function attachWeapon(rig, class)
	local template = class and ItemRegistry.Model(class)
	local arm = rig:FindFirstChild("Right Arm")
	if not (template and arm) then return nil end

	local weapon = template:Clone()
	weapon.Name = "Holding"
	weapon:SetAttribute("IsEquippedWeapon", true)
	for _, d in ipairs(weapon:GetDescendants()) do
		if d:IsA("BasePart") then
			d.Anchored = false
			d.CanCollide = false
			d.CanQuery = false
			d.CanTouch = false
			d.Massless = true
		elseif d:IsA("LuaSourceContainer") then
			d:Destroy()
		end
	end

	local handle = weapon.PrimaryPart or weapon:FindFirstChildWhichIsA("BasePart", true)
	if not handle then weapon:Destroy() return nil end

	local armGrip = arm:FindFirstChild("RightGripAttachment")
	local weaponGrip = handle:FindFirstChild("GripAttachment")
	local grip = Instance.new("Motor6D")
	grip.Name = "WeaponGrip"
	grip.Part0 = arm
	grip.Part1 = handle
	grip.C0 = armGrip and armGrip.CFrame or (CFrame.new(0, -1, 0) * CFrame.Angles(-math.pi / 2, 0, 0))
	grip.C1 = weaponGrip and weaponGrip.CFrame or CFrame.identity
	grip.Parent = arm
	weapon.Parent = rig
	return weapon
end

local function loadTrack(animator, def, priority, looped)
	if type(def) ~= "table" or type(def.id) ~= "string" then return nil end
	local anim = Instance.new("Animation")
	anim.AnimationId = def.id
	local ok, track = pcall(animator.LoadAnimation, animator, anim)
	if not ok or not track then return nil end
	track.Priority = def.priority or priority
	track.Looped = looped
	return track
end

local function loadTracks(npc)
	local animator = npc.humanoid:FindFirstChildOfClass("Animator")
	if not animator then
		animator = Instance.new("Animator")
		animator.Parent = npc.humanoid
	end
	npc.tracks = {}
	for _, name in ipairs({ "Idle", "Walk", "Sprint", "Jump", "Fall" }) do
		npc.tracks[name] = loadTrack(animator, AnimDefs.PUPPET[name], Enum.AnimationPriority.Movement, true)
	end
	npc.weaponTracks = {}
	if npc.stats then
		local set = AnimDefs.WeaponSet(npc.stats, true)
		npc.weaponTracks.Idle = loadTrack(animator, set.Idle, Enum.AnimationPriority.Action, true)
		npc.weaponTracks.Fire = loadTrack(animator, set.Fire, Enum.AnimationPriority.Action3, false)
		npc.weaponTracks.Reload = loadTrack(animator, set.Reload, Enum.AnimationPriority.Action3, false)
	end
end

local function playLocomotion(npc)
	local root = npc.root
	local vel = root.AssemblyLinearVelocity
	local flat = Vector3.new(vel.X, 0, vel.Z).Magnitude
	local hstate = npc.humanoid:GetState()

	local want = "Idle"
	if hstate == Enum.HumanoidStateType.Freefall then
		want = "Fall"
	elseif hstate == Enum.HumanoidStateType.Jumping then
		want = npc.tracks.Jump and "Jump" or "Fall"
	elseif flat > 1.5 then
		want = (flat > npc.def.walkSpeed + 2 and npc.tracks.Sprint) and "Sprint" or "Walk"
	end

	local track = npc.tracks[want] or npc.tracks.Idle
	if track ~= npc.anim then
		if npc.anim then npc.anim:Stop(0.2) end
		if track then track:Play(0.2) end
		npc.anim = track
	end
	if track and (want == "Walk" or want == "Sprint") then
		track:AdjustSpeed(math.clamp(flat / 16, 0.5, 1.6))
	end

	-- The gun held up whenever it has one, over whatever the legs do.
	local hold = npc.weaponTracks.Idle
	if hold and not hold.IsPlaying then hold:Play(0.2) end
end

--=====================================================================
-- SOUND
--=====================================================================

-- A sound at a place, for everyone close enough to hear it, through the
-- same relay players' gunshots use.
local function soundAt(key, position)
	local def = type(key) == "string" and SoundKeys.Defs[key]
	if not def then return end
	local remote = ReplicatedStorage:FindFirstChild("SoundFX")
	if not remote then return end
	local cull = (def.range or 200) * 1.25
	local pitch = 0.96 + math.random() * 0.08
	for _, plr in ipairs(Players:GetPlayers()) do
		local puppet = Glacier.PuppetOf(plr)
		local at = puppet and puppet:GetPivot().Position
		if at and (at - position).Magnitude <= cull then
			remote:FireClient(plr, "shot", key, position, pitch, 1)
		end
	end
end

local function weaponSoundKey(stats, kind)
	local sounds = stats and stats.sounds
	local s = sounds and sounds[kind]
	local key = s and s.netKey
	if key and SoundKeys.Defs[key] then return key end
	if kind == "Fire" then return "fire_default" end
	return nil
end

--=====================================================================
-- SENSES
--=====================================================================

local function friendOf(npc, plr)
	local team = npc.def.team
	return team ~= nil and plr.Team ~= nil and plr.Team.Name == team
end

-- Where to shoot a player: their chest (or head), from the boxes the server
-- tests shots against -- so a crouched player is aimed at crouched.
local function aimPointOf(plr, head)
	local ws = weaponServer()
	if ws and ws.BoxesNow then
		local boxes = ws.BoxesNow(plr)
		local want = head and "Head" or "Torso"
		for _, box in ipairs(boxes) do
			if box.name == want then return box.cf.Position end
		end
	end
	local puppet = Glacier.PuppetOf(plr)
	local part = puppet and (puppet:FindFirstChild(head and "Head" or "Torso") or puppet.PrimaryPart)
	return part and part.Position or nil
end

local losParams = RaycastParams.new()
losParams.FilterType = Enum.RaycastFilterType.Exclude

-- Nothing solid between the eye and the point. Every player's body is left
-- out (the server's hulls are stale, and the target is what is being looked
-- AT), so the line is clear when the ray gets all the way there.
local function clearLine(npc, from, to)
	local ignore = { npc.model, workspace:FindFirstChild("BulletFX") }
	for _, plr in ipairs(Players:GetPlayers()) do
		local body = Glacier.RawBody(plr)
		if body then table.insert(ignore, body) end
	end
	losParams.FilterDescendantsInstances = ignore
	local delta = to - from
	local hit = workspace:Raycast(from, delta, losParams)
	return hit == nil or hit.Distance >= delta.Magnitude - 1.5
end

local function eyeOf(npc)
	local head = npc.head
	return (head and head.Parent) and head.Position or (npc.root.Position + Vector3.new(0, 1.5, 0))
end

-- The closest player it can see right now: plr, point, distance.
local function look(npc, now)
	if Config.Values.ai_ignoreplayers then return nil end
	local def = npc.def
	local eye = eyeOf(npc)
	local facing = npc.root.CFrame.LookVector
	local cosHalf = math.cos(math.rad(def.fov / 2))
	local alert = now < (npc.alertUntil or 0)

	local best, bestPoint, bestDist = nil, nil, math.huge
	for _, plr in ipairs(Players:GetPlayers()) do
		-- Not hostile: only someone who started it.
		local wanted = def.hostile ~= false or (npc.grudge and npc.grudge[plr])
		if wanted and Glacier.IsAlive(plr) and not friendOf(npc, plr) then
			local point = aimPointOf(plr, false)
			if point then
				local to = point - eye
				local dist = to.Magnitude
				if dist <= def.sight and dist > 0.1 then
					local flat = Vector3.new(to.X, 0, to.Z)
					local inView = alert or dist < 8
						or (flat.Magnitude > 0.01 and facing:Dot(flat.Unit) >= cosHalf)
					-- The one it is already fighting is kept unless another is
					-- a lot closer, so it does not flick between two.
					local score = (plr == npc.target) and dist * 0.6 or dist
					if inView and score < bestDist and clearLine(npc, eye, point) then
						best, bestPoint, bestDist = plr, point, score
					end
				end
			end
		end
	end
	if best then return best, bestPoint, (bestPoint - eye).Magnitude end
	return nil
end

--=====================================================================
-- MOVING
--=====================================================================

local function groundBelow(position, ignore)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = ignore or {}
	local hit = workspace:Raycast(position + Vector3.new(0, 8, 0), Vector3.new(0, -60, 0), params)
	return hit and hit.Position or nil
end

local function stop(npc)
	npc.waypoints = nil
	npc.goal = nil
	npc.humanoid:Move(Vector3.zero)
end

-- Walk (or run) to a place, by a path round what is in the way. Computed
-- off the frame; until it lands the NPC heads straight there.
local function travelTo(npc, goal, now)
	if npc.goal and (npc.goal - goal).Magnitude < 4 and now - (npc.pathAt or 0) < REPATH_EVERY then
		return
	end
	npc.goal = goal
	npc.pathAt = now
	if npc.computing then return end
	npc.computing = true

	local token = {}
	npc.pathToken = token
	task.spawn(function()
		local path = PathfindingService:CreatePath({
			AgentRadius = 2, AgentHeight = 5, AgentCanJump = true, WaypointSpacing = 4,
		})
		local ok = pcall(path.ComputeAsync, path, npc.root.Position, goal)
		npc.computing = false
		if not npc.alive or npc.pathToken ~= token then return end
		if ok and path.Status == Enum.PathStatus.Success then
			npc.waypoints = path:GetWaypoints()
			npc.wp = math.min(2, #npc.waypoints)
		else
			npc.waypoints = { { Position = goal, Action = Enum.PathWaypointAction.Walk } }
			npc.wp = 1
		end
	end)
end

local function followPath(npc, now)
	local wps = npc.waypoints
	if not wps then return end
	local wp = wps[npc.wp]
	local pos = npc.root.Position
	while wp and Vector3.new(wp.Position.X - pos.X, 0, wp.Position.Z - pos.Z).Magnitude < 2.5 do
		npc.wp += 1
		wp = wps[npc.wp]
	end
	if not wp then
		npc.waypoints = nil
		npc.humanoid:Move(Vector3.zero)
		return
	end
	if wp.Action == Enum.PathWaypointAction.Jump then npc.humanoid.Jump = true end
	npc.humanoid:MoveTo(wp.Position)

	-- STUCK: meant to be moving and is not. A hop, and a fresh path.
	local speed = npc.root.AssemblyLinearVelocity.Magnitude
	if speed < 0.6 then
		npc.stuckSince = npc.stuckSince or now
		if now - npc.stuckSince > 1.2 then
			npc.humanoid.Jump = true
			npc.stuckSince = nil
			npc.pathAt = 0
		end
	else
		npc.stuckSince = nil
	end
end

-- Turned to face a point, level. Only while it is fighting: walking, the
-- Humanoid turns it the way it is going.
local function face(npc, point)
	local root = npc.root
	local pos = root.Position
	local flat = Vector3.new(point.X, pos.Y, point.Z)
	if (flat - pos).Magnitude < 0.1 then return end
	root.CFrame = CFrame.lookAt(pos, flat)
end

--=====================================================================
-- SHOOTING
--=====================================================================

-- A direction somewhere in a cone around `dir`.
local function cone(dir, degrees)
	local r = math.rad(degrees) * math.sqrt(math.random())
	local a = math.random() * math.pi * 2
	local cf = CFrame.lookAt(Vector3.zero, dir)
	return (cf * CFrame.Angles(r * math.sin(a), r * math.cos(a), 0)).LookVector
end

local function engageRange(npc)
	if npc.def.engageRange then return npc.def.engageRange end
	return (npc.stats and npc.stats.isAuto) and 140 or 70
end

local function reload(npc, now)
	local stats = npc.stats
	npc.reloadUntil = now + ((stats and stats.reloadTime) or 2)
	local track = npc.weaponTracks.Reload
	if track then track:Play(0.1) end
	local key = weaponSoundKey(stats, "Reload")
	if key then soundAt(key, npc.root.Position) end
end

local function shoot(npc, now)
	local stats = npc.stats
	if not stats or not npc.target then return end
	if npc.reloadUntil and now < npc.reloadUntil then return end
	if npc.reloadUntil then
		npc.reloadUntil = nil
		npc.ammo = npc.magSize
	end
	if npc.ammo <= 0 then
		reload(npc, now)
		return
	end

	local ws = weaponServer()
	if not (ws and ws.ShootFrom) then return end

	local def = npc.def
	local head = math.random() < def.headshotChance
	local point = aimPointOf(npc.target, head)
	if not point then return end
	local origin = eyeOf(npc)

	-- THE AIM ERROR: the settled spread, wider for a moment after it first
	-- sees someone, and wider again the faster they are moving across it.
	local settle = 1 + 1.5 * math.exp(-(now - (npc.acquiredAt or now)) / 1.2)
	local moving = 0
	if npc.lastPoint and npc.lastPointAt and now > npc.lastPointAt then
		moving = (point - npc.lastPoint).Magnitude / (now - npc.lastPointAt)
	end
	npc.lastPoint, npc.lastPointAt = point, now
	local spread = def.spread * settle + math.min(moving * 0.08, 3)

	local dir = cone((point - origin).Unit, spread)
	ws.ShootFrom(npc.model, npc.weapon, origin, dir, { damageScale = def.damageScale, stats = stats })
	npc.ammo -= 1

	local track = npc.weaponTracks.Fire
	if track then track:Play(0.02) end
	soundAt(weaponSoundKey(stats, "Fire"), origin)

	-- PACE: bursts for an automatic, a steady trigger finger otherwise.
	local interval = 60 / math.max(stats.fireRate or 400, 1)
	if stats.isAuto then
		npc.burstLeft = (npc.burstLeft or 0) - 1
		if npc.burstLeft <= 0 then
			npc.burstLeft = math.floor(pick(def.burst) + 0.5)
			npc.nextFire = now + interval + pick(def.burstPause)
		else
			npc.nextFire = now + interval
		end
	else
		npc.nextFire = now + math.max(interval, pick(def.pistolPace))
	end
end

--=====================================================================
-- THINKING
--=====================================================================

-- A seen or heard point is a chest or an eye; paths go to the feet under it.
local function feetUnder(point)
	return point - Vector3.new(0, 2.5, 0)
end

local function think(npc, now)
	local def = npc.def
	local hum = npc.humanoid
	local was = npc.state

	local seen, point, dist = look(npc, now)
	if seen then
		if npc.target ~= seen then
			npc.target = seen
			npc.acquiredAt = now
			npc.nextFire = math.max(npc.nextFire or 0, now + def.reaction * rand(0.7, 1.3))
			npc.burstLeft = math.floor(pick(def.burst) + 0.5)
		end
		npc.visible = true
		npc.lastSeenPos = point
		npc.lastSeenAt = now
		npc.state = (dist <= engageRange(npc)) and "attack" or "chase"
	else
		npc.visible = false
		if npc.target and (not Glacier.IsAlive(npc.target) or now - (npc.lastSeenAt or 0) > def.memory) then
			npc.target = nil
		end
		if npc.target or npc.lastSeenPos and now - (npc.lastSeenAt or 0) <= def.memory then
			npc.state = "search"
		else
			npc.lastSeenPos = nil
			npc.state = (def.wander > 0) and "wander" or "idle"
		end
	end

	if npc.state == "attack" then
		hum.WalkSpeed = def.walkSpeed
		hum.AutoRotate = false
		-- Arriving from a chase: stop running the old path, and plant
		-- before the first side-step.
		if was ~= "attack" then
			stop(npc)
			npc.nextStrafe = now + rand(0.8, 2)
		end
		-- A side-step now and then, so it is not a standing target.
		if now >= (npc.nextStrafe or 0) then
			npc.nextStrafe = now + rand(1.5, 3.5)
			local side = npc.root.CFrame.RightVector * (math.random() < 0.5 and -1 or 1) * rand(3, 7)
			local spot = npc.root.Position + side
			if clearLine(npc, npc.root.Position, spot) then
				npc.waypoints = { { Position = spot, Action = Enum.PathWaypointAction.Walk } }
				npc.wp = 1
				npc.goal = spot
			else
				stop(npc)
			end
		end
	elseif npc.state == "chase" then
		hum.WalkSpeed = def.runSpeed
		hum.AutoRotate = true
		travelTo(npc, feetUnder(npc.lastSeenPos), now)
	elseif npc.state == "search" then
		hum.WalkSpeed = def.walkSpeed
		hum.AutoRotate = true
		local goal = npc.lastSeenPos
		if goal and (Vector3.new(goal.X, 0, goal.Z) - Vector3.new(npc.root.Position.X, 0, npc.root.Position.Z)).Magnitude > 4 then
			travelTo(npc, feetUnder(goal), now)
		else
			stop(npc)
		end
	elseif npc.state == "wander" then
		hum.WalkSpeed = def.walkSpeed * 0.6
		hum.AutoRotate = true
		if not npc.waypoints and now >= (npc.nextWander or 0) then
			npc.nextWander = now + rand(4, 9)
			local a = math.random() * math.pi * 2
			local r = math.random() * def.wander
			local spot = npc.home + Vector3.new(math.cos(a) * r, 0, math.sin(a) * r)
			local ground = groundBelow(spot, { folder })
			if ground then travelTo(npc, ground, now) end
		end
	else
		hum.AutoRotate = true
		stop(npc)
	end
end

local function step(npc, now)
	if not npc.alive then return end
	if Config.Values.ai_disable then
		npc.humanoid:Move(Vector3.zero)
		playLocomotion(npc)
		return
	end
	if now >= (npc.nextThink or 0) then
		npc.nextThink = now + THINK_EVERY * rand(0.8, 1.2)
		think(npc, now)
	end
	followPath(npc, now)
	if npc.state == "attack" and npc.lastSeenPos then
		face(npc, npc.lastSeenPos)
		if npc.visible and now >= (npc.nextFire or 0) then shoot(npc, now) end
	end
	playLocomotion(npc)
end

--=====================================================================
-- LIFE AND DEATH
--=====================================================================

local function bury(npc, delay)
	task.delay(delay, function()
		if npc.model and npc.model.Parent then npc.model:Destroy() end
	end)
end

local function onDeath(model, attacker)
	local npc = live[model]
	if not npc then return end
	npc.alive = false
	npc.state = "dead"
	live[model] = nil
	CollectionService:RemoveTag(model, AIM_TAG)
	for _, track in pairs(npc.tracks or {}) do pcall(track.Stop, track, 0.1) end
	for _, track in pairs(npc.weaponTracks or {}) do pcall(track.Stop, track, 0.1) end
	if npc.def.onDeath then
		local ok, err = pcall(npc.def.onDeath, npc, attacker)
		if not ok then warn("[NPC] " .. npc.name .. " onDeath: " .. tostring(err)) end
	end
	bury(npc, npc.def.corpseTime or tonumber(Config.Values.sv_npc_corpsetime) or 15)
end

Health.Killed.Event:Connect(onDeath)

-- Hurt: it knows where that came from, whichever way it was facing.
Health.Damaged.Event:Connect(function(model, _, attacker)
	local npc = live[model]
	if not npc or not npc.alive then return end
	local now = os.clock()
	npc.alertUntil = now + 8
	if typeof(attacker) == "Instance" and attacker:IsA("Player") and not friendOf(npc, attacker) then
		npc.grudge = npc.grudge or setmetatable({}, { __mode = "k" })
		npc.grudge[attacker] = true
		if not npc.visible then
			npc.target = attacker
			npc.lastSeenPos = aimPointOf(attacker, false) or npc.lastSeenPos
			npc.lastSeenAt = now
			npc.acquiredAt = npc.acquiredAt or now
		end
	end
end)

-- Gunfire within earshot: it turns to look, and goes to see.
task.spawn(function()
	local deadline = os.clock() + 30
	while not (weaponServer() and weaponServer().Shot) do
		if os.clock() > deadline then return end
		task.wait(0.5)
	end
	weaponServer().Shot:Connect(function(shooter, origin)
		if typeof(origin) ~= "Vector3" then return end
		local now = os.clock()
		for _, npc in pairs(live) do
			if npc.alive and (npc.root.Position - origin).Magnitude <= npc.def.hearing
				and not (typeof(shooter) == "Instance" and shooter:IsA("Player") and friendOf(npc, shooter)) then
				npc.alertUntil = now + 6
				-- A peaceful one looks round at a shot; only a hostile one
				-- goes to find who fired it.
				if not npc.visible and npc.def.hostile ~= false then
					npc.lastSeenPos = origin
					npc.lastSeenAt = now
					if typeof(shooter) == "Instance" and shooter:IsA("Player") then npc.target = shooter end
				end
			end
		end
	end)
end)

local function countLive()
	local n = 0
	for _ in pairs(live) do n += 1 end
	return n
end

-- Spawn one. `where` is a CFrame or a Vector3 at its FEET. opts.weapon picks
-- the gun instead of the definition's random one; opts.team overrides.
-- Returns the model and the NPC's state table, or nil and why.
function API.Spawn(name, where, opts)
	opts = opts or {}
	local def = API.Defined(name)
	if not def then return nil, ("no NPC called '%s' (npc_list)"):format(tostring(name)) end
	if countLive() >= (tonumber(Config.Values.sv_npc_max) or 24) then
		return nil, "sv_npc_max reached"
	end

	local cf = typeof(where) == "CFrame" and where
		or (typeof(where) == "Vector3" and CFrame.new(where))
		or nil
	if not cf then return nil, "Spawn needs a CFrame or a Vector3" end

	local rig, why = buildRig(def)
	if not rig then return nil, why end

	-- The gun: asked for, or one of the definition's that this server has.
	local class = opts.weapon and ItemRegistry.Class(opts.weapon)
	if not class then
		local choices = {}
		for _, w in ipairs(def.weapons or {}) do
			local c = ItemRegistry.Class(w)
			if c then table.insert(choices, c) end
		end
		if #choices > 0 then class = choices[math.random(1, #choices)] end
		if #(def.weapons or {}) > 0 and not class then
			warn(("[NPC] none of %s's weapons are installed (%s) -- it spawns unarmed")
				:format(def.name, table.concat(def.weapons, ", ")))
		end
	end
	local stats = class and ItemRegistry.Stats(class) or nil

	nextId += 1
	rig.Name = def.displayName or def.name
	rig:SetAttribute("NPC", def.name)
	rig:SetAttribute("NPCId", nextId)
	if class then rig:SetAttribute("NPCWeapon", class) end

	-- Feet on the spot: the root stands HIP above them.
	rig:PivotTo(cf * CFrame.new(0, HIP, 0))
	Health.Setup(rig, { maxHealth = def.health, armor = def.armor, helmet = def.helmet })
	rig.Parent = folder
	pcall(function() rig.PrimaryPart:SetNetworkOwner(nil) end)
	CollectionService:AddTag(rig, AIM_TAG)

	local npc = {
		id = nextId,
		name = def.name,
		def = def,
		model = rig,
		humanoid = rig:FindFirstChildOfClass("Humanoid"),
		root = rig.PrimaryPart,
		head = rig:FindFirstChild("Head"),
		weapon = class,
		stats = stats,
		magSize = (stats and stats.magSize) or 0,
		ammo = (stats and stats.magSize) or 0,
		home = cf.Position,
		state = "idle",
		alive = true,
	}
	if opts.team then
		npc.def = setmetatable({ team = opts.team }, { __index = def })
	end
	if class then attachWeapon(rig, class) end
	if def.build then
		local ok, err = pcall(def.build, rig, npc)
		if not ok then warn("[NPC] " .. def.name .. " build: " .. tostring(err)) end
	end
	loadTracks(npc)
	npc.humanoid.WalkSpeed = def.walkSpeed
	live[rig] = npc

	if def.onSpawn then
		local ok, err = pcall(def.onSpawn, npc)
		if not ok then warn("[NPC] " .. def.name .. " onSpawn: " .. tostring(err)) end
	end
	return rig, npc
end

function API.List()
	local out = {}
	for _, npc in pairs(live) do table.insert(out, npc) end
	table.sort(out, function(a, b) return a.id < b.id end)
	return out
end

function API.Of(model) return live[model] end

function API.KillAll(name)
	local n = 0
	for model, npc in pairs(live) do
		if not name or npc.name:lower() == name:lower() then
			if Health.Kill(model, nil, "admin") then n += 1 end
		end
	end
	return n
end

function API.Clear()
	local n = 0
	for model in pairs(live) do live[model] = nil end
	for _, child in ipairs(folder:GetChildren()) do
		if child:GetAttribute("NPC") then
			child:Destroy()
			n += 1
		end
	end
	return n
end

Registry.NPC = API

RunService.Heartbeat:Connect(function()
	local now = os.clock()
	for model, npc in pairs(live) do
		if not model.Parent then
			live[model] = nil
		else
			local ok, err = pcall(step, npc, now)
			if not ok then
				warn(("[NPC] %s #%d: %s"):format(npc.name, npc.id, tostring(err)))
				npc.nextThink = now + 1
			end
		end
	end
end)

--=====================================================================
-- CONSOLE
--=====================================================================

local function reply(ctx, text, isError)
	if ctx and type(ctx.reply) == "function" then
		ctx.reply(text, isError)
	else
		print(text)
	end
end

-- Where the caller is standing and which way they face, from the body the
-- server keeps for them.
local function callerFrame(ctx)
	local plr = ctx and ctx.player
	local puppet = plr and Glacier.PuppetOf(plr)
	return puppet and puppet:GetPivot() or nil
end

Config.Command("npc_create", {
	args = { "string", "number?" },
	flag = SERVER_CHEAT,
	help = "spawn NPCs in front of you: npc_create soldier 3 (npc_list for kinds)",
	run = function(ctx, name, count)
		if not API.Defined(name) then
			reply(ctx, ("no NPC called '%s' -- npc_list shows the kinds"):format(tostring(name)), true)
			return false
		end
		local frame = callerFrame(ctx)
		if not frame then
			reply(ctx, "npc_create needs you to be in the world, to spawn in front of you", true)
			return false
		end
		count = math.clamp(math.floor(tonumber(count) or 1), 1, 16)

		local look = Vector3.new(frame.LookVector.X, 0, frame.LookVector.Z)
		look = look.Magnitude > 0.01 and look.Unit or Vector3.new(0, 0, -1)
		local right = look:Cross(Vector3.yAxis)
		local made = 0
		local lastWhy
		for i = 1, count do
			local across = (i - (count + 1) / 2) * 4
			local spot = frame.Position + look * 14 + right * across
			local ground = groundBelow(spot, { folder, workspace:FindFirstChild("BulletFX") })
			if ground then
				local facing = Vector3.new(frame.Position.X, ground.Y, frame.Position.Z)
				local ok, model, why = pcall(API.Spawn, name, CFrame.lookAt(ground, facing))
				if ok and model then
					made += 1
				else
					lastWhy = ok and why or model
				end
			else
				lastWhy = "no ground in front of you"
			end
		end
		if made == 0 then
			reply(ctx, "npc_create: " .. tostring(lastWhy or "nothing spawned"), true)
			return false
		end
		reply(ctx, ("spawned %d %s"):format(made, name))
		return true
	end,
})

Config.Command("npc_list", {
	args = {},
	help = "the NPC kinds that can be spawned, and the ones alive",
	run = function(ctx)
		local names = {}
		for _, def in pairs(defs) do
			table.insert(names, ("%s (%s)"):format(def.name,
				#(def.weapons or {}) > 0 and table.concat(def.weapons, "/") or "unarmed"))
		end
		table.sort(names)
		reply(ctx, "kinds: " .. (#names > 0 and table.concat(names, ", ") or "none -- a pack defines them"))
		for _, npc in ipairs(API.List()) do
			reply(ctx, ("  #%d %s  %s  hp %d  %s%s"):format(npc.id, npc.name, npc.weapon or "unarmed",
				npc.model:GetAttribute("Health") or 0, npc.state,
				npc.target and (" -> " .. npc.target.Name) or ""))
		end
		return true
	end,
})

Config.Command("npc_kill", {
	args = { "string?" },
	flag = SERVER_CHEAT,
	help = "kill every NPC, or every one of a kind: npc_kill [soldier]",
	run = function(ctx, name)
		reply(ctx, ("killed %d"):format(API.KillAll(name)))
		return true
	end,
})

Config.Command("npc_clear", {
	args = {},
	flag = SERVER_CHEAT,
	help = "remove every NPC, living or dead",
	run = function(ctx)
		reply(ctx, ("removed %d"):format(API.Clear()))
		return true
	end,
})
