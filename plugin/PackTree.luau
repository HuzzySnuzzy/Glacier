-- ModuleScript: PackTree
-- Parent: GlacierModules
--
-- THE PACKS IN ServerStorage.Packs, found. Most hold one thing: a game, some guns,
-- maps. A pack can also hold SEVERAL GAMES, each laid out as a pack of its own:
--
--   Packs/
--     Guns/                     a pack
--     MyGame/                   a pack of games
--       PackInfo                { Name, Author, Version, Glacier = "1.11.0" }
--       Weapons/, Sounds ...    what its games share, if anything (any part of a pack)
--       Games/
--         Survival/             a game: PackInfo, Gamemodes, Systems, Maps, ...
--         Versus/               another
--
-- It is one thing to keep, sync, publish and update. To everything else each game is a
-- pack by its own name: what is saved under it, its guns' ids, its balance, its line on
-- the main menu and `pack_load Survival` are what they would be if it stood alone. What
-- the games share goes in with the first of them. Glacier, Version and Author are the
-- outer pack's where a game does not say its own.
--
-- Used by the server (PackServer, HubRole, HubCatalog, ShopServer), and by Glacier Dev
-- Tools, which has a copy of this file (plugin/PackTree.luau: the two are kept the same,
-- tools/test_packtree.lua).

local PackTree = {}

PackTree.GAMES = "Games"

-- What a pack may have at its top (docs/PACKS.md).
PackTree.HOLDS = {
	Weapons = true, Items = true, Maps = true, Vehicles = true, Systems = true, Assets = true, NPCs = true,
	PackInfo = true, MapTags = true, Sounds = true, Ammo = true, ArmorSets = true, Materials = true,
	Gamemodes = true, Commands = true, DevTools = true, Attachments = true, Camos = true, Behaviors = true,
	Shop = true, Games = true,
}

-- Of those, what is never installed: about the pack, or for Dev Tools.
local NOT_CONTENT = { PackInfo = true, MapTags = true, DevTools = true, Games = true }

local function holds(inst)
	return inst:IsA("Folder") or inst:IsA("Model")
end

local function packsIn(folder)
	local out = {}
	for _, child in ipairs(folder and folder:GetChildren() or {}) do
		if holds(child) then table.insert(out, child) end
	end
	table.sort(out, function(a, b) return a.Name < b.Name end)
	return out
end

-- The games in a pack, by name; none for a pack that is one thing itself.
function PackTree.Games(root)
	local games = root:FindFirstChild(PackTree.GAMES)
	return packsIn(games and holds(games) and games or nil)
end

-- The pack that `root` is a game of, or nil.
function PackTree.Within(root)
	local games = root.Parent
	if not games or games.Name ~= PackTree.GAMES or not holds(games) then return nil end
	local outer = games.Parent
	return outer and holds(outer) and outer or nil
end

-- Every pack under `folder` (ServerStorage.Packs), a pack of games followed by its
-- games: what stands in the folder by name, and so within it.
function PackTree.Roots(folder)
	local out = {}
	for _, root in ipairs(packsIn(folder)) do
		table.insert(out, root)
		for _, game_ in ipairs(PackTree.Games(root)) do table.insert(out, game_) end
	end
	return out
end

-- The pack by this (folder's) name, or nil. One that stands by itself before a game.
function PackTree.Find(folder, name)
	local direct = folder and folder:FindFirstChild(name)
	if direct and holds(direct) then return direct end
	for _, root in ipairs(PackTree.Roots(folder)) do
		if root.Name == name then return root end
	end
	return nil
end

-- Whether `inst` is a pack under `folder`, or a game in one.
function PackTree.IsRoot(folder, inst)
	if not (folder and inst) then return false end
	if inst.Parent == folder then return true end
	local outer = PackTree.Within(inst)
	return outer ~= nil and outer.Parent == folder
end

-- The pack that `inst` is in (the game, in a pack of games), or nil.
function PackTree.Of(folder, inst)
	local node = inst
	while folder and node and node.Parent do
		if PackTree.IsRoot(folder, node) then return node end
		node = node.Parent
	end
	return nil
end

-- Whether a pack of games has anything that its games share.
function PackTree.Shares(root)
	for _, child in ipairs(root:GetChildren()) do
		if not NOT_CONTENT[child.Name] and PackTree.HOLDS[child.Name] then return true end
	end
	return false
end

-- A pack's PackInfo, as `read(root)` gets it (a table; {} for none), with what a game
-- leaves to the pack it is in.
function PackTree.Info(root, read)
	local info = read(root)
	local outer = PackTree.Within(root)
	if not outer then return info end
	local whole = read(outer)
	local out = {}
	for k, v in pairs(info) do out[k] = v end
	for _, k in ipairs({ "Glacier", "Version", "Author" }) do
		if out[k] == nil then out[k] = whole[k] end
	end
	return out
end

return PackTree
