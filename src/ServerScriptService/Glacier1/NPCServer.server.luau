-- Script: NPCServer
-- Parent: Glacier1
--
-- NPCS: characters the server runs. A pack (or a gamemode) DEFINES a kind --
-- what it carries, how it notices you, how it fights -- and the engine
-- spawns, moves, aims, shoots, swings and buries them.
--
--   Glacier.DefineNPC("soldier", { weapons = { "USP", "M4A1", "Glock" }, ... })
--   Glacier.SpawnNPC("soldier", cframe, { roam = 40 })   -- or npc_create soldier 3
--
-- THE SAME BODY A PLAYER HAS. A hull and a Puppet, built by the lifecycle
-- from the same templates (Lifecycle.BuildBody), Health on the puppet, the
-- gun in its hand as a player's is held. Nothing is added to it -- no
-- clothes, no scripted poses. It moves as a player's does: the hull is
-- carried by the server (gravity, steps, walls, jumps -- the mover below),
-- the puppet rides it a hip's height up, and the server sends each NPC's
-- state -- root, look pitch, animation state and speed, weapon -- the way a
-- player's client sends theirs (NPCSync). Every client draws it with the
-- very code that draws other players: the same interpolation, the same
-- animation set, the same weapon pose and aim. A KIND MAY SWAP an animation
-- for its own (`animations = { Walk = id, Melee = id, Death = id }`),
-- carried on the puppet as Anim_<Name> attributes; anything it does not
-- swap is the players' own.
--
-- Shots hit it the way they hit a player: its hit boxes, rewound to when
-- the shot was fired (WeaponServer, Rewound below).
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
--   "omniscient"   It always knows where the closest player is (by the way
--                  there, on foot: NPCWays), walls or
--                  not, and goes for them. Zombies.
--
-- WHERE IT GOES. It ROAMS within `roam` studs of where it spawned, and
-- strays no further than `leash` from there -- except in a fight (attack,
-- chase, search, retreat), which takes it wherever the fight goes; back on
-- its rounds it walks home. Movement is the NAVIGATOR below: a
-- straight line when the way is open, PathfindingService round anything
-- else, waypoints skipped when a later one is in plain reach, a fresh route
-- when the old one is blocked, PathfindingLinks followed (a "Jump" label
-- jumps, any other is climbed
-- along), a staged way out of being stuck, and
-- a melee crowd spreading round its target rather than queueing.
--
-- HOW IT FIGHTS. A gun is a real weapon from the registry -- its damage,
-- range, falloff, armour rules, fire rate, magazine, reload, sound and
-- tracer -- resolved by WeaponServer.ShootFrom against each player's hit
-- boxes. The NPC adds the aim: an error cone that is wide when it has just
-- spotted you and tightens as it settles, wider when you move, and a
-- reaction delay before the first shot. Or `melee`: a blow at arm's length.
--
-- A KIND'S SETTINGS, from Glacier Dev Tools' NPCs tab: a Configuration named
-- after the kind in ServerStorage.NPCKinds (the place's own, or a pack's
-- NPCs folder installed there), its attributes laid over the definition at
-- every spawn -- its look (clothes, face, hair, hats, skin: put on as a
-- player's avatar is), who it fights, its health, speeds, accuracy and
-- strength. ReplicatedStorage.GlacierModules.NPCKindFields lists them. A definition can
-- carry a look itself: `look = { shirt = { id, ... }, pants = { id },
-- face = { id }, hair = { id }, accessories = { id, ... }, skin = { Color3 or
-- "#rrggbb" }, avatar = { userId }, picture = { imageId }, eyes = { Color3 or
-- "#rrggbb" } }` (the last two: a face of your own, and eyes that glow).
--
-- Console: npc_create <kind> [count] [roam], npc_list, npc_pads, npc_kill [kind],
-- npc_clear. ai_disable 1 freezes them; ai_ignoreplayers 1 blinds them.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local PathfindingService = game:GetService("PathfindingService")
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local Config = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("Config"))
local GameClock = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("GameClock"))
local Regions = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("Regions"))
local KindFields = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("NPCKindFields"))
local NPCLook = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("NPCLook"))
local ItemRegistry = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("ItemRegistry"))
local SoundKeys = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("SoundKeys"))
local Glacier = require(ReplicatedStorage:WaitForChild("Glacier"))
local JumpPads = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("JumpPads"))
local HullCollision = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("HullCollision"))
local Water = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("Water"))
local BulletPath = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("BulletPath"))
local Health = require(script.Parent:WaitForChild("Health"))
local Registry = require(script.Parent:WaitForChild("Registry"))

local FCVAR = Config.FCVAR
local SERVER_CHEAT = FCVAR.REPLICATED + FCVAR.CHEAT

local AIM_TAG = "AimAssistTarget"    -- controller aim assist helps onto these

local THINK_EVERY = 0.15
local REPATH_EVERY = 1.0
local PATH_BUDGET = 6                -- routes being worked out at once, server-wide
local SYNC_EVERY = 1 / 15            -- state to clients, like a player's PuppetSync
local PLACE_EVERY = 0.1              -- the server's own copy of the body
local HISTORY_SECONDS = 1            -- for rewound hit boxes
local STEP_UP = 2.2                  -- the highest step it walks up

-- What a definition leaves out. Every field is optional.
local DEFAULTS = {
	health = 100,
	armor = 0,
	helmet = false,
	walkSpeed = 10,       -- roaming and searching
	runSpeed = 16,        -- chasing; or { min, max }, rolled per spawn
	sprintSpeed = 26,     -- breaking off for cover; past sv_maxspeed it plays the sprint
	weapons = {},         -- item classes; one picked at random per spawn
	carry = nil,          -- guns on its body, not in its hands (holsters, as a player's):
	                      -- { "Glock" }; nil: a pistol from its weapons on its hip when it
	                      -- holds a long gun; false: none
	melee = nil,          -- { damage, range, cooldown, windup } -- used when unarmed
	animations = nil,     -- { Idle/Walk/Sprint/Jump/Fall/Melee/Death = asset id } swaps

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
	switchSpread = 0.5,   -- firing, and switching to a new target: its aim error, for a moment,
	                      -- times 1 + this (a fresh sighting: 1 + 1.2)
	swingRate = 600,      -- degrees a second it swings its aim onto that new target
	trackLag = 0.12,      -- seconds its aim trails a moving target: the error grows with how
	                      -- fast the target crosses its view (sprinting past close up: wide;
	                      -- coming straight at it, or standing: none)
	headshotChance = 0.1,
	damageScale = 0.6,    -- of the weapon's damage
	npcDamageScale = nil, -- of the weapon's damage against another NPC; nil: damageScale
	burst = { 3, 6 },     -- automatic: rounds per burst
	burstPause = { 0.35, 0.8 },
	pistolPace = { 0.28, 0.55 }, -- semi-automatic: seconds between shots

	alertRadius = 60,     -- studs its call reaches: its own side learns what it saw; 0 keeps quiet
	retreatRange = 8,     -- studs: armed, with a gunman this close, it sprints for safer ground; 0 never
	kiteRange = 18,       -- studs: armed, with something that fights at arm's length (a zed)
	-- HOW AN ARMED ONE FIGHTS beyond aiming and firing (NPCTactics):
	protects = nil,       -- true: of what it sees, one at a friend's back first (a downed one's above all)
	knife = nil,          -- { damage, range, cooldown, time, push, model }: one on top of it gets the knife
	grenades = nil,       -- { count, item | kind, crowd, min, max, cooldown }: one into a crowd
	swapGuns = nil,       -- false: never draws the gun it carries when its magazine runs dry up close
	topUp = nil,          -- false: never reloads early while it is quiet
	                      -- closer than this, it backs off from it, still firing; 0 never
	crouchRange = 60,     -- studs: armed, fighting from further than this, it may crouch to shoot; 0 never
	crouchChance = 0.6,   -- how often it does, each time it settles its stance
	crouchSpread = 0.6,   -- its aim error crouched, times
	crouchDrop = 1.3,     -- studs the body sinks crouched (the crouch pose's bent legs)
	inspectEvery = { 20, 45 }, -- seconds between looking its weapon over on its rounds; false never

	roam = 30,            -- studs from its spawn it strolls; 0 stands guard
	leash = nil,          -- studs from its spawn it strays out of a fight; nil: anywhere
	team = nil,           -- a Team name; players on it are friends
	sides = nil,          -- true: friend or foe by team alone, NPCs too, whatever their kind:
	                      -- its own team's are friends, everyone else is not (Glacier.SideOf:
	                      -- on "FFA", everyone). The Multiplayer pack's bots
	strafe = nil,         -- { every = { 1.5, 3.5 }, far = { 3, 7 } }: its side-steps as it shoots
	hostile = true,       -- false: only fights whoever hurt it (players; `hunts` still hunts)
	faction = nil,        -- what it is, to other NPCs: "human", "zombie", ...
	hunts = nil,          -- NPC factions it fights on sight, as it does players: { "zombie" }
	                      -- (left out: what its faction hunts in FACTION_HUNTS)
	swims = true,         -- swims: in deep water it floats with its head out, at sv_swimspeed
	                      -- of its pace, and climbs out at a bank. false: keeps out of water
	                      -- (one spawned in it swims all the same)
	look = nil,           -- { shirt, pants, tshirt, face, hair, accessories, skin, avatar, picture, eyes } (above)
	rig = nil,            -- a body model of its own: a name in ServerStorage.NPCRigs (a pack's
	                      -- NPCs/Rigs) or a Model. R6-shaped (GlacierModules.NPCRig); worn as it
	                      -- is -- its look is not put on it. nil: the players' body
	corpseTime = nil,     -- seconds the body lies; nil: sv_npc_corpsetime
	deathEffect = nil,    -- "shatter": it breaks like glass on every screen when it dies (no
	                      -- ragdoll, no blood pool) -- give it a short corpseTime
	bloodColor = nil,     -- a Color3: what its hits throw (ice, oil...); nil: blood
	breath = nil,         -- whether its breath shows in the cold (Player/Breath); nil: unless its
	                      -- faction is "zombie" (the dead have none)
	agentRadius = 1.8,    -- the width pathfinding plans for
	jumps = true,         -- false: never jumps -- walks up steps (STEP_UP) and no higher; its routes leave jumps out
	drops = 0,            -- studs it drops, over a rail or off a ledge, to land by whoever it is after
	                      -- when that is quicker than its way round; 0: never
	runAnimAt = nil,      -- studs/s: at this pace or over it plays its run (Sprint) instead of Walk; nil: past sv_maxspeed
	walkPace = nil,       -- studs/s its Walk is made for (plays at 1 there); nil: sv_maxspeed
	runPace = nil,        -- studs/s its run (Sprint) is made for; nil: sv_sprintspeed
	sounds = nil,         -- { melee, alert, death = SoundKeys key } -- a gun brings its own;
	                      -- death: the "death" key unless set (false: none)
	build = nil,          -- function(puppet, npc), after it is built
	onSpawn = nil,        -- function(npc)
	onDeath = nil,        -- function(npc, killer)
	dropWeapon = nil,     -- false: its gun is not left as a pickup (its onDeath drops its own)
}

local defs = {}    -- [lower name] = def (defaults filled)
local live = {}    -- [puppet] = npc
-- A kind's own mind (A KIND'S OWN MIND, below): its behaviour modules.
local Behaviors = { FOLDER = "NPCBehaviors", cache = {}, warned = {} }
local nextId = 0

local folder = workspace:FindFirstChild("NPCs")
if not folder then
	folder = Instance.new("Folder")
	folder.Name = "NPCs"
	folder.Parent = workspace
end

local NPCSync = Instance.new("UnreliableRemoteEvent")
NPCSync.Name = "NPCSync"
NPCSync.Parent = ReplicatedStorage:WaitForChild("GlacierRemotes")
local NPCAnim = Instance.new("RemoteEvent")
NPCAnim.Name = "NPCAnim"
NPCAnim.Parent = ReplicatedStorage:WaitForChild("GlacierRemotes")
-- A body's death, for every client to lay it down (PlayerLifecycleServer
-- makes it too; whichever runs first).
local BodyDied = Glacier.EnsureRemote("BodyDied", "RemoteEvent")

-- Routes go through players' hulls: the server's copy of one stands
-- wherever that player spawned (the client moves its own).
local function passThrough(inst)
	if inst:FindFirstChildOfClass("PathfindingModifier") then return end
	local m = Instance.new("PathfindingModifier")
	m.PassThrough = true
	m.Parent = inst
end
-- BODIES ARE NOT WALLS to the route planner, as they are not to an NPC's
-- feet (solid, below): every part of every NPC's body -- alive, and lying
-- dead until it is buried -- every player's hull and the body on it, and
-- everything on the floor (WeaponDrops, a pack's GlacierLoose folders) is
-- planned through like air. Else the pathfinder walls each one in: a
-- zombie in a doorway shuts the door to the rest, and every step one takes
-- across another's route sets that one routing again (path.Blocked).
local passWatched = setmetatable({}, { __mode = "k" })
local function passAll(root)
	if passWatched[root] then return end
	passWatched[root] = true
	if root:IsA("BasePart") then passThrough(root) end
	for _, d in ipairs(root:GetDescendants()) do
		if d:IsA("BasePart") then passThrough(d) end
	end
	root.DescendantAdded:Connect(function(d)
		if d:IsA("BasePart") then passThrough(d) end
	end)
end
local function maybeHull(child)
	if child:IsA("BasePart") and child.Name:match("^%-?%d+RawBody$") then
		passAll(child)
	elseif child.Name == "WeaponDrops" or child:GetAttribute("GlacierLoose") == true then
		passAll(child)
	end
end
workspace.ChildAdded:Connect(maybeHull)
for _, child in ipairs(workspace:GetChildren()) do
	maybeHull(child)
	-- A pack's folder marked loose after it was made.
	child:GetAttributeChangedSignal("GlacierLoose"):Connect(function() maybeHull(child) end)
end
-- Every NPC, alive or dead (the NPCs folder).
passAll(folder)

local function weaponServer() return Registry.WeaponServer end
local function lifecycle() return Registry.Lifecycle end

local function rand(lo, hi) return lo + math.random() * (hi - lo) end
local function pick(range)
	if type(range) == "table" then return rand(range[1], range[2] or range[1]) end
	return range
end
local function flat(v) return Vector3.new(v.X, 0, v.Z) end
local function yawCF(yaw) return CFrame.Angles(0, yaw, 0) end

-- WATER (ReplicatedStorage.GlacierModules.Water). A spot is WET when water reaches the
-- knee of something standing there. An NPC from dry land is LAND-BOUND: it
-- never walks into wet ground (moveBody), its routes refuse water (travelTo,
-- the pathfinder's "Water" cost), and a goal in the water becomes the
-- nearest dry ground on the way to it (dryGoal) -- the shore.
local function wet(feet)
	return Water.Contains(feet + Vector3.new(0, 1, 0))
end
local function landBound(npc)
	return npc.def.swims == false and not npc.homeWet
end

-- SWIMMING: water up to its chest. It floats with its head and shoulders
-- out (FLOAT_AT of its height under the surface), no gravity, at
-- sv_swimspeed of its pace, and climbs out onto a bank up to WATER_STEP
-- over its feet. Where its feet are on the bottom it wades instead.
local FLOAT_AT = 0.62
local WATER_STEP = 4.2

local function surfaceAbove(point)
	local part = Water.PartAt(point)
	if part then return part.Position.Y + part.Size.Y / 2 end
	local y = point.Y
	for _ = 1, 80 do
		y += 0.5
		if not Water.Contains(Vector3.new(point.X, y, point.Z)) then return y end
	end
	return y
end

-- The water's surface over it, while its chest is under; else nil.
local function swimSurface(npc, feet)
	if npc.def.swims == false and not npc.homeWet then return nil end
	local chest = feet + Vector3.new(0, npc.hullSize.Y * 0.55, 0)
	if not Water.Contains(chest) then return nil end
	return surfaceAbove(chest)
end

-- How high its root stands over its feet: lower as it crouches.
local function rootHeight(npc)
	return npc.hip - (npc.crouchAmt or 0) * (tonumber(npc.def.crouchDrop) or 0)
end

-- CRAWLING (API.Crawl): face down, the root this far tipped over and this
-- high off the floor -- sent so, and rewound so, so its hit boxes lie too.
local CRAWL_TILT = 80
local CRAWL_HEIGHT = 0.8

--=====================================================================
-- DEFINITIONS
--=====================================================================

local API = {}
-- What a kind's own body model needs (GlacierModules.NPCRig). On API, not a
-- local: this script is at Lua's 200-local limit.
API.Rig = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("NPCRig"))
API.OnFeet = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("Footing")).STANDS

-- WHO HUNTS WHOM, for a kind that names its faction and not its `hunts`:
-- every human NPC goes for every zombie, of whatever kind, and every zombie
-- for every human -- a new kind only has to say which it is.
local FACTION_HUNTS = {
	human = { "zombie" },
	zombie = { "human" },
}
API.FACTION_HUNTS = FACTION_HUNTS

function API.Define(name, def)
	if type(name) ~= "string" or name == "" or type(def) ~= "table" then
		return false, "Define(name, def)"
	end
	local full = { name = name }
	for k, v in pairs(DEFAULTS) do full[k] = v end
	for k, v in pairs(def) do full[k] = v end
	-- `wander` was this field's first name.
	if def.roam == nil and def.wander ~= nil then full.roam = def.wander end
	if full.hunts == nil and full.faction ~= nil then full.hunts = FACTION_HUNTS[full.faction] end
	defs[name:lower()] = full
	API.PublishKinds()
	return true
end

-- The kinds there are, for screens that list them (the mod menu): those
-- defined, and those made in Dev Tools (API.Kinds, below).
function API.PublishKinds()
	local names = {}
	for _, def in ipairs(API.Kinds and API.Kinds() or {}) do table.insert(names, def.name:lower()) end
	if not API.Kinds then
		for kind in pairs(defs) do table.insert(names, kind) end
	end
	table.sort(names)
	pcall(function() ReplicatedStorage:SetAttribute("GlacierNPCKinds", table.concat(names, ",")) end)
end

--=====================================================================
-- A KIND'S SETTINGS (Glacier Dev Tools' NPCs tab)
--=====================================================================
-- Its Configuration's attributes laid over the definition: a fresh copy
-- whenever they change, the same one while they do not (so the NPCs of a
-- kind share it). Read at every spawn, so a change shows on the next one.

local FIELD_BY_ATTR = {}
for _, f in ipairs(KindFields.fields) do FIELD_BY_ATTR[f.attr] = f end


-- Its Configuration, or nil: ServerStorage.NPCKinds/<kind>, any case.
local function kindSettings(name)
	local folder = ServerStorage:FindFirstChild(KindFields.FOLDER)
	if not folder then return nil end
	local lower = string.lower(name)
	for _, child in ipairs(folder:GetChildren()) do
		if child:IsA("Configuration") and string.lower(child.Name) == lower then return child end
	end
	return nil
end

local function isSet(v)
	return v ~= nil and not (type(v) == "string" and v:match("^%s*$"))
end

local function trim(s) return (tostring(s):gsub("^%s+", ""):gsub("%s+$", "")) end

local function splitList(text)
	local out = {}
	for piece in string.gmatch(tostring(text), "[^,;]+") do
		local item = trim(piece)
		if item ~= "" then table.insert(out, item) end
	end
	return out
end

local function signature(attrs)
	local keys = {}
	for k in pairs(attrs) do table.insert(keys, k) end
	table.sort(keys)
	local parts = {}
	for _, k in ipairs(keys) do table.insert(parts, k .. "=" .. tostring(attrs[k])) end
	return table.concat(parts, "\n")
end

local merged = setmetatable({}, { __mode = "k" })   -- [definition] = { sig, def }

local function withSettings(base)
	local cfg = kindSettings(base.name)
	if not cfg then return base end
	local attrs = cfg:GetAttributes()
	local sig = signature(attrs)
	local cached = merged[base]
	if cached and cached.sig == sig then return cached.def end

	local def = table.clone(base)
	local unarmed = false
	for attr, value in pairs(attrs) do
		local f = FIELD_BY_ATTR[attr]
		if f and isSet(value) and not NPCLook.KEYS[attr] then
			if attr == "MeleeDamage" then
				local n = tonumber(value)
				if n then
					local m = type(def.melee) == "table" and table.clone(def.melee) or { range = 3.2, cooldown = 1.1, windup = 0.3 }
					m.damage = n
					def.melee = m
				end
			elseif attr == "Weapons" then
				local list = splitList(value)
				if #list == 1 and list[1]:lower() == "none" then list = {} end
				def.weapons = list
				unarmed = #list == 0
			elseif attr == "Carry" then
				local list = splitList(value)
				if #list == 1 and list[1]:lower() == "none" then
					def.carry = false
				else
					def.carry = list
				end
			elseif attr == "Faction" then
				def.faction = trim(value):lower()
			elseif attr == "TargetFactions" then
				local list = {}
				for _, item in ipairs(splitList(value)) do
					item = item:lower()
					if item == "none" then list = {} break end
					table.insert(list, item)
				end
				def.hunts = list
			elseif f.type == "number" then
				local n = tonumber(value)
				if n then def[f.def] = n end
			elseif f.type == "boolean" then
				if type(value) == "boolean" then def[f.def] = value end
			elseif f.def then
				def[f.def] = trim(value)
			end
		end
	end
	-- A new faction, and nothing said about whom it hunts: what that faction does.
	if def.faction ~= base.faction and not isSet(attrs.TargetFactions) then
		def.hunts = FACTION_HUNTS[def.faction]
	end
	-- Unarmed with no blow of its own: a plain one, so it still fights.
	if unarmed and type(def.melee) ~= "table" then
		def.melee = { damage = 20, range = 3.2, cooldown = 1.1, windup = 0.3 }
	end
	def.look = NPCLook.FromAttributes(attrs, base.look)

	merged[base] = { sig = sig, def = def }
	return def
end

API.KindSettings = kindSettings

-- A KIND MADE IN DEV TOOLS, with no code: a Configuration in
-- ServerStorage.NPCKinds that no script's DefineNPC names, whose BaseKind
-- names one that is (zed, soldier, zombie...). It is that kind under its own
-- name -- its own settings laid over as ever (a body model, a behaviour, a
-- look, speeds...). Made when first asked for; again if BaseKind changes.
-- It keeps the base kind's behaviour unless it has one of its own: its
-- settings' Behaviour, or a module named after it.
API.madeKinds = {}   -- [lower name] = { base, def } (internal)
function API.MadeKind(name)
	local lower = string.lower(tostring(name))
	local cfg = kindSettings(lower)
	local baseName = cfg and cfg:GetAttribute("BaseKind")
	if type(baseName) ~= "string" or not baseName:match("%S") then return nil end
	local base = defs[string.lower(trim(baseName))]
	if not base or string.lower(base.name) == lower then return nil end
	local made = API.madeKinds[lower]
	if made and made.base == base and made.def.name == cfg.Name then return made.def end
	local def = table.clone(base)
	def.name = cfg.Name
	def.displayName = nil
	def.madeFrom = base.name
	local own = ServerStorage:FindFirstChild(Behaviors.FOLDER)
	for _, child in ipairs(own and own:GetChildren() or {}) do
		if child:IsA("ModuleScript") and string.lower(child.Name) == lower then def.behavior = nil break end
	end
	API.madeKinds[lower] = { base = base, def = def }
	return def
end

-- Every kind there is: the defined, and the made (above).
function API.Kinds()
	local out = {}
	for _, def in pairs(defs) do table.insert(out, def) end
	local folder = ServerStorage:FindFirstChild(KindFields.FOLDER)
	for _, cfg in ipairs(folder and folder:GetChildren() or {}) do
		if cfg:IsA("Configuration") and not defs[string.lower(cfg.Name)] then
			local def = API.MadeKind(cfg.Name)
			if def then table.insert(out, def) end
		end
	end
	return out
end

-- The kind's definition, with its settings (above) laid over it.
function API.Defined(name)
	if type(name) ~= "string" then return nil end
	local base = defs[name:lower()] or API.MadeKind(name)
	if not base then return nil end
	return withSettings(base)
end

-- A made kind shows up in the lists as soon as its settings are in (a pack
-- installs them, or Dev Tools makes one mid-test).
do
	local function watch(folder)
		folder.ChildAdded:Connect(function() task.defer(API.PublishKinds) end)
		folder.ChildRemoved:Connect(function() task.defer(API.PublishKinds) end)
		task.defer(API.PublishKinds)
	end
	local existing = ServerStorage:FindFirstChild(KindFields.FOLDER)
	if existing then watch(existing) end
	ServerStorage.ChildAdded:Connect(function(child)
		if child.Name == KindFields.FOLDER and child:IsA("Folder") then watch(child) end
	end)
end

-- A KIND'S OWN BODY (def.rig): a Model, or the name of one in
-- ServerStorage.NPCRigs (a pack's NPCs/Rigs, installed there). nil: the
-- players' body. One missing only what can be made (joints, a root, a grip,
-- welds: API.Rig.Fix) is built from a put-right copy; one that is not
-- R6-shaped at all (API.Rig.Check) is warned about once and passed over.
API.rigReady = setmetatable({}, { __mode = "k" })   -- [model] = the copy spawns are built from (internal)
function API.RigOf(def)
	local want = def and def.rig
	local model = nil
	if typeof(want) == "Instance" then
		model = want:IsA("Model") and want or nil
	elseif type(want) == "string" and want:match("%S") then
		local folder = ServerStorage:FindFirstChild(API.Rig.FOLDER)
		local lower = string.lower(trim(want))
		for _, child in ipairs(folder and folder:GetChildren() or {}) do
			if child:IsA("Model") and string.lower(child.Name) == lower then model = child break end
		end
		if not model then
			if not Behaviors.warned["rig " .. lower] then
				Behaviors.warned["rig " .. lower] = true
				warn(("[NPC] %s's body model '%s' is not in ServerStorage.%s -- it gets the players' body")
					:format(tostring(def.name), want, API.Rig.FOLDER))
			end
			return nil
		end
	end
	if not model then return nil end
	local rigReady = API.rigReady
	if rigReady[model] ~= nil then return rigReady[model] or nil end
	local problems = API.Rig.Check(model)
	if not API.Rig.Ready(model) then
		local first = nil
		for _, p in ipairs(problems) do
			if not p.fixable then first = p break end
		end
		warn(("[NPC] %s's body model %s can't be used (%s) -- it gets the players' body. Dev Tools' NPCs tab puts it right.")
			:format(tostring(def.name), model.Name, first and first.text or "?"))
		rigReady[model] = false
		return nil
	end
	local use = model
	if #problems > 0 then
		local was = model.Archivable
		model.Archivable = true
		use = model:Clone()
		model.Archivable = was
		API.Rig.Fix(use)
	end
	rigReady[model] = use
	return use
