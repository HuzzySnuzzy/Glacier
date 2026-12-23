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
check(r.primary == "ak47" and r.secondary == "USP", "a default this place has not got: the first there is")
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

print(("loadouts: %d checks, %d failed"):format(n, bad))
os.exit(bad == 0 and 0 or 1)
