-- Script: CSCommandsServer
-- Parent: Glacier1
--
-- The console verbs a CS player already has muscle memory for, implemented on
-- top of Glacier's server API rather than reaching into the lifecycle directly:
--
--   give weapon_ak47      kill / explode        god / buddha
--   give item_assaultsuit hurtme 50             heal 100
--   impulse 101           status                getpos / setpos
--   jointeam ct           mp_swapteams          mp_scrambleteams
--   changelevel Mirage    mp_restartgame 3      say / say_team
--
-- WHY SERVER-SIDE: all of it is server-authoritative (health, teams, spawn
-- points, inventory), and registering here rather than in Config means the
-- client has no local entry for these names. That is deliberate -- the console
-- forwards a line it has no entry for, and runCommand REJECTS a REPLICATED
-- command in the client VM instead of forwarding it. Same reason loadmap lives
-- in MapServer. Cvar-style names (sv_gravity, mp_warmuptime) are aliases and
-- live in Config, which applies the same rule to itself.
--
-- ACCESS: Glacier1's ConsoleEvent handler gates every forwarded line on
-- ADMIN_USER_IDS before it reaches Config.Exec, so "anyone can type kill" is
-- not a thing here -- non-admins get "Access denied." on any line at all.

local Players           = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local GameClock = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("GameClock"))

local Config    = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("Config"))
local Glacier   = require(ReplicatedStorage:WaitForChild("Glacier"))
local Inventory = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("Inventory"))

local FCVAR      = Config.FCVAR
local SERVER     = FCVAR.REPLICATED
local SERVER_CHEAT = FCVAR.REPLICATED + FCVAR.CHEAT

local function reply(ctx, text, isError)
	if ctx and type(ctx.reply) == "function" then
		ctx.reply(text, isError)
	elseif isError then warn(text) else print(text) end
end

--=====================================================================
-- TARGETS
--=====================================================================

-- Nothing given means the person who typed it. A name or "all" means somebody
-- else, and that is cheat-gated even on commands that aren't: `kill` on
-- yourself is a normal CS verb, `kill someone_else` is an admin action.
-- Returns { Player, ... } | nil, reason.
local function resolveTargets(ctx, who, verb)
	if who == nil then
		if not (ctx and ctx.player) then
			return nil, ("%s needs a player; run it from a console"):format(verb)
		end
		return { ctx.player }
	end

	if not Config.Get("sv_cheats") and not (ctx and ctx.ignoreCheats) then
		return nil, ("targeting another player with %s needs sv_cheats 1"):format(verb)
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

-- Runs fn over the targets and reports as one line, because "kill all" on a
-- full server would otherwise be sixteen console lines of the same message.
-- fn returns ok, reason.
local function forEach(ctx, targets, verb, fn)
	local done, failures = 0, {}
	for _, plr in ipairs(targets) do
		local ok, why = fn(plr)
		if ok then
			done += 1
		else
			table.insert(failures, ("%s (%s)"):format(plr.Name, tostring(why or "failed")))
		end
	end

	if done == 0 then
		return false, ("%s: %s"):format(verb, table.concat(failures, ", "))
	end

	reply(ctx, ("[%s] %d player%s%s"):format(verb, done, done == 1 and "" or "s",
		#failures > 0 and ("  skipped: " .. table.concat(failures, ", ")) or ""))
	return true
end

--=====================================================================
-- GIVE
--=====================================================================
-- CS:GO spells everything weapon_* / item_*; CS 1.6 and everyone typing fast
-- spell it "ak47". Both work: the prefix is stripped and what's left goes to
-- WeaponRegistry, which is already case-insensitive.

local ITEMS = {
	item_kevlar = function(plr)
		Glacier.GiveArmor(plr, 100, false)
		return true, "kevlar"
	end,
	item_assaultsuit = function(plr)
		Glacier.GiveArmor(plr, 100, true)
		return true, "kevlar + helmet"
	end,
	item_helmet = function(plr)
		Glacier.GiveArmor(plr, 0, true)
		return true, "helmet"
	end,
	item_healthshot = function(plr)
		Glacier.Heal(plr, 50)
		return true, "healthshot"
	end,
}

local ItemRegistry = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("ItemRegistry"))
local UpsideDown = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("UpsideDown"))

