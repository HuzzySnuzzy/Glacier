-- Script: AmmoServer
-- Parent: Glacier1
--
-- AMMO BOXES. A part or model tagged AmmoBox is a pickup of one ammo class
-- (AmmoTypes: pistol, smg, ar, shotgun, lmg, sniper, and any a pack adds).
-- It gets a +use prompt -- "[E] Take Rifle Ammo x30" -- and using it puts
-- the rounds in the player's pool of that class, no further than they can
-- carry. What does not fit stays in the box.
--
--   AmmoType      the class ("ar"); required
--   AmmoAmount    rounds in it (the class's box size when left out)
--   AmmoRespawn   seconds before an emptied box is full again (never when
--                 left out or 0)
--   AmmoOnce      true: gone for good once emptied (a box dropped on the
--                 floor), rather than hidden
--
-- An empty box hides (its parts go see-through, its prompt goes) until it
-- comes back. Packs give ammo by hand with Glacier.GiveAmmo(player, "ar", 30).

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local AmmoTypes = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("AmmoTypes"))
local Config = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("Config"))
local Glacier = require(ReplicatedStorage:WaitForChild("Glacier"))
local GameClock = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("GameClock"))
local Registry = require(script.Parent:WaitForChild("Registry"))

local TAG = "AmmoBox"
local USE_TAG = "GlacierUse"

local hidden = {}   -- [box] = { [BasePart] = transparency it had }

local function typeOf(box)
	local key = box:GetAttribute("AmmoType")
	key = type(key) == "string" and key:lower() or nil
	return (key and AmmoTypes.Def(key)) and key or nil
end

local function left(box)
	local n = tonumber(box:GetAttribute("AmmoLeft"))
	if n then return math.max(0, math.floor(n)) end
	local key = typeOf(box)
	local def = key and AmmoTypes.Def(key)
	return math.max(0, math.floor(tonumber(box:GetAttribute("AmmoAmount")) or (def and def.box) or 0))
end

local function relabel(box)
	local key = typeOf(box)
	if not key then
		box:SetAttribute("UseLabel", "Ammo (no AmmoType)")
		return
	end
	box:SetAttribute("UseVerb", "Take")
	box:SetAttribute("UseLabel", ("%s x%d"):format(AmmoTypes.Name(key), left(box)))
end

local function parts(box)
	if box:IsA("BasePart") then return { box } end
	local out = {}
	for _, d in ipairs(box:GetDescendants()) do
		if d:IsA("BasePart") then table.insert(out, d) end
	end
	return out
end

local function hide(box)
	if hidden[box] then return end
	local was = {}
	for _, part in ipairs(parts(box)) do
		was[part] = part.Transparency
		part.Transparency = 1
	end
	hidden[box] = was
	box:SetAttribute("UseEnabled", false)
end

local function show(box)
	local was = hidden[box]
	if not was then return end
	for part, t in pairs(was) do
		if part.Parent then part.Transparency = t end
	end
	hidden[box] = nil
	box:SetAttribute("UseEnabled", nil)
end

local function setup(box)
	if not (box:IsA("BasePart") or box:IsA("Model")) then return end
	if not box:IsDescendantOf(workspace) then return end
	if not typeOf(box) then
		warn(("[Ammo] %s has no AmmoType of a known class (%s) -- it gives nothing"):format(
			box:GetFullName(), table.concat(AmmoTypes.Order, ", ")))
	end
	CollectionService:AddTag(box, USE_TAG)
	relabel(box)
end

for _, box in ipairs(CollectionService:GetTagged(TAG)) do setup(box) end
CollectionService:GetInstanceAddedSignal(TAG):Connect(setup)
CollectionService:GetInstanceRemovedSignal(TAG):Connect(function(box)
	hidden[box] = nil
end)
AmmoTypes.Changed(function()
	for _, box in ipairs(CollectionService:GetTagged(TAG)) do relabel(box) end
end)

-- Full already: told so, and the box keeps its rounds.
Registry.UseGuards = Registry.UseGuards or {}

