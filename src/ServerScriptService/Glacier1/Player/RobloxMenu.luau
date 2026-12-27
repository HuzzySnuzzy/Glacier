-- ModuleScript: Player/RobloxMenu -- the RESPAWN button in Roblox's own menu (Esc).
--
--   roblox_allowrespawn 1   it works: you die where you stand, and come back the way the
--                           mode brings anybody back (Glacier.Kill; the server's
--                           PlayerLifecycleServer does it)
--   roblox_allowrespawn 0   it is greyed out. (By itself it would look for a Roblox
--                           character, find none, and do nothing at all.)
--
-- Changes at once while you play: a pack turns it on for its own mode.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterGui = game:GetService("StarterGui")

local Config = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("Config"))

local RobloxMenu = {}

local pressed = nil
local turn = 0

local function apply()
	turn += 1
	local mine = turn
	local what = Config.Values.roblox_allowrespawn == true and pressed or false
	-- (Roblox's scripts have to be up before they can be told: asked until they agree.)
	task.spawn(function()
		for _ = 1, 120 do
			if turn ~= mine then return end
			if pcall(StarterGui.SetCore, StarterGui, "ResetButtonCallback", what) then return end
			task.wait(0.5)
		end
	end)
end

function RobloxMenu.Init()
	if pressed then return end
	pressed = Instance.new("BindableEvent")
	pressed.Name = "GlacierRespawn"
	pressed.Event:Connect(function()
		if Config.Values.roblox_allowrespawn ~= true then return end
		local remotes = ReplicatedStorage:FindFirstChild("GlacierRemotes")
		local ask = remotes and remotes:FindFirstChild("RobloxRespawn")
		if ask then ask:FireServer() end
	end)
	Config.OnChange("roblox_allowrespawn", apply)
	apply()
end

return RobloxMenu
