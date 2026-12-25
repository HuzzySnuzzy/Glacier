-- ModuleScript: Zombies/MapMarks
--
-- WHAT IS FOR SALE, ON THE MINIMAP (client): each perk machine by its own
-- picture (Loot's icons, the same as on your HUD; its first letter without
-- one), each card machine by the back of a card, each gun on a wall by the
-- wall-buy icon.
--
-- A Color3 attribute MapColor on a machine or a wall buy is its icon's colour.
-- Otherwise guns are in the player's own (cl_minimap_color_guns) and a perk's
-- picture is as it is drawn. An attribute NoMinimapIcon = true leaves one off.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("Config"))
local CardImages = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("CardImages"))

local MapMarks = {}

local EVERY = 0.5                     -- seconds between looks: they hardly ever move
local PERK_SIZE, GUN_SIZE, CARD_SIZE = 25, 26, 27    -- px
local WHITE = Color3.new(1, 1, 1)

-- "perk:ironhide=123;item:Fuse=456" (ZombiesIcons): the perks' of it.
function MapMarks.Pictures(raw)
	local out = {}
	for id, image in string.gmatch(type(raw) == "string" and raw or "", "perk:([^=;]+)=(%d+)") do
		out[string.lower(id)] = "rbxassetid://" .. image
	end
	return out
end

local function placeOf(inst)
	if inst:IsA("BasePart") then return inst.Position end
	if inst:IsA("Model") then return inst:GetPivot().Position end
	local part = inst:FindFirstChildWhichIsA("BasePart", true)
	return part and part.Position
end

local function colourOf(inst, other)
	local own = inst:GetAttribute("MapColor")
	return typeof(own) == "Color3" and own or other
end

function MapMarks.Start(G, perkColours)
	local shown, count = {}, 0      -- [a machine or wall buy] = its mark's name
	local function mark(inst, seen, ...)
		if not shown[inst] then
			count = count + 1
			shown[inst] = "Zombies_ForSale_" .. count
		end
		seen[inst] = true
		G.MinimapMark(shown[inst], ...)
	end
	local function look()
		local seen = {}
		if ReplicatedStorage:GetAttribute("ZombiesActive") == true then
			local pictures = MapMarks.Pictures(ReplicatedStorage:GetAttribute("ZombiesIcons"))
			for _, inst in ipairs(CollectionService:GetTagged("ZombiePerk")) do
				local at = inst:IsDescendantOf(workspace) and inst:GetAttribute("NoMinimapIcon") ~= true and placeOf(inst)
				if at then
					local id = string.lower(tostring(inst:GetAttribute("Perk") or ""))
					local image = pictures[id]
					mark(inst, seen, at, colourOf(inst, image and WHITE or perkColours[id] or WHITE), string.upper(string.sub(id, 1, 1)),
						{ image = image, size = PERK_SIZE, place = true })
				end
			end
			local image, offset, size = CardImages.Rect(nil)
			for _, inst in ipairs(CollectionService:GetTagged("ZombieCardMachine")) do
				local at = inst:IsDescendantOf(workspace) and inst:GetAttribute("NoMinimapIcon") ~= true and placeOf(inst)
				if at then
					mark(inst, seen, at, colourOf(inst, image and WHITE or CardImages.Colour(nil)), "C",
						{ image = image, rect = image and { offset, size } or nil, size = CARD_SIZE, place = true })
				end
			end
			local guns = typeof(Config.Values.cl_minimap_color_guns) == "Color3" and Config.Values.cl_minimap_color_guns or WHITE
			for _, inst in ipairs(CollectionService:GetTagged("ZombieWallBuy")) do
				local at = inst:IsDescendantOf(workspace) and inst:GetAttribute("NoMinimapIcon") ~= true and placeOf(inst)
				if at then mark(inst, seen, at, colourOf(inst, guns), "$", { icon = "wallbuy", size = GUN_SIZE, place = true }) end
			end
		end
		for inst, name in pairs(shown) do
			if not seen[inst] then
				G.MinimapMark(name)
				shown[inst] = nil
			end
		end
	end
	task.spawn(function()
		while true do
			local ok, why = pcall(look)
			if not ok then
				warn("[Zombies] the minimap's perks and guns stopped: " .. tostring(why))
				return
			end
			task.wait(EVERY)
		end
	end)
end

return MapMarks
