-- Glacier1 Server script, MAIN MANAGER
-- Place in ServerScriptService
--
-- RawBody/Puppet creation and destruction live in the PlayerLifecycleServer
-- child script. Map load/clear lives in the MapServer child script.

-- The engine arrives by Rojo build, already where it belongs; content
-- (weapons, items, maps) arrives in packs, installed by PackServer. The old
-- Injection folder, which carried both inside this script, is gone.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

script.Parent = game.ServerScriptService

local Config = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("Config"))
local FCVAR = Config.FCVAR

local OnPlayerJoined = Instance.new("BindableEvent", ReplicatedStorage:WaitForChild("GlacierRemotes"))
OnPlayerJoined.Name = "OnPlayerJoined"

Players.PlayerAdded:Connect(function(plr)
	OnPlayerJoined:Fire(plr)
end)

local function ensurePlayers() -- make sure they have the *Player* script.
	local endpoint = 'PlayerGui'
	for _, plr in pairs(Players:GetChildren()) do
		local pscript = plr[endpoint]:FindFirstChild("Player")
		if not pscript then
			pscript = script:WaitForChild("Player", 5):Clone()
			pscript:SetAttribute("Glacier", true)   -- the engine's own (scope_debug lists the rest)
			pscript.Parent = plr[endpoint]
		end

		local console = plr.PlayerGui:FindFirstChild("Console")
		if not console then
			console = script.Console:Clone()
			console:SetAttribute("Glacier", true)
			console.Parent = plr.PlayerGui
		end

		local menu = plr.PlayerGui:FindFirstChild("menu")
		if not menu then
			menu = script.menu:Clone()
			menu:SetAttribute("Glacier", true)
			menu.Parent = plr.PlayerGui
		end

		local fx = plr.PlayerGui:FindFirstChild("fx")
		if not fx then
			fx = script.fx:Clone()
			fx:SetAttribute("Glacier", true)
			fx.Parent = plr.PlayerGui
		end
	end
end

task.spawn(function()
	while true do
		task.wait(1)
		ensurePlayers()
	end
end)

--=====================================================================
-- REMOTES
--=====================================================================

-- Find-or-create: PlayerLifecycleServer also uses ConsoleLog, and start order
-- between the two scripts isn't guaranteed.
local ConsoleLog = (ReplicatedStorage:FindFirstChild("GlacierRemotes") or ReplicatedStorage):FindFirstChild("ConsoleLog")
if not ConsoleLog then
	ConsoleLog = Instance.new("RemoteEvent")
	ConsoleLog.Name = "ConsoleLog"
	ConsoleLog.Parent = ReplicatedStorage:WaitForChild("GlacierRemotes")
end

local SoundReceiver = Instance.new("RemoteEvent")
SoundReceiver.Name = "SoundReceiver"
SoundReceiver.Parent = ReplicatedStorage:WaitForChild("GlacierRemotes")

local PuppetSyncEvent = Instance.new("UnreliableRemoteEvent")
PuppetSyncEvent.Name = "PuppetSync"
PuppetSyncEvent.Parent = ReplicatedStorage:WaitForChild("GlacierRemotes")

-- PASSED ON THIRTY TIMES A SECOND, not each time it comes: everyone draws the
-- others from what came in the last tenth of a second (cl_interp), so more made
-- nobody smoother, and each one goes to everybody. The server's own copy, and
-- where shots are judged from (WeaponServer), still take every one. The limbs'
-- places (POSE) are the server's alone.
local BodyDetail = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("BodyDetail"))
local UpsideDown = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("UpsideDown"))
local RELAY_RATE = 30
local relayPace = setmetatable({}, { __mode = "k" })   -- [Player] = its stream's

PuppetSyncEvent.OnServerEvent:Connect(function(plr, packet)
	if type(packet) ~= "table" then return end
	-- (Nobody is upside down but whom the server has turned over: UpsideDown.)
	if typeof(packet.CFRAME) == "CFrame" then packet.CFRAME, packet.BOX = UpsideDown.Righted(plr, packet) end
	local ID = plr.UserId
	local Body = workspace:FindFirstChild(ID .. "RawBody")
	if not Body then
		warn("Body Doesnt Exist ~PuppetSyncEvent")
		return
	end

	local Puppet = Body:FindFirstChild("Puppet")
	if Puppet and Puppet.PrimaryPart and typeof(packet.CFRAME) == "CFrame" then
		Puppet.PrimaryPart.CFrame = packet.CFRAME
	end

	if #game:GetService("Players"):GetPlayers() < 2 then return end   -- (nobody to tell)
	local pace = relayPace[plr]
	if not pace then
		pace = {}
		relayPace[plr] = pace
	end
	if not BodyDetail.Pace(pace, os.clock(), RELAY_RATE) then return end
	if packet.POSE ~= nil then
		packet = table.clone(packet)
		packet.POSE = nil
	end
	PuppetSyncEvent:FireAllClients(plr, packet)
end)

