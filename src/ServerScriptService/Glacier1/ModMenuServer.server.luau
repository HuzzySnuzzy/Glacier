-- Script: ModMenuServer
-- Parent: Glacier1
--
-- THE HOST, AND WHO THE MOD MENU IS FOR.
--
-- THE HOST is the one player a session belongs to, as the lobby host did in
-- the console shooters: the private server's owner when they are here, else
-- the admin who has been here longest (a developer, or one a host made),
-- else -- in Studio, or anywhere with sv_host_public 1 -- the first player
-- in. When the host leaves, the next one by the same rule takes over. The
-- host is always an admin (init.server.luau, WHO IS AN ADMIN).
-- Published as workspace's "GlacierHost" attribute (a UserId) and a "Host"
-- attribute on that player, so anything -- a pack deciding whose world a
-- save is, a gamemode -- can ask Glacier.Host() / Glacier.IsHost(plr).
--
-- VERIFICATION, as those menus had it: a "MenuAccess" attribute on each
-- player, 0..5 --
--     0 Unverified   no menu
--     1 Verified     yourself: god, guns, teleport, infinite ammo
--     2 VIP          + fun: game speed, gravity, NPCs, vehicles, nukes
--     3 Admin        + world (lighting, maps) and other players
--     4 Co-Host      + verifying people up to Admin, kicking
--     5 Host         everything, and making Co-Hosts
-- The host is 5; a listed admin starts at 3; everyone else at 0 until
-- someone above them verifies them from the menu's Players page.
--
-- Everything the menu does comes through here (ModMenuAction) and is
-- checked against the asker's level, then run as a console line on their
-- behalf -- so a Verified player who is no admin can still use it, but
-- only for what their level allows. Needs sv_cheats 1 and sv_modmenu 1 --
-- except for a developer (OnlyFor.DEVELOPERS), whose menu is always on, at
-- Host level, and whose lines pass the cheat lock (ctx.ignoreCheats).

local Players           = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService        = game:GetService("RunService")
local Lighting          = game:GetService("Lighting")
local CollectionService = game:GetService("CollectionService")
local TweenService      = game:GetService("TweenService")

local Config   = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("Config"))
local PackCommands = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("PackCommands"))
local Glacier  = require(ReplicatedStorage:WaitForChild("Glacier"))
local Registry = require(script.Parent:WaitForChild("Registry"))
local OnlyFor  = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("OnlyFor"))
local ItemRegistry = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("ItemRegistry"))
local Inventory = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("Inventory"))

local LEVEL_NAMES = { [0] = "Unverified", "Verified", "VIP", "Admin", "Co-Host", "Host" }
local HOST, COHOST, ADMIN, VIP, VERIFIED = 5, 4, 3, 2, 1

local ModMenuAction = Glacier.EnsureRemote("ModMenuAction")

local function truthy(v) return v == true or v == 1 or v == "1" end
-- On for `plr`: sv_cheats 1 and sv_modmenu 1, or always for a developer.
local function enabled(plr)
	if plr and OnlyFor.IsDeveloper(plr) then return true end
	return truthy(Config.Get("sv_cheats")) and truthy(Config.Get("sv_modmenu"))
end

local function tell(plr, text, isError)
	if plr and plr.Parent then ModMenuAction:FireClient(plr, "say", tostring(text), isError == true) end
end

--=====================================================================
-- THE HOST
--=====================================================================

local joinedAt = {}   -- [player] = os.clock() they arrived
local granted = {}    -- [userId] = level someone gave them, this session
local host = nil

local function listedAdmin(plr)
	return type(Registry.IsListedAdmin) == "function" and Registry.IsListedAdmin(plr) == true
end

local function pickHost()
	-- The hub and official matches have no host; a custom game's is whoever
	-- made it, and when they leave, whoever has been in it longest.
	local role = require(script.Parent:WaitForChild("HubRole")).Get()
	if role == "hub" then return nil end
	if role == "match" then
		local match = Registry.Hub and Registry.Hub.Match()
		if not match or match.kind ~= "custom" then return nil end
		local maker = match.hid and Players:GetPlayerByUserId(match.hid)
		if maker then return maker end
		local first, firstAt = nil, math.huge
		for _, p in ipairs(Players:GetPlayers()) do
			if (joinedAt[p] or 0) < firstAt then first, firstAt = p, joinedAt[p] or 0 end
		end
		-- Its maker is on the way in: nobody else until they have had time.
		if not match.madeIt and os.clock() - (match.began or os.clock()) < 45 then return nil end
		return first
	end
	local owner = game.PrivateServerOwnerId
	if owner and owner ~= 0 then
		local p = Players:GetPlayerByUserId(owner)
		if p then return p end
	end
	local best, bestAt = nil, math.huge
	for _, p in ipairs(Players:GetPlayers()) do
		if listedAdmin(p) and (joinedAt[p] or 0) < bestAt then best, bestAt = p, joinedAt[p] or 0 end
	end
	if best then return best end
	if RunService:IsStudio() or truthy(Config.Get("sv_host_public")) then
		for _, p in ipairs(Players:GetPlayers()) do
			if (joinedAt[p] or 0) < bestAt then best, bestAt = p, joinedAt[p] or 0 end
		end
	end
	return best
end

local function baseLevel(plr)
	if plr == host or OnlyFor.IsDeveloper(plr) then return HOST end
	local level = granted[plr.UserId]
	if level == nil then level = listedAdmin(plr) and ADMIN or 0 end
	return math.clamp(level, 0, COHOST)
end

local function refreshLevels()
	for _, p in ipairs(Players:GetPlayers()) do
		local level = baseLevel(p)
		if p:GetAttribute("MenuAccess") ~= level then p:SetAttribute("MenuAccess", level) end
		p:SetAttribute("Host", p == host)
	end
end

local function setHost(plr)
	if host == plr then return end
	host = plr
	workspace:SetAttribute("GlacierHost", plr and plr.UserId or 0)
	refreshLevels()
	if plr then
		tell(plr, "You are the host.")
	end
end

local function levelOf(plr)
	return tonumber(plr:GetAttribute("MenuAccess")) or 0
end

Players.PlayerAdded:Connect(function(plr)
	joinedAt[plr] = os.clock()
	setHost(host or pickHost())
	refreshLevels()
end)
for _, p in ipairs(Players:GetPlayers()) do joinedAt[p] = joinedAt[p] or os.clock() end

Players.PlayerRemoving:Connect(function(plr)
	joinedAt[plr] = nil
	if plr == host then
		host = nil
		task.defer(function() setHost(pickHost()) end)
	end
end)

-- A private server's owner arriving takes the host back.
Players.PlayerAdded:Connect(function(plr)
	if game.PrivateServerOwnerId ~= 0 and plr.UserId == game.PrivateServerOwnerId then setHost(plr) end
end)

setHost(pickHost())
-- A pack turning public hosting on after players are in: someone hosts now.
Config.OnChange("sv_host_public", function()
	if not host then setHost(pickHost()) end
end)

Registry.Host = {
	Get = function() return host end,
	-- Who hosts, worked out again (HubServer, once it knows what this is).
	Pick = function() setHost(pickHost()) end,
	Is = function(plr) return plr ~= nil and plr == host end,
	Level = levelOf,
	LevelName = function(level) return LEVEL_NAMES[level] or "?" end,
}

--=====================================================================
-- WHAT EACH LEVEL MAY RUN
--=====================================================================

-- The least level for a console line's first word.
local COMMAND_LEVEL = {
	god = VERIFIED, buddha = VERIFIED, heal = VERIFIED, respawn = VERIFIED, kill = VERIFIED,
	give = VERIFIED, give_ammo = VERIFIED, dropweapon = VERIFIED, noweapons = VERIFIED,
	wedit_mod = VERIFIED, wedit_reset = VERIFIED, nade_throw = VERIFIED, setpos = VERIFIED,
	weapon_xp_max = VERIFIED, weapon_xp_reset = VERIFIED, weapon_xp_give = VERIFIED,
	npc_create = VIP, npc_kill = VIP, npc_clear = VIP, vehicle_spawn = VIP,
	host_timescale = VIP, timescale = VIP, sv_gravity = VIP, sv_maxspeed = VIP, sv_jump_impulse = VIP,
	light_preset = ADMIN, changelevel = ADMIN, cleardrops = ADMIN, mp_restartgame = ADMIN, gamemode_restart = ADMIN,
}

-- Lines that may name someone else after the command: only Admin and up.
local TARGETS_AT = { god = 2, buddha = 2, kill = 2, respawn = 2, heal = 3 }

local function ctxFor(plr)
	return {
		player = plr, admin = true, source = "modmenu", forceOverride = true,
		ignoreCheats = OnlyFor.IsDeveloper(plr) or nil,
		reply = function(text, isError) tell(plr, text, isError) end,
	}
end

