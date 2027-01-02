-- ModuleScript: Packs
--
-- Making and filling content packs in ServerStorage.Packs -- where the
-- engine installs packs from at boot, so whatever is made here is in the
-- game the next time Play is pressed. Everything is one Ctrl+Z.
--
-- Made in Studio, a pack lives in the place. To ship it: Export saves it to
-- a file (Studio's Save to Roblox publishes it, for PackList), and a repo
-- pack wants its modules as .luau files and its models as .rbxm beside them
-- (docs/PACKS.md, Packs in the repo).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local InsertService = game:GetService("InsertService")
local Selection = game:GetService("Selection")
local CollectionService = game:GetService("CollectionService")

local History = require(script.Parent.History)
local Templates = require(script.Parent.Templates)
local Registry = require(script.Parent.Registry)
local PackTree = require(script.Parent.PackTree)
local Maps = require(script.Parent.Maps)

local Packs = {}

Packs.FOLDERS = { "Weapons", "Items", "Maps", "Systems", "Vehicles", "Assets", "NPCs" }

-- What a pack's own children are called (PackServer's KNOWN): a thing loaded
-- with one of these names is a pack's contents, not a pack.
local PACK_CHILD = PackTree.HOLDS

local plugin

function Packs.Init(p)
	plugin = p
end

function Packs.Folder()
	return ServerStorage:FindFirstChild("Packs")
end

local function ensurePacksFolder()
	local folder = Packs.Folder()
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = "Packs"
		folder.Parent = ServerStorage
	end
	return folder
end

local function ensure(parent, name)
	local child = parent:FindFirstChild(name)
	if not child then
		child = Instance.new("Folder")
		child.Name = name
		child.Parent = parent
	end
	return child
end

-- Every pack, a pack of games followed by its games: each of those is used here as the
-- pack it is to the engine (GlacierModules.PackTree).
Packs.List = Registry.Packs

-- The games in a pack (none: it is one thing itself), and the pack a game is in.
Packs.Games = PackTree.Games
Packs.Within = PackTree.Within

function Packs.Find(name)
	return PackTree.Find(Packs.Folder(), name)
end

-- The place's own Glacier: GlacierModules/Version, read from a copy; nil in a place
-- without it (none, or one from before it had a number there).
function Packs.Glacier()
	local modules = game:GetService("ReplicatedStorage"):FindFirstChild("GlacierModules")
	local module = modules and modules:FindFirstChild("Version")
	if not (module and module:IsA("ModuleScript")) then return nil end
	local copy = module:Clone()
	local ok, value = pcall(require, copy)
	copy:Destroy()
	return ok and type(value) == "table" and type(value.Suits) == "function" and value or nil
end

-- PackInfo, read from a copy (require caches). Never errors: a broken
-- PackInfo reads as the folder's name.
-- A game's has the Glacier, version and author of the pack it is in, unless it says.
function Packs.Info(pack)
	local info = { name = pack.Name }
	local outer = PackTree.Within(pack)
	if outer then
		local whole = Packs.Info(outer)
		info.author, info.version, info.glacier, info.short = whole.author, whole.version, whole.glacier, whole.short
	end
	local module = pack:FindFirstChild("PackInfo")
	if module and module:IsA("ModuleScript") then
		local copy = module:Clone()
		local ok, value = pcall(require, copy)
		copy:Destroy()
		if ok and type(value) == "table" then
			info.name = tostring(value.Name or pack.Name)
			if value.Author ~= nil then info.author = value.Author end
			if value.Version ~= nil then info.version = value.Version end
			info.enabled = value.Enabled
			if value.Glacier ~= nil then info.glacier, info.short = value.Glacier, nil end
			-- (Why it would not be installed: it needs another Glacier.)
			local glacier = value.Glacier ~= nil and Packs.Glacier()
			if glacier then
				local suits, why = glacier.Suits(value.Glacier)
				if not suits then info.short = why end
			end
		else
			info.broken = true
		end
	end
	return info
end

--=====================================================================
-- WHAT IS IN ONE
--=====================================================================