end

--=====================================================================
-- THE BODY
--=====================================================================

-- The gun in its right hand, exactly as a player's body holds one.
-- THE ROUND IT SHOWS (ReplicatedStorage.GlacierModules.LoadedRound): a fired rocket gone
-- from its launcher until it has reloaded, on every screen.
local LoadedRound = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("LoadedRound"))
local function setRound(npc, loaded)
	local holding = npc.model and npc.model:FindFirstChild("Holding")
	if holding and holding:GetAttribute("RoundPart") then holding:SetAttribute("RoundLoaded", loaded) end
end

local function attachWeapon(puppet, class)
	local template = class and ItemRegistry.Model(class)
	local arm = puppet:FindFirstChild("Right Arm")
	if not (template and arm) then return nil end
	-- The gun it had before, gone (a new one handed over: API.Arm).
	for _, old in ipairs(puppet:GetChildren()) do
		if old.Name == "Holding" and old:GetAttribute("IsEquippedWeapon") == true then old:Destroy() end
	end
	-- Any grip joint left from a weapon before (it hangs off the arm).
	for _, joint in ipairs(arm:GetChildren()) do
		if joint.Name == "WeaponGrip" and joint:IsA("JointInstance") then joint:Destroy() end
	end

	local weapon = template:Clone()
	weapon.Name = "Holding"
	weapon:SetAttribute("IsEquippedWeapon", true)
	weapon:SetAttribute("WeaponClass", class)   -- for weapon_bodyoffset, live
	ItemRegistry.MarkBodyOffsets(weapon, class)   -- its arms move by them (LookPose)
	for _, d in ipairs(weapon:GetDescendants()) do
		if d:IsA("BasePart") then
			d.CanCollide = false
			d.CanQuery = false
			d.CanTouch = false
			d.Massless = true
		elseif d:IsA("LuaSourceContainer") then
			d:Destroy()
		end
	end

	local handle = ItemRegistry.HandleOf(weapon)
	if not handle then weapon:Destroy() return nil end
	-- Its moving pieces where they were built (ItemRegistry.RestAsBuilt),
	-- and held still unless it has body animations of its own
	-- (ItemRegistry.BodyAnimatesGun): its grip a Weld, its pieces welded.
	ItemRegistry.RestAsBuilt(weapon)
	local animates = ItemRegistry.BodyAnimatesGun(class)
	if not animates then ItemRegistry.WeldAsBuilt(weapon, handle) end
	ItemRegistry.HoldTogether(weapon, handle)

	local armGrip = arm:FindFirstChild("RightGripAttachment")
	local grip = Instance.new(animates and "Motor6D" or "Weld")
	grip.Name = "WeaponGrip"
	grip.Part0 = arm
	grip.Part1 = handle
	grip.C0 = armGrip and armGrip.CFrame or (CFrame.new(0, -1, 0) * CFrame.Angles(-math.pi / 2, 0, 0))
	grip.C1 = ItemRegistry.GripFor(class, handle, grip.C0, "puppet")
	grip.Parent = arm
	weapon.Parent = puppet
	-- Its visible round, loaded to start with (setRound hides it when fired).
	local roundCfg = LoadedRound.Of(ItemRegistry.Stats(class))
	if roundCfg then
		weapon:SetAttribute("RoundPart", roundCfg.part)
		weapon:SetAttribute("RoundLoaded", true)
		CollectionService:AddTag(weapon, LoadedRound.TAG)
	end
	return weapon
end

-- How far the root stands above the feet, read off the rig at rest.
local function hipOf(puppet)
	-- Any shape: its lowest point, whatever that is (a paw, a tail).
	if puppet:GetAttribute("FreeBody") == true then
		return math.clamp(API.Rig.Hip(puppet) or 3, 0.5, 12)
	end
	local root = puppet.PrimaryPart
	local lowest = nil
	for _, name in ipairs({ "Left Leg", "Right Leg", "LeftFoot", "RightFoot" }) do
		local part = puppet:FindFirstChild(name)
		if part and part:IsA("BasePart") then
			local bottom = part.Position.Y - part.Size.Y / 2
			lowest = lowest and math.min(lowest, bottom) or bottom
		end
	end
	if not (root and lowest) then return 3 end
	return math.clamp(root.Position.Y - lowest, 1, 12)   -- a tall body of its own: long legs
end

-- ITS LOOK (a kind's `look`, from its settings or its definition), put on
-- the way a player's avatar is put on theirs: a HumanoidDescription
-- (ReplicatedStorage.GlacierModules.NPCLook) applied on the server, so every client sees the
-- same. Where a field holds several, this one gets one at random; `otherwise`,
-- another look, is worn if the avatar cannot be had. Run after
-- it is spawned (it waits on the web); usually nobody is looking then --
-- spawners wait until nobody is.
--
-- ONE THAT COMES BACK (def.wardrobe, a table its spawner keeps for it: a
-- multiplayer bot, life after life) is copied from how it stood the first time,
-- dressed: putting a look on has every screen build the body again, and with a
-- match of them dying and coming back that never stopped.
local avatars = {}       -- [userId] = HumanoidDescription | false
API.Skins = require(script.Parent:WaitForChild("Skins"))   -- the R15 body over it (avi_r15)
API.WornMarks = require(script.Parent:WaitForChild("WornMarks"))   -- tails, ears and what is in its hand, for screens to see to
API.dressAt = 0          -- when the next may start: a few that come together, frames apart
local warnedLook = {}

local function lookWarn(npc, text)
	local key = npc.name .. text
	if warnedLook[key] then return end
	warnedLook[key] = true
	warn(("[NPC] %s's look: %s"):format(npc.name, text))
end

local function dress(npc, look)
	local puppet = npc.model
	local hum = puppet and puppet:FindFirstChildOfClass("Humanoid")
	if not hum then return end

	local at = math.max(os.clock(), API.dressAt)
	API.dressAt = at + 0.05
	while os.clock() < at do task.wait() end

	local desc, whole = nil, true
	local userId = tonumber(NPCLook.Pick(look.avatar))
	if userId then
		local cached = avatars[userId]
		if cached == nil then
			local ok, d = pcall(Players.GetHumanoidDescriptionFromUserIdAsync, Players, userId)
			cached = (ok and d) or false
			avatars[userId] = cached
			-- (Roblox not answering: asked again, for the next one.)
			if not cached then task.delay(60, function() if not avatars[userId] then avatars[userId] = nil end end) end
			if not ok then lookWarn(npc, ("no avatar for user %d: %s"):format(userId, tostring(d))) end
		end
		whole = cached ~= false
		if cached then desc = cached:Clone() elseif type(look.otherwise) == "table" then look = look.otherwise end
	end
	if not desc then
		local ok, d = pcall(hum.GetAppliedDescription, hum)
		desc = (ok and d) or Instance.new("HumanoidDescription")
	end

	NPCLook.Apply(look, desc)

	if not (npc.alive and puppet.Parent) then return end
	local ok, err = pcall(hum.ApplyDescription, hum, desc)
	if not ok then
		lookWarn(npc, tostring(err))
		return
	end
	API.WornMarks.Mark(puppet)
	-- What it put on is for looking at: no collisions, no weight, no muffling.
	for _, d in ipairs(puppet:GetDescendants()) do
		if d:IsA("BasePart") and d:FindFirstAncestorOfClass("Accessory") then
			d.CanCollide = false
			d.CanTouch = false
			d.Massless = true
			pcall(function() d.AudioCanCollide = false end)
		end
	end
	-- Its gun back in its hand, if putting the look on rebuilt the arm.
	if npc.weapon then
		local arm = puppet:FindFirstChild("Right Arm")
		local holding = puppet:FindFirstChild("Holding")
		if not (arm and arm:FindFirstChild("WeaponGrip") and holding) then
			if holding then holding:Destroy() end
			attachWeapon(puppet, npc.weapon)
		end
	end
	npc.wearing = desc
	return whole       -- (false: not as it should be; another time, perhaps)
end

-- How it stands, dressed: the body alone, with nothing in its hands or on its
-- belt and nothing said of this life (born: what a new body says of itself).
function API.Pattern(puppet, born)
	local was = puppet.Archivable
	puppet.Archivable = true
	local copy = puppet:Clone()
	puppet.Archivable = was
	if not copy then return nil end
	for _, d in ipairs(copy:GetDescendants()) do
		if d.Name == "Holding" or d:GetAttribute("BodyGear") ~= nil or (d.Name == "WeaponGrip" and d:IsA("JointInstance")) then d:Destroy() end
	end
	for name in pairs(copy:GetAttributes()) do
		if born[name] == nil then copy:SetAttribute(name, nil) end
	end
	for _, tag in ipairs(CollectionService:GetTags(copy)) do CollectionService:RemoveTag(copy, tag) end
	return copy
end

--=====================================================================
-- SOUND
--=====================================================================

-- A sound at a place, for everyone close enough to hear it, through the
-- same relay players' gunshots use.
local function soundAt(key, position)
	Glacier.SoundKeyAt(key, position)
end
-- ... and one of its voice: higher, for fun (GlacierModules/BodyFun).
local function voiceAt(key, position)
	local high = tonumber(workspace:GetAttribute("Fun_voices"))
	Glacier.SoundKeyAt(key, position, high and high * (0.96 + math.random() * 0.08) or nil)
end

-- The gun's own (its netKey, or the key its own sound is given:
-- SoundKeys.NetKeyFor), as a player firing it is heard.
local function weaponSoundKey(stats, kind)
	local key = SoundKeys.NetKeyFor(stats, kind)
	if key then return key end
	if kind == "Fire" then return "fire_default" end
	return nil
end

--=====================================================================
-- SENSES
--=====================================================================

-- A TARGET IS A PLAYER OR AN NPC. An NPC fights the NPC factions its kind
-- `hunts` exactly as it fights players -- spotted, chased, shot or clawed:
-- human soldiers hunt zombies of every kind, and zombies hunt humans.
local function npcOf(who)
	return typeof(who) == "Instance" and live[who] or nil
end

local function isPlayer(who)
	return typeof(who) == "Instance" and who:IsA("Player")
end

-- "all" in `hunts`: every NPC that is not a friend (friendOf), faction or not.
local function huntsFaction(npc, faction)
	local hunts = npc.def.hunts
	if type(hunts) ~= "table" then return false end
	for _, f in ipairs(hunts) do
		if f == "all" or (faction ~= nil and f == faction) then return true end
	end
	return false
end