local function runLine(plr, line)
	local tokens = {}
	for t in string.gmatch(line, "%S+") do table.insert(tokens, t) end
	local verb = tokens[1]
	-- The engine's own, or a level a pack gave its command (its Commands module).
	local need = verb and (COMMAND_LEVEL[verb] or PackCommands.LevelOf(verb))
	if not need then return tell(plr, ("The menu cannot run %s."):format(tostring(verb)), true) end
	local targetAt = TARGETS_AT[verb]
	if targetAt and tokens[targetAt] ~= nil and need < ADMIN then need = ADMIN end
	if levelOf(plr) < need then
		return tell(plr, ("%s needs %s."):format(verb, LEVEL_NAMES[need]), true)
	end
	Config.Exec(line, ctxFor(plr))
end

--=====================================================================
-- ON OTHER PLAYERS
--=====================================================================

local function positionOf(plr)
	local ok, pos = pcall(Glacier.PositionOf, plr, "player")
	if ok and typeof(pos) == "Vector3" then return pos end
	local puppet = Glacier.PuppetOf(plr)
	return puppet and puppet:GetPivot().Position or nil
end

local function moveTo(plr, pos)
	local ok, why = pcall(Glacier.Move, plr, CFrame.new(pos))
	return ok and why ~= false
end

-- The menu's own share of a player flag (the engine's modifiers): turning
-- it off never undoes a pack's freeze, nor a pack's the menu's.
local function flag(plr, attribute)
	local _, sources = Glacier.ModifierOf(plr, attribute)
	local on = not (sources and sources.modmenu == true)
	Glacier.SetModifier(plr, "modmenu", attribute, on or nil)
	return on
end

-- THE MENU'S GIVE: into your hands, as a wall buy swaps. The gun you are
-- holding goes and this takes its slot, and you hold it; with a knife or a
-- grenade in your hands, or a slot it cannot go in, it goes where a give
-- puts it and you are handed it. Your gunsmith preset for it goes on
-- (KittedGun). ok, its name | why.
local function gunLike(class)
	local s = class and ItemRegistry.Stats(class)
	return type(s) == "table" and (s.fireRate ~= nil or s.magSize ~= nil)
		and s.slot ~= "melee" and s.throwable == nil and s.Action ~= "throw"
end

local function swapIn(t, class)
	local resolved = type(class) == "string" and ItemRegistry.Class(class) or nil
	if not resolved then return false, ("No weapon called %s"):format(tostring(class)) end
	local stats = ItemRegistry.Stats(resolved)
	local label = (type(stats) == "table" and type(stats.name) == "string" and stats.name ~= "") and stats.name or resolved
	if gunLike(resolved) then
		local okK, kitted = pcall(Glacier.KittedGun, t, resolved)
		if okK and type(kitted) == "string" and kitted ~= "" then resolved = kitted end
	end
	local okA, active = pcall(Glacier.ActiveSlot, t)
	active = okA and Inventory.SlotIndex(active) or nil
	local okH, held = pcall(Glacier.GetSlot, t, active)
	held = okH and held or nil
	local ok, where = false, nil
	if active and (held == nil or gunLike(held.class)) and gunLike(resolved)
		and Inventory.CanUseSlot(resolved, active) then
		local okG, a, b = pcall(Glacier.GiveWeapon, t, resolved, nil, active)
		ok, where = okG and a, b
	end
	if not ok then
		local okG, a, b = pcall(Glacier.GiveWeapon, t, resolved)
		ok, where = okG and a, b
		if not ok then return false, tostring(b or a) end
	end
	local slot = Inventory.SlotIndex(where)
	if slot then pcall(Glacier.SetActiveSlot, t, slot) end
	pcall(Glacier.PushInventory, t)
	return true, label
end

-- What is in their hands, thrown down -- even where the mode turns
-- dropping off (WeaponDropServer, Registry.Drops.Drop).
local function dropHeld(t)
	local drops = Registry.Drops
	if not (drops and drops.Drop) then return false, "Dropping is not loaded" end
	local ok, result = drops.Drop(t, nil, true)
	if not ok then return false, tostring(result) end
	local class = typeof(result) == "Instance" and result:GetAttribute("Class") or nil
	return true, tostring(class or "weapon")
end

-- Everything there is to give, into the free slots.
local function giveAll(t)
	local n = 0
	local ok, names = pcall(Glacier.WeaponNames, "weapons")
	if not ok then return 0 end
	for _, class in ipairs(names) do
		if pcall(Glacier.GiveWeapon, t, class) then n += 1 end
		if n >= 10 then break end
	end
	return n
end

local function firstKind()
	local list = ReplicatedStorage:GetAttribute("GlacierNPCKinds")
	if type(list) ~= "string" then return nil end
	return string.match(list, "^([^,]+)")
end

-- [op] = { level, run(actor, target, arg) -> message }
local OPS = {
	god = { ADMIN, function(actor, t)
		Config.Exec("god " .. t.Name, ctxFor(actor))
	end },
	buddha = { ADMIN, function(actor, t)
		Config.Exec("buddha " .. t.Name, ctxFor(actor))
	end },
	kill = { ADMIN, function(actor, t)
		Config.Exec("kill " .. t.Name, ctxFor(actor))
		return ("%s killed"):format(t.DisplayName)
	end },
	respawn = { ADMIN, function(actor, t)
		Config.Exec("respawn " .. t.Name, ctxFor(actor))
		return ("%s respawned"):format(t.DisplayName)
	end },
	heal = { ADMIN, function(actor, t)
		Config.Exec("heal 100 " .. t.Name, ctxFor(actor))
		return ("%s healed"):format(t.DisplayName)
	end },
	freeze = { ADMIN, function(_, t)
		return ("%s frozen: %s"):format(t.DisplayName, flag(t, "Frozen") and "ON" or "OFF")
	end },
	upsidedown = { ADMIN, function(_, t)
		Glacier.SetUpsideDown(t, not Glacier.IsUpsideDown(t))
		return ("%s upside down: %s"):format(t.DisplayName, Glacier.IsUpsideDown(t) and "ON" or "OFF")
	end },
	infammo = { ADMIN, function(_, t)
		return ("%s infinite ammo: %s"):format(t.DisplayName, flag(t, "InfiniteAmmo") and "ON" or "OFF")
	end },
	infreserve = { ADMIN, function(_, t)
		return ("%s unlimited reserve: %s"):format(t.DisplayName, flag(t, "InfiniteReserve") and "ON" or "OFF")
	end },
	bring = { ADMIN, function(actor, t)
		local at = positionOf(actor)
		if at and moveTo(t, at + Vector3.new(3, 1, 0)) then return ("%s brought to you"):format(t.DisplayName) end
		return ("%s could not be moved"):format(t.DisplayName)
	end },
	goto = { ADMIN, function(actor, t)
		local at = positionOf(t)
		if at and moveTo(actor, at + Vector3.new(3, 1, 0)) then return ("Teleported to %s"):format(t.DisplayName) end
		return ("%s has no body to go to"):format(t.DisplayName)
	end },
	launch = { ADMIN, function(_, t)
		local at = positionOf(t)
		if at and moveTo(t, at + Vector3.new(0, 120, 0)) then return ("%s launched"):format(t.DisplayName) end
		return ("%s could not be launched"):format(t.DisplayName)
	end },
	explode = { ADMIN, function(actor, t)
		local at = positionOf(t)
		if not at then return ("%s has no body"):format(t.DisplayName) end
		Glacier.Explode(at, { grade = "large", attacker = actor, cause = "modmenu" })
		return ("%s blown up"):format(t.DisplayName)
	end },
	give = { ADMIN, function(_, t, arg)
		if type(arg) ~= "string" or arg == "" then return "Give what?" end
		local ok, what = swapIn(t, arg)
		return ok and ("Gave %s to %s"):format(what, t.DisplayName) or ("Could not give %s: %s"):format(arg, what)
	end },
	drop = { ADMIN, function(_, t)
		local ok, what = dropHeld(t)
		return ok and ("%s dropped their %s"):format(t.DisplayName, what) or ("%s: %s"):format(t.DisplayName, what)
	end },
	strip = { ADMIN, function(_, t)
		for slot = 1, 10 do pcall(Glacier.ClearSlot, t, slot) end
		pcall(Glacier.PushInventory, t)
		return ("%s's weapons taken"):format(t.DisplayName)
	end },
	invisible = { ADMIN, function(_, t)
		return ("%s invisible: %s"):format(t.DisplayName, flag(t, "Invisible") and "ON" or "OFF")
	end },
	-- NPCs leave them be: no target, not even one already chasing them
	-- (NPCServer reads NPCIgnore).
	npcignore = { ADMIN, function(_, t)
		return ("%s ignored by the AI: %s"):format(t.DisplayName, flag(t, "NPCIgnore") and "ON" or "OFF")
	end },
	aimbot = { ADMIN, function(_, t)
		return ("%s aimbot: %s"):format(t.DisplayName, flag(t, "Aimbot") and "ON" or "OFF")
	end },
	blind = { ADMIN, function(_, t)
		ModMenuAction:FireClient(t, "blind", 6)
		return ("%s blinded"):format(t.DisplayName)
	end },
	giveall = { ADMIN, function(_, t)
		return ("%s got %d weapons"):format(t.DisplayName, giveAll(t))
	end },
	npc = { ADMIN, function(_, t, kind)
		local at = positionOf(t)
		if not at then return ("%s has no body"):format(t.DisplayName) end
		kind = (type(kind) == "string" and kind ~= "") and kind or firstKind()
		if not kind then return "There are no NPC kinds" end
		local ok = pcall(Glacier.SpawnNPC, kind, CFrame.new(at + Vector3.new(math.random(-8, 8), 2, math.random(-8, 8))))
		return ok and ("A %s spawned on %s"):format(kind, t.DisplayName) or ("Could not spawn %s"):format(kind)
	end },
	info = { ADMIN, function(_, t)
		local at = positionOf(t)
		local ok, hp = pcall(Glacier.HealthOf, t)
		local okHeld, held = pcall(Glacier.HeldClass, t)
		return ("%s (@%s)  %s  ·  %s HP  ·  holding %s  ·  %s"):format(t.DisplayName, t.Name,
			LEVEL_NAMES[levelOf(t)] or "?", ok and hp and tostring(math.floor(hp)) or "?",
			okHeld and held or "nothing",
			at and ("%d, %d, %d"):format(at.X, at.Y, at.Z) or "no body")
	end },
	kick = { COHOST, function(actor, t)
		t:Kick(("Kicked by %s."):format(actor.DisplayName))
		return ("%s kicked"):format(t.DisplayName)
	end },
	makehost = { HOST, function(_, t)
		setHost(t)
		return ("%s is the host now"):format(t.DisplayName)
	end },
}