local function giveTo(plr, raw, count)
	local query = string.lower(raw)

	local item = ITEMS[query]
	if item then
		if not Glacier.IsAlive(plr) then return false, "not alive" end
		return item(plr)
	end

	-- weapon_ak47 -> ak47, and a bare "ak47" falls through untouched. Then
	-- the NEAREST name among every weapon, item and kit piece (Config.Match):
	-- `give ak` is the AK-47, `give kev` is kevlar.
	local stripped = string.match(query, "^weapon_(.+)$") or string.match(query, "^item_(.+)$") or raw
	local class = Glacier.WeaponClass(stripped)
	if not class then
		local names = ItemRegistry.MatchNames()
		for key in pairs(ITEMS) do names[string.sub(key, 6)] = key end
		local match, why = Config.Match(stripped, names, "weapon or item")
		if not match then return false, why end
		local target = names[match]
		if ITEMS[target] then
			if not Glacier.IsAlive(plr) then return false, "not alive" end
			return ITEMS[target](plr)
		end
		class = target
	end

	-- No slot is passed, so GiveWeapon uses the weapon's designated slot if it
	-- has one and the player's ACTIVE slot if it doesn't -- give swaps what
	-- you're holding, and never touches the slots you aren't.
	local ok, result = Glacier.GiveWeapon(plr, class, count and { count = count } or nil)
	if not ok then return false, result end
	return true, ("%s%s (%s)"):format(count and (count .. " x ") or "", class, Inventory.SlotName(result))
end

