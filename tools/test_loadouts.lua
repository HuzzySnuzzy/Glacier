-- tools/test_loadouts.lua: players' classes (GlacierModules/Loadouts), as
-- plain Lua: what goes in which part, what a save may hold, and what a
-- server gives for a class it cannot give in full.
--
--   lua5.1 tools/test_loadouts.lua .

local L = assert(loadfile((arg and arg[1] or ".") .. "/src/ReplicatedStorage/GlacierModules/Loadouts.luau"))()
local n, bad = 0, 0
local function check(ok, what)
	n = n + 1
	if not ok then
		bad = bad + 1
		print("FAIL: " .. what)
	end
end

-- ---- parts ----
check(L.PartOf({ fireRate = 600, slot = "primary" }) == "primary", "a rifle is a primary")
check(L.PartOf({ fireRate = 600, slot = "Secondary" }) == "secondary", "a pistol is a secondary")
check(L.PartOf({ fireRate = 60, slot = "melee" }) == "melee", "a blade is a melee")
check(L.PartOf({ throwable = {}, slot = "utility" }) == "grenade", "a grenade is one, whatever its slot")
check(L.PartOf({ fireRate = 60, magSize = 1, ammoType = "pistol" }) == "secondary", "no slot: by its ammo")
check(L.PartOf({ fireRate = 60, magSize = 1, ammoType = "pg7", slot = "any" }) == "primary", "any slot: a launcher is a primary")
check(L.PartOf({ fireRate = 60, slot = "any" }) == nil, "bare hands and shields are not offered")
check(L.PartOf({ slot = "utility" }) == nil, "nor an apple")
check(L.PartOf({ fireRate = 60, slot = "primary", hidden = true }) == nil, "nor a hidden gun")
check(L.PartOf({ fireRate = 60, slot = "primary", derivedFrom = "ak47" }) == nil, "nor an upgraded one")
check(L.PartOf({ fireRate = 60, slot = "primary", loadout = false }) == nil, "nor one that says no")
check(L.PartOf({ fireRate = 60, slot = "primary", loadout = "secondary" }) == "secondary", "and one that says where goes there")
check(L.PartOf(nil) == nil, "nothing is nothing")

