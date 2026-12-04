-- Script: PackServer
-- Parent: Glacier1
--
-- CONTENT COMES IN PACKS. Weapons, items, maps and shared models are not part
-- of the engine: they are installed into it when the server starts, from
--
--   1. ServerStorage.Packs     packs in the repo (src/ServerStorage/Packs/),
--                              in name order -- the engine's own starter
--                              content is one of these, "Base"
--   2. PackList                packs on Roblox, by asset ID, in list order
--
-- and from the console with `pack_load <id>`. Every pack goes through the
-- same install, so a pack that works from the repo works from an asset ID.
--
-- A PACK is a Model or Folder (docs/PACKS.md has the details):
--
--   Weapons/    ModuleScripts -> ReplicatedStorage.Weapons
--     ak47        the definition, a module as in Packs/Base/Weapons
--     ak47        (Model, beside the module or inside it) its world
--                 model -> ReplicatedStorage.ak47, where ItemRegistry.Model
--                 looks
--   Items/      the same, -> ReplicatedStorage.Items
--   Maps/       maps -> ReplicatedStorage.Maps
--   Assets/     anything else Glacier looks for at the ReplicatedStorage
--               root by name: R6Rig, Body, viewmodel
--   PackInfo    (ModuleScript, optional) { Name, Author, Version }
--
-- A LATER PACK WINS. Something already installed under the same name is
-- replaced, with a warning, so an override pack goes after what it overrides.
--
-- Registry.Packs.Ready turns true when every listed pack has been tried;
-- GamemodeServer and the start-map load wait for it (briefly), so a loadout
-- or a start map that comes from a pack is there when it is first wanted.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")
local InsertService = game:GetService("InsertService")

local Config = require(ReplicatedStorage:WaitForChild("Config"))
local Registry = require(script.Parent:WaitForChild("Registry"))
local PackList = require(script.Parent:WaitForChild("PackList"))

local FCVAR = Config.FCVAR

local ITEM_FOLDERS = { Weapons = true, Items = true }
local KNOWN = { Weapons = true, Items = true, Maps = true, Assets = true, PackInfo = true }

local installed = {}   -- in install order
local fromPack = setmetatable({}, { __mode = "k" })   -- [Instance] = name of the pack that placed it

local function ensureFolder(parent, name)
	local folder = parent:FindFirstChild(name)
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = name
		folder.Parent = parent
	end
	return folder
end

-- Made before anything is installed, so ItemRegistry and MapServer find the
-- folders they watch even when no pack fills them.
ensureFolder(ReplicatedStorage, "Weapons")
ensureFolder(ReplicatedStorage, "Items")
ensureFolder(ReplicatedStorage, "Maps")

-- CONTENT, NOT CODE THAT RUNS ON ARRIVAL. A Script or LocalScript inside a
-- pack would start running wherever it landed -- RunContext lets a Script run
-- anywhere -- so they are removed before anything is placed. ModuleScripts
-- stay: a weapon is one, and it runs only when the engine requires it.
local function stripScripts(root, pack)
	for _, inst in ipairs(root:GetDescendants()) do
		if inst:IsA("Script") then   -- LocalScript is a Script too
			table.insert(pack.notes, ("removed %s %s -- packs carry no scripts that run on their own")
				:format(inst.ClassName, inst.Name))
			inst:Destroy()
		end
	end
end

-- The ReplicatedStorage root is shared with the engine: Config, Glacier,
-- the remotes. A pack may replace content there -- a model, a part, or
-- anything an earlier pack put there -- but never the engine itself, or a
-- weapon class named "Config" would take the server down with it.
local function replaceable(existing, parent)
	if parent ~= ReplicatedStorage then return true end
	return fromPack[existing] or existing:IsA("Model") or existing:IsA("BasePart")
end

