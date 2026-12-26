-- ModuleScript: ReplicatedFirst.LoadLook
-- THE LOADING SCREEN'S LOOK, one for both times it is up:
--
--   JOINING                 ReplicatedFirst/LoadScreen: from the first frame
--                           until the game is in
--   BETWEEN TWO SERVERS     Player/TravelScreen: off to a match, or back to
--                           the main menu. The same ScreenGui goes along
--                           (TeleportService:SetTeleportGui), and the other
--                           server's LoadScreen carries on with it, so
--                           nothing blinks on the way
--
-- A picture that slowly closes in, snow falling over it, the name top left, a
-- tip along the foot, and the bar.
--
--   local screen = LoadLook.new({ fade = true })   or  LoadLook.From(gui)
--   screen:Show(parent)       up, and moving
--   screen:Status(text)       what is being done
--   screen:Share(0..1)        how far along; it never goes back
--   screen:Where(text)        what for: "HARDPOINT  /  ICEBREAKER"
--   screen:For("mp" / "zm")   that game's tips (nil: all of them)
--   screen:Skip(fn)           a button (and Cross / A) that calls it
--   screen:Hide()             off the screen, kept
--   screen:Leave()            fades, and is gone
--
-- Nothing else of the game may be here yet, so it needs nothing of it. Plain
-- data and no Luau-only syntax: tools/test_loadscreen.lua runs it.

local LoadLook = {}

-- THE PICTURES (0: a plain dark sky, and the name in letters). To change
-- them: upload the file, and put its id here.
LoadLook.PICTURE = 79401329904734     -- art/loading/loading_screen.jpg
LoadLook.LOGO = 119635344422220       -- art/loading/logo.png
LoadLook.ENGINE = 139773569388926   -- Glacier's icon, small in the corner

LoadLook.NAME = "ENFROSTED"

-- { what it says, the game it is about (nil: any) }
LoadLook.TIPS = {
	{ "It is all one save: a gun you level in Zombies is as far along in Multiplayer." },
	{ "A headshot does four times the damage." },
	{ "Crouch to steady your aim. Running and jumping throw it wide." },
	{ "A camo you buy is for every gun. One you earn is for the gun that earned it." },
	{ "Past the last rank you can prestige, ten times, with new emblems each time." },
	{ "Custom games let you pick the map and the rules, and who can join." },
	{ "Bots make up the numbers. They leave as players come in.", "mp" },
	{ "With Scavenger, walk over a gun like one of yours to take its ammo.", "mp" },
	{ "There is no coming back in Search and Destroy until the next round.", "mp" },
	{ "You can change a class on the way back in: edit it where you pick it.", "mp" },
	{ "The last zombie of a round glows orange, even through walls.", "zm" },
	{ "Shoot a zombie's legs out and it has to crawl.", "zm" },
	{ "Ice zombies shatter easily, and the last of them always leaves a Full Reload.", "zm" },
	{ "The Upgrader needs the power on.", "zm" },
	{ "An upgraded gun glows in one of six colours. Which one is up to luck.", "zm" },
}

local LOOK = 1           -- one from a server with another look is not carried on with
local TIP_FOR = 7        -- seconds a tip stays
local FLAKES = 46
local BACK = Color3.fromRGB(6, 14, 24)
local SKY = Color3.fromRGB(20, 58, 86)
local TRACK = Color3.fromRGB(46, 70, 90)
local ICE = Color3.fromRGB(141, 225, 255)
local TEXT = Color3.fromRGB(238, 243, 250)
local DIM = Color3.fromRGB(168, 186, 204)

local Screen = {}
Screen.__index = Screen

local function make(class, parent, props)
	local inst = Instance.new(class)
	for k, v in pairs(props) do inst[k] = v end
	inst.Parent = parent
	return inst
end

local function label(parent, props, heavy)
	local l = make("TextLabel", parent, {
		BackgroundTransparency = 1, Font = heavy and Enum.Font.GothamBold or Enum.Font.GothamMedium, Text = "",
		TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = TEXT, TextStrokeTransparency = 0.75,
	})
	-- The menus' letters, where they are to be had.
	pcall(function()
		l.FontFace = Font.new("rbxasset://fonts/families/Oswald.json", heavy and Enum.FontWeight.Bold or Enum.FontWeight.Medium)
	end)
	for k, v in pairs(props) do l[k] = v end
	return l
end

local function id(n) return ("rbxassetid://%.0f"):format(n) end

