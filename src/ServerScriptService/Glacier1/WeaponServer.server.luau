-- Script: WeaponServer
-- Parent: Glacier1 (so script.Parent.Health and script.Parent.Registry resolve)
--
-- Lag-compensated authoritative hit registration.
--
-- Every player's body is anchored and driven client-side, so the server's copy
-- is stale by a variable amount. Raycasting against live server parts tests
-- geometry that is nowhere near where the shooter actually saw it. Instead the
-- server keeps a short history of everyone's transform and resolves each shot
-- against where things were at the moment the client fired. Rather than
-- physically rewinding parts (expensive, and it corrupts state if anything
-- else reads position mid-rewind) it intersects the ray against recorded
-- hitbox transforms directly.
--
-- World geometry is static, so it is raycast normally and only used to decide
-- whether a player hit was occluded.
--
-- AUTHORITY MODEL FOR AIM:
-- The client sends BASE view angles -- pure mouse input, recoil punch NOT
-- included -- plus a shotId. The server runs the same Recoil module against
-- its OWN recoil state and its own seeded spread to rebuild the direction.
-- Nothing the client says about where the bullet went is trusted, and a
-- modified client cannot zero its own cone: the spread seed is derived from a
-- per-life salt the server minted.

local Players           = game:GetService("Players")
local RunService        = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Debris            = game:GetService("Debris")

local Config   = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("Config"))
local Recoil   = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("Recoil"))
local PlayerMods = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("PlayerMods"))
local UpsideDown = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("UpsideDown"))
local RapidFire = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("RapidFire"))
local GameClock = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("GameClock"))
local BulletPath = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("BulletPath"))
-- Loose things a round meets (guns and items lying about) are pushed by it.
local Loose = require(script.Parent:WaitForChild("Loose"))
BulletPath.OnLoose = function(model, at, dir, stats) Loose.Shot(model, at, dir, stats) end
local Water    = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("Water"))
local Health    = require(script.Parent:WaitForChild("Health"))
local Explosions = require(script.Parent:WaitForChild("Explosions"))
-- What a special weapon does besides its round: chain lightning, an air blast.
local Specials  = require(script.Parent:WaitForChild("Specials"))
local FootDrop  = require(script.Parent:WaitForChild("FootDrop"))     -- on a slope, how much lower a body is drawn
local Registry  = require(script.Parent:WaitForChild("Registry"))
local Inventory = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("Inventory"))
-- Canonical class resolution: the packet carries the lowercase `name` while
-- the item stores the ModuleScript's name, and comparing them raw never matches.
local WeaponRegistry = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("WeaponRegistry"))

--=====================================================================
-- REMOTES
--=====================================================================

local ensureRemote = require(ReplicatedStorage:WaitForChild("Glacier")).EnsureRemote

local FireWeapon   = ensureRemote("FireWeapon")
local ReloadWeapon = ensureRemote("ReloadWeapon")
local RecoilSync   = ensureRemote("RecoilSync")
local BulletFX     = ensureRemote("BulletFX", "UnreliableRemoteEvent")
local ChargeRemote = ensureRemote("ChargeSignal")   -- not "WeaponCharge": that is the module
local WeaponCharge = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("WeaponCharge"))
local Reload = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("Reload"))
local Classes = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("Classes"))

-- A charge counts from when the server HEARS it began, and so does the
-- shot that ends it -- the same delay at both ends; this much slack covers
-- the jitter between them (game seconds).
local CHARGE_SLACK = 0.2

-- Every accepted player shot, server side (WeaponServer.Shot).
local ShotFired = Instance.new("BindableEvent")

-- Created by the main server script; we piggyback on it for history.
local PuppetSync = (ReplicatedStorage:FindFirstChild("GlacierRemotes") or ReplicatedStorage):WaitForChild("PuppetSync", 30)

--=====================================================================
-- TUNING
--=====================================================================

local HISTORY_SECONDS  = 1.0   -- how far back we can rewind
local MAX_REWIND       = 0.5   -- clamp: beyond this a client is lying or unplayable
local MAX_ORIGIN_DRIFT = 12    -- studs between claimed eye and rewound position
local RATE_TOLERANCE   = 0.85  -- jitter allowance on fire interval
-- THE SHOOTER'S OWN NUMBERS, within limits (see "the spread's inputs"):
local STOP_RATE        = 120   -- studs/s^2: how fast friction can stop a runner
local STALE_SLACK      = 0.1   -- s: a position sample's age, and one in flight
local RECOIL_JITTER    = 0.15  -- s: how much longer a gap between shots may be than it arrived

-- HITBOXES ARE THE R6 BODY: one box per part -- head, torso, both arms, both
-- legs -- each the size of that part on the player's own rig, where the
-- client last said it was relative to the root (PuppetSync POSE, ten times a
-- second: crouched, mid-jump, arms aimed). They used to be two boxes tuned by
-- hand, and wrong: the "head" sat at the middle of the chest and the "body"
-- below it, so a shot at the real head missed and one at the chest counted
-- as a headshot. Hitgroups come from the part hit (Health.HitgroupFor).
local HIT_PARTS = { "Head", "Torso", "Left Arm", "Right Arm", "Left Leg", "Right Leg" }

-- How far a part may be reported from where it rests on the rig. Every real
-- pose (a crouch, a prone, a jump, arms raised) is well inside this; a
-- client claiming more is ignored for that part, not believed.
local POSE_SLACK = 3.5

local rng = Random.new()

--=====================================================================
-- CVAR CACHE
--=====================================================================

-- Rebuilding the Cfg per bullet at 600 RPM across ten players is pure waste,
-- but a stale cache would silently desync the server from clients after a cvar
-- change, so it is invalidated rather than merely refreshed on a timer.
local recoilCfg = nil
local function getCfg()
	if not recoilCfg then
		recoilCfg = Recoil.readCfg(Config)
	end
	return recoilCfg
end

if type(Config.OnChange) == "function" then
	for _, name in ipairs({
		"weapon_recoil_scale", "weapon_recoil_variance", "weapon_recoil_cooldown",
		"weapon_recoil_reset_rate", "weapon_recoil_decay_exp", "weapon_recoil_decay_lin", "weapon_recoil_sustain",
		"weapon_accuracy_delay", "weapon_recoil_view_punch_extra", "weapon_recoil_view_ratio",
		}) do
		pcall(Config.OnChange, name, function()
			recoilCfg = nil
		end)
	end
end

--=====================================================================
-- SESSIONS + POSITION HISTORY
--=====================================================================

local history  = {}   -- [player] = { {t, cf, crouched, grounded, pose}, ... } oldest first
local sessions = {}
local poses    = {}   -- [player] = the last accepted pose: { [part name] = CFrame from the root }
local acceptPose      -- defined with the hitboxes below

local function newSession()
	return {
		lastFire  = -1e9,
		reloadEnd = -1e9,
		ammo      = {},
		recoil    = Recoil.newState(),
		salt      = rng:NextInteger(1, 2147483646),
		stuck     = RapidFire.New(),
	}
end

-- The ITEM the player is holding, or nil.
--
-- Ammo used to live in session.ammo[weaponName], which is the wrong key twice
-- over: it is per CLASS, so two rifles shared one magazine, and it is separate
-- from the inventory item that a drop actually carries -- so the item's count
-- was still whatever it was created with, and picking a weapon back up handed
-- over a full magazine no matter how much of it had been fired.
--
-- The item is the only thing that survives a drop, so the item owns the ammo.
--
-- WHICH ONE: the slot the client says it fired from (`slot`), when that slot
-- holds this weapon -- and the server's own idea of the held slot is brought
-- in line with it. The server's idea alone could be stale (it moves you to a
-- slot itself on a pickup or a drop, and the client only reported a change
-- of its own), and with TWO OF THE SAME weapon the stale slot still passed the
-- check below: the shot spent the other copy's magazine, and once that one
-- read empty every shot was refused -- no damage, nothing broken.
-- Whether the weapon a packet names is the item's. The client names it by
-- its display name, which a gun with attachments or upgraded (a class made
-- from it: ak47@RedDot) shares with the gun it was made from -- so the same
-- gun, however changed, counts. The numbers used are always the item's own
-- (heldStats), never the name's.
local function namesItem(weaponName, itemClass)
	local class = WeaponRegistry.Class(weaponName)
	if not class or class == itemClass then return true end
	return WeaponRegistry.SameFamily(class, itemClass)
end

local function heldItem(p, weaponName, slot)
	local Lifecycle = Registry.Lifecycle
	local inv = Lifecycle and Lifecycle.GetInventory and Lifecycle.GetInventory(p)
	if not inv then return nil end
	slot = slot ~= nil and Inventory.SlotIndex(slot) or nil
	local item = nil
	if slot then
		local there = Inventory.Get(inv, slot)
		if there and (not weaponName or namesItem(weaponName, there.class)) then
			item = there
			if inv.activeSlot ~= slot and Lifecycle.SetActiveSlot then Lifecycle.SetActiveSlot(p, slot, true) end
		end
	end
	item = item or Inventory.Active(inv)
	if not item then return nil end

	-- The packet names a weapon; it has to be the one they are holding, or a
	-- client could spend a pistol's magazine to fire a rifle.
	if weaponName and not namesItem(weaponName, item.class) then return nil end
	return item
end

-- The player's inventory, sent to their client as it now is.
local function pushInventory(p)
	local Lifecycle = Registry.Lifecycle
	if Lifecycle and Lifecycle.PushInventory then Lifecycle.PushInventory(p) end
end

