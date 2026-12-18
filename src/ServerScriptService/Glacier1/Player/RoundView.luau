-- ModuleScript: Player/RoundView
-- THE ROUND YOU CAN SEE IN THE GUN (ReplicatedStorage.GlacierModules.LoadedRound) -- a
-- rocket in an RPG's tube -- hidden once it is fired, and back as the
-- reload puts the next one in: at the reload animation's event
-- (loadedRound.marker), or when the reload finishes.
--
--   YOURS      by your own magazine (State.currentAmmo): in the viewmodel
--              and on your body, the moment you fire.
--   OTHERS'    players' and NPCs': by the server's word -- the RoundLoaded
--              attribute it keeps on the gun in their hands -- and the
--              event in their reload animation as this screen plays it.
--
-- Hidden by Transparency, put back as it was; Shells.Hook and
-- Shells.Reloaded tell it about animations and reloads, init.client
-- updates it every frame.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local CollectionService = game:GetService("CollectionService")

local LoadedRound = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("LoadedRound"))
local State = require(script.Parent:WaitForChild("State"))

local RoundView = {}

local RELOAD_TRACKS = { "Reload", "ReloadEmpty", "ReloadStart", "ReloadShell" }
local EVERY = 0.05   -- seconds between looks

local weak = { __mode = "k" }
local original = setmetatable({}, weak)       -- [part or decal] = its own Transparency
local found = setmetatable({}, weak)          -- [gun] = { name, list }
local hooked = setmetatable({}, weak)         -- [AnimationTrack] = true
local remoteBack = setmetatable({}, weak)     -- [held gun] = true: its reload's event has passed
local lastLoaded = setmetatable({}, weak)     -- [held gun] = the RoundLoaded last seen
local ownBack = false                         -- your reload's event has passed
local nextAt = 0

local function partsOf(gun, name)
	local c = found[gun]
	if c and c.name == name then return c.list end
	local list = {}
	local round = gun:FindFirstChild(name, true)
	if round then
		if round:IsA("BasePart") then table.insert(list, round) end
		for _, d in ipairs(round:GetDescendants()) do
			if d:IsA("BasePart") or d:IsA("Decal") or d:IsA("Texture") then table.insert(list, d) end
		end
	end
	found[gun] = { name = name, list = list }
	return list
end

local function setHidden(gun, name, hidden)
	if not (gun and gun.Parent and type(name) == "string") then return end
	for _, p in ipairs(partsOf(gun, name)) do
		if hidden then
			if original[p] == nil then original[p] = p.Transparency end
			if p.Transparency ~= 1 then p.Transparency = 1 end
		elseif original[p] ~= nil then
			p.Transparency = original[p]
			original[p] = nil
		end
	end
end

-- Your reload starting: the round is not back until its event (or the end).
function RoundView.ReloadStarted()
	ownBack = false
end

-- A weapon's animations, loaded (Shells.Hook): the reload's event puts the
-- round back. `whose`: "viewmodel", "self" or "remote" (with `model`).
function RoundView.Hook(tracks, stats, whose, model)
	local cfg = LoadedRound.Of(stats)
	if not (cfg and cfg.marker and type(tracks) == "table") then return end
	for _, name in ipairs(RELOAD_TRACKS) do
		local track = tracks[name]
		if track and not hooked[track] then
			hooked[track] = true
			local function back()
				if whose == "remote" then
					local holding = model and model:FindFirstChild("Holding")
					if holding then remoteBack[holding] = true end
				else
					ownBack = true
				end
			end
			pcall(function() track:GetMarkerReachedSignal(cfg.marker):Connect(back) end)
			pcall(function()
				track.KeyframeReached:Connect(function(keyframe)
					if keyframe == cfg.marker then back() end
				end)
			end)
		end
	end
end

function RoundView.Update()
	local now = os.clock()
	if now < nextAt then return end
	nextAt = now + EVERY

	-- Yours, by your magazine.
	local cfg = LoadedRound.Of(State.currentWeaponStats)
	local puppet = State.playerPuppet
	if cfg then
		local empty = (tonumber(State.currentAmmo) or 0) <= 0
		local hidden = empty and not (State.isReloading and ownBack)
		local vm = State.viewmodel
		setHidden(vm and vm:FindFirstChild("LocalWeapon"), cfg.part, hidden)
		setHidden(puppet and puppet:FindFirstChild("Holding"), cfg.part, hidden)
	end

	-- Everyone else's, by the server's word and their reload's event.
	for _, holding in ipairs(CollectionService:GetTagged(LoadedRound.TAG)) do
		if holding.Parent and (puppet == nil or holding.Parent ~= puppet) then
			local loaded = holding:GetAttribute("RoundLoaded")
			if lastLoaded[holding] ~= loaded then
				lastLoaded[holding] = loaded
				if loaded == false then remoteBack[holding] = nil end
			end
			setHidden(holding, holding:GetAttribute("RoundPart"), loaded == false and not remoteBack[holding])
		end
	end
end

return RoundView