-- One of the numbers a flake is made of: 0 to 1, always the same for it.
local function part(i, k)
	local v = math.sin(i * 12.9898 + k * 78.233) * 43758.5453
	return v - math.floor(v)
end

local function build()
	local gui = make("ScreenGui", nil, {
		Name = "GlacierLoadScreen", IgnoreGuiInset = true, ResetOnSpawn = false, DisplayOrder = 2000,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
	})
	gui:SetAttribute("Look", LOOK)
	local back = make("Frame", gui, { Name = "Back", Size = UDim2.fromScale(1, 1), BackgroundColor3 = BACK, BorderSizePixel = 0 })
	local sky = make("Frame", back, { Name = "Sky", Size = UDim2.fromScale(1, 1), BackgroundColor3 = SKY, BorderSizePixel = 0 })
	make("UIGradient", sky, { Rotation = 90, Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.55, 0.35), NumberSequenceKeypoint.new(1, 0.9) }) })
	local picture = make("ImageLabel", back, {
		Name = "Picture", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1, ScaleType = Enum.ScaleType.Crop, Image = LoadLook.PICTURE ~= 0 and id(LoadLook.PICTURE) or "",
	})
	make("UIScale", picture, { Name = "Zoom" })
	-- Everything else, drawn for a screen 900 high.
	local over = make("Frame", back, { Name = "Over", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1 })
	make("UIScale", over, { Name = "Fit" })
	local snow = make("Frame", over, { Name = "Snow", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1 })
	for i = 1, FLAKES do
		local size = 2 + part(i, 1) ^ 3 * 8
		local flake = make("Frame", snow, {
			Name = tostring(i), Size = UDim2.fromOffset(size, size), Position = UDim2.fromScale(part(i, 2), part(i, 3)),
			BackgroundColor3 = Color3.fromRGB(225, 241, 255), BackgroundTransparency = size > 6 and 0.6 or 0.2 + part(i, 4) * 0.45,
			BorderSizePixel = 0,
		})
		make("UICorner", flake, { CornerRadius = UDim.new(1, 0) })
	end
	local shade = make("Frame", over, {
		Name = "Shade", AnchorPoint = Vector2.new(0, 1), Position = UDim2.fromScale(0, 1), Size = UDim2.new(1, 0, 0, 330),
		BackgroundColor3 = Color3.fromRGB(3, 9, 17), BorderSizePixel = 0,
	})
	make("UIGradient", shade, { Rotation = 90, Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.6, 0.3), NumberSequenceKeypoint.new(1, 0.08) }) })
	if LoadLook.LOGO ~= 0 then
		make("ImageLabel", over, {
			Name = "Logo", Position = UDim2.fromOffset(44, 34), Size = UDim2.fromOffset(640, 200), BackgroundTransparency = 1,
			ScaleType = Enum.ScaleType.Fit, Image = id(LoadLook.LOGO),
		})
	else
		label(over, { Name = "Logo", Position = UDim2.fromOffset(60, 46), Size = UDim2.fromOffset(900, 110), TextSize = 104, Text = LoadLook.NAME }, true)
	end
	make("ImageLabel", over, {
		Name = "EngineIcon", AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -60, 0, 64), Size = UDim2.fromOffset(30, 30),
		BackgroundTransparency = 1, ScaleType = Enum.ScaleType.Fit, Image = id(LoadLook.ENGINE), ImageTransparency = 0.15,
	})
	label(over, {
		Name = "Engine", AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -100, 0, 64), Size = UDim2.fromOffset(240, 24),
		TextSize = 17, TextColor3 = DIM, TextXAlignment = Enum.TextXAlignment.Right, Text = "GLACIER ENGINE",
	})
	label(over, {
		Name = "Where", AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 60, 1, -104), Size = UDim2.new(1, -120, 0, 50), TextSize = 42,
	}, true)
	label(over, {
		Name = "Status", AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 60, 1, -74), Size = UDim2.new(1, -240, 0, 26),
		TextSize = 21, TextColor3 = DIM, TextTruncate = Enum.TextTruncate.AtEnd,
	})
	label(over, {
		Name = "Percent", AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, -60, 1, -74), Size = UDim2.fromOffset(110, 26),
		TextSize = 21, TextXAlignment = Enum.TextXAlignment.Right,
	}, true)
	local track = make("Frame", over, {
		Name = "Track", AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 60, 1, -62), Size = UDim2.new(1, -120, 0, 5),
		BackgroundColor3 = TRACK, BackgroundTransparency = 0.35, BorderSizePixel = 0,
	})
	make("Frame", track, { Name = "Fill", Size = UDim2.fromScale(0, 1), BackgroundColor3 = ICE, BorderSizePixel = 0 })
	label(over, {
		Name = "Tip", AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 60, 1, -20), Size = UDim2.new(1, -330, 0, 28),
		TextSize = 20, TextTruncate = Enum.TextTruncate.AtEnd, TextTransparency = 1,
	})
	local skip = make("TextButton", over, {
		Name = "Skip", AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, -60, 1, -17), Size = UDim2.fromOffset(170, 34),
		BackgroundColor3 = TRACK, BackgroundTransparency = 0.35, BorderSizePixel = 0, TextColor3 = TEXT, TextSize = 19, Text = "SKIP",
		Font = Enum.Font.GothamBold, Visible = false,
	})
	pcall(function() skip.FontFace = Font.new("rbxasset://fonts/families/Oswald.json", Enum.FontWeight.Bold) end)
	make("UICorner", skip, { CornerRadius = UDim.new(0, 4) })
	return gui