local AnimationSyncEvent = Instance.new("RemoteEvent")
AnimationSyncEvent.Name = "AnimationSync"
AnimationSyncEvent.Parent = ReplicatedStorage:WaitForChild("GlacierRemotes")

AnimationSyncEvent.OnServerEvent:Connect(function(plr, packet)
	if type(packet) ~= "table" then return end
	AnimationSyncEvent:FireAllClients(plr, packet)
end)

--=====================================================================
-- CONFIG REPLICATION
--=====================================================================
-- Two directions:
--   server -> client : ConfigSync:FireClient(plr, key, value)  (single write)
--                      ConfigSync:FireClient(plr, snapshotTbl) (full pull)
--   client -> server : ConfigSync:FireServer()                 (request pull)
--
-- The client applies with forceOverride, because the server is authoritative
-- and the client's own permission checks would reject REPLICATED/CHEAT writes.

local ConfigSync = (ReplicatedStorage:FindFirstChild("GlacierRemotes") or ReplicatedStorage):FindFirstChild("ConfigSync")
if not ConfigSync then
	ConfigSync = Instance.new("RemoteEvent")
	ConfigSync.Name = "ConfigSync"
	ConfigSync.Parent = ReplicatedStorage:WaitForChild("GlacierRemotes")
end
-- Force-push a console line to every client. Distinct from ConfigSync, which
-- only carries REPLICATED/CHEAT cvars: this carries whatever an admin typed,
-- including pure-CLIENT cvars and client-side commands, and the receiver
-- applies it with forceOverride.
local ConsoleBroadcast = Instance.new("RemoteEvent")
ConsoleBroadcast.Name = "ConsoleBroadcast"
ConsoleBroadcast.Parent = ReplicatedStorage:WaitForChild("GlacierRemotes")
-- Pure-CLIENT cvars (crosshair, viewmodel, bob) stay local; stomping those
-- would wipe a player's personal settings every time the server touched one.
local function shouldReplicate(key)
	return Config.HasFlag(key, FCVAR.REPLICATED) or Config.HasFlag(key, FCVAR.CHEAT)
end

Config.OnServerVarChanged = function(key, value)
	if shouldReplicate(key) then
		ConfigSync:FireAllClients(key, value)
	end
end

local lastPull = {}   -- [player] = os.clock(); cheap flood guard on the snapshot

ConfigSync.OnServerEvent:Connect(function(plr)
	local now = os.clock()
	if lastPull[plr] and now - lastPull[plr] < 1 then return end
	lastPull[plr] = now

	local snapshot = {}
	for key, value in pairs(Config.Values) do
		if shouldReplicate(key) then snapshot[key] = value end
	end
	ConfigSync:FireClient(plr, snapshot)
end)

Players.PlayerRemoving:Connect(function(plr) lastPull[plr] = nil end)

-- Server-to-server cvar writes. Any other server script can do
--   ReplicatedStorage.GlacierRemotes.ConfigSet:Fire("mp_freezetime", 3)
-- and it replicates to everyone via OnServerVarChanged above. Safe to leave in
-- ReplicatedStorage: BindableEvents never cross the network boundary, so a
-- client firing this only reaches client-side listeners (there are none).
local ConfigSet = Instance.new("BindableEvent")
ConfigSet.Name = "ConfigSet"
ConfigSet.Parent = ReplicatedStorage:WaitForChild("GlacierRemotes")

ConfigSet.Event:Connect(function(key, value)
	if type(key) ~= "string" then
		warn("[ConfigSet] key must be a string")
		return
	end
	Config.Set(key, value, true)
end)

-- Same idea for full command lines: ConfigExec:Fire("loadmap dust2")
local ConfigExec = Instance.new("BindableEvent")
ConfigExec.Name = "ConfigExec"
ConfigExec.Parent = ReplicatedStorage:WaitForChild("GlacierRemotes")

