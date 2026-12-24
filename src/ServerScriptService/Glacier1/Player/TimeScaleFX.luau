-- ModuleScript: Player/TimeScaleFX
--
-- WHAT ROBLOX MOVES ON ITS OWN, AT host_timescale. The engine's own motion
-- -- players, NPCs, grenades, tracers, animations, sounds -- already runs on
-- game time (State.gameTime, ReplicatedStorage.GlacierModules.GameClock). These do not, so
-- they are told:
--
--   every ParticleEmitter   its TimeScale: its own (a map's slow smoke stays
--                           slow) times host_timescale
--   every Sound in the      its speed, the same way (Player/SoundClock): a
--   world                   map's hum, a breaking crate, a soldier's line
--   the loose parts this    a breaking prop's shards and shells (in BulletFX),
--   client makes itself     ragdolls (in Ragdolls): their speed times each
--                           change of the scale. Gravity, the other half, is
--                           set for everyone by the server (TimeScaleServer),
--                           as is the speed of loose parts the server owns.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GameClock = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("GameClock"))

local SoundClock = require(script.Parent:WaitForChild("SoundClock"))

local TimeScaleFX = {}

-- [ParticleEmitter] = its own TimeScale, for as long as it is in the world.
-- (Not weak keys: Roblox may drop such an entry while the emitter is still
-- there, and it would stay slow.)
local base = {}

local function track(inst)
	if inst:IsA("ParticleEmitter") then
		if base[inst] == nil then base[inst] = inst.TimeScale end
		inst.TimeScale = base[inst] * GameClock.Scale()
	elseif inst:IsA("Sound") or inst:IsA("AudioPlayer") then
		SoundClock.Track(inst)
	end
end

-- Out of the world (put away, or gone for good): its own again, so that it is
-- right wherever it is used next.
local function release(inst)
	if base[inst] ~= nil then
		inst.TimeScale = base[inst]
		base[inst] = nil
	elseif inst:IsA("Sound") or inst:IsA("AudioPlayer") then
		SoundClock.Release(inst)
	end
end

local started = false

function TimeScaleFX.Init()
	if started then return end
	started = true
	for _, d in ipairs(workspace:GetDescendants()) do track(d) end
	workspace.DescendantAdded:Connect(track)
	workspace.DescendantRemoving:Connect(release)

	GameClock.ScaleChanged:Connect(function(new, old)
		for emitter, own in pairs(base) do emitter.TimeScale = own * new end
		for _, name in ipairs({ "BulletFX", "Ragdolls" }) do
			local fx = workspace:FindFirstChild(name)
			if fx then GameClock.RescaleVelocities(fx:GetDescendants(), new / old) end
		end
	end)
end

return TimeScaleFX
