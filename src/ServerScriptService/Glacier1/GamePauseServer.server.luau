-- Script: GamePauseServer
-- child of Glacier1
--
-- EVERYONE'S PAUSE MENU UP: THE GAME WAITS (sv_pause_all; Zombies turns it on).
-- Time eases down and stops, and eases back as soon as one of them resumes --
-- alone, that is simply a pause. Every timer that counts in game time stops
-- with it (GlacierModules/GameClock): zombies, bleeding out, power-ups, the
-- next round.
--
-- Each screen says when its menu goes up or down (Player/PauseSay); a menu of
-- Roblox's own counts as well. What is made of it, for the menus to show:
--
--   ReplicatedStorage.GlacierPaused   true while the game is stopped for it
--   ReplicatedStorage.GlacierPausers  "1/3": how many are paused, of how many
--                                     (nil with nobody paused, or none of this on)
--
-- WHO COUNTS: every player in the server, those who are out and watching too --
-- a game somebody is following is not stopped under them. Not one who is still
-- on the way in, with neither a menu nor a body yet. And there is nothing to
-- pause until somebody is alive.

local Players           = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Glacier  = require(ReplicatedStorage:WaitForChild("Glacier"))
local Config   = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("Config"))
local Registry = require(script.Parent:WaitForChild("Registry"))

local LOOK_EVERY = 0.1   -- real seconds: the game's own have stopped

local said = {}    -- [Player] = their menu is up
local here = {}    -- [Player] = has had a menu or a body: in the game, not on the way to it

Glacier.EnsureRemote("PauseSaid").OnServerEvent:Connect(function(plr, up)
	said[plr] = up == true
end)
Players.PlayerRemoving:Connect(function(plr)
	said[plr], here[plr] = nil, nil
end)

-- How many are paused, of how many, and whether any of them is alive.
local function count()
	local up, of, living = 0, 0, false
	for _, plr in ipairs(Players:GetPlayers()) do
		local alive = Glacier.IsAlive(plr)
		living = living or alive
		here[plr] = here[plr] or alive or said[plr]
		if here[plr] then
			of += 1
			if said[plr] then up += 1 end
		end
	end
	return up, of, living
end

local function look()
	local up, of, living = 0, 0, false
	if Config.Get("sv_pause_all") == true then up, of, living = count() end
	local stop = living and of > 0 and up == of
	Registry.TimeScale.Pause(stop)
	ReplicatedStorage:SetAttribute("GlacierPaused", stop or nil)
	ReplicatedStorage:SetAttribute("GlacierPausers", living and up > 0 and ("%d/%d"):format(up, of) or nil)
end

while true do
	task.wait(LOOK_EVERY)
	if Registry.TimeScale then
		local ok, err = pcall(look)
		if not ok then warn("[GamePause] " .. tostring(err)) task.wait(1) end
	end
end
