-- ModuleScript: TriggerFX
-- Parent: Player
--
-- TRIGGERS on your own screen (ReplicatedStorage.GlacierModules.Triggers): their Behavior's
-- client.OnEnter / OnStay / OnLeave, for you only -- a tint as you walk into
-- a radiation field, a hum, a shake. The server runs the rest (TriggerServer)
-- and is what hurts you; this is how it looks and sounds to you.
--
-- ctx: instance (the trigger), player (you), dt (OnStay), Glacier.

local CollectionService = game:GetService("CollectionService")
local Players           = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Glacier      = require(ReplicatedStorage:WaitForChild("Glacier"))
local GameClock    = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("GameClock"))
local PropBehavior = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("PropBehavior"))
local Triggers     = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("Triggers"))
local State        = require(script.Parent.State)

local TriggerFX = {}

local STEP = 0.1
local me = Players.LocalPlayer
local inside = {}   -- [trigger] = true

local function call(trigger, hook, dt)
	PropBehavior.Call(trigger, "client", hook, {
		instance = trigger, player = me, dt = dt, Glacier = Glacier,
	})
end

local function step(dt)
	local body = State.playerBody
	local alive = body and body.Parent and State.playerPuppet ~= nil
	local at = alive and body.Position or nil
	local now = {}
	if at then
		for _, trigger in ipairs(CollectionService:GetTagged(Triggers.TAG)) do
			if trigger:IsA("BasePart") and trigger:IsDescendantOf(workspace)
				and Triggers.Enabled(trigger) and Triggers.For(trigger, "player")
				and Triggers.Contains(trigger, at) then
				now[trigger] = true
			end
		end
	end
	for trigger in pairs(now) do
		if inside[trigger] then call(trigger, "OnStay", dt) else call(trigger, "OnEnter", dt) end
	end
	for trigger in pairs(inside) do
		if not now[trigger] then call(trigger, "OnLeave", dt) end
	end
	inside = now
end

function TriggerFX.Init()
	task.spawn(function()
		while true do
			local waited = GameClock.Wait(STEP)
			local ok, err = pcall(step, waited)
			if not ok then warn("[TriggerFX] " .. tostring(err)) end
		end
	end)
end

return TriggerFX
