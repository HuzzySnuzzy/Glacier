-- ModuleScript: SoundReceiver
-- Parent: Player
--
-- A sound by its id, at a place, for everyone (Glacier.SoundAt): played from
-- a part of its own that goes when it has ended. In the world, so it follows
-- host_timescale like the rest (Player/TimeScaleFX).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local GameClock = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("GameClock"))

local LONGEST = 60   -- seconds of game time it is kept, if it never says it has ended

local SoundReceiver = {}

function SoundReceiver.Init()
	local event = ReplicatedStorage:WaitForChild("GlacierRemotes"):WaitForChild("SoundReceiver")
	event.OnClientEvent:Connect(function(pos, id)
		local at = Instance.new("Part")
		at.Name = "GlacierSoundAt"
		at.Anchored = true
		at.CanCollide, at.CanQuery, at.CanTouch = false, false, false
		at.Transparency = 1
		at.Size = Vector3.new(0.2, 0.2, 0.2)
		at.Position = pos
		local sound = Instance.new("Sound")
		sound.SoundId = "rbxassetid://" .. id
		sound.Volume = 1
		sound.RollOffMaxDistance = 10000
		sound.RollOffMinDistance = 10000
		sound.Parent = at
		at.Parent = workspace
		sound.Ended:Once(function() at:Destroy() end)
		sound:Play()
		GameClock.Debris(at, LONGEST)
	end)
end

return SoundReceiver
