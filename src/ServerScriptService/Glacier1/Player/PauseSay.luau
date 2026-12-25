-- ModuleScript: PauseSay
-- Parent: Player
--
-- TELLS THE SERVER WHEN YOU ARE PAUSED: the pause menu is up (with anything
-- opened from it over it), or Roblox's own. With everybody's up the game waits
-- (GamePauseServer, sv_pause_all). Said only as it changes; what the server
-- makes of it comes back as GlacierPaused and GlacierPausers, which the menu
-- shows (FrontMenu).

local GuiService        = game:GetService("GuiService")
local Players           = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService        = game:GetService("RunService")

local PauseSay = {}

function PauseSay.Init()
	task.spawn(function()
		local menu = Players.LocalPlayer:WaitForChild("PlayerGui"):WaitForChild("menu")
		local remote = ReplicatedStorage:WaitForChild("GlacierRemotes"):WaitForChild("PauseSaid", math.huge)
		local last = nil
		RunService.Heartbeat:Connect(function()
			local up = menu.Enabled or GuiService.MenuIsOpen
			if up == last then return end
			last = up
			remote:FireServer(up)
		end)
	end)
end

return PauseSay
