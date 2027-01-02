-- Script: ShopServer
-- WHAT A PACK SELLS FOR ROBUX: game passes (bought once, theirs for good) and products
-- (as often as they like). docs/PACKS.md, The shop; the rules are GlacierModules/
-- ShopRules, the page Player/ShopMenu.
--
--   Glacier.DefineShop("MyPack", { { key = "double", kind = "pass", id = 123, name = "2x Cash",
--                                    desc = "Everything you sell pays double." }, ... })
--   Glacier.HasPass(plr, "double")           do they have that pass?
--   Glacier.OnBought("double", function(plr, item) end)      a pass: when it is theirs, and
--                                            as they join with it
--   Glacier.OnBought("crate", function(plr, item) return true end)   a product: hand it
--                                            over, and say so. Anything else: not now, and
--                                            Roblox asks again
--
-- A RECEIPT IS DONE WITH only once what it bought is in the player's save: until then
-- Roblox is told "not yet", and asks again, here or in the next server they join. What
-- has been given is noted in the same save, so it is given once.
--
-- ONLY ITS OWN PRODUCTS are heard (MarketplaceService:BindReceiptHandler): a
-- ProcessReceipt of yours goes on for the rest. A pack keeps its list in a module called
-- Shop beside its PackInfo, so that a purchase made just as somebody left is waited for
-- from the server's first moment, whether or not that pack is running yet.

local MarketplaceService = game:GetService("MarketplaceService")
local Players            = game:GetService("Players")
local ReplicatedStorage  = game:GetService("ReplicatedStorage")
local ServerStorage      = game:GetService("ServerStorage")

local Modules   = ReplicatedStorage:WaitForChild("GlacierModules")
local PackTree  = require(Modules:WaitForChild("PackTree"))
local ShopRules = require(Modules:WaitForChild("ShopRules"))
local OnlyFor   = require(Modules:WaitForChild("OnlyFor"))
local Config    = require(Modules:WaitForChild("Config"))
local Glacier   = require(ReplicatedStorage:WaitForChild("Glacier"))
local Registry  = require(script.Parent:WaitForChild("Registry"))

local remote = Glacier.EnsureRemote("GlacierShop", "RemoteEvent")

local SECTION = "shop"
local TRIES = 4
local PATIENCE = 25           -- seconds a receipt waits for the pack that hands it over

local owner, items = nil, {}
local owned = {}             -- [plr] = { [key] = true }
local handlers = {}          -- [key] = { fn, ... }
local unsaved = {}           -- [receipt] = true: given, not written yet
local heard = {}             -- [product id] = true: its receipts come here

local API = {}

local function tell(plr)
	local list = {}
	for _, it in ipairs(items) do
		-- (One with no id yet is for whoever can put one in.)
		if it.id > 0 or OnlyFor.IsDeveloper(plr) then
			table.insert(list, { key = it.key, kind = it.kind, id = it.id, name = it.name, desc = it.desc, icon = it.icon })
		end
	end
	remote:FireClient(plr, "items", list, owned[plr] or {})
end

local function call(key, plr, item)
	local given = false
	for _, fn in ipairs(handlers[key] or {}) do
		local ok, said = pcall(fn, plr, item)
		if not ok then warn(("[Shop] %s: %s"):format(key, tostring(said))) end
		if ok and said == true then given = true end
	end
	return given
end

local function has(plr, item)
	owned[plr] = owned[plr] or {}
	if owned[plr][item.key] or plr.Parent ~= Players then return end
	owned[plr][item.key] = true
	plr:SetAttribute("Pass_" .. item.key, true)
	call(item.key, plr, item)
end

-- Which passes they have: asked of Roblox, a few times when it does not answer.
local function look(plr)
	for _, item in ipairs(table.clone(items)) do
		if item.kind == "pass" and item.id > 0 and plr.UserId > 0 then
			for try = 1, TRIES do
				local ok, mine = pcall(MarketplaceService.UserOwnsGamePassAsync, MarketplaceService, plr.UserId, item.id)
				if ok then
					if mine then has(plr, item) end
					break
				end
				if try == TRIES then warn(("[Shop] whether %s has %s could not be asked: %s"):format(plr.Name, item.key, tostring(mine))) end
				task.wait(try * 2)
			end
			if plr.Parent ~= Players then return end
		end
	end
	tell(plr)
end

local function written(plr)
	local save = Registry.Save
	if not save then return false end
	-- (In Studio with no saving there is nothing to wait for.)
	if save.Status().mode ~= "datastore" then return true end
	return save.SaveNow(plr) == true
end

local function receipt(info)
	local WAIT, DONE = Enum.ReceiptDecision.NotProcessedYet, Enum.ReceiptDecision.Processed
	local plr = Players:GetPlayerByUserId(info.PlayerId)
	if not plr then return WAIT end
	-- (Roblox does not ask again by itself: a pack still starting is waited for.)
	local item, till = nil, os.clock() + PATIENCE
	repeat
		item = ShopRules.ById(items, "product", info.ProductId)
		if item and handlers[item.key] then break end
		task.wait(0.5)
	until os.clock() > till or plr.Parent ~= Players
	local save = plr and Registry.Save and Registry.Save.AwaitPlayer(plr, SECTION, 20) or nil
	local id = tostring(info.PurchaseId)
	local what = ShopRules.Deal({ item = item, here = plr ~= nil and plr.Parent == Players, section = save, receipt = id, unsaved = unsaved[id], handler = item and handlers[item.key] })
	if what == "wait" then return WAIT end
	if what == "give" then
		if not call(item.key, plr, item) then return WAIT end
		ShopRules.Note(save, id)
		unsaved[id] = true
	end
	if what ~= "done" then
		if not written(plr) then return WAIT end
		unsaved[id] = nil
	end
	if what == "give" then remote:FireClient(plr, "bought", item.key) end
	return DONE
