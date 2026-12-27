-- ModuleScript: ShopMenu (client)
-- THE SHOP (docs/PACKS.md, The shop), over whatever menu is up: a pack's game passes and
-- products, each with what it does, whether it is yours, and Roblox's own prompt when it
-- is picked. What there is comes from ShopServer; the prices, from Roblox.
--
--   Glacier.OpenShop(theme)   Glacier.ShopOpen()   Glacier.Buy("double")

local MarketplaceService = game:GetService("MarketplaceService")
local Players            = game:GetService("Players")
local ReplicatedStorage  = game:GetService("ReplicatedStorage")

local Modules    = ReplicatedStorage:WaitForChild("GlacierModules")
local MenuScreen = require(Modules:WaitForChild("MenuScreen"))
local PackMenu   = require(Modules:WaitForChild("PackMenu"))
local UiSound    = require(Modules:WaitForChild("UiSound"))
local G          = require(ReplicatedStorage:WaitForChild("Glacier"))
local Input      = require(script.Parent:WaitForChild("Input"))

local ShopMenu = {}

local plr = Players.LocalPlayer
local screen, theme, remote = nil, nil, nil
local OWNER = "GlacierShopMenu"
local items, owned = {}, {}
local prices = {}            -- [kind .. id] = Robux, or false: asked and not told
local STEADY = 0.35          -- seconds before a press buys: not the one that opened it
local turned = -math.huge

local function upper(s) return string.upper(tostring(s or "")) end

function ShopMenu.IsOpen() return screen ~= nil and screen.showing end

function ShopMenu.Close()
	if not ShopMenu.IsOpen() then return end
	turned = os.clock()
	screen:Hide()
	pcall(Input.SetModal, OWNER, false)
end

local function price(item)
	local key = item.kind .. item.id
	if item.id <= 0 then return nil end
	if prices[key] == nil then
		prices[key] = false
		task.spawn(function()
			local sort = item.kind == "pass" and Enum.InfoType.GamePass or Enum.InfoType.Product
			local ok, info = pcall(MarketplaceService.GetProductInfo, MarketplaceService, item.id, sort)
			if ok and type(info) == "table" then
				prices[key] = tonumber(info.PriceInRobux) or false
				-- (0: none was given on the Creator Hub.)
				local picture = tonumber(info.IconImageAssetId) or 0
				item.picture = picture > 0 and picture or nil
				if ShopMenu.IsOpen() then screen:Refresh() end
			end
		end)
	end
	return prices[key] or nil
end

-- Roblox's own prompt: only that takes anybody's Robux.
function ShopMenu.Buy(key)
	for _, item in ipairs(items) do
		if item.key == key then
			if item.kind == "pass" and owned[key] then return false, "it is yours already" end
			if item.id <= 0 then return false, "it has no id yet: GlacierModules or the pack's Shop module" end
			local ok, why = pcall(function()
				if item.kind == "pass" then
					MarketplaceService:PromptGamePassPurchase(plr, item.id)
				else
					MarketplaceService:PromptProductPurchase(plr, item.id)
				end
			end)
			return ok, not ok and tostring(why) or nil
		end
	end
	return false, "nothing here is called " .. tostring(key)
end

local pages = {}

pages.shop = function(page)
	local own = PackMenu.Now()
	page.title, page.heading = "STORE", "BACK"
	page.accent, page.backdrop, page.skin = own and own.accent or theme and theme.accent or MenuScreen.ICE, "world", own and own.skin or nil
	page.subtitle = #items == 0 and "NOTHING FOR SALE YET" or "FOR ROBUX, THROUGH ROBLOX"
	page.heading = "<  BACK"
	local last = nil
	for _, item in ipairs(items) do
		local mine = item.kind == "pass" and owned[item.key] == true
		local robux = price(item)
		page:Add({
			text = upper(item.name), icon = item.icon, gap = last ~= nil and last ~= item.kind,
			value = mine and "YOURS" or item.id <= 0 and "NO ID YET" or robux and ("R$ " .. robux) or "",
			valueColor = mine and MenuScreen.GOOD or nil, disabled = item.id <= 0,
			desc = item.id <= 0 and "Only you, a developer, see this. Put its id in the pack's Shop module and it is for sale." or item.desc,
			card = { title = upper(item.name), image = item.picture, icon = item.icon, whole = true, lines = {
				{ item.desc }, { "Bought", item.kind == "pass" and "Once, yours for good" or "As often as you like" },
				{ "Price", mine and "Yours already" or robux and ("R$ " .. robux) or "Asking Roblox" },
			} },
			press = function()
				if os.clock() - turned < STEADY then return end
				if mine then return screen:Say("IT IS YOURS ALREADY") end
				local ok, why = ShopMenu.Buy(item.key)
				if not ok then screen:Say(upper(why), true) end
			end,
		})
		last = item.kind
	end
	if #items == 0 then page:Add({ text = "NOTHING HERE YET", disabled = true, desc = "This game has nothing for sale." }) end
	page:Back("BACK", "Back to the menu.")
end

function ShopMenu.Open(with)
	if with == false then return ShopMenu.Close() end
	if ShopMenu.IsOpen() then return end
	turned = os.clock()
	theme = type(with) == "table" and with or nil
	if remote then remote:FireServer("items") end
	screen:Show("shop", {})
	pcall(Input.SetModal, OWNER, true)
end

-- Is there anything in it for this player?
function ShopMenu.Any() return #items > 0 end

function ShopMenu.Init()
	screen = MenuScreen.new({
		name = "GlacierShopMenu", order = 52, pages = pages, onBack = ShopMenu.Close,
		covered = function() return G.SettingsOpen() end,
	})
	local opener = Instance.new("BindableEvent")
	opener.Name = "Open"
	opener.Parent = screen.gui
	opener.Event:Connect(ShopMenu.Open)
	local buy = Instance.new("BindableEvent")
	buy.Name = "Buy"
	buy.Parent = screen.gui
	buy.Event:Connect(function(key)
		local ok, why = ShopMenu.Buy(key)
		if not ok then warn("[Shop] " .. tostring(why)) end
	end)
	local menu = plr:WaitForChild("PlayerGui"):WaitForChild("menu")
	menu:GetPropertyChangedSignal("Enabled"):Connect(ShopMenu.Close)
	task.spawn(function()
		remote = ReplicatedStorage:WaitForChild("GlacierRemotes"):WaitForChild("GlacierShop", 60)
		if not remote then return end
		remote.OnClientEvent:Connect(function(op, a, b)
			if op == "items" and type(a) == "table" then
				items, owned = a, type(b) == "table" and b or {}
				screen.gui:SetAttribute("Items", #items)
				if ShopMenu.IsOpen() then screen:Refresh() end
				PackMenu.Changed:Fire()
			elseif op == "bought" then
				UiSound.Play("medal")
				if ShopMenu.IsOpen() then screen:Say("IT IS YOURS. THANK YOU") end
			end
		end)
		remote:FireServer("items")
	end)
end

return ShopMenu
