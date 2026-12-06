-- Script: NPCServer
-- Parent: Glacier1
--
-- NPCS: characters the server runs. A pack (or a gamemode) DEFINES a kind --
-- what it looks like, what it carries, how it notices you, how it fights --
-- and the engine spawns, moves, aims, shoots, swings and buries them.
--
--   Glacier.DefineNPC("soldier", { weapons = { "USP", "M4A1", "Glock" }, ... })
--   Glacier.SpawnNPC("soldier", cframe, { roam = 40 })   -- or npc_create soldier 3
--
-- WHAT ONE IS. A server-owned R6 Humanoid in workspace.NPCs, animated on the
-- server (every client sees the same thing with nothing to sync), with
-- Health on it like any rig: players' shots hit it through the ordinary
-- world trace, by the part they met, headshots and all.
--
-- TWO WAYS OF KNOWING WHERE YOU ARE (senses):
--
--   "sight"        It sees only AHEAD, in a cone (fov) out to `sight`, never
--                  through walls -- and not at once: AWARENESS of each
--                  player fills while they are in view, faster the closer
--                  and more central they are and the more they move, and
--                  drains when they are not. Full is spotted. Half-full is
--                  suspicious: it turns to look. It HEARS footsteps only
--                  close (`hearing`, for someone running), and crouching or
--                  sneaking (the walk key) cuts that to a fraction -- so you
--                  can come up behind one. Gunfire carries (`gunHearing`).
--                  Being shot tells it where from.
--
--   "omniscient"   It always knows where the closest player is, walls or
--                  not, and goes for them. Zombies.
--
-- WHERE IT GOES. It ROAMS within `roam` studs of where it spawned and will
-- not chase past `leash` from there: past that it holds the edge and then
-- walks back. Movement is the NAVIGATOR below: a straight line when the way
-- is open, PathfindingService round anything else, waypoints skipped when a
-- later one is in plain reach, a fresh route when the old one is blocked,
-- PathfindingLinks followed (a "Jump" label jumps, any other is climbed or
-- vaulted along), a staged way out of being stuck, and a crowd of melee
-- NPCs spreading round a target rather than queueing behind each other.
--
-- HOW IT FIGHTS. A gun is a real weapon from the registry -- its damage,
-- range, falloff, armour rules, fire rate, magazine, reload, sound and
-- tracer -- resolved by WeaponServer.ShootFrom against each player's hit
-- boxes. The NPC adds the aim: an error cone that is wide when it has just
-- spotted you and tightens as it settles, wider when you move, and a
-- reaction delay before the first shot. Or `melee`: a swing at arm's length.
--
-- Console: npc_create <kind> [count] [roam], npc_list, npc_kill [kind],
-- npc_clear. ai_disable 1 freezes them; ai_ignoreplayers 1 blinds them.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local PathfindingService = game:GetService("PathfindingService")
local PhysicsService = game:GetService("PhysicsService")
local CollectionService = game:GetService("CollectionService")
local TweenService = game:GetService("TweenService")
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
local PATH_BUDGET = 6                -- routes being worked out at once, server-wide

