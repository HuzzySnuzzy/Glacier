-- ModuleScript: Glacier1/SpawnEffects -- a player's own SPAWN EFFECT (Roblox Plus), as
-- they come in and each time they come back.
--
--   roblox_spawneffects 1   played, for whoever has one
--   roblox_spawneffects 0   never (what a mode that says nothing gets)
--
-- ROBLOX PLAYS IT, NOT US: there is no call that plays one, only Player:LoadCharacterAsync
-- does, on the character it makes. Nobody has a Roblox character here, so one is made for
-- the effect alone: with your new body, unseen, touching nothing, hung on the body's root so
-- that it goes where you go, and gone again after a few seconds.
--
-- ALSO NEEDED, both Roblox's: the player has Roblox Plus and wears an effect, and the place
-- has it on (Studio: File > Avatar Settings > Enable Spawn Effects).
--
-- WHAT A CHARACTER COMING IN DOES BESIDES, and is kept from:
--   * the PlayerGui is emptied, and the engine's scripts for a player live there. Told not to
--     (ResetPlayerGuiOnSpawn), and looked at after: if the scripts went all the same, this
--     turns itself off for the rest of the server and says so in the Output.
--   * a ForceField from the spawn, which stops the effect: it is put down on a spawn of its
--     own, with none.
--   * the camera, the thumbstick, the footsteps: Player/SpawnGuard, on the player's side.
--
-- Plain Lua 5.1, for tools/test_spawneffects.lua.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterGui = game:GetService("StarterGui")

local Config = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("Config"))

local SpawnEffects = {}

SpawnEffects.NAME = "GlacierSpawnEffect"     -- the character's name while it is here
SpawnEffects.SECONDS = 6                     -- how long it stays
SpawnEffects.MARK = "RBX_spawnEffect"        -- on the effect's own things, as Roblox makes them

local LIMBS = {
	Head = true, Torso = true, HumanoidRootPart = true,
	["Left Arm"] = true, ["Right Arm"] = true, ["Left Leg"] = true, ["Right Leg"] = true,
	UpperTorso = true, LowerTorso = true,
	LeftUpperArm = true, LeftLowerArm = true, LeftHand = true,
	RightUpperArm = true, RightLowerArm = true, RightHand = true,
	LeftUpperLeg = true, LeftLowerLeg = true, LeftFoot = true,
	RightUpperLeg = true, RightLowerLeg = true, RightFoot = true,
}

local broken = false
local running = {}      -- [Player] = the turn it is on

-- Is this one of the effect's own things? (Marked, or inside something marked.)
local function ofEffect(d, model)
	while d and d ~= model do
		if d:GetAttribute(SpawnEffects.MARK) ~= nil then return true end
		d = d.Parent
	end
	return false
end

-- WHAT IS HIDDEN is the character: its limbs, its face, what it wears. Whatever else is on
-- it is left as it came, marked or not: that is the effect.
local function hush(d, model)
	if d:IsA("BasePart") then
		d.CanCollide, d.CanQuery, d.CanTouch, d.AudioCanCollide = false, false, false, false
		d.Massless = true
	end
	if d:IsA("ForceField") then
		d:Destroy()
		return
	end
	if ofEffect(d, model) then return end
	if d:IsA("LuaSourceContainer") then
		d:Destroy()
	elseif d:IsA("BasePart") then
		if (d.Parent == model and LIMBS[d.Name]) or d:FindFirstAncestorOfClass("Accessory") then
			d.Transparency = 1
		end
	elseif d:IsA("Decal") then
		if d.Parent and d.Parent.Name == "Head" then d.Transparency = 1 end
	elseif d:IsA("Humanoid") then
		d.EvaluateStateMachine = false
		d.RequiresNeck, d.BreakJointsOnDeath = false, false
		d.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
		d.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
	end
end

local function hush1(model, char)
	model.Name = SpawnEffects.NAME
	for _, d in ipairs(model:GetDescendants()) do hush(d, model) end
	char.added = model.DescendantAdded:Connect(function(d) hush(d, model) end)
end

-- Is there anything of theirs to play? Only somebody with Plus can have one, so nobody else
-- is given a character. (Asked in a pcall: Roblox added the property in 2026.)
function SpawnEffects.Has(plr)
	local ok, has = pcall(function() return plr.HasRobloxSubscription end)
	return ok and has == true
