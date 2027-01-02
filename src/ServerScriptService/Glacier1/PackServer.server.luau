-- Script: PackServer
-- Parent: Glacier1
--
-- CONTENT COMES IN PACKS. Weapons, items, maps and shared models are not part
-- of the engine: they are installed into it when the server starts, from
--
--   1. ServerStorage.Packs     packs in the repo (src/ServerStorage/Packs/),
--                              in name order
--   2. PackList                packs on Roblox, by asset ID, in list order --
--                              the core content, Glacier1 Base Pack, is one
--
-- and from the console with `pack_load <id>`. Every pack goes through the
-- same install, so a pack that works from the repo works from an asset ID.
--
-- A PACK is a Model or Folder (docs/PACKS.md has the details):
--
--   Weapons/    ModuleScripts -> ReplicatedStorage.Weapons
--     ak47        the definition, a module as in docs/examples/Base/Weapons
--     ak47        (Model, beside the module or inside it) its world
--                 model -> ReplicatedStorage.ak47, where ItemRegistry.Model
--                 looks
--   Items/      the same, -> ReplicatedStorage.Items
--   Maps/       maps -> ReplicatedStorage.Maps
--   Vehicles/   vehicle Models -> ReplicatedStorage.Vehicles; their
--               attributes are their tuning (MaxSpeed, HP, Mass, ...)
--   Systems/    ModuleScripts -> ReplicatedStorage.GlacierContent.PackSystems, each the
--               code of a game feature (crafting, a shop, a mode's rules).
--               Each returns { Server = fn, Client = fn }; the engine calls
--               Server(ctx) here as soon as its pack is installed, and
--               Client(ctx) on every client. See docs/PACKS.md.
--   Assets/     anything else Glacier looks for at the ReplicatedStorage
--               root by name: R6Rig, Body, viewmodel
--   NPCs/       Configurations, one per NPC kind: its look and behaviour
--               settings (Glacier Dev Tools' NPCs tab) -> ServerStorage.NPCKinds,
--               unless the place has its own there for that kind
--   Behaviors/  ModuleScripts, an NPC kind's own mind each (docs/NPC.md,
--               Behaviours) -> ServerStorage.NPCBehaviors, server only;
--               a kind runs the one its `behavior` names, or its namesake
--   Sounds      (ModuleScript) its sound keys, as SoundKeys' Defs ->
--               ReplicatedStorage.GlacierContent.PackSounds.<pack>; merged on the server and
--               every client by SoundKeys, which checks them and refuses one
--               that would take an engine or earlier pack key without
--               replaces = true. What it refused is said here.
--   Ammo        (ModuleScript) ammo classes of its own, as AmmoTypes'
--               ({ plasma = { name, short, carry, box } }) ->
--               ReplicatedStorage.GlacierContent.PackAmmo.<pack>; merged the same way.
--   ArmorSets   (ModuleScript) armour sets: pieces of gear that, all worn,
--               give a bonus of their own (ReplicatedStorage.GlacierModules.ArmorSets) ->
--               ReplicatedStorage.GlacierContent.PackArmorSets.<pack>.
--   Attachments (Folder) gun attachments (ReplicatedStorage.GlacierModules.Gunsmith): a
--               module each, its model inside it or next to it with its name
--               -> ReplicatedStorage.GlacierContent.Attachments, the model in the module.
--   Camos       (Folder) gun camos: a module each -> ReplicatedStorage.GlacierContent.Camos.
--   PackInfo    (ModuleScript, optional) { Name, Author, Version, Enabled }
--   Games       (Folder) SEVERAL GAMES IN ONE PACK (GlacierModules.PackTree): each
--               child is laid out as a pack of its own and is one by its own name --
--               off or on, `pack_load <game>`, a line on the main menu. Anything else
--               at the pack's top is what they share, installed with the first of them.
--   DevTools    (ModuleScript, optional) the pack's own sections on Glacier
--               Dev Tools' Hooks tab, run by the plugin in Studio only:
--               left where it is, never sent to players.
--
-- A REPO PACK CAN SHIP OFF: Enabled = false in its PackInfo leaves it out at
-- boot, listed as available; `pack_load <name>` installs it then. (Entropy_Station
-- ships off: it changes the hotbar and the controls for everyone.) The pack's
-- AutoLoad attribute, when set (Dev Tools' Packs tab: Autoload), says so
-- instead: true installs it at boot, false leaves it off.
--
-- A COPY OF A ROBLOX PACK, put in ServerStorage.Packs to edit (Dev Tools' pack
-- loader marks it SourceAssetId = the asset), stands in for that asset: when
-- the copy installs, PackList's entry for the same asset is skipped, so your
-- edits are not overwritten by the original. Off, the original loads as usual.
--
-- ONE OF EACH PACK. A pack whose name is already installed is left out,
-- wherever it comes from: a copy of the base pack in ServerStorage.Packs
-- (imported to edit, ticked to autoload) stops the same pack in PackList
-- loading over it -- with or without its SourceAssetId -- and an asset
-- listed twice, or a second local copy, is installed once. Said in the log.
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

local Config = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("Config"))
local SoundKeys = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("SoundKeys"))
local AmmoTypes = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("AmmoTypes"))
local HandlePart = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("HandlePart"))
local Version = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("Version"))
local PackTree = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("PackTree"))
local VehicleDefs = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("VehicleDefs"))
local Registry = require(script.Parent:WaitForChild("Registry"))
local PackListModule = require(script.Parent:WaitForChild("PackList"))