-- What a definition leaves out. Every field is optional.
local DEFAULTS = {
	health = 100,
	armor = 0,
	helmet = false,
	walkSpeed = 10,       -- roaming and searching
	runSpeed = 16,        -- chasing; or { min, max }, rolled per spawn
	weapons = {},         -- item classes; one picked at random per spawn
	melee = nil,          -- { damage, range, cooldown, windup, anim } -- used when unarmed

	senses = "sight",     -- "sight" or "omniscient" (see the top of this file)
	sight = 160,          -- studs it can see a standing player at
	fov = 120,            -- degrees of the cone ahead it sees in
	noticeTime = 0.8,     -- seconds to spot someone close and dead ahead
	hearing = 14,         -- studs it hears a RUNNING player's footsteps at
	gunHearing = 110,     -- studs it hears a gunshot at
	memory = 10,          -- seconds a lost target is searched for

	engageRange = nil,    -- studs it stops to shoot from; nil: 140 automatics, 70 otherwise
	reaction = 0.45,      -- seconds from spotting to first shot
	spread = 2.5,         -- degrees of aim error, settled, at a still target
	headshotChance = 0.1,
	damageScale = 0.6,    -- of the weapon's damage
	burst = { 3, 6 },     -- automatic: rounds per burst
	burstPause = { 0.35, 0.8 },
	pistolPace = { 0.28, 0.55 }, -- semi-automatic: seconds between shots

	roam = 30,            -- studs from its spawn it strolls; 0 stands guard
	leash = nil,          -- studs from its spawn it will chase to; nil: anywhere
	team = nil,           -- a Team name; players on it are friends
	hostile = true,       -- false: only fights whoever hurt it
	corpseTime = nil,     -- seconds the body lies; nil: sv_npc_corpsetime
	agentRadius = 1.8,    -- the width pathfinding plans for
	appearance = nil,     -- { head, torso, arms, legs = Color3 }
	sounds = nil,         -- { melee = SoundKeys key } -- the gun brings its own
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

-- And routes go through those hulls too, for the same reason.
local function passThrough(inst)
	if inst:FindFirstChildOfClass("PathfindingModifier") then return end
	local m = Instance.new("PathfindingModifier")
	m.PassThrough = true
	m.Parent = inst
end
local function maybeHull(child)
	if child:IsA("BasePart") and child.Name:match("^%-?%d+RawBody$") then passThrough(child) end
end
workspace.ChildAdded:Connect(maybeHull)
for _, child in ipairs(workspace:GetChildren()) do maybeHull(child) end

local function weaponServer() return Registry.WeaponServer end

local function rand(lo, hi) return lo + math.random() * (hi - lo) end
local function pick(range)
	if type(range) == "table" then return rand(range[1], range[2] or range[1]) end
	return range
end
local function flat(v) return Vector3.new(v.X, 0, v.Z) end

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
	-- `wander` was this field's first name.
	if def.roam == nil and def.wander ~= nil then full.roam = def.wander end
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

	-- Other NPCs plan straight through it: a crowd sorts itself out by
	-- bumping, and routing round each other sends them the long way.
	passThrough(rig)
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
	local melee = npc.def.melee
	if type(melee) == "table" and melee.anim then
		npc.weaponTracks.Melee = loadTrack(animator, { id = melee.anim }, Enum.AnimationPriority.Action3, false)
	end
end

local function playLocomotion(npc)
	local root = npc.root
	local vel = root.AssemblyLinearVelocity
	local speed = flat(vel).Magnitude
	local hstate = npc.humanoid:GetState()

	local want = "Idle"
	if npc.gliding then
		want = "Idle"
	elseif hstate == Enum.HumanoidStateType.Freefall then
		want = "Fall"
	elseif hstate == Enum.HumanoidStateType.Jumping then
		want = npc.tracks.Jump and "Jump" or "Fall"
	elseif speed > 1.5 then
		want = (speed > npc.walkSpeed + 2 and npc.tracks.Sprint) and "Sprint" or "Walk"
	end

	local track = npc.tracks[want] or npc.tracks.Idle
	if track ~= npc.anim then
		if npc.anim then npc.anim:Stop(0.2) end
		if track then track:Play(0.2) end
		npc.anim = track
	end
	if track and (want == "Walk" or want == "Sprint") then
		track:AdjustSpeed(math.clamp(speed / 16, 0.5, 1.6))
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

local function wants(npc, plr)
	return npc.def.hostile ~= false or (npc.grudge ~= nil and npc.grudge[plr] == true)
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

-- How a player is moving: feet, speed, crouched, grounded.
local function motionOf(plr)
	local ws = weaponServer()
	if ws and ws.MotionNow then
		local pos, speed, crouched, grounded = ws.MotionNow(plr)
		if pos then return pos - Vector3.new(0, HIP, 0), speed, crouched, grounded end
	end
	local puppet = Glacier.PuppetOf(plr)
	if not puppet then return nil end
	return puppet:GetPivot().Position - Vector3.new(0, HIP, 0), 0, false, true
end

-- HOW MUCH NOISE FEET MAKE, as a share of a run: still is silent, crouching
-- and the walk key are a whisper, a sprint carries.
local function footstepNoise(speed, crouched)
	if speed < 1 then return 0 end
	local run = tonumber(Config.Values.sv_maxspeed) or 22.7
	local walk = tonumber(Config.Values.sv_walkspeed) or 11
	if crouched then return 0.25 end
	if speed <= walk + 1 then return 0.4 end
	if speed <= run + 1.5 then return 1 end
	return 1.5
end

-- And how much it shows: crouching and keeping still are harder to spot.
local function visibility(speed, crouched)
	local run = tonumber(Config.Values.sv_maxspeed) or 22.7
	if crouched then return speed < 1 and 0.35 or 0.5 end
	if speed < 1 then return 0.6 end
	if speed > run + 1.5 then return 1.3 end
	return 1
end

local losParams = RaycastParams.new()
losParams.FilterType = Enum.RaycastFilterType.Exclude

-- The things a line of sight or a straight walk looks straight through:
-- every player's body (the server's hulls are stale, and a player is what is
-- being looked AT), the NPCs, and effects.
local function seeThrough(extra)
	local ignore = { folder, workspace:FindFirstChild("BulletFX"), workspace:FindFirstChild("SurvivalDrops") }
	for _, plr in ipairs(Players:GetPlayers()) do
		local body = Glacier.RawBody(plr)
		if body then table.insert(ignore, body) end
	end
	if extra then table.insert(ignore, extra) end
	return ignore
