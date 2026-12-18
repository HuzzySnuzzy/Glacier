-- Script: DummyServer
-- Parent: Glacier1
--
-- TRAINING DUMMIES: anything tagged TrainingDummy (the dev map's range has
-- three). They are ordinary Humanoid models to the weapon code -- hit by
-- the part the shot met, so a head is a headshot -- and this only makes
-- them get back up, sv_dummy_respawn seconds after they die, at full health.
-- A dead one stays down meanwhile, so a kill reads as one.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local GameClock = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("GameClock"))

local Config = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("Config"))
local Health = require(script.Parent:WaitForChild("Health"))

local TAG = "TrainingDummy"

local function ready(model)
	if model:IsA("Model") and model:GetAttribute("Health") == nil then
		Health.Setup(model)
	end
end

CollectionService:GetInstanceAddedSignal(TAG):Connect(ready)
for _, model in ipairs(CollectionService:GetTagged(TAG)) do ready(model) end

Health.Killed.Event:Connect(function(model)
	if not (model and CollectionService:HasTag(model, TAG)) then return end
	local delay = math.max(tonumber(Config.Values.sv_dummy_respawn) or 3, 0)
	GameClock.Delay(delay, function()
		if model.Parent and model:GetAttribute("Dead") then
			Health.Revive(model)
		end
	end)
end)