-- What this place loads: PackList's own entries (every place), then its
-- `places` entry for this game's PlaceId, if it has one -- so one engine
-- can run a dev place, an Entropy Station place and a Zombies place, each
-- with only its packs.
local PackList = {}
for _, entry in ipairs(PackListModule) do table.insert(PackList, entry) end
if type(PackListModule.places) == "table" then
	local mine = PackListModule.places[game.PlaceId] or PackListModule.places[tostring(game.PlaceId)]
	if type(mine) == "table" then
		for _, entry in ipairs(mine) do table.insert(PackList, entry) end
	end
end

local FCVAR = Config.FCVAR

local ITEM_FOLDERS = { Weapons = true, Items = true }
-- MapTags is for the editor (Glacier Dev Tools reads a pack's tags from it); the install leaves it be.
local KNOWN = PackTree.HOLDS

-- GAME MODES (Gamemodes/<Name>): ModuleScripts put in Glacier1.Gamemode,
-- where `gamemode <Name>` (and mp_gamemode) finds them. The engine's own
-- (there before any pack) are never replaced.
local modeFolder = script.Parent:FindFirstChild("Gamemode")
local ENGINE_MODES = {}
if modeFolder then
	for _, m in ipairs(modeFolder:GetChildren()) do ENGINE_MODES[m.Name] = true end
end

local installed = {}   -- in install order
local available = {}   -- [lower-case name] = { name, root, meta }: repo packs left off (Enabled = false)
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

-- WHERE IT GOES (GlacierModules/Content): folders of content in
-- ReplicatedStorage.GlacierContent, models found by name in
-- ReplicatedStorage.GlacierAssets; maps in ReplicatedStorage.Maps.
local CONTENT = ensureFolder(ReplicatedStorage, "GlacierContent")
local ASSETS = ensureFolder(ReplicatedStorage, "GlacierAssets")

-- Made before anything is installed, so ItemRegistry and MapServer find the
-- folders they watch even when no pack fills them.
ensureFolder(CONTENT, "Weapons")
ensureFolder(CONTENT, "Items")
ensureFolder(ReplicatedStorage, "Maps")
ensureFolder(CONTENT, "Vehicles")
-- Made at boot even when empty: every client watches it for systems to start.
local systemsFolder = ensureFolder(CONTENT, "PackSystems")
-- Packs' sound keys, one module each, merged by SoundKeys on both sides.
local soundsFolder = ensureFolder(CONTENT, SoundKeys.PACK_FOLDER)

-- A pack's Commands module (console commands and its mod menu page:
-- ReplicatedStorage.GlacierModules.PackCommands): in under the pack's name; the server
-- registers its commands as it arrives, each client its own.
local PackCommands = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("PackCommands"))
local commandsFolder = ensureFolder(CONTENT, PackCommands.FOLDER)
local commandsOrder = 0
PackCommands.Start("server")

local function installCommands(module, pack)
	if not module:IsA("ModuleScript") then
		table.insert(pack.notes, ("ignored Commands (%s) -- a pack's commands are a ModuleScript"):format(module.ClassName))
		return
	end
	local existing = commandsFolder:FindFirstChild(pack.name)
	if existing then existing:Destroy() end
	commandsOrder += 1
	module.Name = pack.name
	module:SetAttribute("Pack", pack.name)
	module:SetAttribute("Order", commandsOrder)
	module.Parent = commandsFolder
end
local soundOrder = 0

-- A pack's Sounds module, in under the pack's name; then merged at once, so
-- what SoundKeys refused is reported with the rest of the pack's notes.
local function installSounds(module, pack)
	if not module:IsA("ModuleScript") then
		table.insert(pack.notes, ("ignored Sounds (%s) -- a pack's sounds are a ModuleScript"):format(module.ClassName))
		return
	end
	local existing = soundsFolder:FindFirstChild(pack.name)
	if existing then existing:Destroy() end
	soundOrder += 1
	module.Name = pack.name
	module:SetAttribute("Pack", pack.name)
	module:SetAttribute("Order", soundOrder)
	module.Parent = soundsFolder
	SoundKeys.Refresh()
	local count = 0
	for _, owner in pairs(SoundKeys.Owner) do
		if owner == pack.name then count += 1 end
	end
	pack.sounds = count
	for _, p in ipairs(SoundKeys.ProblemsOf(pack.name)) do
		table.insert(pack.notes, ("sound %s %s"):format(tostring(p.key or "module"), p.text))
	end
end

-- A pack's Ammo module, the same way: in under the pack's name, merged at
-- once, refusals in the pack's notes.
local ammoFolder = ensureFolder(CONTENT, "PackAmmo")
local ammoOrder = 0

local function installAmmo(module, pack)
	if not module:IsA("ModuleScript") then
		table.insert(pack.notes, ("ignored Ammo (%s) -- a pack's ammo types are a ModuleScript"):format(module.ClassName))
		return
	end
	local existing = ammoFolder:FindFirstChild(pack.name)
	if existing then existing:Destroy() end
	ammoOrder += 1
	module.Name = pack.name
	module:SetAttribute("Pack", pack.name)
	module:SetAttribute("Order", ammoOrder)
	module.Parent = ammoFolder
	AmmoTypes.Refresh()
	local count = 0
	for _, owner in pairs(AmmoTypes.Owner) do
		if owner == pack.name then count += 1 end
	end
	pack.ammo = count
	for _, text in ipairs(AmmoTypes.Problems[pack.name] or {}) do
		table.insert(pack.notes, "ammo " .. text)
	end
end

-- A pack's ArmorSets module, the same way again.
local setsFolder = ensureFolder(CONTENT, "PackArmorSets")
local setsOrder = 0

