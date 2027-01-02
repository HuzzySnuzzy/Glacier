-- ModuleScript: Check
--
-- WHAT WOULD GO WRONG, found before Play rather than in the output after it.
-- Each finding is { level = "error" | "warn" | "info", text, insts } -- the
-- things to select to see it. Three sweeps:
--
--   PACKS   what PackServer would strip, skip or complain about at install
--           (the same rules), and what would quietly not work: a module
--           with no world model, a heldModel nothing provides, a vehicle
--           vehicle_spawn cannot use
--   MAPS    every map -- the place's, the packs', the open one: one nobody
--           can spawn in, spawns for teams that do not exist, loose parts
--   TAGS    everything in the place carrying a tag the engine or a pack
--           reads: on the wrong kind of thing, or missing an attribute the
--           tag needs, or holding a value it does not take; and meshes
--           walked on (WalkMesh) whose collision fills their doorways in
--   CODE    Behavior modules: a Script where a ModuleScript is needed, one
--           returning nothing, one in something no tag runs it for

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local CollectionService = game:GetService("CollectionService")
local Teams = game:GetService("Teams")

local Registry = require(script.Parent.Registry)
local Attributes = require(script.Parent.Attributes)
local Packs = require(script.Parent.Packs)
local PackTree = require(script.Parent.PackTree)
local Maps = require(script.Parent.Maps)
local CodeIndex = require(script.Parent.CodeIndex)

local Check = {}

local PACK_CHILDREN = PackTree.HOLDS

local function add(out, level, text, insts)
	if insts and typeof(insts) == "Instance" then insts = { insts } end
	table.insert(out, { level = level, text = text, insts = insts })
end

local function sourceOf(module)
	local ok, source = pcall(function() return module.Source end)
	if ok then return source end
	return ""
end

-- What the engine finds at the ReplicatedStorage root by name, and what
-- packs put there as Assets: what a heldModel may name.
local function heldModelsAvailable(packs)
	local set = {}
	local assets = ReplicatedStorage:FindFirstChild("GlacierAssets")
	for _, parent in ipairs({ ReplicatedStorage, assets }) do
		for _, child in ipairs(parent:GetChildren()) do
			if child:IsA("Model") then set[child.Name] = true end
		end
	end
	for _, pack in ipairs(packs) do
		local assets = pack:FindFirstChild("Assets")
		if assets then
			for _, child in ipairs(assets:GetChildren()) do
				if child:IsA("Model") then set[child.Name] = true end
			end
		end
	end
	return set
end

--=====================================================================
-- PACKS
--=====================================================================

local function checkItems(out, pack, kind, owners, held)
	local folder = pack:FindFirstChild(kind)
	if not folder then return end

	-- Anything that is not a module, a module's Model or a folder.
	local function stray(at)
		local modules = {}
		for _, child in ipairs(at:GetChildren()) do
			if child:IsA("ModuleScript") then modules[child.Name] = true end
		end
		for _, child in ipairs(at:GetChildren()) do
			if child:IsA("Folder") then
				stray(child)
			elseif child:IsA("Model") then
				if not modules[child.Name] then
					add(out, "warn", ("%s.%s: the Model %s has no module of its name, so the install ignores it")
						:format(pack.Name, kind, child.Name), child)
				end
			elseif not child:IsA("ModuleScript") then
				add(out, "warn", ("%s.%s: %s %s is ignored -- only modules, their models and folders go here")
					:format(pack.Name, kind, child.ClassName, child.Name), child)
			end
		end
	end
	stray(folder)

	for _, entry in ipairs(Packs.Modules(folder)) do
		local module = entry.module
		local name = module.Name
		local engine = ReplicatedStorage:FindFirstChild(name)
		if engine and not (engine:IsA("Model") or engine:IsA("BasePart")) then
			add(out, "error", ("%s: %s is an engine name (ReplicatedStorage.%s) -- the install skips it; rename it")
				:format(pack.Name, name, name), module)
		end
		if owners[name] then
			add(out, "info", ("%s: %s is also in %s; the later pack's wins"):format(pack.Name, name, owners[name]), module)
		else
			owners[name] = pack.Name
		end
		local source = sourceOf(module)
		if not string.find(source, "return") then
			add(out, "error", ("%s: the module %s returns nothing -- an item is a table"):format(pack.Name, name), module)
		end
		if kind == "Weapons" and not string.find(source, "fireRate") and not string.find(source, "kind%s*=%s*\"weapon\"") then
			add(out, "info", ("%s: weapon %s has no fireRate, so the trigger does nothing (fine for a melee or tool)")
				:format(pack.Name, name), module)
		end
		if not entry.model then
			add(out, "info", ("%s: %s has no world model -- invisible in hand and on the floor (Packs tab: Use selection)")
				:format(pack.Name, name), module)
		end
		local heldModel = string.match(source, "heldModel%s*=%s*\"([^\"]+)\"")
		if heldModel and not held[heldModel] then
			add(out, "warn", ("%s: %s is held as %q, but no pack's Assets (or ReplicatedStorage) has a Model of that name")
				:format(pack.Name, name, heldModel), module)
		end
	end