-- Every box on the map full again, and back if it had been emptied (but not one
-- that was there once, AmmoOnce).
Registry.Ammo = {
	Refill = function()
		for _, box in ipairs(CollectionService:GetTagged(TAG)) do
			if box:IsDescendantOf(workspace) then
				box:SetAttribute("AmmoLeft", nil)
				show(box)
				relabel(box)
			end
		end
	end,
}
table.insert(Registry.UseGuards, function(plr, inst)
	if not CollectionService:HasTag(inst, TAG) then return nil end
	local key = typeOf(inst)
	if not key then return "Empty" end
	local Lifecycle = Registry.Lifecycle
	if Lifecycle and Lifecycle.AmmoOf and Lifecycle.AmmoOf(plr, key) >= AmmoTypes.Carry(key) then
		return AmmoTypes.Name(key) .. " full"
	end
	return nil
end)

Glacier.On("Used", function(plr, box)
	if not CollectionService:HasTag(box, TAG) then return end
	local key = typeOf(box)
	local Lifecycle = Registry.Lifecycle
	if not (key and Lifecycle and Lifecycle.GiveAmmo) then return end

	local have = left(box)
	if have <= 0 then return end
	local added = Lifecycle.GiveAmmo(plr, key, have)
	if added <= 0 then return end

	local pos = (box:IsA("Model") and box:GetPivot() or box.CFrame).Position
	pcall(Glacier.SoundKeyAt, "ammo_pickup", pos)

	local rest = have - added
	if rest > 0 then
		box:SetAttribute("AmmoLeft", rest)
		relabel(box)
		return
	end

	box:SetAttribute("AmmoLeft", nil)
	if box:GetAttribute("AmmoOnce") == true then
		box:Destroy()
		return
	end
	hide(box)
	local respawn = tonumber(box:GetAttribute("AmmoRespawn")) or 0
	if respawn > 0 then
		GameClock.Delay(respawn, function()
			if box.Parent then
				show(box)
				relabel(box)
			end
		end)
	end
end)

--=====================================================================
-- CONSOLE
--=====================================================================

local F = Config.FCVAR

Config.Command("ammo_list", {
	args = {},
	flag = F.REPLICATED,
	help = "every ammo class -- key, name, most carried, box size, whose -- and what you carry of each",
	run = function(ctx)
		local plr = ctx and ctx.player
		local Lifecycle = Registry.Lifecycle
		for _, def in ipairs(AmmoTypes.List()) do
			local have = (plr and Lifecycle and Lifecycle.AmmoOf) and Lifecycle.AmmoOf(plr, def.key) or 0
			ctx.reply(("%-8s %-16s carry %4d  box %3d  you %4d%s"):format(def.key, def.name, def.carry, def.box,
				have, def.pack and ("  (" .. def.pack .. ")") or ""))
		end
		for pack, problems in pairs(AmmoTypes.Problems) do
			for _, text in ipairs(problems) do ctx.reply(("[%s] %s"):format(pack, text)) end
		end
		return true
	end,
})

Config.Command("give_ammo", {
	args = { "string", "number?" },
	flag = F.REPLICATED + F.CHEAT,
	help = "give_ammo <class> [rounds] -- rounds of an ammo class into your pool (a full box when left out); give_ammo all fills every class",
	run = function(ctx, key, n)
		local plr = ctx and ctx.player
		local Lifecycle = Registry.Lifecycle
		if not (plr and Lifecycle and Lifecycle.GiveAmmo) then return false, "nobody to give it to" end
		key = tostring(key):lower()
		local keys = {}
		if key == "all" then
			keys = AmmoTypes.Order
		elseif AmmoTypes.Def(key) then
			keys = { key }
		else
			return false, ("no ammo class '%s' (%s)"):format(key, table.concat(AmmoTypes.Order, ", "))
		end
		for _, k in ipairs(keys) do
			local amount = n or (key == "all" and AmmoTypes.Carry(k)) or AmmoTypes.Def(k).box
			local added = Lifecycle.GiveAmmo(plr, k, amount)
			ctx.reply(("[ammo] +%d %s (now %d)"):format(added, AmmoTypes.Name(k), Lifecycle.AmmoOf(plr, k)))
		end
		return true
	end,
})
