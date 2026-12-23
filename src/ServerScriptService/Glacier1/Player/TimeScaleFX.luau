-- ModuleScript: Player/TimeScaleFX
--
-- WHAT ROBLOX MOVES ON ITS OWN, AT host_timescale. The engine's own motion
-- -- players, NPCs, grenades, tracers, animations, sounds -- already runs on
-- game time (State.gameTime, ReplicatedStorage.GlacierModules.GameClock). These do not, so
-- they are told:
--
--   every ParticleEmitter   its TimeScale: its own (a map's slow smoke stays
--                           slow) times host_timescale
--   the loose parts this    a breaking prop's shards and shells (in BulletFX),
--   client makes itself     ragdolls (in Ragdolls): their speed times each
--                           change of the scale. Gravity, the other half, is
--                           set for everyone by the server (TimeScaleServer),
--                           as is the speed of loose parts the server owns.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GameClock = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("GameClock"))

local TimeScaleFX = {}

local base = setmetatable({}, { __mode = "k" })   -- [ParticleEmitter] = its own TimeScale

local function track(inst)
	if inst:IsA("ParticleEmitter") and base[inst] == nil then
		base[inst] = inst.TimeScale
		inst.TimeScale = base[inst] * GameClock.Scale()
	end
end

local started = false

function TimeScaleFX.Init()
	if started then return end
	started = true
	for _, d in ipairs(workspace:GetDescendants()) do track(d) end
	workspace.DescendantAdded:Connect(track)

	GameClock.ScaleChanged:Connect(function(new, old)
		for emitter, own in pairs(base) do
			if emitter.Parent then emitter.TimeScale = own * new end
		end
		for _, name in ipairs({ "BulletFX", "Ragdolls" }) do
			local fx = workspace:FindFirstChild(name)
			if fx then GameClock.RescaleVelocities(fx:GetDescendants(), new / old) end
		end
	end)
end

return TimeScaleFX
