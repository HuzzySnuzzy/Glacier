-- Script: GearServer
-- Parent: Glacier1
--
-- WORN GEAR (docs/CLASSES.md): what each player has on, slot by slot, and
-- everything that follows from it --
--
--   * each piece's bonuses (its `gear.bonuses`), as a class-bonus source;
--   * ARMOUR SETS (ReplicatedStorage.GlacierModules.ArmorSets): every piece of a set worn
--     at once adds the set's own bonuses -- only then, never for part of one;
--   * HOW YOU LOOK: a piece's `gear.look` -- clothing and accessories, as an
--     NPC kind's look (ReplicatedStorage.GlacierModules.NPCLook: shirt, pants, tshirt,
--     accessories, hair, face) -- put on your body over your own avatar, and
--     taken off again with the piece.
--
-- Putting gear on is a pack's to decide (Entropy Station: Wear in the bag);
-- it then calls Glacier.Wear(plr, slot, class) -- nil class takes that slot
-- off. Published on the Player for both sides: Worn_<slot> = class, and
-- ArmorSet_<id> = true for each full set.

local Players           = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config       = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("Config"))
local ItemRegistry = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("ItemRegistry"))
local ArmorSets    = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("ArmorSets"))
local NPCLook      = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("NPCLook"))
local Registry     = require(script.Parent:WaitForChild("Registry"))
local Skins        = require(script.Parent:WaitForChild("Skins"))
local WornMarks    = require(script.Parent:WaitForChild("WornMarks"))

local SLOTS = { "head", "body", "legs", "accessory" }
local SLOT_OK = { head = true, body = true, legs = true, accessory = true }

local worn = {}         -- [player] = { [slot] = class }
local dressedAs = {}    -- [player] = { puppet, key } -- what their body last wore
local baseLook = setmetatable({}, { __mode = "k" })   -- [puppet] = HumanoidDescription before any gear
local dressing = {}     -- [player] = true while a dress is running

local function gearOf(class)
	local stats = class and ItemRegistry.Stats(class)
	local gear = type(stats) == "table" and stats.gear
	return type(gear) == "table" and gear or nil
end

local function puppetOf(plr)
	local body = workspace:FindFirstChild(plr.UserId .. "RawBody")
	return body and body:FindFirstChild("Puppet")
end

local function classes()
	local api = Registry.Classes
	return api
end

--=====================================================================
-- BONUSES: each piece, then each full set
--=====================================================================

local function applyBonuses(plr)
	local api = classes()
	if not api then return end
	local w = worn[plr] or {}
	for _, slot in ipairs(SLOTS) do
		local gear = gearOf(w[slot])
		api.Set(plr, "gear_" .. slot, gear and gear.bonuses or nil)
	end
	-- Sets: the source of each is "set_<id>", there while it is full.
	local full = {}
	for _, id in ipairs(ArmorSets.Full(w)) do full[id] = true end
	for source in pairs(api.Sources(plr)) do
		local id = source:match("^set_(.+)$")
		if id and not full[id] then api.Set(plr, source, nil) end
	end
	for id in pairs(full) do
		local set = ArmorSets.Def(id)
		api.Set(plr, "set_" .. id, set and set.bonuses or nil)
	end
	-- For both sides: what is on, and which sets are whole.
	for _, slot in ipairs(SLOTS) do
		local name = "Worn_" .. slot
		if plr:GetAttribute(name) ~= w[slot] then plr:SetAttribute(name, w[slot]) end
	end
	for name in pairs(plr:GetAttributes()) do
		local id = name:match("^ArmorSet_(.+)$")
		if id and not full[id] then plr:SetAttribute(name, nil) end
	end
	for id in pairs(full) do plr:SetAttribute("ArmorSet_" .. id, true) end
end

--=====================================================================
-- LOOKS: the gear's clothes over your own avatar
--=====================================================================

local function lookKey(plr)
	local w = worn[plr] or {}
	local bits = {}
	for _, slot in ipairs(SLOTS) do
		local gear = gearOf(w[slot])
		if gear and type(gear.look) == "table" then table.insert(bits, slot .. "=" .. w[slot]) end
	end
	return table.concat(bits, ";")
end

