-- LocalScript: ReplicatedFirst.LoadScreen
-- THE LOAD SCREEN, from the first frame of joining until the game is in --
-- the place loaded, and every content pack installed on the server
-- (PackServer's GlacierPacks* attributes on ReplicatedStorage): a bar, what
-- is being loaded, and a Skip button that drops it at once (packs still on
-- their way arrive while you play). Roblox's own loading screen is taken
-- away for it. It runs before anything else has arrived (no Config here),
-- so it is always shown and always skippable; a server that never says how
-- its packs are going (no attribute 10 s after the place is in) lets it go.

local Players = game:GetService("Players")
local ReplicatedFirst = game:GetService("ReplicatedFirst")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local RunService = game:GetService("RunService")

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

local SKIP_AFTER = 1        -- seconds before Skip shows
local MIN_SHOWN = 0.6       -- seconds it shows at least (no flash)

local gui = Instance.new("ScreenGui")
gui.Name = "GlacierLoadScreen"
gui.IgnoreGuiInset = true
gui.ResetOnSpawn = false
gui.DisplayOrder = 2000
gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling

local back = Instance.new("Frame")
back.Size = UDim2.fromScale(1, 1)
back.BackgroundColor3 = Color3.fromRGB(10, 11, 14)
back.BorderSizePixel = 0
back.Parent = gui

local title = Instance.new("TextLabel")
title.BackgroundTransparency = 1
title.AnchorPoint = Vector2.new(0.5, 0.5)
title.Position = UDim2.fromScale(0.5, 0.42)
title.Size = UDim2.new(0.8, 0, 0, 60)
title.Font = Enum.Font.GothamBlack
title.TextSize = 46
title.TextColor3 = Color3.fromRGB(235, 238, 245)
title.Text = "GLACIER"
title.Parent = back

local status = Instance.new("TextLabel")
status.BackgroundTransparency = 1
status.AnchorPoint = Vector2.new(0.5, 0)
status.Position = UDim2.new(0.5, 0, 0.42, 48)
status.Size = UDim2.new(0.8, 0, 0, 22)
status.Font = Enum.Font.Gotham
status.TextSize = 15
status.TextColor3 = Color3.fromRGB(150, 156, 170)
status.Text = "Loading..."
status.Parent = back

local barBack = Instance.new("Frame")
barBack.AnchorPoint = Vector2.new(0.5, 0)
barBack.Position = UDim2.new(0.5, 0, 0.42, 80)
barBack.Size = UDim2.new(0, 320, 0, 4)
barBack.BackgroundColor3 = Color3.fromRGB(40, 44, 54)
barBack.BorderSizePixel = 0
barBack.Parent = back
local bar = Instance.new("Frame")
bar.Size = UDim2.fromScale(0, 1)
bar.BackgroundColor3 = Color3.fromRGB(120, 190, 255)
bar.BorderSizePixel = 0
bar.Parent = barBack

local skip = Instance.new("TextButton")
skip.AnchorPoint = Vector2.new(1, 1)
skip.Position = UDim2.new(1, -24, 1, -24)
skip.Size = UDim2.fromOffset(110, 34)
skip.BackgroundColor3 = Color3.fromRGB(40, 44, 54)
skip.BorderSizePixel = 0
skip.Font = Enum.Font.GothamBold
skip.TextSize = 15
skip.TextColor3 = Color3.fromRGB(235, 238, 245)
skip.Text = "Skip"
skip.Visible = false
skip.Parent = back
local corner = Instance.new("UICorner")
corner.CornerRadius = UDim.new(0, 6)
corner.Parent = skip

gui.Parent = playerGui
pcall(function() ReplicatedFirst:RemoveDefaultLoadingScreen() end)

local started = os.clock()
local done = false

local function finish()
	if done then return end
	done = true
	local info = TweenInfo.new(0.4, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	for _, inst in ipairs(gui:GetDescendants()) do
		if inst:IsA("Frame") then
			TweenService:Create(inst, info, { BackgroundTransparency = 1 }):Play()
		elseif inst:IsA("TextLabel") or inst:IsA("TextButton") then
			TweenService:Create(inst, info, { TextTransparency = 1, BackgroundTransparency = 1 }):Play()
		end
	end
	task.delay(0.45, function() gui:Destroy() end)
end

skip.Activated:Connect(finish)
task.delay(SKIP_AFTER, function()
	if not done then skip.Visible = true end
end)

-- The share of the way there, and what is happening.
local function update()
	local loaded = game:IsLoaded()
	local total = tonumber(ReplicatedStorage:GetAttribute("GlacierPacksTotal")) or 0
	local count = tonumber(ReplicatedStorage:GetAttribute("GlacierPacksDone")) or 0
	local flag = ReplicatedStorage:GetAttribute("GlacierPacksReady")
	local ready = flag == true or (flag == nil and loaded and os.clock() - started > 10)
	local share = (loaded and 0.3 or 0.1) + (total > 0 and 0.7 * math.clamp(count / total, 0, 1) or (ready and 0.7 or 0))
	if ready then share = 1 end
	bar.Size = UDim2.fromScale(share, 1)
	if not loaded then
		status.Text = "Loading the game..."
	elseif ready then
		status.Text = "Ready"
	else
		local text = ReplicatedStorage:GetAttribute("GlacierPacksStatus")
		status.Text = (type(text) == "string" and text ~= "") and
			(total > 0 and ("%s  (%d of %d)"):format(text, count, total) or text)
			or "Waiting for the server..."
	end
	return loaded and ready
end

while not done do
	if update() and os.clock() - started >= MIN_SHOWN then
		finish()
		break
	end
	RunService.Heartbeat:Wait()
end