-- Modules under a Weapons or Items folder (nested folders included), each
-- with its world model: a Model inside it, or one beside it of the same name.
function Packs.Modules(folder)
	local out = {}
	local function walk(at)
		local children = at:GetChildren()
		local models = {}
		for _, child in ipairs(children) do
			if child:IsA("Model") then models[child.Name] = child end
		end
		for _, child in ipairs(children) do
			if child:IsA("ModuleScript") then
				table.insert(out, { module = child, model = child:FindFirstChildWhichIsA("Model") or models[child.Name] })
			elseif child:IsA("Folder") then
				walk(child)
			end
		end
	end
	if folder then walk(folder) end
	return out
end

local function count(folder, class)
	local n = 0
	if folder then
		for _, child in ipairs(folder:GetChildren()) do
			if child:IsA(class) then n = n + 1 end
		end
	end
	return n
end

-- Counts, and the modules with no world model yet: { kind, module }.
function Packs.Summary(pack)
	local s = { weapons = 0, items = 0, missing = {} }
	for _, kind in ipairs({ "Weapons", "Items" }) do
		for _, entry in ipairs(Packs.Modules(pack:FindFirstChild(kind))) do
			if kind == "Weapons" then s.weapons = s.weapons + 1 else s.items = s.items + 1 end
			if not entry.model and not ReplicatedStorage:FindFirstChild(entry.module.Name) then
				table.insert(s.missing, { kind = kind, module = entry.module })
			end
		end
	end
	s.maps = count(pack:FindFirstChild("Maps"), "Instance")
	s.systems = count(pack:FindFirstChild("Systems"), "ModuleScript")
	s.vehicles = count(pack:FindFirstChild("Vehicles"), "Model")
	s.assets = count(pack:FindFirstChild("Assets"), "Instance")
	s.npcs = count(pack:FindFirstChild("NPCs"), "Configuration")
	s.materials = 0
	local mats = pack:FindFirstChild("Materials")
	if mats then
		for _, d in ipairs(mats:GetDescendants()) do
			if d:IsA("MaterialVariant") then s.materials = s.materials + 1 end
		end
	end
	return s
end

--=====================================================================
-- MATERIALS IN STUDIO
--=====================================================================
-- A MaterialVariant works only from the MaterialService: one in a pack's
-- Materials folder is installed there when Play starts (PackServer), but
-- to build with it in Studio -- Material Manager, a part's MaterialVariant
-- -- it has to be there now. These copy a pack's over, marked as the
-- pack's (GlacierPackMaterial), and the edits made there back. At Play the
-- pack's own replace its marked copies, so the pack stays the truth.
local MATERIAL_MARK = "GlacierPackMaterial"

local function sameMaterial(a, b)
	return a.Name == b.Name and a.BaseMaterial == b.BaseMaterial
end

function Packs.MaterialsToStudio(pack)
	local folder = pack and pack:FindFirstChild("Materials")
	if not folder then return false, "this pack has no Materials folder" end
	local MaterialService = game:GetService("MaterialService")
	local copied, kept = 0, {}
	local ok, err = History.Record("Materials of " .. pack.Name .. " to Studio", function()
		for _, v in ipairs(folder:GetDescendants()) do
			if v:IsA("MaterialVariant") then
				local blocked = false
				for _, other in ipairs(MaterialService:GetDescendants()) do
					if other:IsA("MaterialVariant") and sameMaterial(other, v) then
						if other:GetAttribute(MATERIAL_MARK) == pack.Name then
							other:Destroy()
						else
							blocked = true
						end
					end
				end
				if blocked then
					table.insert(kept, v.Name)
				else
					local copy = v:Clone()
					copy:SetAttribute(MATERIAL_MARK, pack.Name)
					copy.Parent = MaterialService
					copied = copied + 1
				end
			end
		end
	end)
	if not ok then return false, err end
	local text = ("%d of %s's materials are in the MaterialService: Material Manager lists them, and parts can use them"):format(copied, pack.Name)
	if #kept > 0 then
		text = text .. (" -- left the MaterialService's own %s (same name and base); delete it there to use the pack's")
			:format(table.concat(kept, ", "))
	end
	return true, nil, text
end