end

local NAMES = { "Logo", "Where", "Status", "Percent", "Track", "Tip", "Skip", "Snow", "Fit" }

local function wrap(gui)
	local back = gui:FindFirstChild("Back")
	local over = back and back:FindFirstChild("Over")
	local picture = back and back:FindFirstChild("Picture")
	if not over or not picture or not picture:FindFirstChild("Zoom") then return nil end
	local self = setmetatable({ gui = gui, back = back, picture = picture, zoom = picture.Zoom, t = tonumber(gui:GetAttribute("T")) or 0, at = 0, share = 0 }, Screen)
	for _, name in ipairs(NAMES) do
		self[string.lower(name)] = over:FindFirstChild(name)
		if not self[string.lower(name)] then return nil end
	end
	self.fill = self.track:FindFirstChild("Fill")
	if not self.fill then return nil end
	self.flakes = {}
	for _, f in ipairs(self.snow:GetChildren()) do
		local i = tonumber(f.Name)
		if i then
			table.insert(self.flakes, { f = f, x = f.Position.X.Scale, y = f.Position.Y.Scale, i = i, fall = 0.035 + f.Size.X.Offset * 0.013, sway = part(i, 5) * 6.28 })
		end
	end
	self:For(gui:GetAttribute("Game"))
	self:fitted()
	return self
end

-- A new one. fade: the pictures come up as they arrive (they may not be here
-- yet), rather than being taken to be.
function LoadLook.new(opts)
	local self = wrap(build())
	if opts and opts.fade then
		for _, pic in ipairs({ self.picture, self.logo }) do
			if pic:IsA("ImageLabel") and pic.Image ~= "" and not pic.IsLoaded then
				pic.ImageTransparency = 1
				pic:GetPropertyChangedSignal("IsLoaded"):Connect(function() pic:SetAttribute("Here", self.t) end)
			end
		end
	end
	return self
end

-- One that came along from another server, to carry on with; nil if it is not
-- this look's.
function LoadLook.From(gui)
	if typeof(gui) ~= "Instance" or gui.Name ~= "GlacierLoadScreen" or gui:GetAttribute("Look") ~= LOOK then return nil end
	return wrap(gui)
end

-- As big as the screen it is on asks for.
function Screen:fitted()
	local size = self.gui.AbsoluteSize
	if size.Y < 1 or size.X < 1 then
		local cam = workspace.CurrentCamera
		size = cam and cam.ViewportSize or size
	end
	if size.Y < 1 or size.X < 1 then return end
	local s = math.max(0.4, math.min(size.Y / 900, size.X / 1100))
	if s == self.s then return end
	self.s = s
	self.fit.Scale = s
	self.fit.Parent.Size = UDim2.fromScale(1 / s, 1 / s)
end

function Screen:Show(parent)
	self.gui.Parent = parent
	self:fitted()
	if self.moving then return end
	self.moving = game:GetService("RunService").Heartbeat:Connect(function(dt) self:Step(dt) end)
end

function Screen:Hide()
	if self.moving then self.moving:Disconnect() end
	self.moving = nil
	self.gui.Parent = nil
end

function Screen:Status(text) self.status.Text = string.upper(tostring(text or "")) end
function Screen:Where(text) self.where.Text = string.upper(tostring(text or "")) end

function Screen:Share(n)
	n = tonumber(n) or 0
	self.share = math.max(self.share, math.min(math.max(n, 0), 1))
end

