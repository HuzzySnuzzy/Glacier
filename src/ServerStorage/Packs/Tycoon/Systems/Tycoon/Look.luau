-- ModuleScript: Tycoon/Look -- how it all looks: the colours, and the pack's own pictures
-- for the engine's menu and the instrument in the corner.
--
-- TWO PICTURES (tools/art/tycoon.py draws them; assets/tycoon/), uploaded: their ids are
-- DIAL.sheet and MENU.sheet below. With 0 the engine's own are used, in these colours.
--
--   DIAL   the instrument (Glacier.DPad's `look`): laid out as steel.png is, so only what
--          it has besides is listed: a chunk for the slot, and the icons of the four ways
--   MENU   the main menu, FRIENDS and the store (Glacier.FrontMenu's `skin`)

local Modules = game:GetService("ReplicatedStorage"):WaitForChild("GlacierModules")
local HudKit  = require(Modules:WaitForChild("HudKit"))
local UiSkin  = require(Modules:WaitForChild("UiSkin"))

local Look = {
	ICE = Color3.fromRGB(170, 226, 255),
	ACCENT = Color3.fromRGB(126, 220, 255),
	MONEY = Color3.fromRGB(120, 230, 140),
	DEAR = Color3.fromRGB(240, 118, 98),
	WARM = Color3.fromRGB(255, 176, 84),
	STORM = Color3.fromRGB(190, 150, 255),
}

Look.DIAL = {
	sheet = 81083107645418,
	pieces = {
		chunk = { 624, 722, 64, 64 },
		icon_home = { 536, 794, 96, 96 },
		icon_tip = { 636, 794, 96, 96 },
		icon_store = { 936, 794, 88, 88 },
	},
}

Look.MENU = {
	sheet = 97552455736926,
	pieces = {
		logo = { 0, 0, 765, 183 },
		row = { 0, 220, 480, 80 },
		row_on = { 0, 304, 480, 80 },
		card = { 484, 220, 400, 360 },
		icon_play = { 0, 584, 96, 96 },
		icon_home = { 100, 584, 96, 96 },
		icon_store = { 200, 584, 96, 96 },
		icon_friends = { 300, 584, 96, 96 },
		icon_options = { 400, 584, 96, 96 },
		icon_packs = { 500, 584, 96, 96 },
		icon_door = { 600, 584, 96, 96 },
		icon_coin = { 700, 584, 96, 96 },
		icon_flake = { 800, 584, 96, 96 },
		icon_pick = { 900, 584, 96, 96 },
		icon_crate = { 0, 684, 96, 96 },
		icon_storm = { 100, 684, 96, 96 },
		icon_sled = { 200, 684, 96, 96 },
		icon_drone = { 300, 684, 96, 96 },
		icon_tip = { 400, 684, 96, 96 },
	},
	-- (What is kept of each at its edges as it is stretched, and how large.)
	slices = {
		row = { 46, 0, 46, 0, 0.6 },
		row_on = { 46, 0, 46, 0, 0.6 },
		card = { 66, 78, 66, 60, 0.58 },
	},
}

-- THE MENU'S SKIN, for a screen of the pack's own (MenuScreen's page.skin).
local menu = nil
function Look.Skin()
	menu = menu or UiSkin.New(Look.MENU)
	return menu
end

-- AN ICON by its name in the engine's set (HudKit), in an ImageLabel. Until that has its
-- picture, the nearest thing on the menu's sheet stands in.
local STANDS = { gear = "options", arrow = "play", hand = "tip", key = "coin", rebirth = "play", clock = "home", star = "flake", pin = "home", book = "packs", check = "flake" }
function Look.Icon(image, name, colour)
	image.BackgroundTransparency = 1
	if HudKit.Icon(image, name, colour) then return true end
	Look.Skin()
	image.Image = ""
	if name == "lock" then return false end        -- (nothing there comes near it)
	if not menu.Put(image, "icon_" .. (menu.At("icon_" .. name) and name or STANDS[name] or "flake")) then return false end
	image.ImageColor3 = colour or Color3.new(1, 1, 1)
	return true
end

return Look