local function place(inst, parent, pack, what)
	local existing = parent:FindFirstChild(inst.Name)
	if existing and existing ~= inst then
		if not replaceable(existing, parent) then
			table.insert(pack.notes, ("skipped the %s %s -- ReplicatedStorage.%s is part of the engine (%s); rename it")
				:format(what, inst.Name, inst.Name, existing.ClassName))
			inst:Destroy()
			return false
		end
		-- Overriding is what load order is for, so it is reported once per
		-- pack (below), not warned about once per thing.
		local from = fromPack[existing] or "the place"
		pack.replaced[from] = pack.replaced[from] or {}
		table.insert(pack.replaced[from], inst.Name)
		existing:Destroy()
	end
	fromPack[inst] = ("%s [%s]"):format(pack.name, pack.source)
	inst.Parent = parent
	return true
end

-- A source folder of modules into its ReplicatedStorage folder, keeping any
-- subfolders (ItemRegistry reads nested folders). Each module's world model
-- goes to the ReplicatedStorage root under the class name. The model may sit
-- INSIDE its module or NEXT TO it with the same name -- the second is how
-- Studio's Explorer and a Rojo folder (ak47.luau + ak47.rbxm) both lay it out.
local function installItems(source, dest, pack)
	local children = source:GetChildren()

	local modules, besides = {}, {}
	for _, child in ipairs(children) do
		if child:IsA("ModuleScript") then
			modules[child.Name] = true
		end
	end
	for _, child in ipairs(children) do
		if child:IsA("Model") and modules[child.Name] and not besides[child.Name] then
			besides[child.Name] = child
		end
	end

	for _, child in ipairs(children) do
		if child:IsA("ModuleScript") then
			local model = child:FindFirstChildWhichIsA("Model") or besides[child.Name]
			if model then
				model.Name = child.Name
				place(model, ReplicatedStorage, pack, "model")
			elseif not ReplicatedStorage:FindFirstChild(child.Name) then
				table.insert(pack.missingModels, child.Name)
			end
			if place(child, dest, pack, "module") then
				table.insert(pack.classes, child.Name)
			end
		elseif child:IsA("Folder") then
			installItems(child, ensureFolder(dest, child.Name), pack)
		elseif child:IsA("Model") and besides[child.Name] == child then
			-- installed with its module, above
		elseif child:IsA("Model") and not modules[child.Name] then
			table.insert(pack.notes, ("ignored the Model %s in %s -- there is no module named %s for it")
				:format(child.Name, source.Name, child.Name))
		else
			table.insert(pack.notes, ("ignored %s %s in %s -- only modules, their models and folders go there")
				:format(child.ClassName, child.Name, source.Name))
		end
	end
end

