-- ModuleScript: Tycoon/Growing -- how far a player has got, on every screen: what the
-- server said of it in their attributes (Gamemodes/Tycoon/Progress: Progress:say), put
-- together again as Growth's own state, so that prices, levels and buffs here come out of
-- the same sums as there.
--
--   Growing.Of(player)     Growth.New's shape; the same table until something of it changes
--   Growing.Goal(player)   { key, n, of, pays } or nil: past the last of them
--   Growing.Order(player)  { tier, n, of, pays, buyer } or nil

local Growth = require(script.Parent:WaitForChild("Growth"))

local Growing = {}

local SETS = { levels = "TycoonLevels", buffs = "TycoonBuffs", sold = "TycoonSoldOf", relics = "TycoonRelics", posts = "TycoonPosts", found = "TycoonFound" }
local known = setmetatable({}, { __mode = "k" })      -- [player] = { raw, state }

function Growing.Of(plr)
	local raw = tostring(plr:GetAttribute("TycoonRebirths"))
	for _, name in pairs(SETS) do raw = raw .. ";" .. name .. "=" .. tostring(plr:GetAttribute(name)) end
	local k = known[plr]
	if k and k.raw == raw then return k.state end
	-- (pairs goes through SETS in the same order every time: nothing is put in or taken out.)
	local s = Growth.New()
	for field, name in pairs(SETS) do s[field] = Growth.Unpack(plr:GetAttribute(name)) end
	s.times = math.max(tonumber(plr:GetAttribute("TycoonRebirths")) or 0, 0)
	for tier in pairs(s.sold) do s.seen[tier] = true end
	-- (One that is not a number is no level: Unpack makes a set's member true.)
	for _, field in ipairs({ "levels", "buffs", "sold" }) do
		for key, v in pairs(s[field]) do if type(v) ~= "number" then s[field][key] = nil end end
	end
	known[plr] = { raw = raw, state = s }
	return s
end

local function split(text)
	local out = {}
	for part in string.gmatch((type(text) == "string" and text or "") .. "|", "([^|]*)|") do table.insert(out, part) end
	return out
end

function Growing.Goal(plr)
	local p = split(plr:GetAttribute("TycoonGoal"))
	if #p < 4 then return nil end
	return { key = p[1], n = tonumber(p[2]) or 0, of = math.max(tonumber(p[3]) or 1, 1), pays = tonumber(p[4]) or 0 }
end

function Growing.Order(plr)
	local p = split(plr:GetAttribute("TycoonOrder"))
	if #p < 5 then return nil end
	return { tier = p[1], n = tonumber(p[2]) or 0, of = math.max(tonumber(p[3]) or 1, 1), pays = tonumber(p[4]) or 0, buyer = p[5] }
end

return Growing