local function dress(plr)
	if dressing[plr] then return end
	local puppet = puppetOf(plr)
	local hum = puppet and puppet:FindFirstChildOfClass("Humanoid")
	if not hum then return end
	local key = lookKey(plr)
	local last = dressedAs[plr]
	if last and last.puppet == puppet and last.key == key then return end
	if Config.Values.avi_gear_looks == false then return end
	dressing[plr] = true
	task.spawn(function()
		local ok, err = pcall(function()
			-- Your own look, before any gear: kept the first time, so taking
			-- a piece off puts back what was under it.
			local base = baseLook[puppet]
			if not base then
				base = hum:GetAppliedDescription()
				baseLook[puppet] = base
			end
			local desc = base:Clone()
			local w = worn[plr] or {}
			for _, slot in ipairs(SLOTS) do
				local gear = gearOf(w[slot])
				if gear and type(gear.look) == "table" then NPCLook.Apply(gear.look, desc) end
			end
			hum:ApplyDescription(desc)
			WornMarks.Mark(puppet)
			Skins.Wear(puppet, desc)      -- (the R15 body over it, if it has one)
			-- New parts: no audio occlusion, as the avatar's own (Lifecycle).
			for _, d in ipairs(puppet:GetDescendants()) do
				if d:IsA("BasePart") then d.AudioCanCollide = false end
			end
		end)
		if not ok then warn("[Gear] dressing " .. plr.Name .. ": " .. tostring(err)) end
		dressedAs[plr] = { puppet = puppet, key = key }
		dressing[plr] = nil
		-- Changed again while it ran: once more.
		if lookKey(plr) ~= key then dress(plr) end
	end)
end

-- A new body (a respawn) is dressed again.
task.spawn(function()
	while true do
		task.wait(1)
		for _, plr in ipairs(Players:GetPlayers()) do
			if worn[plr] and next(worn[plr]) ~= nil then
				local last = dressedAs[plr]
				local puppet = puppetOf(plr)
				if puppet and (not last or last.puppet ~= puppet) then dress(plr) end
			end
		end
	end
end)

--=====================================================================
-- API (Registry.Gear; Glacier.Wear and friends)
--=====================================================================

local API = {}

-- `class` on in `slot` (nil takes it off). A class whose gear names
-- another slot goes there instead. true, or false and why.
function API.Wear(plr, slot, class)
	if not (typeof(plr) == "Instance" and plr:IsA("Player")) then return false, "no player" end
	if class ~= nil then
		local gear = gearOf(class)
		if not gear then return false, tostring(class) .. " is not gear" end
		slot = SLOT_OK[gear.slot] and gear.slot or slot
		class = ItemRegistry.Class(class) or class
	end
	if not SLOT_OK[slot] then return false, "no slot " .. tostring(slot) end
	worn[plr] = worn[plr] or {}
	worn[plr][slot] = class
	applyBonuses(plr)
	dress(plr)
	return true
end

-- What they have on: { [slot] = class } (a copy).
function API.Worn(plr)
	return table.clone(worn[plr] or {})
end

-- Every slot off.
function API.Strip(plr)
	worn[plr] = {}
	applyBonuses(plr)
	dress(plr)
end

-- Their full sets, by id.
function API.FullSets(plr)
	return ArmorSets.Full(worn[plr] or {})
end

API.SLOTS = SLOTS

Registry.Gear = API

Players.PlayerRemoving:Connect(function(plr)
	worn[plr], dressedAs[plr], dressing[plr] = nil, nil, nil
end)

--=====================================================================
-- CONSOLE
--=====================================================================

local F = Config.FCVAR

Config.Command("gear_status", {
	args = {},
	flag = F.REPLICATED,
	help = "what you have on, and your armour sets",
	run = function(ctx)
		local plr = ctx and ctx.player
		if not plr then return false, "gear_status needs a player" end
		local w = worn[plr] or {}
		for _, slot in ipairs(SLOTS) do
			ctx.reply(("%-9s %s"):format(slot, w[slot] or "-"))
		end
		local any = false
		for id, p in pairs(ArmorSets.Progress(w)) do
			any = true
			local set = ArmorSets.Def(id)
			ctx.reply(("set %s: %d of %d%s"):format(set and set.name or id, p.have, p.need, p.full and " -- FULL" or ""))
		end
		if not any then ctx.reply("no armour set pieces on") end
	end,
})

Config.Command("gear_wear", {
	args = { "string" },
	flag = F.REPLICATED + F.CHEAT,
	help = "put a piece of gear on without carrying it -- gear_wear RogueHood",
	run = function(ctx, name)
		local plr = ctx and ctx.player
		if not plr then return false, "gear_wear needs a player" end
		local class = ItemRegistry.Class(name) or name
		local gear = gearOf(class)
		if not gear then return false, tostring(name) .. " is not gear" end
		local ok, why = API.Wear(plr, gear.slot or "body", class)
		if not ok then return false, why end
		ctx.reply(("wearing %s (%s)"):format(class, gear.slot or "body"))
	end,
})

Config.Command("gear_strip", {
	args = {},
	flag = F.REPLICATED + F.CHEAT,
	help = "take off everything gear_wear (or a pack) put on",
	run = function(ctx)
		local plr = ctx and ctx.player
		if not plr then return false, "gear_strip needs a player" end
		API.Strip(plr)
		ctx.reply("took everything off")
	end,
})
