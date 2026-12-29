-- ModuleScript: Player/MapLoading -- the map loading screen
--
-- Whenever a map loads (MapServer announces it: which map, how many pieces
-- it has, when it began) -- or a game mode puts it up for the map already
-- there (Glacier.ShowMapLoading) -- the whole screen is that map's picture
-- (its MapImage attribute; dark without one), its name low on the left,
-- and a bar along the bottom.
--
-- The bar is the map arriving on this client -- its pieces counted as
-- they come in (ReplicatedFirst/MapArrival) -- but never faster than
-- sv_maploading_min (3 s): a load that is over in a blink still looks like
-- one, and it moves in uneven steps, as real loading does. Done, it fills,
-- holds a moment, and fades. cl_maploading 0: never shown to you.
--
-- WHILE YOU ARE JOINING it is under the join screen, which waits for the map
-- too: in by the time that goes, this one is gone before it, not another
-- screen to sit through. Only a Skip shows it, for as long as the map takes.

local Players           = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService        = game:GetService("RunService")
local TweenService      = game:GetService("TweenService")

local Config = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("Config"))
local Glacier = require(ReplicatedStorage:WaitForChild("Glacier"))
local MapArrival = require(game:GetService("ReplicatedFirst"):WaitForChild("MapArrival"))

local MapLoading = {}

local BACK = Color3.fromRGB(6, 10, 16)
local ICE = Color3.fromRGB(141, 225, 255)
local TEXT = Color3.fromRGB(238, 240, 246)
local DIM = Color3.fromRGB(150, 156, 170)
local HOLD = 0.4        -- seconds at full before it fades

-- What it says it is doing, by how far along it is.
local STEPS = {
	{ 0.00, "Clearing the old map" },
	{ 0.12, "Laying the ground" },
	{ 0.30, "Raising the walls" },
	{ 0.48, "Putting the props down" },
	{ 0.64, "Lighting it" },
	{ 0.80, "Finding the spawns" },
	{ 0.94, "Almost there" },
}

local function make(class, parent, props)
	local inst = Instance.new(class)
	for k, v in pairs(props) do inst[k] = v end
	inst.Parent = parent
	return inst
end

-- "Zombies_Depot" -> "ZOMBIES DEPOT", unless the map names itself (MapTitle).
local function titleOf(name)
	local maps = ReplicatedStorage:FindFirstChild("Maps")
	local map = maps and maps:FindFirstChild(name)
	local title = map and map:GetAttribute("MapTitle")
	if type(title) == "string" and title ~= "" then return string.upper(title) end
	return string.upper((string.gsub(tostring(name), "_", " ")))
end