end

-- Nothing solid between the two points.
local function clearLine(from, to)
	losParams.FilterDescendantsInstances = seeThrough()
	local delta = to - from
	if delta.Magnitude < 1e-3 then return true end
	local hit = workspace:Raycast(from, delta, losParams)
	return hit == nil or hit.Distance >= delta.Magnitude - 1.5
end

local function eyeOf(npc)
	local head = npc.head
	return (head and head.Parent) and head.Position or (npc.root.Position + Vector3.new(0, 1.5, 0))
end

-- Something worth looking at: turn to it, and go and see.
local function investigate(npc, position, now, seconds)
	npc.investigatePos = position
	npc.investigateUntil = now + (seconds or 6)
end

-- SIGHT SENSES: awareness of each player filled by sight, nudged by
-- hearing, drained when neither. Returns the player spotted (full
-- awareness and in view now), their chest and distance.
local function perceiveSight(npc, now, dt)
	local def = npc.def
	local eye = eyeOf(npc)
	local facing = flat(npc.root.CFrame.LookVector)
	facing = facing.Magnitude > 1e-3 and facing.Unit or Vector3.new(0, 0, -1)
	local half = def.fov / 2
	local alert = now < (npc.alertUntil or 0)
	npc.awareness = npc.awareness or setmetatable({}, { __mode = "k" })

	local best, bestPoint, bestScore = nil, nil, math.huge
	for _, plr in ipairs(Players:GetPlayers()) do
		local aw = npc.awareness[plr] or 0
		local inView, heard = false, false
		local point = nil

		if not Config.Values.ai_ignoreplayers and wants(npc, plr)
			and Glacier.IsAlive(plr) and not friendOf(npc, plr) then
			point = aimPointOf(plr, false)
			local feet, speed, crouched = motionOf(plr)
			if point and feet then
				local to = point - eye
				local dist = to.Magnitude
				local range = def.sight * (crouched and 0.6 or 1)
				local dir = flat(to)
				local angle = dir.Magnitude > 1e-3 and math.deg(math.acos(math.clamp(facing:Dot(dir.Unit), -1, 1))) or 0

				-- SIGHT: ahead, in range, nothing in the way. Touching it
				-- counts whichever way it faces.
				if dist <= range and (angle <= half or dist < 2.5) and clearLine(eye, point) then
					inView = true
					local near = math.clamp(1 - (dist - 10) / math.max(range - 10, 1), 0.15, 1)
					local centre = angle <= 25 and 1 or math.clamp(1 - 0.55 * (angle - 25) / math.max(half - 25, 1), 0.45, 1)
					local rate = near * centre * visibility(speed, crouched) / math.max(def.noticeTime, 0.05)
					if alert then rate *= 2 end
					aw += rate * dt
				end

				-- HEARING: footsteps, close, and quieter through a wall.
				local loud = footstepNoise(speed, crouched)
				if loud > 0 then
					local radius = def.hearing * loud
					local feetDist = (feet - (npc.root.Position - Vector3.new(0, HIP, 0))).Magnitude
					if feetDist <= radius and (feetDist <= radius * 0.6 or clearLine(eye, point)) then
						heard = true
						aw = math.max(aw, 0.5) + 0.5 * dt
						if not npc.target then investigate(npc, feet, now, 5) end
					end
				end
			end
		end

		if not (inView or heard) then
			aw -= 0.2 * dt
		end
		-- Spotted stays spotted while it can see them.
		if inView and npc.target == plr then aw = 1 end
		aw = math.clamp(aw, 0, 1)
		npc.awareness[plr] = aw > 0 and aw or nil

		if inView and aw >= 1 then
			local dist = (point - eye).Magnitude
			-- The one it is already fighting is kept unless another is a lot
			-- closer, so it does not flick between two.
			local score = (plr == npc.target) and dist * 0.6 or dist
			if score < bestScore then best, bestPoint, bestScore = plr, point, score end
		elseif inView and aw >= 0.35 and not npc.target then
			-- Suspicious: something is there. Turn to it.
			investigate(npc, point - Vector3.new(0, 1.5, 0), now, 4)
		end
	end
	if best then return best, bestPoint, (bestPoint - eye).Magnitude end
	return nil
end

-- OMNISCIENT SENSES: the closest living player, wherever they are.
local function perceiveAll(npc)
	if Config.Values.ai_ignoreplayers then return nil end
	local pos = npc.root.Position
	local best, bestPoint, bestScore = nil, nil, math.huge
	for _, plr in ipairs(Players:GetPlayers()) do
		if wants(npc, plr) and Glacier.IsAlive(plr) and not friendOf(npc, plr) then
			local point = aimPointOf(plr, false)
			if point then
				local dist = (point - pos).Magnitude
				local score = (plr == npc.target) and dist * 0.8 or dist
				if score < bestScore then best, bestPoint, bestScore = plr, point, score end
			end
		end
	end
	if best then return best, bestPoint, (bestPoint - eyeOf(npc)).Magnitude end
	return nil