local function install(root, source)
	local meta = {}
	local info = root:FindFirstChild("PackInfo")
	if info and info:IsA("ModuleScript") then
		local ok, value = pcall(require, info)
		if ok and type(value) == "table" then meta = value end
	end

	local pack = {
		name = tostring(meta.Name or root.Name),
		author = meta.Author,
		version = meta.Version,
		source = source,
		classes = {}, maps = {}, assets = {},
		missingModels = {}, notes = {},
		replaced = {},   -- [earlier pack's name] = { names }
	}

	stripScripts(root, pack)

	for _, child in ipairs(root:GetChildren()) do
		if ITEM_FOLDERS[child.Name] then
			installItems(child, ensureFolder(ReplicatedStorage, child.Name), pack)
		elseif child.Name == "Maps" then
			local maps = ensureFolder(ReplicatedStorage, "Maps")
			for _, map in ipairs(child:GetChildren()) do
				if map:IsA("Model") or map:IsA("Folder") then
					place(map, maps, pack, "map")
					table.insert(pack.maps, map.Name)
				else
					table.insert(pack.notes, ("ignored %s %s in Maps -- a map is a Model or Folder")
						:format(map.ClassName, map.Name))
				end
			end
		elseif child.Name == "Assets" then
			for _, asset in ipairs(child:GetChildren()) do
				if place(asset, ReplicatedStorage, pack, "asset") then
					table.insert(pack.assets, asset.Name)
				end
			end
		elseif not KNOWN[child.Name] then
			table.insert(pack.notes, ("ignored %s -- a pack holds Weapons, Items, Maps, Assets and PackInfo")
				:format(child.Name))
		end
	end

	table.insert(installed, pack)
	print(("[Packs] %s (%s): %d weapons/items, %d maps, %d assets")
		:format(pack.name, source, #pack.classes, #pack.maps, #pack.assets))
	for from, names in pairs(pack.replaced) do
		print(("[Packs] %s [%s] overrides %d from %s: %s")
			:format(pack.name, source, #names, from, table.concat(names, ", ")))
	end
	for _, note in ipairs(pack.notes) do
		warn(("[Packs] %s: %s"):format(pack.name, note))
	end
	return pack
end

-- LoadAsset wraps what was published in a Model of its own: the pack is that
-- wrapper's only child -- or the wrapper itself, when what was published was
-- the pack's contents rather than the pack.
local function loadAsset(id)
	id = tonumber(id)
	if not id then return nil, "an asset ID is a number" end

	local ok, wrapper = pcall(InsertService.LoadAsset, InsertService, id)
	if not ok then
		return nil, ("could not load asset %d: %s -- the game's owner has to own it"):format(id, tostring(wrapper))
	end

	local root = wrapper
	local children = wrapper:GetChildren()
	if #children == 1 and not KNOWN[children[1].Name] then root = children[1] end

	local pack = install(root, "asset " .. id)
	wrapper:Destroy()
	return pack
end

Registry.Packs = {
	Ready = false,
	Installed = installed,
	Load = loadAsset,
}

--=====================================================================
-- BOOT
--=====================================================================

-- The repo's packs: no yields, so they are in before anything has had a
-- chance to ask for a weapon.
local localPacks = ServerStorage:FindFirstChild("Packs")
if localPacks then
	local packs = localPacks:GetChildren()
	table.sort(packs, function(a, b) return a.Name < b.Name end)
	for _, root in ipairs(packs) do
		if root:IsA("Folder") or root:IsA("Model") then
			install(root, "local")
		end
	end
end

-- Then Roblox's, in order. These yield on the network.
task.spawn(function()
	for _, entry in ipairs(PackList) do
		local id = type(entry) == "table" and entry.id or entry
		local pack, err = loadAsset(id)
		if not pack then warn("[Packs] " .. tostring(err)) end
	end
	Registry.Packs.Ready = true
	print(("[Packs] ready: %d installed"):format(#installed))
end)

--=====================================================================
-- CONSOLE
--=====================================================================

local function reply(ctx, text, isError)
	if ctx and type(ctx.reply) == "function" then
		ctx.reply(text, isError)
	elseif isError then
		warn(text)
	else
		print(text)
	end
end

Config.Command("pack_list", {
	args = {},
	flag = FCVAR.REPLICATED,
	help = "list installed content packs and what each brought",
	run = function(ctx)
		local lines = { ("%d packs%s"):format(#installed, Registry.Packs.Ready and "" or " (still loading)") }
		for _, pack in ipairs(installed) do
			table.insert(lines, ("  %s  [%s]%s"):format(pack.name, pack.source,
				pack.version and ("  v" .. tostring(pack.version)) or ""))
			if #pack.classes > 0 then
				table.insert(lines, "    " .. table.concat(pack.classes, ", "))
			end
			if #pack.maps > 0 then
				table.insert(lines, "    maps: " .. table.concat(pack.maps, ", "))
			end
			if #pack.missingModels > 0 then
				table.insert(lines, "    no world model: " .. table.concat(pack.missingModels, ", "))
			end
		end
		reply(ctx, table.concat(lines, "\n"))
		return true
	end,
})

-- Server-side, so only an elevated admin reaches it (Glacier1 gates every
-- forwarded console line). Not CHEAT: installing content is not a cheat, and
-- what can be installed is already limited to what the game's owner owns.
Config.Command("pack_load", {
	args = { "string" },
	flag = FCVAR.REPLICATED,
	help = "install a content pack from Roblox by asset ID, now",
	run = function(ctx, id)
		local pack, err = loadAsset(id)
		if not pack then return false, err end
		reply(ctx, ("[Packs] installed %s: %d weapons/items, %d maps, %d assets")
			:format(pack.name, #pack.classes, #pack.maps, #pack.assets))
		return true
	end,
})
