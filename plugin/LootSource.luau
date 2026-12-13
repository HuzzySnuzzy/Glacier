-- ModuleScript: LootSource
--
-- The Zombies pack's Loot module as text: what the Zombies tab (ZombiesTab)
-- writes when it saves -- the Mystery Crate, the Upgrader, the power-ups,
-- with their comments -- from the table it edits. Pure: no Roblox, so
-- tools/test_zombies_loot.lua runs it outside Studio. Plain Lua 5.1.

local LootSource = {}

LootSource.POWERUPS = {
	{ "fullreload", "Full Reload", "every gun full, grenades topped up" },
	{ "onehit", "One Hit", "zombies die to one hit (timed)" },
	{ "doublepay", "Double Pay", "points twice over (timed)" },
	{ "blast", "Blast", "every zombie gone, 400 points each" },
	{ "boardsup", "Boards Up", "every window boarded, 200 points each" },
	{ "bargain", "Bargain", "the Mystery Crate for 10 (timed)" },
}

LootSource.PERKS = { "ironhide", "quickhands", "rapidround", "fleetfoot", "thirdhand", "secondwind" }

LootSource.BOOSTS = {
	{ "damage", "Damage" },
	{ "magSize", "Magazine" },
	{ "maxReserve", "Reserve" },
	{ "fireRate", "Fire rate" },
	{ "reloadTime", "Reload time" },
	{ "reloadTimeEmpty", "Empty reload" },
	{ "explosion.damage", "Blast damage" },
}

local POWERUPS, BOOSTS = LootSource.POWERUPS, LootSource.BOOSTS

local function lit(v)
	if type(v) == "string" then return string.format("%q", v) end
	if type(v) == "boolean" then return tostring(v) end
	if type(v) == "number" then
		if v == math.floor(v) and math.abs(v) < 1e15 then return string.format("%d", v) end
		local s = string.format("%.4f", v):gsub("0+$", ""):gsub("%.$", "")
		return s
	end
	return "nil"
end

local function keyText(k)
	if type(k) == "string" and string.match(k, "^[%a_][%w_]*$") then return k end
	return "[" .. lit(k) .. "]"
end

local function sortedKeys(t)
	local keys = {}
	for k in pairs(t) do table.insert(keys, k) end
	table.sort(keys, function(a, b) return string.lower(tostring(a)) < string.lower(tostring(b)) end)
	return keys
end