Config.Command("give", {
	args = { "string", "string?" },
	flag = SERVER_CHEAT,
	help = "give a weapon or item: give weapon_ak47 | give ak47 | give dev_nade 16 (a count stacks) | give ak47 <player>",
	run = function(ctx, what, who)
		-- A number where the player would be is how many.
		local count = tonumber(who)
		if count then
			who = nil
			count = math.clamp(math.floor(count), 1, 999)
		end
		local targets, reason = resolveTargets(ctx, who, "give")
		if not targets then return false, reason end

		local given, failures, label = 0, {}, what
		for _, plr in ipairs(targets) do
			local ok, result = giveTo(plr, what, count)
			if ok then
				given += 1
				label = result
			else
				table.insert(failures, ("%s (%s)"):format(plr.Name, tostring(result)))
			end
		end

		if given == 0 then return false, table.concat(failures, ", ") end

		-- The gamemode owns the loadout and re-arms on spawn; `primary` raises
		-- sv_lockLoadout for exactly that reason and this deliberately does not,
		-- matching CS:GO, where a give lasts until you next get kitted out.
		reply(ctx, ("[give] %s to %d player%s -- until the gamemode re-arms them%s"):format(
			label, given, given == 1 and "" or "s",
			#failures > 0 and ("  skipped: " .. table.concat(failures, ", ")) or ""))
		return true
	end,
})

Config.Command("impulse", {
	args = { "number" },
	flag = SERVER_CHEAT,
	help = "impulse 101: full health, armour and helmet",
	run = function(ctx, code)
		local plr = ctx and ctx.player
		if not plr then return false, "impulse needs a player" end
		if code ~= 101 then
			return false, ("impulse %d does nothing here (101 is the only one wired up)"):format(code)
		end
		if not Glacier.IsAlive(plr) then return false, "you're not alive" end

		Glacier.Heal(plr, 100)
		Glacier.GiveArmor(plr, 100, true)
		reply(ctx, "[impulse] 100 health, 100 armour, helmet")
		return true
	end,
})

--=====================================================================
-- HEALTH
--=====================================================================

Config.Command("kill", {
	args = { "string?" },
	flag = SERVER,
	help = "kill yourself, or another player with sv_cheats 1",
	run = function(ctx, who)
		local targets, reason = resolveTargets(ctx, who, "kill")
		if not targets then return false, reason end

		return forEach(ctx, targets, "kill", function(plr)
			if not Glacier.IsAlive(plr) then return false, "already dead" end
			return Glacier.Kill(plr, nil, "suicide")
		end)
	end,
})

-- DOWNED: on your back, crawling, gun in hand -- a game mode's last stand
-- (Glacier.SetDowned). Again to get up. For trying it out.
Config.Command("downed", {
	args = { "string?" },
	flag = SERVER_CHEAT,
	help = "go down (on your back, crawling) or get back up; another player with a name",
	run = function(ctx, who)
		local targets, reason = resolveTargets(ctx, who, "downed")
		if not targets then return false, reason end
		return forEach(ctx, targets, "downed", function(plr)
			if not Glacier.IsAlive(plr) then return false, "not alive" end
			return Glacier.SetDowned(plr, not Glacier.IsDowned(plr))
		end)
	end,
})

-- Same verb, different killfeed reason. Cheap to keep, and it's the one every
-- CS player types when kill is on cooldown in the real game.
Config.Command("explode", {
	args = { "string?" },
	flag = SERVER,
	help = "kill yourself, attributed to 'explode'",
	run = function(ctx, who)
		local targets, reason = resolveTargets(ctx, who, "explode")
		if not targets then return false, reason end

		return forEach(ctx, targets, "explode", function(plr)
			if not Glacier.IsAlive(plr) then return false, "already dead" end
			return Glacier.Kill(plr, nil, "explode")
		end)
	end,
})

Config.Command("weather", {
	args = { "string" },
	flag = SERVER_CHEAT,
	help = "the weather, for everyone: rain, downpour, snow, fog, freeze (GlacierModules.WeatherKinds), or clear",
	run = function(_, name)
		return Glacier.SetWeather(name)
	end,
})

Config.Command("temperature", {
	args = { "string?" },
	flag = SERVER_CHEAT,
	help = "how warm the map is, in degrees Celsius (21 is comfortable; rain is snow at 0 and under), or clear for its own",
	run = function(ctx, degrees)
		if degrees == nil or degrees == "" then
			if ctx and ctx.reply then ctx.reply(("%.0f degrees"):format(Glacier.WeatherNow().temperature)) end
			return true
		end
		if string.lower(degrees) == "clear" then return Glacier.SetTemperature(nil) end
		if not tonumber(degrees) then return false, "temperature <degrees>, or clear" end
		return Glacier.SetTemperature(tonumber(degrees))
	end,
})

Config.Command("wind", {
	args = { "string?", "number?" },
	flag = SERVER_CHEAT,
	help = "how hard the wind blows, in studs a second (0 calm, 4 a light breeze, 20 windy, 30 a gale), and toward where, in degrees (0 north, 90 east), or clear for the map's own and the weather's",
	run = function(ctx, speed, direction)
		if speed == nil or speed == "" then
			local now = Glacier.WeatherNow()
			if ctx and ctx.reply then ctx.reply(("%.0f studs a second, toward %.0f degrees"):format(now.wind, now.windDirection)) end
			return true
		end
		if string.lower(speed) == "clear" then return Glacier.SetWind(nil) end
		if not tonumber(speed) then return false, "wind <studs a second> [degrees], or clear" end
		return Glacier.SetWind(tonumber(speed), direction)
	end,
})

Config.Command("hurtme", {
	args = { "number", "string?" },
	flag = SERVER_CHEAT,
	help = "damage yourself by an amount, armour and hitgroups included",
	run = function(ctx, amount, who)
		if amount <= 0 then return false, "hurtme takes a positive amount" end

		local targets, reason = resolveTargets(ctx, who, "hurtme")
		if not targets then return false, reason end

		return forEach(ctx, targets, "hurtme", function(plr)
			if not Glacier.IsAlive(plr) then return false, "not alive" end
			-- Through Health.Damage rather than straight to the attribute, so
			-- armour, buddha and the OnDamage listeners all see it -- that is
			-- the whole point of testing with it.
			local dealt = Glacier.Damage(plr, amount, { hitPart = "Torso", cause = "hurtme" })
			return dealt > 0, "no damage landed"
		end)
	end,
})

Config.Command("heal", {
	args = { "number?", "string?" },
	flag = SERVER_CHEAT,
	help = "heal yourself (default: to full)",
	run = function(ctx, amount, who)
		local targets, reason = resolveTargets(ctx, who, "heal")
		if not targets then return false, reason end

		return forEach(ctx, targets, "heal", function(plr)
			if not Glacier.IsAlive(plr) then return false, "not alive" end
			Glacier.Heal(plr, amount or 100)
			return true
		end)
	end,
})

-- god and buddha are attributes on the puppet, so they clear themselves on
-- death. Reporting the state back matters more than usual for that reason.
local function cheatToggle(name, attribute, setter, description)
	Config.Command(name, {
		args = { "string?" },
		flag = SERVER_CHEAT,
		help = description,
		run = function(ctx, who)
			local targets, reason = resolveTargets(ctx, who, name)
			if not targets then return false, reason end

			-- Not forEach: a toggle's useful output is the resulting STATE, and
			-- over several targets those states can differ, so "3 players" would
			-- be the one thing the caller can't act on.
			local changed, failures = {}, {}
			for _, plr in ipairs(targets) do
				local puppet = Glacier.PuppetOf(plr)
				if not puppet then
					table.insert(failures, ("%s (no body)"):format(plr.Name))
				else
					local on = not puppet:GetAttribute(attribute)
					local ok, why = setter(plr, on)
					if ok then
						table.insert(changed, ("%s %s"):format(plr.Name, on and "ON" or "off"))
						-- Somebody else flipping your invulnerability is worth
						-- knowing about; you already see it if you typed it.
						if plr ~= (ctx and ctx.player) then
							Glacier.Tell(plr, ("[%s] %s"):format(name, on and "ON" or "off"))
						end
					else
						table.insert(failures, ("%s (%s)"):format(plr.Name, tostring(why)))
					end
				end
			end

			if #changed == 0 then return false, table.concat(failures, ", ") end
			reply(ctx, ("[%s] %s%s"):format(name, table.concat(changed, ", "),
				#failures > 0 and ("  skipped: " .. table.concat(failures, ", ")) or ""))
			return true
		end,
	})
end

cheatToggle("god", "God", Glacier.SetGod,
	"toggle invulnerability; clears when you die")
cheatToggle("buddha", "Buddha", Glacier.SetBuddha,
	"toggle taking damage without ever dying")

-- One player's gravity the other way up (UpsideDown); everybody's is sv_upsidedown.
Config.Command("upsidedown", {
	args = { "string?", "string?" },
	flag = SERVER_CHEAT,
	help = "upsidedown [on|off|flip|default] [who]: fall up and walk on the ceilings; everybody: sv_upsidedown 1",
	run = function(ctx, word, who)
		-- (`upsidedown Bob` turns Bob over.)
		if word and not who and not select(2, UpsideDown.Word(word, false)) then word, who = nil, word end
		local targets, reason = resolveTargets(ctx, who, "upsidedown")
		if not targets then return false, reason end
		local done = {}
		for _, plr in ipairs(targets) do
			local on, known = UpsideDown.Word(word or "flip", Glacier.IsUpsideDown(plr))
			if not known then return false, ("%s: on, off, flip or default"):format(tostring(word)) end
			Glacier.SetUpsideDown(plr, on)
			table.insert(done, ("%s %s"):format(plr.Name, Glacier.IsUpsideDown(plr) and "ON" or "off"))
		end
		reply(ctx, "[upsidedown] " .. table.concat(done, ", "))
		return true
	end,
})

--=====================================================================
-- POSITION
--=====================================================================

Config.Command("getpos", {
	args = {},
	flag = SERVER,
	help = "print your position as a setpos line",
	run = function(ctx)
		local plr = ctx and ctx.player
		if not plr then return false, "getpos needs a player" end

		local body = Glacier.RawBody(plr)
		if not body then return false, "you have no body" end

		local pos = body.Position
		local yaw = math.deg(select(2, body.CFrame:ToOrientation()))
		reply(ctx, ("setpos %.2f %.2f %.2f   (yaw %.1f)"):format(pos.X, pos.Y, pos.Z, yaw))
		return true
	end,
})

Config.Command("setpos", {
	args = { "vector3" },
	flag = SERVER_CHEAT,
	help = "teleport yourself to x y z, keeping your facing",
	run = function(ctx, position)
		local plr = ctx and ctx.player
		if not plr then return false, "setpos needs a player" end

		local body = Glacier.RawBody(plr)
		if not body then return false, "you have no body" end

		-- Rotation is carried over rather than reset: setpos in Source moves
		-- you without spinning you, and setang is the command that turns you.
		local rotation = body.CFrame - body.CFrame.Position
		local ok, reason = Glacier.Move(plr, CFrame.new(position) * rotation)
		if not ok then return false, reason end

		reply(ctx, ("[setpos] %.2f %.2f %.2f"):format(position.X, position.Y, position.Z))
		return true
	end,
})

--=====================================================================
-- TEAMS
--=====================================================================

Config.Command("jointeam", {
	args = { "string", "string?" },
	flag = SERVER,
	help = "join a team by name: jointeam ct | jointeam t | jointeam spec",
	run = function(ctx, teamName, who)
		local targets, reason = resolveTargets(ctx, who, "jointeam")
		if not targets then return false, reason end

		return forEach(ctx, targets, "jointeam", function(plr)
			-- respawn = true: the spawn system reads Player.Team, so a live
			-- body left standing in the old team's spawn is the visible half
			-- of not doing this.
			return Glacier.SetTeam(plr, teamName, true)
		end)
	end,
})

local function sideTeams()
	local t = Glacier.ResolveTeam("T")
	local ct = Glacier.ResolveTeam("CT")
	if not (t and ct) then
		return nil, nil, "this server has no T and CT teams (TeamsSetup only creates Spectator)"
	end
	return t, ct
end

Config.Command("mp_swapteams", {
	args = {},
	flag = SERVER_CHEAT,
	help = "swap every player to the other side and respawn them",
	run = function(ctx)
		local t, ct, reason = sideTeams()
		if not t then return false, reason end

		-- The whole roster is read BEFORE anything moves. Reassigning inside
		-- the loop would swap a player twice: over to CT, then back on the
		-- second pass, because the list is Player.Team-derived either way.
		local moves = {}
		for _, plr in ipairs(Players:GetPlayers()) do
			if plr.Team == t then table.insert(moves, { plr, ct })
			elseif plr.Team == ct then table.insert(moves, { plr, t }) end
		end

		if #moves == 0 then return false, "nobody is on T or CT" end

		for _, move in ipairs(moves) do
			Glacier.SetTeam(move[1], move[2], true)
		end

		Glacier.Broadcast(("[mp_swapteams] swapped %d players"):format(#moves))
		return true
	end,
})

Config.Command("mp_scrambleteams", {
	args = {},
	flag = SERVER_CHEAT,
	help = "shuffle everyone across T and CT, then respawn them",
	run = function(ctx)
		local t, ct, reason = sideTeams()
		if not t then return false, reason end

		local roster = {}
		for _, plr in ipairs(Players:GetPlayers()) do
			-- Spectators stay spectators: scrambling drags people who chose to
			-- sit out back into the round.
			if plr.Team == t or plr.Team == ct then table.insert(roster, plr) end
		end
		if #roster < 2 then return false, "need at least two players on a side" end

		-- Fisher-Yates, then deal alternately. Assigning each player a random
		-- side independently gives 5-1 splits often enough to notice.
		for i = #roster, 2, -1 do
			local j = math.random(i)
			roster[i], roster[j] = roster[j], roster[i]
		end

		for index, plr in ipairs(roster) do
			Glacier.SetTeam(plr, (index % 2 == 1) and t or ct, true)
		end

		Glacier.Broadcast(("[mp_scrambleteams] scrambled %d players"):format(#roster))
		return true
	end,
})

--=====================================================================
-- MATCH
--=====================================================================

local restartPending = false

Config.Command("mp_restartgame", {
	args = { "number?" },
	flag = SERVER_CHEAT,
	help = "restart the current gamemode after a countdown (default 1s)",
	run = function(ctx, delay)
		if restartPending then return false, "a restart is already counting down" end

		delay = math.clamp(delay or 1, 0, 60)
		restartPending = true

		Glacier.Broadcast(("[mp_restartgame] restarting in %d second%s")
			:format(delay, delay == 1 and "" or "s"))

		-- Through Exec rather than reaching into GamemodeServer: it owns the
		-- start/stop pair, and a second entry point into that is a second place
		-- for a half-started mode to come from.
		GameClock.Delay(delay, function()   -- game seconds, as Source counts them
			restartPending = false
			local ok, reason = Glacier.Exec("gamemode_restart")
			if not ok then
				Glacier.Broadcast(("[mp_restartgame] failed: %s"):format(tostring(reason)))
			end
		end)
		return true
	end,
})

-- changelevel is what a CS player types; loadmap is what this engine calls it.
-- Both are kept because both are verbs -- unlike the cvars, which now carry
-- their CS names outright rather than answering to two.
local function changelevel(ctx, name)
	local ok, reason = Config.Exec("loadmap " .. name, ctx)
	if not ok then return false, reason end
	return true
end

Config.Command("changelevel", {
	args = { "string" },
	flag = SERVER,
	help = "load a map (same as loadmap)",
	run = changelevel,
})

Config.Command("map", {
	args = { "string" },
	flag = SERVER,
	help = "load a map (same as loadmap)",
	run = changelevel,
})

--=====================================================================
-- CHAT
--=====================================================================

-- A PLAYER'S say and say_team run on their own screen (Player/Chat) and go
-- through Roblox's chat, filtered. These are the server's: the console (or
-- RCON) speaking, which is not a player's text. A player's line that reaches
-- here anyway (`!say`) is refused rather than shown to everyone unfiltered.
Glacier.EnsureRemote("GlacierChat", "RemoteEvent")

local function notFromPlayers(ctx)
	if ctx and ctx.player then
		return false, "say from you goes through chat: press T (or type it without the !)"
	end
	return true
end

Config.Command("say", {
	args = { "rest" },
	flag = SERVER,
	help = "the server says a line in everyone's chat and console",
	run = function(ctx, message)
		local ok, why = notFromPlayers(ctx)
		if not ok then return false, why end
		Glacier.ChatSystem("^3Console:^7 " .. message)
		Glacier.Broadcast(("Console : %s"):format(message))
		return true
	end,
})

Config.Command("say_team", {
	args = { "string", "rest" },
	flag = SERVER,
	help = "say_team <team> <text> -- the server says a line in one team's chat",
	run = function(ctx, teamName, message)
		local ok, why = notFromPlayers(ctx)
		if not ok then return false, why end
		local team = Glacier.ResolveTeam(teamName)
		if not team then return false, ("no team '%s'"):format(tostring(teamName)) end
		local mates = Glacier.PlayersOnTeam(team)
		Glacier.ChatSystem("^9(Team) ^3Console:^7 " .. message, mates)
		for _, mate in ipairs(mates) do
			Glacier.Tell(mate, ("(TEAM) Console : %s"):format(message))
		end
		return true
	end,
})

--=====================================================================
-- STATUS
--=====================================================================
-- CS's `status`, which is a ROSTER -- who is here, on what side, alive or not.
-- sv_status next door is the gamemode's view (phase, round, score); the two
-- answer different questions and both are worth having.

local function pingOf(plr)
	local ok, ms = pcall(function() return plr:GetNetworkPing() * 1000 end)
	return ok and math.floor(ms) or -1
end

Config.Command("status", {
	args = {},
	flag = SERVER,
	help = "list who's connected, their team, ping and health",
	run = function(ctx)
		local _, mapName = Glacier.CurrentMap()
		local players = Players:GetPlayers()

		local lines = {
			("version : Glacier %s"):format(Glacier.Version),
			("map     : %s"):format(mapName or "<none>"),
			("gamemode: %s%s"):format(Config.Get("mp_gamemode"),
				Config.Get("sv_cheats") and "   sv_cheats 1" or ""),
			("players : %d / %d"):format(#players, Players.MaxPlayers),
			("%-10s %-20s %-10s %5s %5s  %s"):format("# userid", "name", "team", "ping", "hp", "state"),
		}

		for _, plr in ipairs(players) do
			local hp = Glacier.HealthOf(plr)
			local alive = Glacier.IsAlive(plr)
			table.insert(lines, ("# %-8d %-20s %-10s %5d %5s  %s"):format(
				plr.UserId,
				string.sub(plr.Name, 1, 20),
				plr.Team and plr.Team.Name or "-",
				pingOf(plr),
				hp and tostring(math.floor(hp.health)) or "-",
				alive and "alive" or (hp and hp.dead and "dead" or "unloaded")))
		end

		reply(ctx, table.concat(lines, "\n"))
		return true
	end,
})
