-- ModuleScript: Tycoon/Read -- a plot, read off its parts: what its tags say
-- (Tycoon/MapTags) as the tables the rules work with (Rules). The server reads
-- a plot with it and so does Glacier Dev Tools. Plain Lua 5.1.

local CollectionService = game:GetService("CollectionService")

local Rules = require(script.Parent:WaitForChild("Rules"))

local Read = {}

local function xyz(v) return { x = v.X, y = v.Y, z = v.Z } end
Read.Point = xyz

-- A part's box, or a model's.
function Read.Box(inst)
	local cf, size
	if inst:IsA("Model") then
		cf, size = inst:GetBoundingBox()
	else
		cf, size = inst.CFrame, inst.Size
	end
	return { at = xyz(cf.Position), size = xyz(size), right = xyz(cf.RightVector), up = xyz(cf.UpVector), back = xyz(cf.LookVector * -1) }
end

local function solid(inst) return inst:IsA("BasePart") or inst:IsA("Model") end

-- What in the plot has this tag, by name. (`only`: a table of what counts, for the
-- server: what is put away has no place yet.)
function Read.Tagged(plot, tag, only)
	local out = {}
	for _, inst in ipairs(CollectionService:GetTagged(tag)) do
		if solid(inst) and inst:IsDescendantOf(plot) and (not only or only(inst)) then table.insert(out, inst) end
	end
	table.sort(out, function(a, b) return a.Name < b.Name end)
	return out
end

local function num(inst, name, default)
	local v = tonumber(inst:GetAttribute(name))
	return v and v == v and v or default
end

function Read.Button(inst)
	local buys = Rules.Names(inst:GetAttribute("Buys"))
	local label = inst:GetAttribute("Label")
	return {
		inst = inst, name = inst.Name, buys = buys, after = Rules.Names(inst:GetAttribute("After")), price = Rules.Price(inst:GetAttribute("Price")),
		label = type(label) == "string" and label ~= "" and string.upper(label) or Rules.Label(buys[1] or inst.Name),
	}
end

function Read.Buttons(plot)
	local out = {}
	for _, inst in ipairs(Read.Tagged(plot, "tycoon_button")) do table.insert(out, Read.Button(inst)) end
	table.sort(out, function(a, b)
		if a.price ~= b.price then return a.price < b.price end
		return a.name < b.name
	end)
	return out
end

-- THE THINGS its buttons buy, by name: { [name] = { inst, ... } }. Whatever in the plot
-- has the name, but for the buttons.
function Read.Things(plot, buttons)
	local want, button = {}, {}
	for _, b in ipairs(buttons) do
		button[b.inst] = true
		for _, name in ipairs(b.buys) do want[name] = true end
	end
	local out = {}
	for _, inst in ipairs(plot:GetDescendants()) do
		if want[inst.Name] and not button[inst] then
			out[inst.Name] = out[inst.Name] or {}
			table.insert(out[inst.Name], inst)
		end
	end
	return out
end

-- THE LINES: the way of each dropper's blocks as the plot is: { { inst, every, size, way } }.
function Read.Lines(plot, only)
	local belts, ups, ends = {}, {}, {}
	for _, inst in ipairs(Read.Tagged(plot, "tycoon_conveyor", only)) do
		table.insert(belts, { inst = inst, box = Read.Box(inst), speed = num(inst, "Speed", Rules.BELT) })
	end
	for _, inst in ipairs(Read.Tagged(plot, "tycoon_upgrader", only)) do
		table.insert(ups, { inst = inst, box = Read.Box(inst), times = num(inst, "Times", 1), adds = num(inst, "Adds", 0) })
	end
	for _, inst in ipairs(Read.Tagged(plot, "tycoon_collector", only)) do table.insert(ends, { inst = inst, box = Read.Box(inst) }) end
	local out = {}
	for _, inst in ipairs(Read.Tagged(plot, "tycoon_dropper", only)) do
		local size = math.max(num(inst, "BlockSize", 1.2), 0.2)
		local way = Rules.Way({ box = Read.Box(inst), value = num(inst, "Value", Rules.VALUE) }, belts, ups, ends, size)
		table.insert(out, { inst = inst, every = math.max(num(inst, "Every", Rules.EVERY), 0.1), size = size, way = way })
	end
	return out
end

function Read.Income(lines)
	local ways = {}
	for _, l in ipairs(lines) do table.insert(ways, { ends = l.way.ends, value = l.way.value, every = l.every }) end
	return Rules.Income(ways)
end

return Read