function LootSource.Render(d)
	local L = {}
	local function w(s) table.insert(L, s) end
	local c, u, p = d.crate, d.upgrade, d.powerups
	w("-- ModuleScript: Zombies/Loot")
	w("--")
	w("-- What the Mystery Crate holds, what the Upgrader makes of each gun, and the")
	w("-- power-ups. Dev Tools' Zombies tab writes this file (Save); it is plain")
	w("-- data, so editing it by hand works too. Weapon names are their modules'")
	w("-- names (case does not matter).")
	w("return {")
	w("\tcrate = {")
	w(("\t\tcost = %s,          -- points a go"):format(lit(tonumber(c.cost) or 950)))
	w(("\t\tmoveAfter = %s,       -- goes before it may move on"):format(lit(tonumber(c.moveAfter) or 4)))
	w(("\t\tmoveChance = %s,   -- the chance it moves on, each go after that"):format(lit(tonumber(c.moveChance) or 0.25)))
	w(("\t\tupgraded = %s,    -- upgraded guns come out too (a quarter as often as their own)"):format(lit(c.upgraded == true)))
	w("\t\t-- What it can give, and how often against the rest (a weight).")
	w("\t\t-- Empty: every installed gun, the same.")
	w("\t\tweapons = {")
	for _, k in ipairs(sortedKeys(c.weapons)) do
		local wt = tonumber(c.weapons[k])
		if wt and wt > 0 then w(("\t\t\t%s = %s,"):format(keyText(k), lit(wt))) end
	end
	w("\t\t},")
	w("\t},")
	w("")
	w("\tupgrade = {")
	w(("\t\tcost = %s,"):format(lit(tonumber(u.cost) or 5000)))
	w(("\t\tsuffix = %s,   -- added to an upgraded gun's name"):format(lit(tostring(u.suffix or " Mk II"))))
	w("\t\t-- Every gun the Upgrader takes: its numbers times these (a path with")
	w("\t\t-- dots reaches inside: \"explosion.damage\").")
	w("\t\tboost = {")
	local done = {}
	for _, b in ipairs(BOOSTS) do
		local v = tonumber(u.boost[b[1]])
		if v then w(("\t\t\t%s = %s,"):format(keyText(b[1]), lit(v))) end
		done[b[1]] = true
	end
	for _, k in ipairs(sortedKeys(u.boost)) do
		if not done[k] and tonumber(u.boost[k]) then w(("\t\t\t%s = %s,"):format(keyText(k), lit(tonumber(u.boost[k])))) end
	end
	w("\t\t},")
	w("\t\t-- A gun of its own: `to` another weapon instead, or its own `name`")
	w("\t\t-- and numbers (any of boost's, over the ones above).")
	w("\t\tweapons = {")
	for _, k in ipairs(sortedKeys(u.weapons)) do
		local e = u.weapons[k]
		if type(e) == "table" then
			local parts = {}
			if type(e.to) == "string" and e.to ~= "" then table.insert(parts, "to = " .. lit(e.to)) end
			if type(e.name) == "string" and e.name ~= "" then table.insert(parts, "name = " .. lit(e.name)) end
			for _, f in ipairs(sortedKeys(e)) do
				if f ~= "to" and f ~= "name" and type(e[f]) == "number" then
					table.insert(parts, keyText(f) .. " = " .. lit(e[f]))
				end
			end
			if #parts > 0 then w(("\t\t\t%s = { %s },"):format(keyText(k), table.concat(parts, ", "))) end
		end
	end
	w("\t\t},")
	w("\t},")
	w("")
	local icons = type(d.icons) == "table" and d.icons or {}
	local perkIcons = type(icons.perks) == "table" and icons.perks or {}
	local itemIcons = type(icons.items) == "table" and icons.items or {}
	w("\t-- What the HUD shows for each perk, and for each thing the easter egg has")
	w("\t-- you carry (a ZombieEgg part's Gives): an image id. Blank: its initials")
	w("\t-- on its colour.")
	w("\ticons = {")
	w("\t\tperks = {")
	local seen = {}
	for _, id in ipairs(LootSource.PERKS) do
		seen[id] = true
		w(("\t\t\t%s = %s,"):format(keyText(id), lit(tostring(perkIcons[id] or ""))))
	end
	for _, k in ipairs(sortedKeys(perkIcons)) do
		if not seen[k] then w(("\t\t\t%s = %s,"):format(keyText(k), lit(tostring(perkIcons[k] or "")))) end
	end
	w("\t\t},")
	w("\t\titems = {")
	for _, k in ipairs(sortedKeys(itemIcons)) do
		w(("\t\t\t%s = %s,"):format(keyText(k), lit(tostring(itemIcons[k] or ""))))
	end
	w("\t\t},")
	w("\t},")
	w("")
	w("\tpowerups = {")
	w(("\t\tchance = %s,       -- each kill"):format(lit(tonumber(p.chance) or 0.03)))
	w(("\t\tperRound = %s,        -- the most dropped in one round"):format(lit(tonumber(p.perRound) or 4)))
	w(("\t\tlife = %s,           -- seconds one lies there before it goes"):format(lit(tonumber(p.life) or 25)))
	w(("\t\tduration = %s,       -- seconds a timed one lasts"):format(lit(tonumber(p.duration) or 30)))
	w("\t\tenabled = {")
	for _, pu in ipairs(POWERUPS) do
		w(("\t\t\t%s = %s,   -- %s: %s"):format(pu[1], lit(p.enabled[pu[1]] ~= false), pu[2], pu[3]))
	end
	w("\t\t},")
	w("\t},")
	w("}")
	return table.concat(L, "\n") .. "\n"
end

LootSource.Lit = lit

return LootSource
