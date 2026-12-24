-- ModuleScript: Abilities
--
-- ABILITIES (docs/HUB.md): one goes in each class, and is yours for as long
-- as you have that class. They UNLOCK with the XP of all your guns together
-- (GlacierModules.WeaponXP), earned in any mode: a kill is 100.
--
-- One is a line in the LIST:
--   key, name, desc
--   xp          how much of it unlocks it (0: from the start)
--   sets        which classes offer it: { mp = true, zombies = true }
--   modifiers   what it does to you, while you have it: Glacier.SetModifier's
--               keys (MoveScale, SprintTime, ReloadSpeed: times what it was)
--   grenades    that many more to start a life with
--   points      Zombies: that many more points to start a game with
--   health      Zombies: that much more health
--   scavenger   true: walk over a gun of a kind you carry and take its
--               rounds (WeaponDropServer; sv_pickupAmmo)
--   icon        which picture of the sheet (SHEET: four across, two down)
--
-- Pure (tools/test_classmenu.lua).

local Abilities = {}

-- The pictures, one image of eight (assets/menu/abilities.png, which
-- tools/make_ability_icons.py draws). 0: none, and each shows its first letters.
Abilities.SHEET = 131990247186266
Abilities.CELL, Abilities.ACROSS = 256, 4
Abilities.DRAWN = 7      -- how many of the cells the uploaded one has: those after show their letters

local BOTH = { mp = true, zombies = true }
Abilities.LIST = {
	{ key = "light_foot", name = "Light Foot", desc = "Move 5% faster.", xp = 0, sets = BOTH, icon = 1,
		modifiers = { MoveScale = 1.05 } },
	{ key = "long_wind", name = "Long Wind", desc = "Sprint for twice as long.", xp = 2500, sets = BOTH, icon = 2,
		modifiers = { SprintTime = 2 } },
	{ key = "scavenger", name = "Scavenger", desc = "Walk over a gun like yours to take its ammo.", xp = 5000, sets = { mp = true }, icon = 7,
		scavenger = true },
	{ key = "deft_hands", name = "Deft Hands", desc = "Reload 25% faster.", xp = 7500, sets = BOTH, icon = 3,
		modifiers = { ReloadSpeed = 1.25 } },
	{ key = "deep_pockets", name = "Deep Pockets", desc = "Carry one more grenade.", xp = 15000, sets = BOTH, icon = 4,
		grenades = 1 },
	{ key = "head_start", name = "Head Start", desc = "Start each game with 500 more points.", xp = 10000, sets = { zombies = true }, icon = 5,
		points = 500 },
	{ key = "thick_skin", name = "Thick Skin", desc = "50 more health.", xp = 30000, sets = { zombies = true }, icon = 6,
		health = 50 },
}

function Abilities.Get(key)
	for _, a in ipairs(Abilities.LIST) do
		if a.key == key then return a end
	end
	return nil
end

-- Those one set of classes offers, the soonest unlocked first.
function Abilities.For(set)
	local out = {}
	for i, a in ipairs(Abilities.LIST) do
		if a.sets[set or "mp"] then table.insert(out, { a = a, i = i }) end
	end
	table.sort(out, function(x, y)
		if x.a.xp ~= y.a.xp then return x.a.xp < y.a.xp end
		return x.i < y.i
	end)
	for i, x in ipairs(out) do out[i] = x.a end
	return out
end

-- The one a class has, where it may be had: of that set, and unlocked with
-- `xp` (nil: whatever they have). Else nil.
function Abilities.Allowed(key, set, xp)
	local a = Abilities.Get(key)
	if not a or not a.sets[set or "mp"] then return nil end
	if xp and xp < a.xp then return nil end
	return a
end

-- Every gun's XP together: { [gun] = xp }.
function Abilities.Total(all)
	local n = 0
	for _, xp in pairs(all or {}) do n = n + (tonumber(xp) or 0) end
	return n
end

return Abilities
