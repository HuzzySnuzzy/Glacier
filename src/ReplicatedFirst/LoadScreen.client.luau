-- LocalScript: ReplicatedFirst.LoadScreen
-- THE LOAD SCREEN, from the first frame of joining until the game is in --
-- the place loaded, every content pack installed on the server
-- (PackServer's GlacierPacks* attributes on ReplicatedStorage), and then
-- every ASSET the game will show or play loaded (below): a bar, what is
-- being loaded, and a Skip button that drops it at once (packs and assets
-- still on their way arrive while you play). Roblox's own loading screen is taken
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

local ICON = "rbxassetid://139773569388926"   -- Glacier's icon (the plugin's too)

-- The icon's own colours: deep sea navy, ice blue.
local BACK = Color3.fromRGB(9, 24, 34)
local TRACK = Color3.fromRGB(22, 52, 70)
local ICE = Color3.fromRGB(141, 225, 255)

local SKIP_AFTER = 1        -- seconds before Skip shows
local MIN_SHOWN = 0.6       -- seconds it shows at least (no flash)
local ASSET_CAP = 60        -- seconds it waits for assets at most (the rest load behind)
local ASSET_BATCH = 25      -- assets a PreloadAsync call
local ASSET_WORKERS = 4     -- calls at once

local gui = Instance.new("ScreenGui")
gui.Name = "GlacierLoadScreen"
gui.IgnoreGuiInset = true
gui.ResetOnSpawn = false
gui.DisplayOrder = 2000
gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling

local back = Instance.new("Frame")
back.Size = UDim2.fromScale(1, 1)
back.BackgroundColor3 = BACK
back.BorderSizePixel = 0
back.Parent = gui

-- The icon above the name. It fades in once it has loaded rather than
-- popping in half drawn.
local logo = Instance.new("ImageLabel")
logo.BackgroundTransparency = 1
logo.AnchorPoint = Vector2.new(0.5, 1)
logo.Position = UDim2.new(0.5, 0, 0.42, -36)
logo.Size = UDim2.fromOffset(112, 112)
logo.Image = ICON
logo.ImageTransparency = 1
logo.ScaleType = Enum.ScaleType.Fit
logo.Parent = back
local leaving = false   -- set as the screen fades out: the icon stays faded then
local function showLogo()
	if leaving then return end
	TweenService:Create(logo, TweenInfo.new(0.35), { ImageTransparency = 0 }):Play()
end
if logo.IsLoaded then
	showLogo()
else
	logo:GetPropertyChangedSignal("IsLoaded"):Connect(function()
		if logo.IsLoaded then showLogo() end
	end)
end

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
barBack.BackgroundColor3 = TRACK
barBack.BorderSizePixel = 0
barBack.Parent = back
local bar = Instance.new("Frame")
bar.Size = UDim2.fromScale(0, 1)
bar.BackgroundColor3 = ICE
bar.BorderSizePixel = 0
bar.Parent = barBack