-- Edits made in the MaterialService (Material Manager) back into the pack:
-- every variant marked as this pack's, over its copy in Materials. With
-- `selected`, also the selected MaterialVariants (ones made in Material
-- Manager), moved into the pack.
function Packs.SaveMaterials(pack, selected)
	if not pack then return false, "pick a pack first" end
	local MaterialService = game:GetService("MaterialService")
	local saved = 0
	local ok, err = History.Record("Save materials into " .. pack.Name, function()
		local folder = pack:FindFirstChild("Materials")
		if not folder then
			folder = Instance.new("Folder")
			folder.Name = "Materials"
			folder.Parent = pack
		end
		local function take(v)
			for _, old in ipairs(folder:GetDescendants()) do
				if old:IsA("MaterialVariant") and sameMaterial(old, v) then old:Destroy() end
			end
			local copy = v:Clone()
			copy:SetAttribute(MATERIAL_MARK, nil)
			copy.Parent = folder
			v:SetAttribute(MATERIAL_MARK, pack.Name)
			saved = saved + 1
		end
		for _, v in ipairs(MaterialService:GetDescendants()) do
			if v:IsA("MaterialVariant") and v:GetAttribute(MATERIAL_MARK) == pack.Name then take(v) end
		end
		for _, v in ipairs(selected or {}) do
			if v:IsA("MaterialVariant") and v:GetAttribute(MATERIAL_MARK) ~= pack.Name then take(v) end
		end
	end)
	if not ok then return false, err end
	if saved == 0 then
		return false, "nothing to save: no material in the MaterialService is this pack's -- select ones made in Material Manager to move them in"
	end
	return true, nil, ("Saved %d material(s) into %s.Materials"):format(saved, pack.Name)
end

-- Whether a pack uses the Entropy Station-style `survival` block on its
-- items, so a new item should come with one.
local function usesSurvivalBlock(pack)
	for _, entry in ipairs(Packs.Modules(pack:FindFirstChild("Items"))) do
		local ok, source = pcall(function() return entry.module.Source end)
		if ok and string.find(source, "survival%s*=%s*{") then return true end
	end
	return false
end

--=====================================================================
-- NAMES
--=====================================================================

-- A class name: what inventories store and `give` takes. Letters, digits
-- and _, starting with a letter; not an engine name at the ReplicatedStorage
-- root (the install would skip it); not already in this pack.
function Packs.CheckName(name, pack)
	name = string.match(name or "", "^%s*(.-)%s*$")
	if name == "" then return false, "type a name first" end
	if not string.match(name, "^[%a][%w_]*$") then
		return false, "names are letters, digits and _, starting with a letter"
	end
	local existing = ReplicatedStorage:FindFirstChild(name)
	if existing and not (existing:IsA("Model") or existing:IsA("BasePart")) then
		return false, ("%s is an engine name (ReplicatedStorage.%s) -- the install would skip it"):format(name, name)
	end
	if pack then
		for _, d in ipairs(pack:GetDescendants()) do
			if d.Name == name and (d:IsA("ModuleScript") or d.Parent.Name == "Maps") then
				return false, ("%s already has a %s called %s"):format(pack.Name, d.ClassName, name)
			end
		end
	end
	return true, name
end

local function openScript(module)
	if plugin then pcall(function() plugin:OpenScript(module) end) end
end

local function newModule(name, source, parent)
	local module = Instance.new("ModuleScript")
	module.Name = name
	module.Source = source
	module.Parent = parent
	return module
end

-- A box to hold until real art replaces it: one part, which the engine
-- grips at its centre (no GripAttachment) -- the same as the pack's own
-- placeholder models.
local function placeholderModel(name, size, color)
	local model = Instance.new("Model")
	model.Name = name
	local part = Instance.new("Part")
	part.Name = "Handle"
	part.Size = size
	part.Color = color
	part.Anchored = true
	part.CanCollide = false
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Parent = model
	model.PrimaryPart = part
	return model
end

--=====================================================================
-- MAKING THINGS
--=====================================================================

function Packs.Create(name, author)
	name = string.match(name or "", "^%s*(.-)%s*$")
	if name == "" then return false, "give the pack a name" end
	if not string.match(name, "^[%a][%w_]*$") then
		return false, "pack names are letters, digits and _, starting with a letter"
	end
	if Packs.Find(name) then return false, ("there is already a pack called %s"):format(name) end
	local pack
	local ok, err = History.Record("New pack " .. name, function()
		pack = Instance.new("Folder")
		pack.Name = name
		for _, folder in ipairs(Packs.FOLDERS) do ensure(pack, folder) end
		newModule("PackInfo", Templates.PackInfo(name, author, (Packs.Glacier() or {}).NUMBER), pack)
		newModule("MapTags", Templates.MapTags(name), pack)
		pack.Parent = ensurePacksFolder()
	end)
	if ok and pack then
		Selection:Set({ pack })
		Registry.Invalidate()
	end
	return ok, err