local function installArmorSets(module, pack)
	if not module:IsA("ModuleScript") then
		table.insert(pack.notes, ("ignored ArmorSets (%s) -- a pack's armour sets are a ModuleScript"):format(module.ClassName))
		return
	end
	local existing = setsFolder:FindFirstChild(pack.name)
	if existing then existing:Destroy() end
	setsOrder += 1
	module.Name = pack.name
	module:SetAttribute("Pack", pack.name)
	module:SetAttribute("Order", setsOrder)
	module.Parent = setsFolder
	local ArmorSets = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("ArmorSets"))
	ArmorSets.Refresh()
	local count = 0
	for _, set in pairs(ArmorSets.All()) do
		if set.pack == pack.name then count += 1 end
	end
	pack.sets = count
	for _, text in ipairs(ArmorSets.Problems[pack.name] or {}) do
		table.insert(pack.notes, "armour sets " .. text)
	end
end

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
				HandlePart.Mark(model)      -- (which part is held, while its parts are in order)
				place(model, ASSETS, pack, "model")
			elseif not (ASSETS:FindFirstChild(child.Name) or ReplicatedStorage:FindFirstChild(child.Name)) then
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

-- ATTACHMENTS (and CAMOS): modules, into their ReplicatedStorage folder,
-- subfolders kept. An attachment's model goes INTO its module (inside it
-- already, or next to it with its name), so the two travel together.
local function installGunsmith(source, dest, pack)
	local children = source:GetChildren()
	local modules = {}
	for _, child in ipairs(children) do
		if child:IsA("ModuleScript") then modules[child.Name] = child end
	end
	for _, child in ipairs(children) do
		if child:IsA("ModuleScript") then
			if place(child, dest, pack, "module") then table.insert(pack.classes, child.Name) end
		elseif child:IsA("Folder") then
			installGunsmith(child, ensureFolder(dest, child.Name), pack)
		elseif child:IsA("Model") and modules[child.Name] then
			child.Parent = modules[child.Name]
		else
			table.insert(pack.notes, ("ignored %s %s in %s -- only modules, their models and folders go there")
				:format(child.ClassName, child.Name, source.Name))
		end
	end
end

-- VEHICLES are Models, and their ATTRIBUTES are their data: VehicleDefs
-- reads MaxSpeed, HP, Mass and every other setting off the model, by friendly
-- name or field name. An attribute that names nothing, or holds the wrong
-- type, is skipped there without a word -- the car drives, just not as
-- written -- so it is said here, once, when the pack goes in.
local RUNTIME_ATTRIBUTES = { Class = true, VehicleId = true, SeatCount = true }   -- set on spawn

local function checkVehicle(model, pack)
	if not (model.PrimaryPart or model:FindFirstChild("Chassis")) then
		table.insert(pack.notes, ("vehicle %s has no PrimaryPart or part named Chassis, so "
			.. "vehicle_spawn cannot use it (VehicleDefs.Build documents the structure)"):format(model.Name))
	end
	local def = VehicleDefs.GetOrDerive(model.Name)
	for name, value in pairs(model:GetAttributes()) do
		if not (RUNTIME_ATTRIBUTES[name] or name:match("^Seat%d+$")) then
			local field = VehicleDefs.FieldFor(name, def)
			if not field then
				table.insert(pack.notes, ("vehicle %s: attribute %s is not a vehicle setting, so it does "
					.. "nothing (vehicle_attrs lists them)"):format(model.Name, name))
			elseif type(value) ~= type(def[field]) then
				table.insert(pack.notes, ("vehicle %s: attribute %s is a %s, but %s is a %s -- ignored")
					:format(model.Name, name, typeof(value), field, typeof(def[field])))
			end
		end
	end
end

-- Case-insensitive, like VehicleDefs.Template's lookup: a later pack's "car"
-- has to replace an earlier "Car", or the earlier one would still be found.
local function installVehicles(source, pack)
	local dest = ensureFolder(CONTENT, "Vehicles")
	for _, model in ipairs(source:GetChildren()) do
		if model:IsA("Model") then
			local wanted = model.Name:lower()
			for _, existing in ipairs(dest:GetChildren()) do
				if existing.Name ~= model.Name and existing.Name:lower() == wanted then
					local from = fromPack[existing] or "the place"
					pack.replaced[from] = pack.replaced[from] or {}
					table.insert(pack.replaced[from], existing.Name)
					existing:Destroy()
				end
			end
			checkVehicle(model, pack)
			if place(model, dest, pack, "vehicle") then
				table.insert(pack.vehicles, model.Name)
			end
		else
			table.insert(pack.notes, ("ignored %s %s in Vehicles -- a vehicle is a Model")
				:format(model.ClassName, model.Name))
		end
	end
end

-- SYSTEMS: code a pack brings, started deliberately rather than by arriving.
-- A system replaced by a later pack before anything started it is simply
-- the later one; one replaced after it started keeps running until the
-- server restarts, which is said rather than pretended otherwise.
local started = {}   -- [name] = true once its Server half has been called

local function installSystems(source, pack)
	for _, module in ipairs(source:GetChildren()) do
		if module:IsA("ModuleScript") then
			if started[module.Name] then
				table.insert(pack.notes, ("system %s is already running; the new one starts on the next server")
					:format(module.Name))
			end
			if place(module, systemsFolder, pack, "system") then
				table.insert(pack.systems, module.Name)
			end
		else
			table.insert(pack.notes, ("ignored %s %s in Systems -- a system is a ModuleScript")
				:format(module.ClassName, module.Name))
		end
	end
end

local Glacier = require(ReplicatedStorage:WaitForChild("Glacier"))