ConfigExec.Event:Connect(function(line)
	if type(line) ~= "string" then return end
	Config.Exec(line, { admin = true, source = "server", forceOverride = true })
end)

--=====================================================================
-- CONSOLE
--=====================================================================

local ConsoleEvent = Instance.new("RemoteEvent")
ConsoleEvent.Name = "ConsoleEvent"
ConsoleEvent.Parent = ReplicatedStorage:WaitForChild("GlacierRemotes")

-- THE DEVELOPERS: admins in every server, on every host's world. They still
-- have to type `admin` to turn it on (ADMIN IS OPT-IN, below).
local ADMIN_USER_IDS = {
	[32358526] = true,
	[-1] = true,   -- Studio solo play; REMOVE BEFORE SHIPPING
}

--=====================================================================
-- WHO IS AN ADMIN
--=====================================================================
-- Three ways to be one:
--
--   THE HOST (Registry.Host, ModMenuServer) is one, from the moment they
--   are host -- no `admin` to type. It is their session.
--   MADE ONE by the host (or a developer): `admin <name>`, closest match.
--   Kept in the host's world save (section "admins"), so on that host's
--   world they are an admin again next time, from the moment they join.
--   `unadmin <name>` undoes it.
--   THE DEVELOPERS above, who opt in with `admin` each session.
--
-- Anyone can drop their own powers for the session with `unadmin` and take
-- them back with `admin`. The host and the developers can make and unmake
-- admins; an admin the host made cannot, so nobody climbs past the host.
--
-- Each admin carries an "Admin" attribute while their powers are on (the
-- scoreboard shows it).

local Registry = require(script:WaitForChild("Registry"))

local elevated = {}   -- [Player] = true: powers on
local granted = {}    -- [UserId] = name, made admin by a host (saved)
local adminSave = nil -- the world's "admins" section, once loaded

local function isPlayer(plr)
	return typeof(plr) == "Instance" and plr:IsA("Player")
end

local function isDeveloper(plr)
	return isPlayer(plr) and ADMIN_USER_IDS[plr.UserId] == true
end

local function isHost(plr)
	local host = Registry.Host
	return isPlayer(plr) and host ~= nil and type(host.Is) == "function" and host.Is(plr) == true
end

-- May be an admin at all (whether or not their powers are on now).
local function isListed(plr)
	return isDeveloper(plr) or (isPlayer(plr) and granted[plr.UserId] ~= nil) or isHost(plr)
end

-- May make and unmake other admins.
local function canGrant(plr)
	return isHost(plr) or isDeveloper(plr)
end

local function mark(plr)
	if not isPlayer(plr) or not plr.Parent then return end
	local on = elevated[plr] == true and isListed(plr)
	if plr:GetAttribute("Admin") ~= (on or nil) then plr:SetAttribute("Admin", on or nil) end
end

local function setElevated(plr, on)
	elevated[plr] = on and true or nil
	mark(plr)
end

Players.PlayerRemoving:Connect(function(plr) elevated[plr] = nil end)

-- The saved list, written whenever it changes (the world saves it with
-- everything else).
local function writeGrants()
	if not adminSave then return end
	local ids, names = {}, {}
	for userId, name in pairs(granted) do
		table.insert(ids, userId)
		names[tostring(userId)] = name
	end
	table.sort(ids)
	adminSave.v = 1
	adminSave.ids = ids
	adminSave.names = names
end

local function grant(target)
	granted[target.UserId] = target.Name
	writeGrants()
	setElevated(target, true)
end

local function revoke(userId)
	granted[userId] = nil
	writeGrants()
	local plr = Players:GetPlayerByUserId(userId)
	if plr and not isDeveloper(plr) and not isHost(plr) then setElevated(plr, false) end
end

-- A granted admin joining, and the host: powers on from the start.
Players.PlayerAdded:Connect(function(plr)
	if granted[plr.UserId] ~= nil then setElevated(plr, true) end
end)

local function onHostChanged()
	local id = tonumber(workspace:GetAttribute("GlacierHost")) or 0
	local host = id ~= 0 and Players:GetPlayerByUserId(id) or nil
	if host and not elevated[host] then setElevated(host, true) end
	for _, p in ipairs(Players:GetPlayers()) do
		if elevated[p] and not isListed(p) then elevated[p] = nil end   -- was host, is not now
		mark(p)
	end
