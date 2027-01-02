-- tools/test_hubcatalog.lua: the games on the main menu (Glacier1/HubCatalog, the
-- real one), outside Roblox: every one comes from a pack, says for itself what it
-- is, and gets its own maps, modes and packs. Run by tools/check_place.py; prints
-- FAIL: lines.
--
--   lua5.1 tools/test_hubcatalog.lua <repo root>

local root = arg[1] or "."
local bad, n = 0, 0
local function check(ok, what) n = n + 1 if not ok then bad = bad + 1 print("FAIL: " .. what) end end
math.clamp = function(v, a, b) return math.max(a, math.min(b, v)) end
local function read(p) local f = assert(io.open(root .. "/" .. p)) local s = f:read("*a") f:close() return s end

-- A LITTLE OF ROBLOX
local function inst(class, name, kids, attributes, tags)
	local i = { ClassName = class, Name = name, kids = kids or {}, attributes = attributes or {}, tags = tags or {} }
	function i:IsA(c) return c == class end
	function i:GetChildren() return self.kids end
	function i:GetDescendants()
		local out = {}
		local function walk(at) for _, k in ipairs(at.kids) do table.insert(out, k) walk(k) end end
		walk(self)
		return out
	end
	function i:FindFirstChild(want) for _, k in ipairs(self.kids) do if k.Name == want then return k end end end
	function i:WaitForChild(want) return assert(self:FindFirstChild(want), want) end
	function i:GetAttribute(k) return self.attributes[k] end
	for _, k in ipairs(i.kids) do k.Parent = i end
	return i
end
local function map(name, tags, attributes) return inst("Folder", name, { inst("Part", "Spawn", nil, nil, tags) }, attributes) end
local function pack(name, info, kids)
	kids = kids or {}
	local mod = inst("ModuleScript", "PackInfo")
	mod.info = info
	table.insert(kids, mod)
	return inst("Folder", name, kids)
end

local installed = {}
local packs = inst("Folder", "Packs")
local mapsHere = inst("Folder", "Maps")
local modules = {
	Config = { GetDefault = function(k) return k .. "!" end },
	OnlyFor = { Of = function(m) return m.attributes.OnlyFor end, Ids = function(v) return v end, Allows = function(plr, e) return e.onlyFor == nil or e.onlyFor == plr end },
	Registry = { Packs = { Installed = installed } },
}
local function handle(name) return { mod = name } end
local folder = { WaitForChild = function(_, k) return handle(k) end }
local services = {
	CollectionService = { GetTags = function(_, i) return i.tags end },
	ReplicatedStorage = { WaitForChild = function() return folder end, FindFirstChild = function(_, k) return k == "Maps" and mapsHere or nil end },
	ServerStorage = { FindFirstChild = function(_, k) return k == "Packs" and packs or nil end },
}
local env = setmetatable({
	game = { GetService = function(_, s) return services[s] end }, script = { Parent = folder },
	require = function(h) return assert(modules[h.mod], h.mod) end,
	typeof = function(v) return type(v) == "table" and (v.colour and "Color3" or v.ClassName and "Instance") or type(v) end,
}, { __index = _G })
local function load(path)
	local src = string.gsub(read(path), "([%w_%.]+) ([%+%-])= ", "%1 = %1 %2 ")
	local f = assert(loadstring(src, "=" .. path))
	setfenv(f, env)
	return f()
