-- Script: TriggerServer
-- Parent: Glacier1
--
-- TRIGGERS on the server (ReplicatedStorage.GlacierModules.Triggers has what they are and
-- what they can say). Ten times a second: who is inside each one -- players,
-- NPCs, or both (TriggerFor) -- and for each, OnEnter as they come in,
-- OnStay while they stay, OnLeave as they go (or die, or leave the game);
-- the built-in hurt, message and turning upside down; TriggerOnce spending it.
--
-- Hurt is kept per person and dealt in whole points, so a slow hazard
-- (HurtPerSecond 2) is a point every half second, not a stream of slivers.

local CollectionService = game:GetService("CollectionService")
local Players           = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config       = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("Config"))
local Glacier      = require(ReplicatedStorage:WaitForChild("Glacier"))
local GameClock    = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("GameClock"))
local PropBehavior = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("PropBehavior"))
local Triggers     = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("Triggers"))
local UpsideDown   = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("UpsideDown"))
local Registry     = require(script.Parent:WaitForChild("Registry"))

local STEP = 0.1

local inside = {}   -- [trigger] = { [who] = { hurt = owed fraction } }

local function hide(part)
	if part:GetAttribute("TriggerVisible") == true then return end
	part.Transparency = 1
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	pcall(function() part.AudioCanCollide = false end)
	for _, d in ipairs(part:GetDescendants()) do
		if d:IsA("Decal") or d:IsA("Texture") then d.Transparency = 1 end
		if d:IsA("SurfaceGui") or d:IsA("BillboardGui") then d.Enabled = false end
	end
end

local function arrived(part)
	if not part:IsA("BasePart") then
		warn(("[Triggers] %s is a %s: a trigger is a Part (its box)"):format(part:GetFullName(), part.ClassName))
		return
	end
	if not part:IsDescendantOf(workspace) then return end
	hide(part)
	inside[part] = inside[part] or {}
end

CollectionService:GetInstanceAddedSignal(Triggers.TAG):Connect(function(part) task.defer(arrived, part) end)
for _, part in ipairs(CollectionService:GetTagged(Triggers.TAG)) do task.defer(arrived, part) end

local function ctxFor(trigger, who, kind, dt)
	return {
		instance = trigger,
		who = who,
		player = kind == "player" and who or nil,
		npc = kind == "npc" and who or nil,
		dt = dt,
		Glacier = Glacier,
	}
end

-- Every pack hears it too (Glacier.On("Triggered", fn)): (trigger, who,
-- hook, kind, dt).
local Triggered = game:GetService("ServerStorage"):FindFirstChild("OnTriggered")
if not Triggered then
	Triggered = Instance.new("BindableEvent")
	Triggered.Name = "OnTriggered"
	Triggered.Parent = game:GetService("ServerStorage")
end

local function call(trigger, hook, who, kind, dt)
	PropBehavior.Call(trigger, "server", hook, ctxFor(trigger, who, kind, dt))
	Triggered:Fire(trigger, who, hook, kind, dt)
end

-- Everyone who might be inside something: living players and NPCs, with
-- where the middle of their body is.
local function everyone()
	local out = {}
	for _, plr in ipairs(Players:GetPlayers()) do
		if Glacier.IsAlive(plr) then
			local at = Glacier.PositionOf(plr, "player")
			if at then table.insert(out, { who = plr, kind = "player", at = at }) end
		end
	end
	local npcApi = Registry.NPC
	if npcApi then
		local ok, list = pcall(npcApi.List)
		if ok and type(list) == "table" then
			for _, npc in ipairs(list) do
				local model = npc.model
				local root = model and model.PrimaryPart
				if root and model:GetAttribute("Dead") ~= true then
					table.insert(out, { who = model, kind = "npc", at = root.Position })
				end
			end
		end
	end
	return out
end