-- LEFT BE FOR A MOMENT: a player (or an NPC's puppet) whose NPCGraceUntil
-- attribute -- in GameClock.Shared() -- is still to come is nobody's target
-- until then: just revived (Zombies), say, and given a moment to get clear.
local function graced(who)
	if typeof(who) ~= "Instance" then return false end
	-- Left be outright (the mod menu's AI Ignores: NPCIgnore), or every
	-- player while ai_ignoreplayers is on -- dropped even when already the
	-- target, not just never picked.
	if who:GetAttribute("NPCIgnore") == true then return true end
	if Config.Values.ai_ignoreplayers and who:IsA("Player") then return true end
	local untilAt = who:GetAttribute("NPCGraceUntil")
	return type(untilAt) == "number" and untilAt > GameClock.Shared()
end

-- Alive and STANDING: one down in a last stand (Health: Downed) is no
-- target -- zombies leave a downed player be, as Call of Duty's do.
local function targetAlive(who)
	if graced(who) then return false end
	local other = npcOf(who)
	if other then
		return other.alive == true and who:GetAttribute("Dead") ~= true and who:GetAttribute("Downed") ~= true
	end
	if not (isPlayer(who) and Glacier.IsAlive(who)) then return false end
	if who:GetAttribute("Downed") == true then return false end
	local puppet = Glacier.PuppetOf(who)
	return not (puppet and puppet:GetAttribute("Downed") == true)
end

-- A player on its team, or an NPC of its own kind or its own faction.
local function friendOf(npc, who)
	local other = npcOf(who)
	if npc.def.sides then return other == npc or Glacier.SameSide(npc.model, who) end
	if other then
		return other == npc or other.name == npc.name
			or (npc.def.faction ~= nil and other.def.faction == npc.def.faction)
	end
	if not isPlayer(who) then return true end
	local team = npc.def.team
	return team ~= nil and who.Team ~= nil and who.Team.Name == team
end

local function wants(npc, who)
	-- An arena's (spawned with ignorePlayers): players are not its business.
	if npc.ignorePlayers and isPlayer(who) then return false end
	local grudge = npc.grudge ~= nil and npc.grudge[who] == true
	local other = npcOf(who)
	if other then return grudge or npc.def.sides == true or huntsFaction(npc, other.def.faction) end
	return npc.def.hostile ~= false or grudge
end

-- SPARED (API.Spare: a game mode's): one it leaves be, whatever -- never its
-- target, not even after it is hurt by it.
local function spared(npc, who)
	return npc.spare ~= nil and npc.spare[who] == true
end

-- Who it could fight: every player (unless ai_ignoreplayers), every living
-- NPC of a faction it hunts, and any other NPC that has hurt it -- less any
-- it has been told to spare.
local function candidates(npc)
	local out = {}
	if not Config.Values.ai_ignoreplayers and not npc.ignorePlayers then
		-- Not one the mod menu has made Invisible.
		for _, plr in ipairs(Players:GetPlayers()) do
			if plr:GetAttribute("Invisible") ~= true and not graced(plr) then table.insert(out, plr) end
		end
	end
	local grudge = npc.grudge
	local sides = npc.def.sides == true
	if sides or type(npc.def.hunts) == "table" or grudge ~= nil then
		for puppet, other in pairs(live) do
			if other ~= npc and other.alive and not friendOf(npc, puppet) and not spared(npc, puppet) and not graced(puppet)
				and (sides or huntsFaction(npc, other.def.faction) or (grudge ~= nil and grudge[puppet] == true)) then
				table.insert(out, puppet)
			end
		end
	end
	return out
end

-- Hurting one: a player through the facade, an NPC's puppet directly.
local function hurt(who, amount, opts)
	if npcOf(who) then return Health.Damage(who, amount, opts) end
	return Glacier.Damage(who, amount, opts)
end

-- Where to shoot a target: their chest (or head). A player's from the boxes
-- the server tests shots against -- so a crouched player is aimed at
-- crouched; an NPC's from where it stands now.
local function aimPointOf(plr, head)
	local other = npcOf(plr)
	if other then
		if other.crawling then
			-- CRAWLING (API.Crawl): face down, its torso a stud off the
			-- floor and its head out in front -- where its hit boxes lie
			-- (rootCF), not where a standing one's would be.
			local cf = CFrame.new(other.pos + Vector3.new(0, CRAWL_HEIGHT, 0)) * yawCF(other.yaw)
				* CFrame.Angles(math.rad(-CRAWL_TILT), 0, 0)
			return head and (cf * Vector3.new(0, 1.5, 0)) or cf.Position
		end
		local root = other.pos + Vector3.new(0, rootHeight(other), 0)
		return head and (root + Vector3.new(0, 1.5, 0)) or root
	end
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

-- How a target is moving: feet, speed, crouched, grounded.
local function motionOf(plr)
	local other = npcOf(plr)
	if other then
		return other.pos, flat(other.vel or Vector3.zero).Magnitude, other.crouched == true, other.grounded ~= false
	end
	local ws = weaponServer()
	if ws and ws.MotionNow then
		local pos, speed, crouched, grounded = ws.MotionNow(plr)
		if pos then return pos - Vector3.new(0, 3, 0), speed, crouched, grounded end
	end
	local puppet = Glacier.PuppetOf(plr)
	if not puppet then return nil end
	return puppet:GetPivot().Position - Vector3.new(0, 3, 0), 0, false, true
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

-- Rays that only meet what is solid (RespectCanCollide), past every
-- player's body (the server's hulls are stale, and a player is what is
-- being looked AT), the NPCs, effects and items on the floor. Rebuilt once
-- a frame.
local solidParams = RaycastParams.new()
solidParams.FilterType = Enum.RaycastFilterType.Exclude
solidParams.RespectCanCollide = true
solidParams.IgnoreWater = true   -- Terrain water is not a floor (Water)
-- The same, for overlap tests (HullCollision), as a player's movement makes.
local solidOverlap = OverlapParams.new()
solidOverlap.FilterType = Enum.RaycastFilterType.Exclude
solidOverlap.MaxParts = 16
pcall(function() solidOverlap.RespectCanCollide = true end)
-- Walking as players do: on boxes and brushes, not meshes and wedges --
-- and as an NPC: through player clips, stopped by NPC clips (MoveShapes).
local MoveShapes = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("MoveShapes"))
MoveShapes.ApplyNPC(solidParams)
MoveShapes.ApplyNPC(solidOverlap)
-- SEEING is not walking: a clip of either kind is no wall to the eye, and
-- a mesh is. The same things left out, in the default group.
local sightParams = RaycastParams.new()
sightParams.FilterType = Enum.RaycastFilterType.Exclude
sightParams.RespectCanCollide = true
sightParams.IgnoreWater = true
local solidAt = -1
local frameNo = 0          -- counted by the Heartbeat below

local function solid()
	if frameNo ~= solidAt then
		solidAt = frameNo
		MoveShapes.ApplyNPC(solidParams)
		MoveShapes.ApplyNPC(solidOverlap)
		-- Added one by one: a constructor with a nil in it (BulletFX never
		-- exists on the server) leaves a hole, and the filter stops there.
		local ignore = { folder }
		for _, name in ipairs({ "BulletFX", "WeaponDrops" }) do
			local f = workspace:FindFirstChild(name)
			if f then table.insert(ignore, f) end
		end
		-- A pack's loose things (a folder marked GlacierLoose: its drops).
		for _, f in ipairs(workspace:GetChildren()) do
			if f:GetAttribute("GlacierLoose") == true and f.Name ~= "WeaponDrops" then table.insert(ignore, f) end
		end
		for _, plr in ipairs(Players:GetPlayers()) do
			local body = Glacier.RawBody(plr)
			if body then table.insert(ignore, body) end
		end
		solidParams.FilterDescendantsInstances = ignore
		solidOverlap.FilterDescendantsInstances = ignore
		-- SEE-THROUGH (the SeeThrough tag: glass, a barricade's window): no
		-- wall to the eye, though it is one to the feet.
		local sightIgnore = table.clone(ignore)
		for _, inst in ipairs(CollectionService:GetTagged("SeeThrough")) do
			if inst:IsDescendantOf(workspace) then table.insert(sightIgnore, inst) end
		end
		sightParams.FilterDescendantsInstances = sightIgnore
	end
	return solidParams
end

local function solidOverlaps()
	solid()
	return solidOverlap
end

-- Nothing solid between the two points. (Only a hair's slack at the far
-- end: a wall is about a stud thick, so anything more and one standing
-- pressed to the far side of it was seen -- and shot at -- through it.)
local function clearLine(from, to)
	local delta = to - from
	if delta.Magnitude < 1e-3 then return true end
	solid()   -- (fills sightParams' filter)
	local hit = workspace:Raycast(from, delta, sightParams)
	return hit == nil or hit.Distance >= delta.Magnitude - 0.35
end

local function eyeOf(npc)
	if npc.downed then return npc.pos + Vector3.new(0, API.Downed.EYE, 0) end
	return npc.pos + Vector3.new(0, rootHeight(npc) + 1.5, 0)
end

local function facingOf(npc)
	return yawCF(npc.yaw).LookVector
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
	local facing = facingOf(npc)
	local half = npc.downed and 180 or def.fov / 2   -- (down, it looks all round itself)
	local alert = now < (npc.alertUntil or 0)
	npc.awareness = npc.awareness or setmetatable({}, { __mode = "k" })

	local best, bestPoint, bestScore = nil, nil, math.huge
	for _, plr in ipairs(candidates(npc)) do
		local aw = npc.awareness[plr] or 0
		local inView, heard = false, false
		local point = nil

		if wants(npc, plr) and targetAlive(plr) and not friendOf(npc, plr) then
			point = aimPointOf(plr, false)
			local feet, speed, crouched = motionOf(plr)
			-- UNDER THE SURFACE: someone with their head under water is not
			-- made out, or heard, from dry land. Dive, and it loses you.
			local headPt = point and aimPointOf(plr, true)
			if headPt and Water.Contains(headPt) and not wet(npc.pos) then point = nil end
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
					local feetDist = (feet - npc.pos).Magnitude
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
			-- At a friend's back comes first (NPCTactics: protects).
			if API.Tactics then score *= API.Tactics.Threat(npc, plr, point) end
			if score < bestScore then best, bestPoint, bestScore = plr, point, score end
		elseif inView and aw >= 0.35 and not npc.target then
			-- Suspicious: something is there. Turn to it.
			investigate(npc, point - Vector3.new(0, 1.5, 0), now, 4)
		end
	end
	if best then return best, bestPoint, (bestPoint - eye).Magnitude end
	return nil
end

-- OMNISCIENT SENSES: the closest living target -- a player, or an NPC of a
-- faction it hunts -- wherever they are. Closest by the way there (NPCWays),
-- not through the walls; one it has no way to only when there is nobody else.
-- (Under an order it is going elsewhere: whoever is nearest as it goes.)
local function perceiveAll(npc)
	local eye = eyeOf(npc)
	local best, bestScore = nil, math.huge
	local list = {}
	for _, plr in ipairs(candidates(npc)) do
		if wants(npc, plr) and targetAlive(plr) and not friendOf(npc, plr) then
			local point = aimPointOf(plr, false)
			if point then
				local dist = (point - eye).Magnitude
				local score = (plr == npc.target) and dist * 0.8 or dist
				local one = { who = plr, point = point }
				table.insert(list, one)
				if score < bestScore then best, bestScore = one, score end
			end
		end
	end
	if #list > 1 and not npc.order then
		for _, one in ipairs(list) do
			one.feet = API.FeetOf(one.who) or one.point - Vector3.new(0, 3, 0)
			one.straight = (one.feet - npc.pos).Magnitude
		end
		best = API.Ways:Choose(npc, list)
	end
	if best then return best.who, best.point, (best.point - eye).Magnitude end
	return nil
end

--=====================================================================
-- THE MOVER
--=====================================================================
-- What carries the hull, as a player's own movement carries theirs: towards
-- `moveTo` at `moveSpeed`, sliding along walls (a box swept from step height
-- up, so a step does not stop it), stepping up anything under STEP_UP,
-- held to the floor on the way down a slope, falling under sv_gravity off an
-- edge, and jumping with sv_jump_impulse when asked.
--
-- IN THE AIR, a player's air step (mv_airStep): anything less than
-- mv_airStepHeight above its feet is no wall, and it steps up onto it the
-- moment it is over it -- rising or falling -- rather than ending up with
-- its legs inside a ledge and pushed back off it. So a box it can just jump
-- onto, it gets onto. A jump carries it at its full pace towards where it
-- is going, and pressing into a face in the air does not cost it that pace.

-- How high an air step reaches (0: no air steps).
local function airStepHeight()
	if Config.Values.mv_airStep == false then return 0 end
	return math.max(tonumber(Config.Values.mv_airStepHeight) or 1.63, 0)
end

-- WHAT IT STANDS ON: the highest ground under ANY of its footprint, from
-- `lift` over its feet down to `below` under them -- a box hull, as a
-- player's is. So it is lifted onto a step the moment its leading edge is
-- over it (its legs never end up in the step, to be pushed back off it),
-- and on the way down it stays on the top until all of it is off the edge.
-- The cast starts just inside what the sweep found clear. Ground steeper
-- than about 72 degrees is no footing. Returns the hit, or nil.
local function footing(npc, pos, lift, below)
	local hull = npc.hullSize
	local from = lift + 0.13
	local plate = Vector3.new(math.max(hull.X - 0.1, 0.2), 0.05, math.max(hull.Z - 0.1, 0.2))
	local hit = workspace:Blockcast(CFrame.new(pos + Vector3.new(0, from, 0)), plate, Vector3.new(0, -(from + below), 0), solid())
	if hit and hit.Normal.Y > 0.3 then return hit end
	return nil
end

-- The hull from `bottom` studs over its feet to its top, swept by `delta`
-- and slid along what it meets. `clip`: take the velocity into a wall out
-- (on the ground; in the air it keeps it, still trying to get over).
local function sweep(npc, delta, bottom, clip)
	local hull = npc.hullSize
	local height = math.max(hull.Y - bottom - 0.1, 0.2)
	local size = Vector3.new(hull.X, height, hull.Z)
	local center = npc.pos + Vector3.new(0, bottom + height / 2, 0)
	local out = Vector3.zero
	local remaining = delta
	for bump = 1, 4 do
		if remaining.Magnitude < 1e-4 then break end
		local hit = workspace:Blockcast(CFrame.new(center + out), size, remaining, solid())
		-- Along a wall, the edge of its next panel or triangle is no wall.
		if hit and npc.slidOn and os.clock() - npc.slidAt < 0.2 then
			local at
			hit, at = HullCollision.PastSeam(hit, center + out, size, remaining, npc.slidOn, solid())
			out = at - center
		end
		if not hit then
			out += remaining
			break
		end
		-- The gap kept off the FACE, not along the way it goes (as Player/
		-- Physics): met at a shallow angle, a wall was left no gap at all,
		-- and the next panel of it standing a hair proud stopped them dead.
		local into = -hit.Normal:Dot(remaining.Unit)
		local back = into > 0.01 and HullCollision.SKIN / into or HullCollision.SKIN
		local move = remaining.Unit * math.max(hit.Distance - back, 0)
		out += move
		local n = flat(hit.Normal)
		if n.Magnitude < 1e-3 then break end
		n = n.Unit
		if into < 0.35 then npc.slidOn, npc.slidAt = n, os.clock() end
		-- The gap given back where the want of it stops them: along one
		-- triangle of a mesh, into the next a degree round (Player/Physics).
		local gap = hit.Distance * math.max(into, 0)
		if bump > 1 and move.Magnitude < 1e-3 and gap < HullCollision.SKIN * 0.5 then
			local off = n * (HullCollision.SKIN - gap)
			local met = workspace:Blockcast(CFrame.new(center + out), size, off, solid())
			out += met and n * (met.Distance * 0.5) or off
		end
		local left = remaining - move
		-- Round a corner it only clips, as a player goes (mv_cornerSlide),
		-- keeping its pace. (No way round: not looked for again at once.)
		if into > 0.5 and os.clock() >= (npc.cornerAt or 0) then
			local reach = math.clamp(tonumber(Config.Values.mv_cornerSlide) or 0.25, 0, 1)
			local side = HullCollision.WayRound(center + out, size, n, remaining, reach, solid())
			if side then
				out += side * math.min(left.Magnitude, reach)
				break
			end
			npc.cornerAt = os.clock() + 0.25
		end
		remaining = left - n * left:Dot(n)
		if clip then npc.vel -= n * math.min(npc.vel:Dot(n), 0) end
	end
	return out
end

-- THE CROWD. NPCs keep a little room between them (sv_npc_crowd), as a
-- horde does rather than a heap: each is steered off the others near it,
-- harder the closer they are, standing or walking. And none walks INTO a
-- player: it stops at their side -- so a cornered player is held there by
-- the horde, never shoved through the wall behind them. A side of their
-- COLLISION BOX, as theirs is of its own (BodyBox, Player/BodyBoxes). Where
-- the players are is looked up once a frame.
API.BodyBox = require(ReplicatedStorage.GlacierModules:WaitForChild("BodyBox"))
API.Conveyors = require(ReplicatedStorage.GlacierModules:WaitForChild("Conveyors"))
local crowdFrame, crowdPlayers = -1, {}

local function playersNow()
	if crowdFrame == frameNo then return crowdPlayers end
	crowdFrame = frameNo
	table.clear(crowdPlayers)
	for _, plr in ipairs(Players:GetPlayers()) do
		if targetAlive(plr) then
			local ws = weaponServer()
			local at, tall
			if ws and ws.BoxNow then at, tall = ws.BoxNow(plr) end
			if at == nil then
				local feet = motionOf(plr)
				at, tall = feet and feet + Vector3.new(0, 2.5, 0), 5
			end
			if at then table.insert(crowdPlayers, { at = at, up = tall / 2 }) end
		end
	end
	return crowdPlayers
end

local function radiusOf(npc)
	return math.max(npc.hullSize.X, npc.hullSize.Z) / 2
end

-- Off the others near it: added to where it wants to go.
-- (A behaviour's ai:Tune: crowd = how much of the gap, 0..1 -- a horde
-- hunting packs shoulder to shoulder; at a window it queues at full room.)
local function crowdPush(npc, desired)
	local tune = npc.tune
	local gap = (tonumber(Config.Values.sv_npc_crowd) or 1.2) * (tune and tonumber(tune.crowd) or 1)
	if gap <= 0 then return desired end
	local radius = radiusOf(npc)
	local push = Vector3.zero
	for _, other in pairs(live) do
		if other ~= npc and other.alive and math.abs(npc.pos.Y - other.pos.Y) < 4 then
			local away = flat(npc.pos - other.pos)
			local d = away.Magnitude
			local room = radius + radiusOf(other) + gap
			if d < room then
				-- Right on top of each other: apart by who came first.
				local dir = d > 1e-3 and away / d
					or Vector3.new(math.cos(npc.id * 2.4), 0, math.sin(npc.id * 2.4))
				push += dir * ((room - d) / room)
			end
		end
	end
	if push.Magnitude < 1e-3 then return desired end
	local pace = math.max(npc.moveSpeed or 0, 4)
	local out = desired + push * pace * 1.5 * (tune and tonumber(tune.push) or 1)
	if out.Magnitude > pace then out = out.Unit * pace end
	return out
end

-- Never closer to a player than their side; one already in them backs off.
local function keepOffPlayers(npc, delta, dt)
	local hull = npc.hullSize
	for _, box in ipairs(playersNow()) do
		if npc.pos.Y < box.at.Y + box.up and npc.pos.Y + hull.Y > box.at.Y - box.up then
			-- (A player's box is two studs wide; a little air between, but not
			-- so much that one in a narrow corridor can't squeeze by.)
			local x, z = API.BodyBox.Keep(npc.pos.X - box.at.X, npc.pos.Z - box.at.Z, delta.X, delta.Z,
				hull.X / 2 + 1.15, hull.Z / 2 + 1.15, 6 * dt, 0.25)
			delta = Vector3.new(x, 0, z)
		end
	end
	return delta
end

local function moveBody(npc, dt)
	local surface = swimSurface(npc, npc.pos)
	npc.swimming = surface ~= nil
	local swimPace = tonumber(Config.Values.sv_swimspeed) or 0.8
	local desired = Vector3.zero
	if npc.moveTo then
		local d = flat((npc.slip and npc.slip.at or npc.moveTo) - npc.pos)   -- (round a pole: API.Slip)
		local dist = d.Magnitude
		if dist > 0.15 then
			local pace = npc.moveSpeed * (npc.swimming and swimPace or 1)
			if npc.crawling then pace = math.min(pace, npc.crawlSpeed or 4) end
			desired = d.Unit * math.min(pace, dist / math.max(dt, 1e-3))
		end
	end
	if npc.grounded and not npc.downed then desired = crowdPush(npc, desired) end   -- (lying, it isn't shoved about)
	local accel = npc.grounded and 12 or (npc.swimming and 5 or 3)
	-- THROWN (API.Push): it flies on as it was thrown, a little air drag,
	-- not steering back toward where it was going.
	if npc.flung and not npc.grounded then accel = 0.4 end
	npc.vel = npc.vel:Lerp(desired, math.clamp(accel * dt, 0, 1))
	local delta = npc.vel * dt
	-- On a conveyor (GlacierModules/Conveyors): its pace on top of its own.
	if npc.belt then delta += npc.belt * dt end
	-- (Nor does one lying there slide away from whoever comes to revive it.)
	if not npc.downed then
		delta = keepOffPlayers(npc, Vector3.new(delta.X, 0, delta.Z), dt) + Vector3.new(0, delta.Y, 0)
	end
	-- Swimming, it reaches up onto a bank as a step (the air step, below).
	local lift = npc.swimming and WATER_STEP or (npc.grounded and STEP_UP or airStepHeight())
	if delta.Magnitude > 1e-4 then delta = sweep(npc, delta, lift + 0.1, npc.grounded) end
	local pos = npc.pos + delta

	-- THE AIR STEP: in the air, onto whatever the sweep let it pass over (it
	-- is under its feet + lift), across its whole footprint -- the moment
	-- any of it is over the edge, not once its middle is.
	if not npc.grounded and lift > 0 then
		local under = footing(npc, pos, lift, 0)
		if under and under.Position.Y > pos.Y + 0.01 then
			pos = Vector3.new(pos.X, under.Position.Y, pos.Z)
			if npc.vy < 0 then npc.vy = 0 end
		end
	end
	-- The water's edge: a land-bound NPC does not step from dry ground into
	-- wet. (Out of it, any way it likes.)
	if delta.Magnitude > 1e-4 and landBound(npc) and wet(pos) and not wet(npc.pos) then
		pos = npc.pos
		npc.vel = Vector3.zero
		npc.atShore = GameClock.Now()
	end

	if npc.jump and npc.grounded and npc.def.jumps ~= false and not npc.crawling then
		npc.vy = tonumber(Config.Values.sv_jump_impulse) or 24.4
		npc.grounded = false
		npc.jumpedAt = GameClock.Now()
		-- A running jump: at its pace towards where it is going, even from
		-- a standstill against what it is jumping onto.
		if desired.Magnitude > flat(npc.vel).Magnitude then
			npc.vel = Vector3.new(desired.X, 0, desired.Z)
		end
	end
	npc.jump = false

	-- A region's gravity where it is (World_Gravity), a few times a second.
	if not npc.gravityAt or GameClock.Now() - npc.gravityAt > 0.25 then
		npc.gravityAt = GameClock.Now()
		npc.gravityScale = Regions.GravityAt(npc.pos or pos)
	end
	if surface then
		-- Floating: drawn to where its head and shoulders are out.
		local up = tonumber(Config.Values.sv_swimup) or 9.1
		local want = surface - npc.hullSize.Y * FLOAT_AT
		npc.vy = math.clamp((want - pos.Y) * 4, -up, up)
	else
		npc.vy -= (tonumber(Config.Values.sv_gravity) or 72.7) * (npc.gravityScale or 1) * dt
	end
	local fall = npc.vy * dt
	-- THE FLOOR (footing, above): up a step as soon as it reaches it, held
	-- to the ground down a slope, or caught at the end of a fall.
	local floor = npc.vy <= 0 and footing(npc, pos, STEP_UP, math.max(-fall, 0) + (npc.grounded and 1.2 or 0.05))
	if floor then
		pos = Vector3.new(pos.X, floor.Position.Y, pos.Z)
		npc.vy = 0
		npc.grounded = true
		local belt = API.Conveyors.Of(floor.Instance, floor.Normal)
		npc.belt = belt and flat(belt) or nil
	else
		if npc.belt then npc.vel, npc.belt = npc.vel + npc.belt, nil end   -- off it, and still going
		if fall > 0 and workspace:Raycast(pos + Vector3.new(0, npc.hullSize.Y, 0), Vector3.new(0, fall + 0.1, 0), solid()) then
			npc.vy, fall = 0, 0   -- a ceiling
		end
		pos += Vector3.new(0, fall, 0)
		npc.grounded = false
	end

	-- OUT OF ANYTHING IT ENDED UP IN, by the player's own depenetration
	-- (HullCollision). A sweep cannot see a wall it starts inside, so one
	-- slip into geometry -- a corner, a spawn against a wall, a landing --
	-- would otherwise let it walk straight through. Still wedged after the
	-- push: back to where it was this frame.
	local half = npc.hullSize.Y / 2
	local centre = pos + Vector3.new(0, half, 0)
	local pushed, pushes = HullCollision.Depenetrate(centre, npc.hullSize, solidOverlaps())
	if pushes and pushes > 0 then
		if HullCollision.IsOccupied(pushed, npc.hullSize, solidOverlaps(), 0.05) then
			pos = npc.pos
			npc.vel = Vector3.zero
		else
			pos = pushed - Vector3.new(0, half, 0)
		end
	end
	npc.pos = pos
end

-- Turned towards a point, level, at most `rate` degrees a second -- a turn,
-- not a snap.
local function turnToward(npc, point, dt, rate)
	local d = flat(point - npc.pos)
	if d.Magnitude < 0.1 then return true end
	local want = math.atan2(-d.X, -d.Z)
	local diff = (want - npc.yaw + math.pi) % (2 * math.pi) - math.pi
	local maxStep = math.rad(rate) * dt
	if math.abs(diff) <= maxStep then
		npc.yaw = want
		return true
	end
	npc.yaw += math.sign(diff) * maxStep
	return false
end

--=====================================================================
-- THE NAVIGATOR
--=====================================================================

local function groundBelow(position, depth)
	local hit = workspace:Raycast(position + Vector3.new(0, 4, 0), Vector3.new(0, -(depth or 60), 0), solid())
	return hit and hit.Position or nil
end

-- WHERE TO RUN AT SOMEONE: their feet, or -- in the air (a jump, a fall) --
-- the floor under them, where they will land. A jump used to lift the goal
-- off the floor: the straight walk said no (too big a climb), a route was
-- asked for to a point in the air, that route "fell short" of it, and the
-- chaser lurched between the two every time its target hopped.
-- On a jump pad's flight, where it lands: they are on their way there
-- while the target is still in the air, not standing under it.
local function chaseFeet(target)
	local feet, _, _, grounded = motionOf(target)
	local other = live[target]
	local ride = API.Riders[target]
	if other and other.gliding and other.gliding.curve then return other.gliding.to end
	if ride then
		if GameClock.Now() < ride.till then return ride.to end
		API.Riders[target] = nil
	end
	if feet and grounded == false then
		local hit = workspace:Raycast(feet + Vector3.new(0, 0.5, 0), Vector3.new(0, -60, 0), solid())
		if hit then feet = hit.Position end
	end
	return feet
end
API.FeetOf = chaseFeet   -- (where anyone it hunts is to be got to: a mode's too)

-- THE SHORE. For a land-bound NPC, a goal in the water becomes the dry
-- ground nearest it on the line back to where the NPC stands -- the edge it
-- would wade in from. Where it stands, if there is none.
local function dryGoal(npc, goal)
	if not landBound(npc) or not wet(goal) then return goal end
	local from = npc.pos
	local d = flat(goal - from)
	local dist = d.Magnitude
	if dist < 0.5 then return from end
	local steps = math.clamp(math.ceil(dist / 2), 1, 24)
	local probeY = math.max(goal.Y, from.Y) + 4
	for i = steps - 1, 1, -1 do
		local at = from + d * (i / steps)
		local ground = groundBelow(Vector3.new(at.X, probeY, at.Z), 30)
		if ground and not wet(ground) then return ground end
	end
	return from
end

-- A goal pulled back inside the leash -- unless it is fighting (think sets
-- npc.unleashed): a fight goes where the fight goes.
local function leashed(npc, goal)
	local leash = npc.leash
	if not leash or npc.unleashed then return goal end
	local off = flat(goal - npc.home)
	if off.Magnitude <= leash then return goal end
	local edge = npc.home + off.Unit * leash
	return Vector3.new(edge.X, goal.Y, edge.Z)
end

-- CAN IT JUST WALK THERE? Open ground, nothing in the way at the knee or
-- the chest, no big climb or drop, and floor all the way (sampled).
-- How wide a body is, either side of its middle, for the straight-line
-- test: a line clear down the middle can still put a shoulder into a corner.
local HALF_WIDTH = 0.95

-- UP AND DOWN A SLOPE: the same asked of ground that is not level, felt out
-- a couple of studs at a time -- each piece of floor no higher than a step
-- over the last, nor much under it, and nothing in the way between them,
-- measured from the ground there (a line held level runs into the slope).
-- No further than `most` studs: it is several casts a step.
function API.SlopeClear(from, to, most)
	local d = flat(to - from)
	local dist = d.Magnitude
	if dist > most or math.abs(to.Y - from.Y) > dist * 0.9 + 1 then return false end
	local params = solid()
	local side = dist > 0.1 and Vector3.new(-d.Z, 0, d.X) / dist * HALF_WIDTH * (math.abs(d.X) + math.abs(d.Z)) / dist or Vector3.zero
	local steps = math.max(math.ceil(dist / 2), 1)
	local over = STEP_UP + 0.2
	local at = from
	for i = 1, steps do
		local flatAt = from + d * (i / steps)
		local hit = workspace:Raycast(Vector3.new(flatAt.X, at.Y + over, flatAt.Z), Vector3.new(0, -over - 2.5, 0), params)
		if not hit or hit.Normal.Y < 0.3 then return false end
		local nextAt = hit.Position
		local a, b = at + Vector3.new(0, over, 0), nextAt + Vector3.new(0, over, 0)
		if workspace:Raycast(a + side, b - a, params) or workspace:Raycast(a - side, b - a, params)
			or workspace:Raycast(a + Vector3.new(0, 1.8, 0), b - a, params) then
			return false
		end
		at = nextAt
	end
	return math.abs(at.Y - to.Y) < 2
end

-- (On API: this file is near Luau's 200 locals.)
API.Barriers = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("DeathBarriers"))

-- Whether a death barrier that kills NPCs is on the way, feet to feet.
function API.Deadly(from, to)
	local up = Vector3.new(0, 2.5, 0)
	return API.Barriers.Hit(from + up, to + up, "npc") ~= nil
end

local function walkable(from, to)
	local dist, rise = flat(to - from).Magnitude, math.abs(to.Y - from.Y)
	if dist < 0.5 then return rise < 4 end   -- (not one on the floor above)
	if dist > 90 or API.Deadly(from, to) then return false end
	if rise <= 2.5 and API.LevelClear(from, to) then return true end
	return rise > 0.5 and API.SlopeClear(from, to, 40)
end

function API.LevelClear(from, to)
	local d = flat(to - from)
	local dist = d.Magnitude
	local params = solid()
	local dir = d.Unit * dist
	for _, lift in ipairs({ 1.0, 2.6 }) do   -- knee and chest, from the feet
		if workspace:Raycast(Vector3.new(from.X, from.Y + lift, from.Z), dir, params) then return false end
	end
	-- And either side, at the hip: past a corner, not through it.
	-- (Its body is square to the world, so it is widest on a diagonal.)
	local side = Vector3.new(-d.Unit.Z, 0, d.Unit.X) * HALF_WIDTH * (math.abs(d.Unit.X) + math.abs(d.Unit.Z))
	for _, off in ipairs({ side, -side }) do
		if workspace:Raycast(Vector3.new(from.X, from.Y + 1.6, from.Z) + off, dir, params) then return false end
	end
	local steps = math.clamp(math.floor(dist / 6), 1, 8)
	for i = 1, steps do
		local at = from + d.Unit * (dist * i / steps)
		if not workspace:Raycast(Vector3.new(at.X, from.Y + 2, at.Z), Vector3.new(0, -6, 0), params) then
			return false
		end
	end
	return true
end

-- (On API: this file is near Luau's 200 locals.)
API.Slots = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("RouteSlots")).New(PATH_BUDGET, task.delay)

-- OFF THE WALL. A route is planned for a body agentRadius wide, and one
-- that starts nearer a wall than that starts inside it, as far as the
-- planner is concerned: no route, and the NPC walks into the wall. It is
-- planned from a step out from whatever is that close instead -- as far as
-- is clear.
local NUDGE_DIRS = {}
for i = 0, 7 do
	local a = i * math.pi / 4
	NUDGE_DIRS[i + 1] = Vector3.new(math.cos(a), 0, math.sin(a))
end

local function routeStart(npc)
	local feet = npc.pos
	local reach = (tonumber(npc.def.agentRadius) or 1.8) + 0.3
	local params = solid()
	local at = feet + Vector3.new(0, 1.6, 0)
	local push = Vector3.zero
	for _, d in ipairs(NUDGE_DIRS) do
		local hit = workspace:Raycast(at, d * reach, params)
		if hit then push -= d * (reach - hit.Distance) end
	end
	if push.Magnitude < 0.05 then return feet end
	if push.Magnitude > reach then push = push.Unit * reach end
	local hit = workspace:Raycast(at, push, params)
	if hit then push = push.Unit * math.max(hit.Distance - 0.3, 0) end
	return feet + push
end

local function clearPath(npc)
	if npc.blockedConn then npc.blockedConn:Disconnect() npc.blockedConn = nil end
	npc.waypoints = nil
	npc.wp = nil
end

local function stop(npc)
	clearPath(npc)
	npc.goal = nil
	npc.moveTo = nil
end

local function directTo(npc, goal)
	clearPath(npc)
	npc.waypoints = { { Position = goal, Action = Enum.PathWaypointAction.Walk } }
	npc.wp = 1
	npc.direct = true
end

local newPath   -- (below)

-- WHETHER A ROUTE GETS THERE: its last point near enough the goal to be in
-- reach -- whatever the pathfinder calls it. Someone standing against a
-- wall, in a corner or at a window has their feet in the strip a body's
-- width from it that routes keep out of, so the pathfinder says "closest
-- point" (ClosestNoPath) for a route ending a stud or two from them -- one
-- that very much gets there. Judged on Success alone, every NPC after a
-- player backed into a corner thought them out of reach and stood about.
local function routeReaches(npc, last, goal)
	if not last then return false end
	local near = math.max(3.5, (tonumber(npc.def.agentRadius) or 1.8) + 2)
	return flat(last - goal).Magnitude < near and math.abs(last.Y - goal.Y) < 4
end

local function routed(status)
	return status == Enum.PathStatus.Success or status == Enum.PathStatus.ClosestNoPath
		or status == Enum.PathStatus.ClosestOutOfRange
end

-- A ROUTE for `who`, from where it stands (or `from`) to `goal`, in a slot of
-- its own (RouteSlots) with who[flag] set meanwhile. Waits for it; the path, or
-- nil if none could be worked out.
function API.Route(who, flag, from, goal)
	local ok, path = API.Slots:Run(who, flag, function()
		local path = newPath(who)
		local start = (from or routeStart(who)) + Vector3.new(0, 2.5, 0)
		-- (The route finder's own no -- too far, no ground there -- is not news.)
		return pcall(path.ComputeAsync, path, start, goal) and path or nil
	end)
	if ok then return path end
	if not API.routeTold then
		API.routeTold = true
		warn("[NPC] a route could not be worked out: " .. tostring(path))
	end
	return nil
end

-- A CROWD SHARES ONE ROUTE (sv_npc_flock). An NPC that needs a way
-- somewhere takes a fresh one from another close by on the same floor that
-- is after the same thing (the same target, or a goal a few studs from its
-- own), joining it at the nearest of its points it can walk straight to --
-- so a group goes the same way as one body, the route is worked out once
-- for all of them, and its body room (crowdPush) and its lane (followPath)
-- keep each apart from the rest. True when it took one.
local FLOCK_NEAR = 14
local function borrowRoute(npc, goal, now)
	if Config.Values.sv_npc_flock == false then return false end
	local reach = math.max(6, (goal - npc.pos).Magnitude * 0.15)
	local best, bestD = nil, FLOCK_NEAR
	for _, other in pairs(live) do
		if other ~= npc and other.alive and other.waypoints and other.wp and not other.direct
			and other.goal and now - (other.pathAt or -math.huge) < REPATH_EVERY
			and math.abs(other.pos.Y - npc.pos.Y) < 4
			and (other.target ~= nil and other.target == npc.target or flat(other.goal - goal).Magnitude < 3)
			and flat(other.goal - goal).Magnitude < reach then
			local d = flat(other.pos - npc.pos).Magnitude
			if d < bestD then best, bestD = other, d end
		end
	end
	if not best then return false end
	-- Where to get on: of the walking points around where the other is on
	-- its route, the nearest two it can walk straight to.
	local wps = best.waypoints
	local options = {}
	for k = math.max(best.wp - 2, 1), math.min(best.wp + 6, #wps) do
		if wps[k].Action == Enum.PathWaypointAction.Walk then
			table.insert(options, { k = k, d = (wps[k].Position - npc.pos).Magnitude })
		end
	end
	table.sort(options, function(a, b) return a.d < b.d end)
	local join = nil
	for i = 1, math.min(#options, 2) do
		if walkable(npc.pos, wps[options[i].k].Position) then join = options[i].k break end
	end
	if not join then return false end
	clearPath(npc)
	npc.waypoints = wps   -- shared, never changed in place
	npc.wp = join
	npc.direct = false
	npc.goal = goal
	-- As fresh as the one it came from: stale together, worked out again by
	-- whichever asks first, then shared again.
	npc.pathAt = best.pathAt
	npc.pathReach = best.pathReach
	return true
end

-- GO THERE. Straight if it can; otherwise a route, worked out off the frame
-- (at most PATH_BUDGET at once across the server), heading straight meanwhile.
local function travelTo(npc, goal, now)
	goal = dryGoal(npc, leashed(npc, goal))
	local from = npc.pos
	npc.padWant = nil

	-- (Not after a straight walk toward here stalled a moment ago: the test
	-- said open ground and the hull met something -- a shape it doesn't
	-- see, a lip -- so the pathfinder, which knows the real shapes, decides
	-- for a few seconds. Without this, every think sent it straight back
	-- into the same wall: the stuck handler's fresh route never came.)
	local distrust = npc.straightFailedAt and now - npc.straightFailedAt < 5
		and npc.straightFailedGoal and flat(npc.straightFailedGoal - goal).Magnitude < 8
	if not distrust and walkable(from, goal) then
		npc.goal = goal
		directTo(npc, goal)
		npc.pathReach = { goal = goal, ok = true, at = now }
		return
	end

	-- OVER A JUMP PAD (API.Pads, PadRoutes): somewhere there is no walking
	-- to. It goes for the pad that is first on the way, and is thrown once
	-- it stands on it (JumpPadServer asks API.WantsPad); from where it lands
	-- it finds its way again.
	local who = API.GoalOf(npc, goal)
	local final = goal
	local leg = API.Pads:Leg(npc, from, who, goal)
	if leg then
		npc.pathReach = { goal = goal, ok = true, at = now }
		npc.padWant = leg.key
		goal = leg.top
		if walkable(from, goal) then
			npc.goal = goal
			directTo(npc, goal)
			return
		end
	end

	-- The route it has still goes nearly there and is fresh: keep it.
	local moved = npc.goal and (npc.goal - goal).Magnitude or math.huge
	local tolerance = math.max(3, (goal - from).Magnitude * 0.1)
	if not npc.direct and npc.waypoints and moved < tolerance and now - (npc.pathAt or 0) < REPATH_EVERY then
		return
	end
	npc.goal = goal
	-- AS NEAR AS IT GETS: a moment ago the way there fell short, and it is
	-- where that ended. It stands there, looking for another way now and then
	-- (a door opened) -- not at the wall between, back to the end of the next
	-- route, and at the wall again.
	local short = npc.fellShort
	if short and (now - short.at > 4 or flat(short.goal - goal).Magnitude > 3 or math.abs(short.goal.Y - goal.Y) > 4) then
		short = nil
	end
	if not npc.computing and borrowRoute(npc, goal, now) then return end
	if not npc.waypoints then npc.moveTo = not short and goal or nil end
	if npc.computing or not API.Slots:Free() then return end
	if now < (npc.nextPathAt or 0) then return end
	if short and not npc.waypoints and now - (npc.pathAt or 0) < 1.5 and flat(short.last - from).Magnitude < 3 then return end
	npc.pathAt = now

	local token = {}
	npc.pathToken = token
	task.spawn(function()
		local path = API.Route(npc, "computing", nil, goal)
		if not npc.alive or npc.pathToken ~= token then return end

		local status = path and path.Status or nil
		-- WHETHER IT GETS THERE: a route that ends well short of the goal
		-- (the closest the pathfinder could do) does not (stranded, think).
		-- One that could not even start -- no route at all: wedged against
		-- a wall or a crowd, up on a sill -- says nothing about the goal,
		-- and is not counted either way.
		local reached, last = false, nil
		if routed(status) then
			local wps = path:GetWaypoints()
			last = wps[#wps] and wps[#wps].Position or nil
			reached = routeReaches(npc, last, goal)
			npc.fellShort = not reached and last and { goal = goal, last = last, at = GameClock.Now() } or nil
			if leg then
				-- (No way to the pad after all: it is not where it was
				-- thought to be. Placed afresh, below.)
				if not reached then API.Pads:Forget(npc) end
			else
				npc.pathReach = { goal = goal, ok = reached, last = last, at = GameClock.Now() }
				if reached then API.Pads:Same(npc, who, goal) end
			end
		else
			npc.pathReach = nil
		end
		-- NOT ON FOOT: over a pad, then? (Not said to be out of reach until
		-- that is known.)
		if not reached and not npc.padAsking then
			local short = npc.pathReach
			npc.pathReach = nil
			npc.padAsking = true
			task.spawn(function()
				local ok2, over = pcall(API.Pads.Reaches, API.Pads, npc, npc.pos, who, final)
				npc.padAsking = nil
				if not npc.alive then return end
				if ok2 and over then
					npc.pathAt, npc.nextPathAt, npc.nextThink, npc.noPath = 0, 0, 0, nil
				elseif ok2 and over == false and npc.pathReach == nil and short then
					short.at = GameClock.Now()
					npc.pathReach = short
				end
			end)
		end
		if routed(status) then
			npc.noPath = nil
			clearPath(npc)
			npc.waypoints = path:GetWaypoints()
			-- (The first point is where it stands -- unless that is a link's
			-- start, a jump pad it is waiting on: that one is still to do.)
			local first = npc.waypoints[1]
			npc.wp = (first and first.Action == Enum.PathWaypointAction.Custom) and 1 or math.min(2, #npc.waypoints)
			npc.direct = false
			-- Something moved into the way: route again, from here.
			npc.blockedConn = path.Blocked:Connect(function(index)
				if npc.wp and index >= npc.wp then npc.pathAt = 0 end
			end)
		else
			-- Nowhere to go from here. Head straight at it, and give the
			-- pathfinder a moment before asking again (the step it takes
			-- meanwhile usually frees it).
			directTo(npc, goal)
			local at = GameClock.Now()
			npc.nextPathAt = at + 0.6
			-- NO ROUTE, AGAIN AND AGAIN, AND GOING NOWHERE: one "no route" is
			-- no answer (wedged for a moment), but four in a row for the
			-- same goal over three seconds while it hasn't moved four studs
			-- is a body in a pit or a corner with no way out. That counts as
			-- falling short, so the chase strands it (think) and a mode can
			-- bring it back (G.NPCStranded) -- it used to stand there for good.
			local streak = npc.noPath
			if not streak or flat(streak.goal - goal).Magnitude > 8 or (npc.pos - streak.from).Magnitude > 4 then
				streak = { n = 0, from = npc.pos, goal = goal, since = at }
				npc.noPath = streak
			end
			streak.n += 1
			if streak.n >= 4 and at - streak.since >= 3 then
				npc.noPath = nil
				npc.pathReach = { goal = goal, ok = false, last = npc.pos, at = at, stuck = true }
			end
		end
	end)
end

-- A ROUTE PLANNER for this NPC: its width, whether it jumps, what it keeps out of.
newPath = function(npc)
	return PathfindingService:CreatePath({
		AgentRadius = math.max(tonumber(npc.def.agentRadius) or 1.8, npc.hullSize.X / 2),
		AgentHeight = math.max(5.2, npc.hullSize.Y + 0.2),
		AgentCanJump = npc.def.jumps ~= false,
		AgentCanClimb = true,
		WaypointSpacing = 5,
		-- Wade rather than swim, and keep out of anything a map marks
		-- as Danger with a PathfindingModifier.
		-- A land-bound NPC's route never goes through it at all.
		-- And never through an NPC clip (its PathfindingModifier says
		-- NPCClip); a player clip is marked PassThrough and planned
		-- through like air.
		-- One that never jumps leaves out the map's jump links too.
		-- (JumpPadTop: a jump pad is walked round, unless it is the way.)
		Costs = { Water = landBound(npc) and math.huge or 20, Danger = 25, DangerZone = math.huge, NPCClip = math.huge,
			JumpPadTop = 8,
			Jump = (npc.def.jumps == false) and math.huge or nil },
	})
end

-- A link's far end, climbed or vaulted along rather than walked.
local function glide(npc, to)
	local dist = (to - npc.pos).Magnitude
	npc.gliding = { from = npc.pos, to = to, t = 0, time = math.max(dist / 8, 0.2) }
end

local function stepGlide(npc, dt)
	local g = npc.gliding
	g.t += dt
	local a = math.clamp(g.t / g.time, 0, 1)
	if g.curve then
		-- FLOWN (API.Fly: a jump pad): along its curve, feet on it.
		local u = 1 - a
		npc.pos = g.from * (u * u * u) + g.c1 * (3 * u * u * a) + g.c2 * (3 * u * a * a) + g.to * (a * a * a)
	else
		npc.pos = g.from:Lerp(g.to, a)
	end
	npc.vel, npc.vy = Vector3.zero, 0
	-- A climb faces the way it goes (API.Vault), turned quickly -- not
	-- side-on, still looking at whatever it last looked at.
	if g.face then turnToward(npc, npc.pos + g.face, dt, 900) end
	if a >= 1 then
		-- A climb in two legs (API.Vault: up onto a sill, then down).
		if g.next then
			local to = g.next
			npc.gliding = { from = npc.pos, to = to, t = 0, face = g.face, fall = g.fall,
				time = g.nextTime or math.max((to - npc.pos).Magnitude / 8, 0.2) }
			return
		end
		npc.gliding = nil
		npc.grounded = not (g.curve or g.fall)   -- (it falls whatever is left)
		API.Pads:Forget(npc)   -- (wherever it is now, it did not walk there)
		if g.curve or g.fall then
			if g.pad then API.Pads:Landed(npc, g.pad) end
			-- Landed from a flight: it falls whatever is left, and finds its
			-- way again from here (the route it had started somewhere else).
			npc.waypoints, npc.wp = nil, nil
			npc.nextThink = 0
		end
		-- The climb is over: its pose (Player/BodyPose's Climb) lets go.
		if npc.climbing then
			npc.climbing = nil
			if npc.model then npc.model:SetAttribute("PoseAct", nil) end
		end
	end
end

-- PADS: what others ask, and what the navigator does off the flat ------------

-- THE JUMP PADS, as ways to go (PadRoutes): which parts of the map join up
-- on foot, and which pad leads from one to another.
API.PadBody = { def = { agentRadius = 1.5, jumps = false }, hullSize = Vector3.new(2, 5, 2) }
API.PadsEnv = {
	now = GameClock.Now,
	spawn = task.spawn,
	walk = function(from, to)
		while not API.Slots:Free() do task.wait(0.05) end
		local path = API.Route(API.PadBody, nil, from, to)
		if not (path and routed(path.Status)) then return nil end
		local wps = path:GetWaypoints()
		return routeReaches(API.PadBody, wps[#wps] and wps[#wps].Position, to)
	end,
	pads = function()
		local out = {}
		for _, pad in ipairs(JumpPads.All()) do
			local land = pad:FindFirstChild("Landing")
			if land and land:IsA("Attachment") and JumpPads.Allows(pad, "npc") then
				table.insert(out, { key = pad, top = JumpPads.Top(pad), land = land.WorldPosition, time = JumpPads.Read(pad).time })
			end
		end
		return out
	end,
}
API.Pads = require(script.Parent:WaitForChild("PadRoutes")).New(API.PadsEnv)

-- A MODE'S OWN: the same with more legs in it than the pads (extra(): its legs,
-- as PadRoutes' pads()) -- Zombies' windows, that only climbing gets through.
-- keep: seconds what it finds is good for, if nobody says it has changed; try:
-- how many parts of the map a spot is looked for in, nearest first.
function API.NewRoutes(extra, keep, try)
	local env = table.clone(API.PadsEnv)
	env.keep, env.try = keep, try
	env.pads = function()
		local out = API.PadsEnv.pads()
		for _, leg in ipairs(extra()) do table.insert(out, leg) end
		return out
	end
	return require(script.Parent:WaitForChild("PadRoutes")).New(env)
end

-- HOW FAR EACH OF THEM IS TO WALK TO, for who to go for (perceiveAll).
function API.WayLength(npc, who, feet)
	local path = API.Route(npc, nil, nil, feet)
	if not (path and routed(path.Status) and npc.alive) then return nil end
	local wps = path:GetWaypoints()
	if routeReaches(npc, wps[#wps] and wps[#wps].Position, feet) then
		local far = 0
		for i = 2, #wps do far += (wps[i].Position - wps[i - 1].Position).Magnitude end
		return far
	end
	-- (Not on foot: over the jump pads?)
	local over = API.Pads:Reaches(npc, npc.pos, who, feet)
	if over then return API.Pads:Far(npc, npc.pos, who, feet) end
	return over
end
API.Ways = require(script.Parent:WaitForChild("NPCWays")).New({
	now = GameClock.Now,
	spawn = task.spawn,
	-- (Leaving some for those that have somewhere to go.)
	room = function() return API.Slots.busy < PATH_BUDGET - 2 end,
	length = API.WayLength,
	others = function() return live end,
	open = function(npc, point) return walkable(npc.pos, point) end,
})
CollectionService:GetInstanceAddedSignal(JumpPads.TAG):Connect(function() API.Pads:Changed() end)
CollectionService:GetInstanceRemovedSignal(JumpPads.TAG):Connect(function() API.Pads:Changed() end)

-- The ground is not as it was (a game mode's: a door bought, a bridge down).
-- Worked out again soon after, not when the next one is lost.
function API.RoutesChanged()
	API.Pads:Changed()
	task.delay(1, function() API.Pads:Ready() end)
end

-- Whose place a goal is, for PadRoutes: its target's (it moves, and the
-- whole horde is after it), or nil for a plain spot.
function API.GoalOf(npc, goal)
	if npc.order or not npc.target then return nil end
	local feet = chaseFeet(npc.target)
	return feet and (feet - goal).Magnitude < 8 and npc.target or nil
end

-- Whether the pad it stands on should throw it: one it is taking, not one it
-- is only walking over -- else a zombie after you across a yard was thrown
-- onto the roof.
function API.WantsPad(npc, pad) return npc.padWant == pad end

-- Where it comes down off a pad: beside the landing, each its own place, so a
-- crowd thrown together does not land in one body.
function API.LandingBy(npc, land)
	local a, r = (npc.id * 2.39996) % (2 * math.pi), 0.8 + (npc.id * 0.618034) % 1 * 1.8
	local spot = land + Vector3.new(math.cos(a) * r, 0, math.sin(a) * r)
	local up = Vector3.new(0, 2.5, 0)
	if workspace:Raycast(land + up, spot - land, solid()) then return land end
	local floor = workspace:Raycast(spot + up, Vector3.new(0, -4, 0), solid())
	return floor and math.abs(floor.Position.Y - land.Y) < 1 and spot or land
end

-- A PLAYER in the air off a pad (JumpPadServer): where they land, and when.
API.Riders = setmetatable({}, { __mode = "k" })
function API.Riding(plr, land, seconds)
	API.Riders[plr] = { to = land, till = GameClock.Now() + seconds + 0.2 }
end

-- Whether it can get to `spot`, on foot or over the pads (may wait): true,
-- false, or nil when there is no telling.
function API.CanReach(model, spot)
	local npc = live[model]
	if not (npc and npc.alive) then return nil end
	local path = newPath(npc)
	local ok = pcall(path.ComputeAsync, path, routeStart(npc) + Vector3.new(0, 2.5, 0), spot)
	local wps = ok and routed(path.Status) and path:GetWaypoints() or {}
	if routeReaches(npc, wps[#wps] and wps[#wps].Position, spot) then return true end
	return API.Pads:Reaches(npc, npc.pos, nil, spot)
end

-- Room for its hull with its feet at `at`.
function API.RoomAt(npc, at)
	local up = Vector3.new(0, npc.hullSize.Y / 2 + 0.1, 0)
	return not HullCollision.IsOccupied(at + up, npc.hullSize, solidOverlaps(), 0.05)
end

-- UP, OVER AND ON: a climb in two legs, as a zombie's over a sill -- to `via`,
-- then `to`, where it is on its feet, or falls (a ledge). Posed as one when
-- it is more than a step.
function API.Clamber(npc, via, to)
	local rise = via.Y - npc.pos.Y
	local first = math.max((via - npc.pos).Magnitude / 9, 0.12)
	npc.gliding = { from = npc.pos, to = via, t = 0, time = first, next = to, fall = true }
	local across = flat(to - npc.pos)
	if across.Magnitude > 0.1 then npc.gliding.face = across.Unit end
	if rise > 1.5 and not npc.crawling and npc.model then
		npc.climbing = true
		npc.model:SetAttribute("PoseActLength", first + math.max((to - via).Magnitude / 8, 0.2))
		npc.model:SetAttribute("PoseActHeight", rise)
		npc.model:SetAttribute("PoseActStart", GameClock.Shared())
		npc.model:SetAttribute("PoseAct", "Climb")
	end
end

-- Ground to stand on at `at`, not the top of a rail or a lip.
function API.Footing(at)
	local under = 0
	for _, d in ipairs(NUDGE_DIRS) do
		if workspace:Raycast(at + d * 0.8 + Vector3.new(0, 0.5, 0), Vector3.new(0, -1.5, 0), solid()) then under += 1 end
	end
	return under >= 6
end

-- ROUND THE CORNER it is caught on, on its way to `to`: the nearest spot to
-- one side that it can shuffle to and walk on from; nil: nothing is in the
-- way, or there is no such spot.
function API.RoundCorner(npc, to)
	local way = flat(to - npc.pos)
	if way.Magnitude < 0.3 then return nil end
	local tall = math.max(npc.hullSize.Y - STEP_UP - 0.2, 0.5)
	local hull = Vector3.new(npc.hullSize.X - 0.05, tall, npc.hullSize.Z - 0.05)
	local up = Vector3.new(0, STEP_UP + 0.2 + tall / 2, 0)
	local function clear(from, by)
		return workspace:Blockcast(CFrame.new(from + up), hull, by, solid()) == nil
	end
	local function on(from)
		local d = flat(to - from)
		return clear(from, d.Magnitude > 2.5 and d.Unit * 2.5 or d)
	end
	if on(npc.pos) then return nil end
	local side = Vector3.new(-way.Z, 0, way.X).Unit
	for _, off in ipairs({ 0.7, 1.3, 2, 3 }) do
		for _, s in ipairs({ off, -off }) do
			local spot = npc.pos + side * s
			if clear(npc.pos, side * s) and on(spot)
				and workspace:Raycast(spot + Vector3.new(0, 1.5, 0), Vector3.new(0, -4, 0), solid()) then
				return spot
			end
		end
	end
	return nil
end

-- ROUND A POLE, NOT INTO IT (SlipRound): on its way to where it is going it
-- feels a few strides ahead with its whole body, and heads for beside anything
-- narrow that stands there. The faster it goes the further ahead. Sets
-- npc.slip = { at }, which moveBody goes by; nil: straight on.
API.SlipRound = require(script.Parent:WaitForChild("SlipRound"))
function API.Slip(npc, now)
	local to = npc.moveTo
	if not to or not npc.grounded or npc.jump or npc.sidle or npc.swimming then
		npc.slip = nil
		return
	end
	local slip = npc.slip
	if now < (npc.slipNext or 0) and not (slip and flat(slip.at - npc.pos).Magnitude < 0.4) then return end
	local pace = math.max(npc.moveSpeed or 0, 4)
	-- The side it went last, a moment ago, it keeps to; coming fresh at one
	-- dead ahead, some go left and some right.
	local fresh = not npc.slipSide or now - (npc.slipLast or 0) > 0.7
	local spot, side, blocked = API.SlipRound.Look(npc.pos, npc.hullSize, to, math.clamp(pace * 0.65, 5, 12), solid(), {
		step = STEP_UP,
		side = fresh and ((npc.id or 0) % 2 == 0 and 1 or -1) or npc.slipSide,
		keep = fresh and 0.2 or 5,
		held = flat(npc.vel).Magnitude < pace * 0.3,
		safe = function(at)
			return workspace:Raycast(at + Vector3.new(0, 1.5, 0), Vector3.new(0, -5, 0), solid()) ~= nil
				and not API.Deadly(npc.pos, at) and not (landBound(npc) and wet(at) and not wet(npc.pos))
		end,
	})
	-- (A point of its route right by what is in the way, no room for it there:
	-- on to the next.)
	local wps = npc.waypoints
	if (spot or blocked) and wps and npc.wp and npc.wp < #wps and flat(to - npc.pos).Magnitude < 9
		and wps[npc.wp].Action == Enum.PathWaypointAction.Walk and not API.RoomAt(npc, Vector3.new(to.X, npc.pos.Y + STEP_UP, to.Z)) then
		npc.wp += 1
		npc.slip = nil
		return
	end
	-- STRAIGHT THERE, AND NO GETTING THROUGH (a fence its gaps let the straight
	-- walk's test through): a route, now, not once it has stood against it.
	if blocked and npc.direct and npc.goal and npc.pathReach and npc.pathReach.ok and not (npc.order and npc.order.direct) then
		npc.straightFailedAt, npc.straightFailedGoal = now, npc.goal
		npc.direct = false
		npc.pathAt, npc.nextPathAt, npc.nextThink = 0, 0, 0
	end
	-- ONE SIDE, THEN THE OTHER, AND BACK: it is getting nowhere. Straight on
	-- for a second, and what is there for the stuck has its turn (followPath).
	if spot and not fresh and side ~= npc.slipSide then
		npc.slipTurns = (now - (npc.slipTurned or 0) < 0.8 and npc.slipTurns or 0) + 1
		npc.slipTurned = now
		if npc.slipTurns >= 4 then
			npc.slip, npc.slipSide, npc.slipTurns = nil, nil, 0
			npc.slipNext = now + 1
			return
		end
	end
	npc.slip = spot and { at = spot } or nil
	if spot then npc.slipSide, npc.slipLast = side, now end
	npc.slipNext = now + (spot and 0.06 or blocked and 0.35 or 0.1)
end

-- ONTO WHAT IT IS STUCK AGAINST, on its way to `to`: something with a top no
-- higher than CLIMB over its feet, and room for it there -- or, too thin to
-- stand on (a rail), over it, where the ground goes on beyond. Never onto an
-- NPC clip. True when it is climbing.
API.CLIMB = 4.2
function API.ClimbOver(npc, to)
	local way = to and flat(to - npc.pos) or Vector3.zero
	if not npc.grounded or npc.crawling or npc.swimming or way.Magnitude < 0.3 then return false end
	way = way.Unit
	for _, ahead in ipairs({ 0.8, 1.5, 2.2, 3 }) do
		local spot = npc.pos + way * ahead
		local hull = Vector3.new(npc.hullSize.X - 0.1, 0.05, npc.hullSize.Z - 0.1)
		local top = workspace:Blockcast(CFrame.new(spot + Vector3.new(0, API.CLIMB + 0.2, 0)), hull, Vector3.new(0, -API.CLIMB, 0), solid())
		if top and top.Normal.Y > 0.3 and not CollectionService:HasTag(top.Instance, "NPCClip") then
			local at = Vector3.new(spot.X, top.Position.Y + 0.05, spot.Z)
			local up = Vector3.new(npc.pos.X, at.Y, npc.pos.Z)
			if at.Y - npc.pos.Y > 0.3 and API.RoomAt(npc, at) and API.RoomAt(npc, up) then
				if API.Footing(at) then
					API.Clamber(npc, up, at)
					return true
				end
				for _, past in ipairs({ 1.5, 2.2, 3 }) do
					local over = at + way * past
					local ground = workspace:Raycast(over + Vector3.new(0, 0.4, 0), Vector3.new(0, at.Y - npc.pos.Y + 0.4 + 2.5, 0) * -1, solid())
					if ground and ground.Normal.Y > 0.3 and at.Y - ground.Position.Y > 0.5 and API.RoomAt(npc, over)
						and API.Footing(ground.Position) then
						API.Clamber(npc, up, over)
						return true
					end
				end
				return false
			end
		end
	end
	return false
end

-- OFF A LEDGE AFTER THEM (def.drops): they are below, and straight on there is
-- an edge -- a rail along it is climbed over -- with a clear drop to ground
-- they can be run at from. Only where its way round is a good deal longer.
-- True while it is on its way to the edge, or over it.
function API.DropTo(npc, feet, now)
	if npc.gliding then return true end
	local most = tonumber(npc.def.drops) or 0
	local down = npc.pos.Y - feet.Y
	-- (Nowhere else to go: off a crate it landed on, too.)
	local least = npc.stranded and STEP_UP or 3.5
	if most <= 0 or down < least or down > most or not npc.grounded or npc.crawling or npc.swimming then
		npc.dropAt = nil
		return false
	end
	if npc.dropAt and flat(npc.dropAt.feet - feet).Magnitude > 6 then npc.dropAt = nil end
	if now >= (npc.nextDrop or 0) then
		npc.nextDrop = now + 0.4
		npc.dropAt = nil
		local d = flat(feet - npc.pos)
		local dist = d.Magnitude
		-- What is left of its way round, as it knows it (none: over a pad, or
		-- not worked out).
		local round = math.huge
		if npc.waypoints and npc.wp and not npc.direct and not npc.padWant then
			round = 0
			local at = npc.pos
			for k = npc.wp, #npc.waypoints do
				round += (npc.waypoints[k].Position - at).Magnitude
				at = npc.waypoints[k].Position
			end
		end
		if dist < 1 or dist > 45 or round < (dist + down) * 1.4 + 6 then return false end
		local way = d.Unit
		local params = solid()
		local ground, last, rail = npc.pos.Y, npc.pos, nil
		for s = 1, math.ceil(dist) do
			local p = npc.pos + way * s
			local hit = workspace:Raycast(Vector3.new(p.X, ground + API.CLIMB, p.Z), Vector3.new(0, -API.CLIMB - most - 2, 0), params)
			if not hit then break end
			local y = hit.Position.Y
			if y > ground + STEP_UP then
				-- A rail: one thin thing it can climb. A wall is the end of it.
				if y > ground + API.CLIMB - 0.3 or (rail and s - rail.s > 1) then break end
				rail = { s = s, y = y }
			elseif y < ground - math.min(3, least) then
				-- THE EDGE. Over it, a hull's width clear of the side -- or a
				-- leap further out, past a crate right under it.
				local top = (rail and rail.y or ground) + 0.1
				local hull = Vector3.new(npc.hullSize.X, 0.05, npc.hullSize.Z)
				for _, leap in ipairs({ 1.2, 2.6, 4 }) do
					local out = npc.pos + way * (s + leap)
					local over, land = Vector3.new(out.X, top, out.Z), nil
					if not API.RoomAt(npc, over) then break end
					local floor = workspace:Blockcast(CFrame.new(over), hull, Vector3.new(0, -most - 4, 0), params)
					if floor and floor.Normal.Y > 0.3 then land = Vector3.new(out.X, floor.Position.Y, out.Z) end
					if land and land.Y > feet.Y - 2.5 and not API.Deadly(over, land) and API.Footing(land) and walkable(land, feet) then
						npc.dropAt = { feet = feet, from = last, via = Vector3.new(last.X, top, last.Z), over = over }
						break
					end
				end
				break
			else
				ground, last = y, Vector3.new(p.X, y, p.Z)
				-- (Room to stand short of the rail, not in it.)
				if rail then rail = nil end
			end
		end
		-- The last spot its whole body fits, back from the rail.
		local drop = npc.dropAt
		if drop then
			for _ = 1, 3 do
				if API.RoomAt(npc, drop.from) then break end
				drop.from -= way * 0.6
			end
			drop.via = Vector3.new(drop.from.X, drop.via.Y, drop.from.Z)
			if not API.RoomAt(npc, drop.via) or not walkable(npc.pos, drop.from) then npc.dropAt = nil end
		end
	end
	local drop = npc.dropAt
	if not drop then return false end
	npc.pathReach = { goal = feet, ok = true, at = now }
	if flat(drop.from - npc.pos).Magnitude < 1.8 then
		npc.dropAt = nil
		stop(npc)
		API.Clamber(npc, Vector3.new(npc.pos.X, drop.via.Y, npc.pos.Z), drop.over)
		return true
	end
	npc.goal = drop.from
	directTo(npc, drop.from)
	return true
end
-- (end of PADS) --------------------------------------------------------------

API.CrowdLanes = require(script.Parent:WaitForChild("CrowdLanes"))
-- THE WIDTH OF THE WAY at a point of a route (CrowdLanes.Room), worked out
-- once for all who walk it: { along, left, right }, or false (a jump, a
-- climb, its last point: those are walked as they are).
API.Widths = setmetatable({}, { __mode = "k" })
function API.WidthAt(npc, wps, k)
	local known = API.Widths[wps]
	if not known then
		known = {}
		API.Widths[wps] = known
	end
	if known[k] == nil then
		known[k] = false
		local after = wps[k + 1]
		local plain = after ~= nil and wps[k].Action == Enum.PathWaypointAction.Walk and after.Action == Enum.PathWaypointAction.Walk
		local along = plain and API.CrowdLanes.Along(wps, k)
		if along then
			local left, right = API.CrowdLanes.Room(wps[k].Position, along, npc.hullSize, solid(), STEP_UP, function(spot)
				return not API.Deadly(wps[k].Position, spot) and not (landBound(npc) and wet(spot))
			end)
			if left + right > 0.5 then known[k] = { along = along, left = left, right = right } end
		end
	end
	return known[k]
end
-- Its own spot across the way there (ai:Tune: fill), or nil: the route's own.
function API.LaneSpot(npc, wps, k)
	local fill = math.clamp(tonumber(npc.tune.fill) or 0, 0, 1)
	local now = GameClock.Now()
	npc.lane = npc.lane and API.CrowdLanes.Drift(npc.lane, (math.random() - 0.5) * math.min((now - (npc.lanedAt or now)) * 0.4, 0.4)) or math.random()
	npc.lanedAt = now
	local at = wps[k].Position
	local width = API.WidthAt(npc, wps, k)
	for _, share in ipairs({ 1, 0.5 }) do
		local spot = nil
		if width then
			spot = API.CrowdLanes.Spot(npc.pos, at, width.along, width.left, width.right, npc.lane, fill * share)
		elseif k == #wps and (npc.direct or k > 1) then
			-- THE LAST STRETCH, straight at you from far off: still abreast,
			-- closing in on you over the last of it.
			local to = flat(at - npc.pos)
			local fan = math.min((to.Magnitude - (tonumber(npc.tune.slotRange) or 12)) * 0.35, 7)
			if fan > 0.5 then
				spot = at + Vector3.new(-to.Z, 0, to.X).Unit * ((npc.lane * 2 - 1) * fan * fill * share)
			end
		end
		if not spot then return nil end
		if walkable(npc.pos, spot) then return spot end
	end
	return nil
end

local function followPath(npc, now)
	local wps = npc.waypoints
	if not wps or not npc.wp then return end
	local wp = wps[npc.wp]
	local feet = npc.pos
	local fills = npc.tune ~= nil and (tonumber(npc.tune.fill) or 0) > 0 and (tonumber(Config.Values.sv_npc_flock_spread) or 0) > 0

	-- Level with it, over on its own side of the way: that will do, if it can
	-- go on from there. If not (it is on the floor beside a stair the route
	-- goes up), or it stands on its spot: to the point itself.
	if fills and wp and npc.laneWp == wp and npc.laneAt and npc.wp < #wps then
		local width = API.WidthAt(npc, wps, npc.wp)
		if (width and API.CrowdLanes.Past(feet, wp.Position, width.along, width.left, width.right))
			or flat(npc.laneAt - feet).Magnitude < 0.5 then
			if math.abs(wp.Position.Y - feet.Y) < 1.5 and walkable(feet, wps[npc.wp + 1].Position) then
				npc.wp += 1
				wp = wps[npc.wp]
			else
				npc.laneAt = nil
			end
		end
	end

	-- Reached: on to the next.
	while wp and flat(wp.Position - feet).Magnitude < 1.5 and math.abs(wp.Position.Y - feet.Y) < 3.5 do
		-- A LINK starts here: jump it, or climb along it to its far end.
		if wp.Label and wp.Action == Enum.PathWaypointAction.Custom and wps[npc.wp + 1] then
			npc.wp += 1
			if wp.Label == "Jump" then
				npc.jump = true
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
		npc.moveTo = nil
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
			if clean and walkable(feet, wps[k].Position) then
				npc.wp = k
				wp = wps[k]
				break
			end
		end
	end

	if wp.Action == Enum.PathWaypointAction.Jump then npc.jump = true end
	npc.moveTo = wp.Position

	-- ITS LANE (sv_npc_flock_spread): a little to its own side of the
	-- route, the same side every time, so a crowd on one route spreads
	-- across it rather than queueing down the middle. Only on a walk along
	-- a straight stretch, never at the end or a jump, and only where it can
	-- walk to that point (worked out once per point it heads for).
	local spread = math.clamp(tonumber(Config.Values.sv_npc_flock_spread) or 0, 0, 1.3)
		* (npc.tune and tonumber(npc.tune.lane) or 1)   -- (ai:Tune: a single-file train)
	if fills then
		-- THE WHOLE WAY, WALL TO WALL (API.LaneSpot). Straight at someone the
		-- point moves with them: looked at again a few times a second.
		if npc.laneWp ~= wp or (npc.wp == #wps and now >= (npc.laneNext or 0)) then
			npc.laneNext = now + 0.4
			npc.laneWp, npc.laneAt = wp, API.LaneSpot(npc, wps, npc.wp)
		end
		if npc.laneAt then npc.moveTo = npc.laneAt end
	elseif spread > 0 and not npc.direct and wp.Action == Enum.PathWaypointAction.Walk and npc.wp < #wps then
		if npc.laneWp ~= wp then
			npc.laneWp, npc.laneAt = wp, nil
			local prev = wps[npc.wp - 1]
			local along = flat(wp.Position - (prev and prev.Position or feet))
			if along.Magnitude > 2 then
				local lane = ((npc.id or 0) * 0.618034) % 1 * 2 - 1
				local side = Vector3.new(-along.Z, 0, along.X).Unit
				local at = wp.Position + side * (lane * spread)
				if walkable(feet, at) then npc.laneAt = at end
			end
		end
		if npc.laneAt then npc.moveTo = npc.laneAt end
	end

	-- CAUGHT ON A CORNER: not a stud further in half a second, with the side
	-- of a wall or a crate in the way. Along it until that is clear.
	if not npc.heldAt or flat(npc.heldAt - feet).Magnitude > 1 then
		npc.heldAt, npc.heldSince = feet, now
	elseif now - npc.heldSince > 0.5 and npc.grounded then
		npc.heldSince = now
		local spot = API.RoundCorner(npc, npc.moveTo)
		npc.sidle = spot and { at = spot, till = now + 0.6 } or nil
	end
	if npc.sidle then
		if now < npc.sidle.till and flat(npc.sidle.at - feet).Magnitude > 0.3 then
			npc.moveTo = npc.sidle.at
		else
			npc.sidle = nil
		end
	end

	-- STUCK: meant to be moving and is not. A hop; then a fresh route; then
	-- a step to one side and another route.
	if npc.vel.Magnitude < 0.6 and npc.grounded then
		npc.stuckSince = npc.stuckSince or now
		local stuck = now - npc.stuckSince
		if stuck > 0.4 and not npc.stuckClimb then
			-- Against something it could step over if it were a little lower
			-- (the side of a ramp, a crate, a low wall): up onto it.
			npc.stuckClimb = true
			if API.ClimbOver(npc, npc.moveTo) then return end
		elseif stuck > 0.8 and not npc.stuckHop then
			npc.stuckHop = true
			npc.jump = true
		elseif stuck > 1.2 and npc.direct and not npc.stuckRepath then
			-- Walking straight and not getting anywhere: the straight-line
			-- test was wrong here. A real route, at once (travelTo).
			npc.stuckRepath = true
			npc.straightFailedAt = now
			npc.straightFailedGoal = npc.goal or wp.Position
			clearPath(npc)
			npc.direct = false
			npc.pathAt, npc.nextPathAt = 0, 0
			npc.nextThink = 0
		elseif stuck > 1.6 and not npc.stuckRepath then
			npc.stuckRepath = true
			npc.pathAt, npc.nextPathAt = 0, 0
			npc.direct = false
		elseif stuck > 2.6 then
			npc.stuckSince, npc.stuckHop, npc.stuckRepath, npc.stuckClimb = nil, nil, nil, nil
			local right = yawCF(npc.yaw).RightVector
			directTo(npc, npc.pos + right * (math.random() < 0.5 and -1 or 1) * 4)
			npc.pathAt, npc.nextPathAt = 0, 0
		end
	else
		npc.stuckSince, npc.stuckHop, npc.stuckRepath, npc.stuckClimb = nil, nil, nil, nil
	end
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

local function oneShot(npc, name)
	NPCAnim:FireAllClients(npc.model, name, npc.weapon or "")
end

local function reload(npc, now)
	local stats = npc.stats
	-- reloadScale / fireScale: a game mode's say (Zombies' perks on its
	-- companion) -- 0.5 reloads in half the time.
	npc.reloadUntil = now + ((stats and stats.reloadTime) or 2) * (tonumber(npc.reloadScale) or 1)
	oneShot(npc, "Reload")
	local key = weaponSoundKey(stats, "Reload")
	if key then soundAt(key, npc.pos) end
end

local function shoot(npc, now)
	local stats = npc.stats
	if not stats or not npc.target then return end
	-- Its hands busy: a knife, a grenade, a gun being swapped (NPCTactics).
	if API.Tactics and API.Tactics.Busy(npc, now) then return end
	if npc.reloadUntil and now < npc.reloadUntil then return end
	if npc.reloadUntil then
		npc.reloadUntil = nil
		npc.ammo = npc.magSize
		setRound(npc, true)
	end
	if npc.ammo <= 0 then
		-- Its other gun drawn, if that is quicker (NPCTactics); else a reload.
		if not (API.Tactics and API.Tactics.EmptyMag(npc, now)) then reload(npc, now) end
		return
	end

	local ws = weaponServer()
	if not (ws and ws.ShootFrom) then return end

	local def = npc.def
	local head = math.random() < (npc.headshotChance or def.headshotChance)
	local point = aimPointOf(npc.target, head)
	if not point then return end
	-- Someone in the water up to the chest: the head is what shows.
	if not head and Water.Contains(point) then
		point = aimPointOf(npc.target, true) or point
	end
	local origin = eyeOf(npc)

	-- THE AIM ERROR: the settled spread, wider for a moment after it spots
	-- someone, and wider again the faster they CROSS its view. Its aim trails
	-- a moving target by `trackLag` seconds, so the error is how far they
	-- get across in that time, as an angle: someone sprinting past close up
	-- is hard to hit, the same at range less so, and one coming straight at
	-- it -- a zed's charge -- or standing still, not at all. Measured from
	-- their feet between shots (not the aim point, which jumps between head
	-- and chest).
	local settle = 1 + (npc.settleBoost or 1.2) * math.exp(-(now - (npc.acquiredAt or now)) / 0.8)
	local feet = motionOf(npc.target)
	local across = 0
	if feet and npc.trackFeet and npc.trackAt and now > npc.trackAt and now - npc.trackAt < 1 then
		local v = flat(feet - npc.trackFeet) / (now - npc.trackAt)
		local los = flat(point - origin)
		if los.Magnitude > 0.1 then
			local u = los.Unit
			across = (v - u * v:Dot(u)).Magnitude
		else
			across = v.Magnitude
		end
	end
	-- A ROUND THAT FLIES (sv_ballistics) is aimed where they will be when
	-- it gets there -- led by how fast their feet were moving -- and above
	-- them by as far as it will drop on the way.
	if BulletPath.Ballistic(stats) then
		local speed, drop = BulletPath.BulletOf(stats)
		local t = (point - origin).Magnitude / math.max(speed, 1)
		if feet and npc.trackFeet and npc.trackAt and now > npc.trackAt and now - npc.trackAt < 1 then
			point += (feet - npc.trackFeet) / (now - npc.trackAt) * t
		end
		local g = tonumber(Config.Values.sv_gravity) or 72.7
		point += Vector3.new(0, 0.5 * g * drop * t * t, 0)
	end
	npc.trackFeet, npc.trackAt = feet, now
	local angular = math.deg(across / math.max((point - origin).Magnitude, 2))
	local tracking = math.min(angular * (tonumber(def.trackLag) or 0.12), 8)
	local spread = (npc.spread or def.spread) * settle * (npc.crouched and (tonumber(def.crouchSpread) or 1) or 1) + tracking

	-- The body fires (the client plays its Fire off the shot's own packet).
	local dir = cone((point - origin).Unit, spread)
	-- Its rounds pass through its own side: a soldier firing on a zed past
	-- another soldier does not drop him.
	local scale = def.damageScale
	if npcOf(npc.target) and tonumber(def.npcDamageScale) then scale = tonumber(def.npcDamageScale) end
	ws.ShootFrom(npc.model, npc.weapon, origin, dir, {
		damageScale = scale, stats = stats,
		through = function(model) return npcOf(model) ~= nil and friendOf(npc, model) end,
	})
	npc.ammo -= 1
	if npc.ammo <= 0 then setRound(npc, false) end
	npc.lastShotAt = now
	soundAt(weaponSoundKey(stats, "Fire"), origin)

	-- PACE: bursts for an automatic, a steady trigger finger otherwise --
	-- and, with something rushing it at close quarters, the trigger held.
	local interval = 60 / math.max(stats.fireRate or 400, 1) * (tonumber(npc.fireScale) or 1)
	local close = npc.rushed == true
	if stats.isAuto and close then
		npc.nextFire = now + interval
	elseif stats.isAuto then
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

-- Where players SEE it: every client draws an NPC a beat behind the server
-- (cl_interp), so a blow is measured from there -- not from a step ahead
-- that nobody can see, which landed swipes from out of reach.
local DRAWN_BEHIND = 0.1
local sampleHistory   -- defined with the history, below

local function drawnRoot(npc)
	if sampleHistory and #npc.history > 0 then
		return sampleHistory(npc, workspace:GetServerTimeNow() - DRAWN_BEHIND).Position
	end
	return npc.pos + Vector3.new(0, npc.hip, 0)
end

-- MELEE: a blow at arm's length. It lands if the target is still in reach
-- when the swing comes down. The body plays the kind's Melee animation if
-- it has one (animations.Melee); players have none of their own.
local function melee(npc, now)
	local m = npc.def.melee
	if type(m) ~= "table" or not npc.target then return end
	if now < (npc.nextMelee or 0) then return end
	local target = npc.target
	local point = aimPointOf(target, false)
	if not point then return end
	local reach = m.range or 3.5
	local d = point - drawnRoot(npc)
	if flat(d).Magnitude > reach + 0.5 or math.abs(d.Y) > 4 then return end

	npc.nextMelee = now + (m.cooldown or 1.2)
	oneShot(npc, "Melee")

	GameClock.Delay(m.windup or 0.3, function()
		if not npc.alive or not targetAlive(target) then return end
		local p2 = aimPointOf(target, false)
		if not p2 then return end
		local d2 = p2 - drawnRoot(npc)
		if flat(d2).Magnitude <= reach + 1.25 and math.abs(d2.Y) <= 4.5 then
			-- The blow's way: from the NPC to what it struck (a body that dies
			-- of it falls away from the claws).
			local push = flat(d2)
			hurt(target, m.damage or 25, { hitPart = "Torso", attacker = npc.model,
				direction = push.Magnitude > 1e-3 and push.Unit or nil, at = p2 })
			local key = npc.def.sounds and npc.def.sounds.melee
			if key then voiceAt(key, p2) end
		end
	end)
end

-- Where a melee NPC heads when close: its own place round the target, so a
-- crowd surrounds rather than queues.
-- (On the ground there, up or down a slope; past a wall or a ledge there is
-- no place to stand, and it goes straight for them.)
local function slotAround(npc, feet)
	local a = (npc.id * 2.39996) % (2 * math.pi)   -- golden angle: spread evenly
	local off = Vector3.new(math.cos(a), 0, math.sin(a)) * 2.2
	local up = Vector3.new(0, STEP_UP + 0.2, 0)
	if workspace:Raycast(feet + up, off, solid()) then return feet end
	local ground = workspace:Raycast(feet + off + up, Vector3.new(0, -STEP_UP - 2.2, 0), solid())
	return ground and ground.Position or feet
end

--=====================================================================
-- ITS OWN SIDE
--=====================================================================

-- THE CALL. What it has spotted, or what just hurt it, told to its own side
-- (its kind or faction) within def.alertRadius: who, and where. They turn
-- to it, come for it at a run, and spot it the moment it is in view. An
-- ally already fighting something in front of it carries on. One that was
-- only told does not pass it on until it sees it for itself, so word
-- spreads as far as eyes do. At most every ALERT_COOLDOWN.
local ALERT_COOLDOWN = 4
local function callOut(npc, threat, point, now)
	local radius = tonumber(npc.def.alertRadius) or 0
	if radius <= 0 or npc.def.senses == "omniscient" then return end
	if typeof(threat) ~= "Instance" or typeof(point) ~= "Vector3" then return end
	if now < (npc.nextCall or 0) then return end
	npc.nextCall = now + ALERT_COOLDOWN
	for _, ally in pairs(live) do
		if ally ~= npc and ally.alive and friendOf(npc, ally.model)
			and (ally.pos - npc.pos).Magnitude <= radius
			and wants(ally, threat) and not friendOf(ally, threat)
			and not (ally.visible and ally.target) then
			ally.alertUntil = now + 10
			ally.calledUntil = now + 8
			ally.awareness = ally.awareness or setmetatable({}, { __mode = "k" })
			ally.awareness[threat] = math.max(ally.awareness[threat] or 0, 0.8)
			ally.target = threat
			ally.lastSeenPos = point
			ally.lastSeenAt = now
		end
	end
	local key = npc.def.sounds and npc.def.sounds.alert
	if key then voiceAt(key, eyeOf(npc)) end
end

-- SOMEWHERE SAFER from a threat standing at `threat` (its feet): ground
-- 16-28 studs off, away from it (within 70 degrees of straight away),
-- further from it than here -- best out of its sight,
-- then far, then straight to run to. nil when nowhere qualifies.
local function saferSpot(npc, threat)
	local away = flat(npc.pos - threat)
	local here = away.Magnitude
	local base = here > 0.1 and math.atan2(away.Z, away.X) or math.random() * math.pi * 2
	local threatEye = threat + Vector3.new(0, 4.5, 0)
	local best, bestScore = nil, -math.huge
	for _ = 1, 10 do
		local a = base + rand(-1.2, 1.2)
		local r = rand(16, 28)
		local spot = leashed(npc, npc.pos + Vector3.new(math.cos(a) * r, 0, math.sin(a) * r))
		local ground = groundBelow(spot + Vector3.new(0, 6, 0), 30)
		if ground and not (landBound(npc) and wet(ground)) then
			local fromThreat = flat(ground - threat).Magnitude
			-- Somewhere it can get to: in a straight line, or out of sight
			-- (behind cover, round a corner) -- not a long way round to
			-- somewhere just as exposed.
			local hidden = not clearLine(threatEye, ground + Vector3.new(0, npc.hip + 1, 0))
			if fromThreat > here + 6 and (hidden or walkable(npc.pos, ground)) then
				local score = fromThreat + (hidden and 30 or 0) + (walkable(npc.pos, ground) and 8 or 0)
				if score > bestScore then best, bestScore = ground, score end
			end
		end
	end
	return best
end

-- Something that fights at arm's length: an NPC with no gun (a zed).
local function rusher(who)
	local other = npcOf(who)
	return other ~= nil and other.stats == nil
end

-- How far it could go along `dir` (flat, unit) before a wall, up to `most`:
-- its hull swept at waist height, so a step is not a wall.
local function roomAlong(npc, dir, most)
	local hull = npc.hullSize
	local size = Vector3.new(hull.X, math.max(hull.Y - STEP_UP - 0.2, 0.5), hull.Z)
	local hit = workspace:Blockcast(CFrame.new(npc.pos + Vector3.new(0, STEP_UP + 0.1 + size.Y / 2, 0)), size, dir * most, solid())
	return hit and hit.Distance or most
end

-- BACKING OFF A RUSH: a spot a few studs back from what is coming at it,
-- the way with the most room -- straight away if it is open, else round to
-- either side, never into a wall or a corner (or off dry land, if it keeps
-- to it). nil when it is boxed in: then it stands and fires.
local function backOff(npc, threat)
	local away = flat(npc.pos - threat)
	local base = away.Magnitude > 0.1 and math.atan2(away.Z, away.X) or math.random() * math.pi * 2
	local best, bestScore = nil, -math.huge
	for i = -4, 4 do
		local a = base + i * (math.pi / 8)   -- straight away, and up to 90 degrees round
		local dir = Vector3.new(math.cos(a), 0, math.sin(a))
		local room = roomAlong(npc, dir, 16)
		if room > 4 then
			local spot = leashed(npc, npc.pos + dir * math.min(room - 2, 8))
			local ground = groundBelow(spot + Vector3.new(0, 3, 0), 10)
			if ground and math.abs(ground.Y - npc.pos.Y) < STEP_UP + 1
				and not (landBound(npc) and wet(ground)) then
				-- Room ahead counts most (a corner is a trap), then distance
				-- from the threat, then keeping close to straight away.
				local score = room * 1.5 + flat(ground - threat).Magnitude - math.abs(i) * 1.2
				if score > bestScore then best, bestScore = ground, score end
			end
		end
	end
	return best
end

--=====================================================================
-- THINKING
--=====================================================================

--=====================================================================
-- STRANDED: a melee NPC that can't get to what it is after
--=====================================================================
local VANTAGE_RINGS = { 6, 10, 15, 21 }

local function spotKey(p)
	return math.floor(p.X / 3) .. ":" .. math.floor(p.Y / 3) .. ":" .. math.floor(p.Z / 3)
end

-- Somewhere to stand and see them from: the closest its route got, or a
-- point on a ring round them -- on the ground near its own level, with room
-- for its body and a clear line from its eyes to their head. The nearest
-- such, to it and to them; none it has already found it can't get to.
local function vantageFor(npc, feet, head, st)
	local eyeUp = rootHeight(npc) + 1.5
	local best, bestScore = nil, math.huge
	local function try(p)
		if not p or st.tried[spotKey(p)] then return end
		if math.abs(p.Y - npc.pos.Y) > 8 then return end
		if landBound(npc) and wet(p) then return end
		if not clearLine(p + Vector3.new(0, eyeUp, 0), head) then return end
		solid()
		local parts = workspace:GetPartBoundsInBox(CFrame.new(p + Vector3.new(0, 2.7, 0)), Vector3.new(1.6, 4.4, 1.6), solidOverlap)
		if #parts > 0 then return end
		local score = (p - npc.pos).Magnitude + flat(p - feet).Magnitude
		if score < bestScore then best, bestScore = p, score end
	end
	try(st.closest)
	for _, radius in ipairs(VANTAGE_RINGS) do
		for i = 0, 7 do
			local a = (i + (radius % 2) * 0.5) * math.pi / 4
			try(groundBelow(feet + Vector3.new(math.cos(a) * radius, 2, math.sin(a) * radius), 40))
		end
	end
	return best and { pos = best, feet = feet, at = GameClock.Now() } or nil
end

-- WHETHER THEY CAN BE REACHED, asked on the side: a route straight to
-- their feet, worked out off the frame (within PATH_BUDGET). `onResult`
-- gets whether it gets there (nil: no route could start from here, so no
-- answer), and the closest point it got to.
local function testReach(npc, feet, onResult)
	if npc.reachTesting or not API.Slots:Free() then return end
	task.spawn(function()
		local path = API.Route(npc, "reachTesting", nil, feet)
		if not (path and npc.alive) then return end
		local status = path.Status
		local reached, last = nil, nil
		if routed(status) then
			local wps = path:GetWaypoints()
			last = wps[#wps] and wps[#wps].Position or nil
			reached = routeReaches(npc, last, feet)
		end
		if reached == false then
			-- (Or over a jump pad.)
			local ok2, over = pcall(API.Pads.Reaches, API.Pads, npc, npc.pos, npc.target, feet)
			if not npc.alive then return end
			if ok2 and over ~= false then reached = over end
		end
		onResult(reached, last)
	end)
end

-- Who it has in sight now, by its kind's senses: them, their chest, how far.
function API.Perceive(npc, now, dt)
	if npc.def.senses == "omniscient" then return perceiveAll(npc) end
	return perceiveSight(npc, now, dt)
end

-- IT SEES `seen`, their chest at `point`: its target, and -- newly seen -- how
-- long before it fires.
function API.Spot(npc, now, seen, point)
	local def = npc.def
	-- THE REACTION is to SEEING them, not to knowing of them: being shot
	-- names the shooter as the target before it has turned round, and
	-- keying this on the target changing let it fire the instant it
	-- did -- shoot one in the back and the shot came straight back.
	if npc.spotted ~= seen then
		-- Already firing (a shot a moment ago): the SPRAY CARRIES OVER.
		-- No fresh reaction and no new burst: it swings its aim onto the
		-- new target -- as long as that takes, at `swingRate` -- and
		-- keeps the trigger down, a little less accurate for a moment
		-- (`switchSpread`). Otherwise a new sighting: the full reaction,
		-- and the full settling-in.
		local firing = npc.stats ~= nil and npc.lastShotAt ~= nil and now - npc.lastShotAt < 0.7
		npc.spotted = seen
		npc.acquiredAt = now
		if firing then
			local to = flat(point - eyeOf(npc))
			local swing = 0
			if to.Magnitude > 0.1 then
				swing = math.deg(math.acos(math.clamp(facingOf(npc):Dot(to.Unit), -1, 1)))
			end
			local swingTime = swing / math.max(tonumber(def.swingRate) or 600, 1)
			local most = math.max(tonumber(def.reaction) or 0.45, 0.05)   -- never slower than a fresh sighting
			npc.nextFire = math.max(npc.nextFire or 0, now + math.clamp(swingTime, 0.05, most))
			npc.settleBoost = tonumber(def.switchSpread) or 0.5
		else
			npc.nextFire = math.max(npc.nextFire or 0, now + def.reaction * rand(0.7, 1.3))
			npc.burstLeft = math.floor(pick(def.burst) + 0.5)
			npc.settleBoost = 1.2
		end
		callOut(npc, seen, point, now)
	end
	npc.target = seen
	npc.visible = true
	npc.lastSeenPos = point
	npc.lastSeenAt = now
	npc.investigatePos = nil
end

-- DOWN IN A LAST STAND, and firing from there (NPCDowned).
API.Downed = require(script.Parent:WaitForChild("NPCDowned")).Bind({
	perceive = API.Perceive, spot = API.Spot, targetAlive = targetAlive, turnToward = turnToward,
	eyeOf = eyeOf, shoot = shoot, flat = flat,
	disabled = function() return Config.Values.ai_disable == true end,
})

local function think(npc, now, dt)
	local def = npc.def
	local was = npc.state

	local seen, point, dist = API.Perceive(npc, now, dt)
	-- ARM'S LENGTH for a melee NPC is along the ground, from its middle: a
	-- player lying prone at its feet is in reach, though their torso is
	-- four studs below its eyes (and so never was).
	if seen and point and dist and not npc.stats then
		local fromRoot = point - (npc.pos + Vector3.new(0, rootHeight(npc), 0))
		if math.abs(fromRoot.Y) <= 4 then dist = math.min(dist, flat(fromRoot).Magnitude) end
	end

	if seen then
		API.Spot(npc, now, seen, point)
		npc.state = (dist <= engageRange(npc) + (npc.stats and 0 or 1)) and "attack" or "chase"
	else
		npc.visible = false
		npc.spotted = nil
		if npc.target and (not targetAlive(npc.target) or now - (npc.lastSeenAt or 0) > def.memory) then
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

	-- ITS HANDS (NPCTactics): a knife for one on top of it, a grenade into a
	-- crowd, its own gun back and topped up when it is quiet.
	if API.Tactics then API.Tactics.Step(npc, now, seen, dist) end

	-- THE WATER'S EDGE. A land-bound NPC does not go in after anyone: it
	-- chases a target in the water only as far as the shore (dryGoal), and,
	-- armed and with them in sight, shoots from there -- however far, within
	-- its gun's range -- until it loses them (a dive) and, after its memory,
	-- interest. Unarmed, it waits at the edge.
	if seen and npc.state == "chase" and landBound(npc) then
		local feet = motionOf(seen)
		if feet and wet(feet) then
			local edge = dryGoal(npc, feet)
			if npc.stats and flat(edge - npc.pos).Magnitude < 4
				and dist <= (tonumber(npc.stats.range) or 300) then
				npc.state = "attack"
			end
		end
	end

	-- IN A FIGHT THE LEASH IS OFF: it chases, searches and runs for cover
	-- wherever that takes it. Back to its rounds (roam, guard) -- or only
	-- looking into a noise -- it is on again, and it walks home.
	npc.unleashed = npc.state == "attack" or npc.state == "chase" or npc.state == "search"
		or npc.retreatUntil ~= nil

	-- TOO CLOSE. Armed, with what it is fighting on top of it, it breaks off
	-- and sprints for somewhere safer (saferSpot) -- out of its sight if
	-- there is such a place -- then turns and fights from there. Every few
	-- seconds at most, so it cannot be herded about forever.
	if npc.retreatUntil and (now >= npc.retreatUntil or not (npc.target and targetAlive(npc.target))
		or (npc.retreatGoal and flat(npc.retreatGoal - npc.pos).Magnitude < 3)) then
		npc.retreatUntil, npc.retreatGoal = nil, nil
	end
	local retreatRange = tonumber(def.retreatRange) or 0
	if not npc.retreatUntil and npc.stats and retreatRange > 0 and seen and dist and dist < retreatRange
		and not rusher(seen) and now >= (npc.nextRetreat or 0) then
		npc.nextRetreat = now + rand(5, 8)
		local goal = saferSpot(npc, motionOf(seen) or point)
		if goal then
			npc.retreatGoal = goal
			npc.retreatUntil = now + 4
			stop(npc)
			travelTo(npc, goal, now)
		end
	end
	if npc.retreatUntil then npc.state = "retreat" end

	-- CAN'T GET TO THEM. A melee NPC whose target is somewhere its routes
	-- don't reach -- up on something it can't climb, across a gap -- stops
	-- running at the wall: it goes to a spot it can see them from and waits
	-- there, facing them. With nowhere like that it stands, lost (its
	-- IdleConfused), and a game mode may send it back (API.Stranded). Every
	-- few seconds it asks again whether they can be reached.
	if not npc.stats and npc.target and targetAlive(npc.target)
		and (npc.state == "chase" or npc.state == "search") then
		local feet = chaseFeet(npc.target)
		local st = npc.stranded
		if st and st.target ~= npc.target then
			st = nil
			npc.stranded = nil
		end
		-- A route to them that fell short is checked once more, straight to
		-- their feet (a place beside them can be in a wall): only if that
		-- falls short too is it stranded.
		if not st and feet then
			local r = npc.pathReach
			if r and not r.ok and now - r.at < 4 and flat(r.goal - feet).Magnitude < 8
				and math.abs(r.goal.Y - feet.Y) < 6 then
				local target = npc.target
				testReach(npc, feet, function(reached, last)
					if npc.pathReach == r then npc.pathReach = nil end
					-- Stuck with no route at all, and still none: a no too.
					if reached == nil and r.stuck then reached = false end
					-- Only a definite no: a route that started and fell short.
					if reached ~= false or npc.stranded or npc.target ~= target then return end
					local at = GameClock.Now()
					API.Ways:Learn(npc, target, feet, false)
					npc.stranded = { target = target, since = at, tried = {}, closest = last or r.last, nextCheck = at + 3 }
					stop(npc)
				end)
			end
		end
		if st and feet then
			npc.state = "stranded"
			-- (Straight below it: over the edge, then.)
			if API.DropTo(npc, feet, now) then npc.stranded, npc.state = nil, "chase" end
			-- They came down, a door opened: back to the chase.
			if now >= st.nextCheck then
				st.nextCheck = now + 3
				testReach(npc, feet, function(reached)
					if reached and npc.stranded == st then
						npc.stranded = nil
						npc.confused = nil
					end
				end)
			end
		end
	elseif npc.stranded and (npc.state == "attack" or not npc.target) then
		npc.stranded = nil
	end
	if npc.state ~= "stranded" then npc.confused = nil end
	if npc.state == "stranded" then npc.unleashed = true end

	-- AN ORDER (API.Order: a game mode's): there first, whatever it can
	-- see -- a zombie to its window, then in through it. Its arms still
	-- work on the way: anyone in reach gets a swing (step).
	if npc.order then
		npc.state = "order"
		npc.confused = nil
		npc.unleashed = true
		npc.retreatUntil, npc.retreatGoal = nil, nil
	end

	-- Crouched only while it stands and shoots (or its own mind says so).
	if npc.state ~= "attack" then npc.crouched = npc.stoop == true end

	npc.faceMove = true
	if npc.state == "attack" then
		npc.faceMove = false
		if not npc.stats then
			-- Melee: keep closing to its place round the target.
			npc.moveSpeed = npc.runSpeed
			local feet = chaseFeet(npc.target)
			if feet then travelTo(npc, slotAround(npc, feet), now) end
		else
			npc.moveSpeed = npc.walkSpeed
			-- Arriving from a chase: stop running the old path, and plant
			-- before the first side-step.
			if was ~= "attack" then
				stop(npc)
				npc.nextStrafe = now + rand(0.8, 2)
				npc.nextStance = 0
			end
			-- A RUSH: something that fights at arm's length coming at it. It
			-- backs off at a run, facing it and firing (the trigger held: see
			-- shoot), the way with the most room; boxed in, it stands and
			-- fires. Re-picked every moment, or at once when it stops.
			local kiteRange = tonumber(def.kiteRange) or 0
			local rushFeet = (kiteRange > 0 and seen and dist and dist < kiteRange and rusher(seen)) and motionOf(seen) or nil
			npc.rushed = rushFeet ~= nil or nil
			if rushFeet then
				npc.crouched = false
				npc.moveSpeed = npc.runSpeed
				if now >= (npc.nextBackOff or 0) or flat(npc.vel).Magnitude < 1 then
					npc.nextBackOff = now + 0.4
					-- Away from all of them, the nearer counting more (NPCTactics).
					local spot = backOff(npc, API.Tactics and API.Tactics.Away(npc, rushFeet, kiteRange) or rushFeet)
					if spot then directTo(npc, spot) else stop(npc) end
				end
			end
			-- LONG RANGE: it may settle into a crouch for a steadier aim
			-- (crouchSpread), decided afresh every few seconds; up again if
			-- the target comes in close.
			local crouchRange = tonumber(def.crouchRange) or 0
			if now >= (npc.nextStance or 0) then
				npc.nextStance = now + rand(3, 6)
				npc.crouched = crouchRange > 0 and dist ~= nil and dist > crouchRange
					and math.random() < (tonumber(def.crouchChance) or 0.6)
			end
			if npc.crouched and dist and dist < crouchRange * 0.7 then npc.crouched = false end
			if rushFeet then
				npc.crouched = false   -- (backing off, above)
			elseif npc.crouched then
				stop(npc)
			-- A side-step now and then, so it is not a standing target.
			elseif now >= (npc.nextStrafe or 0) then
				local strafe = type(def.strafe) == "table" and def.strafe or {}
				npc.nextStrafe = now + (pick(strafe.every) or rand(1.5, 3.5))
				local right = yawCF(npc.yaw).RightVector
				local spot = leashed(npc, npc.pos + right * (math.random() < 0.5 and -1 or 1) * (pick(strafe.far) or rand(3, 7)))
				if walkable(npc.pos, spot) and not (landBound(npc) and wet(spot)) then
					directTo(npc, spot)
				else
					stop(npc)
				end
			end
		end
	elseif npc.state == "order" then
		local order = npc.order
		npc.moveSpeed = order.walk and npc.walkSpeed or (order.sprint and npc.sprintSpeed) or npc.runSpeed
		-- (On the same floor, too: right under it, or over it, is not there.)
		if flat(order.goal - npc.pos).Magnitude > order.within or math.abs(order.goal.Y - npc.pos.Y) > 6 then
			order.arrived = nil
			if order.direct then
				if not npc.waypoints then directTo(npc, order.goal) end
			else
				travelTo(npc, order.goal, now)
			end
		else
			stop(npc)
			npc.faceMove = false
			order.arrived = order.arrived or now
		end
	elseif npc.state == "chase" then
		npc.moveSpeed = npc.runSpeed
		local feet = chaseFeet(npc.target) or (npc.lastSeenPos - Vector3.new(0, 4.5, 0))
		-- Close in on melee: its own place round them -- so a crowd wraps
		-- round you rather than queueing behind one leader. Further out,
		-- straight at you (ai:Tune's slotRange, 12 studs by default).
		local slotRange = npc.tune and tonumber(npc.tune.slotRange) or 12
		if not npc.stats and (feet - npc.pos).Magnitude < slotRange then feet = slotAround(npc, feet) end
		if not API.DropTo(npc, feet, now) then travelTo(npc, feet, now) end
	elseif npc.state == "stranded" then
		local st = npc.stranded
		local feet = motionOf(npc.target) or npc.pos
		local head = feet + Vector3.new(0, 4.5, 0)
		npc.moveSpeed = npc.walkSpeed
		local v = st.spot
		if v then
			local r = npc.pathReach
			if r and not r.ok and r.at > v.at and flat(r.goal - v.pos).Magnitude < 3 then
				-- The way there doesn't get there either.
				st.tried[spotKey(v.pos)] = true
				v = nil
			elseif flat(v.pos - npc.pos).Magnitude <= 2.5 and not clearLine(eyeOf(npc), head) then
				-- There, and they're out of sight from it now.
				st.tried[spotKey(v.pos)] = true
				v = nil
			elseif flat(v.feet - feet).Magnitude > 8 then
				v = nil   -- they've moved on: look again
			end
			st.spot = v
		end
		if not v and now >= (st.nextPick or 0) then
			st.nextPick = now + 1.5
			v = vantageFor(npc, feet, head, st)
			st.spot = v
		end
		if v and flat(v.pos - npc.pos).Magnitude > 2.5 then
			travelTo(npc, v.pos, now)
			npc.confused = nil
		else
			stop(npc)
			npc.faceMove = false
			if clearLine(eyeOf(npc), head) then
				npc.confused = nil
			else
				npc.confused = npc.confused or now
			end
		end
	elseif npc.state == "retreat" then
		npc.moveSpeed = npc.sprintSpeed or npc.runSpeed
		if npc.retreatGoal and not npc.waypoints and not npc.computing then
			travelTo(npc, npc.retreatGoal, now)
		end
	elseif npc.state == "search" then
		-- Called to it by its own side: at a run.
		npc.moveSpeed = (now < (npc.calledUntil or 0)) and npc.runSpeed or npc.walkSpeed
		local goal = npc.lastSeenPos and leashed(npc, npc.lastSeenPos - Vector3.new(0, 4.5, 0))
		if goal and flat(goal - npc.pos).Magnitude > 3 then
			travelTo(npc, goal, now)
		else
			stop(npc)
		end
	elseif npc.state == "investigate" then
		-- Turn to it first; then, if it is out of sight or far, go and see.
		if was ~= "investigate" then npc.investigateFrom = now end
		npc.moveSpeed = npc.walkSpeed * 0.8
		local goal = leashed(npc, npc.investigatePos)
		if flat(goal - npc.pos).Magnitude > 6 and now - (npc.investigateFrom or now) > 0.8 then
			travelTo(npc, goal, now)
		else
			npc.faceMove = false
			stop(npc)
		end
	elseif npc.state == "roam" then
		npc.moveSpeed = npc.walkSpeed * 0.6
		-- KEEPING OFF its home's middle (SetHome's keepOff: a companion
		-- that keeps near you without walking into you): back into its area
		-- on its own side, not to the middle, and a step back out when
		-- the middle comes to it.
		local keep = math.min(npc.keepOff or 0, npc.roam)
		local away = flat(npc.pos - npc.home)
		local function ring()
			local dir = away.Magnitude > 0.5 and away.Unit
				or Vector3.new(math.cos(math.random() * math.pi * 2), 0, math.sin(math.random() * math.pi * 2)).Unit
			local spot = npc.home + dir * (keep + (npc.roam - keep) * 0.35)
			return groundBelow(spot + Vector3.new(0, 6, 0), 30) or npc.home
		end
		if away.Magnitude > npc.roam + 4 then
			-- Strayed (a chase, a search): walk back into its area.
			npc.moveSpeed = npc.walkSpeed
			travelTo(npc, keep > 0 and ring() or npc.home, now)
		elseif keep > 0 and away.Magnitude < keep * 0.6 and now >= (npc.nextBackOff or 0) then
			npc.nextBackOff = now + 1.5
			npc.nextRoam = now + rand(4, 9)
			travelTo(npc, ring(), now)
		elseif not npc.waypoints and now >= (npc.nextRoam or 0) then
			npc.nextRoam = now + rand(4, 9)
			local a = math.random() * math.pi * 2
			local r = keep + math.random() * (npc.roam - keep)
			local spot = npc.home + Vector3.new(math.cos(a) * r, 0, math.sin(a) * r)
			local ground = groundBelow(spot + Vector3.new(0, 6, 0), 30)
			if ground and not (landBound(npc) and wet(ground)) then travelTo(npc, ground, now) end
		end
	else -- guard: back to its post, then stand
		if flat(npc.pos - npc.home).Magnitude > 3 then
			npc.moveSpeed = npc.walkSpeed
			travelTo(npc, npc.home, now)
		else
			stop(npc)
		end
	end

	-- IDLE HANDS. On its rounds or its post, now and then it looks its weapon
	-- over (the weapon's Inspect, on its arms), pausing its stroll for it.
	-- Not straight after a fight: the clock is held off while it is busy.
	if npc.nextInspect then
		if npc.state ~= "roam" and npc.state ~= "guard" then
			npc.nextInspect = math.max(npc.nextInspect, now + 8)
		elseif npc.stats and now >= npc.nextInspect and not (npc.reloadUntil and now < npc.reloadUntil) then
			npc.nextInspect = now + (pick(def.inspectEvery) or 30)
			oneShot(npc, "Inspect")
			local key = weaponSoundKey(npc.stats, "Inspect")
			if key then soundAt(key, npc.pos) end
			npc.nextRoam = math.max(npc.nextRoam or 0, now + 3)
		end
	end
end

--=====================================================================
-- WHAT EVERY CLIENT IS TOLD
--=====================================================================
-- The state a player's own client would send for its body: the animation
-- state by the same names (Idle, Walk, Sprint, Jump, Fall), its speed as a
-- share of sv_maxspeed, the look pitch, the weapon.

local JUMP_POSE_TIME = 0.31

local function animState(npc)
	if npc.downed then return "Downed", 1 end   -- (its root tipped over to match: rootCF)
	-- Crawling (API.Crawl): the prone pose, its crawl paced against a
	-- player's (mv_proneSpeed), so the arms keep time with the floor.
	if npc.crawling then
		local speed = flat(npc.vel).Magnitude
		if speed < 0.5 then return "Prone", 1 end
		return "ProneMove", math.clamp(speed / math.max(tonumber(Config.Values.mv_proneSpeed) or 9, 0.1), 0.2, 2)
	end
	if npc.gliding then return "Idle", 1 end
	-- Afloat (its feet off the bottom): the swim, at its pace.
	if npc.swimming and not npc.grounded then
		local ref = math.max((tonumber(npc.walkSpeed) or 14) * (tonumber(Config.Values.sv_swimspeed) or 0.8), 0.01)
		return "Swim", math.clamp(flat(npc.vel).Magnitude / ref, 0.35, 1.5)
	end
	if not npc.grounded then
		local since = GameClock.Now() - (npc.jumpedAt or -math.huge)
		return (since < JUMP_POSE_TIME) and "Jump" or "Fall", 1
	end
	local speed = flat(npc.vel).Magnitude
	local run = tonumber(Config.Values.sv_maxspeed) or 22.7
	if npc.crouched then
		if speed < 1 then return "CrouchIdle", 1 end
		return "CrouchWalk", math.clamp(speed / math.max(run, 0.01), 0.1, 2)
	end
	-- Standing about lost (stranded, out of sight of who it is after).
	if speed < 1 then return npc.confused and "IdleConfused" or "Idle", 1 end
	-- The run is measured against the sprint speed it is for, as a
	-- player's is (Visuals, cycleRatio), or it plays too fast. A kind can
	-- say at what pace it runs (runAnimAt: a zombie runner) and the paces
	-- its walk and run are made for (walkPace, runPace).
	local def = npc.def
	local runAt = tonumber(def.runAnimAt)
	if (runAt and speed >= runAt) or (not runAt and speed > run + 1) then
		local sprint = tonumber(def.runPace) or math.max(tonumber(Config.Values.sv_sprintspeed) or 29.1, run)
		return "Sprint", math.clamp(speed / math.max(sprint, 0.01), 0.1, 2)
	end
	local walkPace = tonumber(def.walkPace) or run
	return "Walk", math.clamp(speed / math.max(walkPace, 0.01), 0.1, 2)
end

local function rootCF(npc)
	if npc.crawling then
		return CFrame.new(npc.pos + Vector3.new(0, CRAWL_HEIGHT, 0)) * yawCF(npc.yaw)
			* CFrame.Angles(math.rad(-CRAWL_TILT), 0, 0)
	end
	if (npc.lie or 0) > 0 then return API.Downed.Root(npc, rootHeight(npc), yawCF(npc.yaw)) end
	return CFrame.new(npc.pos + Vector3.new(0, rootHeight(npc), 0)) * yawCF(npc.yaw)
end

local function recordHistory(npc, t)
	local h = npc.history
	table.insert(h, { t = t, cf = rootCF(npc) })
	while #h > 2 and t - h[1].t > HISTORY_SECONDS do table.remove(h, 1) end
end

function sampleHistory(npc, t)
	local h = npc.history
	if #h == 0 then return rootCF(npc) end
	if t >= h[#h].t then return h[#h].cf end
	if t <= h[1].t then return h[1].cf end
	for i = 1, #h - 1 do
		local a, b = h[i], h[i + 1]
		if t >= a.t and t <= b.t then
			local span = b.t - a.t
			return a.cf:Lerp(b.cf, span > 0 and (t - a.t) / span or 0)
		end
	end
	return h[#h].cf
end

-- Where the server's own copy of the body stands. Clients draw from NPCSync;
-- this is for anything on the server that looks at the parts, and for a
-- client that has not had a packet yet.
local function place(npc)
	local cf = rootCF(npc)
	npc.body.CFrame = CFrame.new(npc.pos + Vector3.new(0, npc.body.Size.Y / 2, 0)) * yawCF(npc.yaw)
	npc.root.CFrame = cf
end

--=====================================================================
-- THE FRAME
--=====================================================================

local function step(npc, now, dt)
	if not npc.alive then return end
	-- DOWN in a last stand (Health: Downed on its body, from a lethal hit
	-- with LastStand): it lies where it fell, firing at what it can see
	-- (NPCDowned), until it is stood up (GetUp) or bleeds out.
	local down = npc.model and npc.model:GetAttribute("Downed") == true
	if down ~= (npc.downed == true) then
		stop(npc)
		npc.order, npc.gliding = nil, nil
		if npc.climbing then
			npc.climbing = nil
			if npc.model then npc.model:SetAttribute("PoseAct", nil) end
		end
		API.Downed.Set(npc, down)
	end
	API.Downed.Ease(npc, dt)
	if npc.downed then
		API.Downed.Step(npc, now, dt, THINK_EVERY * rand(0.8, 1.2))
		moveBody(npc, dt)
		return
	end
	if npc.gliding then
		stepGlide(npc, dt)
		return
	end
	-- STUNNED (API.Stun: a shock) or THROWN (API.Push: a blast): no steps,
	-- no swings, no turning -- carried on as it was thrown and falling where
	-- it falls -- until it ends; a thrown one staggers a moment once it
	-- lands. Stunned on its body while it lasts, for a game mode's own
	-- attacks (Zombies' swipes and boards) to wait on too.
	local held = npc.flung == true or (npc.stunUntil ~= nil and now < npc.stunUntil)
	if npc.model and (npc.model:GetAttribute("Stunned") == true) ~= held then
		npc.model:SetAttribute("Stunned", held or nil)
	end
	if held then
		npc.moveTo = nil
		npc.nextThink = 0   -- back to its order the moment it wears off
		if npc.flung and npc.grounded and now >= (npc.flungAt or 0) + 0.15 then
			npc.flung = nil
			npc.stunUntil = math.max(npc.stunUntil or 0, now + (npc.flungStagger or 0.5))
		elseif npc.flung and now >= (npc.flungAt or 0) + 4 then
			-- Thrown and never landed (wedged in a wall or a ceiling, caught
			-- on a ledge it can't stand on): its own mind again, or it would
			-- hang there for good, thinking nothing -- and a game mode
			-- waiting on it (Zombies' last one) would wait for ever.
			npc.flung = nil
		end
		moveBody(npc, dt)
		return
	end
	if Config.Values.ai_disable then
		npc.moveTo = nil
		moveBody(npc, dt)
		return
	end
	if now >= (npc.nextThink or 0) then
		local thinkDt = math.min(now - (npc.lastThink or now), 0.5)
		npc.lastThink = now
		npc.nextThink = now + THINK_EVERY * rand(0.8, 1.2)
		-- Its own mind first (a behaviour), which may steer it all itself.
		local handled = false
		if npc.behavior then
			handled = Behaviors.Call(npc, "Think", now, thinkDt) == true
			if not npc.alive or live[npc.model] ~= npc then return end   -- sent away
		end
		if not handled then think(npc, now, thinkDt) end
	end
	followPath(npc, now)
	API.Slip(npc, now)
	moveBody(npc, dt)

	-- FACING: at whatever it is fighting or looking at; otherwise the way
	-- it is walking.
	local pitchTo = 0
	-- (Under an order it may fight under: on the way, at what it can see.)
	local onTheWay = npc.state == "order" and npc.order ~= nil and npc.order.fight and not npc.order.arrived
		and npc.stats ~= nil and npc.visible == true and npc.target ~= nil
	if (npc.state == "attack" or onTheWay) and npc.lastSeenPos then
		turnToward(npc, npc.lastSeenPos, dt, npc.stats and 540 or 720)
		local eye = eyeOf(npc)
		local d = npc.lastSeenPos - eye
		pitchTo = math.deg(math.atan2(d.Y, math.max(flat(d).Magnitude, 0.1)))
		if npc.stats then
			if npc.visible and now >= (npc.nextFire or 0) then shoot(npc, now) end
		else
			melee(npc, now)
		end
	elseif npc.state == "order" then
		-- Under orders: facing its way, or what it was told to once there
		-- (a zombie at its window, the boards); a swing at anyone in reach.
		if npc.faceMove and flat(npc.vel).Magnitude > 0.5 then
			-- (Or a look to one side as it goes: AI:Glance.)
			local aside = npc.glance and now < npc.glance.till and npc.glance.turn or 0
			turnToward(npc, npc.pos + yawCF(aside) * flat(npc.vel), dt, aside ~= 0 and 300 or 480)
		elseif npc.order and npc.order.face then
			turnToward(npc, npc.order.face, dt, 480)
		end
		if not npc.stats and npc.target then melee(npc, now) end
	elseif npc.state == "stranded" then
		-- Walking to where it can see them; there, watching them; lost,
		-- left as it is (its IdleConfused does the looking about).
		if npc.faceMove and flat(npc.vel).Magnitude > 0.5 then
			turnToward(npc, npc.pos + npc.vel, dt, 480)
		elseif npc.target and not npc.confused then
			local feet = motionOf(npc.target)
			if feet then turnToward(npc, feet, dt, 360) end
		end
		if npc.target then melee(npc, now) end
	elseif npc.state == "investigate" and npc.investigatePos and not npc.faceMove then
		turnToward(npc, npc.investigatePos, dt, 300)
	elseif npc.faceMove and flat(npc.vel).Magnitude > 0.5 then
		turnToward(npc, npc.pos + npc.vel, dt, 480)
	end
	npc.pitch += (pitchTo - npc.pitch) * math.clamp(dt * 10, 0, 1)
	-- Into and out of a crouch over a moment, not in one frame.
	npc.crouchAmt = (npc.crouchAmt or 0) + ((npc.crouched and 1 or 0) - (npc.crouchAmt or 0)) * math.clamp(dt * 8, 0, 1)

	-- Off the map.
	if npc.pos.Y < workspace.FallenPartsDestroyHeight + 20 then
		Health.Kill(npc.model, nil, "world")
	end
end

--=====================================================================
-- LIFE AND DEATH
--=====================================================================

local function bury(npc, delay)
	GameClock.Delay(delay, function()
		if npc.body and npc.body.Parent then npc.body:Destroy() end
	end)
end

local function onDeath(model, attacker)
	local npc = live[model]
	if not npc then return end
	npc.alive = false
	npc.state = "dead"
	live[model] = nil
	clearPath(npc)
	place(npc)
	CollectionService:RemoveTag(model, AIM_TAG)
	NPCLook.EyesOut(model)   -- (its ragdoll drops them too)
	-- Everyone stops drawing it from the stream and lays it down: as a
	-- ragdoll, carried on at how it was moving and pushed by what killed it
	-- (BodyDied, the remote players' deaths use) -- or, with ragdolls off on
	-- a client, its Death animation.
	local vel = Vector3.new(npc.vel.X, npc.vy or 0, npc.vel.Z)
	BodyDied:FireAllClients(model, Health.RagdollInfo(model, vel, { weapon = npc.weapon or "" }))
	-- ITS GUN ON THE FLOOR, as a pickup anyone can take (sv_dropOnDeath) --
	-- unless the kind drops its own (dropWeapon = false: Entropy Station's
	-- soldiers, whose onDeath does) or its spawner said no drops.
	if npc.weapon and npc.weapon ~= "" and not npc.noDrops and npc.def.dropWeapon ~= false
		and Config.Values.sv_dropOnDeath ~= false and Registry.Drops and Registry.Drops.Spawn then
		local at = (npc.pos or model:GetPivot().Position) + Vector3.new(0, 1.5, 0)
		local turn = CFrame.Angles(math.random() * math.pi * 2, math.random() * math.pi * 2, math.random() * math.pi * 2)
		local spare = (npc.stats and tonumber(npc.stats.magSize)) or nil
		local ok, err = pcall(Registry.Drops.Spawn, npc.weapon, CFrame.new(at) * turn, {
			velocity = Vector3.new(npc.vel.X, 0, npc.vel.Z) * 0.5 + Vector3.new(0, 6, 0),
			ammo = math.max(tonumber(npc.ammo) or 0, 0),
			reserve = (spare and spare ~= math.huge) and math.floor(spare) or nil,
		})
		if not ok then warn("[NPC] " .. npc.name .. " weapon drop: " .. tostring(err)) end
	end
	if npc.def.onDeath and not npc.noDrops then
		local ok, err = pcall(npc.def.onDeath, npc, attacker)
		if not ok then warn("[NPC] " .. npc.name .. " onDeath: " .. tostring(err)) end
	end
	if npc.behavior then Behaviors.Call(npc, "Died", attacker) end
	bury(npc, npc.def.corpseTime or tonumber(Config.Values.sv_npc_corpsetime) or 15)
end

Health.Killed.Event:Connect(onDeath)

-- Hurt: it knows where that came from, whichever way it was facing.
Health.Damaged.Event:Connect(function(model, amount, attacker)
	local npc = live[model]
	if not npc or not npc.alive then return end
	if npc.behavior then Behaviors.Call(npc, "Hurt", amount, attacker) end
	if not npc.alive then return end
	if npc.ignorePlayers and isPlayer(attacker) then return end
	local now = GameClock.Now()
	npc.alertUntil = now + 8
	-- A player, or another NPC (a soldier's round in a zed, a zed's claws in
	-- a soldier) -- not one of its own side.
	if (isPlayer(attacker) or npcOf(attacker)) and not friendOf(npc, attacker) and not spared(npc, attacker) then
		callOut(npc, attacker, aimPointOf(attacker, false) or npc.pos, now)
		npc.grudge = npc.grudge or setmetatable({}, { __mode = "k" })
		npc.grudge[attacker] = true
		npc.awareness = npc.awareness or setmetatable({}, { __mode = "k" })
		npc.awareness[attacker] = math.max(npc.awareness[attacker] or 0, 0.8)
		if not npc.visible then
			-- Knows who and where, not yet seen: it turns and goes, and
			-- only fires once it has them in view and has reacted.
			npc.target = attacker
			npc.lastSeenPos = aimPointOf(attacker, false) or npc.lastSeenPos
			npc.lastSeenAt = now
		end
	end
end)

-- Gunfire within earshot: it turns to it, and (hostile) goes to see.
task.spawn(function()
	local deadline = os.clock() + 30   -- real time: waiting for a script to start
	while not (weaponServer() and weaponServer().Shot) do
		if os.clock() > deadline then return end
		task.wait(0.5)
	end
	weaponServer().Shot:Connect(function(shooter, origin)
		if typeof(origin) ~= "Vector3" then return end
		local now = GameClock.Now()
		local byPlayer = isPlayer(shooter)
		for _, npc in pairs(live) do
			if npc.alive and npc.def.senses ~= "omniscient"
				and not (byPlayer and npc.ignorePlayers)
				and (npc.pos - origin).Magnitude <= npc.def.gunHearing
				and not (byPlayer and friendOf(npc, shooter)) then
				npc.alertUntil = now + 6
				if not npc.visible then
					investigate(npc, origin - Vector3.new(0, 1.5, 0), now, 8)
					if byPlayer and wants(npc, shooter) then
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
-- roam, leash, ignorePlayers (never fights players), drops (false: its
-- kind's onDeath is not run), own (definition fields for this one alone,
-- over its kind's: { look = ..., reaction = 1 }). Returns the puppet and the
-- NPC's table, or nil and why.
-- PACKS FIRST: every listed pack installed (PackServer), or long enough that
-- one is not coming. An NPC spawned before then that finds none of its
-- weapons waits for them (rearm, below) rather than staying unarmed.
local bootAt = os.clock()
local function packsReady()
	return ReplicatedStorage:GetAttribute("GlacierPacksReady") == true or os.clock() - bootAt > 90
end

--=====================================================================
-- A KIND'S OWN MIND: BEHAVIOUR MODULES
--=====================================================================
-- What an NPC DOES can belong to its pack: a ModuleScript in the pack's
-- Behaviors folder (installed to ServerStorage.NPCBehaviors), named by the
-- kind's `behavior` -- or, with none named, by the kind itself. The engine
-- keeps the body -- senses, routes, walking, climbing, crowds, aiming,
-- swings, the stream to every screen -- and asks the behaviour, each
-- think, what to do with it. Its hooks, all optional:
--
--   Spawned(ai)                once, as it comes in
--   Think(ai, now, dt)         every think (about 0.15 s), BEFORE the
--                              engine's own; return true and the engine's is
--                              skipped this time (it steered the body itself)
--   Hurt(ai, amount, attacker)
--   Died(ai, attacker)
--
-- `ai` is the NPC as a behaviour sees it: ai.model, ai.kind, ai.def, ai.data
-- (what its spawner handed over: SpawnNPC's opts.brain), ai.memory (its own
-- scratch table), ai.npc (the engine's state: read, don't write) and the
-- methods below. A kind with no behaviour, or one whose hook errors (warned
-- once), runs on the engine's own mind. (Behaviors itself is declared up
-- top, beside `live`: step and onDeath, above here, call it.)

-- The behaviour a definition asks for: a table, a ModuleScript, or a name
-- in ServerStorage.NPCBehaviors (any case); with none, one named after the
-- kind. nil: the engine's own mind.
function Behaviors.Resolve(def)
	local want = def.behavior
	if type(want) == "table" then return want end
	local module = nil
	if typeof(want) == "Instance" then
		module = want
	else
		local named = type(want) == "string" and want ~= "" and want or nil
		local folder = ServerStorage:FindFirstChild(Behaviors.FOLDER)
		if folder then
			local lower = string.lower(named or def.name or "")
			for _, child in ipairs(folder:GetChildren()) do
				if child:IsA("ModuleScript") and string.lower(child.Name) == lower then
					module = child
					break
				end
			end
		end
		if not module and named and not Behaviors.warned["missing " .. named] then
			Behaviors.warned["missing " .. named] = true
			warn(("[NPC] %s's behaviour '%s' is not in ServerStorage.%s -- it uses the engine's own mind")
				:format(tostring(def.name), named, Behaviors.FOLDER))
		end
	end
	if not (module and module:IsA("ModuleScript")) then return nil end
	local cached = Behaviors.cache[module]
	if cached ~= nil then return cached or nil end
	local ok, result = pcall(require, module)
	if ok and type(result) == "table" then
		Behaviors.cache[module] = result
		return result
	end
	Behaviors.cache[module] = false
	warn(("[NPC] the behaviour %s did not load: %s"):format(module:GetFullName(),
		ok and "it must return a table of hooks" or tostring(result)))
	return nil
end

-- One of an NPC's hooks, run safely; what it returned.
function Behaviors.Call(npc, hook, ...)
	local b = npc.behavior
	local fn = b and b[hook]
	if type(fn) ~= "function" then return nil end
	local ok, result = pcall(fn, npc.ai, ...)
	if ok then return result end
	local key = tostring(b) .. hook .. tostring(result)
	if not Behaviors.warned[key] then
		Behaviors.warned[key] = true
		warn(("[NPC] %s's behaviour, %s: %s"):format(npc.name, hook, tostring(result)))
	end
	return nil
end

-- WHAT A BEHAVIOUR CAN DO WITH ITS BODY.
local AI = {}
AI.__index = AI
Behaviors.AI = AI

function AI:Position() return self.npc.pos end            -- its feet
function AI:Alive() return self.npc.alive == true end
function AI:Target() return self.npc.target end           -- who it is after (a Player or a model), or nil
function AI:State() return self.npc.state end             -- the engine's: chase, attack, order, roam...
function AI:Now() return GameClock.Now() end
-- Go to `goal` before anything else (API.Order: walk, direct, within, face);
-- nil: its own mind again. Arrived: when it got there, or false.
function AI:Order(goal, opts) return API.Order(self.model, goal, opts) end
function AI:Arrived() return API.Arrived(self.model) end
-- Whether it could walk straight to a point from where it is: nothing solid
-- between, floor all the way.
function AI:CanWalk(point) return typeof(point) == "Vector3" and walkable(self.npc.pos, point) end
-- Over something to `to` by way of `via` (a sill), in `seconds`.
function AI:Vault(to, via, seconds) return API.Vault(self.model, to, via, seconds) end
function AI:Moving() return self.npc.gliding ~= nil end   -- mid-climb or vault: not its to steer
function AI:Swing() return API.Swing(self.model) end      -- its melee animation, on every screen
function AI:Stunned() return self.model:GetAttribute("Stunned") == true end
-- What it can see of its target right now, and where it last did (its chest)
-- and when; its health running out, somewhere safer to go, away from it (or nil).
function AI:Sees() return self.npc.visible == true and self.npc.target ~= nil end
function AI:LastSeen() return self.npc.lastSeenPos, self.npc.lastSeenAt end
function AI:SaferSpot()
	local feet = self.npc.target and motionOf(self.npc.target) or self.npc.lastSeenPos
	return feet and saferSpot(self.npc, feet) or nil
end
-- Its mind off whoever it lost, or any noise it was off to look into.
function AI:Forget()
	local npc = self.npc
	if npc.visible then return end
	npc.target, npc.lastSeenPos, npc.investigatePos = nil, nil, nil
end
-- Standing where its order sent it: turned to this point. On its way: a look
-- `degrees` to one side (left is more), for `seconds`.
function AI:Face(point)
	if self.npc.order and typeof(point) == "Vector3" then self.npc.order.face = point end
end
function AI:Glance(degrees, seconds)
	self.npc.glance = { turn = math.rad(tonumber(degrees) or 0), till = GameClock.Now() + (tonumber(seconds) or 1) }
end
-- On its way somewhere: at a sprint, or a run.
function AI:Sprint(on)
	if self.npc.order then self.npc.order.sprint = on == true end
end
function AI:Jump()
	if self.npc.grounded and not self.npc.gliding then self.npc.jump = true end
end
-- Down in a crouch with nothing to shoot at (over a bomb), until told not to.
function AI:Stoop(on) self.npc.stoop = on and true or nil end
function AI:Stranded() return API.Stranded(self.model) end -- seconds since it found it can't reach them, or false
-- Its chase from the start: whether it can reach them, found out afresh.
function AI:TryAgain()
	local npc = self.npc
	npc.stranded, npc.confused, npc.pathReach = nil, nil, nil
	npc.nextThink = 0
end
-- Studs left of the route it is walking (0: none).
function AI:WayLeft()
	local npc = self.npc
	local wps, far, at = npc.waypoints, 0, npc.pos
	if not (wps and npc.wp) then return 0 end
	for i = npc.wp, #wps do
		far += (wps[i].Position - at).Magnitude
		at = wps[i].Position
	end
	return far
end
function AI:Despawn() return API.Despawn(self.model) end
-- Its body's act on every screen (Player/BodyPose): "Tear", "Climb"...; nil ends it.
function AI:SetAct(name)
	if name then self.model:SetAttribute("PoseActStart", GameClock.Shared()) end
	self.model:SetAttribute("PoseAct", name)
end
function AI:Act() return self.model:GetAttribute("PoseAct") end
-- How it moves among others, nil for the defaults: { crowd = share of
-- sv_npc_crowd's gap (0..1), push = how hard it is shoved off them (1),
-- lane = share of sv_npc_flock_spread (0: single file), fill = share of the
-- width of the way they spread over, wall to wall (0..1; none), slotRange = studs
-- from its target at which it heads for its own spot round them (12) }.
function AI:Tune(t)
	self.npc.tune = type(t) == "table" and t or nil
end
-- A beat within the act: "PoseActBeat" (a pull), "PoseActSwipe" (a swipe).
function AI:Beat(which)
	self.model:SetAttribute(which or "PoseActBeat", GameClock.Shared())
end
-- Its walk, run and sprint times `scale` (1: as it spawned) -- a burst of
-- rage, a limp.
function AI:Pace(scale)
	local npc = self.npc
	npc.basePace = npc.basePace or { npc.walkSpeed, npc.runSpeed, npc.sprintSpeed }
	local s, b = math.max(tonumber(scale) or 1, 0), npc.basePace
	if b[1] then npc.walkSpeed = b[1] * s end
	if b[2] then npc.runSpeed = b[2] * s end
	if b[3] then npc.sprintSpeed = b[3] * s end
end
-- One of its own animations, once, on every screen: "Roar", "Hurt", or the
-- engine's ("Attack"/"Melee"). A body of any shape plays any in its
-- Animations folder; a person-shaped one, its kind's `animations`.
function AI:Play(name)
	if type(name) ~= "string" or name == "" then return false end
	oneShot(self.npc, name)
	return true
end
-- Where its target's feet are now, or nil (no target).
function AI:TargetPosition()
	local target = self.npc.target
	if not target then return nil end
	return (motionOf(target))
end
-- A sound key (SoundKeys; a pack's Sounds) from its head, for everyone in earshot.
function AI:Sound(key)
	if type(key) ~= "string" or key == "" then return false end
	voiceAt(key, eyeOf(self.npc))
	return true
end
-- Its health and its most: 40, 150.
function AI:Health()
	local h = Health.Get(self.model)
	return h and h.health or 0, h and h.maxHealth or 100
end

function Behaviors.Attach(npc, opts)
	local b = Behaviors.Resolve(npc.def)
	if not b then return end
	npc.behavior = b
	npc.ai = setmetatable({
		model = npc.model, kind = npc.name, def = npc.def, npc = npc,
		data = type(opts.brain) == "table" and opts.brain or {},
		memory = {},
	}, AI)
end

function API.Spawn(name, where, opts)
	opts = opts or {}
	local def = API.Defined(name)
	if not def then return nil, ("no NPC called '%s' (npc_list)"):format(tostring(name)) end
	-- Its own say over its kind's, for this one alone.
	if type(opts.own) == "table" then def = setmetatable(table.clone(opts.own), { __index = def }) end
	if countLive() >= (tonumber(Config.Values.sv_npc_max) or 32) then
		return nil, "sv_npc_max reached"
	end
	local life = lifecycle()
	if not (life and life.BuildBody) then return nil, "the lifecycle has not started" end

	local cf = typeof(where) == "CFrame" and where
		or (typeof(where) == "Vector3" and CFrame.new(where))
		or nil
	if not cf then return nil, "Spawn needs a CFrame or a Vector3" end
	local _, yaw = cf:ToEulerAnglesYXZ()

	-- The gun: asked for, or one of the definition's that this server has.
	local class = opts.weapon and ItemRegistry.Class(opts.weapon)
	if not class then
		local choices = {}
		for _, w in ipairs(def.weapons or {}) do
			local c = ItemRegistry.Class(w)
			if c then table.insert(choices, c) end
		end
		if #choices > 0 then class = choices[math.random(1, #choices)] end
		if #(def.weapons or {}) > 0 and not class and packsReady() then
			warn(("[NPC] none of %s's weapons are installed (%s) -- it spawns unarmed")
				:format(def.name, table.concat(def.weapons, ", ")))
		end
	end
	-- Packs still coming: it takes one up when they are in (rearm).
	local wantWeapons = nil
	if not class and not packsReady() then
		if opts.weapon then
			wantWeapons = { opts.weapon }
		elseif #(def.weapons or {}) > 0 then
			wantWeapons = def.weapons
		end
	end
	-- A body of any shape (NPCRig, BodyShape "Free") has no hand to hold a
	-- gun: it fights with its blows.
	local rig = API.RigOf(def)
	local free = rig ~= nil and API.Rig.IsFree(rig)
	if free then class, wantWeapons = nil, nil end
	local stats = class and ItemRegistry.Stats(class) or nil

	nextId += 1
	local wardrobe = not rig and type(def.wardrobe) == "table" and def.wardrobe or nil
	local body, puppet = life.BuildBody(("NPC%d"):format(nextId), CFrame.new(cf.Position + Vector3.new(0, 2.5, 0)), rig or wardrobe and wardrobe.dressed)
	if not (body and puppet and puppet.PrimaryPart) then
		if body then body:Destroy() end
		return nil, "could not build a body"
	end
	local born = wardrobe and not wardrobe.dressed and puppet:GetAttributes() or nil
	-- A body of its own a good deal taller, shorter or wider than a player's:
	-- a hull its size, so it fits under what it fits under (and routes so).
	if rig then
		local tall, wide = API.Rig.Size(puppet)
		if tall and (math.abs(tall - body.Size.Y) > 0.75 or wide > body.Size.X + 0.5) then
			local w = math.clamp(math.max(wide, 2), 2, 6)
			body.Size = Vector3.new(w, math.clamp(tall, 2.5, 14), w)
		end
	end
	-- How it dies and what it bleeds, if its kind says (Player/PropFX
	-- breaks a shattering one; Gore throws its colour).
	if type(def.deathEffect) == "string" and string.lower(def.deathEffect) == "shatter" then
		puppet:SetAttribute("DeathEffect", "Shatter")
	end
	if typeof(def.bloodColor) == "Color3" then puppet:SetAttribute("BloodColor", def.bloodColor) end
	local breathes = def.breath
	if breathes == nil then breathes = def.faction ~= "zombie" end
	if breathes == false then puppet:SetAttribute("Breath", false) end
	-- ANY SHAPE: every screen draws it from its own animations and hits it
	-- part by part (FreeBody); a part marked "none" is not hit at all.
	if free then
		puppet:SetAttribute("FreeBody", true)
		for _, p in ipairs(API.Rig.Parts(puppet)) do
			if API.Rig.HitOf(p) == "none" then p.CanQuery = false end
		end
	end
	puppet:SetAttribute("NPC", def.name)
	puppet:SetAttribute("NPCId", nextId)
	if class then puppet:SetAttribute("NPCWeapon", class) end
	local hum = puppet:FindFirstChildOfClass("Humanoid")
	if hum then hum.DisplayName = def.displayName or def.name end
	-- The kind's own animations, where it swaps one: every client builds the
	-- body's set from the players' with these in place (Visuals).
	for state, id in pairs(def.animations or {}) do
		if type(state) == "string" and (type(id) == "string" or type(id) == "number") then
			puppet:SetAttribute("Anim_" .. state, tostring(id))
		end
	end
	Health.Setup(puppet, { maxHealth = def.health, armor = def.armor, helmet = def.helmet })
	if class then attachWeapon(puppet, class) end
	passThrough(body)

	local npc = {
		id = nextId,
		name = def.name,
		def = def,
		body = body,
		model = puppet,
		root = puppet.PrimaryPart,
		weapon = class,
		wantWeapons = wantWeapons,
		stats = stats,
		magSize = (stats and stats.magSize) or 0,
		ammo = (stats and stats.magSize) or 0,
		home = cf.Position,
		roam = tonumber(opts.roam) or def.roam or 0,
		leash = tonumber(opts.leash) or def.leash,
		homeWet = Water.Contains(cf.Position + Vector3.new(0, 1, 0)),
		walkSpeed = pick(def.walkSpeed),
		runSpeed = pick(def.runSpeed),
		sprintSpeed = pick(def.sprintSpeed),
		nextInspect = def.inspectEvery and (GameClock.Now() + (pick(def.inspectEvery) or 30)) or nil,
		crouchAmt = 0,
		moveSpeed = 0,
		pos = cf.Position,
		yaw = yaw,
		pitch = 0,
		vel = Vector3.zero,
		vy = 0,
		grounded = true,
		hip = 3,
		hullSize = body.Size,
		history = {},
		state = "roam",
		faceMove = true,
		alive = true,
		ignorePlayers = opts.ignorePlayers == true or nil,
		noDrops = opts.drops == false or nil,
	}
	if opts.team then
		npc.def = setmetatable({ team = opts.team }, { __index = def })
	end
	-- Any shape with no blow of its own (made from a soldier): one, reaching
	-- as far as its size does.
	if free and type(npc.def.melee) ~= "table" then
		local reach = 3.2 + math.max(body.Size.X - 2, 0) / 2
		npc.def = setmetatable({ melee = { damage = 20, range = reach, cooldown = 1.1, windup = 0.3 } }, { __index = npc.def })
	end
	-- Its side, on the body (Health: a teammate's rounds don't hurt it).
	if type(npc.def.team) == "string" then puppet:SetAttribute("NPCTeam", npc.def.team) end
	-- Never after players (a companion): a knife does not lunge at it.
	if npc.def.hostile == false then puppet:SetAttribute("NPCPeaceful", true) end
	npc.hip = hipOf(puppet)
	if def.build then
		local ok, err = pcall(def.build, puppet, npc)
		if not ok then warn("[NPC] " .. def.name .. " build: " .. tostring(err)) end
	end

	-- Spawned into a wall: out of it first.
	do
		local half = npc.hullSize.Y / 2
		local centre = npc.pos + Vector3.new(0, half, 0)
		local pushed = HullCollision.Depenetrate(centre, npc.hullSize, solidOverlaps())
		npc.pos = pushed - Vector3.new(0, half, 0)
	end
	place(npc)
	body.Parent = folder
	CollectionService:AddTag(puppet, AIM_TAG)
	live[puppet] = npc
	-- Its own gun, what it carries besides, its grenades (NPCTactics).
	if API.Tactics then API.Tactics.Spawned(npc) end

	if def.onSpawn then
		local ok, err = pcall(def.onSpawn, npc)
		if not ok then warn("[NPC] " .. def.name .. " onSpawn: " .. tostring(err)) end
	end
	-- Its own mind, if its kind has one (a pack's behaviour).
	Behaviors.Attach(npc, opts)
	if npc.behavior then Behaviors.Call(npc, "Spawned") end
	-- A body of its own is worn as it is: its look is its model.
	if not rig and not (wardrobe and wardrobe.dressed) and type(def.look) == "table" and next(def.look) ~= nil then
		task.spawn(function()
			local whole = not NPCLook.Worn(def.look) or dress(npc, def.look)
			-- Its own face and its eyes over that: an avatar's puts its own on.
			if not (npc.alive and puppet.Parent) then return end
			NPCLook.Face(puppet, def.look)
			API.Skins.Wear(puppet, npc.wearing, true)      -- its R15 body, with R15 on
			if born and whole and not wardrobe.dressed then
				local ok, made = pcall(API.Pattern, puppet, born)
				if ok then wardrobe.dressed = made else warn("[NPC] " .. def.name .. ": " .. tostring(made)) end
			end
		end)
	elseif not rig then
		API.WornMarks.Mark(puppet)
		task.spawn(API.Skins.Worn, puppet, true)
	end
	return puppet, npc
end

-- AN ORDER: go to `goal` (a Vector3; put down on the ground below it)
-- before anything else, whatever it sees -- a game mode's say over its
-- mind. opts: walk (at a walk, not a run), direct (straight there, no
-- route: through a gap), sprint, within (studs that count as there, 1.5), face
-- (a point to turn to once there), fight (armed: it fires at what it sees on
-- the way, facing it; there, its hands are for what it came to do). nil
-- clears it: its own mind again.
function API.Order(model, goal, opts)
	local npc = live[model]
	if not npc then return false end
	if goal == nil then
		npc.order = nil
		npc.nextThink = 0
		return true
	end
	if typeof(goal) ~= "Vector3" then return false end
	opts = opts or {}
	local ground = groundBelow(goal + Vector3.new(0, 2, 0), 40)
	npc.order = {
		goal = ground or goal,
		walk = opts.walk == true,
		direct = opts.direct == true,
		sprint = opts.sprint == true,
		within = math.max(tonumber(opts.within) or 1.5, 0.5),
		face = typeof(opts.face) == "Vector3" and opts.face or nil,
		fight = opts.fight == true,
	}
	stop(npc)
	npc.nextThink = 0
	return true
end

-- A CLIMB: over to `to` -- by way of `via`, a point it goes up onto first
-- (a window's sill) -- whatever is in the way, in about `seconds` (1.2).
-- A zombie in through its window. Plays the kind's Vault animation if it
-- has one (animations.Vault). Clears any order; its own mind after.
function API.Vault(model, to, via, seconds)
	local npc = live[model]
	if not (npc and npc.alive) or typeof(to) ~= "Vector3" then return false end
	npc.order = nil
	stop(npc)
	local landing = groundBelow(to + Vector3.new(0, 2, 0), 40) or to
	local total = math.clamp(tonumber(seconds) or 1.2, 0.2, 5)
	if typeof(via) == "Vector3" then
		local up = (via - npc.pos).Magnitude
		local down = (landing - via).Magnitude
		local share = up / math.max(up + down, 1e-3)
		npc.gliding = { from = npc.pos, to = via, t = 0, time = math.max(total * share, 0.1),
			next = landing, nextTime = math.max(total * (1 - share), 0.1) }
	else
		npc.gliding = { from = npc.pos, to = landing, t = 0, time = total }
	end
	-- Facing the way over: from here to where it lands.
	local across = flat(landing - npc.pos)
	if across.Magnitude > 0.3 then npc.gliding.face = across.Unit end
	pcall(oneShot, npc, "Vault")
	-- THE CLIMB, posed on every screen (Player/BodyPose): leaning over the
	-- sill, hands on it, a knee up, legs over, dropping down the other side
	-- -- as high a climb as the sill is. Not for a crawler, which slides over.
	if not npc.crawling then
		npc.climbing = true
		local height = typeof(via) == "Vector3" and math.max(via.Y - npc.pos.Y, 0) or 0
		model:SetAttribute("PoseActLength", total)
		model:SetAttribute("PoseActHeight", height)
		model:SetAttribute("PoseActStart", GameClock.Shared())
		model:SetAttribute("PoseAct", "Climb")
	end
	npc.nextThink = 0
	return true
end

-- RISING out of the ground where it stands: put `depth` studs (5) under
-- it and brought up over `seconds` (1.8), posed clawing its way out on
-- every screen (Player/BodyPose's Rise), its orders cleared. Zombies' dig
-- spawns.
function API.Rise(model, depth, seconds)
	local npc = live[model]
	if not (npc and npc.alive) then return false end
	depth = math.clamp(tonumber(depth) or 5, 0.5, 20)
	local total = math.clamp(tonumber(seconds) or 1.8, 0.2, 6)
	npc.order = nil
	stop(npc)
	-- Up to the floor where it stands (it may have been put down above it).
	local top = groundBelow(npc.pos + Vector3.new(0, 2, 0), 40) or npc.pos
	npc.pos = top - Vector3.new(0, depth, 0)
	npc.gliding = { from = npc.pos, to = top, t = 0, time = total }
	npc.climbing = true
	model:SetAttribute("PoseActLength", total)
	model:SetAttribute("PoseActHeight", depth)
	model:SetAttribute("PoseActStart", GameClock.Shared())
	model:SetAttribute("PoseAct", "Rise")
	npc.nextThink = 0
	return true
end

-- Whether it is where its order sent it (and since when), or false.
function API.Arrived(model)
	local npc = live[model]
	local order = npc and npc.order
	return (order and order.arrived) or false
end

-- SPARE ONE: `target` (a player or an NPC's body) is never this NPC's
-- target while `on` -- it does not shoot it, chase it, or turn on it when
-- hurt by it. A game mode's: Zombies' companion leaving a round's last
-- zombie to you. Returns whether it took it.
function API.Spare(model, target, on)
	local npc = live[model]
	if not npc or typeof(target) ~= "Instance" then return false end
	npc.spare = npc.spare or setmetatable({}, { __mode = "k" })
	npc.spare[target] = on and true or nil
	if on then
		if npc.grudge then npc.grudge[target] = nil end
		if npc.awareness then npc.awareness[target] = nil end
		if npc.target == target then
			npc.target, npc.visible, npc.spotted = nil, false, nil
			npc.lastSeenPos, npc.investigatePos = nil, nil
		end
	end
	return true
end

-- WHERE IT KEEPS TO with nothing else to do: its home, the middle of its
-- roam (and `roam`, how far it strolls from there; `keepOff`, how close to
-- the middle it comes: none by default). A game mode moving it along --
-- Zombies' companion keeping near you, a few steps off. Returns whether it
-- took it.
-- CRAWLING: face down, dragging itself along at `speed` (4 by default) --
-- drawn prone (Prone, ProneMove: its kind's own, else the defaults), its
-- root tipped so its hit boxes lie down too, and never jumping. `legless`
-- (true unless false): the legs gone -- hidden, and not hit. For a game
-- mode's crawlers (Zombies: a zombie whose legs are shot or blown off).
-- There's no getting up from it once the legs are gone.
-- A SWING, played and nothing more (a game mode's: a zombie clawing
-- through a window at whoever stands behind it, the mode dealing the blow):
-- its Melee animation on every client.
function API.Swing(model)
	local npc = live[model]
	if not (npc and npc.alive) then return false end
	oneShot(npc, "Melee")
	return true
end

function API.Crawl(model, on, speed, legless)
	local npc = live[model]
	if not (npc and npc.alive) then return false end
	if model:GetAttribute("FreeBody") == true then return false end   -- no legs to lose
	npc.crawling = on and true or nil
	npc.crawlSpeed = math.max(tonumber(speed) or 4, 0.5)
	npc.crouched = false
	model:SetAttribute("Crawling", on and true or nil)
	-- How the root is tipped and raised: a client whose prone animation
	-- lays the body down itself stands the root back up (Visuals.RemoteLie).
	model:SetAttribute("LieTilt", on and CRAWL_TILT or nil)
	model:SetAttribute("LieHeight", on and CRAWL_HEIGHT or nil)
	if on and legless ~= false then
		model:SetAttribute("Legless", true)
		local legs = {}
		for _, name in ipairs({ "Left Leg", "Right Leg" }) do
			local leg = model:FindFirstChild(name)
			if leg and leg:IsA("BasePart") then
				legs[leg] = true
				leg.Transparency = 1
				leg.CanQuery = false
				for _, d in ipairs(leg:GetChildren()) do
					if d:IsA("Decal") then d.Transparency = 1 end
				end
			end
		end
		-- Anything worn on them (an accessory welded to a leg) goes too.
		for _, acc in ipairs(model:GetChildren()) do
			local handle = acc:IsA("Accessory") and acc:FindFirstChild("Handle")
			if handle and legs[API.Skins.HeldBy(handle) or false] then handle.Transparency = 1 end
		end
		API.Skins.HideLimbs(model, { "Left Leg", "Right Leg" })
	end
	return true
end

-- THROWN at `velocity` (a blast, an explosion): it flies with it, not
-- steering, and staggers `stagger` seconds (0.5) once it lands. One that
-- dies of the same blow a moment later goes down as a body still moving so
-- -- thrown first, hurt after, it flies.
function API.Push(model, velocity, stagger)
	local npc = live[model]
	if not (npc and npc.alive) or typeof(velocity) ~= "Vector3" then return false end
	if npc.gliding or npc.downed then return false end
	npc.vel = Vector3.new(velocity.X, 0, velocity.Z)
	if velocity.Y > 0 then
		npc.vy = math.max(npc.vy or 0, velocity.Y)
		npc.grounded = false
		npc.flung = true
		npc.flungAt = GameClock.Now()
		npc.flungStagger = tonumber(stagger) or 0.5
	end
	return true
end

-- FLOWN (a jump pad: JumpPadServer): carried along a curve -- from where it
-- stands, bent by c1 and c2 (GlacierModules/JumpPads), to `to` -- over
-- `seconds`, its feet on the curve. It lands, falls the rest, and finds its
-- way again (`pad`: the pad that threw it, so it knows where it is). Not one
-- down, dead or mid-climb.
function API.Fly(model, c1, c2, to, seconds, pad)
	local npc = live[model]
	if not (npc and npc.alive) or npc.downed or npc.gliding then return false end
	if typeof(c1) ~= "Vector3" or typeof(c2) ~= "Vector3" or typeof(to) ~= "Vector3" then return false end
	npc.moveTo = nil
	npc.flung = nil
	npc.padWant = nil
	npc.gliding = { from = npc.pos, c1 = c1, c2 = c2, to = to, t = 0, curve = true, pad = pad,
		time = math.max(tonumber(seconds) or 1.2, 0.2) }
	local across = Vector3.new(to.X - npc.pos.X, 0, to.Z - npc.pos.Z)
	if across.Magnitude > 0.5 then npc.gliding.face = across.Unit end
	return true
end

-- STUNNED for `seconds`: it stands where it is (falls, if in the air),
-- moving, turning and attacking nothing, until it wears off. Longer stuns
-- win; a shorter one leaves a longer in place.
function API.Stun(model, seconds)
	local npc = live[model]
	seconds = tonumber(seconds)
	if not (npc and npc.alive and seconds and seconds > 0) then return false end
	npc.stunUntil = math.max(npc.stunUntil or 0, GameClock.Now() + seconds)
	stop(npc)
	return true
end

-- No longer stunned (or frozen: a mod menu's Freeze is a stun that does not
-- wear off).
function API.Unstun(model)
	local npc = live[model]
	if not npc then return false end
	npc.stunUntil = nil
	return true
end

-- PUT DOWN AT `where` (its feet there), out of any wall, its route dropped.
function API.Teleport(model, where)
	local npc = live[model]
	if not (npc and npc.alive) or typeof(where) ~= "Vector3" then return false end
	if npc.gliding then return false end
	local half = npc.hullSize.Y / 2
	local pushed = HullCollision.Depenetrate(where + Vector3.new(0, half, 0), npc.hullSize, solidOverlaps())
	npc.pos = pushed - Vector3.new(0, half, 0)
	npc.vel, npc.vy = Vector3.zero, 0
	stop(npc)
	place(npc)
	return true
end

function API.Stunned(model)
	local npc = live[model]
	return npc ~= nil and (npc.flung == true or (npc.stunUntil ~= nil and GameClock.Now() < npc.stunUntil))
end

function API.SetHome(model, where, roam, keepOff)
	local npc = live[model]
	if not (npc and npc.alive) or typeof(where) ~= "Vector3" then return false end
	npc.home = where
	npc.homeWet = Water.Contains(where + Vector3.new(0, 1, 0))
	if tonumber(roam) then npc.roam = math.max(tonumber(roam), 0) end
	if keepOff ~= nil then npc.keepOff = math.max(tonumber(keepOff) or 0, 0) end
	return true
end

-- A NEW GUN for an NPC (a game mode's: Zombies' companion buying one off the
-- wall): in its hands, loaded. Returns whether it took it. opts.keep: the
-- gun it had goes on its body (a holster) rather than away, with up to that
-- many kept there (true: 2) -- npc.carried, shown by BodyGearServer.
function API.Arm(model, class, opts)
	local npc = live[model]
	if not (npc and npc.alive) then return false end
	class = ItemRegistry.Class(class)
	local stats = class and ItemRegistry.Stats(class)
	if not stats then return false end
	local carried = type(npc.carried) == "table" and npc.carried or {}
	for i = #carried, 1, -1 do
		if carried[i] == class then table.remove(carried, i) end
	end
	local keep = type(opts) == "table" and opts.keep or nil
	if keep and npc.weapon and npc.weapon ~= class then
		table.insert(carried, 1, npc.weapon)
		local most = keep == true and 2 or math.max(math.floor(tonumber(keep) or 0), 0)
		while #carried > most do table.remove(carried) end
	end
	npc.carried = carried
	-- Its own gun from now on -- unless it only drew the one it carries.
	if not (type(opts) == "table" and opts.swap) then npc.primary = class end
	npc.wantWeapons = nil
	npc.weapon, npc.stats = class, stats
	npc.magSize = stats.magSize or 0
	npc.ammo = npc.magSize
	npc.reloadUntil = nil
	model:SetAttribute("NPCWeapon", class)
	attachWeapon(model, class)
	return true
end

-- STRANDED: how many seconds this NPC has stood lost -- it can't get to
-- what it is after and can't see it either -- or false. A game mode sends
-- such a one back (Zombies respawns it).
-- STRANDED: seconds since it found it can't get to what it is after,
-- whether it stands lost or walks from lookout to lookout watching them
-- (npc.confused is only the lost look, and starts again at every lookout:
-- counted by it, one that kept moving between them was never stranded at
-- all, and wandered off for good) -- or false.
function API.Stranded(model)
	local npc = live[model]
	if not (npc and npc.alive) then return false end
	local st = npc.stranded
	if type(st) == "table" and st.since then return GameClock.Now() - st.since end
	return false
end

function API.List()
	local out = {}
	for _, npc in pairs(live) do table.insert(out, npc) end
	table.sort(out, function(a, b) return a.id < b.id end)
	return out
end

function API.Of(model) return live[model] end

-- One NPC's root as it was at server time t, or nil.
function API.SampleAt(model, t)
	local npc = live[model]
	if not npc then return nil end
	return sampleHistory(npc, t)
end

-- How high what it stands on is, its root at cf; nil: it is off the ground, or lying.
function API.FloorOf(model, cf)
	local npc = live[model]
	if not (npc and API.OnFeet[(animState(npc))]) then return nil end
	return cf.Position.Y - rootHeight(npc)
end

-- Every living NPC's root as it was at server time t: { model, cf }. What
-- WeaponServer tests a shot against, as it rewinds players.
function API.Rewound(t)
	local out = {}
	for puppet, npc in pairs(live) do
		if npc.alive then table.insert(out, { model = puppet, cf = sampleHistory(npc, t) }) end
	end
	return out
end

-- The same, for only those within `radius` studs of the stretch from..to
-- (by where they are now): a shot's broad phase, so a round in flight does
-- not rewind every NPC on the map at every step.
function API.RewoundNear(t, from, to, radius)
	local out = {}
	local ab = to - from
	local len2 = ab:Dot(ab)
	for puppet, npc in pairs(live) do
		if npc.alive and npc.pos then
			local p = npc.pos
			local k = len2 > 1e-8 and math.clamp((p - from):Dot(ab) / len2, 0, 1) or 0
			if (p - (from + ab * k)).Magnitude <= radius then
				table.insert(out, { model = puppet, cf = sampleHistory(npc, t) })
			end
		end
	end
	return out
end

function API.KillAll(name)
	local n = 0
	for puppet, npc in pairs(live) do
		if not name or npc.name:lower() == name:lower() then
			if Health.Kill(puppet, nil, "admin") then n += 1 end
		end
	end
	return n
end

-- The dead ones' bodies gone, before their time is up. The living are left be.
function API.ClearDead()
	local n = 0
	for _, body in ipairs(folder:GetChildren()) do
		local model = body:FindFirstChild("Puppet")
		if model and model:GetAttribute("NPC") and model:GetAttribute("Dead") == true and not live[model] then
			body:Destroy()
			n += 1
		end
	end
	return n
end

-- Gone without dying: no death pose, no corpse, no drops, no kill. For a
-- spawner putting away an NPC nobody is near (NPCSpawnerServer). True when
-- there was one to put away.
function API.Despawn(model)
	local npc = live[model]
	if not npc then return false end
	npc.alive = false
	clearPath(npc)
	live[model] = nil
	CollectionService:RemoveTag(model, AIM_TAG)
	if npc.body and npc.body.Parent then npc.body:Destroy() end
	return true
end

-- The defined kind a name means (nearest match: "sold" is soldier), or nil
-- and why.
function API.MatchKind(name)
	if type(name) ~= "string" or name == "" then return nil, "no kind given" end
	local exact = defs[name:lower()] or API.MadeKind(name)
	if exact then return exact.name end
	local names = {}
	for _, def in ipairs(API.Kinds()) do names[def.name] = true end
	return Config.Match(name, names, "NPC kind")
end

function API.Clear()
	local n = 0
	for puppet, npc in pairs(live) do
		npc.alive = false
		clearPath(npc)
		live[puppet] = nil
	end
	for _, child in ipairs(folder:GetChildren()) do
		if child:FindFirstChild("Puppet") and child.Puppet:GetAttribute("NPC") then
			child:Destroy()
			n += 1
		end
	end
	return n
end

-- HOW AN ARMED ONE FIGHTS beyond aiming and firing (NPCTactics): its
-- helpers handed over, and it is called at the points above.
API.Tactics = require(script.Parent:WaitForChild("NPCTactics")).Bind({
	live = live, friendOf = friendOf, wants = wants, targetAlive = targetAlive, npcOf = npcOf,
	isPlayer = isPlayer, candidates = candidates, motionOf = motionOf, aimPointOf = aimPointOf,
	eyeOf = eyeOf, drawnRoot = drawnRoot, clearLine = clearLine, flat = flat, hurt = hurt,
	oneShot = oneShot, soundAt = soundAt, reload = reload, setRound = setRound, rusher = rusher,
	arm = API.Arm, push = API.Push,
})

-- SKILL for this one, over its kind's: { headshotChance, spread } (nil: its
-- kind's again). A game mode's: Zombies' soldiers sharpen as rounds go up.
function API.SetSkill(model, skill)
	local npc = live[model]
	if not npc then return false end
	return API.Tactics.SetSkill(npc, skill)
end

-- GRENADES it has to throw (a kind with `grenades`), now `count`.
function API.SetGrenades(model, count)
	local npc = live[model]
	if not npc then return false end
	return API.Tactics.SetGrenades(npc, count)
end

Registry.NPC = API

-- GAME TIME (GameClock, host_timescale) for everything an NPC does: its
-- moves, its thinking, its every timer. REAL time for how often the world is
-- told -- the history its hit boxes are rewound through, the server's copy
-- of its body, its state to clients -- which are the network's pace.
local lastStep = GameClock.Now()
local nextSync, nextPlace, nextRecord = 0, 0, 0
local nextArm = 0

-- An NPC that spawned before its weapons' pack was in: one of them, once it
-- is -- in its hand and ready to fire. Gives up (unarmed, said once) when
-- the packs are all in and still none of them is there.
local function rearm(npc)
	local choices = {}
	for _, w in ipairs(npc.wantWeapons) do
		local c = ItemRegistry.Class(w)
		if c then table.insert(choices, c) end
	end
	if #choices == 0 then
		if packsReady() then
			warn(("[NPC] none of %s's weapons are installed (%s) -- it stays unarmed")
				:format(npc.name, table.concat(npc.wantWeapons, ", ")))
			npc.wantWeapons = nil
		end
		return
	end
	local class = choices[math.random(1, #choices)]
	local stats = ItemRegistry.Stats(class)
	npc.wantWeapons = nil
	npc.weapon, npc.stats = class, stats
	npc.primary = class
	npc.magSize = (stats and stats.magSize) or 0
	npc.ammo = npc.magSize
	if npc.model and npc.model.Parent then
		npc.model:SetAttribute("NPCWeapon", class)
		attachWeapon(npc.model, class)
	end
end

API.Packet = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("NPCPacket"))

-- Each on its own: something wrong with one of them (its body half gone, say)
-- is that one's, said once, and never keeps the rest from being moved and told
-- of. Returns what fn did, or nil.
function API.Alone(npc, what, fn, ...)
	local ok, result = pcall(fn, npc, ...)
	if ok then return result end
	npc.wrong = npc.wrong or {}
	if not npc.wrong[what] then
		npc.wrong[what] = true
		warn(("[NPC] %s #%s, %s: %s"):format(tostring(npc.name), tostring(npc.id), what, tostring(result)))
	end
	return nil
end

function API.PacketOf(npc)
	local anim, speed = animState(npc)
	-- (FEET: how high over its feet that root was put. Each client re-plants it
	-- on the feet of the pose it is actually showing.)
	return API.Packet.Make(npc.model, rootCF(npc), rootHeight(npc), npc.pitch, anim, speed)
end

RunService.Heartbeat:Connect(function()
	frameNo += 1
	local now = GameClock.Now()
	local dt = math.min(now - lastStep, 0.1)
	lastStep = now
	local real = os.clock()
	for puppet, npc in pairs(live) do
		if not (npc.body and npc.body.Parent) then
			live[puppet] = nil
		else
			local ok, err = pcall(step, npc, now, dt)
			if not ok then
				warn(("[NPC] %s #%d: %s"):format(npc.name, npc.id, tostring(err)))
				npc.nextThink = now + 1
			end
		end
	end

	local serverNow = workspace:GetServerTimeNow()
	if real >= nextRecord then
		nextRecord = real + 1 / 30
		for _, npc in pairs(live) do API.Alone(npc, "where it was", recordHistory, serverNow) end
	end
	if real >= nextPlace then
		nextPlace = real + PLACE_EVERY
		for _, npc in pairs(live) do API.Alone(npc, "its body", place) end
	end
	if real >= nextArm then
		nextArm = real + 1
		for _, npc in pairs(live) do
			if npc.wantWeapons and not npc.weapon then
				local ok, err = pcall(rearm, npc)
				if not ok then
					npc.wantWeapons = nil
					warn(("[NPC] %s #%d could not take up its weapon: %s"):format(npc.name, npc.id, tostring(err)))
				end
			end
		end
	end
	if real >= nextSync and next(live) ~= nil then
		nextSync = real + SYNC_EVERY
		local packets = {}
		for _, npc in pairs(live) do
			table.insert(packets, API.Alone(npc, "its place, told", API.PacketOf))
		end
		API.Packet.Send(packets, function(batch) NPCSync:FireAllClients(serverNow, batch) end)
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

-- The nearest kind defined (Config.Match): `npc_create sol 3`.
local function matchKind(name)
	local names = {}
	for _, def in ipairs(API.Kinds()) do names[def.name] = true end
	return Config.Match(tostring(name), names, "NPC kind") or name
end

Config.Command("npc_create", {
	args = { "string", "number?", "number?" },
	flag = SERVER_CHEAT,
	help = "spawn NPCs in front of you: npc_create soldier 3 [roam studs] (npc_list for kinds)",
	run = function(ctx, name, count, roam)
		name = matchKind(name)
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

Config.Command("npc_pads", {
	args = {},
	help = "the jump pads as NPCs' routes know them: which parts of the map each one joins",
	run = function(ctx)
		local r = API.Pads
		if not r:Ready() then
			reply(ctx, "being worked out: ask again in a few seconds")
			return
		end
		reply(ctx, ("%d pads that throw NPCs, joining %d parts of the map (one part: they all think it can be walked)"):format(#r.legs, #r.isles))
		for _, leg in ipairs(r.legs) do
			reply(ctx, ("  %s: part %d to part %d"):format(leg.key.Name, leg.from, leg.to))
		end
		for _, npc in ipairs(API.List()) do
			if npc.padWant or r.on[npc] then
				reply(ctx, ("  #%d %s  %s  in part %s%s"):format(npc.id, npc.name, npc.state, tostring(r.on[npc] or "?"),
					npc.padWant and ("  taking " .. npc.padWant.Name) or ""))
			end
		end
	end,
})

Config.Command("npc_list", {
	args = {},
	help = "the NPC kinds that can be spawned, and the ones alive",
	run = function(ctx)
		local names = {}
		for _, def in ipairs(API.Kinds()) do
			local carry = #(def.weapons or {}) > 0 and table.concat(def.weapons, "/")
				or (def.melee and "melee") or "unarmed"
			table.insert(names, ("%s (%s, %s)"):format(def.name, carry, def.senses))
		end
		table.sort(names)
		reply(ctx, "kinds: " .. (#names > 0 and table.concat(names, ", ") or "none -- a pack defines them"))
		for _, npc in ipairs(API.List()) do
			reply(ctx, ("  #%d %s  %s  hp %d  %s%s"):format(npc.id, npc.name, npc.weapon or "-",
				npc.model:GetAttribute("Health") or 0, npc.state,
				npc.target and (" -> " .. ((npcOf(npc.target) and npcOf(npc.target).name) or npc.target.Name)) or ""))
		end
		return true
	end,
})

Config.Command("npc_kill", {
	args = { "string?" },
	flag = SERVER_CHEAT,
	help = "kill every NPC, or every one of a kind: npc_kill [soldier]",
	run = function(ctx, name)
		if name then name = matchKind(name) end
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

--=====================================================================
-- SEEING THE ROUTES (ai_showpaths)
--=====================================================================
-- Every NPC's route drawn live in the world -- on the server, so Studio's
-- Server view shows it as well as every screen in play -- a few times a
-- second:
--   the line     from its feet through every point it still has to go,
--                one colour per route: NPCs sharing a route (a crowd,
--                sv_npc_flock) share its colour; white is "straight there"
--   its end      a green ball where the route gets there, red where it
--                falls short, with a red line across the gap to where it
--                wanted to be; a small yellow ball is that goal
--   over it      what it is doing (chase, order, stranded...), how it is
--                getting there (crowd of N, own route, straight, working
--                one out, none) and whether that reaches
-- Nothing of it is solid, hit or saved.
do
	local FOLDER_NAME = "GlacierAIRoutes"
	local LIFT = Vector3.new(0, 0.35, 0)
	local REACHED = Color3.fromRGB(80, 230, 110)
	local SHORT = Color3.fromRGB(255, 60, 60)
	local GOAL = Color3.fromRGB(255, 220, 60)
	local STRAIGHT = Color3.fromRGB(235, 235, 235)
	local folder = nil
	local drawn = {}   -- [npc] = { segs = { Part }, ball, gap, goal, tag, text }
	local colourOf = setmetatable({}, { __mode = "k" })   -- [route table] = Color3
	local nextHue = 0

	local function routeColour(wps)
		local c = colourOf[wps]
		if not c then
			nextHue = (nextHue + 0.618034) % 1
			c = Color3.fromHSV(nextHue, 0.85, 1)
			colourOf[wps] = c
		end
		return c
	end

	local function bit(shape, colour)
		local p = Instance.new("Part")
		p.Archivable = false
		p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
		p.Material = Enum.Material.Neon
		p.Shape = shape or Enum.PartType.Block
		p.Color = colour or STRAIGHT
		p.Size = Vector3.new(0.2, 0.2, 0.2)
		p.Parent = folder
		return p
	end

	local function line(p, a, b, colour, width)
		local len = (b - a).Magnitude
		if len < 0.05 then
			p.Transparency = 1
			return
		end
		p.Transparency = 0.15
		p.Color = colour
		p.Size = Vector3.new(width, width, len)
		p.CFrame = CFrame.lookAt((a + b) / 2, b)
	end

	local function ball(p, at, colour, size)
		p.Transparency = 0.1
		p.Color = colour
		p.Size = Vector3.new(size, size, size)
		p.CFrame = CFrame.new(at)
	end

	local function forget(d)
		for _, p in ipairs(d.segs) do p:Destroy() end
		for _, key in ipairs({ "ball", "gap", "goal", "tag" }) do
			if d[key] then d[key]:Destroy() end
		end
	end

	local function clearAll()
		for npc, d in pairs(drawn) do
			forget(d)
			drawn[npc] = nil
		end
		if folder then folder:Destroy() end
		folder = nil
	end

	local function newDrawn()
		local d = { segs = {} }
		d.ball = bit(Enum.PartType.Ball)
		d.gap = bit()
		d.goal = bit(Enum.PartType.Ball, GOAL)
		d.tag = bit()
		d.tag.Transparency = 1
		local board = Instance.new("BillboardGui")
		board.Size = UDim2.fromOffset(260, 64)
		board.StudsOffsetWorldSpace = Vector3.new(0, 1.2, 0)
		board.AlwaysOnTop = true
		board.MaxDistance = 220
		board.Parent = d.tag
		local text = Instance.new("TextLabel")
		text.Size = UDim2.fromScale(1, 1)
		text.BackgroundTransparency = 1
		text.Font = Enum.Font.GothamBold
		text.TextSize = 14
		text.TextYAlignment = Enum.TextYAlignment.Bottom
		text.TextStrokeTransparency = 0.25
		text.TextWrapped = true
		text.Parent = board
		d.text = text
		return d
	end

	local function update()
		if Config.Values.ai_showpaths ~= true then
			if folder then clearAll() end
			return
		end
		if not (folder and folder.Parent) then
			folder = Instance.new("Folder")
			folder.Name = FOLDER_NAME
			folder.Archivable = false
			folder.Parent = workspace
			drawn = {}
		end
		-- How many walk each route (a crowd shares one).
		local sharing = {}
		for _, npc in pairs(live) do
			if npc.alive and npc.waypoints and not npc.direct then
				sharing[npc.waypoints] = (sharing[npc.waypoints] or 0) + 1
			end
		end
		local seen = {}
		local cells = {}
		for _, npc in pairs(live) do
			if npc.alive and npc.pos then
				seen[npc] = true
				local d = drawn[npc]
				if not d then
					d = newDrawn()
					drawn[npc] = d
				end
				local wps = npc.waypoints
				local colour = STRAIGHT
				if wps and not npc.direct then colour = routeColour(wps) end
				-- The line: feet, then every point still to come.
				local points = { npc.pos + LIFT }
				if wps and npc.wp then
					for k = npc.wp, #wps do table.insert(points, wps[k].Position + LIFT) end
				end
				local n = math.max(#points - 1, 0)
				local width = (wps and sharing[wps] and sharing[wps] > 1) and 0.3 or 0.16
				for i = 1, n do
					d.segs[i] = d.segs[i] or bit()
					line(d.segs[i], points[i], points[i + 1], colour, width)
				end
				for i = #d.segs, n + 1, -1 do
					d.segs[i]:Destroy()
					d.segs[i] = nil
				end
				-- Its end, the goal, and the gap between when it falls short.
				local last = points[#points]
				local r = npc.pathReach
				local short = r ~= nil and r.ok == false
				if n > 0 then
					ball(d.ball, last, short and SHORT or REACHED, 0.8)
				else
					d.ball.Transparency = 1
				end
				if npc.goal then
					ball(d.goal, npc.goal + LIFT, GOAL, 0.45)
				else
					d.goal.Transparency = 1
				end
				if short and npc.goal and n > 0 then
					line(d.gap, last, npc.goal + LIFT, SHORT, 0.12)
				else
					d.gap.Transparency = 1
				end
				-- What it is doing, over its head.
				local how
				if npc.computing then
					how = "working out a route"
				elseif wps and npc.direct then
					how = "straight there"
				elseif wps then
					local count = sharing[wps] or 1
					how = count > 1 and ("crowd of %d, one route"):format(count) or "own route"
				else
					how = "no route"
				end
				if r then how = how .. (r.ok and ", reaches" or ", FALLS SHORT") end
				local state = tostring(npc.state or "?")
				if npc.stranded then state = "STRANDED" end
				if npc.confused then state = state .. " (lost)" end
				d.tag.CFrame = CFrame.new(npc.pos + Vector3.new(0, 5.6, 0))
				d.text.TextColor3 = short and SHORT or colour
				-- ONE LABEL A SPOT: NPCs standing together (a 4-stud cell)
				-- share one, each different line once with how many.
				local cell = ("%d,%d,%d"):format(math.floor(npc.pos.X / 4), math.floor(npc.pos.Y / 6), math.floor(npc.pos.Z / 4))
				local line = state .. ": " .. how
				local group = cells[cell]
				if not group then
					group = { first = d, lines = {}, order = {}, count = 0 }
					cells[cell] = group
				end
				group.count += 1
				if not group.lines[line] then
					group.lines[line] = 0
					table.insert(group.order, line)
				end
				group.lines[line] += 1
				d.text.Text = ""
			end
		end
		for _, group in pairs(cells) do
			local out = {}
			for _, line in ipairs(group.order) do
				local n = group.lines[line]
				table.insert(out, (n > 1 and (n .. "x  ") or "") .. line)
			end
			if group.count > 1 then table.insert(out, 1, ("-- %d here --"):format(group.count)) end
			group.first.text.Text = table.concat(out, "\n")
		end
		for npc, d in pairs(drawn) do
			if not seen[npc] then
				forget(d)
				drawn[npc] = nil
			end
		end
	end

	local since = 0
	RunService.Heartbeat:Connect(function(dt)
		since += dt
		if since < 0.2 then return end
		since = 0
		local ok, err = pcall(update)
		if not ok then warn("[NPC] ai_showpaths: " .. tostring(err)) end
	end)
end
