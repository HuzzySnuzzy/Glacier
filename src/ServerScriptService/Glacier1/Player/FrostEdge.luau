-- ModuleScript: FrostEdge
-- Parent: Player
--
-- FROST AT THE EDGES OF YOUR VIEW as you freeze (Player/Wetness: MyFrost),
-- creeping in from outside it and back out as you thaw. The middle stays
-- clear, and through a scope nearly all of it goes. Under the HUD.
--
-- One picture, RainImages.frostedge (none without its id). cl_weather_frost
-- 0: none.

local Players = game:GetService("Players")

local State = require(script.Parent.State)
local Rain = require(script.Parent:WaitForChild("Rain"))
local Wetness = require(script.Parent:WaitForChild("Wetness"))

local FrostEdge = {}

local START = 1.55         -- how big it starts, of the view: outside it
local FULL = 1.14          -- and all the way in, not so far as to be in the way
local SOLID = 0.7          -- how solid it gets
local SCOPED = 0.2         -- of it left through a scope
local gui, image = nil, nil
local level, clear = 0, 1  -- how far in; how much of it the scope leaves

local function build(id)
	gui = Instance.new("ScreenGui")
	gui.Name = "GlacierFrost"
	gui.IgnoreGuiInset = true
	gui.ResetOnSpawn = false
	gui.DisplayOrder = -5      -- under the HUD and the low-health edges, over the flares
	image = Instance.new("ImageLabel")
	image.Name = "Frost"
	image.BackgroundTransparency = 1
	image.AnchorPoint = Vector2.new(0.5, 0.5)
	image.Position = UDim2.fromScale(0.5, 0.5)
	image.ScaleType = Enum.ScaleType.Stretch
	image.Image = id
	image.Parent = gui
	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
end

function FrostEdge.Update(dt)
	local want = State.menuShot and 0 or Wetness.MyFrost()
	if want <= 0 and level <= 0 then return end
	level = level + (want - level) * (1 - math.exp(-1.6 * dt))
	if math.abs(want - level) < 0.004 then level = want end
	clear = clear + ((State.scopeFov and SCOPED or 1) - clear) * (1 - math.exp(-10 * dt))
	if level <= 0 then
		if gui then gui:Destroy() end
		gui, image = nil, nil
		return
	end
	local id = Rain.Image("frostedge")
	if not id then return end
	if not (gui and gui.Parent) then build(id) end
	local size = START + (FULL - START) * level
	image.Size = UDim2.fromScale(size, size)
	image.ImageTransparency = 1 - SOLID * math.min(level * 1.6, 1) * clear
end

return FrostEdge