local function startSystem(module)
	if started[module.Name] then return end
	started[module.Name] = true

	local ok, def = pcall(require, module)
	if not ok or type(def) ~= "table" then
		warn(("[Packs] system %s failed to load: %s"):format(module.Name, tostring(def)))
		return
	end
	if type(def.Server) ~= "function" then return end

	-- Its own thread: a system that yields (waits for a remote, a map) must
	-- not hold up the next one, and one that errors must not stop them.
	task.spawn(function()
		local ran, err = pcall(def.Server, { Glacier = Glacier, module = module })
		if not ran then
			warn(("[Packs] system %s errored starting: %s"):format(module.Name, tostring(err)))
		end
	end)
end

-- Systems start once the engine is up: server scripts run in no fixed
-- order, and a system subscribing to Glacier.On("PlayerSpawned") before the
-- script that owns that signal has run would fail at its first line. The
-- same gate gamemodes wait on, plus the two signals made elsewhere.
local engineUp = false

local function waitForEngine()
	if engineUp then return end
	local deadline = os.clock() + 10
	while os.clock() < deadline do
		if Registry.Lifecycle and (ReplicatedStorage:FindFirstChild("GlacierRemotes") or ReplicatedStorage):FindFirstChild("OnPlayerJoined")
			and (ReplicatedStorage:FindFirstChild("GlacierRemotes") or ReplicatedStorage):FindFirstChild("MapChanged") then
			break
		end
		task.wait()
	end
	engineUp = true
end

local function startSystems()
	task.spawn(function()
		waitForEngine()
		local modules = systemsFolder:GetChildren()
		table.sort(modules, function(a, b) return a.Name < b.Name end)
		for _, module in ipairs(modules) do
			if module:IsA("ModuleScript") then startSystem(module) end
		end
	end)
end

-- NPC KIND SETTINGS (NPCs/<kind>: Configurations) -> ServerStorage.NPCKinds,
-- where NPCServer reads them at every spawn. A later pack's replace an
-- earlier one's; the place's own for a kind (put there in Studio) are kept.
-- Kinds' own BODY MODELS (NPCs/Rigs/<name>: Models, GlacierModules.NPCRig)
-- -> ServerStorage.NPCRigs, the same way.
local function installKinds(source, pack)
	local dest = ensureFolder(ServerStorage, "NPCKinds")
	for _, cfg in ipairs(source:GetChildren()) do
		if cfg:IsA("Folder") and cfg.Name == "Rigs" then
			local rigs = ensureFolder(ServerStorage, "NPCRigs")
			for _, model in ipairs(cfg:GetChildren()) do
				local existing = rigs:FindFirstChild(model.Name)
				if not model:IsA("Model") then
					table.insert(pack.notes, ("ignored %s %s in NPCs/Rigs -- a body model is a Model")
						:format(model.ClassName, model.Name))
				elseif existing and not fromPack[existing] then
					print(("[Packs] %s: kept the place's own NPC body model %s over the pack's")
						:format(pack.name, existing.Name))
					model:Destroy()
				else
					place(model, rigs, pack, "NPC body model")
				end
			end
		elseif cfg:IsA("Configuration") then
			local existing = nil
			for _, other in ipairs(dest:GetChildren()) do
				if other.Name:lower() == cfg.Name:lower() then existing = other break end
			end
			if existing and not fromPack[existing] then
				print(("[Packs] %s: kept the place's own settings for NPC kind %s over the pack's")
					:format(pack.name, existing.Name))
				cfg:Destroy()
			else
				if existing then existing.Name = cfg.Name end
				if place(cfg, dest, pack, "NPC kind") then table.insert(pack.npcs, cfg.Name) end
			end
		else
			table.insert(pack.notes, ("ignored %s %s in NPCs -- an NPC kind's settings are a Configuration")
				:format(cfg.ClassName, cfg.Name))
		end
	end
end

-- NPC BEHAVIOURS (Behaviors/<name>: ModuleScripts) -> ServerStorage.
-- NPCBehaviors, where NPCServer finds the one a kind runs. Server only: a
-- behaviour is never sent to players. A later pack's replaces an earlier
-- one's of that name; the place's own (put there in Studio) is kept.
local function installBehaviors(source, pack)
	local dest = ensureFolder(ServerStorage, "NPCBehaviors")
	pack.behaviors = pack.behaviors or {}
	for _, module in ipairs(source:GetChildren()) do
		if module:IsA("ModuleScript") then
			local existing = dest:FindFirstChild(module.Name)
			if existing and not fromPack[existing] then
				print(("[Packs] %s: kept the place's own NPC behaviour %s over the pack's")
					:format(pack.name, existing.Name))
				module:Destroy()
			elseif place(module, dest, pack, "NPC behaviour") then
				table.insert(pack.behaviors, module.Name)
			end
		else
			table.insert(pack.notes, ("ignored %s %s in Behaviors -- a behaviour is a ModuleScript")
				:format(module.ClassName, module.Name))
		end
	end
end