function MapLoading.Init()
	local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui")
	local gui = make("ScreenGui", playerGui, {
		Name = "GlacierMapLoading", ResetOnSpawn = false, IgnoreGuiInset = true, Enabled = false,
		-- Over every menu and HUD; under the join screen (2000).
		DisplayOrder = 1500, ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
	})
	local root = make("CanvasGroup", gui, {
		Size = UDim2.fromScale(1, 1), BackgroundColor3 = BACK, BorderSizePixel = 0, GroupTransparency = 1,
	})
	local picture = make("ImageLabel", root, {
		Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, ScaleType = Enum.ScaleType.Crop, Image = "",
	})
	local band = make("Frame", root, {
		AnchorPoint = Vector2.new(0, 1), Position = UDim2.fromScale(0, 1), Size = UDim2.new(1, 0, 0, 300),
		BackgroundColor3 = Color3.new(0, 0, 0), BorderSizePixel = 0,
	})
	make("UIGradient", band, {
		Rotation = 90,
		Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(1, 0.1) }),
	})
	local title = make("TextLabel", root, {
		AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 60, 1, -96), Size = UDim2.new(0.7, 0, 0, 64),
		BackgroundTransparency = 1, Font = Enum.Font.GothamBlack, TextSize = 56, TextColor3 = TEXT,
		TextXAlignment = Enum.TextXAlignment.Left, TextStrokeTransparency = 0.6, Text = "",
	})
	local status = make("TextLabel", root, {
		AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 62, 1, -58), Size = UDim2.new(0.6, 0, 0, 24),
		BackgroundTransparency = 1, Font = Enum.Font.Gotham, TextSize = 18, TextColor3 = DIM,
		TextXAlignment = Enum.TextXAlignment.Left, Text = "",
	})
	local percent = make("TextLabel", root, {
		AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, -60, 1, -58), Size = UDim2.fromOffset(120, 24),
		BackgroundTransparency = 1, Font = Enum.Font.GothamBold, TextSize = 18, TextColor3 = TEXT,
		TextXAlignment = Enum.TextXAlignment.Right, Text = "",
	})
	local track = make("Frame", root, {
		AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 60, 1, -34), Size = UDim2.new(1, -120, 0, 6),
		BackgroundColor3 = Color3.fromRGB(30, 40, 52), BorderSizePixel = 0,
	})
	make("UICorner", track, { CornerRadius = UDim.new(1, 0) })
	local fill = make("Frame", track, {
		Size = UDim2.fromScale(0, 1), BackgroundColor3 = ICE, BorderSizePixel = 0,
	})
	make("UICorner", fill, { CornerRadius = UDim.new(1, 0) })
	local shine = make("Frame", fill, {
		AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.fromScale(1, 0.5), Size = UDim2.fromOffset(18, 14),
		BackgroundColor3 = Color3.new(1, 1, 1), BackgroundTransparency = 0.4, BorderSizePixel = 0,
	})
	make("UICorner", shine, { CornerRadius = UDim.new(1, 0) })

	-- What is being shown.
	local cur = nil   -- { map, under, skipped, shown, speed, nextSpeed, doneAt }

	-- (ReplicatedFirst/LoadScreen's.)
	local function joining() return playerGui:FindFirstChild("GlacierLoadScreen") ~= nil end

	local function finish()
		local mine = cur
		TweenService:Create(root, TweenInfo.new(0.45), { GroupTransparency = 1 }):Play()
		task.delay(0.5, function()
			if cur == mine then
				cur = nil
				gui.Enabled = false
			end
		end)
	end

	local function begin()
		local map = MapArrival.Now()
		if not map or Config.Get("cl_maploading") == false then return end
		-- An old one (it was over before you came in): nothing to show.
		if workspace:GetServerTimeNow() - map.at > map.least + 4 and MapArrival.Live(map.name) then return end
		cur = { map = map, under = joining(), shown = 0, speed = 4, nextSpeed = 0, doneAt = nil }
		picture.Image = Glacier.MapImage(map.name) or ""
		title.Text = titleOf(map.name)
		status.Text = STEPS[1][2]
		percent.Text = "0%"
		fill.Size = UDim2.fromScale(0, 1)
		gui.Enabled = true
		TweenService:Create(root, TweenInfo.new(cur.under and 0 or 0.25), { GroupTransparency = 0 }):Play()
	end

	ReplicatedStorage:GetAttributeChangedSignal("MapLoadId"):Connect(begin)
	task.defer(begin)

	RunService.RenderStepped:Connect(function(dt)
		local c = cur
		if not c or c.finished then return end
		local now = os.clock()
		local realFrac = c.map:Share(now)
		if c.under then
			if realFrac >= 1 then
				cur, gui.Enabled = nil, false
				return
			end
			c.under = joining()
			-- (Let in by a Skip, you wait for the map and nothing else.)
			c.skipped = not c.under
		end
		local timeFrac = 1
		if not c.skipped and c.map.least > 0 then
			timeFrac = math.clamp((workspace:GetServerTimeNow() - c.map.at) / c.map.least, 0, 1)
		end
		local target = math.min(timeFrac, realFrac)
		-- Uneven, as loading is: a burst, a stall, a burst.
		if now >= c.nextSpeed then
			c.nextSpeed = now + 0.15 + math.random() * 0.35
			c.speed = math.random() < 0.25 and 0.4 or (2 + math.random() * 8)
		end
		-- (All in: no more stalls.)
		if target >= 1 then c.speed = 10 end
		c.shown = math.min(c.shown + (target - c.shown) * math.min(1, dt * c.speed), target)
		if target >= 1 and c.shown > 0.985 then c.shown = 1 end
		fill.Size = UDim2.fromScale(c.shown, 1)
		percent.Text = ("%d%%"):format(math.floor(c.shown * 100))
		for i = #STEPS, 1, -1 do
			if c.shown >= STEPS[i][1] then
				status.Text = STEPS[i][2] .. "..."
				break
			end
		end
		if c.shown >= 1 then
			c.doneAt = c.doneAt or now
			status.Text = "Ready"
			if now - c.doneAt >= HOLD then
				c.finished = true
				finish()
			end
		end
	end)
end

return MapLoading
