-- ModuleScript: Zombies/DevTools/LootSource
--
-- The Zombies pack's Loot module as text: what its Dev Tools sections (the
-- Hooks tab; DevTools) write when they save -- the Mystery Crate, the
-- Upgrader, the power-ups and how they look, the icons, with their comments
-- -- from the table they edit. Pure: no Roblox, so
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
	{ "reloadStartTime", "Shell reload: start" },
	{ "shellTime", "Shell reload: each" },
	{ "reloadFinishTime", "Shell reload: end" },
	{ "projectile.explode.damage", "Blast damage" },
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

-- Any plain value on one line: a list as { 1, 2, 3 }, a table by its keys
-- (sorted), nested as deep as it goes.
local function inline(v, depth)
	depth = depth or 0
	if type(v) ~= "table" then return lit(v) end
	if depth > 6 then return "{}" end
	local n = #v
	local count = 0
	for _ in pairs(v) do count = count + 1 end
	local parts = {}
	if n > 0 and count == n then
		for i = 1, n do parts[i] = inline(v[i], depth + 1) end
	else
		for _, k in ipairs(sortedKeys(v)) do
			table.insert(parts, keyText(k) .. " = " .. inline(v[k], depth + 1))
		end
	end
	if #parts == 0 then return "{}" end
	return "{ " .. table.concat(parts, ", ") .. " }"
end
LootSource.Inline = inline

-- { r, g, b } as written: whole numbers 0-255 (or the default).
local function rgbText(t, default)
	local c = (type(t) == "table" and tonumber(t[1]) and tonumber(t[2]) and tonumber(t[3])) and t or default
	local out = {}
	for i = 1, 3 do
		local v = math.floor((tonumber(c[i]) or 0) + 0.5)
		if v < 0 then v = 0 elseif v > 255 then v = 255 end
		out[i] = tostring(v)
	end
	return "{ " .. table.concat(out, ", ") .. " }"
end

