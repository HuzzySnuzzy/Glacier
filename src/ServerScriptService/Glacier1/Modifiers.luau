-- ModuleScript: Modifiers
-- Parent: Glacier1 (server only)
--
-- ONE PLAYER ATTRIBUTE, MANY HANDS ON IT. Several systems change the same
-- thing about a player: Entropy Station slows you when you are tired,
-- Zombies' Fleet Foot speeds you up, the mod menu freezes you. Each used to
-- write the attribute itself, so the last one to write won and the others
-- were silently undone -- a perk could cancel being tired, waking up could
-- unfreeze someone an admin froze.
--
-- Now each SOURCE sets its own value and this writes them combined:
--
--   Glacier.SetModifier(plr, "zombies", "MoveScale", 1.15)
--   Glacier.SetModifier(plr, "entropy_needs", "MoveScale", 0.85)  -> 0.9775
--   Glacier.SetModifier(plr, "zombies", "MoveScale", nil)         -> 0.85
--   Glacier.ClearModifiers(plr, "zombies")                         -- every key it set
--
--   numbers   multiply (1 is "no change": the attribute is removed at 1)
--   booleans  any true is true (Frozen while ANY source freezes you)
--
-- Readers do not change: they read the attribute as before (Physics reads
-- MoveScale, Reload reads ReloadSpeed, PlayerMods the mod menu's). Write
-- the keys below through here, never with SetAttribute.
--
--   MoveScale     movement speed (packs: tiredness, perks)
--   SprintTime    how long a sprint lasts, where sv_sprint_time limits it (Physics)
--   ReloadSpeed   reload speed (Reload.SpeedOf)
--   Frozen        no movement (Physics)
--   HoldFire      nothing they hold fires or is thrown (Weapons, WeaponServer)
--   ModSpeed, JumpScale, GravityScale, and the mod menu's flags (PlayerMods)

local Players = game:GetService("Players")

local Modifiers = {}

local held = {}   -- [Player] = { [key] = { [source] = value } }

local function combine(sources)
	local product, numbers, anyTrue, booleans = 1, false, false, false
	for _, v in pairs(sources) do
		if type(v) == "number" and v == v then
			product *= v
			numbers = true
		elseif type(v) == "boolean" then
			booleans = true
			if v then anyTrue = true end
		end
	end
	if numbers then
		if math.abs(product - 1) < 1e-6 then return nil end
		return math.floor(product * 10000 + 0.5) / 10000
	end
	if booleans then return anyTrue or nil end
	return nil
end

-- This source's value for this key (nil takes it away); writes the combined
-- attribute. True when set.
function Modifiers.Set(plr, source, key, value)
	if not (typeof(plr) == "Instance" and plr:IsA("Player")) then return false end
	if type(key) ~= "string" or key == "" then return false end
	if value ~= nil and type(value) ~= "number" and type(value) ~= "boolean" then return false end
	source = tostring(source or "default")
	local mine = held[plr]
	if not mine then
		mine = {}
		held[plr] = mine
	end
	local sources = mine[key]
	if not sources then
		sources = {}
		mine[key] = sources
	end
	sources[source] = value
	local combined = combine(sources)
	if plr:GetAttribute(key) ~= combined then plr:SetAttribute(key, combined) end
	if next(sources) == nil then mine[key] = nil end
	return true
end

-- Everything this source set on the player, taken away.
function Modifiers.Clear(plr, source)
	local mine = held[plr]
	if not mine then return end
	source = tostring(source or "default")
	local keys = {}
	for key, sources in pairs(mine) do
		if sources[source] ~= nil then table.insert(keys, key) end
	end
	for _, key in ipairs(keys) do Modifiers.Set(plr, source, key, nil) end
end

-- The combined value, and a copy of { [source] = value }.
function Modifiers.Get(plr, key)
	local sources = held[plr] and held[plr][key]
	local copy = {}
	for s, v in pairs(sources or {}) do copy[s] = v end
	return sources and combine(sources) or nil, copy
end

-- Everything on a player: { [key] = { [source] = value } }.
function Modifiers.List(plr)
	local out = {}
	for key, sources in pairs(held[plr] or {}) do
		out[key] = {}
		for s, v in pairs(sources) do out[key][s] = v end
	end
	return out
end

Players.PlayerRemoving:Connect(function(plr)
	held[plr] = nil
end)

return Modifiers
