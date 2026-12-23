-- ModuleScript: Loadouts
--
-- CLASSES (docs/HUB.md): five kits of a player's own -- a primary, a
-- secondary, a blade and a grenade -- set up in the main menu, kept in their
-- save for the whole game, and given to them by whatever mode is running
-- (Glacier.GiveClass): multiplayer at every spawn, Zombies at the start of a
-- game. The guns come as they were set up in the gunsmith.
--
-- (Players see CLASSES. The code says Loadouts, since Classes is already
-- the word for what a weapon fights as: melee, ranged, magic.)
--
-- WHAT CAN GO IN ONE: every weapon and grenade loaded, by its module:
--   slot = "primary" | "secondary" | "melee"   where it goes (a gun with no
--                       slot goes by its ammoType: a pistol is a secondary)
--   throwable           a grenade
--   loadout = false     never offered; loadout = "primary" (or another part):
--                       offered there, whatever its slot says
--   hidden, or made from another (an upgraded gun)   never offered
-- and not on sv_class_banned, the server's list of what nobody starts with.
--
-- A class keeps the names picked. What this server does not have, or does
-- not allow, is made up for as it is given (Resolve), and is still picked
-- when they are next somewhere that has it.
--
-- Pure: the rules only, used on both sides (tools/test_loadouts.lua).

local Loadouts = {}

Loadouts.COUNT = 5

Loadouts.PARTS = {
	{ key = "primary", label = "Primary" },
	{ key = "secondary", label = "Secondary" },
	{ key = "melee", label = "Melee" },
	{ key = "grenade", label = "Grenade" },
}

-- What a class can be called: picked from these, not typed.
Loadouts.NAMES = {
	"Rifleman", "Assault", "Marksman", "Breacher", "Support", "Runner", "Scout", "Sniper", "Gunner", "Sapper",
	"Raider", "Ranger", "Hunter", "Warden", "Ghost", "Reaper", "Frostbite", "Avalanche", "Whiteout", "Permafrost",
	"Black Ice", "Nightshift", "Last Stand", "Plan B",
}

-- The five a new player starts with: the first of each list the server has.
local BLADES = { "Bayonet", "Knife" }
Loadouts.DEFAULTS = {
	{ name = "Rifleman", primary = { "M4A1" }, secondary = { "USP" }, melee = BLADES },
	{ name = "Assault", primary = { "ak47" }, secondary = { "glock" }, melee = BLADES },
	{ name = "Marksman", primary = { "M-14" }, secondary = { "M1911" }, melee = BLADES },
	{ name = "Breacher", primary = { "M1897_Trench_Gun" }, secondary = { "M1911" }, melee = BLADES },
	{ name = "Support", primary = { "negev" }, secondary = { "USP" }, melee = BLADES },
}

local LONGEST = 64

local function has(list, v)
	for _, x in ipairs(list or {}) do
		if x == v then return true end
	end
	return false
end

local SIDEARMS = { pistol = true }

-- Which part of a class a weapon or item goes in, or nil for none.
function Loadouts.PartOf(stats)
	if type(stats) ~= "table" or stats.loadout == false then return nil end
	if stats.hidden == true or stats.devOnly == true then return nil end
	if stats.derivedFrom ~= nil or stats.attachBase ~= nil then return nil end
	if type(stats.loadout) == "string" then
		local want = string.lower(stats.loadout)
		for _, p in ipairs(Loadouts.PARTS) do
			if p.key == want then return want end
		end
	end
	if type(stats.throwable) == "table" then return "grenade" end
	if type(stats.fireRate) ~= "number" then return nil end
	local slot = type(stats.slot) == "string" and string.lower(stats.slot) or ""
	if slot == "primary" or slot == "secondary" or slot == "melee" then return slot end
	if slot ~= "" and slot ~= "any" then return nil end
	if stats.magSize == nil and stats.ammoType == nil then return nil end
	return SIDEARMS[string.lower(tostring(stats.ammoType or ""))] and "secondary" or "primary"
end

-- A list as a cvar writes it ("Railgun, RPG-7") -> { railgun = true, ... }.
function Loadouts.Banned(text)
	local out = {}
	for name in string.gmatch(tostring(text or ""), "[^,;]+") do
		name = string.lower((string.gsub(string.gsub(name, "^%s+", ""), "%s+$", "")))
		if name ~= "" then out[name] = true end
	end
	return out
end

-- What there is to pick from: { primary = { class, ... }, ... }, each in the
-- order of the names shown. `all` = { [class] = stats }; `skip(class)`: left out.
function Loadouts.Available(all, skip)
	local out, shown = {}, {}
	for _, p in ipairs(Loadouts.PARTS) do out[p.key] = {} end
	for class, stats in pairs(all or {}) do
		local part = Loadouts.PartOf(stats)
		if part and not (skip and skip(class, stats)) then
			table.insert(out[part], class)
			shown[class] = string.lower(type(stats.name) == "string" and stats.name ~= "" and stats.name or tostring(class))
		end
	end
	for _, list in pairs(out) do
		table.sort(list, function(a, b)
			if shown[a] ~= shown[b] then return shown[a] < shown[b] end
			return a < b
		end)
	end
	return out
end

local function name(v)
	return type(v) == "string" and v ~= "" and #v <= LONGEST and v or nil
end

-- One class as it may be kept: its parts' names and one of the NAMES.
-- Anything else in it is dropped; "none" is a part left empty on purpose.
function Loadouts.CleanOne(raw, index)
	raw = type(raw) == "table" and raw or {}
	local default = Loadouts.DEFAULTS[index] or Loadouts.DEFAULTS[1]
	local out = { name = has(Loadouts.NAMES, raw.name) and raw.name or default.name }
	for _, p in ipairs(Loadouts.PARTS) do out[p.key] = name(raw[p.key]) end
	return out
end

-- A save's classes: five, whatever was in it, and the one chosen.
function Loadouts.Clean(raw)
	raw = type(raw) == "table" and raw or {}
	local list = type(raw.list) == "table" and raw.list or {}
	local out = { list = {}, at = 1 }
	for i = 1, Loadouts.COUNT do out.list[i] = Loadouts.CleanOne(list[i], i) end
	local at = tonumber(raw.at)
	if at and at == math.floor(at) and at >= 1 and at <= Loadouts.COUNT then out.at = at end
	return out
end

-- Whether `class` can go in `part` here.
function Loadouts.Fits(available, part, class)
	return has((available or {})[part], class)
end

-- A class as this server can give it: what was picked where it is there,
-- else what a new player's has, else the first there is. nil: nothing goes
-- there (or it was left empty). own[part]: it is what they picked.
function Loadouts.Resolve(class, index, available)
	local default = Loadouts.DEFAULTS[index] or Loadouts.DEFAULTS[1]
	local out = { name = class.name or default.name, own = {} }
	for _, p in ipairs(Loadouts.PARTS) do
		local list = (available or {})[p.key] or {}
		local pick = class[p.key]
		if pick == "none" then
			out[p.key], out.own[p.key] = nil, true
		elseif pick and has(list, pick) then
			out[p.key], out.own[p.key] = pick, true
		else
			local found = nil
			for _, want in ipairs(default[p.key] or {}) do
				if has(list, want) then
					found = want
					break
				end
			end
			out[p.key] = found or list[1]
		end
	end
	return out
end

return Loadouts
