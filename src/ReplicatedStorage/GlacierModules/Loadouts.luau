-- ModuleScript: Loadouts
--
-- CLASSES (docs/HUB.md): five kits of a player's own, made in CREATE A
-- CLASS, kept in their save for the whole game, and given to them by
-- whatever mode is running. There are two SETS of five:
--
--   mp        a primary, a secondary, a blade, a grenade and an ability
--             (Glacier.GiveClass: at every spawn)
--   zombies   a starting pistol, an ability and five cards to draw from
--             (Glacier.WearClass: at the start of each life; docs/CARDS.md)
--
-- A gun in a class has its own KIT there: up to three attachments and a
-- camo. One never touched comes as the gun is set up in the gunsmith.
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
Loadouts.ATTACHMENTS = 3      -- on a gun in a class, at most

-- Where on a gun they go, in the order shown (Gunsmith.SLOTS, less the
-- charm: that is looks only, takes none of the three, and is the
-- gunsmith's).
Loadouts.PLACES = { "optic", "mag", "grip", "stock", "rail" }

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

-- The five a new player starts with: the first of each list the server has,
-- and they own (a gun with a price has to be bought: docs/CAREER.md).
local BLADES = { "Bayonet", "Knife" }
Loadouts.DEFAULTS = {
	{ name = "Rifleman", primary = { "M4A1" }, secondary = { "USP" }, melee = BLADES },
	{ name = "Assault", primary = { "ak47", "M4A1" }, secondary = { "glock", "USP" }, melee = BLADES },
	{ name = "Marksman", primary = { "M-14", "M4A1" }, secondary = { "M1911" }, melee = BLADES },
	{ name = "Breacher", primary = { "M1897_Trench_Gun" }, secondary = { "M1911" }, melee = BLADES },
	{ name = "Support", primary = { "negev", "M4A1" }, secondary = { "USP" }, melee = BLADES },
}

-- ... and in Zombies: the map's own pistol, until another is picked.
local PISTOL = { "M1911", "USP", "glock" }
local ZOMBIE_DEFAULTS = {
	{ name = "Last Stand", secondary = PISTOL, cards = { "LooseChange", "SpareRounds", "ThickCoat", "BoardedIn", "FullPockets" } },
	{ name = "Nightshift", secondary = PISTOL, cards = { "Tailwind", "LooseChange", "SteadyHand", "SpareRounds", "ThickCoat" } },
	{ name = "Hunter", secondary = PISTOL, cards = { "SteadyHand", "SpareRounds", "FullPockets", "Tailwind", "LooseChange" } },
	{ name = "Warden", secondary = PISTOL, cards = { "BoardedIn", "ThickCoat", "FullPockets", "LooseChange", "SpareRounds" } },
	{ name = "Plan B", secondary = PISTOL, cards = { "FullPockets", "Tailwind", "BoardedIn", "SteadyHand", "ThickCoat" } },
}

-- What each set of classes is made of.
Loadouts.SETS = {
	mp = { parts = { "primary", "secondary", "melee", "grenade" }, guns = { "primary", "secondary" }, defaults = Loadouts.DEFAULTS },
	zombies = { parts = { "secondary" }, guns = { "secondary" }, defaults = ZOMBIE_DEFAULTS, cards = 5 },
}

-- THE SORTS OF GUN, in the order they are listed. A gun's own `sort` that is
-- none of these is one more, after them.
Loadouts.SORTS = {
	{ key = "pistol", label = "Pistols" }, { key = "smg", label = "SMGs" }, { key = "ar", label = "Rifles" },
	{ key = "shotgun", label = "Shotguns" }, { key = "lmg", label = "LMGs" }, { key = "sniper", label = "Snipers" },
	{ key = "launcher", label = "Launchers" }, { key = "special", label = "Special" }, { key = "other", label = "Other" },
}
function Loadouts.SortOf(stats)
	local own = type(stats.sort) == "string" and string.lower(stats.sort) or ""
	if own ~= "" then return own end
	if stats.special == true then return "special" end
	local ammo = type(stats.ammoType) == "string" and string.lower(stats.ammoType) or ""
	for _, t in ipairs(Loadouts.SORTS) do
		if t.key == ammo then return ammo end
	end
	if type(stats.projectile) == "table" then return "launcher" end
	return "other"
end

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

local function setOf(set) return Loadouts.SETS[set or "mp"] or Loadouts.SETS.mp end

function Loadouts.DefaultsFor(set) return setOf(set).defaults end

-- What is on a gun, in order: { { place, name }, ... }. (Not a charm.)
function Loadouts.Worn(attached)
	local out = {}
	for _, place in ipairs(Loadouts.PLACES) do
		local n = name(type(attached) == "table" and attached[place] or nil)
		if n then table.insert(out, { place = place, name = n }) end
	end
	return out
end

-- No more than there may be: the first three, in order.
local function few(attached)
	local out = {}
	for i, a in ipairs(Loadouts.Worn(attached)) do
		if i <= Loadouts.ATTACHMENTS then out[a.place] = a.name end
	end
	return out
end

-- An attachment into one of a gun's boxes (1 to 3), in place of what is in
-- it -- and of whatever else is on the same place of the gun. No name: the
-- box emptied. Returns what is on it then.
function Loadouts.PutOn(attached, box, place, what)
	local out = few(attached)
	local was = Loadouts.Worn(out)[box]
	if was then out[was.place] = nil end
	if what then out[place] = what end
	return few(out)
end

-- One class as it may be kept: its parts' names, its guns' kits, its ability,
-- one of the NAMES, and in Zombies its cards (each once; which of them they
-- have is CardServer's to say). Anything else in it is dropped; "none" is a
-- part left empty on purpose.
function Loadouts.CleanOne(raw, index, set)
	raw = type(raw) == "table" and raw or {}
	local made = setOf(set)
	local default = made.defaults[index] or made.defaults[1]
	local out = { name = has(Loadouts.NAMES, raw.name) and raw.name or default.name, ability = name(raw.ability) }
	for _, part in ipairs(made.parts) do out[part] = name(raw[part]) end
	local kits = type(raw.kits) == "table" and raw.kits or {}
	for _, part in ipairs(made.guns) do
		local k = kits[part]
		if type(k) == "table" and name(k.gun) then
			out.kits = out.kits or {}
			out.kits[part] = { gun = k.gun, attached = few(k.attached), camo = name(k.camo) }
		end
	end
	if made.cards then
		out.cards = {}
		for _, id in ipairs(type(raw.cards) == "table" and raw.cards or default.cards or {}) do
			if #out.cards < made.cards and name(id) and not has(out.cards, id) then table.insert(out.cards, id) end
		end
	end
	return out
end

-- A save's classes: five, whatever was in it, and the one chosen.
function Loadouts.Clean(raw, set)
	raw = type(raw) == "table" and raw or {}
	local list = type(raw.list) == "table" and raw.list or {}
	local out = { list = {}, at = 1 }
	for i = 1, Loadouts.COUNT do out.list[i] = Loadouts.CleanOne(list[i], i, set) end
	local at = tonumber(raw.at)
	if at and at == math.floor(at) and at >= 1 and at <= Loadouts.COUNT then out.at = at end
	return out
end

-- How `gun` comes in a class's part: { attached, camo }, and whether that is
-- the class's own say -- else it is `preset`, the gun as the gunsmith has it
-- ({ attached, camo }), with no more on it than a class may have.
function Loadouts.KitOf(class, part, gun, preset)
	local k = class and class.kits and class.kits[part]
	local own = k ~= nil and k.gun == gun
	preset = type(preset) == "table" and preset or {}
	local out = { attached = few(own and k.attached or preset.attached), camo = own and k.camo or nil }
	if not own then out.camo = name(preset.camo) end
	out.attached.charm = name(type(preset.attached) == "table" and preset.attached.charm or nil)
	return out, own
end

-- Whether `class` can go in `part` here.
function Loadouts.Fits(available, part, class)
	return has((available or {})[part], class)
end

-- A class as this server can give it: what was picked where it is there,
-- else what a new player's has, else the first there is. nil: nothing goes
-- there (or it was left empty). own[part]: it is what they picked.
function Loadouts.Resolve(class, index, available, set)
	local made = setOf(set)
	local default = made.defaults[index] or made.defaults[1]
	local out = { name = class.name or default.name, own = {}, ability = class.ability, cards = class.cards or default.cards }
	for _, key in ipairs(made.parts) do
		local list = (available or {})[key] or {}
		local pick = class[key]
		if pick == "none" then
			out[key], out.own[key] = nil, true
		elseif pick and has(list, pick) then
			out[key], out.own[key] = pick, true
		else
			local found = nil
			for _, want in ipairs(default[key] or {}) do
				if has(list, want) then
					found = want
					break
				end
			end
			out[key] = found or list[1]
		end
	end
	return out
end

return Loadouts
