-- ModuleScript: ReplicatedStorage.GlacierModules.ArmorSets
--
-- ARMOUR SETS (docs/CLASSES.md): pieces of gear that, ALL worn at once, give
-- a bonus of their own on top of each piece's -- Terraria's set bonus. Wear
-- two of three and you get the two pieces' bonuses and nothing more.
--
-- A pack's `ArmorSets` module (PackServer puts it in
-- ReplicatedStorage.GlacierContent.PackArmorSets, one per pack) returns its sets:
--
--   return {
--       Infiltrator = {
--           name = "Infiltrator",                 -- shown (the key when left out)
--           pieces = { "RogueHood", "InfiltratorJacket", "InfiltratorBoots" },
--           bonuses = { rogue = { stealthStrike = 0.5, stealthRegen = 1 } },
--           description = "Stealth fills twice as fast; strikes hit harder.",
--       },
--   }
--
-- A piece can also name its set itself (`gear = { set = "Infiltrator" }`):
-- a set's pieces are the ones it lists AND every item that says so. Shared:
-- both sides read the same sets.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ItemRegistry = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("ItemRegistry"))

local ArmorSets = {}

ArmorSets.FOLDER = "PackArmorSets"
ArmorSets.Problems = {}   -- [pack] = { text }

local defs = nil          -- [id] = { id, name, pieces = { class }, bonuses, description, pack }
local dirty = true

local function markDirty() dirty = true end

-- Read the packs' modules again on the next look (a pack just installed).
function ArmorSets.Refresh() dirty = true end

local function loadDefs()
	local out = {}
	table.clear(ArmorSets.Problems)
	local root = ReplicatedStorage:FindFirstChild("GlacierContent")
	local folder = (root and root:FindFirstChild(ArmorSets.FOLDER)) or ReplicatedStorage:FindFirstChild(ArmorSets.FOLDER)
	local modules = {}
	if folder then
		for _, m in ipairs(folder:GetChildren()) do
			if m:IsA("ModuleScript") then table.insert(modules, m) end
		end
	end
	table.sort(modules, function(a, b)
		local oa, ob = tonumber(a:GetAttribute("Order")) or 0, tonumber(b:GetAttribute("Order")) or 0
		if oa ~= ob then return oa < ob end
		return a.Name < b.Name
	end)
	for _, m in ipairs(modules) do
		local pack = m:GetAttribute("Pack") or m.Name
		local problems = {}
		ArmorSets.Problems[pack] = problems
		local ok, list = pcall(require, m)
		if not ok then
			table.insert(problems, "does not load: " .. tostring(list))
		elseif type(list) ~= "table" then
			table.insert(problems, "does not return a table of sets")
		else
			for id, raw in pairs(list) do
				if type(id) ~= "string" or type(raw) ~= "table" then
					table.insert(problems, ("%s is not a set (a name = { pieces, bonuses })"):format(tostring(id)))
				elseif out[id] then
					table.insert(problems, ("%s is already %s's set -- left out"):format(id, out[id].pack))
				else
					local pieces = {}
					for _, piece in ipairs(type(raw.pieces) == "table" and raw.pieces or {}) do
						if type(piece) == "string" then table.insert(pieces, piece) end
					end
					out[id] = {
						id = id,
						name = type(raw.name) == "string" and raw.name or id,
						pieces = pieces,
						bonuses = type(raw.bonuses) == "table" and raw.bonuses or {},
						description = type(raw.description) == "string" and raw.description or "",
						pack = pack,
					}
				end
			end
		end
	end
	return out
end

-- Every set, with its pieces resolved to item classes (the listed ones and
-- every item whose gear says `set = <id>`). Items it cannot find stay
-- listed, so a set with a missing piece can never be completed -- and says
-- so in Problems.
function ArmorSets.All()
	if dirty or not defs then
		defs = loadDefs()
		dirty = false
	end
	local all = {}
	for id, def in pairs(defs) do
		local pieces, seen = {}, {}
		for _, piece in ipairs(def.pieces) do
			local class = ItemRegistry.Class(piece) or piece
			if not seen[class] then
				seen[class] = true
				table.insert(pieces, class)
			end
		end
		all[id] = { id = id, name = def.name, pieces = pieces, bonuses = def.bonuses,
			description = def.description, pack = def.pack }
	end
	for class, stats in pairs(ItemRegistry.All()) do
		local gear = type(stats) == "table" and stats.gear
		local id = type(gear) == "table" and gear.set
		if type(id) == "string" then
			local set = all[id]
			if not set then
				set = { id = id, name = id, pieces = {}, bonuses = {}, description = "" }
				all[id] = set
			end
			local known = false
			for _, piece in ipairs(set.pieces) do
				if piece == class then known = true end
			end
			if not known then table.insert(set.pieces, class) end
		end
	end
	for _, set in pairs(all) do table.sort(set.pieces) end
	return all
end

function ArmorSets.Def(id)
	return ArmorSets.All()[id]
end

-- The sets a piece belongs to: { id, ... }.
function ArmorSets.Of(class)
	local out = {}
	for id, set in pairs(ArmorSets.All()) do
		for _, piece in ipairs(set.pieces) do
			if piece == class then
				table.insert(out, id)
				break
			end
		end
	end
	table.sort(out)
	return out
end

-- How much of each set `wornClasses` (a list, or { [slot] = class }) has:
-- { [id] = { have, need, full } } for every set with at least one piece on.
function ArmorSets.Progress(wornClasses)
	local on = {}
	for _, class in pairs(wornClasses or {}) do
		if type(class) == "string" then on[class] = true end
	end
	local out = {}
	for id, set in pairs(ArmorSets.All()) do
		local have = 0
		for _, piece in ipairs(set.pieces) do
			if on[piece] then have += 1 end
		end
		if have > 0 then
			out[id] = { have = have, need = #set.pieces, full = #set.pieces > 0 and have == #set.pieces }
		end
	end
	return out
end

-- The sets that are complete: { id, ... }.
function ArmorSets.Full(wornClasses)
	local out = {}
	for id, p in pairs(ArmorSets.Progress(wornClasses)) do
		if p.full then table.insert(out, id) end
	end
	table.sort(out)
	return out
end

-- Kept up to date as packs install.
task.spawn(function()
	local Content = require(script.Parent:WaitForChild("Content"))
	local folder = Content.WaitFolder(ArmorSets.FOLDER, 60)
	if not folder then return end
	folder.ChildAdded:Connect(markDirty)
	folder.ChildRemoved:Connect(markDirty)
	markDirty()
end)

return ArmorSets