end
workspace:GetAttributeChangedSignal("GlacierHost"):Connect(onHostChanged)
task.defer(onHostChanged)

-- The host's world, once open: who they made admin before.
task.spawn(function()
	local deadline = os.clock() + 300
	while not (Registry.Save and Registry.Save.AwaitWorld) do
		if os.clock() > deadline then return end
		task.wait(0.5)
	end
	local section = Registry.Save.AwaitWorld("admins", 600)
	if not section then return end
	local before = granted
	granted = {}
	if type(section.ids) == "table" then
		local names = type(section.names) == "table" and section.names or {}
		for _, userId in ipairs(section.ids) do
			if type(userId) == "number" then granted[userId] = tostring(names[tostring(userId)] or userId) end
		end
	end
	for userId, name in pairs(before) do granted[userId] = name end   -- made before it opened
	adminSave = section
	writeGrants()
	for _, p in ipairs(Players:GetPlayers()) do
		if granted[p.UserId] ~= nil then setElevated(p, true) end
	end
end)

-- Published so another server script applies the SAME rule rather than
-- inventing a second admin list that drifts from this one. It reports
-- POWERS ON, not membership -- otherwise wedit and the rest would be open to
-- a developer who had not opted in.
Registry.IsAdmin = function(plr)
	return isListed(plr) and elevated[plr] == true
end
-- May pick a new host from: the developers and the admins the host made.
Registry.IsListedAdmin = function(plr)
	return isDeveloper(plr) or (isPlayer(plr) and granted[plr.UserId] ~= nil)
end
Registry.Admins = {
	IsAdmin = Registry.IsAdmin,
	CanGrant = canGrant,
	Granted = function()
		local out = {}
		for userId, name in pairs(granted) do out[userId] = name end
		return out
	end,
	Grant = function(target) if isPlayer(target) then grant(target) return true end return false end,
	Revoke = function(userId) revoke(tonumber(userId)) return true end,
}

-- The closest player to a name typed short: user name or display name,
-- exact, then the start, then anywhere in it (Config.Match). Two equally
-- close is refused -- making the wrong person admin is not a small mistake.
local function closestPlayer(query)
	local byName = {}
	for _, p in ipairs(Players:GetPlayers()) do
		byName[p.Name] = p
		if p.DisplayName ~= p.Name and byName[p.DisplayName] == nil then byName[p.DisplayName] = p end
	end
	local name, ties = Config.Match(tostring(query), byName, "player")
	if not name then return nil, ("no player matching '%s'"):format(tostring(query)) end
	local others = {}
	for _, tie in ipairs(ties or {}) do
		if byName[tie] ~= byName[name] then table.insert(others, byName[tie].Name) end
	end
	if #others > 0 then
		return nil, ("'%s' could be %s or %s -- type more of the name"):format(tostring(query),
			byName[name].Name, table.concat(others, ", "))
	end
	return byName[name]
end

--=====================================================================
-- ADMIN IS OPT-IN (for the developers)
--=====================================================================
-- Being on the developer list is permission to elevate, not elevation.
-- Until a developer runs `admin`, every command they send is refused
-- exactly as it would be for anyone else -- so one playing normally cannot
-- fire a cheat command by muscle memory, a stale bind, or a pasted line.

--=====================================================================
-- BROADCAST PREFIX
--=====================================================================
-- A leading '!' means "apply this everywhere", not just on the server:
--
--   host_timescale 0.25   -- server sets it; ConfigSync pushes it because
--                            host_timescale is CHEAT and therefore replicated
--   !cl_crosshairgap 10   -- server sets it AND overrides every client's
--                            personal setting, which ConfigSync would not do
--
-- Admin-gated, obviously -- this reaches into settings players own.

--=====================================================================
-- ELEVATION COMMANDS
--=====================================================================
-- Registered rather than intercepted so the client console knows the names
-- exists at all: DevConsole refuses to forward a line whose first word it has
-- never heard of, so an unregistered `admin` would never leave the client.
--
-- REPLICATED, which is what makes the console forward them rather than trying
-- to run them in the client VM where the elevation table does not exist.

local function say(ctx, text)
	if ctx and ctx.reply then ctx.reply(text) end
end

