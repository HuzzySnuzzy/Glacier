-- ModuleScript: ReplicatedStorage/GlacierModules/ShopRules
-- THE SHOP'S RULES, in plain Lua (tools/test_shop.lua): what may be sold for Robux, and
-- when a purchase is done with. (Glacier.Shop; ShopServer; Player/ShopMenu.)
--
--   { key = "double", kind = "pass", id = 0, name = "2x Cash", desc = "...", icon = "..." }
--
-- key     what your pack calls it: Glacier.HasPass(plr, "double"), OnBought("crate")
-- kind    "pass": bought once, theirs for good. "product": bought as often as they like
-- id      the pass's or the product's id (Creator Hub > your game > Monetization). At 0
--         nobody can see it but the developer, who is told what is missing
--
-- Say what it is and what they get: nothing sold here is a chance at something. (A pack
-- that sells by luck does it somewhere else: `random` is refused.)

local ShopRules = {}

local KINDS = { pass = true, product = true }

-- The items of a list that can be used, and what is wrong with the others.
function ShopRules.Read(list)
	local out, wrong, had, ids = {}, {}, {}, {}
	for i, it in ipairs(type(list) == "table" and list or {}) do
		local at = "item " .. i
		if type(it) ~= "table" then
			table.insert(wrong, at .. " is not a table")
		else
			if type(it.key) == "string" then at = it.key end
			local id = tonumber(it.id) or 0
			if type(it.key) ~= "string" or not string.find(it.key, "^[%a][%w_]*$") or #it.key > 40 then
				table.insert(wrong, at .. ": key is letters, figures and _, a letter first")
			elseif had[it.key] then
				table.insert(wrong, at .. " is there twice")
			elseif not KINDS[it.kind] then
				table.insert(wrong, at .. ': kind is "pass" or "product"')
			elseif it.random then
				table.insert(wrong, at .. " leaves to chance what is paid for: say what they get")
			elseif id ~= math.floor(id) or id < 0 then
				table.insert(wrong, at .. ": id is a number from the Creator Hub")
			elseif id > 0 and ids[it.kind .. id] then
				table.insert(wrong, at .. " has the id of " .. ids[it.kind .. id])
			else
				had[it.key] = true
				if id > 0 then ids[it.kind .. id] = it.key end
				table.insert(out, { key = it.key, kind = it.kind, id = id, name = tostring(it.name or it.key), desc = tostring(it.desc or ""), icon = it.icon, order = i, extra = it.extra })
			end
		end
	end
	return out, wrong
end

function ShopRules.Find(items, key)
	for _, it in ipairs(items) do if it.key == key then return it end end
	return nil
end

function ShopRules.ById(items, kind, id)
	for _, it in ipairs(items) do if it.kind == kind and it.id == id and id > 0 then return it end end
	return nil
end

-- RECEIPTS that have been dealt with are kept in the player's save, the newest last: a
-- purchase Roblox tells of twice is given once.
ShopRules.KEEP = 60

function ShopRules.Had(section, receipt)
	for _, id in ipairs(section.receipts or {}) do if id == receipt then return true end end
	return false
end

function ShopRules.Note(section, receipt)
	section.receipts = section.receipts or {}
	table.insert(section.receipts, receipt)
	while #section.receipts > ShopRules.KEEP do table.remove(section.receipts, 1) end
end

-- What to do about a receipt: "wait" (not now: Roblox asks again), "give" (hand it over,
-- note it, save), "save" (given already, but not saved yet) or "done".
function ShopRules.Deal(o)
	if not o.item or not o.here or not o.section then return "wait" end
	if ShopRules.Had(o.section, o.receipt) then return o.unsaved and "save" or "done" end
	if not o.handler then return "wait" end
	return "give"
end

return ShopRules
