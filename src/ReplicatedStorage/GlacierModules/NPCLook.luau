-- ModuleScript: ReplicatedStorage.GlacierModules.NPCLook
--
-- AN NPC'S LOOK: clothes, face, hair, hats and skin, as a kind's settings
-- give them (ReplicatedStorage.GlacierModules.NPCKindFields, the Look group), turned into a
-- HumanoidDescription -- what Roblox puts an avatar on with. Used by
-- NPCServer, which dresses each NPC with it as it spawns, and by Glacier Dev
-- Tools' NPCs tab, whose Preview builds the same look in the viewport. No
-- requires: the plugin requires a copy.
--
-- A look is a table, every key optional:
--   avatar       { userId, ... }    a user's whole avatar, the rest on top
--   shirt, pants, tshirt, face, hair   { assetId, ... }   one of each, at random
--   accessories  { assetId, ... }   all of them
--   skin         { Color3 or "#rrggbb", ... }   one, at random

local MarketplaceService = game:GetService("MarketplaceService")

local NPCLook = {}

-- Settings attribute -> look key.
NPCLook.KEYS = {
	AvatarUserId = "avatar", Shirt = "shirt", Pants = "pants", TShirt = "tshirt",
	Face = "face", Hair = "hair", Accessories = "accessories", SkinColor = "skin",
}

local function trim(s)
	return (string.gsub(string.gsub(tostring(s), "^%s+", ""), "%s+$", ""))
end

-- "123, rbxassetid://456, https://www.roblox.com/catalog/789/Hat" -> { 123, 456, 789 }
function NPCLook.AssetIds(text)
	local out = {}
	for piece in string.gmatch(tostring(text or ""), "[^,;]+") do
		local id = tonumber(string.match(piece, "(%d%d%d+)"))
		if id then table.insert(out, id) end
	end
	return out
end

-- "#8d5524; 255, 219, 172" -> { Color3, Color3 }
function NPCLook.Colours(text)
	local out = {}
	for piece in string.gmatch(tostring(text or ""), "[^;]+") do
		local item = trim(piece)
		local hex = string.match(item, "^#?(%x%x%x%x%x%x)$")
		if hex then
			table.insert(out, Color3.fromRGB(tonumber(string.sub(hex, 1, 2), 16),
				tonumber(string.sub(hex, 3, 4), 16), tonumber(string.sub(hex, 5, 6), 16)))
		else
			local r, g, b = string.match(item, "^(%d+)%s*,%s*(%d+)%s*,%s*(%d+)$")
			if r then
				table.insert(out, Color3.fromRGB(math.min(tonumber(r), 255), math.min(tonumber(g), 255), math.min(tonumber(b), 255)))
			end
		end
	end
	return out
end

-- The look a kind's settings attributes give, laid over `base` (a
-- definition's own look, or nil). nil when there is nothing to wear.
function NPCLook.FromAttributes(attrs, base)
	local look = {}
	if type(base) == "table" then
		for k, v in pairs(base) do look[k] = v end
	end
	for attr, key in pairs(NPCLook.KEYS) do
		local value = attrs[attr]
		if type(value) == "string" and not string.match(value, "^%s*$") then
			if key == "skin" then
				look[key] = NPCLook.Colours(value)
			else
				look[key] = NPCLook.AssetIds(value)
			end
		elseif type(value) == "number" then
			look[key] = { value }
		end
	end
	if next(look) == nil then return nil end
	return look
end

function NPCLook.Pick(list)
	if type(list) ~= "table" or #list == 0 then return nil end
	return list[math.random(1, #list)]
end

-- The description field an accessory goes in, by its catalog type (asked of
-- the catalog once per id; a hat if it will not say).
local ACCESSORY_FIELD = {
	[8] = "HatAccessory", [41] = "HairAccessory", [42] = "FaceAccessory", [43] = "NeckAccessory",
	[44] = "ShouldersAccessory", [45] = "FrontAccessory", [46] = "BackAccessory", [47] = "WaistAccessory",
}
local assetTypes = {}

function NPCLook.AccessoryField(id)
	local t = assetTypes[id]
	if t == nil then
		local ok, info = pcall(function()
			return MarketplaceService:GetProductInfo(id, Enum.InfoType.Asset)
		end)
		t = (ok and type(info) == "table" and tonumber(info.AssetTypeId)) or false
		assetTypes[id] = t
	end
	return (t and ACCESSORY_FIELD[t]) or "HatAccessory"
end

-- Everything but the avatar onto `desc` (a HumanoidDescription): one of each
-- list at random, every accessory, added to what it already wears. Yields
-- (the catalog, for an accessory's type).
function NPCLook.Apply(look, desc)
	local shirt, pants = NPCLook.Pick(look.shirt), NPCLook.Pick(look.pants)
	local tshirt, face, hair = NPCLook.Pick(look.tshirt), NPCLook.Pick(look.face), NPCLook.Pick(look.hair)
	if shirt then desc.Shirt = shirt end
	if pants then desc.Pants = pants end
	if tshirt then desc.GraphicTShirt = tshirt end
	if face then desc.Face = face end
	if hair then desc.HairAccessory = tostring(hair) end
	if type(look.accessories) == "table" and #look.accessories > 0 then
		local byField = {}
		local order = {}
		for _, id in ipairs(look.accessories) do
			local field = NPCLook.AccessoryField(id)
			if not byField[field] then
				byField[field] = {}
				table.insert(order, field)
			end
			table.insert(byField[field], tostring(id))
		end
		for _, field in ipairs(order) do
			local had = desc[field]
			local prefix = ""
			if type(had) == "string" and had ~= "" then prefix = had .. "," end
			desc[field] = prefix .. table.concat(byField[field], ",")
		end
	end
	local skin = NPCLook.Pick(look.skin)
	if type(skin) == "string" then skin = NPCLook.Colours(skin)[1] end
	if typeof(skin) == "Color3" then
		desc.HeadColor = skin
		desc.TorsoColor = skin
		desc.LeftArmColor = skin
		desc.RightArmColor = skin
		desc.LeftLegColor = skin
		desc.RightLegColor = skin
	end
	return desc
end

return NPCLook