function LootSource.Render(d)
	local L = {}
	local function w(s) table.insert(L, s) end
	local c, u, p = d.crate, d.upgrade, d.powerups
	w("-- ModuleScript: Zombies/Loot")
	w("--")
	w("-- What the Mystery Crate holds, what the Upgrader makes of each gun, and the")
	w("-- power-ups. Dev Tools' Hooks tab (Zombies) writes this file (Save); it is plain")
	w("-- data, so editing it by hand works too. Weapon names are their modules'")
	w("-- names (case does not matter).")
	w("return {")
	w("\tcrate = {")
	w(("\t\tcost = %s,          -- points a go"):format(lit(tonumber(c.cost) or 950)))
	w(("\t\tmoveAfter = %s,       -- goes before it may move on"):format(lit(tonumber(c.moveAfter) or 4)))
	w(("\t\tmoveChance = %s,   -- the chance it moves on, each go after that"):format(lit(tonumber(c.moveChance) or 0.25)))
	w(("\t\tupgraded = %s,    -- upgraded guns come out too (a quarter as often as their own)"):format(lit(c.upgraded == true)))
	w(("\t\tspecials = %s,     -- a special weapon comes out this often against a gun of the same weight"):format(lit(tonumber(c.specials) or 0.25)))
	w("\t\t-- What it can give, and how often against the rest (a weight).")
	w("\t\t-- Empty: every installed gun, the same.")
	w("\t\tweapons = {")
	for _, k in ipairs(sortedKeys(c.weapons)) do
		local wt = tonumber(c.weapons[k])
		if wt and wt > 0 then w(("\t\t\t%s = %s,"):format(keyText(k), lit(wt))) end
	end
	w("\t\t},")
	w("\t\t-- A map's own list, used instead of `weapons` on that map (its name,")
	w("\t\t-- with or without \"Zombies_\"): Depot = { ak47 = 1, Arc_Pistol = 1 }.")
	w("\t\tmaps = {")
	local maps = type(c.maps) == "table" and c.maps or {}
	for _, k in ipairs(sortedKeys(maps)) do
		local list = maps[k]
		if type(list) == "table" and next(list) ~= nil then
			local clean = {}
			for name, wt in pairs(list) do
				if tonumber(wt) and tonumber(wt) > 0 then clean[name] = tonumber(wt) end
			end
			if next(clean) ~= nil then w(("\t\t\t%s = %s,"):format(keyText(k), inline(clean))) end
		end
	end
	w("\t\t},")
	w("\t},")
	w("")
	w("\t-- SPECIAL WEAPONS: each made at the start of a game from a gun that is")
	w("\t-- installed (`base`; it looks like it), with `set` over its numbers and")
	w("\t-- `scale` times them. The Mystery Crate's only (rarer: crate.specials),")
	w("\t-- and one at a time each. What makes one special (engine, Specials):")
	w("\t--   chain = { hops, range, falloff, damage, color }   lightning that jumps")
	w("\t--                                                     from a hit body on")
	w("\t--   blast = { cone, range, falloff, push, lift, color } a cone of force in")
	w("\t--                                                     place of a round that")
	w("\t--                                                     throws what it hits")
	w("\t--   shock = { stun, time, dps, percent, color }       every body struck")
	w("\t--                                                     stands stunned and")
	w("\t--                                                     burns (percent: of")
	w("\t--                                                     its full health/sec)")
	w("\t--   projectile = { ..., explode = ... }               a splash on impact")
	w("\t-- And in its `set`, ANOTHER WAY OF FIRING, d-pad right changes over to:")
	w("\t--   alt = { name, scale, set }                        over the numbers above")
	w("\tspecials = {")
	local specials = type(d.specials) == "table" and d.specials or {}
	for _, k in ipairs(sortedKeys(specials)) do
		local e = specials[k]
		if type(e) == "table" and type(e.base) == "string" and e.base ~= "" then
			w(("\t\t%s = {"):format(keyText(k)))
			w(("\t\t\tbase = %s,"):format(lit(e.base)))
			if type(e.name) == "string" and e.name ~= "" then w(("\t\t\tname = %s,"):format(lit(e.name))) end
			if type(e.set) == "table" and next(e.set) ~= nil then w(("\t\t\tset = %s,"):format(inline(e.set))) end
			if type(e.scale) == "table" and next(e.scale) ~= nil then w(("\t\t\tscale = %s,"):format(inline(e.scale))) end
			w("\t\t},")
		end
	end
	w("\t},")
	w("")
	w("\tupgrade = {")
	w(("\t\tcost = %s,"):format(lit(tonumber(u.cost) or 5000)))
	w(("\t\tsuffix = %s,   -- added to an upgraded gun's name"):format(lit(tostring(u.suffix or " Mk II"))))
	w("\t\t-- An upgraded gun's shot: a sound key (the pack's Sounds; fire_upgraded")
	w("\t\t-- is 10998895498). A gun's own `sound` below, or a FireUpgraded in its")
	w("\t\t-- module, comes first; one that becomes another weapon keeps that one's.")
	w(("\t\tsound = %s,"):format(lit(tostring(u.sound ~= nil and u.sound ~= "" and u.sound or "fire_upgraded"))))
	w("\t\t-- The camo every upgraded gun wears, over the player's own (a camo's")
	w("\t\t-- name; \"\" for none): the pack's Camos/Obsidian, in one of its colours")
	w("\t\t-- at random (Obsidian_Red: always that one), or Camos/Upgraded. A gun's")
	w("\t\t-- own entry below can say another (`camo`).")
	w(("\t\tcamo = %s,"):format(lit(tostring(u.camo == nil and "Obsidian" or u.camo))))
	w("\t\t-- Every gun the Upgrader takes: its numbers times these (a path with")
	w("\t\t-- dots reaches inside: \"projectile.explode.damage\").")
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
	w("\t\t-- A gun of its own: `to` another weapon instead, or its own `name`,")
	w("\t\t-- `sound` and numbers (any of boost's, over the ones above).")
	w("\t\tweapons = {")
	for _, k in ipairs(sortedKeys(u.weapons)) do
		local e = u.weapons[k]
		if type(e) == "table" then
			local parts = {}
			if type(e.to) == "string" and e.to ~= "" then table.insert(parts, "to = " .. lit(e.to)) end
			if type(e.name) == "string" and e.name ~= "" then table.insert(parts, "name = " .. lit(e.name)) end
			if (type(e.sound) == "string" and e.sound ~= "") or type(e.sound) == "number" then
				table.insert(parts, "sound = " .. lit(tostring(e.sound)))
			end
			if type(e.camo) == "string" then table.insert(parts, "camo = " .. lit(e.camo)) end
			for _, f in ipairs(sortedKeys(e)) do
				if f ~= "to" and f ~= "name" and f ~= "sound" and type(e[f]) == "number" then
					table.insert(parts, keyText(f) .. " = " .. lit(e[f]))
				end
			end
			if #parts > 0 then w(("\t\t\t%s = { %s },"):format(keyText(k), table.concat(parts, ", "))) end
		end
	end
	w("\t\t},")
	w("\t},")
	w("")
	-- THE KNIFE everyone starts with: a melee weapon's module name; blank,
	-- the engine's (sv_melee_knife). A map's own over that.
	local knife = type(d.knife) == "table" and d.knife or {}
	w("\t-- THE KNIFE everyone starts with (the quick melee's): a melee weapon's")
	w("\t-- module name, its model, animation and meleeDamage. Blank: the engine's")
	w("\t-- (sv_melee_knife). A map's own (its name, with or without \"Zombies_\")")
	w("\t-- over that. A melee weapon on a wall buy changes yours for the game.")
	w("\tknife = {")
	w(("\t\tdefault = %s,"):format(lit(tostring(knife.default or ""))))
	w("\t\tmaps = {")
	local knifeMaps = type(knife.maps) == "table" and knife.maps or {}
	for _, k in ipairs(sortedKeys(knifeMaps)) do
		local v = knifeMaps[k]
		if type(v) == "string" and v ~= "" then w(("\t\t\t%s = %s,"):format(keyText(k), lit(v))) end
	end
	w("\t\t},")
	w("\t},")
	w("")
	-- THE STARTING WEAPON: a gun's module name, or several with commas (the
	-- first installed). A map's own over that.
	local start = type(d.start) == "table" and d.start or {}
	w("\t-- THE STARTING WEAPON everyone starts each life with, and the companion")
	w("\t-- soldiers too: a gun's module name, or several with commas (the first")
	w("\t-- installed). A map's own (its name, with or without \"Zombies_\") over")
	w("\t-- that. None of them installed: sv_zombies_start_weapon.")
	w("\tstart = {")
	w(("\t\tdefault = %s,"):format(lit(tostring(start.default or ""))))
	w("\t\tmaps = {")
	local startMaps = type(start.maps) == "table" and start.maps or {}
	for _, k in ipairs(sortedKeys(startMaps)) do
		local v = startMaps[k]
		if type(v) == "string" and v ~= "" then w(("\t\t\t%s = %s,"):format(keyText(k), lit(v))) end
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
	w(("\t\tsize = %s,          -- studs across, the longest way"):format(lit(tonumber(p.size) or 2.4)))
	w(("\t\tglow = %s,   -- the light and the sparks around every one"):format(rgbText(p.glow, { 120, 255, 110 })))
	w("\t\t-- What each looks like: a mesh id, shown in neon of its colour. No")
	w("\t\t-- mesh: a glowing box with its name over it.")
	w("\t\tlooks = {")
	local looks = type(p.looks) == "table" and p.looks or {}
	for _, k in ipairs(sortedKeys(looks)) do
		local e = looks[k]
		if type(e) == "table" then
			local parts = {}
			local mesh = string.match(tostring(e.mesh or ""), "%d+")
			if mesh then table.insert(parts, "mesh = " .. lit(mesh)) end
			if type(e.colour) == "table" then table.insert(parts, "colour = " .. rgbText(e.colour, { 255, 196, 70 })) end
			if #parts > 0 then w(("\t\t\t%s = { %s },"):format(keyText(k), table.concat(parts, ", "))) end
		end
	end
	w("\t\t},")
	w("\t\tenabled = {")
	for _, pu in ipairs(POWERUPS) do
		w(("\t\t\t%s = %s,   -- %s: %s"):format(pu[1], lit(p.enabled[pu[1]] ~= false), pu[2], pu[3]))
	end
	w("\t\t},")
	w("\t},")
	w("}")
	return table.concat(L, "\n") .. "\n"