end

-- A GAME IN A PACK: a pack of its own in the pack's Games folder, off until it is
-- chosen on the menu or ticked, as one of several has to be.
function Packs.CreateGame(pack, name)
	pack = PackTree.Within(pack) or pack
	name = string.match(name or "", "^%s*(.-)%s*$")
	if not string.match(name, "^[%a][%w_]*$") then
		return false, "a game's name is letters, digits and _, starting with a letter"
	end
	if Packs.Find(name) then return false, ("there is already a pack called %s"):format(name) end
	local made
	local ok, err = History.Record(("New game %s in %s"):format(name, pack.Name), function()
		made = Instance.new("Folder")
		made.Name = name
		newModule("PackInfo", Templates.GameInfo(name, pack.Name), made)
		newModule("MapTags", Templates.MapTags(name), made)
		made.Parent = ensure(pack, PackTree.GAMES)
	end)
	if ok and made then
		Selection:Set({ made })
		Registry.Invalidate()
	end
	return ok, err, made
end

-- kind: "Items" or "Weapons". The module from its template and a
-- placeholder model beside it; the module opens for editing.
function Packs.NewItem(pack, name, kind)
	local valid, nameOrWhy = Packs.CheckName(name, pack)
	if not valid then return false, nameOrWhy end
	name = nameOrWhy
	local module
	local ok, err = History.Record(("New %s %s"):format(kind == "Weapons" and "weapon" or "item", name), function()
		local folder = ensure(pack, kind)
		local source
		if kind == "Weapons" then source = Templates.Weapon(name)
		else source = Templates.Item(name, usesSurvivalBlock(pack)) end
		module = newModule(name, source, folder)
		local size = Vector3.new(1, 1, 1)
		local color = Color3.fromRGB(150, 150, 150)
		if kind == "Weapons" then
			size = Vector3.new(0.4, 0.7, 3)
			color = Color3.fromRGB(70, 72, 78)
		end
		placeholderModel(name, size, color).Parent = folder
	end)
	if ok and module then
		Selection:Set({ module })
		openScript(module)
	end
	return ok, err
end

function Packs.NewSystem(pack, name)
	local valid, nameOrWhy = Packs.CheckName(name, pack)
	if not valid then return false, nameOrWhy end
	name = nameOrWhy
	local module
	local ok, err = History.Record("New system " .. name, function()
		module = newModule(name, Templates.System(name), ensure(pack, "Systems"))
	end)
	if ok and module then
		Selection:Set({ module })
		openScript(module)
	end
	return ok, err
end

-- A map in the pack, opened for editing straight away.
function Packs.NewMap(pack, name)
	local valid, nameOrWhy = Packs.CheckName(name, pack)
	if not valid then return false, nameOrWhy end
	return Maps.New(nameOrWhy, ensure(pack, "Maps"))
end

-- PackInfo or MapTags, opened -- made from its template first if missing.
function Packs.OpenModule(pack, which)
	local module = pack:FindFirstChild(which)
	if not (module and module:IsA("ModuleScript")) then
		local ok, err = History.Record(("Add %s to %s"):format(which, pack.Name), function()
			local source
			if which == "PackInfo" then source = Templates.PackInfo(pack.Name, nil, (Packs.Glacier() or {}).NUMBER) else source = Templates.MapTags(pack.Name) end
			module = newModule(which, source, pack)
		end)
		if not ok then return false, err end
		Registry.Invalidate()
	end
	openScript(module)
	return true
end

--=====================================================================
-- WORLD MODELS
--=====================================================================

local function findModule(pack, className)
	for _, kind in ipairs({ "Weapons", "Items" }) do
		for _, entry in ipairs(Packs.Modules(pack:FindFirstChild(kind))) do
			if entry.module.Name == className then return entry end
		end
	end
	return nil
end

