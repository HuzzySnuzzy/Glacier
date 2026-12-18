-- Script: ScoreServer
-- Parent: Glacier1
--
-- WHAT THE LEADERBOARD SHOWS, kept on each Player as attributes so it
-- replicates to everyone with no remote of its own:
--
--   Kills   frags: +1 for killing another player, nothing for killing yourself
--   Deaths  every death, whoever caused it
--   Ping    round trip in ms, refreshed every couple of seconds
--
-- A mode that keeps score its own way writes these same attributes (or
-- resets them on a new round); Player/Leaderboard reads whatever is there.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Glacier = require(ReplicatedStorage:WaitForChild("Glacier"))

local PING_EVERY = 2

local function setup(plr)
	if plr:GetAttribute("Kills") == nil then plr:SetAttribute("Kills", 0) end
	if plr:GetAttribute("Deaths") == nil then plr:SetAttribute("Deaths", 0) end
	if plr:GetAttribute("Ping") == nil then plr:SetAttribute("Ping", 0) end
end

Players.PlayerAdded:Connect(setup)
for _, plr in ipairs(Players:GetPlayers()) do setup(plr) end

local function bump(plr, key, by)
	if typeof(plr) == "Instance" and plr:IsA("Player") and plr.Parent then
		plr:SetAttribute(key, (tonumber(plr:GetAttribute(key)) or 0) + by)
	end
end

-- Lifecycle publishes PlayerKilled once it has run; retried until it has.
task.spawn(function()
	local deadline = os.clock() + 20
	repeat
		local ok = pcall(Glacier.On, "PlayerKilled", function(victim, attacker)
			-- Players only: a training dummy or a bot is not a frag.
			if not (typeof(victim) == "Instance" and victim:IsA("Player")) then return end
			bump(victim, "Deaths", 1)
			if attacker ~= victim then bump(attacker, "Kills", 1) end
		end)
		if ok then return end
		task.wait(0.25)
	until os.clock() > deadline
	warn("[Score] PlayerKilled never appeared; kills and deaths will not count.")
end)

-- THE DAMAGE LOG (sv_damagelog 1): every hit a player takes, told to them
-- in their console -- how much, where, and who or what dealt it. A player,
-- an NPC by its kind and weapon, or "the world" (falls, hunger).
local Config = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("Config"))

local function sourceName(attacker)
	if typeof(attacker) ~= "Instance" then return "the world" end
	if attacker:IsA("Player") then return attacker.Name end
	local kind = attacker:GetAttribute("NPC")
	if kind then
		local weapon = attacker:GetAttribute("NPCWeapon")
		return ("%s (NPC%s)"):format(kind, weapon and (", " .. weapon) or ", melee")
	end
	return attacker.Name
end

-- What hurt you, in words: who (a player, an NPC with its weapon), or what
-- when nobody did (a fall, hunger) -- Health's `cause`.
local function describe(attacker, cause, victim)
	if attacker ~= nil and attacker == victim then
		return "yourself" .. (cause and (", " .. cause) or "")
	end
	if typeof(attacker) == "Instance" then
		local who = sourceName(attacker)
		return cause and (who .. ", " .. cause) or who
	end
	return cause or "the world"
end

-- EVERY HIT YOU TAKE, ON YOUR SCREEN (the HUD's hurt line, Player/Hud):
-- how much and from what. Damage from out of sight -- a soldier who heard
-- your shot, a fall -- otherwise reads as coming from nowhere.
local HurtInfo = Glacier.EnsureRemote("HurtInfo", "RemoteEvent")

task.spawn(function()
	local deadline = os.clock() + 20
	repeat
		local ok = pcall(Glacier.On, "Damaged", function(model, damage, attacker, group, _, cause)
			local victim, kind = Glacier.Identify(model)
			if kind ~= "player" or typeof(victim) ~= "Instance" or not victim:IsA("Player") then return end
			local text = describe(attacker, cause, victim)
			-- A weapon's hit (someone did it, with nothing else named) and where
			-- from: the victim's view flinches away from it (Player/Flinch).
			local weapon = cause == nil and typeof(attacker) == "Instance" and attacker ~= victim
			local from = nil
			if weapon then
				local ok, pos = pcall(Glacier.PositionOf, attacker)
				if ok and typeof(pos) == "Vector3" then
					from = pos
				elseif attacker:IsA("Model") then
					local okPivot, pivot = pcall(attacker.GetPivot, attacker)
					if okPivot then from = pivot.Position end
				end
			end
			HurtInfo:FireClient(victim, { amount = tonumber(damage) or 0, source = text, group = group,
				weapon = weapon or nil, from = from })
			if Config.Values.sv_damagelog ~= true then return end
			Glacier.Tell(victim, ("[damage] -%d %s from %s"):format(
				tonumber(damage) or 0, tostring(group or "?"), text))
		end)
		if ok then return end
		task.wait(0.25)
	until os.clock() > deadline
end)

task.spawn(function()
	while true do
		for _, plr in ipairs(Players:GetPlayers()) do
			local ok, seconds = pcall(plr.GetNetworkPing, plr)
			if ok and type(seconds) == "number" then
				plr:SetAttribute("Ping", math.floor(seconds * 1000 + 0.5))
			end
		end
		task.wait(PING_EVERY)
	end
end)
