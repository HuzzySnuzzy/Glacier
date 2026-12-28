-- ModuleScript: Tycoon/Read -- a plot, read off its parts: what its tags say
-- (Tycoon/MapTags) as the tables the rules work with (Rules). The server reads
-- a plot with it and so does Glacier Dev Tools. Plain Lua 5.1.

local CollectionService = game:GetService("CollectionService")

local Rules = require(script.Parent:WaitForChild("Rules"))
local Ice = require(script.Parent:WaitForChild("Ice"))
local Growth = require(script.Parent:WaitForChild("Growth"))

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
		times = math.max(num(inst, "Rebirths", 0), 0),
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

-- THE LINES: the way of each dropper's blocks as the plot is: { { inst, every, size, way, tier,
-- drone } }. One that a drone feeds (Drone, a kind of ice) drops pieces of that, one that
-- bores for it (Ore) makes them itself; either is worth what those are when it says nothing
-- else. drone: it is fetched from somewhere, by something that flies.
function Read.Lines(plot, only)
	local belts, ups, ends = works(plot, only)
	local out = {}
	for _, inst in ipairs(Read.Tagged(plot, "tycoon_dropper", only)) do
		local drone, ore = inst:GetAttribute("Drone"), inst:GetAttribute("Ore")
		drone = type(drone) == "string" and drone ~= "" and drone or nil
		local tier = drone and Ice.Tier(drone) or type(ore) == "string" and ore ~= "" and Ice.Tier(ore) or nil
		local size = math.max(num(inst, "BlockSize", tier and Ice.SIZE or 1.2), 0.2)
		local way = Rules.Way({ box = Read.Box(inst), value = num(inst, "Value", tier and Ice.Of(tier).value or Rules.VALUE) }, belts, ups, ends, size)
		table.insert(out, { inst = inst, every = math.max(num(inst, "Every", Rules.EVERY), 0.1), size = size, way = way, tier = tier, drone = drone ~= nil })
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
local PERKS = { "Pick", "Power", "Carry", "Sled", "Melt", "Speed", "Feed", "Sells", "Item" }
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

-- area: the place it is, by its key (Goals, outposts); times: rebirths before anybody can
-- mine there.
local function word(inst, name)
	local v = inst:GetAttribute(name)
	return type(v) == "string" and v ~= "" and v or nil
end
function Read.Zone(inst)
	local box = Read.Box(inst)
	return { inst = inst, box = box, melt = math.max(num(inst, "Melt", 1), 0), label = word(inst, "Label"), area = word(inst, "Area"),
		times = math.max(num(inst, "Rebirths", 0), 0), big = box.size.x * box.size.y * box.size.z }
end

-- The smallest zone a point is in (`zones` the smallest first); nil: out in the open.
function Read.ZoneAt(zones, p)
	for _, z in ipairs(zones) do
		if Rules.Within(z.box, p) then return z end
	end
	return nil
end

-- THINGS OUT IN THE WORLD: relics (tycoon_relic: Number, Label), boards to build an outpost
-- at (tycoon_post: Area, Label, Price), gates that open after so many rebirths (tycoon_gate).
function Read.Relic(inst)
	return { inst = inst, at = Read.Box(inst).at, number = math.floor(num(inst, "Number", 0)), label = word(inst, "Label") or "RELIC" }
end
function Read.Post(inst)
	local pad = inst:FindFirstChild("Pad", true) or inst
	return { inst = inst, box = Read.Box(pad), at = Read.Box(inst).at, area = word(inst, "Area") or inst.Name, label = word(inst, "Label") or "OUTPOST",
		price = Rules.Price(inst:GetAttribute("Price")) }
end
function Read.Gate(inst)
	return { inst = inst, box = Read.Box(inst), times = math.max(num(inst, "Rebirths", 1), 0), area = word(inst, "Area"), label = word(inst, "Label") or "GATE" }
end

-- WHAT THERE IS TO MINE on a map: { nodes, zones }, for ByHand.
function Read.Ice(map)
	local out = { nodes = {}, zones = {} }
	for _, inst in ipairs(Read.Tagged(map, "tycoon_ice")) do table.insert(out.nodes, Read.Node(inst)) end
	for _, inst in ipairs(Read.Tagged(map, "tycoon_zone")) do table.insert(out.zones, Read.Zone(inst)) end
	table.sort(out.zones, function(a, b) return a.big < b.big end)
	return out
end

-- How far every kind of ice is from a hopper, the nearest first, and what it is like there.
-- (Worked out once for each hopper: the plot's checks ask again with everything bought.)
local function distances(ice, hopper)
	ice.from = ice.from or {}
	local known = ice.from[hopper.inst]
	if known then return known end
	known = {}
	for _, n in ipairs(ice.nodes) do
		if not n.only then
			if n.zone == nil then n.zone = Read.ZoneAt(ice.zones, n) or false end
			local list = known[n.node.tier] or {}
			known[n.node.tier] = list
			table.insert(list, { far = math.sqrt((n.x - hopper.box.at.x) ^ 2 + (n.z - hopper.box.at.z) ^ 2),
				melt = n.zone and n.zone.melt or 1, times = n.zone and n.zone.times or 0 })
		end
	end
	for _, list in pairs(known) do table.sort(list, function(a, b) return a.far < b.far end) end
	ice.from[hopper.inst] = known
	return known
end

-- WHAT ITS OWNER EARNS BY HAND, dollars a second, with what is there: the best ice their
-- pick breaks, the nearest of it, run home on what they have and through the machines
-- there are; by somebody who takes their time over it. Also which ice that is.
-- (Not what a blizzard brings: nobody can count on that.) `state`: how far they have grown
-- (Growth); without it, somebody new, for whom nothing is shut.
function Read.ByHand(plot, only, ice, state)
	local hopper = Read.Hoppers(plot, only)[1]
	if not hopper or hopper.way.ends ~= "paid" then return 0, nil end
	local perks = Read.Perks(plot, only)
	if state then perks = Growth.Perks(perks, state) end
	return Read.Hand(perks, distances(ice, hopper), hopper.way.met, state)
end

function Read.Hand(perks, known, met, state)
	local best, what = 0, nil
	for _, tier in ipairs(Ice.ORDER) do
		local far = {}
		for _, f in ipairs(known[tier] or {}) do
			if not state or f.times <= state.times then table.insert(far, f) end
		end
		-- (Several, as they take one down and go on to the next.)
		local of = math.min(tier == "common" and 3 or 6, #far)
		if of > 0 then
			local sum = 0
			for i = 1, of do sum = sum + far[i].far end
			local e = Ice.Earns(tier, perks, sum / of, met, 20, 1.25, far[1].melt) * 0.7
			if e > best then best, what = e, tier end
		end
	end
	return best * perks.sells * (state and Growth.Value(state) or 1), what
end

function Read.Income(lines)
	local ways = {}
	for _, l in ipairs(lines) do table.insert(ways, { ends = l.way.ends, value = l.way.value, every = l.every }) end
	return Rules.Income(ways)
end

return Read