-- MATERIALS (Materials/: MaterialVariants, in folders or not) -> the
-- MaterialService, where any part in the game uses one by name (its
-- MaterialVariant, over its Material). MaterialService replicates, so every
-- client has them too. Matched by name AND base material, as Roblox matches
-- them: one the place already has is kept over the pack's (a copy put there
-- in Studio), unless Dev Tools copied it there from this very pack ("Mats to
-- Studio" marks it): the pack's own replaces that; an earlier pack's is
-- replaced. A variant with the attribute Override = true also becomes its
-- base material's look everywhere (MaterialService's override for it).
local function installMaterials(source, pack)
	local MaterialService = game:GetService("MaterialService")
	pack.materials = pack.materials or {}
	for _, inst in ipairs(source:GetDescendants()) do
		if inst:IsA("MaterialVariant") then
			local existing = nil
			for _, other in ipairs(MaterialService:GetDescendants()) do
				if other ~= inst and other:IsA("MaterialVariant") and other.Name == inst.Name
					and other.BaseMaterial == inst.BaseMaterial then
					existing = other
					break
				end
			end
			-- A copy Dev Tools put there from THIS pack is the pack's to replace.
			local folderName = source.Parent and source.Parent.Name
			local ownCopy = existing ~= nil and folderName ~= nil
				and existing:GetAttribute("GlacierPackMaterial") == folderName
			if existing and not fromPack[existing] and not ownCopy then
				print(("[Packs] %s: kept the place's own material %s (%s) over the pack's")
					:format(pack.name, inst.Name, inst.BaseMaterial.Name))
				inst:Destroy()
			else
				if existing then
					local from = fromPack[existing]
					if from then
						pack.replaced[from] = pack.replaced[from] or {}
						table.insert(pack.replaced[from], inst.Name)
					end
					existing:Destroy()
				end
				fromPack[inst] = ("%s [%s]"):format(pack.name, pack.source)
				inst.Parent = MaterialService
				table.insert(pack.materials, inst.Name)
				if inst:GetAttribute("Override") == true then
					local ok, err = pcall(function()
						MaterialService:SetBaseMaterialOverride(inst.BaseMaterial, inst.Name)
					end)
					if not ok then
						table.insert(pack.notes, ("could not make %s the look of every %s: %s")
							:format(inst.Name, inst.BaseMaterial.Name, tostring(err)))
					end
				end
			end
		elseif not inst:IsA("Folder") and not inst:FindFirstAncestorWhichIsA("MaterialVariant") then
			table.insert(pack.notes, ("ignored %s %s in Materials -- a material is a MaterialVariant")
				:format(inst.ClassName, inst.Name))
		end
	end
end

local function readInfo(root)
	local info = root:FindFirstChild("PackInfo")
	if info and info:IsA("ModuleScript") then
		local ok, value = pcall(require, info)
		if ok and type(value) == "table" then return value end
	end
	return {}
end

-- (A game in a pack of games: with what it leaves to that pack.)
local function readMeta(root)
	return PackTree.Info(root, readInfo)
end

