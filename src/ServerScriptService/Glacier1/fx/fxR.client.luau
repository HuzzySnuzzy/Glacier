-- screengui fx
-- localscript fxR.lua

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local gui = script.Parent
local fx_Death = ReplicatedStorage:WaitForChild("GlacierRemotes"):WaitForChild("fx_Death")

fx_Death.OnClientEvent:Connect(function()
	gui.Black.Visible = true
	task.wait(1)
	gui.Black.Visible = false
end)