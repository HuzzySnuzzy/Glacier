-- ModuleScript: Custom
-- Parent: Glacier1.Gamemode
--
-- THE DEFAULT GAMEMODE. mp_gamemode is "Custom" and stays Custom unless a
-- developer's script or the `gamemode` command says otherwise.
--
-- Free play, for building and testing: no rounds, no score, nobody wins.
--
--   join     the join screen, for anyone not alive
--   Resume   puts you on the default team if you have none, and spawns you
--   death    the join screen again a moment later -- or, with mp_autorespawn
--            (or mp_respawn) on, the lifecycle respawns you itself and
--            nothing here is needed
--
-- A refused spawn is told to the player and leaves the join screen up, so
-- Resume can be pressed again: a button that silently does nothing is the
-- one thing this must never be.
--
-- If your place has its own Custom, it replaces this file: put it here as
-- Custom.luau (or save it from Studio as Custom.rbxm and delete this one).

local Players           = game:GetService("Players")
local Teams             = game:GetService("Teams")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local GameClock = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("GameClock"))

local G = require(ReplicatedStorage:WaitForChild("Glacier"))

local Custom = { Name = "Custom",
	-- What the main menu's Packs page says about it.
	Description = "Free play for building and testing: spawn, look around, try things. No rounds, no score." }

local TEAM_NAME = "FFA"
local JOIN_SCREEN_AFTER_DEATH = 2   -- seconds

local conns = {}
local pending = {}
local generation = 0

local function track(connection)
	table.insert(conns, connection)
	return connection
end

-- Found or made, so a restart does not stack teams; not auto-assignable, so
-- Roblox does not hand players out at random before they press Resume.
local function defaultTeam()
	local team = Teams:FindFirstChild(TEAM_NAME)
	if not team then
		team = Instance.new("Team")
		team.Name = TEAM_NAME
		team.TeamColor = BrickColor.new("Bright orange")
		team.Parent = Teams
	end
	team.AutoAssignable = false
	return team
end

function Custom.Start()
	Custom.Stop()
	generation += 1
	local mine = generation

	local team = defaultTeam()
	local ShowJoinUI = G.Remote("ShowJoinUI")
	local RequestSpawn = G.Remote("RequestSpawn")

	local function deploy(plr)
		if pending[plr] or G.IsAlive(plr) then return end
		pending[plr] = true

		-- A team first: the spawn system refuses a player with none, by design.
		-- Anyone not on a playing team goes on the default one.
		if not plr.Team or plr.Team.Name == "Spectator" then
			plr.Team = team
		end

		local called, ok, reason = pcall(G.Respawn, plr)
		if not called then ok, reason = false, ok end
		pending[plr] = nil

		if generation ~= mine or plr.Parent ~= Players then return end
		if ok then
			ShowJoinUI:FireClient(plr, false)
		else
			warn(("[Custom] spawn refused for %s: %s"):format(plr.Name, tostring(reason)))
			G.Tell(plr, "[spawn] could not spawn: " .. tostring(reason), true)
			ShowJoinUI:FireClient(plr, true)
		end
	end

	-- Every player, including ones already here when the mode started.
	track(G.On("PlayerJoined", function(plr)
		if not G.IsAlive(plr) then ShowJoinUI:FireClient(plr, true) end
	end))

	track(RequestSpawn.OnServerEvent:Connect(deploy))

	track(G.On("PlayerKilled", function(victim)
		local plr, kind = G.Identify(victim)
		if kind ~= "player" or not plr then return end
		-- The engine puts them back by itself (Lifecycle, autorespawn).
		if G.Get("mp_respawn") or G.Get("mp_autorespawn") then return end
		GameClock.Delay(JOIN_SCREEN_AFTER_DEATH, function()
			if generation ~= mine or plr.Parent ~= Players or G.IsAlive(plr) then return end
			ShowJoinUI:FireClient(plr, true)
		end)
	end))

	track(Players.PlayerRemoving:Connect(function(plr)
		pending[plr] = nil
	end))

	print("[Custom] started")
end

function Custom.Stop()
	generation += 1
	for _, connection in ipairs(conns) do connection:Disconnect() end
	conns = {}
	pending = {}
end

function Custom.Status()
	return ("%d alive"):format(#G.AlivePlayers())
end

return Custom