-- Verifying someone: never to your own level or above, and never someone
-- at or above it.
local function setAccess(actor, target, level)
	level = math.floor(tonumber(level) or -1)
	if level < 0 or level > COHOST then return tell(actor, "No such level.", true) end
	local mine = levelOf(actor)
	if mine < COHOST and not (mine >= ADMIN and level <= VIP) then
		return tell(actor, "Verifying people needs Co-Host (Admins may give up to VIP).", true)
	end
	if target == host then return tell(actor, "The host is the host.", true) end
	if level >= mine or levelOf(target) >= mine then
		return tell(actor, ("You cannot set %s to %s."):format(target.DisplayName, LEVEL_NAMES[level]), true)
	end
	granted[target.UserId] = level
	refreshLevels()
	tell(actor, ("%s is now %s"):format(target.DisplayName, LEVEL_NAMES[level]))
	ModMenuAction:FireClient(target, "access", level, actor.DisplayName)
end

--=====================================================================
-- THE WORLD
--=====================================================================

local disco = nil

local WORLD = {
	nuke = { VIP, function(actor, pos)
		Glacier.Explode(pos, { grade = "large", radius = 60, damage = 400, attacker = actor, cause = "nuke" })
		for i = 1, 6 do
			local a = i / 6 * math.pi * 2
			task.delay(0.12 * i, function()
				Glacier.Explode(pos + Vector3.new(math.cos(a) * 16, 2, math.sin(a) * 16),
					{ grade = "medium", attacker = actor, cause = "nuke" })
			end)
		end
		return "Nuke dropped"
	end },
	rain = { VIP, function(actor, pos)
		local grenades = Registry.Grenades
		if not (grenades and grenades.Throw) then return "Grenades are not running" end
		for i = 1, 12 do
			task.delay(i * 0.08, function()
				local off = Vector3.new(math.random(-14, 14), 40 + math.random() * 10, math.random(-14, 14))
				pcall(grenades.Throw, actor, "hegrenade", "drop", {
					origin = pos + off, velocity = Vector3.new(0, -10, 0), fuse = 2 + math.random(),
				})
			end)
		end
		return "Grenade rain"
	end },
	disco = { ADMIN, function()
		if disco then
			disco = nil
			Lighting.Ambient = Color3.fromRGB(70, 70, 75)
			return "Disco: OFF"
		end
		local token = {}
		disco = token
		task.spawn(function()
			local was = Lighting.Ambient
			while disco == token do
				Lighting.Ambient = Color3.fromHSV(math.random(), 0.9, 1)
				Lighting.OutdoorAmbient = Lighting.Ambient
				task.wait(0.25)
			end
			Lighting.Ambient = was
		end)
		return "Disco: ON"
	end },
}

--=====================================================================
-- WHAT THE MENU BUILDS
--=====================================================================
-- Everything spawned or built lives in workspace.ModMenuBuilds: the Delete
-- Gun and "Delete All Spawned" only ever take from there, never the map.

local function buildsFolder()
	local f = workspace:FindFirstChild("ModMenuBuilds")
	if not f then
		f = Instance.new("Folder")
		f.Name = "ModMenuBuilds"
		f.Parent = workspace
	end
	return f
end

local function block(props)
	local part = Instance.new(props.class or "Part")
	part.Anchored = props.anchored ~= false
	part.Size = props.size or Vector3.new(4, 4, 4)
	part.Color = props.color or Color3.fromRGB(160, 165, 175)
	part.Material = props.material or Enum.Material.SmoothPlastic
	if props.shape then part.Shape = props.shape end
	part.TopSurface, part.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
	part.CFrame = props.cf or CFrame.new()
	part.Name = props.name or "Block"
	part.Parent = props.parent or buildsFolder()
	return part
end

-- Facing away from you, sat on the surface it was put on.
local function placed(at, normal, actor, height)
	local from = positionOf(actor) or (at - Vector3.new(0, 0, 10))
	local flat = Vector3.new(at.X - from.X, 0, at.Z - from.Z)
	if flat.Magnitude < 1e-3 then flat = Vector3.new(0, 0, -1) end
	local lift = Vector3.yAxis * (height / 2)
	return CFrame.lookAt(at + lift, at + lift + flat.Unit)
end

local MODELS = {
	crate = function(at, normal, actor)
		return block({ name = "Crate", anchored = false, size = Vector3.new(4, 4, 4),
			color = Color3.fromRGB(150, 110, 70), material = Enum.Material.WoodPlanks, cf = placed(at, normal, actor, 4) })
	end,
	barrel = function(at, normal, actor)
		local b = block({ name = "Barrel", anchored = false, class = "Part", size = Vector3.new(4, 3, 3),
			shape = Enum.PartType.Cylinder, color = Color3.fromRGB(190, 40, 30), material = Enum.Material.Metal,
			cf = CFrame.new(at + Vector3.new(0, 2, 0)) * CFrame.Angles(0, 0, math.rad(90)) })
		b:SetAttribute("Health", 20)
		b:SetAttribute("MaxHealth", 20)
		CollectionService:AddTag(b, "Destructible")
		-- Goes up when it breaks, wherever it has rolled to.
		local done = false
		local function boom()
			if done then return end
			done = true
			local pos = b.Position
			pcall(Glacier.Explode, pos, { grade = "medium", attacker = actor, cause = "barrel" })
			if b.Parent then b:Destroy() end
		end
		b:GetAttributeChangedSignal("Health"):Connect(function()
			if (tonumber(b:GetAttribute("Health")) or 1) <= 0 then boom() end
		end)
		b.AncestryChanged:Connect(function(_, parent) if not parent and not done then done = true end end)
		return b
	end,
	wall = function(at, normal, actor)
		return block({ name = "Wall", size = Vector3.new(14, 10, 1), color = Color3.fromRGB(150, 150, 150),
			material = Enum.Material.Concrete, cf = placed(at, normal, actor, 10) })
	end,
	ramp = function(at, normal, actor)
		return block({ name = "Ramp", class = "WedgePart", size = Vector3.new(8, 6, 14),
			color = Color3.fromRGB(120, 125, 135), material = Enum.Material.DiamondPlate,
			cf = placed(at, normal, actor, 6) * CFrame.Angles(0, math.pi, 0) })
	end,
	tower = function(at, normal, actor)
		return block({ name = "Tower", size = Vector3.new(6, 40, 6), color = Color3.fromRGB(90, 95, 110),
			material = Enum.Material.Slate, cf = placed(at, normal, actor, 40) })
	end,
	platform = function(at)
		return block({ name = "Platform", size = Vector3.new(16, 1, 16), color = Color3.fromRGB(80, 170, 255),
			material = Enum.Material.Neon, cf = CFrame.new(at + Vector3.new(0, 0.5, 0)) })
	end,
	ball = function(at)
		return block({ name = "Ball", anchored = false, size = Vector3.new(6, 6, 6), shape = Enum.PartType.Ball,
			color = Color3.fromHSV(math.random(), 0.8, 1), material = Enum.Material.Neon,
			cf = CFrame.new(at + Vector3.new(0, 4, 0)) })
	end,
}

--=====================================================================
-- PROPS FROM PACKS
--=====================================================================
-- What the Model Menu puts down: every installed pack's Assets/Props (the
-- same library Dev Tools' Props tab places from), its folders kept --
-- "Entropy_Station/Warehouse/Crate". The list goes to the clients as
-- ReplicatedStorage's "GlacierProps" attribute, one path a line.

local propLib = {}   -- [path] = the library's Model or part

local function walkProps(folder, prefix, out)
	for _, child in ipairs(folder:GetChildren()) do
		local path = prefix .. "/" .. child.Name
		if child:IsA("Folder") then
			walkProps(child, path, out)
		elseif child:IsA("Model") or child:IsA("BasePart") then
			out[path] = child
		end
	end
