-- ModuleScript: Attributes
--
-- Reading, checking and setting the attributes a tag reads, as the tag's
-- definition describes them (Registry): typed, and held to their allowed
-- values. Studio's Properties panel edits attributes too; what this adds is
-- knowing which ones a tag wants, what goes in them, and what each does.

local CollectionService = game:GetService("CollectionService")

local History = require(script.Parent.History)

local Attributes = {}

-- Across several things: the value when they agree (or nil), whether they
-- disagree, and how many have none.
function Attributes.Read(insts, name)
	local value, mixed, missing = nil, false, 0
	local first = true
	for _, inst in ipairs(insts) do
		local v = inst:GetAttribute(name)
		if v == nil then missing = missing + 1 end
		if first then
			value = v
			first = false
		elseif v ~= value then
			mixed = true
		end
	end
	if mixed then value = nil end
	return value, mixed, missing
end

-- Text typed into a box, as the value the attribute takes: ok, value (nil to
-- clear it) or false, why.
function Attributes.Parse(attr, text)
	text = string.match(text or "", "^%s*(.-)%s*$")
	if text == "" then
		if attr.required then return false, attr.name .. " is needed -- it cannot be left empty" end
		return true, nil
	end
	if attr.type == "number" then
		local n = tonumber(text)
		if not n then return false, attr.name .. " is a number" end
		return true, n
	end
	if attr.type == "vector" then
		local x, y, z = string.match(text, "^(%-?[%d%.]+)[%s,]+(%-?[%d%.]+)[%s,]+(%-?[%d%.]+)$")
		if not (x and tonumber(x) and tonumber(y) and tonumber(z)) then
			return false, attr.name .. " is three numbers: x, y, z"
		end
		return true, Vector3.new(tonumber(x), tonumber(y), tonumber(z))
	end
	if attr.type == "color" then
		local hex = string.match(text, "^#?(%x%x%x%x%x%x)$")
		if hex then return true, Color3.fromHex(hex) end
		local r, g, b = string.match(text, "^(%d+)[%s,]+(%d+)[%s,]+(%d+)$")
		r, g, b = tonumber(r), tonumber(g), tonumber(b)
		if not (r and g and b) or math.max(r, g, b) > 255 then
			return false, attr.name .. " is a colour: red, green, blue (0 to 255 each) or #ff8800"
		end
		return true, Color3.fromRGB(r, g, b)
	end
	if attr.type == "boolean" then
		local lower = string.lower(text)
		if lower == "true" or lower == "1" or lower == "yes" then return true, true end
		if lower == "false" or lower == "0" or lower == "no" then return true, false end
		return false, attr.name .. " is true or false"
	end
	if attr.options then
		for _, option in ipairs(attr.options) do
			if string.lower(tostring(option)) == string.lower(text) then return true, option end
		end
		return false, ("%s is one of: %s"):format(attr.name, table.concat(attr.options, ", "))
	end
	return true, text
end

-- A value as the box shows it, and Parse reads it.
function Attributes.Show(attr, value)
	if attr.type == "color" and typeof(value) == "Color3" then
		return ("%d, %d, %d"):format(math.floor(value.R * 255 + 0.5), math.floor(value.G * 255 + 0.5), math.floor(value.B * 255 + 0.5))
	end
	return tostring(value)
end

function Attributes.Set(insts, name, value)
	if #insts == 0 then return false, "nothing to set it on" end
	return History.Record(("Set %s"):format(name), function()
		for _, inst in ipairs(insts) do inst:SetAttribute(name, value) end
	end)
end

local function typeName(attr)
	if attr.type == "number" or attr.type == "boolean" then return attr.type end
	if attr.type == "vector" then return "Vector3" end
	if attr.type == "color" then return "Color3" end
	return "string"
end

-- A link attribute's value (MapTags `link`) as the names it holds, in order.
function Attributes.LinkNames(attr, value)
	local out = {}
	if type(value) ~= "string" then return out end
	local pattern = attr.list and "[^,]+" or ".+"
	for name in string.gmatch(value, pattern) do
		name = string.match(name, "^%s*(.-)%s*$")
		if name ~= "" then table.insert(out, name) end
	end
	return out
end

-- The things in the map a link attribute can name: [name] = { inst, ... }.
function Attributes.LinkTargets(attr)
	local byName = {}
	for _, inst in ipairs(CollectionService:GetTagged(attr.link)) do
		if inst:IsDescendantOf(workspace) and not inst:IsDescendantOf(workspace.CurrentCamera) then
			byName[inst.Name] = byName[inst.Name] or {}
			table.insert(byName[inst.Name], inst)
		end
	end
	return byName
end

-- What is wrong with one thing's attributes for this tag, as sentences, and
-- whether any of it is an error (a required one missing) rather than a slip.
function Attributes.Problems(def, inst)
	local out, serious = {}, false
	for _, attr in ipairs(def.attributes) do
		local v = inst:GetAttribute(attr.name)
		if v == nil then
			if attr.required then
				serious = true
				table.insert(out, ("needs %s"):format(attr.name))
			end
		elseif typeof(v) ~= typeName(attr) then
			table.insert(out, ("%s should be a %s, not a %s"):format(attr.name, typeName(attr), typeof(v)))
		elseif attr.options then
			local found = false
			for _, option in ipairs(attr.options) do
				if option == v then found = true end
			end
			if not found then
				table.insert(out, ("%s is %q, not one of %s"):format(attr.name, tostring(v), table.concat(attr.options, ", ")))
			end
		elseif attr.link then
			local targets = Attributes.LinkTargets(attr)
			for _, name in ipairs(Attributes.LinkNames(attr, v)) do
				if not targets[name] then
					table.insert(out, ("%s names %q, but nothing tagged %s is called that%s"):format(
						attr.name, name, attr.link, attr.nearest and " -- the nearest is used" or ""))
				end
			end
		end
	end
	return out, serious
end

return Attributes