end

local function hear(list)
	for _, item in ipairs(list) do
		if item.kind == "product" and item.id > 0 and not heard[item.id] then
			heard[item.id] = true
			local ok, err = pcall(function()
				MarketplaceService:BindReceiptHandler(Enum.ReceiptType.DeveloperProduct, function(info)
					local fine, said = pcall(receipt, info)
					if fine then return said end
					warn("[Shop] a receipt: " .. tostring(said))
					return Enum.ReceiptDecision.NotProcessedYet
				end, { item.id })
			end)
			if not ok then
				heard[item.id] = nil
				warn(("[Shop] %s cannot be sold here: %s"):format(item.key, tostring(err)))
			end
		end
	end
end

function API.Define(name, list)
	if list == nil then
		if owner ~= name then return end
		owner, items = nil, {}
	else
		local read, wrong = ShopRules.Read(list)
		for _, w in ipairs(wrong) do warn(("[Shop] %s: %s"):format(tostring(name), w)) end
		owner, items = name, read
	end
	hear(items)
	for _, plr in ipairs(Players:GetPlayers()) do
		for key in pairs(owned[plr] or {}) do plr:SetAttribute("Pass_" .. key, nil) end
		owned[plr] = {}
		task.spawn(look, plr)
	end
end

function API.Owns(plr, key) return owned[plr] ~= nil and owned[plr][key] == true end

function API.OnBought(key, fn)
	handlers[key] = handlers[key] or {}
	local list = handlers[key]
	table.insert(list, fn)
	local item = ShopRules.Find(items, key)
	if item and item.kind == "pass" then
		for plr, theirs in pairs(owned) do if theirs[key] then task.spawn(fn, plr, item) end end
	end
	return function()
		local i = table.find(list, fn)
		if i then table.remove(list, i) end
		if #list == 0 and handlers[key] == list then handlers[key] = nil end
	end
end

-- As if they had bought it, until they leave (shop_give; a pack's own gift). A pass can
-- be taken back the same way.
function API.Give(plr, key, on)
	local item = ShopRules.Find(items, key)
	if not item then return false, "nothing here is called " .. tostring(key) end
	if item.kind == "product" then return call(key, plr, item), "it could not be given now" end
	if on == false then
		owned[plr] = owned[plr] or {}
		owned[plr][key] = nil
		plr:SetAttribute("Pass_" .. key, nil)
	else
		has(plr, item)
	end
	tell(plr)
	return true
end

function API.Items() return items end

MarketplaceService.PromptGamePassPurchaseFinished:Connect(function(plr, id, bought)
	local item = bought and ShopRules.ById(items, "pass", id)
	if not item then return end
	-- (Asked once more: what Roblox answers is by now what is so.)
	local ok, mine = pcall(MarketplaceService.UserOwnsGamePassAsync, MarketplaceService, plr.UserId, id)
	if ok and not mine then return end
	has(plr, item)
	tell(plr)
	remote:FireClient(plr, "bought", item.key)
end)

local asked = {}
remote.OnServerEvent:Connect(function(plr, op)
	if op ~= "items" then return end
	local now = os.clock()
	if asked[plr] and now - asked[plr] < 1 then return end
	asked[plr] = now
	tell(plr)
end)

Players.PlayerAdded:Connect(look)
Players.PlayerRemoving:Connect(function(plr) owned[plr], asked[plr] = nil, nil end)

Registry.Shop = API

-- Every pack's list, from the start (above).
task.spawn(function()
	for _, pack in ipairs(PackTree.Roots(ServerStorage:FindFirstChild("Packs"))) do
		local module = pack:FindFirstChild("Shop")
		if module and module:IsA("ModuleScript") then
			local ok, list = pcall(require, module)
			if ok then hear((ShopRules.Read(list))) else warn(("[Shop] %s's Shop: %s"):format(pack.Name, tostring(list))) end
		end
	end
end)

Config.Command("shop_give", {
	args = { "string?", "string?", "string?" }, flag = Config.FCVAR.REPLICATED,
	help = "developers: something of the shop's, as if it had been bought: shop_give double [player] [off]; alone, what there is",
	run = function(ctx, key, name, how)
		if ctx.player and not OnlyFor.IsDeveloper(ctx.player) then return false, "only the game's developers may" end
		local names = {}
		for _, it in ipairs(items) do table.insert(names, ("%s (%s%s)"):format(it.key, it.kind, it.id > 0 and "" or ", no id yet")) end
		if not key or key == "" then return true, #names > 0 and table.concat(names, ", ") or "nothing is for sale" end
		if name == "off" then name, how = nil, "off" end
		local plr = ctx.player
		if name then
			plr = nil
			for _, p in ipairs(Players:GetPlayers()) do
				if string.lower(p.Name) == string.lower(name) or string.lower(p.DisplayName) == string.lower(name) then plr = p end
			end
			if not plr then return false, "nobody here is called " .. name end
		elseif not plr then
			return false, "say who: shop_give " .. key .. " <player>"
		end
		local ok, why = API.Give(plr, key, how ~= "off")
		return ok, ok and ("%s: %s %s"):format(plr.Name, key, how == "off" and "taken back" or "given") or why
	end,
})
