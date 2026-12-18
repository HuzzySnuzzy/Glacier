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
--
-- ITEMS. A thing can call for items (ReplicatedStorage.GlacierModules.ItemList lists:
-- "Keycard, Battery x2"), counted wherever the player keeps them -- their
-- slots, and every source a pack adds (Glacier.AddItemSource: Entropy
-- Station's backpack):
--
--   UseRequires      needed, and kept (a keycard)
--   UseConsumes      needed, and used up (a fuse, a coin)
--   UseRequiresHeld  true: one of them must be in hand, not only carried
--   UseDeniedText    what the player is told when they come up short
--                    ("Needs Keycard" when left out)
--
-- Short, and it is not used: no cooldown starts, nothing is taken, the
-- signal does not fire, and the player is told why. Otherwise what it uses
-- up is taken, then the signal fires. Either way the player hears back
-- (UseResult), which is when a thing with items runs its client OnUse.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local GameClock = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("GameClock"))
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")

local Config = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("Config"))
local Glacier = require(ReplicatedStorage:WaitForChild("Glacier"))
local ItemList = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("ItemList"))
local Registry = require(script.Parent:WaitForChild("Registry"))

-- OTHER SYSTEMS' SAY in a use: each guard is fn(plr, instance, at) and
-- returns a reason to refuse it (a door locked from this side: MoverServer),
-- or nothing. Refused like a short item list: told why, nothing happens.
Registry.UseGuards = Registry.UseGuards or {}

local TAG = "GlacierUse"   -- Player/Interact.TAG; keep in step

local remote = Glacier.EnsureRemote("UseTagged", "RemoteEvent")
-- To the player who pressed: (instance, accepted, why).
local result = Glacier.EnsureRemote("UseResult", "RemoteEvent")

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
local readyAt = setmetatable({}, { __mode = "k" })   -- [instance] = GameClock.Now(): a cooldown is game time

Players.PlayerRemoving:Connect(function(plr) last[plr] = nil end)

-- A name in a list that is no item: said once per thing, so the map can be
-- fixed, rather than a door nobody can ever open in silence.
local warned = setmetatable({}, { __mode = "k" })
local function listOf(instance, attr)
	local list, unknown = ItemList.Parse(instance:GetAttribute(attr))
	if #unknown > 0 then
		warned[instance] = warned[instance] or {}
		if not warned[instance][attr] then
			warned[instance][attr] = true
			warn(("[Use] %s: %s names %s, which is no item"):format(
				instance:GetFullName(), attr, table.concat(unknown, ", ")))
		end
	end
	return list, unknown
end

-- What the player is short of, if anything: nil when they have it all, or
-- the line to tell them. A name that is no item can never be had: it is
-- short, said by the name as written.
local function shortOf(plr, instance, requires, consumes, unknown)
	if #requires == 0 and #consumes == 0 and #unknown == 0 then return nil end
	local need, order = ItemList.Totals(requires, consumes)
	local missing = {}
	for _, class in ipairs(order) do
		local have = Glacier.CountItem(plr, class)
		if have < need[class] then
			table.insert(missing, { class = class, count = need[class] - have })
		end
	end
	for _, name in ipairs(unknown) do table.insert(missing, { class = name, name = name, count = 1 }) end
	local custom = instance:GetAttribute("UseDeniedText")
	custom = (type(custom) == "string" and custom ~= "") and custom or nil
	if #missing > 0 then
		return custom or ("Needs " .. ItemList.Describe(missing))
	end
	if instance:GetAttribute("UseRequiresHeld") == true then
		local held = Glacier.HeldClass(plr)
		if not (held and need[held]) then
			local names = {}
			for _, class in ipairs(order) do table.insert(names, ItemList.NameOf(class)) end
			return custom or ("Hold the " .. table.concat(names, " or "))
		end
	end
	return nil
end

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

