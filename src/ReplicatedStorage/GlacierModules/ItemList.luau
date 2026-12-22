-- ModuleScript: ReplicatedStorage.GlacierModules.ItemList
--
-- A LIST OF ITEMS AS A MAPPER TYPES IT, into one the code can count against:
--
--   "Keycard"                    one Keycard
--   "Battery x2, Tape"           two Batteries and a Tape
--   "2 Battery; 3x Wire"         counts in front work too
--
-- Names are item classes or their names, any case ("battery", "Scrap Metal";
-- ItemRegistry). Exactly: a near miss is not quietly taken for some other
-- item -- it is reported as unknown, so a typo in a map shows up. What an
-- interactable needs (UseRequires) and uses up (UseConsumes) are written so
-- (UseServer, Player/Interact).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ItemRegistry = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("ItemRegistry"))

local ItemList = {}

local function trim(s)
	return (s:gsub("^%s+", ""):gsub("%s+$", ""))
end

local function resolve(name)
	return ItemRegistry.Class(name)
end

-- { { class, count, name } } in the order written, and the names that are
-- no item at all.
function ItemList.Parse(text)
	local list, unknown = {}, {}
	if type(text) ~= "string" then return list, unknown end
	for piece in string.gmatch(text, "[^,;]+") do
		local s = trim(piece)
		if s ~= "" then
			local name, count = s:match("^(.-)%s*[xX%*]%s*(%d+)$")
			if not name or name == "" then
				count, name = s:match("^(%d+)%s*[xX%*]?%s+(.+)$")
			end
			if not name or name == "" then name, count = s, "1" end
			name = trim(name)
			count = math.max(1, math.floor(tonumber(count) or 1))
			local class = resolve(name)
			if class then
				table.insert(list, { class = class, count = count, name = ItemList.NameOf(class) })
			else
				table.insert(unknown, name)
			end
		end
	end
	return list, unknown
end

-- What a player reads: the item's own name, else its class.
function ItemList.NameOf(class)
	local stats = ItemRegistry.Stats(class)
	if type(stats) == "table" and type(stats.name) == "string" and stats.name ~= "" then return stats.name end
	return class
end

-- How many of each class, at least, the lists together call for: the larger
-- count where a class is in more than one (an item needed AND used up is
-- needed as many times as it is used up). And the classes in order.
function ItemList.Totals(...)
	local need, order = {}, {}
	for i = 1, select("#", ...) do
		local list = select(i, ...)
		for _, entry in ipairs(list or {}) do
			if not need[entry.class] then table.insert(order, entry.class) end
			need[entry.class] = math.max(need[entry.class] or 0, entry.count)
		end
	end
	return need, order
end

-- "Keycard, Battery x2"
function ItemList.Describe(list)
	local parts = {}
	for _, entry in ipairs(list or {}) do
		local name = entry.name or ItemList.NameOf(entry.class)
		table.insert(parts, entry.count > 1 and ("%s x%d"):format(name, entry.count) or name)
	end
	return table.concat(parts, ", ")
end

return ItemList