end

local function refreshProps()
	local out = {}
	local packs = Registry.Packs
	if packs and type(packs.Props) == "function" then
		for _, shelf in ipairs(packs.Props()) do walkProps(shelf.folder, shelf.pack, out) end
	end
	propLib = out
	local paths = {}
	for path in pairs(out) do table.insert(paths, path) end
	table.sort(paths)
	ReplicatedStorage:SetAttribute("GlacierProps", table.concat(paths, "\n"))
	return #paths
end

task.spawn(function()
	for _ = 1, 240 do
		if Registry.Packs and Registry.Packs.Ready then break end
		task.wait(0.5)
	end
	refreshProps()
	-- A pack loaded later (pack_load) brings its props too.
	ReplicatedStorage:GetAttributeChangedSignal("GlacierPacksDone"):Connect(function()
		task.defer(refreshProps)
	end)
end)

-- A copy of a library prop standing on `at` by the middle of its base,
-- anchored, turned to face whoever put it down.
local function placeProp(actor, path, at)
	local source = propLib[path]
	if not (source and source.Parent) then
		refreshProps()
		source = propLib[path]
	end
	if not source then return nil end
	local was = source.Archivable
	source.Archivable = true
	local copy = source:Clone()
	source.Archivable = was
	if not copy then return nil end
	for _, d in ipairs(copy:GetDescendants()) do
		if d:IsA("Script") or d:IsA("LocalScript") then d:Destroy()
		elseif d:IsA("BasePart") then d.Anchored = true end
	end
	if copy:IsA("BasePart") then copy.Anchored = true end

	local pivot, box, size
	if copy:IsA("Model") then
		pivot = copy:GetPivot()
		box, size = copy:GetBoundingBox()
	else
		pivot, box, size = copy.CFrame, copy.CFrame, copy.Size
	end
	local base = CFrame.new((box * CFrame.new(0, -size.Y / 2, 0)).Position)
	local rel = base:Inverse() * pivot
	local from = positionOf(actor) or (at + Vector3.new(0, 0, 10))
	local toYou = Vector3.new(from.X - at.X, 0, from.Z - at.Z)
	local yaw = toYou.Magnitude > 1e-3 and math.atan2(-toYou.X, -toYou.Z) or 0
	local placed = CFrame.new(at) * CFrame.Angles(0, yaw, 0) * rel
	if copy:IsA("Model") then copy:PivotTo(placed) else copy.CFrame = placed end
	CollectionService:AddTag(copy, "PropAsset")
	copy:SetAttribute("PropSource", path)
	copy.Parent = buildsFolder()
	return copy
end

-- A basic shape (crate, barrel...) or a pack's prop by its path.
local function spawnModel(actor, kind, at, normal)
	local make = MODELS[kind]
	if not make then
		return placeProp(actor, kind, at)
	end
	local ok, model = pcall(make, at, normal or Vector3.yAxis, actor)
	return ok and model or nil
end

-- A stair spiralling up into the sky.
local function stairway(at)
	local model = Instance.new("Model")
	model.Name = "Stairway"
	model.Parent = buildsFolder()
	for i = 0, 79 do
		local a = i * 0.32
		local cf = CFrame.new(at + Vector3.new(math.cos(a) * 9, 1 + i * 1.6, math.sin(a) * 9))
			* CFrame.Angles(0, -a, 0)
		block({ name = "Step", size = Vector3.new(6, 0.6, 3.2), parent = model, cf = cf,
			color = Color3.fromHSV((i / 80) % 1, 0.55, 1), material = Enum.Material.Neon })
	end
	return model
end

local function room(at, size, height, open, name, roof)
	local model = Instance.new("Model")
	model.Name = name
	model.Parent = buildsFolder()
	local floorColor = Color3.fromRGB(70, 74, 82)
	block({ name = "Floor", size = Vector3.new(size, 1, size), parent = model, color = floorColor,
		material = Enum.Material.DiamondPlate, cf = CFrame.new(at + Vector3.new(0, 0.5, 0)) })
	local half = size / 2
	local wallColor = Color3.fromRGB(110, 115, 125)
	for i, side in ipairs({ Vector3.new(1, 0, 0), Vector3.new(-1, 0, 0), Vector3.new(0, 0, 1), Vector3.new(0, 0, -1) }) do
		local len = size
		local cf = CFrame.lookAt(at + side * half + Vector3.new(0, height / 2 + 1, 0), at + Vector3.new(0, height / 2 + 1, 0))
		if open and i == 4 then
			-- a doorway: two short walls either side of a gap
			for _, s in ipairs({ -1, 1 }) do
				block({ name = "Wall", parent = model, size = Vector3.new(len / 2 - 3, height, 1), color = wallColor,
					material = Enum.Material.Concrete, cf = cf * CFrame.new(s * (len / 4 + 1.5), 0, 0) })
			end
		else
			block({ name = "Wall", parent = model, size = Vector3.new(len, height, 1), color = wallColor,
				material = Enum.Material.Concrete, cf = cf })
		end
	end
	if roof then
		block({ name = "Roof", size = Vector3.new(size, 1, size), parent = model, color = floorColor,
			material = Enum.Material.Concrete, cf = CFrame.new(at + Vector3.new(0, height + 1.5, 0)) })
	end
	return model
end

local function skyText(at, text)
	local holder = block({ name = "SkyText", size = Vector3.new(1, 1, 1), cf = CFrame.new(at + Vector3.new(0, 70, 0)) })
	holder.Transparency = 1
	holder.CanCollide, holder.CanQuery, holder.CanTouch = false, false, false
	local bb = Instance.new("BillboardGui")
	bb.Size = UDim2.fromScale(60, 12)
	bb.LightInfluence = 0
	bb.MaxDistance = 2000
	bb.Parent = holder
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 1)
	label.Font = Enum.Font.GothamBlack
	label.TextScaled = true
	label.Text = text
	label.TextColor3 = Color3.fromRGB(255, 255, 255)
	label.TextStrokeTransparency = 0
	label.TextStrokeColor3 = Color3.fromRGB(0, 120, 255)
	label.Parent = bb
	return holder
end

local function clearBuilds()
	local f = workspace:FindFirstChild("ModMenuBuilds")
	local n = f and #f:GetChildren() or 0
	if f then f:ClearAllChildren() end
	return n
end

-- A thing the Delete Gun may take: what the menu made, or an NPC.
local function deletable(inst)
	local f = workspace:FindFirstChild("ModMenuBuilds")
	if f and inst:IsDescendantOf(f) then
		local top = inst
		while top.Parent ~= f do top = top.Parent end
		return top, "build"
	end
	local model = inst:FindFirstAncestorOfClass("Model")
	while model do
		if Registry.NPC and Registry.NPC.Of(model) then return model, "npc" end
		model = model.Parent and model.Parent:FindFirstAncestorOfClass("Model")
	end
	return nil
end

--=====================================================================
-- STRIKES AND SHOWS
--=====================================================================

local function quiet(pos, radius, damage, actor, cause)
	pcall(Glacier.Explode, pos, { radius = radius, damage = damage, effects = false, props = false,
		selfDamage = 0, cover = 0, attacker = actor, cause = cause })
end

local function fx(kind, ...)
	ModMenuAction:FireAllClients("fx", kind, ...)
end

-- Enemies of `by` near a point (NPCs and players), nearest first.
local function enemiesNear(pos, radius, by)
	local out = {}
	if Registry.NPC then
		for _, npc in ipairs(Registry.NPC.List()) do
			local at = npc.pos
			if npc.alive ~= false and typeof(at) == "Vector3" and (at - pos).Magnitude <= radius
				and not Glacier.Friendly(by, npc.model) then
				table.insert(out, { pos = at + Vector3.new(0, 2.5, 0), d = (at - pos).Magnitude })
			end
		end
	end
	for _, p in ipairs(Players:GetPlayers()) do
		if p ~= by and not Glacier.Friendly(by, p) then
			local at = positionOf(p)
			if at and (at - pos).Magnitude <= radius then table.insert(out, { pos = at, d = (at - pos).Magnitude }) end
		end
	end
	table.sort(out, function(a, b) return a.d < b.d end)
	return out
end

local function fireZone(actor, pos, seconds)
	local holder = block({ name = "Fire", size = Vector3.new(1, 1, 1), cf = CFrame.new(pos) })
	holder.Transparency = 1
	holder.CanCollide, holder.CanQuery, holder.CanTouch = false, false, false
	local fire = Instance.new("Fire")
	fire.Size, fire.Heat = 12, 14
	fire.Parent = holder
	local light = Instance.new("PointLight")
	light.Color, light.Range, light.Brightness = Color3.fromRGB(255, 140, 50), 18, 3
	light.Parent = holder
	task.spawn(function()
		local stop = os.clock() + seconds
		while os.clock() < stop and holder.Parent do
			quiet(pos, 9, 7, actor, "fire")
			task.wait(0.5)
		end
		if holder.Parent then holder:Destroy() end
	end)