end

--=====================================================================
-- THE NAVIGATOR
--=====================================================================

local function groundBelow(position, depth)
	losParams.FilterDescendantsInstances = seeThrough()
	local hit = workspace:Raycast(position + Vector3.new(0, 4, 0), Vector3.new(0, -(depth or 60), 0), losParams)
	return hit and hit.Position or nil
end

-- A goal pulled back inside the leash.
local function leashed(npc, goal)
	local leash = npc.leash
	if not leash then return goal end
	local off = flat(goal - npc.home)
	if off.Magnitude <= leash then return goal end
	local edge = npc.home + off.Unit * leash
	return Vector3.new(edge.X, goal.Y, edge.Z)
end

-- CAN IT JUST WALK THERE? Open ground, nothing in the way at the knee or
-- the chest, no big climb or drop, and floor all the way (sampled) -- the
-- common case in a field, and far smoother than waypoints.
local function walkable(npc, from, to)
	local d = flat(to - from)
	local dist = d.Magnitude
	if dist < 0.5 then return true end
	if dist > 90 or math.abs(to.Y - from.Y) > 2.5 then return false end
	losParams.FilterDescendantsInstances = seeThrough()
	local dir = d.Unit * dist
	for _, lift in ipairs({ 1.0, 2.6 }) do   -- knee and chest, from the feet
		local origin = Vector3.new(from.X, from.Y + lift, from.Z)
		if workspace:Raycast(origin, dir, losParams) then return false end
	end
	-- Floor under the way, every few studs: no walking off a roof.
	local steps = math.clamp(math.floor(dist / 6), 1, 8)
	for i = 1, steps do
		local at = from + d.Unit * (dist * i / steps)
		local floor = workspace:Raycast(Vector3.new(at.X, from.Y + 2, at.Z), Vector3.new(0, -6, 0), losParams)
		if not floor then return false end
	end
	return true
end

local function feetOf(npc)
	return npc.root.Position - Vector3.new(0, HIP, 0)
end

local pathsInFlight = 0

local function clearPath(npc)
	if npc.blockedConn then npc.blockedConn:Disconnect() npc.blockedConn = nil end
	npc.waypoints = nil
	npc.wp = nil
end

local function stop(npc)
	clearPath(npc)
	npc.goal = nil
	npc.humanoid:Move(Vector3.zero)
end

local function directTo(npc, goal)
	clearPath(npc)
	npc.waypoints = { { Position = goal, Action = Enum.PathWaypointAction.Walk } }
	npc.wp = 1
	npc.direct = true
end