end

-- THE PACK'S SOUNDS module as text (Zombies/Sounds): its sound keys, from
-- { key = { ids = { ... }, volume, range } }, fire_upgraded first.
function LootSource.RenderSounds(defs)
	local L = {}
	local function w(s) table.insert(L, s) end
	w("-- ModuleScript: Zombies/Sounds -- the pack's own sound keys (SoundKeys'")
	w("-- shape; merged on the server and every client at install).")
	w("--")
	w("-- fire_upgraded: an upgraded gun's shot (the Upgrader's, unless Loot or the")
	w("-- gun names another), heard by you and everyone near. Dev Tools' Hooks tab")
	w("-- (Zombies, Upgrader) writes this file when a shot is given as an id:")
	w("-- fire_upgraded for every upgraded gun, fire_upgraded_<gun> for one.")
	w("--")
	w("-- The rest are the mode's: zombie_growl (each zombie now and then),")
	w("-- zombie_bite (a zombie's hit, and its swipe through a window), and the")
	w("-- round start (on every screen), a purchase (anything bought) and a door's")
	w("-- debris clearing. `speed` is the playback speed, `eq` an equalizer's gains")
	w("-- in dB, as Studio's PlaybackSpeed and EqualizerSoundEffect.")
	w("return {")
	local keys = sortedKeys(defs)
	table.sort(keys, function(a, b)
		if a == "fire_upgraded" then return b ~= "fire_upgraded" end
		if b == "fire_upgraded" then return false end
		return string.lower(tostring(a)) < string.lower(tostring(b))
	end)
	for _, k in ipairs(keys) do
		local d = defs[k]
		if type(d) == "table" then
			local ids = {}
			for _, id in ipairs(type(d.ids) == "table" and d.ids or {}) do
				local n = string.match(tostring(id), "%d+")
				if n then table.insert(ids, lit("rbxassetid://" .. n)) end
			end
			local parts = { "ids = { " .. table.concat(ids, ", ") .. " }" }
			for _, f in ipairs(sortedKeys(d)) do
				if f ~= "ids" then
					local v = d[f]
					if type(v) == "number" or type(v) == "boolean" or type(v) == "string" then
						table.insert(parts, keyText(f) .. " = " .. lit(v))
					elseif type(v) == "table" then
						-- A flat table (eq's gains): its plain values, in order.
						local inner = {}
						for _, g in ipairs(sortedKeys(v)) do
							local gv = v[g]
							if type(gv) == "number" or type(gv) == "boolean" or type(gv) == "string" then
								table.insert(inner, keyText(g) .. " = " .. lit(gv))
							end
						end
						table.insert(parts, keyText(f) .. " = { " .. table.concat(inner, ", ") .. " }")
					end
				end
			end
			w(("\t%s = { %s },"):format(keyText(k), table.concat(parts, ", ")))
		end
	end
	w("}")
	return table.concat(L, "\n") .. "\n"
end

LootSource.Lit = lit

return LootSource