local function install(root, source)
	local meta = readMeta(root)
	-- (Before anything of it is anywhere: the Glacier it says it needs.)
	local suits, short = Version.Suits(meta.Glacier)
	if not suits then error(short, 0) end

	local pack = {
		name = tostring(meta.Name or root.Name),
		author = meta.Author,
		version = meta.Version,
		-- The game mode this pack is played as (PackInfo's Gamemode):
		-- GamemodeServer starts it at boot (mp_packmode).
		-- (A pack of games is not played itself: each of them says.)
		gamemode = #PackTree.Games(root) == 0 and type(meta.Gamemode) == "string" and meta.Gamemode or nil,
		info = meta,
		source = source,
		classes = {}, maps = {}, vehicles = {}, systems = {}, assets = {}, npcs = {},
		missingModels = {}, notes = {},
		replaced = {},   -- [earlier pack's name] = { names }
	}

	stripScripts(root, pack)

	for _, child in ipairs(root:GetChildren()) do
		if ITEM_FOLDERS[child.Name] then
			installItems(child, ensureFolder(CONTENT, child.Name), pack)
		elseif child.Name == "Maps" then
			local maps = ensureFolder(ReplicatedStorage, "Maps")
			for _, map in ipairs(child:GetChildren()) do
				if map:IsA("Model") or map:IsA("Folder") then
					place(map, maps, pack, "map")
					table.insert(pack.maps, map.Name)
				else
					table.insert(pack.notes, ("ignored %s %s in Maps -- a map is a Folder (or a Model)")
						:format(map.ClassName, map.Name))
				end
			end
		elseif child.Name == "Vehicles" then
			installVehicles(child, pack)
		elseif child.Name == "Systems" then
			installSystems(child, pack)
		elseif child.Name == "Gamemodes" then
			pack.gamemodes = {}
			if not modeFolder then
				table.insert(pack.notes, "there is no Glacier1.Gamemode folder: its game modes were left out")
			else
				for _, m in ipairs(child:GetChildren()) do
					if not m:IsA("ModuleScript") then
						-- folders and models are not game modes
					elseif ENGINE_MODES[m.Name] then
						table.insert(pack.notes, ("left out its game mode %s -- the engine has one by that name; rename it"):format(m.Name))
					else
						local existing = modeFolder:FindFirstChild(m.Name)
						if existing then existing:Destroy() end
						m.Parent = modeFolder
						table.insert(pack.gamemodes, m.Name)
					end
				end
			end
		elseif child.Name == "NPCs" then
			installKinds(child, pack)
		elseif child.Name == "Behaviors" then
			installBehaviors(child, pack)
		elseif child.Name == "Sounds" then
			installSounds(child, pack)
		elseif child.Name == "Commands" then
			installCommands(child, pack)
		elseif child.Name == "Ammo" then
			installAmmo(child, pack)
		elseif child.Name == "Attachments" or child.Name == "Camos" then
			installGunsmith(child, ensureFolder(CONTENT, child.Name), pack)
		elseif child.Name == "ArmorSets" then
			installArmorSets(child, pack)
		elseif child.Name == "Materials" then
			installMaterials(child, pack)
		elseif child.Name == "Assets" then
			for _, asset in ipairs(child:GetChildren()) do
				-- Assets/Props is a library to build maps from (Dev Tools'
				-- Props tab): what is put down travels in the map itself, so
				-- the library stays here rather than going to every player.
				if asset.Name == "Props" and asset:IsA("Folder") then
					-- left in the pack (an asset pack's is kept in
					-- ServerStorage.PackProps, below), for the server to put
					-- down copies of (the mod menu's Model Menu: Registry.Packs.Props)
					pack.props = asset
				elseif place(asset, ASSETS, pack, "asset") then
					table.insert(pack.assets, asset.Name)
				end
			end
		elseif not KNOWN[child.Name] then
			table.insert(pack.notes, ("ignored %s -- a pack holds Weapons, Items, Maps, Vehicles, Systems, Gamemodes, Commands, Assets, NPCs, Behaviors, Sounds, Ammo, ArmorSets, Materials, Attachments, Camos, Shop, DevTools, Games and PackInfo")
				:format(child.Name))
		end
	end

	table.insert(installed, pack)
	print(("[Packs] %s (%s): %d weapons/items, %d maps, %d vehicles, %d systems, %d assets, %d NPC kinds, %d sounds, %d materials")
		:format(pack.name, source, #pack.classes, #pack.maps, #pack.vehicles, #pack.systems, #pack.assets, #pack.npcs, pack.sounds or 0,
			pack.materials and #pack.materials or 0))
	for from, names in pairs(pack.replaced) do
		print(("[Packs] %s [%s] overrides %d from %s: %s")
			:format(pack.name, source, #names, from, table.concat(names, ", ")))
	end
	for _, note in ipairs(pack.notes) do
		warn(("[Packs] %s: %s"):format(pack.name, note))
	end
	return pack
end

-- The pack installed under `name`, if one is.
local function installedNamed(name)
	name = string.lower(tostring(name))
	for _, p in ipairs(installed) do
		if string.lower(p.name) == name then return p end
	end
	return nil
end

-- PACKS OF GAMES there are: [name, small] = { name, root, games = { names } }.
local ofGames = {}

-- A pack, after what it shares with the other games of its pack.
local function bringIn(root, source)
	local outer = PackTree.Within(root)
	if outer and PackTree.Shares(outer) then
		local name = tostring(readInfo(outer).Name or outer.Name)
		if not installedNamed(name) then
			local ok, why = pcall(install, outer, source)
			if not ok then error(("what it shares, %s, did not install: %s"):format(name, tostring(why)), 0) end
		end
	end
	return install(root, source)
end

local standIns = {}    -- [asset id] = the local copy that stands in for it (SourceAssetId, above)
local loadedIds = {}   -- [asset id] = the pack's name, once installed from it

-- A pack of the place, or a game in one: installed now, or left for `pack_load` and the
-- menu. AutoLoad (Dev Tools' tick) when set; otherwise PackInfo's Enabled. The pack
-- when it went in.
local function takeIn(root, source)
	local meta = readMeta(root)
	local name = tostring(meta.Name or root.Name)
	local outer = PackTree.Within(root)
	local auto = root:GetAttribute("AutoLoad")
	local on = meta.Enabled ~= false
	if type(auto) == "boolean" then on = auto end
	if installedNamed(name) or (not on and available[name:lower()]) then
		warn(("[Packs] %s is %s, there already from another copy -- left out"):format(root:GetFullName(), name))
	elseif not on then
		available[name:lower()] = { name = name, root = root, meta = meta, within = outer and outer.Name }
		print(("[Packs] %s is off -- `pack_load %s` installs it"):format(name, name))
	else
		-- One broken pack is reported and skipped; it must not take
		-- every pack after it, and every system, down with it.
		local ok, pack = pcall(bringIn, root, source)
		if ok then
			local other = available[name:lower()]   -- (another copy of it, that is off)
			if other then
				warn(("[Packs] %s is here twice: the one in use is %s, as its Autoload is ticked; the other is %s")
					:format(name, root:GetFullName(), other.root:GetFullName()))
				available[name:lower()] = nil
			end
			return pack
		end
		warn(("[Packs] %s failed to install: %s"):format(name, tostring(pack)))
	end
	return nil
end

-- A pack of games: each of them, as above. Nothing else of it goes in by itself.
local function takeGames(root, source)
	local entry = { name = tostring(readInfo(root).Name or root.Name), root = root, games = {} }
	ofGames[entry.name:lower()] = entry
	local first = nil
	for _, game_ in ipairs(PackTree.Games(root)) do
		table.insert(entry.games, tostring(readMeta(game_).Name or game_.Name))
		first = takeIn(game_, source) or first
	end
	return entry, first
end

-- LoadAsset wraps what was published in a Model of its own: the pack is that
-- wrapper's only child -- or the wrapper itself, when what was published was
-- the pack's contents rather than the pack.
-- Returns the pack; or nil, why, and true when it was left out only because
-- it is installed already.
local function loadAsset(id)
	id = tonumber(id)
	if not id then return nil, "an asset ID is a number" end
	if loadedIds[id] then
		return nil, ("asset %d is installed already (%s)"):format(id, loadedIds[id]), true
	end

	local ok, wrapper = pcall(InsertService.LoadAsset, InsertService, id)
	if not ok then
		return nil, ("could not load asset %d: %s -- the game's owner has to own it"):format(id, tostring(wrapper))
	end

	local root = wrapper
	local children = wrapper:GetChildren()
	if #children == 1 and not KNOWN[children[1].Name] then root = children[1] end

	-- The same pack installed already -- your copy of it in ServerStorage --
	-- is not loaded over.
	local meta = readMeta(root)
	local same = installedNamed(meta.Name or root.Name)
	local games = ofGames[tostring(meta.Name or root.Name):lower()]
	if games then
		wrapper:Destroy()
		return nil, ("asset %d is %s, which is here already -- left out"):format(id, games.name), true
	end
	if same then
		wrapper:Destroy()
		return nil, ("asset %d is %s, installed already (%s) -- left out, so it isn't loaded over it")
			:format(id, same.name, same.source), true
	end

	-- A pack of games stays, in ServerStorage.Packs, for those of them that are off.
	if #PackTree.Games(root) > 0 then
		if root == wrapper then root.Name = tostring(meta.Name or "Pack_" .. id) end
		root.Parent = ensureFolder(ServerStorage, "Packs")
		if root ~= wrapper then wrapper:Destroy() end
		local entry, first = takeGames(root, "asset " .. id)
		loadedIds[id] = entry.name
		return entry, nil, nil, first
	end

	local ok2, pack = pcall(install, root, "asset " .. id)
	-- Its prop library outlives the wrapper it came in.
	if ok2 and pack and pack.props and pack.props:IsDescendantOf(wrapper) then
		pack.props.Name = pack.name
		pack.props.Parent = ensureFolder(ServerStorage, "PackProps")
	end
	wrapper:Destroy()
	if not ok2 then return nil, ("asset %d failed to install: %s"):format(id, tostring(pack)) end
	loadedIds[id] = pack.name
	return pack
end

-- Every installed pack's prop library: { { pack = name, folder = Assets/Props } }.
local function props()
	local out = {}
	for _, p in ipairs(installed) do
		if p.props and p.props.Parent then table.insert(out, { pack = p.name, folder = p.props }) end
	end
	return out
end

Registry.Packs = {
	Ready = false,
	Installed = installed,
	Available = available,
	Load = loadAsset,
	Props = props,
}

--=====================================================================
-- BOOT
--=====================================================================

-- HOW FAR ALONG, for the clients' load screen (ReplicatedFirst/LoadScreen):
-- attributes on ReplicatedStorage, which replicate --
--   GlacierPacksReady   true once every listed pack has been tried
--   GlacierPacksTotal   how many there are to try (local and listed)
--   GlacierPacksDone    how many have been
--   GlacierPacksStatus  what is happening ("Loading 12345...", "Ready")
local packTotal, packDone = 0, 0
local function progress(status)
	ReplicatedStorage:SetAttribute("GlacierPacksTotal", packTotal)
	ReplicatedStorage:SetAttribute("GlacierPacksDone", packDone)
	if status then ReplicatedStorage:SetAttribute("GlacierPacksStatus", status) end
end
ReplicatedStorage:SetAttribute("GlacierPacksReady", false)
do
	local folder = ServerStorage:FindFirstChild("Packs")
	packTotal = #PackList
	for _, root in ipairs(PackTree.Roots(folder)) do
		if #PackTree.Games(root) == 0 then packTotal += 1 end
	end
	progress("Installing packs...")
end

-- The repo's packs: no yields, so they are in before anything has had a
-- chance to ask for a weapon.
for _, root in ipairs(PackTree.Roots(ServerStorage:FindFirstChild("Packs"))) do
	if not PackTree.Within(root) then
		local games = #PackTree.Games(root)
		packDone += math.max(games, 1)
		progress("Installing " .. root.Name)
		local stands, pack
		if games > 0 then
			-- (Its games are here, on or off: the same pack from Roblox has nothing to add.)
			stands = takeGames(root, "local")
		else
			pack = takeIn(root, "local")
			stands = pack
		end
		local sourceId = tonumber(root:GetAttribute("SourceAssetId"))
		if stands and sourceId then
			standIns[sourceId] = stands.name
			loadedIds[sourceId] = stands.name
		end
	end
end

-- The repo's systems start NOW, not after the network: waiting for packs on
-- Roblox -- which can be slow, or fail slowly -- left a repo pack's features
-- dead for as long as that took. Items from packs that arrive later are
-- still seen, because ItemRegistry watches its folders.
startSystems()

-- Then Roblox's, in order. These yield on the network.
task.spawn(function()
	for _, entry in ipairs(PackList) do
		local id = type(entry) == "table" and entry.id or entry
		progress(("Loading pack %s..."):format(tostring(id)))
		local copy = standIns[tonumber(id) or 0]
		if copy then
			print(("[Packs] asset %s: using its copy in ServerStorage.Packs (%s) instead"):format(tostring(id), copy))
		else
			local ok, pack, err, already = pcall(loadAsset, id)
			if not ok then err = pack end
			if ok and already then
				print("[Packs] " .. tostring(err))
			elseif not (ok and pack) then
				warn("[Packs] " .. tostring(err))
			end
			-- A Roblox pack's own systems start as soon as it is in.
			startSystems()
		end
		packDone += 1
		progress()
	end
	Registry.Packs.Ready = true
	packDone = packTotal
	progress("Ready")
	ReplicatedStorage:SetAttribute("GlacierPacksReady", true)
	print(("[Packs] ready: %d installed"):format(#installed))
end)

--=====================================================================
-- CONSOLE
--=====================================================================

-- rich: the text is console colour markup (pack_list), passed through as
-- such. Dropping it here is what printed the <font> tags raw.
local function reply(ctx, text, isError, rich)
	if ctx and type(ctx.reply) == "function" then
		ctx.reply(text, isError, rich)
		return
	end
	-- The server log does not read markup.
	if rich then
		text = text:gsub("<[^>]+>", ""):gsub("&lt;", "<"):gsub("&gt;", ">"):gsub("&amp;", "&")
	end
	if isError then warn(text) else print(text) end
end

-- Console colours for pack_list: installed green, off grey-red, details dim.
local ON, OFF, DIM, WARN = "#82E196", "#D2787D", "#848B98", "#FFC85A"

local function esc(text)
	return (tostring(text):gsub("&", "&amp;"):gsub("<", "&lt;"):gsub(">", "&gt;"))
end

local function colour(hexColour, text)
	return ('<font color="%s">%s</font>'):format(hexColour, esc(text))
end

Config.Command("pack_list", {
	args = {},
	flag = FCVAR.REPLICATED,
	help = "list content packs: installed (green) and available but off (red)",
	run = function(ctx)
		local off = {}
		for _, entry in pairs(available) do table.insert(off, entry) end
		table.sort(off, function(a, b) return a.name < b.name end)

		local lines = { colour(DIM, ("%d installed, %d off%s"):format(#installed, #off,
			Registry.Packs.Ready and "" or " (still loading)")) }
		for _, pack in ipairs(installed) do
			table.insert(lines, colour(ON, "  ON   " .. pack.name)
				.. colour(DIM, ("  [%s]%s"):format(pack.source, pack.version and ("  v" .. tostring(pack.version)) or "")))
			local function detail(label, list, hexColour)
				if #list > 0 then
					table.insert(lines, colour(hexColour or DIM, "         " .. label .. table.concat(list, ", ")))
				end
			end
			detail("", pack.classes)
			detail("maps: ", pack.maps)
			detail("vehicles: ", pack.vehicles)
			detail("systems: ", pack.systems)
			detail("NPC kinds: ", pack.npcs)
			detail("NPC behaviours: ", pack.behaviors or {})
			detail("no world model: ", pack.missingModels, WARN)
		end
		for _, entry in ipairs(off) do
			table.insert(lines, colour(OFF, "  OFF  " .. entry.name)
				.. colour(DIM, ("  [%s]%s   pack_load %s"):format(entry.within and "in " .. entry.within or "local",
					entry.meta.Version and ("  v" .. tostring(entry.meta.Version)) or "", entry.name)))
			local suits, short = Version.Suits(entry.meta.Glacier)
			if not suits then table.insert(lines, colour(WARN, "         " .. short)) end
		end
		reply(ctx, table.concat(lines, "\n"), false, true)
		return true
	end,
})

-- A REPO PACK THAT IS OFF, installed by its name with its systems started
-- (HubServer, for a match that has it on): true -- also when it is in
-- already -- or false and why.
function Registry.Packs.Install(name)
	if installedNamed(name) then return true end
	local wanted = tostring(name):lower()
	local entry = available[wanted]
	if not entry then return false, ("there is no pack called %s"):format(tostring(name)) end
	local ok, result = pcall(bringIn, entry.root, "local")
	if not ok then return false, ("%s failed to install: %s"):format(entry.name, tostring(result)) end
	available[wanted] = nil
	startSystems()
	return true
end

-- Server-side, so only an elevated admin reaches it (Glacier1 gates every
-- forwarded console line). Not CHEAT: installing content is not a cheat, and
-- what can be installed is already limited to what the game's owner owns.
Config.Command("pack_load", {
	args = { "string" },
	flag = FCVAR.REPLICATED,
	help = "install a content pack now: a repo pack that is off, by name, or one on Roblox by asset ID",
	run = function(ctx, id)
		local pack, err
		-- A name, typed short: the nearest pack there is, installed or not
		-- (Config.Match). An asset ID is a number and is taken as one.
		local wanted = tostring(id):lower()
		if not tonumber(id) then
			local names = {}
			for _, e in pairs(available) do table.insert(names, e.name) end
			for _, already in ipairs(installed) do table.insert(names, already.name) end
			for _, several in pairs(ofGames) do table.insert(names, several.name) end
			local match, why = Config.Match(tostring(id), names, "pack")
			if not match then return false, why .. " (pack_list shows them)" end
			wanted = match:lower()
		end
		local entry = available[wanted]
		local several = not entry and ofGames[wanted]
		if several then
			return false, ("%s is a pack of games: pack_load %s"):format(several.name, table.concat(several.games, ", or "))
		end
		if entry and installedNamed(entry.name) then
			return false, ("%s is already installed (%s)"):format(entry.name, installedNamed(entry.name).source)
		end
		if entry then
			local ok, result = pcall(bringIn, entry.root, "local")
			if not ok then return false, ("%s failed to install: %s"):format(entry.name, tostring(result)) end
			available[wanted] = nil
			pack = result
		else
			for _, already in ipairs(installed) do
				if already.name:lower() == wanted then
					return false, ("%s is already installed"):format(already.name)
				end
			end
			if not tonumber(id) then
				return false, ("no pack called %s -- pack_list shows them"):format(tostring(id))
			end
			local _, first
			pack, err, _, first = loadAsset(id)
			if pack and pack.games then
				reply(ctx, ("[Packs] %s is here, a pack of games: %s"):format(pack.name, table.concat(pack.games, ", ")))
				if not first then return true end
				pack = first
			end
		end
		if not pack then return false, err end
		-- Installed after boot, so its systems start now rather than never.
		-- (startSystems skips any already running.)
		startSystems()
		reply(ctx, ("[Packs] installed %s: %d weapons/items, %d maps, %d vehicles, %d systems, %d assets, %d NPC kinds")
			:format(pack.name, #pack.classes, #pack.maps, #pack.vehicles, #pack.systems, #pack.assets, #pack.npcs))

		-- A pack that brings systems changes how play works, and those
		-- systems set a player up when they SPAWN -- needs, an empty bag, the
		-- hotbar's new shape. Everyone already playing is respawned, once the
		-- systems have had a moment to start on the server and the clients
		-- (sv_pack_respawn 0 leaves them be). The dead are left to the join
		-- screen as they were.
		if #pack.systems > 0 and Config.Get("sv_pack_respawn") ~= false then
			reply(ctx, "[Packs] respawning everyone playing, so the new systems start them fresh")
			task.delay(2, function()
				for _, plr in ipairs(game:GetService("Players"):GetPlayers()) do
					if Glacier.IsAlive(plr) then
						local ok, why = Glacier.Respawn(plr)
						if not ok then
							warn(("[Packs] could not respawn %s after %s: %s"):format(plr.Name, pack.name, tostring(why)))
						end
					end
				end
			end)
		end
		return true
	end,
})