end

local function checkPack(out, pack, owners, held)
	local games = Packs.Games(pack)
	for _, d in ipairs(pack:GetDescendants()) do
		-- (A game's own, in a pack of games, are said with the game.)
		if d:IsA("Script") and (#games == 0 or CodeIndex.PackRootOf(d) == pack) then   -- LocalScript is a Script
			add(out, "error", ("%s: %s %s is removed at install -- packs carry no scripts that run on their own; make it a ModuleScript in Systems")
				:format(pack.Name, d.ClassName, d:GetFullName()), d)
		end
	end
	for _, child in ipairs(pack:GetChildren()) do
		if not PACK_CHILDREN[child.Name] then
			add(out, "warn", ("%s: %s is ignored -- a pack holds Weapons, Items, Maps, Systems, Vehicles, Gamemodes, Commands, Assets, NPCs, Behaviors, Sounds, Ammo, ArmorSets, Materials, Attachments, Camos, Shop, DevTools, Games, PackInfo and MapTags")
				:format(pack.Name, child.Name), child)
		end
	end
	for _, game_ in ipairs(games) do
		if Packs.Info(game_).name == Packs.Info(pack).name then
			add(out, "error", ("%s: its game %s has the same name as the pack -- to the engine each is a pack, so one of them is left out"):format(pack.Name, game_.Name), game_)
		end
		if #Packs.Games(game_) > 0 then
			add(out, "warn", ("%s: its game %s has Games in it, which are ignored -- games go in the pack's own Games"):format(pack.Name, game_.Name), game_)
		end
	end
	local holder = pack:FindFirstChild("Games")
	if holder and #games == 0 then add(out, "warn", ("%s: there is no game in Games -- each is a folder laid out as a pack"):format(pack.Name), holder) end
	if holder and Packs.Within(pack) == nil and #games > 0 and not pack:FindFirstChild("PackInfo") then
		add(out, "warn", ("%s: it has no PackInfo, so its games say by themselves which Glacier they need"):format(pack.Name), pack)
	end
	local npcs = pack:FindFirstChild("NPCs")
	if npcs then
		for _, child in ipairs(npcs:GetChildren()) do
			if child:IsA("Folder") and child.Name == "Rigs" then
				-- Kinds' own body models (GlacierModules.NPCRig): each checked as the engine will.
				local NPCs = require(script.Parent.NPCs)
				for _, rig in ipairs(child:GetChildren()) do
					if not rig:IsA("Model") then
						add(out, "warn", ("%s: NPCs.Rigs.%s is ignored -- a body model is a Model"):format(pack.Name, rig.Name), rig)
					else
						for _, p in ipairs(NPCs.CheckRig(rig) or {}) do
							add(out, (p.fixable or p.note) and "info" or "error", ("%s: body model %s: %s%s"):format(pack.Name, rig.Name, p.text,
								p.fixable and " (the engine fixes a copy as it spawns; NPCs tab, Put it right, fixes the model)" or ""), rig)
						end
					end
				end
			elseif not child:IsA("Configuration") then
				add(out, "warn", ("%s: NPCs.%s is ignored -- an NPC kind's settings are a Configuration, and body models go in NPCs.Rigs (NPCs tab)")
					:format(pack.Name, child.Name), child)
			end
		end
	end
	local info = pack:FindFirstChild("PackInfo")
	if info and not info:IsA("ModuleScript") then
		add(out, "error", ("%s: PackInfo is a %s, not a ModuleScript"):format(pack.Name, info.ClassName), info)
	elseif info and Packs.Info(pack).broken then
		add(out, "error", ("%s: PackInfo does not load -- it should return { Name, Author, Version, Enabled }"):format(pack.Name), info)
	end
	local short = info and info:IsA("ModuleScript") and Packs.Info(pack).short
	if short then add(out, "error", ("%s: %s -- it will not be installed"):format(pack.Name, short), info) end
	local tags = pack:FindFirstChild("MapTags")
	if tags and not tags:IsA("ModuleScript") then
		add(out, "warn", ("%s: MapTags is a %s, not a ModuleScript -- the tools cannot read it"):format(pack.Name, tags.ClassName), tags)
	end

	-- Its sound keys, by the install's rules (SoundKeys, PACKS' SOUNDS).
	local sounds = pack:FindFirstChild("Sounds")
	if sounds and not sounds:IsA("ModuleScript") then
		add(out, "error", ("%s: Sounds is a %s, not a ModuleScript -- the install ignores it"):format(pack.Name, sounds.ClassName), sounds)
	elseif sounds then
		for _, p in ipairs(CodeIndex.Get().soundProblems or {}) do
			if p.root == pack then
				add(out, "warn", ("%s.Sounds line %d: %s"):format(pack.Name, p.line or 1, p.text), sounds)
			end
		end
	end

	checkItems(out, pack, "Weapons", owners, held)
	checkItems(out, pack, "Items", owners, held)

	local systems = pack:FindFirstChild("Systems")
	if systems then
		for _, child in ipairs(systems:GetChildren()) do
			if not child:IsA("ModuleScript") then
				add(out, "warn", ("%s.Systems: %s %s is ignored -- a system is a ModuleScript returning { Server, Client }")
					:format(pack.Name, child.ClassName, child.Name), child)
			elseif not (string.find(sourceOf(child), "Server") or string.find(sourceOf(child), "Client")) then
				add(out, "warn", ("%s.Systems: %s has no Server or Client half, so it never starts"):format(pack.Name, child.Name), child)
			end
		end
	end

	local vehicles = pack:FindFirstChild("Vehicles")
	if vehicles then
		for _, child in ipairs(vehicles:GetChildren()) do
			if not child:IsA("Model") then
				add(out, "warn", ("%s.Vehicles: %s %s is ignored -- a vehicle is a Model"):format(pack.Name, child.ClassName, child.Name), child)
			elseif not (child.PrimaryPart or child:FindFirstChild("Chassis")) then
				add(out, "warn", ("%s.Vehicles: %s has no PrimaryPart or part named Chassis, so vehicle_spawn cannot use it")
					:format(pack.Name, child.Name), child)
			end
		end
	end

	local assets = pack:FindFirstChild("Assets")
	if assets then
		for _, child in ipairs(assets:GetChildren()) do
			local engine = ReplicatedStorage:FindFirstChild(child.Name)
			if engine and not (engine:IsA("Model") or engine:IsA("BasePart")) then
				add(out, "error", ("%s.Assets: %s is an engine name -- the install skips it"):format(pack.Name, child.Name), child)
			end
		end
	end
end

--=====================================================================
-- MAPS
--=====================================================================

local function checkMap(out, map, where)
	local label = ("map %s (%s)"):format(map.Name, where)
	local spawns, teamSpawns, loose = {}, {}, {}
	local teams = {}
	for _, team in ipairs(Teams:GetTeams()) do teams[team.Name] = true end
	local haveTeams = next(teams) ~= nil

	for _, d in ipairs(map:GetDescendants()) do
		if d:IsA("BasePart") then
			if not d.Anchored then table.insert(loose, d) end
			for _, tag in ipairs(CollectionService:GetTags(d)) do
				if tag == "spawn_any" then
					table.insert(spawns, d)
				elseif string.sub(tag, 1, 6) == "spawn_" then
					table.insert(spawns, d)
					local team = string.sub(tag, 7)
					if haveTeams and not teams[team] then table.insert(teamSpawns, d) end
				end
			end
		end
	end
	if #spawns == 0 then
		add(out, "error", ("%s has no spawn -- tag a part spawn_any (Tag tab) or nobody can play it"):format(label), map)
	end
	if #teamSpawns > 0 then
		add(out, "warn", ("%s: %d spawn(s) for a team this place does not have"):format(label, #teamSpawns), teamSpawns)
	end
	if #loose > 0 then
		add(out, "warn", ("%s: %d part(s) are not anchored and will fall when it loads"):format(label, #loose), loose)
	end
end

--=====================================================================
-- TAGS
--=====================================================================

local function inPlace(inst)
	return inst:IsDescendantOf(game) and not inst:IsDescendantOf(game:GetService("CoreGui"))
end

local function checkTags(out)
	local seen = {}
	local function sweep(tag, def)
		if seen[tag] then return end
		seen[tag] = true
		local misfits, broken, slips = {}, {}, {}
		local firstWhy = nil
		for _, inst in ipairs(CollectionService:GetTagged(tag)) do
			if inPlace(inst) then
				if not Registry.Fits(def, inst) then table.insert(misfits, inst) end
				local problems, serious = Attributes.Problems(def, inst)
				if #problems > 0 then
					if serious then table.insert(broken, inst) else table.insert(slips, inst) end
					if not firstWhy then firstWhy = table.concat(problems, "; ") end
				end
			end
		end
		if #misfits > 0 then
			add(out, "warn", ("%s on %d thing(s) it does not work on -- it wants %s")
				:format(tag, #misfits, table.concat(def.classes, " or ")), misfits)
		end
		if #broken > 0 then
			add(out, "error", ("%s: %d thing(s) missing what the tag needs (%s)"):format(tag, #broken, firstWhy or "?"), broken)
		end
		if #slips > 0 then
			add(out, "warn", ("%s: %d thing(s) with an attribute the tag does not take (%s)"):format(tag, #slips, firstWhy or "?"), slips)
		end
	end
	for _, row in ipairs(Registry.Rows()) do sweep(row.name, row.def) end
	-- Family members in use that no team row covered.
	for _, tag in ipairs(CollectionService:GetAllTags()) do
		local def = Registry.Find(tag)
		if def then sweep(tag, def) end
	end
end

-- MESHES WALKED ON (the tag WalkMesh), by a shape that is not theirs: as a
-- box or a hull a doorway is a wall; Roblox's default is near, but closes
-- small gaps. Walk on mesh (Tag tab), pressed on them, sets it right.
local function checkWalkMeshes(out)
	local filled, near, seen = {}, {}, {}
	local function look(part)
		if seen[part] or not (part:IsA("MeshPart") or part:IsA("PartOperation")) or not part.CanCollide then return end
		seen[part] = true
		local ok, name = pcall(function() return part.CollisionFidelity.Name end)
		if not ok then return end
		if name == "Box" or name == "Hull" then table.insert(filled, part)
		elseif name == "Default" then table.insert(near, part) end
	end
	for _, inst in ipairs(CollectionService:GetTagged("WalkMesh")) do
		if inPlace(inst) then
			look(inst)
			for _, d in ipairs(inst:GetDescendants()) do look(d) end
		end
	end
	if #filled > 0 then
		add(out, "warn", ("WalkMesh: %d mesh(es) collide as a box or a hull, so doorways, arches and hollows in them are solid. Select them and press Walk on mesh (Tag tab) to open them; a plain box or rock is all right as it is")
			:format(#filled), filled)
	end
	if #near > 0 then
		add(out, "info", ("WalkMesh: %d mesh(es) on Roblox's default collision, which is only near their shape: PreciseConvexDecomposition is true to it")
			:format(#near), near)
	end
end

--=====================================================================
-- BEHAVIORS
--=====================================================================
-- A prop's own code (ReplicatedStorage.GlacierModules.PropBehavior): a ModuleScript named
-- Behavior, inside something tagged GlacierUse or Destructible.

local BEHAVIOR_TAGS = { "GlacierUse", "Destructible" }

local function checkBehaviors(out)
	local roots = { workspace, ReplicatedStorage:FindFirstChild("Maps"),
		game:GetService("ServerStorage"):FindFirstChild("Packs") }
	local orphans, wrong, empty = {}, {}, {}
	for _, root in ipairs(roots) do
		if root then
			for _, d in ipairs(root:GetDescendants()) do
				if d.Name == "Behavior" and d.Parent then
					local owner = d.Parent
					local tagged = false
					for _, tag in ipairs(BEHAVIOR_TAGS) do
						if CollectionService:HasTag(owner, tag) then tagged = true end
					end
					if not d:IsA("ModuleScript") then
						if d:IsA("LuaSourceContainer") then table.insert(wrong, d) end
					elseif not tagged then
						table.insert(orphans, d)
					elseif not string.find(sourceOf(d), "return") then
						table.insert(empty, d)
					end
				end
			end
		end
	end
	if #wrong > 0 then
		add(out, "error", ("%d Behavior(s) are Scripts, not ModuleScripts -- the engine only runs a ModuleScript (and a pack strips Scripts)")
			:format(#wrong), wrong)
	end
	if #empty > 0 then
		add(out, "error", ("%d Behavior module(s) return nothing -- a Behavior returns { server = { ... }, client = { ... } }")
			:format(#empty), empty)
	end
	if #orphans > 0 then
		add(out, "warn", ("%d Behavior module(s) sit in something not tagged Usable (GlacierUse) or Destructible, so nothing runs them")
			:format(#orphans), orphans)
	end
end

--=====================================================================

-- The same pack there twice (an old copy, of before it moved into a pack of games, say):
-- the engine installs one of them, and which depends on what is ticked.
function Check.Twice(out, packs)
	local byName = {}
	for _, pack in ipairs(packs) do
		local name = string.lower(Packs.Info(pack).name)
		local other = byName[name]
		local outer = Packs.Within(pack)
		if not other then
			byName[name] = pack
		elseif other ~= outer then   -- (a game called as its own pack is: checkPack)
			add(out, "error", ("%s is there twice: %s and %s. Only one of them is ever installed -- move what you made out of the old one, and delete it")
				:format(Packs.Info(pack).name, other:GetFullName(), pack:GetFullName()), { other, pack })
		end
	end
end

local ORDER = { error = 1, warn = 2, info = 3 }

function Check.Run()
	Registry.Invalidate()
	local out = {}

	local packs = Packs.List()
	local owners, held = {}, heldModelsAvailable(packs)
	for _, pack in ipairs(packs) do checkPack(out, pack, owners, held) end
	Check.Twice(out, packs)

	for _, entry in ipairs(Maps.List()) do checkMap(out, entry.map, entry.where) end
	local open = Maps.Current()
	if open then checkMap(out, open, "open, " .. Maps.Home(open)) end

	checkTags(out)
	checkWalkMeshes(out)
	checkBehaviors(out)

	-- Errors first; within a level, in the order found.
	for i, issue in ipairs(out) do issue.n = i end
	table.sort(out, function(a, b)
		if ORDER[a.level] ~= ORDER[b.level] then return ORDER[a.level] < ORDER[b.level] end
		return a.n < b.n
	end)
	return out
end

function Check.Count(issues)
	local c = { error = 0, warn = 0, info = 0 }
	for _, issue in ipairs(issues) do c[issue.level] = c[issue.level] + 1 end
	return c
end

return Check