-- The selection becomes the world model of `className`: a copy of it, put
-- beside the module under the class name (replacing the one there). One
-- selected Model is copied whole; parts are gathered into a new Model. The
-- copy loses its tags -- a model in a pack is a template, not a fixture.
function Packs.ModelFromSelection(pack, className)
	className = string.match(className or "", "^%s*(.-)%s*$")
	local entry = findModule(pack, className)
	if not entry then return false, ("%s has no item or weapon called %s"):format(pack.Name, className) end

	local picked = {}
	for _, inst in ipairs(Selection:Get()) do
		if inst:IsA("Model") or inst:IsA("BasePart") then table.insert(picked, inst) end
	end
	if #picked == 0 then return false, "select the Model (or the parts) to use" end

	local made
	local ok, err = History.Record("World model for " .. className, function()
		if #picked == 1 and picked[1]:IsA("Model") then
			made = picked[1]:Clone()
		else
			made = Instance.new("Model")
			for _, part in ipairs(picked) do part:Clone().Parent = made end
		end
		made.Name = className
		local all = made:GetDescendants()
		table.insert(all, made)
		for _, d in ipairs(all) do
			for _, tag in ipairs(CollectionService:GetTags(d)) do CollectionService:RemoveTag(d, tag) end
			if d:IsA("BasePart") then d.Anchored = true end
		end
		if not made.PrimaryPart then made.PrimaryPart = made:FindFirstChildWhichIsA("BasePart", true) end
		if entry.model then entry.model:Destroy() end
		made.Parent = entry.module.Parent
	end)
	if ok and made then Selection:Set({ made }) end
	return ok, err
end

-- WHERE IT IS HELD: the selected part becomes its model's PrimaryPart, with
-- a GripAttachment at its centre (or where an Attachment you selected sits).
-- The engine grips a held model there; move the attachment to adjust.
function Packs.MakeGrip(selected)
	local part, at = nil, nil
	for _, inst in ipairs(selected) do
		if inst:IsA("Attachment") and inst.Parent and inst.Parent:IsA("BasePart") then
			part, at = inst.Parent, inst
		elseif inst:IsA("BasePart") and not part then
			part = inst
		end
	end
	if not part then return false, "select the part to hold it by (or an Attachment in it)" end
	local model = part:FindFirstAncestorWhichIsA("Model")
	if not model then return false, "that part is not in a Model" end
	return History.Record("Grip for " .. model.Name, function()
		model.PrimaryPart = part
		local grip = part:FindFirstChild("GripAttachment")
		if at and at ~= grip then
			if grip then grip:Destroy() end
			at.Name = "GripAttachment"
		elseif not grip then
			grip = Instance.new("Attachment")
			grip.Name = "GripAttachment"
			grip.Parent = part
		end
	end)
end

--=====================================================================
-- LOADING ONE TO EDIT, AND WHETHER PLAY INSTALLS IT
--=====================================================================

-- Whether Play installs it, and why: its AutoLoad attribute (the tick on
-- the Packs tab) when set, else its PackInfo's Enabled (PackServer).
function Packs.AutoLoad(pack, info)
	local auto = pack:GetAttribute("AutoLoad")
	if type(auto) == "boolean" then return auto, "ticked" end
	info = info or Packs.Info(pack)
	return info.enabled ~= false, "PackInfo"
end

function Packs.SetAutoLoad(pack, on)
	return History.Record((on and "Autoload " or "No autoload ") .. pack.Name, function()
		pack:SetAttribute("AutoLoad", on)
		-- One game of a pack at a time: the one ticked is the one Play is to start.
		local outer = on and PackTree.Within(pack)
		for _, other in ipairs(outer and PackTree.Games(outer) or {}) do
			if other ~= pack and Packs.AutoLoad(other) then other:SetAttribute("AutoLoad", false) end
		end
	end)
end

-- The pack in the place that is a copy of asset `id`, if there is one.
function Packs.FromAsset(id)
	id = tonumber(id)
	if not id then return nil end
	for _, pack in ipairs(Packs.List()) do
		if tonumber(pack:GetAttribute("SourceAssetId")) == id then return pack end
	end
	return nil
end

