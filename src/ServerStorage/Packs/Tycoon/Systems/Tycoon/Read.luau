-- ModuleScript: Tycoon/Read -- a plot, read off its parts: what its tags say
-- (Tycoon/MapTags) as the tables the rules work with (Rules). The server reads
-- a plot with it and so does Glacier Dev Tools. Plain Lua 5.1.

local CollectionService = game:GetService("CollectionService")

local Rules = require(script.Parent:WaitForChild("Rules"))
local Ice = require(script.Parent:WaitForChild("Ice"))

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

-- WHAT IS ON THE LINES: its belts, its machines, where they are paid for.
local function works(plot, only)
	local belts, ups, ends = {}, {}, {}
	for _, inst in ipairs(Read.Tagged(plot, "tycoon_conveyor", only)) do
		table.insert(belts, { inst = inst, box = Read.Box(inst), speed = num(inst, "Speed", Rules.BELT) })
	end
	for _, inst in ipairs(Read.Tagged(plot, "tycoon_upgrader", only)) do
		table.insert(ups, { inst = inst, box = Read.Box(inst), times = num(inst, "Times", 1), adds = num(inst, "Adds", 0), makes = inst:GetAttribute("Makes") })
	end
	for _, inst in ipairs(Read.Tagged(plot, "tycoon_collector", only)) do table.insert(ends, { inst = inst, box = Read.Box(inst) }) end
	return belts, ups, ends
end

-- THE LINES: the way of each dropper's blocks as the plot is: { { inst, every, size, way, tier } }.
-- One that a drone feeds (Drone, a kind of ice) drops pieces of that, and is worth what
-- those are when it says nothing else.
function Read.Lines(plot, only)
	local belts, ups, ends = works(plot, only)
	local out = {}
	for _, inst in ipairs(Read.Tagged(plot, "tycoon_dropper", only)) do
		local tier = type(inst:GetAttribute("Drone")) == "string" and Ice.Tier(inst:GetAttribute("Drone")) or nil
		local size = math.max(num(inst, "BlockSize", tier and Ice.SIZE or 1.2), 0.2)
		local way = Rules.Way({ box = Read.Box(inst), value = num(inst, "Value", tier and Ice.Of(tier).value or Rules.VALUE) }, belts, ups, ends, size)
		table.insert(out, { inst = inst, every = math.max(num(inst, "Every", Rules.EVERY), 0.1), size = size, way = way, tier = tier })
	end
	return out
end

-- WHERE A LOAD GOES IN: { { inst, box, reach, way } }, the way what drops out of it goes.
function Read.Hoppers(plot, only)
	local belts, ups, ends = works(plot, only)
	local out = {}
	for _, inst in ipairs(Read.Tagged(plot, "tycoon_hopper", only)) do
		local box = Read.Box(inst)
		table.insert(out, { inst = inst, box = box, reach = math.max(num(inst, "Reach", 7), 1), way = Rules.Way({ box = box, value = 1 }, belts, ups, ends, Ice.SIZE) })
	end
	return out
end

-- WHAT ITS OWNER GETS BY WHAT IS THERE (Ice.Perks).
local PERKS = { "Pick", "Power", "Carry", "Sled", "Melt", "Speed", "Feed" }
function Read.Perks(plot, only)
	local list = {}
	for _, inst in ipairs(CollectionService:GetTagged("tycoon_perk")) do
		if inst:IsDescendantOf(plot) and (not only or only(inst)) then
			local a = {}
			for _, name in ipairs(PERKS) do a[name] = inst:GetAttribute(name) end
			table.insert(list, a)
		end
	end
	return Ice.Perks(list), #list
end

-- ON THE MAP, not on a plot: somewhere to mine, and somewhere it melts at its own pace.
function Read.Node(inst)
	local box = Read.Box(inst)
	local tier = Ice.Tier(inst:GetAttribute("Tier"))
	local only = inst:GetAttribute("Blizzard")
	return {
		inst = inst, x = box.at.x, y = box.at.y, z = box.at.z, r = math.max(box.size.x, box.size.z) / 2, high = box.size.y,
		node = Ice.Node(tier, inst:GetAttribute("Chunks"), inst:GetAttribute("Regrow")),
		only = only == true or (only == nil and tier == "mythic"),      -- (there while a blizzard blows)
	}
end

function Read.Zone(inst)
	local box = Read.Box(inst)
	local label = inst:GetAttribute("Label")
	return { inst = inst, box = box, melt = math.max(num(inst, "Melt", 1), 0), label = type(label) == "string" and label ~= "" and label or nil,
		big = box.size.x * box.size.y * box.size.z }
end

-- WHAT THERE IS TO MINE on a map: { nodes, zones }, for ByHand.
function Read.Ice(map)
	local out = { nodes = {}, zones = {} }
	for _, inst in ipairs(Read.Tagged(map, "tycoon_ice")) do table.insert(out.nodes, Read.Node(inst)) end
	for _, inst in ipairs(Read.Tagged(map, "tycoon_zone")) do table.insert(out.zones, Read.Zone(inst)) end
	table.sort(out.zones, function(a, b) return a.big < b.big end)
	return out
end

-- WHAT ITS OWNER EARNS BY HAND, dollars a second, with what is there: the best ice their
-- pick breaks, the nearest of it, run home on what they have and through the machines
-- there are; by somebody who takes their time over it. Also which ice that is.
-- (Not what a blizzard brings: nobody can count on that.)
function Read.ByHand(plot, only, ice)
	local hopper = Read.Hoppers(plot, only)[1]
	if not hopper or hopper.way.ends ~= "paid" then return 0, nil end
	local perks = Read.Perks(plot, only)
	local best, what = 0, nil
	for _, tier in ipairs(Ice.ORDER) do
		local far = {}
		for _, n in ipairs(ice.nodes) do
			if n.node.tier == tier and not n.only then
				local melt = 1
				for _, z in ipairs(ice.zones) do
					if Rules.Within(z.box, n) then melt = z.melt break end
				end
				table.insert(far, { far = math.sqrt((n.x - hopper.box.at.x) ^ 2 + (n.z - hopper.box.at.z) ^ 2), melt = melt })
			end
		end
		table.sort(far, function(a, b) return a.far < b.far end)
		-- (Several, as they take one down and go on to the next.)
		local of = math.min(tier == "common" and 3 or 6, #far)
		if of > 0 then
			local sum = 0
			for i = 1, of do sum = sum + far[i].far end
			local e = Ice.Earns(tier, perks, sum / of, hopper.way.met, 20, 1.25, far[1].melt) * 0.7
			if e > best then best, what = e, tier end
		end
	end
	return best, what
end

function Read.Income(lines)
	local ways = {}
	for _, l in ipairs(lines) do table.insert(ways, { ends = l.way.ends, value = l.way.value, every = l.every }) end
	return Rules.Income(ways)
end

return Read