-- GO THERE. Straight if it can; otherwise a route, worked out off the frame
-- (at most PATH_BUDGET at once across the server), heading straight meanwhile.
local function travelTo(npc, goal, now)
	goal = leashed(npc, goal)
	local from = feetOf(npc)

	if walkable(npc, from, goal) then
		npc.goal = goal
		directTo(npc, goal)
		return
	end

	-- The route it has still goes nearly there and is fresh: keep it.
	local moved = npc.goal and (npc.goal - goal).Magnitude or math.huge
	local tolerance = math.max(3, (goal - from).Magnitude * 0.1)
	if not npc.direct and npc.waypoints and moved < tolerance and now - (npc.pathAt or 0) < REPATH_EVERY then
		return
	end
	npc.goal = goal
	-- Nothing to follow yet: start that way while the route is worked out.
	if not npc.waypoints then npc.humanoid:MoveTo(goal) end
	if npc.computing or pathsInFlight >= PATH_BUDGET then return end
	if now < (npc.nextPathAt or 0) then return end
	npc.computing = true
	npc.pathAt = now
	pathsInFlight += 1

	local token = {}
	npc.pathToken = token
	task.spawn(function()
		local path = PathfindingService:CreatePath({
			AgentRadius = npc.def.agentRadius,
			AgentHeight = 5.2,
			AgentCanJump = true,
			AgentCanClimb = true,
			WaypointSpacing = 5,
			-- Wade rather than swim, and keep out of anything a map marks
			-- as Danger with a PathfindingModifier.
			Costs = { Water = 20, Danger = 25, DangerZone = math.huge },
		})
		local ok = pcall(path.ComputeAsync, path, npc.root.Position, goal)
		pathsInFlight -= 1
		npc.computing = false
		if not npc.alive or npc.pathToken ~= token then return end

		local status = ok and path.Status or nil
		if status == Enum.PathStatus.Success or status == Enum.PathStatus.ClosestNoPath
			or status == Enum.PathStatus.ClosestOutOfRange then
			clearPath(npc)
			npc.waypoints = path:GetWaypoints()
			npc.wp = math.min(2, #npc.waypoints)
			npc.direct = false
			-- Something moved into the way: route again, from here.
			npc.blockedConn = path.Blocked:Connect(function(index)
				if npc.wp and index >= npc.wp then npc.pathAt = 0 end
			end)
		else
			-- Nowhere to go from here. Head straight at it, and give the
			-- pathfinder a moment before asking again.
			directTo(npc, goal)
			npc.nextPathAt = os.clock() + 1.5
		end
	end)
end

-- A link's far end, climbed or vaulted along rather than walked.
local function glide(npc, to)
	local from = npc.root.Position
	local target = to + Vector3.new(0, HIP, 0)
	local dist = (target - from).Magnitude
	npc.gliding = { from = from, to = target, t = 0, time = math.max(dist / 8, 0.2) }
	npc.humanoid.PlatformStand = true
end

local function stepGlide(npc, dt)
	local g = npc.gliding
	g.t += dt
	local a = math.clamp(g.t / g.time, 0, 1)
	local pos = g.from:Lerp(g.to, a)
	local look = flat(g.to - g.from)
	local rot = look.Magnitude > 0.1 and CFrame.lookAt(Vector3.zero, look) or npc.root.CFrame.Rotation
	npc.root.CFrame = CFrame.new(pos) * rot
	npc.root.AssemblyLinearVelocity = Vector3.zero
	if a >= 1 then
		npc.gliding = nil
		npc.humanoid.PlatformStand = false
	end
end

local function followPath(npc, now)
	local wps = npc.waypoints
	if not wps or not npc.wp then return end
	local wp = wps[npc.wp]
	local feet = feetOf(npc)

	-- Reached: on to the next.
	while wp and flat(wp.Position - feet).Magnitude < 2 and math.abs(wp.Position.Y - feet.Y) < 3.5 do
		-- A LINK starts here: jump it, or climb along it to its far end.
		if wp.Label and wp.Action == Enum.PathWaypointAction.Custom and wps[npc.wp + 1] then
			npc.wp += 1
			if wp.Label == "Jump" then
				npc.humanoid.Jump = true
			else
				glide(npc, wps[npc.wp].Position)
				return
			end
		else
			npc.wp += 1
		end
		wp = wps[npc.wp]
	end
	if not wp then
		clearPath(npc)
		npc.humanoid:Move(Vector3.zero)
		return
	end

	-- STRING PULLING: a waypoint further on that it can simply walk to is
	-- where it goes, so it cuts corners like a person instead of touching
	-- every point. Checked a few times a second; never past a jump or link.
	if not npc.direct and now >= (npc.nextPull or 0) then
		npc.nextPull = now + 0.3
		for k = math.min(npc.wp + 3, #wps), npc.wp + 1, -1 do
			local clean = true
			for j = npc.wp, k - 1 do
				if wps[j].Action ~= Enum.PathWaypointAction.Walk then clean = false break end
			end
			if clean and walkable(npc, feet, wps[k].Position) then
				npc.wp = k
				wp = wps[k]
				break
			end
		end
	end

	if wp.Action == Enum.PathWaypointAction.Jump then npc.humanoid.Jump = true end
	npc.humanoid:MoveTo(wp.Position)

	-- STUCK: meant to be moving and is not. A hop; then a fresh route; then
	-- a step to one side and another route.
	local speed = npc.root.AssemblyLinearVelocity.Magnitude
	if speed < 0.6 then
		npc.stuckSince = npc.stuckSince or now
		local stuck = now - npc.stuckSince
		if stuck > 0.8 and not npc.stuckHop then
			npc.stuckHop = true
			npc.humanoid.Jump = true
		elseif stuck > 1.6 and not npc.stuckRepath then
			npc.stuckRepath = true
			npc.pathAt, npc.nextPathAt = 0, 0
			npc.direct = false
		elseif stuck > 2.6 then
			npc.stuckSince, npc.stuckHop, npc.stuckRepath = nil, nil, nil
			local side = npc.root.CFrame.RightVector * (math.random() < 0.5 and -1 or 1) * 4
			npc.humanoid:MoveTo(npc.root.Position + side)
			npc.pathAt, npc.nextPathAt = 0, 0
		end
	else
		npc.stuckSince, npc.stuckHop, npc.stuckRepath = nil, nil, nil
	end
end

-- Turned towards a point, level, at most `rate` degrees a second -- a turn,
-- not a snap.
local function turnToward(npc, point, dt, rate)
	local root = npc.root
	local pos = root.Position
	local d = flat(point - pos)
	if d.Magnitude < 0.1 then return true end
	local want = math.atan2(-d.X, -d.Z)
	local _, have = root.CFrame:ToEulerAnglesYXZ()
	local diff = (want - have + math.pi) % (2 * math.pi) - math.pi
	local maxStep = math.rad(rate) * dt
	local turned = math.abs(diff) <= maxStep
	local yaw = turned and want or (have + math.sign(diff) * maxStep)
	root.CFrame = CFrame.new(pos) * CFrame.Angles(0, yaw, 0)
	return turned
end

--=====================================================================
-- FIGHTING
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
	if not npc.stats then
		local melee = npc.def.melee
		return (type(melee) == "table" and melee.range) or 3.5
	end
	return npc.stats.isAuto and 140 or 70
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

	-- THE AIM ERROR: the settled spread, wider for a moment after it spots
	-- someone, and wider again the faster they are moving across it.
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

-- THE SWING with no animation of its own: both arms raised a little, then
-- brought down hard, then back to however they were held.
local function swingArms(npc, windup)
	local torso = npc.model:FindFirstChild("Torso")
	if not torso then return end
	for name, sign in pairs({ ["Right Shoulder"] = 1, ["Left Shoulder"] = -1 }) do
		local joint = torso:FindFirstChild(name)
		local base = npc.shoulders and npc.shoulders[name]
		if joint and base then
			local up = TweenService:Create(joint, TweenInfo.new(windup, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
				{ C0 = base * CFrame.Angles(0, 0, sign * math.rad(35)) })
			local down = TweenService:Create(joint, TweenInfo.new(0.08, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
				{ C0 = base * CFrame.Angles(0, 0, -sign * math.rad(55)) })
			local back = TweenService:Create(joint, TweenInfo.new(0.3, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
				{ C0 = base })
			up.Completed:Connect(function() down:Play() end)
			down.Completed:Connect(function() back:Play() end)
			up:Play()
		end
	end
end

-- MELEE: a swing at arm's length. It lands if the target is still in reach
-- when the swing comes down.
local function melee(npc, now)
	local m = npc.def.melee
	if type(m) ~= "table" or not npc.target then return end
	if now < (npc.nextMelee or 0) then return end
	local target = npc.target
	local point = aimPointOf(target, false)
	if not point then return end
	local reach = m.range or 3.5
	local d = point - npc.root.Position
	if flat(d).Magnitude > reach + 0.5 or math.abs(d.Y) > 4 then return end

	npc.nextMelee = now + (m.cooldown or 1.2)
	local windup = m.windup or 0.3
	local track = npc.weaponTracks.Melee
	if track then track:Play(0.05) else swingArms(npc, windup) end

	task.delay(windup, function()
		if not npc.alive or not Glacier.IsAlive(target) then return end
		local p2 = aimPointOf(target, false)
		if not p2 then return end
		local d2 = p2 - npc.root.Position
		if flat(d2).Magnitude <= reach + 1.25 and math.abs(d2.Y) <= 4.5 then
			Glacier.Damage(target, m.damage or 25, { hitPart = "Torso", attacker = npc.model })
			local key = npc.def.sounds and npc.def.sounds.melee
			if key then soundAt(key, p2) end
		end
	end)
end

-- Where a melee NPC heads when close: its own place round the target, so a
-- crowd surrounds rather than queues.
local function slotAround(npc, feet)
	local a = (npc.id * 2.39996) % (2 * math.pi)   -- golden angle: spread evenly
	return feet + Vector3.new(math.cos(a), 0, math.sin(a)) * 2.2
end

--=====================================================================
-- THINKING
--=====================================================================

local function think(npc, now, dt)
	local def = npc.def
	local hum = npc.humanoid
	local was = npc.state

	local seen, point, dist
	if def.senses == "omniscient" then
		seen, point, dist = perceiveAll(npc)
	else
		seen, point, dist = perceiveSight(npc, now, dt)
	end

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
		npc.investigatePos = nil
		npc.state = (dist <= engageRange(npc) + (npc.stats and 0 or 1)) and "attack" or "chase"
	else
		npc.visible = false
		if npc.target and (not Glacier.IsAlive(npc.target) or now - (npc.lastSeenAt or 0) > def.memory) then
			npc.target = nil
		end
		if npc.target or (npc.lastSeenPos and now - (npc.lastSeenAt or 0) <= def.memory) then
			npc.state = "search"
		elseif npc.investigatePos and now < (npc.investigateUntil or 0) then
			npc.state = "investigate"
		else
			npc.lastSeenPos = nil
			npc.investigatePos = nil
			npc.state = (npc.roam > 0) and "roam" or "guard"
		end
	end

	-- The target is out past the leash and out of reach: hold the edge.
	if npc.state == "chase" and npc.leash and npc.lastSeenPos
		and flat(npc.lastSeenPos - npc.home).Magnitude > npc.leash + engageRange(npc) then
		npc.state = "search"
	end

	if npc.state == "attack" then
		hum.WalkSpeed = npc.walkSpeed
		hum.AutoRotate = false
		if not npc.stats then
			-- Melee: keep closing to its place round the target.
			hum.WalkSpeed = npc.runSpeed
			local feet = select(1, motionOf(npc.target))
			if feet then travelTo(npc, slotAround(npc, feet), now) end
		else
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
				local spot = leashed(npc, feetOf(npc) + side)
				if walkable(npc, feetOf(npc), spot) then directTo(npc, spot) else stop(npc) end
			end
		end
	elseif npc.state == "chase" then
		hum.WalkSpeed = npc.runSpeed
		hum.AutoRotate = true
		local feet = select(1, motionOf(npc.target)) or (npc.lastSeenPos - Vector3.new(0, 1.5 + HIP, 0))
		-- Close in on melee: its own place round them.
		if not npc.stats and (feet - feetOf(npc)).Magnitude < 12 then feet = slotAround(npc, feet) end
		travelTo(npc, feet, now)
	elseif npc.state == "search" then
		hum.WalkSpeed = npc.walkSpeed
		hum.AutoRotate = true
		local goal = npc.lastSeenPos and leashed(npc, npc.lastSeenPos - Vector3.new(0, 1.5 + HIP, 0))
		if goal and flat(goal - feetOf(npc)).Magnitude > 3 then
			travelTo(npc, goal, now)
		else
			stop(npc)
		end
	elseif npc.state == "investigate" then
		-- Turn to it first; then, if it is out of sight or far, go and see.
		if was ~= "investigate" then npc.investigateFrom = now end
		hum.WalkSpeed = npc.walkSpeed * 0.8
		local goal = leashed(npc, npc.investigatePos)
		if flat(goal - feetOf(npc)).Magnitude > 6 and now - (npc.investigateFrom or now) > 0.8 then
			hum.AutoRotate = true
			travelTo(npc, goal, now)
		else
			hum.AutoRotate = false
			stop(npc)
		end
	elseif npc.state == "roam" then
		hum.WalkSpeed = npc.walkSpeed * 0.6
		hum.AutoRotate = true
		local home = flat(feetOf(npc) - npc.home).Magnitude
		if home > npc.roam + 4 then
			-- Strayed (a chase, a search): walk back into its area.
			travelTo(npc, npc.home, now)
		elseif not npc.waypoints and now >= (npc.nextRoam or 0) then
			npc.nextRoam = now + rand(4, 9)
			local a = math.random() * math.pi * 2
			local r = math.random() * npc.roam
			local spot = npc.home + Vector3.new(math.cos(a) * r, 0, math.sin(a) * r)
			local ground = groundBelow(spot + Vector3.new(0, 6, 0), 30)
			if ground then travelTo(npc, ground, now) end
		end
	else -- guard: back to its post, then stand
		hum.AutoRotate = true
		if flat(feetOf(npc) - npc.home).Magnitude > 3 then
			hum.WalkSpeed = npc.walkSpeed
			travelTo(npc, npc.home, now)
		else
			stop(npc)
		end
	end
end

local function step(npc, now, dt)
	if not npc.alive then return end
	if npc.gliding then
		stepGlide(npc, dt)
		playLocomotion(npc)
		return
	end
	if Config.Values.ai_disable then
		npc.humanoid:Move(Vector3.zero)
		playLocomotion(npc)
		return
	end
	if now >= (npc.nextThink or 0) then
		local thinkDt = math.min(now - (npc.lastThink or now), 0.5)
		npc.lastThink = now
		npc.nextThink = now + THINK_EVERY * rand(0.8, 1.2)
		think(npc, now, thinkDt)
	end
	followPath(npc, now)

	if npc.state == "attack" and npc.lastSeenPos then
		turnToward(npc, npc.lastSeenPos, dt, npc.stats and 540 or 720)
		if npc.stats then
			if npc.visible and now >= (npc.nextFire or 0) then shoot(npc, now) end
		else
			melee(npc, now)
		end
	elseif npc.state == "investigate" and npc.investigatePos and not npc.humanoid.AutoRotate then
		turnToward(npc, npc.investigatePos, dt, 300)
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
	clearPath(npc)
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
		npc.awareness = npc.awareness or setmetatable({}, { __mode = "k" })
		npc.awareness[attacker] = math.max(npc.awareness[attacker] or 0, 0.8)
		if not npc.visible then
			npc.target = attacker
			npc.lastSeenPos = aimPointOf(attacker, false) or npc.lastSeenPos
			npc.lastSeenAt = now
			npc.acquiredAt = npc.acquiredAt or now
		end
	end
end)

-- Gunfire within earshot: it turns to it, and (hostile) goes to see.
task.spawn(function()
	local deadline = os.clock() + 30
	while not (weaponServer() and weaponServer().Shot) do
		if os.clock() > deadline then return end
		task.wait(0.5)
	end
	weaponServer().Shot:Connect(function(shooter, origin)
		if typeof(origin) ~= "Vector3" then return end
		local now = os.clock()
		local isPlayer = typeof(shooter) == "Instance" and shooter:IsA("Player")
		for _, npc in pairs(live) do
			if npc.alive and npc.def.senses ~= "omniscient"
				and (npc.root.Position - origin).Magnitude <= npc.def.gunHearing
				and not (isPlayer and friendOf(npc, shooter)) then
				npc.alertUntil = now + 6
				if not npc.visible then
					investigate(npc, origin - Vector3.new(0, 1.5, 0), now, 8)
					if isPlayer and wants(npc, shooter) then
						npc.awareness = npc.awareness or setmetatable({}, { __mode = "k" })
						npc.awareness[shooter] = math.max(npc.awareness[shooter] or 0, 0.6)
					end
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

-- Spawn one. `where` is a CFrame or a Vector3 at its FEET -- its home, the
-- middle of where it roams. opts: weapon (instead of a random one), team,
-- roam, leash. Returns the model and the NPC's table, or nil and why.
function API.Spawn(name, where, opts)
	opts = opts or {}
	local def = API.Defined(name)
	if not def then return nil, ("no NPC called '%s' (npc_list)"):format(tostring(name)) end
	if countLive() >= (tonumber(Config.Values.sv_npc_max) or 32) then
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
		roam = tonumber(opts.roam) or def.roam or 0,
		leash = tonumber(opts.leash) or def.leash,
		walkSpeed = pick(def.walkSpeed),
		runSpeed = pick(def.runSpeed),
		state = "roam",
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

	-- The shoulders as built (and as `build` may have posed them), for a
	-- swing to come back to.
	local torso = rig:FindFirstChild("Torso")
	npc.shoulders = {}
	for _, name2 in ipairs({ "Right Shoulder", "Left Shoulder" }) do
		local joint = torso and torso:FindFirstChild(name2)
		if joint and joint:IsA("Motor6D") then npc.shoulders[name2] = joint.C0 end
	end

	loadTracks(npc)
	npc.humanoid.WalkSpeed = npc.walkSpeed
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
	for model, npc in pairs(live) do
		npc.alive = false
		clearPath(npc)
		live[model] = nil
	end
	for _, child in ipairs(folder:GetChildren()) do
		if child:GetAttribute("NPC") then
			child:Destroy()
			n += 1
		end
	end
	return n
end

Registry.NPC = API

local lastStep = os.clock()
RunService.Heartbeat:Connect(function()
	local now = os.clock()
	local dt = math.min(now - lastStep, 0.1)
	lastStep = now
	for model, npc in pairs(live) do
		if not model.Parent then
			live[model] = nil
		else
			local ok, err = pcall(step, npc, now, dt)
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
	args = { "string", "number?", "number?" },
	flag = SERVER_CHEAT,
	help = "spawn NPCs in front of you: npc_create soldier 3 [roam studs] (npc_list for kinds)",
	run = function(ctx, name, count, roam)
		if not API.Defined(name) then
			reply(ctx, ("no NPC called '%s' -- npc_list shows the kinds"):format(tostring(name)), true)
			return false
		end
		local frame = callerFrame(ctx)
		if not frame then
			reply(ctx, "npc_create needs you to be in the world, to spawn in front of you", true)
			return false
		end
		count = math.clamp(math.floor(tonumber(count) or 1), 1, 32)

		local look = flat(frame.LookVector)
		look = look.Magnitude > 0.01 and look.Unit or Vector3.new(0, 0, -1)
		local right = look:Cross(Vector3.yAxis)
		local made = 0
		local lastWhy
		for i = 1, count do
			-- A loose grid in front: rows of four.
			local col = (i - 1) % 4
			local row = math.floor((i - 1) / 4)
			local across = (col - (math.min(count, 4) - 1) / 2) * 4
			local spot = frame.Position + look * (14 + row * 4) + right * across
			local ground = groundBelow(spot + Vector3.new(0, 4, 0), 60)
			if ground then
				local facing = Vector3.new(frame.Position.X, ground.Y, frame.Position.Z)
				local ok, model, why = pcall(API.Spawn, name, CFrame.lookAt(ground, facing), { roam = roam })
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
			local carry = #(def.weapons or {}) > 0 and table.concat(def.weapons, "/")
				or (def.melee and "melee") or "unarmed"
			table.insert(names, ("%s (%s, %s)"):format(def.name, carry, def.senses))
		end
		table.sort(names)
		reply(ctx, "kinds: " .. (#names > 0 and table.concat(names, ", ") or "none -- a pack defines them"))
		for _, npc in ipairs(API.List()) do
			reply(ctx, ("  #%d %s  %s  hp %d  %s%s"):format(npc.id, npc.name, npc.weapon or "-",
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