-- HOLDING (UseHoldTell on the thing): the client says when a hold on it
-- starts and stops; checked as a use is (alive, up, in range, theirs to use)
-- and passed on as Glacier.On("UseHolding", fn(player, instance, holding)).
-- Dropped here too if they wander off, die or go down without saying.
local holdingRemote = Glacier.EnsureRemote("UseHolding", "RemoteEvent")
local holdingEvent = ServerStorage:FindFirstChild("OnUseHolding")
if not holdingEvent then
	holdingEvent = Instance.new("BindableEvent")
	holdingEvent.Name = "OnUseHolding"
	holdingEvent.Parent = ServerStorage
end
local holdingNow = {}   -- [player] = the instance they are holding use on

local function setHolding(plr, instance)
	local was = holdingNow[plr]
	if was == instance then return end
	holdingNow[plr] = instance
	if was then holdingEvent:Fire(plr, was, false) end
	if instance then holdingEvent:Fire(plr, instance, true) end
end

local function mayHold(plr, instance)
	if typeof(instance) ~= "Instance" or not CollectionService:HasTag(instance, TAG) then return false end
	if instance:GetAttribute("UseHoldTell") ~= true or not instance:IsDescendantOf(workspace) then return false end
	if not Glacier.IsAlive(plr) or plr:GetAttribute("Downed") == true then return false end
	if instance:GetAttribute("UseNotFor") == plr.UserId or instance:GetAttribute("UseEnabled") == false then return false end
	local at = Glacier.PositionOf(plr, "player")
	if not at then return false end
	return reach(at, instance) <= (tonumber(Config.Values.sv_pickupRange) or 12) + 6
end

holdingRemote.OnServerEvent:Connect(function(plr, instance, on)
	if on == true then
		if mayHold(plr, instance) then setHolding(plr, instance) end
	elseif instance == nil or holdingNow[plr] == instance then
		setHolding(plr, nil)
	end
end)
Players.PlayerRemoving:Connect(function(plr) setHolding(plr, nil) end)
task.spawn(function()
	while true do
		task.wait(0.4)
		for plr, instance in pairs(holdingNow) do
			if not mayHold(plr, instance) then setHolding(plr, nil) end
		end
	end
end)

remote.OnServerEvent:Connect(function(plr, instance)
	if typeof(instance) ~= "Instance" then return end
	if not CollectionService:HasTag(instance, TAG) then return end
	if not instance:IsDescendantOf(workspace) then return end
	if not Glacier.IsAlive(plr) then return end
	-- Down in a last stand: nothing to use. UseNotFor: not theirs to use
	-- (their own revive).
	if plr:GetAttribute("Downed") == true then return end
	if instance:GetAttribute("UseNotFor") == plr.UserId then return end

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
	if cooldown > 0 and readyAt[instance] and GameClock.Now() < readyAt[instance] then return end

	last[plr] = now

	-- Told why, and anything that wants to know hears of it too
	-- (Registry.UseRefusedHooks: a door's locked rattle).
	local function refuse(why)
		result:FireClient(plr, instance, false, why)
		for _, hook in ipairs(Registry.UseRefusedHooks or {}) do pcall(hook, plr, instance, why) end
	end

	for _, guard in ipairs(Registry.UseGuards) do
		local ok, why = pcall(guard, plr, instance, at)
		if ok and type(why) == "string" and why ~= "" then
			refuse(why)
			return
		end
	end

	-- WHAT IT TAKES. Short: told why, and nothing happens.
	local requires, unknownA = listOf(instance, "UseRequires")
	local consumes, unknownB = listOf(instance, "UseConsumes")
	for _, name in ipairs(unknownB) do table.insert(unknownA, name) end
	local why = shortOf(plr, instance, requires, consumes, unknownA)
	if why then
		refuse(why)
		return
	end
	if cooldown > 0 then readyAt[instance] = GameClock.Now() + cooldown end
	for _, entry in ipairs(consumes) do
		Glacier.TakeItem(plr, entry.class, entry.count)
	end
	result:FireClient(plr, instance, true)
	-- Heard by Glacier.On("Used") -- and by PropServer, which runs the
	-- thing's own Behavior module (server.OnUse).
	usedEvent:Fire(plr, instance)
end)