end
modules.PackTree = dofile(root .. "/src/ReplicatedStorage/GlacierModules/PackTree.luau")
-- (HubRole's own two, without the rest of it.)
modules.HubRole = {
	PackInfo = function(r) return modules.PackTree.Info(r, function(at) local m = at:FindFirstChild("PackInfo") return m and m.info or {} end) end,
	Packs = function() return modules.PackTree.Roots(packs) end,
}
modules.Version = dofile(root .. "/src/ReplicatedStorage/GlacierModules/Version.luau")
modules.HubLogic = load("src/ReplicatedStorage/GlacierModules/HubLogic.luau")
local Catalog = load("src/ServerScriptService/Glacier1/HubCatalog.luau")

local function names(list) local out = {} for _, m in ipairs(list) do table.insert(out, m.name) end return table.concat(out, " ") end

-- NONE: nothing is made up.
check(next(Catalog.Read()) == nil, "no packs, no games")
check(not Catalog.Has("mp") and not Catalog.Has(nil) and not Catalog.Has(5), "not one of the engine's own")

-- THREE PACKS, a game each; guns; and a pack of maps.
local BLUE = { colour = true }
packs.kids = {
	pack("Race", { Version = "2", Desc = "Karts.", Hub = { Game = "race", Title = "Race", Desc = "Round and round.", Order = 5, Accent = BLUE, Find = "now", Career = false, Tips = { "Brake.", 5, "" },
		Modes = { { Mode = "Race", Name = "Race", Max = 6, Needs = { "race_start" }, Rules = { { Key = "laps", Choices = { 1, 3 }, Names = { [1] = "One" } } } } } } },
		{ inst("Folder", "Gamemodes"), inst("Folder", "Maps", { map("RC_Hill", { "race_start" }), map("RC_Secret", { "race_start" }, { OnlyFor = "me" }) }) }),
	pack("Zed", { Hub = { Game = "zm", Title = "ZED", Look = "zombies", Find = "map", Class = "zombies", Cards = true, Modes = { { Mode = "Zed", Needs = { "zed" } } } } },
		{ inst("Folder", "Systems"), inst("Folder", "Maps", { map("Zombies_Farm", { "zed" }, { DisplayName = "The Farm", MapImage = 55 }) }) }),
	pack("Fight", { Hub = { Game = "mp", Title = "FIGHT", Class = "mp", Versus = true, Packs = "any", Modes = { { Mode = "Duel", Max = 2, Needs = { { "a", "b" } } }, { Mode = "Odd", Needs = { "nowhere" } }, { Name = "no module" } } } },
		{ inst("Folder", "Maps", { map("MP_Pit", { "b" }) }) }),
	pack("Guns", { Desc = "Guns." }, { inst("Folder", "Weapons") }),
	pack("More", {}, { inst("Folder", "Maps", { map("Extra_Zed", { "zed" }) }) }),
	inst("ModuleScript", "NotAPack"),
}
mapsHere.kids = { map("Place_Zed", { "zed" }), map("Off_Zed", { "zed" }, { HubOfficial = false }) }
local c = Catalog.Read()
local count = 0 for _ in pairs(c) do count = count + 1 end
check(count == 3 and c.race and c.zm and c.mp, "a game for each pack that has one: " .. count)
check(Catalog.Has("race") and not Catalog.Has("Guns"), "and it is known by name")
check(c.race.title == "Race" and c.race.desc == "Round and round." and c.race.order == 5 and c.race.accent == BLUE and c.race.find == "now" and c.race.career == false and c.race.class == nil and c.race.look == "glacier", "as its pack says")
check(#c.race.tips == 1 and c.race.tips[1] == "Brake.", "its tips, the ones that are words")
check(c.zm.look == "zombies" and c.zm.find == "map" and c.zm.class == "zombies" and c.zm.cards and not c.zm.versus and c.zm.career, "another's look, and what is left out as usual")
check(c.mp.versus and c.mp.any and c.mp.find == "mode" and #c.mp.modes == 2, "modes with a module, no others")
check(names(c.race.maps) == "RC_Hill RC_Secret" and names(c.mp.maps) == "MP_Pit", "each the maps its modes suit")
check(c.mp.maps[1].label == "Pit" and c.mp.maps[1].fits.Duel and not c.mp.maps[1].fits.Odd, "for the modes they suit")
check(names(Catalog.OfficialMaps(c, "zm")) == "Place_Zed Zombies_Farm", "official: its own and the place's: " .. names(Catalog.OfficialMaps(c, "zm")))
check(names(c.zm.maps) == "Extra_Zed Off_Zed Place_Zed Zombies_Farm", "custom games: any: " .. names(c.zm.maps))
check(#Catalog.OfficialMaps(c, "nope") == 0, "a game there is not has none")
check(names(c.zm.packs) == "Guns More", "add-ons only: " .. names(c.zm.packs))
check(names(c.mp.packs) == "Guns More Race Zed", "any pack but itself: " .. names(c.mp.packs))
check(c.race.modes[1].pack == "Race" and c.race.modes[1].max == 6 and c.race.modes[1].rules[1].default == "laps!" and c.race.modes[1].rules[1].names[1] == "One" and c.race.modes[1].rules[1].names[2] == "", "a mode, its pack and its rules")
check(names(Catalog.For("you").race.maps) == "RC_Hill" and names(Catalog.For("me").race.maps) == "RC_Hill RC_Secret", "a map for some is seen by them")
check(Catalog.For("me").race.maps[1].only == nil, "and who they are is not sent")

-- TWO PACKS IN ONE GAME: modes of both, and whichever has a title names it.
table.insert(packs.kids, 1, pack("Aaa", { Hub = { Game = "mp", Modes = { { Mode = "Infection", Needs = { "b" } } } } }))
c = Catalog.Read()
check(c.mp.title == "FIGHT" and names(c.mp.modes) == "Infection Duel Odd", "the modes of both, by the title there is: " .. c.mp.title .. " " .. names(c.mp.modes))
check(c.mp.versus == true, "and what the one with the title says of it")

-- ONE THAT NEEDS ANOTHER GLACIER: there, saying so, and nothing of it to play.
packs.kids = { pack("Late", { Glacier = "99.0", Hub = { Game = "late", Title = "LATE", Modes = { { Mode = "Late", Needs = { "a" } } } } }, { inst("Folder", "Maps", { map("L", { "a" }) }) }), pack("Fine", { Glacier = modules.Version.NUMBER, AddOn = true }) }
c = Catalog.Read()
check(c.late and #c.late.modes == 0 and #c.late.maps == 0 and string.find(c.late.blocked or "", "Late: it needs Glacier 99.0", 1, true) and names(c.late.packs) == "Fine", "one for a newer Glacier is on the menu, with why it cannot be played: " .. tostring(c.late and c.late.blocked))

-- A PACK OF GAMES: each of them on the menu as if it stood alone; the maps at its top are
-- for the official matches of both; it is no pack to turn on itself.
mapsHere.kids = {}
packs.kids = {
	pack("Both", { Version = "3", Glacier = modules.Version.NUMBER, Author = "me" }, {
		inst("Folder", "Maps", { map("Shared", { "b", "zed" }) }), inst("Folder", "Weapons"),
		inst("Folder", "Games", {
			pack("Fight", { Hub = { Game = "mp", Title = "FIGHT", Packs = "any", Modes = { { Mode = "Duel", Needs = { "b" } } } } }, { inst("Folder", "Maps", { map("MP_Pit", { "b" }) }) }),
			pack("Zed", { Author = "you", Hub = { Game = "zm", Title = "ZED", Modes = { { Mode = "Zed", Needs = { "zed" } } } } }, { inst("Folder", "Maps", { map("Zombies_Farm", { "zed", "b" }) }) }),
		}),
	}),
	pack("Guns", {}, { inst("Folder", "Weapons") }),
}
c = Catalog.Read()
check(c.mp and c.zm and c.mp.title == "FIGHT" and c.zm.title == "ZED" and c.mp.modes[1].pack == "Fight" and c.zm.modes[1].pack == "Zed", "two games of one pack, each its own line and its own pack to install")
check(names(Catalog.OfficialMaps(c, "mp")) == "MP_Pit Shared" and names(Catalog.OfficialMaps(c, "zm")) == "Zombies_Farm Shared", "official: a game's own maps and those they share: " .. names(Catalog.OfficialMaps(c, "mp")) .. " / " .. names(Catalog.OfficialMaps(c, "zm")))
check(names(c.mp.maps) == "Zombies_Farm MP_Pit Shared", "custom: any that suits: " .. names(c.mp.maps))
check(names(c.mp.packs) == "Guns Zed" and names(c.zm.packs) == "Guns", "the pack they are in is not one to turn on: " .. names(c.mp.packs) .. " / " .. names(c.zm.packs))
check(c.mp.packs[2].version == "3" and c.mp.packs[2].author == "you", "its version is that of the whole unless it has its own")
packs.kids[1]:FindFirstChild("PackInfo").info.Glacier = "99.0"
c = Catalog.Read()
check(c.mp.blocked and c.zm.blocked and #c.mp.modes == 0, "one Glacier too old for the whole is too old for each of them")

-- Names that will not do.
packs.kids = { pack("X", { Hub = { Game = "a b" } }), pack("Y", { Hub = { Game = "" } }), pack("Z", { Hub = { Game = 5 } }), pack("W", { Hub = "mp" }), pack("V", { Hub = { Game = string.rep("a", 25) } }), pack("U", { Hub = { Game = "my_game" } }) }
c = Catalog.Read()
count = 0 for _ in pairs(c) do count = count + 1 end
check(count == 1 and c.my_game.title == "MY GAME" and #c.my_game.modes == 0, "only a plain name does; without a title, that")

-- ONE FROM ROBLOX (PackList): already installed, not among the place's own.
packs.kids = {}
table.insert(installed, { name = "Kart", maps = { "Kart_Loop" }, gamemodes = { "Kart" }, systems = {}, info = { Hub = { Game = "kart", Title = "KART", Modes = { { Mode = "Kart", Needs = { "kart" } } } } } })
table.insert(installed, { name = "Skins", maps = {}, systems = {}, info = {} })
mapsHere.kids = { map("Kart_Loop", { "kart" }) }
c = Catalog.Read()
check(c.kart and names(c.kart.maps) == "Kart_Loop" and c.kart.maps[1].official and names(c.kart.packs) == "Skins", "a pack from Roblox has its game on the menu too")

-- THE REPO'S OWN PACKS say something the catalog takes.
packs.kids, installed[1], installed[2] = {}, nil, nil
local own = {}
for _, name in ipairs({ "Multiplayer", "Zombies", "Tycoon" }) do
	local at = dofile((arg[1] or ".") .. "/tools/pack_there.lua")(name)
	if at then table.insert(packs.kids, pack(name, dofile(root .. "/" .. at .. "/PackInfo.luau"))) own[name] = true end
end
c = Catalog.Read()
if own.Multiplayer then check(c.mp and c.mp.title == "MULTIPLAYER" and #c.mp.modes == 5 and c.mp.versus and c.mp.any and c.mp.class == "mp", "Multiplayer's") end
if own.Zombies then check(c.zm and c.zm.title == "ZOMBIES" and c.zm.find == "map" and c.zm.cards and c.zm.look == "zombies", "Zombies'") end
if own.Tycoon then check(c.tycoon and c.tycoon.title == "ICEWORKS" and c.tycoon.find == "now" and c.tycoon.class == nil and #c.tycoon.modes == 1, "the Tycoon's") end
for id, g in pairs(c) do
	for _, t in ipairs(g.tips) do check(#t <= 92, id .. ": a tip too long for its line: " .. t) end
	for _, k in ipairs({ "findDesc", "customDesc", "classDesc", "packsDesc", "desc" }) do check(g[k] == nil or #g[k] <= 160, id .. "'s " .. k .. " is too long") end
end

print(("hub catalog: %d checks, %d bad"):format(n, bad))
os.exit(bad == 0 and 0 or 1)
