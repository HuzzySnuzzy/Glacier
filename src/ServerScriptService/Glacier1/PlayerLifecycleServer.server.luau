-- Script: PlayerLifecycleServer
-- Parent: Glacier1 (so script.Parent.Health resolves)
--
-- Sole owner of RawBody creation and destruction. The client never destroys
-- its own body: it asks, the server does it, and replication removes the
-- instance everywhere. A client-side :Destroy() only unloads that one client's
-- copy, leaving the server convinced the body still exists -- which is what
-- made loadhere fail after unload.
--
-- TWO WAYS IN, deliberately separate:
--   Spawn(plr, cframe)   caller already knows where. No spawn-system lookup.
--   Respawn(plr, team)   asks SpawnPointServer where, then calls Spawn.
-- Keeping them apart means a gamemode that computed its own position never
-- pays for a tag scan, and a console user never has to know a coordinate.

local Players           = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Content = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("Content"))   -- GlacierAssets / GlacierContent
local GameClock = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("GameClock"))

local Config = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("Config"))
-- Safe from here: Glacier requires nothing at load, and it reaches this module
-- back through Registry rather than through a require -- so there is no cycle
-- even though this script is what Glacier's lifecycle verbs resolve to.
local Glacier = require(ReplicatedStorage:WaitForChild("Glacier"))
local Health = require(script.Parent:WaitForChild("Health"))
local UpsideDown = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("UpsideDown"))
local Registry = require(script.Parent:WaitForChild("Registry"))
local Skins = require(script.Parent:WaitForChild("Skins"))   -- the R15 body over it (avi_r15)
local WornMarks = require(script.Parent:WaitForChild("WornMarks"))   -- a tail they wear, ears, a sword in the hand, for screens to see to
local SpawnEffects = require(script.Parent:WaitForChild("SpawnEffects"))   -- avi_spawneffects
local Inventory = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("Inventory"))

-- Cheat commands. Same list as the console gate in Glacier1 -- worth hoisting
-- into a shared module once there's a second copy of it.
local ADMIN_USER_IDS = {
	[32358526] = true,
}

--=====================================================================
-- REMOTES
--=====================================================================

-- Find-or-create, because Glacier1 also touches ConsoleLog and script start
-- order between the two isn't guaranteed. Two instances named "ConsoleLog"
-- would mean the client listens to one and the server fires the other.
local ensureRemote = Glacier.EnsureRemote

local ConsoleLog    = ensureRemote("ConsoleLog")
local CreateBody    = ensureRemote("CreateBody")
local CreatePuppet  = ensureRemote("CreatePuppet")
local Lifecycle     = ensureRemote("PlayerLifecycle")
local InventorySync = ensureRemote("InventorySync")
-- (puppet, info): a body has died -- a player's, a dummy's, or (from
-- NPCServer) an NPC's. Every client lays it down as a ragdoll from the pose
-- it was drawing, carried on at info.vel and pushed by what killed it
-- (info.dir, at, part, damage, blast: Health.RagdollInfo) -- Player/Ragdoll.
-- With avi_ragdolls off, its Death animation instead.
local BodyDied      = ensureRemote("BodyDied")

--=====================================================================
-- CONFIG
--=====================================================================

local config = {
	useplravi = true,
}

local HIDE_BODY_AFTER = 5   -- seconds before the collision hull goes invisible

-- Remembered so a loadhere respawn keeps whatever model you last asked for.
local lastPreferredModel = {}   -- [Player] = string | nil

-- [Instance] = Player. Built at creation time rather than reverse-engineered
-- from the instance name -- Studio hands out negative UserIds, so "-2RawBody"
-- silently failed a "^(%d+)RawBody$" match and every death dropped on the floor.
local bodyOwner = setmetatable({}, { __mode = "k" })

-- Was an unconditional FireAllClients on every body hide and every puppet
-- creation. One respawn command spamming a full server made the console
-- unreadable, so it's behind a cvar now.
local function announce(message)
	if not Config.Values.sv_lifecycleDebug then return end
	ConsoleLog:FireAllClients(message, false)
end

--=====================================================================
-- INVENTORY  (server-authoritative)
--=====================================================================
-- The server owns what every player carries. The client keeps a mirror in
-- State for prediction -- ammo decrements land there instantly so the HUD
-- doesn't lag the trigger -- but the mirror is REPLACED wholesale from here,
-- never merged. Deltas are where duplication bugs live.

-- Empty hands. "Non" is a loadout's word for an empty slot (Inventory.
-- IsEmptyName); a mode that wants a starting kit passes its own.
local DEFAULT_LOADOUT = {
	primary   = "Non",
	secondary = "Non",
	melee     = "Non",
}

-- Inventory operates on a plain table and touches no Instances, so the same
-- module the client uses runs unmodified here.
local inventories = {}   -- [Player] = { slots = {}, activeSlot = n }

local function inventoryFor(plr)
	local inv = inventories[plr]
	if not inv then
		inv = { slots = {}, activeSlot = Inventory.SLOT_PRIMARY }
		inventories[plr] = inv
	end
	return inv
end

local function pushInventory(plr)
	local inv = inventories[plr]
	if not inv then return end
	InventorySync:FireClient(plr, {
		slots      = Inventory.SerializeAll(inv),
		activeSlot = inv.activeSlot,
		-- Whether we put them on it, or are only saying what they last told
		-- us -- and which of their reports that was: they may have switched
		-- since (Player/Weapons.ServerSlot).
		moved      = inv.activeSlot ~= inv.told,
		heard      = inv.heard or 0,
		-- What they carry of each ammo class (AmmoTypes), for guns that
		-- reload from a pool rather than their own reserve.
		ammoPool   = Inventory.SerializePool(inv),
	})
	inv.told = inv.activeSlot
end

local function clearInventory(plr)
	inventories[plr] = nil
	-- Empty push, so a client that just died or unloaded doesn't sit holding
	-- a rifle it no longer owns.
	InventorySync:FireClient(plr, { slots = {}, activeSlot = Inventory.SLOT_PRIMARY, ammoPool = {} })
end

--=====================================================================
-- DEATH
--=====================================================================

-- Fires with the Player (not the model) so the gamemode doesn't have to
-- reverse-engineer ownership from the instance name.
local PlayerKilled  = ensureRemote("OnPlayerKilled",  "BindableEvent")
local PlayerSpawned = ensureRemote("OnPlayerSpawned", "BindableEvent")

local function playerFromModel(model)
	if not model then return nil end

	local direct = bodyOwner[model]
	if direct then return direct end

	-- Fallback for anything not registered (bots, dummies, hot-reload).
	-- Note the -? : Studio UserIds are negative.
	local rawBody = model.Parent
	if not rawBody then return nil end
	local id = tonumber(string.match(rawBody.Name, "^(%-?%d+)RawBody$"))
	return id and Players:GetPlayerByUserId(id) or nil
end

