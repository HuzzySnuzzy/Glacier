-- Script: FlashlightServer
-- A player's FLASHLIGHT (Player/Flashlight), told to everyone: the client
-- says on or off; this marks their puppet (`Flashlight`), which every other
-- client lights a beam from, and plays the click to those near (the one who
-- clicked heard it already). A new body starts with it off.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Glacier = require(ReplicatedStorage:WaitForChild("Glacier"))
local SoundKeys = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("SoundKeys"))

local ATTR = "Flashlight"
local MIN_GAP = 0.08   -- seconds: faster toggling than this is ignored

local remote = Glacier.EnsureRemote("FlashlightToggle")
local last = {}

remote.OnServerEvent:Connect(function(plr, state)
	local now = os.clock()
	if last[plr] and now - last[plr] < MIN_GAP then return end
	last[plr] = now
	local puppet = Glacier.PuppetOf(plr)
	if not puppet then return end
	state = state == true
	if (puppet:GetAttribute(ATTR) == true) == state then return end
	puppet:SetAttribute(ATTR, state or nil)

	local head = puppet:FindFirstChild("Head")
	local at = head and head.Position or puppet:GetPivot().Position
	local def = SoundKeys.Defs.flashlight
	local fx = (ReplicatedStorage:FindFirstChild("GlacierRemotes") or ReplicatedStorage):FindFirstChild("SoundFX")
	if def and fx then
		local reach = (def.range or 25) * 1.25
		for _, other in ipairs(Players:GetPlayers()) do
			local theirs = other ~= plr and Glacier.PuppetOf(other)
			if theirs and (theirs:GetPivot().Position - at).Magnitude <= reach then
				fx:FireClient(other, "shot", "flashlight", at, state and 1.05 or 0.95, 1)
			end
		end
	end
end)

Players.PlayerRemoving:Connect(function(plr) last[plr] = nil end)