-- ---- what there is ----
local all = {
	ak47 = { name = "AK-47", fireRate = 600, slot = "primary" }, M4A1 = { name = "M4A1", fireRate = 600, slot = "primary" },
	Railgun = { name = "Railgun", fireRate = 45, slot = "primary" }, USP = { name = "USP", fireRate = 300, slot = "secondary" },
	Knife = { name = "Knife", fireRate = 120, slot = "melee" }, HE = { name = "HE", throwable = {} }, Apple = { name = "Apple" },
}
local banned = L.Banned(" Railgun ;  RPG-7, ")
check(banned.railgun and banned["rpg-7"], "a list of names is read")
local have = L.Available(all, function(c) return banned[string.lower(c)] end)
check(#have.primary == 2 and have.primary[1] == "ak47" and have.primary[2] == "M4A1", "primaries, by the name shown")
check(#have.secondary == 1 and #have.melee == 1 and have.grenade[1] == "HE", "one of each other")

-- ---- a save ----
local s = L.Clean(nil)
check(#s.list == L.COUNT and s.at == 1 and s.list[1].name == "Rifleman" and s.list[1].primary == nil, "a new player's five")
s = L.Clean({ at = 99, list = { { name = "rude words", primary = 5, melee = "Knife", junk = {} }, { name = "Ghost", primary = string.rep("a", 500) } } })
check(s.at == 1 and s.list[1].name == "Rifleman" and s.list[1].primary == nil and s.list[1].melee == "Knife" and s.list[1].junk == nil, "what does not belong is dropped")
check(s.list[2].name == "Ghost" and s.list[2].primary == nil and #s.list == 5, "and names too long")
s = L.Clean({ at = 3, list = "x" })
check(s.at == 3 and #s.list == 5, "a list that is not one")
check(L.Clean({ at = 2.5 }).at == 1 and L.Clean({ at = 0 }).at == 1, "a class that is not one")

-- ---- given ----
local r = L.Resolve(L.CleanOne({}, 1), 1, have)
check(r.primary == "M4A1" and r.secondary == "USP" and r.melee == "Knife" and r.grenade == "HE", "a new player's first class")
local blades = { primary = have.primary, secondary = have.secondary, grenade = have.grenade, melee = { "Knife", "Bayonet" } }
for i = 1, L.COUNT do
	check(L.Resolve(L.CleanOne({}, i), i, blades).melee == "Bayonet", "class " .. i .. " starts with the Bayonet")
end
r = L.Resolve(L.CleanOne({}, 3), 3, have)
check(r.primary == "M4A1" and r.secondary == "USP", "a default this place has not got: the free gun after it")
r = L.Resolve(L.CleanOne({}, 3), 3, { primary = { "ak47" }, secondary = have.secondary, melee = have.melee, grenade = have.grenade })
check(r.primary == "ak47", "and without that one: the first there is")
local mine = L.CleanOne({ name = "Ghost", primary = "Railgun", secondary = "none", grenade = "none" }, 2)
r = L.Resolve(mine, 2, have)
check(r.primary == "ak47" and r.secondary == nil and r.grenade == nil and r.melee == "Knife", "a banned gun is made up for, and none stays none")
check(mine.primary == "Railgun", "and what they picked is kept")
check(not r.own.primary and r.own.secondary and not r.own.melee and r.own.grenade, "own: what they picked, and this place gave")
check(L.Resolve(mine, 2, L.Available(all)).primary == "Railgun", "for where it is allowed")
r = L.Resolve({}, 1, {})
check(r.primary == nil and r.name == "Rifleman", "a server with nothing gives nothing")
check(L.Fits(have, "primary", "ak47") and not L.Fits(have, "primary", "USP"), "a pistol does not go in primary")
for i, d in ipairs(L.DEFAULTS) do
	local ok = false
	for _, name in ipairs(L.NAMES) do ok = ok or name == d.name end
	check(ok, "default " .. i .. "'s name is one of the names")
end
check(#L.DEFAULTS == L.COUNT, "a default for each")

-- ---- kits: three attachments and a camo on a class's gun ----
local worn = L.Worn({ rail = "Laser", optic = "RedDot", charm = "Bear", mag = "" })
check(#worn == 2 and worn[1].name == "RedDot" and worn[2].place == "rail", "what is on it, in order, no charm")
local on = L.PutOn({}, 1, "grip", "Foregrip")
on = L.PutOn(on, 2, "optic", "RedDot")
on = L.PutOn(on, 3, "mag", "FastMag")
check(on.grip == "Foregrip" and on.optic == "RedDot" and on.mag == "FastMag" and #L.Worn(on) == 3, "three go on")
local swapped = L.PutOn(on, 1, "stock", "HeavyStock")      -- box 1 is the first in order: the optic
check(swapped.optic == nil and swapped.stock == "HeavyStock" and #L.Worn(swapped) == 3, "a fourth goes in place of the one in its box")
swapped = L.PutOn(on, 1, "mag", "ExtendedMag")
check(swapped.mag == "ExtendedMag" and swapped.optic == nil and #L.Worn(swapped) == 2, "and of the one in its place on the gun")
check(#L.Worn(L.PutOn(on, 2, nil, nil)) == 2 and #L.Worn(on) == 3, "a box emptied; what it was given is left alone")
local c = L.CleanOne({ ability = "light_foot", kits = { primary = { gun = "ak47", junk = 1, camo = "Gold", attached = { optic = "RedDot", mag = "FastMag", grip = "Foregrip", stock = "HeavyStock", rail = 5, charm = "Bear" } },
	secondary = { attached = {} }, melee = { gun = "Knife" }, x = 1 } }, 1)
check(#L.Worn(c.kits.primary.attached) == 3 and c.kits.primary.attached.stock == nil and c.kits.primary.attached.charm == nil and c.kits.primary.camo == "Gold", "no more than three are kept")
check(c.kits.secondary == nil and c.kits.melee == nil and c.kits.x == nil and c.kits.primary.junk == nil and c.ability == "light_foot", "nor what does not belong")
check(L.CleanOne({}, 1).kits == nil, "none, unless there are some")
local preset = { attached = { optic = "Scope4x", mag = "FastMag", grip = "Foregrip", stock = "HeavyStock", charm = "Bear" }, camo = "Tiger" }
local kit, own = L.KitOf(c, "primary", "ak47", preset)
check(own and kit.attached.optic == "RedDot" and kit.camo == "Gold" and kit.attached.charm == "Bear", "the class's own, with the gunsmith's charm")
kit, own = L.KitOf(c, "primary", "M4A1", preset)
check(not own and kit.attached.optic == "Scope4x" and kit.attached.stock == nil and kit.camo == "Tiger", "another gun: as the gunsmith has it, three at most")
c.kits.primary.camo = nil
check(L.KitOf(c, "primary", "ak47", preset).camo == nil, "no camo, if the class says none")
check(next(L.KitOf({}, "primary", "ak47", nil).attached) == nil, "nothing on it anywhere")

-- ---- Zombies' own five ----
local z = L.Clean({ at = 2, list = { { primary = "ak47", secondary = "USP", ability = "head_start" } } }, "zombies")
check(z.at == 2 and #z.list == 5 and z.list[1].primary == nil and z.list[1].secondary == "USP" and z.list[1].ability == "head_start", "a pistol and an ability, no more")
local guns = { primary = { "ak47" }, secondary = { "glock", "M1911", "USP" }, melee = { "Knife" }, grenade = {} }
r = L.Resolve(z.list[2], 2, guns, "zombies")
check(r.secondary == "M1911" and r.primary == nil and r.melee == nil and not r.own.secondary, "the M1911, until another is picked")
check(L.Resolve(z.list[1], 1, guns, "zombies").own.secondary, "and then it is theirs")
for set, made in pairs(L.SETS) do
	check(#made.defaults == L.COUNT and L.DefaultsFor(set) == made.defaults, set .. ": five to start with")
	for _, d in ipairs(made.defaults) do check(L.CleanOne({ name = d.name }, 1, set).name == d.name, d.name .. " is one of the names") end
end

-- ---- sorts ----
check(L.SortOf({ ammoType = "AR" }) == "ar" and L.SortOf({ ammoType = "pg7", projectile = {} }) == "launcher" and L.SortOf({ special = true, ammoType = "ar" }) == "special", "sorted by its ammo, or what it says")
check(L.SortOf({ sort = "Crossbows", ammoType = "ar" }) == "crossbows" and L.SortOf({}) == "other", "or a sort of its own")

print(("loadouts: %d checks, %d failed"):format(n, bad))
os.exit(bad == 0 and 0 or 1)
