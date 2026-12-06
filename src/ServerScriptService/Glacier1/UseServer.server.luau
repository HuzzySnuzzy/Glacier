-- Script: UseServer
-- Parent: Glacier1
--
-- +USE ON A TAGGED THING. Anything tagged GlacierUse already shows a prompt
-- (Player/Interact); pressing the key sends the thing the prompt named here,
-- and once it passes the checks below it fires the server signal
--
--   Glacier.On("Used", function(player, instance) ... end)
--
-- which is where a door, a crate or a terminal decides what using it does.
-- The engine itself attaches no meaning: it only guarantees that whoever
-- hears the signal is hearing about a real, alive player within reach of a
-- real tagged thing in the world.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")

local Config = require(ReplicatedStorage:WaitForChild("Config"))
local Glacier = require(ReplicatedStorage:WaitForChild("Glacier"))

local TAG = "GlacierUse"   -- Player/Interact.TAG; keep in step

local remote = Glacier.EnsureRemote("UseTagged", "RemoteEvent")

-- The bindable behind Glacier.On("Used"). Find-or-create, exactly as the
-- facade does it, so neither has to run first.
local ServerStorage = game:GetService("ServerStorage")
local usedEvent = ServerStorage:FindFirstChild("OnUsed")
if not usedEvent then
	usedEvent = Instance.new("BindableEvent")
	usedEvent.Name = "OnUsed"
	usedEvent.Parent = ServerStorage
end

-- Ten a second is more than a hand can press; more than that is a macro.
local RATE = 10
local last = {}   -- [player] = os.clock() of the last accepted use
-- UseCooldown (an attribute on the thing): seconds before anyone can use it
-- again -- a button that should not be mashed, a dispenser.
local readyAt = setmetatable({}, { __mode = "k" })   -- [instance] = os.clock()

Players.PlayerRemoving:Connect(function(plr) last[plr] = nil end)

-- How far the player is from the thing's SURFACE, near enough: from its
-- centre, less half its size. A long table is used from its end, not only
-- from beside its middle -- the same allowance Interact makes when it offers
-- the prompt, so the server does not refuse what the client was shown.
local function reach(at, instance)
	local cf, size
	if instance:IsA("BasePart") then
		cf, size = instance.CFrame, instance.Size
	elseif instance:IsA("Model") then
		cf, size = instance:GetBoundingBox()
	elseif instance:IsA("Attachment") then
		cf, size = instance.WorldCFrame, Vector3.zero
	else
		return math.huge
	end
	local local_ = cf:PointToObjectSpace(at)
	local half = size / 2
	local outside = Vector3.new(
		math.max(math.abs(local_.X) - half.X, 0),
		math.max(math.abs(local_.Y) - half.Y, 0),
		math.max(math.abs(local_.Z) - half.Z, 0))
	return outside.Magnitude
end

remote.OnServerEvent:Connect(function(plr, instance)
	if typeof(instance) ~= "Instance" then return end
	if not CollectionService:HasTag(instance, TAG) then return end
	if not instance:IsDescendantOf(workspace) then return end
	if not Glacier.IsAlive(plr) then return end

	local now = os.clock()
	if last[plr] and now - last[plr] < 1 / RATE then return end

	-- WHERE THE PLAYER IS, which on the server is the PUPPET: the client
	-- moves its own hull and syncs the puppet, so the server's RawBody sits
	-- wherever they spawned. Measuring from it refused every use made more
	-- than a few studs from the spawn point. Same source the weapon pickup
	-- range uses.
	local at = Glacier.PositionOf(plr, "player")
	if not at then return end
	-- The prompt's own range, with slack for the client having measured from
	-- its own (newer) position, and for the puppet's root sitting above the
	-- hull's centre.
	local range = (tonumber(Config.Values.sv_pickupRange) or 12) + 4
	if reach(at, instance) > range then return end

	-- Switched off (UseEnabled = false: a locked door, a spent terminal), or
	-- broken (a Destructible at 0): there is nothing to use.
	if instance:GetAttribute("UseEnabled") == false or instance:GetAttribute("Broken") == true then return end
	local cooldown = tonumber(instance:GetAttribute("UseCooldown")) or 0
	if cooldown > 0 then
		if readyAt[instance] and now < readyAt[instance] then return end
		readyAt[instance] = now + cooldown
	end

	last[plr] = now
	-- Heard by Glacier.On("Used") -- and by PropServer, which runs the
	-- thing's own Behavior module (server.OnUse).
	usedEvent:Fire(plr, instance)
end)
