-- ModuleScript: Tags
--
-- Putting tags on the selection and taking them off. A tag the registry
-- knows brings its attributes' defaults with it when it goes on -- a loot box
-- tagged is a loot box with a loot table, not one waiting to be finished.

local CollectionService = game:GetService("CollectionService")

local History = require(script.Parent.History)
local Registry = require(script.Parent.Registry)

local Tags = {}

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

-- The ones in `selected` that carry it.
function Tags.Carriers(name, selected)
	local out = {}
	for _, inst in ipairs(selected) do
		if CollectionService:HasTag(inst, name) then table.insert(out, inst) end
	end
	return out
end

local function applyDefaults(inst, def)
	if not def then return end
	for _, attr in ipairs(def.attributes) do
		if attr.default ~= nil and inst:GetAttribute(attr.name) == nil then
			inst:SetAttribute(attr.name, attr.default)
		end
	end
end

-- All of them have it: take it off all. Otherwise: put it on all, with its
-- attributes' defaults where they are not set yet. Returns ok, err, and a
-- note when some of the selection is not what the tag works on.
function Tags.Toggle(name, selected)
	if #selected == 0 then return false, "select something first" end
	local remove = Tags.State(name, selected) == "all"
	local def = Registry.Find(name)
	local ok, err = History.Record((remove and "Remove tag " or "Add tag ") .. name, function()
		for _, inst in ipairs(selected) do
			if remove then
				CollectionService:RemoveTag(inst, name)
			else
				CollectionService:AddTag(inst, name)
				applyDefaults(inst, def)
			end
		end
	end)
	if ok and not remove and def and def.classes then
		local misfits = 0
		for _, inst in ipairs(selected) do
			if not Registry.Fits(def, inst) then misfits = misfits + 1 end
		end
		if misfits > 0 then
			return false, ("tagged, but %s only works on %s -- %d of these is not one")
				:format(name, table.concat(def.classes, " or "), misfits)
		end
	end
	return ok, err
end

function Tags.Add(name, selected)
	name = string.match(name or "", "^%s*(.-)%s*$")
	if name == "" then return false, "type a tag name" end
	if #selected == 0 then return false, "select something first" end
	local def = Registry.Find(name)
	return History.Record("Add tag " .. name, function()
		for _, inst in ipairs(selected) do
			CollectionService:AddTag(inst, name)
			applyDefaults(inst, def)
		end
	end)
end

-- Tags on the selection that no list describes, so they can be seen and
-- taken off too.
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
