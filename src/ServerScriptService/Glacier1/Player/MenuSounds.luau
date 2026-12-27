-- ModuleScript: MenuSounds
-- Parent: Player
--
-- EVERY MENU'S SOUNDS: any button on the screen, in any menu, the engine's
-- or a pack's -- a tick as the pointer or the controller comes onto it, a
-- click as it is pressed (GlacierModules/UiSound). Nothing to wire up: a
-- button only has to be a TextButton or an ImageButton.
--
-- A button, or anything it is in, can say otherwise, by attributes:
--   MenuSound = "back"    pressing it is going back: that sound instead
--   MenuSound = "error"   it says no
--   MenuSound = "none"    it makes no sound
--   OwnSounds = true      (on its ScreenGui) that screen plays its own, as
--                         the ones that move their own cursor do (MenuScreen)

local Players           = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local UiSound = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("UiSound"))

local MenuSounds = {}

local seen = setmetatable({}, { __mode = "k" })

-- What pressing it is: "click", "back", "error", or nil for silence. Asked as it
-- happens: a screen is put together before it is marked.
function MenuSounds.Of(button)
	local at = button
	while at do
		local said = at:GetAttribute("MenuSound")
		if said == "none" then return nil end
		if said == "back" or said == "click" or said == "error" then return said end
		if at:IsA("LayerCollector") then
			return at:GetAttribute("OwnSounds") ~= true and "click" or nil
		end
		at = at.Parent
	end
	return "click"
end

local function watch(button)
	if seen[button] or not button:IsA("GuiButton") then return end
	seen[button] = true
	local function onto()
		if button.Active and MenuSounds.Of(button) then UiSound.Menu("move") end
	end
	button.MouseEnter:Connect(onto)
	button.SelectionGained:Connect(onto)
	button.Activated:Connect(function()
		local what = MenuSounds.Of(button)
		if what then UiSound.Menu(what) end
	end)
end

function MenuSounds.Init()
	local screens = Players.LocalPlayer:WaitForChild("PlayerGui")
	screens.DescendantAdded:Connect(watch)
	for _, d in ipairs(screens:GetDescendants()) do watch(d) end
end

return MenuSounds
