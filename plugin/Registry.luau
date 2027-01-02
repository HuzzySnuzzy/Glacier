-- ModuleScript: Registry
--
-- WHAT TAGS EXIST, and what each needs: the engine's list
-- (ReplicatedStorage.GlacierModules.MapTags) and every pack's own (a `MapTags` module at the
-- top of a pack in ServerStorage.Packs). The format is in the engine's
-- module. Read from a COPY each time it is asked for (at most every couple of
-- seconds): require caches, and a list edited in Studio should show up
-- without reloading the plugin.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")
local CollectionService = game:GetService("CollectionService")
local Teams = game:GetService("Teams")

local PackTree = require(script.Parent.PackTree)

local Registry = {}

Registry.ENGINE = "Engine"

-- For a place without the engine's module.
local FALLBACK = {
	{ name = "spawn_any", label = "Spawn (any team)", help = "A spawn point every team may use.", classes = { "BasePart" } },
	{ name = "spawn_*", label = "Spawn", help = "Only this team spawns here.", classes = { "BasePart" } },
	{ name = "slope", label = "Clip brush", help = "Flush collision on a wedge's slope; the wedge stays as the look (anchored in play if it isn't).", classes = { "WedgePart" } },
	{ name = "Ladder", label = "Ladder", help = "A climbable volume.", classes = { "BasePart" } },
	{ name = "GlacierUse", label = "Usable (+use)", help = "Shows a use prompt." },
}

local CACHE_SECONDS = 2
local cache = nil
local cachedAt = -math.huge

local function readList(module)
	if not (module and module:IsA("ModuleScript")) then return nil end
	local copy = module:Clone()
	local ok, list = pcall(require, copy)
	copy:Destroy()
	if not ok then
		warn(("[Glacier Dev Tools] %s did not load: %s"):format(module:GetFullName(), tostring(list)))
		return nil
	end
	if type(list) ~= "table" then return nil end
	return list
end

local function normalize(entry, group)
	if type(entry) ~= "table" or type(entry.name) ~= "string" then return nil end
	local attributes = {}
	if type(entry.attributes) == "table" then
		for _, a in ipairs(entry.attributes) do
			if type(a) == "table" and type(a.name) == "string" then
				local options = nil
				if type(a.options) == "table" and #a.options > 0 then options = a.options end
				table.insert(attributes, {
					name = a.name,
					type = a.type or "string",
					options = options,
					default = a.default,
					required = a.required == true,
					help = a.help,
					link = type(a.link) == "string" and a.link or nil,
					list = a.list == true,
					nearest = a.nearest == true,
				})
			end
		end
	end
	local classes = nil
	if type(entry.classes) == "table" and #entry.classes > 0 then classes = entry.classes end
	return {
		name = entry.name,
		label = entry.label or entry.name,
		help = entry.help,
		system = entry.system,
		group = group,
		classes = classes,
		attributes = attributes,
		behavior = entry.behavior == true,
	}
end

function Registry.PacksFolder()
	return ServerStorage:FindFirstChild("Packs")
end

-- Every pack, in name order, a pack of games followed by its games (PackTree).
function Registry.Packs()
	return PackTree.Roots(Registry.PacksFolder())
end

-- The pack `inst` is in -- the game, in a pack of games -- or nil.
function Registry.PackOf(inst)
	return PackTree.Of(Registry.PacksFolder(), inst)
end

-- Every definition, families ("spawn_*") left as they are: the engine's
-- first, then each pack's in name order.
function Registry.Definitions()
	if cache and os.clock() - cachedAt < CACHE_SECONDS then return cache end
	local out = {}

	local engine = readList((ReplicatedStorage:FindFirstChild("GlacierModules") or ReplicatedStorage):FindFirstChild("MapTags")) or FALLBACK
	for _, entry in ipairs(engine) do
		local def = normalize(entry, Registry.ENGINE)
		if def then table.insert(out, def) end
	end

	for _, pack in ipairs(Registry.Packs()) do
		local entries = readList(pack:FindFirstChild("MapTags"))
		if entries then
			for _, entry in ipairs(entries) do
				local def = normalize(entry, pack.Name)
				if def then table.insert(out, def) end
			end
		end
	end

	cache = out
	cachedAt = os.clock()
	return out
end

-- Forget the cached lists: after making or editing a MapTags module.
function Registry.Invalidate()
	cache = nil
end

local function familyPrefix(def)
	return string.match(def.name, "^(.-)%*$")
end

-- Concrete rows, { name, label, def }: a family becomes one row per team the
-- place has, plus any member already in use.
function Registry.Rows()
	local rows, seen = {}, {}
	local function add(name, label, def)
		if seen[name] then return end
		seen[name] = true
		table.insert(rows, { name = name, label = label, def = def })
	end
	for _, def in ipairs(Registry.Definitions()) do
		local prefix = familyPrefix(def)
		if prefix then
			local names = {}
			for _, team in ipairs(Teams:GetTeams()) do names[prefix .. team.Name] = true end
			for _, tag in ipairs(CollectionService:GetAllTags()) do
				if string.sub(tag, 1, #prefix) == prefix and not seen[tag] then names[tag] = true end
			end
			local sorted = {}
			for name in pairs(names) do table.insert(sorted, name) end
			table.sort(sorted)
			for _, name in ipairs(sorted) do
				add(name, ("%s: %s"):format(def.label, string.sub(name, #prefix + 1)), def)
			end
		else
			add(def.name, def.label, def)
		end
	end
	return rows
end

-- The definition a concrete tag falls under, or nil. An exact name wins over
-- a family, so spawn_any is never read as a team called "any".
function Registry.Find(tag)
	local family = nil
	for _, def in ipairs(Registry.Definitions()) do
		if def.name == tag then return def end
		local prefix = familyPrefix(def)
		if prefix and not family and string.sub(tag, 1, #prefix) == prefix then family = def end
	end
	return family
end

-- Whether `inst` is something this tag works on.
function Registry.Fits(def, inst)
	if not def.classes then return true end
	for _, class in ipairs(def.classes) do
		if inst:IsA(class) then return true end
	end
	return false
end

return Registry