-- (box, tall: their collision box, from the root to its middle and how tall:
-- Player/BodyBoxes. Neither: they are in nobody's way.)
local function record(p, cf, crouched, grounded, box, tall, anim)
	local h = history[p]
	if not h then return end

	local now = workspace:GetServerTimeNow()
	table.insert(h, { t = now, cf = cf, crouched = crouched, grounded = grounded, pose = poses[p], box = box, tall = tall, anim = anim })

	while #h > 1 and now - h[1].t > HISTORY_SECONDS do
		table.remove(h, 1)
	end
end

-- Transform at a past instant, interpolated between the two bracketing
-- samples, and how they were then (crouched, on the ground, their pose, the sample
-- itself). Returns nil if we have no history at all for this player.
local function sampleAt(p, t)
	local h = history[p]
	if not h or #h == 0 then return nil end

	if t >= h[#h].t then
		return h[#h].cf, h[#h].crouched, h[#h].grounded, h[#h].pose, h[#h]
	end
	if t <= h[1].t then
		return h[1].cf, h[1].crouched, h[1].grounded, h[1].pose, h[1]
	end

	for i = 1, #h - 1 do
		local a, b = h[i], h[i + 1]
		if t >= a.t and t <= b.t then
			local span = b.t - a.t
			local alpha = span > 0 and (t - a.t) / span or 0
			local near = (alpha < 0.5) and a or b
			return a.cf:Lerp(b.cf, alpha), near.crouched, near.grounded, near.pose, near
		end
	end

	return h[#h].cf, h[#h].crouched, h[#h].grounded, h[#h].pose, h[#h]
end

-- Horizontal speed in studs/sec around a past instant. Derived from history
-- rather than trusting the client, because movement inaccuracy is the largest
-- term in the cone and a client that claims to be standing still while running
-- would otherwise get free accuracy.
local function speedAt(p, t)
	local h = history[p]
	if not h or #h < 2 then return 0 end

	local a, b = h[#h - 1], h[#h]
	for i = 1, #h - 1 do
		if t >= h[i].t and t <= h[i + 1].t then
			a, b = h[i], h[i + 1]
			break
		end
	end

	local dt = b.t - a.t
	if dt <= 0 then return 0 end
	local d = b.cf.Position - a.cf.Position
	-- Per GAME second, as the client's own velocity is: the history is in
	-- real (server) time, and in slow motion a runner covers less of it.
	return Vector3.new(d.X, 0, d.Z).Magnitude / dt / math.max(GameClock.Scale(), 0.01)
end

if PuppetSync then
	PuppetSync.OnServerEvent:Connect(function(p, packet)
		if type(packet) ~= "table" then return end
		if typeof(packet.CFRAME) ~= "CFrame" then return end
		if type(packet.POSE) == "table" then acceptPose(p, packet.POSE) end
		local box, tall = packet.BOX, packet.TALL
		if not (typeof(box) == "Vector3" and box.Magnitude <= 4 and type(tall) == "number" and tall > 0 and tall < 20) then box, tall = nil, nil end
		local cf
		cf, box = UpsideDown.Righted(p, { CFRAME = packet.CFRAME, BOX = box })
		record(p, cf, packet.CROUCHED == true, packet.GROUNDED ~= false, box, tall, packet.ANIM)
	end)
else
	warn("[WeaponServer] PuppetSync missing -- no lag compensation history.")
end

-- A player's weapon session (their recoil salt with it). Made on joining --
-- and for anyone already in when this script started: a player who joined
-- first (Play solo in Studio, a slow start while packs install) had none,
-- and with no salt could never fire.
local function ensureSession(p)
	if not history[p] then history[p] = {} end
	if not sessions[p] then
		sessions[p] = newSession()
		for _, name in ipairs(RapidFire.FLAGS) do
			p:GetAttributeChangedSignal(name):Connect(function()
				local session = sessions[p]
				if session then RapidFire.Step(p, session.stuck, nil) end
			end)
		end
	end
	return sessions[p]
end
Players.PlayerAdded:Connect(ensureSession)
for _, p in ipairs(Players:GetPlayers()) do ensureSession(p) end

Players.PlayerRemoving:Connect(function(p)
	history[p] = nil
	sessions[p] = nil
	poses[p] = nil
end)

-- A stuck gun (RapidFire) comes free once they no longer carry it, or go down.
task.spawn(function()
	while true do
		task.wait(0.25)
		for p, session in pairs(sessions) do
			if next(session.stuck.guns) then
				local carried = {}
				local Lifecycle = Registry.Lifecycle
				local inv = Lifecycle and Lifecycle.GetInventory and Lifecycle.GetInventory(p)
				if inv and p:GetAttribute("Downed") ~= true then
					for i = 1, Inventory.SLOT_COUNT do
						local item = Inventory.Get(inv, i)
						if item and item.class then carried[item.class] = true end
					end
				end
				RapidFire.Step(p, session.stuck, carried)
			end
		end
	end
end)

--=====================================================================
-- RECOIL SYNC
--=====================================================================

local function syncRecoil(p, includeSalt)
	local session = sessions[p]
	if not session then return end
	RecoilSync:FireClient(p, {
		salt   = includeSalt and session.salt or nil,
		index  = session.recoil.indexAtFire,
		tail   = session.recoil.tail,
		shotId = session.recoil.shotId,
	})
end

-- Client-pull. A broadcast on PlayerAdded fires before the client's listener
-- exists, so the client asks and we answer.
RecoilSync.OnServerEvent:Connect(function(p)
	if not p.Parent then return end
	local session = ensureSession(p)
	RecoilSync:FireClient(p, { salt = session.salt })
end)

-- Push on spawn as well, so a respawn re-arms the client without it polling.
task.spawn(function()
	while not (Registry.Lifecycle and Registry.Lifecycle.Spawned) do task.wait() end
	Registry.Lifecycle.Spawned:Connect(function(p)
		local session = sessions[p]
		if not session then return end
		RapidFire.Step(p, session.stuck, {})   -- a new life: nothing stuck
		Recoil.reset(session.recoil, GameClock.Now())
		session.ammo = {}
		syncRecoil(p, true)
	end)
end)

--=====================================================================
-- RAY VS ORIENTED BOX
--=====================================================================

-- Slab method in the box's local space. Returns the distance along the ray to
-- the entry point, or nil if there's no intersection in front of the origin.
local function rayVsOBB(origin, dir, boxCF, boxSize)
	local localOrigin = boxCF:PointToObjectSpace(origin)
	local localDir = boxCF:VectorToObjectSpace(dir)
	local half = boxSize * 0.5

	local tMin, tMax = -math.huge, math.huge

	local o = { localOrigin.X, localOrigin.Y, localOrigin.Z }
	local d = { localDir.X, localDir.Y, localDir.Z }
	local e = { half.X, half.Y, half.Z }

	for i = 1, 3 do
		if math.abs(d[i]) < 1e-8 then
			-- Ray is parallel to this slab: miss unless already inside it.
			if o[i] < -e[i] or o[i] > e[i] then return nil end
		else
			local t1 = (-e[i] - o[i]) / d[i]
			local t2 = ( e[i] - o[i]) / d[i]
			if t1 > t2 then t1, t2 = t2, t1 end
			if t1 > tMin then tMin = t1 end
			if t2 < tMax then tMax = t2 end
			if tMin > tMax then return nil end
		end
	end

	if tMax < 0 then return nil end
	return (tMin >= 0) and tMin or 0
end

--=====================================================================
-- HELPERS
--=====================================================================

-- Through the registry, like every other lookup: it knows nested folders,
-- the lowercase netKey names, and weapons that arrive in a pack after the
-- server started. This used to search ReplicatedStorage.Weapons itself and
-- remember a miss FOREVER, so a weapon first asked for before its pack landed
-- could never be fired for the rest of the session.
local function statsFor(name)
	if name == nil then return nil end
	return WeaponRegistry.Stats(name)
end

-- The item a packet's weapon is in their hands, and ITS stats: a gun with an
-- extended mag fires and reloads by its own numbers, not by its name's (the
-- plain gun's). With no item (a bot, mid-spawn), the name's.
local function heldStats(p, weaponName, slot)
	local item = heldItem(p, weaponName, slot)
	if item then return item, statsFor(item.class) or statsFor(weaponName) end
	return nil, statsFor(weaponName)
end

local function bodyOf(p)
	return workspace:FindFirstChild(p.UserId .. "RawBody")
end

-- A FILTER LIST FROM THINGS THAT MAY NOT EXIST. Never a table constructor:
-- `{ a, b }` with a nil `a` has a hole, and FilterDescendantsInstances stops
-- at the first hole, dropping everything after it. BulletFX is a CLIENT
-- folder -- always nil here -- so the shot's filter came out EMPTY: no NPCs
-- folder, no player bodies, the shooter's own body included, and a shot
-- fired while backing off went through the back of the shooter's own
-- (lagging) head. That was every "shooting an NPC / a prop hurts me".
local function filterOf(...)
	local out = {}
	for i = 1, select("#", ...) do
		local v = select(i, ...)
		if v ~= nil then table.insert(out, v) end
	end
	return out
end

local function humanoidOf(p)
	local body = bodyOf(p)
	local puppet = body and body:FindFirstChild("Puppet")
	return puppet and puppet:FindFirstChildOfClass("Humanoid")
end

-- THE ROUND YOU SEE IN THE GUN (ReplicatedStorage.GlacierModules.LoadedRound): on the gun
-- in their hands, whether its magazine has a round in it -- for everyone
-- else's screen (Player/RoundView) to hide a fired rocket until the reload.
-- After every shot, reload and equip.
local LoadedRound = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("LoadedRound"))
local function syncRound(p)
	local body = bodyOf(p)
	local puppet = body and body:FindFirstChild("Puppet")
	local holding = puppet and puppet:FindFirstChild("Holding")
	if not holding then return end
	local class = holding:GetAttribute("WeaponClass")
	local cfg = LoadedRound.Of(class and statsFor(class))
	if not cfg then return end
	local item = heldItem(p, class)
	local ammo = item and tonumber(item.ammo)
	holding:SetAttribute("RoundPart", cfg.part)
	holding:SetAttribute("RoundLoaded", ammo == nil or ammo > 0)
	game:GetService("CollectionService"):AddTag(holding, LoadedRound.TAG)
end

-- THE RIG, AT REST: each hit part's place relative to the root and its size,
-- read off the player's own puppet. The server never animates that puppet,
-- so it stands in its rest pose -- the fallback for any part a pose does not
-- cover. The head is sized by its mesh, not its part: an R6 head part is a
-- 2 x 1 x 1 slab, the head you see a 1.25 cube inside it.
local rests = setmetatable({}, { __mode = "k" })   -- [puppet] = { [name] = { offset, size } }
-- A BODY OF ANY SHAPE (an NPC kind's own: NPCRig, FreeBody): every part of
-- it is a hit box, in its rest pose, except those marked HitGroup "none";
-- the names it is tested in, in order (a name used twice gets "#2").
local restOrder = setmetatable({}, { __mode = "k" })   -- [puppet] = { name, ... }

local function restOf(puppet)
	local cached = rests[puppet]
	if cached then return cached end
	local root = puppet and puppet.PrimaryPart
	if not root then return nil end

	local rest = {}
	if puppet:GetAttribute("FreeBody") == true then
		local order = {}
		for _, part in ipairs(puppet:GetDescendants()) do
			if part:IsA("BasePart") and part ~= root and part:GetAttribute("HitGroup") ~= "none"
				and not part:FindFirstAncestorOfClass("Accessory") then
				local name, n = part.Name, 1
				while rest[name] do
					n += 1
					name = part.Name .. "#" .. n
				end
				rest[name] = { offset = root.CFrame:ToObjectSpace(part.CFrame), size = part.Size }
				table.insert(order, name)
			end
		end
		if #order == 0 then return nil end
		rests[puppet] = rest
		restOrder[puppet] = order
		return rest
	end
	for _, name in ipairs(HIT_PARTS) do
		local part = puppet:FindFirstChild(name)
		if part and part:IsA("BasePart") then
			local size = part.Size
			local mesh = part:FindFirstChildOfClass("SpecialMesh")
			if mesh and mesh.MeshType == Enum.MeshType.Head then
				size = mesh.Scale   -- the head mesh is a unit cube scaled by this
			end
			rest[name] = { offset = root.CFrame:ToObjectSpace(part.CFrame), size = size }
		end
	end
	if next(rest) == nil then return nil end
	rests[puppet] = rest
	return rest
end

local function puppetOf(p)
	local body = bodyOf(p)
	return body and body:FindFirstChild("Puppet")
end

-- A reported pose, kept part by part where it is believable.
acceptPose = function(p, reported)
	local rest = restOf(puppetOf(p))
	if not rest then return end
	local pose = {}
	for name, entry in pairs(rest) do
		local cf = reported[name]
		if typeof(cf) == "CFrame" and cf == cf
			and (cf.Position - entry.offset.Position).Magnitude <= POSE_SLACK then
			pose[name] = cf
		end
	end
	poses[p] = pose
end

-- Every hit part's box at this root transform: { name, cframe, size }.
-- (A crawler's legs are gone: NPCServer's Crawl marks it Legless.)
local LEGS = { ["Left Leg"] = true, ["Right Leg"] = true }
local function boxesOfPuppet(puppet, cf, pose)
	local rest = restOf(puppet)
	local out = {}
	if not rest then return out end
	local legless = puppet:GetAttribute("Legless") == true
	for _, name in ipairs(restOrder[puppet] or HIT_PARTS) do
		local entry = rest[name]
		if entry and not (legless and LEGS[name]) then
			local offset = (pose and pose[name]) or entry.offset
			table.insert(out, { name = name, cf = cf * offset, size = entry.size })
		end
	end
	return out
end

-- `was`: their sample then (sampleAt), for how much lower they were drawn on a slope.
local function boxesFor(p, cf, pose, was)
	local puppet = puppetOf(p)
	if was and was.box and was.grounded and FootDrop.STANDS[was.anim] then
		local over = UpsideDown.OnItsHead(cf)   -- (on a ceiling: its feet are at the top)
		cf = cf - UpsideDown.Up(FootDrop.Of(puppet, cf, cf.Position.Y + was.box.Y - (over and -was.tall or was.tall) / 2), over)
	end
	return boxesOfPuppet(puppet, cf, pose)
end

-- An NPC's, its root at cf. (Its pose the server does not know: at rest.)
local function npcBoxes(model, cf)
	local npc = Registry.NPC
	local floor = npc and type(npc.FloorOf) == "function" and npc.FloorOf(model, cf) or nil
	if floor then cf = cf - Vector3.new(0, FootDrop.Of(model, cf, floor), 0) end
	return boxesOfPuppet(model, cf, nil)
end

-- NPC BODIES, rewound like players': NPCServer keeps where each puppet's
-- root was, and their boxes are tested the same way. { model, cf } each.
local function npcsAt(t, from, to)
	local npc = Registry.NPC
	-- Only those near the stretch, where NPCServer can say (BROAD PHASE).
	if from and to and npc and type(npc.RewoundNear) == "function" then
		local ok, list = pcall(npc.RewoundNear, t, from, to, 40)
		if ok and type(list) == "table" then return list end
	end
	if npc and type(npc.Rewound) == "function" then
		local ok, list = pcall(npc.Rewound, t)
		if ok and type(list) == "table" then return list end
	end
	return {}
end

-- THE HIT A SHOOTER SAW ON AN NPC, checked before it counts.
--
-- The server keeps an NPC's root but not its pose: its boxes stand at rest
-- -- arms down, legs straight -- while every client draws it walking, gun
-- up, head turned. A shot through the raised arm the shooter saw went
-- through the empty air of the rest pose and did not count. So the
-- shooter's client says which part its own ray met and where, and the
-- server takes it only if all of this holds:
--
--   ON THE SHOT     the point lies on the server's own ray for this shot
--                   (same seed, same spread), within a small tolerance
--   NOTHING BEFORE  no wall, and no closer hit, between the muzzle and it
--   ON THE BODY     within reach of that NPC's body where it stood when the
--                   shooter saw it (its root rewound to their view time)
--   THAT PART       near the part claimed -- or else the part it is nearest,
--                   so a "head" claim on a shin counts as a leg
--
-- Returns dist, model, part, or nil.
local CLAIM_RAY_SLACK = 0.75     -- studs off the ray, plus 1% of the distance
local CLAIM_PART_SLACK = 1.25    -- studs from the claimed part's rest box
local CLAIM_NEAR_SLACK = 1.75    -- studs from the nearest part's rest box

local function distanceToBox(point, boxCF, size)
	local p = boxCF:PointToObjectSpace(point)
	local h = size * 0.5
	local q = Vector3.new(
		math.max(math.abs(p.X) - h.X, 0),
		math.max(math.abs(p.Y) - h.Y, 0),
		math.max(math.abs(p.Z) - h.Z, 0))
	return q.Magnitude
end

local function claimedNpcHit(packet, origin, dir, viewTime, limit)
	local model = packet.npc
	local point = packet.npcPoint
	if typeof(model) ~= "Instance" or not model:IsA("Model") or typeof(point) ~= "Vector3" then return nil end
	if model:GetAttribute("Dead") or not model.Parent then return nil end
	local npc = Registry.NPC
	if not (npc and type(npc.SampleAt) == "function") then return nil end

	local along = (point - origin):Dot(dir)
	if along <= 0 or along > limit + 0.25 then return nil end
	local off = ((origin + dir * along) - point).Magnitude
	if off > CLAIM_RAY_SLACK + along * 0.01 then return nil end

	local ok, cf = pcall(npc.SampleAt, model, viewTime)
	if not ok or typeof(cf) ~= "CFrame" then return nil end

	local boxes = npcBoxes(model, cf)
	local claimed = type(packet.npcPart) == "string" and packet.npcPart or nil
	local nearest, nearestDist = nil, math.huge
	for _, box in ipairs(boxes) do
		local d = distanceToBox(point, box.cf, box.size)
		if box.name == claimed and d <= CLAIM_PART_SLACK then
			return along, model, box.name
		end
		if d < nearestDist then nearest, nearestDist = box.name, d end
	end
	if nearest and nearestDist <= CLAIM_NEAR_SLACK then
		return along, model, nearest
	end
	return nil
end

-- BROAD PHASE: a body nowhere near a stretch is not rewound or box-tested.
-- "Near" is CULL_RADIUS studs from the stretch, plus as far as it could have
-- moved between the time tested and its latest known place.
local CULL_RADIUS = 12
local CULL_SPEED = 60   -- studs/s: faster than anyone moves

local function segmentDistance(p, a, b)
	local ab = b - a
	local len2 = ab:Dot(ab)
	if len2 < 1e-8 then return (p - a).Magnitude end
	local k = math.clamp((p - a):Dot(ab) / len2, 0, 1)
	return (p - (a + ab * k)).Magnitude
end

-- The nearest NPC box a ray enters before `limit`: dist, model, part.
local function npcHit(origin, dir, t, limit, skip, through)
	local bestT, bestModel, bestPart = limit, nil, nil
	local reach = (limit and limit < 1e6) and limit or 2000
	for _, e in ipairs(npcsAt(t, origin, origin + dir * reach)) do
		local model = e.model
		if model ~= skip and model.Parent and not model:GetAttribute("Dead")
			and not (through and through(model)) then
			-- (Only one the round comes near is looked under.)
			local near = segmentDistance(e.cf.Position, origin, origin + dir * reach) < CULL_RADIUS
			for _, box in ipairs(near and npcBoxes(model, e.cf) or boxesOfPuppet(model, e.cf, nil)) do
				local hitT = rayVsOBB(origin, dir, box.cf, box.size)
				if hitT and hitT < bestT then
					bestT, bestModel, bestPart = hitT, model, box.name
				end
			end
		end
	end
	return bestT, bestModel, bestPart
end

-- Bots and test dummies aren't in the history system: they're server-owned, so
-- their live position IS correct. Raycast handles them.
local function humanoidFromPart(part)
	local node = part.Parent
	while node and node ~= workspace do
		if node:IsA("Model") then
			local hum = node:FindFirstChildOfClass("Humanoid")
			if hum then return hum, node end
		end
		node = node.Parent
	end
	return nil, nil
end

--=====================================================================
-- A BULLET'S PATH, RESOLVED
--=====================================================================
-- BulletPath gives the stretches a bullet flies -- through what it pierced,
-- off what it glanced from. Each is tested in turn against the bodies on it:
-- a dummy it ran into, every rewound player, every NPC (and, on the first
-- stretch, the NPC hit the shooter's client claims). The first body takes
-- the shot, at that stretch's damage, and the path ends there. A
-- Destructible a stretch ends on -- pierced, glanced off or stopped by --
-- takes it too.
--
-- o: shooter (Player) / shooterModel (an NPC's) / ownBody, time (players'
-- rewind), npcTime, through (NPCs the round passes), noPlayers (a turret's:
-- through every player), claim(from, dir, limit), damage, attacker. Returns { model, part, pos, mult, distance } or
-- nil; the segments are cut short at a body.
local function playerNear(other, from, to, t)
	local h = history[other]
	local latest = h and h[#h]
	if not latest then return false end
	local slack = CULL_RADIUS + math.abs(latest.t - (t or latest.t)) * CULL_SPEED
	return segmentDistance(latest.cf.Position, from, to) <= slack
end

-- THE HEADSHOT DING (SoundKeys.headshot): heard round the head that was hit,
-- by everyone within its range, through the engine's sounds (culled, and
-- fading with distance) -- not by the whole map. The shooter hears it however
-- far off they are, a little quieter, at their own ear: a sniper's
-- confirmation.
local function headshotSound(at, shooter)
	local G = require(ReplicatedStorage:WaitForChild("Glacier"))
	pcall(G.SoundKeyAt, "headshot", at)
	if typeof(shooter) ~= "Instance" or not shooter:IsA("Player") then return end
	local def = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("SoundKeys")).Defs.headshot
	local puppet = G.PuppetOf(shooter)
	local ear = puppet and puppet:GetPivot().Position
	local remote = (ReplicatedStorage:FindFirstChild("GlacierRemotes") or ReplicatedStorage):FindFirstChild("SoundFX")
	if def and ear and remote and (ear - at).Magnitude > (def.range or 90) * 1.25 then
		remote:FireClient(shooter, "shot", "headshot", ear, 1, 0.6)
	end
end

-- sv_debug_hitreg: a line to the shooter's console about their shot.
local function hitlog(p, text)
	if not Config.Values.sv_debug_hitreg or typeof(p) ~= "Instance" or not p:IsA("Player") then return end
	local log = (ReplicatedStorage:FindFirstChild("GlacierRemotes") or ReplicatedStorage):FindFirstChild("ConsoleLog")
	if log then log:FireClient(p, "[hitreg] " .. text, false) end
end

-- What a traced path went through, as one line: each stretch's kind, how
-- far along it ended, and what it met.
local function describePath(segments)
	local parts = {}
	for _, seg in ipairs(segments) do
		local what = seg.hit and seg.hit.Instance and seg.hit.Instance:GetFullName() or nil
		table.insert(parts, ("%s @%.0f%s"):format(seg.kind, (seg.dist or 0) + (seg.to - seg.from).Magnitude,
			what and (" " .. what:gsub("^Workspace%.", "")) or ""))
	end
	return #parts > 0 and table.concat(parts, "  >  ") or "nothing"
end

local function resolvePath(segments, o)
	-- COLLATERAL (BulletPath.BodyCost): a round goes through a body while it
	-- has the power, losing some of its damage each time; every body it
	-- meets is hit, nearest first. Bodies the trace saw itself (a dummy) it
	-- already paid for; players and NPCs, tested here, are paid for here --
	-- and a wall further on that the round no longer has the power for
	-- stops it there.
	-- A FLYING round (o.state) is resolved a step at a time: what it has
	-- hit and spent so far carries over from one step to the next.
	local st = o.state or {}
	st.hitModels = st.hitModels or {}
	if st.power0 == nil then st.power0 = segments[1] and segments[1].power or 0 end
	local hits, hitModels = {}, st.hitModels
	local cost, most = BulletPath.BodyCost(o.stats)
	local power0 = st.power0
	local spent, bodyMult = st.spent or 0, st.bodyMult or 1
	local before = st.count or 0
	local roundStopped = false
	local i = 1
	while i <= #segments do
		local seg = segments[i]
		if spent > 0 and seg.power and seg.power - spent < 0 then
			-- Through a wall it no longer had the power for, after the bodies:
			-- it stopped there.
			if i > 1 then
				local prev = segments[i - 1]
				prev.kind, prev.exit = "stop", nil
			end
			for j = #segments, i, -1 do table.remove(segments, j) end
			roundStopped = true
			break
		end
		local vec = seg.to - seg.from
		local len = vec.Magnitude
		local dir = len > 1e-4 and vec / len or nil
		local at = -1
		local stopped = false
		while dir do
			local model, part, t, traced = nil, nil, nil, false
			if seg.kind == "body" and seg.hit then
				local hum, m = humanoidFromPart(seg.hit.Instance)
				if hum and hum.Health > 0 and m ~= o.shooterModel and not hitModels[m]
					and not (o.ownBody and m:IsDescendantOf(o.ownBody)) then
					model, part, t, traced = m, seg.hit.Instance.Name, len, true
				end
			end
			local limit = len + 1e-3
			for _, other in ipairs(Players:GetPlayers()) do
				if other ~= o.shooter and not o.noPlayers and playerNear(other, seg.from, seg.to, o.time) then
					local cf, _, _, pose, was = sampleAt(other, o.time)
					local hum = cf and humanoidOf(other)
					if hum and hum.Health > 0 and not hitModels[hum.Parent] then
						for _, box in ipairs(boxesFor(other, cf, pose, was)) do
							local bt = rayVsOBB(seg.from, dir, box.cf, box.size)
							if bt and bt > at and bt < (t or limit) then
								t, model, part, traced = bt, hum.Parent, box.name, false
							end
						end
					end
				end
			end
			local nt, nmodel, npart = npcHit(seg.from, dir, o.npcTime, t or limit, o.shooterModel, function(m)
				return hitModels[m] or (o.through ~= nil and o.through(m))
			end)
			if nmodel and nt > at then t, model, part, traced = nt, nmodel, npart, false end
			if not model and i == 1 and #hits == 0 and o.claim then
				local ct, cmodel, cpart = o.claim(seg.from, dir, t or limit)
				if cmodel and not hitModels[cmodel] then t, model, part, traced = ct, cmodel, cpart, false end
			end
			if not model then break end

			local pos = seg.from + dir * t
			table.insert(hits, { model = model, part = part, pos = pos, mult = seg.mult * bodyMult,
				distance = seg.dist + t, dir = dir })
			hitModels[model] = true
			if traced then
				-- At the end of this stretch, as the trace found it: whether
				-- the round went on is the next stretch's to say.
				if i == #segments then stopped = true end
				break
			end
			local power = (seg.power or 0) - spent
			if not cost or before + #hits > most or power < cost then
				seg.to = pos
				seg.kind, seg.hit, seg.exit = "body", nil, nil
				for j = #segments, i + 1, -1 do table.remove(segments, j) end
				stopped = true
				roundStopped = true
				break
			end
			spent += cost
			bodyMult *= BulletPath.BodyMult(cost, power0)
			at = t
		end
		if stopped then break end
		if seg.hit and seg.kind ~= "body" and Registry.Props then
			local dealt = Registry.Props.Damage(seg.hit.Instance, (o.damage or 25) * seg.mult * bodyMult, {
				attacker = o.attacker, kind = "bullet", point = seg.hit.Position, direction = dir,
			})
			if o.log and Registry.Props.IsDestructible and Registry.Props.IsDestructible(seg.hit.Instance) then
				o.log(("prop %s took %.0f"):format(seg.hit.Instance.Name, tonumber(dealt) or 0))
			end
		end
		i += 1
	end
	st.spent, st.bodyMult, st.count = spent, bodyMult, before + #hits
	return hits[1], hits, roundStopped
end

--=====================================================================
-- FLYING ROUNDS (BulletPath's flight; docs/BULLETS.md)
--=====================================================================
-- With sv_ballistics on, a gun's round TRAVELS: it leaves at its speed,
-- drops under gravity, and goes through and off what it meets by the same
-- rules as a hitscan shot. The server flies every one in fixed steps and
-- resolves each step's stretch as a hitscan path is resolved -- players
-- where the shooter saw them at that moment of the flight (the shot's time
-- plus how long it has flown), NPCs likewise, dummies and the world as
-- they are -- with what the round has spent on bodies carried from step
-- to step.
--
-- The part of the flight that happened while the shot was on its way here
-- is flown at once (CATCH-UP); the rest, frame by frame. Every client draws
-- the same flight from one launch packet; a stop packet says where it ended.

local flights = {}
local nextFlight = 0
local MAX_FLIGHTS = 600

local function flightParams(ownerModel)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local exclude = filterOf(workspace:FindFirstChild("BulletFX"), workspace:FindFirstChild("NPCs"),
		workspace:FindFirstChild("Turrets"), workspace:FindFirstChild("Drones"))
	if ownerModel then table.insert(exclude, ownerModel) end
	for _, other in ipairs(Players:GetPlayers()) do
		local b = bodyOf(other)
		if b then table.insert(exclude, b) end
	end
	params.FilterDescendantsInstances = exclude
	return params
end

local function flightHit(fl, hit)
	local dealt, killed, group = Health.Damage(hit.model, fl.damage * hit.mult, {
		hitPart = hit.part,
		attacker = fl.attacker,
		stats = fl.stats,
		distance = hit.distance,
		direction = hit.dir,
		at = hit.pos,
	})
	if dealt <= 0 then return end
	if type(fl.stats) == "table" and (fl.stats.chain or fl.stats.shock) then
		Specials.Chain(fl.attacker, fl.stats, hit.model, hit.pos, fl.damage * hit.mult, fl.origin)
	end
	if group == "head" then headshotSound(hit.pos, fl.owner) end
	if fl.owner then
		BulletFX:FireClient(fl.owner, { hitmarker = true, headshot = group == "head", killed = killed, damage = dealt })
	end
end

-- sv_showimpacts: a blue box where the SERVER's round hit or stopped --
-- next to the red one the shooter's screen draws where it thought it did.
-- Where they differ is where a shot you saw land didn't count.
local function showImpact(pos)
	if not Config.Values.sv_showimpacts or typeof(pos) ~= "Vector3" then return end
	local part = Instance.new("Part")
	part.Name = "ServerImpact"
	part.Anchored, part.CanCollide, part.CanQuery, part.CanTouch = true, false, false, false
	part.CastShadow = false
	part.Material = Enum.Material.Neon
	part.Transparency = 0.35
	part.Color = Color3.fromRGB(70, 140, 255)
	part.Size = Vector3.new(0.3, 0.3, 0.3)
	part.CFrame = CFrame.new(pos)
	part.Parent = workspace:FindFirstChild("BulletFX") or workspace
	Debris:AddItem(part, 4)
end

local function endFlight(fl)
	if fl.over then return end
	fl.over = true
	if fl.owner then showImpact(fl.f.pos) end
	BulletFX:FireAllClients({ stop = fl.id, pos = fl.f.pos })
end

-- On by `real` seconds of real time (game time at host_timescale), in
-- straight stretches of up to MAX_CHORD between points of its true curve
-- (BulletPath.StepFlight): a frame's worth at a time, a few for a catch-up.
local MAX_CHORD = 1 / 20
local function advanceFlight(fl, real)
	local scale = math.max(GameClock.Scale(), 1e-3)
	local g = tonumber(Config.Values.sv_gravity) or 72.7
	fl.pending += real * scale
	while fl.pending > 1e-6 and not fl.f.done do
		local dt = math.min(fl.pending, MAX_CHORD)
		fl.pending -= dt
		fl.realAge += dt / scale
		local segs = BulletPath.StepFlight(fl.f, g, dt)
		if #segs > 0 then
			local _, hits, stopped = resolvePath(segs, {
				shooter = fl.owner,
				shooterModel = fl.ownerModel,
				ownBody = fl.ownBody,
				time = fl.t0 + fl.realAge,
				npcTime = fl.view + fl.realAge,
				through = fl.through,
				noPlayers = fl.noPlayers,
				stats = fl.stats,
				damage = fl.damage,
				attacker = fl.attacker,
				state = fl.state,
			})
			for _, hit in ipairs(hits) do
				flightHit(fl, hit)
				if fl.owner then showImpact(hit.pos) end
			end
			if stopped then
				local last = segs[#segs]
				if last then fl.f.pos = last.to end
				fl.f.done = true
			end
		end
	end
	if fl.f.done then endFlight(fl) end
end

-- A round away. o: owner (Player) or ownerModel (an NPC's, a turret's),
-- stats, weapon (its name, for the clients), origin, dir (unit), seed, t0
-- (the server time it was fired at), view (when its NPCs were seen),
-- damage, attacker, through, noPlayers, shotId.
local function launchFlight(o)
	local speed = BulletPath.BulletOf(o.stats)
	nextFlight += 1
	local f = BulletPath.NewFlight(o.origin, o.dir * speed, o.stats, flightParams(o.ownerModel), o.seed)
	local fl = {
		id = nextFlight, f = f, owner = o.owner, ownerModel = o.ownerModel,
		ownBody = o.owner and bodyOf(o.owner) or nil, stats = o.stats,
		t0 = o.t0, view = o.view or o.t0, realAge = 0, pending = 0, state = {},
		damage = o.damage, attacker = o.attacker, through = o.through, noPlayers = o.noPlayers,
		pellet = o.pellet, origin = o.origin,
	}
	BulletFX:FireAllClients({
		launch = fl.id,
		shooter = o.owner,
		npc = (not o.owner) and o.ownerModel or nil,
		weapon = o.weapon,
		origin = o.origin,
		velocity = f.vel,
		seed = o.seed,
		drop = f.drop,
		drag = f.drag,
		range = f.range,
		life = f.life,
		shotId = o.shotId,
		pellet = o.pellet,
	})
	advanceFlight(fl, math.max(workspace:GetServerTimeNow() - o.t0, 0))
	if not fl.over then
		table.insert(flights, fl)
		if #flights > MAX_FLIGHTS then endFlight(table.remove(flights, 1)) end
	end
	return fl
end

RunService.Heartbeat:Connect(function(realDt)
	if #flights == 0 then return end
	for i = #flights, 1, -1 do
		local fl = flights[i]
		if not fl.over then
			local ok, err = pcall(advanceFlight, fl, realDt)
			if not ok then
				warn("[WeaponServer] a flying round: " .. tostring(err))
				fl.f.done = true
				endFlight(fl)
			end
		end
		if fl.over then table.remove(flights, i) end
	end
end)

-- Where the path ends, the surface's normal there (or back along the shot,
-- on a body or nothing) and its material: the old single-hit fields.
local function pathEnd(segments, origin, dir, range)
	local last = segments[#segments]
	if not last then return origin + dir * range, -dir, nil end
	if last.hit and last.kind ~= "body" then
		return last.to, last.hit.Normal, last.hit.Material
	end
	return last.to, -dir, nil
end

-- For every client to draw: each stretch's ends, what it met, how.
local function fxPath(segments)
	local out = {}
	for _, seg in ipairs(segments) do
		table.insert(out, {
			f = seg.from, t = seg.to, k = seg.kind, x = seg.exit,
			n = seg.hit and seg.hit.Normal or nil,
			m = seg.hit and seg.hit.Material or nil,
		})
	end
	return out
end

--=====================================================================
-- DEBUG HITBOXES
--=====================================================================

-- Cvar-gated and called INLINE from the fire handler, after the gates pass.
-- The old version was a second OnServerEvent connection, so it drew boxes for
-- shots the real handler had already rejected -- which reads as a hitreg bug
-- when it isn't one.
local function showBox(cf, size, colour)
	local part = Instance.new("Part")
	part.Anchored, part.CanCollide, part.CanQuery = true, false, false
	part.Transparency = 0.7
	part.Color = colour
	part.Size = size
	part.CFrame = cf
	part.Parent = workspace
	Debris:AddItem(part, 2)
end

local function debugRewind(shooter, shotTime)
	if not Config.Values.sv_lagcomp_debug then return end
	for _, other in ipairs(Players:GetPlayers()) do
		if other ~= shooter then
			local cf, _, _, pose, was = sampleAt(other, shotTime)
			if cf then
				for _, box in ipairs(boxesFor(other, cf, pose, was)) do
					showBox(box.cf, box.size, box.name == "Head" and Color3.fromRGB(255, 80, 80)
						or Color3.fromRGB(80, 160, 255))
				end
			end
		end
	end
end

--=====================================================================
-- FIRE
--=====================================================================

--=====================================================================
-- ALLIES, STEALTH, PROJECTILES
--=====================================================================

-- WHO IS ON YOUR SIDE: with mp_coop every player is; otherwise players on
-- the same real team (not the "FFA" every free-for-all puts everyone on).
-- NPCs are nobody's.
local function playerOfModel(model)
	for _, other in ipairs(Players:GetPlayers()) do
		local hum = humanoidOf(other)
		if hum and hum.Parent == model then return other end
	end
	return nil
end

local function alliesOf(owner, model)
	if not (typeof(owner) == "Instance" and owner:IsA("Player")) then return false end
	local other = playerOfModel(model)
	if not other or other == owner then return false end
	if Config.Values.mp_coop == true then return true end
	return owner.Team ~= nil and owner.Team == other.Team and owner.Team.Name ~= "FFA"
end

-- ROGUE STEALTH (Classes): worn rogue gear gives a meter (Class_rogue_
-- stealth). It fills while you hold back -- quicker standing still -- and
-- any attack empties it; a ROGUE attack with it full is a STEALTH STRIKE:
-- 1.5x damage plus the gear's stealthStrike, and a thrown weapon goes
-- through everyone in its way. Published on the Player (Stealth,
-- StealthMax) for the HUD.
local STEALTH_STILL, STEALTH_MOVING = 25, 10   -- a second, at no bonus
local STEALTH_PAUSE = 0.6                      -- seconds after an attack before it fills
local stealth = {}   -- [player] = { value, lastAttack }

local function stealthOf(p)
	local st = stealth[p]
	if not st then
		st = { value = 0, lastAttack = -math.huge }
		stealth[p] = st
	end
	return st
end

-- An attack with `s`: whether it is a stealth strike, and the meter spent.
local function spendStealth(p, s)
	local most = Classes.Bonus(p, "rogue", "stealth")
	local st = stealthOf(p)
	local strike = most > 0 and Classes.Of(s) == "rogue" and st.value >= most - 1e-3
	st.value = 0
	st.lastAttack = GameClock.Now()
	return strike
end

Players.PlayerRemoving:Connect(function(p) stealth[p] = nil end)

task.spawn(function()
	local last = GameClock.Now()
	while true do
		task.wait(0.1)
		local now = GameClock.Now()
		local dt = math.max(now - last, 0)
		last = now
		for _, p in ipairs(Players:GetPlayers()) do
			local most = Classes.Bonus(p, "rogue", "stealth")
			if most > 0 then
				local st = stealthOf(p)
				if now - st.lastAttack > STEALTH_PAUSE then
					local moving = speedAt(p, workspace:GetServerTimeNow()) > 2
					local rate = (moving and STEALTH_MOVING or STEALTH_STILL) * (1 + Classes.Bonus(p, "rogue", "stealthRegen"))
					st.value = math.min(st.value + rate * dt, most)
				end
				local shown = math.floor(st.value + 0.5)
				if p:GetAttribute("Stealth") ~= shown then p:SetAttribute("Stealth", shown) end
				if p:GetAttribute("StealthMax") ~= most then p:SetAttribute("StealthMax", most) end
			elseif p:GetAttribute("StealthMax") ~= nil then
				p:SetAttribute("Stealth", nil)
				p:SetAttribute("StealthMax", nil)
				stealth[p] = nil
			end
		end
	end
end)

-- PROJECTILES: a weapon with `projectile = { ... }` throws or fires
-- something that flies, under gravity, instead of a hitscan round.
--
--   speed    studs/s it leaves at (120)
--   gravity  of sv_gravity (0.5; 0 flies straight)
--   radius   how fat it is, for hitting (0.25)
--   life     seconds before it is gone (3)
--   pierce   bodies it goes through before it stops (0)
--   heal     a heal-or-harm bolt: heals an ally it touches by this (times
--            the healer's heal bonus), hurts anyone else
--   color, size, light, model ("self": the weapon's own model, spinning)
--            -- how it looks (Player/Projectiles)
--
-- The server flies it and decides what it hits (players where they are
-- now, NPCs, the world, a dummy); every client draws it from the
-- ProjectileFX remote, the shooter's own from the moment it threw.
local ProjectileFX = ensureRemote("ProjectileFX")
local flying = {}
local nextProjectile = 0

local function projectileParams(ownerModel)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local exclude = filterOf(workspace:FindFirstChild("BulletFX"), workspace:FindFirstChild("NPCs"),
		workspace:FindFirstChild("Ragdolls"))
	if ownerModel then table.insert(exclude, ownerModel) end
	for _, other in ipairs(Players:GetPlayers()) do
		local b = bodyOf(other)
		if b then table.insert(exclude, b) end
	end
	params.FilterDescendantsInstances = exclude
	return params
end

-- What a projectile does to a body it reaches.
local function projectileHits(proj, model, part, pos, dir)
	local owner = proj.owner
	if proj.heal and proj.heal > 0 and alliesOf(owner, model) then
		local amount = proj.heal * (1 + Classes.Bonus(owner, "healer", "heal"))
		Health.Heal(model, amount)
		if typeof(owner) == "Instance" and owner:IsA("Player") then
			BulletFX:FireClient(owner, { hitmarker = true, healed = true })
		end
		return
	end
	local dealt, killed, group = Health.Damage(model, proj.damage, {
		hitPart = part,
		attacker = owner,
		stats = proj.stats,
		distance = proj.travelled,
		direction = dir,
		at = pos,
	})
	if dealt > 0 and type(proj.stats) == "table" and (proj.stats.chain or proj.stats.shock) then
		Specials.Chain(owner, proj.stats, model, pos, proj.damage, nil)
	end
	if dealt > 0 and group == "head" then headshotSound(pos, owner) end
	if dealt > 0 and typeof(owner) == "Instance" and owner:IsA("Player") then
		BulletFX:FireClient(owner, { hitmarker = true, headshot = group == "head", killed = killed, damage = dealt })
	end
end

local ProjectileMotor = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("ProjectileMotor"))

local function launchProjectile(owner, ownerModel, s, origin, dir, opts)
	local cfg = s.projectile
	opts = opts or {}
	nextProjectile += 1
	-- A rocket leaves the tube slowly and its motor takes it up to speed
	-- (ProjectileMotor); anything else flies at its speed from the start.
	local motor = ProjectileMotor.Of(cfg)
	local speed = ProjectileMotor.LaunchSpeed(cfg)
	local proj = {
		id = nextProjectile,
		owner = owner,
		ownerModel = ownerModel,
		stats = s,
		pos = origin,
		vel = dir.Unit * speed,
		gravity = (tonumber(cfg.gravity) or 0.5),
		radius = math.clamp(tonumber(cfg.radius) or 0.25, 0, 4),
		life = tonumber(cfg.life) or 3,
		age = 0,
		travelled = 0,
		pierce = opts.pierce or math.floor(tonumber(cfg.pierce) or 0),
		damage = opts.damage or (s.damage or 20),
		heal = tonumber(cfg.heal) or 0,
		hit = {},
		params = projectileParams(ownerModel),
		motor = motor,
	}
	table.insert(flying, proj)
	ProjectileFX:FireAllClients({
		id = proj.id,
		shooter = owner,
		shotId = opts.shotId,
		weapon = s.name,
		origin = origin,
		velocity = proj.vel,
		strike = opts.strike == true,
	})
	return proj
end

-- The nearest body on a stretch, not already hit: { t, model, part }.
local function bodyOnStretch(proj, from, dir, len)
	local bestT, bestModel, bestPart = len + 1e-3, nil, nil
	local now = workspace:GetServerTimeNow()
	for _, other in ipairs(Players:GetPlayers()) do
		if other ~= proj.owner then
			local hum = humanoidOf(other)
			if hum and hum.Health > 0 and not proj.hit[hum.Parent] then
				local cf, _, _, pose, was = sampleAt(other, now)
				if cf then
					for _, box in ipairs(boxesFor(other, cf, pose, was)) do
						local t = rayVsOBB(from, dir, box.cf, box.size + Vector3.one * proj.radius * 2)
						if t and t < bestT then bestT, bestModel, bestPart = t, hum.Parent, box.name end
					end
				end
			end
		end
	end
	local nt, nmodel, npart = npcHit(from, dir, now, bestT, proj.ownerModel, function(m) return proj.hit[m] == true end)
	if nmodel then bestT, bestModel, bestPart = nt, nmodel, npart end
	return bestModel and bestT or nil, bestModel, bestPart
end

-- A projectile with `explode` goes off where it stops: where it struck, or
-- where its life ran out (unless explode.onExpire is false) -- a grenade
-- launcher's round, a rocket (Glacier1.Explosions).
--   explode = { grade, radius, damage, falloff, cover, selfDamage,
--               teamDamage, armorRatio, sound, props, onExpire }   (or true: a grenade's)
local function stopProjectile(i, proj)
	table.remove(flying, i)
	ProjectileFX:FireAllClients({ id = proj.id, stop = proj.pos })
	local cfg = type(proj.stats.projectile) == "table" and proj.stats.projectile or {}
	local boom = cfg.explode
	if boom == true then boom = {} end
	if type(boom) == "table" and (proj.struck or boom.onExpire ~= false) then
		Explosions.Explode(proj.pos, {
			grade = boom.grade,
			radius = boom.radius,
			damage = boom.damage,
			falloff = boom.falloff,
			cover = boom.cover,
			selfDamage = boom.selfDamage,
			teamDamage = boom.teamDamage,
			armorRatio = boom.armorRatio,
			sound = boom.sound,
			props = boom.props,
			attacker = proj.owner,
			cause = proj.stats.name,
			normal = proj.hitNormal,
		})
	end
end

-- Leave a model out of a projectile's world raycasts from now on.
local function projectileSkip(proj, model)
	local list = proj.params.FilterDescendantsInstances
	table.insert(list, model)
	proj.params.FilterDescendantsInstances = list
end

-- One stretch of flight: true when the projectile is done.
local function projectileStretch(proj, move)
	local len = move.Magnitude
	if len < 1e-5 then return false end
	local dir = move / len
	-- Bodies the world raycast meets that are not walls -- a corpse, a dummy
	-- already gone through -- are taken out and the stretch tried again.
	for _ = 1, 6 do
		-- (Through player clips -- a prop's brush, a Zombies window -- as rounds go.)
		local world = BulletPath.CastPastClips(proj.pos, move, proj.params, true)
		local worldT = world and world.Distance or len
		local dummy = nil
		if world then
			local corpse = BulletPath.CorpseOf(world.Instance)
			local hum, m = humanoidFromPart(world.Instance)
			if corpse or (hum and (m == proj.ownerModel or proj.hit[m])) then
				projectileSkip(proj, corpse or m)
				world = "again"
			elseif hum then
				dummy = m
			end
		end
		if world ~= "again" then
			-- A player or NPC nearer than whatever the world ray met.
			local bt, bm, bp = bodyOnStretch(proj, proj.pos, dir, worldT)
			if bm then
				proj.hit[bm] = true
				local at = proj.pos + dir * bt
				projectileHits(proj, bm, bp, at, dir)
				proj.travelled += bt
				proj.pos = at
				proj.pierce -= 1
				proj.struck, proj.hitNormal = true, -dir
				return proj.pierce < 0
			end
			if dummy then
				proj.hit[dummy] = true
				projectileSkip(proj, dummy)
				projectileHits(proj, dummy, world.Instance.Name, world.Position, dir)
				proj.travelled += world.Distance
				proj.pos = world.Position
				proj.pierce -= 1
				proj.struck, proj.hitNormal = true, world.Normal
				return proj.pierce < 0
			end
			if world then
				proj.pos = world.Position
				proj.travelled += world.Distance
				proj.struck, proj.hitNormal = true, world.Normal
				if Registry.Props then
					Registry.Props.Damage(world.Instance, proj.damage, {
						attacker = proj.owner, kind = "bullet", point = world.Position, direction = dir,
					})
				end
				return true
			end
			proj.pos += move
			proj.travelled += len
			return false
		end
	end
	proj.pos += move
	proj.travelled += len
	return false
end

RunService.Heartbeat:Connect(function(realDt)
	if #flying == 0 then return end
	local dt = realDt * GameClock.Scale()
	local g = tonumber(Config.Values.sv_gravity) or 72.7
	for i = #flying, 1, -1 do
		local proj = flying[i]
		local stepAge = proj.age
		proj.age += dt
		local done = proj.age > proj.life
		local left = dt
		while not done and left > 1e-5 do
			local step = math.min(left, 1 / 60)
			left -= step
			local vel = proj.vel - Vector3.new(0, g * proj.gravity * step, 0)
			vel = ProjectileMotor.Push(proj.motor, vel, stepAge, step)
			stepAge += step
			local move = (proj.vel + vel) * 0.5 * step
			proj.vel = vel
			done = projectileStretch(proj, move)
		end
		if done then stopProjectile(i, proj) end
	end
end)

-- SCOPES (ReplicatedStorage.GlacierModules.WeaponScope; Player/Scope): the client says
-- when it goes in and out. A shot is rolled with the scope's spread only
-- once the server has seen it in, on that weapon, for most of its zoom
-- time -- so a shot fired the instant the button goes down is a hip shot.
local WeaponScope = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("WeaponScope"))
local ScopeRemote = ensureRemote("ScopeSignal")
local scopes = {}   -- [player] = { level, since (game time), weapon }

-- OUT is kept a moment (endedAt): a bolt action leaves the scope as it
-- fires, and the client's "out" arrives BEFORE the shot it fired scoped.
ScopeRemote.OnServerEvent:Connect(function(p, level, weapon)
	level = tonumber(level) or 0
	local cur = scopes[p]
	if level > 0 and type(weapon) == "string" then
		if cur and cur.weapon == weapon and not cur.endedAt then
			cur.level = level
		else
			scopes[p] = { level = level, since = GameClock.Now(), weapon = weapon }
		end
	elseif cur and not cur.endedAt then
		cur.endedAt = GameClock.Now()
	end
end)
Players.PlayerRemoving:Connect(function(p) scopes[p] = nil end)

-- `claimed`: what the shot says (packet.scoped). The client counts a shot as
-- scoped by its own zoom (in, and 80% of the way); the server counted it by
-- time since the scope's word ARRIVED -- a clock the network jitters, so a
-- sniper's shot could be rolled with the hip spread here and the scope's on
-- the screen: a fraction of a degree apart, nothing up close, studs off at
-- range. A claim of the scope is taken when the server saw it go in on this
-- weapon, allowing SCOPE_SLACK of jitter; a claim of none (a wider spread)
-- always is. No claim: the server's own clock, as before.
local SCOPE_SLACK = 0.3
local SCOPE_GRACE = 0.4   -- a shot this soon after the scope went out was fired in it
local function scopedFor(p, s, claimed)
	local sc = WeaponScope.Of(s)
	local st = scopes[p]
	if not (sc and st and st.weapon == s.name) then return false end
	local now = GameClock.Now()
	if claimed == false then return false end
	if st.endedAt then
		-- Gone out: only a shot that says it was scoped, arriving just after.
		if claimed ~= true or now - st.endedAt > SCOPE_GRACE then return false end
	end
	local held = (st.endedAt or now) - st.since
	if claimed == true then return held >= sc.time * 0.8 - SCOPE_SLACK end
	return held >= sc.time * 0.8
end

-- CHARGE-UP weapons (WeaponCharge): the client says when it starts and
-- stops charging; the shot is checked against how long that was here.
ChargeRemote.OnServerEvent:Connect(function(p, weaponName, on)
	local session = sessions[p]
	if not session then return end
	if on == true and type(weaponName) == "string" and WeaponCharge.Is(statsFor(weaponName)) then
		session.charge = { weapon = weaponName, start = GameClock.Now() }
	else
		session.charge = nil
	end
end)

FireWeapon.OnServerEvent:Connect(function(p, packet)
	if type(packet) ~= "table" then return end
	if typeof(packet.origin) ~= "Vector3" then return end

	local yaw, pitch = tonumber(packet.yaw), tonumber(packet.pitch)
	if not (yaw and pitch) then return end
	if pitch < -90 or pitch > 90 then return end
	if yaw ~= yaw or pitch ~= pitch then return end   -- NaN

	local session = sessions[p]
	if not session then return end

	-- The gun in their hands, by its own numbers (heldStats).
	local item, s = heldStats(p, packet.weapon, packet.slot)
	if not s then return end
	if not (s.recoil and s.accuracy) then
		warn(("[WeaponServer] '%s' has no recoil/accuracy block."):format(tostring(packet.weapon)))
		return
	end

	local st = session.recoil
	local serverNow = workspace:GetServerTimeNow()

	-- A rejected shot leaves the client one pattern step and one seed ahead.
	-- Without the correction every remaining bullet in the magazine rolls a
	-- different cone than we do, and tracers stop matching hits.
	local function reject(why)
		if why then hitlog(p, "REFUSED: " .. why) end
		syncRecoil(p, false)
	end

	-- Nor one in the hands of someone told to hold their fire (Modifiers).
	if p:GetAttribute("HoldFire") == true then return reject("holding fire") end

	-- A gun with its muzzle under water does not fire (sv_water_noguns);
	-- the client already refuses, so this is a lying client. Before the ammo
	-- is spent.
	if Water.GunsBlocked() and Water.IsGun(s) and Water.Contains(packet.origin) then
		return reject("the muzzle is under water")
	end

	-- ---- rate limit ----
	-- GAME time (GameClock), as the client's gameTime it fires by: at
	-- host_timescale 2 it fires twice as often in real seconds, and the
	-- limiter and the recoil must agree with it. (Rewinding for lag
	-- compensation, below, stays on the server's real clock.)
	local gameNow = GameClock.Now()
	-- A class's attack speed (worn gear) fires it faster -- as the client does.
	-- The mod menu's Rapid Fire, and a gun it left stuck (RapidFire), the same.
	local interval = 60 / math.max(RapidFire.Rate(p, s, item and item.class,
		(s.fireRate or 600) * Classes.SpeedScale(p, s)), 1)
	if gameNow - session.lastFire < interval * RATE_TOLERANCE then
		return reject(("faster than its fire rate (%.3f s after the last, needs %.3f)")
			:format(gameNow - session.lastFire, interval * RATE_TOLERANCE))
	end

	-- ---- charge ----
	-- As charged as the server timed it (and no more than the client
	-- says), at least the minimum, or no shot. Before the ammo is spent.
	local chargeScale = 1
	if WeaponCharge.Is(s) and RapidFire.SkipsCharge(p) then
		session.charge = nil   -- no charge: every round goes full
	elseif WeaponCharge.Is(s) then
		local c = session.charge
		session.charge = nil
		if not (c and c.weapon == packet.weapon) then return reject("no charge started on the server for it") end
		local time, minimum = WeaponCharge.Config(s)
		local measured = (gameNow - c.start + CHARGE_SLACK) / time
		local claimed = math.clamp(tonumber(packet.charge) or 0, 0, 1)
		local fraction = math.min(claimed, measured, 1)
		if fraction < minimum then
			return reject(("charged %.0f%%, the least is %.0f%%"):format(fraction * 100, minimum * 100))
		end
		chargeScale = WeaponCharge.DamageScale(s, fraction)
	end
	-- The class's damage (worn gear), with the charge's.
	chargeScale *= Classes.DamageScale(p, s)
	session.lastFire = gameNow

	-- A shot ends a shell-by-shell reload where it is (the client stopped
	-- it, and said so first; this is for when it did not).
	if session.shellReload then
		local sr = session.shellReload
		session.shellReload = nil
		session.reloadEnd = nil
		if sr then pushInventory(p) end
	end

	-- ---- ammo ----
	-- Spent on the ITEM where there is one, so the count travels with the
	-- weapon. session.ammo remains for anything with no inventory behind it --
	-- a bot, a test dummy, a player firing mid-spawn.
	-- (`item`: the held one, found above.)
	-- The mod menu's Infinite Ammo, or the weapon's Bottomless Mag (the lab).
	local infinite = p:GetAttribute("InfiniteAmmo") == true or s.bottomless == true
	if item then RapidFire.Fired(p, session.stuck, item.class, s) end
	if infinite then
		-- Nothing spent.
	elseif item then
		if item.usesAmmo then
			if (item.ammo or 0) <= 0 then return reject("the server's magazine for it is empty") end
			item.ammo -= 1
			if item.ammo <= 0 then syncRound(p) end
		end
	else
		local ammo = session.ammo[packet.weapon]
		if ammo == nil then ammo = s.magSize or 0 end
		if ammo <= 0 then return reject("the server's magazine for it is empty") end
		session.ammo[packet.weapon] = ammo - 1
	end

	-- ---- rewind time ----
	local shotTime = math.clamp(tonumber(packet.time) or serverNow,
		serverNow - MAX_REWIND, serverNow)

	-- ---- origin sanity, against the shooter's own rewound position ----
	local ownCF, ownCrouched, ownGrounded = sampleAt(p, shotTime)
	if ownCF then
		local drift = (packet.origin - ownCF.Position).Magnitude
		if drift > MAX_ORIGIN_DRIFT then
			-- Not warning: at high ping this fires legitimately and the log
			-- noise buries real problems. Count it instead if you want.
			return reject(("fired %.1f studs from where the server had you (most %.1f)")
				:format(drift, MAX_ORIGIN_DRIFT))
		end
	end

	-- ---- rebuild the shot direction ourselves ----
	-- Recoil advances only AFTER the rate and ammo gates, so a rejected shot
	-- never consumes a pattern index.
	if packet.shotId ~= st.shotId then
		reject()   -- correct, but still resolve this shot with our own state
	end

	-- ---- the spread's inputs, as the shooter's client had them ----
	-- The client rolls its own spread (the tracer you see) from the same
	-- seed, and the server's must come out the same or a shot you saw land
	-- on a head misses here. Two things drifted apart:
	--
	--   THE RECOIL'S CLOCK. How far the pattern and the accumulated spread
	--   have recovered depends on the time between shots, and the server
	--   measured that by when shots ARRIVED -- jitter on the wire made a
	--   tapped second shot land elsewhere. Now the gap the client fired at,
	--   no longer than the gap they arrived at plus RECOIL_JITTER (more time
	--   is more recovery, so a client can't claim it can't have had).
	--
	--   HOW FAST YOU WERE MOVING. Taken from your position samples, which
	--   arrive after the shot -- stop and fire, and the last samples still
	--   said running, so the server rolled a running spread. Now the speed
	--   the client fired at, no slower than friction could have stopped you
	--   from the last samples (STOP_RATE); faster is only worse for you, so
	--   taken as is. Crouched and on the ground are the client's to say
	--   already (its position samples carry them).
	local recoilNow = gameNow
	local clientGt = tonumber(packet.gt)
	if clientGt and clientGt == clientGt then
		-- (Not after a reset: lastFire is -1e9 then, and the shot fully recovered.)
		if st.clientGt and st.serverGt and st.lastFire and st.lastFire > -1e8 then
			local arrived = math.max(gameNow - st.serverGt, 0)
			local fired = math.clamp(clientGt - st.clientGt, 0, arrived + RECOIL_JITTER)
			recoilNow = st.lastFire + fired
		end
		st.clientGt, st.serverGt = clientGt, gameNow
	end

	local speed = speedAt(p, shotTime)
	local claimedSpeed = tonumber(packet.speed)
	if claimedSpeed and claimedSpeed == claimedSpeed and claimedSpeed >= 0 then
		local h = history[p]
		local latest = h and h[#h]
		local stale = latest and math.max(shotTime - latest.t, 0) or 0
		local floor = math.max(speed - STOP_RATE * (stale + STALE_SLACK), 0)
		speed = math.max(math.min(claimedSpeed, 500), floor)
	end
	local grounded = ownGrounded ~= false
	if type(packet.grounded) == "boolean" then grounded = packet.grounded end
	local crouched = ownCrouched == true
	if type(packet.crouched) == "boolean" then crouched = packet.crouched end

	local cfg   = getCfg()
	local seed  = Recoil.shotSeed(session.salt, st.shotId)
	-- Aimed or scoped (as the client claims, checked against the scope's own
	-- clock here): less of the recoil pattern, as the client fired it.
	local scopedClaim = nil
	if type(packet.scoped) == "boolean" then scopedClaim = packet.scoped end
	local scopedNow = scopedFor(p, s, scopedClaim)
	local punch = Recoil.fire(st, recoilNow, s, cfg, seed, Recoil.aimScale(s, cfg, scopedNow))
	-- The mod menu's No Recoil / No Spread (PlayerMods), as the client.
	if PlayerMods.On(p, "NoRecoil") then punch = Vector2.zero end

	-- (Which way up they are, their angles being their own: as they say, if they may be.)
	local over = packet.over == true
	if not UpsideDown.May(p, over) then over = not over end
	local aimCF = Recoil.aimCFrame(packet.origin, yaw, pitch, punch, over)
	local inacc = Recoil.inaccuracy(st, s, speed, grounded, crouched, WeaponScope.Aimed(s, scopedNow), cfg)
		* WeaponScope.SpreadScale(s, scopedNow)
	if PlayerMods.On(p, "NoSpread") then inacc = 0 end
	local dir   = Recoil.spreadDirection(aimCF, inacc, seed)
	if Config.Values.sv_debug_hitreg then
		local seen = typeof(packet.seen) == "Vector3" and packet.seen.Magnitude > 1e-3 and packet.seen.Unit or nil
		local apart = seen and math.deg(math.acos(math.clamp(seen:Dot(dir), -1, 1))) or nil
		hitlog(p, ("aim: spread %.2f deg here%s, scoped %s here%s, moving %.1f%s"):format(math.deg(inacc),
			tonumber(packet.seenSpread) and (" / %.2f on your screen"):format(math.deg(packet.seenSpread)) or "",
			scopedNow and "yes" or "no",
			type(packet.scoped) == "boolean" and (" / " .. (packet.scoped and "yes" or "no") .. " on your screen") or "",
			speed, apart and (", your screen's shot and the server's %.2f deg apart (%.1f studs per 100)"):format(
				apart, math.tan(math.rad(apart)) * 100) or ""))
	end

	debugRewind(p, shotTime)

	-- Every attack empties a rogue's stealth; a full meter on a rogue weapon
	-- is a stealth strike.
	local strike = spendStealth(p, s)
	if strike then
		chargeScale *= 1.5 + Classes.Bonus(p, "rogue", "stealthStrike")
	end

	-- AN AIR BLAST (a special weapon's `blast`): no round at all -- a cone
	-- of force out of the muzzle (Specials).
	if type(s.blast) == "table" then
		Specials.Blast(p, s, packet.origin, dir, chargeScale)
		ShotFired:Fire(p, packet.origin, packet.origin + dir * 20, packet.weapon)
		return
	end

	-- A ROUND THAT FLIES (sv_ballistics): the server flies it from here.
	-- A shotgun's pellets (BulletPath.PelletDirs) each fly, keyed shotId/n.
	local pelletDirs = BulletPath.PelletDirs(dir, s, seed)
	local many = #pelletDirs > 1
	if BulletPath.Ballistic(s) then
		for i, pdir in ipairs(pelletDirs) do
			launchFlight({
				owner = p, stats = s, weapon = packet.weapon,
				origin = packet.origin, dir = pdir, seed = BulletPath.PelletSeed(seed, i, #pelletDirs),
				t0 = shotTime,
				view = math.clamp(tonumber(packet.view) or shotTime, serverNow - MAX_REWIND, serverNow),
				damage = (s.damage or 25) * chargeScale, attacker = p,
				shotId = many and (tostring(packet.shotId) .. "/" .. i) or packet.shotId,
				pellet = many and i or nil,
			})
		end
		ShotFired:Fire(p, packet.origin, packet.origin + dir * 50, packet.weapon)
		return
	end

	-- THROWN OR FIRED THINGS THAT FLY: the server flies it from here.
	if type(s.projectile) == "table" then
		launchProjectile(p, bodyOf(p), s, packet.origin, dir, {
			damage = (s.damage or 25) * chargeScale,
			pierce = strike and 99 or nil,
			shotId = packet.shotId,
			strike = strike,
		})
		ShotFired:Fire(p, packet.origin, packet.origin + dir * 20, packet.weapon)
		return
	end

	local range = s.range or 500

	-- ---- world geometry (static, no rewind needed) ----
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local exclude = filterOf(workspace:FindFirstChild("BulletFX"), workspace:FindFirstChild("NPCs"))
	for _, other in ipairs(Players:GetPlayers()) do
		local b = bodyOf(other)
		if b then table.insert(exclude, b) end
	end
	params.FilterDescendantsInstances = exclude

	-- NPCs are rewound to the moment the shooter SAW them (packet.view: the
	-- time their client was drawing NPCs at, a beat and a ping behind the
	-- shot), not the moment they fired -- a running NPC is a couple of studs
	-- on by then.
	local viewTime = math.clamp(tonumber(packet.view) or shotTime, serverNow - MAX_REWIND, serverNow)

	-- THE PATH (ReplicatedStorage.GlacierModules.BulletPath): through what it can pierce,
	-- off what it glances from, rolled from this shot's seed -- the same path
	-- the shooter's client drew. Each stretch is tested against the rewound
	-- players and NPCs on it; every body it meets is hit, as long as it has
	-- the power to go through the ones before (collateral).
	-- A shotgun's pellets: each traced and resolved as a shot of its own;
	-- one hitmarker for them all, and every path in one packet.
	local marked, headshot, killedAny = false, false, false
	local dealtAll = 0   -- what the shot did, every pellet and body (the hit marker's size)
	local chained = false
	local hitPos, hitNormal, material, firstPath
	local extra = many and {} or nil
	for i, pdir in ipairs(pelletDirs) do
		local segments = BulletPath.Trace(packet.origin, pdir, range, s, params, BulletPath.PelletSeed(seed, i, #pelletDirs))
		local _, hits = resolvePath(segments, {
			shooter = p,
			ownBody = bodyOf(p),
			time = shotTime,
			npcTime = viewTime,
			stats = s,
			damage = (s.damage or 25) * chargeScale,
			attacker = p,
			-- The boxes stand at rest: the hit the shooter saw on an NPC, if it
			-- checks out -- on the first stretch, the one the client aimed down.
			claim = function(from, d, limit) return claimedNpcHit(packet, from, d, viewTime, limit) end,
			log = Config.Values.sv_debug_hitreg and function(text) hitlog(p, text) end or nil,
		})
		if Config.Values.sv_debug_hitreg then
			hitlog(p, ("%s%s, range %d: %s"):format(tostring(packet.weapon), many and (" pellet " .. i) or "",
				range, describePath(segments)))
			if i == 1 and typeof(packet.npc) == "Instance" then
				local counted = false
				for _, hit in ipairs(hits) do if hit.model == packet.npc then counted = true end end
				hitlog(p, ("your screen hit %s (%s)%s"):format(packet.npc.Name, tostring(packet.npcPart),
					counted and "" or " -- NOT found by the server"))
			end
		end

		-- ---- resolve ----
		for _, hit in ipairs(hits) do
			local dealt, killed, group = Health.Damage(hit.model, (s.damage or 25) * hit.mult * chargeScale, {
				hitPart  = hit.part,
				attacker = p,
				stats    = s,
				distance = hit.distance,
				-- Which way it was going and where it struck: a body that dies of
				-- it falls the way the round pushed it (the client's ragdoll).
				direction = hit.dir,
				at       = hit.pos,
			})
			hitlog(p, ("hit %s (%s) at %.0f studs: %.1f damage%s"):format(require(ReplicatedStorage:WaitForChild("Glacier")).NameOf(hit.model), tostring(group or hit.part),
				hit.distance or 0, dealt or 0, killed and ", killed" or ""))
			if dealt > 0 then
				-- Chain lightning (a special weapon's `chain`): on from the
				-- first body this shot hurt, which a `shock` stuns and burns.
				if (s.chain or s.shock) and not chained then
					chained = true
					Specials.Chain(p, s, hit.model, hit.pos, (s.damage or 25) * hit.mult * chargeScale, packet.origin)
				end
				marked = true
				dealtAll += dealt
				if group == "head" and not headshot then headshotSound(hit.pos, p) end
				headshot = headshot or group == "head"
				killedAny = killedAny or killed == true
			end
		end

		local endPos, endNormal, endMaterial = pathEnd(segments, packet.origin, pdir, range)
		showImpact(endPos)
		if i == 1 then
			hitPos, hitNormal, material, firstPath = endPos, endNormal, endMaterial, fxPath(segments)
		else
			table.insert(extra, { path = fxPath(segments) })
		end
	end
	if marked then
		BulletFX:FireClient(p, {
			hitmarker = true,
			headshot  = headshot,
			killed    = killedAny,
			damage    = dealtAll,
		})
	end

	BulletFX:FireAllClients({
		shooter   = p,
		hitPos    = hitPos,
		hitNormal = hitNormal,
		material  = material,
		weapon    = packet.weapon,
		path      = firstPath,
		pellets   = extra,
	})

	-- Heard by anything listening for gunfire (NPCs turn towards it).
	ShotFired:Fire(p, packet.origin, hitPos, packet.weapon)
end)

--=====================================================================
-- RELOAD
--=====================================================================

-- THE GUN BEING RELOADED: the item in `slot` (`id`: that very one), the
-- inventory, and whether it is still in their hands. It only looks: heldItem
-- takes a slot named by the client for the one they hold and moves them to
-- it, which is right for a shot and was wrong for a timer going off after a
-- swap -- it put them back on the gun they had left, and filled it.
local function reloadItem(p, weaponName, slot, id)
	local Lifecycle = Registry.Lifecycle
	local inv = Lifecycle and Lifecycle.GetInventory and Lifecycle.GetInventory(p)
	if not inv then return nil, nil, false end
	local index = Inventory.SlotIndex(slot) or inv.activeSlot
	local item = index and Inventory.Get(inv, index)
	if not item or (weaponName and not namesItem(weaponName, item.class)) or (id ~= nil and item.id ~= id) then
		return nil, inv, false
	end
	return item, inv, inv.activeSlot == index
end

-- ONE ROUND AT A TIME (Reload.IsShell): a round every shellTime, as the
-- client loads them, until full, out of rounds, swapped away from, or
-- stopped -- by a shot, or by the client saying it stopped (with how many
-- it put in: up to one more than here is taken, for the wire's lag).
local function loadOne(p, weaponName, slot)
	local item, inv = reloadItem(p, weaponName, slot)
	if not (item and item.usesAmmo and inv) then return false end
	-- The mod menu's Unlimited Reserve: loaded without using any up.
	local take = p:GetAttribute("InfiniteReserve") == true and 1 or Inventory.TakeReserve(inv, item, 1)
	if take <= 0 then return false end
	item.ammo = (item.ammo or 0) + take
	syncRound(p)
	return true
end

local function endShell(p, session, sr)
	if session.shellReload ~= sr then return end
	session.shellReload = nil
	session.reloadEnd = nil
	pushInventory(p)
	Recoil.reset(session.recoil, GameClock.Now())
	syncRecoil(p, false)
end

local function startShell(p, session, s, weaponName, slot, cap, id)
	local sr = { weapon = weaponName, slot = slot, loaded = 0, cap = cap, id = id }
	session.shellReload = sr
	local start, each = Reload.ShellTimes(s, p)
	task.spawn(function()
		GameClock.Wait(start)
		while session.shellReload == sr do
			local item, _, inHand = reloadItem(p, weaponName, slot, sr.id)
			if not (item and inHand) then break end   -- put away, or another gun there now
			if (item.ammo or 0) >= sr.cap or not loadOne(p, weaponName, slot) then break end
			sr.loaded += 1
			GameClock.Wait(each)   -- (the last one's time too, as the client has it)
		end
		endShell(p, session, sr)
	end)
end

ReloadWeapon.OnServerEvent:Connect(function(p, weaponName, slot, action, loaded)
	local session = sessions[p]
	if not session then return end

	-- SWAPPED AWAY mid-reload: it never finishes. Nothing goes in, and the
	-- timer below finds its reload gone. (Before anything looks at the slot it
	-- names: that is the one they have left.)
	if action == "cancel" then
		session.reloadToken = nil
		session.reloadEnd = 0
		local sr = session.shellReload
		if sr then endShell(p, session, sr) end
		return
	end

	-- The held gun's own numbers: an extended mag fills to its own size, a
	-- fast mag on its own time.
	local _, s = heldStats(p, weaponName, slot)
	if not s then return end

	-- A shell-by-shell reload the client stopped (a shot): what it put in.
	if action == "stop" then
		local sr = session.shellReload
		if sr and sr.weapon == weaponName then
			local claimed = math.floor(tonumber(loaded) or 0)
			local extra = math.clamp(claimed - sr.loaded, 0, 1)
			for _ = 1, extra do
				local item = reloadItem(p, weaponName, slot)
				if not (item and (item.ammo or 0) < sr.cap and loadOne(p, weaponName, slot)) then break end
				sr.loaded += 1
			end
			endShell(p, session, sr)
		end
		return
	end

	-- Ignore repeat requests inside the reload window so a client can't refill
	-- by spamming R.
	local now = GameClock.Now()
	if session.shellReload or now < (session.reloadEnd or -1e9) then return end

	local item = reloadItem(p, weaponName, slot)
	local ammo = item and item.ammo or (session.ammo[weaponName] or 0)
	-- Up to what it holds after this reload: one more with a round
	-- chambered (Reload.Cap); from empty, its own time (Reload.Time).
	local cap = Reload.Cap(s, ammo)
	if Reload.IsShell(s) then
		startShell(p, session, s, weaponName, slot, cap, item and item.id)
		return
	end
	local time = Reload.Time(s, ammo, p)
	session.reloadEnd = now + time
	local token, id = {}, item and item.id
	session.reloadToken = token

	GameClock.Delay(time, function()
		local live = sessions[p]
		if not live then return end
		-- Cancelled (a swap), or a newer reload since.
		if live.reloadToken ~= token then return end
		live.reloadToken = nil

		-- Moved out of the reserve rather than conjured, matching what the
		-- client does in finishReload -- otherwise a reload here would refill
		-- the magazine while the client's reserve went down, and the two would
		-- disagree the moment the weapon was dropped.
		-- Only into the gun it was begun with, and only if it is in their
		-- hands: put away without a word, dropped, or another in its place, and
		-- nothing goes in.
		local held, inv, inHand = reloadItem(p, weaponName, slot, id)
		if inv and id ~= nil and not (held and inHand) then return end
		if held and held.usesAmmo then
			-- Inventory.TakeReserve: the player's pool of the gun's ammo class
			-- first (AmmoTypes), then the gun's own -- the same rule the
			-- client predicts with.
			local need = math.max(0, cap - (held.ammo or 0))
			local take = (p:GetAttribute("InfiniteReserve") == true and need)
				or (inv and Inventory.TakeReserve(inv, held, need)) or 0
			held.ammo = (held.ammo or 0) + take
			pushInventory(p)
			syncRound(p)
		else
			live.ammo[weaponName] = cap
		end

		-- Fresh mag, fresh spray. Push the reset so the client re-enters the
		-- pattern at the same index we do.
		Recoil.reset(live.recoil, GameClock.Now())
		syncRecoil(p, false)
	end)
end)

--=====================================================================
-- REGISTRY API
--=====================================================================

local WeaponServer = {}

-- (shooter, origin, hitPos, weaponName) for every accepted player shot --
-- what an NPC hears.
WeaponServer.Shot = ShotFired.Event

-- A PLAYER'S HIT BOXES, WHERE THE SERVER LAST KNEW THEM: { name, cf, size }
-- per R6 part, posed as their client last reported. For anything on the
-- server's own clock that needs to aim at a player -- an NPC.
function WeaponServer.BoxesNow(p)
	local cf, _, _, pose, was = sampleAt(p, workspace:GetServerTimeNow())
	if not cf then return {} end
	return boxesFor(p, cf, pose, was)
end

-- HOW A PLAYER IS MOVING, as the server last heard: position, horizontal
-- speed (averaged over the last quarter second, so one late packet is not a
-- sprint), crouched, grounded. What an NPC hears footsteps by. Nil with no
-- history yet.
function WeaponServer.MotionNow(p)
	local h = history[p]
	if not h or #h == 0 then return nil end
	local last = h[#h]
	local speed = 0
	for i = #h - 1, 1, -1 do
		local span = last.t - h[i].t
		if span >= 0.25 or i == 1 then
			if span > 0 then
				local d = last.cf.Position - h[i].cf.Position
				speed = Vector3.new(d.X, 0, d.Z).Magnitude / span
			end
			break
		end
	end
	-- Gone quiet: no packets lately means not moving.
	if workspace:GetServerTimeNow() - last.t > 0.5 then speed = 0 end
	return last.cf.Position, speed, last.crouched == true, last.grounded ~= false
end

-- A PLAYER'S COLLISION BOX as they last said it stood: its middle and how tall
-- it is. false: they are in nobody's way (noclip, a vehicle); nil: not heard.
function WeaponServer.BoxNow(p)
	local h = history[p]
	local last = h and h[#h]
	if not last then return nil end
	if not last.box then return false end
	return last.cf.Position + last.box, last.tall
end

-- HOW FAST A PLAYER WAS GOING, as a vector, over the last tenth of a second
-- of what their client said: what their ragdoll carries on with if they die
-- now. Zero with no recent history.
function WeaponServer.VelocityNow(p)
	local h = history[p]
	if not h or #h < 2 then return Vector3.zero end
	local last = h[#h]
	if workspace:GetServerTimeNow() - last.t > 0.5 then return Vector3.zero end
	for i = #h - 1, 1, -1 do
		local span = last.t - h[i].t
		if span >= 0.1 or i == 1 then
			if span <= 0 then return Vector3.zero end
			return (last.cf.Position - h[i].cf.Position) / span
		end
	end
	return Vector3.zero
end

-- A SHOT FROM SOMETHING THAT IS NOT A PLAYER: an NPC's rifle, a turret.
-- `shooter` is its Model (never hit by its own shot, and the attacker the
-- damage is credited to). Resolved like a player's shot -- the world, any
-- Humanoid model, and every player's hit boxes where they are now (no
-- rewind: the shooter lives on the server's clock) -- with the weapon's own
-- damage, falloff and armour rules, and drawn for everyone.
--
-- opts: damage (instead of the weapon's), damageScale, range, stats (for a
-- weapon the registry does not know), through (a function(npcModel) -> true
-- for an NPC the round passes through: the shooter's own side), noPlayers
-- (true: it passes through every player -- a turret on the players' side).
-- Returns hitModel, hitPos, hitPart.
function WeaponServer.ShootFrom(shooter, weaponName, origin, dir, opts)
	opts = opts or {}
	local s = statsFor(weaponName) or opts.stats or {}
	if typeof(origin) ~= "Vector3" or typeof(dir) ~= "Vector3" or dir.Magnitude < 1e-6 then
		return nil
	end
	dir = dir.Unit
	if type(s.projectile) == "table" then
		launchProjectile(shooter, shooter, s, origin, dir, {
			damage = (opts.damage or s.damage or 20) * (opts.damageScale or 1),
		})
		return nil
	end
	-- A shotgun's pellets, as a player's (BulletPath.PelletDirs).
	local seed = math.random(1, 2 ^ 30)
	local dirs = BulletPath.PelletDirs(dir, s, seed)
	if BulletPath.Ballistic(s) then
		local now = workspace:GetServerTimeNow()
		for i, pdir in ipairs(dirs) do
			launchFlight({
				-- (By the name it was asked for by, as the body's state goes out:
				-- its display name made the client take it for another gun, and
				-- load its animations over again at every shot.)
				ownerModel = shooter, stats = s, weapon = weaponName or s.name,
				origin = origin, dir = pdir, seed = BulletPath.PelletSeed(seed, i, #dirs),
				t0 = now, view = now,
				damage = (opts.damage or s.damage or 20) * (opts.damageScale or 1),
				attacker = shooter, through = opts.through, noPlayers = opts.noPlayers == true,
				pellet = #dirs > 1 and i or nil,
			})
		end
		return nil
	end
	local range = opts.range or s.range or 500

	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local exclude = filterOf(workspace:FindFirstChild("BulletFX"), workspace:FindFirstChild("NPCs"))
	if shooter then table.insert(exclude, shooter) end
	for _, other in ipairs(Players:GetPlayers()) do
		local b = bodyOf(other)
		if b then table.insert(exclude, b) end
	end
	params.FilterDescendantsInstances = exclude

	-- Through and off things as a player's shots go (BulletPath); nobody
	-- predicts an NPC's, so its ricochets roll from any seed.
	local now = workspace:GetServerTimeNow()
	local base = (opts.damage or s.damage or 20) * (opts.damageScale or 1)
	local hit, hitPos, hitNormal, material, firstPath
	local extra = #dirs > 1 and {} or nil
	for i, pdir in ipairs(dirs) do
		local segments = BulletPath.Trace(origin, pdir, range, s, params, BulletPath.PelletSeed(seed, i, #dirs))
		local first, hits = resolvePath(segments, {
			shooterModel = shooter,
			time = now,
			npcTime = now,
			through = opts.through,
			noPlayers = opts.noPlayers == true,
			stats = s,
			damage = base,
			attacker = shooter,
		})
		hit = hit or first

		for _, each in ipairs(hits) do
			Health.Damage(each.model, base * each.mult, {
				hitPart = each.part,
				attacker = shooter,
				stats = s,
				distance = each.distance,
				direction = each.dir,
				at = each.pos,
			})
		end

		local endPos, endNormal, endMaterial = pathEnd(segments, origin, pdir, range)
		if i == 1 then
			hitPos, hitNormal, material, firstPath = endPos, endNormal, endMaterial, fxPath(segments)
		else
			table.insert(extra, { path = fxPath(segments) })
		end
	end

	-- `npc` rather than `shooter`: the client's shooter is a Player, and
	-- this one is a model. It draws the tracer from the model's gun.
	BulletFX:FireAllClients({
		npc       = shooter,
		origin    = origin,
		hitPos    = hitPos,
		hitNormal = hitNormal,
		material  = material,
		weapon    = weaponName,
		path      = firstPath,
		pellets   = extra,
	})

	return hit and hit.model or nil, hitPos, hit and hit.part or nil
end

-- Called by PlayerLifecycleServer on unload. A stale history buffer means a
-- rewound shot can still hit where an unloaded player used to be.
function WeaponServer.ClearHistory(p)
	if history[p] then table.clear(history[p]) end
	local session = sessions[p]
	if session then
		Recoil.reset(session.recoil, GameClock.Now())
		session.ammo = {}
	end
end

function WeaponServer.ResetRecoil(p)
	local session = sessions[p]
	if not session then return end
	Recoil.reset(session.recoil, GameClock.Now())
	syncRecoil(p, false)
end

-- Every rocket and bolt in the air gone, without going off.
function WeaponServer.ClearProjectiles()
	for _, proj in ipairs(flying) do ProjectileFX:FireAllClients({ id = proj.id, stop = proj.pos }) end
	table.clear(flying)
end

-- The gun in their hands showing its round or not (equips, from init).
WeaponServer.SyncRound = syncRound

Registry.WeaponServer = WeaponServer

Config.Command("sv_recoil_status", {
	args = { "player" },
	flag = Config.FCVAR.CHEAT,
	help = "print a player's server-side recoil state",
	run = function(ctx, target)
		local session = sessions[target]
		if not session then return false end
		local st = session.recoil
		print(("[%s] shotId=%d index=%.2f (anchor %.2f) punch=(%.2f, %.2f)")
			:format(target.Name, st.shotId, st.index, st.indexAtFire, st.punch.X, st.punch.Y))
		return true
	end,
})