end

local function kamikaze(actor, pos)
	local from = pos + Vector3.new(-90, 140, -40)
	local plane = block({ name = "Kamikaze", size = Vector3.new(8, 2, 12), color = Color3.fromRGB(70, 80, 60),
		material = Enum.Material.Metal, cf = CFrame.lookAt(from, pos) })
	plane.CanCollide = false
	local fire = Instance.new("Fire")
	fire.Parent = plane
	local tween = TweenService:Create(plane, TweenInfo.new(2.2, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
		{ CFrame = CFrame.lookAt(pos, pos + (pos - from).Unit) })
	tween:Play()
	tween.Completed:Wait()
	if plane.Parent then plane:Destroy() end
	pcall(Glacier.Explode, pos, { grade = "large", radius = 30, damage = 250, attacker = actor, cause = "kamikaze" })
end

local spinning = {}   -- [player] = true while models orbit them (clients draw it)

--=====================================================================
-- ON YOURSELF
--=====================================================================

local SELF_FLAGS = {
	InfiniteAmmo = "Infinite Ammo", InfiniteReserve = "Unlimited Reserve", InfiniteGrenades = "Infinite Equipment", NoRecoil = "No Recoil",
	NoSpread = "No Spread", RapidFire = "Rapid Fire", FullAuto = "Full Auto", SuperFire = "Super Rapid Fire", Invisible = "Invisibility", Jetpack = "Jetpack",
	NoStamina = "Unlimited Stamina", AutoRevive = "Auto Revive", Aimbot = "Aimbot", Torch = "Human Torch",
	-- Empty: the reload starts on its own, four times as fast (ReloadSpeed).
	-- AutoProne: firing drops you prone (Player/Weapons).
	AutoReload = "Auto Reload", AutoProne = "Auto Drop Shot",
}
local SELF_NUMBERS = {
	ModSpeed = { "Speed", 0.1, 10 }, JumpScale = { "Jump", 0, 10 }, GravityScale = { "Gravity", 0, 4 },
}
local BULLET_MODES = {
	explosive = "Explosive", rocket = "Rocket", nuke = "Nuke", molotov = "Molotov", lightning = "Lightning",
	magic = "Magic", teleport = "Teleport Gun", delete = "Delete Gun", model = "Spawn Model Gun",
	gravity = "Gravity Gun", npc = "NPC Spawn Gun", quake = "Earthquake Gun",
}
local LOOKS = {
	default = "Default", zombie = "Zombie", ghost = "Ghost", gold = "Gold", shadow = "Shadow",
	neon = "Neon", chrome = "Chrome",
}

local torches = {}
local function setTorch(plr, on)
	if torches[plr] then
		for _, inst in ipairs(torches[plr]) do inst:Destroy() end
		torches[plr] = nil
	end
	if not on then return end
	local puppet = Glacier.PuppetOf(plr)
	local torso = puppet and (puppet:FindFirstChild("Torso") or puppet.PrimaryPart)
	if not torso then return end
	local fire = Instance.new("Fire")
	fire.Size, fire.Heat = 7, 10
	fire.Parent = torso
	local light = Instance.new("PointLight")
	light.Color, light.Range, light.Brightness = Color3.fromRGB(255, 130, 40), 16, 2
	light.Parent = torso
	torches[plr] = { fire, light }
end

-- A look on the puppet (its parts' colour and material), clothes put aside
-- while it is on.
local looks = {}   -- [player] = { parts = { [part] = {color, material, transparency} }, clothes = {...} }
local LOOK_STYLE = {
	zombie = { color = Color3.fromRGB(90, 140, 70), material = Enum.Material.SmoothPlastic },
	ghost  = { color = Color3.fromRGB(210, 230, 255), material = Enum.Material.ForceField, transparency = 0.3 },
	gold   = { color = Color3.fromRGB(255, 196, 60), material = Enum.Material.Metal },
	shadow = { color = Color3.fromRGB(15, 15, 18), material = Enum.Material.SmoothPlastic },
	neon   = { color = Color3.fromRGB(80, 200, 255), material = Enum.Material.Neon },
	chrome = { color = Color3.fromRGB(220, 225, 235), material = Enum.Material.Foil },
}
local function setLook(plr, name)
	local was = looks[plr]
	if was then
		for part, old in pairs(was.parts) do
			if part.Parent then part.Color, part.Material, part.Transparency = old[1], old[2], old[3] end
		end
		for _, c in ipairs(was.clothes) do
			if c[1] and c[2] and c[2].Parent then c[1].Parent = c[2] end
		end
		looks[plr] = nil
	end
	local style = LOOK_STYLE[name]
	if not style then return end
	local puppet = Glacier.PuppetOf(plr)
	if not puppet then return end
	local rec = { parts = {}, clothes = {} }
	for _, d in ipairs(puppet:GetDescendants()) do
		if d:IsA("BasePart") and d.Transparency < 1 and d.Name ~= "HumanoidRootPart"
			and not d:FindFirstAncestorWhichIsA("Accessory") and not d:FindFirstAncestor("Holding") then
			rec.parts[d] = { d.Color, d.Material, d.Transparency }
			d.Color, d.Material = style.color, style.material
			if style.transparency then d.Transparency = style.transparency end
		elseif d:IsA("Shirt") or d:IsA("Pants") or d:IsA("ShirtGraphic") then
			table.insert(rec.clothes, { d, d.Parent })
		end
	end
	for _, c in ipairs(rec.clothes) do c[1].Parent = nil end
	looks[plr] = rec
end

local function onOff(v) return v and "ON" or "OFF" end

local function setSelf(plr, name, value)
	if SELF_FLAGS[name] then
		local on
		if type(value) == "boolean" then
			on = value
			Glacier.SetModifier(plr, "modmenu", name, on or nil)
		else
			on = flag(plr, name)
		end
		if name == "Torch" then setTorch(plr, on) end
		if name == "AutoReload" then Glacier.SetModifier(plr, "modmenu", "ReloadSpeed", on and 4 or nil) end
		return ("%s: %s"):format(SELF_FLAGS[name], onOff(on))
	elseif SELF_NUMBERS[name] then
		local spec = SELF_NUMBERS[name]
		local n = math.clamp(tonumber(value) or 1, spec[2], spec[3])
		Glacier.SetModifier(plr, "modmenu", name, n ~= 1 and n or nil)
		return ("%s: x%s"):format(spec[1], tostring(n))
	elseif name == "BulletMode" then
		local mode = BULLET_MODES[value] and value or nil
		plr:SetAttribute("BulletMode", mode)
		return ("Bullets: %s"):format(mode and BULLET_MODES[mode] or "Normal")
	elseif name == "BulletModel" then
		if type(value) == "string" and (MODELS[value] or propLib[value]) then plr:SetAttribute("BulletModel", value) end
		return ("Spawn Model Gun fires: %s"):format(tostring(plr:GetAttribute("BulletModel") or "crate"))
	elseif name == "BulletNPC" then
		if type(value) == "string" and #value <= 60 then plr:SetAttribute("BulletNPC", value) end
		return ("NPC Spawn Gun spawns: %s"):format(tostring(plr:GetAttribute("BulletNPC") or firstKind() or "?"))
	elseif name == "Look" then
		local look = LOOKS[value] and value or "default"
		plr:SetAttribute("ModLook", look ~= "default" and look or nil)
		setLook(plr, look)
		return ("Model: %s"):format(LOOKS[look])
	end
	return nil
end

-- One-shot things on yourself.
local botsFrozen = false
local bloodAt = {}   -- [player] = when their AI-ignores-you began
local DO = {
	-- Every NPC leaves every player be (ai_ignoreplayers), or no longer.
	aiignore = { ADMIN, function()
		local on = not Config.Values.ai_ignoreplayers
		local ok, why = Config.Set("ai_ignoreplayers", on, true)
		if not ok then return tostring(why) end
		return ("AI ignores all players: %s"):format(on and "ON" or "OFF")
	end },
	-- Every NPC's route drawn live (ai_showpaths), or no longer.
	aipaths = { ADMIN, function()
		local on = not Config.Values.ai_showpaths
		local ok, why = Config.Set("ai_showpaths", on, true)
		if not ok then return tostring(why) end
		return ("Show AI routes: %s"):format(on and "ON" or "OFF")
	end },
	clone = { VERIFIED, function(plr)
		local puppet = Glacier.PuppetOf(plr)
		if not puppet then return "You have no body" end
		local was = puppet.Archivable
		puppet.Archivable = true
		local copy = puppet:Clone()
		puppet.Archivable = was
		if not copy then return "Could not clone you" end
		for _, d in ipairs(copy:GetDescendants()) do
			if d:IsA("Script") or d:IsA("LocalScript") or d:IsA("ModuleScript") then d:Destroy()
			elseif d:IsA("BasePart") then d.Anchored = true end
		end
		copy.Name = plr.DisplayName .. "'s clone"
		copy:PivotTo(puppet:GetPivot() * CFrame.new(4, 0, 0))
		copy.Parent = buildsFolder()
		return "Cloned yourself"
	end },
	deadclone = { VERIFIED, function(plr)
		local puppet = Glacier.PuppetOf(plr)
		if not puppet then return "You have no body" end
		local was = puppet.Archivable
		puppet.Archivable = true
		local copy = puppet:Clone()
		puppet.Archivable = was
		if not copy then return "Could not clone you" end
		for _, d in ipairs(copy:GetDescendants()) do
			if d:IsA("Script") or d:IsA("LocalScript") or d:IsA("ModuleScript") then d:Destroy()
			elseif d:IsA("BasePart") then d.Anchored = true end
		end
		copy.Name = plr.DisplayName .. "'s body"
		local at = puppet:GetPivot()
		copy:PivotTo(CFrame.new(at.Position + at.LookVector * 5 - Vector3.new(0, 2, 0))
			* CFrame.Angles(math.rad(-90), math.random() * 6.28, 0))
		copy.Parent = buildsFolder()
		return "Dead clone dropped"
	end },
	sky = { VERIFIED, function(plr)
		local at = positionOf(plr)
		if at and moveTo(plr, at + Vector3.new(0, 150, 0)) then return "Sent to the sky" end
		return "Could not move you"
	end },
	giveall = { VERIFIED, function(plr)
		return ("Gave %d weapons"):format(giveAll(plr))
	end },
	random = { VERIFIED, function(plr)
		local ok, names = pcall(Glacier.WeaponNames, "weapons")
		if not ok or #names == 0 then return "No weapons" end
		local guns = {}
		for _, n in ipairs(names) do
			if gunLike(n) then table.insert(guns, n) end
		end
		if #guns == 0 then guns = names end
		local given, what = swapIn(plr, guns[math.random(1, #guns)])
		return given and ("Random weapon: %s"):format(what) or what
	end },
	drop = { VERIFIED, function(plr)
		local ok, what = dropHeld(plr)
		return ok and ("Dropped: %s"):format(what) or what
	end },
	-- A platform at your feet (Multiplayer Mods: Platform Spawner).
	platform = { VERIFIED, function(plr)
		local at = positionOf(plr)
		if not at then return "You have no body" end
		local made = spawnModel(plr, "platform", at - Vector3.new(0, 3.6, 0), Vector3.yAxis)
		return made and "Platform under you" or "Could not make one"
	end },
	-- Every NPC stands still until let go (the engine's stun that never
	-- wears off), or let go.
	freezebots = { ADMIN, function()
		botsFrozen = not botsFrozen
		local okL, list = pcall(Glacier.NPCs)
		for _, info in ipairs(okL and list or {}) do
			if info.model then pcall(Glacier.StunNPC, info.model, botsFrozen and 1e6 or 0) end
		end
		workspace:SetAttribute("ModMenuBotsFrozen", botsFrozen or nil)
		return ("NPCs frozen: %s"):format(onOff(botsFrozen))
	end },
	-- ZOMBIE BLOOD, any mode: no NPC goes for you for 30 seconds.
	aiblood = { VERIFIED, function(plr)
		Glacier.SetModifier(plr, "modmenu_blood", "NPCIgnore", true)
		local stamp = os.clock()
		bloodAt[plr] = stamp
		task.delay(30, function()
			if bloodAt[plr] ~= stamp then return end
			bloodAt[plr] = nil
			if plr.Parent then Glacier.SetModifier(plr, "modmenu_blood", "NPCIgnore", nil) end
		end)
		return "The AI leaves you be for 30 seconds"
	end },
	spin = { VIP, function(plr)
		spinning[plr] = not spinning[plr] or nil
		fx("orbit", plr.UserId, spinning[plr] == true)
		return ("Spinning models: %s"):format(onOff(spinning[plr]))
	end },
}

--=====================================================================
-- THE WORLD, MORE
--=====================================================================

WORLD.artillery = { VIP, function(actor, pos)
	for i = 1, 10 do
		task.delay(0.35 * i + math.random() * 0.2, function()
			local off = Vector3.new(math.random(-28, 28), 0, math.random(-28, 28))
			pcall(Glacier.Explode, pos + off, { grade = "medium", attacker = actor, cause = "artillery" })
		end)
	end
	return "Artillery incoming"
end }
WORLD.rainexplode = { VIP, function(actor)
	task.spawn(function()
		local stop = os.clock() + 8
		while os.clock() < stop do
			local at = positionOf(actor)
			if at then
				local off = Vector3.new(math.random(-45, 45), 0, math.random(-45, 45))
				if off.Magnitude > 10 then
					pcall(Glacier.Explode, at + off, { grade = "small", attacker = actor, cause = "rain" })
				end
			end
			task.wait(0.25)
		end
	end)
	return "Raining explosions"
end }
WORLD.earthquake = { VIP, function()
	ModMenuAction:FireAllClients("shake", 6)
	return "Earthquake"
end }
WORLD.fireworks = { VIP, function(_, pos)
	fx("fireworks", pos)
	return "Fireworks"
end }
WORLD.blood = { VIP, function(_, pos)
	fx("blood", pos)
	return "Blood fountain"
end }
WORLD.napalm = { VIP, function(actor, pos)
	local from = positionOf(actor) or pos
	local dir = Vector3.new(pos.X - from.X, 0, pos.Z - from.Z)
	dir = dir.Magnitude > 1e-3 and dir.Unit or Vector3.new(0, 0, -1)
	for i = 0, 7 do
		task.delay(i * 0.15, function()
			local at = pos + dir * (i * 7 - 20)
			pcall(Glacier.Explode, at, { grade = "small", attacker = actor, cause = "napalm" })
			fireZone(actor, at, 6)
		end)
	end
	return "Napalm strike"
end }
WORLD.kamikaze = { VIP, function(actor, pos)
	task.spawn(kamikaze, actor, pos)
	return "Kamikaze plane inbound"
end }
WORLD.npcstrike = { VIP, function(actor, pos, kind)
	kind = (type(kind) == "string" and kind ~= "") and kind or firstKind()
	if not kind then return "There are no NPC kinds" end
	local n = 0
	for i = 1, 4 do
		local a = i / 4 * math.pi * 2
		if pcall(Glacier.SpawnNPC, kind, CFrame.new(pos + Vector3.new(math.cos(a) * 6, 2, math.sin(a) * 6))) then n += 1 end
	end
	return ("%d %s dropped in"):format(n, kind)
end }
WORLD.stairway = { VIP, function(_, pos)
	stairway(pos)
	return "Stairway to heaven"
end }
WORLD.skybase = { VIP, function(actor, pos)
	local at = pos + Vector3.new(0, 180, 0)
	room(at, 30, 8, false, "Skybase", false)
	moveTo(actor, at + Vector3.new(0, 4, 0))
	return "Welcome to your skybase"
end }
WORLD.bunker = { VIP, function(_, pos)
	room(pos, 22, 10, true, "Bunker", true)
	return "Bunker built"
end }
WORLD.skytext = { VIP, function(actor, pos, text)
	text = type(text) == "string" and text:sub(1, 40) or actor.DisplayName
	skyText(pos, text)
	return "Sky text up"
end }
WORLD.model = { VIP, function(actor, pos, kind)
	if type(kind) ~= "string" then return "No such model" end
	local made = spawnModel(actor, kind, pos, Vector3.yAxis)
	return made and ("Spawned: %s"):format(made.Name) or ("No prop %s in any pack"):format(kind)
end }
-- Every NPC put down where you aim (Lobby > Bots).
WORLD.bringbots = { ADMIN, function(_, pos)
	local okL, list = pcall(Glacier.NPCs)
	local n = 0
	for _, info in ipairs(okL and list or {}) do
		local off = Vector3.new(math.random(-8, 8), 0, math.random(-8, 8))
		local okT, moved = pcall(Glacier.TeleportNPC, info.model, pos + off)
		if okT and moved then n += 1 end
	end
	return ("%d NPCs brought"):format(n)
end }
-- A CARE PACKAGE: a crate falls where you aim, a gun lying on it.
WORLD.carepackage = { VIP, function(actor, pos)
	local crate = spawnModel(actor, "crate", pos + Vector3.new(0, 40, 0), Vector3.yAxis)
	if crate then
		for _, d in ipairs(crate:IsA("BasePart") and { crate } or crate:GetDescendants()) do
			if d:IsA("BasePart") then d.Anchored = false end
		end
	end
	local okN, names = pcall(Glacier.WeaponNames, "weapons")
	local guns = {}
	for _, n in ipairs(okN and names or {}) do
		if gunLike(n) then table.insert(guns, n) end
	end
	local drops = Registry.Drops
	if #guns > 0 and drops and drops.Spawn then
		task.delay(1.6, function()
			pcall(drops.Spawn, guns[math.random(1, #guns)], pos + Vector3.new(0, 6, 0))
		end)
	end
	return "Care package inbound"
end }
WORLD.clearbuilds = { VIP, function()
	return ("Deleted %d spawned things"):format(clearBuilds())
end }

--=====================================================================
-- BULLETS
--=====================================================================
-- What a player's shots do besides hit (BulletMode), on the server, where
-- each accepted shot lands (WeaponServer.Shot, then a ray to find it).

local bulletAt = {}   -- [player] = os.clock() of the last one acted on
local BULLET_GAP = { explosive = 0.08, rocket = 0.2, nuke = 0.8, molotov = 0.3, lightning = 0.2, magic = 0.05,
	teleport = 0.3, delete = 0.1, model = 0.2, gravity = 0.05, npc = 0.5, quake = 0.35 }

local BULLETS = {
	explosive = function(p, at, normal)
		pcall(Glacier.Explode, at, { grade = "small", normal = normal, attacker = p, cause = "explosive rounds" })
	end,
	rocket = function(p, at, normal)
		pcall(Glacier.Explode, at, { grade = "medium", normal = normal, attacker = p, cause = "rocket rounds" })
	end,
	nuke = function(p, at)
		WORLD.nuke[2](p, at)
	end,
	molotov = function(p, at)
		fireZone(p, at, 6)
	end,
	lightning = function(p, at, _, _, _, origin)
		local points = { origin }
		for i, b in ipairs(enemiesNear(at, 35, p)) do
			if i > 4 then break end
			quiet(b.pos, 4, 70, p, "lightning")
			table.insert(points, b.pos)
		end
		if #points == 1 then table.insert(points, at) end
		fx("lightning", points)
	end,
	magic = function(p, at, _, _, _, origin)
		local b = enemiesNear(at, 60, p)[1]
		if not b then return end
		quiet(b.pos, 3, 60, p, "magic bullet")
		fx("lightning", { origin, b.pos })
	end,
	teleport = function(p, at, normal)
		moveTo(p, at + normal * 3 + Vector3.new(0, 1, 0))
	end,
	delete = function(p, _, _, result)
		local inst = result and result.Instance
		if not inst then return end
		local top, kind = deletable(inst)
		if kind == "npc" then
			pcall(Registry.NPC.Despawn, top)
		elseif top then
			top:Destroy()
		else
			tell(p, "The Delete Gun only takes what the menu spawned, and NPCs.", true)
		end
	end,
	model = function(p, at, normal)
		spawnModel(p, p:GetAttribute("BulletModel") or "crate", at, normal)
	end,
	gravity = function(_, at, _, result, dir)
		local inst = result and result.Instance
		if inst and inst:IsA("BasePart") and not inst.Anchored then
			inst:ApplyImpulse((dir + Vector3.new(0, 0.35, 0)) * inst.AssemblyMass * 140)
		end
	end,
	npc = function(p, at, normal)
		local kind = p:GetAttribute("BulletNPC") or firstKind()
		if kind then pcall(Glacier.SpawnNPC, kind, CFrame.new(at + normal * 3)) end
	end,
	-- The ground shakes for everyone near where it lands (harder nearer).
	quake = function(_, at)
		fx("blood", at)
		for _, other in ipairs(Players:GetPlayers()) do
			local pos = positionOf(other)
			local d = pos and (pos - at).Magnitude
			if d and d < 90 then
				ModMenuAction:FireClient(other, "shake", math.clamp(4 * (1 - d / 90), 0.6, 4))
			end
		end
	end,
}

local function onShot(p, origin, hitPos)
	if not (p and p.Parent) or not enabled(p) then return end
	local mode = p:GetAttribute("BulletMode")
	local act = type(mode) == "string" and BULLETS[mode]
	if not act or typeof(origin) ~= "Vector3" or typeof(hitPos) ~= "Vector3" then return end
	local now = os.clock()
	if now - (bulletAt[p] or 0) < (BULLET_GAP[mode] or 0.1) then return end
	bulletAt[p] = now
	local dir = hitPos - origin
	if dir.Magnitude < 1e-3 then return end
	dir = dir.Unit
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local skip = {}
	local puppet = Glacier.PuppetOf(p)
	if puppet then table.insert(skip, puppet) end
	local okRaw, raw = pcall(Glacier.RawBody, p)
	if okRaw and raw then table.insert(skip, raw) end
	for _, name in ipairs({ "BulletFX", "WeaponDrops" }) do
		local f = workspace:FindFirstChild(name)
		if f then table.insert(skip, f) end
	end
	params.FilterDescendantsInstances = skip
	local result = workspace:Raycast(origin, dir * 3000, params)
	local at = result and result.Position or (origin + dir * 300)
	local normal = result and result.Normal or -dir
	local ok, err = pcall(act, p, at, normal, result, dir, origin)
	if not ok then warn("[ModMenu] bullet mode " .. tostring(mode) .. ": " .. tostring(err)) end
end

task.spawn(function()
	for _ = 1, 120 do
		local ws = Registry.WeaponServer
		if ws and ws.Shot then
			ws.Shot:Connect(onShot)
			return
		end
		task.wait(0.5)
	end
	warn("[ModMenu] no WeaponServer.Shot: bullet modes are off")
end)

--=====================================================================
-- RESPAWNS, DEATHS AND LEAVING
--=====================================================================

task.spawn(function()
	local spawned = (ReplicatedStorage:FindFirstChild("GlacierRemotes") or ReplicatedStorage):WaitForChild("OnPlayerSpawned", 60)
	if spawned then
		spawned.Event:Connect(function(plr)
			if typeof(plr) ~= "Instance" or not plr:IsA("Player") then return end
			task.delay(0.3, function()
				if plr:GetAttribute("Torch") == true then setTorch(plr, true) end
				local look = plr:GetAttribute("ModLook")
				looks[plr] = nil
				if type(look) == "string" then setLook(plr, look) end
			end)
		end)
	end
	local killed = (ReplicatedStorage:FindFirstChild("GlacierRemotes") or ReplicatedStorage):WaitForChild("OnPlayerKilled", 60)
	if killed then
		killed.Event:Connect(function(victim)
			if typeof(victim) ~= "Instance" or not victim:IsA("Player") then return end
			if victim:GetAttribute("AutoRevive") ~= true or not enabled(victim) then return end
			local where = positionOf(victim)
			task.delay(1.5, function()
				if not victim.Parent then return end
				pcall(Glacier.Respawn, victim)
				if where then
					task.delay(0.4, function() moveTo(victim, where + Vector3.new(0, 3, 0)) end)
				end
				tell(victim, "Auto Revive: back up")
			end)
		end)
	end
end)

--=====================================================================
-- THE LOBBY
--=====================================================================

local lobby = { antijoin = false, lockmenu = false }

Players.PlayerAdded:Connect(function(plr)
	if lobby.antijoin and not listedAdmin(plr) and plr.UserId ~= game.PrivateServerOwnerId then
		plr:Kick("This lobby is locked (anti-join).")
	end
end)

-- The gamemodes there are, for the menu's Game Modes page.
task.spawn(function()
	local folder = script.Parent:WaitForChild("Gamemode", 30)
	if not folder then return end
	local function publish()
		local names = {}
		for _, m in ipairs(folder:GetChildren()) do
			if m:IsA("ModuleScript") then table.insert(names, m.Name) end
		end
		table.sort(names)
		workspace:SetAttribute("GlacierGamemodes", table.concat(names, ","))
	end
	publish()
	folder.ChildAdded:Connect(publish)
	folder.ChildRemoved:Connect(publish)
end)

local LOBBY = {
	antijoin = { COHOST, function()
		lobby.antijoin = not lobby.antijoin
		workspace:SetAttribute("ModMenuAntiJoin", lobby.antijoin or nil)
		return ("Anti-Join: %s"):format(onOff(lobby.antijoin))
	end },
	lockmenu = { HOST, function()
		lobby.lockmenu = not lobby.lockmenu
		workspace:SetAttribute("ModMenuLocked", lobby.lockmenu or nil)
		return ("Menu locked for others: %s"):format(onOff(lobby.lockmenu))
	end },
	pause = { ADMIN, function(actor)
		local paused = workspace:GetAttribute("ModMenuPaused")
		if paused then
			workspace:SetAttribute("ModMenuPaused", nil)
			Config.Exec("host_timescale " .. tostring(paused), ctxFor(actor))
			return "Game resumed"
		end
		local now = tonumber(Config.Get("host_timescale")) or 1
		workspace:SetAttribute("ModMenuPaused", now)
		Config.Exec("host_timescale 0", ctxFor(actor))
		return "Game paused"
	end },
	restartmap = { ADMIN, function(actor)
		local ok, map = pcall(Glacier.CurrentMap)
		if not ok or not map then return "No map is loaded" end
		Config.Exec("changelevel " .. tostring(map), ctxFor(actor))
		return "Restarting the map"
	end },
	endgame = { ADMIN, function(actor)
		Config.Exec("gamemode_restart", ctxFor(actor))
		return "Game ended: the gamemode starts over"
	end },
}

--=====================================================================
-- THE REMOTE
--=====================================================================

local last = {}

ModMenuAction.OnServerEvent:Connect(function(plr, action, a, b, c)
	if not enabled(plr) then return tell(plr, "The mod menu is off (sv_cheats 1, sv_modmenu 1).", true) end
	if levelOf(plr) < VERIFIED then return tell(plr, "You are not verified.", true) end
	if lobby.lockmenu and plr ~= host then return tell(plr, "The host has locked the menu.", true) end
	local now = os.clock()
	if now - (last[plr] or 0) < 0.08 then return end
	last[plr] = now

	if action == "run" and type(a) == "string" and #a <= 200 then
		runLine(plr, a)

	elseif action == "infammo" then
		tell(plr, ("Infinite Ammo: %s"):format(flag(plr, "InfiniteAmmo") and "ON" or "OFF"))

	elseif action == "self" and type(a) == "string" then
		local message = setSelf(plr, a, b)
		if message then tell(plr, message) end

	elseif action == "give" and type(a) == "string" and #a <= 80 then
		-- Into your hands, swapping the gun you hold (swapIn).
		if levelOf(plr) < VERIFIED then return tell(plr, "That needs Verified.", true) end
		local ok, what = swapIn(plr, a)
		-- b: upgraded, as the weapon lab's upgrade mod makes it.
		if ok and b == true then Config.Exec(("wedit_mod upgrade on %s"):format(a), ctxFor(plr)) end
		tell(plr, ok and ("Given: %s%s"):format(what, b == true and " (upgraded)" or "") or what, not ok)

	elseif action == "do" and type(a) == "string" then
		local op = DO[a]
		if not op then return end
		if levelOf(plr) < op[1] then return tell(plr, ("That needs %s."):format(LEVEL_NAMES[op[1]]), true) end
		local ok, message = pcall(op[2], plr)
		if not ok then return tell(plr, tostring(message), true) end
		if message then tell(plr, message) end

	elseif action == "message" and type(a) == "string" and type(b) == "string" then
		if levelOf(plr) < VIP then return tell(plr, "Messages need VIP.", true) end
		local text = b:sub(1, 140)
		local okFilter, filtered = pcall(function()
			local result = game:GetService("TextService"):FilterStringAsync(text, plr.UserId)
			return result:GetNonChatStringForBroadcastAsync()
		end)
		if okFilter and type(filtered) == "string" then text = filtered end
		ModMenuAction:FireAllClients("message", a, text, plr.DisplayName)

	elseif action == "sound" and type(a) == "string" then
		if levelOf(plr) < VIP then return tell(plr, "Sounds need VIP.", true) end
		ModMenuAction:FireAllClients("sound", a:sub(1, 64))

	elseif action == "gamemode" and type(a) == "string" then
		if levelOf(plr) < ADMIN then return tell(plr, "Game modes need Admin.", true) end
		Config.Exec("gamemode " .. a:gsub("%s", ""), ctxFor(plr))

	elseif action == "lobby" and type(a) == "string" then
		local op = LOBBY[a]
		if not op then return end
		if levelOf(plr) < op[1] then return tell(plr, ("That needs %s."):format(LEVEL_NAMES[op[1]]), true) end
		local ok, message = pcall(op[2], plr)
		if not ok then return tell(plr, tostring(message), true) end
		if message then tell(plr, message) end

	elseif action == "allaccess" then
		local level = math.floor(tonumber(a) or -1)
		if level < 0 or level > VIP then return end
		if levelOf(plr) < ADMIN then return tell(plr, "That needs Admin.", true) end
		local n = 0
		for _, target in ipairs(Players:GetPlayers()) do
			if target ~= plr and target ~= host and levelOf(target) < levelOf(plr) then
				granted[target.UserId] = level
				n += 1
				ModMenuAction:FireClient(target, "access", level, plr.DisplayName)
			end
		end
		refreshLevels()
		tell(plr, ("%d player%s now %s"):format(n, n == 1 and "" or "s", LEVEL_NAMES[level]))

	elseif action == "kickall" then
		if levelOf(plr) < COHOST then return tell(plr, "That needs Co-Host.", true) end
		local n = 0
		for _, target in ipairs(Players:GetPlayers()) do
			if target ~= plr and levelOf(target) < levelOf(plr) then
				target:Kick(("Kicked by %s."):format(plr.DisplayName))
				n += 1
			end
		end
		tell(plr, ("Kicked %d"):format(n))

	elseif action == "player" and type(b) == "string" then
		local target = Players:GetPlayerByUserId(tonumber(a) or 0)
		if not target then return tell(plr, "They left.", true) end
		if b == "access" then return setAccess(plr, target, c) end
		local op = OPS[b]
		if not op then return end
		if levelOf(plr) < op[1] then return tell(plr, ("That needs %s."):format(LEVEL_NAMES[op[1]]), true) end
		if target ~= plr and levelOf(target) >= levelOf(plr) and b ~= "goto" then
			return tell(plr, ("%s is %s: you cannot do that to them."):format(target.DisplayName,
				LEVEL_NAMES[levelOf(target)]), true)
		end
		local ok, message = pcall(op[2], plr, target, c)
		if not ok then return tell(plr, tostring(message), true) end
		if message then tell(plr, message) end

	elseif action == "all" and type(a) == "string" then
		local op = OPS[a]
		if not op or a == "kick" or a == "makehost" then return end
		if levelOf(plr) < math.max(op[1], ADMIN) then return tell(plr, "That needs Admin.", true) end
		local n = 0
		for _, target in ipairs(Players:GetPlayers()) do
			if target ~= plr and levelOf(target) < levelOf(plr) then
				if pcall(op[2], plr, target, b) then n += 1 end
			end
		end
		tell(plr, ("%s: %d player%s"):format(a, n, n == 1 and "" or "s"))

	elseif action == "gun" and (a == "camo" or a == "attach") then
		-- THE GUN IN THEIR HANDS: a camo, or an attachment in a slot, put on
		-- whatever the mode allows and whatever its level (a mod's say) --
		-- but only what is for them (OnlyFor: the engine's examples).
		if levelOf(plr) < VERIFIED then return tell(plr, "That needs Verified.", true) end
		local smith = Registry.Gunsmith
		if not smith then return tell(plr, "The gunsmith isn't running.", true) end
		local Gunsmith = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("Gunsmith"))
		local OnlyFor = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("OnlyFor"))
		local name = (type(b) == "string" and b ~= "") and b or false
		local class, why
		if a == "camo" then
			if name then
				local cm = Gunsmith.Camo(name)
				if not (cm and OnlyFor.Allows(plr, cm.def)) then return tell(plr, ("There is no camo called %s."):format(name), true) end
			end
			class, why = smith.Set(plr, nil, {}, name, true)
			if class then tell(plr, name and ("Camo: " .. name) or "Camo off") end
		else
			local slot = type(c) == "string" and c or nil
			if not (slot and Gunsmith.POINT[slot]) then return tell(plr, "Which slot?", true) end
			if name then
				local at = Gunsmith.Attachment(name)
				if not (at and OnlyFor.Allows(plr, at.def)) then return tell(plr, ("There is no attachment called %s."):format(name), true) end
			end
			class, why = smith.Set(plr, nil, { [slot] = name }, nil, true)
			if class then tell(plr, name and ("On: " .. name) or (Gunsmith.SLOT_LABEL[slot] .. " off")) end
		end
		if not class then tell(plr, tostring(why or "That can't go on it"), true) end

	elseif action == "world" and type(a) == "string" then
		local op = WORLD[a]
		if not op then return end
		if levelOf(plr) < op[1] then return tell(plr, ("That needs %s."):format(LEVEL_NAMES[op[1]]), true) end
		local pos = typeof(b) == "Vector3" and b or positionOf(plr)
		if not pos then return end
		local ok, message = pcall(op[2], plr, pos, c)
		if not ok then return tell(plr, tostring(message), true) end
		if message then tell(plr, message) end
	end
end)

Players.PlayerRemoving:Connect(function(plr)
	last[plr], bulletAt[plr], torches[plr], looks[plr] = nil, nil, nil, nil
	if spinning[plr] then
		spinning[plr] = nil
		fx("orbit", plr.UserId, false)
	end
end)

--=====================================================================
-- COMMANDS
--=====================================================================

Config.Command("host", {
	args = {},
	flag = Config.FCVAR.REPLICATED,
	help = "who the host is, and everyone's mod menu level",
	run = function(ctx)
		local lines = { ("host: %s"):format(host and host.Name or "(nobody)") }
		for _, p in ipairs(Players:GetPlayers()) do
			table.insert(lines, ("  %-20s %s"):format(p.Name, LEVEL_NAMES[levelOf(p)] or "?"))
		end
		if ctx and ctx.reply then ctx.reply(table.concat(lines, "\n")) end
		return true
	end,
})

Config.Command("menu_access", {
	args = { "string", "number" },
	flag = Config.FCVAR.REPLICATED + Config.FCVAR.CHEAT,
	help = "set a player's mod menu level: menu_access <player> <0 none .. 4 co-host>",
	run = function(ctx, who, level)
		local target, why = Config.ResolvePlayer(who)
		if not target then return false, why end
		granted[target.UserId] = math.clamp(math.floor(level), 0, COHOST)
		refreshLevels()
		if ctx and ctx.reply then
			ctx.reply(("%s is now %s"):format(target.Name, LEVEL_NAMES[levelOf(target)]))
		end
		ModMenuAction:FireClient(target, "access", levelOf(target), "the console")
		return true
	end,
})
