-- ModuleScript: Tags
--
-- The tag toggles. What tags exist and what they mean comes from the engine
-- (ReplicatedStorage.MapTags), so a system that reads a new tag only has to
-- add it there. FALLBACK is for a place without that module.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local CollectionService = game:GetService("CollectionService")
local Teams = game:GetService("Teams")

local History = require(script.Parent.History)

local Tags = {}

local FALLBACK = {
	{ name = "spawn_any", label = "Spawn (any team)", help = "A spawn point every team may use." },
	{ name = "spawn_*", label = "Spawn", help = "Only this team spawns here." },
	{ name = "slope", label = "Clip brush", help = "Flush collision on a wedge's slope." },
	{ name = "Ladder", label = "Ladder", help = "A climbable volume." },
	{ name = "GlacierUse", label = "Usable (+use)", help = "Shows a use prompt." },
}

function Tags.Registry()
	local module = ReplicatedStorage:FindFirstChild("MapTags")
	if module and module:IsA("ModuleScript") then
		local ok, list = pcall(require, module)
		if ok and type(list) == "table" then return list end
	end
	return FALLBACK
end

-- Concrete rows. A family ("spawn_*") becomes one row per team the place
-- has, plus any member already used somewhere. Returns the rows and a set of
-- their names.
function Tags.Rows()
	local rows, known = {}, {}

	local function add(name, label, help)
		if known[name] then return end
		known[name] = true
		table.insert(rows, { name = name, label = label, help = help })
	end

	for _, entry in ipairs(Tags.Registry()) do
		local prefix = string.match(entry.name, "^(.-)%*$")
		if prefix then
			local names = {}
			for _, team in ipairs(Teams:GetTeams()) do
				names[prefix .. team.Name] = true
			end
			for _, tag in ipairs(CollectionService:GetAllTags()) do
				if string.sub(tag, 1, #prefix) == prefix then names[tag] = true end
			end
			local sorted = {}
			for name in pairs(names) do table.insert(sorted, name) end
			table.sort(sorted)
			for _, name in ipairs(sorted) do
				add(name, ("%s: %s"):format(entry.label, string.sub(name, #prefix + 1)), entry.help)
			end
		else
			add(entry.name, entry.label, entry.help)
		end
	end

	return rows, known
end

-- "all", "some" or "none" of the selection carry the tag.
function Tags.State(name, selected)
	local count = 0
	for _, inst in ipairs(selected) do
		if CollectionService:HasTag(inst, name) then count = count + 1 end
	end
	if count == 0 then return "none" end
	if count == #selected then return "all" end
	return "some"
end

-- All of them have it: take it off all. Otherwise: put it on all.
function Tags.Toggle(name, selected)
	if #selected == 0 then return false, "select something first" end
	local remove = Tags.State(name, selected) == "all"
	return History.Record((remove and "Remove tag " or "Add tag ") .. name, function()
		for _, inst in ipairs(selected) do
			if remove then
				CollectionService:RemoveTag(inst, name)
			else
				CollectionService:AddTag(inst, name)
			end
		end
	end)
end

function Tags.Add(name, selected)
	name = string.match(name or "", "^%s*(.-)%s*$")
	if name == "" then return false, "type a tag name" end
	if #selected == 0 then return false, "select something first" end
	return History.Record("Add tag " .. name, function()
		for _, inst in ipairs(selected) do
			CollectionService:AddTag(inst, name)
		end
	end)
end

-- Tags on the selection that the registry does not list, so they can be seen
-- and taken off too.
function Tags.Others(selected, known)
	local set = {}
	for _, inst in ipairs(selected) do
		for _, tag in ipairs(CollectionService:GetTags(inst)) do
			if not known[tag] then set[tag] = true end
		end
	end
	local out = {}
	for tag in pairs(set) do table.insert(out, tag) end
	table.sort(out)
	return out
end

return Tags