-- THE DEATH SOUND, for anyone: SoundKeys "death", where they fell. An NPC
-- kind's own `sounds.death` instead, if it has one (false: silent).
local function deathSound(model)
	local key = "death"
	local kind = model:GetAttribute("NPC")
	local npcs = Registry.NPC
	if kind and npcs and npcs.Defined then
		local def = npcs.Defined(kind)
		local own = def and type(def.sounds) == "table" and def.sounds.death
		if own ~= nil then key = own end
	end
	if type(key) ~= "string" then return end
	local ok, pivot = pcall(model.GetPivot, model)
	if ok then Glacier.SoundKeyAt(key, pivot.Position) end
end

-- A PLAYER DOWN in a last stand (Health.WentDown: a game mode's LastStand):
-- their own movement lies them down (Physics reads Downed on the player);
-- Glacier.GetUp or a respawn clears it.
-- Only while the body is still down: a game mode's own WentDown handler may
-- have run first and got them straight up again (Zombies' Second Wind), and
-- laying them down after that left them stuck on the floor, passed over by
-- every zombie.
Health.WentDown.Event:Connect(function(model)
	local plr = playerFromModel(model)
	if plr and model:GetAttribute("Downed") == true and model:GetAttribute("Dead") ~= true then
		plr:SetAttribute("Downed", true)
	end
end)

Health.Killed.Event:Connect(function(model, attacker, group)
	pcall(deathSound, model)
	local victim = playerFromModel(model)
	local isBot = false
	-- No auto-revive. A round-based mode wants death to stick; deathmatch
	-- opts back in via mp_respawn. Reviving unconditionally here meant
	-- livingCount() could never reach zero and rounds never ended.
	if victim then
		-- Its velocity first: the history is the player's, and clearing their
		-- inventory or telling them they died does not touch it.
		local ws = Registry.WeaponServer
		local vel = (ws and ws.VelocityNow) and ws.VelocityNow(victim) or Vector3.zero
		-- What was in their hands falls where they did (WeaponDropServer,
		-- sv_dropOnDeath) -- before the inventory is emptied, or there is
		-- nothing left to drop.
		local drops = Registry.Drops
		if drops and drops.OnDeath then
			local ok, err = pcall(drops.OnDeath, victim)
			if not ok then warn("[Lifecycle] death drop: " .. tostring(err)) end
		end
		clearInventory(victim)
		Lifecycle:FireClient(victim, "DIED")
		BodyDied:FireAllClients(model, Health.RagdollInfo(model, vel))
		PlayerKilled:Fire(victim, attacker, group, isBot)
	else
		isBot = true
		-- A dummy or any other bot falls too. An NPC's own server sends its
		-- (with how it was moving and what it held): NPCServer.
		if not model:GetAttribute("NPC") then
			BodyDied:FireAllClients(model, Health.RagdollInfo(model, Vector3.zero))
		end
		PlayerKilled:Fire(model, attacker, group, isBot)
	end

	-- AUTORESPAWN (mp_autorespawn, or the older mp_respawn) for a PLAYER is a
	-- real respawn: a new body at a spawn point, with the kit, the client
	-- adopting it. Reviving the corpse where it lay -- which is all mp_respawn
	-- used to do for anyone -- left the player's camera spectating, their
	-- hands empty and their body wherever it fell. Bots are still revived in
	-- place: they have no client and no spawn to go to.
	if victim then
		local auto = Config.Values.mp_autorespawn == true
		if auto or Config.Values.mp_respawn then
			local delay = auto and Config.Values.mp_autorespawn_delay or Config.Values.mp_respawnwavetime
			GameClock.Delay(math.max(tonumber(delay) or 3, 0), function()
				if not victim.Parent then return end
				-- Already back (the gamemode respawned them, or they pressed
				-- Join): nothing to do, and respawning would replace that body.
				if Glacier.IsAlive(victim) then return end
				if not (Config.Values.mp_autorespawn or Config.Values.mp_respawn) then return end
				-- Through the facade: Lifecycle_API is declared further down.
				local ok, why = Glacier.Respawn(victim)
				if not ok then
					announce(("autorespawn %s: %s"):format(victim.Name, tostring(why)))
					-- Never leave them stuck: the join screen, so Join Game
					-- can try again the way the gamemode deploys them.
					local showJoin = (ReplicatedStorage:FindFirstChild("GlacierRemotes") or ReplicatedStorage):FindFirstChild("ShowJoinUI")
					if showJoin then showJoin:FireClient(victim, true) end
				end
			end)
		end
	elseif Config.Values.mp_respawn and not model:GetAttribute("NPC") then
		-- (An NPC stays dead: NPCServer buries it.)
		GameClock.Delay(Config.Values.mp_respawnwavetime, function()
			if model.Parent then Health.Revive(model) end
		end)
	end
end)

--=====================================================================
-- GOING LIMP (the `ragdoll` command, for fun)
--=====================================================================
-- (on, velocity) from a player whose client has made its body a ragdoll,
-- or got it back up; passed to everyone (puppet, on, velocity) so they lay
-- theirs down too. Only for the living, avi_ragdoll_command on, twice a
-- second at most. The body's own client keeps moving it where it lies.
local RagdollLimp = ensureRemote("RagdollLimp")

-- RAGDOLLS COLLIDE WITH THE WORLD AND NOTHING ELSE: not players, NPCs,
-- dropped weapons or vehicles, nor each other (Player/Ragdoll). Two groups:
-- the dead (GlacierRagdoll) also fall through a window's unseen barrier
-- (GlacierWindow: a part put in that group stops everything else), so none
-- hangs in the gap; the living gone limp (GlacierRagdollLimp) are stopped by
-- it. Registered here, on the server, so every client has them.
do
	local PhysicsService = game:GetService("PhysicsService")
	local others = { "GlacierDrops", "GlacierBodies", "GlacierVehicles" }
	for _, g in ipairs(others) do pcall(PhysicsService.RegisterCollisionGroup, PhysicsService, g) end
	local dead, limp, window = "GlacierRagdoll", "GlacierRagdollLimp", "GlacierWindow"
	pcall(PhysicsService.RegisterCollisionGroup, PhysicsService, window)
	for _, g in ipairs({ dead, limp }) do
		pcall(PhysicsService.RegisterCollisionGroup, PhysicsService, g)
		for _, o in ipairs(others) do
			pcall(PhysicsService.CollisionGroupSetCollidable, PhysicsService, g, o, false)
		end
	end
	pcall(PhysicsService.CollisionGroupSetCollidable, PhysicsService, dead, dead, false)
	pcall(PhysicsService.CollisionGroupSetCollidable, PhysicsService, limp, limp, false)
	pcall(PhysicsService.CollisionGroupSetCollidable, PhysicsService, dead, limp, false)
	pcall(PhysicsService.CollisionGroupSetCollidable, PhysicsService, dead, window, false)
end
local limpAt = {}
RagdollLimp.OnServerEvent:Connect(function(plr, on, vel)
	local puppet = Glacier.PuppetOf(plr)
	if not puppet then return end
	if on == true then
		if Config.Values.avi_ragdoll_command == false or not Glacier.IsAlive(plr) then return end
		local t = os.clock()
		if limpAt[plr] and t - limpAt[plr] < 0.5 then return end
		limpAt[plr] = t
		if typeof(vel) ~= "Vector3" or vel ~= vel then vel = Vector3.zero end
		if vel.Magnitude > 200 then vel = vel.Unit * 200 end
		puppet:SetAttribute("Limp", true)
		RagdollLimp:FireAllClients(puppet, true, vel)
	elseif on == false then
		if puppet:GetAttribute("Limp") then
			puppet:SetAttribute("Limp", nil)
			RagdollLimp:FireAllClients(puppet, false)
		end
	end
end)
Players.PlayerRemoving:Connect(function(plr) limpAt[plr] = nil end)

--=====================================================================
-- BUILD
--=====================================================================

local function findRawBody(plr)
	return workspace:FindFirstChild(plr.UserId .. "RawBody")
end

-- THE HULL every player is moved around in: ReplicatedStorage.Body if the
-- place has one, otherwise a plain part of the size State.baseSize gives it on
-- the client. It used to wait ten seconds for a Body a Rojo build never has,
-- and then fail -- every spawn, in every fresh build.
local function bodyTemplate()
	local authored = Content.Find("Body")
	if authored then return authored end

	local body = Instance.new("Part")
	body.Name = "Body"
	body.Size = Vector3.new(2, 5, 2)
	body.Anchored = true
	body.CanCollide = false
	body.CanTouch = false
	body.Material = Enum.Material.SmoothPlastic
	body.TopSurface = Enum.SurfaceType.Smooth
	body.BottomSurface = Enum.SurfaceType.Smooth
	Content.PutAsset(body)
	print("[Lifecycle] no Body in the place -- made a default hull")
	return body
end

local lives = 0   -- each body's number (GlacierModules/BodyWatch)

local function createBody(plr, cframe)
	local body = bodyTemplate():Clone()
	body.Name = plr.UserId .. "RawBody"
	lives += 1
	body:SetAttribute("Life", lives)
	body.Anchored = true
	body.CanCollide = false   -- (a Body of the place's own may not say so)

	-- Dropped weapons are told not to collide with this group. The body is
	-- anchored and moved by CFrame, so without that a rifle lying on the floor
	-- gets punted across the room by anyone who walks through it. Registered
	-- here as well as in WeaponDropServer because either script may run first,
	-- and pcall'd because registering an existing group throws.
	pcall(function()
		local PhysicsService = game:GetService("PhysicsService")
		pcall(PhysicsService.RegisterCollisionGroup, PhysicsService, "GlacierBodies")
		body.CollisionGroup = "GlacierBodies"
	end)
	-- Positioned before parenting so it never appears at origin for a frame.
	if typeof(cframe) == "CFrame" then
		body.CFrame = cframe
	end

	body.Parent = workspace
	bodyOwner[body] = plr

	task.delay(HIDE_BODY_AFTER, function()
		-- Guarded: an unload inside the window would otherwise poke a
		-- destroyed instance. A respawn also replaces the body, so the timer
		-- from the OLD body must not touch the new one -- it holds a direct
		-- reference rather than looking the body up by name, which is what
		-- makes that safe.
		if body.Parent then
			body.Transparency = 1
			announce(plr.Name .. " Visibility of RawBody is now hidden. (Glacier)")
		end
	end)

	return body
end

-- THE RIG every puppet is cloned from. ReplicatedStorage.GlacierAssets.R6Rig if the place
-- has one -- export yours there and it is used as it is. Otherwise a plain
-- R6 is built once, the way Roblox builds a default character, and set up
-- like a Rig Builder dummy: root anchored, so the server can pin it where
-- PuppetSync says; limbs free, so animations move them; nothing colliding.
-- Without this a fresh build could not spawn anybody at all.
local rigBuilding = false

local function rigTemplate()
	local authored = Content.Find("R6Rig")
	if authored then return authored end

	-- Two spawns at once must not build two rigs.
	while rigBuilding do task.wait() end
	authored = Content.Find("R6Rig")
	if authored then return authored end

	rigBuilding = true
	local ok, rig = pcall(function()
		return Players:CreateHumanoidModelFromDescription(
			Instance.new("HumanoidDescription"), Enum.HumanoidRigType.R6)
	end)
	rigBuilding = false
	if not ok or not rig then
		error("no ReplicatedStorage.GlacierAssets.R6Rig, and building a default one failed: " .. tostring(rig), 0)
	end

	for _, part in ipairs(rig:GetDescendants()) do
		if part:IsA("BasePart") then
			part.Anchored = (part.Name == "HumanoidRootPart")
			part.CanCollide = false
			part.Massless = true
		end
	end
	local animate = rig:FindFirstChild("Animate")
	if animate then animate:Destroy() end

	rig.Name = "R6Rig"
	Content.PutAsset(rig)
	print("[Lifecycle] no R6Rig in the place -- built a default one")
	return rig
end

-- THE FIRST-PERSON ARMS. Visuals clones ReplicatedStorage.GlacierAssets.viewmodel for the
-- local player and dresses it in their Shirt, Pants and Body Colors. An
-- authored one -- from the place, or a pack's Assets -- is used as it is.
-- Otherwise it is cut from the rig above, the way a viewmodel is made by
-- hand: Torso and both arms, the Humanoid that makes clothing render, and
-- the standard R6 shoulders the viewmodel animations are keyed to. The Torso
-- is only the anchor Visuals pins under the camera, so it is invisible.
local VIEWMODEL_PARTS = { Torso = true, ["Left Arm"] = true, ["Right Arm"] = true }

local function viewmodelTemplate()
	local authored = Content.Find("viewmodel")
	if authored then return authored end

	local vm = rigTemplate():Clone()
	if not vm then error("ReplicatedStorage.GlacierAssets.R6Rig has Archivable off and cannot be copied", 0) end

	for _, child in ipairs(vm:GetChildren()) do
		local keep = VIEWMODEL_PARTS[child.Name] or child:IsA("Humanoid") or child:IsA("BodyColors")
		if not keep then child:Destroy() end   -- head, legs, root, clothes, accessories, scripts
	end
	-- Joints to the parts that just went (Neck, the hips) hang on nothing.
	for _, d in ipairs(vm:GetDescendants()) do
		if d:IsA("JointInstance") and not (d.Part0 and d.Part0:IsDescendantOf(vm)
			and d.Part1 and d.Part1:IsDescendantOf(vm)) then
			d:Destroy()
		end
	end

	local torso = vm:FindFirstChild("Torso")
	local arm = vm:FindFirstChild("Right Arm")
	if not (torso and arm and arm:FindFirstChild("RightGripAttachment")) then
		vm:Destroy()
		error("ReplicatedStorage.GlacierAssets.R6Rig has no Torso / Right Arm with a RightGripAttachment", 0)
	end
	torso.Transparency = 1
	for _, d in ipairs(torso:GetChildren()) do
		if d:IsA("Decal") then d:Destroy() end   -- the "roblox" logo would still draw
	end
	vm.PrimaryPart = torso

	-- Checked again: a pack may have installed one while this was building.
	if Content.Find("viewmodel") then
		vm:Destroy()
		return Content.Find("viewmodel")
	end
	vm.Name = "viewmodel"
	Content.PutAsset(vm)
	print("[Lifecycle] no viewmodel in the place -- built default arms from the R6 rig")
	return vm
end

local function createPuppet(plr, preferredModel)
	local plrbody = findRawBody(plr)
	if not plrbody then
		warn("[Lifecycle] createPuppet with no RawBody for", plr.Name)
		return nil
	end

	-- Idempotent: a repeated request must not stack puppets.
	local existing = plrbody:FindFirstChild("Puppet")
	if existing then existing:Destroy() end

	local Puppet

	if preferredModel then
		local obj = Content.Find(preferredModel)
		if not obj then
			warn("[Lifecycle]", preferredModel, "doesn't exist in ReplicatedStorage")
			return nil
		end
		Puppet = obj:Clone()

		for _, v in ipairs(Puppet:GetDescendants()) do
			if v:IsA("BasePart") then
				v.CanCollide = false
				v.CanQuery = false
				v.CanTouch = false
				v.Massless = true
				v.Anchored = true   -- stops gravity dragging the puppet down
				v.AudioCanCollide = false
			end
		end
	else
		-- Cloned here rather than unconditionally at the top: the old order
		-- cloned R6Rig and then threw it away whenever preferredModel was set.
		Puppet = rigTemplate():Clone()

		-- ROOTED AT THE HUMANOIDROOTPART, whatever the template: that part
		-- anchored, everything else unanchored and massless, hanging off it
		-- by its joints. The rig built here already is; an authored R6Rig
		-- from Studio usually is not (nothing anchored), and then Roblox
		-- may keep a different part still and swing the body round it
		-- whenever a joint turns -- the whole player tilting as they look up
		-- and down. Accessories are left as they come.
		local root = Puppet:FindFirstChild("HumanoidRootPart")
		if root and root:IsA("BasePart") then
			-- And the PRIMARY part, always. An R6Rig saved with the Head as
			-- its PrimaryPart had everything that places a body by its
			-- PrimaryPart -- the client, PuppetSync, the hitboxes -- holding
			-- it by the head, and the head was the part Roblox kept still.
			Puppet.PrimaryPart = root
			for _, part in ipairs(Puppet:GetDescendants()) do
				if part:IsA("BasePart") and not part:FindFirstAncestorOfClass("Accessory") then
					part.Anchored = (part == root)
					part.Massless = part ~= root
					part.CanCollide = false
				end
			end
		end
	end

	Puppet.Name = "Puppet"
	Puppet.Archivable = true
	Puppet.Parent = plrbody
	bodyOwner[Puppet] = plr   -- Health fires with the Puppet, not the RawBody

	-- Seat it on the hull so it isn't at origin until the first PuppetSync.
	if Puppet.PrimaryPart and plrbody:IsA("BasePart") then
		Puppet:PivotTo(plrbody.CFrame)
	end

	local hum = Puppet:FindFirstChildOfClass("Humanoid")
	if hum then
		hum.EvaluateStateMachine = false
		hum.RequiresNeck = false
		hum.DisplayName = plr.DisplayName
		-- (Roblox's own name and health bar off: Player/NameTags draws ours.)
		hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
		hum.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
	end

	Health.Setup(Puppet)

	local animateScript = Puppet:FindFirstChild("Animate")
	if animateScript then animateScript:Destroy() end   -- default R6 idle/walk would override yours

	if not preferredModel then
		local wearing = nil
		if config.useplravi then
			-- Yields on a web call. Respawning everyone at once therefore makes
			-- one request per player -- see the note on `respawn all`.
			local success, desc = pcall(function()
				return Players:GetHumanoidDescriptionFromUserIdAsync(plr.UserId)
			end)
			if success and desc then
				Puppet.Humanoid:ApplyDescription(desc)
				wearing = desc

				-- Deferred because ApplyDescription parents accessories over
				-- several frames, and a part that arrives after this loop
				-- would still occlude the Advanced Audio API.
				task.spawn(function()
					for _, v in ipairs(Puppet:GetDescendants()) do
						if v:IsA("BasePart") then
							v.AudioCanCollide = false
						end
					end
				end)
			else
				warn("[Lifecycle] failed to fetch HumanoidDescription for " .. plr.Name)
			end
		end
		Puppet.HumanoidRootPart.Transparency = 1
		task.spawn(Skins.Wear, Puppet, wearing)
	end
	WornMarks.Mark(Puppet)      -- (a pack's own model may wear one too)

	-- No SetNetworkOwner here: anchored parts can't have one, and the puppet
	-- is driven by PuppetSync anyway.

	announce("Created PuppetModel for " .. plr.Name ..
		"\n  > {PrefferedModel = " .. tostring(preferredModel) ..
		"} { Use Roblox Appearance = " .. tostring(config.useplravi) .. "}")

	return Puppet
end

-- Full rig in one call, for loadhere. The two-remote path below stays intact
-- so the client's existing join-time spawn is unchanged.
local function buildRawBody(plr, cframe)
	local body = createBody(plr, cframe)
	if not body then return nil end

	local built, puppet = pcall(createPuppet, plr, lastPreferredModel[plr])
	if not built or not puppet then
		-- Don't leave a headless hull lying around: an empty RawBody reads
		-- as "already alive", and every later spawn request is refused.
		body:Destroy()
		local why = built and "the puppet could not be built" or tostring(puppet)
		warn("[Lifecycle] " .. why)
		return nil, why
	end

	return body
end

--=====================================================================
-- DESTROY
--=====================================================================

local function clearServerState(plr)
	local ws = Registry.WeaponServer
	if ws and type(ws.ClearHistory) == "function" then
		pcall(ws.ClearHistory, plr)
	end
end

local function destroyRawBody(plr)
	local rawBody = findRawBody(plr)
	if rawBody then rawBody:Destroy() end
	clearServerState(plr)
	return rawBody ~= nil
end

--=====================================================================
-- SPAWN POINT BRIDGE
--=====================================================================

-- Looked up lazily, not with a WaitForChild at load: SpawnPointServer and this
-- script have no guaranteed order, and a top-level wait would hang this whole
-- module if SpawnPointServer ever errored before publishing.
local spawnPointFn

local function getSpawnPointFn()
	if spawnPointFn and spawnPointFn.Parent then return spawnPointFn end
	spawnPointFn = (ReplicatedStorage:FindFirstChild("GlacierRemotes") or ReplicatedStorage):FindFirstChild("GetSpawnPoint")
	return spawnPointFn
end

-- Returns cframe | nil, reason.
local function resolveSpawn(plr, teamOverride)
	local fn = getSpawnPointFn()
	if not fn then
		return nil, "SpawnPointServer is not loaded (no GetSpawnPoint in ReplicatedStorage)"
	end

	-- pcall because an OnInvoke error propagates straight back into the
	-- caller, and a broken spawn system should fail this one command rather
	-- than take down whatever loop is calling it.
	local ok, cframe, _, reason = pcall(fn.Invoke, fn, plr, teamOverride)
	if not ok then
		return nil, "GetSpawnPoint errored: " .. tostring(cframe)
	end
	if typeof(cframe) ~= "CFrame" then
		return nil, reason or "no spawn point available"
	end
	return cframe
end

--=====================================================================
-- PUBLIC API  ← what the gamemode script calls
--=====================================================================

local Lifecycle_API = {}
local GiveLoadout   = ensureRemote("GiveLoadout",   "BindableEvent")
GiveLoadout.Event:Connect(function(plr, loadout)
	Lifecycle_API.GiveLoadout(plr, loadout)
end)

-- spec is the same shape Inventory.ApplyLoadout takes; nil means the default.
-- This is the ONLY sanctioned way a player gets weapons.
function Lifecycle_API.GiveLoadout(plr, spec)
	local inv = inventoryFor(plr)
	Inventory.ApplyLoadout(inv, spec or DEFAULT_LOADOUT)
	pushInventory(plr)
	return true
end

-- Single slot, for buy menus, console commands and pickups. ONLY that slot is
-- touched -- this is the difference from GiveLoadout, which is a complete
-- statement of what the player carries and clears everything it isn't given.
--
-- slot is what the caller WANTS. A weapon with a designated slot overrides it
-- (and refuses outright if the caller explicitly asked for a different one);
-- a weapon that fits anywhere lands in the caller's slot, defaulting to the
-- player's active one so `give` swaps what you're holding.
--
-- Returns ok, slotUsed | reason.
function Lifecycle_API.GiveWeapon(plr, class, opts, slot)
	local inv = inventoryFor(plr)

	-- A THING THAT STACKS (a grenade, a bandage: Inventory.StackOf) goes on
	-- a stack of it already in the slots first, and only what does not fit
	-- takes a slot of its own -- unless a slot was named.
	local stackMax = Inventory.StackOf(class)
	if stackMax > 1 and slot == nil then
		local resolved = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("ItemRegistry")).Class(class) or class
		local want = math.max(math.floor(tonumber(opts and opts.count) or 1), 1)
		local merged = nil
		for i = 1, Inventory.SLOT_COUNT do
			if want <= 0 then break end
			local it = Inventory.Get(inv, i)
			if it and (it.class == class or it.class == resolved) and (it.count or 1) < stackMax then
				local add = math.min(stackMax - (it.count or 1), want)
				it.count = (it.count or 1) + add
				want -= add
				merged = merged or i
			end
		end
		if want <= 0 then
			pushInventory(plr)
			return true, merged
		end
		local rest = {}
		for k, v in pairs(opts or {}) do rest[k] = v end
		rest.count = math.min(want, stackMax)
		opts = rest
	end

	local target, reason
	if slot ~= nil then
		-- An explicitly named slot is a DEMAND: the caller said secondary, so
		-- a rifle is refused rather than quietly redirected to slot 1.
		target = Inventory.SlotIndex(slot)
		if not target then return false, ("no such slot: " .. tostring(slot)) end

		local allowed, why = Inventory.CanUseSlot(class, target)
		if not allowed then return false, why end
	else
		-- Nothing named: the active slot is a hint, and the weapon's own
		-- designated slot outranks it.
		target, reason = Inventory.SlotFor(class, inv.activeSlot, inv)
		if not target then return false, reason end
	end

	if not Inventory.Give(inv, target, class, opts) then
		return false, "could not create " .. tostring(class)
	end

	-- Equip it if their hands were empty. pushInventory sends activeSlot back
	-- to the client, which obeys it -- so picking a pistol up into slot 2 while
	-- the server still thought slot 1 was equipped would snap the player to an
	-- EMPTY slot 1, and the pickup looked like it had failed entirely.
	if not Inventory.Get(inv, inv.activeSlot) then
		inv.activeSlot = target
	end

	pushInventory(plr)
	return true, target
end

-- Empty one slot and hand back what was in it, ammo counts intact -- which is
-- what makes a drop able to keep the magazine it was on.
function Lifecycle_API.TakeSlot(plr, slot)
	local inv = inventories[plr]
	if not inv then return nil end

	slot = Inventory.SlotIndex(slot)
	if not slot then return nil end

	local item = Inventory.Clear(inv, slot)
	if not item then return nil end

	-- Fall back to whatever the player still has, or they are left holding an
	-- empty slot with no way to notice except the missing viewmodel.
	if inv.activeSlot == slot then
		for i = 1, Inventory.SLOT_COUNT do
			if Inventory.Get(inv, i) then inv.activeSlot = i break end
		end
	end

	pushInventory(plr)
	return item
end

-- HOW MANY OF A CLASS the player carries in their slots, stacks counted.
function Lifecycle_API.CountItem(plr, class)
	local inv = inventories[plr]
	if not inv then return 0 end
	local n = 0
	for i = 1, Inventory.SLOT_COUNT do
		local item = Inventory.Get(inv, i)
		if item and item.class == class then n += math.max(item.count or 1, 1) end
	end
	return n
end

-- Takes up to n of a class out of the slots -- the one in hand first, then
-- the rest in order, a stack at a time -- and returns how many it took.
function Lifecycle_API.TakeItem(plr, class, n)
	local inv = inventories[plr]
	if not inv or (n or 0) <= 0 then return 0 end
	local order = { inv.activeSlot }
	for i = 1, Inventory.SLOT_COUNT do
		if i ~= inv.activeSlot then table.insert(order, i) end
	end
	local taken = 0
	for _, i in ipairs(order) do
		if taken >= n then break end
		local item = i and Inventory.Get(inv, i)
		if item and item.class == class then
			local have = math.max(item.count or 1, 1)
			local take = math.min(have, n - taken)
			taken += take
			if take >= have then
				Inventory.Clear(inv, i)
			else
				item.count = have - take
			end
		end
	end
	if taken > 0 then
		if not Inventory.Get(inv, inv.activeSlot) then
			for i = 1, Inventory.SLOT_COUNT do
				if Inventory.Get(inv, i) then inv.activeSlot = i break end
			end
		end
		pushInventory(plr)
	end
	return taken
end

function Lifecycle_API.ClearSlot(plr, slot)
	return Lifecycle_API.TakeSlot(plr, slot) ~= nil
end

function Lifecycle_API.GetSlot(plr, slot)
	local inv = inventories[plr]
	slot = Inventory.SlotIndex(slot)
	return (inv and slot) and Inventory.Get(inv, slot) or nil
end

-- The client owns which slot is EQUIPPED (Input writes State.activeSlot on a
-- keypress and nothing told the server), so it reports the change back here.
-- Trusting it is safe: the only thing a lying client changes is which of its
-- OWN slots a give or a drop lands on. `theirs`: it is what they hold already
-- (their report, a shot from it), not a slot to put them on.
function Lifecycle_API.SetActiveSlot(plr, slot, theirs)
	local inv = inventories[plr]
	slot = Inventory.SlotIndex(slot)
	if not (inv and slot) then return false end
	inv.activeSlot = slot
	if theirs then inv.told = slot end
	return true
end

function Lifecycle_API.ActiveSlot(plr)
	local inv = inventories[plr]
	return inv and inv.activeSlot or Inventory.SLOT_PRIMARY
end

-- A COPY OF WHAT THEY CARRY, to put back later (a game mode's: Zombies'
-- Second Wind hands you a pistol for a while, then your own guns again):
-- every slot with its rounds, the ammo pools, the slot in hand. LoadInventory
-- puts such a copy back over whatever they have now.
function Lifecycle_API.SaveInventory(plr)
	local inv = inventories[plr]
	if not inv then return nil end
	return {
		slots = Inventory.SerializeAll(inv),
		pool = Inventory.SerializePool(inv),
		active = inv.activeSlot,
	}
end

function Lifecycle_API.LoadInventory(plr, saved)
	if type(saved) ~= "table" or type(saved.slots) ~= "table" then return false end
	local inv = inventoryFor(plr)
	Inventory.ApplyAll(inv, saved.slots)
	Inventory.ApplyPool(inv, saved.pool)
	if saved.active then inv.activeSlot = Inventory.SlotIndex(saved.active) or inv.activeSlot end
	pushInventory(plr)
	return true
end

-- Read-only handle for WeaponServer: validate a FireWeapon packet's weapon
-- against what the player is ACTUALLY holding, rather than trusting the name
-- the client put on the wire.
function Lifecycle_API.GetInventory(plr)
	return inventories[plr]
end

-- WeaponServer spends and refills ammo on the item itself, and needs a way to
-- tell the client after a reload moves rounds out of the reserve.
function Lifecycle_API.PushInventory(plr)
	pushInventory(plr)
end

-- AMMO BY CLASS (AmmoTypes): how much of a type the player carries, and
-- adding to it -- no further than the type can be carried. Returns how many
-- went in (0 when full, dead, or the type is unknown). Pushed to them.
function Lifecycle_API.AmmoOf(plr, key)
	local inv = inventories[plr]
	return inv and Inventory.AmmoOf(inv, key) or 0
end

function Lifecycle_API.GiveAmmo(plr, key, n)
	local inv = inventories[plr]
	if not inv then return 0 end
	local added = Inventory.AddAmmo(inv, key, n)
	if added > 0 then pushInventory(plr) end
	return added
end

function Lifecycle_API.TakeAmmo(plr, key, n)
	local inv = inventories[plr]
	if not inv then return 0 end
	local taken = Inventory.TakeAmmo(inv, key, n)
	if taken > 0 then pushInventory(plr) end
	return taken
end

-- The whole pool, { [type] = count }, as a copy -- for a pack's save.
function Lifecycle_API.AmmoPool(plr)
	local inv = inventories[plr]
	return inv and Inventory.SerializePool(inv) or {}
end

-- Reusing InventorySync rather than minting a second remote: it already
-- carries inventory state, it's just been one-directional until now.
InventorySync.OnServerEvent:Connect(function(plr, packet)
	if type(packet) ~= "table" then return end
	if packet.activeSlot ~= nil then
		local inv = inventories[plr]
		if inv and type(packet.n) == "number" then inv.heard = packet.n end
		Lifecycle_API.SetActiveSlot(plr, packet.activeSlot, true)
	end
end)

function Lifecycle_API.HeldClass(plr)
	local inv = inventories[plr]
	local item = inv and Inventory.Active(inv)
	return item and item.class or nil
end

-- Destroy-then-build. Idempotent: works whether the player is alive,
-- spectating, or stuck half-torn-down.
local Spawnplayer   = ensureRemote("Spawnplayer",   "BindableEvent")
Spawnplayer.Event:Connect(function(plr, cframe)
	Lifecycle_API.Spawn(plr, cframe)
end)

-- THE TERRAIN YOU ARE PUT OVER, on the body (Footing): the client moves you, and has
-- the terrain only once it has been sent, which can be after its body has. It
-- waits for this much of it (Player/Physics) rather than fall through.
local footRay = RaycastParams.new()
footRay.FilterType = Enum.RaycastFilterType.Exclude
footRay.IgnoreWater = true
local FOOTING = 60   -- studs under you
local function footing(body, cframe)
	footRay.FilterDescendantsInstances = { body }
	local hit = workspace:Raycast(cframe.Position, Vector3.new(0, -FOOTING, 0), footRay)
	body:SetAttribute("Footing", hit and hit.Instance == workspace.Terrain and hit.Position or nil)
end

function Lifecycle_API.Spawn(plr, cframe)
	if typeof(cframe) == "Vector3" then cframe = CFrame.new(cframe) end
	if typeof(cframe) ~= "CFrame" then
		return false, "Spawn needs a CFrame or Vector3"
	end

	destroyRawBody(plr)
	-- A new body starts on its feet, whatever the last one was.
	plr:SetAttribute("Downed", nil)
	UpsideDown.NewLife(plr)      -- (and the way up it was before a trigger turned it over)

	local body, why = buildRawBody(plr, cframe)
	if not body then return false, why or "buildRawBody failed" end
	footing(body, cframe)
	Lifecycle_API.GiveLoadout(plr)
	PlayerSpawned:Fire(plr, cframe)
	task.spawn(SpawnEffects.Play, plr, body)

	-- The client's State.playerBody is nil right now: it didn't do this spawn,
	-- so nothing on its side knows the body exists. Without this it sits in
	-- spectate staring at its own puppet.
	-- (With its number: the last one had the same name.)
	Lifecycle:FireClient(plr, "ADOPT", cframe, body:GetAttribute("Life"))
	return true
end

-- Ask the spawn system where, then spawn there. Everything a round start,
-- a death respawn, and the console command all need in common.
--
-- teamOverride is passed straight through to GetSpawnPoint, which is what
-- lets you place a player before their Team is actually set, and what lets a
-- solo developer with no team spawn at all.
local Respawnplayer = ensureRemote("Respawnplayer", "BindableEvent")
Respawnplayer.Event:Connect(function(plr, teamOverride)
	Lifecycle_API.Respawn(plr, teamOverride)
end)

function Lifecycle_API.Respawn(plr, teamOverride)
	if typeof(plr) ~= "Instance" or not plr:IsA("Player") then
		return false, "Respawn needs a Player"
	end
	if not plr.Parent then
		return false, "player has left"
	end

	local cframe, reason = resolveSpawn(plr, teamOverride)
	if not cframe then
		-- Reason comes from the spawn system and is already specific
		-- ("unassigned (Neutral)", "no spawn points tagged..."), so it is
		-- passed through untouched rather than flattened to a generic failure.
		return false, reason
	end

	return Lifecycle_API.Spawn(plr, cframe)
end

function Lifecycle_API.Unload(plr)
	local had = destroyRawBody(plr)
	clearInventory(plr)
	Lifecycle:FireClient(plr, "UNLOADED", had)
	return had
end

-- Teleport a LIVING player. The client owns its hull and predicts movement,
-- so setting the CFrame server-side alone gets overwritten within a frame by
-- the client's next PuppetSync. The client has to be told.
function Lifecycle_API.Move(plr, cframe)
	if typeof(cframe) == "Vector3" then cframe = CFrame.new(cframe) end
	if typeof(cframe) ~= "CFrame" then
		return false, "Move needs a CFrame or Vector3"
	end

	local body = findRawBody(plr)
	if not body then return false, plr.Name .. " has no body" end

	footing(body, cframe)
	body.CFrame = cframe                      -- authoritative position
	Lifecycle:FireClient(plr, "TELEPORT", cframe)   -- and the prediction reset
	return true
end

-- THROUGH GLACIER, which owns the one definition of this in the engine.
--
-- The rule used to live here, and the main menu had its own -- which is how a
-- menu ended up believing a corpse was a living player. Everything the rule
-- reads is a replicated instance or attribute, so a client asking gets the
-- same answer this does, which is the entire point of moving it.
function Lifecycle_API.IsAlive(plr)
	return Glacier.Alive(findRawBody(plr))
end

Lifecycle_API.Killed = PlayerKilled.Event
Lifecycle_API.Spawned = PlayerSpawned.Event

-- AN NPC'S BODY: the hull and the puppet a player gets, built from the same
-- templates the same way -- rooted at the HumanoidRootPart, Health on the
-- puppet, Roblox's Animate removed -- with nobody's avatar on it. NPCServer
-- moves it; every client animates the puppet exactly as it does another
-- player's. Returns hull, puppet.
-- `rig`: a body model of its own (an NPC kind's: NPCServer, GlacierModules.
-- NPCRig) in place of the players' R6Rig. nil: the players'.
function Lifecycle_API.BuildBody(name, cframe, rig)
	local body = bodyTemplate():Clone()
	body.Name = name
	body.Anchored = true
	body.CanCollide = false
	body.CanQuery = false
	body.CanTouch = false
	body.Transparency = 1
	body.CFrame = cframe
	pcall(function()
		local PhysicsService = game:GetService("PhysicsService")
		pcall(PhysicsService.RegisterCollisionGroup, PhysicsService, "GlacierBodies")
		body.CollisionGroup = "GlacierBodies"
	end)

	local puppet = nil
	if typeof(rig) == "Instance" and rig:IsA("Model") then
		local wasArchivable = rig.Archivable
		rig.Archivable = true
		puppet = rig:Clone()
		rig.Archivable = wasArchivable
		-- A body runs no code of its own: whatever came with the model stays out.
		for _, d in ipairs(puppet and puppet:GetDescendants() or {}) do
			if d:IsA("LuaSourceContainer") then d:Destroy() end
		end
	end
	puppet = puppet or rigTemplate():Clone()
	local root = puppet:FindFirstChild("HumanoidRootPart")
	if root and root:IsA("BasePart") then
		puppet.PrimaryPart = root
		for _, part in ipairs(puppet:GetDescendants()) do
			if part:IsA("BasePart") and not part:FindFirstAncestorOfClass("Accessory") then
				part.Anchored = (part == root)
				part.Massless = part ~= root
				part.CanCollide = false
			end
		end
		root.Transparency = 1
	end
	puppet.Name = "Puppet"
	puppet.Archivable = true
	puppet.Parent = body
	if puppet.PrimaryPart then puppet:PivotTo(cframe) end

	local hum = puppet:FindFirstChildOfClass("Humanoid")
	if hum then
		hum.EvaluateStateMachine = false
		hum.RequiresNeck = false
		hum.DisplayName = name
		hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
		hum.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
	end
	Health.Setup(puppet)
	local animateScript = puppet:FindFirstChild("Animate")
	if animateScript then animateScript:Destroy() end
	return body, puppet
end

function Lifecycle_API.Kill(plr, attacker, reason)
	local body = findRawBody(plr)
	if not body then return false end
	local puppet = body:FindFirstChild("Puppet")
	if not puppet then return false end
	return Health.Kill(puppet, attacker, reason)
end

--=====================================================================
-- CONSOLE COMMANDS
--=====================================================================

-- Accepts a name, "all", or nothing (meaning whoever typed it).
-- Returns { Player, ... } | nil, reason.
local function resolveTargets(ctx, who)
	if who == nil then
		if not (ctx and ctx.player) then
			return nil, "no player given, and this console has no player attached"
		end
		return { ctx.player }
	end

	local lower = string.lower(who)
	if lower == "all" or lower == "*" then
		local list = Players:GetPlayers()
		if #list == 0 then return nil, "nobody is connected" end
		return list
	end

	local plr, reason = Config.ResolvePlayer(who)
	if not plr then return nil, reason end
	return { plr }
end

Config.Command("respawn", {
	args = { "string?", "string?" },
	flag = Config.FCVAR.CHEAT,
	help = "respawn a player (or 'all') at a team spawn point",
	run = function(ctx, who, teamOverride)
		local targets, reason = resolveTargets(ctx, who)
		if not targets then return false, reason end

		local done, failures = 0, {}
		for _, target in ipairs(targets) do
			local ok, why = Lifecycle_API.Respawn(target, teamOverride)
			if ok then
				done += 1
			else
				table.insert(failures, ("%s: %s"):format(target.Name, tostring(why)))
			end
		end

		-- A single failure is reported AS a failure so the reason surfaces in
		-- red; a partial batch reports what it managed plus what it didn't.
		if done == 0 then
			return false, table.concat(failures, "\n")
		end

		local msg = (#targets == 1)
			and ("respawned %s"):format(targets[1].Name)
			or ("respawned %d of %d"):format(done, #targets)

		ctx.reply(#failures > 0 and (msg .. "\n" .. table.concat(failures, "\n")) or msg)
	end,
})

Config.Command("respawn_team", {
	args = { "string" },
	flag = Config.FCVAR.CHEAT,
	help = "respawn everyone on a team",
	run = function(ctx, teamName)
		-- The nearest team name, as jointeam takes it: `respawn_team ct`.
		local team, why = Glacier.ResolveTeam(teamName)
		if not team then return false, why end
		local targets = {}
		for _, plr in ipairs(Players:GetPlayers()) do
			if plr.Team == team then
				table.insert(targets, plr)
			end
		end
		if #targets == 0 then
			return false, ("nobody is on team '%s'"):format(teamName)
		end

		local done = 0
		local failures = {}
		for _, target in ipairs(targets) do
			local ok, why = Lifecycle_API.Respawn(target)
			if ok then done += 1 else table.insert(failures, ("%s: %s"):format(target.Name, tostring(why))) end
		end

		if done == 0 then return false, table.concat(failures, "\n") end
		ctx.reply(("respawned %d of %d on %s"):format(done, #targets, teamName))
	end,
})

Config.Command("spawn", {
	args = { "player", "vector3" },
	flag = Config.FCVAR.CHEAT,
	help = "respawn a player at an explicit world position",
	run = function(ctx, target, pos)
		local ok, reason = Lifecycle_API.Spawn(target, CFrame.new(pos))
		if not ok then return false, reason end
		-- Was returning the bare boolean, so a success printed nothing at all.
		ctx.reply(("spawned %s at %.1f %.1f %.1f"):format(target.Name, pos.X, pos.Y, pos.Z))
	end,
})

Config.Command("move", {
	args = { "player", "vector3" },
	flag = Config.FCVAR.CHEAT,
	help = "teleport a living player",
	run = function(ctx, target, pos)
		local ok, reason = Lifecycle_API.Move(target, CFrame.new(pos))
		if not ok then return false, reason end
		ctx.reply(("moved %s to %.1f %.1f %.1f"):format(target.Name, pos.X, pos.Y, pos.Z))
	end,
})

Config.Command("unload", {
	args = { "player?" },
	flag = Config.FCVAR.CHEAT,
	help = "destroy a player's body",
	run = function(ctx, target)
		target = target or (ctx and ctx.player)
		if not target then return false, "no player given" end
		local had = Lifecycle_API.Unload(target)
		ctx.reply(had and ("unloaded %s"):format(target.Name)
			or ("%s had no body"):format(target.Name))
	end,
})

--=====================================================================
-- CLIENT ENTRY POINTS
--=====================================================================

CreateBody.OnServerEvent:Connect(function(plr)
	destroyRawBody(plr)
	createBody(plr)
end)

CreatePuppet.OnServerEvent:Connect(function(plr, preferredModel)
	if preferredModel ~= nil and type(preferredModel) ~= "string" then return end
	lastPreferredModel[plr] = preferredModel
	createPuppet(plr, preferredModel)
	Lifecycle_API.GiveLoadout(plr)
	PlayerSpawned:Fire(plr)
	task.spawn(SpawnEffects.Play, plr, findRawBody(plr))
end)

local busy = {}

Lifecycle.OnServerEvent:Connect(function(plr, action, cframe)
	if type(action) ~= "string" then return end
	if busy[plr] then return end
	busy[plr] = true

	local ok, err = pcall(function()
		if not ADMIN_USER_IDS[plr.UserId] or not Config.Values.sv_cheats then
			Lifecycle:FireClient(plr, "DENIED", action)
			return
		end
		if action == "UNLOAD" then
			Lifecycle_API.Unload(plr)
		elseif action == "LOADHERE" then
			if not Lifecycle_API.Spawn(plr, cframe) then
				Lifecycle:FireClient(plr, "SPAWN_FAILED")
			end
		end
	end)
	if not ok then warn("[Lifecycle]", err) end

	busy[plr] = nil
end)

--=====================================================================
-- ROBLOX'S RESPAWN BUTTON, AND BELOW THE WORLD
--=====================================================================

-- Pressed in Roblox's own menu (Esc), where roblox_allowrespawn lets it
-- (Player/RobloxMenu): they die where they stand, and whatever brings anybody back
-- brings them -- the mode, or mp_autorespawn. With neither, this does.
local RobloxRespawn = ensureRemote("RobloxRespawn")
local askedAt = setmetatable({}, { __mode = "k" })
RobloxRespawn.OnServerEvent:Connect(function(plr)
	if Config.Values.roblox_allowrespawn ~= true then return end
	local t = os.clock()
	if askedAt[plr] and t - askedAt[plr] < 2 then return end
	askedAt[plr] = t
	if Glacier.IsAlive(plr) then Glacier.Kill(plr, nil, "suicide") end
	-- (Custom only shows its Join screen, and they have asked already.)
	local running = type(Registry.Gamemode) == "function" and Registry.Gamemode() or nil
	if running and running.name ~= "Custom" then return end
	if Config.Values.mp_autorespawn == true or Config.Values.mp_respawn then return end
	GameClock.Delay(3, function()
		if not plr.Parent or Glacier.IsAlive(plr) or not Glacier.Respawn(plr) then return end
		local remotes = ReplicatedStorage:FindFirstChild("GlacierRemotes")
		local showJoin = remotes and remotes:FindFirstChild("ShowJoinUI")
		if showJoin then showJoin:FireClient(plr, false) end
	end)
end)

-- OUT OF THE BOTTOM OF THE WORLD: Roblox takes away what falls that far, and a player
-- whose body it took was neither dead nor alive -- nothing brought them back. So
-- they die just before; and one whose body is gone all the same is dead too.
-- (Upside down, UpsideDown, it is the sky they fall out of.)
local FALLEN, BROKEN = 20, 1.5      -- studs over the depth Roblox takes things at; seconds with the body's root gone
local brokenAt = setmetatable({}, { __mode = "k" })
local whole = setmetatable({}, { __mode = "k" })   -- [puppet] = it had a root
local stoodAt = setmetatable({}, { __mode = "k" }) -- [puppet] = how high it last stood, upside down
task.spawn(function()
	while true do
		task.wait(0.25)
		local floor = workspace.FallenPartsDestroyHeight + FALLEN
		for _, plr in ipairs(Players:GetPlayers()) do
			local body = findRawBody(plr)
			local puppet = body and body:FindFirstChild("Puppet")
			local dead = puppet and puppet:GetAttribute("Dead") == true
			local root = puppet and puppet.PrimaryPart
			if not body or dead then
				brokenAt[plr] = nil
			elseif root then
				brokenAt[plr], whole[puppet] = nil, true
				local out = root.Position.Y < floor
				if UpsideDown.Of(plr) then
					local ws = Registry.WeaponServer
					local grounded = ws and ws.MotionNow and select(4, ws.MotionNow(plr))
					if grounded or not stoodAt[puppet] then stoodAt[puppet] = root.Position.Y end
					out = out or root.Position.Y > stoodAt[puppet] + UpsideDown.LOST
				else
					stoodAt[puppet] = nil
				end
				if out then
					pcall(Health.Kill, puppet, nil, "fell out of the world")
				end
			elseif puppet and whole[puppet] then
				brokenAt[plr] = brokenAt[plr] or os.clock()
				if os.clock() - brokenAt[plr] > BROKEN then
					brokenAt[plr] = nil
					local called, died = pcall(Health.Kill, puppet, nil, "fell out of the world")
					if not (called and died) then
						Lifecycle_API.Unload(plr)
						PlayerKilled:Fire(plr, nil, "world", false)
					end
				end
			end
		end
	end
end)

Players.PlayerRemoving:Connect(function(plr)
	busy[plr] = nil
	lastPreferredModel[plr] = nil
	inventories[plr] = nil
	destroyRawBody(plr)
end)

Registry.Lifecycle = Lifecycle_API
-- Built now rather than on the first spawn, so pressing Resume does not wait
-- on it. Failure here is reported again, to the player, by the spawn itself.
-- The arms only after: they are cut from the rig.
task.spawn(function()
	pcall(rigTemplate)
	local ok, err = pcall(viewmodelTemplate)
	if not ok then warn("[Lifecycle] no viewmodel: " .. tostring(err)) end
end)

print("[Lifecycle] API registered")
return nil