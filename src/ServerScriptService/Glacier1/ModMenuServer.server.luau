-- Script: ModMenuServer
-- Parent: Glacier1
--
-- THE HOST, AND WHO THE MOD MENU IS FOR.
--
-- THE HOST is the one player a session belongs to, as the lobby host did in
-- the console shooters: the private server's owner when they are here, else
-- the listed admin who has been here longest, else (in Studio) the first
-- player in. When the host leaves, the next one by the same rule takes over.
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
-- only for what their level allows. Needs sv_cheats 1 and sv_modmenu 1.

local Players           = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService        = game:GetService("RunService")
local Lighting          = game:GetService("Lighting")

local Config   = require(ReplicatedStorage:WaitForChild("Config"))
local Glacier  = require(ReplicatedStorage:WaitForChild("Glacier"))
local Registry = require(script.Parent:WaitForChild("Registry"))

local LEVEL_NAMES = { [0] = "Unverified", "Verified", "VIP", "Admin", "Co-Host", "Host" }
local HOST, COHOST, ADMIN, VIP, VERIFIED = 5, 4, 3, 2, 1

local ModMenuAction = Glacier.EnsureRemote("ModMenuAction")

local function truthy(v) return v == true or v == 1 or v == "1" end
local function enabled() return truthy(Config.Get("sv_cheats")) and truthy(Config.Get("sv_modmenu")) end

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
	if RunService:IsStudio() then
		for _, p in ipairs(Players:GetPlayers()) do
			if (joinedAt[p] or 0) < bestAt then best, bestAt = p, joinedAt[p] or 0 end
		end
	end
	return best
end

local function baseLevel(plr)
	if plr == host then return HOST end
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

Registry.Host = {
	Get = function() return host end,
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
	npc_create = VIP, npc_kill = VIP, npc_clear = VIP, vehicle_spawn = VIP,
	host_timescale = VIP, timescale = VIP, sv_gravity = VIP, sv_maxspeed = VIP, sv_jump_impulse = VIP,
	light_preset = ADMIN, changelevel = ADMIN, cleardrops = ADMIN, mp_restartgame = ADMIN,
}

-- Lines that may name someone else after the command: only Admin and up.
local TARGETS_AT = { god = 2, buddha = 2, kill = 2, respawn = 2, heal = 3 }

local function ctxFor(plr)
	return {
		player = plr, admin = true, source = "modmenu", forceOverride = true,
		reply = function(text, isError) tell(plr, text, isError) end,
	}
end

local function runLine(plr, line)
	local tokens = {}
	for t in string.gmatch(line, "%S+") do table.insert(tokens, t) end
	local verb = tokens[1]
	local need = verb and COMMAND_LEVEL[verb]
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

local function flag(plr, attribute)
	local on = not (plr:GetAttribute(attribute) == true)
	plr:SetAttribute(attribute, on)
	return on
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
	infammo = { ADMIN, function(_, t)
		return ("%s infinite ammo: %s"):format(t.DisplayName, flag(t, "InfiniteAmmo") and "ON" or "OFF")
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
		local ok = pcall(Glacier.GiveWeapon, t, arg)
		return ok and ("Gave %s to %s"):format(arg, t.DisplayName) or ("Could not give %s"):format(arg)
	end },
	strip = { ADMIN, function(_, t)
		for slot = 1, 10 do pcall(Glacier.ClearSlot, t, slot) end
		pcall(Glacier.PushInventory, t)
		return ("%s's weapons taken"):format(t.DisplayName)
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
-- THE REMOTE
--=====================================================================

local last = {}

ModMenuAction.OnServerEvent:Connect(function(plr, action, a, b, c)
	if not enabled() then return tell(plr, "The mod menu is off (sv_cheats 1, sv_modmenu 1).", true) end
	if levelOf(plr) < VERIFIED then return tell(plr, "You are not verified.", true) end
	local now = os.clock()
	if now - (last[plr] or 0) < 0.08 then return end
	last[plr] = now

	if action == "run" and type(a) == "string" and #a <= 200 then
		runLine(plr, a)

	elseif action == "infammo" then
		tell(plr, ("Infinite Ammo: %s"):format(flag(plr, "InfiniteAmmo") and "ON" or "OFF"))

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

	elseif action == "world" and type(a) == "string" then
		local op = WORLD[a]
		if not op then return end
		if levelOf(plr) < op[1] then return tell(plr, ("That needs %s."):format(LEVEL_NAMES[op[1]]), true) end
		local pos = typeof(b) == "Vector3" and b or positionOf(plr)
		if not pos then return end
		local ok, message = pcall(op[2], plr, pos)
		if not ok then return tell(plr, tostring(message), true) end
		if message then tell(plr, message) end
	end
end)

Players.PlayerRemoving:Connect(function(plr) last[plr] = nil end)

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