-- TriggerUpsideDown: as a player comes in, and (inside) as they go.
local told = setmetatable({}, { __mode = "k" })
local function turnOver(trigger, plr, entry)
	local word = trigger:GetAttribute("TriggerUpsideDown")
	if word == nil or word == "" then return end
	local inThere = type(word) == "string" and string.lower(word) == "inside"
	local on, known = UpsideDown.Word(inThere and "on" or word, UpsideDown.Of(plr))
	if not known then
		if told[trigger] ~= word then
			told[trigger] = word
			warn(("[Triggers] %s: TriggerUpsideDown is %q -- it can be on, off, flip or inside"):format(trigger:GetFullName(), tostring(word)))
		end
		return
	end
	if inThere then entry.was = { plr:GetAttribute(UpsideDown.ATTRIBUTE) } end
	UpsideDown.Set(plr, on, true)
end
-- (As they were, unless something else has turned them since, or they died.)
local function turnBack(plr, entry)
	if entry.was and plr.Parent and Glacier.IsAlive(plr) and plr:GetAttribute(UpsideDown.ATTRIBUTE) == true then
		UpsideDown.Set(plr, entry.was[1], true)
	end
end

local function step(dt)
	local people = everyone()
	for trigger, present in pairs(inside) do
		if not trigger.Parent or not trigger:IsDescendantOf(workspace) then
			for who, entry in pairs(present) do
				if entry.kind == "player" then turnBack(who, entry) end
			end
			inside[trigger] = nil
		else
			local enabled = Triggers.Enabled(trigger)
			local now = {}
			if enabled then
				for _, p in ipairs(people) do
					if Triggers.For(trigger, p.kind) and Triggers.Contains(trigger, p.at) then
						now[p.who] = p.kind
					end
				end
			end
			-- In, and still in.
			for who, kind in pairs(now) do
				local entry = present[who]
				if not entry then
					entry = { hurt = 0, kind = kind }
					present[who] = entry
					local message = trigger:GetAttribute("TriggerMessage")
					if kind == "player" and type(message) == "string" and message ~= "" then
						Glacier.Tell(who, message)
					end
					if kind == "player" then turnOver(trigger, who, entry) end
					call(trigger, "OnEnter", who, kind, dt)
					if trigger:GetAttribute("TriggerOnce") == true then
						trigger:SetAttribute("TriggerSpent", true)
					end
				else
					call(trigger, "OnStay", who, kind, dt)
				end
				local hurt = tonumber(trigger:GetAttribute("HurtPerSecond")) or 0
				if hurt > 0 then
					entry.hurt += hurt * dt
					local whole = math.floor(entry.hurt)
					if whole >= 1 then
						entry.hurt -= whole
						local cause = trigger:GetAttribute("HurtCause")
						Glacier.Damage(who, whole, { cause = (type(cause) == "string" and cause ~= "") and cause or "hazard" })
					end
				end
			end
			-- Gone: left, died, or the trigger was switched off.
			for who, entry in pairs(present) do
				if not now[who] then
					present[who] = nil
					if entry.kind == "player" then turnBack(who, entry) end
					call(trigger, "OnLeave", who, entry.kind, dt)
				end
			end
		end
	end
end

-- Those that go off once (TriggerOnce) can again.
Registry.Triggers = {
	Reset = function()
		for trigger in pairs(inside) do trigger:SetAttribute("TriggerSpent", nil) end
	end,
}

task.spawn(function()
	while true do
		local waited = GameClock.Wait(STEP)
		local ok, err = pcall(step, waited)
		if not ok then warn("[Triggers] " .. tostring(err)) end
	end
end)

Config.Command("trigger_list", {
	args = {},
	flag = Config.FCVAR.REPLICATED,
	help = "every trigger in the world, and who is inside each",
	run = function(ctx)
		local lines = {}
		for trigger, present in pairs(inside) do
			local names = {}
			for who in pairs(present) do table.insert(names, who.Name) end
			table.insert(lines, ("  %-40s %s%s"):format(trigger:GetFullName(),
				Triggers.Enabled(trigger) and "" or "(off) ",
				#names > 0 and table.concat(names, ", ") or "empty"))
		end
		table.sort(lines)
		if ctx and ctx.reply then
			ctx.reply(#lines > 0 and table.concat(lines, "\n") or "[triggers] none in the world")
		end
		return true
	end,
})
