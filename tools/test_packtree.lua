-- tools/test_packtree.lua: the packs of a place and the games inside them
-- (GlacierModules/PackTree, the real one), and that Dev Tools' copy of it is the same.
-- Run by tools/check_place.py; prints FAIL: lines.
--
--   lua5.1 tools/test_packtree.lua <repo root>

local root = arg[1] or "."
local bad, n = 0, 0
local function check(ok, what) n = n + 1 if not ok then bad = bad + 1 print("FAIL: " .. what) end end
local function read(p) local f = assert(io.open(root .. "/" .. p, "rb")) local s = f:read("*a") f:close() return s end

local PATH = "src/ReplicatedStorage/GlacierModules/PackTree.luau"
local T = dofile(root .. "/" .. PATH)
check(read(PATH) == read("plugin/PackTree.luau"), "plugin/PackTree.luau is not the same as GlacierModules/PackTree: copy it over")

local function inst(class, name, kids, info)
	local i = { ClassName = class, Name = name, kids = kids or {}, info = info }
	function i:IsA(c) return c == class end
	function i:GetChildren() return self.kids end
	function i:FindFirstChild(want) for _, k in ipairs(self.kids) do if k.Name == want then return k end end end
	for _, k in ipairs(i.kids) do k.Parent = i end
	return i
end
local function folder(name, kids) return inst("Folder", name, kids) end
local function pack(name, info, kids)
	kids = kids or {}
	table.insert(kids, inst("ModuleScript", "PackInfo", nil, info))
	return folder(name, kids)
end
local function infoOf(r) local m = r:FindFirstChild("PackInfo") return m and m.info or {} end
local function names(list) local out = {} for _, r in ipairs(list) do table.insert(out, r.Name) end return table.concat(out, " ") end

local gun = inst("ModuleScript", "ak")
local nade = inst("ModuleScript", "nade")
local z = pack("Zed", { Name = "Zed", Version = "9", Enabled = false }, { folder("Systems", { gun }) })
local f = pack("Fight", { Name = "Fight" })
local both = pack("Both", { Name = "Both", Version = "2", Author = "me", Glacier = "1.11.0", Enabled = true }, { folder("Games", { z, f, inst("ModuleScript", "Note") }), folder("Weapons", { nade }) })
local guns = pack("Guns", { Name = "Guns", Glacier = "1.2.0" })
local plain = pack("Alone", {}, { folder("Games", { pack("Solo", {}) }), inst("ModuleScript", "DevTools"), inst("ModuleScript", "MapTags") })
local packs = folder("Packs", { guns, both, plain, inst("ModuleScript", "NotAPack") })

check(names(T.Roots(packs)) == "Alone Solo Both Fight Zed Guns", "each pack, and its games after it: " .. names(T.Roots(packs)))
check(names(T.Roots(nil)) == "", "no packs folder: none")
check(names(T.Games(both)) == "Fight Zed" and names(T.Games(guns)) == "", "the games of one")
check(T.Within(z) == both and T.Within(both) == nil and T.Within(guns) == nil, "which pack a game is in")
check(T.Of(packs, gun) == z and T.Of(packs, nade) == both and T.Of(packs, z) == z and T.Of(packs, packs) == nil and T.Of(nil, gun) == nil, "the innermost pack a thing is in")
check(T.IsRoot(packs, z) and T.IsRoot(packs, both) and not T.IsRoot(packs, gun) and not T.IsRoot(packs, z.Parent) and not T.IsRoot(packs, nil), "what is a pack")
check(T.Find(packs, "Zed") == z and T.Find(packs, "Both") == both and T.Find(packs, "Nope") == nil and T.Find(packs, "NotAPack") == nil, "by name, wherever it is")
check(T.Shares(both) and not T.Shares(plain), "whether there is anything they share")
local info = T.Info(z, infoOf)
check(info.Version == "9" and info.Author == "me" and info.Glacier == "1.11.0" and info.Enabled == false, "a game's PackInfo, with what it leaves to the whole")
check(T.Info(f, infoOf).Enabled == nil and infoOf(f).Version == nil and T.Info(f, infoOf).Version == "2", "only those, and the PackInfo itself is not written in")
check(T.Info(guns, infoOf) == infoOf(guns), "a pack by itself: its own")
for _, what in ipairs({ "Weapons", "Maps", "Gamemodes", "Shop", "Camos", "PackInfo", "Games" }) do check(T.HOLDS[what], "a pack may hold " .. what) end

-- PACKSERVER, as written: a game goes in after what its pack shares, by both ways in.
local server = read("src/ServerScriptService/Glacier1/PackServer.server.luau")
local _, ways = string.gsub(server, "pcall%(bringIn, ", "")
check(ways == 3, "at Play, for a match and by pack_load, a game's shared part comes first: " .. ways)

if bad == 0 then print(("test_packtree: %d checks, all right"):format(n)) else print(("test_packtree: %d of %d WRONG"):format(bad, n)) os.exit(1) end