local function tellPlayer(plr, text)
	local log = (ReplicatedStorage:FindFirstChild("GlacierRemotes") or ReplicatedStorage):FindFirstChild("ConsoleLog")
	if log and plr.Parent then log:FireClient(plr, text, false) end
end

-- Whether whoever ran a line may make or unmake admins: the server console
-- itself, or the host / a developer with their powers on.
local function mayGrant(ctx)
	local plr = ctx and ctx.player
	if not plr then return true end
	if not canGrant(plr) then return false, "Only the host can make admins." end
	if not elevated[plr] then return false, "Your admin powers are off -- run `admin` first." end
	return true
end

Config.Command("admin", {
	args = { "rest?" },
	flag = FCVAR.REPLICATED,
	help = "admin -- turn your admin powers on; admin <player> -- make them an admin on this host's world (host)",
	run = function(ctx, who)
		local plr = ctx and ctx.player
		if who and who:match("%S") then
			local ok, why = mayGrant(ctx)
			if not ok then return false, why end
			local target, reason = closestPlayer(who:match("^%s*(.-)%s*$"))
			if not target then return false, reason end
			if isDeveloper(target) or isHost(target) then
				setElevated(target, true)
				say(ctx, ("%s is an admin already."):format(target.Name))
				return true
			end
			grant(target)
			say(ctx, ("%s is now an admin (saved with this world)."):format(target.Name))
			if target ~= plr then
				tellPlayer(target, ("%s made you an admin. Server commands work for you now; `unadmin` turns them off.")
					:format(plr and plr.Name or "The server"))
				pcall(function()
					local G = require(ReplicatedStorage:WaitForChild("Glacier"))
					G.ChatSystem(("^3%s^9 is now an admin"):format((target.DisplayName:gsub("%^", "^^"))))
				end)
			end
			return true
		end

		if not plr then return false, "admin needs a player" end
		-- An unlisted player learns nothing from typing this that they would
		-- not learn from typing any other command.
		if not isListed(plr) then return false, "Access denied." end
		setElevated(plr, true)
		say(ctx, "Admin powers on. Commands are live -- `unadmin` to drop back.")
		return true
	end,
})

Config.Command("unadmin", {
	args = { "rest?" },
	flag = FCVAR.REPLICATED,
	help = "unadmin -- turn your own admin powers off; unadmin <player> -- they are no admin any more (host)",
	run = function(ctx, who)
		local plr = ctx and ctx.player
		if who and who:match("%S") then
			local ok, why = mayGrant(ctx)
			if not ok then return false, why end
			who = who:match("^%s*(.-)%s*$")
			local target = closestPlayer(who)
			-- Someone made admin who is not here: by the name they were saved under.
			if not target then
				local wanted = who:lower()
				for userId, name in pairs(granted) do
					if tostring(name):lower() == wanted or tostring(userId) == who then
						revoke(userId)
						say(ctx, ("%s is no admin any more."):format(tostring(name)))
						return true
					end
				end
				return false, ("no player or saved admin matching '%s'"):format(who)
			end
			if isHost(target) then return false, "The host is always an admin." end
			if isDeveloper(target) then return false, ("%s is a developer; they can turn their own powers off."):format(target.Name) end
			if granted[target.UserId] == nil and not elevated[target] then
				return false, ("%s is not an admin."):format(target.Name)
			end
			revoke(target.UserId)
			say(ctx, ("%s is no admin any more."):format(target.Name))
			if target ~= plr then tellPlayer(target, "You are no longer an admin.") end
			return true
		end

		if not plr then return false, "unadmin needs a player" end
		setElevated(plr, false)
		say(ctx, "Admin powers off. `admin` turns them back on.")
		return true
	end,
})