end

function SpawnEffects.Wanted(plr)
	return Config.Values.roblox_spawneffects == true and not broken and SpawnEffects.Has(plr)
end

local function finish(plr, turn, char)
	if char.done then return end
	char.done = true
	if char.added then char.added:Disconnect() end
	if char.came then char.came:Disconnect() end
	if char.spot then char.spot:Destroy() end
	local model = char.model
	if model then
		if plr.Parent and plr.Character == model then plr.Character = nil end
		model:Destroy()
	end
	if running[plr] == turn then running[plr] = nil end
end

local turns = 0

-- body: the player's RawBody, with its Puppet on it. Yields; call it in a thread of its own.
function SpawnEffects.Play(plr, body)
	if not SpawnEffects.Wanted(plr) or running[plr] then return false end
	local puppet = body and body:FindFirstChild("Puppet")
	local root = puppet and puppet:FindFirstChild("HumanoidRootPart")
	if not root then return false end

	turns = turns + 1
	local turn = turns
	running[plr] = turn
	pcall(function() StarterGui.ResetPlayerGuiOnSpawn = false end)
	local gui = plr:FindFirstChild("PlayerGui")
	local engine = gui and gui:FindFirstChild("Player")

	local char = {}
	local spot = Instance.new("SpawnLocation")
	spot.Name = "GlacierSpawnEffectSpot"
	spot.Anchored, spot.Transparency = true, 1
	spot.CanCollide, spot.CanQuery, spot.CanTouch = false, false, false
	spot.Neutral, spot.AllowTeamChangeOnTouch, spot.Duration = true, false, 0
	spot.Size = Vector3.new(1, 1, 1)
	spot.CFrame = root.CFrame * CFrame.new(0, -3.5, 0)
	spot.Parent = workspace
	char.spot = spot

	-- (Hidden as it is handed over, before it is in the world for anybody to see.)
	char.came = plr.CharacterAdded:Connect(function(model)
		if char.done or char.model then return end
		char.model = model
		hush1(model, char)
	end)
	local before = plr.RespawnLocation
	plr.RespawnLocation = spot
	local ok, why = pcall(function() plr:LoadCharacterAsync() end)
	if plr.Parent then plr.RespawnLocation = before end

	local model = char.model or plr.Character
	if not ok or not model or not plr.Parent or not root:IsDescendantOf(workspace) then
		char.model = model
		finish(plr, turn, char)
		if not ok then warn("[SpawnEffects] " .. tostring(why)) end
		return false
	end
	if not char.model then
		char.model = model
		hush1(model, char)
	end

	local own = model:FindFirstChild("HumanoidRootPart")
	if own then
		model:PivotTo(root.CFrame)
		local weld = Instance.new("Weld")
		weld.Name = "SpawnEffectWeld"
		weld.Part0, weld.Part1 = root, own
		weld.Parent = own
		for _, d in ipairs(model:GetDescendants()) do
			if d:IsA("BasePart") and not ofEffect(d, model) then d.Anchored = false end
		end
	end

	-- THE SCRIPTS WENT WITH THE PLAYERGUI AFTER ALL: once is enough. (The server puts them
	-- back within a second, init.server; the player has seen the engine start again.)
	if engine and plr.Parent and engine.Parent ~= gui then
		broken = true
		warn("[SpawnEffects] Roblox emptied the PlayerGui as the character came in, so spawn "
			.. "effects are off for the rest of this server. (roblox_spawneffects)")
	end

	-- Gone after its time, or with the body it is on.
	local last = root.AncestryChanged:Connect(function()
		if not root:IsDescendantOf(workspace) then finish(plr, turn, char) end
	end)
	task.delay(SpawnEffects.SECONDS, function()
		last:Disconnect()
		finish(plr, turn, char)
	end)
	return true
end

function SpawnEffects.Broken() return broken end

Players.PlayerRemoving:Connect(function(plr) running[plr] = nil end)

-- (Set from the start, not only as one plays: it has to have reached the player by then.)
pcall(function() StarterGui.ResetPlayerGuiOnSpawn = false end)

return SpawnEffects
