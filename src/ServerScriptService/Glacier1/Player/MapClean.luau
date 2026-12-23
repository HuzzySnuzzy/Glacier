-- ModuleScript: MapClean
-- Parent: Player
--
-- WHAT A FIGHT LEFT ON THIS SCREEN, gone at once: the ragdolls and what came
-- off them, blood, bullet holes, scorch marks, shells, shards. All of it is
-- drawn by each client for itself, so the server can only say when: MapServer,
-- when a map is put back as it was between two rounds (Glacier.CleanMap) or
-- goes for another.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Player = script.Parent
local CLEAR = {
	{ "Ragdoll", "Clear" },
	{ "Gore", "Clear" },
	{ "ImpactFX", "ClearHoles" },
	{ "Explosions", "Clear" },
	{ "Shells", "Clear" },
	{ "PropFX", "Clear" },
}

local MapClean = {}

function MapClean.Now()
	for _, c in ipairs(CLEAR) do
		local ok, err = pcall(function() require(Player:WaitForChild(c[1]))[c[2]]() end)
		if not ok then warn(("[MapClean] %s: %s"):format(c[1], tostring(err))) end
	end
end

function MapClean.Init()
	local remote = (ReplicatedStorage:FindFirstChild("GlacierRemotes") or ReplicatedStorage):WaitForChild("MapCleanFX", 60)
	if not remote then
		warn("[MapClean] MapCleanFX remote missing -- what a round leaves behind stays until it fades")
		return
	end
	remote.OnClientEvent:Connect(MapClean.Now)
end

return MapClean