local skip = Instance.new("TextButton")
skip.AnchorPoint = Vector2.new(1, 1)
skip.Position = UDim2.new(1, -24, 1, -24)
skip.Size = UDim2.fromOffset(110, 34)
skip.BackgroundColor3 = TRACK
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
	leaving = true
	local info = TweenInfo.new(0.4, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	for _, inst in ipairs(gui:GetDescendants()) do
		if inst:IsA("Frame") then
			TweenService:Create(inst, info, { BackgroundTransparency = 1 }):Play()
		elseif inst:IsA("TextLabel") or inst:IsA("TextButton") then
			TweenService:Create(inst, info, { TextTransparency = 1, BackgroundTransparency = 1 }):Play()
		elseif inst:IsA("ImageLabel") then
			TweenService:Create(inst, info, { ImageTransparency = 1 }):Play()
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
	if update() then break end
	RunService.Heartbeat:Wait()
end

--=====================================================================
-- ASSETS: everything the game will show or play, loaded before you are
-- let in, packs' included (they are installed by now) -- every mesh,
-- texture, image, animation and sound in ReplicatedStorage, the world,
-- Lighting and SoundService, and the ids that only live in modules: each
-- weapon's and item's sounds, animations and images (ItemRegistry), and
-- every sound key's (SoundKeys). A few batches at a time, the bar showing
-- how far. Skip still lets you in, and after ASSET_CAP seconds it stops
-- waiting: what is left keeps loading behind.
--=====================================================================
local ContentProvider = game:GetService("ContentProvider")

local CONTENT = {
	MeshPart = true, UnionOperation = true, SpecialMesh = true, SurfaceAppearance = true,
	Decal = true, Texture = true, ImageLabel = true, ImageButton = true,
	ParticleEmitter = true, Beam = true, Trail = true, Sky = true,
	Shirt = true, Pants = true, ShirtGraphic = true,
	Animation = true, Sound = true, AudioPlayer = true,
}

-- "rbxassetid://123", or a long whole number given as an id.
local function idOf(v, idLike)
	if type(v) == "string" then
		local digits = v:match("^%s*rbxassetid://(%d+)%s*$") or (idLike and v:match("^%s*(%d%d%d%d%d+)%s*$"))
		return digits and ("rbxassetid://" .. digits) or nil
	end
	if type(v) == "number" and idLike and v >= 100000 and v == math.floor(v) then
		return ("rbxassetid://%d"):format(v)
	end
	return nil
end

local function collect()
	local list, seen = {}, {}
	local function add(inst)
		if not seen[inst] then
			seen[inst] = true
			table.insert(list, inst)
		end
	end
	local roots = { ReplicatedStorage, workspace, game:GetService("Lighting"), game:GetService("SoundService"), playerGui }
	for _, root in ipairs(roots) do
		for i, d in ipairs(root:GetDescendants()) do
			if CONTENT[d.ClassName] then add(d) end
			if i % 4000 == 0 then task.wait() end
		end
	end

	-- Ids that only live in tables: what each is, by the key it is under.
	local ids = {}
	local function scan(t, kind, depth)
		if depth > 5 or type(t) ~= "table" then return end
		for k, v in pairs(t) do
			local key = type(k) == "string" and k:lower() or ""
			local here = kind
			if key:find("sound") or key:find("audio") then here = "Sound"
			elseif key:find("anim") then here = "Animation"
			elseif key:find("image") or key:find("overlay") or key:find("texture") or key:find("icon") then here = "Decal" end
			if type(v) == "table" then
				scan(v, here, depth + 1)
			elseif here then
				local id = idOf(v, type(k) == "number" or key == "id" or key == "ids" or key:find("id$") ~= nil)
				if id and not ids[id] then ids[id] = here end
			end
		end
	end
	pcall(function()
		local ItemRegistry = require((ReplicatedStorage:FindFirstChild("GlacierModules") or ReplicatedStorage):WaitForChild("ItemRegistry", 5))
		for _, stats in pairs(ItemRegistry.All()) do scan(stats, nil, 0) end
	end)
	pcall(function()
		local SoundKeys = require((ReplicatedStorage:FindFirstChild("GlacierModules") or ReplicatedStorage):WaitForChild("SoundKeys", 5))
		for _, def in pairs(SoundKeys.Defs) do scan(def, "Sound", 0) end
	end)
	for id, kind in pairs(ids) do
		local inst = Instance.new(kind)
		if kind == "Sound" then inst.SoundId = id
		elseif kind == "Animation" then inst.AnimationId = id
		else inst.Texture = id end
		add(inst)
	end
	return list
end

local function preloadAssets()
	status.Text = "Finding assets..."
	bar.Size = UDim2.fromScale(0, 1)
	local ok, list = pcall(collect)
	if not ok or type(list) ~= "table" or #list == 0 then return end
	local total = #list
	local nextIndex, finished = 1, 0
	local t0 = os.clock()
	local function worker()
		while not done and nextIndex <= total do
			local from = nextIndex
			local to = math.min(from + ASSET_BATCH - 1, total)
			nextIndex = to + 1
			local batch = table.move(list, from, to, 1, {})
			pcall(function() ContentProvider:PreloadAsync(batch) end)
			finished += #batch
		end
	end
	for _ = 1, ASSET_WORKERS do task.spawn(worker) end
	while not done and finished < total and os.clock() - t0 < ASSET_CAP do
		bar.Size = UDim2.fromScale(finished / total, 1)
		status.Text = ("Loading assets  %d of %d"):format(finished, total)
		RunService.Heartbeat:Wait()
	end
	bar.Size = UDim2.fromScale(1, 1)
	status.Text = "Ready"
end

if not done then preloadAssets() end
while not done and os.clock() - started < MIN_SHOWN do
	RunService.Heartbeat:Wait()
end
finish()
