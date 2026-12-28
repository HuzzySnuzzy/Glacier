-- ModuleScript: Player/TravelScreen
--
-- THE LOADING SCREEN BETWEEN TWO SERVERS (docs/HUB.md): off to a match, or
-- back to the main menu. Roblox shows its own while a player is sent along
-- unless it is given one, and forgets the one it was given each time; so each
-- time the server says you are going somewhere, it is given ours
-- (ReplicatedFirst/LoadLook) saying where to. It goes up here as the teleport
-- begins, stays up while the other server starts, and that one's LoadScreen
-- carries on with it.
--
--   TravelScreen.Going(status, where, game, tips)   about to be sent: "JOINING",
--                                             "HARDPOINT  /  ICEBREAKER", "mp", and
--                                             that game's own tips (Hub.Tips)
--   TravelScreen.Going(nil)                   not after all

local Players = game:GetService("Players")
local ReplicatedFirst = game:GetService("ReplicatedFirst")
local RunService = game:GetService("RunService")
local TeleportService = game:GetService("TeleportService")

local TravelScreen = {}

local STUCK = 45     -- seconds it is up at most: still here by then, and we are not going

local plr = Players.LocalPlayer
local LoadLook = nil
local screen = nil     -- LoadLook's, ready for the next teleport
local shown = 0        -- how many times it has gone up or down

local function hide()
	shown = shown + 1
	if screen then screen:Hide() end
end

local function give()
	pcall(function() TeleportService:SetTeleportGui(screen.gui) end)
end

local function onTeleport(state)
	if not screen then return end
	if state == Enum.TeleportState.Failed then
		-- (The server tries again, or says it is off: Going(nil). Up all the while, not
		-- down and up again with each try; and given anew, for the next.)
		if screen.gui.Parent then screen:Status("TRYING AGAIN") end
		give()
		return
	end
	if screen.gui.Parent then return end
	shown = shown + 1
	local mine = shown
	screen:Show(plr:WaitForChild("PlayerGui"))
	task.delay(STUCK, function()
		if shown == mine then hide() end
	end)
end

function TravelScreen.Going(status, where, game_, tips)
	-- (In Studio nobody is sent anywhere: the match is played right here.)
	if RunService:IsStudio() then return end
	if status == nil then
		hide()
		if screen then screen.gui:Destroy() end
		screen = nil
		return
	end
	if LoadLook == nil then
		local module = ReplicatedFirst:WaitForChild("LoadLook", 5)
		if not module then return end
		LoadLook = require(module)
		plr.OnTeleport:Connect(onTeleport)
	end
	screen = screen or LoadLook.new()
	screen:Status(status)
	screen:Where(where)
	screen:For(game_, tips)
	give()
end

return TravelScreen