function Screen:For(which)
	if self.tips and self.game == which then return end
	self.game = which
	self.gui:SetAttribute("Game", which)
	local tips = {}
	for _, t in ipairs(LoadLook.TIPS) do
		if which == nil or t[2] == nil or t[2] == which then table.insert(tips, math.random(#tips + 1), t[1]) end
	end
	-- (The one on the screen stays until its time is up.)
	local now = self.tip.Text
	if now ~= "" then
		for i, t in ipairs(tips) do
			if t == now then table.remove(tips, i) break end
		end
		table.insert(tips, 1, now)
	end
	self.tips, self.n = tips, 1
	self.tip.Text = tips[1]
end

function Screen:Skip(fn)
	local input = game:GetService("UserInputService")
	local function name()
		local text, pad = "SKIP", string.find(tostring(input:GetLastInputType()), "Gamepad", 1, true)
		-- (The button's picture, once the rest of the game is far enough in to have it.)
		local drawn = pcall(function()
			local icons = require(game:GetService("ReplicatedStorage").GlacierModules.ButtonIcons)
			icons.Write(self.skip, pad and text .. "   " .. icons.Mark("buttona") or text)
		end)
		if drawn then return end
		if pad then
			local ok, key = pcall(input.GetStringForKeyCode, input, Enum.KeyCode.ButtonA)
			text = text .. ((ok and key == "ButtonCross") and "   CROSS" or "   A")
		end
		self.skip.Text = text
	end
	name()
	self.skip.Visible = true
	self.wires = {
		self.skip.Activated:Connect(fn),
		input.LastInputTypeChanged:Connect(name),
		input.InputBegan:Connect(function(key) if key.KeyCode == Enum.KeyCode.ButtonA then fn() end end),
	}
end

local function smooth(k)
	k = math.min(math.max(k, 0), 1)
	return k * k * (3 - 2 * k)
end

function Screen:Step(dt)
	if self.leaving then return end
	dt = math.min(dt, 0.1)
	self.t, self.at = self.t + dt, self.at + dt
	local t = self.t
	self.gui:SetAttribute("T", t)
	self:fitted()
	self.zoom.Scale = 1.05 + 0.045 * math.sin(t * 0.09 - 1.2)
	for _, k in ipairs(self.flakes) do
		k.y = k.y + k.fall * dt
		k.x = k.x + (k.fall * 0.35 + 0.012 * math.sin(t * 0.8 + k.sway)) * dt
		if k.y > 1.03 then k.y, k.x = -0.03, part(k.i, math.floor(t) + 6) * 1.1 - 0.1 end
		if k.x > 1.03 then k.x = -0.03 end
		k.f.Position = UDim2.fromScale(k.x, k.y)
	end
	for _, pic in ipairs({ self.picture, self.logo }) do
		local here = pic:GetAttribute("Here")
		if here and pic.ImageTransparency > 0 then pic.ImageTransparency = 1 - smooth((t - here) / 0.6) end
	end
	-- The bar.
	local fill = self.fill.Size.X.Scale
	fill = self.share - (self.share - fill) * math.max(0, 1 - dt * 9)
	if self.share - fill < 0.002 then fill = self.share end
	self.fill.Size = UDim2.fromScale(fill, 1)
	self.percent.Text = self.share > 0 and ("%d%%"):format(math.floor(fill * 100 + 0.5)) or ""
	-- The tips, one after another.
	if self.at > TIP_FOR then
		self.at, self.n = 0, self.n % #self.tips + 1
		self.tip.Text = self.tips[self.n]
	end
	self.tip.TextTransparency = 1 - smooth(math.min(self.at, TIP_FOR - self.at) / 0.5)
end

function Screen:Leave()
	if self.leaving then return end
	self.leaving = true
	for _, wire in ipairs(self.wires or {}) do wire:Disconnect() end
	if self.moving then self.moving:Disconnect() end
	local TweenService = game:GetService("TweenService")
	local info = TweenInfo.new(0.45, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	for _, inst in ipairs(self.gui:GetDescendants()) do
		local goal = nil
		if inst:IsA("TextLabel") or inst:IsA("TextButton") then
			goal = { TextTransparency = 1, BackgroundTransparency = 1, TextStrokeTransparency = 1 }
		elseif inst:IsA("ImageLabel") then
			goal = { ImageTransparency = 1 }
		elseif inst:IsA("Frame") then
			goal = { BackgroundTransparency = 1 }
		end
		if goal then TweenService:Create(inst, info, goal):Play() end
	end
	task.delay(0.5, function() self.gui:Destroy() end)
end

return LoadLook