-- The packs Play loads from Roblox (Glacier1.PackList): { id, label }, the
-- label from the comment after the id ("Glacier1 Base Pack").
function Packs.PackList()
	local out = {}
	local glacier = ServerScriptService:FindFirstChild("Glacier1")
	local module = glacier and glacier:FindFirstChild("PackList")
	if not (module and module:IsA("ModuleScript")) then return out end
	local labels = {}
	local okSource, source = pcall(function() return module.Source end)
	if okSource and type(source) == "string" then
		for line in string.gmatch(source, "[^\n]+") do
			local id, comment = string.match(line, "^%s*(%d+)%s*,?%s*%-%-%s*(.-)%s*$")
			if id and comment then
				labels[tonumber(id)] = string.match(comment, "^([^:]+):") or comment
			end
		end
	end
	local copy = module:Clone()
	local ok, list = pcall(require, copy)
	copy:Destroy()
	if ok and type(list) == "table" then
		for _, entry in ipairs(list) do
			local id = tonumber(type(entry) == "table" and entry.id or entry)
			if id then table.insert(out, { id = id, label = labels[id] or ("asset " .. id) }) end
		end
		-- This place's own (PackList.places[PlaceId]).
		local mine = type(list.places) == "table" and (list.places[game.PlaceId] or list.places[tostring(game.PlaceId)])
		if type(mine) == "table" then
			for _, entry in ipairs(mine) do
				local id = tonumber(type(entry) == "table" and entry.id or entry)
				if id then table.insert(out, { id = id, label = labels[id] or ("asset " .. id) }) end
			end
		end
	end
	return out
end

local function freeName(name, id)
	name = string.gsub(name or "", "[^%w_]", "_")
	if name == "" or not string.match(name, "^%a") then name = "Pack_" .. tostring(id) end
	if Packs.Find(name) then name = name .. "_" .. tostring(id) end
	return name
end

-- A PACK FROM ROBLOX, BY ASSET ID, into ServerStorage.Packs to edit here:
-- its maps on the Maps tab, its NPCs on the NPCs tab, its modules to open.
-- It is marked SourceAssetId = id, and it does NOT install when Play starts
-- until you tick Autoload; then it installs instead of the asset (PackServer
-- skips that asset in PackList), so your edits are what plays.
-- Returns ok, err, pack.
function Packs.Insert(text)
	local id = tonumber(string.match(tostring(text or ""), "(%d%d%d+)"))
	if not id then return false, "type the pack's asset id (the number, or its link)" end
	local already = Packs.FromAsset(id)
	if already then
		return false, ("asset %d is already here, as %s -- delete that one to insert it again"):format(id, already.Name)
	end

	local root = nil
	local ok, objects = pcall(function() return game:GetObjects("rbxassetid://" .. id) end)
	if ok and type(objects) == "table" and #objects > 0 then
		-- Published as the pack (one Folder or Model), or as its contents.
		if #objects == 1 and not PACK_CHILD[objects[1].Name]
			and (objects[1]:IsA("Folder") or objects[1]:IsA("Model")) then
			root = objects[1]
		else
			root = Instance.new("Folder")
			root.Name = "Pack_" .. id
			for _, obj in ipairs(objects) do obj.Parent = root end
		end
	else
		-- InsertService wraps what was published in a Model of its own.
		local ok2, wrapper = pcall(function() return InsertService:LoadAsset(id) end)
		if not (ok2 and wrapper) then
			return false, ("could not load asset %d: %s"):format(id, tostring(ok and "it is empty" or objects))
		end
		local kids = wrapper:GetChildren()
		if #kids == 1 and not PACK_CHILD[kids[1].Name] and (kids[1]:IsA("Folder") or kids[1]:IsA("Model")) then
			root = kids[1]
			root.Parent = nil
			wrapper:Destroy()
		else
			root = wrapper
		end
	end

	local name = freeName(Packs.Info(root).name or root.Name, id)
	local done, err = History.Record("Insert pack " .. name, function()
		root.Name = name
		root:SetAttribute("SourceAssetId", id)
		root:SetAttribute("AutoLoad", false)
		for _, game_ in ipairs(PackTree.Games(root)) do game_:SetAttribute("AutoLoad", false) end
		root.Parent = ensurePacksFolder()
	end)
	if not done then
		root:Destroy()
		return false, err
	end
	Selection:Set({ root })
	Registry.Invalidate()
	return true, nil, root
end

-- The pack to a file: for Save to Roblox elsewhere, sharing, or a backup.
function Packs.Export(pack)
	if not plugin then return false, "the plugin is not ready" end
	local before = Selection:Get()
	Selection:Set({ pack })
	local ok, saved = pcall(function() return plugin:PromptSaveSelection(pack.Name) end)
	Selection:Set(before)
	if not ok then return false, tostring(saved) end
	if not saved then return false, "export cancelled" end
	return true
end

return Packs
