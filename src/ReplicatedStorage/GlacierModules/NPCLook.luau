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
--   picture      { imageId, ... }   a picture of your own as its face, over
--                `face` (which only takes a face from the catalog); one
--   eyes         { Color3 or "#rrggbb", ... }   its eyes glow this colour,
--                in the dark too; one
--
-- The last two are no part of an avatar: Face puts them on the body itself,
-- after the rest.

local MarketplaceService = game:GetService("MarketplaceService")

local NPCLook = {}

-- Settings attribute -> look key.
NPCLook.KEYS = {
	AvatarUserId = "avatar", Shirt = "shirt", Pants = "pants", TShirt = "tshirt",
	Face = "face", Hair = "hair", Accessories = "accessories", SkinColor = "skin",
	FacePicture = "picture", EyeColor = "eyes",
}
local COLOURS = { skin = true, eyes = true }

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
			if COLOURS[key] then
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

local function pickColour(list)
	local c = NPCLook.Pick(list)
	if type(c) == "string" then c = NPCLook.Colours(c)[1] end
	return typeof(c) == "Color3" and c or nil
end

-- Whether it has anything an avatar's description puts on: not only a
-- picture and eyes.
function NPCLook.Worn(look)
	for key in pairs(look) do
		if key ~= "picture" and key ~= "eyes" then return true end
	end
	return false
end

--=====================================================================
-- THE FACE: A PICTURE, AND EYES THAT GLOW
--=====================================================================
-- A face is a picture on the head, lit as the head is: in the dark it is
-- dark, eyes and all. So the glow lies over it, two soft lights to an eye that
-- shine by themselves (Beams: no parts, nothing to hit), turned to whoever
-- looks and hidden by the head from behind.

-- Where the eyes are, shares of the picture out from its middle and up from
-- it (EYES in tools/make_face_textures.py: change both).
NPCLook.EYES = { 0.145, 0.10 }
local EYE_MARK = "GlacierEyes"
local GLOW = "rbxassetid://123412038886388"   -- FlareImages.glow: a soft round one
local LIFT = 0.03                             -- studs off the head

-- The head you see: how wide, high and deep, and its middle.
local function headShape(head)
	local mesh = head:FindFirstChildWhichIsA("SpecialMesh")
	if mesh and mesh.MeshType == Enum.MeshType.Head then
		return mesh.Scale * 0.96, mesh.Offset
	end
	return head.Size, Vector3.zero
end

-- An eye (`side` -1 or 1): its middle, just off the head, and the way out
-- along the head from there, for one `size` round `middle`.
function NPCLook.EyeAt(side, size, middle)
	local r, deep = size.X / 2, size.Z / 2
	-- Between where a flat picture has it and one wrapped round the head: a
	-- head's does some of both.
	local out = (NPCLook.EYES[1] * size.X + math.sin(NPCLook.EYES[1] * math.pi / 2) * r) / 2
	local a = math.asin(math.min(out / r, 1))
	local at = middle + Vector3.new(side * out, NPCLook.EYES[2] * size.Y, -(math.cos(a) * deep + LIFT))
	return at, Vector3.new(side * math.cos(a), 0, math.sin(a))
end

-- Its eyes put out (it died, or they are put on again).
function NPCLook.EyesOut(body)
	for _, d in ipairs(body:GetDescendants()) do
		if d.Name == EYE_MARK then d:Destroy() end
	end
end

function NPCLook.Eyes(head, colour)
	NPCLook.EyesOut(head)
	local size, middle = headShape(head)
	local k = size.X / 1.2   -- of the usual head
	local function light(side, wide, high, slant, tint, clear, bright)
		local at, out = NPCLook.EyeAt(side, size, middle)
		local ends = {}
		for i, way in ipairs({ -1, 1 }) do
			local a = Instance.new("Attachment")
			a.Name = EYE_MARK
			a.Position = at + out * (way * wide / 2 * k) + Vector3.new(0, way * slant * k, 0)
			a.Parent = head
			ends[i] = a
		end
		local b = Instance.new("Beam")
		b.Name = EYE_MARK
		b.Attachment0, b.Attachment1 = ends[1], ends[2]
		b.Texture = GLOW
		b.TextureMode = Enum.TextureMode.Stretch
		b.TextureLength, b.TextureSpeed = 1, 0
		b.FaceCamera = true
		b.Segments = 1
		b.Width0, b.Width1 = high * k, high * k
		b.Color = ColorSequence.new(tint)
		b.Transparency = NumberSequence.new(clear)
		b.LightEmission, b.LightInfluence, b.Brightness = 1, 0, bright
		b.ZOffset = 0.1   -- not cut by the head it lies on
		b.Parent = head
	end
	for _, side in ipairs({ -1, 1 }) do
		light(side, 0.46, 0.36, 0, colour, 0.45, 1.5)                                         -- the glow round it
		light(side, 0.21, 0.1, 0.026, colour:Lerp(Color3.new(1, 1, 1), 0.55), 0, 3)           -- the eye, drawn down to the nose
	end
end

-- A look's picture and eyes, on `body`: a character, or anything with a Head.
function NPCLook.Face(body, look)
	local head = body:FindFirstChild("Head")
	if not (head and head:IsA("BasePart")) then return end
	local picture = tonumber(NPCLook.Pick(look.picture))
	if picture and picture > 0 then
		local face = head:FindFirstChildOfClass("Decal")
		if not face then
			face = Instance.new("Decal")
			face.Name = "face"
			face.Face = Enum.NormalId.Front
			face.Parent = head
		end
		face.Texture = ("rbxassetid://%.0f"):format(picture)
		face.Color3 = Color3.new(1, 1, 1)
		head:SetAttribute("OwnFace", true)     -- (with R15 on, this head is still the one seen: Skins)
	end
	local colour = pickColour(look.eyes)
	if colour then NPCLook.Eyes(head, colour) end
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
	local skin = pickColour(look.skin)
	if skin then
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