Config.Command("admins", {
	args = {},
	flag = FCVAR.REPLICATED,
	help = "who is an admin here, and who this host's world has made admin",
	run = function(ctx)
		local lines = {}
		for _, p in ipairs(Players:GetPlayers()) do
			local what = isHost(p) and "host" or isDeveloper(p) and "developer" or granted[p.UserId] and "admin" or nil
			if what then
				table.insert(lines, ("  %s  (%s, powers %s)"):format(p.Name, what, elevated[p] and "on" or "off"))
			end
		end
		local away = {}
		for userId, name in pairs(granted) do
			if not Players:GetPlayerByUserId(userId) then table.insert(away, ("%s (%d)"):format(tostring(name), userId)) end
		end
		table.sort(away)
		say(ctx, #lines > 0 and ("Admins here:\n" .. table.concat(lines, "\n")) or "No admins here.")
		if #away > 0 then say(ctx, "Saved, not here: " .. table.concat(away, ", ")) end
		if not adminSave then say(ctx, "(this world's save is not open yet -- grants are kept once it is)") end
		return true
	end,
})

local BROADCAST_PREFIX = "!"

-- Per-player debounce. An admin isn't a threat model, but a stuck key firing
-- FireAllClients at input rate is a real way to wedge the reliable channel.
local lastCommand = {}
local COMMAND_INTERVAL = 0.1

Players.PlayerRemoving:Connect(function(plr) lastCommand[plr] = nil end)

ConsoleEvent.OnServerEvent:Connect(function(player, commandString)
	if type(commandString) ~= "string" then return end
	if #commandString > 300 then return end

	-- The two commands that have to pass the gate, or there would be no way
	-- through it. They are ordinary Config.Commands (registered below), so
	-- they autocomplete, appear in help, and have one implementation -- this
	-- only decides that the gate does not apply to them.
	local verb = string.match(commandString, "^%s*!?%s*(%S+)")
	local isAuthCommand = (verb == "admin" or verb == "unadmin" or verb == "admins")

	-- Powers on AND still allowed them: someone who was host a moment ago
	-- is not an admin once another player hosts.
	if not isAuthCommand and not (elevated[player] and isListed(player)) then
		-- Listed but not elevated gets told how; everyone else gets the same
		-- flat refusal, and cannot tell the two apart.
		ConsoleLog:FireClient(player, isListed(player)
			and "Access denied. Your admin powers are off -- run `admin`."
			or "Access denied.", true)
		return
	end

	local now = os.clock()
	if lastCommand[player] and now - lastCommand[player] < COMMAND_INTERVAL then return end
	lastCommand[player] = now

	-- Strip the prefix before anything else touches the line. Config.Exec
	-- tokenises on whitespace, so '!host_timescale' would tokenise as one
	-- unknown name rather than a cvar.
	local broadcast = string.sub(commandString, 1, 1) == BROADCAST_PREFIX
	local line = broadcast
		and (string.gsub(string.sub(commandString, 2), "^%s+", ""))
		or commandString

	if line == "" then return end

	local name = string.match(line, "^(%S+)")

	local ok, reason = Config.Exec(line, {
		player = player,
		admin = true,
		source = "console",
		forceOverride = true,
		-- A host is an admin of a game of their own, but what they and their
		-- friends earn in it is kept for the whole game: what sv_cheats locks
		-- (sv_career_scale) stays locked until they turn it on, and from then
		-- on nothing is kept (HubServer, CHEATS AND WHAT IS KEPT). Not for the
		-- developers, nor in Studio.
		lockCheats = not RunService:IsStudio() and not isDeveloper(player),

		-- Commands that produce OUTPUT (as opposed to just succeeding) need a
		-- way back to the person who typed the line. print() goes to the server
		-- log, which the player can't see. Anything registered via
		-- Config.Command should write through ctx.reply, not print.
		-- rich: the text is markup the command built itself (colours), and
		-- must not be escaped on the way in. Anything it quotes from outside
		-- has to be escaped by the command.
		reply = function(text, isError, rich)
			ConsoleLog:FireClient(player, tostring(text), isError == true, rich == true)
		end,
	})

	if broadcast and ok then
		-- Cvars that already auto-replicate went out via OnServerVarChanged
		-- during Config.Exec above. Sending them again would run every
		-- OnChange listener on every client a second time -- for something
		-- like cl_crosshaircolor that's a wasted rebuild, and for anything
		-- with a spring or an accumulator behind it, it's a visible glitch.
		local isCvar = Config.Values[name] ~= nil
		if not (isCvar and shouldReplicate(name)) then
			ConsoleBroadcast:FireAllClients(line)
		end

		ConsoleLog:FireAllClients(("%s: %s"):format(player.Name, line), false)
	end

	if ok then
		ConsoleLog:FireClient(player, ("-> %s"):format(line), false)
	else
		ConsoleLog:FireClient(player, ("-> %s"):format(tostring(reason or "failed")), true)
	end
end)

--=====================================================================
-- WEAPON EQUIP
--=====================================================================

local EquipWeaponEvent = Instance.new("RemoteEvent")
EquipWeaponEvent.Name = "EquipWeaponEvent"
EquipWeaponEvent.Parent = ReplicatedStorage:WaitForChild("GlacierRemotes")

EquipWeaponEvent.OnServerEvent:Connect(function(player, weaponName)
	local character = workspace:FindFirstChild(player.UserId .. "RawBody")
	if not character then return end

	for _, child in pairs(character:GetChildren()) do
		if child:GetAttribute("IsEquippedWeapon") then child:Destroy() end
	end

	local puppet = character:FindFirstChild("Puppet")
	if not puppet then return end

	for _, child in ipairs(puppet:GetChildren()) do
		if child:GetAttribute("IsEquippedWeapon") then child:Destroy() end
	end
	-- The old weapon's grip joint too: it hangs off the arm, not the weapon,
	-- so destroying the weapon left it behind -- one more on the arm with
	-- every swap, for as long as the body lived.
	local oldArm = puppet:FindFirstChild("Right Arm")
	if oldArm then
		for _, joint in ipairs(oldArm:GetChildren()) do
			if joint.Name == "WeaponGrip" and joint:IsA("JointInstance") then joint:Destroy() end
		end
	end

	if weaponName == "" then return end

	local arm = puppet:FindFirstChild("Right Arm")
	-- The registry's lookup, which also takes the lowercase netKey name --
	-- and the item's heldModel, when it carries something other than itself.
	local template = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("ItemRegistry")).HeldModel(weaponName)
	if not (arm and template) then return end

	local weapon = template:Clone()
	-- Its moving pieces where they were built: nothing animates them on a
	-- body (ItemRegistry.RestAsBuilt). Read now, before it is in the world
	-- and its joints have moved anything.
	require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("ItemRegistry")).RestAsBuilt(weapon)
	-- Held still, as built, unless it has body animations of its own: the
	-- first-person ones turned it over and threw pieces off it on a body
	-- (ItemRegistry.BodyAnimatesGun).
	-- Every part welded to the handle where the model has it
	-- (ItemRegistry.WeldAsBuilt): nothing in it can carry a piece off.
	local bodyAnimates = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("ItemRegistry")).BodyAnimatesGun(weaponName)
	if not bodyAnimates then
		require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("ItemRegistry")).WeldAsBuilt(weapon,
			require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("ItemRegistry")).HandleOf(weapon))
	end
	weapon:SetAttribute("IsEquippedWeapon", true)
	weapon:SetAttribute("WeaponClass", weaponName)   -- for weapon_bodyoffset, live
	-- Where this body's arms hold it (bodyOffset[Left|Right]): every client's LookPose.
	require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("ItemRegistry")).MarkBodyOffsets(weapon, weaponName)
	weapon.Name = "Holding"
	weapon.Parent = puppet

	for _, v in ipairs(weapon:GetDescendants()) do
		if v:IsA("BasePart") then
			v.CanCollide = false
			v.CanQuery = false
			v.Massless = true
		end
	end

	-- A placeholder model -- one box, no PrimaryPart, no grip -- is held by
	-- its first part at its centre, so content can ship as boxes and be
	-- replaced by real art later. Real art should set both.
	local handle = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("ItemRegistry")).HandleOf(weapon)
	if not handle then
		warn(weaponName .. " has no parts to hold")
		return
	end
	-- A Motor6D chain can't contain anchored parts: unanchored, and any
	-- loose part welded to the handle so it comes along.
	require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("ItemRegistry")).HoldTogether(weapon, handle)
	-- Its visible round (a rocket) shown or not by its magazine (loadedRound).
	do
		local ws = require(script:WaitForChild("Registry")).WeaponServer
		if ws and ws.SyncRound then pcall(ws.SyncRound, player) end
	end

	local armGrip = arm:FindFirstChild("RightGripAttachment")
	if not armGrip then return end

	local grip = Instance.new(bodyAnimates and "Motor6D" or "Weld")
	grip.Name = "WeaponGrip"
	grip.Part0 = arm
	grip.Part1 = handle
	grip.C0 = armGrip.CFrame
	-- Its GripAttachment, the item's `grip`, or a placeholder's centre.
	grip.C1 = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("ItemRegistry")).GripFor(weaponName, handle, armGrip.CFrame, "puppet")
	grip.Parent = arm
end)