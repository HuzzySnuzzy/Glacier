-- Script: Glacier1/FolderStyleServer
-- Folder icons and tints (ReplicatedStorage.GlacierModules.FolderStyle) on what the server
-- has and makes while a test runs in Studio: the packs it installs, the map
-- it loads, the folders systems make (Ragdolls, NPCs, ZombiesPowerups...).
-- The client controller does the same for its own. Studio only: in a live
-- game nobody sees the Explorer, so it costs nothing there.

local RunService = game:GetService("RunService")
if not RunService:IsStudio() then return end

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local FolderStyle = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("FolderStyle"))

-- A beat after boot, once the packs are in: everything there is, then what
-- comes later.
task.delay(2, function()
	for _, root in ipairs({ ReplicatedStorage, ServerStorage, ServerScriptService, workspace }) do
		local ok = pcall(FolderStyle.ApplyAll, root)
		if not ok or FolderStyle.Supported() == false then return end
	end
	for _, root in ipairs({ ReplicatedStorage, ServerStorage, workspace }) do
		FolderStyle.Watch(root)
	end
end)
